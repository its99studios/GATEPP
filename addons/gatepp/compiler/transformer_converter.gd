@tool
class_name GATEPPTransformerConverter
extends RefCounted

const HEADER := "^[ \\t]*transformer\\s+(part|additive|whole)\\s+(.+?)\\s*(->\\s*([^:{]+)|\\{)\\s*:?\\s*$"


static func convert(source: String) -> Dictionary:
	var lines := source.split("\n", true)
	var output := PackedStringArray()
	var available_names: Dictionary = {}
	var index := 0
	while index < lines.size():
		var line := String(lines[index])
		var header := _parse_header(line)
		if header.is_empty():
			if line.strip_edges().begins_with("transformer"):
				return _failure("Invalid Transformer declaration header.", index + 1)
			output.append(line)
			index += 1
			continue
		if String(header.mode) in ["part", "additive"] and String(header.input_type) not in ["String", "int", "float", "BigInt"]:
			return _failure("The selected mode requires a String, int, float, or BigInt input type.", index + 1)
		var declaration_line := index + 1
		var body: Array[String] = []
		if bool(header.get("c_block", false)):
			index += 1
			while index < lines.size() and String(lines[index]).strip_edges() != "}":
				body.append(String(lines[index]))
				index += 1
			if index >= lines.size():
				return _failure("Unclosed Transformer C-block.", declaration_line)
		else:
			var base_indent := _indent(line)
			index += 1
			while index < lines.size():
				var candidate := String(lines[index])
				if candidate.strip_edges().is_empty():
					body.append(candidate)
					index += 1
					continue
				if _indent(candidate) <= base_indent:
					break
				body.append(candidate)
				index += 1
		var parsed := _parse_body(body, String(header.name), String(header.input_type), String(header.output_type))
		if not bool(parsed.get("success", false)):
			return _failure(String(parsed.get("message", "Invalid Transformer declaration.")), declaration_line + int(parsed.get("line", 1)))
		var parent_name := String(parsed.get("parent", "null"))
		if parent_name != "null" and (not available_names.has(parent_name) or parent_name == String(header.name)):
			return _failure("Transformer inheritance references an unknown or self-referential Transformer.", declaration_line)
		var initializer := "var %s = GATEPPTransformer.new(%s, %s, %s, %s, %s, %s)" % [
			JSON.stringify(String(header.mode)),
			JSON.stringify(String(header.input_type)),
			JSON.stringify(String(header.output_type)),
			_mapping_literal(Array(parsed.get("mappings", []))),
			String(parsed.get("fallback", "null")),
			String(parsed.get("parent", "null"))
		]
		output.append(initializer)
		available_names[String(header.name)] = true
		for _body_line in body:
			output.append("")
		if bool(header.get("c_block", false)):
			output.append("")
			index += 1
	return {"success": true, "output": "\n".join(output)}


static func _parse_header(line: String) -> Dictionary:
	var clean := line.strip_edges()
	if not clean.begins_with("transformer "):
		return {}
	var c_block := clean.ends_with("{")
	var content := clean.trim_prefix("transformer ").trim_suffix("{").strip_edges()
	var mode := content.get_slice(" ", 0)
	if mode not in ["part", "additive", "whole"]:
		return {}
	content = content.substr(mode.length()).strip_edges()
	var input_type := ""
	var output_type := ""
	var name := ""
	if c_block:
		var tokens := content.split(" ", false)
		if tokens.size() == 2:
			output_type = tokens[0]
			name = tokens[1]
			input_type = output_type
		elif tokens.size() == 3:
			input_type = tokens[0]
			output_type = tokens[1]
			name = tokens[2]
		else:
			return {}
	else:
		var arrow := content.find("->")
		if arrow < 0:
			return {}
		var left := content.left(arrow).strip_edges()
		output_type = content.substr(arrow + 2).strip_edges().trim_suffix(":").strip_edges()
		var tokens := left.split(" ", false)
		if tokens.size() == 1:
			name = tokens[0]
			input_type = output_type
		elif tokens.size() == 2:
			input_type = tokens[0]
			name = tokens[1]
		else:
			return {}
	if not _identifier(name) or not _supported_type(input_type) or not _supported_type(output_type):
		return {}
	return {
		"mode": mode,
		"name": name,
		"input_type": input_type,
		"output_type": output_type,
		"c_block": c_block
	}


