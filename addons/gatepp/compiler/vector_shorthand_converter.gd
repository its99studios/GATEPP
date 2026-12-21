@tool
class_name GATEPPVectorShorthandConverter
extends RefCounted


static func convert(source: String) -> String:
	var declared_types := _collect_declared_types(source)
	var output := ""
	var cursor := 0
	var quote := ""
	var escaped := false
	var in_comment := false

	while cursor < source.length():
		var character := source[cursor]
		if in_comment:
			output += character
			if character == "\n":
				in_comment = false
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
			cursor += 1
			continue
		if character == "#" :
			in_comment = true
			output += character
			cursor += 1
			continue
		if character == "\"" or character == "'":
			quote = character
			output += character
			cursor += 1
			continue

		var shorthand := ""
		if character in ["f", "i", "v"]:
			var before := source.substr(0, cursor)
			var after := source.substr(cursor + 1)
			if (before.is_empty() or (not _is_identifier_character(before[before.length() - 1]) and before[before.length() - 1] != ".")) and not _is_function_declaration(before) and after.strip_edges().begins_with("("):
				shorthand = character

		if shorthand.is_empty():
			output += character
			cursor += 1
			continue

		var opening := cursor + 1
		while opening < source.length() and source[opening] in [" ", "\t", "\r", "\n"]:
			opening += 1
		if opening >= source.length() or source[opening] != "(":
			output += character
			cursor += 1
			continue
		var closing := _find_matching_parenthesis(source, opening)
		if closing < 0:
			output += character
			cursor += 1
			continue

		var arguments := _split_top_level(source.substr(opening + 1, closing - opening - 1))
		if arguments.size() < 2 or arguments.size() > 4:
			output += character
			cursor += 1
			continue

		var dimension := arguments.size()
		var is_float := shorthand == "f"
		if shorthand == "v":
			for argument in arguments:
				if _expression_is_float(argument.strip_edges(), declared_types):
					is_float = true
					break
		var vector_name := "Vector%d" % dimension
		if shorthand == "i" or (shorthand == "v" and not is_float):
			vector_name += "i"
		output += vector_name + "(" + source.substr(opening + 1, closing - opening - 1) + ")"
		cursor = closing + 1

	return output


static func _is_function_declaration(prefix: String) -> bool:
	var trimmed := prefix.strip_edges()
	return trimmed.ends_with("func") or trimmed.ends_with("static func")


static func _collect_declared_types(source: String) -> Dictionary:
	var types: Dictionary = {}
	var code := _without_strings_and_comments(source)
	var typed_declaration := RegEx.new()
	typed_declaration.compile("\\b(?:var|let)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*([A-Za-z_][A-Za-z0-9_]*)")
	for item in typed_declaration.search_all(code):
		types[item.get_string(1)] = item.get_string(2)

	var typed_parameter := RegEx.new()
	typed_parameter.compile("\\b([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*(float|int)\\b")
	for item in typed_parameter.search_all(code):
		types[item.get_string(1)] = item.get_string(2)

	var type_first := RegEx.new()
	type_first.compile("(?m)^\\s*(float|int)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*=")
	for item in type_first.search_all(code):
		types[item.get_string(2)] = item.get_string(1)

	var function_return := RegEx.new()
	function_return.compile("\\bfunc\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*\\([^)]*\\)\\s*->\\s*(float|int)\\b")
	for item in function_return.search_all(code):
		types["@function:" + item.get_string(1)] = item.get_string(2)

	var inferred_declaration := RegEx.new()
	inferred_declaration.compile("\\b(?:var|let)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::=|=)\\s*([^\\n#]+)")
	for item in inferred_declaration.search_all(code):
		var expression := item.get_string(2).strip_edges()
		if _expression_result_is_float(expression, types):
			types[item.get_string(1)] = "float"
		elif types.has(expression):
			types[item.get_string(1)] = types[expression]

	return types


static func _expression_result_is_float(expression: String, declared_types: Dictionary) -> bool:
	var value := expression.strip_edges()
	if value.begins_with("v(") or value.begins_with("f(") or value.begins_with("i("):
		return false
	if value.begins_with("Vector2(") or value.begins_with("Vector3(") or value.begins_with("Vector4("):
		return false
	if value.begins_with("Vector2i(") or value.begins_with("Vector3i(") or value.begins_with("Vector4i("):
		return false
	return _expression_is_float(value, declared_types)


static func _expression_is_float(expression: String, declared_types: Dictionary) -> bool:
	var code := _without_strings_and_comments(expression)
	if code.strip_edges().begins_with("float("):
		return true

	var float_literal := RegEx.new()
	float_literal.compile("(?:[0-9]+\\.[0-9]*|\\.[0-9]+|[0-9]+[eE][+-]?[0-9]+)")
	if float_literal.search(code) != null:
		return true

	var identifier_regex := RegEx.new()
	identifier_regex.compile("\\b[A-Za-z_][A-Za-z0-9_]*\\b")
	for item in identifier_regex.search_all(code):
		if declared_types.get(item.get_string(), "") == "float":
			return true

	var call_regex := RegEx.new()
	call_regex.compile("\\b([A-Za-z_][A-Za-z0-9_]*)\\s*\\(")
	for item in call_regex.search_all(code):
		if declared_types.get("@function:" + item.get_string(1), "") == "float":
			return true

	return false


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
				output += character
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
		if character == "#" :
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
		if character == "#" :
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


static func _is_identifier_character(character: String) -> bool:
	return character == "_" or (character >= "a" and character <= "z") or (character >= "A" and character <= "Z") or (character >= "0" and character <= "9")
