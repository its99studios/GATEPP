extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const VectorNScript := preload("res://addons/gatepp/runtime/vector_n.gd")
const VectorNiScript := preload("res://addons/gatepp/runtime/vector_ni.gd")


func run() -> int:
	var failures := 0
	failures += int(not _test_complete_native_api_surfaces())
	failures += int(not _test_cubic_interpolation_matches_vector4())
	failures += int(not _test_projection_multiplication_matches_vector4())
	failures += int(not _test_dimension_independent_geometry_matches_vector3())
	failures += int(not _test_dimension_specific_2d_and_3d_apis())
	failures += int(not _test_static_2d_and_3d_constructors())
	failures += int(not _test_integer_methods_match_vector4i())
	failures += int(not _test_integer_32bit_compatibility())
	failures += int(not _test_arithmetic_result_types())
	failures += int(not _test_native_return_type_contracts())
	failures += int(not _test_dimensions_and_copy_semantics())
	failures += int(not _test_numeric_edge_cases())
	failures += int(not _test_exact_zero_predicate())
	failures += int(not _test_strict_equality_with_native_vectors())
	failures += int(not _test_lexicographic_comparisons_all_dimensions())
	failures += int(not _test_axis_indices_match_native_vectors())
	if failures == 0:
		print("GATE++ VectorN/VectorNi exhaustive runtime audit: all tests passed.")
		return 0
	push_error("GATE++ VectorN/VectorNi exhaustive runtime audit: %d test(s) failed." % failures)
	return 1


func _test_complete_native_api_surfaces() -> bool:
	var floating := VectorNScript.new(4, [1.0, 2.0, 3.0, 4.0])
	var integer := VectorNiScript.new(4, [1, 2, 3, 4])
	var float_methods := [
		"abs", "angle", "angle_to", "angle_to_point", "aspect", "bounce", "ceil", "clamp", "clampf", "cross",
		"bezier_derivative", "bezier_interpolate", "cubic_interpolate", "cubic_interpolate_in_time",
		"direction_to", "distance_squared_to", "distance_to", "dot",
		"floor", "inverse", "is_equal_approx", "is_finite",
		"is_normalized", "is_zero", "is_zero_approx", "length", "length_squared",
		"lerp", "limit_length", "max", "max_axis_index", "maxf",
		"min", "min_axis_index", "minf", "move_toward", "normalized", "octahedron_encode", "outer",
		"posmod", "posmodv", "project", "reflect", "rotated", "round", "sign", "signed_angle_to",
		"slerp", "slide", "snapped", "snappedf"
	]
	var integer_methods := [
		"abs", "aspect", "clamp", "clampi", "distance_squared_to", "distance_to",
		"is_zero", "length", "length_squared", "max", "max_axis_index", "maxi",
		"min", "min_axis_index", "mini", "sign", "snapped", "snappedi"
	]
	var float_surface := _report(
		"VectorN exposes the complete float Vector2/Vector3/Vector4 API surface",
		_has_methods(floating, float_methods)
	)
	var integer_surface := _report(
		"VectorNi exposes the native integer vector API and exact-zero support",
		_has_methods(integer, integer_methods)
	)
	return float_surface and integer_surface


