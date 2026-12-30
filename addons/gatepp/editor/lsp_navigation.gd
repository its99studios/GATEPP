@tool
extends RefCounted

## GATE++ document symbols and source-mapped declaration navigation.

const Positions := preload("res://addons/gate/editor/lsp_positions.gd")
const SymbolIndex := preload("res://addons/gatepp/editor/lsp_symbol_index.gd")
const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const DoorHeaders := preload("res://addons/gatepp/compiler/door_header_processor.gd")
const Aliases := preload("res://addons/gatepp/compiler/alias_resolver.gd")


static func document_symbols(source_path: String, source_text: String,
		overlays: Dictionary, encoding: String) -> Array:
	var source_index := _project_source_index(overlays)
	var result := SymbolIndex.of_document(source_path, source_text, overlays, source_index)
	if not bool(result.get("success", false)):
		return []
	var symbols: Array = result.get("symbols", [])
	var lines := Positions.lines_of(source_text)
	return _document_entries(symbols, source_path, lines, encoding)


static func definition(source_path: String, source_text: String,
		position: Dictionary, overlays: Dictionary, encoding: String) -> Variant:
	var lines := Positions.lines_of(source_text)
	var word := _word_at(lines, position, encoding)
	if word.is_empty():
		return null
	var candidates: Array[Dictionary] = []
	var source_index := _project_source_index(overlays)
	var current := SymbolIndex.of_document(source_path, source_text, overlays, source_index)
	if bool(current.get("success", false)):
		_collect_named(current.get("symbols", []), String(word.name), candidates)

	for path in source_index.get("files", []):
		if path == source_path:
			continue
		var text := String(overlays[path]) if overlays.has(path) else (
			FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
		)
		if text.is_empty():
			continue
		var indexed := SymbolIndex.of_document(path, text, overlays, source_index)
		if not bool(indexed.get("success", false)):
			continue
		_collect_named(indexed.get("symbols", []), String(word.name), candidates)

	var alias_context: Dictionary = {}
	var has_alias_candidate := false
	for candidate in candidates:
		if String(candidate.get("detail", "")).begins_with("Alias →"):
			has_alias_candidate = true
			break
	if has_alias_candidate:
		alias_context = _alias_context(source_path, source_text, overlays, String(word.name))
		if not alias_context.is_empty():
			var visible_lines := _visible_alias_occurrence_lines(source_path, source_text, String(word.name), overlays)
			var requested_line := int(position.get("line", 0)) + 1
			if not visible_lines.has(requested_line):
				return null

	var scoped_candidates: Array[Dictionary] = []
	for candidate in candidates:
		if String(candidate.get("detail", "")).begins_with("Alias →"):
			if alias_context.is_empty():
				continue
			if String(candidate.get("path", "")) != String(alias_context.get("declaration_path", "")) or int(candidate.get("line", 0)) != int(alias_context.get("declaration_line", 0)):
				continue
		scoped_candidates.append(candidate)
	candidates = scoped_candidates

	var selected := _select_candidate(candidates, source_path)
	if selected.is_empty():
		return null
	var target_path := String(selected.path)
	var target_text := String(overlays[target_path]) if overlays.has(target_path) else (
		FileAccess.get_file_as_string(target_path) if FileAccess.file_exists(target_path) else ""
	)
	if target_text.is_empty():
		return null
	var target_lines := Positions.lines_of(target_text)
	var target_line := int(selected.line)
	var target_column := int(selected.column)
	return {
		"uri": _uri_of(target_path),
		"range": {
			"start": Positions.from_gate(target_lines, target_line, target_column, encoding),
			"end": Positions.from_gate(target_lines, target_line,
				target_column + String(selected.name).length(), encoding)
		}
	}


