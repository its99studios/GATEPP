@tool
class_name GATEPPMultiValueDictionaryConverter
extends RefCounted


## Converts declarations, literal initializers, and indexed access for GATE++ multi-value
## dictionaries. Runtime validation and mutation rewriting are handled by later passes.
static func convert(source: String) -> Dictionary:
	var validation := _validate_annotations(source)
	if not bool(validation.get("success", false)):
		return validation

	var initializer_result := _convert_initializers(source)
	if not bool(initializer_result.get("success", false)):
		return initializer_result

	var assignment_result := _convert_assignments(String(initializer_result["output"]))
	if not bool(assignment_result.get("success", false)):
		return assignment_result

	var method_result := _convert_mutating_methods(String(assignment_result["output"]))
	if not bool(method_result.get("success", false)):
		return method_result

	var access_result := _convert_accesses(String(method_result["output"]))
	if not bool(access_result.get("success", false)):
		return access_result

	return {
		"success": true,
		"output": _replace_annotations(String(access_result["output"])),
		"message": "",
		"line": 0
	}


## Rewrites whole-entry and indexed assignments. Validation is performed by generated
## runtime helpers because assignment values may not be known at compile time.
static func _convert_assignments(source: String) -> Dictionary:
	var declarations := _get_multi_value_declarations(source)
	if declarations.is_empty():
		return {"success": true, "output": source}

	var lines := source.split("\n", true)
	var did_rewrite := false
	var assignment_regex := RegEx.new()
	assignment_regex.compile("^(\\s*)([A-Za-z_][A-Za-z0-9_]*)\\[")
	for line_index in range(lines.size()):
		var line: String = lines[line_index]
		var code := _without_comment(line)
		var match := assignment_regex.search(code)
		if match == null:
			continue
		var variable_name := match.get_string(2)
		if not declarations.has(variable_name):
			continue
		var opening_index := match.get_end() - 1
		var closing_index := _find_matching_bracket(code, opening_index)
		if closing_index < 0:
			continue
		var remainder := code.substr(closing_index + 1).strip_edges()
		if not remainder.begins_with("=") or remainder.begins_with("=="):
			continue
		var assigned_value := remainder.substr(1).strip_edges()
		if assigned_value.is_empty():
			return _error(line_index + 1, "A Multi-value Dictionary assignment requires a value.")
		var access_parts := _split_top_level(code.substr(opening_index + 1, closing_index - opening_index - 1))
		if access_parts.is_empty() or access_parts.size() > 2:
			return _error(line_index + 1, "Multi-value Dictionary assignment accepts a key and an optional value index.")
		var declaration: Dictionary = declarations[variable_name]
		var expected_types: PackedStringArray = declaration["value_types"]
		var quoted_types := PackedStringArray()
		for value_type in expected_types:
			quoted_types.append(_quote_string(value_type))
		var types_literal := "[%s]" % ", ".join(quoted_types)
		var key_type := _quote_string(String(declaration["key_type"]))
		var key_expression := access_parts[0].strip_edges()
		var helper_call := ""
		if access_parts.size() == 1:
			if not assigned_value.begins_with("[") or not assigned_value.ends_with("]"):
				return _error(line_index + 1, "Whole-entry assignment requires an array containing every declared value.")
			helper_call = "_gatepp_set_multi_value_entry(%s, %s, %s, %s, %s)" % [variable_name, key_expression, assigned_value, types_literal, key_type]
		else:
			var value_index := access_parts[1].strip_edges()
			if value_index.is_empty():
				return _error(line_index + 1, "A Multi-value Dictionary value index cannot be empty.")
			helper_call = "_gatepp_set_multi_value_item(%s, %s, %s, %s, %s, %s)" % [variable_name, key_expression, value_index, assigned_value, types_literal, key_type]
		lines[line_index] = match.get_string(1) + helper_call + line.substr(code.length())
		did_rewrite = true

	if did_rewrite:
		lines.append_array(_runtime_assignment_helpers())
	return {"success": true, "output": "\n".join(lines)}


