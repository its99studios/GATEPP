@tool
class_name GATEPPIncompleteFunctionConverter
extends RefCounted


static func convert(source: String) -> String:
	var lines: PackedStringArray = source.split("\n", true)
	var edits: Array[Dictionary] = []

	for function_index in range(lines.size()):
		var original_line: String = lines[function_index]
		var trimmed := original_line.strip_edges()
		var incomplete_modifier := trimmed.begins_with("incomplete func ")
		if incomplete_modifier:
			var modifier_position := original_line.find("incomplete func ")
			lines[function_index] = original_line.erase(modifier_position, "incomplete ".length())
	
		if not (trimmed.begins_with("func ") or trimmed.begins_with("static func ") or incomplete_modifier):
			continue
	
		var function_end := _find_function_end(lines, function_index)
		if function_end <= function_index:
			continue
	
		var marker_index := -1
		for body_index in range(function_index + 1, function_end):
			if lines[body_index].strip_edges() == "...":
				marker_index = body_index
				break
	
		if marker_index < 0 and not incomplete_modifier:
			continue
	
		var returns_void := _returns_void(lines, function_index, function_end)
		if not returns_void:
			_set_return_type_to_variant(lines, function_index, function_end)
	
		var fallback := "pass" if returns_void else "return null"
		var insertion_index := marker_index if marker_index >= 0 else function_end
		var indentation := _body_indentation(lines, function_index, function_end)
		var fallback_line := indentation + fallback
	
		if marker_index >= 0:
			edits.append({"index": marker_index, "line": fallback_line})
		else:
			edits.append({"index": insertion_index, "insert": fallback_line})
	
	# Apply edits from the bottom upward so line indices remain stable.
	edits.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["index"]) > int(b["index"])
	)

	for edit in edits:
		var index := int(edit["index"])
		if edit.has("line"):
			lines[index] = String(edit["line"])
		else:
			lines.insert(index, String(edit["insert"]))

	return "\n".join(lines)


static func _set_return_type_to_variant(
	lines: PackedStringArray,
	function_index: int,
	function_end: int
) -> void:
	var declaration: String = lines[function_index]
	var func_index := declaration.find("func ")
	if func_index < 0:
		return

	var open_paren := declaration.find("(", func_index)
	if open_paren < 0:
		return

	var head := declaration.substr(func_index + 5, open_paren - func_index - 5).strip_edges()
	var separator := maxi(head.rfind(" "), head.rfind("\t"))
	if separator >= 0:
		var return_type := head.substr(0, separator).strip_edges()
		if not return_type.is_empty() and return_type != "void":
			var type_start := declaration.find(return_type, func_index + 5)
			lines[function_index] = declaration.left(type_start) + "Variant" + declaration.substr(type_start + return_type.length())
			return
		if return_type == "void":
			return

	# Conventional GDScript return annotations may follow a multiline parameter list.
	var header := ""
	var close_index := -1
	for line_index in range(function_index, function_end):
		header += lines[line_index] + "\n"
		var candidate := header.find(")")
		if candidate >= 0:
			close_index = candidate
			break
	if close_index < 0:
		return

	var return_marker := header.find("->", close_index)
	if return_marker < 0:
		return
	var type_start_in_header := return_marker + 2
	while type_start_in_header < header.length() and header[type_start_in_header] in [" ", "\t"]:
		type_start_in_header += 1
	var type_end_in_header := type_start_in_header
	while type_end_in_header < header.length():
		var character: String = header[type_end_in_header]
		if character == ":" or character == "\n" or character == " " or character == "\t":
			break
		type_end_in_header += 1
	var annotation_type := header.substr(type_start_in_header, type_end_in_header - type_start_in_header)
	if annotation_type.is_empty() or annotation_type == "void":
		return

	var absolute_start := 0
	for line_index in range(function_index, function_end):
		var line_length := lines[line_index].length() + 1
		if absolute_start <= type_start_in_header and type_start_in_header < absolute_start + line_length:
			var local_start := type_start_in_header - absolute_start
			lines[line_index] = lines[line_index].left(local_start) + "Variant" + lines[line_index].substr(local_start + annotation_type.length())
			return
		absolute_start += line_length


static func _find_function_end(lines: PackedStringArray, function_index: int) -> int:
	var declaration: String = lines[function_index]
	var function_indent := _indentation(declaration)
	var has_open_brace := declaration.contains("{")

	if has_open_brace:
		var depth := 0
		for line_index in range(function_index, lines.size()):
			depth += _brace_delta(lines[line_index])
			if line_index > function_index and depth <= 0:
				return line_index
		return lines.size()

	for line_index in range(function_index + 1, lines.size()):
		if lines[line_index].strip_edges().is_empty():
			continue
		if _indentation(lines[line_index]).length() <= function_indent.length():
			return line_index
	return lines.size()


static func _returns_void(lines: PackedStringArray, function_index: int, function_end: int) -> bool:
	var declaration := lines[function_index].strip_edges()
	var func_index := declaration.find("func ")
	if func_index < 0:
		return false
	var open_paren := declaration.find("(", func_index)
	if open_paren < 0:
		return false

	var head := declaration.substr(func_index + 5, open_paren - func_index - 5).strip_edges()
	var separator := maxi(head.rfind(" "), head.rfind("\t"))
	if separator >= 0:
		return head.substr(0, separator).strip_edges() == "void"

	var header := ""
	for line_index in range(function_index, function_end):
		header += lines[line_index] + "\n"
		if header.contains(")"):
			break
	var close_paren := header.find(")")
	if close_paren >= 0:
		var return_clause := header.substr(close_paren + 1).strip_edges()
		if return_clause.begins_with("->"):
			return return_clause.trim_prefix("->").strip_edges().begins_with("void")
	return false


static func _body_indentation(
	lines: PackedStringArray,
	function_index: int,
	function_end: int
) -> String:
	for line_index in range(function_index + 1, function_end):
		if lines[line_index].strip_edges().is_empty():
			continue
		var indentation := _indentation(lines[line_index])
		if indentation.length() > _indentation(lines[function_index]).length():
			return indentation
	return _indentation(lines[function_index]) + "\t"


static func _indentation(line: String) -> String:
	var indentation := ""
	for index in line.length():
		if line[index] == " " or line[index] == "\t":
			indentation += line[index]
		else:
			break
	return indentation


static func _brace_delta(line: String) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	for index in line.length():
		var character: String = line[index]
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
		if character == "\\"" or character == "'":
			quote = character
		elif character == "{":
			depth += 1
		elif character == "}":
			depth -= 1
	return depth
