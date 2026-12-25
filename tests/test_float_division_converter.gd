extends SceneTree

const Converter := preload("res://addons/gatepp/compiler/float_division_converter.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _expect(
		"float divided by two",
		"var x: float\nvar result = x / 2",
		"var x: float\nvar result = (x * 5.00000000000000000e-01)"
	))
	failures += int(not _expect(
		"float divided by four",
		"var x: float\nvar result = x / 4",
		"var x: float\nvar result = (x * 2.50000000000000000e-01)"
	))
	failures += int(not _expect(
		"float divided by eight",
		"var x: float\nvar result = x / 8",
		"var x: float\nvar result = (x * 1.25000000000000000e-01)"
	))
	failures += int(not _expect(
		"float divided by sixteen",
		"var x: float\nvar result = x / 16",
		"var x: float\nvar result = (x * 6.25000000000000000e-02)"
	))
	failures += int(not _expect(
		"float parameter",
		"func calculate(x: float):\n\treturn x / 4",
		"func calculate(x: float):\n\treturn (x * 2.50000000000000000e-01)"
	))
	failures += int(not _expect(
		"inferred float",
		"var x := 4.0\nvar result = x / 2",
		"var x := 4.0\nvar result = (x * 5.00000000000000000e-01)"
	))
	failures += int(not _expect(
		"integer division remains unchanged",
		"var x: int\nvar result = x / 2",
		"var x: int\nvar result = x / 2"
	))
	failures += int(not _expect(
		"BigInt division remains unchanged",
		"var x: BigInt\nvar result = x / 2",
		"var x: BigInt\nvar result = x / 2"
	))
	failures += int(not _expect(
		"non-power-of-two divisor remains unchanged",
		"var x: float\nvar result = x / 3",
		"var x: float\nvar result = x / 3"
	))
	failures += int(not _expect(
		"zero divisor remains unchanged",
		"var x: float\nvar result = x / 0",
		"var x: float\nvar result = x / 0"
	))
	failures += int(not _expect(
		"unsupported expression is not duplicated",
		"func get_value() -> float:\n\treturn 4.0\nvar result = get_value() / 2",
		"func get_value() -> float:\n\treturn 4.0\nvar result = get_value() / 2"
	))
	failures += int(not _expect(
		"member access remains unchanged",
		"class Stats:\n\tvar x: float\nvar stats: Stats\nvar result = stats.x / 2",
		"class Stats:\n\tvar x: float\nvar stats: Stats\nvar result = stats.x / 2"
	))
	failures += int(not _expect(
		"exponentiation precedence is preserved",
		"var x: float\nvar result = x / 2 ** 2",
		"var x: float\nvar result = x / 2 ** 2"
	))
	failures += int(not _expect(
		"decimal divisor remains unchanged",
		"var x: float\nvar result = x / 2.0",
		"var x: float\nvar result = x / 2.0"
	))
	failures += int(not _expect(
		"string and comment are ignored",
		"var x: float\nvar text = \"x / 2\" # x / 4\nvar result = x / 2",
		"var x: float\nvar text = \"x / 2\" # x / 4\nvar result = (x * 5.00000000000000000e-01)"
	))
	failures += int(not _expect(
		"precedence is preserved",
		"var x: float\nvar result = 10.0 + x / 2 * 3.0",
		"var x: float\nvar result = 10.0 + (x * 5.00000000000000000e-01) * 3.0"
	))

	if failures == 0:
		print("GATE++ float division converter: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ float division converter: %d test(s) failed." % failures)
		quit(1)


func _expect(test_name: String, source: String, expected: String) -> bool:
	var actual := Converter.convert(source)
	if actual == expected:
		print("PASS: ", test_name)
		return true
	push_error("FAIL: %s\nExpected:\n%s\nActual:\n%s" % [test_name, expected, actual])
	return false