static func _parse_body(body: Array[String], name: String, input_type: String, output_type: String) -> Dictionary:
	var mappings: Array[Dictionary] = []
	var fallback := ""
	var has_fallback := false
	var parent := "null"
	var ranges: Array[Vector2] = []
	for line_index in range(body.size()):
		var line := String(body[line_index]).strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		if line.begins_with("super."):
			var parent_name := line.trim_prefix("super.").strip_edges()
			if not _identifier(parent_name) or parent != "null":
				return {"success": false, "line": line_index + 1, "message": "Invalid Transformer inheritance reference."}
			parent = parent_name
			continue
		var separator := line.find("->")
		if separator < 0:
			separator = line.find(":")
		if separator < 0:
			return {"success": false, "line": line_index + 1, "message": "Expected a Transformer mapping using '->' or ':'."}
		var key := line.left(separator).strip_edges()
		var value := line.substr(separator + (2 if line.substr(separator, 2) == "->" else 1)).strip_edges()
		value = value.split("#", false)[0].strip_edges()
		if value.is_empty():
			return {"success": false, "line": line_index + 1, "message": "Transformer mapping value cannot be empty."}
		if key == "else":
			if has_fallback:
				return {"success": false, "line": line_index + 1, "message": "A Transformer must declare exactly one else fallback."}
			var fallback_value := _mapping_value(value)
			if String(fallback_value.expression).is_empty():
				return {"success": false, "line": line_index + 1, "message": "Transformer fallback value cannot be empty."}
			fallback = "{\\"value\\": %s, \\"multiplier\\": %s}" % [_value_literal(fallback_value), str(bool(fallback_value.multiplier))]
			has_fallback = true
			continue
		if value.is_empty():
			return {"success": false, "line": line_index + 1, "message": "Transformer mapping value cannot be empty."}
		if key.is_empty():
			return {"success": false, "line": line_index + 1, "message": "Transformer mapping key cannot be empty."}
		var mapping_value := _mapping_value(value)
		if String(mapping_value.expression).is_empty():
			return {"success": false, "line": line_index + 1, "message": "Transformer mapping value cannot be empty."}
		var range_separator := -1
		for character_index in range(1, key.length()):
			if key[character_index] == "-":
				range_separator = character_index
				break
		if range_separator >= 0 and input_type in ["int", "float"]:
			var lower_text := key.left(range_separator).strip_edges()
			var upper_text := key.substr(range_separator + 1).strip_edges()
			if not lower_text.is_valid_float() or not upper_text.is_valid_float():
				return {"success": false, "line": line_index + 1, "message": "Invalid Transformer range."}
			var lower := float(lower_text)
			var upper := float(upper_text)
			for existing in ranges:
				if lower <= existing.y and upper >= existing.x:
					return {"success": false, "line": line_index + 1, "message": "Transformer ranges cannot overlap."}
			ranges.append(Vector2(lower, upper))
			mappings.append({"range": true, "from": lower, "to": upper, "value": _value_literal(mapping_value), "multiplier": mapping_value.multiplier})
		else:
			var key_expression := key
			if input_type == "String" and not (key.begins_with("\"") or key.begins_with("'")):
				return {"success": false, "line": line_index + 1, "message": "String Transformer keys must be quoted."}
			for existing in mappings:
				if not bool(existing.get("range", false)) and String(existing.get("key", "")) == key_expression:
					return {"success": false, "line": line_index + 1, "message": "Duplicate Transformer mapping key."}
			mappings.append({"key": key_expression, "value": _value_literal(mapping_value), "multiplier": mapping_value.multiplier})
	if not has_fallback:
		return {"success": false, "line": maxi(1, body.size()), "message": "A Transformer must declare exactly one else fallback."}
	return {"success": true, "mappings": mappings, "fallback": fallback, "parent": parent}


static func _mapping_value(value: String) -> Dictionary:
	var multiplier := value.ends_with("x")
	var expression := value.trim_suffix("x").strip_edges() if multiplier else value
	return {"expression": expression, "multiplier": multiplier}


static func _failure(message: String, line: int) -> Dictionary:
	return {"success": false, "message": message, "line": line}


static func _indent(line: String) -> int:
	var count := 0
	for character in line:
		if character == "\t":
			count += 1
		elif character == " ":
			count += 1
		else:
			break
	return count


static func _identifier(value: String) -> bool:
	return value.is_valid_identifier()


static func _supported_type(value: String) -> bool:
	return value in ["String", "int", "float", "BigInt", "bool", "Variant", "StringName"] or value.is_valid_identifier()

static func _value_literal(mapping: Dictionary) -> String:
	return String(mapping.expression)


static func _mapping_literal(mappings: Array) -> String:
	var entries := PackedStringArray()
	for mapping in mappings:
		var fields := PackedStringArray()
		for key in mapping:
			var value: Variant = mapping[key]
			var rendered := String(value) if key in ["key", "value"] else var_to_str(value)
			fields.append("%s: %s" % [JSON.stringify(String(key)), rendered])
		entries.append("{%s}" % ", ".join(fields))
	return "[%s]" % ", ".join(entries)
