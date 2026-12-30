extends SceneTree

const GATEPP_TEST_MODE := "isolated"

const Loader := preload("res://addons/gatepp/runtime/resource_loader.gd")
const Registry := preload("res://addons/gatepp/runtime/registry.gd")
const SourceRegistry := preload("res://addons/gatepp/editor/source_registry.gd")
const SourceScript := preload("res://addons/gatepp/editor/source_script.gd")
const SourceSaver := preload("res://addons/gatepp/editor/source_saver.gd")
const DoorHeaderUIDManager := preload("res://addons/gatepp/editor/door_header_uid_manager.gd")
const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const GateBuilder := preload("res://addons/gate/compiler/builder.gd")
const Plugin := preload("res://addons/gatepp/plugin.gd")

const FIXTURE_DIR := "res://tests/editor_fixtures"
const BUILD_DIR := "res://gatepp_build/tests/editor_fixtures"
const BASE_SOURCE := FIXTURE_DIR + "/base_fixture.gatepp"
const CHILD_SOURCE := FIXTURE_DIR + "/child_fixture.gatepp"
const SCENE_SOURCE := FIXTURE_DIR + "/scene_fixture.gatepp"
const SCENE_PATH := FIXTURE_DIR + "/script_attachment.tscn"
const DIRECT_SOURCE := FIXTURE_DIR + "/direct_assignment.gatepp"
const DIRECT_SCENE_PATH := FIXTURE_DIR + "/direct_assignment.tscn"
const DIRECT_SCRIPT_PATH := BUILD_DIR + "/direct_assignment.gd"
const CHILD_SCRIPT_PATH := BUILD_DIR + "/child_fixture.gd"
const CHILD_UID_PATH := CHILD_SCRIPT_PATH + ".uid"
const UID_REBUILD_SOURCE := "res://tests/uid_rebuild_fixture.gatepp"
const UID_REBUILD_GATE := "res://gatepp_build/tests/uid_rebuild_fixture.gate"
const UID_REBUILD_SCRIPT := "res://gatepp_build/tests/uid_rebuild_fixture.gd"
const UID_REBUILD_SIDECAR := UID_REBUILD_SCRIPT + ".uid"
const UID_RENAME_OLD_SOURCE := "res://tests/uid_rename_old.gatepp"
const UID_RENAME_NEW_SOURCE := "res://tests/uid_rename_new.gatepp"
const UID_RENAME_OLD_SCRIPT := "res://gatepp_build/tests/uid_rename_old.gd"
const UID_RENAME_NEW_SCRIPT := "res://gatepp_build/tests/uid_rename_new.gd"
const UID_RENAME_OLD_SIDECAR := UID_RENAME_OLD_SCRIPT + ".uid"
const UID_RENAME_NEW_SIDECAR := UID_RENAME_NEW_SCRIPT + ".uid"
const DOOR_UID_OLD_PATH := "res://tests/door_uid_old.door"
const DOOR_UID_NEW_PATH := "res://tests/door_uid_new.door"
const DOOR_UID_OLD_SIDECAR := DOOR_UID_OLD_PATH + ".uid"
const DOOR_UID_NEW_SIDECAR := DOOR_UID_NEW_PATH + ".uid"
const UID_CLEANUP_DIR := "res://tests/uid_cleanup_fixture"
const UID_CLEANUP_BUILD_DIR := UID_CLEANUP_DIR + "/gatepp_build"
const UID_CLEANUP_NESTED_DIR := UID_CLEANUP_DIR + "/nested"

