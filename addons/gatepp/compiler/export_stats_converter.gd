@tool
class_name GATEPPExportStatsConverter
extends RefCounted


static var _annotation_start_regex: RegEx
static var _identifier_regex: RegEx
static var _typed_name_regex: RegEx


static func convert(source: String) -> Dictionary:
	_ensure_regexes()
	var lines := source.split("\n", true)
	var annotation_index := -1
	var annotation_end := -1
	var annotation_body := ""

	for index in range(lines.size()):
		var trimmed := lines[index].strip_edges()
		if not trimmed.begins_with("@export_stats"):
			continue
		if annotation_index >= 0:
			return _failure(index + 1, "Only one @export_stats() annotation is allowed per file.")
		var start_match := _annotation_start_regex.search(trimmed)
		if start_match == null:
			return _failure(index + 1, "Invalid @export_stats syntax. Expected @export_stats(...).")
		annotation_index = index
		var open_position := lines[index].find("(")
		var body_parts := PackedStringArray()
		var depth := 0
		var quote := ""
		var escaped := false
		var found_end := false
		for line_index in range(index, lines.size()):
			var line := lines[line_index]
			var character_start := open_position + 1 if line_index == index else 0
			for character_index in range(character_start, line.length()):
				var character := line[character_index]
				if not quote.is_empty():
					if escaped:
						escaped = false
					elif character == "\\":
						escaped = true
					elif character == quote:
						quote = ""
					continue
				if character == "#" :
					break
				if character == "\"" or character == "'":
					quote = character
				elif character == "(" or character == "[" or character == "{":
					depth += 1
				elif character == ")" or character == "]" or character == "}":
					if character == ")" and depth == 0:
						body_parts.append(line.substr(character_start, character_index - character_start))
						annotation_end = line_index
						found_end = true
						break
					depth -= 1
			if found_end:
				break
			body_parts.append(line.substr(character_start))
		if not found_end:
			return _failure(index + 1, "Unclosed @export_stats() annotation.")
		annotation_body = "\n".join(body_parts)

	if annotation_index < 0:
		return {"success": true, "output": source, "line": 0, "message": ""}

	var parsed := _parse_stats(annotation_body)
	if not bool(parsed.get("success", false)):
		return _failure(annotation_index + 1, String(parsed.get("message", "Invalid @export_stats() declaration.")))
	var stats: Array[Dictionary] = parsed.get("stats", [])
	if stats.is_empty():
		return _failure(annotation_index + 1, "@export_stats() requires at least one stat.")

	for index in range(lines.size()):
		if index >= annotation_index and index <= annotation_end:
			continue
		var code := _without_comment(lines[index]).strip_edges()
		if code.begins_with("func get_stats(") or code.begins_with("static func get_stats("):
			return _failure(index + 1, "@export_stats() cannot be used when get_stats() is already defined.")
		if code.begins_with("func get_stat(") or code.begins_with("static func get_stat("):
			return _failure(index + 1, "@export_stats() cannot be used when get_stat() is already defined.")

	var names := PackedStringArray()
	var generated_exports := PackedStringArray()
	for stat in stats:
		var stat_name := String(stat["name"])
		if names.has(stat_name):
			return _failure(annotation_index + 1, "Duplicate @export_stats() stat '%s'." % stat_name)
		names.append(stat_name)
		generated_exports.append("@export var %s: %s = %s" % [stat_name, stat["type"], stat["default"]])

	var replacement := "\n".join(generated_exports)
	var before := PackedStringArray()
	for index in range(annotation_index):
		before.append(lines[index])
	var after := PackedStringArray()
	for index in range(annotation_end + 1, lines.size()):
		after.append(lines[index])
	var output_parts := PackedStringArray()
	output_parts.append_array(before)
	output_parts.append(replacement)
	output_parts.append_array(after)
	var output := "\n".join(output_parts).strip_edges()

	var helper := PackedStringArray()
	helper.append("")
	helper.append("")
	helper.append("const _GATEPP_EXPORT_STATS = %s" % JSON.stringify(names))
	helper.append("")
	helper.append("static func _gatepp_collect_export_stats(instance: Object) -> Array:")
	helper.append("\tvar hierarchy: Array[Script] = []")
	helper.append("\tvar script: Script = instance.get_script()")
	helper.append("\twhile script != null:")
	helper.append("\t\thierarchy.push_front(script)")
	helper.append("\t\tscript = script.get_base_script()")
	helper.append("\tvar stats: Array = []")
	helper.append("\tfor current_script in hierarchy:")
	helper.append("\t\tvar stat_names: Array = current_script.get_script_constant_map().get(\"_GATEPP_EXPORT_STATS\", [])")
	helper.append("\t\tfor stat_name in stat_names:")
	helper.append("\t\t\tstats.append(instance.get(StringName(stat_name)))")
	helper.append("\treturn stats")
	helper.append("")
	helper.append("func get_stats() -> Array:")
	helper.append("\treturn _gatepp_collect_export_stats(self)")
	helper.append("")
	helper.append("func get_stat(index: int) -> Variant:")
	helper.append("\treturn _gatepp_collect_export_stats(self)[index]")

	output += "\n" + "\n".join(helper)
	return {"success": true, "output": output, "line": 0, "message": ""}


