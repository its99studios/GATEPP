@tool
class_name GATEPPVectorBase
extends RefCounted

## Shared runtime foundation for arbitrary-dimensional GATE++ vectors.
## Concrete subclasses define component coercion and result construction.

var _components: Array = []
var _dimension := 0


func _initialize_components(dimension: int, values: Array, integer_components: bool) -> bool:
	var maximum := int(ProjectSettings.get_setting(
		"gatepp/vectors/max_dimensions",
		128
	))
	if dimension < 1 or dimension > maximum:
		push_error(
			"GATE++: Vector dimension must be between 1 and %d; received %d."
			% [maximum, dimension]
		)
		return false
	if values.size() != dimension:
		push_error(
			"GATE++: Vector dimension is %d, but %d components were supplied."
			% [dimension, values.size()]
		)
		return false
	_components.clear()
	_components.resize(dimension)
	for index in range(dimension):
		var value: Variant = values[index]
		if integer_components:
			if not (value is int or value is float):
				push_error("GATE++: VectorNi components must be numeric.")
				_components.clear()
				return false
			_components[index] = _coerce_component(int(value))
		else:
			if not (value is int or value is float):
				push_error("GATE++: VectorN components must be numeric.")
				_components.clear()
				return false
			_components[index] = float(value)
	_dimension = dimension
	return true


func _get(property: StringName) -> Variant:
	var key := String(property)
	match key:
		"x":
			return _components[0] if _dimension >= 1 else null
		"y":
			return _components[1] if _dimension >= 2 else null
		"z":
			return _components[2] if _dimension >= 3 else null
		"w":
			return _components[3] if _dimension >= 4 else null
		"dimension":
			return _dimension
		_:
			if key.is_valid_int():
				var index := key.to_int()
				if index >= 0 and index < _dimension:
					return _components[index]
				push_error(
					"GATE++: Vector component index %d is outside dimension %d."
					% [index, _dimension]
				)
	return null


func _set(property: StringName, value: Variant) -> bool:
	var key := String(property)
	var index := -1
	match key:
		"x":
			index = 0
		"y":
			index = 1
		"z":
			index = 2
		"w":
			index = 3
		_:
			if key.is_valid_int():
				index = key.to_int()
	if index < 0 or index >= _dimension:
		push_error(
			"GATE++: Vector component index %d is outside dimension %d."
			% [index, _dimension]
		)
		return false
	if not (value is int or value is float):
		return false
	_components[index] = _coerce_component(value)
	return true


func get_component(index: int) -> Variant:
	if not _validate_index(index):
		return null
	return _components[index]


func set_component(index: int, value: Variant) -> bool:
	if not _validate_index(index):
		return false
	if not (value is int or value is float):
		push_error("GATE++: Vector components must be numeric.")
		return false
	_components[index] = _coerce_component(value)
	return true


func get_dimension() -> int:
	return _dimension


func to_vector_n() -> GATEPPVectorBase:
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		values[index] = float(_components[index])
	return load("res://addons/gatepp/runtime/vector_n.gd").new(_dimension, values)


func to_vector_ni() -> GATEPPVectorBase:
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		values[index] = int(_components[index])
	return load("res://addons/gatepp/runtime/vector_ni.gd").new(_dimension, values)


func add(other: GATEPPVectorBase) -> GATEPPVectorBase:
	return _binary_operation(other, "add")


func subtract(other: GATEPPVectorBase) -> GATEPPVectorBase:
	return _binary_operation(other, "sub")


func multiply(other: Variant) -> GATEPPVectorBase:
	return _binary_operation(other, "mul")


func divide(other: Variant) -> GATEPPVectorBase:
	return _binary_operation(other, "div")


func get_components() -> Array:
	return _components.duplicate()


func duplicate_vector() -> GATEPPVectorBase:
	return _create_vector(_components.duplicate())


func dot(other: GATEPPVectorBase) -> Variant:
	if not _validate_other(other):
		return 0
	var result: Variant = 0.0 if not _is_integer_vector() or not other._is_integer_vector() else 0
	for index in range(_dimension):
		result += _components[index] * other._components[index]
	return result


