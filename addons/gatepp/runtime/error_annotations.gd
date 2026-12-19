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
	if gate_path.is_empty():
		return ""
	var gate_map := _read_json(gate_path + ".map")
	if gate_map.is_empty() or int(gate_map.get("version", 0)) != 1:
		return ""
	if String(gate_map.get("generated", "")) != gate_path:
		return ""
	if String(gd_map.get("source_sha256", "")) != String(gate_map.get("generated_sha256", "")):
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
	return _annotation_from_map(gate_map.get("annotations", []), source_path, source_line)


static func _annotation_from_map(annotations: Variant, source_path: String, source_line: int) -> String:
	if not (annotations is Array):
		return ""
	var best_start := -1
	var best_message := ""
	for annotation in annotations:
		if not (annotation is Dictionary):
			continue
		if String(annotation.get("source", "")) != source_path:
			continue
		var start_line := int(annotation.get("start_line", 0))
		var end_line := int(annotation.get("end_line", 0))
		if start_line < 1 or end_line < start_line:
			continue
		if source_line < start_line or source_line > end_line or start_line < best_start:
			continue
		best_start = start_line
		best_message = String(annotation.get("message", ""))
	return best_message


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
