@tool
extends EditorExportPlugin

const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const PlatformAnnotationConverter := preload("res://addons/gatepp/compiler/platform_annotation_converter.gd")
const EXPORT_RECOMPILE_GUARD := "@if DEBUG || RELEASE\n@endif\n"

var restore_callback: Callable
var _build_failed := false
var _export_target_platform := ""
var _preset_name := ""


func _get_name() -> String:
	return "GATEPPPlatformAnnotations"


func _export_begin(
	features: PackedStringArray,
	is_debug: bool,
	path: String,
	flags: int
) -> void:
	_build_failed = false
	var preset := get_export_preset()
	var export_platform := get_export_platform()
	_preset_name = String(preset.get_preset_name()) if preset != null else "<unavailable>"
	var export_platform_name := String(export_platform.get_os_name()) if export_platform != null else ""

	_export_target_platform = PlatformAnnotationConverter.host_platform()
	var target_source := "host fallback"
	if not export_platform_name.is_empty():
		_export_target_platform = PlatformAnnotationConverter.normalize_platform(export_platform_name)
		target_source = "export preset"

	if _export_target_platform.is_empty():
		_export_target_platform = PlatformAnnotationConverter.host_platform()
		push_warning("GATE++ Export: Could not resolve the export platform; falling back to host platform.")

	print(
		"[GATE++ Export] BEGIN | preset='%s' | export_platform='%s' | target='%s' (%s) | debug=%s | path='%s' | features=[%s] | flags=%d"
		% [
			_preset_name,
			export_platform_name if not export_platform_name.is_empty() else "<unavailable>",
			_export_target_platform,
			target_source,
			str(is_debug),
			path,
			", ".join(features),
			flags
		]
	)

	var result: Dictionary = Builder.build_all("res://", true, _export_target_platform)
	var built: PackedStringArray = result.get("built", PackedStringArray())
	var unchanged: PackedStringArray = result.get("unchanged", PackedStringArray())
	var failed: PackedStringArray = result.get("failed", PackedStringArray())
	var files: PackedStringArray = result.get("files", PackedStringArray())
	var source_index: Dictionary = result.get("source_index", {})
	var marker_report := _inspect_export_recompile_guards(files, source_index)

	print(
		"[GATE++ Export] BUILD | target='%s' | success=%s | built=%d | unchanged=%d | failed=%d | sources=%d"
		% [
			_export_target_platform,
			str(failed.is_empty()),
			built.size(),
			unchanged.size(),
			failed.size(),
			files.size()
		]
	)
	print(
		"[GATE++ Export] RECOMPILE GUARD | found in %d/%d generated .gate file(s)"
		% [int(marker_report.get("found", 0)), int(marker_report.get("checked", 0))]
	)

	var guarded_paths: PackedStringArray = marker_report.get("paths", PackedStringArray())
	for guarded_path in guarded_paths:
		print("[GATE++ Export] RECOMPILE GUARD PRESENT | %s" % guarded_path)

	if failed.is_empty():
		print("[GATE++ Export] BUILD SUCCEEDED | GATE++ generated sources are ready for the export pipeline.")
		return

	_build_failed = true
	var failure_message := "Could not build GATE++ sources for %s:\n%s" % [
		_export_target_platform,
		"\n".join(failed)
	]
	push_error("GATE++ Export: " + failure_message)
	if export_platform != null:
		export_platform.add_message(
			EditorExportPlatform.EXPORT_MESSAGE_ERROR,
			"GATE++",
			failure_message
		)


func _inspect_export_recompile_guards(files: PackedStringArray, source_index: Dictionary) -> Dictionary:
	var checked_paths := {}
	var guarded_paths := PackedStringArray()
	for source_path in files:
		var gate_path := Builder.get_output_path(String(source_path), "res://", source_index)
		if gate_path.is_empty() or checked_paths.has(gate_path):
			continue
		checked_paths[gate_path] = true
		if not FileAccess.file_exists(gate_path):
			continue
		var file := FileAccess.open(gate_path, FileAccess.READ)
		if file == null:
			continue
		var starts_with_guard := file.get_as_text().begins_with(EXPORT_RECOMPILE_GUARD)
		file.close()
		if starts_with_guard:
			guarded_paths.append(gate_path)

	return {
		"checked": checked_paths.size(),
		"found": guarded_paths.size(),
		"paths": guarded_paths
	}


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if not _build_failed:
		return
	if path.begins_with("res://gatepp_build/"):
		skip()


func _export_end() -> void:
	var configured_editor_target := PlatformAnnotationConverter.editor_target_platform(
		int(ProjectSettings.get_setting("gatepp/platform/target_platform", 0))
	)
	print(
		"[GATE++ Export] END | preset='%s' | export_target='%s' | build_failed=%s"
		% [_preset_name, _export_target_platform, str(_build_failed)]
	)
	print(
		"[GATE++ Export] RESTORE | scheduling editor rebuild for configured target '%s'."
		% configured_editor_target
	)
	if restore_callback.is_valid():
		restore_callback.call_deferred()
	else:
		push_warning("GATE++ Export: No editor restore callback is registered; the editor build may remain on the export target.")
