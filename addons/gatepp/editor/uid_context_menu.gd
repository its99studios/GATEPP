@tool
extends EditorContextMenuPlugin
class_name GATEPPUIDContextMenu

const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const MENU_ITEM := "Copy Generated Script UID"


func _get_menu_options(data: Dictionary[StringName, Variant]) -> void:
	var selected_files: PackedStringArray = data.get(
		&"selected_files",
		PackedStringArray()
	)
	if selected_files.size() != 1:
		return

	var source_path := selected_files[0]
	if not source_path.ends_with(".gatepp"):
		return

	if _get_generated_script_uid(source_path) == ResourceUID.INVALID_ID:
		return

	add_context_menu_item(MENU_ITEM, _copy_generated_script_uid)


func _copy_generated_script_uid(data: Dictionary) -> void:
	var selected_files: PackedStringArray = data.get(
		&"selected_files",
		PackedStringArray()
	)
	if selected_files.size() != 1:
		return

	var uid := _get_generated_script_uid(selected_files[0])
	if uid == ResourceUID.INVALID_ID:
		push_warning("GATE++: The generated script does not have a UID yet.")
		return

	var uid_text := ResourceUID.id_to_text(uid)
	DisplayServer.clipboard_set(uid_text)
	print("GATE++: Copied generated script UID: ", uid_text)


func _get_generated_script_uid(source_path: String) -> int:
	var gate_path := Builder.get_output_path(source_path, "res://")
	if gate_path.is_empty():
		return ResourceUID.INVALID_ID

	var script_path := gate_path.get_basename() + ".gd"
	if not FileAccess.file_exists(script_path):
		return ResourceUID.INVALID_ID

	return ResourceLoader.get_resource_uid(script_path)
