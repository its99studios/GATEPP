extends SceneTree

const Features := preload("res://addons/gate/compiler/features.gd")

const FEATURE_PATH := "res://gatepp_build/tests/feature_defaults.gate"
const ORDINARY_PATH := "res://tests/feature_defaults.gate"

var _original_settings: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_capture_settings()
	_set_gate_defaults()

	var failures := 0
	failures += int(not _test_gatepp_defaults())
	failures += int(not _test_ordinary_gate_defaults())
	failures += int(not _test_explicit_project_override())
	failures += int(not _test_experimental_default())
	failures += int(not _test_runtime_override())
	failures += int(not _test_cache_keys())
	_restore_settings()

	if failures == 0:
		print("GATE feature defaults: all tests passed.")
		quit(0)
	else:
		push_error("GATE feature defaults: %d test(s) failed." % failures)
		quit(1)


func _capture_settings() -> void:
	for row in Features.ROWS:
		var id: String = String(row["id"])
		var key: String = Features.setting_path(id)
		_original_settings[key] = ProjectSettings.get_setting(key, row["default"])


func _set_gate_defaults() -> void:
	for row in Features.ROWS:
		var id: String = String(row["id"])
		ProjectSettings.set_setting(Features.setting_path(id), row["default"])


func _restore_settings() -> void:
	for key in _original_settings:
		ProjectSettings.set_setting(key, _original_settings[key])


func _test_gatepp_defaults() -> bool:
	var config := ConfigFile.new()
	var overrides := Features.overrides_for_path(FEATURE_PATH, config)
	Features.snapshot(overrides)
	return _report(
		"GATE++ enables stable default-off features",
		Features.enabled("shorthand_types")
		and Features.enabled("type_names_as_values")
		and Features.enabled("type_first")
		and Features.enabled("multidim_arrays")
	)


func _test_ordinary_gate_defaults() -> bool:
	var overrides := Features.overrides_for_path(ORDINARY_PATH, ConfigFile.new())
	Features.snapshot(overrides)
	return _report(
		"ordinary GATE files retain GATE defaults",
		not Features.enabled("type_names_as_values")
		and not Features.enabled("multidim_arrays")
	)


func _test_explicit_project_override() -> bool:
	var config := ConfigFile.new()
	config.set_value("gate", "features/type_names_as_values", false)
	config.set_value("gate", "features/multidim_arrays", true)
	ProjectSettings.set_setting(Features.setting_path("type_names_as_values"), false)
	ProjectSettings.set_setting(Features.setting_path("multidim_arrays"), true)
	var overrides := Features.overrides_for_path(FEATURE_PATH, config)
	Features.snapshot(overrides)
	return _report(
		"explicit project values, including false, take precedence",
		not Features.enabled("type_names_as_values")
		and Features.enabled("multidim_arrays")
	)


func _test_experimental_default() -> bool:
	var overrides := Features.overrides_for_path(FEATURE_PATH, ConfigFile.new())
	Features.snapshot(overrides)
	return _report(
		"experimental features remain disabled by default",
		not Features.enabled("pipe_operator")
		and not overrides.has("pipe_operator")
	)


func _test_runtime_override() -> bool:
	ProjectSettings.set_setting(Features.setting_path("type_first"), false)
	var overrides := Features.overrides_for_path(FEATURE_PATH, ConfigFile.new())
	Features.snapshot(overrides)
	var passed := not Features.enabled("type_first")
	_set_gate_defaults()
	return _report("runtime feature overrides are respected", passed)


func _test_cache_keys() -> bool:
	var generated_key := Features._cache_key_with({"type_names_as_values": true, "multidim_arrays": true})
	var ordinary_key := Features._cache_key_with({})
	return _report(
		"GATE++ and GATE sources receive distinct effective feature cache keys",
		generated_key != ordinary_key
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
