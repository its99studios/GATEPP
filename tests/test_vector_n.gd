extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true
const VectorNScript := preload("res://addons/gatepp/runtime/vector_n.gd")
const VectorNiScript := preload("res://addons/gatepp/runtime/vector_ni.gd")


func run() -> int:
	var failures := 0
	failures += int(not _test_construction_and_components())
	failures += int(not _test_component_mutation())
	failures += int(not _test_conversions())
	failures += int(not _test_arithmetic())
	failures += int(not _test_math())
	if failures == 0:
		print("GATE++ VectorN/VectorNi runtime: all tests passed.")
		return 0
	push_error("GATE++ VectorN/VectorNi runtime: %d test(s) failed." % failures)
	return 1


func _test_construction_and_components() -> bool:
	var floating := VectorNScript.new(5, [1.0, 2.0, 3.0, 4.0, 5.0])
	var integer := VectorNiScript.new(3, [1, 2, 3])
	return _report(
		"constructs arbitrary dimensions and exposes dimension/components",
		floating.dimension == 5
		and floating.x == 1.0
		and floating.y == 2.0
		and floating.z == 3.0
		and floating.w == 4.0
		and floating.get_component(4) == 5.0
		and integer.dimension == 3
		and integer.get_component(2) == 3
	)


func _test_component_mutation() -> bool:
	var floating := VectorNScript.new(5, [1, 2, 3, 4, 5])
	var integer := VectorNiScript.new(5, [1, 2, 3, 4, 5])
	floating.set_component(4, 9.5)
	floating.x = 7.25
	integer.set_component(4, 9.8)
	integer.w = 8.9
	return _report(
		"mutates indexed and named components with correct coercion",
		floating.get_component(0) == 7.25
		and floating.get_component(4) == 9.5
		and integer.get_component(3) == 8
		and integer.get_component(4) == 9
	)


func _test_conversions() -> bool:
	var floating := VectorNScript.new(3, [1.8, -2.2, 3.0])
	var integer := floating.to_vector_ni()
	var round_trip := integer.to_vector_n()
	return _report(
		"explicitly converts between VectorN and VectorNi",
		is_instance_of(integer, VectorNiScript)
		and integer.get_components() == [1, -2, 3]
		and is_instance_of(round_trip, VectorNScript)
		and round_trip.get_components() == [1.0, -2.0, 3.0]
	)


func _test_arithmetic() -> bool:
	var float_a := VectorNScript.new(3, [1.5, 2.5, 3.5])
	var float_b := VectorNScript.new(3, [2.0, 3.0, 4.0])
	var int_a := VectorNiScript.new(3, [5, 7, 9])
	var int_b := VectorNiScript.new(3, [2, 3, 4])
	var float_sum := float_a.add(float_b)
	var integer_sum := int_a.add(int_b)
	var mixed_sum := int_a.to_vector_n().add(float_b)
	var integer_quotient := int_a.divide(2)
	var float_quotient := float_a.divide(2)
	return _report(
		"performs typed arithmetic and supports explicit mixed-type conversion",
		is_instance_of(float_sum, VectorNScript)
		and float_sum.get_components() == [3.5, 5.5, 7.5]
		and is_instance_of(integer_sum, VectorNiScript)
		and integer_sum.get_components() == [7, 10, 13]
		and is_instance_of(mixed_sum, VectorNScript)
		and mixed_sum.get_components() == [7.0, 10.0, 13.0]
		and is_instance_of(integer_quotient, VectorNiScript)
		and integer_quotient.get_components() == [2, 3, 4]
		and is_instance_of(float_quotient, VectorNScript)
		and float_quotient.get_components() == [0.75, 1.25, 1.75]
	)


func _test_math() -> bool:
	var a := VectorNScript.new(3, [3.0, 4.0, 0.0])
	var b := VectorNScript.new(3, [0.0, 0.0, 12.0])
	var integer := VectorNiScript.new(3, [3, 4, 0])
	var normalized := a.normalized()
	return _report(
		"calculates dot products, lengths, distances, and normalization",
		a.dot(b) == 0.0
		and a.length_squared() == 25.0
		and is_equal_approx(a.length(), 5.0)
		and is_equal_approx(a.distance_to(b), 13.0)
		and integer.dot(integer) == 25
		and is_instance_of(normalized, VectorNScript)
		and is_equal_approx(normalized.x, 0.6)
		and is_equal_approx(normalized.y, 0.8)
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
