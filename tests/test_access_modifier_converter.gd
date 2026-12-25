extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const AccessModifierConverter := preload("res://addons/gatepp/compiler/access_modifier_converter.gd")


func run() -> int:
	var failures := 0
	failures += int(not _expect_conversion(
		"converts public modifier",
		"public int health = 100",
		"pub int health = 100"
	))
	failures += int(not _expect_conversion(
		"converts private modifier",
		"private var _target: Node2D? = null",
		"priv var _target: Node2D? = null"
	))
	failures += int(not _expect_conversion(
		"preserves indentation",
		"\tpublic int health\n\t\tprivate var _target",
		"\tpub int health\n\t\tpriv var _target"
	))
	failures += int(not _expect_conversion(
		"supports tab separators",
		"public\tint health\nprivate\tvar _target",
		"pub\tint health\npriv\tvar _target"
	))
	failures += int(not _expect_conversion(
		"does not alter comments or string contents",
		"# public int health\nvar text = \"public int health\"",
		"# public int health\nvar text = \"public int health\""
	))
	failures += int(not _expect_conversion(
		"does not alter longer identifiers",
		"var public_health = 100\nvar private_target = null",
		"var public_health = 100\nvar private_target = null"
	))
	failures += int(not _expect_conversion(
		"leaves existing GATE modifiers unchanged",
		"pub int health\npriv var _target",
		"pub int health\npriv var _target"
	))
	failures += int(not _expect_conversion(
		"leaves ordinary source unchanged",
		"var health: int = 100\nfunc attack():\n\tpass",
		"var health: int = 100\nfunc attack():\n\tpass"
	))

	if failures == 0:
		print("GATE++ access modifiers: all tests passed.")
		return 0
	else:
		push_error("GATE++ access modifiers: %d test(s) failed." % failures)
		return 1


func _expect_conversion(test_name: String, source: String, expected: String) -> bool:
	var actual := AccessModifierConverter.convert(source)
	if actual == expected:
		print("PASS: ", test_name)
		return true

	push_error(
		"FAIL: %s\nExpected:\n%s\nActual:\n%s"
		% [test_name, expected, actual]
	)
	return false
