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
const CreateDialog := preload("res://addons/gatepp/editor/create_dialog.gd")

const TEXTFILE_EXTENSIONS_SETTING := "docks/filesystem/textfile_extensions"
const ICON_KEY: StringName = &"GATEPPScript"
const ICON_TYPE: StringName = &"EditorIcons"

var _language: ScriptLanguageExtension
var _script_editor: ScriptEditor
var _highlighter: EditorSyntaxHighlighter
var _create_dialog: RefCounted
var _base_control: Control
var _refresh_pending := false
var _added_textfile_extensions := PackedStringArray()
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

	_create_dialog = CreateDialog.new()
	# Populate the language list now, before GATE's deferred theme refresh installs
	# its icon and causes Godot to refresh every Script Create dialog.
	_create_dialog.add_language()
	_base_control = EditorInterface.get_base_control()
	if _base_control != null and not _base_control.theme_changed.is_connected(_on_theme_changed):
		_base_control.theme_changed.connect(_on_theme_changed)

	_attached = true
	_queue_refresh()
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

	if _base_control != null and _base_control.theme_changed.is_connected(_on_theme_changed):
		_base_control.theme_changed.disconnect(_on_theme_changed)
	_base_control = null
	if _create_dialog != null:
		_create_dialog.remove_language()
		_create_dialog = null

	Registry.set_active(false)
	if _language != null and is_instance_valid(_language):
		Engine.unregister_script_language(_language)
	_language = null
	Registry.release()

	var theme := EditorInterface.get_editor_theme()
	if theme != null and theme.has_icon(ICON_KEY, ICON_TYPE):
		theme.clear_icon(ICON_KEY, ICON_TYPE)


func open_new(directory: String) -> void:
	if _attached and _create_dialog != null:
		_create_dialog.open_new(directory)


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
			_apply_source_highlighter.call_deferred(source_path)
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
	_apply_source_highlighter.call_deferred(source_path)


func _apply_source_highlighter(source_path: String) -> void:
	if not _attached:
		return

	var editors: ScriptEditor = EditorInterface.get_script_editor()
	if editors == null:
		return

	var open_scripts: Array[Script] = editors.get_open_scripts()
	var panes: Array[ScriptEditorBase] = editors.get_open_script_editors()
	for index in mini(open_scripts.size(), panes.size()):
		var script := open_scripts[index]
		if script.resource_path != source_path or script.get_script() != SourceScript:
			continue

		var editor := panes[index].get_base_editor() as CodeEdit
		if editor == null:
			return

		var current := editor.syntax_highlighter
		if current != null and current.get_script() == Highlighter:
			return

		# Registration makes the highlighter available in Godot's menu. Assigning
		# it here is what makes GATE++ highlighting automatic for this source file.
		editor.syntax_highlighter = Highlighter.new()
		return


func _add_textfile_extension() -> void:
	var settings := EditorInterface.get_editor_settings()
	if settings == null:
		return

	var entries := String(settings.get_setting(TEXTFILE_EXTENSIONS_SETTING)).split(",", false)
	for extension in ["gatepp", "door"]:
		var already_registered := false
		for entry in entries:
			if entry.strip_edges().to_lower() == extension:
				already_registered = true
				break
		if already_registered:
			continue
		entries.append(extension)
		_added_textfile_extensions.append(extension)
	settings.set_setting(TEXTFILE_EXTENSIONS_SETTING, ",".join(entries))


func _remove_textfile_extension() -> void:
	if _added_textfile_extensions.is_empty():
		return

	var settings := EditorInterface.get_editor_settings()
	if settings != null:
		var entries := String(settings.get_setting(TEXTFILE_EXTENSIONS_SETTING)).split(",", false)
		for index in range(entries.size() - 1, -1, -1):
			if entries[index].strip_edges().to_lower() in _added_textfile_extensions:
				entries.remove_at(index)
		settings.set_setting(TEXTFILE_EXTENSIONS_SETTING, ",".join(entries))

	_added_textfile_extensions.clear()



func _queue_refresh() -> void:
	if _refresh_pending:
		return
	_refresh_pending = true
	_refresh.call_deferred()


func _refresh() -> void:
	_refresh_pending = false
	if not _attached:
		return
	# Add the menu item before changing the theme: Godot's Script Create dialog
	# expects one menu entry per registered script language when refreshing icons.
	if _create_dialog != null:
		_create_dialog.add_language()
	var theme := EditorInterface.get_editor_theme()
	if theme == null:
		return
	var texture := _make_editor_icon()
	if texture == null:
		push_warning("GATE++: Could not create the editor language icon.")
		return
	theme.set_icon(ICON_KEY, ICON_TYPE, texture)
	if _create_dialog != null:
		_create_dialog.apply_icon(texture)


func _on_theme_changed() -> void:
	var theme := EditorInterface.get_editor_theme()
	if _attached and (theme == null or not theme.has_icon(ICON_KEY, ICON_TYPE)):
		_queue_refresh()


func _make_editor_icon() -> Texture2D:
	var source := load("res://gatepp_logo.png") as Texture2D
	if source == null:
		return null
	var image := source.get_image()
	if image == null or image.is_empty():
		return null
	var size := maxi(1, roundi(16.0 * EditorInterface.get_editor_scale()))
	image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)
