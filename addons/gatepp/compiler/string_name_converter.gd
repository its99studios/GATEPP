@tool
class_name GATEPPStringNameConverter
extends RefCounted


static var _method_argument_cache: Dictionary = {}


static func convert(source: String) -> String:
	var code := _without_strings_and_comments(source)
	var string_name_variables := _collect_string_name_variables(code)
	var replacements: Array[Dictionary] = []
	var receiver_types := _collect_receiver_types(code)
	_collect_api_argument_replacements(source, code, receiver_types, replacements)
	_collect_comparison_replacements(source, code, string_name_variables, replacements)
	return _apply_replacements(source, replacements)


static func _collect_api_argument_replacements(
	source: String,
	code: String,
	receiver_types: Dictionary,
	replacements: Array[Dictionary]
) -> void:
	var call_pattern := RegEx.create_from_string("\\b([A-Za-z_][A-Za-z0-9_]*)\\s*\\.\\s*([A-Za-z_][A-Za-z0-9_]*)\\s*\\(")
	for match in call_pattern.search_all(code):
		var receiver := match.get_string(1)
		var method_name := match.get_string(2)
		var opening := match.get_end() - 1
		var closing := _find_matching_closing(source, opening)
		if closing < 0:
			continue
		var receiver_type := String(receiver_types.get(receiver, receiver if ClassDB.class_exists(receiver) else ""))
		if receiver_type.is_empty() or not ClassDB.class_exists(receiver_type):
			continue
		var arguments := _split_arguments(source, opening + 1, closing)
		if arguments.is_empty():
			continue
		var string_name_arguments := _get_string_name_arguments(receiver_type, method_name)
		for argument_index in range(mini(arguments.size(), string_name_arguments.size())):
			if not bool(string_name_arguments[argument_index]):
				continue
			var argument: Dictionary = arguments[argument_index]
			var start := int(argument["start"])
			var end := int(argument["end"])
			if _is_string_literal(source, start, end):
				replacements.append({"start": start, "end": end, "text": "StringName(" + source.substr(start, end - start) + ")"})


static func _collect_receiver_types(code: String) -> Dictionary:
	var types: Dictionary = {}
	var patterns := [
		"\\b(?:var|let|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*([A-Za-z_][A-Za-z0-9_]*)",
		"\\b([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*([A-Za-z_][A-Za-z0-9_]*)",
		"(?m)^\\s*([A-Za-z_][A-Za-z0-9_]*)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*="
	]
	for pattern_index in range(patterns.size()):
		var regex := RegEx.create_from_string(patterns[pattern_index])
		for match in regex.search_all(code):
			var variable_name := match.get_string(1)
			var type_name := match.get_string(2) if pattern_index < 2 else match.get_string(1)
			if pattern_index == 2:
				variable_name = match.get_string(2)
			if ClassDB.class_exists(type_name):
				types[variable_name] = type_name
	return types


static func _get_string_name_arguments(class_name_value: String, method_name: String) -> Array:
	var cache_key := class_name_value + "." + method_name
	if _method_argument_cache.has(cache_key):
		return _method_argument_cache[cache_key]

	var signatures: Array = []
	for method in ClassDB.class_get_method_list(class_name_value, true):
		if String(method.get("name", "")) != method_name:
			continue
		var arguments: Array = method.get("args", [])
		var signature: Array[bool] = []
		for argument in arguments:
			signature.append(int(argument.get("type", TYPE_NIL)) == TYPE_STRING_NAME)
		signatures.append(signature)

	if signatures.is_empty():
		_method_argument_cache[cache_key] = []
		return []

	var maximum_count := 0
	for signature in signatures:
		maximum_count = maxi(maximum_count, signature.size())
	var result: Array = []
	for index in range(maximum_count):
		var is_string_name := true
		for signature in signatures:
			if index >= signature.size() or not bool(signature[index]):
				is_string_name = false
				break
		result.append(is_string_name)

	_method_argument_cache[cache_key] = result
	return result


static func _collect_comparison_replacements(
	source: String,
	code: String,
	string_name_variables: Dictionary,
	replacements: Array[Dictionary]
) -> void:
	var index := 0
	while index < code.length() - 1:
		var operator := code.substr(index, 2)
		if operator not in ["==", "!="] or (index > 0 and code[index - 1] == "=") or (index + 2 < code.length() and code[index + 2] == "="):
			index += 1
			continue

		var left_code_end := _skip_whitespace_backward(code, index - 1)
		var left_identifier := _read_identifier_backward(code, left_code_end)
		var right_code_start := _skip_whitespace_forward(code, index + 2)
		var right_source_start := _skip_whitespace_forward(source, index + 2)
		if not left_identifier.is_empty() and string_name_variables.has(left_identifier):
			var right_end := _read_string_literal_end(source, right_source_start)
			if right_end > right_source_start and not _touches_concatenation(source, right_source_start, right_end):
				replacements.append({"start": right_source_start, "end": right_end, "text": "StringName(" + source.substr(right_source_start, right_end - right_source_start) + ")"})
				index = right_end
				continue

		var right_identifier_end := _read_identifier_forward(code, right_code_start)
		var right_identifier := code.substr(right_code_start, right_identifier_end - right_code_start)
		if not right_identifier.is_empty() and string_name_variables.has(right_identifier):
			var left_source_end := _skip_whitespace_backward(source, index - 1)
			var left_string_start := _read_string_literal_start(source, left_source_end)
			if left_string_start >= 0 and not _touches_concatenation(source, left_string_start, left_source_end + 1):
				replacements.append({"start": left_string_start, "end": left_source_end + 1, "text": "StringName(" + source.substr(left_string_start, left_source_end + 1 - left_string_start) + ")"})
		index += 2


