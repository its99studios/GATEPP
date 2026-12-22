@tool
class_name GATEPPExplicitConverter
extends RefCounted


static var _var_regex: RegEx
static var _let_regex: RegEx
static var _typed_regex: RegEx
static var _annotation_regex: RegEx
static var _annotation_prefix_regex: RegEx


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

		if explicit_enabled and _is_variable_declaration(line) and not _has_explicit_type(line):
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
	if _var_regex == null:
		_var_regex = RegEx.create_from_string("^\\s*var\\s+[A-Za-z_][A-Za-z0-9_]*")
	if _let_regex == null:
		_let_regex = RegEx.create_from_string("^\\s*let\\s+[A-Za-z_][A-Za-z0-9_]*")
	if _typed_regex == null:
		_typed_regex = RegEx.create_from_string(
			"^\\s*[A-Za-z_][A-Za-z0-9_]*(?:\\??(?:\\[[^\\]]+\\])?)?\\s+[A-Za-z_][A-Za-z0-9_]*\\s*(?:=|$)"
		)
	if _annotation_regex == null:
		_annotation_regex = RegEx.create_from_string("^@explicit(?:\\s*(?:#.*)?)$")
	if _annotation_prefix_regex == null:
		_annotation_prefix_regex = RegEx.create_from_string("^(?:@[A-Za-z_][A-Za-z0-9_]*(?:\\([^\\n]*\\))?[ \\t]*)+")


static func _is_variable_declaration(line: String) -> bool:
	var code := _without_leading_annotations(_without_access_modifier(_without_comment(line)).strip_edges())
	if code.is_empty():
		return false

	if _var_regex.search(code) != null or _let_regex.search(code) != null:
		return true

	# GATE also permits type-first declarations such as: bool is_dead = false.
	if _typed_regex.search(code) != null:
		var first_word := code.get_slice(" ", 0).strip_edges()
		return first_word not in [
			"return", "break", "continue", "pass", "if", "elif", "else",
			"for", "while", "match", "func", "static", "class", "extends",
			"signal", "enum", "const", "await", "yield", "assert", "super"
		]

	return false


static func _has_explicit_type(line: String) -> bool:
	var code := _without_leading_annotations(_without_access_modifier(_without_comment(line)).strip_edges())
	if code.begins_with("var ") or code.begins_with("let "):
		if code.contains(":="):
			return false

		var assignment_index := code.find("=")
		var declaration := code if assignment_index < 0 else code.left(assignment_index)
		return declaration.find(":") >= 0 and not declaration.contains(":=")

	# Type-first declarations declare their type before the variable name.
	return _typed_regex.search(code) != null



static func _without_leading_annotations(code: String) -> String:
	if _annotation_prefix_regex == null:
		_ensure_regexes()
	var match_result := _annotation_prefix_regex.search(code)
	if match_result == null:
		return code
	return code.substr(match_result.get_end()).strip_edges()


static func _without_access_modifier(line: String) -> String:
	var indentation_length := line.length() - line.lstrip(" \t").length()
	var indentation := line.left(indentation_length)
	var declaration := line.substr(indentation_length)
	for modifier in ["public", "private", "pub", "priv"]:
		if declaration.begins_with(modifier + " ") or declaration.begins_with(modifier + "\t"):
			return indentation + declaration.substr(modifier.length()).strip_edges()
	return line


static func _without_comment(line: String) -> String:
	var comment_index := line.find("#")
	return line if comment_index < 0 else line.left(comment_index)
