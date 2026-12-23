@tool
extends ScriptLanguageExtension

## Editor language registration for GATE++ source files.
##
## This language describes editable .gatepp source files. The separate runtime
## loader resolves those paths to the executable GDScript generated through GATE.

const SourceScript: GDScript = preload("res://addons/gatepp/editor/source_script.gd")
const Diagnostics := preload("res://addons/gatepp/compiler/diagnostics.gd")
const DoorHeaderProcessor := preload("res://addons/gatepp/compiler/door_header_processor.gd")

const LANGUAGE_NAME: String = "GATE++"
const LANGUAGE_TYPE: String = "GATEPPScript"
const SOURCE_EXTENSION: String = "gatepp"
const DOOR_HEADER_EXTENSION: String = "door"


func _init() -> void:
	pass


func _finish() -> void:
	pass


func _get_name() -> String:
	return LANGUAGE_NAME


func _get_type() -> String:
	return LANGUAGE_TYPE


func _get_extension() -> String:
	return SOURCE_EXTENSION


func _get_recognized_extensions() -> PackedStringArray:
	return PackedStringArray([SOURCE_EXTENSION, DOOR_HEADER_EXTENSION])


func _create_script() -> Object:
	return SourceScript.new()


func _get_reserved_words() -> PackedStringArray:
	return PackedStringArray()


func _get_comment_delimiters() -> PackedStringArray:
	return PackedStringArray(["#"])


func _get_doc_comment_delimiters() -> PackedStringArray:
	return PackedStringArray(["##"])


func _get_string_delimiters() -> PackedStringArray:
	return PackedStringArray(["\" \"", "' '"])


func _is_control_flow_keyword(_keyword: String) -> bool:
	return false


func _validate_path(_path: String) -> String:
	return ""


func _validate(script: String, path: String, _validate_functions: bool,
		validate_errors: bool, _validate_warnings: bool,
		_validate_safe_lines: bool) -> Dictionary:
	var errors: Array[Dictionary] = []
	if validate_errors:
		var extension := path.get_extension().to_lower()
		if extension == SOURCE_EXTENSION:
			var overlays: Dictionary = {}
			overlays[path] = script
			errors = Diagnostics.of_document(path, overlays)
		elif extension == DOOR_HEADER_EXTENSION:
			var overlays: Dictionary = {}
			overlays[path] = script
			var result: Dictionary = DoorHeaderProcessor.expand(script, path, overlays)
			if not bool(result.get("success", false)):
				errors.append({
					"source": "gatepp",
					"path": String(result.get("source", path)),
					"line": int(result.get("line", 1)),
					"column": 1,
					"severity": 1,
					"code": "GATEPP_DOOR_HEADER",
					"message": String(result.get("message", "Door Header validation failed."))
				})

	return {
		"valid": errors.is_empty(),
		"errors": errors,
		"warnings": [],
		"functions": PackedStringArray(),
		"safe_lines": PackedInt32Array(),
	}


func _auto_indent_code(code: String, _from_line: int, _to_line: int) -> String:
	return code


func _find_function(_function: String, _code: String) -> int:
	return -1


func _make_function(_class_name: String, _function_name: String,
		_function_args: PackedStringArray) -> String:
	return ""


func _can_make_function() -> bool:
	return false


func _has_named_classes() -> bool:
	return false


func _supports_builtin_mode() -> bool:
	return false


func _supports_documentation() -> bool:
	return false


func _can_inherit_from_file() -> bool:
	return true


func _preferred_file_name_casing() -> int:
	return 2


func _open_in_external_editor(_script: Script, _line: int, _column: int) -> Error:
	return ERR_UNAVAILABLE


func _overrides_external_editor() -> bool:
	return false


func _complete_code(_code: String, _path: String, _owner: Object) -> Dictionary:
	return {
		"result": OK,
		"force": false,
		"call_hint": "",
		"options": [],
	}


