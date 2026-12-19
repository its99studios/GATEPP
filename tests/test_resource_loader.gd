extends SceneTree

const Loader := preload("res://addons/gatepp/runtime/resource_loader.gd")
const Registry := preload("res://addons/gatepp/runtime/registry.gd")
const Builder := preload("res://addons/gatepp/compiler/builder.gd")

const SOURCE_PATH := "res://tests/loader_fixture.gatepp"
const GENERATED_SOURCE := """extends RefCounted

func get_test_value() -> String:
	return "GATE++ loader works"
"""

var _loader: GATEPPResourceLoader
var _generated_gate_path := ""
var _generated_script_path := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_loader = Loader.new()
	_generated_gate_path = Builder.get_output_path(SOURCE_PATH, "res://")
	_generated_script_path = _generated_gate_path.get_basename() + ".gd"
	_create_source_fixture()

	var test_name := ""
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		test_name = args[0]

	var passed := false
	match test_name:
		"recognized":
			passed = _test_recognized_extensions()
		"disabled_state":
			passed = _test_disabled_state()
		"active_types":
			passed = _test_active_type_handling()
		"mapping":
			passed = _test_compiled_path_mapping()
		"no_output":
			passed = _test_resource_type_without_output()
		"missing_output":
			passed = _test_missing_output()
		"successful_load":
			passed = _test_successful_load()
		"registered_load":
			passed = _test_registered_resource_load()
		"disabled_load":
			passed = _test_disabled_load()
		_:
			push_error("Pass one test name as a user argument.")
			quit(2)
			return

	Registry.set_active(false)
	_remove_generated_file()
	_remove_source_fixture()
	_loader = null
	print("Diagnostic test '%s': %s" % [test_name, "passed" if passed else "failed"])
	quit(0 if passed else 1)


func _test_recognized_extensions() -> bool:
	return _report(
		"recognizes the .gatepp extension",
		_loader._get_recognized_extensions() == PackedStringArray(["gatepp"])
	)


func _test_disabled_state() -> bool:
	Registry.set_active(false)
	return _report(
		"does not claim resources while the plugin is disabled",
		not _loader._handles_type(&"Script")
		and _loader._get_resource_type(SOURCE_PATH).is_empty()
	)


func _test_active_type_handling() -> bool:
	Registry.set_active(true)
	var passed := (
		_loader._handles_type(&"Script")
		and _loader._handles_type(&"GDScript")
		and _loader._handles_type(&"Resource")
		and not _loader._handles_type(&"Texture2D")
	)
	return _report("claims only supported resource types while active", passed)


func _test_compiled_path_mapping() -> bool:
	return _report(
		"maps .gatepp sources to the generated .gd path",
		_loader._compiled_script_path(SOURCE_PATH) == _generated_script_path
	)


func _test_resource_type_without_output() -> bool:
	_remove_generated_file()
	Registry.set_active(true)
	return _report(
		"does not claim a source before GATE has generated its script",
		_loader._get_resource_type(SOURCE_PATH).is_empty()
	)


func _test_missing_output() -> bool:
	Registry.set_active(true)
	var result: Variant = _loader._load(
		SOURCE_PATH,
		SOURCE_PATH,
		false,
		ResourceLoader.CACHE_MODE_IGNORE
	)
	return _report("returns file-not-found when generated output is missing", result == ERR_FILE_NOT_FOUND)


func _test_successful_load() -> bool:
	if _generated_script_path.is_empty():
		return _report("loads generated GDScript", false)

	var directory_error := DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(_generated_script_path.get_base_dir())
	)
	if directory_error != OK:
		return _report("loads generated GDScript", false)

	var file := FileAccess.open(_generated_script_path, FileAccess.WRITE)
	if file == null:
		return _report("loads generated GDScript", false)

	file.store_string(GENERATED_SOURCE)
	file.close()

	Registry.set_active(true)
	var result: Variant = _loader._load(
		SOURCE_PATH,
		SOURCE_PATH,
		false,
		ResourceLoader.CACHE_MODE_IGNORE
	)
	var passed := false

	if result is GDScript:
		var instance: Variant = result.new()
		passed = (
			_loader._get_resource_type(SOURCE_PATH) == "GDScript"
			and instance.get_test_value() == "GATE++ loader works"
		)
	else:
		push_error(
			"GATE++ loader returned %s (%s); generated path: %s"
			% [str(result), type_string(typeof(result)), _generated_script_path]
		)
		var direct_result: Variant = ResourceLoader.load(
			_generated_script_path,
			"GDScript",
			ResourceLoader.CACHE_MODE_IGNORE
		)
		push_error(
			"Direct generated-script load returned %s (%s)."
			% [str(direct_result), type_string(typeof(direct_result))]
		)

	return _report("loads and executes the generated GDScript", passed)


func _test_registered_resource_load() -> bool:
	Registry.set_active(true)
	var resource := ResourceLoader.load(
		SOURCE_PATH,
		"GDScript",
		ResourceLoader.CACHE_MODE_IGNORE
	) as GDScript

	var passed := false
	if resource != null:
		var instance: Variant = resource.new()
		passed = instance.get_test_value() == "GATE++ loader works"

	return _report("loads .gatepp through Godot's ResourceLoader", passed)


func _create_source_fixture() -> void:
	var file := FileAccess.open(SOURCE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not create GATE++ resource loader test source.")
		return
	file.store_string("func loader_test() {}\n")
	file.close()


func _remove_source_fixture() -> void:
	if FileAccess.file_exists(SOURCE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SOURCE_PATH))


func _test_disabled_load() -> bool:
	Registry.set_active(false)
	var result: Variant = _loader._load(
		SOURCE_PATH,
		SOURCE_PATH,
		false,
		ResourceLoader.CACHE_MODE_IGNORE
	)
	return _report("refuses to load resources while disabled", result == ERR_UNAVAILABLE)


func _remove_generated_file() -> void:
	if not _generated_script_path.is_empty() and FileAccess.file_exists(_generated_script_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_generated_script_path))


func _report(test_name: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", test_name)
	else:
		push_error("FAIL: %s" % test_name)
	return passed
