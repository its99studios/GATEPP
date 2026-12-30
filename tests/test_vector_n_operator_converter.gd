extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/vector_n_operator_converter.gd")

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_arithmetic())
	failures += int(not _test_comparisons())
	failures += int(not _test_compound_assignments())
	failures += int(not _test_scalar_multiplication())
	failures += int(not _test_unary_plus())
	failures += int(not _test_boolean_context())
	failures += int(not _test_ignores_non_vector_expressions())
	failures += int(not _test_static_dimension_validation())
	failures += int(not _test_dimension_validation_through_aliases())
	failures += int(not _test_mixed_vector_type_validation())
	if failures == 0:
		print("GATE++ VectorN operator conversion: all tests passed.")
		return 0
	push_error("GATE++ VectorN operator conversion: %d test(s) failed." % failures)
	return 1


func _test_arithmetic() -> bool:
	var source := "var a: VectorN\nvar b: VectorN\nvar projection: Projection\nvar sum := a + b\nvar difference = a - b\nvar product = a * b\nvar projected = a * projection\nvar quotient = a / b\nvar doubled = sum * 2.0"
	var expected := "var a: VectorN\nvar b: VectorN\nvar projection: Projection\nvar sum := a.add(b)\nvar difference = a.subtract(b)\nvar product = a.multiply(b)\nvar projected = a.multiply(projection)\nvar quotient = a.divide(b)\nvar doubled = sum.multiply(2.0)"
	return _report("converts vector arithmetic", Converter.convert(source) == expected)


func _test_comparisons() -> bool:
	var source := "var a: VectorN\nvar b: VectorN\nvar eq = a == b\nvar ne = a != b\nvar lt = a < b\nvar le = a <= b\nvar gt = a > b\nvar ge = a >= b"
	var expected := "var a: VectorN\nvar b: VectorN\nvar eq = a.is_equal_to(b)\nvar ne = a.is_not_equal_to(b)\nvar lt = a.is_less_than(b)\nvar le = a.is_less_than_or_equal(b)\nvar gt = a.is_greater_than(b)\nvar ge = a.is_greater_than_or_equal(b)"
	return _report("converts equality and lexicographic comparisons", Converter.convert(source) == expected)


func _test_compound_assignments() -> bool:
	var source := "var a: VectorNi\nvar b: VectorNi\na += b\na -= b\na *= b\na /= b\na %= b\nvar scalar_remainder = a % 3\nvar vector_remainder = a % b"
	var expected := "var a: VectorNi\nvar b: VectorNi\na = a.add(b)\na = a.subtract(b)\na = a.multiply(b)\na = a.divide(b)\na = a.remainder(b)\nvar scalar_remainder = a.remainder(3)\nvar vector_remainder = a.remainder(b)"
	return _report("converts compound vector assignments", Converter.convert(source) == expected)


func _test_scalar_multiplication() -> bool:
	var source := "var a: VectorN\nvar left = a * 2.0\nvar right = 2.0 * a\nvar quotient = a / 2.0\nvar negated = -a\nfunc invert(value: VectorN) -> VectorN:\n\treturn -value"
	var expected := "var a: VectorN\nvar left = a.multiply(2.0)\nvar right = a.multiply(2.0)\nvar quotient = a.divide(2.0)\nvar negated = a.negated()\nfunc invert(value: VectorN) -> VectorN:\n\treturn value.negated()"
	return _report("converts scalar multiplication and division", Converter.convert(source) == expected)


func _test_unary_plus() -> bool:
	var source := "var a: VectorN\nvar positive = +a"
	var expected := "var a: VectorN\nvar positive = a.duplicate_vector()"
	return _report("converts unary plus into an independent vector copy", Converter.convert(source) == expected)


func _test_boolean_context() -> bool:
	var source := "var a: VectorN\nvar b: VectorNi\nif a:\n\tpass\nif not b:\n\tpass"
	var expected := "var a: VectorN\nvar b: VectorNi\nif not a.is_zero():\n\tpass\nif b.is_zero():\n\tpass"
	return _report("converts vector truthiness to exact zero checks", Converter.convert(source) == expected)


func _test_dimension_validation_through_aliases() -> bool:
	var source := (
		"var original: VectorN = VectorN.new(2, [1.0, 2.0])\n"
		+ "var alias := original\n"
		+ "var other: VectorN = VectorN.new(3, [1.0, 2.0, 3.0])\n"
		+ "var result = alias + other"
	)
	var result := Converter.validate(source)
	return _report(
		"propagates known dimensions through vector aliases",
		not bool(result.get("success", true))
		and int(result.get("line", 0)) == 4
	)


func _test_mixed_vector_type_validation() -> bool:
	var source := (
		"var floating: VectorN = VectorN.new(2, [1.0, 2.0])\n"
		+ "var integer: VectorNi = VectorNi.new(2, [1, 2])\n"
		+ "var result = floating + integer"
	)
	var result := Converter.validate(source)
	return _report(
		"rejects mixed VectorN and VectorNi operators at compile time",
		not bool(result.get("success", true))
		and int(result.get("line", 0)) == 3
	)


func _test_ignores_non_vector_expressions() -> bool:
	var source := "var a: VectorN\nvar count = 1 + 2\nvar text = \"a + b\" # a + b"
	var expected := source
	return _report("leaves unrelated arithmetic, strings, and comments untouched", Converter.convert(source) == expected)


func _test_static_dimension_validation() -> bool:
	var valid := "var a := VectorN.new(2, [1.0, 2.0])\nvar b := VectorN.new(2, [3.0, 4.0])\nvar c = a + b"
	var invalid := "var a := VectorN.new(2, [1.0, 2.0])\nvar b := VectorNi.new(3, [1, 2, 3])\nvar c = a + b"
	var valid_result := Converter.validate(valid)
	var invalid_result := Converter.validate(invalid)
	return _report(
		"rejects statically known vector dimension mismatches",
		bool(valid_result.get("success", false))
		and not bool(invalid_result.get("success", true))
		and int(invalid_result.get("line", 0)) == 3
		and String(invalid_result.get("message", "")).contains("dimension mismatch")
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
