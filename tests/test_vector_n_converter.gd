extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/vector_n_converter.gd")

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_explicit_constructors())
	failures += int(not _test_shorthands())
	failures += int(not _test_type_inference())
	failures += int(not _test_ignores_strings_and_comments())
	failures += int(not _test_preserves_declarations_and_methods())
	failures += int(not _test_static_dimension_validation())
	if failures == 0:
		print("GATE++ VectorN constructor conversion: all tests passed.")
		return 0
	push_error("GATE++ VectorN constructor conversion: %d test(s) failed." % failures)
	return 1


func _test_explicit_constructors() -> bool:
	var source := "VectorN(5: 1.0, 2.0, 3.0, 4.0, 5.0)\nVectorNi(3: 1, 2, 3)"
	var expected := "VectorN.new(5, [1.0, 2.0, 3.0, 4.0, 5.0])\nVectorNi.new(3, [1, 2, 3])"
	return _report("rewrites explicit dimension constructors", Converter.convert(source) == expected)


func _test_shorthands() -> bool:
	var source := "nf(1, 2.0, 3)\nni(1, 2, 3)\nvecN(1, 2)\nvecNi(1, 2)"
	var expected := "VectorN.new(3, [1, 2.0, 3])\nVectorNi.new(3, [1, 2, 3])\nVectorN.new(2, [1, 2])\nVectorNi.new(2, [1, 2])"
	return _report("rewrites float and integer shorthand constructors", Converter.convert(source) == expected)


func _test_type_inference() -> bool:
	var source := "n(1, 2, 3)\nn(1, 2.0, 3)\nvar speed: float = 2.0\nn(speed, 4)"
	var expected := "VectorNi.new(3, [1, 2, 3])\nVectorN.new(3, [1, 2.0, 3])\nvar speed: float = 2.0\nVectorN.new(2, [speed, 4])"
	return _report("infers n() component type", Converter.convert(source) == expected)


func _test_ignores_strings_and_comments() -> bool:
	var source := "var text = \"VectorN(3: 1, 2, 3) nf(1, 2)\" # ni(1, 2)\nvar value = nf(1, 2)"
	var expected := "var text = \"VectorN(3: 1, 2, 3) nf(1, 2)\" # ni(1, 2)\nvar value = VectorN.new(2, [1, 2])"
	return _report("ignores strings and comments", Converter.convert(source) == expected)


func _test_preserves_declarations_and_methods() -> bool:
	var source := "func n(value: int):\n\treturn value\nvar result = object.n(1)"
	return _report("preserves function declarations and member calls", Converter.convert(source) == source)


func _test_static_dimension_validation() -> bool:
	var valid := Converter.validate("VectorN(3: 1, 2, 3)")
	var invalid := Converter.validate("VectorNi(4: 1, 2, 3)")
	return _report(
		"rejects statically known constructor dimension mismatches",
		bool(valid.get("success", false))
		and not bool(invalid.get("success", true))
		and int(invalid.get("line", 0)) == 1
		and String(invalid.get("message", "")).contains("4")
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
