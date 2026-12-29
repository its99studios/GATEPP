extends Node

## Registers the .gatepp ResourceFormatLoader in exported game/runtime processes.

const Loader := preload("res://addons/gatepp/runtime/resource_loader.gd")

var _loader: ResourceFormatLoader


func _enter_tree() -> void:
	print("[GATE++ Runtime Loader] BOOTSTRAP ENTER | scene_tree=%s | editor=%s" % [
		str(is_inside_tree()),
		str(Engine.is_editor_hint())
	])
	_loader = Loader.new()
	print("[GATE++ Runtime Loader] LOADER INSTANCE | valid=%s | class=%s" % [
		str(_loader != null),
		_loader.get_class() if _loader != null else "<null>"
	])
	ResourceLoader.add_resource_format_loader(_loader, true)
	print("[GATE++ Runtime Loader] REGISTER CALL COMPLETE | loader=%s" % str(_loader))


func _exit_tree() -> void:
	print("[GATE++ Runtime Loader] BOOTSTRAP EXIT")
	if _loader != null:
		ResourceLoader.remove_resource_format_loader(_loader)
		print("[GATE++ Runtime Loader] UNREGISTERED")
		_loader = null
