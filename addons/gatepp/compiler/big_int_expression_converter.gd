@tool
class_name GATEPPBigIntExpressionConverter
extends RefCounted

## Lowers one simple BigInt arithmetic or comparison operation per source line.
## Ordinary int-only expressions and strict equality are left unchanged.


static func convert(source: String) -> String:
	var bigint_names := _bigint_variables(source)
	var lines := source.split("\n", true)
	for line_index in range(lines.size()):
		var line := String(lines[line_index])
		var result := _convert_line(line, bigint_names)
		if bool(result.get("changed", false)):
			lines[line_index] = String(result["output"])
	return "\n".join(lines)


static func _bigint_variables(source: String) -> Dictionary:
	var names := {}
	var declaration := RegEx.new()
	declaration.compile("^\\s*(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*BigInt\\b")
	var inferred_declaration := RegEx.new()
	inferred_declaration.compile("^\\s*(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::=|=)\\s*[+-]?[0-9][0-9_]*n\\b")
	for line in source.split("\n", true):
		var match_result := declaration.search(String(line))
		if match_result == null:
			match_result = inferred_declaration.search(String(line))
		if match_result != null:
			names[match_result.get_string(1)] = true
	return names


static func _convert_line(line: String, bigint_names: Dictionary) -> Dictionary:
	var operators := []
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in line.length():
		var character := line[index]
		if in_comment:
			break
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
		elif character in ["+", "-", "*", "/", "%"]:
			if _is_binary_operator(line, index):
				operators.append({"index": index, "length": 1, "text": character})
		elif character in ["<", ">", "=", "!"]:
			var comparison := _comparison_operator_at(line, index)
			if not comparison.is_empty():
				operators.append(comparison)

	# Avoid ambiguous overlapping rewrites until expression parsing handles precedence.
	if operators.size() != 1:
		return {"changed": false, "output": line}

	var operator: Dictionary = operators[0]
	var operator_index := int(operator["index"])
	var operator_length := int(operator["length"])
	var operator_text := String(operator["text"])
	var left := _read_left_atom(line, operator_index)
	var right := _read_right_atom(line, operator_index + operator_length)
	if not bool(left.get("success", false)) or not bool(right.get("success", false)):
		return {"changed": false, "output": line}

	var left_text := String(left["text"])
	var right_text := String(right["text"])
	if not _is_bigint_operand(left_text, bigint_names) and not _is_bigint_operand(right_text, bigint_names):
		return {"changed": false, "output": line}

	var replacement := ""
	match operator_text:
		"+":
			replacement = "BigInt.add(%s, %s)" % [left_text, right_text]
		"-":
			replacement = "BigInt.subtract(%s, %s)" % [left_text, right_text]
		"*":
			replacement = "BigInt.multiply(%s, %s)" % [left_text, right_text]
		"/":
			replacement = "BigInt.divide(%s, %s)" % [left_text, right_text]
		"%":
			replacement = "BigInt.modulo(%s, %s)" % [left_text, right_text]
		"==":
			replacement = "BigInt.equals(%s, %s)" % [left_text, right_text]
		"!=":
			replacement = "not BigInt.equals(%s, %s)" % [left_text, right_text]
		"<":
			replacement = "BigInt.compare(%s, %s) < 0" % [left_text, right_text]
		">":
			replacement = "BigInt.compare(%s, %s) > 0" % [left_text, right_text]
		"<=":
			replacement = "BigInt.compare(%s, %s) <= 0" % [left_text, right_text]
		">=":
			replacement = "BigInt.compare(%s, %s) >= 0" % [left_text, right_text]

	var start := int(left["start"])
	var end := int(right["end"])
	var output := line.erase(start, end - start).insert(start, replacement)
	return {"changed": true, "output": output}


static func _comparison_operator_at(line: String, index: int) -> Dictionary:
	var character := line[index]
	var previous := line[index - 1] if index > 0 else ""
	var next := line[index + 1] if index + 1 < line.length() else ""
	var after_next := line[index + 2] if index + 2 < line.length() else ""

	# Strict equality is handled by StrictEqualityConverter.
	if character == "=" and (next == "=" or previous == "="):
		if next == "=" and after_next == "=":
			return {}
		if previous == "=":
			return {}
	if character == "!" and next == "=":
		if after_next == "=" or previous == "!":
			return {}
	if character in ["<", ">"]:
		if next == character or previous == character:
			return {}
		if next == "=":
			if _is_binary_comparison(line, index, 2):
				return {"index": index, "length": 2, "text": character + "="}
			return {}
		if _is_binary_comparison(line, index, 1):
			return {"index": index, "length": 1, "text": character}
		return {}
	if character == "=" and next == "=" and after_next != "=":
		if _is_binary_comparison(line, index, 2):
			return {"index": index, "length": 2, "text": "=="}
	if character == "!" and next == "=" and after_next != "=":
		if _is_binary_comparison(line, index, 2):
			return {"index": index, "length": 2, "text": "!="}
	return {}


