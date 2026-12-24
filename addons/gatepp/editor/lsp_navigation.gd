@tool
extends RefCounted

## GATE++ document symbols and source-mapped declaration navigation.

const Positions := preload("res://addons/gate/editor/lsp_positions.gd")
const SymbolIndex := preload("res://addons/gatepp/editor/lsp_symbol_index.gd")


static func document_symbols(source_path: String, source_text: String,
		overlays: Dictionary, encoding: String) -> Array:
	var result := SymbolIndex.of_document(source_path, source_text, overlays)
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
	var current := SymbolIndex.of_document(source_path, source_text, overlays)
	if bool(current.get("success", false)):
		_collect_named(current.get("symbols", []), String(word.name), candidates)

	var files: Array[String] = []
	_collect_gatepp_files("res://", files)
	for path in files:
		if path == source_path:
			continue
		var text := String(overlays[path]) if overlays.has(path) else (
			FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
		)
		if text.is_empty():
			continue
		var indexed := SymbolIndex.of_document(path, text, overlays)
		if not bool(indexed.get("success", false)):
			continue
		_collect_named(indexed.get("symbols", []), String(word.name), candidates)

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
	return {"name": line.substr(start, finish - start + 1)}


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
	for candidate in candidates:
		var key := "%s:%s:%s" % [
			String(candidate.get("path", "")),
			int(candidate.get("line", 0)),
			String(candidate.get("name", ""))
		]
		if seen.has(key):
			continue
		seen[key] = true
		if String(candidate.get("path", "")) == current_path:
			return candidate
	for candidate in candidates:
		if not seen.is_empty() and String(candidate.get("path", "")) != "":
			return candidate
	return {}


static func _collect_gatepp_files(directory: String, out: Array[String]) -> void:
	var access := DirAccess.open(directory)
	if access == null:
		return
	access.list_dir_begin()
	while true:
		var entry := access.get_next()
		if entry.is_empty():
			break
		if entry.begins_with("."):
			continue
		var path := directory.path_join(entry)
		if access.current_is_dir():
			if entry != ".godot" and entry != ".git":
				_collect_gatepp_files(path, out)
		elif entry.get_extension().to_lower() == "gatepp":
			out.append(path)
	access.list_dir_end()


static func _uri_of(path: String) -> String:
	var absolute := ProjectSettings.globalize_path(path).replace("\\", "/")
	return "file://" + absolute.replace("%", "%25").replace(" ", "%20").replace("#", "%23")
