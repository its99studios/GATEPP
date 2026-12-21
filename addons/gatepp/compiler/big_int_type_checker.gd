@tool
class_name GATEPPBigIntTypeChecker
extends RefCounted

const BigIntTypeResolver := preload("res://addons/gatepp/compiler/big_int_type_resolver.gd")

## Validates known int/float/BigInt initializer mismatches before literal lowering.

static func check(source: String) -> Dictionary:
	var typed_declaration := RegEx.new()
	typed_declaration.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?(?:var|const)\\s+[A-Za-z_][A-Za-z0-9_]*\\s*:\\s*(BigInt|int)\\s*=\\s*(.+)$")
	var type_first_declaration := RegEx.new()
	type_first_declaration.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?(BigInt|int)\\s+[A-Za-z_][A-Za-z0-9_]*\\s*=\\s*(.+)$")

	var compound_assignment := RegEx.new()
	compound_assignment.compile("^\\s*(.+?)\\s*([+*/%-])=\\s*(.+)$")
	var assignment := RegEx.new()
	assignment.compile("^\\s*([A-Za-z_][A-Za-z0-9_]*(?:(?:\\.[A-Za-z_][A-Za-z0-9_]*)|(?:\\[[^]]+\\]))*)\\s*=(?!=)\\s*(.+)$")

	var type_info := BigIntTypeResolver.resolve(source)
	var lines := source.split("\n", true)
	for index in range(lines.size()):
		var line := String(lines[index])
		var match_result := typed_declaration.search(line)
		if match_result == null:
			match_result = type_first_declaration.search(line)
		if match_result == null:
			continue

		var compound_match := compound_assignment.search(line)
		if compound_match != null:
			var variables: Dictionary = type_info.get("variables", {})
			if index < type_info.get("line_variables", []).size():
				variables = type_info["line_variables"][index]
			var current_class := ""
			if index < type_info.get("line_classes", []).size():
				current_class = String(type_info["line_classes"][index])
			var left_type := BigIntTypeResolver.infer_expression_type(
				compound_match.get_string(1).strip_edges(),
				variables,
				type_info,
				current_class
			)
			var right_expression := _strip_comment(compound_match.get_string(3)).strip_edges()
			var right_type := BigIntTypeResolver.infer_expression_type(
				right_expression,
				variables,
				type_info,
				current_class
			)
			if left_type == "BigInt" and not right_type.is_empty() and right_type not in ["BigInt", "int"]:
				return {
					"success": false,
					"line": index + 1,
					"message": "BigInt compound assignments require a BigInt or int right-hand expression."
				}
			if left_type == "int" and right_type == "BigInt":
				return {
					"success": false,
					"line": index + 1,
					"message": "A BigInt expression cannot be assigned to an int variable through a compound assignment."
				}

		var assignment_match := assignment.search(line)
		if assignment_match != null:
			var variables: Dictionary = type_info.get("variables", {})
			if index < type_info.get("line_variables", []).size():
				variables = type_info["line_variables"][index]
			var current_class := ""
			if index < type_info.get("line_classes", []).size():
				current_class = String(type_info["line_classes"][index])
			var left_type := BigIntTypeResolver.infer_expression_type(
				assignment_match.get_string(1).strip_edges(),
				variables,
				type_info,
				current_class
			)
			var right_expression := _strip_comment(assignment_match.get_string(2)).strip_edges()
			var right_type := BigIntTypeResolver.infer_expression_type(
				right_expression,
				variables,
				type_info,
				current_class
			)
			if left_type == "BigInt" and not right_type.is_empty() and right_type != "BigInt":
				return {
					"success": false,
					"line": index + 1,
					"message": "A BigInt variable cannot be assigned an expression with a different type."
				}
			if left_type == "int" and right_type == "BigInt":
				return {
					"success": false,
					"line": index + 1,
					"message": "A BigInt expression cannot be assigned to an int variable."
				}

		var declared_type := match_result.get_string(1)
		var expression := _strip_comment(match_result.get_string(2)).strip_edges()
		var variables: Dictionary = type_info.get("variables", {})
		if index < type_info.get("line_variables", []).size():
			variables = type_info["line_variables"][index]
		var current_class := ""
		if index < type_info.get("line_classes", []).size():
			current_class = String(type_info["line_classes"][index])
		var inferred_type := BigIntTypeResolver.infer_expression_type(
			expression,
			variables,
			type_info,
			current_class
		)

		if declared_type == "BigInt" and not inferred_type.is_empty() and inferred_type != "BigInt":
			return {
				"success": false,
				"line": index + 1,
				"message": "A BigInt declaration must be initialized with a BigInt-valued expression; use the 'n' suffix for BigInt literals."
			}
		if declared_type == "int" and inferred_type == "BigInt":
			return {
				"success": false,
				"line": index + 1,
				"message": "A BigInt expression cannot initialize an int variable; use an ordinary integer expression instead."
			}

	return {"success": true, "output": source}


static func _strip_comment(value: String) -> String:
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