static func references(source_path: String, source_text: String, position: Dictionary,
		overlays: Dictionary, encoding: String, include_declaration: bool = true) -> Array:
	var lines := Positions.lines_of(source_text)
	var word := _word_at(lines, position, encoding)
	if word.is_empty():
		return []
	var alias_context := _alias_context(source_path, source_text, overlays, String(word.name))
	if alias_context.is_empty():
		return []
	var requested_line := int(position.get("line", 0)) + 1
	var current_visible_lines := _visible_alias_occurrence_lines(source_path, source_text, String(word.name), overlays)
	if not current_visible_lines.has(requested_line):
		return []
	var target_paths: Array[String] = _alias_scope_paths(source_path, alias_context, overlays)
	var result: Array = []
	for path in target_paths:
		var text := String(overlays[path]) if overlays.has(path) else (
			FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
		)
		if text.is_empty():
			continue
		var visible_lines := _visible_alias_occurrence_lines(path, text, String(word.name), overlays)
		for occurrence in _identifier_occurrences(text, String(word.name)):
			if not visible_lines.has(int(occurrence.line)):
				continue
			if not include_declaration and path == String(alias_context.get("declaration_path", "")) and int(occurrence.line) == int(alias_context.get("declaration_line", 0)):
				continue
			var target_lines := Positions.lines_of(text)
			result.append({
				"uri": _uri_of(path),
				"range": {
					"start": Positions.from_gate(target_lines, int(occurrence.line), int(occurrence.column), encoding),
					"end": Positions.from_gate(target_lines, int(occurrence.line), int(occurrence.end_column), encoding)
				}
			})
	return result


static func rename(source_path: String, source_text: String, position: Dictionary,
		overlays: Dictionary, encoding: String, new_name: String) -> Variant:
	if not new_name.is_valid_identifier():
		return null
	var lines := Positions.lines_of(source_text)
	var word := _word_at(lines, position, encoding)
	if word.is_empty():
		return null
	var alias_context := _alias_context(source_path, source_text, overlays, String(word.name))
	if alias_context.is_empty():
		return null
	var requested_line := int(position.get("line", 0)) + 1
	var current_visible_lines := _visible_alias_occurrence_lines(source_path, source_text, String(word.name), overlays)
	if not current_visible_lines.has(requested_line):
		return null
	var target_paths: Array[String] = _alias_scope_paths(source_path, alias_context, overlays)
	var validation_paths: Array[String] = []
	if bool(alias_context.get("is_header", false)):
		for target_path in target_paths:
			if String(target_path).ends_with(".gatepp") and not validation_paths.has(String(target_path)):
				validation_paths.append(String(target_path))
	else:
		validation_paths.append(String(alias_context.get("declaration_path", source_path)))
	for validation_path in validation_paths:
		var active_overlays := overlays.duplicate()
		if validation_path == source_path:
			active_overlays[validation_path] = source_text
		elif overlays.has(validation_path):
			active_overlays[validation_path] = String(overlays[validation_path])
		var source_index := _project_source_index(active_overlays)
		var build_source := Builder._get_build_source(validation_path, "res://", active_overlays, source_index)
		if not bool(build_source.get("success", false)):
			return null
		var expanded := DoorHeaders.expand(
			String(build_source.get("source", "")),
			String(build_source.get("primary", validation_path)),
			active_overlays,
			Array(build_source.get("line_origins", []))
		)
		if not bool(expanded.get("success", false)):
			return null
		var expanded_source := String(expanded.get("output", ""))
		var alias_data := Aliases.resolve(expanded_source, expanded.get("line_origins", []))
		if not bool(alias_data.get("success", false)) or alias_data.get("aliases", {}).has(new_name):
			return null
		if Aliases._collect_class_declarations(expanded_source.split("\n", true)).has(new_name):
			return null
	var changes: Dictionary = {}
	for path in target_paths:
		var text := String(overlays[path]) if overlays.has(path) else (
			FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
		)
		if text.is_empty():
			continue
		var target_lines := Positions.lines_of(text)
		var visible_lines := _visible_alias_occurrence_lines(path, text, String(word.name), overlays)
		var edits: Array = []
		for occurrence in _identifier_occurrences(text, String(word.name)):
			if not visible_lines.has(int(occurrence.line)):
				continue
			edits.append({
				"range": {
					"start": Positions.from_gate(target_lines, int(occurrence.line), int(occurrence.column), encoding),
					"end": Positions.from_gate(target_lines, int(occurrence.line), int(occurrence.end_column), encoding)
				},
				"newText": new_name
			})
		if not edits.is_empty():
			changes[_uri_of(path)] = edits
	return {"changes": changes}


