@tool
class_name GATEPPAliasResolver
extends RefCounted


const IDENTIFIER_START := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_"
const IDENTIFIER_PART := IDENTIFIER_START + "0123456789"


static func resolve(source: String, line_origins: Array = []) -> Dictionary:
	var aliases: Dictionary = {}
	var alias_sources: Dictionary = {}
	var lines := source.split("\n", true)
	var output_lines := lines.duplicate()
	var class_declarations := _collect_class_declarations(lines)
	var warnings: Array[String] = []
	var warning_diagnostics: Array[Dictionary] = []
	var multiline_delimiter := ""

	for line_index in range(lines.size()):
		var line: String = lines[line_index]
		if multiline_delimiter.is_empty() and line.strip_edges().begins_with("#"):
			continue
		if not multiline_delimiter.is_empty():
			if line.contains(multiline_delimiter):
				multiline_delimiter = ""
			continue
		var triple_double := line.find("\"\"\"")
		var triple_single := line.find("'''")
		if triple_double >= 0 or triple_single >= 0:
			var delimiter := "\"\"\"" if triple_double >= 0 and (triple_single < 0 or triple_double < triple_single) else "'''"
			var delimiter_position := triple_double if delimiter == "\"\"\"" else triple_single
			if line.find(delimiter, delimiter_position + 3) < 0:
				multiline_delimiter = delimiter
			continue
		var parsed_alias := _parse_alias_line(line)
		if parsed_alias.is_empty():
			continue
		var left_with_indent := String(parsed_alias.get("left_with_indent", ""))
		var left := String(parsed_alias.get("left", ""))
		var alias_name := String(parsed_alias.get("name", ""))
		var suffix := String(parsed_alias.get("suffix", ""))
		if class_declarations.has(alias_name):
			return _failure("Alias '%s' conflicts with a declaration in this class." % alias_name, line_index + 1)
		var declaration_name := _declaration_name(left)
		var is_declaration := not declaration_name.is_empty()
		var target := declaration_name if is_declaration else left
		if target.is_empty() or (not is_declaration and not _is_direct_target(target)):
			return _failure("An alias must target a direct value or reference, not an expression.", line_index + 1)
		if not is_declaration and not suffix.strip_edges().is_empty() and not suffix.strip_edges().begins_with("#"):
			return _failure("Alias declaration has unexpected trailing content.", line_index + 1)
		var origin: Dictionary = line_origins[line_index] if line_index < line_origins.size() and line_origins[line_index] is Dictionary else {}
		var is_header := String(origin.get("source", "")).ends_with(".door")
		if aliases.has(alias_name):
			var previous_header := bool(alias_sources[alias_name].get("is_header", false))
			if not is_header and previous_header:
				var class_priority_message := "Class alias '%s' takes priority over a Door Header alias." % alias_name
				warnings.append("GATE++: " + class_priority_message)
				warning_diagnostics.append({"name": alias_name, "line": line_index + 1, "message": class_priority_message})
				aliases[alias_name] = target
				alias_sources[alias_name] = {"is_header": false, "line": line_index + 1}
			elif is_header and previous_header:
				var header_warning_message := "Door Header alias '%s' is shadowed by an earlier header." % alias_name
				warnings.append("GATE++: " + header_warning_message)
				warning_diagnostics.append({"name": alias_name, "line": line_index + 1, "message": header_warning_message})
			elif not is_header and not previous_header:
				return _failure("Duplicate class alias '%s'." % alias_name, line_index + 1)
			else:
				var priority_warning_message := "Class alias '%s' takes priority over a Door Header alias." % alias_name
				warnings.append("GATE++: " + priority_warning_message)
				warning_diagnostics.append({"name": alias_name, "line": line_index + 1, "message": priority_warning_message})
				output_lines[line_index] = ""
				continue
		else:
			aliases[alias_name] = target
			alias_sources[alias_name] = {"is_header": is_header, "line": line_index + 1}
		output_lines[line_index] = left_with_indent + suffix if is_declaration else ""

	var cycle_visited: Dictionary = {}
	for alias_name in aliases:
		var cycle := _find_alias_cycle(String(alias_name), aliases, {}, cycle_visited, [])
		if not cycle.is_empty():
			return _failure("Circular alias chain: %s." % " -> ".join(cycle), int(alias_sources[alias_name].get("line", 1)))

	var resolved: Dictionary = {}
	var visiting: Dictionary = {}
	for alias_name in aliases:
		var result := _resolve_alias(String(alias_name), aliases, alias_sources, resolved, visiting, [])
		if not bool(result.get("success", false)):
			return _failure(String(result.get("message", "Circular alias reference.")), int(alias_sources[alias_name].get("line", 1)))
		resolved[alias_name] = result.get("target", "")
		if bool(result.get("chained", false)):
			var chain_warning_message := "Alias '%s' targets another alias; resolved chain: %s." % [alias_name, " -> ".join(result.get("chain", []))]
			warnings.append("GATE++: " + chain_warning_message)
			warning_diagnostics.append({
				"name": String(alias_name),
				"line": int(alias_sources[alias_name].get("line", 1)),
				"message": chain_warning_message
			})

	var alias_declarations: Array[Dictionary] = []
	for alias_name in aliases:
		var metadata: Dictionary = alias_sources[alias_name]
		alias_declarations.append({
			"name": String(alias_name),
			"target": String(aliases[alias_name]),
			"resolved_target": String(resolved[alias_name]),
			"line": int(metadata.get("line", 1)),
			"is_header": bool(metadata.get("is_header", false))
		})
	var stripped := "\n".join(output_lines)
	var replaced := _replace_alias_references(stripped, resolved, alias_sources)
	return {
		"success": true,
		"output": replaced,
		"warnings": warnings,
		"warning_diagnostics": warning_diagnostics,
		"aliases": aliases,
		"resolved_aliases": resolved,
		"alias_declarations": alias_declarations
	}


