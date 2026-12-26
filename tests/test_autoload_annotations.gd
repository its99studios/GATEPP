extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/autoload_annotation_converter.gd")
const Registry := preload("res://addons/gatepp/editor/autoload_registry.gd")
const Builder := preload("res://addons/gatepp/compiler/builder.gd")

const SOURCE_PATH := "res://tests/autoload_annotation_fixture.gatepp"
const OUTPUT_PATH := "res://gatepp_build/tests/autoload_annotation_fixture.gate"

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_registers_class_name())
	failures += int(not _test_combined_annotations())
	failures += int(not _test_builder_strips_annotations())
	failures += int(not _test_force_requires_autoload())
	failures += int(not _test_requires_class_name())
	failures += int(not _test_rejects_duplicate_annotations())
	failures += int(not _test_rejects_annotation_arguments())
	failures += int(not _test_leaves_unannotated_source_unchanged())
	failures += int(not _test_unannotated_duplicate_class_names_are_untouched())
	failures += int(not _test_registers_disabled_autoload())
	failures += int(not _test_force_enables_existing_autoload())
	failures += int(not _test_preserves_existing_enabled_state())
	failures += int(not _test_rejects_name_conflicts())

	if failures == 0:
		print("GATE++ autoload annotations: all tests passed.")
		return 0
	push_error("GATE++ autoload annotations: %d test(s) failed." % failures)
	return 1


func _test_registers_class_name() -> bool:
	var source := "@autoload\nclass_name GameManager\nextends Node\n"
	var result: Dictionary = Converter.convert(source)
	return _report(
		"extracts class_name and removes @autoload",
		bool(result.get("success", false))
		and bool(result.get("autoload", false))
		and not bool(result.get("force", true))
		and String(result.get("class_name", "")) == "GameManager"
		and String(result.get("output", "")).begins_with("\nclass_name GameManager")
	)


func _test_combined_annotations() -> bool:
	var result: Dictionary = Converter.convert("@autoload\n@autoload_force\nclass_name GameManager\nextends Node")
	return _report(
		"combines registration and force-enable annotations",
		bool(result.get("success", false))
		and bool(result.get("autoload", false))
		and bool(result.get("force", false))
		and String(result.get("class_name", "")) == "GameManager"
		and not String(result.get("output", "")).contains("@autoload")
	)


func _test_builder_strips_annotations() -> bool:
	var file := FileAccess.open(SOURCE_PATH, FileAccess.WRITE)
	if file == null:
		return _report("writes a compiler integration fixture", false)
	file.store_string("@autoload\nclass_name GATEPPAutoloadFixture\nextends Node\n")
	file.close()

	var build_error := Builder.build_file(SOURCE_PATH, "res://", false)
	var generated := FileAccess.get_file_as_string(OUTPUT_PATH) if FileAccess.file_exists(OUTPUT_PATH) else ""
	_remove_if_present(SOURCE_PATH)
	_remove_if_present(OUTPUT_PATH)
	_remove_if_present(OUTPUT_PATH + ".map")
	return _report(
		"removes autoload annotations from generated GATE source",
		build_error == OK and not generated.contains("@autoload") and generated.contains("class_name GATEPPAutoloadFixture")
	)


