extends SceneTree

const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const TEST_ROOT := "user://gatepp_incomplete_function_tests"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_remove_test_directory()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))

	var source_path := TEST_ROOT.path_join("incomplete.gatepp")
	var source_file := FileAccess.open(source_path, FileAccess.WRITE)
	if source_file == null:
		push_error("Could not create incomplete function fixture.")
		quit(1)
		return
	source_file.store_string(
		"extends RefCounted\n"
		+ "incomplete func bool after_death():\n"
		+ "\tif false:\n"
		+ "\t\treturn true\n"
		+ "incomplete func void die():\n"
		+ "\tpass"
	)
	source_file.close()

	var build_error := Builder.build_file(source_path, TEST_ROOT, false)
	var output_path := TEST_ROOT.path_join("gatepp_build/incomplete.gate")
	var output := _read(output_path)
	var expected := (
		"extends RefCounted\n"
		+ "func after_death() -> Variant:\n"
		+ "\tif false:\n"
		+ "\t\treturn true\n"
		+ "\treturn null\n"
		+ "func die() -> void:\n"
		+ "\tpass\n"
		+ "\tpass"
	)
	var output_matches := build_error == OK and output == expected
	if not output_matches:
		push_error("FAIL: incomplete function syntax is integrated into the build pipeline.")
		print("Expected:\n", expected, "\nActual:\n", output)
		_remove_test_directory()
		quit(1)
		return
	print("PASS: incomplete function syntax is integrated into the build pipeline")

	var script := GDScript.new()
	script.source_code = output
	var parse_error := script.reload()
	if parse_error != OK:
		push_error("FAIL: generated incomplete functions do not compile.")
		_remove_test_directory()
		quit(1)
		return
	var instance: RefCounted = script.new()
	var result: Variant = instance.call("after_death")
	if result != null:
		push_error("FAIL: an incomplete non-void function did not return null.")
		_remove_test_directory()
		quit(1)
		return
	print("PASS: calling an incomplete typed function returns null")

	_remove_test_directory()
	print("GATE++ incomplete function build: all tests passed.")
	quit(0)


func _read(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var content := file.get_as_text()
	file.close()
	return content


func _remove_test_directory() -> void:
	var path := ProjectSettings.globalize_path(TEST_ROOT)
	if not DirAccess.dir_exists_absolute(path):
		return
	_remove_directory_contents(path)
	DirAccess.remove_absolute(path)


func _remove_directory_contents(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var entry := directory.get_next()
	while not entry.is_empty():
		var child := path.path_join(entry)
		if directory.current_is_dir():
			_remove_directory_contents(child)
			DirAccess.remove_absolute(child)
		else:
			DirAccess.remove_absolute(child)
		entry = directory.get_next()
	directory.list_dir_end()