static func _alias_context(source_path: String, source_text: String,
		overlays: Dictionary, alias_name: String) -> Dictionary:
	var active_overlays := overlays.duplicate()
	active_overlays[source_path] = source_text
	var declarations := Builder._read_multi_declarations(source_text)
	var expanded: Dictionary = {}
	if String(declarations.get("class_name", "")).is_empty():
		expanded = DoorHeaders.expand(source_text, source_path, active_overlays)
	else:
		var source_index := _project_source_index(active_overlays)
		var build_source := Builder._get_build_source(source_path, "res://", active_overlays, source_index)
		if not bool(build_source.get("success", false)):
			return {}
		expanded = DoorHeaders.expand(
			String(build_source.get("source", "")),
			String(build_source.get("primary", source_path)),
			active_overlays,
			Array(build_source.get("line_origins", []))
		)
	if not bool(expanded.get("success", false)):
		return {}
	var origins: Array = expanded.get("line_origins", [])
	var resolved := Aliases.resolve(String(expanded.get("output", "")), origins)
	if not bool(resolved.get("success", false)):
		return {}
	for declaration in resolved.get("alias_declarations", []):
		if String(declaration.get("name", "")) != alias_name:
			continue
		var line := int(declaration.get("line", 1))
		var origin: Dictionary = origins[line - 1] if line > 0 and line <= origins.size() and origins[line - 1] is Dictionary else {}
		return {
			"declaration_path": String(origin.get("source", source_path)),
			"name": alias_name,
			"declaration_line": int(origin.get("line", line)),
			"is_header": String(origin.get("source", "")).ends_with(".door"),
			"resolved_target": String(declaration.get("resolved_target", ""))
		}
	return {}


