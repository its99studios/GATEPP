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
	failures += int(not _test_rejects_class_name())
	failures += int(not _test_builder_rejects_class_name())
	failures += int(not _test_combined_annotations())
	failures += int(not _test_builder_strips_annotations())
	failures += int(not _test_force_requires_autoload())
	failures += int(not _test_allows_missing_class_name())
	failures += int(not _test_rejects_duplicate_annotations())
	failures += int(not _test_rejects_annotation_arguments())
	failures += int(not _test_leaves_unannotated_source_unchanged())
	failures += int(not _test_unannotated_duplicate_class_names_are_untouched())
	failures += int(not _test_registers_disabled_autoload())
	failures += int(not _test_force_enables_existing_autoload())
	failures += int(not _test_preserves_existing_enabled_state())
	failures += int(not _test_rejects_name_conflicts())
	failures += int(not _test_repairs_unresolved_uid_references())
	failures += int(not _test_repairs_uids_to_missing_scripts())
	failures += int(not _test_matches_legacy_autoload_names())
	failures += int(not _test_preserves_valid_uid_conflicts())
	failures += int(not _test_derives_name_from_filename())
	failures += int(not _test_preserves_disabled_state_on_rebuild())
	failures += int(not _test_force_enable_is_idempotent())
	failures += int(not _test_conflicts_leave_existing_entry_untouched())
	failures += int(not _test_rejects_empty_registration())

	if failures == 0:
		print("GATE++ autoload annotations: all tests passed.")
		return 0
	push_error("GATE++ autoload annotations: %d test(s) failed." % failures)
	return 1


func _test_rejects_class_name() -> bool:
	var source := "@autoload\nclass_name GameManager\nextends Node\n"
	var result: Dictionary = Converter.convert(source)
	return _report(
		"rejects class_name in an autoload source",
		not bool(result.get("success", true))
		and String(result.get("message", "")).contains("class_name")
	)


func _test_builder_rejects_class_name() -> bool:
	_remove_if_present(SOURCE_PATH)
	_remove_if_present(OUTPUT_PATH)
	var file := FileAccess.open(SOURCE_PATH, FileAccess.WRITE)
	if file == null:
		return _report("writes an invalid autoload compiler fixture", false)
	file.store_string("@autoload\nclass_name InvalidAutoload\nextends Node\n")
	file.close()

	var build_error := Builder.build_file(SOURCE_PATH, "res://", false)
	_remove_if_present(SOURCE_PATH)
	_remove_if_present(OUTPUT_PATH)
	_remove_if_present(OUTPUT_PATH + ".map")
	return _report(
		"rejects class_name during the actual build",
		build_error != OK
	)


func _test_combined_annotations() -> bool:
	var result: Dictionary = Converter.convert("@autoload\n@autoload_force\nextends Node")
	return _report(
		"combines registration and force-enable annotations",
		bool(result.get("success", false))
		and bool(result.get("autoload", false))
		and bool(result.get("force", false))
		and String(result.get("class_name", "")).is_empty()
		and not String(result.get("output", "")).contains("@autoload")
	)