func length_squared() -> Variant:
	var result: Variant = 0.0 if not _is_integer_vector() else 0
	for value in _components:
		result += value * value
	return result


func length() -> float:
	return sqrt(float(length_squared()))


func distance_squared_to(other: GATEPPVectorBase) -> Variant:
	if not _validate_other(other):
		return 0
	var result: Variant = 0.0 if not _is_integer_vector() or not other._is_integer_vector() else 0
	for index in range(_dimension):
		var difference: Variant = _components[index] - other._components[index]
		result += difference * difference
	return result


func distance_to(other: GATEPPVectorBase) -> float:
	return sqrt(float(distance_squared_to(other)))


func normalized() -> GATEPPVectorBase:
	var magnitude := length()
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		values[index] = 0.0 if is_zero_approx(magnitude) else float(_components[index]) / magnitude
	return load("res://addons/gatepp/runtime/vector_n.gd").new(_dimension, values)


func direction_to(other: GATEPPVectorBase) -> GATEPPVectorBase:
	if not _validate_other(other):
		return load("res://addons/gatepp/runtime/vector_n.gd").new()
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		values[index] = float(other._components[index] - _components[index])
	return load("res://addons/gatepp/runtime/vector_n.gd").new(_dimension, values).normalized()


func abs_vector() -> GATEPPVectorBase:
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		values[index] = abs(_components[index])
	return _create_vector(values)


func compare(other: GATEPPVectorBase) -> int:
	if not _validate_other(other):
		return 0
	for index in range(_dimension):
		if _components[index] < other._components[index]:
			return -1
		if _components[index] > other._components[index]:
			return 1
	return 0


func is_equal_to(other: GATEPPVectorBase) -> bool:
	return compare(other) == 0


func is_not_equal_to(other: GATEPPVectorBase) -> bool:
	return not is_equal_to(other)


func negated() -> GATEPPVectorBase:
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		values[index] = -_components[index]
	return _create_vector(values)


func is_less_than(other: GATEPPVectorBase) -> bool:
	return compare(other) < 0


func is_less_than_or_equal(other: GATEPPVectorBase) -> bool:
	return compare(other) <= 0


func is_greater_than(other: GATEPPVectorBase) -> bool:
	return compare(other) > 0


func is_greater_than_or_equal(other: GATEPPVectorBase) -> bool:
	return compare(other) >= 0


func remainder(other: Variant) -> GATEPPVectorBase:
	if not _is_integer_vector():
		push_error("GATE++: Remainder is only supported by VectorNi.")
		return _create_vector(_components.duplicate())
	var other_vector: Variant = null
	if other is GATEPPVectorBase:
		other_vector = other
	var values: Array = []
	values.resize(_dimension)
	if other_vector != null:
		if not _validate_other(other_vector):
			return _create_vector(_components.duplicate())
		for index in range(_dimension):
			var divisor := int(other_vector._components[index])
			if divisor == 0:
				push_error("GATE++: Cannot calculate vector remainder by zero.")
				return _create_vector(_components.duplicate())
			values[index] = int(_components[index]) % divisor
	elif other is int:
		if other == 0:
			push_error("GATE++: Cannot calculate vector remainder by zero.")
			return _create_vector(_components.duplicate())
		for index in range(_dimension):
			values[index] = int(_components[index]) % int(other)
	else:
		push_error("GATE++: VectorNi remainder requires an integer or VectorNi.")
		return _create_vector(_components.duplicate())
	return _create_vector(values)


func is_equal_approx(other: GATEPPVectorBase) -> bool:
	if other == null or _dimension != other._dimension:
		return false
	for index in range(_dimension):
		if not is_equal_approx(float(_components[index]), float(other._components[index])):
			return false
	return true


func min_vector(other: GATEPPVectorBase) -> GATEPPVectorBase:
	return _componentwise(other, "min")


func max_vector(other: GATEPPVectorBase) -> GATEPPVectorBase:
	return _componentwise(other, "max")


func clamp_vector(minimum: GATEPPVectorBase, maximum: GATEPPVectorBase) -> GATEPPVectorBase:
	if not _validate_other(minimum) or not _validate_other(maximum):
		return _create_vector(_components.duplicate())
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		values[index] = clamp(_components[index], minimum._components[index], maximum._components[index])
	return _create_vector(values)


