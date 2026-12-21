extends SceneTree

const BigIntClass := preload("res://addons/gatepp/runtime/big_int.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _expect("large addition",
		BigIntClass.add("9007199254740993123456789", 100).to_string(),
		"9007199254740993123456889"))
	failures += int(not _expect("signed addition",
		BigIntClass.add(-999999999999, "1000000000000").to_string(),
		"1"))
	failures += int(not _expect("subtraction",
		BigIntClass.subtract("100000000000000000000", "100000000000000000001").to_string(),
		"-1"))
	failures += int(not _expect("multiplication",
		BigIntClass.multiply("123456789", "987654321").to_string(),
		"121932631112635269"))
	failures += int(not _expect("negative multiplication",
		BigIntClass.multiply("-123456789", "987654321").to_string(),
		"-121932631112635269"))
	failures += int(not _expect("mixed int multiplication",
		BigIntClass.multiply("12345678901234567890", -2).to_string(),
		"-24691357802469135780"))
	failures += int(not _expect("division truncates toward zero",
		BigIntClass.divide("-100", 7).to_string(),
		"-14"))
	failures += int(not _expect("remainder keeps dividend sign",
		BigIntClass.modulo("-100", 7).to_string(),
		"-2"))
	failures += int(not _expect("comparison",
		str(BigIntClass.compare("100000000000000000000", "99999999999999999999") > 0),
		"true"))
	failures += int(not _expect("value equality",
		str(BigIntClass.equals("12345678901234567890", "12345678901234567890")),
		"true"))
	failures += int(not _expect("all-zero digit normalization",
		BigIntClass._strip_zeroes("0000"),
		"0"))
	failures += int(not _expect("positive zero normalizes",
		BigIntClass.new("0000").to_string(),
		"0"))
	failures += int(not _expect("negative zero normalizes",
		BigIntClass.new("-0000").to_string(),
		"0"))

	failures += int(not _expect("mixed BigInt and int equality",
		str(BigIntClass.equals("12345678901234567890", 12345678901234567890)),
		"true"))
	failures += int(not _expect("mixed BigInt and int comparison",
		str(BigIntClass.compare("100000000000000000000", 99999999999999999999) > 0),
		"true"))
	failures += int(not _expect("negative BigInt ordering",
		str(BigIntClass.compare("-100000000000000000000", "-99999999999999999999") < 0),
		"true"))
	if failures == 0:
		print("GATE++ BigInt: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ BigInt: %d test(s) failed." % failures)
		quit(1)


func _expect(test_name: String, actual: String, expected: String) -> bool:
	if actual == expected:
		print("PASS: ", test_name)
		return true
	push_error("FAIL: %s; expected '%s', got '%s'." % [test_name, expected, actual])
	return false
