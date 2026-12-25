extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/incomplete_function_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _expect(
		"ellipsis returns null from an untyped function",
		"func calculate():\n\t...",
		"func calculate():\n\treturn null"
	))
	failures += int(not _expect(
		"ellipsis preserves preceding code",
		"func _physics_process(delta: float) -> void:\n\ttime += delta\n\t...",
		"func _physics_process(delta: float) -> void:\n\ttime += delta\n\tpass"
	))
	failures += int(not _expect(
		"incomplete modifier adds a null fallback",
		"incomplete func bool after_death():\n\tif dead:\n\t\treturn true",
		"func Variant after_death():\n\tif dead:\n\t\treturn true\n\treturn null"
	))
	failures += int(not _expect(
		"incomplete void function adds no-value fallback",
		"incomplete func void die():\n\tpass",
		"func void die():\n\tpass\n\tpass"
	))
	failures += int(not _expect(
		"existing functions remain unchanged",
		"func health() -> int:\n\treturn 100",
		"func health() -> int:\n\treturn 100"
	))
	failures += int(not _expect(
		"brace syntax receives fallback before closing brace",
		"incomplete func int calculate() {\n\treturn 1\n}",
		"func Variant calculate() {\n\treturn 1\n\treturn null\n}"
	))

	failures += int(not _expect(
		"typed GDScript return annotation becomes Variant",
		"incomplete func calculate() -> int:\n\treturn 10",
		"func calculate() -> Variant:\n\treturn 10\n\treturn null"
	))

	if failures == 0:
		print("GATE++ incomplete functions: all tests passed.")
		return 0
	else:
		push_error("GATE++ incomplete functions: %d test(s) failed." % failures)
		return 1


func _expect(test_name: String, source: String, expected: String) -> bool:
	var actual := Converter.convert(source)
	if actual == expected:
		print("PASS: ", test_name)
		return true
	push_error(
		"FAIL: %s\nExpected:\n%s\nActual:\n%s"
		% [test_name, expected, actual]
	)
	return false
