extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const Converter := preload("res://addons/gatepp/compiler/string_name_converter.gd")


func run() -> int:
	var failures := 0
	failures += int(not _expect(
		"typed Node API StringName argument",
		"var node: Node\nnode.add_to_group(\"actors\")",
		"var node: Node\nnode.add_to_group(StringName(\"actors\"))"
	))
	failures += int(not _expect(
		"String API argument remains a String",
		"var node: Node\nnode.get_node(\"child\")",
		"var node: Node\nnode.get_node(\"child\")"
	))
	failures += int(not _expect(
		"typed StringName equality",
		"var target: StringName\nif target == \"actors\":",
		"var target: StringName\nif target == StringName(\"actors\"):"
	))
	failures += int(not _expect(
		"typed StringName inequality with literal on left",
		"var target: StringName\nif \"actors\" != target:",
		"var target: StringName\nif StringName(\"actors\") != target:"
	))
	failures += int(not _expect(
		"strict equality is excluded",
		"var target: StringName\nif target === \"actors\":",
		"var target: StringName\nif target === \"actors\":"
	))
	failures += int(not _expect(
		"strict inequality is excluded",
		"var target: StringName\nif target !== \"actors\":",
		"var target: StringName\nif target !== \"actors\":"
	))
	failures += int(not _expect(
		"dictionary keys are excluded",
		"var values = {\"actors\": true}",
		"var values = {\"actors\": true}"
	))
	failures += int(not _expect(
		"string concatenation is excluded",
		"var target: StringName\nif target == \"actor_\" + suffix:",
		"var target: StringName\nif target == \"actor_\" + suffix:"
	))
	failures += int(not _expect(
		"concatenated left operand is excluded",
		"var target: StringName\nif \"actor_\" + suffix == target:",
		"var target: StringName\nif \"actor_\" + suffix == target:"
	))
	failures += int(not _expect(
		"untyped comparisons remain unchanged",
		"var target\nif target == \"actors\":",
		"var target\nif target == \"actors\":"
	))
	failures += int(not _expect(
		"strings and comments are ignored",
		"var target: StringName\nvar text = \"target == actors\" # target == \"actors\"",
		"var target: StringName\nvar text = \"target == actors\" # target == \"actors\""
	))

	if failures == 0:
		print("GATE++ StringName converter: all tests passed.")
		return 0
	else:
		push_error("GATE++ StringName converter: %d test(s) failed." % failures)
		return 1


func _expect(test_name: String, source: String, expected: String) -> bool:
	var actual := Converter.convert(source)
	if actual == expected:
		print("PASS: ", test_name)
		return true
	push_error("FAIL: %s\nExpected:\n%s\nActual:\n%s" % [test_name, expected, actual])
	return false
