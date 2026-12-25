extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const Converter := preload("res://addons/gatepp/compiler/grouped_variable_converter.gd")
const Diagnostics := preload("res://addons/gatepp/compiler/diagnostics.gd")
const ExplicitConverter := preload("res://addons/gatepp/compiler/explicit_converter.gd")
const Builder := preload("res://addons/gatepp/compiler/builder.gd")

const TEST_SOURCE := "res://tests/grouped_variable_fixture.gatepp"
const TEST_OUTPUT := "res://gatepp_build/tests/grouped_variable_fixture.gate"


func run() -> int:
	var failures := 0
	failures += int(not _expect(
		"typed declarations with individual values",
		"var float(walk_speed: 60.0, run_speed: 180.0)",
		"var walk_speed: float = 60.0\nvar run_speed: float = 180.0"
	))
	failures += int(not _expect(
		"shared values and variable prefixes",
		"var \"is_\" bool(dead, sleeping: false, passive: true)",
		"var is_dead: bool = false\nvar is_sleeping: bool = false\nvar is_passive: bool = true"
	))
	failures += int(not _expect(
		"uninitialized grouped variables",
		"var Node2D(target, focus)",
		"var target: Node2D\nvar focus: Node2D"
	))
	failures += int(not _expect(
		"nested generic types and expressions",
		"var Dictionary[String, Array[int]](items: make_items(1, 2), backup: {})",
		"var items: Dictionary[String, Array[int]] = make_items(1, 2)\nvar backup: Dictionary[String, Array[int]] = {}"
	))
	failures += int(not _expect(
		"multi-value dictionary type syntax",
		"var Dictionary[String: int, bool](inventory: {})",
		"var inventory: Dictionary[String: int, bool] = {}"
	))
	failures += int(not _expect(
		"multiline groups",
		"var float(\n\twalk_speed: 60.0,\n\trun_speed: 180.0\n)",
		"var walk_speed: float = 60.0\nvar run_speed: float = 180.0"
	))
	failures += int(not _expect(
		"multiple groups and trailing comments",
		"var int(first: 1, second: 2) # stats",
		"var first: int = 1\nvar second: int = 2 # stats"
	))
	failures += int(not _expect(
		"does not mistake ordinary function calls for grouped declarations",
		"var result = calculate(1, 2)\nvar target = get_target()",
		"var result = calculate(1, 2)\nvar target = get_target()"
	))
	failures += int(not _test_diagnostics())
	failures += int(not _test_explicit_validation())
	failures += int(not _test_builder_pipeline())
	failures += int(not _expect(
		"ignores strings and comments",
		"var text = \"var float(fake: 1)\" # var int(comment: 2)\nvar int(real: 3)",
		"var text = \"var float(fake: 1)\" # var int(comment: 2)\nvar real: int = 3"
	))
	failures += int(not _expect_error(
		"rejects missing closing parenthesis",
		"var int(value: 1"
	))
	failures += int(not _expect_error(
		"rejects invalid variable names",
		"var int(not-valid: 1)"
	))
	failures += int(not _expect_error(
		"rejects empty values",
		"var int(value:)"
	))
	failures += int(not _expect_error(
		"rejects empty groups",
		"var int()"
	))

	_cleanup()
	if failures == 0:
		print("GATE++ grouped variable declarations: all tests passed.")
		return 0
	push_error("GATE++ grouped variable declarations: %d test(s) failed." % failures)
	return 1



func _test_diagnostics() -> bool:
	var result := Diagnostics.of_text("var int(invalid-name: 1)", "res://grouped_test.gatepp")
	return _report(
		"reports malformed grouped declarations through shared diagnostics",
		result.size() == 1 and String(result[0].get("code", "")) == "GATEPP_GROUPED_VARIABLE"
	)



func _test_explicit_validation() -> bool:
	var grouped: Dictionary = Converter.convert("@explicit\nvar float(speed: 1.0, acceleration: 2.0)")
	if not bool(grouped.get("success", false)):
		return _report("@explicit accepts grouped variables with explicit types", false)
	var result: Dictionary = ExplicitConverter.convert(String(grouped.get("output", "")))
	return _report("@explicit accepts grouped variables with explicit types", bool(result.get("success", false)))


func _test_builder_pipeline() -> bool:
	var file := FileAccess.open(TEST_SOURCE, FileAccess.WRITE)
	if file == null:
		return _report("builder compiles grouped variable declarations", false)
	file.store_string("@explicit\nvar float(walk_speed: 60.0, run_speed: 180.0)\nvar \"is_\" bool(dead, sleeping: false)\n")
	file.close()
	var error := Builder.build_file(TEST_SOURCE, "res://", false)
	if error != OK:
		return _report("builder compiles grouped variable declarations", false)
	var output := FileAccess.get_file_as_string(TEST_OUTPUT)
	return _report(
		"builder compiles grouped variable declarations",
		output.contains("var walk_speed: float = 60.0")
		and output.contains("var run_speed: float = 180.0")
		and output.contains("var is_dead: bool = false")
		and output.contains("var is_sleeping: bool = false")
	)


func _cleanup() -> void:
	for path in [TEST_SOURCE, TEST_OUTPUT, TEST_OUTPUT + ".map"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed


func _expect(test_name: String, source: String, expected: String) -> bool:
	var result: Dictionary = Converter.convert(source)
	if bool(result.get("success", false)) and String(result.get("output", "")) == expected:
		print("PASS: ", test_name)
		return true
	push_error("FAIL: %s\nExpected:\n%s\nActual:\n%s\nResult:\n%s" % [
		test_name, expected, String(result.get("output", "")), str(result)
	])
	return false


func _expect_error(test_name: String, source: String) -> bool:
	var result: Dictionary = Converter.convert(source)
	if not bool(result.get("success", false)):
		print("PASS: ", test_name)
		return true
	push_error("FAIL: %s\nExpected conversion error, got:\n%s" % [
		test_name, String(result.get("output", ""))
	])
	return false