static func _touches_concatenation(source: String, start: int, end: int) -> bool:
	var before := _skip_whitespace_backward(source, start - 1)
	var after := _skip_whitespace_forward(source, end)
	return (before >= 0 and source[before] == "+") or (after < source.length() and source[after] == "+")


static func _collect_string_name_variables(code: String) -> Dictionary:
	var variables: Dictionary = {}
	var patterns := [
		"\\b(?:var|let|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*StringName\\b",
		"(?m)^\\s*StringName\\s+([A-Za-z_][A-Za-z0-9_]*)\\b",
		"\\b([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*StringName\\b"
	]
	for pattern in patterns:
		var regex := RegEx.create_from_string(pattern)
		for match in regex.search_all(code):
			variables[match.get_string(1)] = true
	return variables


static func _is_string_literal(source: String, start: int, end: int) -> bool:
	var left := start
	var right := end
	while left < right and source[left] in [" ", "\t", "\r", "\n"]:
		left += 1
	while right > left and source[right - 1] in [" ", "\t", "\r", "\n"]:
		right -= 1
	return right > left and source[left] in ["\"", "'"] and _read_string_literal_end(source, left) == right


static func _read_string_literal_start(source: String, end: int) -> int:
	if end < 0:
		return -1
	var index := end
	while index >= 0 and source[index] in [" ", "\t", "\r", "\n"]:
		index -= 1
	if index < 0 or source[index] not in ["\"", "'"]:
		return -1
	return _read_string_literal_start_from_closing(source, index)


static func _read_string_literal_start_from_closing(source: String, closing: int) -> int:
	var quote := source[closing]
	var index := closing - 1
	while index >= 0:
		if source[index] == quote and (index == 0 or source[index - 1] != "\\"):
			return index
		index -= 1
	return -1


static func _read_string_literal_end(source: String, start: int) -> int:
	if start < 0 or start >= source.length() or source[start] not in ["\"", "'"]:
		return -1
	var quote := source[start]
	var escaped := false
	for index in range(start + 1, source.length()):
		var character := source[index]
		if escaped:
			escaped = false
		elif character == "\\":
			escaped = true
		elif character == quote:
			return index + 1
	return -1


static func _skip_whitespace_backward(source: String, index: int) -> int:
	while index >= 0 and source[index] in [" ", "\t", "\r", "\n"]:
		index -= 1
	return index


static func _skip_whitespace_forward(source: String, index: int) -> int:
	while index < source.length() and source[index] in [" ", "\t", "\r", "\n"]:
		index += 1
	return index


static func _read_identifier_backward(source: String, end: int) -> String:
	if end < 0 or not _is_identifier_character(source[end]):
		return ""
	var start := end
	while start > 0 and _is_identifier_character(source[start - 1]):
		start -= 1
	return source.substr(start, end - start + 1)


static func _read_identifier_forward(source: String, start: int) -> int:
	var index := start
	while index < source.length() and _is_identifier_character(source[index]):
		index += 1
	return index


static func _is_identifier_character(character: String) -> bool:
	return character == "_" or character.is_valid_identifier() or character.is_valid_int()


static func _find_matching_closing(source: String, opening: int) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	var index := opening
	while index < source.length():
		var character := source[index]
		if in_comment:
			if character == "\n":
				in_comment = false
		elif not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
		elif character == "#":
			in_comment = true
		elif character in ["\"", "'"]:
			quote = character
		elif character == "(":
			depth += 1
		elif character == ")":
			depth -= 1
			if depth == 0:
				return index
		index += 1
	return -1

static func _split_arguments(source: String, start: int, end: int) -> Array:
	var arguments: Array = []
	var argument_start := start
	var round_depth := 0
	var square_depth := 0
	var brace_depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(start, end):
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
		elif character in ["\"", "'"]:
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
			arguments.append({"start": argument_start, "end": index})
			argument_start = index + 1
	if argument_start < end or not arguments.is_empty():
		arguments.append({"start": argument_start, "end": end})
	return arguments

static func _without_strings_and_comments(source: String) -> String:
	var output := ""
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(source.length()):
		var character := source[index]
		if in_comment:
			if character == "\n":
				in_comment = false
				output += "\n"
			else:
				output += " "
			continue
		if not quote.is_empty():
			output += " "
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			in_comment = true
			output += " "
		elif character in ["\"", "'"]:
			quote = character
			output += " "
		else:
			output += character
	return output


static func _apply_replacements(source: String, replacements: Array[Dictionary]) -> String:
	replacements.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["start"]) > int(b["start"])
	)
	var output := source
	for replacement in replacements:
		var start := int(replacement["start"])
		var end := int(replacement["end"])
		output = output.substr(0, start) + String(replacement["text"]) + output.substr(end)
	return output
