@tool
class_name GATEPPVectorNIndexingConverter
extends RefCounted


static func convert(source: String) -> String:
	var vector_names := _collect_vector_names(source)
	if vector_names.is_empty():
		return source
	var lines := source.split("\n", true)
	for line_index in range(lines.size()):
		var line: String = lines[line_index]
		var assignment := _convert_component_assignment(line, vector_names)
		if not assignment.is_empty():
			lines[line_index] = assignment
		else:
			lines[line_index] = _convert_component_reads(line, vector_names)
	return "\n".join(lines)


static func _collect_vector_names(source: String) -> Dictionary:
	var names: Dictionary = {}
	var code := GATEPPVectorShorthandConverter._without_strings_and_comments(source)
	var typed := RegEx.new()
	typed.compile("\\b(?:var|let)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*VectorN[i]?\\b")
	for match in typed.search_all(code):
		names[match.get_string(1)] = true
	var parameters := RegEx.new()
	parameters.compile("([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*VectorN[i]?\\s*(?:,|\\))")
	for match in parameters.search_all(code):
		names[match.get_string(1)] = true
	var inferred := RegEx.new()
	inferred.compile("\\b(?:var|let)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::=|=)\\s*(?:VectorN[i]?\\.new|(?:nf|ni|n|vecN|vecNi)\\s*\\()")
	for match in inferred.search_all(code):
		names[match.get_string(1)] = true
	var assignment_pattern := RegEx.new()
	assignment_pattern.compile("^\\s*(?:var|let)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::=|=)\\s*(.+)$")
	var changed := true
	while changed:
		changed = false
		for line_variant in code.split("\n", true):
			var line := String(line_variant)
			var assignment := assignment_pattern.search(line)
			if assignment == null:
				continue
			var name := assignment.get_string(1)
			if names.has(name):
				continue
			var expression := assignment.get_string(2)
			var identifier_pattern := RegEx.new()
			identifier_pattern.compile("[A-Za-z_][A-Za-z0-9_]*")
			for identifier_match in identifier_pattern.search_all(expression):
				if names.has(identifier_match.get_string()):
					names[name] = true
					changed = true
					break
	return names


static func _convert_component_assignment(line: String, vector_names: Dictionary) -> String:
	var code := GATEPPVectorShorthandConverter._without_strings_and_comments(line)
	var pattern := RegEx.new()
	pattern.compile("^(\\s*)([A-Za-z_][A-Za-z0-9_]*)\\s*\\[([^\\]]+)\\]\\s*(\\+=|-=|\\*=|/=|=)\\s*(.*?)\\s*(#.*)?$")
	var match := pattern.search(code)
	if match == null:
		return ""
	var name := match.get_string(2)
	if not vector_names.has(name):
		return ""
	var index := match.get_string(3).strip_edges()
	var operator := match.get_string(4)
	var value := line.substr(match.get_end(4)).strip_edges()
	var comment := ""
	var comment_index := value.find("#")
	if comment_index >= 0:
		comment = " " + value.substr(comment_index).strip_edges()
		value = value.substr(0, comment_index).strip_edges()
	if value.is_empty():
		return ""
	if operator != "=":
		var arithmetic := operator.substr(0, 1)
		value = "%s.get_component(%s) %s (%s)" % [name, index, arithmetic, value]
	var converted := "%s%s.set_component(%s, %s)%s" % [match.get_string(1), name, index, value, comment]
	return _convert_component_reads(converted, vector_names)


static func _convert_component_reads(line: String, vector_names: Dictionary) -> String:
	var output := ""
	var cursor := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	while cursor < line.length():
		var character := line[cursor]
		if in_comment:
			output += line.substr(cursor)
			break
		if not quote.is_empty():
			output += character
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			cursor += 1
			continue
		if character == "#":
			in_comment = true
			output += character
			cursor += 1
			continue
		if character in ["\"", "'"]:
			quote = character
			output += character
			cursor += 1
			continue
		if _is_identifier_start(character) and (cursor == 0 or not _is_identifier_character(line[cursor - 1]) and line[cursor - 1] != "."):
			var end := cursor + 1
			while end < line.length() and _is_identifier_character(line[end]):
				end += 1
			var identifier := line.substr(cursor, end - cursor)
			var bracket := end
			while bracket < line.length() and line[bracket] in [" ", "\t"]:
				bracket += 1
			if vector_names.has(identifier) and bracket < line.length() and line[bracket] == "[":
				var closing := _find_closing_bracket(line, bracket)
				if closing > bracket:
					var index := line.substr(bracket + 1, closing - bracket - 1).strip_edges()
					output += "%s.get_component(%s)" % [identifier, index]
					cursor = closing + 1
					continue
			output += identifier
			cursor = end
			continue
		output += character
		cursor += 1
	return output


static func _find_closing_bracket(source: String, opening: int) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	for index in range(opening, source.length()):
		var character := source[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character in ["\"", "'"]:
			quote = character
		elif character == "[":
			depth += 1
		elif character == "]":
			depth -= 1
			if depth == 0:
				return index
	return -1


static func _is_identifier_start(character: String) -> bool:
	return character == "_" or character >= "a" and character <= "z" or character >= "A" and character <= "Z"


static func _is_identifier_character(character: String) -> bool:
	return _is_identifier_start(character) or character >= "0" and character <= "9"
