extends SceneTree

const Registry := preload("res://addons/gatepp/runtime/registry.gd")


func _initialize() -> void:
	print("Registry script preload passed: ", Registry)
	quit(0)
