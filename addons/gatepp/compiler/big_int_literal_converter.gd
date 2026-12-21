@tool
class_name GATEPPBigIntLiteralConverter
extends RefCounted

## Converts decimal BigInt literals (for example, 123n) into runtime objects.
## Strings, comments, decimal numbers, and longer identifiers are left untouched.


static func convert(source: String) -> String:
	var replacements: Array[Dictionary] = []
	var index := 0
	var quote := ""
	var escaped := false
	var in_comment := false

	while index < source.length():
		var character := source[index]

		if in_comment:
			if character == "\n":
				in_comment = false
			index += 1
			continue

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
			in_comment = true
			index += 1
			continue
		if character == "\"" or character == "'":
			quote = character
			index += 1
			continue

		if not character.is_valid_int():
			index += 1
			continue

		if index > 0 and _is_identifier_character(source[index - 1]):
			index += 1
			continue

		var end := index
		while end < source.length() and (source[end].is_valid_int() or source[end] == "_"):
			end += 1

		if end < source.length() and source[end] == "n":
			var after_suffix := end + 1
			if after_suffix >= source.length() or not _is_identifier_character(source[after_suffix]):
				var digits := source.substr(index, end - index).replace("_", "")
				replacements.append({
					"start": index,
					"end": after_suffix,
					"text": 'BigInt.new("%s")' % digits
				})
				index = after_suffix
				continue

		index = end

	replacements.reverse()
	var output := source
	for replacement in replacements:
		var start := int(replacement["start"])
		var length := int(replacement["end"]) - start
		output = output.erase(start, length).insert(start, String(replacement["text"]))
	return output


static func _is_identifier_character(character: String) -> bool:
	return character.is_valid_identifier() or character.is_valid_int() or character == "_"