static func _is_binary_comparison(line: String, index: int, length: int) -> bool:
	var before := index - 1
	while before >= 0 and line[before] in [" ", "\t"]:
		before -= 1
	var after := index + length
	while after < line.length() and line[after] in [" ", "\t"]:
		after += 1
	if before < 0 or after >= line.length():
		return false
	if line[before] in ["=", "!", "<", ">", "+", "-", "*", "/", "%", "(", "[", "{", ",", ":"]:
		return false
	if line[after] in ["=", "!", "<", ">", "+", "-", "*", "/", "%"]:
		if not (line[after] in ["+", "-"] and _is_unary_sign(line, after)):
			return false
	return not _preceded_by_unary_keyword(line, before)


static func _is_unary_sign(line: String, index: int) -> bool:
	var previous := index - 1
	while previous >= 0 and line[previous] in [" ", "\t"]:
		previous -= 1
	if previous < 0:
		return true
	if line[previous] in ["(", "[", "{", ",", ":", "=", "+", "-", "*", "/", "%", "!", "<", ">"]:
		return true
	var end := previous + 1
	var start := previous
	while start >= 0 and _is_identifier_character(line[start]):
		start -= 1
	return line.substr(start + 1, end - start - 1) in [
		"return", "yield", "in", "is", "and", "or", "not"
	]


static func _is_binary_operator(line: String, index: int) -> bool:
	var before := index - 1
	var after := index + 1
	if before < 0 or after >= line.length():
		return false
	while before >= 0 and line[before] in [" ", "\\t"]:
		before -= 1
	if before < 0:
		return false
	if line[before] in ["+", "-", "*", "/", "%", "=", "!", "<", ">", "(", "[", "{", ",", ":"]:
		return false
	if line[after] in ["=", "+", "-", "*", "/", "%"]:
		return false
	if _preceded_by_unary_keyword(line, before):
		return false
	return true


static func _preceded_by_unary_keyword(line: String, before: int) -> bool:
	if not _is_identifier_character(line[before]):
		return false
	var start := before
	while start > 0 and _is_identifier_character(line[start - 1]):
		start -= 1
	var word := line.substr(start, before - start + 1)
	return word in ["return", "yield", "in", "is", "and", "or", "not"]


static func _read_left_atom(line: String, operator_index: int) -> Dictionary:
	var end := operator_index
	while end > 0 and line[end - 1] in [" ", "\t"]:
		end -= 1
	var start := end
	while start > 0 and _is_identifier_character(line[start - 1]):
		start -= 1
	if start == end:
		return {"success": false}
	var text := line.substr(start, end - start)
	if start > 0 and line[start - 1] == ".":
		return {"success": false}
	var is_numeric_literal := text.ends_with("n") or text.replace("_", "").is_valid_int()
	if start > 0 and line[start - 1] in ["+", "-"] and _is_unary_sign(line, start - 1):
		if not is_numeric_literal:
			return {"success": false}
		start -= 1
		text = line.substr(start, end - start)
	return {"success": true, "start": start, "end": end, "text": text}


static func _read_right_atom(line: String, operand_start: int) -> Dictionary:
	var start := operand_start
	while start < line.length() and line[start] in [" ", "\t"]:
		start += 1
	var digit_start := start
	if start < line.length() and line[start] in ["+", "-"] and _is_unary_sign(line, start):
		if start + 1 >= line.length() or not line[start + 1].is_valid_int():
			return {"success": false}
		digit_start += 1
	var end := digit_start
	while end < line.length() and _is_identifier_character(line[end]):
		end += 1
	if end == digit_start:
		return {"success": false}
	var text := line.substr(start, end - start)
	if end < line.length() and line[end] in [".", "[", "("]:
		return {"success": false}
	return {"success": true, "start": start, "end": end, "text": text}


static func _is_bigint_operand(text: String, bigint_names: Dictionary) -> bool:
	if text.ends_with("n"):
		return true
	return bigint_names.has(text)


static func _is_identifier_character(character: String) -> bool:
	return character.is_valid_identifier() or character.is_valid_int() or character == "_"