func _test_cubic_interpolation_matches_vector4() -> bool:
	var a := VectorNScript.new(4, [1.0, 2.0, 3.0, 4.0])
	var b := VectorNScript.new(4, [5.0, 6.0, 7.0, 8.0])
	var pre_a := VectorNScript.new(4, [-2.0, -1.0, 0.0, 1.0])
	var post_b := VectorNScript.new(4, [9.0, 10.0, 11.0, 12.0])
	var native_a := Vector4(1.0, 2.0, 3.0, 4.0)
	var native_b := Vector4(5.0, 6.0, 7.0, 8.0)
	var native_pre_a := Vector4(-2.0, -1.0, 0.0, 1.0)
	var native_post_b := Vector4(9.0, 10.0, 11.0, 12.0)
	var cubic: Variant = _call(a, "cubic_interpolate", [b, pre_a, post_b, 0.35])
	var native_cubic := native_a.cubic_interpolate(native_b, native_pre_a, native_post_b, 0.35)
	var cubic_time: Variant = _call(
		a,
		"cubic_interpolate_in_time",
		[b, pre_a, post_b, 0.35, 2.0, -1.0, 4.0]
	)
	var native_cubic_time := native_a.cubic_interpolate_in_time(
		native_b, native_pre_a, native_post_b, 0.35, 2.0, -1.0, 4.0
	)
	var bezier_a := VectorNScript.new(3, [1.0, 2.0, 3.0])
	var bezier_pre := VectorNScript.new(3, [-2.0, -1.0, 0.0])
	var bezier_post := VectorNScript.new(3, [9.0, 10.0, 11.0])
	var bezier_b := VectorNScript.new(3, [5.0, 6.0, 7.0])
	var native_bezier_a := Vector3(1.0, 2.0, 3.0)
	var native_bezier_pre := Vector3(-2.0, -1.0, 0.0)
	var native_bezier_post := Vector3(9.0, 10.0, 11.0)
	var native_bezier_b := Vector3(5.0, 6.0, 7.0)
	var bezier: Variant = _call(bezier_a, "bezier_interpolate", [bezier_pre, bezier_post, bezier_b, 0.35])
	var bezier_derivative: Variant = _call(bezier_a, "bezier_derivative", [bezier_pre, bezier_post, bezier_b, 0.35])
	var native_bezier := native_bezier_a.bezier_interpolate(native_bezier_pre, native_bezier_post, native_bezier_b, 0.35)
	var native_bezier_derivative := native_bezier_a.bezier_derivative(native_bezier_pre, native_bezier_post, native_bezier_b, 0.35)
	return _report(
		"VectorN cubic and Bezier interpolation methods match native Vector4/Vector3",
		_components_match_approx(cubic, _v4(native_cubic))
		and _components_match_approx(cubic_time, _v4(native_cubic_time))
		and _components_match_approx(bezier, _v3(native_bezier))
		and _components_match_approx(bezier_derivative, _v3(native_bezier_derivative))
		and is_instance_of(cubic, VectorNScript)
		and is_instance_of(cubic_time, VectorNScript)
		and is_instance_of(bezier, VectorNScript)
		and is_instance_of(bezier_derivative, VectorNScript)
	)


func _test_projection_multiplication_matches_vector4() -> bool:
	var vector := VectorNScript.new(4, [1.0, 2.0, 3.0, 4.0])
	var native := Vector4(1.0, 2.0, 3.0, 4.0)
	var projection := Projection()
	var actual: Variant = _call(vector, "multiply", [projection])
	var expected := native * projection
	return _report(
		"VectorN dimension four supports native Projection multiplication",
		_components_match_approx(actual, _v4(expected))
		and is_instance_of(actual, VectorNScript)
	)


func _test_dimension_independent_geometry_matches_vector3() -> bool:
	var a := VectorNScript.new(3, [3.0, 4.0, 1.0])
	var target := VectorNScript.new(3, [-2.0, 5.0, 4.0])
	var normal := VectorNScript.new(3, [0.0, 1.0, 0.0])
	var native_a := Vector3(3.0, 4.0, 1.0)
	var native_target := Vector3(-2.0, 5.0, 4.0)
	var native_normal := Vector3(0.0, 1.0, 0.0)
	var limit_result: Variant = _call(a, "limit_length", [2.5])
	var move_result: Variant = _call(a, "move_toward", [target, 1.25])
	var project_result: Variant = _call(a, "project", [target])
	var reflect_result: Variant = _call(a, "reflect", [normal])
	var slide_result: Variant = _call(a, "slide", [normal])
	var bounce_result: Variant = _call(a, "bounce", [normal])
	var slerp_result: Variant = _call(a, "slerp", [target, 0.35])
	var angle_result: Variant = _call(a, "angle_to", [target])
	var native_limit := native_a.limit_length(2.5)
	var native_move := native_a.move_toward(native_target, 1.25)
	var native_project := native_a.project(native_target)
	var native_reflect := native_a.reflect(native_normal)
	var native_slide := native_a.slide(native_normal)
	var native_bounce := native_a.bounce(native_normal)
	var native_slerp := native_a.slerp(native_target, 0.35)
	return _report(
		"VectorN geometry methods match native Vector3",
		_components_match_approx(limit_result, _v3(native_limit))
		and _components_match_approx(move_result, _v3(native_move))
		and _components_match_approx(project_result, _v3(native_project))
		and _components_match_approx(reflect_result, _v3(native_reflect))
		and _components_match_approx(slide_result, _v3(native_slide))
		and _components_match_approx(bounce_result, _v3(native_bounce))
		and _components_match_approx(slerp_result, _v3(native_slerp))
		and is_equal_approx(angle_result, native_a.angle_to(native_target))
	)


