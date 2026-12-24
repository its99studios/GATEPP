@tool
extends EditorContextMenuPlugin

## Adds GATE++ source and Door Header creation to the FileSystem dock.

var integration: RefCounted = null
var _door_dialog: EditorFileDialog


func _get_menu_options(data: Dictionary[StringName, Variant]) -> void:
	var texture: Texture2D = null
	var theme := EditorInterface.get_editor_theme()
	if theme != null and theme.has_icon(&"GATEDoorHeader", &"EditorIcons"):
		texture = theme.get_icon(&"GATEDoorHeader", &"EditorIcons")

	var prefix := "New " if bool(data.get(&"needs_prefix", true)) else ""
	add_context_menu_item(prefix + "GATE++ Script...", _on_selected, texture)
	add_context_menu_item(prefix + "GATE++ Door Header...", _on_door_selected, texture)


func _target_directory(data: Dictionary[StringName, Variant]) -> String:
	var directory := String(data.get(&"base_directory", "res://"))
	return directory if directory.ends_with("/") else directory + "/"


func _on_selected(data: Dictionary) -> void:
	if integration != null:
		integration.open_new(_target_directory(data))


func _on_door_selected(data: Dictionary) -> void:
	if integration == null:
		return
	if _door_dialog != null and is_instance_valid(_door_dialog):
		_door_dialog.queue_free()
	_door_dialog = EditorFileDialog.new()
	_door_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_door_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_door_dialog.add_filter("*.door ; GATE++ Door Header")
	_door_dialog.current_dir = _target_directory(data)
	_door_dialog.current_file = "new_header.door"
	_door_dialog.file_selected.connect(_on_door_file_selected)
	EditorInterface.get_base_control().add_child(_door_dialog)
	_door_dialog.popup_file_dialog()


func _on_door_file_selected(path: String) -> void:
	if integration != null:
		integration.create_door_header(path)
