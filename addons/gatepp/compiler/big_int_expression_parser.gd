@tool
class_name GATEPPBigIntExpressionParser
extends RefCounted

const BigIntTypeResolver := preload("res://addons/gatepp/compiler/big_int_type_resolver.gd")

## Parses expressions with arithmetic/comparison precedence and postfix operands.
## Only expressions containing a statically-resolved BigInt operand are rewritten.


static func convert_line(line: String, type_info: Dictionary, line_index: int = -1) -> String:
	if line_index >= 0 and line_index < type_info.get("line_variables", []).size():
		var scoped_info := type_info.duplicate()
		scoped_info["variables"] = type_info["line_variables"][line_index]
		if line_index < type_info.get("line_root_members", []).size():
			scoped_info["root_members"] = type_info["line_root_members"][line_index]
		if line_index < type_info.get("line_classes", []).size():
			scoped_info["current_class"] = type_info["line_classes"][line_index]
		scoped_info["current_line_index"] = line_index
		type_info = scoped_info
	var compound_output := _convert_compound_assignment(line, type_info)
	if not compound_output.is_empty():
		return compound_output
	var expression_range := _find_expression_range(line)
	if expression_range.is_empty():
		return line
	var start := int(expression_range["start"])
	var end := int(expression_range["end"])
	var expression := line.substr(start, end - start)
	var tokens := _tokenize(expression)
	if tokens.is_empty():
		return line
	var parser := {"tokens": tokens, "index": 0, "line_index": line_index}
	var parsed := _parse_expression(parser, 0, type_info)
	if not bool(parsed.get("success", false)) or int(parser["index"]) != tokens.size():
		return line
	var root: Dictionary = parsed["node"]
	if not bool(root.get("has_bigint", false)):
		return line
	return line.substr(0, start) + _render(root) + line.substr(end)


static func _convert_compound_assignment(line: String, type_info: Dictionary) -> String:
	var comment_index := _find_comment_start(line)
	var code_end := comment_index if comment_index >= 0 else line.length()
	var code := line.substr(0, code_end)
	var pattern := RegEx.new()
	pattern.compile("^([ \\t]*)([A-Za-z_][A-Za-z0-9_]*(?:(?:\\.[A-Za-z_][A-Za-z0-9_]*)|(?:\\[[^]]+\\]))*)[ \\t]*([+*/%-])=[ \\t]*(.+?)\\s*$")
	var matched := pattern.search(code)
	if matched == null:
		return ""
	var indentation := matched.get_string(1)
	var left_text := matched.get_string(2)
	var operator := matched.get_string(3)
	var right_text := matched.get_string(4)
	var tokens := _tokenize(left_text + " " + operator + " (" + right_text + ")")
	if tokens.is_empty():
		return ""
	var parser := {"tokens": tokens, "index": 0, "line_index": int(type_info.get("current_line_index", -1))}
	var parsed := _parse_expression(parser, 0, type_info)
	if not bool(parsed.get("success", false)) or int(parser["index"]) != tokens.size():
		return ""
	var root: Dictionary = parsed["node"]
	var left: Dictionary = root.get("left", {})
	if String(left.get("resolved_type", "")) != "BigInt" or not bool(root.get("bigint_operator", false)):
		return ""
	var comment := line.substr(comment_index) if comment_index >= 0 else ""
	var suffix := " " + comment if not comment.is_empty() else ""
	return indentation + left_text + " = " + _render(root) + suffix


