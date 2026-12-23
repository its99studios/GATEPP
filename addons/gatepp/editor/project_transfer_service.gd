@tool
class_name GATEPPProjectTransferService
extends RefCounted

## Renames eligible GDScript and GATE files to GATE++ files in place.

const AUTOMATIC_EXCLUDED_DIRECTORY := "gatepp_build"


func convert_project(project_root: String = "res://", excluded_paths: PackedStringArray = PackedStringArray()) -> Dictionary:
	var root := _normalize_root(project_root)
	if root.is_empty():
		return _failure("The project root must be a valid directory path.")

	if DirAccess.open(root) == null:
		return _failure("Could not open project directory: %s" % root)

	var normalized_exclusions := _normalize_exclusions(excluded_paths, root)
	var candidates := PackedStringArray()
	_collect_sources(root, root, normalized_exclusions, candidates)
	candidates.sort()

	var targets: Dictionary = {}
	for source_path in candidates:
		var target_path := source_path.get_basename() + ".gatepp"
		if not targets.has(target_path):
			targets[target_path] = PackedStringArray()
		var target_sources: PackedStringArray = targets[target_path]
		target_sources.append(source_path)
		targets[target_path] = target_sources

	var renamed := PackedStringArray()
	var existing := PackedStringArray()
	var conflicts := PackedStringArray()
	var failed := PackedStringArray()
	for target_path in targets:
		var sources: PackedStringArray = targets[target_path]
		if sources.size() != 1:
			conflicts.append_array(sources)
			continue

		var source_path: String = sources[0]
		var source_uid_path := source_path + ".uid"
		var target_uid_path := target_path + ".uid"
		if FileAccess.file_exists(target_path) or (
			FileAccess.file_exists(source_uid_path) and FileAccess.file_exists(target_uid_path)
		):
			existing.append(source_path)
			continue

		var rename_error := _rename_file(source_path, target_path, source_uid_path, target_uid_path)
		if rename_error == OK:
			renamed.append(target_path)
		else:
			failed.append(source_path + " -> " + target_path + " (" + error_string(rename_error) + ")")

	return {
		"success": failed.is_empty(),
		"scanned": candidates.size(),
		"renamed": renamed,
		"existing": existing,
		"conflicts": conflicts,
		"failed": failed
	}


func _collect_sources(
	directory_path: String,
	project_root: String,
	excluded_paths: PackedStringArray,
	candidates: PackedStringArray
) -> void:
	var directory := DirAccess.open(directory_path)
	if directory == null:
		return

	for file_name in directory.get_files():
		var extension := file_name.get_extension().to_lower()
		if extension not in ["gd", "gate"]:
			continue
		var source_path := directory_path.path_join(file_name).simplify_path()
		var relative_path := _relative_path(source_path, project_root)
		if not _is_excluded(relative_path, excluded_paths):
			candidates.append(source_path)

	for directory_name in directory.get_directories():
		var child_path := directory_path.path_join(directory_name).simplify_path()
		var relative_path := _relative_path(child_path, project_root)
		if relative_path == AUTOMATIC_EXCLUDED_DIRECTORY or relative_path.begins_with(AUTOMATIC_EXCLUDED_DIRECTORY + "/"):
			continue
		if _is_excluded(relative_path, excluded_paths):
			continue
		_collect_sources(child_path, project_root, excluded_paths, candidates)


func _rename_file(source_path: String, target_path: String, source_uid_path: String, target_uid_path: String) -> Error:
	var source_uid_exists := FileAccess.file_exists(source_uid_path)
	if source_uid_exists:
		var uid_error := DirAccess.rename_absolute(
			ProjectSettings.globalize_path(source_uid_path),
			ProjectSettings.globalize_path(target_uid_path)
		)
		if uid_error != OK:
			return uid_error

	var rename_error := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(source_path),
		ProjectSettings.globalize_path(target_path)
	)
	if rename_error != OK and source_uid_exists:
		DirAccess.rename_absolute(
			ProjectSettings.globalize_path(target_uid_path),
			ProjectSettings.globalize_path(source_uid_path)
		)
	return rename_error


func _normalize_root(project_root: String) -> String:
	var normalized := project_root.strip_edges().simplify_path()
	if normalized.is_empty():
		return ""
	if normalized.begins_with("res://"):
		return "res://" if normalized == "res://" else normalized.trim_suffix("/")
	return ""


func _normalize_exclusions(excluded_paths: PackedStringArray, project_root: String) -> PackedStringArray:
	var normalized := PackedStringArray()
	for exclusion in excluded_paths:
		var path := String(exclusion).strip_edges().replace("\\", "/")
		if path.is_empty():
			continue
		if path.begins_with(project_root):
			path = path.trim_prefix(project_root)
		elif path.begins_with("res://"):
			continue
		path = path.trim_prefix("./").trim_prefix("/")
		path = path.simplify_path().trim_suffix("/")
		if path == "." or path.is_empty() or path.begins_with("../"):
			continue
		if not normalized.has(path):
			normalized.append(path)
	return normalized


func _is_excluded(relative_path: String, excluded_paths: PackedStringArray) -> bool:
	for excluded_path in excluded_paths:
		if relative_path == excluded_path or relative_path.begins_with(excluded_path + "/"):
			return true
	return false


func _relative_path(path: String, project_root: String) -> String:
	var prefix := project_root.trim_suffix("/") + "/"
	if not path.begins_with(prefix):
		return ""
	return path.trim_prefix(prefix)


func _failure(message: String) -> Dictionary:
	return {
		"success": false,
		"scanned": 0,
		"renamed": PackedStringArray(),
		"existing": PackedStringArray(),
		"conflicts": PackedStringArray(),
		"failed": PackedStringArray([message])
	}
