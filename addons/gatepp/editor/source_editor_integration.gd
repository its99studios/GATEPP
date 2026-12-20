@tool
extends RefCounted

## Registers the GATE++ source language with Godot's editor.
##
## The executable .gatepp ResourceFormatLoader remains independent. The editor
## opens a separate ScriptExtension object with the same path cache string;
## set_path_cache() deliberately does not claim the global resource-cache entry.

const Registry := preload("res://addons/gatepp/editor/source_registry.gd")
const SourceScript := preload("res://addons/gatepp/editor/source_script.gd")
const Highlighter := preload("res://addons/gatepp/editor/highlighter.gd")

const TEXTFILE_EXTENSIONS_SETTING := "docks/filesystem/textfile_extensions"

var _language: ScriptLanguageExtension
var _script_editor: ScriptEditor
var _highlighter: EditorSyntaxHighlighter
var _added_textfile_extension := false
var _attached := false


func attach() -> Error:
	if _attached:
		return OK

	_language = Registry.language()
	if _language == null:
		push_error("GATE++: Could not create the editor source language.")
		return ERR_CANT_CREATE

	Registry.set_active(true)
	_add_textfile_extension()
	var error := Engine.register_script_language(_language)
	if error != OK:
		_remove_textfile_extension()
		Registry.set_active(false)
		Registry.release()
		_language = null
		push_error("GATE++: Godot could not register the editor source language.")
		return error

	_script_editor = EditorInterface.get_script_editor()
	if _script_editor != null:
		_highlighter = Highlighter.new()
		_script_editor.register_syntax_highlighter(_highlighter)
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
	if _script_editor != null and _highlighter != null:
		_script_editor.unregister_syntax_highlighter(_highlighter)
	_highlighter = null
	_script_editor = null
	_remove_textfile_extension()

	Registry.set_active(false)
	if _language != null and is_instance_valid(_language):
		Engine.unregister_script_language(_language)
	_language = null
	Registry.release()


func open_text_source(source_path: String) -> void:
	if not _attached:
		return
	_show_source.call_deferred(source_path)


func _on_script_changed(script: Script) -> void:
	if script == null or script.get_script() == SourceScript:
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

	if found_runtime_script:
		_show_source(source_path)


func _show_source(source_path: String) -> void:
	if not _attached or not FileAccess.file_exists(source_path):
		return

	var editors: ScriptEditor = EditorInterface.get_script_editor()
	if editors == null:
		return

	for open_script in editors.get_open_scripts():
		if open_script.resource_path == source_path and open_script.get_script() == SourceScript:
			EditorInterface.edit_script(open_script)
			return

	var source_file := FileAccess.open(source_path, FileAccess.READ)
	if source_file == null:
		push_error("GATE++: Could not read source file: " + source_path)
		return
	var source_text := source_file.get_as_text()
	source_file.close()

	# The source ScriptExtension deliberately uses only a path cache string.
	# It must not replace the executable GDScript in ResourceLoader's cache.
	editors.close_file(source_path)

	var source_script := SourceScript.new() as Script
	source_script.set_path_cache(source_path)
	source_script.source_code = source_text
	EditorInterface.edit_script(source_script)


func _add_textfile_extension() -> void:
	var settings := EditorInterface.get_editor_settings()
	if settings == null:
		return

	var extensions := String(settings.get_setting(TEXTFILE_EXTENSIONS_SETTING))
	var entries := extensions.split(",", false)
	for entry in entries:
		if entry.strip_edges().to_lower() == "gatepp":
			return

	entries.append("gatepp")
	settings.set_setting(TEXTFILE_EXTENSIONS_SETTING, ",".join(entries))
	_added_textfile_extension = true


func _remove_textfile_extension() -> void:
	if not _added_textfile_extension:
		return

	var settings := EditorInterface.get_editor_settings()
	if settings != null:
		var entries := String(settings.get_setting(TEXTFILE_EXTENSIONS_SETTING)).split(",", false)
		for index in range(entries.size() - 1, -1, -1):
			if entries[index].strip_edges().to_lower() == "gatepp":
				entries.remove_at(index)
		settings.set_setting(TEXTFILE_EXTENSIONS_SETTING, ",".join(entries))

	_added_textfile_extension = false
