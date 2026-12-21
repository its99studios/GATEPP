@tool
extends EditorContextMenuPlugin

## Adds GATE++ to the FileSystem dock's Create submenu.

var integration: RefCounted = null


func _popup_menu(paths: PackedStringArray) -> void:
	var texture: Texture2D = null
	var theme := EditorInterface.get_editor_theme()
	if theme != null and theme.has_icon(&"GATEPPScript", &"EditorIcons"):
		texture = theme.get_icon(&"GATEPPScript", &"EditorIcons")
	add_context_menu_item("New GATE++ Script...", _on_selected, texture)


func _on_selected(paths: Variant) -> void:
	var target := "res://"
	var selected: Array = paths if paths is Array else Array(paths as PackedStringArray)
	if not selected.is_empty():
		var first := String(selected[0])
		target = first if first.ends_with("/") else first.get_base_dir()
	if integration != null:
		integration.open_new(target)
