@tool
class_name GATEPPTickCycleDeclarationParser
extends RefCounted


static func parse(source: String) -> Dictionary:
	var lines := source.split("\n", true)
	var cycle_names := PackedStringArray()
	var cycle_declarations: Array[Dictionary] = []
	var output_lines := lines.duplicate()
	var multiline_quote := ""

	for line_index in range(lines.size()):
		var line: String = lines[line_index]
		if not multiline_quote.is_empty():
			if line.contains(multiline_quote):
				multiline_quote = ""
			continue
		var trimmed := line.strip_edges()
		if trimmed.begins_with("#") or trimmed.is_empty():
			multiline_quote = _find_unclosed_multiline_quote(line)
			continue
		if line.length() != line.lstrip(" \t").length():
			multiline_quote = _find_unclosed_multiline_quote(line)
			continue
		if not trimmed.begins_with("@tick_cycle"):
			multiline_quote = _find_unclosed_multiline_quote(line)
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

		var interval_result := _parse_interval(arguments[0])
		if not bool(interval_result.get("success", false)):
			return _failure(line_index + 1, String(interval_result.get("message", "Invalid tick-cycle duration.")))

		var cycle_name := _parse_name(arguments[1])
		if cycle_name.is_empty():
			return _failure(
				line_index + 1,
				"The second @tick_cycle() argument must be a non-empty double-quoted string."
			)

		cycle_names.append(cycle_name)
		cycle_declarations.append({
			"name": cycle_name,
			"interval": float(interval_result["interval"])
		})
		var end_line_index := int(parsed.get("end_line_index", line_index))
		for declaration_line in range(line_index, end_line_index + 1):
			output_lines[declaration_line] = ""
		line_index = end_line_index

	return {
		"success": true,
		"cycle_names": cycle_names,
		"cycle_declarations": cycle_declarations,
		"output": "\n".join(output_lines),
		"line": 0,
		"message": ""
	}


static func _find_unclosed_multiline_quote(line: String) -> String:
	var index := 0
	var quote := ""
	var escaped := false
	while index < line.length():
		var character := line[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			index += 1
			continue
		if character == "#":
			break
		if index + 2 < line.length():
			var triple := line.substr(index, 3)
			if triple == "\"\"\"" or triple == "'''":
				var closing := line.find(triple, index + 3)
				if closing < 0:
					return triple
				index = closing + 3
				continue
		if character == "\"" or character == "'":
			quote = character
		index += 1
	return ""


static func _parse_interval(argument: String) -> Dictionary:
	var token := argument.strip_edges().to_lower()
	var is_frequency := token.ends_with("hz")
	if is_frequency:
		token = token.trim_suffix("hz").strip_edges()

	var number_pattern := RegEx.new()
	number_pattern.compile("^(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?$")
	if number_pattern.search(token) == null:
		return {
			"success": false,
			"message": "@tick_cycle() duration must be a positive number of seconds or a frequency such as 20hz."
		}

	var value := token.to_float()
	if not is_finite(value) or value <= 0.0:
		return {
			"success": false,
			"message": "@tick_cycle() duration and frequency must be greater than zero."
		}

	var interval := 1.0 / value if is_frequency else value
	if not is_finite(interval) or interval <= 0.0:
		return {
			"success": false,
			"message": "@tick_cycle() produces an invalid tick interval."
		}
	return {"success": true, "interval": interval}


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

		if character == "#":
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
				return {
					"success": true,
					"arguments": _split_arguments(body),
					"end_line_index": source.left(cursor).count("\n")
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
	var name := String(parsed)
	var identifier := RegEx.new()
	identifier.compile("^[A-Za-z_][A-Za-z0-9_]*$")
	if identifier.search(name) == null:
		return ""
	return name


static func _failure(line: int, message: String) -> Dictionary:
	return {
		"success": false,
		"cycle_names": PackedStringArray(),
		"cycle_declarations": [],
		"line": line,
		"message": message
	}
