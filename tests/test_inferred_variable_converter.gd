extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/inferred_variable_converter.gd")

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var source := "let health = 100\nfunc update():\n\tlet speed = 150.0"
	var expected := "var health := 100\nfunc update():\n\tvar speed := 150.0"
	var actual := Converter.convert(source)
	if actual == expected:
		print("GATE++ inferred variable declarations: all tests passed.")
		return 0
	else:
		push_error("Expected:\n%s\nActual:\n%s" % [expected, actual])
		return 1