extends SceneTree

## A small probe of the public GDScript validation API.
##
## Script.reload() runs Godot's GDScript parser, analyzer, and compiler. It
## returns an Error code, while detailed parser/analyzer messages are emitted
## through Godot's error reporting rather than returned as structured data.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _test_accepts_valid_source())
	failures += int(not _test_rejects_invalid_source())

	if failures == 0:
		print("Godot GDScript validation probe: all tests passed.")
		quit(0)
	else:
		push_error("Godot GDScript validation probe: %d test(s) failed." % failures)
		quit(1)


func _test_accepts_valid_source() -> bool:
	var script := GDScript.new()
	script.source_code = (
		"extends RefCounted\n"
		+ "func get_value() -> int:\n"
		+ "\treturn 42\n"
	)
	var error := script.reload()
	return _report("Godot accepts valid generated-style GDScript", error == OK)


func _test_rejects_invalid_source() -> bool:
	var script := GDScript.new()
	script.source_code = (
		"extends RefCounted\n"
		+ "var value: int = \"not an integer\"\n"
	)
	var error := script.reload()
	print("INVALID SCRIPT RELOAD ERROR: ", error, " (", error_string(error), ")")
	return _report(
		"Godot rejects GDScript with an invalid typed assignment",
		error != OK
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
