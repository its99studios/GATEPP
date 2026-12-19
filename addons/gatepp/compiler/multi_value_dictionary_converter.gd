@tool
class_name GATEPPMultiValueDictionaryConverter
extends RefCounted


## Converts the declaration and literal-initializer portion of GATE++ multi-value
## dictionaries. Access and mutation rewriting is handled by later compiler passes.
static func convert(source: String) -> Dictionary:
	var validation := _validate_annotations(source)
	if not bool(validation.get("success", false)):
		return validation

	var output := _replace_annotations(source)
	var initializer_result := _convert_initializers(output)
	if not bool(initializer_result.get("success", false)):
		return initializer_result

	return {
		"success": true,
		"output": String(initializer_result["output"]),
		"message": "",
		"line": 0
	}


static func _validate_annotations(source: String) -> Dictionary:
	var regex := RegEx.new()
	regex.compile("Dictionary\\[([^\\]:]+):([^\\]]+)\\]")
	for line_index in range(source.split("\n", true).size()):
		var line: String = source.split("\n", true)[line_index]
		var code := _without_comment(line)
		var matches := regex.search_all(code)
		for item in matches:
			var key_type := item.get_string(1).strip_edges()
			var value_types := item.get_string(2).split(",", false)
			if key_type.is_empty() or value_types.is_empty():
				return _error(line_index + 1, "A multi-value Dictionary requires a key type and at least one value type.")
			for value_type in value_types:
				if value_type.strip_edges().is_empty():
					return _error(line_index + 1, "A multi-value Dictionary cannot contain an empty value type.")
	return {"success": true}


static func _replace_annotations(source: String) -> String:
	var regex := RegEx.new()
	regex.compile("Dictionary\\[([^\\]:]+):([^\\]]+)\\]")
	var output := ""
	var cursor := 0
	for line in source.split("\n", true):
		var comment_index := line.find("#")
		var code := line if comment_index < 0 else line.left(comment_index)
		var comment := "" if comment_index < 0 else line.substr(comment_index)
		var converted := regex.sub(code, "Dictionary", true)
		output += converted + comment + "\n"
	if source.ends_with("\n"):
		output = output.trim_suffix("\n")
	return output


static func _convert_initializers(source: String) -> Dictionary:
	# This first pass deliberately handles one-line dictionary literals only.
	# Nested expressions are parsed with delimiter depth, not split-on-comma.
	var lines := source.split("\n", true)
	for index in range(lines.size()):
		var line := lines[index]
		if not line.contains("Dictionary["):
			continue
		var annotation_regex := RegEx.new()
		annotation_regex.compile("Dictionary\\[([^\\]:]+):([^\\]]+)\\]")
		var annotation := annotation_regex.search(line)
		if annotation == null:
			continue
		var value_types := annotation.get_string(2).split(",", false)
		var expected_count := value_types.size()
		var equals_index := line.find("=")
		if equals_index < 0 or line.substr(equals_index + 1).strip_edges().is_empty():
			continue
		var initializer := line.substr(equals_index + 1).strip_edges()
		if not initializer.begins_with("{") or not initializer.ends_with("}"):
			continue
		var body := initializer.substr(1, initializer.length() - 2).strip_edges()
		if body.is_empty():
			continue
		var parts := _split_top_level(body)
		if parts.is_empty() or parts.size() % (expected_count + 1) != 0:
			return _error(index + 1, "A flattened multi-value Dictionary initializer requires exactly %d value(s) per key." % expected_count)
		var entries := PackedStringArray()
		var cursor := 0
		while cursor < parts.size():
			var key := parts[cursor].strip_edges()
			var values := PackedStringArray()
			for value_index in range(expected_count):
				values.append(parts[cursor + value_index + 1].strip_edges())
			entries.append("%s: [%s]" % [key, ", ".join(values)])
			cursor += expected_count + 1
		lines[index] = line.left(equals_index + 1) + " { " + ", ".join(entries) + " }"
	return {"success": true, "output": "\n".join(lines)}


static func _split_top_level(source: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var start := 0
	var round_depth := 0
	var square_depth := 0
	var brace_depth := 0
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
		if character == "\"" or character == "'":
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
		elif character == "," and round_depth == 0 and square_depth == 0 and brace_depth == 0:
			parts.append(source.substr(start, index - start))
			start = index + 1
	parts.append(source.substr(start))
	return parts


static func _without_comment(line: String) -> String:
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
		elif character == "\"" or character == "'":
			quote = character
		elif character == "#":
			return line.left(index)
	return line


static func _error(line: int, message: String) -> Dictionary:
	return {
		"success": false,
		"output": "",
		"line": line,
		"message": message
	}