static func _find_expression_range(line: String) -> Dictionary:
	var comment_index := _find_comment_start(line)
	var effective_end := comment_index if comment_index >= 0 else line.length()
	var trimmed := line.substr(0, effective_end).strip_edges()
	if trimmed.is_empty():
		return {}
	var leading := line.length() - line.lstrip(" \t").length()
	var trimmed_line := line.substr(leading, effective_end - leading)
	for keyword in ["return ", "if ", "elif ", "while ", "assert ", "match "]:
		if trimmed_line.begins_with(keyword):
			var start: int = leading + keyword.length()
			var end: int = effective_end
			while end > start and line[end - 1] in [" ", "\t", ":"]:
				end -= 1
			if keyword == "assert ":
				var comma_index := _find_top_level_comma(line.substr(start, end - start))
				if comma_index >= 0:
					end = start + comma_index
			return {"start": start, "end": end}
	if trimmed_line.begins_with("for "):
		var in_index := trimmed_line.find(" in ")
		if in_index >= 0:
			var start: int = leading + in_index + 4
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
		elif character in ["(", "[", "{"]:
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
	# Expression statements (for example, print(value + 1)) have no
	# assignment or control-flow keyword to identify their inner expression.
	# Parse the complete code portion; non-expression lines safely fail parsing.
	return {"start": leading, "end": effective_end}


static func _find_top_level_comma(expression: String) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	for index in expression.length():
		var character := expression[index]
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
		elif character in ["(", "[", "{"]:
			depth += 1
		elif character in [")", "]", "}"]:
			depth -= 1
		elif character == "," and depth == 0:
			return index
	return -1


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
		elif character in ["\"", "'"]:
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
			while index < expression.length() and (expression[index].is_valid_identifier() or expression[index].is_valid_int() or expression[index] == "_"):
				index += 1
			var identifier := expression.substr(start, index - start)
			if identifier in ["and", "or", "not", "is", "in"]:
				tokens.append({"kind": "operator", "text": identifier})
			else:
				tokens.append({"kind": "atom", "text": identifier})
			continue
		if character.is_valid_int():
			var start := index
			index += 1
			while index < expression.length() and (expression[index].is_valid_int() or expression[index] == "_"):
				index += 1
			var is_float := false
			if index + 1 < expression.length() and expression[index] == "." and expression[index + 1].is_valid_int():
				is_float = true
				index += 1
				while index < expression.length() and (expression[index].is_valid_int() or expression[index] == "_"):
					index += 1
			if not is_float and index < expression.length() and expression[index] == "n":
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


static func _parse_expression(parser: Dictionary, minimum_precedence: int, type_info: Dictionary) -> Dictionary:
	var prefix := _parse_prefix(parser, type_info)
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
		var right_result := _parse_expression(parser, precedence + 1, type_info)
		if not bool(right_result.get("success", false)):
			return right_result
		var right: Dictionary = right_result["node"]
		var left_type := String(left.get("resolved_type", ""))
		var right_type := String(right.get("resolved_type", ""))
		var bigint_operator := operator in ["+", "-", "*", "/", "%", "==", "!=", "<", ">", "<=", ">="] and left_type in ["BigInt", "int"] and right_type in ["BigInt", "int"] and (left_type == "BigInt" or right_type == "BigInt")
		var result_type := "bool" if operator in ["and", "or", "==", "!=", "<", ">", "<=", ">=", "is", "in"] else ("BigInt" if bigint_operator else ("int" if left_type == "int" and right_type == "int" else ""))
		left = {"kind": "binary", "operator": operator, "left": left, "right": right,
			"resolved_type": result_type,
			"bigint_operator": bigint_operator,
			"has_bigint": bool(left.get("has_bigint", false)) or bool(right.get("has_bigint", false))}
	return {"success": true, "node": left}


