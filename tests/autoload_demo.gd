extends Control

const DEFAULT_AUTOLOAD_PATH := "/root/GATEPPDefaultAutoloadTest"
const FORCED_AUTOLOAD_PATH := "/root/GATEPPForcedAutoloadTest"

var _default_status: Label
var _forced_status: Label
var _instructions: Label


func _ready() -> void:
	_build_interface()
	_refresh_status()


func _build_interface() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	margin.add_child(layout)

	var title := Label.new()
	title.text = "GATE++ Autoload Integration Test"
	title.add_theme_font_size_override("font_size", 26)
	layout.add_child(title)

	var description := Label.new()
	description.text = "This scene checks actual autoload instances created from .gatepp source files."
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(description)

	layout.add_child(HSeparator.new())

	var default_heading := Label.new()
	default_heading.text = "@autoload — disabled by default"
	default_heading.add_theme_font_size_override("font_size", 19)
	layout.add_child(default_heading)

	_default_status = _make_status_label()
	layout.add_child(_default_status)

	var forced_heading := Label.new()
	forced_heading.text = "@autoload + @autoload_force — enabled"
	forced_heading.add_theme_font_size_override("font_size", 19)
	layout.add_child(forced_heading)

	_forced_status = _make_status_label()
	layout.add_child(_forced_status)

	layout.add_child(HSeparator.new())

	_instructions = Label.new()
	_instructions.text = "Checking..."
	_instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(_instructions)

	var refresh_button := Button.new()
	refresh_button.text = "Refresh status"
	refresh_button.pressed.connect(_refresh_status)
	refresh_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	layout.add_child(refresh_button)


func _make_status_label() -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 16)
	return label


func _refresh_status() -> void:
	var default_autoload := get_node_or_null(DEFAULT_AUTOLOAD_PATH)
	var forced_autoload := get_node_or_null(FORCED_AUTOLOAD_PATH)

	if default_autoload == null:
		_default_status.text = "NOT RUNNING — expected until you enable it in Project Settings → Autoload."
	else:
		_default_status.text = "RUNNING — %s" % _get_test_message(default_autoload)

	if forced_autoload == null:
		_forced_status.text = "NOT RUNNING — the force-enabled autoload should be present."
	else:
		_forced_status.text = "RUNNING — %s" % _get_test_message(forced_autoload)

	if default_autoload == null and forced_autoload != null:
		_instructions.text = "Expected initial state detected. Now enable GATEPPDefaultAutoloadTest in Project Settings → Autoload, then run this scene again. Both autoloads should be running."
	elif default_autoload != null and forced_autoload != null:
		_instructions.text = "Both autoloads are running. Restart the editor and run this scene again to verify that their enabled states persist."
	elif forced_autoload == null:
		_instructions.text = "The forced autoload is missing. Check the GATE++ build output and Project Settings → Autoload."


func _get_test_message(autoload: Node) -> String:
	if autoload.has_method("get_test_message"):
		return String(autoload.call("get_test_message"))
	return "Node exists, but its test method is missing."
