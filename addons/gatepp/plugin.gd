@tool
extends EditorPlugin


func _enter_tree() -> void:
	print("GATE++ enabled.")


func _exit_tree() -> void:
	print("GATE++ disabled.")
