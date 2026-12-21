@tool
class_name GATEPPBigIntExpressionConverter
extends RefCounted

## Lowers a single BigInt arithmetic operation per source line.
## The first pass intentionally handles identifier and decimal BigInt-literal
## operands; ordinary int-only expressions are left unchanged.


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
				operators.append(index)

	# Avoid ambiguous overlapping rewrites such as a + b * c in this first pass.
	if operators.size() != 1:
		return {"changed": false, "output": line}

	var operator_index: int = operators[0]
	var left := _read_left_atom(line, operator_index)
	var right := _read_right_atom(line, operator_index + 1)
	if not bool(left.get("success", false)) or not bool(right.get("success", false)):
		return {"changed": false, "output": line}

	var left_text := String(left["text"])
	var right_text := String(right["text"])
	if not _is_bigint_operand(left_text, bigint_names) and not _is_bigint_operand(right_text, bigint_names):
		return {"changed": false, "output": line}

	var method := ""
	match line[operator_index]:
		"+": method = "add"
		"-": method = "subtract"
		"*": method = "multiply"
		"/": method = "divide"
		"%": method = "modulo"

	var replacement := "BigInt.%s(%s, %s)" % [method, left_text, right_text]
	var start := int(left["start"])
	var end := int(right["end"])
	var output := line.erase(start, end - start).insert(start, replacement)
	return {"changed": true, "output": output}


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
	return {"success": true, "start": start, "end": end, "text": text}


static func _read_right_atom(line: String, operand_start: int) -> Dictionary:
	var start := operand_start
	while start < line.length() and line[start] in [" ", "\t"]:
		start += 1
	var end := start
	while end < line.length() and _is_identifier_character(line[end]):
		end += 1
	if end == start:
		return {"success": false}
	var text := line.substr(start, end - start)
	if text[0].is_valid_int() and not text.ends_with("n"):
		return {"success": false}
	if end < line.length() and line[end] in [".", "[", "("]:
		return {"success": false}
	return {"success": true, "start": start, "end": end, "text": text}


static func _is_bigint_operand(text: String, bigint_names: Dictionary) -> bool:
	if text.ends_with("n"):
		return true
	return bigint_names.has(text)


static func _is_identifier_character(character: String) -> bool:
	return character.is_valid_identifier() or character.is_valid_int() or character == "_"
