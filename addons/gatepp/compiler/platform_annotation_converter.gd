@tool
class_name GATEPPPlatformAnnotationConverter
extends RefCounted


const GateCompilerScript := preload("res://addons/gate/compiler/compiler.gd")

const PLATFORMS := ["win", "mac", "linux", "android", "ios"]
const SCOPE_ANNOTATIONS := [
	"autoload", "autoload_force", "multi", "ignore", "explicit",
	"export_stats", "autoinit"
]
const DECLARATION_KEYWORDS := [
	"var", "let", "const", "func", "static", "class", "signal",
	"enum", "extends", "class_name", "tick", "transformer", "versioning"
]

static var _access_modifier_regex: RegEx
static var _type_first_regex: RegEx
static var _typed_name_regex: RegEx
static var _return_type_function_regex: RegEx
static var _alias_declaration_regex: RegEx


static func normalize_platform(value: String) -> String:
	var normalized := value.to_lower().replace(" ", "").replace("_", "").replace("-", "")
	match normalized:
		"win", "windows":
			return "win"
		"mac", "macos", "osx":
			return "mac"
		"linux":
			return "linux"
		"android":
			return "android"
		"ios":
			return "ios"
	return normalized


static func host_platform() -> String:
	return normalize_platform(OS.get_name())


static func editor_target_platform(selection: int) -> String:
	match selection:
		1:
			return "win"
		2:
			return "mac"
		3:
			return "linux"
		4:
			return "android"
		5:
			return "ios"
	return host_platform()


static func convert(
	source: String,
	target_platform: String = "",
	line_origins: Array = []
) -> Dictionary:
	var platform := normalize_platform(target_platform)
	if platform.is_empty():
		platform = host_platform()

	var lines := source.split("\n", true)
	var inside_strings: Dictionary = GateCompilerScript.lines_inside_strings(source)
	# Keep structural lines index-aligned with the original source. BlockConverter
	# can change line counts while normalizing curly blocks, which breaks the
	# annotation-to-declaration mapping. Curly blocks are handled by _curly_block_end.
	var structure_lines := _make_structure_lines(lines, inside_strings)
	var output_origins := line_origins.duplicate(true)

	var pending_groups: Array[PackedStringArray] = []
	var pending_indices: Array[int] = []
	var pending_scope := ""
	var index := 0
	var changed := false
	var removed_construct := false

	while index < lines.size():
		if inside_strings.has(index):
			index += 1
			continue

		var scope := _scope_for_line(index, line_origins)
		var prefix := _parse_platform_prefix(lines[index])

		if bool(prefix.get("found", false)):
			var remainder := String(prefix.get("remainder", ""))
			var annotation_platforms: PackedStringArray = prefix.get("platforms", PackedStringArray())
			if _is_blank_or_comment(remainder):
				if not pending_indices.is_empty() and pending_scope != scope:
					return _failure(
						_line_for_origin(index, line_origins),
						"Platform annotations cannot cross @multi contributor boundaries."
					)
				if pending_indices.is_empty():
					pending_scope = scope
				pending_groups.append(annotation_platforms)
				pending_indices.append(index)
				lines[index] = ""
				changed = true
				index += 1
				continue

			var target_start := index
			if not pending_indices.is_empty():
				if pending_scope != scope:
					return _failure(
						_line_for_origin(index, line_origins),
						"Platform annotations cannot cross @multi contributor boundaries."
					)
				target_start = pending_indices[0]

			var inline_target := _find_target(
				lines,
				structure_lines,
				index,
				remainder,
				scope,
				line_origins,
				annotation_platforms
			)
			if not bool(inline_target.get("success", false)):
				return inline_target

			var inline_platforms: PackedStringArray = inline_target.get("platforms", annotation_platforms)
			var inline_matches := inline_platforms.has(platform)
			if inline_matches:
				for annotation_index in pending_indices:
					lines[annotation_index] = ""
				var inline_remainders: Dictionary = inline_target.get("platform_remainders", {})
				for annotation_index in inline_target.get("platform_indices", []):
					var platform_index := int(annotation_index)
					lines[platform_index] = String(inline_remainders.get(platform_index, ""))
				lines[index] = remainder
			else:
				for remove_index in range(target_start, int(inline_target["end_line"]) + 1):
					lines[remove_index] = ""
				removed_construct = true
			changed = true
			pending_groups.clear()
			pending_indices.clear()
			pending_scope = ""
			index = int(inline_target["end_line"]) + 1
			continue

		if not pending_indices.is_empty():
			if pending_scope != scope:
				return _failure(
					_line_for_origin(pending_indices[0], line_origins),
					"Platform annotation is not followed by a construct in the same @multi contributor."
				)
			if _is_blank_or_comment(lines[index]):
				index += 1
				continue

			var pending_target := _find_target(
				lines,
				structure_lines,
				index,
				lines[index],
				scope,
				line_origins,
				pending_groups.back()
			)
			if not bool(pending_target.get("success", false)):
				return pending_target

			var selected_group: PackedStringArray = pending_target.get("platforms", pending_groups.back())
			var pending_matches := selected_group.has(platform)
			if not pending_matches:
				for remove_index in range(pending_indices[0], int(pending_target["end_line"]) + 1):
					lines[remove_index] = ""
				removed_construct = true
			else:
				for annotation_index in pending_indices:
					lines[annotation_index] = ""
				var pending_remainders: Dictionary = pending_target.get("platform_remainders", {})
				for annotation_index in pending_target.get("platform_indices", []):
					var platform_index := int(annotation_index)
					lines[platform_index] = String(pending_remainders.get(platform_index, ""))
			changed = true
			pending_groups.clear()
			pending_indices.clear()
			pending_scope = ""
			index = int(pending_target["end_line"]) + 1
			continue

		index += 1

	if not pending_indices.is_empty():
		return _failure(
			_line_for_origin(pending_indices[0], line_origins),
			"Platform annotation must be followed by a code construct."
		)

	return {
		"success": true,
		"output": "\n".join(lines),
		"line_origins": output_origins,
		"platform": platform,
		"changed": changed,
		"removed_construct": removed_construct,
		"line": 0,
		"message": ""
	}