var _loader: GATEPPResourceLoader
var _child_uid := ResourceUID.INVALID_ID


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_loader = Loader.new()
	_create_fixtures()
	Registry.set_active(true)

	var failures := 0
	failures += int(not _test_uid_cleanup_skips_build_directory())
	failures += int(not _test_door_header_uid_assignment())
	failures += int(not _test_uid_stability_across_rebuilds())
	failures += int(not _test_uid_stability_across_renames())
	failures += int(not _test_uid_reference())
	_print_resource_diagnostics("after UID reference test")
	failures += int(not _test_script_inheritance())
	_print_resource_diagnostics("after inheritance test")
	failures += int(not _test_scene_attachment())
	_print_resource_diagnostics("after scene attachment test")
	failures += int(not _test_direct_gatepp_assignment())
	failures += int(not _test_bigint_end_to_end())
	failures += int(not _test_vector_n_end_to_end())
	_print_resource_diagnostics("after direct .gatepp assignment test")
	failures += int(not _test_editor_source_cache_identity())
	_print_resource_diagnostics("after editor source cache identity test")
	failures += int(not _test_loader_registration_lifecycle())
	_print_resource_diagnostics("after loader lifecycle test")

	Registry.set_active(false)
	_remove_fixtures()

	if failures == 0:
		print("GATE++ editor integration: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ editor integration: %d test(s) failed." % failures)
		quit(1)


func _test_uid_cleanup_skips_build_directory() -> bool:
	_make_directory(UID_CLEANUP_DIR)
	_make_directory(UID_CLEANUP_BUILD_DIR)
	_make_directory(UID_CLEANUP_NESTED_DIR)

	var root_source := UID_CLEANUP_DIR + "/root.gatepp"
	var root_uid := root_source + ".uid"
	var nested_source := UID_CLEANUP_NESTED_DIR + "/nested.gate"
	var nested_uid := nested_source + ".uid"
	var build_source := UID_CLEANUP_BUILD_DIR + "/generated.gate"
	var build_uid := build_source + ".uid"

	for path in [root_source, nested_source, build_source]:
		_write(path, "# UID cleanup fixture\\n")
	for path in [root_uid, nested_uid, build_uid]:
		_write(path, "uid://fixture\\n")

	var plugin := Plugin.new()
	var removed := plugin._remove_intermediate_uids(UID_CLEANUP_DIR)
	var passed := (
		removed
		and not FileAccess.file_exists(root_uid)
		and not FileAccess.file_exists(nested_uid)
		and FileAccess.file_exists(build_uid)
	)
	plugin = null

	for path in [root_source, root_uid, nested_source, nested_uid, build_source, build_uid]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for path in [UID_CLEANUP_NESTED_DIR, UID_CLEANUP_BUILD_DIR, UID_CLEANUP_DIR]:
		if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	return _report("intermediate UID cleanup skips gatepp_build and its contents", passed)


func _test_door_header_uid_assignment() -> bool:
	_write(DOOR_UID_OLD_PATH, "# Door Header UID fixture\\n")
	var assigned_uid := DoorHeaderUIDManager.ensure_uid(DOOR_UID_OLD_PATH)
	var uid_text := ResourceUID.id_to_text(assigned_uid) if assigned_uid != ResourceUID.INVALID_ID else ""
	var sidecar_text := FileAccess.get_file_as_string(DOOR_UID_OLD_SIDECAR).strip_edges() if FileAccess.file_exists(DOOR_UID_OLD_SIDECAR) else ""
	var stable_uid := DoorHeaderUIDManager.ensure_uid(DOOR_UID_OLD_PATH)
	SourceRegistry.set_active(true)
	var loader: Variant = load("res://addons/gatepp/editor/door_header_resource_loader.gd").new()
	var loader_uid: int = loader._get_resource_uid(DOOR_UID_OLD_PATH)
	SourceRegistry.set_active(false)

	var rename_error := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(DOOR_UID_OLD_PATH),
		ProjectSettings.globalize_path(DOOR_UID_NEW_PATH)
	)
	var sidecar_rename_error := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(DOOR_UID_OLD_SIDECAR),
		ProjectSettings.globalize_path(DOOR_UID_NEW_SIDECAR)
	)
	var renamed_uid := DoorHeaderUIDManager.ensure_uid(DOOR_UID_NEW_PATH) if rename_error == OK and sidecar_rename_error == OK else ResourceUID.INVALID_ID
	var resolved_path := ResourceUID.get_id_path(assigned_uid) if assigned_uid != ResourceUID.INVALID_ID else ""

	var passed: bool = (
		assigned_uid != ResourceUID.INVALID_ID
		and uid_text.begins_with("uid://")
		and sidecar_text == uid_text
		and stable_uid == assigned_uid
		and loader_uid == assigned_uid
		and rename_error == OK
		and sidecar_rename_error == OK
		and renamed_uid == assigned_uid
		and resolved_path == DOOR_UID_NEW_PATH
		and ResourceUID.ensure_path(uid_text) == DOOR_UID_NEW_PATH
		and not FileAccess.file_exists(DOOR_UID_OLD_PATH + ".uid")
		and DoorHeaderUIDManager.ensure_uid(DIRECT_SOURCE) == ResourceUID.INVALID_ID
		and not FileAccess.file_exists(DIRECT_SOURCE + ".uid")
	)
	if assigned_uid != ResourceUID.INVALID_ID:
		ResourceUID.remove_id(assigned_uid)
	loader = null
	return _report(
		"automatically assigns, persists, resolves, and preserves Door Header UIDs across renames",
		passed
	)


