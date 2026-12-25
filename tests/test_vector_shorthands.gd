extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/vector_shorthand_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_float_vectors())
	failures += int(not _test_integer_vectors())
	failures += int(not _test_inferred_vectors())
	failures += int(not _test_float_expression_inference())
	failures += int(not _test_declared_variable_types())
	failures += int(not _test_nested_expressions())
	failures += int(not _test_ignores_strings_and_comments())
	failures += int(not _test_preserves_function_and_method_names())
	if failures == 0:
		print("GATE++ vector shorthands: all tests passed.")
		return 0
	else:
		push_error("GATE++ vector shorthands: %d test(s) failed." % failures)
		return 1


func _test_float_vectors() -> bool:
	var output := Converter.convert("f(1, 2)\nf(1, 2, 3)\nf(1, 2, 3, 4)")
	return _report("f() selects Vector2, Vector3, and Vector4", output == "Vector2(1, 2)\nVector3(1, 2, 3)\nVector4(1, 2, 3, 4)")


func _test_integer_vectors() -> bool:
	var output := Converter.convert("i(1, 2)\ni(1, 2, 3)\ni(1, 2, 3, 4)")
	return _report("i() selects Vector2i, Vector3i, and Vector4i", output == "Vector2i(1, 2)\nVector3i(1, 2, 3)\nVector4i(1, 2, 3, 4)")


func _test_inferred_vectors() -> bool:
	var output := Converter.convert("v(1, 2)\nv(1, 2.0, 3)\nv(1, 2, 3, 4.0)")
	return _report("v() selects float vectors when any argument is a float", output == "Vector2i(1, 2)\nVector3(1, 2.0, 3)\nVector4(1, 2, 3, 4.0)")


func _test_float_expression_inference() -> bool:
	var source := "func get_speed() -> float:\n\treturn 1.0\nvar a = v(1.0 + 2, 3)\nvar b = v(get_speed(), 4)"
	var output := Converter.convert(source)
	return _report(
		"v() recognizes float expressions and float-returning functions",
		output.ends_with("var a = Vector2(1.0 + 2, 3)\nvar b = Vector2(get_speed(), 4)")
	)


func _test_declared_variable_types() -> bool:
	var source := "var x: float = 3.0\nvar y: int = 2\nvar a = v(x, y)\nvar b = v(y, y)\nvar position = v(x, y)\nvar c = v(position, y)"
	var output := Converter.convert(source)
	return _report("v() uses declared variable types", output.ends_with("var a = Vector2(x, y)\nvar b = Vector2i(y, y)\nvar position = Vector2(x, y)\nvar c = Vector2i(position, y)"))


func _test_nested_expressions() -> bool:
	var output := Converter.convert("v(get_x(), get_y())\nf(1, add(2, 3), 4)")
	return _report("handles nested function calls", output == "Vector2i(get_x(), get_y())\nVector3(1, add(2, 3), 4)")


func _test_ignores_strings_and_comments() -> bool:
	var source := "var text = \"f(1, 2) v(3.0, 4)\" # i(1, 2)\nvar point = f(1, 2)"
	var output := Converter.convert(source)
	return _report("ignores strings and comments", output == "var text = \"f(1, 2) v(3.0, 4)\" # i(1, 2)\nvar point = Vector2(1, 2)")


func _test_preserves_function_and_method_names() -> bool:
	var source := "func f(x: int, y: int):\n\treturn x + y\nvar result = object.f(1, 2)"
	var output := Converter.convert(source)
	return _report("does not rewrite function declarations or method calls", output == source)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
