@tool
class_name GATEPPIgnoreAnnotationConverter
extends RefCounted

const LOG_METHODS := [
	"print", "print_rich", "prints", "printt", "printraw",
	"print_verbose", "print_debug", "print_stack"
]


static func convert(source: String, line_origins: Array = []) -> Dictionary:
	var lines := source.split("\n", true)
	var origin_flags: Dictionary = {}
	var flags := {"log": false, "warn": false}
	var annotation_pattern := RegEx.new()
	annotation_pattern.compile("^\\s*@ignore(?:\\(([^)]*)\\))?\\s*(?:#.*)?$")
	var call_pattern := RegEx.new()
	var methods := PackedStringArray()
	for method in LOG_METHODS:
		methods.append(method)
	call_pattern.compile("^\\s*(?:" + "|".join(methods) + ")\\s*\\(")

	for line_index in range(lines.size()):
		var match_result := annotation_pattern.search(lines[line_index])
		if match_result == null:
			continue
		var options_text := String(match_result.get_string(1)).strip_edges()
		var options := PackedStringArray()
		if match_result.get_start(1) < 0:
			options.append("warn")
		elif options_text.is_empty():
			return _failure(line_index + 1, "@ignore() requires at least one option.")
		else:
			for option in options_text.split(","):
				var normalized := option.strip_edges()
				if normalized.is_empty() or normalized not in ["log", "warn"]:
					return _failure(line_index + 1, "Invalid @ignore option: %s" % normalized)
				if not options.has(normalized):
					options.append(normalized)
		var annotation_origin := _origin_for_line(line_index, line_origins)
		var annotation_key := String(annotation_origin.get("source", "__single__"))
		if not origin_flags.has(annotation_key):
			origin_flags[annotation_key] = {"log": false, "warn": false}
		for option in options:
			origin_flags[annotation_key][option] = true
		flags.log = flags.log or options.has("log")
		flags.warn = flags.warn or options.has("warn")
		lines[line_index] = ""

	var index := 0
	while index < lines.size():
		var call_origin := _origin_for_line(index, line_origins)
		var call_key := String(call_origin.get("source", "__single__"))
		var local_flags: Dictionary = origin_flags.get(call_key, {})
		if not bool(local_flags.get("log", false)) or call_pattern.search(lines[index]) == null:
			index += 1
			continue
		var end_line := _call_end_line(lines, index)
		for remove_index in range(index, end_line + 1):
			lines[remove_index] = ""
		index = end_line + 1

	var output_origins := line_origins.duplicate(true)
	_ensure_function_bodies(lines, output_origins)

	return {
		"success": true,
		"output": "\n".join(lines),
		"line_origins": output_origins,
		"flags": flags,
		"source_flags": origin_flags
	}


static func _call_end_line(lines: PackedStringArray, start_line: int) -> int:
	var depth := 0
	var opened := false
	for line_index in range(start_line, lines.size()):
		var quote := ""
		var escaped := false
		var line: String = lines[line_index]
		for character_index in line.length():
			var character: String = line[character_index]
			if not quote.is_empty():
				if escaped:
					escaped = false
				elif character == "\\":
					escaped = true
				elif character == quote:
					quote = ""
				continue
			if character == "#" :
				break
			if character == "\"" or character == "'":
				quote = character
			elif character == "(":
				depth += 1
				opened = true
			elif character == ")":
				depth -= 1
		if opened and depth <= 0:
			return line_index
	return start_line


static func _origin_for_line(index: int, origins: Array) -> Dictionary:
	if index >= 0 and index < origins.size() and origins[index] is Dictionary:
		return origins[index]
	return {"source": "__single__", "line": index + 1}


static func _failure(line: int, message: String) -> Dictionary:
	return {
		"success": false,
		"line": line,
		"message": message
	}


static func _ensure_function_bodies(lines: PackedStringArray, line_origins: Array = []) -> void:
	var function_pattern := RegEx.new()
	function_pattern.compile("^(\\s*)(?:static\\s+)?func\\s+[A-Za-z_][A-Za-z0-9_]*\\s*\\(")

	var index := 0
	while index < lines.size():
		var match_result := function_pattern.search(lines[index])
		if match_result == null:
			index += 1
			continue

		var function_indent := String(match_result.get_string(1)).length()
		var has_body := false
		var scan_index := index + 1
		while scan_index < lines.size():
			var candidate: String = lines[scan_index]
			var trimmed := candidate.strip_edges()
			if trimmed.is_empty() or trimmed.begins_with("#"):
				scan_index += 1
				continue

			var candidate_indent := candidate.length() - candidate.lstrip(" \t").length()
			has_body = candidate_indent > function_indent
			break

		if not has_body:
			lines.insert(index + 1, "\t".repeat(function_indent + 1) + "pass")
			if line_origins.size() == lines.size() - 1:
				line_origins.insert(index + 1, null)
			index += 2
		else:
			index += 1
