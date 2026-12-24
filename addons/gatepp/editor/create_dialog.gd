@tool
extends RefCounted

## Provides a GATE++-specific creation dialog and synchronizes Godot's built-in
## ScriptCreateDialog language menus with the registered GATE++ languages.

const Registry := preload("res://addons/gatepp/editor/source_registry.gd")
const SourceScript := preload("res://addons/gatepp/editor/source_script.gd")

const GATEPP_LABEL := "GATE++"
const DOOR_LABEL := "GATE++ Door Header"
const GATEPP_ICON: StringName = &"GATEPPScript"
const DOOR_ICON: StringName = &"GATEDoorHeader"
const ICON_TYPE: StringName = &"EditorIcons"


static func find_all(from: Node, cls: String, out: Array) -> void:
	if from.is_class(cls):
		out.append(from)
	for child in from.get_children(true):
		find_all(child, cls, out)


static func dialogs() -> Array:
	var out: Array = []
	var base: Control = EditorInterface.get_base_control()
	if base == null or base.get_window() == null:
		return out
	find_all(base.get_window(), "ScriptCreateDialog", out)
	return out


static func language_menu(dialog: Node) -> OptionButton:
	var found: Array = []
	find_all(dialog, "OptionButton", found)
	for option in found:
		var menu := option as OptionButton
		for index in menu.item_count:
			if menu.get_item_text(index) == "GDScript":
				return menu
	return null


static func index_of(menu: OptionButton, label: String) -> int:
	for index in menu.item_count:
		if menu.get_item_text(index) == label:
			return index
	return -1


## Godot builds its ScriptCreateDialogs before editor plugins register languages.
## Keep each built-in language menu in sync before any theme change makes Godot
## iterate over the expanded ScriptServer language list.
func add_languages() -> void:
	var found_dialogs := dialogs()
	print("[GATE++ diagnostic] ScriptCreateDialog count: ", found_dialogs.size())
	print("[GATE++ diagnostic] Registered script language count: ", Engine.get_script_language_count())
	for dialog_index in found_dialogs.size():
		var dialog: Node = found_dialogs[dialog_index]
		var menu := language_menu(dialog)
		if menu == null:
			print("[GATE++ diagnostic] Dialog ", dialog_index, ": no language OptionButton found.")
			continue
		var before: PackedStringArray = _menu_labels(menu)
		if index_of(menu, GATEPP_LABEL) < 0:
			menu.add_item(GATEPP_LABEL)
		if index_of(menu, DOOR_LABEL) < 0:
			menu.add_item(DOOR_LABEL)
		print("[GATE++ diagnostic] Dialog ", dialog_index, " menu before: ", before)
		print("[GATE++ diagnostic] Dialog ", dialog_index, " menu after: ", _menu_labels(menu))


static func _menu_labels(menu: OptionButton) -> PackedStringArray:
	var labels := PackedStringArray()
	for index in menu.item_count:
		labels.append(menu.get_item_text(index))
	return labels


func remove_languages() -> void:
	for dialog in dialogs():
		var menu := language_menu(dialog)
		if menu == null:
			continue
		for label in [DOOR_LABEL, GATEPP_LABEL]:
			var index := index_of(menu, label)
			if index >= 0:
				menu.remove_item(index)


func apply_icons() -> void:
	var theme := EditorInterface.get_editor_theme()
	if theme == null:
		return
	for dialog in dialogs():
		var menu := language_menu(dialog)
		if menu == null:
			continue
		for entry in [
			{"label": GATEPP_LABEL, "icon": GATEPP_ICON},
			{"label": DOOR_LABEL, "icon": DOOR_ICON}
		]:
			var index := index_of(menu, entry.label)
			if index >= 0 and theme.has_icon(entry.icon, ICON_TYPE):
				menu.set_item_icon(index, theme.get_icon(entry.icon, ICON_TYPE))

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
