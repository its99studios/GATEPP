extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const VectorNScript := preload("res://addons/gatepp/runtime/vector_n.gd")
const VectorNiScript := preload("res://addons/gatepp/runtime/vector_ni.gd")


func run() -> int:
	var failures := 0
	failures += int(not _test_float_api_surface())
	failures += int(not _test_float_rounding_and_sign())
	failures += int(not _test_float_clamping_and_component_extrema())
	failures += int(not _test_float_modulo_and_snapping())
	failures += int(not _test_float_interpolation_and_predicates())
	failures += int(not _test_integer_api_surface())
	failures += int(not _test_integer_clamping_and_component_extrema())
	failures += int(not _test_integer_sign_and_snapping())
	failures += int(not _test_axis_index_tie_breaking())
	if failures == 0:
		print("GATE++ VectorN/VectorNi native API parity: all tests passed.")
		return 0
	push_error("GATE++ VectorN/VectorNi native API parity: %d test(s) failed." % failures)
	return 1


func _test_float_api_surface() -> bool:
	var vector := VectorNScript.new(4, [1.0, -2.0, 3.0, -4.0])
	var required := [
		"abs", "ceil", "floor", "round", "sign",
		"clamp", "clampf", "min", "max", "minf", "maxf",
		"snapped", "snappedf", "posmod", "posmodv",
		"inverse", "is_finite", "is_normalized", "is_zero_approx",
		"lerp", "max_axis_index", "min_axis_index"
	]
	return _report("VectorN exposes the shared Vector4 method surface", _has_methods(vector, required))


func _test_float_rounding_and_sign() -> bool:
	var vector := VectorNScript.new(4, [1.2, -2.7, 3.5, -4.5])
	return _report(
		"VectorN ceil, floor, round, and sign match Vector4",
		_components_match(_call(vector, "ceil"), [2.0, -2.0, 4.0, -4.0])
		and _components_match(_call(vector, "floor"), [1.0, -3.0, 3.0, -5.0])
		and _components_match(_call(vector, "round"), [1.0, -3.0, 4.0, -5.0])
		and _components_match(_call(vector, "sign"), [1.0, -1.0, 1.0, -1.0])
	)


func _test_float_clamping_and_component_extrema() -> bool:
	var vector := VectorNScript.new(4, [3.5, -4.5, 2.0, -1.0])
	var other := VectorNScript.new(4, [2.0, -6.0, 4.0, 0.0])
	var minimum := VectorNScript.new(4, [0.0, -5.0, 1.0, -2.0])
	var maximum := VectorNScript.new(4, [3.0, 5.0, 3.0, 2.0])
	return _report(
		"VectorN clamp, clampf, min, max, minf, and maxf match Vector4",
		_components_match(_call(vector, "clamp", [minimum, maximum]), [3.0, -4.5, 2.0, -1.0])
		and _components_match(_call(vector, "clampf", [ -2.0, 2.0 ]), [2.0, -2.0, 2.0, -1.0])
		and _components_match(_call(vector, "min", [other]), [2.0, -6.0, 2.0, -1.0])
		and _components_match(_call(vector, "max", [other]), [3.5, -4.5, 4.0, 0.0])
		and _components_match(_call(vector, "minf", [0.0]), [0.0, -4.5, 0.0, -1.0])
		and _components_match(_call(vector, "maxf", [0.0]), [3.5, 0.0, 2.0, 0.0])
	)


func _test_float_modulo_and_snapping() -> bool:
	var vector := VectorNScript.new(4, [5.5, -5.5, 7.0, -7.0])
	var step := VectorNScript.new(4, [2.0, 2.0, 3.0, 3.0])
	var mod_vector := VectorNScript.new(4, [3.0, 4.0, 5.0, 6.0])
	var posmod_passed := _report(
		"VectorN posmod matches Vector4",
		_components_match(_call(vector, "posmod", [4.0]), [1.5, 2.5, 3.0, 1.0])
	)
	var posmodv_passed := _report(
		"VectorN posmodv matches Vector4",
		_components_match(_call(vector, "posmodv", [mod_vector]), [2.5, 2.5, 2.0, 5.0])
	)
	var snapped_passed := _report(
		"VectorN snapped matches Vector4",
		_components_match(_call(vector, "snapped", [step]), [6.0, -6.0, 6.0, -6.0])
	)
	var native_snapped := Vector4(5.5, -5.5, 7.0, -7.0).snappedf(2.0)
	var snappedf_passed := _report(
		"VectorN snappedf matches Vector4",
		_components_match_approx(
			_call(vector, "snappedf", [2.0]),
			[native_snapped.x, native_snapped.y, native_snapped.z, native_snapped.w]
		)
	)
	return posmod_passed and posmodv_passed and snapped_passed and snappedf_passed

