@tool
extends EditorContextMenuPlugin

## Adds GATE++ source and Door Header creation to the FileSystem dock.

var integration: RefCounted = null
var _door_dialog: EditorFileDialog


func _popup_menu(paths: PackedStringArray) -> void:
	var texture: Texture2D = null
	var theme := EditorInterface.get_editor_theme()
	if theme != null and theme.has_icon(&"GATEDoorHeader", &"EditorIcons"):
		texture = theme.get_icon(&"GATEDoorHeader", &"EditorIcons")
	add_context_menu_item("New GATE++ Script...", _on_selected, texture)
	add_context_menu_item("New GATE++ Door Header...", _on_door_selected, texture)


func _target_directory(paths: Variant) -> String:
	var target := "res://"
	var selected: Array = paths if paths is Array else Array(paths as PackedStringArray)
	if not selected.is_empty():
		var first := String(selected[0])
		target = first if first.ends_with("/") else first.get_base_dir()
	return target


func _on_selected(paths: Variant) -> void:
	if integration != null:
		integration.open_new(_target_directory(paths))


func _on_door_selected(paths: Variant) -> void:
	if integration == null:
		return
	if _door_dialog != null and is_instance_valid(_door_dialog):
		_door_dialog.queue_free()
	_door_dialog = EditorFileDialog.new()
	_door_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_door_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_door_dialog.add_filter("*.door ; GATE++ Door Header")
	_door_dialog.current_dir = _target_directory(paths)
	_door_dialog.current_file = "new_header.door"
	_door_dialog.file_selected.connect(_on_door_file_selected)
	EditorInterface.get_base_control().add_child(_door_dialog)
	_door_dialog.popup_file_dialog()


func _on_door_file_selected(path: String) -> void:
	if integration != null:
		integration.create_door_header(path)