static func ensure_block_bodies(source: String, line_origins: Array = []) -> Dictionary:
	var lines := source.split("\n", true)
	var origins := line_origins.duplicate(true)
	var index := 0

	while index < lines.size():
		var trimmed := _strip_comment(lines[index]).strip_edges()
		if not _is_block_header_at(lines, index, origins):
			index += 1
			continue

		var base_indent := _indent_width(lines[index])
		var indentation := lines[index].left(base_indent)
		var indent_unit := GateCompilerScript.indent_of(source)
		var next_index := index + 1
		while next_index < lines.size():
			var candidate := lines[next_index]
			var candidate_trimmed := _strip_comment(candidate).strip_edges()
			if candidate_trimmed.is_empty():
				next_index += 1
				continue
			if _indent_width(candidate) > base_indent:
				break
			break

		if next_index >= lines.size() or _indent_width(lines[next_index]) <= base_indent:
			lines.insert(index + 1, indentation + indent_unit + "pass")
			if origins.size() == lines.size() - 1:
				origins.insert(index + 1, null)
			index += 2
		else:
			index += 1

	return {
		"output": "\n".join(lines),
		"line_origins": origins
	}


static func _make_structure_lines(
	lines: PackedStringArray,
	inside_strings: Dictionary
) -> PackedStringArray:
	var structure := PackedStringArray()
	for index in range(lines.size()):
		var line: String = lines[index]
		if not inside_strings.has(index):
			var prefix := _parse_platform_prefix(line)
			if bool(prefix.get("found", false)):
				var remainder := String(prefix.get("remainder", ""))
				# Keep standalone platform annotations visible to block-boundary
				# detection. Stripping them to blank lines makes the preceding
				# function appear to own the next annotated declaration.
				if not _is_blank_or_comment(remainder):
					line = remainder
			line = _strip_access_modifier(line)
			line = _normalize_function_header_for_structure(line)
			var trimmed := line.strip_edges()
			if trimmed.begins_with("tick "):
				var indentation_length := line.length() - line.lstrip(" \t").length()
				line = line.left(indentation_length) + "func " + trimmed.substr(5)
		structure.append(line)
	return structure


