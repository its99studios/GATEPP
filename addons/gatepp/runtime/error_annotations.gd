extends Node

## Runtime bridge between Godot's error logger and GATE++ source annotations.

class RuntimeLogger extends Logger:
	var _owner: Node

	func _init(owner: Node) -> void:
		_owner = owner

	func _log_error(
		_function: String,
		file: String,
		line: int,
		_code: String,
		_rationale: String,
		_editor_notify: bool,
		_error_type: int,
		script_backtraces: Array[ScriptBacktrace]
	) -> void:
		var frames: Array[Dictionary] = []
		for backtrace in script_backtraces:
			if backtrace.get_language_name() != "GDScript":
				continue
			for frame_index in backtrace.get_frame_count():
				frames.append({
					"file": backtrace.get_frame_file(frame_index),
					"line": backtrace.get_frame_line(frame_index)
				})
		_owner.call_deferred("_handle_error", file, line, frames)

	func _log_message(_message: String, _error: bool) -> void:
		pass


var _logger: RuntimeLogger
var _last_note: String = ""


func _ready() -> void:
	_logger = RuntimeLogger.new(self)
	OS.add_logger(_logger)


func _exit_tree() -> void:
	if _logger != null:
		OS.remove_logger(_logger)
		_logger = null


func _handle_error(
	file: String,
	line: int,
	frames: Array[Dictionary]
) -> void:
	var locations: Array[Dictionary] = []
	if not file.is_empty() and line > 0:
		locations.append({"file": file, "line": line})

	for frame in frames:
		var frame_file := String(frame.get("file", ""))
		var frame_line := int(frame.get("line", 0))
		if frame_file.is_empty() or frame_line <= 0:
			continue
		locations.append({"file": frame_file, "line": frame_line})

	for location in locations:
		var annotation := resolve_annotation(
			String(location["file"]),
			int(location["line"])
		)
		if not annotation.is_empty():
			call_deferred("_emit_note", annotation)
			return


func _emit_note(message: String) -> void:
	_last_note = message
	print("NOTE: " + message)


## Resolves a generated GDScript location through both source maps.
static func resolve_annotation(gd_path: String, gd_line: int) -> String:
	if gd_line < 1 or not FileAccess.file_exists(gd_path):
		return ""
	var gd_text := _read_text(gd_path)
	var gd_map := _read_json(gd_path + ".map")
	if gd_text.is_empty() or gd_map.is_empty():
		return ""
	if int(gd_map.get("version", 0)) != 1:
		return ""
	if String(gd_map.get("generated", "")) != gd_path:
		return ""
	if String(gd_map.get("gd_sha256", "")) != gd_text.sha256_text():
		return ""

	var gd_lines: Variant = gd_map.get("lines")
	if not (gd_lines is Array) or gd_line > gd_lines.size():
		return ""
	var gate_line := int(gd_lines[gd_line - 1])
	if gate_line < 1:
		return ""

	var gate_path := String(gd_map.get("source", ""))
	if gate_path.is_empty() or not FileAccess.file_exists(gate_path):
		return ""
	var gate_text := _read_text(gate_path)
	if gate_text.is_empty():
		return ""
	if String(gd_map.get("source_sha256", "")) != gate_text.sha256_text():
		return ""

	var gate_map := _read_json(gate_path + ".map")
	if gate_map.is_empty() or int(gate_map.get("version", 0)) != 1:
		return ""
	if String(gate_map.get("generated", "")) != gate_path:
		return ""
	if String(gate_map.get("generated_sha256", "")) != gate_text.sha256_text():
		return ""
	if not _source_files_are_current(gate_map.get("sources", [])):
		return ""

	var gate_lines: Variant = gate_map.get("lines")
	if not (gate_lines is Array) or gate_line > gate_lines.size():
		return ""
	var origin: Variant = gate_lines[gate_line - 1]
	if not (origin is Dictionary):
		return ""

	var source_path := String(origin.get("source", ""))
	var source_line := int(origin.get("line", 0))
	if source_path.is_empty() or source_line < 1:
		return ""
	if not FileAccess.file_exists(source_path):
		return ""
	return _annotation_for_source_line(_read_text(source_path), source_line)


static func _source_files_are_current(sources: Variant) -> bool:
	if not (sources is Array) or sources.is_empty():
		return false
	for source in sources:
		if not (source is Dictionary):
			return false
		var path := String(source.get("path", ""))
		if path.is_empty() or not FileAccess.file_exists(path):
			return false
		if String(source.get("sha256", "")) != _read_text(path).sha256_text():
			return false
	return true


static func _annotation_for_source_line(source: String, source_line: int) -> String:
	var lines := source.split("\n", true)
	if source_line < 1 or source_line > lines.size():
		return ""

	var target_index := source_line - 1
	var target_indent := _indent_width(lines[target_index])
	var function_index := -1
	for index in range(target_index, -1, -1):
		var trimmed: String = lines[index].strip_edges()
		if not (trimmed.begins_with("func ") or trimmed.begins_with("static func ")):
			continue
		if index == target_index:
			function_index = index
			break
		var function_indent := _indent_width(lines[index])
		if _function_contains_line(lines, index, target_index, function_indent, target_indent):
			function_index = index
			break

	if function_index < 0:
		return ""

	var annotation_parts: Array[String] = []
	var cursor := function_index - 1
	while cursor >= 0:
		var trimmed: String = lines[cursor].strip_edges()
		if trimmed.is_empty():
			cursor -= 1
			continue
		if not trimmed.begins_with("###"):
			break
		annotation_parts.push_front(trimmed.substr(3).strip_edges())
		cursor -= 1

	if annotation_parts.is_empty():
		return ""
	return "\n".join(annotation_parts).strip_edges()


static func _function_contains_line(
	lines: PackedStringArray,
	function_index: int,
	target_index: int,
	function_indent: int,
	target_indent: int
) -> bool:
	var declaration: String = lines[function_index]
	if _brace_delta(declaration) > 0:
		var depth := 0
		for index in range(function_index, target_index + 1):
			depth += _brace_delta(lines[index])
			if index == target_index:
				return depth > 0
		return false
	return target_indent > function_indent


static func _brace_delta(line: String) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	for index in line.length():
		var character: String = line[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			break
		if character == "\"" or character == "'":
			quote = character
		elif character == "{":
			depth += 1
		elif character == "}":
			depth -= 1
	return depth


static func _indent_width(line: String) -> int:
	var width := 0
	for index in line.length():
		if line[index] == "\t":
			width += 1
		elif line[index] == " ":
			width += 1
		else:
			break
	return width


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var json := JSON.new()
	var error := json.parse(file.get_as_text())
	file.close()
	var parsed: Variant = json.data
	if error != OK or not (parsed is Dictionary):
		return {}
	return parsed


static func _read_text(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var content := file.get_as_text()
	file.close()
	return content
