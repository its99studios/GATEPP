@tool
extends EditorPlugin

const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const AutoloadAnnotationConverter := preload("res://addons/gatepp/compiler/autoload_annotation_converter.gd")
const AutoloadRegistry := preload("res://addons/gatepp/editor/autoload_registry.gd")
const Registry := preload("res://addons/gatepp/runtime/registry.gd")
const TickCycleRegistry := preload("res://addons/gatepp/compiler/tick_cycle_registry.gd")
const TickCycleDeclarationParser := preload("res://addons/gatepp/compiler/tick_cycle_declaration_parser.gd")
const TickFunctionConverter := preload("res://addons/gatepp/compiler/tick_function_converter.gd")
const PlatformAnnotationConverter := preload("res://addons/gatepp/compiler/platform_annotation_converter.gd")
const DoorHeaderProcessor := preload("res://addons/gatepp/compiler/door_header_processor.gd")
const TICK_CYCLE_REGISTRY_PATH := "res://.godot/gatepp_tick_cycles.json"
const TICK_CYCLE_RUNTIME_MANIFEST_PATH := "res://gatepp_build/tick_cycles.json"
const TICK_SCHEDULER_AUTOLOAD := "GATEPPTickScheduler"
const TICK_SCHEDULER_PATH := "res://addons/gatepp/runtime/tick_scheduler.gd"
const RESOURCE_LOADER_AUTOLOAD := "GATEPPRuntimeResourceLoader"
const RESOURCE_LOADER_AUTOLOAD_PATH := "res://addons/gatepp/runtime/resource_loader_bootstrap.gd"
const UIDContextMenu := preload("res://addons/gatepp/editor/uid_context_menu.gd")
const DoorHeaderUIDManager := preload("res://addons/gatepp/editor/door_header_uid_manager.gd")
const NewScriptContextMenu := preload("res://addons/gatepp/editor/new_script_context_menu.gd")
const ErrorAnnotationExportPlugin := preload("res://addons/gatepp/editor/error_annotation_export_plugin.gd")
const PlatformExportPlugin := preload("res://addons/gatepp/editor/platform_export_plugin.gd")
const SourceEditorIntegration := preload("res://addons/gatepp/editor/source_editor_integration.gd")
const NativeDocumentationBridge := preload("res://addons/gatepp/editor/lsp_native_documentation_bridge.gd")
const LspProvider := preload("res://addons/gatepp/editor/lsp_provider.gd")
const SOURCE_POLL_INTERVAL := 1.0
const ERROR_ANNOTATIONS_AUTOLOAD := "GATEPPErrorAnnotations"
const ERROR_ANNOTATIONS_PATH := "res://addons/gatepp/runtime/error_annotations.gd"
const RECOMPILE_ITEM := "Recompile all GATE++ files"

var _file_system: EditorFileSystem
var _uid_context_menu: EditorContextMenuPlugin
var _new_script_context_menu: EditorContextMenuPlugin
var _error_annotation_export_plugin: EditorExportPlugin
var _platform_export_plugin
var _compiling := false
var _rescan_pending := false
var _removed_paths := PackedStringArray()
var _poll_elapsed := 0.0
var _lsp_server: Node
var _lsp_provider: RefCounted
var _native_documentation_bridge: Node
var _lsp_server_pending := false
var _last_source_snapshot: Dictionary = {}
var _last_editor_target_platform := ""
var _initial_build_complete := false
var _source_editor_integration: RefCounted
var _tick_cycle_registry := TickCycleRegistry.new()
var _tick_cycle_registry_initialized := false
var _last_tick_cycle_limit_error := -1
var _last_tick_cycle_registry_error := ""


