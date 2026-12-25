@tool
class_name GATEPPParameterTypeGroupingConverter
extends RefCounted


static func convert(source: String) -> Dictionary:
	var edits: Array[Dictionary] = []
	var lines := source.split("\n", true)
	var source_offset := 0

	for line in lines:
		var declaration := line.strip_edges()
		if not declaration.begins_with("func ") and not declaration.begins_with("static func "):
			source_offset += line.length() + 1
			continue

		var func_index := line.find("func ")
		var open_relative := line.find("(", func_index + 5)
		if open_relative < 0:
			source_offset += line.length() + 1
			continue

		var absolute_open := source_offset + open_relative
		var absolute_close := _find_matching_parenthesis(source, absolute_open)
		if absolute_close < 0:
			source_offset += line.length() + 1
			continue

		var parameters := source.substr(absolute_open + 1, absolute_close - absolute_open - 1)
		var parts := _split_parameters(parameters)
		var pending: Array[Dictionary] = []
		var grouping_requested := false

		for part in parts:
			var separator := String(part.separator)
			var start := int(part.start)
			var finish := int(part.end)
			var segment := parameters.substr(start, finish - start)
			if segment.strip_edges().is_empty():
				continue

			var analysis_segment := _without_comments(segment)
			var colon := _find_top_level_character(analysis_segment, ":")
			var equals := _find_top_level_character(analysis_segment, "=")
			var name_end := _parameter_name_end(analysis_segment)
			if name_end < 0:
				continue

			if colon >= 0:
				var type_end := equals if equals >= 0 and equals > colon else segment.length()
				var type_name := analysis_segment.substr(colon + 1, type_end - colon - 1).strip_edges()
				if type_name.is_empty():
					return _error(_line_of(source, absolute_open + 1 + start + colon),
						"Parameter type grouping requires a type after ':'.")
				if grouping_requested:
					for previous in pending:
						edits.append({
							"position": absolute_open + 1 + int(previous.start) + int(previous.name_end),
							"text": ": " + type_name
						})
				pending.clear()
				grouping_requested = false
			else:
				pending.append({
					"start": start,
					"name_end": name_end
				})

			if separator == ";":
				edits.append({
					"position": absolute_open + 1 + finish,
					"text": ",",
					"replace": true
				})
				grouping_requested = true
			elif separator == ",":
				if grouping_requested and not pending.is_empty():
					var last: Dictionary = pending.back()
					return _error(_line_of(source, absolute_open + 1 + int(last.start)),
						"Parameter type grouping must end with a typed parameter before ','.")
				pending.clear()
				grouping_requested = false

		if grouping_requested and not pending.is_empty():
			var last: Dictionary = pending.back()
			return _error(_line_of(source, absolute_open + 1 + int(last.start)),
				"Parameter type grouping requires a typed parameter after ';'.")

		source_offset += line.length() + 1

	edits.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.position) > int(b.position)
	)
	var output := source
	for edit in edits:
		var position := int(edit.position)
		if bool(edit.get("replace", false)):
			output = output.substr(0, position) + String(edit.text) + output.substr(position + 1)
		else:
			output = output.insert(position, String(edit.text))
	return {"success": true, "output": output}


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


static func _split_parameters(source: String) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	var start := 0
	var round_depth := 0
	var square_depth := 0
	var brace_depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(source.length()):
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
			round_depth += 1
		elif character == ")":
			round_depth -= 1
		elif character == "[":
			square_depth += 1
		elif character == "]":
			square_depth -= 1
		elif character == "{":
			brace_depth += 1
		elif character == "}":
			brace_depth -= 1
		elif character in [",", ";"] and round_depth == 0 and square_depth == 0 and brace_depth == 0:
			parts.append({"start": start, "end": index, "separator": character})
			start = index + 1
	parts.append({"start": start, "end": source.length(), "separator": ""})
	return parts


static func _find_top_level_character(source: String, wanted: String) -> int:
	var round_depth := 0
	var square_depth := 0
	var brace_depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(source.length()):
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
			round_depth += 1
		elif character == ")":
			round_depth -= 1
		elif character == "[":
			square_depth += 1
		elif character == "]":
			square_depth -= 1
		elif character == "{":
			brace_depth += 1
		elif character == "}":
			brace_depth -= 1
		elif character == wanted and round_depth == 0 and square_depth == 0 and brace_depth == 0:
			return index
	return -1


static func _parameter_name_end(segment: String) -> int:
	var index := 0
	while index < segment.length() and segment[index] in [" ", "\t", "\n", "\r"]:
		index += 1
	if index >= segment.length():
		return -1
	if not _is_identifier_start(segment[index]):
		return -1
	index += 1
	while index < segment.length() and _is_identifier_character(segment[index]):
		index += 1
	return index


static func _is_identifier_start(character: String) -> bool:
	return character == "_" or (character >= "a" and character <= "z") or (character >= "A" and character <= "Z")


static func _is_identifier_character(character: String) -> bool:
	return _is_identifier_start(character) or (character >= "0" and character <= "9")


static func _without_comments(value: String) -> String:
	var output := ""
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(value.length()):
		var character := value[index]
		if in_comment:
			if character == "\n":
				in_comment = false
				output += character
			else:
				output += " "
			continue
		if not quote.is_empty():
			output += character
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			in_comment = true
			output += " "
		else:
			output += character
			if character == "\"" or character == "'":
				quote = character
	return output


static func _line_of(source: String, position: int) -> int:
	return source.substr(0, position).count("\n") + 1


static func _error(line: int, message: String) -> Dictionary:
	return {
		"success": false,
		"output": "",
		"line": line,
		"message": message
	}
