@tool
class_name GATEPPAutoinitConverter
extends RefCounted


static var _annotation_regex: RegEx
static var _identifier_regex: RegEx
static var _init_regex: RegEx
static var _type_first_regex: RegEx


static func convert(source: String) -> Dictionary:
	_ensure_regexes()

	var lines := source.split("\n", true)
	var annotation_index := -1
	var parameters: Array[Dictionary] = []

	for index in range(lines.size()):
		var trimmed := lines[index].strip_edges()
		if not trimmed.begins_with("@autoinit"):
			continue

		if annotation_index >= 0:
			return _failure(index + 1, "Only one @autoinit annotation is allowed per file.")

		var match_result := _annotation_regex.search(trimmed)
		if match_result == null:
			return _failure(index + 1, "Invalid @autoinit syntax. Expected @autoinit(name: Type, ...).")

		annotation_index = index
		var parameter_result := _parse_parameters(match_result.get_string(1))
		if not bool(parameter_result.get("success", false)):
			return _failure(index + 1, String(parameter_result.get("message", "Invalid @autoinit parameters.")))
		parameters = parameter_result.get("parameters", [])

	if annotation_index < 0:
		return {
			"success": true,
			"output": source,
			"line": 0,
			"message": ""
		}

	var extends_index := -1
	for index in range(lines.size()):
		if lines[index].strip_edges().begins_with("extends "):
			extends_index = index
			break

	if extends_index < 0 or annotation_index <= extends_index:
		return _failure(
			annotation_index + 1,
			"@autoinit must be declared after the class's extends statement."
		)

	for index in range(lines.size()):
		if _init_regex.search(lines[index].strip_edges()) != null:
			return _failure(index + 1, "@autoinit cannot be used in a file that defines its own _init().")

	var declared_variables := _find_class_variables(lines)
	for parameter in parameters:
		var variable_name := String(parameter["name"])
		if not declared_variables.has(variable_name):
			return _failure(
				annotation_index + 1,
				"@autoinit variable '%s' is not declared in this file." % variable_name
			)

	lines.remove_at(annotation_index)

	var insertion_index := extends_index
	if annotation_index < extends_index:
		insertion_index -= 1
	insertion_index += 1

	var generated := PackedStringArray()
	var signature_parts := PackedStringArray()
	for parameter in parameters:
		signature_parts.append("%s: %s" % [parameter["name"], parameter["type"]])
	generated.append("func _init(%s):" % ", ".join(signature_parts))
	for parameter in parameters:
		var variable_name := String(parameter["name"])
		generated.append("\tself.%s = %s" % [variable_name, variable_name])

	if insertion_index > 0 and not lines[insertion_index - 1].strip_edges().is_empty():
		generated.insert(0, "")

	for index in range(generated.size()):
		lines.insert(insertion_index + index, generated[index])

	var after_generated := insertion_index + generated.size()
	if after_generated < lines.size() and not lines[after_generated].strip_edges().is_empty():
		lines.insert(after_generated, "")

	return {
		"success": true,
		"output": "\n".join(lines),
		"line": 0,
		"message": ""
	}


static func _parse_parameters(raw_parameters: String) -> Dictionary:
	var parts := _split_parameters(raw_parameters)
	if parts.is_empty():
		return {
			"success": false,
			"message": "@autoinit requires at least one variable and type."
		}

	var parameters: Array[Dictionary] = []
	for part in parts:
		var separator := part.find(":")
		if separator < 0:
			return {
				"success": false,
				"message": "Each @autoinit parameter must use name: Type syntax."
			}

		var variable_name := part.left(separator).strip_edges()
		var variable_type := part.substr(separator + 1).strip_edges()
		if _identifier_regex.search(variable_name) == null or variable_type.is_empty():
			return {
				"success": false,
				"message": "Each @autoinit parameter must have a valid name and type."
			}

		parameters.append({
			"name": variable_name,
			"type": variable_type
		})

	return {
		"success": true,
		"parameters": parameters
	}


static func _split_parameters(raw_parameters: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var start := 0
	var depth := 0
	var quote := ""
	var escaped := false

	for index in range(raw_parameters.length()):
		var character := raw_parameters[index]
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
		elif character == "[" or character == "(":
			depth += 1
		elif character == "]" or character == ")":
			depth -= 1
		elif character == "," and depth == 0:
			parts.append(raw_parameters.substr(start, index - start).strip_edges())
			start = index + 1

	var final_part := raw_parameters.substr(start).strip_edges()
	if not final_part.is_empty():
		parts.append(final_part)
	return parts


static func _find_class_variables(lines: PackedStringArray) -> PackedStringArray:
	var variables := PackedStringArray()
	for line in lines:
		if line.is_empty() or line.begins_with(" ") or line.begins_with("\t"):
			continue

		var code := line.split("#", false, 1)[0].strip_edges()
		if code.begins_with("public "):
			code = code.trim_prefix("public ")
		elif code.begins_with("private "):
			code = code.trim_prefix("private ")
		elif code.begins_with("pub "):
			code = code.trim_prefix("pub ")
		elif code.begins_with("priv "):
			code = code.trim_prefix("priv ")

		var variable_match := RegEx.create_from_string("^var\\s+([A-Za-z_][A-Za-z0-9_]*)").search(code)
		if variable_match != null:
			variables.append(variable_match.get_string(1))
			continue

		if _type_first_regex.search(code) != null:
			var match_result := _type_first_regex.search(code)
			variables.append(match_result.get_string(2))

	return variables


static func _failure(line: int, message: String) -> Dictionary:
	return {
		"success": false,
		"output": "",
		"line": line,
		"message": message
	}


static func _ensure_regexes() -> void:
	if _annotation_regex == null:
		_annotation_regex = RegEx.create_from_string("^@autoinit\\((.*)\\)\\s*(?:#.*)?$")
	if _identifier_regex == null:
		_identifier_regex = RegEx.create_from_string("^[A-Za-z_][A-Za-z0-9_]*$")
	if _init_regex == null:
		_init_regex = RegEx.create_from_string("^(?:static\\s+)?func\\s+(?:[A-Za-z_][A-Za-z0-9_?\\[\\]]*\\s+)?_init\\s*\\(")
	if _type_first_regex == null:
		_type_first_regex = RegEx.create_from_string("^([A-Za-z_][A-Za-z0-9_?\\[\\]]*)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?:=|$)")