func _test_dimension_specific_2d_and_3d_apis() -> bool:
	var vector_2d := VectorNScript.new(2, [3.0, 4.0])
	var target_2d := VectorNScript.new(2, [-2.0, 5.0])
	var native_2d := Vector2(3.0, 4.0)
	var native_target_2d := Vector2(-2.0, 5.0)
	var integer_2d := VectorNiScript.new(2, [3, 4])
	var native_integer_2d := Vector2i(3, 4)
	var angle_result: Variant = _call(vector_2d, "angle")
	var angle_to_point_result: Variant = _call(vector_2d, "angle_to_point", [target_2d])
	var aspect_result: Variant = _call(vector_2d, "aspect")
	var cross_2d_result: Variant = _call(vector_2d, "cross", [target_2d])
	var orthogonal_2d_result: Variant = _call(vector_2d, "orthogonal")
	var rotated_2d_result: Variant = _call(vector_2d, "rotated", [0.7])
	var integer_aspect_result: Variant = _call(integer_2d, "aspect")
	var two_dimensional_passed := (
		is_equal_approx(angle_result, native_2d.angle())
		and is_equal_approx(angle_to_point_result, native_2d.angle_to_point(native_target_2d))
		and is_equal_approx(aspect_result, native_2d.aspect())
		and is_equal_approx(cross_2d_result, native_2d.cross(native_target_2d))
		and _components_match_approx(orthogonal_2d_result, [native_2d.orthogonal().x, native_2d.orthogonal().y])
		and _components_match_approx(rotated_2d_result, [native_2d.rotated(0.7).x, native_2d.rotated(0.7).y])
		and is_equal_approx(integer_aspect_result, native_integer_2d.aspect())
	)
	var vector_3d := VectorNScript.new(3, [3.0, 4.0, 5.0])
	var target_3d := VectorNScript.new(3, [-2.0, 5.0, 1.0])
	var axis_3d := VectorNScript.new(3, [0.0, 1.0, 0.0])
	var native_3d := Vector3(3.0, 4.0, 5.0)
	var native_target_3d := Vector3(-2.0, 5.0, 1.0)
	var native_axis_3d := Vector3(0.0, 1.0, 0.0)
	var cross_3d_result: Variant = _call(vector_3d, "cross", [target_3d])
	var rotated_3d_result: Variant = _call(vector_3d, "rotated", [axis_3d, 0.7])
	var signed_angle_result: Variant = _call(vector_3d, "signed_angle_to", [target_3d, axis_3d])
	var outer_result: Variant = _call(vector_3d, "outer", [target_3d])
	var encoded_result: Variant = _call(vector_3d, "octahedron_encode")
	var native_cross_3d := native_3d.cross(native_target_3d)
	var native_rotated_3d := native_3d.rotated(native_axis_3d, 0.7)
	var native_outer_3d := native_3d.outer(native_target_3d)
	var native_encoded_3d := native_3d.octahedron_encode()
	var three_dimensional_passed := (
		_components_match_approx(cross_3d_result, _v3(native_cross_3d))
		and _components_match_approx(rotated_3d_result, _v3(native_rotated_3d))
		and is_equal_approx(float(signed_angle_result), native_3d.signed_angle_to(native_target_3d, native_axis_3d))
		and outer_result is Basis
		and _basis_matches(outer_result, native_outer_3d)
		and encoded_result is Vector2
		and is_equal_approx(encoded_result.x, native_encoded_3d.x)
		and is_equal_approx(encoded_result.y, native_encoded_3d.y)
	)
	return _report(
		"VectorN and VectorNi dimension-specific 2D/3D methods match native vectors",
		two_dimensional_passed and three_dimensional_passed
	)


