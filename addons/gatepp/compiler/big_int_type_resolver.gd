@tool
class_name GATEPPBigIntTypeResolver
extends RefCounted

## Resolves BigInt types from declarations and straightforward assignments.
## Function-local declarations and parameters never leak into other scopes.
## Unknown or ambiguous expressions are deliberately left unresolved.

static func resolve(source: String) -> Dictionary:
	var lines := source.split("\n", true)
	var result := {
		"variables": {},
		"functions": {},
		"root_members": {},
		"classes": {},
		"line_variables": [],
		"line_root_members": [],
		"line_classes": []
	}

	var indentation_pattern := RegEx.new()
	indentation_pattern.compile("^[ \\t]*")
	var class_pattern := RegEx.new()
	class_pattern.compile("^\\s*class\\s+([A-Za-z_][A-Za-z0-9_]*)\\b.*:")
	var function_pattern := RegEx.new()
	function_pattern.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?func\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*\\((.*)\\)\\s*(?:->\\s*([A-Za-z_][A-Za-z0-9_]*(?:\\[[^]]+\\])?))?")
	var type_first_function_pattern := RegEx.new()
	type_first_function_pattern.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?func\\s+([A-Za-z_][A-Za-z0-9_]*(?:\\[[^]]+\\])?)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*\\((.*)\\)")
	var typed_variable_pattern := RegEx.new()
	typed_variable_pattern.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*([A-Za-z_][A-Za-z0-9_]*(?:\\[[^]]+\\])?)")
	var inferred_bigint_pattern := RegEx.new()
	inferred_bigint_pattern.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::=|=)\\s*([+-]?[0-9][0-9_]*n)\\b")
	var type_first_variable_pattern := RegEx.new()
	type_first_variable_pattern.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?([A-Za-z_][A-Za-z0-9_]*(?:\\[[^]]+\\])?)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?:=|$)")
	var assignment_pattern := RegEx.new()
	assignment_pattern.compile("^\\s*([A-Za-z_][A-Za-z0-9_]*)\\s*=\\s*(.*?)\\s*(?:#.*)?$")
	var inferred_declaration_pattern := RegEx.new()
	inferred_declaration_pattern.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::=|=)\\s*(.+)$")

	# Pass 1: collect only script-level and class-level declarations.
	var current_class := ""
	var class_indent := -1
	var function_indent := -1
	for line_variant in lines:
		var line := String(line_variant)
		var trimmed := line.strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("#"):
			continue
		var indent_match := indentation_pattern.search(line)
		var indentation := indent_match.get_string().length() if indent_match != null else 0

		if function_indent >= 0 and indentation <= function_indent:
			function_indent = -1
		if not current_class.is_empty() and indentation <= class_indent:
			current_class = ""
			class_indent = -1

		var class_match := class_pattern.search(line)
		if class_match != null:
			current_class = class_match.get_string(1)
			class_indent = indentation
			result["classes"][current_class] = {"members": {}, "functions": {}}
			continue

		var function_name := ""
		var parameter_text := ""
		var return_type := ""
		var function_match := function_pattern.search(line)
		if function_match != null:
			function_name = function_match.get_string(1)
			parameter_text = function_match.get_string(2)
			return_type = function_match.get_string(3)
		else:
			var type_first_function_match := type_first_function_pattern.search(line)
			if type_first_function_match != null:
				return_type = type_first_function_match.get_string(1)
				function_name = type_first_function_match.get_string(2)
				parameter_text = type_first_function_match.get_string(3)

		if not function_name.is_empty():
			var function_info := {
				"return_type": return_type,
				"parameters": _parse_parameters(parameter_text)
			}
			if not current_class.is_empty():
				var class_info: Dictionary = result["classes"][current_class]
				class_info["functions"][function_name] = function_info
				result["classes"][current_class] = class_info
			else:
				result["functions"][function_name] = function_info
			function_indent = indentation
			continue

		# Ignore declarations nested inside a function: they are locals, not members.
		if function_indent >= 0:
			continue

		var member_name := ""
		var member_type := ""
		var typed_match := typed_variable_pattern.search(line)
		if typed_match != null:
			member_name = typed_match.get_string(1)
			member_type = typed_match.get_string(2)
		else:
			var inferred_match := inferred_bigint_pattern.search(line)
			if inferred_match != null:
				member_name = inferred_match.get_string(1)
				member_type = "BigInt"
			else:
				var type_first_match := type_first_variable_pattern.search(line)
				if type_first_match != null:
					var candidate_type := type_first_match.get_string(1)
					if _looks_like_type(candidate_type):
						member_name = type_first_match.get_string(2)
						member_type = candidate_type

		if member_name.is_empty():
			continue
		if not current_class.is_empty():
			var class_info: Dictionary = result["classes"][current_class]
			class_info["members"][member_name] = member_type
			result["classes"][current_class] = class_info
		else:
			result["variables"][member_name] = member_type
			result["root_members"][member_name] = member_type

	# Pass 2: create a type environment for every source line.
	current_class = ""
	class_indent = -1
	function_indent = -1
	var current_parameters: Dictionary = {}
	var local_declared: Dictionary = {}
	var local_inferred: Dictionary = {}
	var global_inferred: Dictionary = {}
	var flow_frames: Array[Dictionary] = []

	for line_index in range(lines.size()):
		var line := String(lines[line_index])
		var trimmed := line.strip_edges()
		var indent_match := indentation_pattern.search(line)
		var indentation := indent_match.get_string().length() if indent_match != null else 0

		if function_indent >= 0 and indentation <= function_indent and not trimmed.is_empty():
			function_indent = -1
			current_parameters.clear()
			local_declared.clear()
			local_inferred.clear()
			flow_frames.clear()

		var is_branch_continuation := trimmed.begins_with("else") or trimmed.begins_with("elif ")
		while not flow_frames.is_empty():
			var frame: Dictionary = flow_frames[flow_frames.size() - 1]
			var frame_indent := int(frame["indent"])
			if indentation < frame_indent or (indentation == frame_indent and not is_branch_continuation):
				_clear_flow_frame(frame, local_inferred, global_inferred)
				flow_frames.pop_back()
			else:
				break
		if is_branch_continuation and not flow_frames.is_empty():
			var active_frame: Dictionary = flow_frames[flow_frames.size() - 1]
			if int(active_frame["indent"]) == indentation:
				_clear_flow_frame(active_frame, local_inferred, global_inferred)

		if not current_class.is_empty() and indentation <= class_indent:
			current_class = ""
			class_indent = -1

		var class_match := class_pattern.search(line)
		if class_match != null:
			current_class = class_match.get_string(1)
			class_indent = indentation

		var function_name := ""
		var function_match := function_pattern.search(line)
		if function_match != null:
			function_name = function_match.get_string(1)
		else:
			var type_first_function_match := type_first_function_pattern.search(line)
			if type_first_function_match != null:
				function_name = type_first_function_match.get_string(2)

		if not function_name.is_empty():
			function_indent = indentation
			local_declared.clear()
			local_inferred.clear()
			var function_info: Dictionary = {}
			if not current_class.is_empty():
				function_info = result["classes"].get(current_class, {}).get("functions", {}).get(function_name, {})
			else:
				function_info = result["functions"].get(function_name, {})
			current_parameters = function_info.get("parameters", {}).duplicate()

		if trimmed.begins_with("if ") or trimmed.begins_with("while ") or trimmed.begins_with("for ") or trimmed.begins_with("match "):
			flow_frames.append({
				"indent": indentation,
				"kind": "match" if trimmed.begins_with("match ") else "block",
				"local_modified": [],
				"global_modified": []
			})
		elif trimmed.ends_with(":") and not flow_frames.is_empty():
			var parent_frame: Dictionary = flow_frames[flow_frames.size() - 1]
			if String(parent_frame.get("kind", "")) == "match" and indentation > int(parent_frame["indent"]):
				flow_frames.append({
					"indent": indentation,
					"kind": "match_case",
					"local_modified": [],
					"global_modified": []
				})

		var visible_variables: Dictionary = result["variables"].duplicate()
		for key in global_inferred:
			visible_variables[key] = global_inferred[key]
		for key in local_declared:
			visible_variables[key] = local_declared[key]
		for key in local_inferred:
			visible_variables[key] = local_inferred[key]
		for key in current_parameters:
			visible_variables[key] = current_parameters[key]

		# Record class context separately so self.member resolves against the right class.
		var visible_members: Dictionary = result["root_members"]
		if not current_class.is_empty():
			visible_members = result["classes"].get(current_class, {}).get("members", {})
		result["line_variables"].append(visible_variables)
		result["line_root_members"].append(visible_members.duplicate())
		result["line_classes"].append(current_class)

		# Explicit and BigInt-literal declarations become visible from their declaration onward.
		if function_indent >= 0:
			var local_type := _declared_variable_type(line, typed_variable_pattern, inferred_bigint_pattern, type_first_variable_pattern)
			if not local_type.is_empty():
				var local_name := _declared_variable_name(line, typed_variable_pattern, inferred_bigint_pattern, type_first_variable_pattern)
				if not local_name.is_empty():
					local_declared[local_name] = local_type

		# Infer simple and compound initializer expressions after all declarations and signatures are known.
		var inferred_declaration_match := inferred_declaration_pattern.search(line)
		if inferred_declaration_match != null:
			var inferred_name := inferred_declaration_match.get_string(1)
			var inferred_expression := _strip_line_comment(inferred_declaration_match.get_string(2)).strip_edges()
			var inferred_type := _infer_expression_type(inferred_expression, visible_variables, result, current_class)
			if inferred_type in ["BigInt", "int", "float", "bool", "String"]:
				if function_indent >= 0:
					if not local_declared.has(inferred_name):
						local_inferred[inferred_name] = inferred_type
				elif not current_class.is_empty():
					var inferred_class_info: Dictionary = result["classes"][current_class]
					inferred_class_info["members"][inferred_name] = inferred_type
					result["classes"][current_class] = inferred_class_info
				elif not result["variables"].has(inferred_name):
					global_inferred[inferred_name] = inferred_type
					result["root_members"][inferred_name] = inferred_type

		var assignment_match := assignment_pattern.search(line)
		if assignment_match != null:
			var target := assignment_match.get_string(1)
			var rhs := _strip_line_comment(assignment_match.get_string(2)).strip_edges()
			var inferred_type := _infer_expression_type(rhs, visible_variables, result, current_class)
			if function_indent >= 0:
				if not local_declared.has(target):
					if inferred_type in ["BigInt", "int", "float", "bool", "String"]:
						local_inferred[target] = inferred_type
					else:
						local_inferred.erase(target)
					for frame_variant in flow_frames:
						var frame: Dictionary = frame_variant
						var modified: Array = frame["local_modified"]
						if not modified.has(target):
							modified.append(target)
			elif not result["variables"].has(target):
				if inferred_type in ["BigInt", "int", "float", "bool", "String"]:
					global_inferred[target] = inferred_type
				else:
					global_inferred.erase(target)
				for frame_variant in flow_frames:
					var frame: Dictionary = frame_variant
					var modified: Array = frame["global_modified"]
					if not modified.has(target):
						modified.append(target)

	return result


