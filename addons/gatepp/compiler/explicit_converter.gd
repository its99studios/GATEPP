@tool
class_name GATEPPExplicitConverter
extends RefCounted


static var _var_regex: RegEx
static var _let_regex: RegEx
static var _typed_regex: RegEx
static var _annotation_regex: RegEx
static var _annotation_prefix_regex: RegEx
static var _function_regex: RegEx


static func convert(source: String) -> Dictionary:
	_ensure_regexes()

	var lines := source.split("\n", true)
	var explicit_vars := false
	var explicit_funcs := false
	var output := PackedStringArray()

	for index in range(lines.size()):
		var line := lines[index]
		var trimmed := line.strip_edges()
		var annotation := _annotation_regex.search(trimmed)
		if annotation != null:
			var options_text := String(annotation.get_string(1)).strip_edges()
			var has_parentheses := String(annotation.get_string(0)).contains("(")
			var options := PackedStringArray()
			if options_text.is_empty():
				if not has_parentheses:
					options.append("var")
			else:
				options = options_text.split(",", false)
			explicit_vars = false
			explicit_funcs = false
			for option_value in options:
				var option := String(option_value).strip_edges()
				if option == "var":
					explicit_vars = true
				elif option == "func":
					explicit_funcs = true
				else:
					return _failure(index + 1, "@explicit accepts only 'var' and 'func' parameters.")
			if options.is_empty():
				return _failure(index + 1, "@explicit requires at least one parameter when parentheses are present.")
			continue

		if explicit_vars and _is_variable_declaration(line) and not _has_explicit_type(line):
			return _failure(index + 1, "@explicit(var) requires every variable declaration to include an explicit type.")

		if explicit_funcs and _is_function_declaration(line):
			var function_error := _validate_function(line)
			if not function_error.is_empty():
				return _failure(index + 1, function_error)

		output.append(line)

	return {
		"success": true,
		"output": "\n".join(output),
		"line": 0,
		"message": ""
	}


static func _failure(line: int, message: String) -> Dictionary:
	return {
		"success": false,
		"output": "",
		"line": line,
		"message": message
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
		_annotation_regex = RegEx.create_from_string("^@explicit(?:\\s*\\(([^)]*)\\))?(?:\\s*(?:#.*)?)$")
	if _annotation_prefix_regex == null:
		_annotation_prefix_regex = RegEx.create_from_string("^(?:@[A-Za-z_][A-Za-z0-9_]*(?:\\([^\\n]*\\))?[ \\t]*)+")
	if _function_regex == null:
		_function_regex = RegEx.create_from_string("^(?:static\\s+)?func\\s+(.+)$")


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


static func _is_function_declaration(line: String) -> bool:
	var code := _without_comment(line).strip_edges()
	return _function_regex.search(code) != null


static func _validate_function(line: String) -> String:
	var code := _without_comment(line).strip_edges()
	var function_match := _function_regex.search(code)
	if function_match == null:
		return ""

	var signature := String(function_match.get_string(1))
	var open_index := signature.find("(")
	if open_index < 0:
		return ""

	var close_index := _matching_parenthesis(signature, open_index)
	if close_index < 0:
		return " @explicit(func) could not parse the function parameter list.".strip_edges()

	var prefix := signature.left(open_index).strip_edges()
	var parameters := signature.substr(open_index + 1, close_index - open_index - 1)
	for parameter in _split_parameters(parameters):
		var declaration := String(parameter).strip_edges()
		if declaration.is_empty():
			continue
		var assignment_index := declaration.find("=")
		var typed_part := declaration if assignment_index < 0 else declaration.left(assignment_index).strip_edges()
		if typed_part.find(":") < 0:
			return "@explicit(func) requires an explicit type for every function parameter."

	var suffix := signature.substr(close_index + 1).strip_edges()
	var has_arrow_return := suffix.begins_with("->")
	var has_prefix_return := prefix.contains(" ")
	if not has_arrow_return and not has_prefix_return:
		return "@explicit(func) requires an explicit return type for every function."

	if has_arrow_return and suffix.substr(2).trim_suffix(":").strip_edges().is_empty():
		return "@explicit(func) requires an explicit return type for every function."

	return ""


static func _matching_parenthesis(source: String, open_index: int) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	for index in range(open_index, source.length()):
		var character := source[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "'" or character == '"':
			quote = character
		elif character == "(":
			depth += 1
		elif character == ")":
			depth -= 1
			if depth == 0:
				return index
	return -1


static func _split_parameters(source: String) -> PackedStringArray:
	var parameters := PackedStringArray()
	var start := 0
	var depth := 0
	var quote := ""
	var escaped := false
	for index in range(source.length()):
		var character := source[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "'" or character == '"':
			quote = character
		elif character in ["(", "[", "{"]:
			depth += 1
		elif character in [")", "]", "}"]:
			depth -= 1
		elif character == "," and depth == 0:
			parameters.append(source.substr(start, index - start))
			start = index + 1
	parameters.append(source.substr(start))
	return parameters


static func _without_leading_annotations(code: String) -> String:
	if _annotation_prefix_regex == null:
		_ensure_regexes()
	var match_result := _annotation_prefix_regex.search(code)
	if match_result == null:
		return code
	return code.substr(match_result.get_end()).strip_edges()


static func _without_access_modifier(line: String) -> String:
	var indentation_length := line.length() - line.lstrip(" \\t").length()
	var indentation := line.left(indentation_length)
	var declaration := line.substr(indentation_length)
	for modifier in ["public", "private", "pub", "priv"]:
		if declaration.begins_with(modifier + " ") or declaration.begins_with(modifier + "\\t"):
			return indentation + declaration.substr(modifier.length()).strip_edges()
	return line


static func _without_comment(line: String) -> String:
	var comment_index := line.find("#")
	return line if comment_index < 0 else line.left(comment_index)
