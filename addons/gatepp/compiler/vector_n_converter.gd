@tool
class_name GATEPPVectorNConverter
extends RefCounted

const ShorthandConverter := preload("res://addons/gatepp/compiler/vector_shorthand_converter.gd")


static func validate(source: String) -> Dictionary:
	var masked := ShorthandConverter._without_strings_and_comments(source)
	var pattern := RegEx.new()
	pattern.compile("\\b(VectorN|VectorNi)\\s*\\(")
	for match in pattern.search_all(masked):
		var opening := match.get_end() - 1
		while opening < source.length() and source[opening] in [" ", "\\t", "\\r", "\\n"]:
			opening += 1
		var closing := _find_matching_parenthesis(source, opening)
		if closing < 0:
			continue
		var body := source.substr(opening + 1, closing - opening - 1)
		var colon := _find_top_level_colon(body)
		if colon < 0:
			continue
		var dimension_text := body.substr(0, colon).strip_edges()
		if not dimension_text.is_valid_int():
			continue
		var dimension := dimension_text.to_int()
		var values := _split_top_level(body.substr(colon + 1))
		if values.size() == 1 and values[0].is_empty():
			values.clear()
		var line := source.substr(0, match.get_start()).count("\\n") + 1
		if dimension < 1:
			return {
				"success": false,
				"line": line,
				"message": "Vector dimension must be a positive integer."
			}
		var maximum := int(ProjectSettings.get_setting("gatepp/vectors/max_dimensions", 128))
		if dimension > maximum:
			return {
				"success": false,
				"line": line,
				"message": "Vector dimension %d exceeds the configured maximum of %d." % [dimension, maximum]
			}
		if dimension != values.size():
			return {
				"success": false,
				"line": line,
				"message": "Vector dimension is %d, but %d components were supplied." % [dimension, values.size()]
			}
	return {"success": true}


static func convert(source: String) -> String:
	var declared_types := ShorthandConverter._collect_declared_types(source)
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
		if character == "#":
			in_comment = true
			output += character
			cursor += 1
			continue
		if character in ["\"", "'"]:
			quote = character
			output += character
			cursor += 1
			continue
		if not _is_identifier_start(character):
			output += character
			cursor += 1
			continue

		var identifier_start := cursor
		while cursor < source.length() and _is_identifier_character(source[cursor]):
			cursor += 1
		var identifier := source.substr(identifier_start, cursor - identifier_start)
		var previous := source[identifier_start - 1] if identifier_start > 0 else ""
		var prefix := source.substr(0, identifier_start).strip_edges()
		if previous == "." or identifier not in ["VectorN", "VectorNi", "vecN", "vecNi", "nf", "ni", "n"] or prefix.ends_with("func") or prefix.ends_with("static func"):
			output += identifier
			continue

		var opening := cursor
		while opening < source.length() and source[opening] in [" ", "\t", "\r", "\n"]:
			opening += 1
		if opening >= source.length() or source[opening] != "(":
			output += identifier
			continue
		var closing := _find_matching_parenthesis(source, opening)
		if closing < 0:
			output += identifier
			continue
		var body := source.substr(opening + 1, closing - opening - 1)
		var is_explicit := identifier in ["VectorN", "VectorNi"]
		var is_integer := identifier in ["VectorNi", "vecNi", "ni"]
		var dimension := ""
		var values_text := body
		if is_explicit:
			var colon := _find_top_level_colon(body)
			if colon < 0:
				output += source.substr(identifier_start, closing - identifier_start + 1)
				cursor = closing + 1
				continue
			dimension = body.substr(0, colon).strip_edges()
			values_text = body.substr(colon + 1).strip_edges()
		else:
			var arguments := _split_top_level(body)
			if arguments.size() == 1 and arguments[0].strip_edges().is_empty():
				output += source.substr(identifier_start, closing - identifier_start + 1)
				cursor = closing + 1
				continue
			dimension = str(arguments.size())
			if identifier == "n":
				for argument in arguments:
					if ShorthandConverter._expression_is_float(argument.strip_edges(), declared_types):
						is_integer = false
						break
					is_integer = true
			values_text = ", ".join(arguments)
		var values := _split_top_level(values_text)
		if values.size() == 1 and values[0].strip_edges().is_empty():
			values.clear()
		var type_name := "VectorNi" if is_integer else "VectorN"
		output += "%s.new(%s, [%s])" % [type_name, dimension, ", ".join(values)]
		cursor = closing + 1
	return output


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
		elif character in ["\"", "'"]:
			quote = character
		elif character == "(":
			depth += 1
		elif character == ")":
			depth -= 1
			if depth == 0:
				return index
	return -1


static func _find_top_level_colon(source: String) -> int:
	var round_depth := 0
	var square_depth := 0
	var brace_depth := 0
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
		if character in ["\"", "'"]:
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
		elif character == ":" and round_depth == 0 and square_depth == 0 and brace_depth == 0:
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
		if character in ["\"", "'"]:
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
			parts.append(source.substr(start, index - start).strip_edges())
			start = index + 1
	parts.append(source.substr(start).strip_edges())
	return parts


static func _is_identifier_start(character: String) -> bool:
	return character == "_" or (character >= "a" and character <= "z") or (character >= "A" and character <= "Z")


static func _is_identifier_character(character: String) -> bool:
	return _is_identifier_start(character) or (character >= "0" and character <= "9")
