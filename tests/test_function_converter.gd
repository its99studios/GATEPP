extends RefCounted

const FunctionConverter := preload("res://addons/gatepp/compiler/function_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0

	failures += int(not _expect_conversion(
		"void return type",
		"func void health(amount: int):\n\tpass",
		"func health(amount: int) -> void:\n\tpass"
	))
	failures += int(not _expect_conversion(
		"typed return type",
		"func int calculate(value: int):\n\treturn value",
		"func calculate(value: int) -> int:\n\treturn value"
	))
	failures += int(not _expect_conversion(
		"static function",
		"static func String create_name():\n\treturn \"name\"",
		"static func create_name() -> String:\n\treturn \"name\""
	))
	failures += int(not _expect_conversion(
		"complex return type",
		"func Array[Node] get_nodes(parent: Node):\n\treturn parent.get_children()",
		"func get_nodes(parent: Node) -> Array[Node]:\n\treturn parent.get_children()"
	))
	failures += int(not _expect_conversion(
		"nested parentheses in parameters",
		"func int calculate(value: int = clamp(10, 0, 5)):\n\treturn value",
		"func calculate(value: int = clamp(10, 0, 5)) -> int:\n\treturn value"
	))
	failures += int(not _expect_conversion(
		"multiline parameters",
		"func bool can_attack(\n\ttarget: Node,\n\tforce: int = 1\n):\n\treturn target != null",
		"func can_attack(\n\ttarget: Node,\n\tforce: int = 1\n) -> bool:\n\treturn target != null"
	))
	failures += int(not _expect_conversion(
		"existing GATE function syntax",
		"func health(amount: int) -> void:\n\tpass",
		"func health(amount: int) -> void:\n\tpass"
	))
	failures += int(not _expect_conversion(
		"ordinary GDScript function",
		"func health(amount: int):\n\tpass",
		"func health(amount: int):\n\tpass"
	))

	failures += int(not _expect_conversion(
		"public function keeps visibility",
		"pub func visible_alias():\n\tpass",
		"pub func visible_alias():\n\tpass"
	))
	failures += int(not _expect_conversion(
		"private function keeps visibility",
		"priv func hidden_alias():\n\tpass",
		"priv func hidden_alias():\n\tpass"
	))
	failures += int(not _expect_conversion(
		"public return-type-first function keeps visibility",
		"pub void func visible_action():\n\tpass",
		"pub func visible_action() -> void:\n\tpass"
	))
	failures += int(not _expect_conversion(
		"private return-type-first function keeps visibility",
		"priv void func hidden_action():\n\tpass",
		"priv func hidden_action() -> void:\n\tpass"
	))
	failures += int(not _expect_conversion(
		"public static return-type-first function keeps visibility",
		"pub static String func create_name():\n\treturn \"name\"",
		"pub static func create_name() -> String:\n\treturn \"name\""
	))

	if failures == 0:
		print("GATE++ return-type-first functions: all tests passed.")
		return 0
	else:
		push_error("GATE++ return-type-first functions: %d test(s) failed." % failures)
		return 1


func _expect_conversion(test_name: String, source: String, expected: String) -> bool:
	var actual := FunctionConverter.convert(source)
	if actual == expected:
		print("PASS: ", test_name)
		return true

	push_error(
		"FAIL: %s\nExpected:\n%s\nActual:\n%s"
		% [test_name, expected, actual]
	)
	return false
