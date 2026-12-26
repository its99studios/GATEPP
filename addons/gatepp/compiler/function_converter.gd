@tool
class_name GATEPPFunctionConverter
extends RefCounted


static var _identifier_regex: RegEx


static func convert(source: String) -> String:
	var insertions: Array[Dictionary] = []
	var lines := source.split("\n", true)
	var source_offset := 0

	for line in lines:
		var func_index := line.find("func ")
		if func_index < 0:
			source_offset += line.length() + 1
			continue

		var prefix := line.left(func_index).strip_edges()
		var declaration := line.substr(func_index + 5)
		var open_paren := declaration.find("(")
		if open_paren < 0:
			source_offset += line.length() + 1
			continue

		var head := declaration.left(open_paren).strip_edges()
		var separator := maxi(head.rfind(" "), head.rfind("\t"))
		var return_type := ""
		var function_name := ""
		var removal_start := -1
		var removal_length := 0

		if prefix.is_empty() or prefix == "static":
			if separator < 0:
				source_offset += line.length() + 1
				continue
			return_type = head.left(separator).strip_edges()
			function_name = head.substr(separator + 1).strip_edges()
			removal_start = source_offset + func_index + 5
			removal_length = separator + 1
		else:
			var prefix_words: Array = Array(prefix.split(" ", false))
			var modifiers: PackedStringArray = []
			while not prefix_words.is_empty() and prefix_words[0] in ["pub", "priv", "static"]:
				modifiers.append(prefix_words.pop_front())

			if modifiers.has("pub") or modifiers.has("priv"):
				var modifier_prefix := " ".join(modifiers)
				if prefix_words.is_empty():
					if modifiers.has("static") and separator >= 0:
						return_type = head.left(separator).strip_edges()
						function_name = head.substr(separator + 1).strip_edges()
						removal_start = source_offset + func_index + 5
						removal_length = separator + 1
					else:
						source_offset += line.length() + 1
						continue
				else:
					return_type = " ".join(prefix_words).strip_edges()
					function_name = head
					removal_start = source_offset + modifier_prefix.length() + 1
					removal_length = func_index - (modifier_prefix.length() + 1)
			else:
				var prefix_start := 0
				if prefix.begins_with("static "):
					prefix_start = "static ".length()
				return_type = prefix.substr(prefix_start).strip_edges()
				function_name = head
				removal_start = source_offset + prefix_start
				removal_length = func_index - prefix_start

		if return_type.is_empty() or not _is_identifier(function_name):
			source_offset += line.length() + 1
			continue

		var absolute_open := source_offset + func_index + 5 + open_paren
		var absolute_close := _find_matching_parenthesis(source, absolute_open)
		if absolute_close < 0:
			source_offset += line.length() + 1
			continue

		var after_parameters := source.substr(absolute_close + 1).lstrip(" \t")
		if after_parameters.begins_with("->"):
			source_offset += line.length() + 1
			continue

		insertions.append({
			"position": absolute_close + 1,
			"text": " -> " + return_type
		})
		if removal_start >= 0 and removal_length > 0:
			insertions.append({
				"position": removal_start,
				"remove_length": removal_length,
				"text": ""
			})

		source_offset += line.length() + 1

	insertions.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["position"]) > int(b["position"])
	)

	var output := source
	for insertion in insertions:
		var position: int = insertion["position"]
		var remove_length: int = int(insertion.get("remove_length", 0))
		if remove_length > 0:
			output = output.erase(position, remove_length)
		if not String(insertion["text"]).is_empty():
			output = output.insert(position, String(insertion["text"]))

	return output


static func _is_identifier(value: String) -> bool:
	if _identifier_regex == null:
		_identifier_regex = RegEx.create_from_string("^[A-Za-z_][A-Za-z0-9_]*$")
	return _identifier_regex.search(value) != null


static func _find_matching_parenthesis(source: String, open_index: int) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	var in_comment := false
	var index := open_index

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
		elif character == "\"" or character == "'":
			quote = character
		elif character == "(":
			depth += 1
		elif character == ")":
			depth -= 1
			if depth == 0:
				return index

		index += 1

	return -1