static func _parse_platform_prefix(line: String) -> Dictionary:
	var indentation_length := line.length() - line.lstrip(" \t").length()
	var cursor := indentation_length
	var platforms := PackedStringArray()

	while cursor < line.length() and line[cursor] == "@":
		var name_start := cursor + 1
		var name_end := name_start
		while name_end < line.length():
			var character := line[name_end]
			if not (character.is_valid_identifier() or character.is_valid_int()):
				break
			name_end += 1

		var name := line.substr(name_start, name_end - name_start)
		if name not in PLATFORMS:
			break

		platforms.append(name)
		cursor = name_end
		while cursor < line.length() and line[cursor] in [" ", "\t"]:
			cursor += 1

	return {
		"found": not platforms.is_empty(),
		"platforms": platforms,
		"remainder": line.left(indentation_length) + line.substr(cursor)
	}


static func _find_target(
	lines: PackedStringArray,
	structure_lines: PackedStringArray,
	start_index: int,
	initial_code: String,
	scope: String,
	line_origins: Array,
	initial_platforms: PackedStringArray
) -> Dictionary:
	var cursor := start_index
	var code_index := -1
	var code := initial_code
	var effective_platforms := initial_platforms.duplicate()
	var platform_indices: Array[int] = []
	var platform_remainders: Dictionary = {}

	while cursor < lines.size():
		if _scope_for_line(cursor, line_origins) != scope:
			return _failure(
				_line_for_origin(start_index, line_origins),
				"Platform annotation is not followed by a construct in the same @multi contributor."
			)

		var candidate := code if cursor == start_index else lines[cursor]
		if _is_blank_or_comment(candidate):
			cursor += 1
			continue

		if cursor != start_index:
			var platform_prefix := _parse_platform_prefix(candidate)
			if bool(platform_prefix.get("found", false)):
				effective_platforms = platform_prefix.get("platforms", effective_platforms)
				platform_indices.append(cursor)
				candidate = String(platform_prefix.get("remainder", ""))
				if not _is_blank_or_comment(candidate):
					platform_remainders[cursor] = candidate
				else:
					cursor += 1
					continue

		var annotation_lines := lines.duplicate()
		annotation_lines[cursor] = candidate
		var annotation := _parse_annotation_line(annotation_lines, cursor)
		if bool(annotation.get("found", false)):
			var annotation_name := String(annotation.get("name", ""))
			if annotation_name in SCOPE_ANNOTATIONS:
				return _failure(
					_line_for_origin(start_index, line_origins),
					"Platform annotations cannot target scope-level annotations such as @%s." % annotation_name
				)

			var remainder := String(annotation.get("remainder", ""))
			if not _is_blank_or_comment(remainder):
				if annotation_name.begins_with("export") and _has_access_prefix(remainder):
					return _failure(
						_line_for_origin(start_index, line_origins),
						"Put export annotations on their own line before a private var; platform-gated export shorthand cannot be private."
					)
				code_index = cursor
				code = remainder
				break

			cursor = int(annotation.get("end_line", cursor)) + 1
			continue

		code_index = cursor
		code = candidate
		break

	if code_index < 0 or code.strip_edges().is_empty():
		return _failure(
			_line_for_origin(start_index, line_origins),
			"Platform annotation must be followed by a code construct."
		)

	var validation := _validate_target_declaration(
		code,
		code_index,
		structure_lines,
		line_origins
	)
	if not bool(validation.get("success", false)):
		return _failure(
			_line_for_origin(code_index, line_origins),
			String(validation.get("message", "Invalid platform-specific declaration."))
		)

	var end_line := _construct_end(structure_lines, code_index, scope, line_origins)
	return {
		"success": true,
		"code_index": code_index,
		"end_line": end_line,
		"platforms": effective_platforms,
		"platform_indices": platform_indices,
		"platform_remainders": platform_remainders
	}


