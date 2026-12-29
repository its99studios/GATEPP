@tool
extends EditorExportPlugin

const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const PlatformAnnotationConverter := preload("res://addons/gatepp/compiler/platform_annotation_converter.gd")

var restore_callback: Callable
var _build_failed := false


func _get_name() -> String:
	return "GATEPPPlatformAnnotations"


func _export_begin(
	_features: PackedStringArray,
	_is_debug: bool,
	_path: String,
	_flags: int
) -> void:
	_build_failed = false
	var preset := get_export_preset()
	var export_platform := get_export_platform()
	var target_platform := PlatformAnnotationConverter.host_platform()
	if preset != null and export_platform != null:
		target_platform = PlatformAnnotationConverter.normalize_platform(export_platform.get_os_name())

	var result: Dictionary = Builder.build_all("res://", false, target_platform)
	var failed: PackedStringArray = result.get("failed", PackedStringArray())
	if failed.is_empty():
		return

	_build_failed = true
	if export_platform != null:
		export_platform.add_message(
			EditorExportPlatform.EXPORT_MESSAGE_ERROR,
			"GATE++",
			"Could not build GATE++ sources for %s:\n%s" % [
				target_platform,
				"\n".join(failed)
			]
		)


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if not _build_failed:
		return
	if path.begins_with("res://gatepp_build/"):
		skip()


func _export_end() -> void:
	if restore_callback.is_valid():
		restore_callback.call_deferred()