func _test_float_interpolation_and_predicates() -> bool:
	var vector := VectorNScript.new(4, [1.0, 2.0, 3.0, 4.0])
	var target := VectorNScript.new(4, [5.0, 6.0, 7.0, 8.0])
	var midpoint: Variant = _call(vector, "lerp", [target, 0.5])
	var normalized := vector.normalized()
	var zero := VectorNScript.new(4, [0.0, 0.0, 0.0, 0.0])
	return _report(
		"VectorN lerp and normalized/finite/zero predicates behave like Vector4",
		_components_match_approx(midpoint, [3.0, 4.0, 5.0, 6.0])
		and bool(_call(normalized, "is_normalized"))
		and bool(_call(vector, "is_finite"))
		and bool(_call(zero, "is_zero_approx"))
		and not bool(_call(vector, "is_zero_approx"))
	)


func _test_integer_api_surface() -> bool:
	var vector := VectorNiScript.new(4, [1, -2, 3, -4])
	var required := [
		"abs", "clamp", "clampi", "min", "max", "mini", "maxi",
		"sign", "snapped", "snappedi", "max_axis_index", "min_axis_index"
	]
	return _report("VectorNi exposes the shared Vector4i method surface", _has_methods(vector, required))


func _test_integer_clamping_and_component_extrema() -> bool:
	var vector := VectorNiScript.new(4, [5, -7, 2, -4])
	var other := VectorNiScript.new(4, [3, -2, 4, 0])
	var minimum := VectorNiScript.new(4, [-3, -3, 0, -3])
	var maximum := VectorNiScript.new(4, [3, 3, 3, 3])
	return _report(
		"VectorNi clamp, clampi, min, max, mini, and maxi match Vector4i",
		_components_match(_call(vector, "abs"), [5, 7, 2, 4])
		and _components_match(_call(vector, "clamp", [minimum, maximum]), [3, -3, 2, -3])
		and _components_match(_call(vector, "clampi", [-2, 2]), [2, -2, 2, -2])
		and _components_match(_call(vector, "min", [other]), [3, -7, 2, -4])
		and _components_match(_call(vector, "max", [other]), [5, -2, 4, 0])
		and _components_match(_call(vector, "mini", [2]), [2, -7, 2, -4])
		and _components_match(_call(vector, "maxi", [2]), [5, 2, 2, 2])
	)


func _test_integer_sign_and_snapping() -> bool:
	var vector := VectorNiScript.new(4, [5, -7, 8, -10])
	var step := VectorNiScript.new(4, [2, 3, 4, 5])
	var sign_result: Variant = _call(vector, "sign")
	var snapped_result: Variant = _call(vector, "snapped", [step])
	var snappedi_result: Variant = _call(vector, "snappedi", [2])
	var sign_passed := _components_match(sign_result, [1, -1, 1, -1])
	var snapped_passed := _components_match(snapped_result, [6, -6, 8, -10])
	var snappedi_passed := _components_match(snappedi_result, [6, -8, 8, -10])
	if not sign_passed:
		push_error("VectorNi sign mismatch: %s" % [sign_result.get_components() if sign_result != null else null])
	if not snapped_passed:
		push_error("VectorNi snapped mismatch: %s" % [snapped_result.get_components() if snapped_result != null else null])
	if not snappedi_passed:
		push_error("VectorNi snappedi mismatch: %s" % [snappedi_result.get_components() if snappedi_result != null else null])
	return _report(
		"VectorNi sign, snapped, and snappedi match Vector4i",
		sign_passed and snapped_passed and snappedi_passed
	)


func _test_axis_index_tie_breaking() -> bool:
	var float_tie := VectorNScript.new(4, [7.0, 7.0, 1.0, 1.0])
	var integer_tie := VectorNiScript.new(4, [7, 7, 1, 1])
	return _report(
		"VectorN and VectorNi axis-index tie-breaking matches Vector4/Vector4i",
		_call(float_tie, "max_axis_index") == 0
		and _call(float_tie, "min_axis_index") == 3
		and _call(integer_tie, "max_axis_index") == 0
		and _call(integer_tie, "min_axis_index") == 3
	)


func _has_methods(value: Object, methods: Array) -> bool:
	for method_name in methods:
		if not value.has_method(StringName(method_name)):
			return false
	return true


func _call(value: Object, method_name: String, arguments: Array = []) -> Variant:
	if not value.has_method(StringName(method_name)):
		return null
	return value.callv(method_name, arguments)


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
