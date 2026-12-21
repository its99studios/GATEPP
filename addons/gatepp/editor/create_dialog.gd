@tool
extends RefCounted

## Adds GATE++ to Godot's Script Create dialog.
##
## The language is registered before this class adds its menu entry, keeping the
## menu position aligned with Godot's registered script-language list.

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
		# GATE registers immediately before GATE++. Keep both menu entries in the
		# same order as Engine's script-language registry, even if GATE's own
		# deferred editor refresh has not run yet.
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
