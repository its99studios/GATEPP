@tool
class_name GATEPPInferredVariableConverter
extends RefCounted


static var _declaration_regex: RegEx
static var _export_declaration_regex: RegEx


static func convert(source: String) -> String:
	_ensure_regex()
	var lines := source.split("\n", true)

	for index in range(lines.size()):
		var line: String = lines[index]
		var export_match := _export_declaration_regex.search(line)
		if export_match != null:
			var name_start: int = export_match.get_start(3)
			lines[index] = line.substr(0, name_start) + "var " + line.substr(name_start)
			continue

		var match_result := _declaration_regex.search(line)
		if match_result == null:
			continue

		var indentation := match_result.get_string(1)
		var access_modifier := match_result.get_string(2)
		var spacing := match_result.get_string(3)
		var variable_name := match_result.get_string(4)
		var expression_start := match_result.get_end()
		var expression := line.substr(expression_start)
		var access_prefix := access_modifier + " " if not access_modifier.is_empty() else ""
		lines[index] = indentation + access_prefix + "var" + spacing + variable_name + " := " + expression

	return "\n".join(lines)


static func _ensure_regex() -> void:
	if _declaration_regex == null:
		_declaration_regex = RegEx.create_from_string(
			"^([ \\t]*)(?:(public|private|pub|priv)[ \\t]+)?let([ \\t]+)([A-Za-z_][A-Za-z0-9_]*)[ \\t]*=[ \\t]*"
		)
	if _export_declaration_regex == null:
		_export_declaration_regex = RegEx.create_from_string(
			"^([ \\t]*)(@export(?:_range|_enum|_flags(?:_2d_physics|_2d_render|_2d_navigation|_3d_physics|_3d_render|_3d_navigation)?|_file|_dir|_global_file|_global_dir|_multiline|_placeholder|_node_path|_exp_easing|_color_no_alpha|_custom|_storage)?(?:\\([^\\n]*\\))?)[ \\t]+(?!var\\b)([A-Za-z_][A-Za-z0-9_]*)[ \\t]*:"
		)