func _test_uid_stability_across_rebuilds() -> bool:
	_write(
		UID_REBUILD_SOURCE,
		"extends RefCounted\n\nfunc get_build_value() -> String:\n\treturn \"before\"\n"
	)
	var first_gate_error := Builder.build_file(UID_REBUILD_SOURCE, "res://", false)
	if first_gate_error != OK:
		return _report("builds a GATE++ source for UID stability testing", false)

	# Refresh every generated .gate file before the project-wide GATE build.
	# Otherwise an old output for a tracked .gatepp test fixture can retain
	# annotations that the current GATE++ compiler would strip.
	var refresh_result: Dictionary = Builder.build_all("res://", false)
	if not bool(refresh_result.get("success", false)):
		_print_gatepp_build_failure("UID rebuild GATE++ refresh", refresh_result)
		return _report("refreshes all GATE++ outputs before the project-wide GATE build", false)

	var first_gate_builder := GateBuilder.new()
	var first_gate_build := first_gate_builder.build("res://")
	if int(first_gate_build.get("failed", 1)) > 0 or not FileAccess.file_exists(UID_REBUILD_SCRIPT):
		_print_gate_build_failure("UID rebuild initial build", first_gate_build, first_gate_builder.errors)
		return _report("builds the generated GDScript for UID stability testing", false)

	var stable_uid := ResourceUID.create_id()
	ResourceUID.add_id(stable_uid, UID_REBUILD_SCRIPT)
	_write(UID_REBUILD_SIDECAR, ResourceUID.id_to_text(stable_uid) + "\n")

	_write(
		UID_REBUILD_SOURCE,
		"extends RefCounted\n\nfunc get_build_value() -> String:\n\treturn \"after\"\n"
	)
	var second_gate_error := Builder.build_file(UID_REBUILD_SOURCE, "res://", false)
	if second_gate_error != OK:
		ResourceUID.remove_id(stable_uid)
		return _report("rebuilds a changed GATE++ source", false)

	var second_gate_build := GateBuilder.new().build("res://")
	var sidecar_text := ""
	var sidecar := FileAccess.open(UID_REBUILD_SIDECAR, FileAccess.READ)
	if sidecar != null:
		sidecar_text = sidecar.get_as_text().strip_edges()
		sidecar.close()

	var loaded := ResourceLoader.load(
		ResourceUID.id_to_text(stable_uid),
		"GDScript",
		ResourceLoader.CACHE_MODE_IGNORE
	) as GDScript
	var value := ""
	if loaded != null:
		var instance: RefCounted = loaded.new()
		value = instance.get_build_value()
		instance = null

	var passed := (
		int(second_gate_build.get("failed", 1)) == 0
		and FileAccess.file_exists(UID_REBUILD_SIDECAR)
		and sidecar_text == ResourceUID.id_to_text(stable_uid)
		and ResourceUID.get_id_path(stable_uid) == UID_REBUILD_SCRIPT
		and value == "after"
	)
	ResourceUID.remove_id(stable_uid)
	return _report("preserves the generated .gd UID and loads rebuilt code by that UID", passed)


