extends SceneTree

const Loader := preload("res://addons/gatepp/runtime/resource_loader.gd")
const Registry := preload("res://addons/gatepp/runtime/registry.gd")

const FIXTURE_DIR := "res://tests/editor_fixtures"
const BUILD_DIR := "res://gatepp_build/tests/editor_fixtures"
const BASE_SOURCE := FIXTURE_DIR + "/base_fixture.gatepp"
const CHILD_SOURCE := FIXTURE_DIR + "/child_fixture.gatepp"
const SCENE_SOURCE := FIXTURE_DIR + "/scene_fixture.gatepp"
const SCENE_PATH := FIXTURE_DIR + "/script_attachment.tscn"
const CHILD_UID_PATH := CHILD_SOURCE + ".uid"

var _loader: GATEPPResourceLoader
var _child_uid := ResourceUID.INVALID_ID


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_loader = Loader.new()
	_create_fixtures()
	Registry.set_active(true)
	ResourceLoader.add_resource_format_loader(_loader, true)

	var failures := 0
	failures += int(not _test_uid_reference())
	failures += int(not _test_script_inheritance())
	failures += int(not _test_scene_attachment())
	failures += int(not _test_loader_registration_lifecycle())

	ResourceLoader.remove_resource_format_loader(_loader)
	Registry.set_active(false)
	_remove_fixtures()

	if failures == 0:
		print("GATE++ editor integration: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ editor integration: %d test(s) failed." % failures)
		quit(1)


func _test_uid_reference() -> bool:
	var uid_text := ResourceUID.id_to_text(_child_uid)
	var script := ResourceLoader.load(
		uid_text,
		"GDScript",
		ResourceLoader.CACHE_MODE_IGNORE
	) as GDScript
	var passed := false
	if script != null:
		var instance: Node = script.new()
		passed = instance.child_value() == "base child"
		instance.free()
	return _report("loads a .gatepp script by its Godot UID", passed)


func _test_script_inheritance() -> bool:
	var child_script := ResourceLoader.load(
		CHILD_SOURCE,
		"GDScript",
		ResourceLoader.CACHE_MODE_IGNORE
	) as GDScript
	var passed := false
	if child_script != null:
		var instance: Node = child_script.new()
		passed = (
			instance.base_value() == "base"
			and instance.child_value() == "base child"
		)
		instance.free()
	return _report("resolves inheritance between generated .gatepp scripts", passed)


func _test_scene_attachment() -> bool:
	var packed_scene := ResourceLoader.load(
		SCENE_PATH,
		"PackedScene",
		ResourceLoader.CACHE_MODE_IGNORE
	) as PackedScene
	var passed := false
	if packed_scene != null:
		var instance := packed_scene.instantiate()
		passed = (
			instance.get_script() != null
			and instance.child_value() == "base child"
		)
		instance.free()
	return _report("loads and instantiates a scene with a .gatepp script attached by UID", passed)


func _test_loader_registration_lifecycle() -> bool:
	var probe_source := FIXTURE_DIR + "/lifecycle_probe.gatepp"
	var probe_script := BUILD_DIR + "/lifecycle_probe.gd"
	_write(probe_source, "@gatepp lifecycle_probe\n")
	_write(
		probe_script,
		"extends Node\n\nfunc lifecycle_probe() -> bool:\n\treturn true\n"
	)

	var registered_result: Variant = ResourceLoader.load(
		probe_source,
		"",
		ResourceLoader.CACHE_MODE_IGNORE
	)
	var loaded_while_registered := registered_result is GDScript
	registered_result = null

	ResourceLoader.remove_resource_format_loader(_loader)
	# Use a second, never-before-loaded path so the resource cache cannot mask
	# whether the registered loader is actually consulted after removal.
	var unregistered_probe := FIXTURE_DIR + "/unregistered_probe.gatepp"
	_write(unregistered_probe, "@gatepp unregistered_probe\n")
	_write(
		BUILD_DIR + "/unregistered_probe.gd",
		"extends Node\n\nfunc unregistered_probe() -> bool:\n\treturn true\n"
	)
	var load_after_unregister: Variant = ResourceLoader.load(
		unregistered_probe,
		"",
		ResourceLoader.CACHE_MODE_IGNORE
	)
	var rejected_after_unregister := load_after_unregister == null
	print("DEBUG lifecycle: loaded while registered = ", loaded_while_registered)
	print("DEBUG lifecycle: rejected after unregister = ", rejected_after_unregister)
	print("DEBUG lifecycle: post-unregister result type = ", type_string(typeof(load_after_unregister)))
	load_after_unregister = null

	# Restore registration for cleanup and for symmetry with the plugin lifecycle.
	ResourceLoader.add_resource_format_loader(_loader, true)
	for path in [
		probe_source,
		probe_script,
		unregistered_probe,
		BUILD_DIR + "/unregistered_probe.gd"
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	return _report(
		"registers and unregisters the .gatepp extension with plugin lifecycle semantics",
		loaded_while_registered and rejected_after_unregister
	)

func _create_fixtures() -> void:
	_make_directory(FIXTURE_DIR)
	_make_directory(BUILD_DIR)

	_write(BASE_SOURCE, "extends Node\n")
	_write(CHILD_SOURCE, "extends Node\n")
	_write(SCENE_SOURCE, "extends Node\n")

	_write(
		BUILD_DIR + "/base_fixture.gd",
		"extends Node\n\nfunc base_value() -> String:\n\treturn \"base\"\n"
	)
	_write(
		BUILD_DIR + "/child_fixture.gd",
		"extends \"res://gatepp_build/tests/editor_fixtures/base_fixture.gd\"\n\nfunc child_value() -> String:\n\treturn base_value() + \" child\"\n"
	)
	_write(
		BUILD_DIR + "/scene_fixture.gd",
		"extends Node\n\nfunc child_value() -> String:\n\treturn \"base child\"\n"
	)

	_child_uid = ResourceUID.create_id()
	ResourceUID.add_id(_child_uid, CHILD_SOURCE)
	_write(CHILD_UID_PATH, ResourceUID.id_to_text(_child_uid) + "\n")

	_write(
		SCENE_PATH,
		'[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Script" uid="%s" path="%s" id="1"]\n\n[node name="ScriptAttachment" type="Node"]\nscript = ExtResource("1")\n'
		% [ResourceUID.id_to_text(_child_uid), CHILD_SOURCE]
	)


func _remove_fixtures() -> void:
	ResourceUID.remove_id(_child_uid)
	for path in [
		SCENE_PATH,
		BASE_SOURCE,
		CHILD_SOURCE,
		CHILD_SOURCE + ".uid",
		SCENE_SOURCE,
		BUILD_DIR + "/base_fixture.gd",
		BUILD_DIR + "/child_fixture.gd",
		BUILD_DIR + "/scene_fixture.gd"
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_remove_directory_if_empty(FIXTURE_DIR)
	_remove_directory_if_empty(BUILD_DIR)


func _write(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write integration fixture: " + path)
		return
	file.store_string(contents)
	file.close()


func _make_directory(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))


func _remove_directory_if_empty(path: String) -> void:
	var absolute_path := ProjectSettings.globalize_path(path)
	if DirAccess.dir_exists_absolute(absolute_path):
		var directory := DirAccess.open(path)
		if directory != null and directory.get_files().is_empty() and directory.get_directories().is_empty():
			DirAccess.remove_absolute(absolute_path)


func _report(test_name: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", test_name)
	else:
		push_error("FAIL: %s" % test_name)
	return passed
