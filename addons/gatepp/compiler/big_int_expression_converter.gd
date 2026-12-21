@tool
class_name GATEPPBigIntExpressionConverter
extends RefCounted

## Lowers expressions only when the resolver can establish a BigInt operand type.

const BigIntExpressionParser := preload("res://addons/gatepp/compiler/big_int_expression_parser.gd")
const BigIntTypeResolver := preload("res://addons/gatepp/compiler/big_int_type_resolver.gd")


static func convert(source: String) -> String:
	var type_info := BigIntTypeResolver.resolve(source)
	var lines := source.split("\n", true)
	for line_index in range(lines.size()):
		lines[line_index] = BigIntExpressionParser.convert_line(String(lines[line_index]), type_info, line_index)
	return "\n".join(lines)
