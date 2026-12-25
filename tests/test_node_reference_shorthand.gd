extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const Converter := preload("res://addons/gatepp/compiler/node_reference_shorthand_converter.gd")
const ExplicitConverter := preload("res://addons/gatepp/compiler/explicit_converter.gd")
const Diagnostics := preload("res://addons/gatepp/compiler/diagnostics.gd")
const Builder := preload("res://addons/gatepp/compiler/builder.gd")

const TEST_SOURCE := "res://tests/node_reference_shorthand_fixture.gatepp"
const TEST_OUTPUT := "res://gatepp_build/tests/node_reference_shorthand_fixture.gate"


func run() -> int:
	var failures := 0
	failures += int(not _test_inferred_reference())
	failures += int(not _test_explicit_reference())
	failures += int(not _test_nested_path_and_multiple_references())
	failures += int(not _test_ignores_strings_and_comments())
	failures += int(not _test_invalid_arguments())
	failures += int(not _test_diagnostics())
	failures += int(not _test_explicit_file_requires_type())
	failures += int(not _test_builder_pipeline())
	_cleanup()
	if failures == 0:
		print("GATE++ Node Reference Shorthand: all tests passed.")
		return 0
	push_error("GATE++ Node Reference Shorthand: %d test(s) failed." % failures)
	return 1


func _test_inferred_reference() -> bool:
	var result: Dictionary = Converter.convert("$(sprite, Sprite)")
	return _report(
		"two arguments generate an inferred @onready reference",
		bool(result.success) and String(result.output) == "@onready var sprite := $Sprite"
	)


func _test_explicit_reference() -> bool:
	var result: Dictionary = Converter.convert("$(sprite, Sprite, AnimatedSprite2D)")
	return _report(
		"three arguments generate a typed @onready reference",
		bool(result.success) and String(result.output) == "@onready var sprite: AnimatedSprite2D = $Sprite"
	)


func _test_nested_path_and_multiple_references() -> bool:
	var source := "$(sprite, Player/Sprite)\n$(camera, ../Camera, Camera2D)"
	var result: Dictionary = Converter.convert(source)
	var expected := "@onready var sprite := $Player/Sprite\n@onready var camera: Camera2D = $../Camera"
	return _report("supports nested node paths and multiple declarations", bool(result.success) and String(result.output) == expected)


func _test_ignores_strings_and_comments() -> bool:
	var source := "var text = \"$(not_a_variable, Sprite)\" # $(also_ignored, Sprite)\n$(sprite, Sprite)"
	var result: Dictionary = Converter.convert(source)
	var expected := "var text = \"$(not_a_variable, Sprite)\" # $(also_ignored, Sprite)\n@onready var sprite := $Sprite"
	return _report("ignores strings and comments", bool(result.success) and String(result.output) == expected)


func _test_invalid_arguments() -> bool:
	var result: Dictionary = Converter.convert("$(sprite)")
	return _report(
		"rejects invalid argument counts with a line number",
		not bool(result.success) and int(result.line) == 1
	)


func _test_diagnostics() -> bool:
	var results := Diagnostics.of_text("$(sprite)", TEST_SOURCE)
	return _report(
		"diagnostics report malformed shorthand",
		results.size() == 1
		and String(results[0].get("code", "")) == "GATEPP_NODE_REFERENCE_SHORTHAND"
	)


func _test_explicit_file_requires_type() -> bool:
	var inferred: Dictionary = Converter.convert("@explicit\n$(sprite, Sprite)")
	if not bool(inferred.success):
		return _report("@explicit shorthand conversion reaches explicit validation", false)
	var inferred_validation: Dictionary = ExplicitConverter.convert(String(inferred.output))
	var typed: Dictionary = Converter.convert("@explicit\n$(sprite, Sprite, AnimatedSprite2D)")
	if not bool(typed.success):
		return _report("@explicit accepts a shorthand with an explicit node type", false)
	var typed_validation: Dictionary = ExplicitConverter.convert(String(typed.output))
	return _report(
		"requires the third argument under @explicit",
		not bool(inferred_validation.success) and bool(typed_validation.success)
	)


func _test_builder_pipeline() -> bool:
	var file := FileAccess.open(TEST_SOURCE, FileAccess.WRITE)
	if file == null:
		return _report("builder compiles Node Reference Shorthand", false)
	file.store_string("$(sprite, Sprite, AnimatedSprite2D)\n$(camera, Camera)\n")
	file.close()
	var error := Builder.build_file(TEST_SOURCE, "res://", false)
	if error != OK:
		return _report("builder compiles Node Reference Shorthand", false)
	var output := FileAccess.get_file_as_string(TEST_OUTPUT)
	return _report(
		"builder compiles Node Reference Shorthand",
		output.contains("@onready var sprite: AnimatedSprite2D = $Sprite")
		and output.contains("@onready var camera := $Camera")
	)


func _cleanup() -> void:
	for path in [TEST_SOURCE, TEST_OUTPUT, TEST_OUTPUT + ".map"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