static func _find_alias_cycle(name: String, aliases: Dictionary, visiting: Dictionary, visited: Dictionary, chain: Array) -> Array:
	if visiting.has(name):
		var cycle: Array = chain.duplicate()
		cycle.append(name)
		return cycle
	if visited.has(name) or not aliases.has(name):
		return []
	visiting[name] = true
	var next_chain: Array = chain.duplicate()
	next_chain.append(name)
	var target := String(aliases[name]).strip_edges()
	if _is_identifier(target) and aliases.has(target):
		var cycle := _find_alias_cycle(target, aliases, visiting, visited, next_chain)
		if not cycle.is_empty():
			return cycle
	visiting.erase(name)
	visited[name] = true
	return []


static func _resolve_alias(name: String, aliases: Dictionary, alias_sources: Dictionary, resolved: Dictionary, visiting: Dictionary, chain: Array) -> Dictionary:
	if resolved.has(name):
		var resolved_chain: Array = chain.duplicate()
		resolved_chain.append(name)
		return {"success": true, "target": resolved[name], "chain": resolved_chain, "chained": resolved_chain.size() > 1}
	if visiting.has(name):
		var cycle: Array = chain.duplicate()
		cycle.append(name)
		return {"success": false, "message": "Circular alias chain: %s." % " -> ".join(cycle)}
	if not aliases.has(name):
		return {"success": true, "target": name, "chain": chain, "chained": false}
	visiting[name] = true
	var target := String(aliases[name]).strip_edges()
	var next_chain: Array = chain.duplicate()
	next_chain.append(name)
	if _is_identifier(target) and aliases.has(target) and int(alias_sources.get(target, {}).get("line", 0)) < int(alias_sources.get(name, {}).get("line", 0)):
		var nested := _resolve_alias(target, aliases, alias_sources, resolved, visiting, next_chain)
		visiting.erase(name)
		if not bool(nested.get("success", false)):
			return nested
		return {"success": true, "target": nested.get("target", target), "chain": nested.get("chain", next_chain), "chained": true}
	visiting.erase(name)
	return {"success": true, "target": target, "chain": next_chain, "chained": false}


