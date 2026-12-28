@tool
class_name GATEPPVectorNOperatorConverter
extends RefCounted

const IndexingConverter := preload("res://addons/gatepp/compiler/vector_n_indexing_converter.gd")
const ShorthandConverter := preload("res://addons/gatepp/compiler/vector_shorthand_converter.gd")


static func validate(source: String) -> Dictionary:
	var dimensions := _collect_vector_dimensions(source)
	if dimensions.is_empty():
		return {"success": true}
	var masked := ShorthandConverter._without_strings_and_comments(source)
	var pattern := RegEx.new()
	pattern.compile("\\b([A-Za-z_][A-Za-z0-9_]*)\\s*(?:\\+=|-=|\\*=|/=|%=|==|!=|<=|>=|<|>|\\+|-|\\*|/|%)\\s*([A-Za-z_][A-Za-z0-9_]*)")
	for line_index in range(masked.split("\n", true).size()):
		var line := String(masked.split("\n", true)[line_index])
		for matched in pattern.search_all(line):
			var left := matched.get_string(1)
			var right := matched.get_string(2)
			if not dimensions.has(left) or not dimensions.has(right):
				continue
			var left_dimension := int(dimensions[left])
			var right_dimension := int(dimensions[right])
			if left_dimension != right_dimension:
				return {
					"success": false,
					"line": line_index + 1,
					"message": "Vector dimension mismatch: %s has dimension %d, but %s has dimension %d." % [left, left_dimension, right, right_dimension]
				}
	return {"success": true}


static func _collect_vector_dimensions(source: String) -> Dictionary:
	var dimensions: Dictionary = {}
	var masked := ShorthandConverter._without_strings_and_comments(source)
	var pattern := RegEx.new()
	pattern.compile("\\b(?:var|let)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::\\s*VectorN[i]?\\s*)?(?::=|=)\\s*VectorN[i]?\\.new\\(\\s*([0-9]+)")
	for matched in pattern.search_all(masked):
		dimensions[matched.get_string(1)] = matched.get_string(2).to_int()
	var declaration_pattern := RegEx.new()
	declaration_pattern.compile("^\\s*(?:var|let)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::=|=)\\s*(.+)$")
	var changed := true
	while changed:
		changed = false
		for line_variant in masked.split("\n", true):
			var declaration := declaration_pattern.search(String(line_variant))
			if declaration == null or dimensions.has(declaration.get_string(1)):
				continue
			var expression := declaration.get_string(2)
			var identifier_pattern := RegEx.new()
			identifier_pattern.compile("[A-Za-z_][A-Za-z0-9_]*")
			for identifier_match in identifier_pattern.search_all(expression):
				var identifier := identifier_match.get_string()
				if dimensions.has(identifier):
					dimensions[declaration.get_string(1)] = dimensions[identifier]
					changed = true
					break
	return dimensions


static func convert(source: String) -> String:
	var vector_names := IndexingConverter._collect_vector_names(source)
	if vector_names.is_empty():
		return source
	var lines := source.split("\n", true)
	for line_index in range(lines.size()):
		lines[line_index] = _convert_line(String(lines[line_index]), vector_names)
	return "\n".join(lines)


static func _convert_line(line: String, vector_names: Dictionary) -> String:
	var masked := ShorthandConverter._without_strings_and_comments(line)
	var replacements: Array[Dictionary] = []
	var unary_pattern := RegEx.new()
	unary_pattern.compile("(^|[=(:,\\[\\{]\\s*|\\breturn\\s*)-\\s*([A-Za-z_][A-Za-z0-9_]*)")
	for unary_match in unary_pattern.search_all(masked):
		var vector_name := unary_match.get_string(2)
		if not vector_names.has(vector_name):
			continue
		var operand_end := unary_match.get_end(2)
		var prefix := unary_match.get_string(1)
		replacements.append({
			"start": unary_match.get_start(),
			"end": operand_end,
			"text": prefix + vector_name + ".negated()"
		})
	var pattern := RegEx.new()
	pattern.compile("(?<![A-Za-z0-9_.])([A-Za-z_][A-Za-z0-9_]*|(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+))[ \\t]*(\\+=|-=|\\*=|/=|%=|===|!==|==|!=|<=|>=|<|>|\\+|-|\\*|/|%)[ \\t]*([A-Za-z_][A-Za-z0-9_]*|(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+))")
	for matched in pattern.search_all(masked):
		var left := matched.get_string(1)
		var operator := matched.get_string(2)
		var right := matched.get_string(3)
		var left_is_vector := vector_names.has(left)
		var right_is_vector := vector_names.has(right)
		if not left_is_vector and not right_is_vector:
			continue
		var replacement := ""
		var method := ""
		match operator:
			"+", "+=":
				method = "add"
			"-", "-=":
				method = "subtract"
			"*", "*=":
				method = "multiply"
			"/", "/=":
				method = "divide"
			"%", "%=":
				method = "remainder"
			"==":
				method = "is_equal_to"
			"!=":
				method = "is_not_equal_to"
			"<":
				method = "is_less_than"
			"<=":
				method = "is_less_than_or_equal"
			">":
				method = "is_greater_than"
			">=":
				method = "is_greater_than_or_equal"
			_:
				continue
		if operator.ends_with("=") and operator not in ["==", "!=", "<=", ">="]:
			if not left_is_vector:
				continue
			replacement = "%s = %s.%s(%s)" % [left, left, method, right]
		elif left_is_vector:
			if operator in ["*", "/"] and not right_is_vector:
				replacement = "%s.%s(%s)" % [left, method, right]
			elif operator == "%" and not right_is_vector:
				replacement = "%s.%s(%s)" % [left, method, right]
			elif right_is_vector:
				replacement = "%s.%s(%s)" % [left, method, right]
			else:
				continue
		elif right_is_vector and operator == "*":
			replacement = "%s.multiply(%s)" % [right, left]
		else:
			continue
		replacements.append({
			"start": matched.get_start(),
			"end": matched.get_end(),
			"text": replacement
		})
	replacements.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.start) > int(b.start)
	)
	var output := line
	for replacement in replacements:
		var start := int(replacement.start)
		var end := int(replacement.end)
		output = output.substr(0, start) + String(replacement.text) + output.substr(end)
	return output
