extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/tick_function_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _expect(
		"converts a void tick function",
		"tick void farming_cycle(delta: float):\n\tpass",
		"func _tick_farming_cycle(delta: float) -> void:\n\tpass"
	))
	failures += int(not _expect_tick_metadata())
	failures += int(not _expect(
		"ignores tick-like text inside multiline strings",
		'var doc = """\ntick void fake(delta: float):\n\tpass\n"""\ntick void real(delta: float):\n\tpass',
		'var doc = """\ntick void fake(delta: float):\n\tpass\n"""\nfunc _tick_real(delta: float) -> void:\n\tpass'
	))
	failures += int(not _expect(
		"maps process tick to the Node process callback",
		"tick void process(delta: float):\n\tpass",
		"func _process(delta: float) -> void:\n\tpass"
	))
	failures += int(not _expect(
		"maps physics_process tick to the Node physics callback",
		"tick void physics_process(delta: float):\n\tpass",
		"func _physics_process(delta: float) -> void:\n\tpass"
	))
	failures += int(not _expect(
		"accepts _delta",
		"tick void process_cycle(_delta: float):\n\tpass",
		"func _tick_process_cycle(_delta: float) -> void:\n\tpass"
	))
	failures += int(not _expect(
		"preserves indentation and multiline parameters",
		"class Inner:\n\t tick int cycle(\n\t\tdelta: float\n\t):\n\t\tpass",
		"class Inner:\n\t func _tick_cycle(\n\t\tdelta: float\n\t) -> int:\n\t\tpass"
	))
	failures += int(not _expect_failure(
		"rejects non-void process aliases",
		"tick int process(delta: float):\n\tpass"
	))
	failures += int(not _expect_failure(
		"rejects missing delta",
		"tick void cycle():\n\tpass"
	))
	failures += int(not _expect_failure(
		"rejects additional parameters",
		"tick void cycle(delta: float, amount: int):\n\tpass"
	))
	failures += int(not _expect_failure(
		"rejects a non-float delta",
		"tick void cycle(delta: int):\n\tpass"
	))
	failures += int(not _expect_failure(
		"rejects a defaulted delta",
		"tick void cycle(delta: float = 0.0):\n\tpass"
	))

	if failures == 0:
		print("GATE++ tick function converter: all tests passed.")
		return 0
	else:
		push_error("GATE++ tick function converter: %d test(s) failed." % failures)
		return 1


func _expect(description: String, source: String, expected: String) -> bool:
	var result: Dictionary = Converter.convert(source)
	var passed := bool(result.get("success", false)) and String(result.get("output", "")) == expected
	return _report(description, passed, String(result.get("output", "")), expected)


func _expect_failure(description: String, source: String) -> bool:
	var result: Dictionary = Converter.convert(source)
	return _report(description, not bool(result.get("success", false)), String(result.get("message", "")), "failure")


func _report(description: String, passed: bool, actual: String = "", expected: String = "") -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: %s\nExpected: %s\nActual: %s" % [description, expected, actual])
	return passed



func _expect_tick_metadata() -> bool:
	var result: Dictionary = Converter.convert(
		"tick void farming_cycle(delta: float):\n\tpass\ntick void process(delta: float):\n\tpass"
	)
	var functions: PackedStringArray = result.get("tick_functions", PackedStringArray())
	return _report(
		"reports only custom tick callbacks as scheduler metadata",
		bool(result.get("success", false))
		and functions == PackedStringArray(["farming_cycle"])
	)
