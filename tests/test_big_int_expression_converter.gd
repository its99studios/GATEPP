extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/big_int_expression_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var source := "var a: BigInt = 10n\nvar b: BigInt = 3n\nvar c = a + b"
	var expected := "var a: BigInt = 10n\nvar b: BigInt = 3n\nvar c = BigInt.add(a, b)"
	var failures := int(not _expect("BigInt addition", source, expected))
	failures += int(not _expect("typed variable arithmetic",
		"var value: BigInt\nvar result = value + 2",
		"var value: BigInt\nvar result = BigInt.add(value, 2)"))
	failures += int(not _expect("BigInt literal arithmetic",
		"var result = 10n + 2",
		"var result = BigInt.add(10n, 2)"))
	failures += int(not _expect("BigInt-returning function",
		"func get_value() -> BigInt:\n\treturn 10n\nvar result = get_value() + 2",
		"func get_value() -> BigInt:\n\treturn 10n\nvar result = BigInt.add(get_value(), 2)"))
	failures += int(not _expect("return-type-first BigInt function",
		"func BigInt get_value():\n\treturn 10n\nvar result = get_value() + 2",
		"func BigInt get_value():\n\treturn 10n\nvar result = BigInt.add(get_value(), 2)"))
	failures += int(not _expect("BigInt parameter with a default value",
		"func add_value(value: BigInt = 1n):\n\treturn value + 2",
		"func add_value(value: BigInt = 1n):\n\treturn BigInt.add(value, 2)"))
	failures += int(not _expect("typed member declared type-first",
		"class Player:\n\tBigInt health\nvar player: Player\nvar result = player.health + 1",
		"class Player:\n\tBigInt health\nvar player: Player\nvar result = BigInt.add(player.health, 1)"))
	failures += int(not _expect("typed self member",
		"var health: BigInt\nvar result = self.health + 1",
		"var health: BigInt\nvar result = BigInt.add(self.health, 1)"))
	failures += int(not _expect("typed nested class member chain",
		"class Stats:\n\tvar health: BigInt\nclass Player:\n\tvar stats: Stats\nvar player: Player\nvar result = player.stats.health + 1",
		"class Stats:\n\tvar health: BigInt\nclass Player:\n\tvar stats: Stats\nvar player: Player\nvar result = BigInt.add(player.stats.health, 1)"))
	failures += int(not _expect("typed member function return",
		"class Player:\n\tfunc get_value() -> BigInt:\n\t\treturn 10n\nvar player: Player\nvar result = player.get_value() + 2",
		"class Player:\n\tfunc get_value() -> BigInt:\n\t\treturn 10n\nvar player: Player\nvar result = BigInt.add(player.get_value(), 2)"))
	failures += int(not _expect("typed local variable stays local",
		"func calculate():\n\tvar value: BigInt\n\treturn value + 1\nvar result = value + 1",
		"func calculate():\n\tvar value: BigInt\n\treturn BigInt.add(value, 1)\nvar result = value + 1"))
	failures += int(not _expect("function parameter shadows global variable",
		"var value: int\nfunc calculate(value: BigInt):\n\treturn value + 1\nvar result = value + 1",
		"var value: int\nfunc calculate(value: BigInt):\n\treturn BigInt.add(value, 1)\nvar result = value + 1"))
	failures += int(not _expect("typed self member inside class method",
		"class Player:\n\tvar health: BigInt\n\tfunc damage():\n\t\treturn self.health - 1",
		"class Player:\n\tvar health: BigInt\n\tfunc damage():\n\t\treturn BigInt.subtract(self.health, 1)"))
	failures += int(not _expect("self member function return",
		"class Player:\n\tfunc get_health() -> BigInt:\n\t\treturn 10n\n\tfunc damage():\n\t\treturn self.get_health() - 1",
		"class Player:\n\tfunc get_health() -> BigInt:\n\t\treturn 10n\n\tfunc damage():\n\t\treturn BigInt.subtract(self.get_health(), 1)"))
	failures += int(not _expect("unqualified class method return in expression",
		"class Player:\n\tfunc get_health() -> BigInt:\n\t\treturn 10n\n\tfunc damage():\n\t\treturn get_health() - 1",
		"class Player:\n\tfunc get_health() -> BigInt:\n\t\treturn 10n\n\tfunc damage():\n\t\treturn BigInt.subtract(get_health(), 1)"))
	failures += int(not _expect("typed local array parameter",
		"func calculate(values: Array[BigInt]):\n\treturn values[0] + 1",
		"func calculate(values: Array[BigInt]):\n\treturn BigInt.add(values[0], 1)"))
	failures += int(not _expect("reassignment to non-BigInt removes inferred type",
		"var value\nvalue = 10n\nvalue = 10\nvar result = value + 1",
		"var value\nvalue = 10n\nvalue = 10\nvar result = value + 1"))
	failures += int(not _expect("branch assignment does not leak BigInt type",
		"func calculate(flag: bool):\n\tvar value\n\tif flag:\n\t\tvalue = 10n\n\telse:\n\t\tvalue = 10\n\treturn value + 1",
		"func calculate(flag: bool):\n\tvar value\n\tif flag:\n\t\tvalue = 10n\n\telse:\n\t\tvalue = 10\n\treturn value + 1"))
	failures += int(not _expect("BigInt assignment remains known inside its branch",
		"func calculate(flag: bool):\n\tvar value\n\tif flag:\n\t\tvalue = 10n\n\t\treturn value + 1\n\treturn 0",
		"func calculate(flag: bool):\n\tvar value\n\tif flag:\n\t\tvalue = 10n\n\t\treturn BigInt.add(value, 1)\n\treturn 0"))
	failures += int(not _expect("loop assignment does not leak BigInt type",
		"func calculate():\n\tvar value\n\twhile true:\n\t\tvalue = 10n\n\treturn value + 1",
		"func calculate():\n\tvar value\n\twhile true:\n\t\tvalue = 10n\n\treturn value + 1"))
	failures += int(not _expect("BigInt compound addition assignment",
		"var value: BigInt\nvalue += 2",
		"var value: BigInt\nvalue = BigInt.add(value, (2))"))
	failures += int(not _expect("BigInt compound multiplication assignment",
		"var value: BigInt\nvalue *= 2n",
		"var value: BigInt\nvalue = BigInt.multiply(value, (2n))"))
	failures += int(not _expect("BigInt compound assignment preserves comments",
		"var value: BigInt\nvalue += 2 # update",
		"var value: BigInt\nvalue = BigInt.add(value, (2)) # update"))
	failures += int(not _expect("BigInt in assert expression",
		"var value: BigInt\nassert value > 0",
		"var value: BigInt\nassert BigInt.compare(value, 0) > 0"))
	failures += int(not _expect("BigInt assert expression preserves its message",
		"var value: BigInt\nassert value > 0, \"must be positive\"",
		"var value: BigInt\nassert BigInt.compare(value, 0) > 0, \"must be positive\""))
	failures += int(not _expect("BigInt expression inside function call argument",
		"var value: BigInt\nprint(value + 1)",
		"var value: BigInt\nprint(BigInt.add(value, 1))"))
	failures += int(not _expect("BigInt expression inside nested function calls",
		"var value: BigInt\nprint(str(value * 2))",
		"var value: BigInt\nprint(str(BigInt.multiply(value, 2)))"))
	failures += int(not _expect("BigInt expression nested in an int-returning call",
		"func int convert(value: BigInt):\n\treturn 1\nvar value: BigInt\nvar result = convert(value + 1) + 2",
		"func int convert(value: BigInt):\n\treturn 1\nvar value: BigInt\nvar result = convert(BigInt.add(value, 1)) + 2"))
	failures += int(not _expect("BigInt compare call does not double-wrap comparison",
		"var value: BigInt\nvar result = BigInt.compare(value, 2) < 0",
		"var value: BigInt\nvar result = BigInt.compare(value, 2) < 0"))
	failures += int(not _expect("BigInt constructor call has BigInt result type",
		"var result = BigInt.new(\"123\") + 2",
		"var result = BigInt.add(BigInt.new(\"123\"), 2)"))
	failures += int(not _expect("BigInt and float arithmetic is not rewritten as integer arithmetic",
		"var value: BigInt\nvar result = value + 1.5",
		"var value: BigInt\nvar result = value + 1.5"))
	failures += int(not _expect("BigInt expression inside an array index",
		"var value: BigInt\nvar values: Array[int]\nvar result = values[value + 1]",
		"var value: BigInt\nvar values: Array[int]\nvar result = values[BigInt.add(value, 1)]"))
	failures += int(not _expect("BigInt in match expression",
		"var value: BigInt\nmatch value + 1:",
		"var value: BigInt\nmatch BigInt.add(value, 1):"))
	failures += int(not _expect("BigInt expression in for-loop iterable",
		"func get_items(value: BigInt):\n\treturn []\nvar value: BigInt\nfor item in get_items(value + 1):\n\tpass",
		"func get_items(value: BigInt):\n\treturn []\nvar value: BigInt\nfor item in get_items(BigInt.add(value, 1)):\n\tpass"))
	failures += int(not _expect("BigInt comparisons inside boolean and expression",
		"var a: BigInt\nvar b: BigInt\nif a > 1 and b < 2:\n\tpass",
		"var a: BigInt\nvar b: BigInt\nif BigInt.compare(a, 1) > 0 and BigInt.compare(b, 2) < 0:\n\tpass"))
	failures += int(not _expect("BigInt comparison under boolean not",
		"var value: BigInt\nif not (value == 0):\n\tpass",
		"var value: BigInt\nif not (BigInt.equals(value, 0)):\n\tpass"))
	failures += int(not _expect("BigInt comparisons inside boolean or expression",
		"var a: BigInt\nvar b: BigInt\nif a > 1 or b < 2:\n\tpass",
		"var a: BigInt\nvar b: BigInt\nif BigInt.compare(a, 1) > 0 or BigInt.compare(b, 2) < 0:\n\tpass"))
	failures += int(not _expect("match branch assignment does not leak",
		"func calculate(value: int):\n\tvar result\n\tmatch value:\n\t\t1:\n\t\t\tresult = 10n\n\t\t_:\n\t\t\tpass\n\treturn result + 1",
		"func calculate(value: int):\n\tvar result\n\tmatch value:\n\t\t1:\n\t\t\tresult = 10n\n\t\t_:\n\t\t\tpass\n\treturn result + 1"))
	failures += int(not _expect("unknown member name is not guessed",
		"var health: BigInt\nvar player: Node\nvar result = player.health + 1",
		"var health: BigInt\nvar player: Node\nvar result = player.health + 1"))
	failures += int(not _expect("unknown nested member chain is not guessed",
		"var health: BigInt\nvar player: Node\nvar result = player.stats.health + 1",
		"var health: BigInt\nvar player: Node\nvar result = player.stats.health + 1"))
	failures += int(not _expect("ordinary integer arithmetic remains unchanged",
		"var value: int = 10\nvar result = value + 2",
		"var value: int = 10\nvar result = value + 2"))
	failures += int(not _expect("strict equality remains untouched",
		"var value: BigInt\nvar result = value === 2",
		"var value: BigInt\nvar result = value === 2"))
	failures += int(not _expect("BigInt less-than comparison",
		"var value: BigInt\nvar result = value < 2",
		"var value: BigInt\nvar result = BigInt.compare(value, 2) < 0"))
	failures += int(not _expect("BigInt greater-than-or-equal comparison",
		"var value: BigInt\nvar result = value >= 2",
		"var value: BigInt\nvar result = BigInt.compare(value, 2) >= 0"))
	failures += int(not _expect("BigInt numeric equality",
		"var value: BigInt\nvar result = value == 2",
		"var value: BigInt\nvar result = BigInt.equals(value, 2)"))
	failures += int(not _expect("BigInt numeric inequality",
		"var value: BigInt\nvar result = value != 2",
		"var value: BigInt\nvar result = not BigInt.equals(value, 2)"))
	failures += int(not _expect("BigInt unary negation",
		"var value: BigInt\nvar result = -value",
		"var value: BigInt\nvar result = BigInt.negate(value)"))
	failures += int(not _expect("BigInt unary positive",
		"var value: BigInt\nvar result = +value",
		"var value: BigInt\nvar result = BigInt.positive(value)"))
	failures += int(not _expect("ordinary int on left of BigInt arithmetic",
		"var value: int = 2\nvar big: BigInt\nvar result = value + big",
		"var value: int = 2\nvar big: BigInt\nvar result = BigInt.add(value, big)"))
	failures += int(not _expect("inferred ordinary int on left of BigInt arithmetic",
		"var ordinary = 2\nvar big: BigInt\nvar result = ordinary + big",
		"var ordinary = 2\nvar big: BigInt\nvar result = BigInt.add(ordinary, big)"))
	failures += int(not _expect("BigInt type propagates from inferred arithmetic initializer",
		"var source: BigInt\nvar value = source + 1\nvar result = value + 2",
		"var source: BigInt\nvar value = BigInt.add(source, 1)\nvar result = BigInt.add(value, 2)"))
	failures += int(not _expect("inferred local int combines with BigInt parameter",
		"func calculate(big: BigInt):\n\tvar ordinary = 2\n\treturn ordinary + big",
		"func calculate(big: BigInt):\n\tvar ordinary = 2\n\treturn BigInt.add(ordinary, big)"))
	failures += int(not _expect("inferred BigInt from typed member initializer",
		"class Stats:\n\tvar health: BigInt\nclass Player:\n\tvar stats: Stats\n\tvar current = stats.health + 1\n\tfunc get_current():\n\t\treturn current + 1",
		"class Stats:\n\tvar health: BigInt\nclass Player:\n\tvar stats: Stats\n\tvar current = BigInt.add(stats.health, 1)\n\tfunc get_current():\n\t\treturn BigInt.add(current, 1)"))
	failures += int(not _expect("BigInt arithmetic precedence",
		"var value: BigInt\nvar result = value + 2 * 3",
		"var value: BigInt\nvar result = BigInt.add(value, 2 * 3)"))
	failures += int(not _expect("BigInt nested expression precedence",
		"var value: BigInt\nvar other: BigInt\nvar result = value + other * 3",
		"var value: BigInt\nvar other: BigInt\nvar result = BigInt.add(value, BigInt.multiply(other, 3))"))
	failures += int(not _expect("BigInt function parameter",
		"func add_value(value: BigInt):\n\treturn value + 2",
		"func add_value(value: BigInt):\n\treturn BigInt.add(value, 2)"))
	failures += int(not _expect("parameter type does not leak outside function",
		"func add_value(value: BigInt):\n\treturn value + 2\nvar result = value + 2",
		"func add_value(value: BigInt):\n\treturn BigInt.add(value, 2)\nvar result = value + 2"))
	failures += int(not _expect("typed BigInt array element",
		"var values: Array[BigInt]\nvar result = values[0] + 1",
		"var values: Array[BigInt]\nvar result = BigInt.add(values[0], 1)"))
	failures += int(not _expect("typed BigInt dictionary value",
		"var values: Dictionary[String, BigInt]\nvar result = values[\"score\"] + 1",
		"var values: Dictionary[String, BigInt]\nvar result = BigInt.add(values[\"score\"], 1)"))
	failures += int(not _expect("BigInt assignment inference",
		"var value\nvalue = 10n\nvar result = value + 2",
		"var value\nvalue = 10n\nvar result = BigInt.add(value, 2)"))
	failures += int(not _expect("function-local assignment type does not leak",
		"func calculate():\n\tvar value\n\tvalue = 10n\n\treturn value + 1\nvar result = value + 1",
		"func calculate():\n\tvar value\n\tvalue = 10n\n\treturn BigInt.add(value, 1)\nvar result = value + 1"))
	failures += int(not _expect("BigInt assignment from typed variable",
		"var source: BigInt\nvar target\ntarget = source\nvar result = target + 2",
		"var source: BigInt\nvar target\ntarget = source\nvar result = BigInt.add(target, 2)"))
	failures += int(not _expect("assignment from BigInt arithmetic expression",
		"var source: BigInt\nvar target\ntarget = source + 2\nvar result = target + 1",
		"var source: BigInt\nvar target\ntarget = BigInt.add(source, 2)\nvar result = BigInt.add(target, 1)"))
	failures += int(not _expect("assignment from nested BigInt arithmetic expression",
		"var source: BigInt\nvar target\ntarget = (source + 2) * 3\nvar result = target + 1",
		"var source: BigInt\nvar target\ntarget = BigInt.multiply((BigInt.add(source, 2)), 3)\nvar result = BigInt.add(target, 1)"))
	failures += int(not _expect("comparison assignment does not infer BigInt",
		"var source: BigInt\nvar target\ntarget = source > 2\nvar result = target + 1",
		"var source: BigInt\nvar target\ntarget = BigInt.compare(source, 2) > 0\nvar result = target + 1"))
	failures += int(not _expect("boolean expression assignment does not infer BigInt",
		"var source: BigInt\nvar target\ntarget = source + 1 > 2 and true\nvar result = target + 1",
		"var source: BigInt\nvar target\ntarget = BigInt.compare(BigInt.add(source, 1), 2) > 0 and true\nvar result = target + 1"))
	failures += int(not _expect("BigInt assignment from typed function",
		"func get_value() -> BigInt:\n\treturn 1n\nvar value\nvalue = get_value()\nvar result = value + 2",
		"func get_value() -> BigInt:\n\treturn 1n\nvar value\nvalue = get_value()\nvar result = BigInt.add(value, 2)"))
	failures += int(not _expect("BigInt assignment from typed member",
		"class Stats:\n\tvar health: BigInt\nvar stats: Stats\nvar value\nvalue = stats.health\nvar result = value + 1",
		"class Stats:\n\tvar health: BigInt\nvar stats: Stats\nvar value\nvalue = stats.health\nvar result = BigInt.add(value, 1)"))
	failures += int(not _expect("BigInt assignment from typed member function",
		"class Stats:\n\tfunc get_health() -> BigInt:\n\t\treturn 1n\nvar stats: Stats\nvar value\nvalue = stats.get_health()\nvar result = value + 1",
		"class Stats:\n\tfunc get_health() -> BigInt:\n\t\treturn 1n\nvar stats: Stats\nvar value\nvalue = stats.get_health()\nvar result = BigInt.add(value, 1)"))
	failures += int(not _expect("assignment from self member function",
		"class Player:\n\tfunc get_health() -> BigInt:\n\t\treturn 1n\n\tfunc damage():\n\t\tvar value\n\t\tvalue = self.get_health()\n\t\treturn value - 1",
		"class Player:\n\tfunc get_health() -> BigInt:\n\t\treturn 1n\n\tfunc damage():\n\t\tvar value\n\t\tvalue = self.get_health()\n\t\treturn BigInt.subtract(value, 1)"))
	failures += int(not _expect("assignment from unqualified class method",
		"class Player:\n\tfunc get_health() -> BigInt:\n\t\treturn 1n\n\tfunc damage():\n\t\tvar value\n\t\tvalue = get_health()\n\t\treturn value - 1",
		"class Player:\n\tfunc get_health() -> BigInt:\n\t\treturn 1n\n\tfunc damage():\n\t\tvar value\n\t\tvalue = get_health()\n\t\treturn BigInt.subtract(value, 1)"))
	failures += int(not _expect("assignment from nested typed member chain",
		"class Stats:\n\tvar health: BigInt\nclass Player:\n\tvar stats: Stats\nvar player: Player\nvar value\nvalue = player.stats.health\nvar result = value + 1",
		"class Stats:\n\tvar health: BigInt\nclass Player:\n\tvar stats: Stats\nvar player: Player\nvar value\nvalue = player.stats.health\nvar result = BigInt.add(value, 1)"))
	failures += int(not _expect("assignment from typed collection element",
		"var values: Array[BigInt]\nvar value\nvalue = values[0]\nvar result = value + 1",
		"var values: Array[BigInt]\nvar value\nvalue = values[0]\nvar result = BigInt.add(value, 1)"))
	failures += int(not _expect("assignment from nested typed member collection element",
		"class Stats:\n\tvar values: Array[BigInt]\nclass Player:\n\tvar stats: Stats\nvar player: Player\nvar value\nvalue = player.stats.values[0]\nvar result = value + 1",
		"class Stats:\n\tvar values: Array[BigInt]\nclass Player:\n\tvar stats: Stats\nvar player: Player\nvar value\nvalue = player.stats.values[0]\nvar result = BigInt.add(value, 1)"))
	if failures == 0:
		print("GATE++ BigInt expressions: all tests passed.")
		return 0
	else:
		push_error("GATE++ BigInt expressions: %d test(s) failed." % failures)
		return 1


func _expect(test_name: String, source: String, expected: String) -> bool:
	var actual := Converter.convert(source)
	if actual == expected:
		print("PASS: ", test_name)
		return true
	push_error("FAIL: %s\nExpected:\n%s\nActual:\n%s" % [test_name, expected, actual])
	return false
