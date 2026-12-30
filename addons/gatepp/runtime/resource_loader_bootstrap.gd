extends Node

## Registers the .gatepp ResourceFormatLoader in exported game/runtime processes.

const Loader := preload("res://addons/gatepp/runtime/resource_loader.gd")

var _loader: ResourceFormatLoader


func _enter_tree() -> void:
	_loader = Loader.new()
	ResourceLoader.add_resource_format_loader(_loader, true)


func _exit_tree() -> void:
	if _loader != null:
		ResourceLoader.remove_resource_format_loader(_loader)
		_loader = null
