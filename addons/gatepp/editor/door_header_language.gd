@tool
extends "res://addons/gatepp/editor/source_language.gd"

## Editor language identity and validation for .door header files.

const DoorHeaderProcessor := preload("res://addons/gatepp/compiler/door_header_processor.gd")

func _get_name() -> String:
	return "GATE++ Door Header"


func _get_type() -> String:
	return "GATEDoorHeader"


func _get_extension() -> String:
	return "door"


func _get_recognized_extensions() -> PackedStringArray:
	return PackedStringArray(["door"])


func _is_using_templates() -> bool:
	return false


func _validate(script: String, path: String, _validate_functions: bool,
		validate_errors: bool, _validate_warnings: bool,
		_validate_safe_lines: bool) -> Dictionary:
	var errors: Array[Dictionary] = []
	if validate_errors:
		var overlays: Dictionary = {}
		overlays[path] = script
		var result: Dictionary = DoorHeaderProcessor.expand(script, path, overlays)
		if not bool(result.get("success", false)):
			errors.append({
				"source": "gatepp",
				"path": String(result.get("source", path)),
				"line": int(result.get("line", 1)),
				"column": 1,
				"severity": 1,
				"code": "GATEPP_DOOR_HEADER",
				"message": String(result.get("message", "Door Header validation failed."))
			})

	return {
		"valid": errors.is_empty(),
		"errors": errors,
		"warnings": [],
		"functions": PackedStringArray(),
		"safe_lines": PackedInt32Array(),
	}
