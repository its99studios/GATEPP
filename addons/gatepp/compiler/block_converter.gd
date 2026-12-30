@tool
class_name GATEPPBlockConverter
extends RefCounted


var _brace_stack: Array[bool] = []

var _in_string := false
var _string_delimiter := ""
var _escaped := false


func convert(source: String) -> String:
	_reset()

	var output := PackedStringArray()
	var lines := source.split("\n", true)

	for line in lines:
		output.append(_process_line(line))

	return "\n".join(output)


func _reset() -> void:
	_brace_stack.clear()

	_in_string = false
	_string_delimiter = ""
	_escaped = false


func _process_line(line: String) -> String:
	var braces := _scan_braces(line)

	if braces.is_empty():
		return line

	# Identify a block-opening brace.
	for position in braces:
		if line[position] != "{":
			continue

		if _is_block_opening(line, position):
			_brace_stack.append(true)

			return (
				line.left(position).strip_edges(false, true)
				+ ":"
				+ line.substr(position + 1)
			)

	# Identify a block-closing brace.
	var first_character := line.find("}")

	if first_character >= 0:
		var first_non_whitespace := line.length() - line.strip_edges(true, false).length()

		if first_character == first_non_whitespace:
			if not _brace_stack.is_empty() and _brace_stack.back():
				return _process_block_closing(line, first_character)

	# Track dictionary and other non-block braces.
	for position in braces:
		match line[position]:
			"{":
				_brace_stack.append(false)

			"}":
				if not _brace_stack.is_empty() and not _brace_stack.back():
					_brace_stack.pop_back()

	return line


func _process_block_closing(line: String, position: int) -> String:
	_brace_stack.pop_back()

	var prefix := line.left(position)
	var suffix := line.substr(position + 1).strip_edges()

	# Handle } else { and } elif condition {
	if suffix.ends_with("{"):
		var header := suffix.trim_suffix("{").strip_edges()

		if header == "else" or header.begins_with("elif "):
			_brace_stack.append(true)
			return prefix + header + ":"

	# Preserve trailing comments.
	if suffix.begins_with("#"):
		return prefix + suffix

	return prefix


func _is_block_opening(line: String, position: int) -> bool:
	if not _is_block_header(line.left(position)):
		return false

	var suffix := line.substr(position + 1).strip_edges()

	return suffix.is_empty() or suffix.begins_with("#")


func _is_block_header(line: String) -> bool:
	var header := line.strip_edges()
	var changed := true
	while changed:
		changed = false
		for modifier in ["public ", "private ", "pub ", "priv ", "static "]:
			if header.begins_with(modifier):
				header = header.substr(modifier.length()).strip_edges()
				changed = true
				break

	if header.is_empty():
		return false

	return (
		header.begins_with("func ")
		or header.begins_with("if ")
		or header.begins_with("elif ")
		or header == "else"
		or header.begins_with("for ")
		or header.begins_with("while ")
		or header.begins_with("match ")
		or header.begins_with("class ")
	)


func _scan_braces(line: String) -> PackedInt32Array:
	var braces := PackedInt32Array()
	var index := 0

	while index < line.length():
		var character := line[index]

		if _in_string:
			if _escaped:
				_escaped = false
				index += 1
				continue

			if character == "\\":
				_escaped = true
				index += 1
				continue

			if line.substr(index, _string_delimiter.length()) == _string_delimiter:
				index += _string_delimiter.length()
				_in_string = false
				_string_delimiter = ""
				continue

			index += 1
			continue

		if character == "#":
			break

		if character == "\"" or character == "'":
			var triple_delimiter := character.repeat(3)

			if line.substr(index, 3) == triple_delimiter:
				_string_delimiter = triple_delimiter
				index += 3
			else:
				_string_delimiter = character
				index += 1

			_in_string = true
			continue

		if character == "{" or character == "}":
			braces.append(index)

		index += 1

	return braces