func _test_uid_stability_across_renames() -> bool:
	_write(
		UID_RENAME_OLD_SOURCE,
		"extends RefCounted\n\nfunc get_rename_value() -> String:\n\treturn \"renamed\"\n"
	)
	var first_build := Builder.build_all("res://", false)
	var first_gate_builder := GateBuilder.new()
	var first_gate_build := first_gate_builder.build("res://")
	var first_failed: PackedStringArray = first_build.get("failed", PackedStringArray())
	var first_gate_failed: int = int(first_gate_build.get("failed", 1))
	if (
		not FileAccess.file_exists(UID_RENAME_OLD_SCRIPT)
		or not first_failed.is_empty()
		or first_gate_failed > 0
	):
		_print_gatepp_build_failure("UID rename initial build", first_build)
		_print_gate_build_failure("UID rename initial build", first_gate_build, first_gate_builder.errors)
		return _report("builds a source before testing UID preservation across renames", false)

	var stable_uid := ResourceUID.create_id()
	ResourceUID.add_id(stable_uid, UID_RENAME_OLD_SCRIPT)
	_write(UID_RENAME_OLD_SIDECAR, ResourceUID.id_to_text(stable_uid) + "\n")

	var rename_error := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(UID_RENAME_OLD_SOURCE),
		ProjectSettings.globalize_path(UID_RENAME_NEW_SOURCE)
	)
	if rename_error != OK:
		ResourceUID.remove_id(stable_uid)
		return _report("renames a GATE++ source fixture", false)

	var second_build := Builder.build_all("res://", false)
	var second_gate_build := GateBuilder.new().build("res://")
	var second_failed: PackedStringArray = second_build.get("failed", PackedStringArray())
	var second_gate_failed: int = int(second_gate_build.get("failed", 1))
	var sidecar_text := ""
	var sidecar := FileAccess.open(UID_RENAME_NEW_SIDECAR, FileAccess.READ)
	if sidecar != null:
		sidecar_text = sidecar.get_as_text().strip_edges()
		sidecar.close()

	var loaded := ResourceLoader.load(
		ResourceUID.id_to_text(stable_uid),
		"GDScript",
		ResourceLoader.CACHE_MODE_IGNORE
	) as GDScript
	var value := ""
	if loaded != null:
		var instance: RefCounted = loaded.new()
		value = instance.get_rename_value()
		instance = null

	var passed := (
		second_failed.is_empty()
		and second_gate_failed == 0
		and not FileAccess.file_exists(UID_RENAME_OLD_SIDECAR)
		and FileAccess.file_exists(UID_RENAME_NEW_SIDECAR)
		and sidecar_text == ResourceUID.id_to_text(stable_uid)
		and ResourceUID.get_id_path(stable_uid) == UID_RENAME_NEW_SCRIPT
		and value == "renamed"
	)
	ResourceUID.remove_id(stable_uid)
	return _report("preserves the generated .gd UID when its unchanged .gatepp source is renamed", passed)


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
	return _report(
		"loads the generated .gd script by its Godot UID",
		passed and ResourceUID.get_id_path(_child_uid) == CHILD_SCRIPT_PATH
		and FileAccess.file_exists(CHILD_UID_PATH)
	)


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
	return _report("loads and instantiates a scene referencing the generated .gd by UID", passed)



