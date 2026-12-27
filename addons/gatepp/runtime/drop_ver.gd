@tool
class_name DropVer
extends "res://addons/gatepp/runtime/version.gd"

const ComponentScript := preload("res://addons/gatepp/runtime/version_component.gd")

## Built-in DropVer system, using the shared GATE++ version runtime.

static var _SCHEMA: Array = []


static func _get_schema() -> Array:
	if _SCHEMA.is_empty():
		_SCHEMA = [ComponentScript.new("y"), ComponentScript.new("d"), ComponentScript.new("p")]
	return _SCHEMA


func _init(value: Variant = null, owner: Object = null) -> void:
	super(_get_schema(), "y.d.p", [], value, "DropVer")
	configure_callbacks(owner)