func _basis_matches(actual: Variant, expected: Basis) -> bool:
	if not (actual is Basis):
		return false
	return actual.x.is_equal_approx(expected.x) and actual.y.is_equal_approx(expected.y) and actual.z.is_equal_approx(expected.z)


func _test_static_2d_and_3d_constructors() -> bool:
	var script := GDScript.new()
	script.source_code = (
		"extends RefCounted\n"
		+ "func run():\n"
		+ "\treturn [VectorN.from_angle(0.7), VectorN.octahedron_decode(Vector2(0.25, -0.5))]\n"
	)
	if script.reload() != OK:
		return _report("VectorN static constructors compile", false)
	var instance: Variant = script.new()
	var results: Array = instance.call("run")
	var native_angle := Vector2.from_angle(0.7)
	var native_decoded := Vector3.octahedron_decode(Vector2(0.25, -0.5))
	return _report(
		"VectorN static 2D/3D helpers match native Vector2 and Vector3",
		results.size() == 2
		and is_instance_of(results[0], VectorNScript)
		and is_instance_of(results[1], VectorNScript)
		and results[0].dimension == 2
		and results[1].dimension == 3
		and _components_match_approx(results[0], [native_angle.x, native_angle.y])
		and _components_match_approx(results[1], _v3(native_decoded))
	)


func _test_integer_methods_match_vector4i() -> bool:
	var vector := VectorNiScript.new(4, [5, -7, 2, -4])
	var other := VectorNiScript.new(4, [3, -2, 4, 0])
	var minimum := VectorNiScript.new(4, [-3, -3, 0, -3])
	var maximum := VectorNiScript.new(4, [3, 3, 3, 3])
	var step := VectorNiScript.new(4, [2, 3, 4, 5])
	var native := Vector4i(5, -7, 2, -4)
	var native_other := Vector4i(3, -2, 4, 0)
	var native_minimum := Vector4i(-3, -3, 0, -3)
	var native_maximum := Vector4i(3, 3, 3, 3)
	var native_step := Vector4i(2, 3, 4, 5)
	var integer_tie := VectorNiScript.new(4, [7, 7, 1, 1])
	var native_integer_tie := Vector4i(7, 7, 1, 1)
	var check_names := [
		"abs", "clamp", "clampi", "distance_squared_to", "distance_to", "length",
		"length_squared", "max", "maxi", "min", "mini", "sign", "snapped",
		"snappedi", "max_axis_index", "min_axis_index", "max_axis_index tie",
		"min_axis_index tie"
	]
	var checks := [
		_components_match(_call(vector, "abs"), _v4i(native.abs())),
		_components_match(_call(vector, "clamp", [minimum, maximum]), _v4i(native.clamp(native_minimum, native_maximum))),
		_components_match(_call(vector, "clampi", [-2, 2]), _v4i(native.clampi(-2, 2))),
		int(_call(vector, "distance_squared_to", [other])) == native.distance_squared_to(native_other),
		is_equal_approx(float(_call(vector, "distance_to", [other])), native.distance_to(native_other)),
		is_equal_approx(float(_call(vector, "length")), native.length()),
		int(_call(vector, "length_squared")) == native.length_squared(),
		_components_match(_call(vector, "max", [other]), _v4i(native.max(native_other))),
		_components_match(_call(vector, "maxi", [2]), [5, 2, 2, 2]),
		_components_match(_call(vector, "min", [other]), _v4i(native.min(native_other))),
		_components_match(_call(vector, "mini", [2]), [2, -7, 2, -4]),
		_components_match(_call(vector, "sign"), _v4i(native.sign())),
		_components_match(_call(vector, "snapped", [step]), _v4i(native.snapped(native_step))),
		_components_match(_call(vector, "snappedi", [2]), _v4i(native.snappedi(2))),
		int(_call(vector, "max_axis_index")) == native.max_axis_index(),
		int(_call(vector, "min_axis_index")) == native.min_axis_index(),
		int(_call(integer_tie, "max_axis_index")) == native_integer_tie.max_axis_index(),
		int(_call(integer_tie, "min_axis_index")) == native_integer_tie.min_axis_index()
	]
	for index in range(checks.size()):
		if not bool(checks[index]):
			push_error("VectorNi native parity mismatch: %s" % check_names[index])
			return _report("VectorNi methods match native Vector4i", false)
	return _report("VectorNi methods match native Vector4i", true)