func _enter_tree() -> void:
	_register_settings()
	_tick_cycle_registry.max_tick_cycles = int(ProjectSettings.get_setting("gatepp/features/max_tick_cycles", TickCycleRegistry.DEFAULT_MAX_TICK_CYCLES))
	var persisted_registry := _tick_cycle_registry.load_from_file(TICK_CYCLE_REGISTRY_PATH)
	if not bool(persisted_registry.get("success", false)):
		push_warning("GATE++: Could not load persisted tick-cycle registry: %s" % String(persisted_registry.get("message", "")))
	_tick_cycle_registry_initialized = bool(persisted_registry.get("loaded", false))
	print("GATE++ enabled.")
	_register_lsp_provider()
	add_tool_menu_item(RECOMPILE_ITEM, _recompile_all)
	_ensure_lsp_server()
	_ensure_generated_diagnostics_bridge()
	Registry.set_active(true)
	_source_editor_integration = SourceEditorIntegration.new()
	_source_editor_integration.attach()
	_install_error_annotations_autoload()
	_install_tick_scheduler_autoload()
	_install_resource_loader_autoload()
	_error_annotation_export_plugin = ErrorAnnotationExportPlugin.new()
	add_export_plugin(_error_annotation_export_plugin)
	_platform_export_plugin = PlatformExportPlugin.new()
	_platform_export_plugin.restore_callback = Callable(self, "_restore_host_platform_build")
	add_export_plugin(_platform_export_plugin)

	_new_script_context_menu = NewScriptContextMenu.new()
	_new_script_context_menu.integration = _source_editor_integration
	add_context_menu_plugin(
		EditorContextMenuPlugin.CONTEXT_SLOT_FILESYSTEM_CREATE,
		_new_script_context_menu
	)

	_uid_context_menu = UIDContextMenu.new()
	add_context_menu_plugin(
		EditorContextMenuPlugin.CONTEXT_SLOT_FILESYSTEM_CREATE,
		_uid_context_menu
	)
	_file_system = EditorInterface.get_resource_filesystem()
	_cleanup_intermediate_uids.call_deferred()
	if not _file_system.filesystem_changed.is_connected(_on_filesystem_changed):
		_file_system.filesystem_changed.connect(_on_filesystem_changed)

	# GATE schedules its own initial compile with call_deferred(). Build GATE++
	# sources now, before that deferred compile can consume stale generated .gate
	# files from the previous editor session.
	_build_project()
	set_process(true)


func _exit_tree() -> void:
	_unregister_lsp_provider()
	remove_tool_menu_item(RECOMPILE_ITEM)
	if _native_documentation_bridge != null:
		remove_child(_native_documentation_bridge)
		_native_documentation_bridge.free()
		_native_documentation_bridge = null
	if _lsp_server != null:
		remove_child(_lsp_server)
		_lsp_server.free()
		_lsp_server = null
	set_process(false)
	Registry.set_active(false)
	if _source_editor_integration != null:
		_source_editor_integration.detach()
		_source_editor_integration = null
	if _platform_export_plugin != null:
		remove_export_plugin(_platform_export_plugin)
		_platform_export_plugin = null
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
	return resource.resource_path.get_extension().to_lower() in ["gatepp", "door"]


func _edit(object: Object) -> void:
	if _source_editor_integration == null or not object is Resource:
		return
	_source_editor_integration.open_text_source((object as Resource).resource_path)


