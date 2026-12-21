@tool
class_name GATEPPInferredVariableConverter
extends RefCounted


static var _declaration_regex: RegEx


static func convert(source: String) -> String:
	_ensure_regex()
	var lines := source.split("\n", true)

	for index in range(lines.size()):
		var line: String = lines[index]
		var match_result := _declaration_regex.search(line)
		if match_result == null:
			continue

		var indentation := match_result.get_string(1)
		var spacing := match_result.get_string(2)
		var variable_name := match_result.get_string(3)
		var expression_start := match_result.get_end()
		var expression := line.substr(expression_start)
		lines[index] = indentation + "var" + spacing + variable_name + " := " + expression

	return "\n".join(lines)


static func _ensure_regex() -> void:
	if _declaration_regex == null:
		_declaration_regex = RegEx.create_from_string(
			"^([ \\t]*)let([ \\t]+)([A-Za-z_][A-Za-z0-9_]*)[ \\t]*=[ \\t]*"
		)
