@tool
class_name GATEPPFunctionSpecificConstantConverter
extends RefCounted


static func convert(source: String) -> Dictionary:
	var mask := _mask_strings_and_comments(source)
	var declaration_regex := RegEx.create_from_string(
		"(?m)^([ \\t]*)const[ \\t]+([A-Za-z_][A-Za-z0-9_]*)(?:[ \\t]*:[ \\t]*([^=\\n]+?))?[ \\t]*=[ \\t]*\\("
	)
	var edits: Array[Dictionary] = []
	var generated_names := {}
	var function_replacements := {}
	var function_ranges := _get_function_ranges(source, mask)

	for match_ in declaration_regex.search_all(source):
		var start := match_.get_start()
		var opening := match_.get_end() - 1
		if mask.substr(start, match_.get_string().length()) != match_.get_string():
			continue
		var closing := _find_matching_parenthesis(source, opening)
		if closing < 0:
			return _error(source, opening, "Function-specific constant declaration is missing its closing ')'.")
		var suffix := source.substr(closing + 1)
		var suffix_match := RegEx.create_from_string("^[ \\t]*else[ \\t]+([^\\n#]+)").search(suffix)
		if suffix_match == null:
			return _error(source, closing + 1, "Function-specific constant declaration requires an 'else' fallback value.")
		var fallback := suffix_match.get_string(1).strip_edges()
		if fallback.is_empty():
			return _error(source, closing + 1, "Function-specific constant declaration requires a fallback value after 'else'.")
		var constant_name := match_.get_string(2)
		var indentation := match_.get_string(1)
		var type_name := String(match_.get_string(3)).strip_edges()
		var entries := _split_top_level(source.substr(opening + 1, closing - opening - 1))
		var specializations: Array[Dictionary] = []

		for entry in entries:
			var clean_entry := _without_comments(entry).strip_edges()
			if clean_entry.is_empty():
				continue
			var colon := _find_top_level_character(clean_entry, ":")
			if colon < 0:
				return _error(source, opening + 1, "Function-specific constant entries must use 'function_name(): value'.")
			var function_call := clean_entry.substr(0, colon).strip_edges()
			var value := clean_entry.substr(colon + 1).strip_edges()
			var function_match := RegEx.create_from_string("^([A-Za-z_][A-Za-z0-9_]*)[ \\t]*\\([ \\t]*\\)$").search(function_call)
			if function_match == null:
				return _error(source, opening + 1, "Invalid function-specific constant target: '%s'." % function_call)
			var function_name := function_match.get_string(1)
			if value.is_empty():
				return _error(source, opening + 1, "Function-specific constant value cannot be empty.")
			if not function_ranges.has(function_name):
				return _error(source, opening + 1, "Function-specific constant references unknown function '%s'." % function_name)
			var generated_name := function_name + constant_name
			if generated_names.has(generated_name) or _contains_identifier(mask, generated_name):
				return _error(source, start, "Generated function-specific constant '%s' conflicts with an existing identifier." % generated_name)
			generated_names[generated_name] = true
			specializations.append({
				"name": generated_name,
				"value": value,
				"function": function_name,
				"range": function_ranges[function_name]
			})

		var replacement := indentation + "const " + constant_name
		if not type_name.is_empty():
			replacement += ": " + type_name
		replacement += " = " + fallback
		for specialization in specializations:
			replacement += "\\n" + indentation + "const " + String(specialization.name)
			if not type_name.is_empty():
				replacement += ": " + type_name
			replacement += " = " + String(specialization.value)
			var function_range: Dictionary = specialization.range
			var function_name := String(specialization.function)
			if not function_replacements.has(function_name):
				function_replacements[function_name] = {"range": function_range, "constants": {}}
			function_replacements[function_name]["constants"][constant_name] = String(specialization.name)
		edits.append({
			"start": start,
			"end": closing + 1 + suffix_match.get_end(),
			"text": replacement
		})

	for function_name in function_replacements:
		var replacement_data: Dictionary = function_replacements[function_name]
		var function_range: Dictionary = replacement_data.range
		var body_start := int(function_range.start)
		var body_end := int(function_range.end)
		var rewritten := source.substr(body_start, body_end - body_start)
		for constant_name in replacement_data.constants:
			rewritten = _replace_identifier(rewritten, String(constant_name), String(replacement_data.constants[constant_name]))
		edits.append({"start": body_start, "end": body_end, "text": rewritten})
	edits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.start) > int(b.start)
	)
	var output := source
	for edit in edits:
		output = output.substr(0, int(edit.start)) + String(edit.text) + output.substr(int(edit.end))
	return {"success": true, "output": output, "line": 0, "message": ""}