func _register_settings() -> void:
	# Remove the obsolete project-independent setting from earlier GATE++ versions.
	# Auto-explicit is now configured per project through ProjectSettings.
	var editor_settings := EditorInterface.get_editor_settings()
	for obsolete_setting in ["gatepp/auto_explicit", "gatepp/features/auto_explicit"]:
		if editor_settings.has_setting(obsolete_setting):
			editor_settings.erase(obsolete_setting)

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

	const gdscript_port_setting := "gatepp/lsp/gdscript_port"
	const default_gdscript_port := 6005
	if not ProjectSettings.has_setting(gdscript_port_setting):
		ProjectSettings.set_setting(gdscript_port_setting, default_gdscript_port)
	ProjectSettings.set_initial_value(gdscript_port_setting, default_gdscript_port)
	ProjectSettings.add_property_info({
		"name": gdscript_port_setting,
		"type": TYPE_INT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "1,65535,1"
	})
	ProjectSettings.set_as_basic(gdscript_port_setting, false)

	const max_vector_dimensions_setting := "gatepp/vectors/max_dimensions"
	const default_max_vector_dimensions := 128
	if not ProjectSettings.has_setting(max_vector_dimensions_setting):
		ProjectSettings.set_setting(max_vector_dimensions_setting, default_max_vector_dimensions)
	ProjectSettings.set_initial_value(max_vector_dimensions_setting, default_max_vector_dimensions)
	ProjectSettings.add_property_info({
		"name": max_vector_dimensions_setting,
		"type": TYPE_INT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "1,65535,1"
	})
	ProjectSettings.set_as_basic(max_vector_dimensions_setting, true)

	const max_tick_cycles_setting := "gatepp/features/max_tick_cycles"
	const default_max_tick_cycles := TickCycleRegistry.DEFAULT_MAX_TICK_CYCLES
	if not ProjectSettings.has_setting(max_tick_cycles_setting):
		ProjectSettings.set_setting(max_tick_cycles_setting, ProjectSettings.get_setting("gatepp/max_tick_cycles", default_max_tick_cycles))
	if ProjectSettings.has_setting("gatepp/max_tick_cycles"):
		ProjectSettings.clear("gatepp/max_tick_cycles")
	ProjectSettings.set_initial_value(max_tick_cycles_setting, default_max_tick_cycles)
	ProjectSettings.add_property_info({
		"name": max_tick_cycles_setting,
		"type": TYPE_INT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "1,65535,1"
	})
	ProjectSettings.set_as_basic(max_tick_cycles_setting, true)

	const max_ticks_in_queue_setting := "gatepp/features/max_ticks_in_queue"
	const default_max_ticks_in_queue := 64
	if not ProjectSettings.has_setting(max_ticks_in_queue_setting):
		ProjectSettings.set_setting(max_ticks_in_queue_setting, ProjectSettings.get_setting("gatepp/max_ticks_in_queue", default_max_ticks_in_queue))
	if ProjectSettings.has_setting("gatepp/max_ticks_in_queue"):
		ProjectSettings.clear("gatepp/max_ticks_in_queue")
	ProjectSettings.set_initial_value(max_ticks_in_queue_setting, default_max_ticks_in_queue)
	ProjectSettings.add_property_info({
		"name": max_ticks_in_queue_setting,
		"type": TYPE_INT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "1,65535,1"
	})
	ProjectSettings.set_as_basic(max_ticks_in_queue_setting, true)

	const target_platform_setting := "gatepp/platform/target_platform"
	const default_target_platform := 0
	if not ProjectSettings.has_setting(target_platform_setting):
		ProjectSettings.set_setting(target_platform_setting, default_target_platform)
	ProjectSettings.set_initial_value(target_platform_setting, default_target_platform)
	ProjectSettings.add_property_info({
		"name": target_platform_setting,
		"type": TYPE_INT,
		"hint": PROPERTY_HINT_ENUM,
		"hint_string": "Automatic,Windows,macOS,Linux,Android,iOS"
	})
	ProjectSettings.set_as_basic(target_platform_setting, true)

	const auto_explicit_setting := "gatepp/features/auto_explicit"
	const default_auto_explicit := false
	if not ProjectSettings.has_setting(auto_explicit_setting):
		ProjectSettings.set_setting(auto_explicit_setting, ProjectSettings.get_setting("gatepp/auto_explicit", default_auto_explicit))
	if ProjectSettings.has_setting("gatepp/auto_explicit"):
		ProjectSettings.clear("gatepp/auto_explicit")
	ProjectSettings.set_initial_value(auto_explicit_setting, default_auto_explicit)
	ProjectSettings.add_property_info({
		"name": auto_explicit_setting,
		"type": TYPE_BOOL
	})
	ProjectSettings.set_as_basic(auto_explicit_setting, true)



func _process(delta: float) -> void:
	_ensure_lsp_server()
	if not _initial_build_complete:
		_build_project()
		return
	var current_target_platform := _get_editor_target_platform()
	if current_target_platform != _last_editor_target_platform:
		_build_project()
		return
	_poll_elapsed += delta
	if _poll_elapsed < SOURCE_POLL_INTERVAL:
		return

	_poll_elapsed = 0.0

	# Godot may not emit filesystem_changed for unrecognized source extensions.
	# Compare source fingerprints before requesting a full build. This also catches
	# same-size edits made within the filesystem timestamp's resolution.
	if _file_system != null and _file_system.is_scanning():
		return

	var snapshot := _source_snapshot(Builder.find_gatepp_files("res://"))
	if snapshot != _last_source_snapshot:
		_build_project()


