@tool
class_name GATEPPBigIntExpressionParser
extends RefCounted

## Parses expressions with arithmetic/comparison precedence and postfix operands.
## Only expressions containing a known BigInt operand are rewritten.


static func convert_line(line: String, bigint_names: Dictionary) -> String:
	var expression_range := _find_expression_range(line)
	if expression_range.is_empty():
		return line

	var start := int(expression_range["start"])
	var end := int(expression_range["end"])
	var expression := line.substr(start, end - start)
	var tokens := _tokenize(expression)
	if tokens.is_empty():
		return line

	var parser := {"tokens": tokens, "index": 0}
	var parsed := _parse_expression(parser, 0, bigint_names)
	if not bool(parsed.get("success", false)) or int(parser["index"]) != tokens.size():
		return line

	var root: Dictionary = parsed["node"]
	if not bool(root.get("has_bigint", false)):
		return line
	return line.substr(0, start) + _render(root) + line.substr(end)


static func _find_expression_range(line: String) -> Dictionary:
	var comment_index := _find_comment_start(line)
	var effective_end := comment_index if comment_index >= 0 else line.length()
	var trimmed := line.substr(0, effective_end).strip_edges()
	if trimmed.is_empty():
		return {}

	var leading := line.length() - line.lstrip(" \t").length()
	var trimmed_line := line.substr(leading, effective_end - leading)
	for keyword in ["return ", "if ", "elif ", "while "]:
		if trimmed_line.begins_with(keyword):
			var start: int = leading + keyword.length()
			var end: int = effective_end
			while end > start and line[end - 1] in [" ", "\t", ":"]:
				end -= 1
			return {"start": start, "end": end}

	var quote := ""
	var escaped := false
	var depth := 0
	for index in range(leading, effective_end):
		var character := line[index]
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
			continue
		if character in ["(", "[", "{"]:
			depth += 1
		elif character in [")", "]", "}"]:
			depth -= 1
		elif character == "=" and depth == 0:
			var previous := line[index - 1] if index > 0 else ""
			var next := line[index + 1] if index + 1 < effective_end else ""
			if previous in ["=", "!", "<", ">", ":"] or next == "=":
				continue
			var start: int = index + 1
			while start < effective_end and line[start] in [" ", "\t"]:
				start += 1
			var end: int = effective_end
			while end > start and line[end - 1] in [" ", "\t"]:
				end -= 1
			return {"start": start, "end": end}
	return {}


static func _find_comment_start(line: String) -> int:
	var quote := ""
	var escaped := false
	for index in line.length():
		var character := line[index]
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
		elif character == "#":
			return index
	return -1


static func _tokenize(expression: String) -> Array:
	var tokens: Array = []
	var index := 0
	while index < expression.length():
		var character := expression[index]
		if character in [" ", "\t", "\r"]:
			index += 1
			continue

		if character in ["\"", "'"]:
			var quote := character
			var start := index
			index += 1
			var escaped := false
			var closed := false
			while index < expression.length():
				var current := expression[index]
				if escaped:
					escaped = false
				elif current == "\\":
					escaped = true
				elif current == quote:
					closed = true
					index += 1
					break
				index += 1
			if not closed:
				return []
			tokens.append({"kind": "atom", "text": expression.substr(start, index - start)})
			continue

		if character.is_valid_identifier() or character == "_":
			var start := index
			index += 1
			while index < expression.length() and (
				expression[index].is_valid_identifier()
				or expression[index].is_valid_int()
				or expression[index] == "_"
			):
				index += 1
			tokens.append({"kind": "atom", "text": expression.substr(start, index - start)})
			continue

		if character.is_valid_int():
			var start := index
			index += 1
			while index < expression.length() and (
				expression[index].is_valid_int() or expression[index] == "_"
			):
				index += 1
			if index < expression.length() and expression[index] == "n":
				index += 1
			tokens.append({"kind": "atom", "text": expression.substr(start, index - start)})
			continue

		var two_char := expression.substr(index, 2) if index + 1 < expression.length() else ""
		if two_char in ["<=", ">=", "==", "!="]:
			tokens.append({"kind": "operator", "text": two_char})
			index += 2
			continue
		if character in ["+", "-", "*", "/", "%", "<", ">"]:
			tokens.append({"kind": "operator", "text": character})
			index += 1
			continue
		if character in ["(", ")", "[", "]", ".", ","]:
			tokens.append({"kind": "punctuation", "text": character})
			index += 1
			continue
		return []
	return tokens