func _remove_if_present(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_force_requires_autoload() -> bool:
	var result: Dictionary = Converter.convert("@autoload_force\nclass_name GameManager\nextends Node")
	return _report(
		"requires @autoload when @autoload_force is used",
		not bool(result.get("success", true))
		and String(result.get("message", "")).contains("@autoload")
	)


func _test_requires_class_name() -> bool:
	var result: Dictionary = Converter.convert("@autoload\nextends Node")
	return _report(
		"requires class_name for @autoload",
		not bool(result.get("success", true))
		and String(result.get("message", "")).contains("class_name")
	)


func _test_rejects_duplicate_annotations() -> bool:
	var result: Dictionary = Converter.convert("@autoload\n@autoload\nclass_name GameManager")
	return _report("rejects duplicate @autoload annotations", not bool(result.get("success", true)))


func _test_rejects_annotation_arguments() -> bool:
	var result: Dictionary = Converter.convert("@autoload(\"GameManager\")\nclass_name GameManager")
	return _report("rejects arguments on autoload annotations", not bool(result.get("success", true)))


func _test_leaves_unannotated_source_unchanged() -> bool:
	var source := "class_name OrdinaryClass\nextends RefCounted"
	var result: Dictionary = Converter.convert(source)
	return _report(
		"leaves unannotated source unchanged",
		bool(result.get("success", false))
		and String(result.get("output", "")) == source
		and not bool(result.get("autoload", true))
	)


func _test_unannotated_duplicate_class_names_are_untouched() -> bool:
	var source := "class_name FirstClass\nclass_name SecondClass"
	var result: Dictionary = Converter.convert(source)
	return _report(
		"does not validate unrelated unannotated class declarations",
		bool(result.get("success", false)) and String(result.get("output", "")) == source
	)


func _test_registers_disabled_autoload() -> bool:
	var key := "autoload/GATEPPTestAutoload"
	var had_setting := ProjectSettings.has_setting(key)
	var previous: Variant = ProjectSettings.get_setting(key) if had_setting else null
	ProjectSettings.clear(key)
	var result: Dictionary = Registry.register_autoload("GATEPPTestAutoload", "res://test_autoload.gd")
	var value := String(ProjectSettings.get_setting(key, ""))
	_restore_setting(key, had_setting, previous)
	return _report(
		"registers a new autoload without force-enabling it",
		bool(result.get("success", false))
		and bool(result.get("changed", false))
		and value == "res://test_autoload.gd"
	)


func _test_force_enables_existing_autoload() -> bool:
	var key := "autoload/GATEPPTestForce"
	var had_setting := ProjectSettings.has_setting(key)
	var previous: Variant = ProjectSettings.get_setting(key) if had_setting else null
	ProjectSettings.set_setting(key, "res://test_force.gd")
	var result: Dictionary = Registry.register_autoload("GATEPPTestForce", "res://test_force.gd", true)
	var value := String(ProjectSettings.get_setting(key, ""))
	_restore_setting(key, had_setting, previous)
	return _report(
		"force-enables an existing disabled autoload",
		bool(result.get("success", false))
		and bool(result.get("changed", false))
		and value == "*res://test_force.gd"
	)


func _test_preserves_existing_enabled_state() -> bool:
	var key := "autoload/GATEPPTestPreserve"
	var had_setting := ProjectSettings.has_setting(key)
	var previous: Variant = ProjectSettings.get_setting(key) if had_setting else null
	ProjectSettings.set_setting(key, "*res://test_preserve.gd")
	var result: Dictionary = Registry.register_autoload("GATEPPTestPreserve", "res://test_preserve.gd")
	var value := String(ProjectSettings.get_setting(key, ""))
	_restore_setting(key, had_setting, previous)
	return _report(
		"preserves an existing enabled autoload",
		bool(result.get("success", false))
		and not bool(result.get("changed", true))
		and value == "*res://test_preserve.gd"
	)


func _test_rejects_name_conflicts() -> bool:
	var key := "autoload/GATEPPTestConflict"
	var had_setting := ProjectSettings.has_setting(key)
	var previous: Variant = ProjectSettings.get_setting(key) if had_setting else null
	ProjectSettings.set_setting(key, "res://another_script.gd")
	var result: Dictionary = Registry.register_autoload("GATEPPTestConflict", "res://test_conflict.gd")
	_restore_setting(key, had_setting, previous)
	return _report(
		"rejects an autoload name already assigned to another script",
		not bool(result.get("success", true))
		and String(result.get("message", "")).contains("already assigned")
	)


func _restore_setting(key: String, had_setting: bool, previous: Variant) -> void:
	if had_setting:
		ProjectSettings.set_setting(key, previous)
	elif ProjectSettings.has_setting(key):
		ProjectSettings.clear(key)


func _report(test_name: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", test_name)
	else:
		push_error("FAIL: %s" % test_name)
	return passed
