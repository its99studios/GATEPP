@tool
class_name SemVer
extends "res://addons/gatepp/runtime/version.gd"

const VersionComponentScript := preload("res://addons/gatepp/runtime/version_component.gd")

## Built-in SemVer system, using the shared GATE++ version runtime.

static var _SCHEMA: Array = []


static func _get_schema() -> Array:
	if _SCHEMA.is_empty():
		_SCHEMA = [VersionComponentScript.new("M"), GATEPPVersionComponent.new("m"), GATEPPVersionComponent.new("p")]
	return _SCHEMA


func _init(value: Variant = null, owner: Object = null) -> void:
	super(_get_schema(), "M.m.p", [], value, "SemVer")
	configure_callbacks(owner)