static func _alias_scope_paths(source_path: String, alias_context: Dictionary,
		overlays: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var declaration_path := String(alias_context.get("declaration_path", ""))
	if bool(alias_context.get("is_header", false)):
		var candidates := Builder.find_gatepp_files("res://")
		candidates.append_array(Builder.find_door_files("res://"))
		var source_index := _project_source_index(overlays)
		for overlay_path in overlays:
			var overlay_file := String(overlay_path)
			if (overlay_file.ends_with(".gatepp") or overlay_file.ends_with(".door")) and not candidates.has(overlay_file):
				candidates.append(overlay_file)
		for candidate in candidates:
			var text := String(overlays[candidate]) if overlays.has(candidate) else FileAccess.get_file_as_string(candidate)
			var expanded := DoorHeaders.expand(text, candidate, overlays)
			if not bool(expanded.get("success", false)) or not expanded.get("dependencies", []).has(declaration_path):
				continue
			var candidate_origins: Array = expanded.get("line_origins", [])
			var candidate_aliases := Aliases.resolve(String(expanded.get("output", "")), candidate_origins)
			if not bool(candidate_aliases.get("success", false)):
				continue
			for candidate_alias in candidate_aliases.get("alias_declarations", []):
				if String(candidate_alias.get("name", "")) != String(alias_context.get("name", "")):
					continue
				var alias_line := int(candidate_alias.get("line", 1))
				var alias_origin: Dictionary = candidate_origins[alias_line - 1] if alias_line > 0 and alias_line <= candidate_origins.size() and candidate_origins[alias_line - 1] is Dictionary else {}
				if String(alias_origin.get("source", "")) == declaration_path:
					if String(candidate).ends_with(".door"):
						if not result.has(String(candidate)):
							result.append(String(candidate))
					else:
						var group := Builder._get_multi_group(candidate, "res://", overlays, source_index)
						for member in group.get("files", [candidate]):
							if not result.has(String(member)):
								result.append(String(member))
					break
		if not result.has(declaration_path):
			result.append(declaration_path)
	else:
		var source_text := String(overlays[source_path]) if overlays.has(source_path) else (
			FileAccess.get_file_as_string(source_path) if FileAccess.file_exists(source_path) else ""
		)
		var declarations := Builder._read_multi_declarations(source_text)
		var source_index := _project_source_index(overlays) if not String(declarations.get("class_name", "")).is_empty() else {}
		var group := Builder._get_multi_group(source_path, "res://", overlays, source_index)
		for candidate in group.get("files", [source_path]):
			result.append(String(candidate))
	if not result.has(source_path):
		result.append(source_path)
	return result


static func _visible_alias_occurrence_lines(target_path: String, target_text: String,
		alias_name: String, overlays: Dictionary) -> Dictionary:
	var active_overlays := overlays.duplicate()
	var expanded: Dictionary = {}
	if target_path.get_extension().to_lower() == "gatepp":
		active_overlays[target_path] = target_text
		var declarations := Builder._read_multi_declarations(target_text)
		if String(declarations.get("class_name", "")).is_empty():
			expanded = DoorHeaders.expand(target_text, target_path, active_overlays)
		else:
			var source_index := _project_source_index(active_overlays)
			var build_source := Builder._get_build_source(target_path, "res://", active_overlays, source_index)
			if not bool(build_source.get("success", false)):
				return {}
			expanded = DoorHeaders.expand(
				String(build_source.get("source", "")),
				String(build_source.get("primary", target_path)),
				active_overlays,
				Array(build_source.get("line_origins", []))
			)
	else:
		expanded = DoorHeaders.expand(target_text, target_path, active_overlays)
	if not bool(expanded.get("success", false)):
		return {}
	var origins: Array = expanded.get("line_origins", [])
	var resolved := Aliases.resolve(String(expanded.get("output", "")), origins)
	if not bool(resolved.get("success", false)):
		return {}
	var alias_line := 0
	for declaration in resolved.get("alias_declarations", []):
		if String(declaration.get("name", "")) == alias_name:
			alias_line = int(declaration.get("line", 0))
			break
	if alias_line < 1:
		return {}
	var visible: Dictionary = {}
	for index in range(origins.size()):
		var origin: Variant = origins[index]
		if not origin is Dictionary:
			continue
		if String(origin.get("source", "")) == target_path and index + 1 >= alias_line:
			visible[int(origin.get("line", 0))] = true
	return visible


static func _identifier_occurrences(source: String, identifier: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if identifier.is_empty():
		return result
	var cursor := 0
	var line := 1
	var column := 1
	var quote := ""
	var triple_quote := ""
	var escaped := false
	var in_comment := false
	while cursor < source.length():
		var character := source[cursor]
		if not triple_quote.is_empty():
			if source.substr(cursor, 3) == triple_quote:
				cursor += 3
				column += 3
				triple_quote = ""
				continue
			if character == "\n":
				line += 1
				column = 1
			else:
				column += 1
			cursor += 1
			continue
		if in_comment:
			if character == "\n":
				in_comment = false
				line += 1
				column = 1
			else:
				column += 1
			cursor += 1
			continue
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			if character == "\n":
				line += 1
				column = 1
			else:
				column += 1
			cursor += 1
			continue
		if character == "#":
			in_comment = true
			column += 1
			cursor += 1
			continue
		var possible_triple := source.substr(cursor, 3)
		if possible_triple == "\"\"\"" or possible_triple == "'''":
			triple_quote = possible_triple
			cursor += 3
			column += 3
			continue
		if character == "\"" or character == "'":
			quote = character
			column += 1
			cursor += 1
			continue
		if character == identifier[0] and source.substr(cursor, identifier.length()) == identifier:
			var before_ok := cursor == 0 or not _is_identifier(source[cursor - 1])
			var after_index := cursor + identifier.length()
			var after_ok := after_index >= source.length() or not _is_identifier(source[after_index])
			if before_ok and after_ok:
				result.append({"line": line, "column": column, "end_column": column + identifier.length()})
				cursor += identifier.length()
				column += identifier.length()
				continue
		if character == "\n":
			line += 1
			column = 1
		else:
			column += 1
		cursor += 1
	return result


static func _document_entries(symbols: Array, source_path: String,
		lines: PackedStringArray, encoding: String) -> Array:
	var result: Array = []
	for symbol in symbols:
		if not (symbol is Dictionary) or String(symbol.get("path", "")) != source_path:
			continue
		var line := int(symbol.get("line", 1))
		var end_line := int(symbol.get("end_line", line))
		var column := int(symbol.get("column", 1))
		var end_column := int(symbol.get("end_column", column + String(symbol.get("name", "")).length()))
		var entry := {
			"name": String(symbol.get("name", "")),
			"kind": int(symbol.get("kind", 13)),
			"range": {
				"start": Positions.from_gate(lines, line, column, encoding),
				"end": Positions.from_gate(lines, end_line, end_column, encoding)
			},
			"selectionRange": {
				"start": Positions.from_gate(lines, line, column, encoding),
				"end": Positions.from_gate(lines, line,
					column + String(symbol.get("name", "")).length(), encoding)
			}
		}
		var detail := String(symbol.get("detail", ""))
		if not detail.is_empty():
			entry["detail"] = detail
		var children: Array = _document_entries(
			symbol.get("children", []), source_path, lines, encoding
		)
		if not children.is_empty():
			entry["children"] = children
		result.append(entry)
	return result


static func _word_at(lines: PackedStringArray, position: Dictionary,
		encoding: String) -> Dictionary:
	var at := Positions.to_gate(lines, int(position.get("line", 0)),
		int(position.get("character", 0)), encoding)
	var row := int(at.line) - 1
	if row < 0 or row >= lines.size():
		return {}
	var line: String = lines[row]
	var index := int(at.col) - 1
	if index >= line.length() or index < 0 or not _is_identifier(line[index]):
		index -= 1
	if index < 0 or index >= line.length() or not _is_identifier(line[index]):
		return {}
	var start := index
	while start > 0 and _is_identifier(line[start - 1]):
		start -= 1
	var finish := index
	while finish + 1 < line.length() and _is_identifier(line[finish + 1]):
		finish += 1
	if line.substr(start, finish - start + 1).is_valid_int():
		return {}
	var name := line.substr(start, finish - start + 1)
	var expected_column := start + 1
	for occurrence in _identifier_occurrences("\n".join(lines), name):
		if int(occurrence.get("line", 0)) == row + 1 and int(occurrence.get("column", 0)) == expected_column:
			return {"name": name}
	return {}


static func _is_identifier(character: String) -> bool:
	return character == "_" or character.is_valid_identifier() or character.is_valid_int()


static func _collect_named(symbols: Array, name: String, out: Array[Dictionary]) -> void:
	for symbol in symbols:
		if not (symbol is Dictionary):
			continue
		if String(symbol.get("name", "")) == name and String(symbol.get("path", "")) != "":
			out.append(symbol)
		_collect_named(symbol.get("children", []), name, out)


static func _select_candidate(candidates: Array[Dictionary], current_path: String) -> Dictionary:
	var seen: Dictionary = {}
	var unique: Array[Dictionary] = []
	var local: Array[Dictionary] = []
	for candidate in candidates:
		var key := "%s:%s:%s" % [
			String(candidate.get("path", "")),
			int(candidate.get("line", 0)),
			String(candidate.get("name", ""))
		]
		if seen.has(key):
			continue
		seen[key] = true
		unique.append(candidate)
		if String(candidate.get("path", "")) == current_path:
			local.append(candidate)
	if local.size() == 1:
		return local[0]
	if not local.is_empty() or unique.size() != 1:
		return {}
	return unique[0]

static func _project_source_index(overlays: Dictionary) -> Dictionary:
	return Builder._build_source_index(Builder.find_gatepp_files("res://"), overlays)


static func _uri_of(path: String) -> String:
	var absolute := ProjectSettings.globalize_path(path).replace("\\", "/")
	return "file://" + absolute.replace("%", "%25").replace(" ", "%20").replace("#", "%23")
