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

	var typed_variable := RegEx.new()
	typed_variable.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*([A-Za-z_][A-Za-z0-9_]*)\\b")
	var inferred_bigint := RegEx.new()
	inferred_bigint.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?(?:var|const)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::=|=)\\s*[+-]?[0-9][0-9_]*n\\b")
	var type_first_variable := RegEx.new()
	type_first_variable.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?([A-Za-z_][A-Za-z0-9_]*)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?:=|$)")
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

		var member_name := ""
		var member_type := ""
		var typed_match := typed_variable.search(line)
		if typed_match != null:
			member_name = typed_match.get_string(1)
			member_type = typed_match.get_string(2)
		else:
			var inferred_match := inferred_bigint.search(line)
			if inferred_match != null:
				member_name = inferred_match.get_string(1)
				member_type = "BigInt"
			else:
				var type_first_match := type_first_variable.search(line)
				if type_first_match != null:
					var candidate_type := type_first_match.get_string(1)
					if candidate_type in ["int", "float", "bool", "String", "Variant", "Array", "Dictionary"] or candidate_type[0].to_upper() == candidate_type[0]:
						member_name = type_first_match.get_string(2)
						member_type = candidate_type

		var function_match := function_pattern.search(line)
		if not current_class.is_empty():
			var class_info: Dictionary = result["classes"][current_class]
			if not member_name.is_empty():
				class_info["members"][member_name] = member_type
			if function_match != null:
				class_info["functions"][function_match.get_string(1)] = function_match.get_string(2)
			result["classes"][current_class] = class_info
		else:
			if not member_name.is_empty():
				result["variables"][member_name] = member_type
				result["root_members"][member_name] = member_type
			if function_match != null:
				result["functions"][function_match.get_string(1)] = function_match.get_string(2)

	return result
