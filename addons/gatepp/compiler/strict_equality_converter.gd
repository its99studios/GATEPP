@tool
class_name GATEPPStrictEqualityConverter
extends RefCounted


static func convert(source: String) -> String:
	var replacements: Array[Dictionary] = []
	var index := 0
	var quote := ""
	var escaped := false
	var in_comment := false

	while index < source.length():
		var character := source[index]

		if in_comment:
			if character == "\n":
				in_comment = false
			index += 1
			continue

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
			in_comment = true
			index += 1
			continue
		if character == "\"" or character == "'":
			quote = character
			index += 1
			continue

		var operator := ""
		if source.substr(index, 3) == "===":
			operator = "==="
		elif source.substr(index, 3) == "!==":
			operator = "!=="

		if operator.is_empty():
			index += 1
			continue

		var left := _read_left_operand(source, index)
		var right := _read_right_operand(source, index + 3)
		if not bool(left.get("success", false)) or not bool(right.get("success", false)):
			index += 3
			continue

		var left_start := int(left["start"])
		var right_end := int(right["end"])
		var left_text := source.substr(left_start, index - left_start).strip_edges()
		var right_text := source.substr(index + 3, right_end - index - 3).strip_edges()
		if left_text.is_empty() or right_text.is_empty():
			index += 3
			continue

		var expression := "is_same(%s, %s)" % [left_text, right_text]
		if operator == "!==":
			expression = "not " + expression

		replacements.append({
			"start": left_start,
			"end": right_end,
			"text": expression
		})
		index = right_end

	replacements.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["start"]) > int(b["start"])
	)

	var output := source
	for replacement in replacements:
		var start := int(replacement["start"])
		var length := int(replacement["end"]) - start
		output = output.erase(start, length).insert(start, String(replacement["text"]))

	return output


static func _read_left_operand(source: String, operator_start: int) -> Dictionary:
	var end := operator_start
	while end > 0 and source[end - 1] in [" ", "\t"]:
		end -= 1
	if end == 0:
		return {"success": false}

	var start := _read_atom_start(source, end)
	if start < 0:
		return {"success": false}
	return {"success": true, "start": start}


static func _read_right_operand(source: String, operand_start: int) -> Dictionary:
	var start := operand_start
	while start < source.length() and source[start] in [" ", "\t"]:
		start += 1
	if start >= source.length():
		return {"success": false}

	var end := _read_atom_end(source, start)
	if end < 0:
		return {"success": false}
	return {"success": true, "end": end}


static func _read_atom_start(source: String, end: int) -> int:
	var index := end - 1
	var character := source[index]

	if character in [")", "]", "}"]:
		var opening := _matching_opening(source, index)
		if opening < 0:
			return -1
		index = opening
		if character == ")":
			var before_call := index - 1
			while before_call >= 0 and source[before_call] in [" ", "\t"]:
				before_call -= 1
			if before_call >= 0 and _is_identifier_character(source[before_call]):
				index = _read_identifier_start(source, before_call)
	elif character == "\"" or character == "'":
		index = _read_string_start(source, index)
	elif _is_identifier_character(character):
		index = _read_identifier_start(source, index)
	elif character.is_valid_int() or character == ".":
		while index > 0 and (source[index - 1].is_valid_int() or source[index - 1] == "."):
			index -= 1
	else:
		return -1

	while true:
		var before := index - 1
		while before >= 0 and source[before] in [" ", "\t"]:
			before -= 1
		if before < 0 or source[before] != ".":
			break
		var member_end := before
		before -= 1
		if before < 0 or not _is_identifier_character(source[before]):
			break
		index = _read_identifier_start(source, before)
		if index >= member_end:
			break

	return index


static func _read_atom_end(source: String, start: int) -> int:
	var index := start
	var character := source[index]

	if character == "(" or character == "[" or character == "{":
		index = _matching_closing(source, index)
		if index < 0:
			return -1
		index += 1
	elif character == "\"" or character == "'":
		index = _read_string_end(source, index)
		if index < 0:
			return -1
		index += 1
	elif _is_identifier_character(character):
		while index < source.length() and _is_identifier_character(source[index]):
			index += 1
	elif character.is_valid_int() or character == ".":
		while index < source.length() and (source[index].is_valid_int() or source[index] == "."):
			index += 1
	else:
		return -1

	while index < source.length():
		var suffix_start := index
		while suffix_start < source.length() and source[suffix_start] in [" ", "\t"]:
			suffix_start += 1
		if suffix_start >= source.length():
			break

		var suffix_character := source[suffix_start]
		if suffix_character == "(" or suffix_character == "[":
			var closing := _matching_closing(source, suffix_start)
			if closing < 0:
				break
			index = closing + 1
		elif suffix_character == ".":
			var member_start := suffix_start + 1
			if member_start >= source.length() or not _is_identifier_character(source[member_start]):
				break
			index = member_start
			while index < source.length() and _is_identifier_character(source[index]):
				index += 1
		else:
			break

	return index


static func _matching_opening(source: String, closing_index: int) -> int:
	var closing := source[closing_index]
	var opening := "(" if closing == ")" else "[" if closing == "]" else "{"
	var depth := 0
	var index := closing_index
	while index >= 0:
		var character := source[index]
		if character == closing:
			depth += 1
		elif character == opening:
			depth -= 1
			if depth == 0:
				return index
		index -= 1
	return -1


static func _matching_closing(source: String, opening_index: int) -> int:
	var opening := source[opening_index]
	var closing := ")" if opening == "(" else "]" if opening == "[" else "}"
	var depth := 0
	var quote := ""
	var escaped := false
	var index := opening_index
	while index < source.length():
		var character := source[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
		elif character == "\"" or character == "'":
			quote = character
		elif character == opening:
			depth += 1
		elif character == closing:
			depth -= 1
			if depth == 0:
				return index
		index += 1
	return -1


static func _read_identifier_start(source: String, end: int) -> int:
	var index := end
	while index > 0 and _is_identifier_character(source[index]):
		index -= 1
	return index + 1


static func _is_identifier_character(character: String) -> bool:
	return character.is_valid_identifier() or character.is_valid_int() or character == "_"


static func _read_string_start(source: String, quote_index: int) -> int:
	var quote := source[quote_index]
	var index := quote_index - 1
	while index >= 0:
		if source[index] == quote and (index == 0 or source[index - 1] != "\\"):
			return index
		index -= 1
	return quote_index


static func _read_string_end(source: String, quote_index: int) -> int:
	var quote := source[quote_index]
	var index := quote_index + 1
	var escaped := false
	while index < source.length():
		var character := source[index]
		if escaped:
			escaped = false
		elif character == "\\":
			escaped = true
		elif character == quote:
			return index
		index += 1
	return -1
