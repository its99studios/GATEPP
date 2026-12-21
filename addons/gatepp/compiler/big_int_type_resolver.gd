@tool
class_name GATEPPBigIntTypeResolver
extends RefCounted

## Resolves explicit BigInt facts for variables, parameters, members and collections.
## Unknown types remain unresolved; assignments only infer a type from known BigInt values.

static func resolve(source: String) -> Dictionary:
	var lines := source.split("\n", true)
	var result := {
		"variables": {},
		"functions": {},
		"root_members": {},
		"classes": {},
		"line_variables": []
	}
	var current_class := ""
	var class_indent := -1
	var current_parameters: Dictionary = {}
	var function_indent := -1

	var typed_variable := RegEx.new()
	typed_variable.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*(.+?)(?:\\s*=.*)?$")
	var inferred_bigint := RegEx.new()
	inferred_bigint.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::=|=)\\s*([+-]?[0-9][0-9_]*n)\\b")
	var type_first_variable := RegEx.new()
	type_first_variable.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?([A-Za-z_][A-Za-z0-9_]*(?:\\[[^]]+\\])?)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?:=|$)")
	var function_pattern := RegEx.new()
	function_pattern.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?func\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*\\((.*)\\)\\s*(?:->\\s*([A-Za-z_][A-Za-z0-9_]*(?:\\[[^]]+\\])?))?")
	var class_pattern := RegEx.new()
	class_pattern.compile("^\\s*class\\s+([A-Za-z_][A-Za-z0-9_]*)\\b.*:")
	var indentation_pattern := RegEx.new()
	indentation_pattern.compile("^[ \\t]*")
	var assignment_pattern := RegEx.new()
	assignment_pattern.compile("^\\s*([A-Za-z_][A-Za-z0-9_]*)\\s*=\\s*(.*?)\\s*(?:#.*)?$")

	# First pass: collect declarations independent of their use order.
	for line_variant in lines:
		var line := String(line_variant)
		if line.strip_edges().is_empty() or line.strip_edges().begins_with("#"):
			continue
		var first_indent_match := indentation_pattern.search(line)
		var first_indent := first_indent_match.get_string().length() if first_indent_match != null else 0
		if not current_class.is_empty() and first_indent <= class_indent:
			current_class = ""
			class_indent = -1
		var class_match := class_pattern.search(line)
		if class_match != null:
			current_class = class_match.get_string(1)
			class_indent = first_indent
			result["classes"][current_class] = {"members": {}, "functions": {}}
			continue
		var typed_match := typed_variable.search(line)
		var inferred_match := inferred_bigint.search(line)
		var type_first_match := type_first_variable.search(line)
		var member_name := ""
		var member_type := ""
		if typed_match != null:
			member_name = typed_match.get_string(1)
			member_type = typed_match.get_string(2).strip_edges()
		elif inferred_match != null:
			member_name = inferred_match.get_string(1)
			member_type = "BigInt"
		elif type_first_match != null:
			var candidate_type := type_first_match.get_string(1)
			if _looks_like_type(candidate_type):
				member_name = type_first_match.get_string(2)
				member_type = candidate_type
		var function_match := function_pattern.search(line)
		if not current_class.is_empty():
			var class_info: Dictionary = result["classes"][current_class]
			if not member_name.is_empty():
				class_info["members"][member_name] = member_type
			if function_match != null:
				class_info["functions"][function_match.get_string(1)] = {
					"return_type": function_match.get_string(3),
					"parameters": _parse_parameters(function_match.get_string(2))
				}
			result["classes"][current_class] = class_info
		else:
			if not member_name.is_empty():
				result["variables"][member_name] = member_type
				result["root_members"][member_name] = member_type
			if function_match != null:
				result["functions"][function_match.get_string(1)] = {
					"return_type": function_match.get_string(3),
					"parameters": _parse_parameters(function_match.get_string(2))
				}

	# Second pass: track function-local parameters and straightforward inferred assignments.
	current_class = ""
	class_indent = -1
	current_parameters = {}
	function_indent = -1
	var inferred_global_variables: Dictionary = {}
	var inferred_local_variables: Dictionary = {}
	for line_index in range(lines.size()):
		var line := String(lines[line_index])
		var trimmed := line.strip_edges()
		var indent_match := indentation_pattern.search(line)
		var indentation := indent_match.get_string().length() if indent_match != null else 0
		if not current_class.is_empty() and indentation <= class_indent and not trimmed.begins_with("class "):
			current_class = ""
			class_indent = -1
		if function_indent >= 0 and indentation <= function_indent and not trimmed.is_empty():
			current_parameters.clear()
			inferred_local_variables.clear()
			function_indent = -1
		var class_match := class_pattern.search(line)
		if class_match != null:
			current_class = class_match.get_string(1)
			class_indent = indentation
		var function_match := function_pattern.search(line)
		if function_match != null:
			function_indent = indentation
			inferred_local_variables.clear()
			var function_info: Dictionary = {}
			if not current_class.is_empty():
				function_info = result["classes"][current_class]["functions"].get(function_match.get_string(1), {})
			else:
				function_info = result["functions"].get(function_match.get_string(1), {})
			current_parameters = function_info.get("parameters", {}).duplicate()
		var visible_variables: Dictionary = result["variables"].duplicate()
		for key in inferred_global_variables:
			visible_variables[key] = inferred_global_variables[key]
		for key in inferred_local_variables:
			visible_variables[key] = inferred_local_variables[key]
		for key in current_parameters:
			visible_variables[key] = current_parameters[key]
		result["line_variables"].append(visible_variables)

		var assignment_match := assignment_pattern.search(line)
		if assignment_match != null:
			var target := assignment_match.get_string(1)
			var rhs := assignment_match.get_string(2).strip_edges()
			var inferred_type := _infer_expression_type(rhs, visible_variables, result)
			if inferred_type == "BigInt":
				if function_indent >= 0:
					inferred_local_variables[target] = "BigInt"
				else:
					inferred_global_variables[target] = "BigInt"

	return result


