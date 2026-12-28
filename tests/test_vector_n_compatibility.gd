extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const VectorNScript := preload("res://addons/gatepp/runtime/vector_n.gd")
const VectorNiScript := preload("res://addons/gatepp/runtime/vector_ni.gd")


func run() -> int:
	var failures := 0
	failures += int(not _test_float_arithmetic_matches_native_vectors())
	failures += int(not _test_integer_arithmetic_matches_native_vectors())
	failures += int(not _test_float_math_matches_native_vectors())
	failures += int(not _test_integer_math_matches_native_vectors())
	failures += int(not _test_componentwise_operations_match_native_vectors())
	failures += int(not _test_comparisons_match_native_vectors())
	failures += int(not _test_integer_remainder_matches_native_vectors())
	failures += int(not _test_zero_vector_behavior())
	if failures == 0:
		print("GATE++ VectorN/VectorNi compatibility: all tests passed.")
		return 0
	push_error("GATE++ VectorN/VectorNi compatibility: %d test(s) failed." % failures)
	return 1


func _test_float_arithmetic_matches_native_vectors() -> bool:
	var a := VectorNScript.new(2, [8.0, -6.0])
	var b := VectorNScript.new(2, [2.0, 3.0])
	var native_a := Vector2(8.0, -6.0)
	var native_b := Vector2(2.0, 3.0)
	var sum: Variant = a.add(b)
	var difference: Variant = a.subtract(b)
	var product: Variant = a.multiply(b)
	var quotient: Variant = a.divide(b)
	var scaled: Variant = a.multiply(2.0)
	var divided: Variant = a.divide(2.0)
	var negated: Variant = a.multiply(-1.0)
	return _report(
		"VectorN arithmetic methods match Vector2 results",
		_components_match(sum, [native_a.x + native_b.x, native_a.y + native_b.y])
		and _components_match(difference, [native_a.x - native_b.x, native_a.y - native_b.y])
		and _components_match(product, [native_a.x * native_b.x, native_a.y * native_b.y])
		and _components_match(quotient, [native_a.x / native_b.x, native_a.y / native_b.y])
		and _components_match(scaled, [native_a.x * 2.0, native_a.y * 2.0])
		and _components_match(divided, [native_a.x / 2.0, native_a.y / 2.0])
		and _components_match(negated, [-native_a.x, -native_a.y])
	)


func _test_integer_arithmetic_matches_native_vectors() -> bool:
	var a := VectorNiScript.new(2, [9, -8])
	var b := VectorNiScript.new(2, [2, 3])
	var native_a := Vector2i(9, -8)
	var native_b := Vector2i(2, 3)
	var sum: Variant = a.add(b)
	var difference: Variant = a.subtract(b)
	var product: Variant = a.multiply(b)
	var quotient: Variant = a.divide(2)
	var scaled: Variant = a.multiply(3)
	var float_scaled: Variant = a.multiply(0.5)
	var float_divided: Variant = a.divide(2.5)
	var native_quotient := native_a / 2
	var native_float_scaled := Vector2(native_a) * 0.5
	var native_float_divided := Vector2(native_a) / 2.5
	return _report(
		"VectorNi arithmetic methods match Vector2i results",
		_components_match(sum, [native_a.x + native_b.x, native_a.y + native_b.y])
		and _components_match(difference, [native_a.x - native_b.x, native_a.y - native_b.y])
		and _components_match(product, [native_a.x * native_b.x, native_a.y * native_b.y])
		and _components_match(quotient, [native_quotient.x, native_quotient.y])
		and _components_match(scaled, [native_a.x * 3, native_a.y * 3])
		and _components_match_approx(float_scaled, [native_float_scaled.x, native_float_scaled.y])
		and _components_match_approx(float_divided, [native_float_divided.x, native_float_divided.y])
	)


func _test_float_math_matches_native_vectors() -> bool:
	var a := VectorNScript.new(3, [3.0, 4.0, 12.0])
	var b := VectorNScript.new(3, [-2.0, 5.0, 1.0])
	var native_a := Vector3(3.0, 4.0, 12.0)
	var native_b := Vector3(-2.0, 5.0, 1.0)
	var normalized: Variant = a.normalized()
	var direction: Variant = a.direction_to(b)
	return _report(
		"VectorN length, distance, dot, normalization, and direction match Vector3",
		is_equal_approx(float(a.length_squared()), native_a.length_squared())
		and is_equal_approx(a.length(), native_a.length())
		and is_equal_approx(float(a.dot(b)), native_a.dot(native_b))
		and is_equal_approx(float(a.distance_squared_to(b)), native_a.distance_squared_to(native_b))
		and is_equal_approx(a.distance_to(b), native_a.distance_to(native_b))
		and _components_match_approx(normalized, [
			native_a.normalized().x,
			native_a.normalized().y,
			native_a.normalized().z
		])
		and _components_match_approx(direction, [
			native_a.direction_to(native_b).x,
			native_a.direction_to(native_b).y,
			native_a.direction_to(native_b).z
		])
	)


func _test_integer_math_matches_native_vectors() -> bool:
	var a := VectorNiScript.new(3, [3, 4, 12])
	var b := VectorNiScript.new(3, [-2, 5, 1])
	var native_a := Vector3i(3, 4, 12)
	var native_b := Vector3i(-2, 5, 1)
	return _report(
		"VectorNi length and distance match Vector3i",
		int(a.length_squared()) == native_a.length_squared()
		and is_equal_approx(a.length(), native_a.length())
		and int(a.distance_squared_to(b)) == native_a.distance_squared_to(native_b)
		and is_equal_approx(a.distance_to(b), native_a.distance_to(native_b))
	)


