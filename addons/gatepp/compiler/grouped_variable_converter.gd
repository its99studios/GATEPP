@tool
class_name GATEPPGroupedVariableConverter
extends RefCounted


static func convert(source: String) -> Dictionary:
	var mask := _mask_strings_and_comments(source)
	var header_regex := RegEx.create_from_string(
		"(?m)^([ \\t]*)var[ \\t]+(?:(\"(?:\\\\.|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*')[ \\t]+)?([^()\\n]+?)\\("
	)
	var edits: Array[Dictionary] = []

	for match_ in header_regex.search_all(source):
		var var_position := match_.get_start() + match_.get_string(1).length()
		if mask.substr(var_position, 3) != "var":
			continue

		var opening := match_.get_end() - 1
		var closing := _find_matching_parenthesis(source, opening)
		if closing < 0:
			return _error(source, opening, "Grouped variable declaration is missing its closing ')'.")
		var type_name := match_.get_string(3).strip_edges()
		if not _is_type_expression(type_name):
			continue
		var prefix := _decode_prefix(match_.get_string(2))
		var entries := _split_top_level(source.substr(opening + 1, closing - opening - 1))
		var declarations: Array[String] = []
		var pending_names: Array[String] = []

		for entry in entries:
			var clean_entry := _without_comments(entry).strip_edges()
			if clean_entry.is_empty():
				continue
			var colon := _find_top_level_character(clean_entry, ":")
			var name := clean_entry.substr(0, colon if colon >= 0 else clean_entry.length()).strip_edges()
			if not _is_identifier(name):
				return _error(source, opening + 1, "Grouped variable declaration contains an invalid variable name: '%s'." % name)
			pending_names.append(name)

			if colon < 0:
				continue
			var value := clean_entry.substr(colon + 1).strip_edges()
			if value.is_empty():
				return _error(source, opening + 1, "Grouped variable declaration requires a value after ':'.")
			for pending_name in pending_names:
				declarations.append(_make_declaration(match_.get_string(1), prefix, pending_name, type_name, value))
			pending_names.clear()

		for pending_name in pending_names:
			declarations.append(_make_declaration(match_.get_string(1), prefix, pending_name, type_name, ""))

		if declarations.is_empty():
			return _error(source, opening + 1, "Grouped variable declaration must contain at least one variable.")

		edits.append({
			"start": match_.get_start(),
			"end": closing + 1,
			"text": "\n".join(declarations)
		})

	edits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.start) > int(b.start)
	)
	var output := source
	for edit in edits:
		output = output.substr(0, int(edit.start)) + String(edit.text) + output.substr(int(edit.end))

	return {"success": true, "output": output, "line": 0, "message": ""}


static func _make_declaration(
	indentation: String,
	prefix: String,
	variable_name: String,
	type_name: String,
	value: String
) -> String:
	var declaration := indentation + "var " + prefix + variable_name + ": " + type_name
	if not value.is_empty():
		declaration += " = " + value
	return declaration


static func _decode_prefix(literal: String) -> String:
	if literal.length() < 2:
		return ""
	return literal.substr(1, literal.length() - 2)


static func _find_matching_parenthesis(source: String, opening: int) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(opening, source.length()):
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


static func _split_top_level(value: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var start := 0
	var round_depth := 0
	var square_depth := 0
	var brace_depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(value.length()):
		var character := value[index]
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
			parts.append(value.substr(start, index - start))
			start = index + 1
	parts.append(value.substr(start))
	return parts


static func _find_top_level_character(value: String, wanted: String) -> int:
	var round_depth := 0
	var square_depth := 0
	var brace_depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(value.length()):
		var character := value[index]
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
		elif character == wanted and round_depth == 0 and square_depth == 0 and brace_depth == 0:
			return index
	return -1


static func _without_comments(value: String) -> String:
	var output := ""
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(value.length()):
		var character := value[index]
		if in_comment:
			if character == "\n":
				in_comment = false
				output += character
			else:
				output += " "
			continue
		if not quote.is_empty():
			output += character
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
		else:
			output += character
			if character == "\"" or character == "'":
				quote = character
	return output


static func _mask_strings_and_comments(source: String) -> String:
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
		elif character == "\"" or character == "'":
			quote = character
			output += " "
		else:
			output += character
	return output



static func _is_type_expression(value: String) -> bool:
	if value.is_empty():
		return false
	var depth := 0
	var expecting_identifier := true
	for index in range(value.length()):
		var character := value[index]
		if character in [" ", "\t"]:
			continue
		if _is_identifier_start(character):
			expecting_identifier = false
		elif character >= "0" and character <= "9":
			if expecting_identifier:
				return false
		elif character == ".":
			if expecting_identifier:
				return false
			expecting_identifier = true
		elif character == "[":
			if expecting_identifier:
				return false
			depth += 1
			expecting_identifier = true
		elif character == "]":
			if depth <= 0 or expecting_identifier:
				return false
			depth -= 1
			expecting_identifier = false
		elif character == ",":
			if depth <= 0 or expecting_identifier:
				return false
			expecting_identifier = true
		elif character == ":":
			if depth <= 0 or expecting_identifier:
				return false
			expecting_identifier = true
		elif character == "?":
			if expecting_identifier or index != value.length() - 1:
				return false
		else:
			return false
	return depth == 0 and not expecting_identifier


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
		"output": "",
		"line": source.substr(0, position).count("\n") + 1,
		"message": message
	}