static func _strip_line_comment(value: String) -> String:
	var quote := ""
	var escaped := false
	for index in value.length():
		var character := value[index]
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
			return value.substr(0, index)
	return value

static func _clear_flow_frame(frame: Dictionary, local_inferred: Dictionary, global_inferred: Dictionary) -> void:
	for variable_name in frame.get("local_modified", []):
		local_inferred.erase(variable_name)
	for variable_name in frame.get("global_modified", []):
		global_inferred.erase(variable_name)


static func _looks_like_type(type_name: String) -> bool:
	if type_name in ["int", "float", "bool", "String", "Variant", "Array", "Dictionary", "BigInt"]:
		return true
	if type_name.contains("["):
		return true
	return not type_name.is_empty() and type_name[0].to_upper() == type_name[0]


static func _declared_variable_type(line: String, typed_pattern: RegEx, inferred_pattern: RegEx, type_first_pattern: RegEx) -> String:
	var typed_match := typed_pattern.search(line)
	if typed_match != null:
		return typed_match.get_string(2)
	var inferred_match := inferred_pattern.search(line)
	if inferred_match != null:
		return "BigInt"
	var type_first_match := type_first_pattern.search(line)
	if type_first_match != null:
		var candidate_type := type_first_match.get_string(1)
		if _looks_like_type(candidate_type):
			return candidate_type
	return ""


