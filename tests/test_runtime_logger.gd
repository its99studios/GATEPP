extends SceneTree

const FIXTURE_PATH := "res://tests/logger_runtime_fixture.gd"


class CaptureLogger extends Logger:
	var _mutex := Mutex.new()
	var _errors: Array[Dictionary] = []

	func _log_error(
		_function: String,
		file: String,
		line: int,
		code: String,
		rationale: String,
		_editor_notify: bool,
		error_type: int,
		script_backtraces: Array[ScriptBacktrace]
	) -> void:
		var frames: Array[Dictionary] = []
		for backtrace in script_backtraces:
			if backtrace.get_language_name() != "GDScript":
				continue
			for frame_index in backtrace.get_frame_count():
				frames.append({
					"file": backtrace.get_frame_file(frame_index),
					"line": backtrace.get_frame_line(frame_index),
					"function": backtrace.get_frame_function(frame_index)
				})

		_mutex.lock()
		_errors.append({
			"file": file,
			"line": line,
			"code": code,
			"rationale": rationale,
			"error_type": error_type,
			"frames": frames
		})
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func get_errors() -> Array[Dictionary]:
		_mutex.lock()
		var result := _errors.duplicate(true)
		_mutex.unlock()
		return result


var _logger: CaptureLogger


func _initialize() -> void:
	_logger = CaptureLogger.new()
	OS.add_logger(_logger)
	call_deferred("_run")


func _run() -> void:
	var script := load(FIXTURE_PATH) as GDScript
	if script == null:
		_finish(false, "Could not load the runtime-error fixture.")
		return

	var instance: Object = script.new()
	instance.call("trigger_runtime_error")

	var errors := _logger.get_errors()
	var captured_fixture_frame := false
	var captured_error := false
	for error in errors:
		if int(error.get("error_type", -1)) == Logger.ERROR_TYPE_SCRIPT:
			captured_error = true
		for frame in error.get("frames", []):
			if String(frame.get("file", "")).ends_with("logger_runtime_fixture.gd") \
			and int(frame.get("line", 0)) > 0:
				captured_fixture_frame = true
				print(
					"Captured runtime frame: %s:%d in %s"
					% [frame["file"], frame["line"], frame["function"]]
				)

	instance.free()
	_finish(
		captured_error and captured_fixture_frame,
		"Logger did not capture both the runtime error and its GDScript source frame."
	)


func _finish(passed: bool, failure_message: String) -> void:
	OS.remove_logger(_logger)
	_logger = null
	if passed:
		print("GATE++ runtime logger: runtime error and GDScript backtrace captured.")
		quit(0)
	else:
		push_error("GATE++ runtime logger: " + failure_message)
		quit(1)
