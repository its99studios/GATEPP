extends RefCounted

const StrictEqualityConverter := preload("res://addons/gatepp/compiler/strict_equality_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _expect_conversion(
		"strict equality",
		"if a === b:",
		"if is_same(a, b):"
	))
	failures += int(not _expect_conversion(
		"strict inequality",
		"if a !== b:",
		"if not is_same(a, b):"
	))
	failures += int(not _expect_conversion(
		"mixed strict comparisons",
		"if a === b and a !== c:",
		"if is_same(a, b) and not is_same(a, c):"
	))
	failures += int(not _expect_conversion(
		"call expressions",
		"if get_target() === get_expected():",
		"if is_same(get_target(), get_expected()):"
	))
	failures += int(not _expect_conversion(
		"member and index expressions",
		"if actor.target === targets[index]:",
		"if is_same(actor.target, targets[index]):"
	))
	failures += int(not _expect_conversion(
		"ordinary equality remains unchanged",
		"if a == b and a != c:",
		"if a == b and a != c:"
	))
	failures += int(not _expect_conversion(
		"operators inside strings and comments remain unchanged",
		"var text = \"a === b\" # a !== b",
		"var text = \"a === b\" # a !== b"
	))

	if failures == 0:
		print("GATE++ strict equality: all tests passed.")
		return 0
	else:
		push_error("GATE++ strict equality: %d test(s) failed." % failures)
		return 1


func _expect_conversion(test_name: String, source: String, expected: String) -> bool:
	var actual := StrictEqualityConverter.convert(source)
	if actual == expected:
		print("PASS: ", test_name)
		return true

	push_error(
		"FAIL: %s\nExpected:\n%s\nActual:\n%s"
		% [test_name, expected, actual]
	)
	return false