func _test_componentwise_operations_match_native_vectors() -> bool:
	var a := VectorNScript.new(2, [3.5, -4.5])
	var b := VectorNScript.new(2, [2.0, -6.0])
	var minimum := VectorNScript.new(2, [0.0, -5.0])
	var maximum := VectorNScript.new(2, [3.0, 5.0])
	var native_a := Vector2(3.5, -4.5)
	var native_b := Vector2(2.0, -6.0)
	var native_minimum := Vector2(0.0, -5.0)
	var native_maximum := Vector2(3.0, 5.0)
	var absolute: Variant = a.abs_vector()
	var component_minimum: Variant = a.min_vector(b)
	var component_maximum: Variant = a.max_vector(b)
	var clamped: Variant = a.clamp_vector(minimum, maximum)
	var native_clamped := native_a.clamp(native_minimum, native_maximum)
	return _report(
		"VectorN absolute, min, max, and clamp match Vector2",
		_components_match(absolute, [native_a.abs().x, native_a.abs().y])
		and _components_match(component_minimum, [native_a.min(native_b).x, native_a.min(native_b).y])
		and _components_match(component_maximum, [native_a.max(native_b).x, native_a.max(native_b).y])
		and _components_match(clamped, [native_clamped.x, native_clamped.y])
	)


func _test_comparisons_match_native_vectors() -> bool:
	var a := VectorNScript.new(3, [1.0, 2.0, 3.0])
	var equal_copy := VectorNScript.new(3, [1.0, 2.0, 3.0])
	var b := VectorNScript.new(3, [1.0, 2.0, 4.0])
	var c := VectorNScript.new(3, [2.0, 0.0, 0.0])
	var native_a := Vector3(1.0, 2.0, 3.0)
	var native_equal_copy := Vector3(1.0, 2.0, 3.0)
	var native_b := Vector3(1.0, 2.0, 4.0)
	var native_c := Vector3(2.0, 0.0, 0.0)
	var has_comparison_operators := (
		a.has_method("_eq")
		and a.has_method("_lt")
		and a.has_method("_le")
		and a.has_method("_gt")
		and a.has_method("_ge")
	)
	if not has_comparison_operators:
		return _report("VectorN exposes native-compatible comparison operators", false)
	return _report(
		"VectorN equality and lexicographic comparisons match Vector3",
		bool(a.call("_eq", equal_copy)) == (native_a == native_equal_copy)
		and bool(a.call("_lt", b)) == (native_a < native_b)
		and bool(a.call("_le", b)) == (native_a <= native_b)
		and bool(c.call("_gt", b)) == (native_c > native_b)
		and bool(c.call("_ge", b)) == (native_c >= native_b)
	)

func _test_integer_remainder_matches_native_vectors() -> bool:
	var a := VectorNiScript.new(2, [10, -20])
	var b := VectorNiScript.new(2, [7, 8])
	var native_a := Vector2i(10, -20)
	var native_b := Vector2i(7, 8)
	if not a.has_method("_mod"):
		return _report("VectorNi exposes native-compatible remainder operators", false)
	var component_remainder: Variant = a.call("_mod", b)
	var scalar_remainder: Variant = a.call("_mod", 7)
	var native_component_remainder := native_a % native_b
	var native_scalar_remainder := native_a % 7
	return _report(
		"VectorNi component and scalar remainder match Vector2i",
		_components_match(component_remainder, [
			native_component_remainder.x,
			native_component_remainder.y
		])
		and _components_match(scalar_remainder, [
			native_scalar_remainder.x,
			native_scalar_remainder.y
		])
	)

func _test_zero_vector_behavior() -> bool:
	var floating := VectorNScript.new(4, [0.0, 0.0, 0.0, 0.0])
	var integer := VectorNiScript.new(4, [0, 0, 0, 0])
	var native_float := Vector4.ZERO
	var native_integer := Vector4i.ZERO
	return _report(
		"zero-vector length and normalization match native vectors",
		is_zero_approx(floating.length())
		and is_zero_approx(integer.length())
		and int(integer.length_squared()) == native_integer.length_squared()
		and _components_match_approx(floating.normalized(), [
			native_float.normalized().x,
			native_float.normalized().y,
			native_float.normalized().z,
			native_float.normalized().w
		])
		and integer.get_components() == [native_integer.x, native_integer.y, native_integer.z, native_integer.w]
	)


func _components_match(value: Variant, expected: Array) -> bool:
	if value == null or not (value is Object) or not value.has_method("get_components"):
		return false
	var actual: Array = value.call("get_components")
	if actual.size() != expected.size():
		return false
	for index in range(expected.size()):
		if actual[index] != expected[index]:
			return false
	return true


func _components_match_approx(value: Variant, expected: Array) -> bool:
	if value == null or not (value is Object) or not value.has_method("get_components"):
		return false
	var actual: Array = value.call("get_components")
	if actual.size() != expected.size():
		return false
	for index in range(expected.size()):
		if not is_equal_approx(float(actual[index]), float(expected[index])):
			return false
	return true


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
