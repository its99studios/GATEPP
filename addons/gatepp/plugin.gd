@tool
extends EditorPlugin

const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const Registry := preload("res://addons/gatepp/runtime/registry.gd")
const UIDContextMenu := preload("res://addons/gatepp/editor/uid_context_menu.gd")
const NewScriptContextMenu := preload("res://addons/gatepp/editor/new_script_context_menu.gd")
const ErrorAnnotationExportPlugin := preload("res://addons/gatepp/editor/error_annotation_export_plugin.gd")
const LSPServer := preload("res://addons/gatepp/editor/lsp_server.gd")
const SourceEditorIntegration := preload("res://addons/gatepp/editor/source_editor_integration.gd")
const Diagnostics := preload("res://addons/gatepp/compiler/diagnostics.gd")
const ErrorPanel := preload("res://addons/gatepp/editor/error_panel.gd")
const SOURCE_POLL_INTERVAL := 0.5
const ERROR_ANNOTATIONS_AUTOLOAD := "GATEPPErrorAnnotations"
const ERROR_ANNOTATIONS_PATH := "res://addons/gatepp/runtime/error_annotations.gd"

var _file_system: EditorFileSystem
var _uid_context_menu: EditorContextMenuPlugin
var _new_script_context_menu: EditorContextMenuPlugin
var _error_annotation_export_plugin: EditorExportPlugin
var _compiling := false
var _rescan_pending := false
var _removed_paths := PackedStringArray()
var _poll_elapsed := 0.0
var _lsp_server: Node
var _source_editor_integration: RefCounted
var _error_panel: Control
var _diagnostics_initialized := false


func _enter_tree() -> void:
	_register_settings()
	print("GATE++ enabled.")
	_lsp_server = LSPServer.new()
	add_child(_lsp_server)
	Registry.set_active(true)
	_source_editor_integration = SourceEditorIntegration.new()
	_source_editor_integration.attach()
	_error_panel = ErrorPanel.new()
	_error_panel.diagnostic_selected.connect(_on_diagnostic_selected)
	add_control_to_bottom_panel(_error_panel, "GATE++ Errors")
	make_bottom_panel_item_visible(_error_panel)
	_install_error_annotations_autoload()
	_error_annotation_export_plugin = ErrorAnnotationExportPlugin.new()
	add_export_plugin(_error_annotation_export_plugin)

	_new_script_context_menu = NewScriptContextMenu.new()
	_new_script_context_menu.integration = _source_editor_integration
	add_context_menu_plugin(
		EditorContextMenuPlugin.CONTEXT_SLOT_FILESYSTEM_CREATE,
		_new_script_context_menu
	)

	_uid_context_menu = UIDContextMenu.new()
	add_context_menu_plugin(
		EditorContextMenuPlugin.CONTEXT_SLOT_FILESYSTEM,
		_uid_context_menu
	)

	_file_system = EditorInterface.get_resource_filesystem()
	if _remove_intermediate_uids("res://"):
		_file_system.scan.call_deferred()
	if not _file_system.filesystem_changed.is_connected(_on_filesystem_changed):
		_file_system.filesystem_changed.connect(_on_filesystem_changed)

	set_process(true)
	_build_project.call_deferred()


func _exit_tree() -> void:
	if _lsp_server != null:
		remove_child(_lsp_server)
		_lsp_server.free()
		_lsp_server = null
	set_process(false)
	Registry.set_active(false)
	if _error_panel != null:
		remove_control_from_bottom_panel(_error_panel)
		_error_panel.queue_free()
		_error_panel = null
	if _source_editor_integration != null:
		_source_editor_integration.detach()
		_source_editor_integration = null
	if _error_annotation_export_plugin != null:
		remove_export_plugin(_error_annotation_export_plugin)
		_error_annotation_export_plugin = null

	if _new_script_context_menu != null:
		remove_context_menu_plugin(_new_script_context_menu)
		_new_script_context_menu = null

	if _uid_context_menu != null:
		remove_context_menu_plugin(_uid_context_menu)
		_uid_context_menu = null

	if _file_system != null \
	and _file_system.filesystem_changed.is_connected(_on_filesystem_changed):
		_file_system.filesystem_changed.disconnect(_on_filesystem_changed)

	print("GATE++ disabled.")




func _handles(object: Object) -> bool:
	if object == null or object.get_class() != "TextFile":
		return false
	var resource := object as Resource
	return resource.resource_path.get_extension().to_lower() == "gatepp"


func _edit(object: Object) -> void:
	if _source_editor_integration == null or not object is Resource:
		return
	_source_editor_integration.open_text_source((object as Resource).resource_path)


func _register_settings() -> void:
	const enabled_setting := "gatepp/lsp/enabled"
	const default_enabled := false
	if not ProjectSettings.has_setting(enabled_setting):
		ProjectSettings.set_setting(enabled_setting, default_enabled)
	ProjectSettings.set_initial_value(enabled_setting, default_enabled)
	ProjectSettings.add_property_info({
		"name": enabled_setting,
		"type": TYPE_BOOL
	})
	ProjectSettings.set_as_basic(enabled_setting, true)

	const port_setting := "gatepp/lsp/port"
	const default_port := 6105
	if not ProjectSettings.has_setting(port_setting):
		ProjectSettings.set_setting(port_setting, default_port)
	ProjectSettings.set_initial_value(port_setting, default_port)
	ProjectSettings.add_property_info({
		"name": port_setting,
		"type": TYPE_INT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "1,65535,1"
	})
	ProjectSettings.set_as_basic(port_setting, false)


