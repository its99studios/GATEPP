@tool
extends ResourceFormatSaver
class_name GATEPPSourceSaver

## Saves the editor-only source ScriptExtension back to its original .gatepp file.
## This saver never handles the executable GDScript resource.

const Registry := preload("res://addons/gatepp/editor/source_registry.gd")
const SourceScript := preload("res://addons/gatepp/editor/source_script.gd")


func _recognize(resource: Resource) -> bool:
	return (
		Registry.is_active()
		and resource != null
		and resource.get_script() == SourceScript
	)


func _get_recognized_extensions(resource: Resource) -> PackedStringArray:
	if _recognize(resource):
		var extension := resource.resource_path.get_extension().to_lower()
		if extension in ["gatepp", "door"]:
			return PackedStringArray([extension])
	return PackedStringArray()
	return PackedStringArray()


func _recognize_path(resource: Resource, path: String) -> bool:
	return _recognize(resource) and path.get_extension().to_lower() in ["gatepp", "door"]


func _save(resource: Resource, path: String, _flags: int) -> Error:
	if not _recognize(resource):
		return ERR_UNAVAILABLE

	var source_text := (resource as Script).source_code.replace("\r\n", "\n")
	if _uses_crlf(path):
		source_text = source_text.replace("\n", "\r\n")

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ERR_FILE_CANT_WRITE
	file.store_string(source_text)
	file.close()
	return OK


static func _uses_crlf(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var head := file.get_buffer(mini(file.get_length(), 65536))
	file.close()
	var newline_index := head.find(10)
	return newline_index > 0 and head[newline_index - 1] == 13


func _set_uid(_path: String, _uid: int) -> Error:
	return ERR_UNAVAILABLE
