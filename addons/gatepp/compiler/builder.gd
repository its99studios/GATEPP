@tool
class_name GATEPPBuilder
extends RefCounted

const IGNORE_DIRS := ["addons", ".godot", ".git", ".import"]
const BUILD_DIR := "gatepp_build"
const CACHE_FILE := ".build_cache.json"

const BlockConverter := preload("res://addons/gatepp/compiler/block_converter.gd")
const FunctionConverter := preload("res://addons/gatepp/compiler/function_converter.gd")
const ExplicitConverter := preload("res://addons/gatepp/compiler/explicit_converter.gd")
const AccessModifierConverter := preload("res://addons/gatepp/compiler/access_modifier_converter.gd")
const AutoinitConverter := preload("res://addons/gatepp/compiler/autoinit_converter.gd")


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

	var explicit_result: Dictionary = ExplicitConverter.convert(source)
	if not bool(explicit_result.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [String(explicit_result.get("message", "Explicit declaration validation failed.")), int(explicit_result.get("line", 0))]
			)
		return ERR_PARSE_ERROR

	var autoinit_result: Dictionary = AutoinitConverter.convert(String(explicit_result["output"]))
	if not bool(autoinit_result.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [String(autoinit_result.get("message", "@autoinit conversion failed.")), int(autoinit_result.get("line", 0))]
			)
		return ERR_PARSE_ERROR

	var access_converted := AccessModifierConverter.convert(String(autoinit_result["output"]))
	var function_converted := FunctionConverter.convert(access_converted)
	var converter := BlockConverter.new()
	var output := converter.convert(function_converted)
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
	var previous_hashes := _load_cache(project_root)
	var current_hashes: Dictionary = {}
	var built := PackedStringArray()
	var unchanged := PackedStringArray()
	var failed := PackedStringArray()
	var removed_paths := PackedStringArray()

	for source_path in files:
		var relative_path := _relative_source_path(source_path, project_root)
		if relative_path.is_empty():
			failed.append(source_path)
			continue

		var source_hash := FileAccess.get_md5(source_path)
		var output_path := get_output_path(source_path, project_root)
		if output_path.is_empty():
			failed.append(source_path)
			continue

		if previous_hashes.get(relative_path, "") == source_hash \
		and FileAccess.file_exists(output_path):
			current_hashes[relative_path] = source_hash
			unchanged.append(source_path)
			continue

		var error := build_file(source_path, project_root, report_errors)
		if error == OK:
			current_hashes[relative_path] = source_hash
			built.append(source_path)
		else:
			failed.append(source_path)
			# Preserve the previous hash so a failed edit is retried next time.
			if previous_hashes.has(relative_path):
				current_hashes[relative_path] = previous_hashes[relative_path]

	for old_relative_path in previous_hashes:
		if current_hashes.has(old_relative_path) or files.has(
			project_root.path_join(String(old_relative_path))
		):
			continue

		var old_output := _output_path_from_relative(String(old_relative_path), project_root)
		if old_output.is_empty() or not FileAccess.file_exists(old_output):
			continue

		var remove_error := DirAccess.remove_absolute(
			ProjectSettings.globalize_path(old_output)
		)
		if remove_error == OK:
			removed_paths.append(old_output)
		elif report_errors:
			push_error("GATE++: Could not remove stale output: %s" % old_output)

	_save_cache(project_root, current_hashes)

	return {
		"built": built,
		"unchanged": unchanged,
		"failed": failed,
		"removed": removed_paths,
		"success": failed.is_empty()
	}


static func _relative_source_path(source_path: String, project_root: String) -> String:
	var normalized_root := project_root.simplify_path().trim_suffix("/") + "/"
	var normalized_source := source_path.simplify_path()
	if not normalized_source.begins_with(normalized_root):
		return ""

	var relative_path := normalized_source.trim_prefix(normalized_root)
	if not relative_path.ends_with(".gatepp") or relative_path.begins_with("../"):
		return ""

	return relative_path


static func _output_path_from_relative(relative_path: String, project_root: String) -> String:
	if relative_path.is_empty() or relative_path.begins_with("/") \
	or relative_path.begins_with("../") or relative_path.contains("/../"):
		return ""

	if not relative_path.ends_with(".gatepp"):
		return ""

	return project_root.path_join(BUILD_DIR).path_join(
		relative_path.trim_suffix(".gatepp") + ".gate"
	)


static func _cache_path(project_root: String) -> String:
	return project_root.path_join(BUILD_DIR).path_join(CACHE_FILE)


static func _load_cache(project_root: String) -> Dictionary:
	var path := _cache_path(project_root)
	if not FileAccess.file_exists(path):
		return {}

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}

	var json := JSON.new()
	var parse_error := json.parse(file.get_as_text())
	file.close()
	if parse_error != OK or not json.data is Dictionary:
		push_warning("GATE++: Build cache is invalid; rebuilding sources.")
		return {}

	var hashes: Dictionary = {}
	for key in json.data:
		if key is String and json.data[key] is String:
			hashes[key] = json.data[key]
	return hashes


static func _save_cache(project_root: String, hashes: Dictionary) -> void:
	var path := _cache_path(project_root)
	var directory_error := DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(path.get_base_dir())
	)
	if directory_error != OK:
		push_error("GATE++: Could not create build cache directory.")
		return

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("GATE++: Could not write build cache: %s" % path)
		return

	file.store_string(JSON.stringify(hashes, "\t"))
	file.close()