func _process(delta: float) -> void:
	_poll_elapsed += delta
	if _poll_elapsed < SOURCE_POLL_INTERVAL:
		return

	_poll_elapsed = 0.0

	# Godot may not emit filesystem_changed for unrecognized source extensions.
	# Scan the source tree periodically so edits, additions, and deletions are
	# detected even when the editor filesystem does not track .gatepp files.
	if _file_system != null and _file_system.is_scanning():
		return

	_build_project()


func _on_filesystem_changed() -> void:
	if _compiling:
		_rescan_pending = true
		return

	_build_project()


func _on_diagnostic_selected(path: String, line: int, column: int) -> void:
	if _source_editor_integration != null:
		_source_editor_integration.open_source_at(path, line, column)


func _build_project() -> void:
	if _compiling:
		return

	_compiling = true
	var result: Dictionary = Builder.build_all("res://", false)
	_compiling = false

	var built: PackedStringArray = result.get("built", PackedStringArray())
	var unchanged: PackedStringArray = result.get("unchanged", PackedStringArray())
	var failed: PackedStringArray = result.get("failed", PackedStringArray())
	var removed: PackedStringArray = result.get("removed", PackedStringArray())

	_removed_paths.append_array(removed)
	_forget_removed.call_deferred()

	# GATE++ conversion can succeed while the downstream GATE compiler
	# rejects the generated .gate file. Analyze source documents independently
	# of Builder's failed list so those downstream errors reach this panel too.
	var refresh_diagnostics := not _diagnostics_initialized \
		or not built.is_empty() or not failed.is_empty()
	if _error_panel != null and refresh_diagnostics:
		var diagnostics: Array[Dictionary] = []
		for source_path in Builder.find_gatepp_files("res://"):
			diagnostics.append_array(Diagnostics.of_document(String(source_path)))
		_error_panel.set_diagnostics(diagnostics)
		_diagnostics_initialized = true

	if not failed.is_empty():
		push_error(
			"GATE++: Failed to build %d source file(s):\\n%s"
			% [failed.size(), "\\n".join(failed)]
		)
	elif not built.is_empty() or not removed.is_empty():
		print(
			"GATE++: Built %d source file(s), skipped %d unchanged, removed %d stale output(s)."
			% [built.size(), unchanged.size(), removed.size()]
		)

	if _file_system == null:
		return

	if _rescan_pending:
		_rescan_pending = false
		if not _file_system.is_scanning():
			_file_system.scan.call_deferred()
	elif not built.is_empty():
		if _file_system.is_scanning():
			_rescan_pending = true
		else:
			_file_system.scan.call_deferred()


func _remove_intermediate_uids(directory_path: String) -> bool:
	var directory := DirAccess.open(directory_path)
	if directory == null:
		return false

	var removed_any := false

	for file_name in directory.get_files():
		if not file_name.ends_with(".gatepp") and not file_name.ends_with(".gate"):
			continue

		var uid_path := directory_path.path_join(file_name) + ".uid"
		if FileAccess.file_exists(uid_path):
			var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(uid_path))
			if error == OK:
				removed_any = true
				print("GATE++: Removed obsolete intermediate UID: ", uid_path)
			else:
				push_warning("GATE++: Could not remove obsolete intermediate UID: %s" % uid_path)

	for directory_name in directory.get_directories():
		if directory_name.begins_with("."):
			continue
		removed_any = _remove_intermediate_uids(directory_path.path_join(directory_name)) or removed_any

	return removed_any


func _forget_removed() -> void:
	if _removed_paths.is_empty() or _file_system == null or _file_system.is_scanning():
		return

	for path in _removed_paths:
		_file_system.update_file(path)

	_removed_paths.clear()


func _install_error_annotations_autoload() -> void:
	var setting_path := "autoload/" + ERROR_ANNOTATIONS_AUTOLOAD
	if ProjectSettings.has_setting(setting_path):
		var existing := String(ProjectSettings.get_setting(setting_path)).trim_prefix("*")
		if existing != ERROR_ANNOTATIONS_PATH:
			push_warning(
				(
					"GATE++: The %s autoload name is already used by another script; "
					+ "runtime error annotations are disabled."
				) % ERROR_ANNOTATIONS_AUTOLOAD
			)
		return

	add_autoload_singleton(ERROR_ANNOTATIONS_AUTOLOAD, ERROR_ANNOTATIONS_PATH)


func _disable_plugin() -> void:
	var setting_path := "autoload/" + ERROR_ANNOTATIONS_AUTOLOAD
	if not ProjectSettings.has_setting(setting_path):
		return
	var existing := String(ProjectSettings.get_setting(setting_path)).trim_prefix("*")
	if existing == ERROR_ANNOTATIONS_PATH:
		remove_autoload_singleton(ERROR_ANNOTATIONS_AUTOLOAD)