static func _parse_prefix(parser: Dictionary, type_info: Dictionary) -> Dictionary:
	if int(parser["index"]) >= parser["tokens"].size():
		return {"success": false}
	var token: Dictionary = parser["tokens"][int(parser["index"])]
	var token_text := String(token["text"])
	if String(token["kind"]) == "operator" and token_text in ["+", "-", "not"]:
		parser["index"] = int(parser["index"]) + 1
		var operand_precedence := 2 if token_text == "not" else 5
		var operand_result := _parse_expression(parser, operand_precedence, type_info)
		if not bool(operand_result.get("success", false)):
			return operand_result
		var operand: Dictionary = operand_result["node"]
		return {"success": true, "node": {"kind": "unary", "operator": token_text, "operand": operand,
			"resolved_type": "bool" if token_text == "not" else String(operand.get("resolved_type", "")),
			"has_bigint": bool(operand.get("has_bigint", false)),
			"bigint_operator": token_text != "not" and String(operand.get("resolved_type", "")) == "BigInt"}}
	var node: Dictionary
	if String(token["kind"]) == "punctuation" and token_text == "(":
		parser["index"] = int(parser["index"]) + 1
		var inner_result := _parse_expression(parser, 0, type_info)
		if not bool(inner_result.get("success", false)) or int(parser["index"]) >= parser["tokens"].size():
			return {"success": false}
		if String(parser["tokens"][int(parser["index"])]["text"]) != ")":
			return {"success": false}
		parser["index"] = int(parser["index"]) + 1
		var inner: Dictionary = inner_result["node"]
		node = {"kind": "group", "inner": inner, "resolved_type": String(inner.get("resolved_type", "")),
			"has_bigint": bool(inner.get("has_bigint", false))}
	elif String(token["kind"]) == "atom":
		parser["index"] = int(parser["index"]) + 1
		var resolved_type := String(type_info.get("variables", {}).get(token_text, ""))
		if resolved_type.is_empty() and not String(type_info.get("current_class", "")).is_empty():
			resolved_type = String(type_info.get("classes", {}).get(String(type_info["current_class"]), {}).get("members", {}).get(token_text, ""))
		var numeric_text := token_text.replace("_", "")
		if token_text.ends_with("n"):
			resolved_type = "BigInt"
		elif numeric_text.is_valid_int():
			resolved_type = "int"
		elif numeric_text.is_valid_float():
			resolved_type = "float"
		node = {"kind": "atom", "text": token_text, "resolved_type": resolved_type, "has_bigint": resolved_type == "BigInt"}
	else:
		return {"success": false}
	return _parse_postfix(parser, node, type_info)


static func _parse_postfix(parser: Dictionary, base: Dictionary, type_info: Dictionary) -> Dictionary:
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
			var member_name := String(member["text"])
			var receiver_type := String(node.get("resolved_type", ""))
			var member_type := ""
			if String(node.get("kind", "")) == "atom" and String(node.get("text", "")) == "self":
				var line_index := int(parser.get("line_index", -1))
				var root_members: Dictionary = type_info.get("root_members", {})
				var line_root_members: Array = type_info.get("line_root_members", [])
				if line_index >= 0 and line_index < line_root_members.size():
					root_members = line_root_members[line_index]
				member_type = String(root_members.get(member_name, ""))
			elif type_info.get("classes", {}).has(receiver_type):
				member_type = String(type_info["classes"][receiver_type].get("members", {}).get(member_name, ""))
			node = {"kind": "member", "base": node, "name": member_name, "resolved_type": member_type,
				"has_bigint": member_type == "BigInt" or bool(node.get("has_bigint", false))}
			continue
		if punctuation == "[":
			parser["index"] = int(parser["index"]) + 1
			var index_result := _parse_expression(parser, 0, type_info)
			if not bool(index_result.get("success", false)) or int(parser["index"]) >= parser["tokens"].size():
				return {"success": false}
			if String(parser["tokens"][int(parser["index"])]["text"]) != "]":
				return {"success": false}
			parser["index"] = int(parser["index"]) + 1
			var index_node: Dictionary = index_result["node"]
			var collection_type := String(node.get("resolved_type", ""))
			var element_type := GATEPPBigIntTypeResolver.collection_element_type(collection_type)
			node = {"kind": "index", "base": node, "index": index_node, "resolved_type": element_type,
				"has_bigint": element_type == "BigInt" or bool(node.get("has_bigint", false)) or bool(index_node.get("has_bigint", false))}
			continue
		if punctuation == "(":
			parser["index"] = int(parser["index"]) + 1
			var arguments: Array = []
			if int(parser["index"]) < parser["tokens"].size() and String(parser["tokens"][int(parser["index"])]["text"]) != ")":
				while true:
					var argument_result := _parse_expression(parser, 0, type_info)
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
			var return_type := _call_return_type(node, type_info)
			var call_has_bigint := return_type == "BigInt" or bool(node.get("has_bigint", false))
			for argument in arguments:
				if bool(argument.get("has_bigint", false)):
					call_has_bigint = true
					break
			node = {"kind": "call", "callee": node, "arguments": arguments, "resolved_type": return_type,
				"has_bigint": call_has_bigint}
			continue
		break
	return {"success": true, "node": node}


