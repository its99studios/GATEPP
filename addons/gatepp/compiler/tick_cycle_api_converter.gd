@tool
class_name GATEPPTickCycleApiConverter
extends RefCounted


const API_FUNCTIONS := [
	"total_ticks",
	"next_tick",
	"tick_length",
	"pause_cycle",
	"unpause_cycle",
	"reset_tick_cycle",
	"restart_cycle",
	"give_tick_signal",
	"reset_queue"
]


static func convert(source: String) -> String:
	var edits: Array[Dictionary] = []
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
			if quote.length() == 3:
				if source.substr(index, 3) == quote:
					quote = ""
					index += 3
				else:
					index += 1
				continue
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
		if index + 2 < source.length() and source.substr(index, 3) in ["\"\"\"", "'''"]:
			quote = source.substr(index, 3)
			index += 3
			continue
		if character == "\"" or character == "'":
			quote = character
			index += 1
			continue

		if character == "@" and index + 1 < source.length() and source[index + 1] == "\"":
			edits.append({"start": index, "length": 1, "text": "&"})
			index += 1
			continue

		if not _is_identifier_start(character):
			index += 1
			continue

		var identifier_start := index
		index += 1
		while index < source.length() and _is_identifier_continue(source[index]):
			index += 1
		var identifier := source.substr(identifier_start, index - identifier_start)
		if identifier not in API_FUNCTIONS:
			continue

		var previous_index := identifier_start - 1
		while previous_index >= 0 and source[previous_index] in [" ", "\t", "\n", "\r"]:
			previous_index -= 1
		if previous_index >= 0 and source[previous_index] == ".":
			continue
		var prefix := source.left(identifier_start).strip_edges()
		if prefix.ends_with("func") or prefix.ends_with("static func") or prefix.ends_with("signal"):
			continue

		var next_index := index
		while next_index < source.length() and source[next_index] in [" ", "\t", "\n", "\r"]:
			next_index += 1
		if next_index >= source.length() or source[next_index] != "(":
			continue
		var scheduler_method := identifier
		var insert_arguments := ""
		if identifier == "give_tick_signal":
			insert_arguments = "self"
		elif identifier == "reset_queue":
			insert_arguments = "self, "
		if not insert_arguments.is_empty():
			edits.append({
				"start": next_index + 1,
				"length": 0,
				"text": insert_arguments
			})
		if identifier == "tick_length" and prefix.ends_with("await"):
			scheduler_method = "wait_tick_length"
		edits.append({
			"start": identifier_start,
			"length": identifier.length(),
			"text": "GATEPPTickScheduler." + scheduler_method
		})

	edits.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["start"]) > int(b["start"])
	)
	var output := source
	for edit in edits:
		var start := int(edit["start"])
		var length := int(edit["length"])
		output = output.substr(0, start) + String(edit["text"]) + output.substr(start + length)
	return output


static func _is_identifier_start(character: String) -> bool:
	return character == "_" or character.to_lower() != character.to_upper()


static func _is_identifier_continue(character: String) -> bool:
	return _is_identifier_start(character) or character.is_valid_int()