func _test_direct_gatepp_assignment() -> bool:
	var build_error := Builder.build_file(DIRECT_SOURCE, "res://", false)
	if build_error != OK:
		return _report("builds a direct-assignment fixture", false)

	var gate_build := GateBuilder.new().build("res://")
	if int(gate_build.get("failed", 1)) > 0 or not FileAccess.file_exists(DIRECT_SCRIPT_PATH):
		return _report("compiles the direct-assignment fixture to GDScript", false)

	var script := ResourceLoader.load(
		DIRECT_SOURCE,
		"GDScript",
		ResourceLoader.CACHE_MODE_IGNORE
	) as GDScript
	if script == null:
		return _report("loads the original .gatepp path as an executable GDScript", false)

	var node := Node.new()
	node.set_script(script)
	var direct_assignment_works: bool = (
		node.get_script() == script
		and node.direct_assignment_value() == "assigned through gatepp"
		and script.resource_path == DIRECT_SOURCE
	)
	if not direct_assignment_works:
		node.free()
		return _report("assigns and executes .gatepp directly on a Node", false)

	var packed := PackedScene.new()
	var pack_error := packed.pack(node)
	node.free()
	if pack_error != OK:
		return _report("packs a scene with a directly assigned .gatepp script", false)

	var save_error := ResourceSaver.save(packed, DIRECT_SCENE_PATH)
	if save_error != OK:
		return _report("saves a scene with a directly assigned .gatepp script", false)

	var scene_text := FileAccess.get_file_as_string(DIRECT_SCENE_PATH)
	var scene_references_source := (
		scene_text.contains("direct_assignment.gatepp")
		and not scene_text.contains("direct_assignment.gd")
	)
	var reloaded_scene := ResourceLoader.load(
		DIRECT_SCENE_PATH,
		"PackedScene",
		ResourceLoader.CACHE_MODE_IGNORE
	) as PackedScene
	var restored := reloaded_scene.instantiate() if reloaded_scene != null else null
	var scene_round_trip_works: bool = (
		restored != null
		and restored.get_script() != null
		and restored.direct_assignment_value() == "assigned through gatepp"
		and restored.get_script().resource_path == DIRECT_SOURCE
	)
	if restored != null:
		restored.free()

	return _report(
		"assigns .gatepp directly, then saves and reloads the scene using the source path",
		direct_assignment_works and scene_references_source and scene_round_trip_works
	)


func _test_bigint_end_to_end() -> bool:
	const source_path := "res://tests/bigint_end_to_end.gatepp"
	const script_path := "res://gatepp_build/tests/bigint_end_to_end.gd"
	_write(
		source_path,
		"extends RefCounted\n\nfunc calculate() -> String:\n"
		+ "\tvar a: BigInt = 100n\n"
		+ "\tvar b: BigInt = 25n\n"
		+ "\tvar sum: BigInt = a + b\n"
		+ "\tvar difference: BigInt = a - b\n"
		+ "\tvar product: BigInt = a * b\n"
		+ "\tvar quotient: BigInt = a / b\n"
		+ "\tvar remainder: BigInt = a % b\n"
		+ "\treturn sum.as_string() + \",\" + difference.as_string() + \",\" + product.as_string() + \",\" + quotient.as_string() + \",\" + remainder.as_string()\n"
		+ "\nfunc compare_values() -> String:\n"
		+ "\tvar a: BigInt = 100n\n"
		+ "\tvar b: BigInt = 100n\n"
		+ "\tvar ordinary: int = 100\n"
		+ "\tvar equal_value: bool = a == ordinary\n"
		+ "\tvar unequal_value: bool = a != ordinary\n"
		+ "\tvar strict_equal: bool = a === ordinary\n"
		+ "\tvar strict_unequal: bool = a !== ordinary\n"
		+ "\tvar bigint_equal: bool = a == b\n"
		+ "\tvar bigint_strict_equal: bool = a === b\n"
		+ "\tvar same_reference: BigInt = a\n"
		+ "\tvar same_ref_strict_equal: bool = a === same_reference\n"
		+ "\tvar same_ref_strict_unequal: bool = a !== same_reference\n"
		+ "\tvar less_than: bool = a < 101\n"
		+ "\tvar less_equal: bool = a <= 100\n"
		+ "\tvar greater_than: bool = a > 99\n"
		+ "\tvar greater_equal: bool = a >= 100\n"
		+ "\treturn str(equal_value) + \",\" + str(unequal_value) + \",\" + str(strict_equal) + \",\" + str(strict_unequal) + \",\" + str(bigint_equal) + \",\" + str(bigint_strict_equal) + \",\" + str(same_ref_strict_equal) + \",\" + str(same_ref_strict_unequal) + \",\" + str(less_than) + \",\" + str(less_equal) + \",\" + str(greater_than) + \",\" + str(greater_equal)\n"
	)
	var gatepp_error := Builder.build_file(source_path, "res://", false)
	if gatepp_error != OK:
		_remove_bigint_fixture(source_path, script_path)
		return _report("builds a BigInt GATE++ end-to-end fixture", false)

	var gate_builder := GateBuilder.new()
	var gate_result := gate_builder.build("res://")
	if int(gate_result.get("failed", 1)) > 0 or not FileAccess.file_exists(script_path):
		_print_gate_build_failure("BigInt end-to-end fixture", gate_result, gate_builder.errors)
		_remove_bigint_fixture(source_path, script_path)
		return _report("compiles BigInt operations through GATE", false)

	var script := ResourceLoader.load(
		script_path,
		"GDScript",
		ResourceLoader.CACHE_MODE_IGNORE
	) as GDScript
	var actual := ""
	var comparisons := ""
	if script != null:
		var instance: RefCounted = script.new()
		actual = instance.calculate()
		comparisons = instance.compare_values()
		instance = null
	_remove_bigint_fixture(source_path, script_path)
	return _report(
		"compiles and executes BigInt arithmetic, comparisons, and equality through GATE and Godot",
		script != null
		and actual == "125,75,2500,4,0"
		and comparisons == "true,false,false,true,true,false,true,false,true,true,true,true"
	)