static func _call_return_type(node: Dictionary, type_info: Dictionary) -> String:
	if String(node.get("kind", "")) == "atom":
		var function_name := String(node.get("text", ""))
		var function_info: Dictionary = type_info.get("functions", {}).get(function_name, {})
		if function_info.is_empty() and not String(type_info.get("current_class", "")).is_empty():
			function_info = type_info.get("classes", {}).get(String(type_info["current_class"]), {}).get("functions", {}).get(function_name, {})
		return String(function_info.get("return_type", ""))
	if String(node.get("kind", "")) == "member":
		var receiver: Dictionary = node.get("base", {})
		var receiver_name := String(receiver.get("text", ""))
		var method_name := String(node.get("name", ""))
		if String(receiver.get("kind", "")) == "atom" and receiver_name == "BigInt":
			if method_name in ["new", "from_string", "add", "subtract", "multiply", "divide", "modulo", "negate", "positive"]:
				return "BigInt"
			if method_name == "compare":
				return "int"
			if method_name in ["equals", "is_zero"]:
				return "bool"
			if method_name == "to_int":
				return "int"
			if method_name == "as_string":
				return "String"
		var receiver_type := String(receiver.get("resolved_type", ""))
		if String(receiver.get("kind", "")) == "atom" and receiver_name == "self":
			receiver_type = String(type_info.get("current_class", ""))
		if receiver_type == "BigInt":
			if method_name in ["new", "from_string", "add", "subtract", "multiply", "divide", "modulo", "negate", "positive"]:
				return "BigInt"
			if method_name in ["equals", "is_zero"]:
				return "bool"
			if method_name in ["compare", "to_int"]:
				return "int"
			if method_name == "as_string":
				return "String"
		if type_info.get("classes", {}).has(receiver_type):
			var function_info: Dictionary = type_info["classes"][receiver_type].get("functions", {}).get(method_name, {})
			return String(function_info.get("return_type", ""))
	return ""


static func _precedence(operator: String) -> int:
	match operator:
		"or": return 0
		"and": return 1
		"==", "!=", "<", ">", "<=", ">=", "is", "in": return 2
		"+", "-": return 3
		"*", "/", "%": return 4
	return -1


static func _render(node: Dictionary) -> String:
	match String(node["kind"]):
		"atom": return String(node["text"])
		"group": return "(" + _render(node["inner"]) + ")"
		"member": return _render(node["base"]) + "." + String(node["name"])
		"index": return _render(node["base"]) + "[" + _render(node["index"]) + "]"
		"call":
			var rendered_arguments: Array[String] = []
			for argument in node["arguments"]:
				rendered_arguments.append(_render(argument))
			return _render(node["callee"]) + "(" + ", ".join(rendered_arguments) + ")"
		"unary":
			var operand: Dictionary = node["operand"]
			var operator := String(node["operator"])
			if operator == "not":
				return "not " + _render(operand)
			if not bool(node.get("bigint_operator", false)):
				return operator + _render(operand)
			if String(operand.get("kind", "")) == "atom" and String(operand.get("text", "")).ends_with("n"):
				return operator + _render(operand)
			return ("BigInt.negate(%s)" if operator == "-" else "BigInt.positive(%s)") % _render(operand)
		"binary":
			var left_text := _render(node["left"])
			var right_text := _render(node["right"])
			if not bool(node.get("bigint_operator", false)):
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