func _test_builder_strips_annotations() -> bool:
	var file := FileAccess.open(SOURCE_PATH, FileAccess.WRITE)
	if file == null:
		return _report("writes a compiler integration fixture", false)
	file.store_string("@autoload\nextends Node\n")
	file.close()

	var build_error := Builder.build_file(SOURCE_PATH, "res://", false)
	var generated := FileAccess.get_file_as_string(OUTPUT_PATH) if FileAccess.file_exists(OUTPUT_PATH) else ""
	_remove_if_present(SOURCE_PATH)
	_remove_if_present(OUTPUT_PATH)
	_remove_if_present(OUTPUT_PATH + ".map")
	return _report(
		"removes autoload annotations from generated GATE source",
		build_error == OK and not generated.contains("@autoload") and not generated.contains("class_name")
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


func _test_allows_missing_class_name() -> bool:
	var result: Dictionary = Converter.convert("@autoload\nextends Node")
	return _report(
		"allows @autoload without class_name",
		bool(result.get("success", false))
		and bool(result.get("autoload", false))
		and String(result.get("class_name", "")).is_empty()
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
	if had_setting:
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
	var value := String(ProjectSettings.get_setting(key, ""))
	_restore_setting(key, had_setting, previous)
	return _report(
		"rejects an autoload name already assigned to another script",
		not bool(result.get("success", true))
		and String(result.get("message", "")).contains("already assigned")
		and value == "res://another_script.gd"
	)


func _test_repairs_unresolved_uid_references() -> bool:
	var key := "autoload/GATEPPTestUnresolvedUID"
	var had_setting := ProjectSettings.has_setting(key)
	var previous: Variant = ProjectSettings.get_setting(key) if had_setting else null
	var stale_uid := ResourceUID.id_to_text(ResourceUID.create_id())
	ProjectSettings.set_setting(key, "*" + stale_uid)
	var result: Dictionary = Registry.register_autoload("GATEPPTestUnresolvedUID", "res://generated_autoload.gd")
	var value := String(ProjectSettings.get_setting(key, ""))
	_restore_setting(key, had_setting, previous)
	return _report(
		"repairs an unresolved autoload UID while preserving enabled state",
		bool(result.get("success", false))
		and bool(result.get("changed", false))
		and value == "*res://generated_autoload.gd"
	)


func _test_repairs_uids_to_missing_scripts() -> bool:
	var key := "autoload/GATEPPTestMissingUID"
	var had_setting := ProjectSettings.has_setting(key)
	var previous: Variant = ProjectSettings.get_setting(key) if had_setting else null
	var stale_id := ResourceUID.create_id()
	ResourceUID.add_id(stale_id, "res://tests/removed_autoload_script.gd")
	ProjectSettings.set_setting(key, ResourceUID.id_to_text(stale_id))
	var result: Dictionary = Registry.register_autoload("GATEPPTestMissingUID", "res://generated_autoload.gd")
	var value := String(ProjectSettings.get_setting(key, ""))
	ResourceUID.remove_id(stale_id)
	_restore_setting(key, had_setting, previous)
	return _report(
		"repairs a registered autoload UID whose script no longer exists",
		bool(result.get("success", false))
		and bool(result.get("changed", false))
		and value == "res://generated_autoload.gd"
	)


func _test_matches_legacy_autoload_names() -> bool:
	var key := "autoload/SaveManager"
	var lowercase_key := "autoload/save_manager"
	var had_setting := ProjectSettings.has_setting(key)
	var previous: Variant = ProjectSettings.get_setting(key) if had_setting else null
	var had_lowercase_setting := ProjectSettings.has_setting(lowercase_key)
	var previous_lowercase: Variant = ProjectSettings.get_setting(lowercase_key) if had_lowercase_setting else null
	var stale_uid := ResourceUID.id_to_text(ResourceUID.create_id())
	ProjectSettings.set_setting(key, "*" + stale_uid)
	var result: Dictionary = Registry.register_autoload("save_manager", "res://generated_save_manager.gd")
	var value := String(ProjectSettings.get_setting(key, ""))
	var lowercase_key_exists := ProjectSettings.has_setting(lowercase_key)
	_restore_setting(key, had_setting, previous)
	_restore_setting(lowercase_key, had_lowercase_setting, previous_lowercase)
	return _report(
		"updates a legacy PascalCase autoload name from a snake_case source filename",
		bool(result.get("success", false))
		and bool(result.get("changed", false))
		and value == "*res://generated_save_manager.gd"
		and not lowercase_key_exists
	)


func _test_preserves_valid_uid_conflicts() -> bool:
	var key := "autoload/GATEPPTestValidUIDConflict"
	var had_setting := ProjectSettings.has_setting(key)
	var previous: Variant = ProjectSettings.get_setting(key) if had_setting else null
	var conflict_id := ResourceUID.create_id()
	ResourceUID.add_id(conflict_id, "res://project.godot")
	var conflict_uid := ResourceUID.id_to_text(conflict_id)
	ProjectSettings.set_setting(key, conflict_uid)
	var result: Dictionary = Registry.register_autoload("GATEPPTestValidUIDConflict", "res://generated_autoload.gd")
	var value := String(ProjectSettings.get_setting(key, ""))
	ResourceUID.remove_id(conflict_id)
	_restore_setting(key, had_setting, previous)
	return _report(
		"preserves a valid UID assigned to another existing resource",
		not bool(result.get("success", true))
		and value == conflict_uid
	)


func _test_derives_name_from_filename() -> bool:
	return _report(
		"derives the autoload name from the source filename",
		Registry.get_autoload_name("res://systems/game_manager.gatepp") == "game_manager"
		and Registry.get_autoload_name("res://systems/WorldState.door") == "WorldState"
	)


func _test_preserves_disabled_state_on_rebuild() -> bool:
	var key := "autoload/GATEPPTestDisabledRebuild"
	var had_setting := ProjectSettings.has_setting(key)
	var previous: Variant = ProjectSettings.get_setting(key) if had_setting else null
	if had_setting:
		ProjectSettings.clear(key)
	var first: Dictionary = Registry.register_autoload("GATEPPTestDisabledRebuild", "res://test_disabled.gd")
	var second: Dictionary = Registry.register_autoload("GATEPPTestDisabledRebuild", "res://test_disabled.gd")
	var value := String(ProjectSettings.get_setting(key, ""))
	_restore_setting(key, had_setting, previous)
	return _report(
		"preserves a disabled autoload across repeated builds",
		bool(first.get("success", false))
		and bool(first.get("changed", false))
		and bool(second.get("success", false))
		and not bool(second.get("changed", true))
		and value == "res://test_disabled.gd"
	)


func _test_force_enable_is_idempotent() -> bool:
	var key := "autoload/GATEPPTestForceIdempotent"
	var had_setting := ProjectSettings.has_setting(key)
	var previous: Variant = ProjectSettings.get_setting(key) if had_setting else null
	if had_setting:
		ProjectSettings.clear(key)
	var first: Dictionary = Registry.register_autoload("GATEPPTestForceIdempotent", "res://test_force_idempotent.gd", true)
	var second: Dictionary = Registry.register_autoload("GATEPPTestForceIdempotent", "res://test_force_idempotent.gd", true)
	var value := String(ProjectSettings.get_setting(key, ""))
	_restore_setting(key, had_setting, previous)
	return _report(
		"keeps a force-enabled autoload enabled across repeated builds",
		bool(first.get("success", false))
		and bool(second.get("success", false))
		and not bool(second.get("changed", true))
		and value == "*res://test_force_idempotent.gd"
	)


func _test_conflicts_leave_existing_entry_untouched() -> bool:
	var key := "autoload/GATEPPTestConflictPreserved"
	var had_setting := ProjectSettings.has_setting(key)
	var previous: Variant = ProjectSettings.get_setting(key) if had_setting else null
	ProjectSettings.set_setting(key, "*res://user_owned_autoload.gd")
	var result: Dictionary = Registry.register_autoload("GATEPPTestConflictPreserved", "res://generated_autoload.gd", true)
	var value := String(ProjectSettings.get_setting(key, ""))
	_restore_setting(key, had_setting, previous)
	return _report(
		"does not overwrite an existing autoload when names conflict",
		not bool(result.get("success", true))
		and value == "*res://user_owned_autoload.gd"
	)


func _test_rejects_empty_registration() -> bool:
	var empty_name: Dictionary = Registry.register_autoload("", "res://test.gd")
	var empty_path: Dictionary = Registry.register_autoload("GATEPPTestEmptyPath", "")
	return _report(
		"rejects empty autoload names and script paths",
		not bool(empty_name.get("success", true))
		and not bool(empty_path.get("success", true))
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
