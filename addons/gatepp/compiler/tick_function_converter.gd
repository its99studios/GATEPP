@tool
class_name GATEPPTickFunctionConverter
extends RefCounted


static var _declaration_regex: RegEx


static func convert(source: String) -> Dictionary:
	var regex := _get_declaration_regex()
	var lines := source.split("\n", true)
	var output := source
	var edits: Array[Dictionary] = []
	var tick_functions := PackedStringArray()
	var offset := 0
	var multiline_quote := ""

	for line_index in range(lines.size()):
		var line: String = lines[line_index]
		if not multiline_quote.is_empty():
			if line.contains(multiline_quote):
				multiline_quote = ""
			offset += line.length() + 1
			continue
		var match_result := regex.search(line)
		if match_result == null:
			multiline_quote = _find_unclosed_multiline_quote(line)
			offset += line.length() + 1
			continue

		var return_type := match_result.get_string(2)
		var function_name := match_result.get_string(3)
		if function_name not in ["process", "physics_process"]:
			tick_functions.append(function_name)
		if function_name in ["process", "physics_process"] and return_type != "void":
			return _failure(line_index + 1, "The process and physics_process tick aliases must return void.")
		var open_position := offset + match_result.get_end(0) - 1
		var close_position := _find_matching_parenthesis(source, open_position)
		if close_position < 0:
			return _failure(line_index + 1, "Unclosed tick function parameter list.")

		var parameters := source.substr(open_position + 1, close_position - open_position - 1).strip_edges()
		if not _has_valid_delta_parameter(parameters):
			return _failure(
				line_index + 1,
				"Tick functions require exactly one required parameter: delta: float or _delta: float."
			)

		var after_parameters := source.substr(close_position + 1).lstrip(" \t")
		if not after_parameters.begins_with(":"):
			return _failure(line_index + 1, "Tick function declarations must end their signature with ':'.")

		var declaration_start := offset + match_result.get_start(0)
		var declaration_end := offset + match_result.get_end(0)
		var generated_name := "_tick_" + function_name
		if function_name == "process":
			generated_name = "_process"
		elif function_name == "physics_process":
			generated_name = "_physics_process"
		var replacement := match_result.get_string(1) + "func " + generated_name + "("
		edits.append({
			"start": declaration_start,
			"length": declaration_end - declaration_start,
			"text": replacement
		})
		edits.append({
			"start": close_position + 1,
			"length": 0,
			"text": " -> " + return_type
		})
		offset += line.length() + 1

	edits.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["start"]) > int(b["start"])
	)
	for edit in edits:
		var start := int(edit["start"])
		var length := int(edit["length"])
		output = output.substr(0, start) + String(edit["text"]) + output.substr(start + length)

	return {
		"success": true,
		"output": output,
		"tick_functions": tick_functions,
		"line": 0,
		"message": ""
	}


static func _find_unclosed_multiline_quote(line: String) -> String:
	var index := 0
	var quote := ""
	var escaped := false
	while index < line.length():
		var character := line[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			index += 1
			continue
		if character == "#":
			break
		if index + 2 < line.length():
			var triple := line.substr(index, 3)
			if triple == "\"\"\"" or triple == "'''":
				var closing := line.find(triple, index + 3)
				if closing < 0:
					return triple
				index = closing + 3
				continue
		if character == "\"" or character == "'":
			quote = character
		index += 1
	return ""


static func _get_declaration_regex() -> RegEx:
	if _declaration_regex == null:
		_declaration_regex = RegEx.new()
		_declaration_regex.compile("^([ \\t]*)tick[ \\t]+([A-Za-z_][A-Za-z0-9_]*?)[ \\t]+([A-Za-z_][A-Za-z0-9_]*)[ \\t]*\\(")
	return _declaration_regex


static func _has_valid_delta_parameter(parameters: String) -> bool:
	var parameter_regex := RegEx.new()
	parameter_regex.compile("^(_?delta)[ \\t]*:[ \\t]*float$")
	return parameter_regex.search(parameters) != null


static func _find_matching_parenthesis(source: String, open_index: int) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(open_index, source.length()):
		var character := source[index]
		if in_comment:
			if character == "\n":
				in_comment = false
			continue
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			in_comment = true
		elif character == "\"" or character == "'":
			quote = character
		elif character == "(":
			depth += 1
		elif character == ")":
			depth -= 1
			if depth == 0:
				return index
	return -1


static func _failure(line: int, message: String) -> Dictionary:
	return {
		"success": false,
		"output": "",
		"line": line,
		"message": message
	}