func _lookup_code(_code: String, _symbol: String, _path: String, _owner: Object) -> Dictionary:
	return {
		"result": ERR_UNAVAILABLE,
		"type": 0,
		"script": null,
		"class_name": "",
		"class_member": "",
		"class_path": "",
		"location": 0,
	}


func _add_global_constant(_name: StringName, _value: Variant) -> void:
	pass


func _add_named_global_constant(_name: StringName, _value: Variant) -> void:
	pass


func _remove_named_global_constant(_name: StringName) -> void:
	pass


func _thread_enter() -> void:
	pass


func _thread_exit() -> void:
	pass


func _debug_get_current_stack_info() -> Array[Dictionary]:
	return []


func _debug_get_error() -> String:
	return ""


func _debug_get_stack_level_count() -> int:
	return 0


func _debug_get_stack_level_line(_level: int) -> int:
	return 0


func _debug_get_stack_level_function(_level: int) -> String:
	return ""


func _debug_get_stack_level_source(_level: int) -> String:
	return ""


func _debug_get_stack_level_locals(_level: int, _max_subitems: int,
		_max_depth: int) -> Dictionary:
	return {}


func _debug_get_stack_level_members(_level: int, _max_subitems: int,
		_max_depth: int) -> Dictionary:
	return {}


func _debug_get_stack_level_instance(_level: int) -> int:
	return 0


func _debug_get_globals(_max_subitems: int, _max_depth: int) -> Dictionary:
	return {}


func _debug_parse_stack_level_expression(_level: int, _expression: String,
		_max_subitems: int, _max_depth: int) -> String:
	return ""


func _get_global_class_name(_path: String) -> Dictionary:
	return {
		"name": "",
		"base_type": "",
		"icon_path": "",
		"is_abstract": false,
		"is_tool": false,
	}


func _handles_global_class_type(_type: String) -> bool:
	return false


func _get_public_functions() -> Array[Dictionary]:
	return []


func _get_public_constants() -> Dictionary:
	return {}


func _get_public_annotations() -> Array[Dictionary]:
	return []


func _frame() -> void:
	pass


func _reload_all_scripts() -> void:
	pass


func _reload_scripts(_scripts: Array, _soft_reload: bool) -> void:
	pass


func _reload_tool_script(_script: Script, _soft_reload: bool) -> void:
	pass


func _profiling_start() -> void:
	pass


func _profiling_stop() -> void:
	pass


func _profiling_set_save_native_calls(_enable: bool) -> void:
	pass


func _profiling_get_accumulated_data(_info_array: int, _info_max: int) -> int:
	return 0


func _profiling_get_frame_data(_info_array: int, _info_max: int) -> int:
	return 0


func _get_built_in_templates(object: StringName) -> Array[Dictionary]:
	return [{
		"inherit": String(object),
		"name": "Default",
		"description": "An empty GATE++ script.",
		"content": _template_body(),
		"id": 0,
		"origin": 0,
	}]


func _is_using_templates() -> bool:
	return true


func _make_template(template: String, class_name_: String,
		base_class_name: String) -> Script:
	var text := template if not template.strip_edges().is_empty() else _template_body()
	text = text.replace("_BASE_", base_class_name).replace("_CLASS_", class_name_)
	if _auto_explicit_enabled() and not _has_explicit_annotation(text):
		text = "@explicit\n\n" + text
	var made := SourceScript.new() as Script
	made.source_code = text
	return made


func _template_body() -> String:
	return "extends _BASE_\n\n\nfunc _ready() -> void:\n\tpass\n"


func _auto_explicit_enabled() -> bool:
	return bool(ProjectSettings.get_setting("gatepp/auto_explicit", false))


func _has_explicit_annotation(source: String) -> bool:
	for line in source.split("\n"):
		var trimmed := line.strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("#"):
			continue
		return trimmed == "@explicit"
	return false