func _test_integer_32bit_compatibility() -> bool:
	var maximum := 2147483647
	var minimum := -2147483648
	var custom := VectorNiScript.new(4, [maximum, minimum, maximum + 1, minimum - 1])
	var native := Vector4i(maximum, minimum, maximum + 1, minimum - 1)
	var increment := VectorNiScript.new(4, [1, -1, 1, -1])
	var native_increment := Vector4i(1, -1, 1, -1)
	var custom_sum: Variant = custom.add(increment)
	var native_sum := native + native_increment
	return _report(
		"VectorNi construction and arithmetic preserve native signed 32-bit behavior",
		_components_match(custom, _v4i(native))
		and _components_match(custom_sum, _v4i(native_sum))
	)


func _test_arithmetic_result_types() -> bool:
	var floating := VectorNScript.new(3, [1.5, 2.5, 3.5])
	var integer := VectorNiScript.new(3, [5, 7, 9])
	var float_vector := VectorNScript.new(3, [2.0, 3.0, 4.0])
	var integer_vector := VectorNiScript.new(3, [2, 3, 4])
	var integer_sum: Variant = integer.add(integer_vector)
	var float_product: Variant = integer.multiply(0.5)
	var integer_product: Variant = integer.multiply(2)
	var float_quotient: Variant = integer.divide(2.5)
	var integer_quotient: Variant = integer.divide(2)
	var float_division: Variant = floating.divide(2)
	var converted_float: Variant = integer.to_vector_n()
	var converted_integer: Variant = float_vector.to_vector_ni()
	var mixed_sum: Variant = integer.add(float_vector)
	return _report(
		"VectorN and VectorNi preserve native arithmetic types and explicit conversions",
		is_instance_of(integer_sum, VectorNiScript)
		and is_instance_of(float_product, VectorNScript)
		and is_instance_of(integer_product, VectorNiScript)
		and is_instance_of(float_quotient, VectorNScript)
		and is_instance_of(integer_quotient, VectorNiScript)
		and is_instance_of(float_division, VectorNScript)
		and is_instance_of(converted_float, VectorNScript)
		and is_instance_of(converted_integer, VectorNiScript)
		and mixed_sum == null
		and integer_sum.get_components() == [7, 10, 13]
		and float_product.get_components() == [2.5, 3.5, 4.5]
		and integer_product.get_components() == [10, 14, 18]
		and float_quotient.get_components() == [2.0, 2.8, 3.6]
		and integer_quotient.get_components() == [2, 3, 4]
		and float_division.get_components() == [0.75, 1.25, 1.75]
		and converted_float.get_components() == [5.0, 7.0, 9.0]
		and converted_integer.get_components() == [2, 3, 4]
	)


