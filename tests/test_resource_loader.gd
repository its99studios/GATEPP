extends SceneTree

const GATEPP_TEST_MODE := "isolated"

const Loader := preload("res://addons/gatepp/runtime/resource_loader.gd")
const Registry := preload("res://addons/gatepp/runtime/registry.gd")
const PathResolver := preload("res://addons/gatepp/runtime/path_resolver.gd")

const SOURCE_PATH := "res://tests/loader_fixture.gatepp"
const MULTI_TEST_ROOT := "user://gatepp_runtime_path_resolver_tests"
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
	_create_source_fixture()
	_generated_gate_path = PathResolver.get_output_path(SOURCE_PATH, "res://")
	_generated_script_path = _generated_gate_path.get_basename() + ".gd"

	var tests := [
		["recognized", _test_recognized_extensions],
		["disabled_state", _test_disabled_state],
		["active_types", _test_active_type_handling],
		["mapping", _test_compiled_path_mapping],
		["export_dependencies", _test_export_dependencies],
		["missing_source_mapping", _test_missing_source_mapping],
		["multi_mapping", _test_multi_compiled_path_mapping],
		["no_output", _test_resource_type_without_output],
		["missing_output", _test_missing_output],
		["successful_load", _test_successful_load],
		["registered_load", _test_registered_resource_load],
		["disabled_load", _test_disabled_load],
	]
	var args := OS.get_cmdline_user_args()
	var target := args[0] if not args.is_empty() else ""
	var target_index := -1
	for i in tests.size():
		if tests[i][0] == target:
			target_index = i
			break
	if target_index < 0:
		push_error("Pass a valid test name as a user argument.")
		quit(2)
		return

	var failures := 0
	for i in target_index + 1:
		var passed: bool = tests[i][1].call()
		print("DIAGNOSTIC COMPLETE: ", tests[i][0])
		if not passed:
			failures += 1
			break

	Registry.set_active(false)
	_remove_generated_file()
	_remove_source_fixture()
	_loader = null
	print("Diagnostic prefix through '%s': %s" % [
		target,
		"passed" if failures == 0 else "failed"
	])
	quit(0 if failures == 0 else 1)


func _test_recognized_extensions() -> bool:
	return _report(
		"recognizes the .gatepp extension",
		_loader._get_recognized_extensions() == PackedStringArray(["gatepp"])
	)


func _test_disabled_state() -> bool:
	Registry.set_active(false)
	if Engine.is_editor_hint():
		return _report(
			"does not claim resources while the editor plugin is disabled",
			not _loader._handles_type(&"Script")
			and _loader._get_resource_type(SOURCE_PATH).is_empty()
		)

	# A headless game/runtime process must not inherit the editor plugin's
	# activation state. With generated output present, it still owns .gatepp
	# resource loading even while the editor Registry is inactive.
	return _report(
		"recognizes .gatepp resources in runtime without editor plugin state",
		_loader._handles_type(&"Script")
		and _loader._recognize_path(SOURCE_PATH, &"Script")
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


func _test_export_dependencies() -> bool:
	return _report(
		"exposes the generated .gd script as an export dependency",
		_loader._get_dependencies(SOURCE_PATH, false) == PackedStringArray([_generated_script_path])
		and _loader._get_dependencies(SOURCE_PATH, true) == PackedStringArray([_generated_script_path + "::GDScript"])
	)


func _test_missing_source_mapping() -> bool:
	var missing_source := "res://tests/runtime_source_not_exported.gatepp"
	var expected := "res://gatepp_build/tests/runtime_source_not_exported.gate"
	return _report(
		"maps ordinary .gatepp sources when source text is absent from the export",
		not FileAccess.file_exists(missing_source)
		and PathResolver.get_output_path(missing_source, "res://") == expected
	)


func _test_multi_compiled_path_mapping() -> bool:
	var directory_error := DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(MULTI_TEST_ROOT)
	)
	if directory_error != OK:
		return _report("maps @multi contributors to their primary generated script", false)

	var primary_path := MULTI_TEST_ROOT.path_join("primary.gatepp")
	var secondary_path := MULTI_TEST_ROOT.path_join("secondary.gatepp")
	var primary_file := FileAccess.open(primary_path, FileAccess.WRITE)
	var secondary_file := FileAccess.open(secondary_path, FileAccess.WRITE)
	if primary_file == null or secondary_file == null:
		if primary_file != null:
			primary_file.close()
		if secondary_file != null:
			secondary_file.close()
		return _report("maps @multi contributors to their primary generated script", false)

	primary_file.store_string("@multi\nclass_name RuntimePathResolverFixture\nextends RefCounted\n")
	secondary_file.store_string("class_name RuntimePathResolverFixture\n")
	primary_file.close()
	secondary_file.close()

	var expected := MULTI_TEST_ROOT.path_join("gatepp_build/primary.gate")
	var primary_result := PathResolver.get_output_path(primary_path, MULTI_TEST_ROOT)
	var secondary_result := PathResolver.get_output_path(secondary_path, MULTI_TEST_ROOT)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(primary_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(secondary_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MULTI_TEST_ROOT))

	return _report(
		"maps @multi contributors to their primary generated script",
		primary_result == expected and secondary_result == expected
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
	var resource: GDScript = ResourceLoader.load(
		SOURCE_PATH,
		"GDScript",
		ResourceLoader.CACHE_MODE_IGNORE
	) as GDScript

	var passed := false
	var instance: Variant = null
	if resource != null:
		instance = resource.new()
		passed = instance.get_test_value() == "GATE++ loader works"

	print("Registered resource path: ", resource.resource_path if resource != null else "<null>")
	print("Source cached: ", ResourceLoader.has_cached(SOURCE_PATH))
	print("Generated script cached before release: ", ResourceLoader.has_cached(_generated_script_path))
	var cached_script: Resource = ResourceLoader.get_cached_ref(_generated_script_path)
	print("Cached generated resource: ", cached_script)
	if cached_script != null:
		print("Cached generated resource type: ", cached_script.get_class())
		print("Cached generated resource path: ", cached_script.resource_path)

	instance = null
	resource = null
	cached_script = null
	print("Released registered instance, resource, and diagnostic cache references.")
	print("Generated script cached after release: ", ResourceLoader.has_cached(_generated_script_path))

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
	if Engine.is_editor_hint():
		return _report(
			"refuses to load resources while the editor plugin is disabled",
			result == ERR_UNAVAILABLE
		)
	return _report(
		"loads generated .gatepp scripts in runtime without editor plugin state",
		result is GDScript
	)


func _remove_generated_file() -> void:
	if not _generated_script_path.is_empty() and FileAccess.file_exists(_generated_script_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_generated_script_path))


func _report(test_name: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", test_name)
	else:
		push_error("FAIL: %s" % test_name)
	return passed
