@tool
class_name GATEPPExplicitConverter
extends RefCounted


static var _declaration_regex: RegEx
static var _annotation_regex: RegEx


static func convert(source: String) -> Dictionary:
	_ensure_regexes()

	var lines := source.split("\n", true)
	var explicit_enabled := false
	var output := PackedStringArray()

	for index in range(lines.size()):
		var line := lines[index]
		var trimmed := line.strip_edges()

		if _annotation_regex.search(trimmed) != null:
			explicit_enabled = true
			continue

		if explicit_enabled and _is_untyped_variable_declaration(line):
			return {
				"success": false,
				"output": "",
				"line": index + 1,
				"message": "@explicit requires every variable declaration to include an explicit type."
			}

		output.append(line)

	return {
		"success": true,
		"output": "\n".join(output),
		"line": 0,
		"message": ""
	}


static func _ensure_regexes() -> void:
	if _declaration_regex == null:
		_declaration_regex = RegEx.create_from_string(
			"^\\s*var\\s+[A-Za-z_][A-Za-z0-9_]*\\s*(?::\\s*[^=]+)?\\s*(?::=|=|$)"
		)
	if _annotation_regex == null:
		_annotation_regex = RegEx.create_from_string("^@explicit(?:\\s*(?:#.*)?)$")


static func _is_untyped_variable_declaration(line: String) -> bool:
	var without_comment := line
	var comment_index := line.find("#")
	if comment_index >= 0:
		without_comment = line.left(comment_index)

	var trimmed := without_comment.strip_edges()
	if not trimmed.begins_with("var "):
		return false

	var match_result := _declaration_regex.search(without_comment)
	if match_result == null:
		return false

	return without_comment.find(":") < 0