func _test_native_return_type_contracts() -> bool:
	var a := VectorNScript.new(3, [3.0, 4.0, 5.0])
	var b := VectorNScript.new(3, [1.0, 2.0, 3.0])
	var normal := VectorNScript.new(3, [0.0, 1.0, 0.0])
	var step := VectorNScript.new(3, [2.0, 2.0, 2.0])
	var float_calls := [
		["abs", []], ["ceil", []], ["floor", []], ["round", []], ["sign", []],
		["clamp", [normal, b]], ["clampf", [-1.0, 1.0]],
		["min", [b]], ["max", [b]], ["minf", [0.0]], ["maxf", [0.0]],
		["snapped", [step]], ["snappedf", [2.0]],
		["posmod", [4.0]], ["posmodv", [step]], ["inverse", []],
		["lerp", [b, 0.5]], ["normalized", []], ["direction_to", [b]],
		["limit_length", [2.0]], ["move_toward", [b, 1.0]],
		["project", [b]], ["reflect", [normal]], ["slide", [normal]],
		["bounce", [normal]], ["slerp", [b, 0.5]],
		["cross", [b]], ["rotated", [normal, 0.5]]
	]
	for entry in float_calls:
		var result: Variant = _call(a, String(entry[0]), entry[1])
		if not is_instance_of(result, VectorNScript):
			return _report("VectorN vector-returning APIs return VectorN", false)
	var integer := VectorNiScript.new(3, [3, -4, 5])
	var integer_calls := [
		["abs", []], ["clamp", [VectorNiScript.new(3, [-1, -1, -1]), VectorNiScript.new(3, [1, 1, 1])]],
		["clampi", [-1, 1]], ["max", [VectorNiScript.new(3, [1, 2, 3])]],
		["maxi", [2]], ["min", [VectorNiScript.new(3, [1, 2, 3])]],
		["mini", [2]], ["sign", []],
		["snapped", [VectorNiScript.new(3, [2, 2, 2])]], ["snappedi", [2]]
	]
	for entry in integer_calls:
		var result: Variant = _call(integer, String(entry[0]), entry[1])
		if not is_instance_of(result, VectorNiScript):
			return _report("VectorNi vector-returning APIs return VectorNi", false)
	return _report(
		"VectorN and VectorNi vector-returning APIs preserve their native vector types",
		true
	)


func _test_dimensions_and_copy_semantics() -> bool:
	var dimensions := [1, 2, 3, 4, 5, int(ProjectSettings.get_setting("gatepp/vectors/max_dimensions", 128))]
	for dimension_value in dimensions:
		var dimension := int(dimension_value)
		var values: Array = []
		for index in range(dimension):
			values.append(float(index + 1))
		var vector := VectorNScript.new(dimension, values)
		if vector.dimension != dimension or vector.get_components().size() != dimension:
			return _report("supports dimensions from one through the configured maximum", false)
	var original := VectorNScript.new(3, [1.0, 2.0, 3.0])
	var snapshot := original.get_components()
	snapshot[0] = 99.0
	var duplicate: Variant = original.duplicate_vector()
	duplicate.set_component(1, 88.0)
	return _report(
		"keeps dimensions and component copies independent",
		original.dimension == 3
		and original.get_component(0) == 1.0
		and original.get_component(1) == 2.0
		and duplicate.get_component(1) == 88.0
		and duplicate != original
	)


func _test_numeric_edge_cases() -> bool:
	var finite := VectorNScript.new(4, [1.0, -2.0, 3.0, -4.0])
	var with_nan := VectorNScript.new(3, [1.0, NAN, 3.0])
	var with_infinity := VectorNScript.new(3, [1.0, INF, 3.0])
	var zero := VectorNScript.new(4, [0.0, 0.0, 0.0, 0.0])
	var unit := VectorNScript.new(3, [1.0, 0.0, 0.0])
	var integer := VectorNiScript.new(3, [-3, 4, -5])
	var converted: Variant = VectorNScript.new(3, [1.9, -2.9, 3.1]).to_vector_ni()
	return _report(
		"handles finite, NaN, infinity, zero, normalized, and truncation cases",
		bool(_call(finite, "is_finite"))
		and not bool(_call(with_nan, "is_finite"))
		and not bool(_call(with_infinity, "is_finite"))
		and bool(_call(zero, "is_zero_approx"))
		and not bool(_call(finite, "is_zero_approx"))
		and bool(_call(unit, "is_normalized"))
		and not bool(_call(zero, "is_normalized"))
		and integer.get_components() == [-3, 4, -5]
		and converted.get_components() == [1, -2, 3]
	)


