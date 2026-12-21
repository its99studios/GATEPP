@tool
class_name BigInt
extends RefCounted

## Signed arbitrary-precision integer.
##
## GATE++ rewrites arithmetic expressions to these static operations because
## GDScript does not support custom operator overloading.

var _sign: int = 0
var _digits: String = "0"


func _init(value: Variant = 0) -> void:
	if value is Object and value.get_script() == get_script():
		_sign = value._sign
		_digits = value._digits
		return

	if not (value is int or value is String):
		push_error("BigInt: expected an int or decimal String.")
		return

	_parse_decimal(str(value))


static func from_string(value: String) -> Variant:
	return _new(value)


static func add(left: Variant, right: Variant) -> Variant:
	var a := _coerce(left)
	var b := _coerce(right)
	if a._sign == 0:
		return _new(b)
	if b._sign == 0:
		return _new(a)

	if a._sign == b._sign:
		return _from_parts(a._sign, _add_abs(a._digits, b._digits))

	var comparison := _compare_abs(a._digits, b._digits)
	if comparison == 0:
		return _new()
	if comparison > 0:
		return _from_parts(a._sign, _subtract_abs(a._digits, b._digits))
	return _from_parts(b._sign, _subtract_abs(b._digits, a._digits))


static func subtract(left: Variant, right: Variant) -> Variant:
	var b := _coerce(right)
	b._sign = -b._sign
	return add(left, b)


static func multiply(left: Variant, right: Variant) -> Variant:
	var a := _coerce(left)
	var b := _coerce(right)
	if a._sign == 0 or b._sign == 0:
		return _new()
	return _from_parts(a._sign * b._sign, _multiply_abs(a._digits, b._digits))


static func divide(left: Variant, right: Variant) -> Variant:
	var a := _coerce(left)
	var b := _coerce(right)
	assert(b._sign != 0, "BigInt division by zero.")
	if a._sign == 0:
		return _new()
	var quotient := _divide_abs(a._digits, b._digits).get("quotient", "0")
	return _from_parts(a._sign * b._sign, String(quotient))


static func modulo(left: Variant, right: Variant) -> Variant:
	var a := _coerce(left)
	var b := _coerce(right)
	assert(b._sign != 0, "BigInt modulo by zero.")
	if a._sign == 0:
		return _new()
	var division := _divide_abs(a._digits, b._digits)
	return _from_parts(a._sign, String(division.get("remainder", "0")))


static func compare(left: Variant, right: Variant) -> int:
	var a := _coerce(left)
	var b := _coerce(right)
	if a._sign != b._sign:
		return 1 if a._sign > b._sign else -1
	if a._sign == 0:
		return 0
	return _compare_abs(a._digits, b._digits) * a._sign


static func equals(left: Variant, right: Variant) -> bool:
	return compare(left, right) == 0


static func negate(value: Variant) -> Variant:
	var result := _new(_coerce(value))
	result._sign = -result._sign
	return result


static func positive(value: Variant) -> Variant:
	return _new(_coerce(value))


func is_zero() -> bool:
	return _sign == 0


func to_int() -> int:
	var maximum := "9223372036854775807"
	var minimum_magnitude := "9223372036854775808"
	if _sign > 0:
		assert(_compare_abs(_digits, maximum) <= 0,
			"BigInt value is outside the signed 64-bit int range.")
	elif _sign < 0:
		assert(_compare_abs(_digits, minimum_magnitude) <= 0,
			"BigInt value is outside the signed 64-bit int range.")
	return int(as_string())


func as_string() -> String:
	if _sign < 0:
		return "-" + _digits
	return _digits


func _to_string() -> String:
	# Object's built-in to_string() dispatches to this method. Do not call
	# Object.to_string() from here or it will recurse indefinitely.
	return ("-" if _sign < 0 else "") + _digits