func _componentwise(other: GATEPPVectorBase, operation: String) -> GATEPPVectorBase:
	if not _validate_other(other):
		return _create_vector(_components.duplicate())
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		if operation == "min":
			values[index] = min(_components[index], other._components[index])
		else:
			values[index] = max(_components[index], other._components[index])
	return _create_vector(values)


func abs() -> GATEPPVectorBase:
	return abs_vector()


func ceil() -> GATEPPVectorBase:
	return _map_components(func(value: Variant) -> Variant: return ceil(float(value)))


func floor() -> GATEPPVectorBase:
	return _map_components(func(value: Variant) -> Variant: return floor(float(value)))


func round() -> GATEPPVectorBase:
	return _map_components(func(value: Variant) -> Variant: return round(float(value)))


func sign() -> GATEPPVectorBase:
	return _map_components(func(value: Variant) -> Variant: return sign(value))


func clamp(minimum: GATEPPVectorBase, maximum: GATEPPVectorBase) -> GATEPPVectorBase:
	return clamp_vector(minimum, maximum)


func clampf(minimum: float, maximum: float) -> GATEPPVectorBase:
	return _map_components(func(value: Variant) -> Variant: return clampf(float(value), minimum, maximum))


func clampi(minimum: int, maximum: int) -> GATEPPVectorBase:
	return _map_components(func(value: Variant) -> Variant: return clampi(int(value), minimum, maximum))


func min(other: GATEPPVectorBase) -> GATEPPVectorBase:
	return min_vector(other)


func max(other: GATEPPVectorBase) -> GATEPPVectorBase:
	return max_vector(other)


func minf(value: float) -> GATEPPVectorBase:
	return _map_components(func(component: Variant) -> Variant: return minf(float(component), value))


func maxf(value: float) -> GATEPPVectorBase:
	return _map_components(func(component: Variant) -> Variant: return maxf(float(component), value))


func mini(value: int) -> GATEPPVectorBase:
	return _map_components(func(component: Variant) -> Variant: return mini(int(component), value))


func maxi(value: int) -> GATEPPVectorBase:
	return _map_components(func(component: Variant) -> Variant: return maxi(int(component), value))


func snapped(step: GATEPPVectorBase) -> GATEPPVectorBase:
	if not _validate_other(step):
		return _create_vector(_components.duplicate())
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		var amount: float = float(step._components[index])
		if is_zero_approx(amount):
			values[index] = _components[index]
		else:
			values[index] = _snap_component(_components[index], amount)
	return _create_vector(values)


func snappedf(step: float) -> GATEPPVectorBase:
	return _map_components(func(value: Variant) -> Variant:
		return value if is_zero_approx(step) else _snap_component(value, step)
	)


func snappedi(step: int) -> GATEPPVectorBase:
	return _map_components(func(value: Variant) -> Variant:
		return value if step == 0 else _snap_component(value, float(step))
	)


func posmod(modulus: float) -> GATEPPVectorBase:
	return _map_components(func(value: Variant) -> Variant: return fposmod(float(value), modulus))


func posmodv(moduli: GATEPPVectorBase) -> GATEPPVectorBase:
	if not _validate_other(moduli):
		return _create_vector(_components.duplicate())
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		values[index] = fposmod(float(_components[index]), float(moduli._components[index]))
	return _create_vector(values)


func inverse() -> GATEPPVectorBase:
	return _map_components(func(value: Variant) -> Variant: return 1.0 / float(value))


func is_finite() -> bool:
	for value in _components:
		if not is_finite(float(value)):
			return false
	return true


func is_normalized() -> bool:
	return is_equal_approx(length(), 1.0)


func is_zero_approx() -> bool:
	for value in _components:
		if not is_zero_approx(float(value)):
			return false
	return true


func is_zero() -> bool:
	for value in _components:
		if value != 0:
			return false
	return true


func lerp(to: GATEPPVectorBase, weight: float) -> GATEPPVectorBase:
	if not _validate_other(to):
		return _create_vector(_components.duplicate())
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		values[index] = lerp(float(_components[index]), float(to._components[index]), weight)
	return load("res://addons/gatepp/runtime/vector_n.gd").new(_dimension, values)


