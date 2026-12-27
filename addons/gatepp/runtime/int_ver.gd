@tool
class_name IntVer
extends GATEPPVersion

## Built-in IntVer system, using the shared GATE++ version runtime.

static var _SCHEMA: Array = []


static func _get_schema() -> Array:
	if _SCHEMA.is_empty():
		_SCHEMA = [GATEPPVersionComponent.new("V")]
	return _SCHEMA


func _init(value: Variant = null, owner: Object = null) -> void:
	super(_get_schema(), "V", [], value, "IntVer")
	configure_callbacks(owner)