static func _parse_expression(parser: Dictionary, minimum_precedence: int, bigint_names: Dictionary) -> Dictionary:
	var prefix := _parse_prefix(parser, bigint_names)
	if not bool(prefix.get("success", false)):
		return prefix
	var left: Dictionary = prefix["node"]

	while int(parser["index"]) < parser["tokens"].size():
		var token: Dictionary = parser["tokens"][int(parser["index"])]
		if String(token["kind"]) != "operator":
			break
		var operator := String(token["text"])
		var precedence := _precedence(operator)
		if precedence < minimum_precedence:
			break
		parser["index"] = int(parser["index"]) + 1
		var right_result := _parse_expression(parser, precedence + 1, bigint_names)
		if not bool(right_result.get("success", false)):
			return right_result
		var right: Dictionary = right_result["node"]
		left = {
			"kind": "binary",
			"operator": operator,
			"left": left,
			"right": right,
			"has_bigint": bool(left.get("has_bigint", false)) or bool(right.get("has_bigint", false))
		}
	return {"success": true, "node": left}


static func _parse_prefix(parser: Dictionary, bigint_names: Dictionary) -> Dictionary:
	if int(parser["index"]) >= parser["tokens"].size():
		return {"success": false}
	var token: Dictionary = parser["tokens"][int(parser["index"])]
	var token_text := String(token["text"])
	if String(token["kind"]) == "operator" and token_text in ["+", "-"]:
		parser["index"] = int(parser["index"]) + 1
		var operand_result := _parse_expression(parser, 4, bigint_names)
		if not bool(operand_result.get("success", false)):
			return operand_result
		var operand: Dictionary = operand_result["node"]
		return {"success": true, "node": {
			"kind": "unary", "operator": token_text, "operand": operand,
			"has_bigint": bool(operand.get("has_bigint", false))
		}}

	var node: Dictionary
	if String(token["kind"]) == "punctuation" and token_text == "(":
		parser["index"] = int(parser["index"]) + 1
		var inner_result := _parse_expression(parser, 0, bigint_names)
		if not bool(inner_result.get("success", false)):
			return inner_result
		if int(parser["index"]) >= parser["tokens"].size():
			return {"success": false}
		var closing: Dictionary = parser["tokens"][int(parser["index"])]
		if String(closing["text"]) != ")":
			return {"success": false}
		parser["index"] = int(parser["index"]) + 1
		var inner: Dictionary = inner_result["node"]
		node = {"kind": "group", "inner": inner, "has_bigint": bool(inner.get("has_bigint", false))}
	elif String(token["kind"]) == "atom":
		parser["index"] = int(parser["index"]) + 1
		node = {
			"kind": "atom", "text": token_text,
			"has_bigint": token_text.ends_with("n") or bigint_names.has(token_text)
		}
	else:
		return {"success": false}

	return _parse_postfix(parser, node, bigint_names)


