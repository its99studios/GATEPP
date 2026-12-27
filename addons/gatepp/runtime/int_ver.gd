@tool
class_name IntVer
extends GATEPPVersion

## Built-in IntVer system, using the shared GATE++ version runtime.


func _init(value: Variant = null, owner: Object = null) -> void:
	super([GATEPPVersionComponent.new("V")], "V", [], value, "IntVer")
	configure_callbacks(owner)
