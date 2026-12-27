@tool
class_name DropVer
extends GATEPPVersion

## Built-in DropVer system, using the shared GATE++ version runtime.


func _init(value: Variant = null, owner: Object = null) -> void:
	super([GATEPPVersionComponent.new("y"), GATEPPVersionComponent.new("d"), GATEPPVersionComponent.new("p")], "y.d.p", [], value, "DropVer")
	configure_callbacks(owner)
