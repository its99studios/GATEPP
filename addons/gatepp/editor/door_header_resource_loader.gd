@tool
extends ResourceFormatLoader

## Loads .door files as editor-only GATE++ ScriptExtension resources.

const Registry := preload("res://addons/gatepp/editor/source_registry.gd")
const SourceScript := preload("res://addons/gatepp/editor/source_script.gd")


func _get_recognized_extensions() -> PackedStringArray:
	return PackedStringArray(["door"])


func _get_resource_uid(_path: String) -> int:
	return ResourceUID.INVALID_ID


func _handles_type(type: StringName) -> bool:
	return type in [&"Script", &"GATEDoorHeader", &"Resource"]


func _recognize_path(path: String, type: StringName) -> bool:
	if path.get_extension().to_lower() != "door" or not Registry.is_active():
		return false
	return type.is_empty() or _handles_type(type)


func _get_resource_type(path: String) -> String:
	if path.get_extension().to_lower() != "door" or not Registry.is_active():
		return ""
	return "GATEDoorHeader"


func _load(path: String, _original_path: String, _use_sub_threads: bool, _cache_mode: int) -> Variant:
	if not Registry.is_active():
		return ERR_UNAVAILABLE

	var source_file := FileAccess.open(path, FileAccess.READ)
	if source_file == null:
		return ERR_CANT_OPEN

	var source_script := SourceScript.new() as Script
	source_script.set_path_cache(path)
	source_script.source_code = source_file.get_as_text()
	source_file.close()
	return source_script