func max_axis_index() -> int:
	if _dimension == 0:
		return -1
	var best := 0
	for index in range(1, _dimension):
		if _components[index] > _components[best]:
			best = index
	return best


func min_axis_index() -> int:
	if _dimension == 0:
		return -1
	var best := 0
	for index in range(1, _dimension):
		if _components[index] <= _components[best]:
			best = index
	return best


func _map_components(operation: Callable) -> GATEPPVectorBase:
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		values[index] = operation.call(_components[index])
	return _create_vector(values)


func _snap_component(value: Variant, step: float) -> Variant:
	if _is_integer_vector():
		return int(round(float(value) / step) * step)
	return Vector4(float(value), 0.0, 0.0, 0.0).snappedf(step).x


func _add(other: Variant) -> Variant:
	return _binary_operation(other, "add")


func _sub(other: Variant) -> Variant:
	return _binary_operation(other, "sub")


func _mul(other: Variant) -> Variant:
	return _binary_operation(other, "mul")


func _div(other: Variant) -> Variant:
	return _binary_operation(other, "div")


func _neg() -> Variant:
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		values[index] = -_components[index]
	return _create_vector(values)


func _binary_operation(other: Variant, operation: String) -> Variant:
	var other_vector: Variant = null
	if other is GATEPPVectorBase:
		other_vector = other
	if other_vector != null:
		if not _validate_other(other_vector):
			return null
		var result_is_float: bool = not _is_integer_vector() or not other_vector._is_integer_vector()
		var values: Array = []
		values.resize(_dimension)
		for index in range(_dimension):
			values[index] = _calculate(_components[index], other_vector._components[index], operation)
		return _create_result(values, result_is_float)
	if not (other is int or other is float):
		return null
	var scalar_is_float := other is float
	var scalar_result_is_float := not _is_integer_vector() or scalar_is_float or operation == "div" and scalar_is_float
	var values: Array = []
	values.resize(_dimension)
	for index in range(_dimension):
		values[index] = _calculate(_components[index], other, operation)
	return _create_result(values, scalar_result_is_float)


func _calculate(left: Variant, right: Variant, operation: String) -> Variant:
	match operation:
		"add":
			return left + right
		"sub":
			return left - right
		"mul":
			return left * right
		"div":
			if right == 0:
				push_error("GATE++: Cannot divide a vector by zero.")
				return 0.0 if not _is_integer_vector() else 0
			if _is_integer_vector() and right is int:
				return int(left) / int(right)
			return float(left) / float(right)
	return 0


func _create_result(values: Array, as_float: bool) -> GATEPPVectorBase:
	if as_float:
		return load("res://addons/gatepp/runtime/vector_n.gd").new(_dimension, values)
	return load("res://addons/gatepp/runtime/vector_ni.gd").new(_dimension, values)


func _validate_other(other: GATEPPVectorBase) -> bool:
	if other == null:
		push_error("GATE++: Vector operation requires another VectorN or VectorNi.")
		return false
	if _is_integer_vector() != other._is_integer_vector():
		push_error("GATE++: VectorN and VectorNi cannot be used in the same vector operation; convert explicitly.")
		return false
	if _dimension != other._dimension:
		push_error(
			"GATE++: Vector dimension mismatch (%d and %d)."
			% [_dimension, other._dimension]
		)
		return false
	return true


func _validate_index(index: int) -> bool:
	if index < 0 or index >= _dimension:
		push_error(
			"GATE++: Vector component index %d is outside dimension %d."
			% [index, _dimension]
		)
		return false
	return true


func _coerce_component(value: Variant) -> Variant:
	if _is_integer_vector():
		var wrapped := int(value) & 0xFFFFFFFF
		return wrapped - 0x100000000 if wrapped >= 0x80000000 else wrapped
	return value


func _is_integer_vector() -> bool:
	return false


func _create_vector(values: Array) -> GATEPPVectorBase:
	return load("res://addons/gatepp/runtime/vector_n.gd").new(_dimension, values)


func _to_string() -> String:
	var values := PackedStringArray()
	for value in _components:
		values.append(str(value))
	return "Vector(%d: %s)" % [_dimension, ", ".join(values)]