static func _parse_annotation_line(lines: PackedStringArray, line_index: int) -> Dictionary:
	var line: String = lines[line_index]
	var indentation_length := line.length() - line.lstrip(" \t").length()
	var cursor := indentation_length
	if cursor >= line.length() or line[cursor] != "@":
		return {"found": false}

	cursor += 1
	var name_start := cursor
	while cursor < line.length():
		var character := line[cursor]
		if not (character.is_valid_identifier() or character.is_valid_int()):
			break
		cursor += 1

	var name := line.substr(name_start, cursor - name_start)
	if name.is_empty():
		return {"found": false}

	while cursor < line.length() and line[cursor] in [" ", "\t"]:
		cursor += 1

	if cursor < line.length() and line[cursor] == "(":
		var close := _matching_parenthesis_in_lines(lines, line_index, cursor)
		if int(close.get("line", -1)) < 0:
			return {
				"found": true,
				"name": name,
				"remainder": "",
				"end_line": lines.size() - 1
			}
		var end_line: int = int(close.get("line", line_index))
		var remainder := String(close.get("remainder", ""))
		return {
			"found": true,
			"name": name,
			"remainder": remainder,
			"end_line": end_line
		}

	return {
		"found": true,
		"name": name,
		"remainder": line.substr(cursor),
		"end_line": line_index
	}


static func _matching_parenthesis_in_lines(
	lines: PackedStringArray,
	start_line: int,
	open_column: int
) -> Dictionary:
	var depth := 0
	var quote := ""
	var escaped := false
	for line_index in range(start_line, lines.size()):
		var line: String = lines[line_index]
		var start_column := open_column if line_index == start_line else 0
		for column in range(start_column, line.length()):
			var character: String = line[column]
			if not quote.is_empty():
				if escaped:
					escaped = false
				elif character == "\\":
					escaped = true
				elif character == quote:
					quote = ""
				continue
			if character == "#":
				break
			if character in ["'", "\""]:
				quote = character
			elif character == "(":
				depth += 1
			elif character == ")":
				depth -= 1
				if depth == 0:
					return {"line": line_index, "remainder": line.substr(column + 1)}
	return {"line": -1, "remainder": ""}

static func _validate_target_declaration(
	code: String,
	code_index: int,
	structure_lines: PackedStringArray,
	line_origins: Array
) -> Dictionary:
	if _is_match_case_header(structure_lines, code_index, line_origins):
		return {"success": true}

	var declaration := _strip_leading_annotation(code).strip_edges()
	var access := _access_info(declaration)
	declaration = String(access.get("declaration", declaration)).strip_edges()

	_ensure_regexes()
	if _alias_declaration_regex.search(declaration) != null:
		return {"success": true}

	if bool(access.get("private", false)) and declaration.begins_with("@export"):
		return {
			"success": false,
			"message": "Put export annotations on their own line before a private var; platform-gated export shorthand cannot be private."
		}

	if not _is_member_declaration(declaration):
		return {"success": true}

	if _inside_function(code_index, structure_lines, line_origins):
		return {"success": true}

	if bool(access.get("public", false)):
		return {
			"success": false,
			"message": "Platform-specific member declarations must be private."
		}
	if not bool(access.get("private", false)):
		return {
			"success": false,
			"message": "Platform-specific member declarations must be private."
		}
	return {"success": true}


