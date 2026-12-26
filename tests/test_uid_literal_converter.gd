extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const Converter := preload("res://addons/gatepp/compiler/uid_literal_converter.gd")
const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const Diagnostics := preload("res://addons/gatepp/compiler/diagnostics.gd")

const TEST_ROOT := "user://gatepp_uid_literal_tests"


func run() -> int:
	var failures := 0
	failures += int(not _test_preload_and_load())
	failures += int(not _test_expression_positions())
	failures += int(not _test_ignores_strings_and_comments())
	failures += int(not _test_rejects_invalid_uids())
	failures += int(not _test_builder_integration())
	failures += int(not _test_diagnostics())

	_remove_test_directory()
	if failures == 0:
		print("GATE++ UID literals: all tests passed.")
		return 0
	push_error("GATE++ UID literals: %d test(s) failed." % failures)
	return 1


func _test_preload_and_load() -> bool:
	var result := Converter.convert(
		"var currency = uid://67676767\nvar icon = ^uid://67676767"
	)
	return _report(
		"converts UID literals to preload() and load()",
		bool(result.get("success", false))
		and String(result.get("output", "")) == "var currency = load(\"uid://67676767\")\nvar icon = preload(\"uid://67676767\")"
	)


func _test_expression_positions() -> bool:
	var source := "consume(uid://67676767, [^uid://abcdefgh])\nvar selected = true if condition else uid://12345678\nvar path = uid://abcdefgh.resource_path"
	var result := Converter.convert(source)
	return _report(
		"converts UID literals inside calls, collections, and conditional expressions",
		bool(result.get("success", false))
		and String(result.get("output", "")) == "consume(load(\"uid://67676767\"), [preload(\"uid://abcdefgh\")])\nvar selected = true if condition else load(\"uid://12345678\")\nvar path = load(\"uid://abcdefgh\").resource_path"
	)


func _test_ignores_strings_and_comments() -> bool:
	var source := "var text = \"uid://not_a_uid uid://123f\" # uid://invalid!\nvar path = ^uid://67676767"
	var result := Converter.convert(source)
	return _report(
		"does not rewrite strings or comments",
		bool(result.get("success", false))
		and String(result.get("output", "")) == "var text = \"uid://not_a_uid uid://123f\" # uid://invalid!\nvar path = preload(\"uid://67676767\")"
	)


func _test_rejects_invalid_uids() -> bool:
	var result := Converter.convert("var resource = uid://")
	return _report(
		"rejects malformed UID literals",
		not bool(result.get("success", false))
		and int(result.get("line", 0)) == 1
	)


func _test_builder_integration() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))
	var source_path := TEST_ROOT.path_join("uid_literals.gatepp")
	var file := FileAccess.open(source_path, FileAccess.WRITE)
	if file == null:
		return _report("integrates UID literals into the build pipeline", false)
	file.store_string("var currency: PackedScene = uid://67676767\nvar icon: Texture2D = ^uid://67676767")
	file.close()
	var error := Builder.build_file(source_path, TEST_ROOT)
	var output_path := TEST_ROOT.path_join("gatepp_build/uid_literals.gate")
	var output := FileAccess.get_file_as_string(output_path) if FileAccess.file_exists(output_path) else ""
	return _report(
		"integrates UID literals into the build pipeline",
		error == OK
		and output == "var currency: PackedScene = load(\"uid://67676767\")\nvar icon: Texture2D = preload(\"uid://67676767\")"
	)


func _test_diagnostics() -> bool:
	var result := Diagnostics.of_text("var resource = uid://", "res://invalid.gatepp")
	return _report(
		"reports malformed UID literals through diagnostics",
		result.size() == 1
		and String(result[0].get("code", "")) == "GATEPP_UID_LITERAL"
	)


func _remove_test_directory() -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(TEST_ROOT)):
		return
	_remove_directory_contents(ProjectSettings.globalize_path(TEST_ROOT))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_ROOT))


func _remove_directory_contents(directory: String) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		var path := directory.path_join(entry)
		if dir.current_is_dir():
			_remove_directory_contents(path)
			DirAccess.remove_absolute(path)
		else:
			DirAccess.remove_absolute(path)
		entry = dir.get_next()
	dir.list_dir_end()


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
