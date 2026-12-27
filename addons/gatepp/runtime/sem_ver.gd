@tool
class_name SemVer
extends GATEPPVersion

## Built-in SemVer system, using the shared GATE++ version runtime.


func _init(value: Variant = null, owner: Object = null) -> void:
	super([GATEPPVersionComponent.new("M"), GATEPPVersionComponent.new("m"), GATEPPVersionComponent.new("p")], "M.m.p", [], value, "SemVer")
	configure_callbacks(owner)
