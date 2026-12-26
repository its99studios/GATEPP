extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const DoorHeaderProcessor := preload("res://addons/gatepp/compiler/door_header_processor.gd")
const SourceLanguage := preload("res://addons/gatepp/editor/source_language.gd")
const DoorHeaderLanguage := preload("res://addons/gatepp/editor/door_header_language.gd")
const SourceScript := preload("res://addons/gatepp/editor/source_script.gd")
const SourceRegistry := preload("res://addons/gatepp/editor/source_registry.gd")
const SourceSaver := preload("res://addons/gatepp/editor/source_saver.gd")

const TEST_ROOT := "res://tests/.door_header_processor_test"


func run() -> int:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))
	var passed := true
	passed = _test_editor_language_recognizes_door_headers() and passed
	passed = _test_source_saver_saves_door_headers() and passed
	passed = _test_expansion_and_origins() and passed
	passed = _test_nested_headers() and passed
	passed = _test_allows_reusable_declarations() and passed
	passed = _test_rejects_extends_and_class_name() and passed
	passed = _test_missing_and_circular_headers() and passed
	_remove_test_directory()
	if passed:
		print("GATE++: Door Header tests passed.")
		return 0
	return 1


func _test_editor_language_recognizes_door_headers() -> bool:
	var source_language := SourceLanguage.new()
	var door_language := DoorHeaderLanguage.new()
	var source_recognized: PackedStringArray = source_language._get_recognized_extensions()
	var door_recognized: PackedStringArray = door_language._get_recognized_extensions()
	var valid_path := TEST_ROOT.path_join("valid.door")
	var invalid_extends_path := TEST_ROOT.path_join("invalid_extends.door")
	var invalid_class_path := TEST_ROOT.path_join("invalid_class.door")
	var valid_result: Dictionary = door_language._validate(
		"# extends Node\nconst TEXT = \"class_name is just text\"\nconst VALUE = 1",
		valid_path,
		false,
		true,
		false,
		false
	)
	var invalid_extends_result: Dictionary = door_language._validate(
		"extends Node",
		invalid_extends_path,
		false,
		true,
		false,
		false
	)
	var invalid_class_result: Dictionary = door_language._validate(
		"class_name InvalidHeader",
		invalid_class_path,
		false,
		true,
		false,
		false
	)
	var extends_errors: Array = invalid_extends_result.get("errors", [])
	var class_errors: Array = invalid_class_result.get("errors", [])
	var extends_error: Dictionary = extends_errors[0] if not extends_errors.is_empty() else {}
	var class_error: Dictionary = class_errors[0] if not class_errors.is_empty() else {}
	return _report(
		"registers separate .gatepp/.door languages and rejects invalid Door Headers",
		source_recognized.has("gatepp")
		and not source_recognized.has("door")
		and door_recognized.has("door")
		and not door_recognized.has("gatepp")
		and bool(valid_result.get("valid", false))
		and not bool(invalid_extends_result.get("valid", true))
		and not bool(invalid_class_result.get("valid", true))
		and String(extends_error.get("path", "")) == invalid_extends_path
		and String(class_error.get("path", "")) == invalid_class_path
		and int(extends_error.get("line", 0)) == 1
		and int(class_error.get("line", 0)) == 1
		and String(extends_error.get("code", "")) == "GATEPP_DOOR_HEADER"
		and String(class_error.get("code", "")) == "GATEPP_DOOR_HEADER"
	)


func _test_source_saver_saves_door_headers() -> bool:
	var path := TEST_ROOT.path_join("saved_header.door")
	var source := "const HEADER_VALUE = 42"
	SourceRegistry.set_active(true)
	var script := SourceScript.new() as Script
	script.set_path_cache(path)
	script.source_code = source
	var saver := SourceSaver.new()
	ResourceSaver.add_resource_format_saver(saver, true)
	var saved: Error = ResourceSaver.save(script, path)
	ResourceSaver.remove_resource_format_saver(saver)
	var actual := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	SourceRegistry.set_active(false)
	script = null
	return _report(
		"saves .door source through the GATE++ source saver",
		saved == OK and actual == source
	)