func _gate_lsp_is_available() -> bool:
	var root := get_tree().root
	var gate_server := root.find_child("GateLanguageServer", true, false)
	return gate_server != null and gate_server.has_method("is_listening") and bool(gate_server.call("is_listening"))


func _ensure_lsp_server() -> void:
	if _gate_lsp_is_available():
		if _lsp_server != null:
			remove_child(_lsp_server)
			_lsp_server.free()
			_lsp_server = null
		return
	if _lsp_server != null or _lsp_server_pending:
		return
	if not bool(ProjectSettings.get_setting("gatepp/lsp/enabled", false)):
		return
	_lsp_server_pending = true
	_create_lsp_server.call_deferred()


func _create_lsp_server() -> void:
	_lsp_server_pending = false
	if _gate_lsp_is_available():
		return
	if _lsp_server != null or not bool(ProjectSettings.get_setting("gatepp/lsp/enabled", false)):
		return
	var lsp_script := load("res://addons/gatepp/editor/lsp_server.gd") as Script
	if lsp_script == null:
		push_error("GATE++: Could not load the LSP server script.")
		return
	_lsp_server = lsp_script.new() as Node
	add_child(_lsp_server)
	if _native_documentation_bridge != null:
		_native_documentation_bridge.set("lsp_server", _lsp_server)
		_native_documentation_bridge.set("lsp_provider", _lsp_provider)



func _register_lsp_provider() -> void:
	var registry_path := "res://addons/gate/editor/lsp_registry.gd"
	if not ResourceLoader.exists(registry_path):
		return
	_lsp_provider = LspProvider.new()
	var registry: Script = load(registry_path) as Script
	if registry == null or not bool(registry.call("register_provider", "gatepp", _lsp_provider)):
		_lsp_provider = null
		push_warning("GATE++: Could not register its dialect with GATE's language server.")
		return
	registry.call("register_provider", "door", _lsp_provider)
	if _native_documentation_bridge != null:
		_native_documentation_bridge.set("lsp_provider", _lsp_provider)


func _unregister_lsp_provider() -> void:
	if _lsp_provider == null:
		return
	var registry_path := "res://addons/gate/editor/lsp_registry.gd"
	if ResourceLoader.exists(registry_path):
		var registry: Script = load(registry_path) as Script
		if registry != null:
			registry.call("unregister_provider", "gatepp", _lsp_provider)
			registry.call("unregister_provider", "door", _lsp_provider)
	if _native_documentation_bridge != null:
		_native_documentation_bridge.set("lsp_provider", null)
	_lsp_provider = null


func _ensure_generated_diagnostics_bridge() -> void:
	if _native_documentation_bridge != null:
		return
	_native_documentation_bridge = NativeDocumentationBridge.new()
	if _lsp_server != null:
		_native_documentation_bridge.set("lsp_server", _lsp_server)
	if _lsp_provider != null:
		_native_documentation_bridge.set("lsp_provider", _lsp_provider)
	add_child(_native_documentation_bridge)


func _source_snapshot(files: PackedStringArray) -> Dictionary:
	var snapshot: Dictionary = {}
	for source_path in files:
		snapshot[source_path] = FileAccess.get_md5(source_path)
	for header_path in Builder.find_door_files("res://"):
		snapshot[header_path] = FileAccess.get_md5(header_path)
	return snapshot


func _on_filesystem_changed() -> void:
	if not _initial_build_complete:
		return
	if _compiling:
		_rescan_pending = true
		return

	_build_project()


func _restore_host_platform_build() -> void:
	if is_inside_tree():
		_build_project()


func _get_editor_target_platform() -> String:
	return PlatformAnnotationConverter.editor_target_platform(
		int(ProjectSettings.get_setting("gatepp/platform/target_platform", 0))
	)


func _recompile_all() -> void:
	_build_project(true)


