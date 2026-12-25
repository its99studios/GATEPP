@tool
class_name GATEPPFloatDivisionConverter
extends RefCounted

const BigIntTypeResolver := preload("res://addons/gatepp/compiler/big_int_type_resolver.gd")


static func convert(source: String) -> String:
	var type_info := BigIntTypeResolver.resolve(source)
	var lines := source.split("\n", true)
	for line_index in range(lines.size()):
		var line := String(lines[line_index])
		var variables: Dictionary = type_info.get("line_variables", [])[line_index]
		var current_class := String(type_info.get("line_classes", [])[line_index])
		var replacements: Array[Dictionary] = []
		var masked := _without_strings_and_comments(line)
		var pattern := RegEx.create_from_string("([A-Za-z_][A-Za-z0-9_]*)[ \\t]*/[ \\t]*([0-9]+)")
		for matched in pattern.search_all(masked):
			var start := matched.get_start()
			var end := matched.get_end()
			var before := masked[start - 1] if start > 0 else ""
			var after := masked[end] if end < masked.length() else ""
			if before == "." or _is_identifier_character(before):
				continue
			if after in [".", "_"] or _is_identifier_character(after):
				continue
			var following_operator := _skip_whitespace_forward(masked, end)
			if following_operator + 1 < masked.length() and masked.substr(following_operator, 2) == "**":
				continue

			var divisor_text := matched.get_string(2)
			if divisor_text.length() > 18:
				continue
			var divisor := divisor_text.to_int()
			if divisor <= 0 or (divisor & (divisor - 1)) != 0:
				continue

			var variable_name := matched.get_string(1)
			var variable_type := BigIntTypeResolver.infer_expression_type(
				variable_name,
				variables,
				type_info,
				current_class
			)
			if variable_type != "float":
				continue

			var reciprocal := String.num_scientific(1.0 / float(divisor), 17)
			replacements.append({
				"start": start,
				"end": end,
				"text": "(%s * %s)" % [variable_name, reciprocal]
			})

		replacements.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				return int(a["start"]) > int(b["start"])
		)
		for replacement in replacements:
			var start := int(replacement["start"])
			var end := int(replacement["end"])
			line = line.substr(0, start) + String(replacement["text"]) + line.substr(end)
		lines[line_index] = line
	return "\n".join(lines)


static func _without_strings_and_comments(source: String) -> String:
	var output := ""
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(source.length()):
		var character := source[index]
		if in_comment:
			output += " "
			continue
		if not quote.is_empty():
			output += " "
			if escaped:
				escaped = false
			elif character == "\\\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			in_comment = true
			output += " "
		elif character in ["\\\"", "'"]:
			quote = character
			output += " "
		else:
			output += character
	return output


static func _is_identifier_character(character: String) -> bool:
	return not character.is_empty() and (
		character == "_" or character.is_valid_identifier() or character.is_valid_int()
	)


static func _skip_whitespace_forward(source: String, index: int) -> int:
	while index < source.length() and source[index] in [" ", "\t", "\r"]:
		index += 1
	return index
