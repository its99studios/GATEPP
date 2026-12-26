extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const Converter := preload("res://addons/gatepp/compiler/power_operator_converter.gd")


func run() -> int:
	var failures := 0
	failures += int(not _expect(
		"int square",
		"var x: int\nvar result = x ** 2",
		"var x: int\nvar result = (x * x)"
	))
	failures += int(not _expect(
		"float cube",
		"var x: float\nvar result = x ** 3",
		"var x: float\nvar result = (x * x * x)"
	))
	failures += int(not _expect(
		"BigInt square",
		"var x: BigInt\nvar result = x ** 2",
		"var x: BigInt\nvar result = (x * x)"
	))
	failures += int(not _expect(
		"BigInt cube",
		"func calculate(x: BigInt):\n\treturn x ** 3",
		"func calculate(x: BigInt):\n\treturn (x * x * x)"
	))
	failures += int(not _expect(
		"type-first declaration",
		"int x\nvar result = x ** 2",
		"int x\nvar result = (x * x)"
	))
	failures += int(not _expect(
		"inferred statically typed variable",
		"var x = 4\nvar result = x ** 2",
		"var x = 4\nvar result = (x * x)"
	))
	failures += int(not _expect(
		"function-local variable",
		"func calculate():\n\tvar x: float\n\treturn x ** 2",
		"func calculate():\n\tvar x: float\n\treturn (x * x)"
	))
	failures += int(not _expect(
		"class member",
		"class Stats:\n\tvar x: int\n\tfunc calculate():\n\t\treturn x ** 2",
		"class Stats:\n\tvar x: int\n\tfunc calculate():\n\t\treturn (x * x)"
	))
	failures += int(not _expect(
		"unsupported exponent remains unchanged",
		"var x: int\nvar result = x ** 4",
		"var x: int\nvar result = x ** 4"
	))
	failures += int(not _expect(
		"untyped variable remains unchanged",
		"var x\nvar result = x ** 2",
		"var x\nvar result = x ** 2"
	))
	failures += int(not _expect(
		"unsupported type remains unchanged",
		"var x: Vector2\nvar result = x ** 2",
		"var x: Vector2\nvar result = x ** 2"
	))
	failures += int(not _expect(
		"function call is not duplicated",
		"func get_value() -> int:\n\treturn 2\nvar result = get_value() ** 2",
		"func get_value() -> int:\n\treturn 2\nvar result = get_value() ** 2"
	))
	failures += int(not _expect(
		"member access is not rewritten",
		"class Stats:\n\tvar x: int\nvar stats: Stats\nvar result = stats.x ** 2",
		"class Stats:\n\tvar x: int\nvar stats: Stats\nvar result = stats.x ** 2"
	))
	failures += int(not _expect(
		"decimal exponent is not partially rewritten",
		"var x: int\nvar result = x ** 2.0",
		"var x: int\nvar result = x ** 2.0"
	))
	failures += int(not _expect(
		"longer exponentiation chain is not partially rewritten",
		"var x: int\nvar result = x ** 2 ** 3",
		"var x: int\nvar result = x ** 2 ** 3"
	))
	failures += int(not _expect(
		"string literal and comment are ignored",
		"var x: int\nvar text = \"x ** 2\" # x ** 3\nvar result = x ** 2",
		"var x: int\nvar text = \"x ** 2\" # x ** 3\nvar result = (x * x)"
	))
	failures += int(not _expect(
		"precedence is preserved",
		"var x: int\nvar result = 10 + x ** 2 * 3",
		"var x: int\nvar result = 10 + (x * x) * 3"
	))

	if failures == 0:
		print("GATE++ power operator converter: all tests passed.")
		return 0
	else:
		push_error("GATE++ power operator converter: %d test(s) failed." % failures)
		return 1


func _expect(test_name: String, source: String, expected: String) -> bool:
	var actual := Converter.convert(source)
	if actual == expected:
		print("PASS: ", test_name)
		return true
	push_error("FAIL: %s\nExpected:\n%s\nActual:\n%s" % [test_name, expected, actual])
	return false