func _build_project(force_rebuild: bool = false) -> void:
	if _compiling:
		return

	_ensure_door_header_uids()
	_compiling = true
	var target_platform := _get_editor_target_platform()
	var result: Dictionary = Builder.build_all("res://", false, target_platform, force_rebuild)
	_compiling = false
	_last_editor_target_platform = target_platform
	_refresh_generated_diagnostic_targets(result)
	_last_source_snapshot = _source_snapshot(result.get("files", PackedStringArray()))
	_initial_build_complete = true

	var built: PackedStringArray = result.get("built", PackedStringArray())
	var unchanged: PackedStringArray = result.get("unchanged", PackedStringArray())
	var failed: PackedStringArray = result.get("failed", PackedStringArray())
	var removed: PackedStringArray = result.get("removed", PackedStringArray())

	_removed_paths.append_array(removed)
	_forget_removed.call_deferred()

	_sync_tick_cycle_registry(built, failed, result.get("source_index", {}))
	_sync_autoloads(failed, result.get("source_index", {}))

	if not failed.is_empty():
		push_error(
			"GATE++: Failed to build %d source file(s):\\n%s"
			% [failed.size(), "\n".join(failed)]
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


func _refresh_generated_diagnostic_targets(result: Dictionary) -> void:
	if _native_documentation_bridge == null:
		return
	var source_index: Dictionary = result.get("source_index", {})
	var failed: PackedStringArray = result.get("failed", PackedStringArray())
	var generated_scripts := PackedStringArray()
	for source_path in result.get("files", PackedStringArray()):
		var gate_path := Builder.get_output_path(String(source_path), "res://", source_index)
		if gate_path.is_empty():
			continue
		var group := Builder._get_multi_group(String(source_path), "res://", {}, source_index)
		var primary_source := String(group.get("primary", source_path))
		if failed.has(primary_source):
			continue
		var script_path := gate_path.trim_suffix(".gate") + ".gd"
		if not generated_scripts.has(script_path):
			generated_scripts.append(script_path)
	_native_documentation_bridge.call("set_generated_scripts", generated_scripts)


func _sync_tick_cycle_registry(built: PackedStringArray, failed: PackedStringArray, source_index: Dictionary) -> void:
	# A failed build must not replace declarations from the last successful build.
	if not failed.is_empty():
		return

	var configured_limit := int(
		ProjectSettings.get_setting(
			"gatepp/features/max_tick_cycles",
			TickCycleRegistry.DEFAULT_MAX_TICK_CYCLES
		)
	)
	if configured_limit != _tick_cycle_registry.max_tick_cycles:
		var limit_result: Dictionary = _tick_cycle_registry.set_max_tick_cycles(configured_limit)
		if not bool(limit_result.get("success", false)):
			if _last_tick_cycle_limit_error != configured_limit:
				push_error("GATE++: %s" % String(limit_result.get("message", "Invalid Max Tick Cycles setting.")))
				_last_tick_cycle_limit_error = configured_limit
			return
		_last_tick_cycle_limit_error = -1

	var resources: Dictionary = {}
	var runtime_cycles: Dictionary = {}
	var runtime_scripts: Dictionary = {}
	for source_path in source_index.get("files", PackedStringArray()):
		var source := String(source_index.get("texts", {}).get(source_path, ""))
		var door_result: Dictionary = DoorHeaderProcessor.expand(source, String(source_path))
		if not bool(door_result.get("success", false)):
			push_error(
				"GATE++: %s (line %d) in %s"
				% [
					String(door_result.get("message", "Door Header expansion failed.")),
					int(door_result.get("line", 0)),
					String(door_result.get("source", source_path))
				]
			)
			return
		var platform_result: Dictionary = PlatformAnnotationConverter.convert(
			String(door_result.get("output", source)),
			_get_editor_target_platform(),
			door_result.get("line_origins", [])
		)
		if not bool(platform_result.get("success", false)):
			push_error(
				"GATE++: %s (line %d) in %s"
				% [
					String(platform_result.get("message", "Platform annotation filtering failed.")),
					int(platform_result.get("line", 0)),
					source_path
				]
			)
			return
		source = String(platform_result.get("output", source))
		var parsed: Dictionary = TickCycleDeclarationParser.parse(source)
		if not bool(parsed.get("success", false)):
			push_error(
				"GATE++: %s (line %d) in %s"
				% [
					String(parsed.get("message", "Tick cycle declaration parsing failed.")),
					int(parsed.get("line", 0)),
					source_path
				]
			)
			return

		var names: PackedStringArray = parsed.get("cycle_names", PackedStringArray())
		var declarations: Array = parsed.get("cycle_declarations", [])
		var tick_functions_result: Dictionary = TickFunctionConverter.convert(source)
		if not bool(tick_functions_result.get("success", false)):
			push_error("GATE++: %s (line %d) in %s" % [String(tick_functions_result.get("message", "Tick function parsing failed.")), int(tick_functions_result.get("line", 0)), source_path])
			return
		var tick_functions: PackedStringArray = tick_functions_result.get("tick_functions", PackedStringArray())
		for declaration in declarations:
			var cycle_name := String(declaration.get("name", ""))
			runtime_cycles[cycle_name] = float(declaration.get("interval", 0.0))
		if names.is_empty() and tick_functions.is_empty():
			continue

		var gate_path := Builder.get_output_path(source_path, "res://", source_index)
		if gate_path.is_empty():
			push_error("GATE++: Could not determine generated output for %s." % source_path)
			return
		var generated_script := gate_path.get_basename() + ".gd"
		if not FileAccess.file_exists(generated_script):
			# GATE may not have generated the .gd yet. Keep the last good registry
			# and retry on the next editor poll.
			return
		if not tick_functions.is_empty():
			# Runtime loading of a .gatepp resource can leave the Script's
			# resource_path pointing at the source file rather than the generated
			# .gd file. Register both identities so the scheduler can recognize
			# the participant regardless of which path Godot assigns.
			for script_path in [generated_script, source_path]:
				if not runtime_scripts.has(script_path):
					runtime_scripts[script_path] = []
				for function_name in tick_functions:
					if function_name not in runtime_scripts[script_path]:
						runtime_scripts[script_path].append(function_name)
		if names.is_empty():
			continue
		var uid := ResourceLoader.get_resource_uid(generated_script)
		if uid == ResourceUID.INVALID_ID:
			return

		var identity := ResourceUID.id_to_text(uid)
		if not resources.has(identity):
			resources[identity] = {
				"source_path": source_path,
				"source_declarations": {},
				"cycle_names": []
			}
		var entry: Dictionary = resources[identity]
		entry["source_declarations"][source_path] = Array(names)
		for cycle_name in names:
			entry["cycle_names"].append(String(cycle_name))

	var rebuild_result: Dictionary = _tick_cycle_registry.rebuild_resources(resources)
	if not bool(rebuild_result.get("success", false)):
		var registry_error := String(
			rebuild_result.get("message", "Could not rebuild the tick cycle registry.")
		)
		if registry_error != _last_tick_cycle_registry_error:
			push_error("GATE++: %s" % registry_error)
			_last_tick_cycle_registry_error = registry_error
		return
	_last_tick_cycle_registry_error = ""

	var save_error := _tick_cycle_registry.save_to_file(TICK_CYCLE_REGISTRY_PATH)
	if save_error != OK:
		push_error("GATE++: Could not persist tick-cycle registry: %s" % error_string(save_error))
		return
	_tick_cycle_registry_initialized = true
	var runtime_declarations: Array[Dictionary] = []
	var runtime_names := PackedStringArray()
	for cycle_name in runtime_cycles:
		runtime_names.append(String(cycle_name))
	runtime_names.sort()
	for cycle_name in runtime_names:
		runtime_declarations.append({
			"name": String(cycle_name),
			"interval": float(runtime_cycles[cycle_name])
		})
	var manifest_directory_error := DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(TICK_CYCLE_RUNTIME_MANIFEST_PATH.get_base_dir())
	)
	if manifest_directory_error != OK:
		push_error("GATE++: Could not create the tick-cycle runtime manifest directory.")
		return
	var runtime_script_data: Dictionary = {}
	var script_paths := PackedStringArray()
	for script_path in runtime_scripts:
		script_paths.append(String(script_path))
	script_paths.sort()
	for script_path in script_paths:
		var function_names: Array = runtime_scripts[script_path]
		function_names.sort()
		runtime_script_data[script_path] = function_names
	var manifest_content := JSON.stringify({"version": 1, "cycles": runtime_declarations, "scripts": runtime_script_data}, "\t")
	if FileAccess.file_exists(TICK_CYCLE_RUNTIME_MANIFEST_PATH):
		if FileAccess.get_file_as_string(TICK_CYCLE_RUNTIME_MANIFEST_PATH) == manifest_content:
			return
	var manifest_file := FileAccess.open(TICK_CYCLE_RUNTIME_MANIFEST_PATH, FileAccess.WRITE)
	if manifest_file == null:
		push_error("GATE++: Could not write the tick-cycle runtime manifest.")
		return
	manifest_file.store_string(manifest_content)
	manifest_file.close()


