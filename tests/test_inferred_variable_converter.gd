extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/inferred_variable_converter.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var source := "let health = 100\nfunc update():\n\tlet speed = 150.0"
	var expected := "var health := 100\nfunc update():\n\tvar speed := 150.0"
	var actual := Converter.convert(source)
	if actual == expected:
		print("GATE++ inferred variable declarations: all tests passed.")
		return 0
	else:
		push_error("Expected:\n%s\nActual:\n%s" % [expected, actual])
		return 1