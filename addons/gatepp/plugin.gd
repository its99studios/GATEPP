@tool
extends EditorPlugin

const Builder := preload("res://addons/gatepp/compiler/builder.gd")


func _enter_tree() -> void:
	print("GATE++ enabled.")
	_build_project()


func _exit_tree() -> void:
	print("GATE++ disabled.")


func _build_project() -> void:
	var result: Dictionary = Builder.build_all("res://", false)
	var built: PackedStringArray = result.get("built", PackedStringArray())
	var failed: PackedStringArray = result.get("failed", PackedStringArray())

	if failed.is_empty():
		print("GATE++: Built %d source file(s)." % built.size())
		return

	push_error(
		"GATE++: Failed to build %d source file(s):\n%s"
		% [failed.size(), "\n".join(failed)]
	)
