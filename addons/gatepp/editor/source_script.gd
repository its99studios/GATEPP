@tool
extends ScriptExtension

## Editor-facing representation of a .gatepp source file or .door header.
##
## This resource exists to display and edit original GATE++ text. It is
## intentionally non-instantiable. Runtime execution remains the responsibility
## of GATEPPResourceLoader, which returns a compiled GDScript.

const Registry := preload("res://addons/gatepp/editor/source_registry.gd")

var _source_code: String = ""


func _init() -> void:
	Registry.script_made()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		Registry.script_gone()


func _get_language() -> ScriptLanguage:
	if resource_path.get_extension().to_lower() == "door":
		return Registry.door_language()
	return Registry.language()


func _has_source_code() -> bool:
	return true


func _get_source_code() -> String:
	return _source_code


func _set_source_code(code: String) -> void:
	_source_code = code


func _reload(_keep_state: bool) -> Error:
	return OK


func _editor_can_reload_from_file() -> bool:
	# This ScriptExtension is an editor-only view, not a ResourceFormatLoader
	# resource. Letting Resource.reload_from_file() handle it makes Godot call
	# ResourceLoader.load() for .gatepp with no matching untyped loader.
	# External source changes are handled by the editor integration instead.
	return false


func _can_instantiate() -> bool:
	return false


func _is_valid() -> bool:
	return true


func _is_tool() -> bool:
	return false


func _is_abstract() -> bool:
	return false


func _get_base_script() -> Script:
	return null


func _get_global_name() -> StringName:
	return &""


func _inherits_script(_script: Script) -> bool:
	return false


func _get_instance_base_type() -> StringName:
	return &"RefCounted"


func _instance_create(_for_object: Object) -> int:
	return 0


func _placeholder_instance_create(_for_object: Object) -> int:
	return 0


func _placeholder_erased(_placeholder: int) -> void:
	pass


func _instance_has(_object: Object) -> bool:
	return false


func _is_placeholder_fallback_enabled() -> bool:
	return false


func _get_doc_class_name() -> StringName:
	return &""


func _get_documentation() -> Array[Dictionary]:
	return []


func _get_class_icon_path() -> String:
	return ""


func _has_method(_method: StringName) -> bool:
	return false


func _has_static_method(_method: StringName) -> bool:
	return false


func _get_script_method_argument_count(_method: StringName) -> Variant:
	return null


func _get_method_info(_method: StringName) -> Dictionary:
	return {}


func _has_script_signal(_signal: StringName) -> bool:
	return false


func _get_script_signal_list() -> Array[Dictionary]:
	return []


func _has_property_default_value(_property: StringName) -> bool:
	return false


func _get_property_default_value(_property: StringName) -> Variant:
	return null


func _update_exports() -> void:
	pass


func _get_script_method_list() -> Array[Dictionary]:
	return []


func _get_script_property_list() -> Array[Dictionary]:
	return []


func _get_member_line(_member: StringName) -> int:
	return -1


func _get_constants() -> Dictionary:
	return {}


func _get_members() -> Array[StringName]:
	return []


func _get_rpc_config() -> Variant:
	return {}
