extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/function_specific_constant_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var source := """const PRECISION: float = (
	calculate_physics(): 0.001,
	calculate_distance(): 0.01
) else 0.1

func void calculate_physics():
	print(PRECISION)
	print("PRECISION")
	# PRECISION

func void calculate_distance():
	print(PRECISION)

func void calculate_default():
	print(PRECISION)
"""
	var result: Dictionary = Converter.convert(source)
	if not bool(result.get("success", false)):
		push_error("Function-specific constants failed: %s" % String(result.get("message", "")))
		return 1
		return
	var output := String(result.get("output", ""))
	var expected := """const PRECISION: float = 0.1
const calculate_physicsPRECISION: float = 0.001
const calculate_distancePRECISION: float = 0.01

func void calculate_physics():
	print(calculate_physicsPRECISION)
	print("PRECISION")
	# PRECISION

func void calculate_distance():
	print(calculate_distancePRECISION)

func void calculate_default():
	print(PRECISION)
"""
	if output != expected:
		push_error("Unexpected function-specific constant output.\nExpected:\n%s\nActual:\n%s" % [expected, output])
		return 1
		return
	print("PASS: specializes constants per function and preserves fallback references")

	var multiple_source := """const SCALE: float = (
	move(): 2.0
) else 1.0
const OFFSET: float = (
	move(): 4.0
) else 0.0

func void move():
	print(SCALE + OFFSET)
"""
	var multiple_result: Dictionary = Converter.convert(multiple_source)
	var multiple_output := String(multiple_result.get("output", ""))
	if not bool(multiple_result.get("success", false)) or not multiple_output.contains("print(moveSCALE + moveOFFSET)"):
		push_error("FAIL: multiple specialized constants in one function were not combined.")
		return 1
		return
	print("PASS: supports multiple specialized constants in one function")

	var invalid := Converter.convert("const VALUE = (missing(): 2) else 1")
	if bool(invalid.get("success", false)):
		push_error("FAIL: unknown function target was accepted.")
		return 1
		return
	print("PASS: rejects unknown function targets")
	return 0
