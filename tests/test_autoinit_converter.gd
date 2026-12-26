extends RefCounted

const AutoinitConverter := preload("res://addons/gatepp/compiler/autoinit_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_generates_constructor())
	failures += int(not _test_constructor_follows_extends())
	failures += int(not _test_rejects_annotation_before_extends())
	failures += int(not _test_rejects_missing_variable())
	failures += int(not _test_rejects_existing_init())
	failures += int(not _test_rejects_invalid_annotation())
	failures += int(not _test_supports_nested_types())
	failures += int(not _test_unannotated_source_unchanged())

	if failures == 0:
		print("GATE++ automatic init generation: all tests passed.")
		return 0
	else:
		push_error("GATE++ automatic init generation: %d test(s) failed." % failures)
		return 1


func _test_generates_constructor() -> bool:
	var source := "extends CharacterBody2D\n@autoinit(health: int, speed: float)\n\nvar health: int\nvar speed: float"
	var result: Dictionary = AutoinitConverter.convert(source)
	var expected := "extends CharacterBody2D\n\nfunc _init(health: int, speed: float):\n\tself.health = health\n\tself.speed = speed\n\nvar health: int\nvar speed: float"
	return _report("generates _init() and assignments", bool(result.success) and String(result.output) == expected)


func _test_constructor_follows_extends() -> bool:
	var source := "extends Node\n@autoinit(value: int)\nvar value: int"
	var result: Dictionary = AutoinitConverter.convert(source)
	var output := String(result.get("output", ""))
	return _report("places generated constructor after extends", bool(result.success) and output.begins_with("extends Node\n\nfunc _init"))



func _test_rejects_annotation_before_extends() -> bool:
	var result: Dictionary = AutoinitConverter.convert("@autoinit(value: int)\nextends Node\nvar value: int")
	return _report(
		"rejects @autoinit before extends",
		not bool(result.success) and String(result.message).contains("after")
	)

func _test_rejects_missing_variable() -> bool:
	var result: Dictionary = AutoinitConverter.convert("extends Node\n@autoinit(health: int)\nvar speed: float")
	return _report("rejects undeclared variables", not bool(result.success) and String(result.message).contains("health"))


func _test_rejects_existing_init() -> bool:
	var source := "extends Node\n@autoinit(health: int)\nvar health: int\nfunc _init():\n\tpass"
	var result: Dictionary = AutoinitConverter.convert(source)
	return _report("rejects an existing _init()", not bool(result.success) and String(result.message).contains("_init"))


func _test_rejects_invalid_annotation() -> bool:
	var result: Dictionary = AutoinitConverter.convert("extends Node\n@autoinit(health)\nvar health: int")
	return _report("rejects malformed annotation parameters", not bool(result.success))


func _test_supports_nested_types() -> bool:
	var source := "extends Node\n@autoinit(items: Array[Dictionary])\nvar items: Array[Dictionary]"
	var result: Dictionary = AutoinitConverter.convert(source)
	return _report("supports nested parameter types", bool(result.success) and String(result.output).contains("func _init(items: Array[Dictionary]):"))


func _test_unannotated_source_unchanged() -> bool:
	var source := "extends Node\nvar value = 10"
	var result: Dictionary = AutoinitConverter.convert(source)
	return _report("leaves files without @autoinit unchanged", bool(result.success) and String(result.output) == source)


func _report(test_name: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", test_name)
	else:
		push_error("FAIL: %s" % test_name)
	return passed
