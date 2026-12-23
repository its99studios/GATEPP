@tool
extends RefCounted

## Owns the editor-only GATE++ source language.
##
## This is deliberately separate from the runtime resource loader and runtime
## registry. The source representation is not executable; the existing loader
## remains responsible for producing executable GDScript resources.

const LANGUAGE_META: StringName = &"gatepp_source_language"
const DOOR_LANGUAGE_META: StringName = &"gatepp_door_language"
const ACTIVE_META: StringName = &"gatepp_source_language_active"
const LANGUAGE_PATH: String = "res://addons/gatepp/editor/source_language.gd"
const DOOR_LANGUAGE_PATH: String = "res://addons/gatepp/editor/door_header_language.gd"
const SCRIPT_COUNT_META: StringName = &"gatepp_source_script_count"
const RETIRED_META: StringName = &"gatepp_source_language_retired"


static func is_active() -> bool:
	return bool(Engine.get_meta(ACTIVE_META, false))


static func set_active(value: bool) -> void:
	Engine.set_meta(ACTIVE_META, value)
	if value:
		Engine.set_meta(RETIRED_META, false)


static func door_language() -> ScriptLanguageExtension:
	if Engine.has_meta(DOOR_LANGUAGE_META):
		var held: Object = Engine.get_meta(DOOR_LANGUAGE_META)
		if held != null and is_instance_valid(held):
			return held as ScriptLanguageExtension

	var language_script: GDScript = load(DOOR_LANGUAGE_PATH) as GDScript
	if language_script == null:
		push_error("GATE++: Could not load the Door Header editor language.")
		return null

	var made := language_script.new() as ScriptLanguageExtension
	if made == null:
		push_error("GATE++: Could not instantiate the Door Header editor language.")
		return null

	Engine.set_meta(DOOR_LANGUAGE_META, made)
	return made


static func language() -> ScriptLanguageExtension:
	if Engine.has_meta(LANGUAGE_META):
		var held: Object = Engine.get_meta(LANGUAGE_META)
		if held != null and is_instance_valid(held):
			return held as ScriptLanguageExtension

	var language_script: GDScript = load(LANGUAGE_PATH) as GDScript
	if language_script == null:
		push_error("GATE++: Could not load the editor source language.")
		return null

	var made := language_script.new() as ScriptLanguageExtension
	if made == null:
		push_error("GATE++: Could not instantiate the editor source language.")
		return null

	Engine.set_meta(LANGUAGE_META, made)
	return made


static func release() -> void:
	Engine.set_meta(RETIRED_META, true)
	if int(Engine.get_meta(SCRIPT_COUNT_META, 0)) > 0:
		return
	for meta_key in [LANGUAGE_META, DOOR_LANGUAGE_META]:
		if not Engine.has_meta(meta_key):
			continue
		var held: Object = Engine.get_meta(meta_key)
		Engine.remove_meta(meta_key)
		if held != null and is_instance_valid(held):
			held.free()


static func script_made() -> void:
	Engine.set_meta(SCRIPT_COUNT_META, int(Engine.get_meta(SCRIPT_COUNT_META, 0)) + 1)


static func script_gone() -> void:
	var left := int(Engine.get_meta(SCRIPT_COUNT_META, 0)) - 1
	Engine.set_meta(SCRIPT_COUNT_META, maxi(left, 0))
	if left <= 0 and bool(Engine.get_meta(RETIRED_META, false)) and not is_active():
		release()
