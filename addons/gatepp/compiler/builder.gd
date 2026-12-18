@tool
class_name GATEPPBuilder
extends RefCounted

const IGNORE_DIRS := ["addons", ".godot", ".git", ".import"]
const BUILD_DIR := ".gatepp_build"

const BlockConverter := preload("res://addons/gatepp/compiler/block_converter.gd")


static func find_gatepp_files(root: String) -> PackedStringArray:
	var files := PackedStringArray()
	var ignore := GATEPPIgnore.new()
	ignore.load_file(root)

	_find_gatepp_files(root, files, ignore, root)

	files.sort()
	return files


static func _find_gatepp_files(
	directory: String,
	files: PackedStringArray,
	ignore: GATEPPIgnore,
	root: String
) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		push_error("GATE++: Could not open directory: %s" % directory)
		return

	dir.list_dir_begin()
	var entry := dir.get_next()

	while not entry.is_empty():
		var path := directory.path_join(entry)

		if dir.current_is_dir():
			if not entry.begins_with(".") \
			and entry not in IGNORE_DIRS \
			and _can_walk_into(path):
				_find_gatepp_files(path, files, ignore, root)
		elif entry.ends_with(".gatepp"):
			if not ignore.is_ignored(path, root):
				files.append(path)

		entry = dir.get_next()

	dir.list_dir_end()


static func _can_walk_into(directory: String) -> bool:
	if FileAccess.file_exists(directory.path_join(".gdignore")):
		return false

	if FileAccess.file_exists(directory.path_join("project.godot")):
		return false

	return true


static func resolve_source_path(path_or_uid: String) -> String:
	if path_or_uid.begins_with("uid://"):
		return ResourceUID.ensure_path(path_or_uid)

	return path_or_uid


static func get_output_path(source_path: String, project_root: String) -> String:
	var resolved_source := resolve_source_path(source_path)
	if resolved_source.is_empty():
		return ""

	var normalized_root: String = project_root.simplify_path()
	if not normalized_root.ends_with("/"):
		normalized_root += "/"

	var normalized_source: String = resolved_source.simplify_path()
	if not normalized_source.begins_with(normalized_root):
		return ""

	var relative_path: String = normalized_source.trim_prefix(normalized_root)
	if relative_path.is_empty() or not relative_path.ends_with(".gatepp"):
		return ""

	var output_root := project_root.path_join(BUILD_DIR)
	var output_path := output_root.path_join(relative_path)
	return output_path.trim_suffix(".gatepp") + ".gate"


static func ensure_output_directory(output_path: String) -> Error:
	var directory := output_path.get_base_dir()
	return DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(directory)
	)


static func build_file(
	source_path: String,
	project_root: String = "res://",
	report_errors: bool = true
) -> Error:
	var resolved_source := resolve_source_path(source_path)
	if resolved_source.is_empty():
		if report_errors:
			push_error("GATE++: Could not resolve source UID: %s" % source_path)
		return ERR_DOES_NOT_EXIST

	if not resolved_source.ends_with(".gatepp"):
		if report_errors:
			push_error("GATE++: Source file must use the .gatepp extension: %s" % resolved_source)
		return ERR_INVALID_PARAMETER

	var source_file := FileAccess.open(resolved_source, FileAccess.READ)
	if source_file == null:
		if report_errors:
			push_error("GATE++: Could not read source file: %s" % resolved_source)
		return FileAccess.get_open_error()

	var source := source_file.get_as_text()
	source_file.close()

	var converter := BlockConverter.new()
	var output := converter.convert(source)
	var output_path := get_output_path(resolved_source, project_root)

	if output_path.is_empty():
		if report_errors:
			push_error("GATE++: Could not determine output path for: %s" % resolved_source)
		return ERR_INVALID_PARAMETER

	var directory_error := ensure_output_directory(output_path)
	if directory_error != OK:
		if report_errors:
			push_error("GATE++: Could not create output directory for: %s" % output_path)
		return directory_error

	var output_file := FileAccess.open(output_path, FileAccess.WRITE)
	if output_file == null:
		if report_errors:
			push_error("GATE++: Could not write output file: %s" % output_path)
		return FileAccess.get_open_error()

	output_file.store_string(output)
	output_file.close()

	return OK


static func build_all(project_root: String = "res://", report_errors: bool = true) -> Dictionary:
	var files := find_gatepp_files(project_root)
	var built := PackedStringArray()
	var failed := PackedStringArray()

	for source_path in files:
		var error := build_file(source_path, project_root, report_errors)
		if error == OK:
			built.append(source_path)
		else:
			failed.append(source_path)

	return {
		"built": built,
		"failed": failed,
		"success": failed.is_empty()
	}