## Routes mutating native Dictionary methods through validation helpers.
## This pass intentionally handles direct, single-line calls on declared variables.
static func _convert_mutating_methods(source: String) -> Dictionary:
	var declarations := _get_multi_value_declarations(source)
	if declarations.is_empty():
		return {"success": true, "output": source}

	var lines := source.split("\n", true)
	var did_rewrite := false
	for line_index in range(lines.size()):
		var code := _without_comment(lines[line_index])
		var rewritten := ""
		var cursor := 0
		while cursor < code.length():
			var receiver := ""
			var method_name := ""
			for variable_name in declarations:
				for candidate in ["merge", "assign", "get_or_add"]:
					var token := variable_name + "." + candidate + "("
					if code.substr(cursor).begins_with(token):
						var before := code.substr(0, cursor)
						if before.is_empty() or not _is_identifier_character(before[before.length() - 1]):
							receiver = variable_name
							method_name = candidate
							break
				if not receiver.is_empty():
					break
			if receiver.is_empty():
				rewritten += code[cursor]
				cursor += 1
				continue

			var opening := cursor + receiver.length() + method_name.length() + 2
			var closing := _find_matching_parenthesis(code, opening)
			if closing < 0:
				rewritten += code[cursor]
				cursor += 1
				continue
			var args := _split_top_level(code.substr(opening + 1, closing - opening - 1))
			var declaration: Dictionary = declarations[receiver]
			var quoted_types := PackedStringArray()
			for value_type in declaration["value_types"]:
				quoted_types.append(_quote_string(String(value_type)))
			var types_literal := "[%s]" % ", ".join(quoted_types)
			var key_type := _quote_string(String(declaration["key_type"]))
			var helper := ""
			if method_name == "merge":
				if args.size() < 1 or args.size() > 2:
					return _error(line_index + 1, "merge() accepts a Dictionary and an optional overwrite flag.")
				var overwrite := "false" if args.size() == 1 else args[1].strip_edges()
				helper = "_gatepp_merge_multi_value_dictionary(%s, %s, %s, %s, %s)" % [receiver, args[0].strip_edges(), overwrite, types_literal, key_type]
			elif method_name == "assign":
				if args.size() != 1:
					return _error(line_index + 1, "assign() accepts exactly one Dictionary.")
				helper = "_gatepp_assign_multi_value_dictionary(%s, %s, %s, %s)" % [receiver, args[0].strip_edges(), types_literal, key_type]
			else:
				if args.size() != 2:
					return _error(line_index + 1, "get_or_add() accepts a key and a default value.")
				helper = "_gatepp_get_or_add_multi_value_entry(%s, %s, %s, %s, %s)" % [receiver, args[0].strip_edges(), args[1].strip_edges(), types_literal, key_type]
			rewritten += helper
			cursor = closing + 1
			did_rewrite = true
		var comment := lines[line_index].substr(code.length())
		lines[line_index] = rewritten + comment

	if did_rewrite:
		lines.append_array(_runtime_mutation_helpers(source.contains("static func _gatepp_matches_multi_value_type")))
	return {"success": true, "output": "\n".join(lines)}