static func _looks_like_type(type_name: String) -> bool:
	if type_name in ["int", "float", "bool", "String", "Variant", "Array", "Dictionary", "BigInt"]:
		return true
	if type_name.contains("["):
		return true
	return not type_name.is_empty() and type_name[0].to_upper() == type_name[0]


static func _parse_parameters(parameter_text: String) -> Dictionary:
	var parameters := {}
	for parameter_variant in parameter_text.split(","):
		var parameter := String(parameter_variant).strip_edges()
		var colon := parameter.find(":")
		if colon < 0:
			continue
		var name := parameter.substr(0, colon).strip_edges()
		var type_text := parameter.substr(colon + 1).strip_edges()
		if name.begins_with("vararg "):
			name = name.substr(7).strip_edges()
		var equals := type_text.find("=")
		if equals >= 0:
			type_text = type_text.substr(0, equals).strip_edges()
		if name.is_valid_identifier():
			parameters[name] = type_text
	return parameters


static func _infer_expression_type(expression: String, variables: Dictionary, type_info: Dictionary) -> String:
	var value := expression.strip_edges()
	if value.ends_with("n"):
		var digits := value.substr(0, value.length() - 1).replace("_", "")
		if digits.is_valid_int():
			return "BigInt"
	if value in ["null", "true", "false"]:
		return ""
	if variables.has(value):
		return String(variables[value])
	var call_match := RegEx.new()
	call_match.compile("^([A-Za-z_][A-Za-z0-9_]*)\\s*\\(.*\\)$")
	var matched := call_match.search(value)
	if matched != null:
		var function_info: Dictionary = type_info["functions"].get(matched.get_string(1), {})
		return String(function_info.get("return_type", ""))

	var member_call := RegEx.new()
	member_call.compile("^([A-Za-z_][A-Za-z0-9_]*)\\.([A-Za-z_][A-Za-z0-9_]*)\\s*\\(.*\\)$")
	matched = member_call.search(value)
	if matched != null:
		var receiver_type := String(variables.get(matched.get_string(1), ""))
		var class_info: Dictionary = type_info["classes"].get(receiver_type, {})
		var method_info: Dictionary = class_info.get("functions", {}).get(matched.get_string(2), {})
		return String(method_info.get("return_type", ""))

	var member_path := RegEx.new()
	member_path.compile("^([A-Za-z_][A-Za-z0-9_]*)\\.([A-Za-z_][A-Za-z0-9_]*)$")
	matched = member_path.search(value)
	if matched != null:
		var receiver_type := String(variables.get(matched.get_string(1), ""))
		var class_info: Dictionary = type_info["classes"].get(receiver_type, {})
		return String(class_info.get("members", {}).get(matched.get_string(2), ""))

	return ""


static func collection_element_type(type_name: String) -> String:
	var open_bracket := type_name.find("[")
	var close_bracket := type_name.rfind("]")
	if open_bracket < 0 or close_bracket <= open_bracket:
		return ""
	var arguments := type_name.substr(open_bracket + 1, close_bracket - open_bracket - 1).split(",")
	if arguments.is_empty():
		return ""
	var container := type_name.substr(0, open_bracket).strip_edges()
	if container == "Array":
		return String(arguments[0]).strip_edges()
	if container == "Dictionary" and arguments.size() >= 2:
		return String(arguments[1]).strip_edges()
	return ""
