@tool
class_name GATEPPBigIntExpressionConverter
extends RefCounted

## Lowers BigInt expressions using a precedence-aware expression parser.
## Ordinary int-only expressions and strict equality are left unchanged.

const BigIntExpressionParser := preload("res://addons/gatepp/compiler/big_int_expression_parser.gd")


static func convert(source: String) -> String:
	var bigint_names := _bigint_variables(source)
	var lines := source.split("\n", true)
	for line_index in range(lines.size()):
		lines[line_index] = BigIntExpressionParser.convert_line(String(lines[line_index]), bigint_names)
	return "\n".join(lines)


static func _bigint_variables(source: String) -> Dictionary:
	var names := {}
	var declaration := RegEx.new()
	declaration.compile("^\\s*(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*BigInt\\b")
	var inferred_declaration := RegEx.new()
	inferred_declaration.compile("^\\s*(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::=|=)\\s*[+-]?[0-9][0-9_]*n\\b")
	var bigint_function := RegEx.new()
	bigint_function.compile("^\\s*func\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*\\([^)]*\\)\\s*->\\s*BigInt\\b")
	for line in source.split("\n", true):
		var line_text := String(line)
		var match_result := declaration.search(line_text)
		if match_result == null:
			match_result = inferred_declaration.search(line_text)
		if match_result != null:
			names[match_result.get_string(1)] = true
		var function_result := bigint_function.search(line_text)
		if function_result != null:
			names[function_result.get_string(1)] = true
	return names