static func _is_member_declaration(code: String) -> bool:
	var trimmed := _strip_comment(code).strip_edges()
	if trimmed.is_empty():
		return false

	var access := _access_info(trimmed)
	trimmed = String(access.get("declaration", trimmed)).strip_edges()
	trimmed = _strip_leading_annotation(trimmed).strip_edges()
	var first_word := trimmed.get_slice(" ", 0).get_slice("\t", 0)

	if first_word in DECLARATION_KEYWORDS:
		return true

	if first_word in ["return", "break", "continue", "pass", "if", "elif", "else", "for", "while", "match", "await", "yield", "assert", "super"]:
		return false

	_ensure_regexes()
	return (
		_return_type_function_regex.search(trimmed) != null
		or _type_first_regex.search(trimmed) != null
		or _typed_name_regex.search(trimmed) != null
	)


static func _inside_function(
	line_index: int,
	structure_lines: PackedStringArray,
	line_origins: Array
) -> bool:
	var scope := _scope_for_line(line_index, line_origins)
	for index in range(line_index - 1, -1, -1):
		if _scope_for_line(index, line_origins) != scope:
			continue
		var trimmed := _strip_comment(structure_lines[index]).strip_edges()
		if not _is_function_header(trimmed):
			continue
		if _construct_end(structure_lines, index, scope, line_origins) >= line_index:
			return true
	return false


static func _is_function_header(line: String) -> bool:
	var trimmed := _strip_access_modifier(line).strip_edges()
	_ensure_regexes()
	return (
		trimmed.begins_with("func ")
		or trimmed.begins_with("static func ")
		or trimmed.begins_with("tick ")
		or _return_type_function_regex.search(trimmed) != null
	)


static func _construct_end(
	lines: PackedStringArray,
	start_index: int,
	scope: String,
	line_origins: Array
) -> int:
	var line := _strip_comment(lines[start_index]).strip_edges()
	if _is_block_header_at(lines, start_index, line_origins) and line.ends_with(":"):
		return _indented_block_end(lines, start_index, scope, line_origins)

	if _is_block_header(line) and line.contains("{"):
		return _curly_block_end(lines, start_index, scope, line_origins)

	return _multiline_statement_end(lines, start_index, scope, line_origins)


static func _indented_block_end(
	lines: PackedStringArray,
	start_index: int,
	scope: String,
	line_origins: Array
) -> int:
	var base_indent := _indent_width(lines[start_index])
	var end_line := start_index
	var is_conditional_chain := (
		lines[start_index].strip_edges().begins_with("if ")
		or lines[start_index].strip_edges().begins_with("elif ")
		or lines[start_index].strip_edges() == "else:"
	)
	var cursor := start_index + 1

	while cursor < lines.size():
		if _scope_for_line(cursor, line_origins) != scope:
			break
		var candidate := lines[cursor]
		var trimmed := _strip_comment(candidate).strip_edges()
		if trimmed.is_empty():
			end_line = cursor
			cursor += 1
			continue

		var indentation := _indent_width(candidate)
		if indentation > base_indent:
			end_line = cursor
			cursor += 1
			continue

		if is_conditional_chain and indentation == base_indent 		and (trimmed.begins_with("elif ") or trimmed == "else:"):
			end_line = cursor
			cursor += 1
			continue
		break

	return end_line


static func _curly_block_end(
	lines: PackedStringArray,
	start_index: int,
	scope: String,
	line_origins: Array
) -> int:
	var depth := 0
	var opened := false
	var quote := ""
	var escaped := false

	for line_index in range(start_index, lines.size()):
		if _scope_for_line(line_index, line_origins) != scope:
			break
		var line: String = lines[line_index]
		for column in line.length():
			var character: String = line[column]
			if not quote.is_empty():
				if escaped:
					escaped = false
				elif character == "\\":
					escaped = true
				elif character == quote:
					quote = ""
				continue
			if character == "#":
				break
			if character in ["'", "\""]:
				quote = character
			elif character == "{":
				depth += 1
				opened = true
			elif character == "}":
				depth -= 1
				if opened and depth <= 0:
					return line_index
	return start_index


