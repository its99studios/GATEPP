extends SceneTree

var _queue_path := ""
var _state_path := ""
var _root_path := ""
var _godot_bin := ""
var _lock_path := ""
var _results_path := ""
var _failure_path := ""
var _script_errors_path := ""
var _local_failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4:
		push_error("GATE++ worker: expected queue, state, project root, and Godot executable paths.")
		quit(2)
		return

	_queue_path = args[0]
	_state_path = args[1]
	_root_path = args[2]
	_godot_bin = args[3]
	_lock_path = _state_path.path_join("lock")
	_results_path = _state_path.path_join("results.txt")
	_failure_path = _state_path.path_join("failures.txt")
	_script_errors_path = _state_path.path_join("script_errors.txt")

	while true:
		var entry := _claim_next()
		if entry.is_empty():
			break

		var parts := entry.split("|", true)
		var suite_path: String = parts[0]
		var test_argument: String = parts[1] if parts.size() > 1 else ""
		_record("START|" + suite_path)

		var started_at := Time.get_ticks_usec()
		var status := _execute_suite(suite_path, test_argument)
		if OS.get_environment("GATEPP_PROFILE") == "1":
			_record("TIME|%s|%d" % [suite_path, Time.get_ticks_usec() - started_at])
		if status == 0:
			_record("PASS|" + suite_path)
		else:
			_record("FAIL|" + suite_path + "|" + str(status))
			_local_failures += 1
			print("=== FAIL ", suite_path, " (", status, ") ===")

	quit(1 if _local_failures > 0 else 0)


func _claim_next() -> String:
	while not _acquire_lock():
		OS.delay_msec(10)

	var failure_count := _read_failure_count()
	if failure_count >= 3:
		_release_lock()
		return ""

	var queue := FileAccess.get_file_as_string(_queue_path)
	var lines := queue.split("\n", false)
	if lines.is_empty():
		_release_lock()
		return ""

	var entry: String = String(lines[0])
	lines.remove_at(0)
	var temp_path := _queue_path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		_release_lock()
		push_error("GATE++ worker: could not rewrite the shared queue.")
		return ""
	for line in lines:
		file.store_line(line)
	file.close()
	DirAccess.rename_absolute(temp_path, _queue_path)
	_release_lock()
	return entry


func _execute_suite(suite_path: String, test_argument: String) -> int:
	var resource_path := "res://tests/" + suite_path
	var suite_script: Script = load(resource_path)
	if suite_script == null:
		push_error("GATE++ worker: could not load %s." % resource_path)
		return 2

	var constants := suite_script.get_script_constant_map()
	var mode := String(constants.get("GATEPP_TEST_MODE", "isolated"))
	if mode not in ["parallel", "isolated"]:
		push_error("GATE++ worker: %s has an invalid GATEPP_TEST_MODE." % suite_path)
		return 2

	if bool(constants.get("GATEPP_REUSE_ENGINE", false)):
		var suite: Variant = suite_script.new()
		if not suite is RefCounted or not suite.has_method("run"):
			push_error("GATE++ worker: %s does not implement run()." % suite_path)
			return 2
		var result := int(suite.run())
		suite = null
		return result

	var arguments := PackedStringArray([
		"--headless",
		"--path", _root_path,
		"--script", resource_path
	])
	if not test_argument.is_empty():
		arguments.append_array(["--", test_argument])

	var output: Array = []
	var exit_code := OS.execute(_godot_bin, arguments, output, true)
	_record_script_errors(suite_path, output)
	for line in output:
		var output_line := String(line)
		if output_line.contains("Stack overflow") or output_line.contains("Stack underflow"):
			push_error("GATE++ worker: stack error detected in %s." % suite_path)
			return 1
	if exit_code != 0:
		for line in output:
			print(line)
	return exit_code


func _record_script_errors(suite_path: String, output: Array) -> void:
	# A failed script load can emit dozens of cascading inference errors. Record
	# only the first SCRIPT ERROR for the suite: it is the useful root diagnostic.
	var marker := "SCRIPT ERROR:"
	var location_regex := RegEx.new()
	location_regex.compile("res://[^\\s():]+:[0-9]+")
	for index in range(output.size()):
		var output_line := String(output[index])
		var marker_index := output_line.find(marker)
		if marker_index < 0:
			continue

		var message := output_line.substr(marker_index + marker.length()).strip_edges()
		if message.is_empty():
			for next_index in range(index + 1, mini(index + 3, output.size())):
				var next_line := String(output[next_index]).strip_edges()
				if not next_line.is_empty():
					message = next_line
					break
		if message.is_empty():
			message = "Unspecified script error"

		var location_text := ""
		for lookahead in range(index, mini(index + 5, output.size())):
			if lookahead > index and String(output[lookahead]).contains(marker):
				break
			var matches := location_regex.search_all(String(output[lookahead]))
			if not matches.is_empty():
				location_text = matches[0].get_string()
				break

		message = message.replace("|", "/").replace("\\t", " ")
		var record := "%s|%s|%s" % [suite_path, message, location_text]

		while not _acquire_lock():
			OS.delay_msec(10)
		var file := FileAccess.open(_script_errors_path, FileAccess.READ_WRITE)
		if file == null:
			file = FileAccess.open(_script_errors_path, FileAccess.WRITE)
		if file != null:
			file.seek_end()
			file.store_line(record)
			file.close()
		_release_lock()
		return


func _record(value: String) -> void:
	while not _acquire_lock():
		OS.delay_msec(10)
	var file := FileAccess.open(_results_path, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(_results_path, FileAccess.WRITE)
	if file != null:
		file.seek_end()
		file.store_line(value)
		file.close()
	if value.begins_with("FAIL|"):
		var failures := _read_failure_count() + 1
		var counter := FileAccess.open(_failure_path, FileAccess.WRITE)
		if counter != null:
			counter.store_string(str(failures))
			counter.close()
	_release_lock()


func _read_failure_count() -> int:
	if not FileAccess.file_exists(_failure_path):
		return 0
	return int(FileAccess.get_file_as_string(_failure_path).strip_edges())


func _acquire_lock() -> bool:
	return DirAccess.make_dir_absolute(_lock_path) == OK


func _release_lock() -> void:
	DirAccess.remove_absolute(_lock_path)
