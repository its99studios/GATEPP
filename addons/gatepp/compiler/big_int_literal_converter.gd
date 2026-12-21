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
				var literal_start := index
				var sign := ""
				var sign_index := index - 1
				while sign_index >= 0 and source[sign_index] in [" ", "\t"]:
					sign_index -= 1
				if sign_index >= 0 and source[sign_index] in ["-", "+"] and _is_unary_sign(source, sign_index):
					sign = source[sign_index]
					literal_start = sign_index
				replacements.append({
					"start": literal_start,
					"end": after_suffix,
					"text": 'BigInt.new("%s%s")' % [sign, digits]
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


static func _is_unary_sign(source: String, sign_index: int) -> bool:
	var previous := sign_index - 1
	while previous >= 0 and source[previous] in [" ", "\t"]:
		previous -= 1
	if previous < 0:
		return true
	var character := source[previous]
	if character in ["(", "[", "{", ":", ",", "=", "+", "-", "*", "/", "%", "!", "&", "|", "^", "~", "<", ">"]:
		return true
	if character.is_valid_identifier() or character.is_valid_int() or character == "_":
		var word_start := previous
		while word_start > 0 and _is_identifier_character(source[word_start - 1]):
			word_start -= 1
		var preceding_word := source.substr(word_start, previous - word_start + 1)
		return preceding_word in ["return", "yield", "in", "is", "and", "or", "not"]
	return false
