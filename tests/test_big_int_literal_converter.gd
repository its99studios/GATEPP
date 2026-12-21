extends SceneTree

const BigIntLiteralConverter := preload("res://addons/gatepp/compiler/big_int_literal_converter.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _expect_conversion(
		"positive BigInt literal",
		"var value = 123n",
		'var value = BigInt.new("123")'
	))
	failures += int(not _expect_conversion(
		"large BigInt literal",
		"var value = 9007199254740993123456789n",
		'var value = BigInt.new("9007199254740993123456789")'
	))
	failures += int(not _expect_conversion(
		"underscored BigInt literal",
		"var value = 1_000_000n",
		'var value = BigInt.new("1000000")'
	))
	failures += int(not _expect_conversion(
		"negative BigInt expression",
		"var value = -123n",
		'var value = -BigInt.new("123")'
	))
	failures += int(not _expect_conversion(
		"ordinary integers remain integers",
		"var small = 123\nvar large = 123n",
		'var small = 123\nvar large = BigInt.new("123")'
	))
	failures += int(not _expect_conversion(
		"strings and comments remain untouched",
		'var text = "123n" # 456n\nvar value = 789n',
		'var text = "123n" # 456n\nvar value = BigInt.new("789")'
	))
	failures += int(not _expect_conversion(
		"identifier suffix is not a literal",
		"var value = 123name",
		"var value = 123name"
	))

	if failures == 0:
		print("GATE++ BigInt literals: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ BigInt literals: %d test(s) failed." % failures)
		quit(1)


func _expect_conversion(test_name: String, source: String, expected: String) -> bool:
	var actual := BigIntLiteralConverter.convert(source)
	if actual == expected:
		print("PASS: ", test_name)
		return true

	push_error(
		"FAIL: %s\nExpected:\n%s\nActual:\n%s"
		% [test_name, expected, actual]
	)
	return false
