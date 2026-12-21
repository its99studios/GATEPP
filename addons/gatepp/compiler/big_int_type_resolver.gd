@tool
class_name GATEPPBigIntTypeResolver
extends RefCounted

## Collects only type facts that are explicit in the current source file.
## Unknown or externally-defined types remain unresolved.

static func resolve(source: String) -> Dictionary:
	var result := {
		"variables": {},
		"functions": {},
		"root_members": {},
		"classes": {}
	}
	var current_class := ""
	var class_indent := -1

	var variable_pattern := RegEx.new()
	variable_pattern.compile("^\\s*(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*([A-Za-z_][A-Za-z0-9_]*)\\b")
	var inferred_bigint_pattern := RegEx.new()
	inferred_bigint_pattern.compile("^\\s*(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::=|=)\\s*[+-]?[0-9][0-9_]*n\\b")
	var function_pattern := RegEx.new()
	function_pattern.compile("^\\s*func\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*\\([^)]*\\)\\s*->\\s*([A-Za-z_][A-Za-z0-9_]*)\\b")
	var class_pattern := RegEx.new()
	class_pattern.compile("^\\s*class\\s+([A-Za-z_][A-Za-z0-9_]*)\\b.*:")
	var indentation_pattern := RegEx.new()
	indentation_pattern.compile("^[ \\t]*")

	for line_variant in source.split("\n", true):
		var line := String(line_variant)
		var trimmed := line.strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("#"):
			continue
		var indentation_match := indentation_pattern.search(line)
		var indentation := indentation_match.get_string().length() if indentation_match != null else 0

		if not current_class.is_empty() and indentation <= class_indent:
			current_class = ""
			class_indent = -1

		var class_match := class_pattern.search(line)
		if class_match != null:
			current_class = class_match.get_string(1)
			class_indent = indentation
			result["classes"][current_class] = {"members": {}, "functions": {}}
			continue

		var variable_match := variable_pattern.search(line)
		var inferred_match := inferred_bigint_pattern.search(line)
		var function_match := function_pattern.search(line)

		if not current_class.is_empty():
			var class_info: Dictionary = result["classes"][current_class]
			if variable_match != null:
				class_info["members"][variable_match.get_string(1)] = variable_match.get_string(2)
			if inferred_match != null:
				class_info["members"][inferred_match.get_string(1)] = "BigInt"
			if function_match != null:
				class_info["functions"][function_match.get_string(1)] = function_match.get_string(2)
			result["classes"][current_class] = class_info
		else:
			if variable_match != null:
				result["variables"][variable_match.get_string(1)] = variable_match.get_string(2)
				result["root_members"][variable_match.get_string(1)] = variable_match.get_string(2)
			elif inferred_match != null:
				result["variables"][inferred_match.get_string(1)] = "BigInt"
				result["root_members"][inferred_match.get_string(1)] = "BigInt"
			if function_match != null:
				result["functions"][function_match.get_string(1)] = function_match.get_string(2)

	return result
