@tool
class_name GATEPPNodeReferenceShorthandConverter
extends RefCounted


static func convert(source: String) -> Dictionary:
	var edits: Array[Dictionary] = []
	var cursor := 0
	var quote := ""
	var escaped := false
	var in_comment := false

	while cursor < source.length():
		var character := source[cursor]
		if in_comment:
			if character == "\n":
				in_comment = false
			cursor += 1
			continue
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			cursor += 1
			continue
		if character == "#":
			in_comment = true
			cursor += 1
			continue
		if character == "\"" or character == "'":
			quote = character
			cursor += 1
			continue
		if character != "$":
			cursor += 1
			continue

		var opening := cursor + 1
		while opening < source.length() and source[opening] in [" ", "\t"]:
			opening += 1
		if opening >= source.length() or source[opening] != "(":
			cursor += 1
			continue

		var closing := _find_matching_parenthesis(source, opening)
		if closing < 0:
			return _error(source, cursor, "Unclosed Node Reference Shorthand; expected ')'.")
		var arguments := _split_top_level(source.substr(opening + 1, closing - opening - 1))
		if arguments.size() < 2 or arguments.size() > 3:
			return _error(source, cursor, "Node Reference Shorthand expects 2 or 3 arguments: $(variable, node_path, node_type).")

		var variable_name := arguments[0].strip_edges()
		var node_path := arguments[1].strip_edges()
		var node_type := arguments[2].strip_edges() if arguments.size() == 3 else ""
		if not _is_identifier(variable_name):
			return _error(source, cursor, "The first Node Reference Shorthand argument must be a variable name.")
		if node_path.is_empty():
			return _error(source, cursor, "The Node Reference Shorthand node path cannot be empty.")
		if arguments.size() == 3 and node_type.is_empty():
			return _error(source, cursor, "The Node Reference Shorthand node type cannot be empty.")

		var path_expression := node_path if node_path.begins_with("$") else "$" + node_path
		var declaration := "@onready var " + variable_name
		if node_type.is_empty():
			declaration += " := " + path_expression
		else:
			declaration += ": " + node_type + " = " + path_expression
		edits.append({
			"start": cursor,
			"end": closing + 1,
			"text": declaration
		})
		cursor = closing + 1

	edits.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.start) > int(b.start)
	)
	var output := source
	for edit in edits:
		output = output.substr(0, int(edit.start)) + String(edit.text) + output.substr(int(edit.end))
	return {"success": true, "output": output, "line": 0, "message": ""}


static func _find_matching_parenthesis(source: String, opening_index: int) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(opening_index, source.length()):
		var character := source[index]
		if in_comment:
			if character == "\n":
				in_comment = false
			continue
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			in_comment = true
		elif character == "\"" or character == "'":
			quote = character
		elif character == "(":
			depth += 1
		elif character == ")":
			depth -= 1
			if depth == 0:
				return index
	return -1


static func _split_top_level(source: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var start := 0
	var round_depth := 0
	var square_depth := 0
	var brace_depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(source.length()):
		var character := source[index]
		if in_comment:
			if character == "\n":
				in_comment = false
			continue
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			in_comment = true
		elif character == "\"" or character == "'":
			quote = character
		elif character == "(":
			round_depth += 1
		elif character == ")":
			round_depth -= 1
		elif character == "[":
			square_depth += 1
		elif character == "]":
			square_depth -= 1
		elif character == "{":
			brace_depth += 1
		elif character == "}":
			brace_depth -= 1
		elif character == "," and round_depth == 0 and square_depth == 0 and brace_depth == 0:
			parts.append(source.substr(start, index - start))
			start = index + 1
	parts.append(source.substr(start))
	return parts


static func _is_identifier(value: String) -> bool:
	if value.is_empty():
		return false
	var first := value[0]
	if not _is_identifier_start(first):
		return false
	for index in range(1, value.length()):
		var character := value[index]
		if not _is_identifier_start(character) and not (character >= "0" and character <= "9"):
			return false
	return true


static func _is_identifier_start(character: String) -> bool:
	return character == "_" or (character >= "a" and character <= "z") or (character >= "A" and character <= "Z")


static func _error(source: String, position: int, message: String) -> Dictionary:
	return {
		"success": false,
		"output": source,
		"line": source.substr(0, position).count("\n") + 1,
		"message": message
	}
