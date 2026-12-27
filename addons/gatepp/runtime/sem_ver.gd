@tool
class_name SemVer
extends GATEPPVersion

## Built-in SemVer system, using the shared GATE++ version runtime.

static var _SCHEMA: Array = []


static func _get_schema() -> Array:
	if _SCHEMA.is_empty():
		_SCHEMA = [GATEPPVersionComponent.new("M"), GATEPPVersionComponent.new("m"), GATEPPVersionComponent.new("p")]
	return _SCHEMA


func _init(value: Variant = null, owner: Object = null) -> void:
	super(_get_schema(), "M.m.p", [], value, "SemVer")
	configure_callbacks(owner)
