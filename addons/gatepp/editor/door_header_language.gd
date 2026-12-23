@tool
extends "res://addons/gatepp/editor/source_language.gd"

## Editor language identity for .door header files.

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