static func _parse_postfix(parser: Dictionary, base: Dictionary, bigint_names: Dictionary) -> Dictionary:
	var node := base
	while int(parser["index"]) < parser["tokens"].size():
		var token: Dictionary = parser["tokens"][int(parser["index"])]
		var punctuation := String(token["text"])
		if String(token["kind"]) != "punctuation":
			break

		if punctuation == ".":
			parser["index"] = int(parser["index"]) + 1
			if int(parser["index"]) >= parser["tokens"].size():
				return {"success": false}
			var member: Dictionary = parser["tokens"][int(parser["index"])]
			if String(member["kind"]) != "atom":
				return {"success": false}
			parser["index"] = int(parser["index"]) + 1
			node = {
				"kind": "member", "base": node, "name": String(member["text"]),
				"has_bigint": bool(node.get("has_bigint", false)) or bigint_names.has(String(member["text"]))
			}
			continue

		if punctuation == "[":
			parser["index"] = int(parser["index"]) + 1
			var index_result := _parse_expression(parser, 0, bigint_names)
			if not bool(index_result.get("success", false)):
				return index_result
			if int(parser["index"]) >= parser["tokens"].size() or String(parser["tokens"][int(parser["index"])]["text"]) != "]":
				return {"success": false}
			parser["index"] = int(parser["index"]) + 1
			var index_node: Dictionary = index_result["node"]
			node = {
				"kind": "index", "base": node, "index": index_node,
				"has_bigint": bool(node.get("has_bigint", false))
			}
			continue

		if punctuation == "(":
			parser["index"] = int(parser["index"]) + 1
			var arguments: Array = []
			if int(parser["index"]) < parser["tokens"].size() and String(parser["tokens"][int(parser["index"])]["text"]) != ")":
				while true:
					var argument_result := _parse_expression(parser, 0, bigint_names)
					if not bool(argument_result.get("success", false)):
						return argument_result
					arguments.append(argument_result["node"])
					if int(parser["index"]) >= parser["tokens"].size():
						return {"success": false}
					var separator := String(parser["tokens"][int(parser["index"])]["text"])
					if separator == ")":
						break
					if separator != ",":
						return {"success": false}
					parser["index"] = int(parser["index"]) + 1
			if int(parser["index"]) >= parser["tokens"].size() or String(parser["tokens"][int(parser["index"])]["text"]) != ")":
				return {"success": false}
			parser["index"] = int(parser["index"]) + 1
			var callable_name := _callable_name(node)
			var call_is_bigint := bigint_names.has(callable_name)
			node = {
				"kind": "call", "callee": node, "arguments": arguments,
				"has_bigint": call_is_bigint
			}
			continue
		break
	return {"success": true, "node": node}


static func _callable_name(node: Dictionary) -> String:
	if String(node.get("kind", "")) == "atom":
		return String(node.get("text", ""))
	if String(node.get("kind", "")) == "member":
		return String(node.get("name", ""))
	return ""


static func _precedence(operator: String) -> int:
	match operator:
		"==", "!=", "<", ">", "<=", ">=":
			return 1
		"+", "-":
			return 2
		"*", "/", "%":
			return 3
	return -1


static func _render(node: Dictionary) -> String:
	match String(node["kind"]):
		"atom":
			return String(node["text"])
		"group":
			return "(" + _render(node["inner"]) + ")"
		"member":
			return _render(node["base"]) + "." + String(node["name"])
		"index":
			return _render(node["base"]) + "[" + _render(node["index"]) + "]"
		"call":
			var rendered_arguments: Array[String] = []
			for argument in node["arguments"]:
				rendered_arguments.append(_render(argument))
			return _render(node["callee"]) + "(" + ", ".join(rendered_arguments) + ")"
		"unary":
			var operand: Dictionary = node["operand"]
			var operator := String(node["operator"])
			if not bool(node.get("has_bigint", false)):
				return operator + _render(operand)
			if String(operand.get("kind", "")) == "atom" and String(operand.get("text", "")).ends_with("n"):
				return operator + _render(operand)
			if operator == "-":
				return "BigInt.negate(%s)" % _render(operand)
			return "BigInt.positive(%s)" % _render(operand)
		"binary":
			var left: Dictionary = node["left"]
			var right: Dictionary = node["right"]
			var left_text := _render(left)
			var right_text := _render(right)
			if not bool(node.get("has_bigint", false)):
				return "%s %s %s" % [left_text, node["operator"], right_text]
			match String(node["operator"]):
				"+": return "BigInt.add(%s, %s)" % [left_text, right_text]
				"-": return "BigInt.subtract(%s, %s)" % [left_text, right_text]
				"*": return "BigInt.multiply(%s, %s)" % [left_text, right_text]
				"/": return "BigInt.divide(%s, %s)" % [left_text, right_text]
				"%": return "BigInt.modulo(%s, %s)" % [left_text, right_text]
				"==": return "BigInt.equals(%s, %s)" % [left_text, right_text]
				"!=": return "not BigInt.equals(%s, %s)" % [left_text, right_text]
				"<": return "BigInt.compare(%s, %s) < 0" % [left_text, right_text]
				">": return "BigInt.compare(%s, %s) > 0" % [left_text, right_text]
				"<=": return "BigInt.compare(%s, %s) <= 0" % [left_text, right_text]
				">=": return "BigInt.compare(%s, %s) >= 0" % [left_text, right_text]
	return ""
