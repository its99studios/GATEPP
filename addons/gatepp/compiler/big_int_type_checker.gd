@tool
class_name GATEPPBigIntTypeChecker
extends RefCounted

const BigIntTypeResolver := preload("res://addons/gatepp/compiler/big_int_type_resolver.gd")

## Validates known int/float/BigInt initializer and assignment mismatches.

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
		var variables: Dictionary = type_info.get("variables", {})
		if index < type_info.get("line_variables", []).size():
			variables = type_info["line_variables"][index]
		var current_class := ""
		if index < type_info.get("line_classes", []).size():
			current_class = String(type_info["line_classes"][index])

		var compound_match := compound_assignment.search(line)
		if compound_match != null:
			var compound_result := _validate_assignment(
				compound_match.get_string(1),
				compound_match.get_string(3),
				variables,
				type_info,
				current_class,
				index + 1,
				true
			)
			if not bool(compound_result.get("success", false)):
				return compound_result

		var assignment_match := assignment.search(line)
		if assignment_match != null:
			var assignment_result := _validate_assignment(
				assignment_match.get_string(1),
				assignment_match.get_string(2),
				variables,
				type_info,
				current_class,
				index + 1,
				false
			)
			if not bool(assignment_result.get("success", false)):
				return assignment_result

		var declaration_match := typed_declaration.search(line)
		if declaration_match == null:
			declaration_match = type_first_declaration.search(line)
		if declaration_match == null:
			continue

		var declared_type := declaration_match.get_string(1)
		var initializer := _strip_comment(declaration_match.get_string(2)).strip_edges()
		var inferred_type := BigIntTypeResolver.infer_expression_type(
			initializer,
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


static func _validate_assignment(
	left_expression: String,
	right_expression: String,
	variables: Dictionary,
	type_info: Dictionary,
	current_class: String,
	line_number: int,
	compound: bool
) -> Dictionary:
	var left_type := BigIntTypeResolver.infer_expression_type(
		left_expression.strip_edges(),
		variables,
		type_info,
		current_class
	)
	if left_type not in ["BigInt", "int"]:
		return {"success": true}

	var right_type := BigIntTypeResolver.infer_expression_type(
		_strip_comment(right_expression).strip_edges(),
		variables,
		type_info,
		current_class
	)
	if right_type.is_empty():
		return {"success": true}

	if left_type == "BigInt" and right_type != "BigInt":
		if compound and right_type == "int":
			return {"success": true}
		return {
			"success": false,
			"line": line_number,
			"message": "A BigInt variable cannot be assigned an expression with a different type."
		}
	if left_type == "int" and right_type == "BigInt":
		return {
			"success": false,
			"line": line_number,
			"message": "A BigInt expression cannot be assigned to an int variable."
		}
	return {"success": true}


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
		if character in ["\\\"", "'"]:
			quote = character
		elif character == "#":
			return value.substr(0, index)
	return value
