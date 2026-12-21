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

	var type_info := BigIntTypeResolver.resolve(source)
	var lines := source.split("\n", true)
	for index in range(lines.size()):
		var line := String(lines[index])
		var match_result := typed_declaration.search(line)
		if match_result == null:
			match_result = type_first_declaration.search(line)
		if match_result == null:
			continue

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

		if declared_type == "BigInt" and inferred_type in ["int", "float"]:
			return {
				"success": false,
				"line": index + 1,
				"message": "A BigInt declaration cannot be initialized with an int or float expression; use a BigInt literal ending in 'n' or a BigInt-valued expression."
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
		if character in ["\\\"", "'"]:
			quote = character
		elif character == "#":
			return value.substr(0, index)
	return value
