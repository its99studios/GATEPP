extends SceneTree

const Builder := preload("res://addons/gatepp/compiler/builder.gd")


func _initialize() -> void:
	print("Builder script preload passed: ", Builder)
	quit(0)