func _test_exact_zero_predicate() -> bool:
	var zero_float := VectorNScript.new(3, [0.0, -0.0, 0.0])
	var tiny_value: float = pow(10.0, -20.0)
	var tiny_float := VectorNScript.new(3, [tiny_value, 0.0, 0.0])
	var zero_integer := VectorNiScript.new(3, [0, 0, 0])
	var nonzero_integer := VectorNiScript.new(3, [0, 1, 0])
	var zero_float_exact := bool(_call(zero_float, "is_zero"))
	var tiny_float_exact := bool(_call(tiny_float, "is_zero"))
	var zero_integer_exact := bool(_call(zero_integer, "is_zero"))
	var nonzero_integer_exact := bool(_call(nonzero_integer, "is_zero"))
	var tiny_float_approx := bool(_call(tiny_float, "is_zero_approx"))
	var tiny_component: float = tiny_float.get_component(0)
	var literal: float = pow(10.0, -20.0)
	var literal_buffer := StreamPeerBuffer.new()
	var stored_buffer := StreamPeerBuffer.new()
	var zero_buffer := StreamPeerBuffer.new()
	literal_buffer.put_double(literal)
	stored_buffer.put_double(tiny_component)
	zero_buffer.put_double(0.0)

	print("TINY LITERAL: ", str(literal), " (type=", typeof(literal), ")")
	print("TINY STORED: ", str(tiny_component), " (type=", typeof(tiny_component), ")")
	print("LITERAL DOUBLE BYTES: ", literal_buffer.data_array)
	print("STORED DOUBLE BYTES: ", stored_buffer.data_array)
	print("ZERO DOUBLE BYTES: ", zero_buffer.data_array)
	print("LITERAL EQUALS ZERO: ", literal == 0.0)
	print("STORED EQUALS ZERO: ", tiny_component == 0.0)
	if not zero_float_exact or tiny_float_exact or not zero_integer_exact or nonzero_integer_exact or not tiny_float_approx:
		push_error(
			"Vector exact-zero diagnostics: float_zero=%s tiny_exact=%s integer_zero=%s nonzero_integer=%s tiny_approx=%s"
			% [zero_float_exact, tiny_float_exact, zero_integer_exact, nonzero_integer_exact, tiny_float_approx]
		)
	return _report(
		"distinguishes exact zero from approximate zero for native boolean semantics",
		zero_float_exact and not tiny_float_exact and zero_integer_exact
		and not nonzero_integer_exact and tiny_float_approx
	)


func _test_strict_equality_with_native_vectors() -> bool:
	var floating := VectorNScript.new(2, [1.0, 2.0])
	var integer := VectorNiScript.new(2, [1, 2])
	var native_vectors := [
		Vector2(1.0, 2.0),
		Vector2i(1, 2),
		Vector3(1.0, 2.0, 3.0),
		Vector3i(1, 2, 3),
		Vector4(1.0, 2.0, 3.0, 4.0),
		Vector4i(1, 2, 3, 4)
	]
	for native in native_vectors:
		if is_same(floating, native) or is_same(integer, native):
			return _report("strict equality against every native vector type is false", false)
	return _report("strict equality against every native vector type is false", true)


