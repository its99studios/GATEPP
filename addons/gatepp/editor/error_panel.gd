@tool
extends VBoxContainer

signal diagnostic_selected(path: String, line: int, column: int)

var _list: ItemList


func _ready() -> void:
	_list = ItemList.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_on_item_selected)
	add_child(_list)


func set_diagnostics(diagnostics: Array[Dictionary]) -> void:
	if _list == null:
		return
	_list.clear()
	if diagnostics.is_empty():
		_list.add_item("No GATE++ errors.")
		_list.set_item_disabled(0, true)
		return

	for diagnostic in diagnostics:
		var path := String(diagnostic.get("path", ""))
		var line := int(diagnostic.get("line", 1))
		var column := int(diagnostic.get("column", 1))
		var message := String(diagnostic.get("message", "GATE++ compilation failed."))
		var index := _list.add_item("%s:%d: %s" % [path, line, message])
		_list.set_item_metadata(index, {
			"path": path,
			"line": line,
			"column": column
		})


func _on_item_selected(index: int) -> void:
	var metadata: Variant = _list.get_item_metadata(index)
	if not metadata is Dictionary:
		return
	diagnostic_selected.emit(
		String(metadata.get("path", "")),
		int(metadata.get("line", 1)),
		int(metadata.get("column", 1))
	)