func _test_vector_n_end_to_end() -> bool:
	const source_path := "res://tests/vector_n_end_to_end.gatepp"
	const script_path := "res://gatepp_build/tests/vector_n_end_to_end.gd"
	_write(
		source_path,
		"extends RefCounted\n\n"
		+ "func calculate() -> String:\n"
		+ "\tvar a: VectorN = nf(1.0, 2.0, 3.0)\n"
		+ "\tvar b: VectorN = nf(4.0, 5.0, 6.0)\n"
		+ "\tvar sum := a + b\n"
		+ "\tvar scaled := sum * 2.0\n"
		+ "\tvar component: float = scaled[1]\n"
		+ "\tvar expected: VectorN = nf(5.0, 7.0, 9.0)\n"
		+ "\tvar equal: bool = sum == expected\n"
		+ "\tvar native: Vector3 = Vector3(5.0, 7.0, 9.0)\n"
		+ "\tvar strict_equal: bool = sum === native\n"
		+ "\tvar integers: VectorNi = ni(10, 20, 30)\n"
		+ "\tvar native_integer: Vector3i = Vector3i(10, 20, 30)\n"
		+ "\tvar integer_strict_equal: bool = integers === native_integer\n"
		+ "\tvar remainder := integers % 7\n"
		+ "\treturn str(component) + \", \" + str(equal) + \", \" + str(strict_equal) + \", \" + str(integer_strict_equal) + \", \" + str(remainder[0])\n"
	)
	var gatepp_error := Builder.build_file(source_path, "res://", false)
	if gatepp_error != OK:
		_remove_vector_n_fixture(source_path, script_path)
		return _report("builds a VectorN GATE++ end-to-end fixture", false)
	var gate_builder := GateBuilder.new()
	var gate_result := gate_builder.build("res://")
	if int(gate_result.get("failed", 1)) > 0 or not FileAccess.file_exists(script_path):
		_print_gate_build_failure("VectorN end-to-end fixture", gate_result, gate_builder.errors)
		_remove_vector_n_fixture(source_path, script_path)
		return _report("compiles VectorN operators and indexing through GATE", false)
	var script := ResourceLoader.load(script_path, "GDScript", ResourceLoader.CACHE_MODE_IGNORE) as GDScript
	var actual := ""
	if script != null:
		var instance: RefCounted = script.new()
		actual = instance.calculate()
		instance = null
	_remove_vector_n_fixture(source_path, script_path)
	return _report(
		"compiles and executes VectorN arithmetic, comparisons, indexing, strict equality, and VectorNi remainder",
		script != null and actual == "14.0, true, false, false, 3"
	)


