@tool
extends ResourceFormatLoader
class_name GateScriptLoader

## Makes `res://x.gate` load as a script instead of failing.
##
## Godot constructs script-backed resource loaders before project autoloads are
## registered. Keep this class free of eager script dependencies: loading the editor
## registry or ScriptExtension here can compile project scripts too early. The editor
## scripts are loaded only when GATE is active.


const ACTIVE: StringName = &"gate_active"
const SCRIPT_PATH: String = "res://addons/gate/editor/script.gd"


func _get_recognized_extensions() -> PackedStringArray:
	return PackedStringArray(["gate"])


func _handles_type(type: StringName) -> bool:
	return _is_active() and (type == &"Script" or type == &"GATEScript" or type == &"Resource")


## The FileSystem dock takes the file's type from here. Reporting nothing while the
## plugin is off is what puts a `.gate` back where it was before GATE was installed:
## a file Godot does not track, rather than a broken script.
func _get_resource_type(path: String) -> String:
	if _is_active() and path.get_extension().to_lower() == "gate":
		return "GATEScript"
	return ""


func _get_resource_script_class(path: String) -> String:
	return ""


func _exists(path: String) -> bool:
	return _is_active() and FileAccess.file_exists(path)


func _get_dependencies(path: String, add_types: bool) -> PackedStringArray:
	return PackedStringArray()


func _load(path: String, original_path: String, use_sub_threads: bool, cache_mode: int) -> Variant:
	if not _is_active():
		return ERR_UNAVAILABLE
	var script: GDScript = load(SCRIPT_PATH) as GDScript
	if script == null:
		return ERR_CANT_CREATE
	var made: ScriptExtension = script.new() as ScriptExtension
	if made == null:
		return ERR_CANT_CREATE
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ERR_FILE_CANT_OPEN
	var text: String = file.get_as_text()
	file.close()
	made.set_source_code(text)
	if cache_mode != CACHE_MODE_IGNORE and cache_mode != CACHE_MODE_IGNORE_DEEP:
		made.take_over_path(path)
	return made


func _is_active() -> bool:
	return bool(Engine.get_meta(ACTIVE, false))