static func _multiline_statement_end(
	lines: PackedStringArray,
	start_index: int,
	scope: String,
	line_origins: Array
) -> int:
	var paren_depth := 0
	var bracket_depth := 0
	var brace_depth := 0
	var quote := ""
	var escaped := false
	var end_line := start_index

	for line_index in range(start_index, lines.size()):
		if _scope_for_line(line_index, line_origins) != scope:
			break
		var line: String = lines[line_index]
		for column in line.length():
			var character: String = line[column]
			if not quote.is_empty():
				if escaped:
					escaped = false
				elif character == "\\":
					escaped = true
				elif character == quote:
					quote = ""
				continue
			if character == "#":
				break
			if character in ["'", "\""]:
				quote = character
			elif character == "(":
				paren_depth += 1
			elif character == ")":
				paren_depth -= 1
			elif character == "[":
				bracket_depth += 1
			elif character == "]":
				bracket_depth -= 1
			elif character == "{":
				brace_depth += 1
			elif character == "}":
				brace_depth -= 1

		end_line = line_index
		if paren_depth <= 0 and bracket_depth <= 0 and brace_depth <= 0 		and not line.strip_edges().ends_with("\\"):
			break
	return end_line


static func _is_block_header_at(
	lines: PackedStringArray,
	line_index: int,
	line_origins: Array
) -> bool:
	var trimmed := _strip_access_modifier(_strip_comment(lines[line_index])).strip_edges()
	return _is_block_header(trimmed) or (
		trimmed.ends_with(":")
		and _is_match_case_header(lines, line_index, line_origins)
	)


static func _is_match_case_header(
	lines: PackedStringArray,
	line_index: int,
	line_origins: Array
) -> bool:
	var case_line := _strip_comment(lines[line_index]).strip_edges()
	if not case_line.ends_with(":"):
		return false
	var case_indent := _indent_width(lines[line_index])
	var scope := _scope_for_line(line_index, line_origins)
	for previous_index in range(line_index - 1, -1, -1):
		if _scope_for_line(previous_index, line_origins) != scope:
			return false
		var previous_line := _strip_comment(lines[previous_index]).strip_edges()
		if previous_line.is_empty():
			continue
		if _indent_width(lines[previous_index]) < case_indent:
			return previous_line.begins_with("match ")
	return false


static func _is_block_header(line: String) -> bool:
	_ensure_regexes()
	var trimmed := _strip_access_modifier(line).strip_edges()
	return (
		trimmed.begins_with("func ")
		or trimmed.begins_with("static func ")
		or trimmed.begins_with("if ")
		or trimmed.begins_with("elif ")
		or trimmed == "else:"
		or trimmed.begins_with("for ")
		or trimmed.begins_with("while ")
		or trimmed.begins_with("match ")
		or trimmed.begins_with("class ")
		or trimmed.begins_with("tick ")
		or trimmed.begins_with("transformer ")
		or trimmed.begins_with("versioning ")
		or _return_type_function_regex.search(trimmed) != null
	)


static func _has_access_prefix(code: String) -> bool:
	var trimmed := code.strip_edges()
	return (
		trimmed.begins_with("private ")
		or trimmed.begins_with("priv ")
		or trimmed.begins_with("public ")
		or trimmed.begins_with("pub ")
	)


static func _access_info(code: String) -> Dictionary:
	_ensure_regexes()
	var match_result := _access_modifier_regex.search(code)
	if match_result == null:
		return {"private": false, "public": false, "declaration": code}
	var modifier := String(match_result.get_string(1))
	return {
		"private": modifier in ["private", "priv"],
		"public": modifier in ["public", "pub"],
		"declaration": code.substr(match_result.get_end())
	}


static func _normalize_function_header_for_structure(line: String) -> String:
	_ensure_regexes()
	var indentation_length := line.length() - line.lstrip(" \\t").length()
	var indentation := line.left(indentation_length)
	var declaration := line.substr(indentation_length)
	if _return_type_function_regex.search(declaration) == null:
		return line
	var function_index := declaration.find("func ")
	if function_index < 0:
		return line
	var has_static := declaration.strip_edges().begins_with("static ")
	var static_prefix := "static " if has_static else ""
	return indentation + static_prefix + "func " + declaration.substr(function_index + 5)


