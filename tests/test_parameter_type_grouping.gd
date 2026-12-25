extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/parameter_type_grouping_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _expect(
		"single parameter group",
		"func damage(amount; bonus: int):\n\tpass",
		"func damage(amount: int, bonus: int):\n\tpass"
	))
	failures += int(not _expect(
		"multiple parameter groups",
		"func example(a; b: int, c; d: float):\n\tpass",
		"func example(a: int, b: int, c: float, d: float):\n\tpass"
	))
	failures += int(not _expect(
		"multiple untyped parameters in one group",
		"func example(a; b; c: int):\n\tpass",
		"func example(a: int, b: int, c: int):\n\tpass"
	))
	failures += int(not _expect(
		"commas remain ordinary separators",
		"func example(a, b: int, c):\n\tpass",
		"func example(a, b: int, c):\n\tpass"
	))
	failures += int(not _expect(
		"comma ends an ungrouped parameter sequence",
		"func example(a, b; c: int):\n\tpass",
		"func example(a, b: int, c: int):\n\tpass"
	))
	failures += int(not _expect(
		"default values",
		"func example(amount = 10; bonus: int = 20):\n\tpass",
		"func example(amount: int = 10, bonus: int = 20):\n\tpass"
	))
	failures += int(not _expect(
		"multiline parameters",
		"func example(\n\tamount;\n\tbonus: int\n):\n\tpass",
		"func example(\n\tamount: int,\n\tbonus: int\n):\n\tpass"
	))
	failures += int(not _expect(
		"nested default expressions",
		"func example(a = call(1, [2, 3]); b: Array = [1, 2]):\n\tpass",
		"func example(a: Array = call(1, [2, 3]), b: Array = [1, 2]):\n\tpass"
	))
	failures += int(not _expect(
		"dictionary colons and commas in defaults",
		"func example(a = {\"x\": 1, \"y\": 2}; b: Dictionary = {}):\n\tpass",
		"func example(a: Dictionary = {\"x\": 1, \"y\": 2}, b: Dictionary = {}):\n\tpass"
	))
	failures += int(not _expect(
		"quoted separators in defaults",
		"func example(a = \"x,y;z\"; b: String = \"ok\"):\n\tpass",
		"func example(a: String = \"x,y;z\", b: String = \"ok\"):\n\tpass"
	))
	failures += int(not _expect(
		"comments between parameters",
		"func example(\n\ta; # grouped parameter\n\tb: int\n):\n\tpass",
		"func example(\n\ta: int, # grouped parameter\n\tb: int\n):\n\tpass"
	))
	failures += int(not _expect(
		"already typed parameters",
		"func example(a: int, b: String):\n\tpass",
		"func example(a: int, b: String):\n\tpass"
	))
	failures += int(not _expect(
		"ordinary mixed typed and untyped parameters",
		"func example(a: int, b):\n\tpass",
		"func example(a: int, b):\n\tpass"
	))
	failures += int(not _expect_error(
		"untyped trailing grouped parameter",
		"func example(a; b):\n\tpass"
	))
	failures += int(not _expect_error(
		"comma cannot terminate an unfinished group",
		"func example(a; b, c: int):\n\tpass"
	))
	failures += int(not _expect_error(
		"empty group type",
		"func example(a; b:):\n\tpass"
	))

	if failures == 0:
		print("GATE++ parameter type grouping: all tests passed.")
		return 0
	else:
		push_error("GATE++ parameter type grouping: %d test(s) failed." % failures)
		return 1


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
