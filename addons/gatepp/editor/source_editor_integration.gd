@tool
extends RefCounted

## Registers the GATE++ source language with Godot's editor.
##
## The executable .gatepp ResourceFormatLoader remains independent. The editor
## opens a separate ScriptExtension object with the same path cache string;
## set_path_cache() deliberately does not claim the global resource-cache entry.

const Registry := preload("res://addons/gatepp/editor/source_registry.gd")
const SourceScript := preload("res://addons/gatepp/editor/source_script.gd")

var _language: ScriptLanguageExtension
var _script_editor: ScriptEditor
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

	_script_editor = EditorInterface.get_script_editor()
	if _script_editor != null and not _script_editor.editor_script_changed.is_connected(_on_script_changed):
		_script_editor.editor_script_changed.connect(_on_script_changed)

	_attached = true
	return OK


func detach() -> void:
	if not _attached:
		return

	_attached = false
	if _script_editor != null and _script_editor.editor_script_changed.is_connected(_on_script_changed):
		_script_editor.editor_script_changed.disconnect(_on_script_changed)
	_script_editor = null

	Registry.set_active(false)
	if _language != null and is_instance_valid(_language):
		Engine.unregister_script_language(_language)
	_language = null
	Registry.release()


func _on_script_changed(script: Script) -> void:
	if script == null:
		return

	var script_language := script.get_language() as ScriptLanguageExtension
	var language_name := script_language._get_name() if script_language != null else "<null>"
	var script_class: Script = script.get_script()
	var script_class_path: String = script_class.resource_path if script_class != null else "<native>"
	print(
		"GATE++ editor diagnostic: script_changed path=%s resource_class=%s language=%s script_class=%s"
		% [script.resource_path, script.get_class(), language_name, script_class_path]
	)

	if script.get_script() == SourceScript:
		return

	var source_path := script.resource_path
	if source_path.get_extension().to_lower() != "gatepp":
		return

	_open_source.call_deferred(source_path, script)


func _open_source(source_path: String, runtime_script: Script) -> void:
	if not _attached or not FileAccess.file_exists(source_path):
		return

	var editors: ScriptEditor = EditorInterface.get_script_editor()
	if editors == null:
		return

	var open_scripts: Array[Script] = editors.get_open_scripts()
	var panes: Array[ScriptEditorBase] = editors.get_open_script_editors()
	var found_runtime_script := false
	for index in mini(open_scripts.size(), panes.size()):
		if open_scripts[index] != runtime_script:
			continue
		found_runtime_script = true
		var editor := panes[index].get_base_editor() as TextEdit
		if editor != null and editor.get_version() != editor.get_saved_version():
			push_warning(
				"GATE++: The generated view of %s has unsaved changes; leaving it open."
				% source_path
			)
			return
		break

	if not found_runtime_script:
		return

	var source_file := FileAccess.open(source_path, FileAccess.READ)
	if source_file == null:
		push_error("GATE++: Could not read source file: " + source_path)
		return
	var source_text := source_file.get_as_text()
	source_file.close()

	# Close the executable GDScript tab before opening the editor-only source
	# object. Both objects expose the same resource_path, but only the runtime
	# GDScript is present in ResourceLoader's cache.
	editors.close_file(source_path)

	var source_script := SourceScript.new() as Script
	source_script.set_path_cache(source_path)
	source_script.source_code = source_text
	EditorInterface.edit_script(source_script)