func _sync_autoloads(failed: PackedStringArray, source_index: Dictionary) -> void:
	if not failed.is_empty():
		return

	var changed := false
	var processed_groups: Dictionary = {}
	for source_path in source_index.get("files", PackedStringArray()):
		var group: Dictionary = Builder._get_multi_group(source_path, "res://", {}, source_index)
		if not bool(group.get("success", false)):
			continue
		var primary := String(group.get("primary", source_path))
		if processed_groups.has(primary):
			continue
		processed_groups[primary] = true

		var build_source: Dictionary = Builder._get_build_source(primary, "res://", {}, source_index)
		if not bool(build_source.get("success", false)):
			continue
		var annotation_result: Dictionary = AutoloadAnnotationConverter.convert(String(build_source.get("source", "")))
		if not bool(annotation_result.get("success", false)) or not bool(annotation_result.get("autoload", false)):
			continue

		var autoload_name := AutoloadRegistry.get_autoload_name(primary)
		var gate_path := Builder.get_output_path(primary, "res://", source_index)
		if gate_path.is_empty():
			push_warning("GATE++: Could not determine generated output for autoload '%s'." % autoload_name)
			continue
		var script_path := gate_path.trim_suffix(".gate") + ".gd"
		var registration: Dictionary = AutoloadRegistry.register_autoload(
			autoload_name,
			script_path,
			bool(annotation_result.get("force", false))
		)
		if not bool(registration.get("success", false)):
			push_warning("GATE++: %s" % String(registration.get("message", "Could not register autoload.")))
			continue
		changed = changed or bool(registration.get("changed", false))

	if changed:
		var save_error := ProjectSettings.save()
		if save_error != OK:
			push_error("GATE++: Could not save autoload project settings: %s" % error_string(save_error))


