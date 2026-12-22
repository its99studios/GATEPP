@tool
class_name GATEPPTickCycleDeclarationParser
extends RefCounted


static func parse(source: String) -> Dictionary:
	var lines := source.split("\n", true)
	var cycle_names := PackedStringArray()
	var output_lines := lines.duplicate()

	for line_index in range(lines.size()):
		var line: String = lines[line_index]
		var trimmed := line.strip_edges()
		if trimmed.begins_with("#") or trimmed.is_empty():
			continue
		if line.length() != line.lstrip(" \t").length():
			continue
		if not trimmed.begins_with("@tick_cycle"):
			continue
		if trimmed.length() > "@tick_cycle".length():
			var next_character := trimmed["@tick_cycle".length()]
			if next_character != "(" and next_character != " " and next_character != "\t":
				continue

		var parsed := _parse_annotation(lines, line_index)
		if not bool(parsed.get("success", false)):
			return parsed

		var arguments: PackedStringArray = parsed.get("arguments", PackedStringArray())
		if arguments.size() != 2:
			return _failure(
				line_index + 1,
				"@tick_cycle() requires exactly two arguments: duration and a quoted name."
			)

		if arguments[0].is_empty():
			return _failure(line_index + 1, "@tick_cycle() requires a duration.")

		var cycle_name := _parse_name(arguments[1])
		if cycle_name.is_empty():
			return _failure(
				line_index + 1,
				"The second @tick_cycle() argument must be a non-empty double-quoted string."
			)

		cycle_names.append(cycle_name)
		var end_line_index := int(parsed.get("end_line_index", line_index))
		for declaration_line in range(line_index, end_line_index + 1):
			output_lines[declaration_line] = ""
		line_index = end_line_index

	return {
		"success": true,
		"cycle_names": cycle_names,
		"output": "\n".join(output_lines),
		"line": 0,
		"message": ""
	}


static func _parse_annotation(lines: PackedStringArray, line_index: int) -> Dictionary:
	var source := "\n".join(lines)
	var absolute_start := 0
	for index in range(line_index):
		absolute_start += lines[index].length() + 1

	var line: String = lines[line_index]
	var open_position := line.find("(")
	if open_position < 0:
		return _failure(line_index + 1, "Invalid @tick_cycle() syntax. Expected @tick_cycle(duration, \"name\").")

	var cursor := absolute_start + open_position + 1
	var depth := 0
	var quote := ""
	var escaped := false
	var body := ""

	while cursor < source.length():
		var character := source[cursor]

		if not quote.is_empty():
			body += character
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			cursor += 1
			continue

		if character == "#" :
			while cursor < source.length() and source[cursor] != "\n":
				cursor += 1
			if cursor < source.length():
				body += "\n"
				cursor += 1
			continue

		if character == "\"" or character == "'":
			quote = character
			body += character
		elif character == "(" or character == "[" or character == "{":
			depth += 1
			body += character
		elif character == ")" or character == "]" or character == "}":
			if character == ")" and depth == 0:
				var start_line := line_index
				var end_line := source.left(cursor).count("\n") + start_line
				return {
					"success": true,
					"arguments": _split_arguments(body),
					"end_line_index": end_line
				}
			depth -= 1
			if depth < 0:
				return _failure(line_index + 1, "Unbalanced @tick_cycle() arguments.")
			body += character
		else:
			body += character

		cursor += 1

	return _failure(line_index + 1, "Unclosed @tick_cycle() annotation.")


static func _split_arguments(body: String) -> PackedStringArray:
	var arguments := PackedStringArray()
	var start := 0
	var depth := 0
	var quote := ""
	var escaped := false

	for index in range(body.length()):
		var character := body[index]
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
		elif character == "(" or character == "[" or character == "{":
			depth += 1
		elif character == ")" or character == "]" or character == "}":
			depth -= 1
		elif character == "," and depth == 0:
			arguments.append(body.substr(start, index - start).strip_edges())
			start = index + 1

	var final_argument := body.substr(start).strip_edges()
	if not final_argument.is_empty() or not arguments.is_empty():
		arguments.append(final_argument)
	return arguments


static func _parse_name(argument: String) -> String:
	var trimmed := argument.strip_edges()
	if trimmed.length() < 2 or not trimmed.begins_with("\"") or not trimmed.ends_with("\""):
		return ""
	var parsed: Variant = JSON.parse_string(trimmed)
	if not parsed is String:
		return ""
	return String(parsed)


static func _failure(line: int, message: String) -> Dictionary:
	return {
		"success": false,
		"cycle_names": PackedStringArray(),
		"line": line,
		"message": message
	}