static func _find_matching_parenthesis(source: String, opening_index: int) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	for index in range(opening_index, source.length()):
		var character := source[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "\\"" or character == "'":
			quote = character
		elif character == "(":
			depth += 1
		elif character == ")":
			depth -= 1
			if depth == 0:
				return index
	return -1


static func _runtime_mutation_helpers(has_type_matcher: bool) -> PackedStringArray:
	var helpers := PackedStringArray()
	if not has_type_matcher:
		helpers.append_array(PackedStringArray([
		"static func _gatepp_matches_multi_value_type(value: Variant, expected_type: String) -> bool:",
		"\tif expected_type == \\\"Variant\\\":",
		"\t\treturn true",
		"\tif type_string(typeof(value)) == expected_type:",
		"\t\treturn true",
		"\tif value is Object:",
		"\t\treturn value.get_class() == expected_type or ClassDB.is_parent_class(value.get_class(), expected_type)",
		"\treturn false",
		""
		]))
	helpers.append_array(PackedStringArray([
		"",
		"static func _gatepp_matches_multi_value_type(value: Variant, expected_type: String) -> bool:",
		"\tif expected_type == \\\"Variant\\\":",
		"\t\treturn true",
		"\tif type_string(typeof(value)) == expected_type:",
		"\t\treturn true",
		"\tif value is Object:",
		"\t\treturn value.get_class() == expected_type or ClassDB.is_parent_class(value.get_class(), expected_type)",
		"\treturn false",
		"",
		"static func _gatepp_validate_multi_value_dictionary(source: Variant, expected_types: Array, expected_key_type: String) -> bool:",
		"\tif not source is Dictionary:",
		"\t\tpush_error(\\\"GATE++: Multi-value Dictionary mutation requires a Dictionary.\\\")",
		"\t\treturn false",
		"\tfor key in source:",
		"\t\tif not _gatepp_matches_multi_value_type(key, expected_key_type):",
		"\t\t\tpush_error(\\\"GATE++: Multi-value Dictionary key type mismatch. Expected %s.\\\" % expected_key_type)",
		"\t\t\treturn false",
		"\t\tvar values: Variant = source[key]",
		"\t\tif not values is Array or values.size() != expected_types.size():",
		"\t\t\tpush_error(\\\"GATE++: Multi-value Dictionary entry requires exactly %d value(s).\\\" % expected_types.size())",
		"\t\t\treturn false",
		"\t\tfor index in range(expected_types.size()):",
		"\t\t\tif not _gatepp_matches_multi_value_type(values[index], String(expected_types[index])):",
		"\t\t\t\tpush_error(\\\"GATE++: Multi-value Dictionary value %d has the wrong type; expected %s.\\\" % [index, expected_types[index]])",
		"\t\t\t\treturn false",
		"\treturn true",
		"",
		"static func _gatepp_merge_multi_value_dictionary(target: Dictionary, source: Variant, overwrite: bool, expected_types: Array, expected_key_type: String) -> void:",
		"\tif _gatepp_validate_multi_value_dictionary(source, expected_types, expected_key_type):",
		"\t\ttarget.merge(source, overwrite)",
		"",
		"static func _gatepp_assign_multi_value_dictionary(target: Dictionary, source: Variant, expected_types: Array, expected_key_type: String) -> void:",
		"\tif _gatepp_validate_multi_value_dictionary(source, expected_types, expected_key_type):",
		"\t\ttarget.assign(source)",
		"",
		"static func _gatepp_get_or_add_multi_value_entry(target: Dictionary, key: Variant, default_value: Variant, expected_types: Array, expected_key_type: String) -> Variant:",
		"\tif not _gatepp_matches_multi_value_type(key, expected_key_type):",
		"\t\tpush_error(\\\"GATE++: Multi-value Dictionary key type mismatch. Expected %s.\\\" % expected_key_type)",
		"\t\treturn null",
		"\tif target.has(key):",
		"\t\treturn target[key]",
		"\tvar candidate := {key: default_value}",
		"\tif not _gatepp_validate_multi_value_dictionary(candidate, expected_types, expected_key_type):",
		"\t\treturn null",
		"\ttarget[key] = default_value",
		"\treturn target[key]"
	]))
	return helpers


static func _get_multi_value_declarations(source: String) -> Dictionary:
	var declarations: Dictionary = {}
	var regex := RegEx.new()
	regex.compile("\\b([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*Dictionary\\[([^\\]:]+):([^\\]]+)\\]")
	for item in regex.search_all(source):
		var value_types := PackedStringArray()
		for value_type in item.get_string(3).split(",", false):
			value_types.append(value_type.strip_edges())
		if value_types.size() > 1:
			declarations[item.get_string(1)] = {
				"key_type": item.get_string(2).strip_edges(),
				"value_types": value_types
			}
	return declarations


static func _quote_string(value: String) -> String:
	return JSON.stringify(value)


static func _runtime_assignment_helpers() -> PackedStringArray:
	return PackedStringArray([
		"",
		"static func _gatepp_matches_multi_value_type(value: Variant, expected_type: String) -> bool:",
		"\tif expected_type == \"Variant\":",
		"\t\treturn true",
		"\tif type_string(typeof(value)) == expected_type:",
		"\t\treturn true",
		"\tif value is Object:",
		"\t\treturn value.get_class() == expected_type or ClassDB.is_parent_class(value.get_class(), expected_type)",
		"\treturn false",
		"",
		"static func _gatepp_set_multi_value_entry(target: Dictionary, key: Variant, values: Variant, expected_types: Array, expected_key_type: String) -> void:",
		"\tif not _gatepp_matches_multi_value_type(key, expected_key_type):",
		"\t\tpush_error(\"GATE++: Multi-value Dictionary key type mismatch. Expected %s.\" % expected_key_type)",
		"\t\treturn",
		"\tif not values is Array or values.size() != expected_types.size():",
		"\t\tpush_error(\"GATE++: Multi-value Dictionary entry requires exactly %d value(s).\" % expected_types.size())",
		"\t\treturn",
		"\tfor index in range(expected_types.size()):",
		"\t\tif not _gatepp_matches_multi_value_type(values[index], String(expected_types[index])):",
		"\t\t\tpush_error(\"GATE++: Multi-value Dictionary value %d has the wrong type; expected %s.\" % [index, expected_types[index]])",
		"\t\t\treturn",
		"\ttarget[key] = values",
		"",
		"static func _gatepp_set_multi_value_item(target: Dictionary, key: Variant, value_index: Variant, value: Variant, expected_types: Array, expected_key_type: String) -> void:",
		"\tif not _gatepp_matches_multi_value_type(key, expected_key_type):",
		"\t\tpush_error(\"GATE++: Multi-value Dictionary key type mismatch. Expected %s.\" % expected_key_type)",
		"\t\treturn",
		"\tif not target.has(key):",
		"\t\tpush_error(\"GATE++: Multi-value Dictionary key does not exist.\")",
		"\t\treturn",
		"\tif not value_index is int or value_index < 0 or value_index >= expected_types.size():",
		"\t\tpush_error(\"GATE++: Multi-value Dictionary value index is out of range.\")",
		"\t\treturn",
		"\tif not _gatepp_matches_multi_value_type(value, String(expected_types[value_index])):",
		"\t\tpush_error(\"GATE++: Multi-value Dictionary value %d has the wrong type; expected %s.\" % [value_index, expected_types[value_index]])",
		"\t\treturn",
		"\ttarget[key][value_index] = value"
	])


## Rewrites indexed access for variables/parameters declared with a multi-value
## Dictionary annotation. Ordinary dictionaries are deliberately untouched.
static func _convert_accesses(source: String) -> Dictionary:
	var multi_value_names := _get_multi_value_names(source)
	if multi_value_names.is_empty():
		return {"success": true, "output": source}

	var output_lines := source.split("\n", true)
	for line_index in range(output_lines.size()):
		var line: String = output_lines[line_index]
		var code := _without_comment(line)
		var rewritten := ""
		var cursor := 0
		var quote := ""
		var escaped := false
		while cursor < code.length():
			var character := code[cursor]
			if not quote.is_empty():
				rewritten += character
				if escaped:
					escaped = false
				elif character == "\\":
					escaped = true
				elif character == quote:
					quote = ""
				cursor += 1
				continue
			if character == "\"" or character == "'":
				quote = character
				rewritten += character
				cursor += 1
				continue

			var matched_name := ""
			for variable_name in multi_value_names:
				if code.substr(cursor).begins_with(variable_name + "["):
					var preceding := code.substr(0, cursor)
					if preceding.is_empty() or not _is_identifier_character(preceding[preceding.length() - 1]):
						matched_name = variable_name
						break
			if matched_name.is_empty():
				rewritten += character
				cursor += 1
				continue

			var bracket_start := cursor + matched_name.length()
			var bracket_end := _find_matching_bracket(code, bracket_start)
			if bracket_end < 0:
				rewritten += character
				cursor += 1
				continue
			var access_content := code.substr(bracket_start + 1, bracket_end - bracket_start - 1)
			var access_parts := _split_top_level(access_content)
			var key_expression := access_content.strip_edges()
			var value_index := "0"
			if access_parts.size() > 1:
				if access_parts.size() != 2:
					return _error(line_index + 1, "Multi-value Dictionary access accepts only a key and one value index.")
				key_expression = access_parts[0].strip_edges()
				value_index = access_parts[1].strip_edges()
				if value_index.is_empty():
					return _error(line_index + 1, "A Multi-value Dictionary value index cannot be empty.")

			var replacement_text := matched_name + "[" + key_expression + "]"
			var after_access := code.substr(bracket_end + 1)
			if after_access.begins_with(".all()"):
				var after_all := after_access.substr(6)
				if after_all.begins_with("["):
					return _error(line_index + 1, ".all() is terminal; use .all().duplicate() to duplicate the complete value array.")
				cursor = bracket_end + 1 + 6
			else:
				replacement_text += "[" + value_index + "]"
				cursor = bracket_end + 1
			rewritten += replacement_text

		var comment := line.substr(code.length())
		output_lines[line_index] = rewritten + comment

	return {"success": true, "output": "\n".join(output_lines)}


static func _get_multi_value_names(source: String) -> PackedStringArray:
	var names := PackedStringArray()
	var regex := RegEx.new()
	regex.compile("\\b([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*Dictionary\\[([^\\]:]+):([^\\]]+)\\]")
	for item in regex.search_all(source):
		if item.get_string(3).split(",", false).size() > 1:
			var name := item.get_string(1)
			if not names.has(name):
				names.append(name)
	return names


static func _find_matching_bracket(source: String, opening_index: int) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	for index in range(opening_index, source.length()):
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
		elif character == "[":
			depth += 1
		elif character == "]":
			depth -= 1
			if depth == 0:
				return index
	return -1


static func _is_identifier_character(character: String) -> bool:
	return character == "_" or (character >= "a" and character <= "z") or (character >= "A" and character <= "Z") or (character >= "0" and character <= "9")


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
	var lines := source.split("\n", true)
	for index in range(lines.size()):
		var line: String = lines[index]
		var comment_index := line.find("#")
		var code := line if comment_index < 0 else line.left(comment_index)
		var comment := "" if comment_index < 0 else line.substr(comment_index)
		var matches := regex.search_all(code)
		for match_index in range(matches.size() - 1, -1, -1):
			var item: RegExMatch = matches[match_index]
			var value_types := item.get_string(2).split(",", false)
			var replacement_text := "Dictionary"
			if value_types.size() == 1:
				replacement_text = "Dictionary[%s, %s]" % [item.get_string(1).strip_edges(), value_types[0].strip_edges()]
			code = code.substr(0, item.get_start()) + replacement_text + code.substr(item.get_end())
		lines[index] = code + comment
	return "\n".join(lines)

static func _convert_initializers(source: String) -> Dictionary:
	# Handles one-line dictionary literals. Commas nested in expressions and arrays
	# are ignored by the top-level splitter.
	var lines := source.split("\n", true)
	for index in range(lines.size()):
		var line: String = lines[index]
		var annotation_regex := RegEx.new()
		annotation_regex.compile("Dictionary\\[([^\\]:]+):([^\\]]+)\\]")
		var annotation := annotation_regex.search(_without_comment(line))
		if annotation == null:
			continue
		var value_types := annotation.get_string(2).split(",", false)
		var expected_count := value_types.size()
		# A one-value annotation is ordinary typed-dictionary syntax.
		if expected_count == 1:
			continue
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
		var all_array_entries := true
		for part in parts:
			var colon_position := _find_top_level_colon(part)
			if colon_position < 0 or not part.substr(colon_position + 1).strip_edges().begins_with("["):
				all_array_entries = false
				break
		if all_array_entries:
			for part in parts:
				var colon_position := _find_top_level_colon(part)
				var value_expression := part.substr(colon_position + 1).strip_edges()
				if not value_expression.ends_with("]"):
					return _error(index + 1, "Each multi-value Dictionary entry must contain an array of exactly %d value(s)." % expected_count)
				var entry_values := _split_top_level(value_expression.substr(1, value_expression.length() - 2))
				if entry_values.size() != expected_count:
					return _error(index + 1, "Each multi-value Dictionary entry requires exactly %d value(s)." % expected_count)
			continue
		var entries := PackedStringArray()
		var cursor := 0
		while cursor < parts.size():
			var key_value := parts[cursor].strip_edges()
			var colon_index := _find_top_level_colon(key_value)
			if colon_index < 0:
				return _error(index + 1, "Expected a key:value pair at the start of each multi-value Dictionary entry.")
			var key := key_value.left(colon_index).strip_edges()
			var values := PackedStringArray([key_value.substr(colon_index + 1).strip_edges()])
			for value_index in range(expected_count - 1):
				if cursor + value_index + 1 >= parts.size():
					return _error(index + 1, "A flattened multi-value Dictionary initializer requires exactly %d value(s) per key." % expected_count)
				values.append(parts[cursor + value_index + 1].strip_edges())
			if values.has(""):
				return _error(index + 1, "A flattened multi-value Dictionary initializer cannot contain an empty value.")
			entries.append("%s: [%s]" % [key, ", ".join(values)])
			cursor += expected_count
		lines[index] = line.left(equals_index + 1) + " { " + ", ".join(entries) + " }"
	return {"success": true, "output": "\n".join(lines)}


static func _has_top_level_colon(source: String) -> bool:
	return _find_top_level_colon(source) >= 0


static func _find_top_level_colon(source: String) -> int:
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
			elif character == "\\\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "\\\"" or character == "'":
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
		elif character == ":" and round_depth == 0 and square_depth == 0 and brace_depth == 0:
			return index
	return -1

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