func _parse_decimal(value: String) -> void:
	var text := value.strip_edges().replace("_", "")
	if text.is_empty():
		push_error("BigInt: an integer cannot be empty.")
		return

	var sign := 1
	if text.begins_with("-"):
		sign = -1
		text = text.substr(1)
	elif text.begins_with("+"):
		text = text.substr(1)

	if text.is_empty():
		push_error("BigInt: expected decimal digits.")
		return

	for index in text.length():
		var digit := text.unicode_at(index)
		if digit < 48 or digit > 57:
			push_error("BigInt: invalid decimal integer '%s'." % value)
			return

	_digits = _strip_zeroes(text)
	_sign = 0 if _digits == "0" else sign


static func _new(value: Variant = 0) -> Variant:
	# Keep self-instantiation outside this script. Loading and instantiating the
	# currently executing script from one of its own static methods can recurse.
	return load("res://addons/gatepp/runtime/big_int_factory.gd").create(value)


static func _coerce(value: Variant) -> Variant:
	return _new(value)


static func _from_parts(sign: int, digits: String) -> Variant:
	var result := _new()
	result._digits = _strip_zeroes(digits)
	result._sign = 0 if result._digits == "0" else (1 if sign > 0 else -1)
	return result


static func _strip_zeroes(value: String) -> String:
	var index := 0
	while index < value.length() and value.unicode_at(index) == 48:
		index += 1
	if index == value.length():
		return "0"
	return value.substr(index)


static func _compare_abs(left: String, right: String) -> int:
	if left.length() != right.length():
		return 1 if left.length() > right.length() else -1
	if left == right:
		return 0
	return 1 if left > right else -1


static func _add_abs(left: String, right: String) -> String:
	var i := left.length() - 1
	var j := right.length() - 1
	var carry := 0
	var output := ""
	while i >= 0 or j >= 0 or carry > 0:
		var a := left.unicode_at(i) - 48 if i >= 0 else 0
		var b := right.unicode_at(j) - 48 if j >= 0 else 0
		var total := a + b + carry
		output = str(total % 10) + output
		carry = floori(float(total) / 10.0)
		i -= 1
		j -= 1
	return output


## Subtracts right from left. The caller guarantees left >= right >= 0.
static func _subtract_abs(left: String, right: String) -> String:
	var i := left.length() - 1
	var j := right.length() - 1
	var borrow := 0
	var output := ""
	while i >= 0:
		var a := left.unicode_at(i) - 48 - borrow
		var b := right.unicode_at(j) - 48 if j >= 0 else 0
		if a < b:
			a += 10
			borrow = 1
		else:
			borrow = 0
		output = str(a - b) + output
		i -= 1
		j -= 1
	return _strip_zeroes(output)


static func _multiply_abs(left: String, right: String) -> String:
	var a_length := left.length()
	var b_length := right.length()
	var digits: Array[int] = []
	digits.resize(a_length + b_length)
	digits.fill(0)

	for i in range(a_length - 1, -1, -1):
		var carry := 0
		var a := left.unicode_at(i) - 48
		for j in range(b_length - 1, -1, -1):
			var position := i + j + 1
			var b := right.unicode_at(j) - 48
			var total: int = digits[position] + a * b + carry
			digits[position] = total % 10
			carry = floori(float(total) / 10.0)
		digits[i] += carry

	var output := ""
	for digit in digits:
		output += str(digit)
	return _strip_zeroes(output)


## Long division. Quotient truncates toward zero; remainder keeps the dividend's sign.
static func _divide_abs(dividend: String, divisor: String) -> Dictionary:
	var quotient := ""
	var remainder := "0"
	for index in dividend.length():
		remainder = _strip_zeroes(remainder + dividend[index])
		var digit := 0
		while _compare_abs(remainder, divisor) >= 0:
			remainder = _subtract_abs(remainder, divisor)
			digit += 1
		quotient += str(digit)
	return {
		"quotient": _strip_zeroes(quotient),
		"remainder": _strip_zeroes(remainder)
	}