static func _strip_access_modifier(line: String) -> String:
	var indentation_length := line.length() - line.lstrip(" \t").length()
	var indentation := line.left(indentation_length)
	var declaration := line.substr(indentation_length)
	var access := _access_info(declaration)
	return indentation + String(access.get("declaration", declaration))


static func _strip_leading_annotation(code: String) -> String:
	var remaining := code.strip_edges()
	while remaining.begins_with("@"):
		var cursor := 1
		while cursor < remaining.length():
			var character := remaining[cursor]
			if not (character.is_valid_identifier() or character.is_valid_int()):
				break
			cursor += 1
		if cursor < remaining.length() and remaining[cursor] == "(":
			var depth := 0
			var quote := ""
			var escaped := false
			var found_close := false
			for column in range(cursor, remaining.length()):
				var character := remaining[column]
				if not quote.is_empty():
					if escaped:
						escaped = false
					elif character == "\\":
						escaped = true
					elif character == quote:
						quote = ""
					continue
				if character in ["'", "\""]:
					quote = character
				elif character == "(":
					depth += 1
				elif character == ")":
					depth -= 1
					if depth == 0:
						remaining = remaining.substr(column + 1).strip_edges()
						found_close = true
						break
			if not found_close:
				return ""
		else:
			remaining = remaining.substr(cursor).strip_edges()
	return remaining

static func _scope_for_line(index: int, line_origins: Array) -> String:
	if line_origins.is_empty():
		return "__single__"
	if index < 0 or index >= line_origins.size():
		return "__missing__"
	var origin: Variant = line_origins[index]
	if origin is Dictionary:
		return String(origin.get("scope", origin.get("source", "__single__")))
	return "__separator__%d" % index


static func _line_for_origin(index: int, line_origins: Array) -> int:
	if index >= 0 and index < line_origins.size() and line_origins[index] is Dictionary:
		return int(line_origins[index].get("line", index + 1))
	return index + 1


static func _indent_width(line: String) -> int:
	return line.length() - line.lstrip(" \t").length()


static func _is_blank_or_comment(line: String) -> bool:
	var trimmed := line.strip_edges()
	return trimmed.is_empty() or trimmed.begins_with("#")


static func _strip_comment(line: String) -> String:
	var quote := ""
	var escaped := false
	for index in range(line.length()):
		var character := line[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character in ["'", "\""]:
			quote = character
		elif character == "#":
			return line.left(index)
	return line


static func _ensure_regexes() -> void:
	if _access_modifier_regex == null:
		_access_modifier_regex = RegEx.create_from_string("^(?:static\\s+)?(private|priv|public|pub)\\s+")
	if _type_first_regex == null:
		_type_first_regex = RegEx.create_from_string(
			"^[A-Za-z_][A-Za-z0-9_]*(?:\\??(?:\\[[^\\]]+\\])?)?\\s+[A-Za-z_][A-Za-z0-9_]*\\s*(?:=|$)"
		)
	if _typed_name_regex == null:
		_typed_name_regex = RegEx.create_from_string("^[A-Za-z_][A-Za-z0-9_]*\\s*:")
	if _return_type_function_regex == null:
		_return_type_function_regex = RegEx.create_from_string(
			"^(?:static\\s+)?[A-Za-z_][A-Za-z0-9_]*(?:\\[[^\\]]+\\])?\\s+func\\s+[A-Za-z_][A-Za-z0-9_]*\\s*\\("
		)
	if _alias_declaration_regex == null:
		_alias_declaration_regex = RegEx.create_from_string(
			"\\s+aka\\s+[A-Za-z_][A-Za-z0-9_]*$"
		)
	

static func _failure(line: int, message: String) -> Dictionary:
	return {
		"success": false,
		"output": "",
		"line": line,
		"message": message,
		"code": "GATEPP_PLATFORM"
	}