static func _declared_variable_name(line: String, typed_pattern: RegEx, inferred_pattern: RegEx, type_first_pattern: RegEx) -> String:
	var typed_match := typed_pattern.search(line)
	if typed_match != null:
		return typed_match.get_string(1)
	var inferred_match := inferred_pattern.search(line)
	if inferred_match != null:
		return inferred_match.get_string(1)
	var type_first_match := type_first_pattern.search(line)
	if type_first_match != null and _looks_like_type(type_first_match.get_string(1)):
		return type_first_match.get_string(2)
	return ""


static func _parse_parameters(parameter_text: String) -> Dictionary:
	var parameters := {}
	for parameter in _split_top_level(parameter_text, ","):
		var colon := _find_top_level_character(parameter, ":")
		if colon < 0:
			continue
		var name := parameter.substr(0, colon).strip_edges()
		var type_text := parameter.substr(colon + 1).strip_edges()
		var equals := _find_top_level_character(type_text, "=")
		if equals >= 0:
			type_text = type_text.substr(0, equals).strip_edges()
		if name.begins_with("vararg "):
			name = name.substr(7).strip_edges()
		if name.is_valid_identifier():
			parameters[name] = type_text
	return parameters


static func _split_top_level(value: String, separator: String) -> Array[String]:
	var parts: Array[String] = []
	var start := 0
	var depth := 0
	var quote := ""
	var escaped := false
	for index in value.length():
		var character := value[index]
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
		elif character == separator and depth == 0:
			parts.append(value.substr(start, index - start).strip_edges())
			start = index + 1
	parts.append(value.substr(start).strip_edges())
	return parts