func _test_expansion_and_origins() -> bool:
	_write("currencies.door", "const COPPEN = 10\nconst ORO = 20")
	var source_path := TEST_ROOT.path_join("shop.gatepp")
	var source := "extends Node\ninclude \"currencies.door\"\nfunc purchase():\n\treturn COPPEN"
	var result: Dictionary = DoorHeaderProcessor.expand(source, source_path)
	var lines := String(result.get("output", "")).split("\n", true)
	var origins: Array = result.get("line_origins", [])
	var valid: bool = (
		bool(result.get("success", false))
		and lines.size() == 5
		and lines[0] == "extends Node"
		and lines[1] == "const COPPEN = 10"
		and lines[2] == "const ORO = 20"
		and lines[3] == "func purchase():"
		and lines[4] == "\treturn COPPEN"
		and origins.size() == lines.size()
		and origins[1].get("source") == TEST_ROOT.path_join("currencies.door")
		and origins[1].get("line") == 1
	)
	return _report("expands a header at the include location and preserves source origins", valid)


func _test_nested_headers() -> bool:
	_write("nested/inner.door", "const INNER = 1")
	_write("nested/outer.door", "include \"inner.door\"\nconst OUTER = 2")
	var source_path := TEST_ROOT.path_join("nested_main.gatepp")
	var result: Dictionary = DoorHeaderProcessor.expand(
		"include \"nested/outer.door\"",
		source_path
	)
	var output := String(result.get("output", ""))
	var dependencies: Array[String] = result.get("dependencies", [])
	return _report(
		"supports nested relative includes and tracks dependencies",
		bool(result.get("success", false))
		and output == "const INNER = 1\nconst OUTER = 2"
		and dependencies.has(TEST_ROOT.path_join("nested/outer.door"))
		and dependencies.has(TEST_ROOT.path_join("nested/inner.door"))
	)


func _test_allows_reusable_declarations() -> bool:
	var header_path := TEST_ROOT.path_join("reusable.door")
	var source := "pub int health = 100\nconst MAX_HEALTH = 100\nsignal defeated\nfunc reset():\n\thealth = MAX_HEALTH"
	var result: Dictionary = DoorHeaderProcessor.expand(source, header_path)
	return _report(
		"allows reusable GATE++ declarations and function definitions",
		bool(result.get("success", false))
		and String(result.get("output", "")) == source
	)


func _test_rejects_extends_and_class_name() -> bool:
	var source_path := TEST_ROOT.path_join("main.gatepp")
	var rejected_sources := [
		"extends Node",
		"extends\\tNode",
		"class_name InvalidHeader",
		"class_name\\tInvalidHeader"
	]
	var passed := true
	for index in range(rejected_sources.size()):
		var header_path := TEST_ROOT.path_join("invalid_%d.door" % index)
		_write("invalid_%d.door" % index, rejected_sources[index].replace("\\t", "\t"))
		var result: Dictionary = DoorHeaderProcessor.expand(
			"include \"%s\"" % header_path.get_file(),
			source_path
		)
		passed = (
			not bool(result.get("success", false))
			and String(result.get("message", "")).contains("cannot declare")
			and String(result.get("source", "")) == header_path
		) and passed
	return _report(
		"rejects extends and class_name declarations, including tab-separated forms",
		passed
	)


func _test_missing_and_circular_headers() -> bool:
	var missing := DoorHeaderProcessor.expand(
		"include \"missing.door\"",
		TEST_ROOT.path_join("main.gatepp")
	)
	_write("cycle_a.door", "include \"cycle_b.door\"")
	_write("cycle_b.door", "include \"cycle_a.door\"")
	var circular := DoorHeaderProcessor.expand(
		"include \"cycle_a.door\"",
		TEST_ROOT.path_join("main.gatepp")
	)
	return _report(
		"reports missing and circular Door Headers",
		not bool(missing.get("success", false))
		and not bool(circular.get("success", false))
		and String(missing.get("message", "")).contains("not found")
		and String(circular.get("message", "")).contains("Circular")
	)


func _write(relative_path: String, content: String) -> void:
	var path := TEST_ROOT.path_join(relative_path)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write test file: %s" % path)
		return
	file.store_string(content)
	file.close()


func _remove_test_directory() -> void:
	var absolute := ProjectSettings.globalize_path(TEST_ROOT)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	_remove_directory_contents(absolute)
	DirAccess.remove_absolute(absolute)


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


func _report(test_name: String, success: bool) -> bool:
	if success:
		print("PASS: ", test_name)
	else:
		push_error("FAIL: %s" % test_name)
	return success
