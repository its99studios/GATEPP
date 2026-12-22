@tool
extends EditorExportPlugin

const REMOVE_SOURCE_FILES_OPTION := "GATE++/Remove source files from exports"

var _added_paths: Dictionary = {}


func _get_name() -> String:
	return "GATEPPErrorAnnotationMaps"


func _get_export_options(_platform: EditorExportPlatform) -> Array[Dictionary]:
	return [
		{
			"option": {
				"name": REMOVE_SOURCE_FILES_OPTION,
				"type": TYPE_BOOL
			},
			"default_value": true
		}
	]


func _export_begin(
	_features: PackedStringArray,
	_is_debug: bool,
	_path: String,
	_flags: int
) -> void:
	_added_paths.clear()


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	var extension := path.get_extension().to_lower()
	if bool(get_option(REMOVE_SOURCE_FILES_OPTION)):
		if extension == "gatepp" or extension == "door":
			skip()
			return
	_add_file_if_present("res://gatepp_build/tick_cycles.json")
	if path.get_extension().to_lower() != "gd":
		return

	var gd_map_path := path + ".map"
	var gd_map := _read_json(gd_map_path)
	if gd_map.is_empty():
		return

	var gate_path := String(gd_map.get("source", ""))
	if gate_path.is_empty():
		return

	_add_file_if_present(gd_map_path)
	_add_file_if_present(gate_path + ".map")


func _add_file_if_present(path: String) -> void:
	if _added_paths.has(path) or not FileAccess.file_exists(path):
		return
	add_file(path, FileAccess.get_file_as_bytes(path), false)
	_added_paths[path] = true


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var json := JSON.new()
	var error := json.parse(file.get_as_text())
	file.close()
	var parsed: Variant = json.data
	if error != OK or not (parsed is Dictionary):
		return {}
	return parsed