func _remove_vector_n_fixture(source_path: String, script_path: String) -> void:
	for path in [
		source_path,
		script_path,
		script_path + ".uid",
		script_path.trim_suffix(".gd") + ".gate",
		script_path.trim_suffix(".gd") + ".gate.map"
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _remove_bigint_fixture(source_path: String, script_path: String) -> void:
	for path in [
		source_path,
		script_path,
		script_path + ".uid",
		script_path.trim_suffix(".gd") + ".gate",
		script_path.trim_suffix(".gd") + ".gate.map"
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _test_editor_source_cache_identity() -> bool:
	var runtime_script := ResourceLoader.load(
		DIRECT_SOURCE,
		"GDScript",
		ResourceLoader.CACHE_MODE_REUSE
	) as GDScript
	if runtime_script == null:
		return _report("loads the executable resource before testing editor source identity", false)

	var original_text := FileAccess.get_file_as_string(DIRECT_SOURCE)
	SourceRegistry.set_active(true)
	var language := SourceRegistry.language()
	if language == null or language._get_name() != "GATE++":
		SourceRegistry.set_active(false)
		SourceRegistry.release()
		return _report("creates the registered GATE++ editor source language", false)

	var source_script := SourceScript.new() as Script
	source_script.set_path_cache(DIRECT_SOURCE)
	source_script.source_code = original_text

	# This test runs in a bare SceneTree rather than an EditorPlugin session.
	# Register the saver explicitly so the test exercises its behavior without
	# relying on the editor's automatic global-class saver registration.
	var source_saver := SourceSaver.new()
	ResourceSaver.add_resource_format_saver(source_saver, true)

	var source_cache_before_save := ResourceLoader.get_cached_ref(DIRECT_SOURCE) == runtime_script
	var executable_cache_before_save := ResourceLoader.get_cached_ref(DIRECT_SCRIPT_PATH) == runtime_script
	var save_error := ResourceSaver.save(source_script, DIRECT_SOURCE)
	var source_cache_after_save := ResourceLoader.get_cached_ref(DIRECT_SOURCE) == runtime_script
	var executable_cache_after_save := ResourceLoader.get_cached_ref(DIRECT_SCRIPT_PATH) == runtime_script
	var saved_source_matches := FileAccess.get_file_as_string(DIRECT_SOURCE) == original_text
	ResourceSaver.remove_resource_format_saver(source_saver)

	print("EDITOR SOURCE CACHE DIAGNOSTICS:")
	print("  source_cache_before_save=", source_cache_before_save)
	print("  executable_cache_before_save=", executable_cache_before_save)
	print("  save_error=", error_string(save_error), " (", save_error, ")")
	print("  source_cache_after_save=", source_cache_after_save)
	print("  executable_cache_after_save=", executable_cache_after_save)
	print("  saved_source_matches=", saved_source_matches)
	print("  source_script_class=", source_script.get_class())
	print("  source_script_attached_script_matches=", source_script.get_script() == SourceScript)
	print("  source_script_path=", source_script.resource_path)

	source_script = null
	language = null
	SourceRegistry.set_active(false)
	SourceRegistry.release()

	return _report(
		"keeps the editor-only source script separate from the executable resource cache",
		not source_cache_before_save
		and executable_cache_before_save
		and save_error == OK
		and not source_cache_after_save
		and executable_cache_after_save
		and saved_source_matches
	)


func _test_loader_registration_lifecycle() -> bool:
	# The editor plugin controls source-resource handling in the editor process.
	# A game process must still resolve .gatepp scripts without inheriting that
	# editor-only activation flag.
	Registry.set_active(false)
	var runtime_claims_without_editor_plugin := (
		_loader._handles_type(&"Script")
		and _loader._recognize_path(CHILD_SOURCE, &"Script")
		and _loader._get_resource_type(CHILD_SOURCE) == "GDScript"
	)
	var runtime_loads_without_editor_plugin := _loader._load(
		CHILD_SOURCE,
		CHILD_SOURCE,
		false,
		ResourceLoader.CACHE_MODE_IGNORE
	) is GDScript

	Registry.set_active(true)
	return _report(
		"loads .gatepp scripts in the game runtime without editor plugin state",
		runtime_claims_without_editor_plugin and runtime_loads_without_editor_plugin
	)

func _print_gatepp_build_failure(stage: String, result: Dictionary) -> void:
	print("GATE++ build diagnostics: ", stage)
	print("  success=", result.get("success", false))
	for key in ["built", "unchanged", "failed", "removed"]:
		var paths: PackedStringArray = result.get(key, PackedStringArray())
		print("  ", String(key).capitalize(), ": ", paths.size())
		if key == "failed":
			for path in paths:
				print("    FAILED: ", path)


func _print_gate_build_failure(
	stage: String,
	result: Dictionary,
	build_errors: PackedStringArray
) -> void:
	print("GATE build diagnostics: ", stage)
	print("  failed=", result.get("failed", "missing"))
	for message in build_errors:
		print("  ERROR: ", message)
	for message in result.get("warnings", PackedStringArray()):
		print("  WARNING: ", message)


func _print_resource_diagnostics(stage: String) -> void:
	print("RESOURCE DIAGNOSTICS: ", stage)
	for path in [
		BASE_SOURCE,
		CHILD_SOURCE,
		BUILD_DIR + "/base_fixture.gd",
		BUILD_DIR + "/child_fixture.gd",
		SCENE_PATH
	]:
		var cached := ResourceLoader.get_cached_ref(path)
		if cached == null:
			print("  ", path, ": not cached")
		else:
			print(
				"  ",
				path,
				": cached type=",
				cached.get_class(),
				", resource_path=",
				cached.resource_path,
				", reference_count=",
				cached.get_reference_count()
			)
		cached = null


func _create_fixtures() -> void:
	_make_directory(FIXTURE_DIR)
	_make_directory(BUILD_DIR)

	_write(
		BASE_SOURCE,
		"extends Node\n\nfunc base_value() -> String:\n\treturn \"base\"\n"
	)
	_write(
		CHILD_SOURCE,
		"extends \"res://gatepp_build/tests/editor_fixtures/base_fixture.gd\"\n\nfunc child_value() -> String:\n\treturn base_value() + \" child\"\n"
	)
	_write(
		SCENE_SOURCE,
		"extends Node\n\nfunc child_value() -> String:\n\treturn \"base child\"\n"
	)
	_write(
		DIRECT_SOURCE,
		"extends Node\n\nfunc direct_assignment_value() -> String:\n\treturn \"assigned through gatepp\"\n"
	)

	_child_uid = ResourceUID.create_id()
	ResourceUID.add_id(_child_uid, CHILD_SCRIPT_PATH)
	_write(CHILD_UID_PATH, ResourceUID.id_to_text(_child_uid) + "\n")

	_write(
		SCENE_PATH,
		'[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Script" uid="%s" path="%s" id="1"]\n\n[node name="ScriptAttachment" type="Node"]\nscript = ExtResource("1")\n'
		% [ResourceUID.id_to_text(_child_uid), CHILD_SCRIPT_PATH]
	)


func _remove_fixtures() -> void:
	ResourceUID.remove_id(_child_uid)
	for path in [
		SCENE_PATH,
		BASE_SOURCE,
		CHILD_SOURCE,
		CHILD_UID_PATH,
		SCENE_SOURCE,
		DIRECT_SOURCE,
		DIRECT_SCENE_PATH,
		DIRECT_SCRIPT_PATH,
		DIRECT_SCRIPT_PATH + ".uid",
		DIRECT_SCRIPT_PATH.get_basename() + ".gate",
		DIRECT_SCRIPT_PATH.get_basename() + ".gate.map",
		UID_REBUILD_SOURCE,
		UID_REBUILD_GATE,
		UID_REBUILD_SCRIPT,
		UID_REBUILD_SIDECAR,
		UID_RENAME_OLD_SOURCE,
		UID_RENAME_NEW_SOURCE,
		UID_RENAME_OLD_SCRIPT,
		UID_RENAME_NEW_SCRIPT,
		UID_RENAME_OLD_SIDECAR,
		UID_RENAME_NEW_SIDECAR,
		DOOR_UID_OLD_PATH,
		DOOR_UID_NEW_PATH,
		DOOR_UID_OLD_SIDECAR,
		DOOR_UID_NEW_SIDECAR,
		BUILD_DIR + "/base_fixture.gd",
		BUILD_DIR + "/child_fixture.gd",
		BUILD_DIR + "/scene_fixture.gd",
		"res://tests/bigint_end_to_end.gatepp",
		"res://gatepp_build/tests/bigint_end_to_end.gd",
		"res://gatepp_build/tests/bigint_end_to_end.gd.uid",
		"res://gatepp_build/tests/bigint_end_to_end.gate",
		"res://gatepp_build/tests/bigint_end_to_end.gate.map"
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