func _test_lexicographic_comparisons_all_dimensions() -> bool:
	var float_dimensions_passed := true
	var float_pairs := [
		[VectorNScript.new(2, [1.0, 2.0]), VectorNScript.new(2, [1.0, 3.0]), Vector2(1.0, 2.0), Vector2(1.0, 3.0)],
		[VectorNScript.new(3, [1.0, 2.0, 3.0]), VectorNScript.new(3, [1.0, 2.0, 4.0]), Vector3(1.0, 2.0, 3.0), Vector3(1.0, 2.0, 4.0)],
		[VectorNScript.new(4, [1.0, 2.0, 3.0, 4.0]), VectorNScript.new(4, [1.0, 2.0, 3.0, 5.0]), Vector4(1.0, 2.0, 3.0, 4.0), Vector4(1.0, 2.0, 3.0, 5.0)]
	]
	for pair in float_pairs:
		var left: Variant = pair[0]
		var right: Variant = pair[1]
		var native_left: Variant = pair[2]
		var native_right: Variant = pair[3]
		float_dimensions_passed = float_dimensions_passed and (
			left.is_equal_to(left.duplicate_vector())
			and left.is_not_equal_to(right)
			and left.is_less_than(right) == (native_left < native_right)
			and left.is_less_than_or_equal(right) == (native_left <= native_right)
			and left.is_greater_than(right) == (native_left > native_right)
			and left.is_greater_than_or_equal(right) == (native_left >= native_right)
		)
	var integer_dimensions_passed := true
	var integer_pairs := [
		[VectorNiScript.new(2, [1, 2]), VectorNiScript.new(2, [1, 3]), Vector2i(1, 2), Vector2i(1, 3)],
		[VectorNiScript.new(3, [1, 2, 3]), VectorNiScript.new(3, [1, 2, 4]), Vector3i(1, 2, 3), Vector3i(1, 2, 4)],
		[VectorNiScript.new(4, [1, 2, 3, 4]), VectorNiScript.new(4, [1, 2, 3, 5]), Vector4i(1, 2, 3, 4), Vector4i(1, 2, 3, 5)]
	]
	for pair in integer_pairs:
		var left: Variant = pair[0]
		var right: Variant = pair[1]
		var native_left: Variant = pair[2]
		var native_right: Variant = pair[3]
		integer_dimensions_passed = integer_dimensions_passed and (
			left.is_equal_to(left.duplicate_vector())
			and left.is_not_equal_to(right)
			and left.is_less_than(right) == (native_left < native_right)
			and left.is_less_than_or_equal(right) == (native_left <= native_right)
			and left.is_greater_than(right) == (native_left > native_right)
			and left.is_greater_than_or_equal(right) == (native_left >= native_right)
		)
	return _report(
		"VectorN and VectorNi lexicographic comparisons match native 2D, 3D, and 4D vectors",
		float_dimensions_passed and integer_dimensions_passed
	)


func _test_axis_indices_match_native_vectors() -> bool:
	var samples := [
		[VectorNScript.new(4, [9.0, 1.0, 3.0, 2.0]), Vector4(9.0, 1.0, 3.0, 2.0)],
		[VectorNScript.new(4, [1.0, 9.0, 3.0, 2.0]), Vector4(1.0, 9.0, 3.0, 2.0)],
		[VectorNScript.new(4, [1.0, 2.0, 9.0, 3.0]), Vector4(1.0, 2.0, 9.0, 3.0)],
		[VectorNScript.new(4, [1.0, 2.0, 3.0, 9.0]), Vector4(1.0, 2.0, 3.0, 9.0)],
		[VectorNScript.new(4, [7.0, 7.0, 7.0, 7.0]), Vector4(7.0, 7.0, 7.0, 7.0)]
	]
	for sample in samples:
		var actual: Variant = sample[0]
		var native: Variant = sample[1]
		if int(_call(actual, "max_axis_index")) != native.max_axis_index():
			return _report("axis index tie-breaking matches native Vector4", false)
		if int(_call(actual, "min_axis_index")) != native.min_axis_index():
			return _report("axis index tie-breaking matches native Vector4", false)
	return _report("axis index tie-breaking matches native Vector4", true)


func _has_methods(value: Object, methods: Array) -> bool:
	for method_name in methods:
		if not value.has_method(StringName(method_name)):
			return false
	return true


func _call(value: Variant, method_name: String, arguments: Array = []) -> Variant:
	if value == null or not (value is Object) or not value.has_method(StringName(method_name)):
		return null
	return value.callv(method_name, arguments)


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


func _components_match(value: Variant, expected: Array) -> bool:
	if value == null or not (value is Object) or not value.has_method("get_components"):
		return false
	return value.call("get_components") == expected


func _v3(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


func _v4(value: Vector4) -> Array:
	return [value.x, value.y, value.z, value.w]


func _v4i(value: Vector4i) -> Array:
	return [value.x, value.y, value.z, value.w]


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
