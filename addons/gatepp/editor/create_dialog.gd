@tool
extends RefCounted

## Adds GATE++ to Godot's Script Create dialog.

const GATE_LABEL: String = "GATE"
const LABEL: String = "GATE++"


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


static func is_attach_dialog(dialog: Node) -> bool:
	var node: Node = dialog
	while node != null:
		if node.is_class("SceneTreeDock"):
			return true
		node = node.get_parent()
	return false


static func language_menu(dialog: Node) -> OptionButton:
	var found: Array = []
	find_all(dialog, "OptionButton", found)
	for option in found:
		var menu := option as OptionButton
		for index in menu.item_count:
			if menu.get_item_text(index) == "GDScript":
				return menu
	return null


static func index_of(menu: OptionButton, text: String) -> int:
	for index in menu.item_count:
		if menu.get_item_text(index) == text:
			return index
	return -1


func add_language() -> void:
	for dialog in dialogs():
		var menu := language_menu(dialog)
		if menu == null:
			continue
		# Keep the custom language entries aligned with the registered language list.
		if index_of(menu, GATE_LABEL) < 0:
			menu.add_item(GATE_LABEL)
		if index_of(menu, LABEL) < 0:
			menu.add_item(LABEL)


func remove_language() -> void:
	for dialog in dialogs():
		var menu := language_menu(dialog)
		if menu == null:
			continue
		var at := index_of(menu, LABEL)
		if at >= 0:
			menu.remove_item(at)


func apply_icon(texture: Texture2D) -> void:
	if texture == null:
		return
	for dialog in dialogs():
		var menu := language_menu(dialog)
		if menu == null:
			continue
		var at := index_of(menu, LABEL)
		if at >= 0:
			menu.set_item_icon(at, texture)


func open_new(directory: String) -> void:
	for dialog in dialogs():
		if is_attach_dialog(dialog):
			continue
		var menu := language_menu(dialog)
		if menu == null:
			continue
		var at := index_of(menu, LABEL)
		if at < 0:
			continue
		menu.select(at)
		menu.item_selected.emit(at)
		dialog.call("config", "Node", directory.path_join("new_script.gatepp"), false, false)
		(dialog as Window).popup_centered()
		return
	push_warning("GATE++: No Script Create dialog was available.")