static func _find_top_level_character(value: String, target: String) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	for index in value.length():
		var character := value[index]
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
		elif character == target and depth == 0:
			return index
	return -1


static func infer_expression_type(expression: String, variables: Dictionary, type_info: Dictionary, current_class: String = "") -> String:
	return _infer_expression_type(expression, variables, type_info, current_class)


static func _infer_expression_type(expression: String, variables: Dictionary, type_info: Dictionary, current_class: String = "") -> String:
	var value := expression.strip_edges()
	if value.is_empty():
		return ""
	if _is_fully_parenthesized(value):
		return _infer_expression_type(value.substr(1, value.length() - 2), variables, type_info, current_class)

	if value.begins_with("not "):
		return "bool"

	var binary := _find_binary_operator(value)
	if not binary.is_empty():
		var operator := String(binary["operator"])
		var operator_index := int(binary["index"])
		var left_type := _infer_expression_type(value.substr(0, operator_index), variables, type_info, current_class)
		var right_type := _infer_expression_type(value.substr(operator_index + operator.length()), variables, type_info, current_class)
		if operator in ["and", "or", "==", "!=", "<", ">", "<=", ">=", "is", "in"]:
			return "bool"
		if operator in ["+", "-", "*", "/", "%"]:
			if left_type == "BigInt" and right_type in ["BigInt", "int"]:
				return "BigInt"
			if right_type == "BigInt" and left_type in ["BigInt", "int"]:
				return "BigInt"
			if left_type == "int" and right_type == "int":
				return "int"
			if left_type in ["int", "float"] and right_type in ["int", "float"]:
				return "float"
			if (left_type == "BigInt" and right_type == "float") or (right_type == "BigInt" and left_type == "float"):
				return "float"
		return ""

	if value.begins_with("+") or value.begins_with("-"):
		var unary_type := _infer_expression_type(value.substr(1), variables, type_info, current_class)
		return unary_type if unary_type in ["BigInt", "int", "float"] else ""

	if value.ends_with("n"):
		var digits := value.substr(0, value.length() - 1).replace("_", "")
		if digits.is_valid_int():
			return "BigInt"
	var numeric_value := value.replace("_", "")
	if numeric_value.is_valid_int():
		return "int"
	if numeric_value.is_valid_float():
		return "float"
	if value in ["true", "false"]:
		return "bool"
	if value.begins_with("\"") or value.begins_with("'"):
		return "String"
	if value == "null":
		return ""
	if variables.has(value):
		return String(variables[value])
	if not current_class.is_empty():
		var active_class_info: Dictionary = type_info["classes"].get(current_class, {})
		var active_member_type := String(active_class_info.get("members", {}).get(value, ""))
		if not active_member_type.is_empty():
			return active_member_type

	var bigint_call := RegEx.new()
	bigint_call.compile("^BigInt\\\\.(new|from_string|add|subtract|multiply|divide|modulo|negate|positive)\\\\s*\\\\(.*\\\\)$")
	if bigint_call.search(value) != null:
		return "BigInt"
	var bigint_comparison := RegEx.new()
	bigint_comparison.compile("^BigInt\\\\.(compare|equals|is_zero|to_int|as_string)\\\\s*\\\\(.*\\\\)$")
	var bigint_comparison_match := bigint_comparison.search(value)
	if bigint_comparison_match != null:
		match bigint_comparison_match.get_string(1):
			"compare", "to_int": return "int"
			"equals", "is_zero": return "bool"
			"as_string": return "String"

	var call_match := RegEx.new()
	call_match.compile("^([A-Za-z_][A-Za-z0-9_]*)\\\\s*\\\\(.*\\\\)$")
	var matched := call_match.search(value)
	if matched != null:
		var function_info: Dictionary = type_info["functions"].get(matched.get_string(1), {})
		if function_info.is_empty() and not current_class.is_empty():
			function_info = type_info["classes"].get(current_class, {}).get("functions", {}).get(matched.get_string(1), {})
		return String(function_info.get("return_type", ""))

	var member_call := RegEx.new()
	member_call.compile("^([A-Za-z_][A-Za-z0-9_]*(?:\\\\.[A-Za-z_][A-Za-z0-9_]*)*|self)\\\\.([A-Za-z_][A-Za-z0-9_]*)\\\\s*\\\\(.*\\\\)$")
	matched = member_call.search(value)
	if matched != null:
		var receiver_path := matched.get_string(1)
		var receiver_type := String(variables.get(receiver_path, ""))
		if receiver_type.is_empty():
			receiver_type = _resolve_member_path_type(receiver_path, variables, type_info, current_class)
		var method_name := matched.get_string(2)
		if receiver_type == "BigInt":
			match method_name:
				"as_string": return "String"
				"to_int", "compare": return "int"
				"is_zero", "equals": return "bool"
				"add", "subtract", "multiply", "divide", "modulo", "negate", "positive", "new", "from_string": return "BigInt"
		var class_info: Dictionary = type_info["classes"].get(receiver_type, {})
		var method_info: Dictionary = class_info.get("functions", {}).get(method_name, {})
		return String(method_info.get("return_type", ""))

	var index_match := RegEx.new()
	index_match.compile("^(.+)\\\\s*\\\\[.*\\\\]$")
	matched = index_match.search(value)
	if matched != null:
		var collection_type := _infer_expression_type(
			matched.get_string(1).strip_edges(),
			variables,
			type_info,
			current_class
		)
		return collection_element_type(collection_type)

	return _resolve_member_path_type(value, variables, type_info, current_class)


