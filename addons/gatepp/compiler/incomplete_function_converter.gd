@tool
class_name GATEPPIncompleteFunctionConverter
extends RefCounted


static func convert(source: String) -> String:
	var lines := source.split("\n", true)
	var edits: Array[Dictionary] = []

	for function_index in range(lines.size()):
		var original_line: String = lines[function_index]
		var trimmed := original_line.strip_edges()
		var incomplete_modifier := trimmed.begins_with("incomplete func ")
		if incomplete_modifier:
			var modifier_position := original_line.find("incomplete func ")
			edits.append({
				"index": function_index,
				"line": original_line.erase(modifier_position, "incomplete ".length())
			})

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
	var declaration := lines[function_index].strip_edges().trim_prefix("incomplete ")
	var open_paren := declaration.find("(")
	if open_paren < 0:
		return false

	var prefix := declaration.substr(0, open_paren).trim_suffix("func").strip_edges()
	if prefix.begins_with("static "):
		prefix = prefix.trim_prefix("static ").strip_edges()

	if not prefix.is_empty():
		var tokens := prefix.split(" ", false)
		if tokens.size() >= 2:
			return tokens[0] == "void"

	var header := ""
	for line_index in range(function_index, function_end):
		header += lines[line_index] + " "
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
		if character == "\"" or character == "'":
			quote = character
		elif character == "{":
			depth += 1
		elif character == "}":
			depth -= 1
	return depth
