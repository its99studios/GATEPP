@tool
extends RefCounted

## Provides a GATE++-specific script creation dialog without modifying
## Godot's internal ScriptCreateDialog language menu.

const Registry := preload("res://addons/gatepp/editor/source_registry.gd")
const SourceScript := preload("res://addons/gatepp/editor/source_script.gd")

var integration: RefCounted
var _dialog: ConfirmationDialog
var _path_edit: LineEdit
var _directory := "res://"


func open_new(directory: String) -> void:
	_ensure_dialog()
	if _dialog == null or not is_instance_valid(_dialog):
		return
	_path_edit.text = directory.path_join("new_script.gatepp")
	_dialog.popup_centered(Vector2i(560, 140))
	_path_edit.grab_focus.call_deferred()
	_path_edit.select_all.call_deferred()


func close() -> void:
	if _dialog != null and is_instance_valid(_dialog):
		_dialog.queue_free()
	_dialog = null
	_path_edit = null


func _ensure_dialog() -> void:
	if _dialog != null and is_instance_valid(_dialog):
		return

	_dialog = ConfirmationDialog.new()
	_dialog.title = "Create GATE++ Script"
	_dialog.ok_button_text = "Create"
	_dialog.confirmed.connect(_create_script)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	_dialog.add_child(layout)

	var path_label := Label.new()
	path_label.text = "File path:"
	layout.add_child(path_label)

	_path_edit = LineEdit.new()
	_path_edit.placeholder_text = "res://new_script.gatepp"
	_path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(_path_edit)
	_dialog.register_text_enter(_path_edit)

	var base := EditorInterface.get_base_control()
	if base == null:
		_dialog.queue_free()
		_dialog = null
		_path_edit = null
		push_error("GATE++: Could not access the Godot editor window.")
		return
	base.add_child(_dialog)


func _create_script() -> void:
	var path := _path_edit.text.strip_edges()
	if path.is_empty():
		push_error("GATE++: Enter a path for the new script.")
		return
	if not path.begins_with("res://"):
		push_error("GATE++: Script paths must begin with res://.")
		return
	if path.get_extension().to_lower() != "gatepp":
		push_error("GATE++: GATE++ scripts must use the .gatepp extension.")
		return
	if path.get_extension() != "gatepp":
		path = path.get_basename() + ".gatepp"
	if FileAccess.file_exists(path):
		push_error("GATE++: A file already exists at %s." % path)
		return
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path.get_base_dir())):
		push_error("GATE++: The target directory does not exist: %s" % path.get_base_dir())
		return

	var language := Registry.language()
	if language == null:
		push_error("GATE++: The GATE++ source language is unavailable.")
		return
	var script_name := path.get_file().get_basename().to_pascal_case()
	var source_script := language._make_template("", script_name, "Node") as Script
	if source_script == null or source_script.get_script() != SourceScript:
		push_error("GATE++: Could not create the GATE++ script template.")
		return

	source_script.set_path_cache(path)
	var save_error := ResourceSaver.save(source_script, path)
	if save_error != OK:
		push_error("GATE++: Could not save %s: %s" % [path, error_string(save_error)])
		return

	_dialog.hide()
	EditorInterface.get_resource_filesystem().scan()
	if integration != null:
		integration.open_text_source(path)
	else:
		EditorInterface.edit_script(source_script)