static func _find_binary_operator(expression: String) -> Dictionary:
	var depth := 0
	var quote := ""
	var escaped := false
	var selected_operator := ""
	var selected_index := -1
	var selected_precedence := 100
	var index := 0
	while index < expression.length():
		var character := expression[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			index += 1
			continue
		if character in ["\"", "'"]:
			quote = character
			index += 1
			continue
		if character in ["(", "[", "{"]:
			depth += 1
			index += 1
			continue
		if character in [")", "]", "}"]:
			depth -= 1
			index += 1
			continue
		if depth > 0:
			index += 1
			continue

		var candidate := ""
		if index + 2 < expression.length() and expression.substr(index, 3) in ["===", "!=="]:
			index += 3
			continue
		if expression.substr(index, 3) == "and" and (index == 0 or not expression[index - 1].is_valid_identifier()) and (index + 3 >= expression.length() or not expression[index + 3].is_valid_identifier()):
			candidate = "and"
		elif expression.substr(index, 3) == "not" and (index == 0 or not expression[index - 1].is_valid_identifier()) and (index + 3 >= expression.length() or not expression[index + 3].is_valid_identifier()):
			index += 3
			continue
		elif expression.substr(index, 2) in ["or", "is", "in"] and (index == 0 or not expression[index - 1].is_valid_identifier()) and (index + 2 >= expression.length() or not expression[index + 2].is_valid_identifier()):
			candidate = expression.substr(index, 2)
		elif index + 1 < expression.length() and expression.substr(index, 2) in ["==", "!=", "<=", ">="]:
			candidate = expression.substr(index, 2)
		elif character in ["+", "-", "*", "/", "%", "<", ">"]:
			candidate = character
		if candidate.is_empty():
			index += 1
			continue
		if candidate in ["+", "-"]:
			var previous_index := index - 1
			while previous_index >= 0 and expression[previous_index] in [" ", "\t"]:
				previous_index -= 1
			var previous := expression[previous_index] if previous_index >= 0 else ""
			if previous_index < 0 or previous in ["(", "[", ",", "+", "-", "*", "/", "%", "<", ">", "="]:
				index += candidate.length()
				continue
		var precedence := 0 if candidate == "or" else (1 if candidate == "and" else (2 if candidate in ["==", "!=", "<", ">", "<=", ">=", "is", "in"] else (3 if candidate in ["+", "-"] else 4)))
		if precedence < selected_precedence or (precedence == selected_precedence and index > selected_index):
			selected_operator = candidate
			selected_index = index
			selected_precedence = precedence
		index += candidate.length()
	if selected_index < 0:
		return {}
	return {"operator": selected_operator, "index": selected_index}


static func _is_fully_parenthesized(expression: String) -> bool:
	if expression.length() < 2 or not expression.begins_with("(") or not expression.ends_with(")"):
		return false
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
		elif character == "(":
			depth += 1
		elif character == ")":
			depth -= 1
			if depth == 0 and index != expression.length() - 1:
				return false
	return depth == 0

static func _resolve_member_path_type(path: String, variables: Dictionary, type_info: Dictionary, current_class: String = "") -> String:
	if path == "self":
		return current_class
	var path_parts := path.split(".")
	if path_parts.size() < 2:
		return ""
	var receiver_name := String(path_parts[0])
	var receiver_type := ""
	if receiver_name == "self":
		receiver_type = current_class
	elif variables.has(receiver_name):
		receiver_type = String(variables[receiver_name])
	elif not current_class.is_empty():
		var active_class_info: Dictionary = type_info["classes"].get(current_class, {})
		receiver_type = String(active_class_info.get("members", {}).get(receiver_name, ""))
	if receiver_type.is_empty():
		return ""
	var member_type := ""
	for part_index in range(1, path_parts.size()):
		var class_info: Dictionary = type_info["classes"].get(receiver_type, {})
		member_type = String(class_info.get("members", {}).get(path_parts[part_index], ""))
		if member_type.is_empty():
			return ""
		receiver_type = member_type
	return member_type

static func collection_element_type(type_name: String) -> String:
	var open_bracket := type_name.find("[")
	var close_bracket := type_name.rfind("]")
	if open_bracket < 0 or close_bracket <= open_bracket:
		return ""
	var arguments := _split_top_level(type_name.substr(open_bracket + 1, close_bracket - open_bracket - 1), ",")
	if arguments.is_empty():
		return ""
	var container := type_name.substr(0, open_bracket).strip_edges()
	if container == "Array":
		return arguments[0]
	if container == "Dictionary" and arguments.size() >= 2:
		return arguments[1]
	return ""