func _install_resource_loader_autoload() -> void:
	var setting_path := "autoload/" + RESOURCE_LOADER_AUTOLOAD
	if ProjectSettings.has_setting(setting_path):
		var existing := String(ProjectSettings.get_setting(setting_path)).trim_prefix("*")
		if existing != RESOURCE_LOADER_AUTOLOAD_PATH:
			push_warning(
				"GATE++: The %s autoload name is already used; .gatepp runtime loading is disabled."
				% RESOURCE_LOADER_AUTOLOAD
			)
		return
	add_autoload_singleton(RESOURCE_LOADER_AUTOLOAD, RESOURCE_LOADER_AUTOLOAD_PATH)


func _install_tick_scheduler_autoload() -> void:
	var setting_path := "autoload/" + TICK_SCHEDULER_AUTOLOAD
	if ProjectSettings.has_setting(setting_path):
		var existing := String(ProjectSettings.get_setting(setting_path)).trim_prefix("*")
		if existing != TICK_SCHEDULER_PATH:
			push_warning(
				"GATE++: The %s autoload name is already used; custom tick cycles are disabled."
				% TICK_SCHEDULER_AUTOLOAD
			)
		return
	add_autoload_singleton(TICK_SCHEDULER_AUTOLOAD, TICK_SCHEDULER_PATH)


func _ensure_door_header_uids() -> void:
	var result: Dictionary = DoorHeaderUIDManager.ensure_project_uids("res://")
	if not result.get("assigned", PackedStringArray()).is_empty() and _file_system != null and not _file_system.is_scanning():
		_file_system.scan.call_deferred()
	for path in result.get("assigned", PackedStringArray()):
		print("GATE++: Assigned Door Header UID: ", path)
	for path in result.get("failed", PackedStringArray()):
		push_warning("GATE++: Could not assign a UID to Door Header: %s" % path)


func _cleanup_intermediate_uids() -> void:
	if _remove_intermediate_uids("res://") and _file_system != null:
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