static func _parse_stats(body: String) -> Dictionary:
	var parts := _split_entries(body)
	if parts.is_empty():
		return {"success": false, "message": "@export_stats() requires at least one stat."}
	var stats: Array[Dictionary] = []
	for part in parts:
		var equals_index := _find_top_level(part, "=")
		if equals_index < 0:
			return {"success": false, "message": "Each @export_stats() stat requires a type and default value."}
		var declaration := part.left(equals_index).strip_edges()
		var default_value := part.substr(equals_index + 1).strip_edges()
		if default_value.is_empty():
			return {"success": false, "message": "Each @export_stats() stat requires a default value."}
		var name := ""
		var type := ""
		var colon_index := _find_top_level(declaration, ":")
		if colon_index >= 0:
			name = declaration.left(colon_index).strip_edges()
			type = declaration.substr(colon_index + 1).strip_edges()
		else:
			var typed_match := _typed_name_regex.search(declaration)
			if typed_match != null:
				type = typed_match.get_string(1).strip_edges()
				name = typed_match.get_string(2).strip_edges()
		if _identifier_regex.search(name) == null or type.is_empty():
			return {"success": false, "message": "Each @export_stats() stat must use name: Type = value or Type name = value syntax."}
		stats.append({"name": name, "type": type, "default": default_value})
	return {"success": true, "stats": stats}


static func _split_entries(body: String) -> PackedStringArray:
	var entries := PackedStringArray()
	var current := ""
	var depth := 0
	var quote := ""
	var escaped := false
	var index := 0
	while index < body.length():
		var character := body[index]
		if not quote.is_empty():
			current += character
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			index += 1
			continue
		if character == "#" :
			while index < body.length() and body[index] != "\n":
				index += 1
			if depth == 0 and not current.strip_edges().is_empty():
				entries.append(current.strip_edges())
				current = ""
			continue
		if character == "\"" or character == "'":
			quote = character
			current += character
		elif character == "[" or character == "(" or character == "{":
			depth += 1
			current += character
		elif character == "]" or character == ")" or character == "}":
			depth -= 1
			current += character
		elif depth == 0 and (character == "," or character == "\n"):
			if not current.strip_edges().is_empty():
				entries.append(current.strip_edges())
			current = ""
		else:
			current += character
		index += 1
	if not current.strip_edges().is_empty():
		entries.append(current.strip_edges())
	return entries


static func _find_top_level(source: String, target: String) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	for index in range(source.length()):
		var character := source[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "\"" or character == "'":
			quote = character
		elif character == "[" or character == "(" or character == "{":
			depth += 1
		elif character == "]" or character == ")" or character == "}":
			depth -= 1
		elif depth == 0 and character == target:
			return index
	return -1


static func _without_comment(line: String) -> String:
	var quote := ""
	var escaped := false
	for index in range(line.length()):
		var character := line[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "\"" or character == "'":
			quote = character
		elif character == "#":
			return line.left(index)
	return line


static func _failure(line: int, message: String) -> Dictionary:
	return {"success": false, "output": "", "line": line, "message": message}


static func _ensure_regexes() -> void:
	if _annotation_start_regex == null:
		_annotation_start_regex = RegEx.create_from_string("^@export_stats\\s*\\(")
	if _identifier_regex == null:
		_identifier_regex = RegEx.create_from_string("^[A-Za-z_][A-Za-z0-9_]*$")
	if _typed_name_regex == null:
		_typed_name_regex = RegEx.create_from_string("^(.+)\\s+([A-Za-z_][A-Za-z0-9_]*)$")
