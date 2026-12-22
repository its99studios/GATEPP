extends SceneTree

const Registry := preload("res://addons/gatepp/compiler/tick_cycle_registry.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _test_register_and_lookup())
	failures += int(not _test_duplicate_names())
	failures += int(not _test_transactional_replacement())
	failures += int(not _test_project_limit())
	failures += int(not _test_unregister_and_rebuild())
	failures += int(not _test_invalid_declarations())
	failures += int(not _test_uid_registry_persistence())

	if failures == 0:
		print("GATE++ tick cycle registry: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ tick cycle registry: %d test(s) failed." % failures)
		quit(1)


func _test_register_and_lookup() -> bool:
	var registry = Registry.new()
	var result: Dictionary = registry.register_file("res://a.gatepp", ["farming", "rust"])
	return _report(
		"registers declarations and resolves their source files",
		bool(result.get("success", false))
		and registry.get_cycle_count() == 2
		and registry.get_file_count() == 1
		and registry.has_cycle("farming")
		and registry.get_source_path("rust") == "res://a.gatepp"
		and registry.get_cycle_names("res://a.gatepp") == PackedStringArray(["farming", "rust"])
	)


func _test_duplicate_names() -> bool:
	var registry = Registry.new()
	registry.register_file("res://a.gatepp", ["shared"])
	var result: Dictionary = registry.register_file("res://b.gatepp", ["shared"])
	return _report(
		"rejects globally duplicated names without mutating the registry",
		not bool(result.get("success", false))
		and String(result.get("code", "")) == "GATEPP_TICK_CYCLE_DUPLICATE"
		and registry.get_cycle_count() == 1
		and registry.get_source_path("shared") == "res://a.gatepp"
	)


func _test_transactional_replacement() -> bool:
	var registry = Registry.new()
	registry.register_file("res://a.gatepp", ["first"])
	registry.register_file("res://b.gatepp", ["second"])
	var result: Dictionary = registry.replace_file("res://a.gatepp", ["second"])
	return _report(
		"keeps previous declarations when a replacement is invalid",
		not bool(result.get("success", false))
		and registry.has_cycle("first")
		and registry.get_source_path("second") == "res://b.gatepp"
		and registry.get_cycle_count() == 2
	)


func _test_project_limit() -> bool:
	var registry = Registry.new()
	registry.max_tick_cycles = 2
	registry.register_file("res://a.gatepp", ["one", "two"])
	var rejected: Dictionary = registry.register_file("res://b.gatepp", ["three"])
	var lowered: Dictionary = registry.set_max_tick_cycles(1)
	return _report(
		"enforces the global maximum and rejects lowering it below the current count",
		not bool(rejected.get("success", false))
		and String(rejected.get("code", "")) == "GATEPP_TICK_CYCLE_LIMIT"
		and not bool(lowered.get("success", false))
		and registry.get_cycle_count() == 2
	)


func _test_unregister_and_rebuild() -> bool:
	var registry = Registry.new()
	registry.register_file("res://old.gatepp", ["old"])
	registry.unregister_file("res://old.gatepp")
	var rebuilt: Dictionary = registry.rebuild({
		"res://a.gatepp": ["a", "b"],
		"res://b.gatepp": ["c"]
	})
	var failed_rebuild: Dictionary = registry.rebuild({
		"res://a.gatepp": ["duplicate"],
		"res://b.gatepp": ["duplicate"]
	})
	return _report(
		"removes deleted files, rebuilds the complete project, and preserves state on failed rebuild",
		rebuilt.get("success", false)
		and registry.get_cycle_count() == 3
		and registry.get_file_count() == 2
		and registry.get_source_path("c") == "res://b.gatepp"
		and not bool(failed_rebuild.get("success", false))
		and registry.get_cycle_count() == 3
		and not registry.has_cycle("duplicate")
	)


func _test_invalid_declarations() -> bool:
	var registry = Registry.new()
	var empty_name: Dictionary = registry.register_file("res://a.gatepp", [""])
	var non_string: Dictionary = registry.register_file("res://b.gatepp", [42])
	var invalid_rebuild: Dictionary = registry.rebuild({"res://c.gatepp": "not an array"})
	return _report(
		"rejects empty names, non-string names, and invalid rebuild input",
		not bool(empty_name.get("success", false))
		and not bool(non_string.get("success", false))
		and not bool(invalid_rebuild.get("success", false))
		and registry.get_file_count() == 0
	)


func _test_uid_registry_persistence() -> bool:
	var registry = Registry.new()
	var uid := "uid://generated_script_identity"
	var registered: Dictionary = registry.rebuild_resources({
		uid: {
			"source_path": "res://scripts/player.gatepp",
			"source_declarations": {
				"res://scripts/player.gatepp": ["player_cycle"],
				"res://scripts/player_parts.gatepp": ["regen_cycle"]
			},
			"cycle_names": ["player_cycle", "regen_cycle"]
		}
	})
	var path := "user://gatepp_tick_cycle_registry_test.json"
	var saved := registry.save_to_file(path) == OK
	var restored = Registry.new()
	var loaded: Dictionary = restored.load_from_file(path)
	var removed := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return _report(
		"persists and restores declarations keyed by generated script UID",
		bool(registered.get("success", false))
		and saved
		and bool(loaded.get("success", false))
		and bool(loaded.get("loaded", false))
		and restored.get_cycle_count() == 2
		and restored.get_cycle_names("res://scripts/player.gatepp") == PackedStringArray(["player_cycle", "regen_cycle"])
		and restored.get_source_path("regen_cycle") == "res://scripts/player.gatepp"
		and restored.get_cycle_names("res://scripts/player_parts.gatepp") == PackedStringArray(["regen_cycle"])
		and restored.get_source_path("regen_cycle") == "res://scripts/player_parts.gatepp"
		and restored.get_registered_files() == PackedStringArray([uid])
		and (removed == OK or not FileAccess.file_exists(path))
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