static func _get_function_ranges(source: String, mask: String) -> Dictionary:
	var ranges := {}
	var lines := source.split("\\n", true)
	var offset := 0
	var declarations: Array[Dictionary] = []
	var function_regex := RegEx.create_from_string("^([ \\t]*)(?:static[ \\t]+)?func[ \\t]+(?:(?:[A-Za-z_][A-Za-z0-9_:.\\[\\], ]*)[ \\t]+)?([A-Za-z_][A-Za-z0-9_]*)[ \\t]*\\(")
	for line in lines:
		var masked_line := mask.substr(offset, line.length())
		var match_ := function_regex.search(masked_line)
		if match_ != null:
			declarations.append({
				"name": match_.get_string(2),
				"indent": _indent_width(match_.get_string(1)),
				"line_end": offset + line.length() + (1 if offset + line.length() < source.length() else 0)
			})
		offset += line.length() + 1

	for index in range(declarations.size()):
		var declaration: Dictionary = declarations[index]
		var body_start := int(declaration.line_end)
		var body_end := source.length()
		for next_index in range(index + 1, declarations.size()):
			var next: Dictionary = declarations[next_index]
			if int(next.indent) <= int(declaration.indent):
				body_end = _function_end(source, body_start, body_end, int(declaration.indent))
				break
		if ranges.has(declaration.name):
			ranges.erase(declaration.name)
			continue
		ranges[declaration.name] = {"start": body_start, "end": body_end}
	return ranges


static func _function_end(source: String, start: int, limit: int, indent: int) -> int:
	var offset := start
	for line in source.substr(start, limit - start).split("\\n", true):
		if not line.strip_edges().is_empty() and _indent_width(line) <= indent:
			return offset
		offset += line.length() + 1
	return limit


static func _indent_width(value: String) -> int:
	var width := 0
	for character in value:
		if character == " ":
			width += 1
		elif character == "\\t":
			width += 4
		else:
			break
	return width


static func _replace_identifier(source: String, identifier: String, replacement: String) -> String:
	var mask := _mask_strings_and_comments(source)
	var regex := RegEx.create_from_string("(?<![A-Za-z0-9_])" + identifier + "(?![A-Za-z0-9_])")
	var matches := regex.search_all(source)
	for index in range(matches.size() - 1, -1, -1):
		var match_: RegExMatch = matches[index]
		var start := match_.get_start()
		if mask.substr(start, identifier.length()) != identifier:
			continue
		source = source.substr(0, start) + replacement + source.substr(start + identifier.length())
	return source


static func _contains_identifier(source: String, identifier: String) -> bool:
	var regex := RegEx.create_from_string("(?<![A-Za-z0-9_])" + identifier + "(?![A-Za-z0-9_])")
	return regex.search(source) != null


static func _find_matching_parenthesis(source: String, opening: int) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(opening, source.length()):
		var character := source[index]
		if in_comment:
			if character == "\\n":
				in_comment = false
			continue
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			in_comment = true
		elif character == "\\"" or character == "'":
			quote = character
		elif character == "(":
			depth += 1
		elif character == ")":
			depth -= 1
			if depth == 0:
				return index
	return -1


static func _split_top_level(value: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var start := 0
	var round_depth := 0
	var square_depth := 0
	var brace_depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(value.length()):
		var character := value[index]
		if in_comment:
			if character == "\\n":
				in_comment = false
			continue
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			in_comment = true
		elif character == "\\"" or character == "'":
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
			parts.append(value.substr(start, index - start))
			start = index + 1
	parts.append(value.substr(start))
	return parts


static func _find_top_level_character(value: String, wanted: String) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	for index in range(value.length()):
		var character := value[index]
		if in_comment:
			if character == "\\n":
				in_comment = false
			continue
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			in_comment = true
		elif character == "\\"" or character == "'":
			quote = character
		elif character == "(":
			depth += 1
		elif character == ")":
			depth -= 1
		elif character == wanted and depth == 0:
			return index
	return -1


static func _without_comments(value: String) -> String:
	var output := ""
	var quote := ""
	var escaped := false
	var in_comment := false
	for character in value:
		if in_comment:
			if character == "\\n":
				in_comment = false
				output += character
			else:
				output += " "
			continue
		if not quote.is_empty():
			output += character
			if escaped:
				escaped = false
			elif character == "\\\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			in_comment = true
			output += " "
		else:
			output += character
			if character == "\\"" or character == "'":
				quote = character
	return output


static func _mask_strings_and_comments(source: String) -> String:
	var output := ""
	var quote := ""
	var escaped := false
	var in_comment := false
	for character in source:
		if in_comment:
			if character == "\\n":
				in_comment = false
				output += "\\n"
			else:
				output += " "
			continue
		if not quote.is_empty():
			output += " "
			if escaped:
				escaped = false
			elif character == "\\\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			in_comment = true
			output += " "
		elif character == "\\"" or character == "'":
			quote = character
			output += " "
		else:
			output += character
	return output


static func _error(source: String, position: int, message: String) -> Dictionary:
	return {
		"success": false,
		"output": "",
		"line": source.substr(0, position).count("\\n") + 1,
		"message": message
	}
