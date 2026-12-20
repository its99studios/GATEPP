@tool
extends RefCounted

## Owns the editor-only GATE++ source language.
##
## This is deliberately separate from the runtime resource loader and runtime
## registry. The source representation is not executable; the existing loader
## remains responsible for producing executable GDScript resources.

const LANGUAGE_META: StringName = &"gatepp_source_language"
const ACTIVE_META: StringName = &"gatepp_source_language_active"
const LANGUAGE_PATH: String = "res://addons/gatepp/editor/source_language.gd"


static func is_active() -> bool:
	return bool(Engine.get_meta(ACTIVE_META, false))


static func set_active(value: bool) -> void:
	Engine.set_meta(ACTIVE_META, value)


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
	if not Engine.has_meta(LANGUAGE_META):
		return
	var held: Object = Engine.get_meta(LANGUAGE_META)
	Engine.remove_meta(LANGUAGE_META)
	if held != null and is_instance_valid(held):
		held.free()
