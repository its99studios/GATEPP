extends SceneTree

const Loader := preload("res://addons/gatepp/runtime/resource_loader.gd")


func _initialize() -> void:
	print("Loader script preload passed: ", Loader)
	quit(0)
