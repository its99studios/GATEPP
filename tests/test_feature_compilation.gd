extends SceneTree

const Compiler := preload("res://addons/gate/compiler/compiler.gd")
const Features := preload("res://addons/gate/compiler/features.gd")

const GENERATED_PATH := "res://gatepp_build/tests/feature_compilation.gate"
const ORDINARY_PATH := "res://tests/feature_compilation.gate"

var _compiler := Compiler.new()
var _original_settings: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_capture_settings()
	_set_gate_defaults()

	var failures := 0
	failures += int(not _test_gatepp_multidimensional_arrays())
	failures += int(not _test_gate_multidimensional_arrays_remain_disabled())
	failures += int(not _test_gatepp_type_names_as_values())
	failures += int(not _test_gate_type_names_as_values_remain_disabled())
	failures += int(not _test_explicit_false_overrides_gatepp_defaults())

	_restore_settings()
	if failures == 0:
		print("GATE feature compilation: all tests passed.")
		quit(0)
	else:
		push_error("GATE feature compilation: %d test(s) failed." % failures)
		quit(1)


func _capture_settings() -> void:
	for row in Features.ROWS:
		var id: String = String(row["id"])
		var key: String = Features.setting_path(id)
		_original_settings[key] = ProjectSettings.get_setting(key, row["default"])


func _set_gate_defaults() -> void:
	for row in Features.ROWS:
		ProjectSettings.set_setting(
			Features.setting_path(String(row["id"])),
			row["default"]
		)


func _restore_settings() -> void:
	for key in _original_settings:
		ProjectSettings.set_setting(key, _original_settings[key])


func _test_gatepp_multidimensional_arrays() -> bool:
	var source := (
		"int[,] grid = [[1, 2], [3, 4]]\n"
		+ "func read_cell() -> int:\n"
		+ "\treturn grid[1, 0]\n"
	)
	var overrides := Features.overrides_for_path(GENERATED_PATH, ConfigFile.new())
	var result = _compiler.compile(source, GENERATED_PATH, null, null, overrides)
	if not result.ok:
		return _report("GATE++ multidimensional array syntax compiles", false, result.error_text())
	if not result.source.contains("Array[PackedInt32Array]") or not result.source.contains("grid[1][0]"):
		return _report("GATE++ multidimensional arrays lower to nested arrays and indexes", false, result.source)
	return _run_script_test(
		"GATE++ multidimensional arrays execute correctly",
		result.source,
		"read_cell",
		3
	)


func _test_gate_multidimensional_arrays_remain_disabled() -> bool:
	var source := (
		"int[,] grid = [[1, 2], [3, 4]]\n"
		+ "func read_cell() -> int:\n"
		+ "\treturn grid[1, 0]\n"
	)
	var result = _compiler.compile(source, ORDINARY_PATH)
	return _report(
		"ordinary GATE rejects multidimensional array syntax by default",
		not result.ok and result.error_text().contains("multidimensional array types are off")
	)


func _test_gatepp_type_names_as_values() -> bool:
	var source := (
		"var origin = vec2.ZERO\n"
		+ "var position = vec2(3, 4)\n"
		+ "func read_position() -> Vector2:\n"
		+ "\treturn position\n"
	)
	var overrides := Features.overrides_for_path(GENERATED_PATH, ConfigFile.new())
	var result = _compiler.compile(source, GENERATED_PATH, null, null, overrides)
	if not result.ok:
		return _report("GATE++ shorthand type names work as values", false, result.error_text())
	if not result.source.contains("Vector2.ZERO") or not result.source.contains("Vector2(3, 4)"):
		return _report("GATE++ shorthand type values emit canonical Godot names", false, result.source)
	return _run_script_test(
		"GATE++ shorthand type constructors execute correctly",
		result.source,
		"read_position",
		Vector2(3, 4)
	)


func _test_gate_type_names_as_values_remain_disabled() -> bool:
	var source := "var origin = vec2.ZERO\n"
	var result = _compiler.compile(source, ORDINARY_PATH)
	return _report(
		"ordinary GATE rejects shorthand type names used as values by default",
		not result.ok and result.error_text().contains("Type Names As Values")
	)


func _test_explicit_false_overrides_gatepp_defaults() -> bool:
	var config := ConfigFile.new()
	config.set_value("gate", "features/multidim_arrays", false)
	config.set_value("gate", "features/type_names_as_values", false)
	var explicit_overrides := Features.overrides_for_path(GENERATED_PATH, config)
	var multidim_overrides: Dictionary = explicit_overrides
	var type_value_overrides: Dictionary = explicit_overrides
	var multidim_result = _compiler.compile(
		"int[,] grid = [[1, 2]]\n",
		GENERATED_PATH,
		null,
		null,
		multidim_overrides
	)
	var type_value_result = _compiler.compile(
		"var origin = vec2.ZERO\n",
		GENERATED_PATH,
		null,
		null,
		type_value_overrides
	)
	return _report(
		"explicit false project values disable GATE++ defaults during compilation",
		not multidim_result.ok and not type_value_result.ok
	)


func _run_script_test(
	test_name: String,
	compiled_source: String,
	method_name: String,
	expected: Variant
) -> bool:
	var script := GDScript.new()
	script.source_code = "extends RefCounted\n" + compiled_source
	var compile_error := script.reload()
	if compile_error != OK:
		return _report(test_name, false, "Generated GDScript failed to compile.")
	var instance: RefCounted = script.new()
	var actual: Variant = instance.call(method_name)
	return _report(test_name, actual == expected, "Expected %s, got %s." % [expected, actual])


func _report(test_name: String, passed: bool, detail: String = "") -> bool:
	if passed:
		print("PASS: ", test_name)
	else:
		push_error("FAIL: %s%s" % [test_name, "\n" + detail if not detail.is_empty() else ""])
	return passed