static func _parse_alias_line(line: String) -> Dictionary:
	var quote := ""
	var escaped := false
	var aka_index := -1
	for character_index in range(line.length()):
		var character: String = line[character_index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			break
		if character == "\"" or character == "'":
			quote = character
			continue
		if line.substr(character_index, 3) == "aka":
			var before_ok := character_index > 0 and line[character_index - 1] in [" ", "\t"]
			var after_index := character_index + 3
			var after_ok := after_index >= line.length() or line[after_index] in [" ", "\t", ":", "("]
			if before_ok and after_ok:
				aka_index = character_index
				break
	if aka_index < 0:
		return {}
	var right := line.substr(aka_index + 3).strip_edges()
	var alias_pattern := RegEx.new()
	alias_pattern.compile("^([A-Za-z_][A-Za-z0-9_]*)(.*)$")
	var alias_match := alias_pattern.search(right)
	if alias_match == null:
		return {}
	var indentation := ""
	for indent_index in range(line.length()):
		if line[indent_index] in [" ", "\t"]:
			indentation += line[indent_index]
		else:
			break
	var left := line.substr(indentation.length(), aka_index - indentation.length()).strip_edges()
	return {
		"left_with_indent": indentation + left,
		"left": left,
		"name": alias_match.get_string(1),
		"suffix": alias_match.get_string(2)
	}


static func _collect_class_declarations(lines: PackedStringArray) -> Dictionary:
	var declarations: Dictionary = {}
	var multiline_delimiter := ""
	for line in lines:
		if not multiline_delimiter.is_empty():
			if line.contains(multiline_delimiter):
				multiline_delimiter = ""
			continue
		var declaration_line := line
		var triple_double := line.find("\"\"\"")
		var triple_single := line.find("'''")
		if triple_double >= 0 or triple_single >= 0:
			var delimiter := "\"\"\"" if triple_double >= 0 and (triple_single < 0 or triple_double < triple_single) else "'''"
			var delimiter_position := triple_double if delimiter == "\"\"\"" else triple_single
			declaration_line = line.substr(0, delimiter_position)
			if line.find(delimiter, delimiter_position + 3) < 0:
				multiline_delimiter = delimiter
		if declaration_line.is_empty() or declaration_line.begins_with(" ") or declaration_line.begins_with("\t") or declaration_line.strip_edges().begins_with("#"):
			continue
		var name := _declaration_name(declaration_line.strip_edges())
		if name.is_empty():
			var class_name_pattern := RegEx.new()
			class_name_pattern.compile("^class_name\\s+([A-Za-z_][A-Za-z0-9_]*)")
			var class_name_match := class_name_pattern.search(declaration_line)
			if class_name_match != null:
				name = class_name_match.get_string(1)
		if not name.is_empty():
			declarations[name] = true
	return declarations


static func _declaration_name(left: String) -> String:
	var declaration_patterns := [
		"^(?:pub\\s+|priv\\s+)?(?:var|const|signal)\\s+([A-Za-z_][A-Za-z0-9_]*)",
		"^(?:pub\\s+|priv\\s+)?(?:static\\s+)?func\\s+(?:[A-Za-z_][A-Za-z0-9_<>\\[\\]]*\\s+)?([A-Za-z_][A-Za-z0-9_]*)",
		"^(?:pub\\s+|priv\\s+)?tick\\s+([A-Za-z_][A-Za-z0-9_]*)",
		"^versioning\\s+([A-Za-z_][A-Za-z0-9_]*)",
		"^transformer\\s+(?:part|additive|whole)\\s+.+?\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?:->|:)",
		"^(?:class|struct|interface|enum)\\s+([A-Za-z_][A-Za-z0-9_]*)"
	]
	for expression in declaration_patterns:
		var regex := RegEx.new()
		regex.compile(expression)
		var found := regex.search(left)
		if found != null:
			return found.get_string(1)
	return ""


static func _replace_alias_references(source: String, aliases: Dictionary, alias_sources: Dictionary) -> String:
	var output := ""
	var cursor := 0
	var quote := ""
	var triple_quote := ""
	var escaped := false
	var in_comment := false
	var line_number := 1
	while cursor < source.length():
		var character := source[cursor]
		if not triple_quote.is_empty():
			if source.substr(cursor, 3) == triple_quote:
				output += triple_quote
				cursor += 3
				triple_quote = ""
				continue
			output += character
			if character == "\n":
				line_number += 1
			cursor += 1
			continue
		if in_comment:
			output += character
			if character == "\n":
				in_comment = false
				line_number += 1
			cursor += 1
			continue
		if not quote.is_empty():
			output += character
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			if character == "\n":
				line_number += 1
			cursor += 1
			continue
		if character == "#":
			in_comment = true
			output += character
			cursor += 1
			continue
		var possible_triple := source.substr(cursor, 3)
		if possible_triple == "\"\"\"" or possible_triple == "'''":
			triple_quote = possible_triple
			output += triple_quote
			cursor += 3
			continue
		if character == "\"" or character == "'":
			quote = character
			output += character
			cursor += 1
			continue
		if character in IDENTIFIER_START:
			var end := cursor + 1
			while end < source.length() and source[end] in IDENTIFIER_PART:
				end += 1
			var identifier := source.substr(cursor, end - cursor)
			var alias_line := int(alias_sources.get(identifier, {}).get("line", 0))
			output += String(aliases.get(identifier, identifier)) if alias_line > 0 and alias_line < line_number else identifier
			cursor = end
			continue
		output += character
		if character == "\n":
			line_number += 1
		cursor += 1
	return output


static func _is_direct_target(value: String) -> bool:
	var target := value.strip_edges()
	if target.begins_with("uid://") or target.begins_with("^uid://"):
		return target.find(" ") < 0 and target.find("\t") < 0 and target.find("+") < 0 and target.find("-") < 0
	if target.begins_with("\"") or target.begins_with("'"):
		var quote := target[0]
		var escaped := false
		for index in range(1, target.length()):
			var character: String = target[index]
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				return index == target.length() - 1
		return false
	if target.is_valid_int() or target.is_valid_float() or target in ["true", "false", "null"]:
		return true
	var reference := RegEx.new()
	reference.compile("^[A-Za-z_][A-Za-z0-9_]*(?:\\.[A-Za-z_][A-Za-z0-9_]*)*(?:\\[(?:[A-Za-z_][A-Za-z0-9_]*|[0-9]+)(?:,\\s*(?:[A-Za-z_][A-Za-z0-9_]*|[0-9]+))*\\])?$")
	return reference.search(target) != null


static func _is_identifier(value: String) -> bool:
	if value.is_empty() or not value[0] in IDENTIFIER_START:
		return false
	for index in range(1, value.length()):
		if not value[index] in IDENTIFIER_PART:
			return false
	return true


static func _failure(message: String, line: int) -> Dictionary:
	return {"success": false, "output": "", "message": message, "line": line}
