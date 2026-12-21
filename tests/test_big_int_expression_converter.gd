extends SceneTree

const Converter := preload("res://addons/gatepp/compiler/big_int_expression_converter.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var source := "var a: BigInt = 10n\nvar b: BigInt = 3n\nvar c = a + b"
	var expected := "var a: BigInt = 10n\nvar b: BigInt = 3n\nvar c = BigInt.add(a, b)"
	var failures := int(not _expect("BigInt addition", source, expected))
	failures += int(not _expect("BigInt subtraction",
		"var a: BigInt\nvar b = a - 2n",
		"var a: BigInt\nvar b = BigInt.subtract(a, 2n)"))
	failures += int(not _expect("BigInt multiplication",
		"var a: BigInt\nvar b = a * 2",
		"var a: BigInt\nvar b = BigInt.multiply(a, 2)"))
	failures += int(not _expect("BigInt division",
		"var a: BigInt\nvar b = a / 2",
		"var a: BigInt\nvar b = BigInt.divide(a, 2)"))
	failures += int(not _expect("BigInt modulo",
		"var a: BigInt\nvar b = a % 2",
		"var a: BigInt\nvar b = BigInt.modulo(a, 2)"))
	failures += int(not _expect("BigInt literal on the left",
		"var a: BigInt = 1n + 2",
		"var a: BigInt = BigInt.add(1n, 2)"))
	failures += int(not _expect("ordinary int on the left of BigInt arithmetic",
		"var a: BigInt\nvar b = 2 + a",
		"var a: BigInt\nvar b = BigInt.add(2, a)"))
	failures += int(not _expect("inferred BigInt variable",
		"var a = 10n\nvar b = a + 2",
		"var a = 10n\nvar b = BigInt.add(a, 2)"))
	failures += int(not _expect("member expressions can be arithmetic operands",
		"var a: BigInt\nvar b = self.a + a",
		"var a: BigInt\nvar b = BigInt.add(self.a, a)"))
	failures += int(not _expect("unary negative BigInt literal is not treated as subtraction",
		"func value():\n\treturn -123n",
		"func value():\n\treturn -123n"))
	failures += int(not _expect("ordinary integer arithmetic remains unchanged",
		"var a: int = 10\nvar b = a + 2",
		"var a: int = 10\nvar b = a + 2"))
	failures += int(not _expect("strings and comments remain unchanged",
		"var a: BigInt\nvar text = \"a + 2\" # a + 3",
		"var a: BigInt\nvar text = \"a + 2\" # a + 3"))
	failures += int(not _expect("ambiguous chained arithmetic remains unchanged",
		"var a: BigInt\nvar b = a + a * a",
		"var a: BigInt\nvar b = BigInt.add(a, BigInt.multiply(a, a))"))

	failures += int(not _expect("BigInt less than",
		"var a: BigInt\nvar b = a < 2",
		"var a: BigInt\nvar b = BigInt.compare(a, 2) < 0"))
	failures += int(not _expect("BigInt greater than",
		"var a: BigInt\nvar b = 2 > a",
		"var a: BigInt\nvar b = BigInt.compare(2, a) > 0"))
	failures += int(not _expect("BigInt less than or equal",
		"var a: BigInt\nvar b = a <= 2n",
		"var a: BigInt\nvar b = BigInt.compare(a, 2n) <= 0"))
	failures += int(not _expect("BigInt greater than or equal",
		"var a: BigInt\nvar b = 2n >= a",
		"var a: BigInt\nvar b = BigInt.compare(2n, a) >= 0"))
	failures += int(not _expect("BigInt value equality",
		"var a: BigInt\nvar b = a == 2",
		"var a: BigInt\nvar b = BigInt.equals(a, 2)"))
	failures += int(not _expect("BigInt value inequality",
		"var a: BigInt\nvar b = a != 2",
		"var a: BigInt\nvar b = not BigInt.equals(a, 2)"))
	failures += int(not _expect("strict BigInt equality remains identity-based",
		"var a: BigInt\nvar b = a === 2",
		"var a: BigInt\nvar b = a === 2"))
	failures += int(not _expect("strict BigInt inequality remains identity-based",
		"var a: BigInt\nvar b = a !== 2",
		"var a: BigInt\nvar b = a !== 2"))
	failures += int(not _expect("ordinary int comparisons remain unchanged",
		"var a: int = 10\nvar b = a < 20",
		"var a: int = 10\nvar b = a < 20"))
	failures += int(not _expect("negative BigInt literal on comparison left",
		"var a: BigInt\nvar b = -123n < a",
		"var a: BigInt\nvar b = BigInt.compare(-123n, a) < 0"))
	failures += int(not _expect("negative BigInt literal on comparison right",
		"var a: BigInt\nvar b = a >= -123n",
		"var a: BigInt\nvar b = BigInt.compare(a, -123n) >= 0"))
	failures += int(not _expect("operator precedence",
		"var a: BigInt\nvar b: BigInt\nvar c: BigInt\nvar result = a + b * c",
		"var a: BigInt\nvar b: BigInt\nvar c: BigInt\nvar result = BigInt.add(a, BigInt.multiply(b, c))"))
	failures += int(not _expect("parenthesized precedence",
		"var a: BigInt\nvar b: BigInt\nvar c: BigInt\nvar result = (a + b) * c",
		"var a: BigInt\nvar b: BigInt\nvar c: BigInt\nvar result = BigInt.multiply((BigInt.add(a, b)), c)"))
	failures += int(not _expect("unary BigInt variable negation",
		"var a: BigInt\nvar result = -a",
		"var a: BigInt\nvar result = BigInt.negate(a)"))
	failures += int(not _expect("unary BigInt positive",
		"var a: BigInt\nvar result = +a",
		"var a: BigInt\nvar result = BigInt.positive(a)"))
	failures += int(not _expect("unary expression with BigInt",
		"var a: BigInt\nvar b: BigInt\nvar result = -(a + b)",
		"var a: BigInt\nvar b: BigInt\nvar result = BigInt.negate((BigInt.add(a, b)))"))
	failures += int(not _expect("ordinary int precedence remains unchanged",
		"var a: int\nvar b: int\nvar c: int\nvar result = a + b * c",
		"var a: int\nvar b: int\nvar c: int\nvar result = a + b * c"))
	failures += int(not _expect("BigInt-returning function call operand",
		"func get_big_int() -> BigInt:\n\treturn 10n\nvar result = get_big_int() + 2",
		"func get_big_int() -> BigInt:\n\treturn 10n\nvar result = BigInt.add(get_big_int(), 2)"))
	failures += int(not _expect("BigInt member expression operand",
		"var health: BigInt\nvar result = player.stats.health + 1",
		"var health: BigInt\nvar result = BigInt.add(player.stats.health, 1)"))
	failures += int(not _expect("BigInt-returning member function call operand",
		"func get_big_int() -> BigInt:\n\treturn 10n\nvar result = player.get_big_int() * 2",
		"func get_big_int() -> BigInt:\n\treturn 10n\nvar result = BigInt.multiply(player.get_big_int(), 2)"))
	failures += int(not _expect("function arguments remain intact",
		"func get_big_int(value: int) -> BigInt:\n\treturn BigInt.new(value)\nvar result = get_big_int(2 + 3) * 4",
		"func get_big_int(value: int) -> BigInt:\n\treturn BigInt.new(value)\nvar result = BigInt.multiply(get_big_int(2 + 3), 4)"))
	if failures == 0:
		print("GATE++ BigInt expressions: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ BigInt expressions: %d test(s) failed." % failures)
		quit(1)


func _expect(test_name: String, source: String, expected: String) -> bool:
	var actual := Converter.convert(source)
	if actual == expected:
		print("PASS: ", test_name)
		return true
	push_error("FAIL: %s\nExpected:\n%s\nActual:\n%s" % [test_name, expected, actual])
	return false
