@tool
class_name GATEPPBlockConverter
extends RefCounted

var _output := ""
var _indent_level := 0
var _in_string := false
var _string_delimiter := ""
var _in_comment := false
var _escaped := false
var _paren_depth := 0
var _bracket_depth := 0
var _brace_depth := 0
var _current_line := ""


func _reset() -> void:
	_output = ""
	_indent_level = 0
	_in_string = false
	_string_delimiter = ""
	_in_comment = false
	_escaped = false
	_paren_depth = 0
	_bracket_depth = 0
	_brace_depth = 0
	_current_line = ""


func _append(character: String) -> void:
	_output += character

	if _is_newline(character):
		_current_line = ""
	else:
		_current_line += character


func _append_indentation() -> void:
	_output += "\t".repeat(_indent_level)


func _is_quote(character: String) -> bool:
	return character == "\"" or character == "'"


func _is_newline(character: String) -> bool:
	return character == "\n" or character == "\r"

func convert(source: String) -> String:
	return _scan(source)

ffunc _process_character(source: String, index: int) -> int:
	var character := source[index]

	if _in_comment:
		_append(character)

		if _is_newline(character):
			_in_comment = false

		return 1

	if _in_string:
		if _escaped:
			_append(character)
			_escaped = false
			return 1

		if character == "\\":
			_append(character)
			_escaped = true
			return 1

		if source.substr(index, _string_delimiter.length()) == _string_delimiter:
			var delimiter_length := _string_delimiter.length()
			_append(_string_delimiter)
			_in_string = false
			_string_delimiter = ""
			return delimiter_length

		_append(character)
		return 1

	if _is_quote(character):
		_in_string = true

		if source.substr(index, 3) == character.repeat(3):
			_string_delimiter = character.repeat(3)
			_append(_string_delimiter)
			return 3

		_string_delimiter = character
		_append(character)
		return 1

	if character == "#":
		_in_comment = true
		_append(character)
		return 1

	_track_delimiter(character)
	_append(character)

	return 1

func _scan(source: String) -> String:
	_reset()

	var index := 0

	while index < source.length():
		index += _process_character(source, index)

	return _output

func _track_delimiter(character: String) -> void:
	match character:
		"(":
			_paren_depth += 1
		")":
			_paren_depth = maxi(0, _paren_depth - 1)
		"[":
			_bracket_depth += 1
		"]":
			_bracket_depth = maxi(0, _bracket_depth - 1)
		"{":
			_brace_depth += 1
		"}":
			_brace_depth = maxi(0, _brace_depth - 1)

func _is_block_header(line: String) -> bool:
	var header := line.strip_edges()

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

func _is_block_opening(character: String) -> bool:
	if character != "{":
		return false

	if _paren_depth != 0 or _bracket_depth != 0:
		return false

	return _is_block_header(_current_line)