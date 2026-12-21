@tool
class_name GATEPPUIDLiteralConverter
extends RefCounted


static func convert(source: String) -> Dictionary:
	var output := ""
	var cursor := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	var preload_next_uid := false

	while cursor < source.length():
		var character := source[cursor]
		if in_comment:
			output += character
			if character == "\n":
				in_comment = false
			cursor += 1
			continue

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

		if character == "^" and source.substr(cursor + 1, 5) == "uid://":
			preload_next_uid = true
			cursor += 1
			continue

		if character == "#":
			in_comment = true
			output += character
			cursor += 1
			continue
		if character == "\"" or character == "'":
			quote = character
			output += character
			cursor += 1
			continue

		if source.substr(cursor, 5) != "uid://":
			output += character
			cursor += 1
			continue

		if cursor > 0 and _is_identifier_character(source[cursor - 1]):
			output += character
			cursor += 1
			continue

		var token_end := cursor + 5
		while token_end < source.length():
			var next_character := source[token_end]
			if next_character in [" ", "\t", "\r", "\n", ",", "(", ")", "[", "]", "{", "}", ".", ":", "/", "#", ";", "+", "*", "%", "<", ">", "=", "!", "&", "|", "^", "~", "?"]:
				break
			token_end += 1

		var token := source.substr(cursor, token_end - cursor)
		var uid := token
		if not _is_valid_uid(uid):
			return {
				"success": false,
				"output": source,
				"line": source.substr(0, cursor).count("\n") + 1,
				"message": "Invalid resource UID literal: %s" % token
			}

		var function_name := "preload" if preload_next_uid else "load"
		preload_next_uid = false
		output += '%s("%s")' % [function_name, uid]
		cursor = token_end

	return {"success": true, "output": output}


static func _is_valid_uid(uid: String) -> bool:
	if not uid.begins_with("uid://"):
		return false
	var identifier := uid.trim_prefix("uid://")
	if identifier.is_empty():
		return false
	for index in range(identifier.length()):
		var character := identifier[index]
		if not (
			(character >= "a" and character <= "z")
			or (character >= "A" and character <= "Z")
			or (character >= "0" and character <= "9")
			or character == "_"
			or character == "-"
		):
			return false
	return true


static func _is_identifier_character(character: String) -> bool:
	return character == "_" or (character >= "a" and character <= "z") or (character >= "A" and character <= "Z") or (character >= "0" and character <= "9")
