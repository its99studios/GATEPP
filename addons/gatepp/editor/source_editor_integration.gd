@tool
extends RefCounted

## Registers the GATE++ source language with Godot's editor.
##
## This is intentionally a small lifecycle boundary. It does not replace the
## executable .gatepp ResourceFormatLoader and does not redirect files to an
## external editor. Source-tab redirection is a separate step that must preserve
## the runtime resource cache identity.

const Registry := preload("res://addons/gatepp/editor/source_registry.gd")

var _language: ScriptLanguageExtension
var _attached := false


func attach() -> Error:
	if _attached:
		return OK

	_language = Registry.language()
	if _language == null:
		push_error("GATE++: Could not create the editor source language.")
		return ERR_CANT_CREATE

	Registry.set_active(true)
	var error := Engine.register_script_language(_language)
	if error != OK:
		Registry.set_active(false)
		Registry.release()
		_language = null
		push_error("GATE++: Godot could not register the editor source language.")
		return error

	_attached = true
	return OK


func detach() -> void:
	if not _attached:
		return

	_attached = false
	Registry.set_active(false)
	if _language != null and is_instance_valid(_language):
		Engine.unregister_script_language(_language)
	_language = null
	Registry.release()
