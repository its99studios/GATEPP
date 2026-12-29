@tool
class_name GATEPPRuntimePathResolver
extends RefCounted

## Runtime-safe lookup for the generated script belonging to a .gatepp source.
## This deliberately does not preload the compiler or any editor-only tools.

const BUILD_DIR := "gatepp_build"
const IGNORE_DIRS := ["addons", ".godot", ".git", ".import"]


static func get_output_path(source_path: String, project_root: String = "res://") -> String:
	var resolved_source := source_path
	if resolved_source.begins_with("uid://"):
		resolved_source = ResourceUID.ensure_path(resolved_source)
	if resolved_source.is_empty() or not resolved_source.ends_with(".gatepp"):
		return ""

	var source_text := _read_source(resolved_source)
	if source_text.is_empty():
		# Exported PCKs may omit custom .gatepp source files after their
		# generated scripts have been included. Ordinary sources still have
		# a deterministic one-to-one output path, so do not require the
		# original source text just to resolve them at runtime.
		return _output_path_for_source(resolved_source, project_root)

	var source_info := _read_multi_declarations(source_text)
	var class_name_value := String(source_info.get("class_name", ""))
	if class_name_value.is_empty():
		if bool(source_info.get("has_multi", false)):
			return ""
		return _output_path_for_source(resolved_source, project_root)

	var candidates := PackedStringArray()
	_find_gatepp_files(project_root, candidates)
	var matching_files := PackedStringArray()
	var declarations: Dictionary = {}

	for candidate in candidates:
		var candidate_text := _read_source(candidate)
		if candidate_text.is_empty():
			continue
		var info := _read_multi_declarations(candidate_text)
		if String(info.get("class_name", "")) == class_name_value:
			matching_files.append(candidate)
			declarations[candidate] = info

	var primary_files := PackedStringArray()
	for candidate in matching_files:
		if bool(declarations[candidate].get("has_multi", false)):
			primary_files.append(candidate)

	if primary_files.is_empty():
		if bool(source_info.get("has_multi", false)):
			return ""
		return _output_path_for_source(resolved_source, project_root)
	if primary_files.size() != 1:
		return ""

	var primary := primary_files[0]
	if not bool(declarations[primary].get("has_extends", false)):
		return ""

	for candidate in matching_files:
		if candidate != primary and bool(declarations[candidate].get("has_extends", false)):
			return ""

	return _output_path_for_source(primary, project_root)


static func _output_path_for_source(source_path: String, project_root: String) -> String:
	var normalized_root := project_root.simplify_path().trim_suffix("/") + "/"
	var normalized_source := source_path.simplify_path()
	if not normalized_source.begins_with(normalized_root):
		return ""

	var relative_path := normalized_source.trim_prefix(normalized_root)
	if relative_path.is_empty() or relative_path.begins_with("../") or not relative_path.ends_with(".gatepp"):
		return ""

	return project_root.path_join(BUILD_DIR).path_join(
		relative_path.trim_suffix(".gatepp") + ".gate"
	)


static func _find_gatepp_files(directory: String, files: PackedStringArray) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		return

	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		var path := directory.path_join(entry)
		if dir.current_is_dir():
			if not entry.begins_with(".") and entry not in IGNORE_DIRS and _can_walk_into(path):
				_find_gatepp_files(path, files)
		elif entry.ends_with(".gatepp"):
			files.append(path)
		entry = dir.get_next()
	dir.list_dir_end()


static func _can_walk_into(directory: String) -> bool:
	return not FileAccess.file_exists(directory.path_join(".gdignore")) \
		and not FileAccess.file_exists(directory.path_join("project.godot"))


static func _read_source(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


static func _read_multi_declarations(source: String) -> Dictionary:
	var class_name_value := ""
	var has_multi := false
	var has_extends := false
	var class_pattern := RegEx.new()
	class_pattern.compile("^class_name\\s+([A-Za-z_][A-Za-z0-9_]*)")

	for line in source.split("\n"):
		if line.is_empty() or line.begins_with("#") or line.begins_with(" ") or line.begins_with("\t"):
			continue
		if line.begins_with("@multi"):
			has_multi = true
		elif line.begins_with("extends "):
			has_extends = true
		var class_match := class_pattern.search(line)
		if class_match != null:
			class_name_value = class_match.get_string(1)

	return {
		"class_name": class_name_value,
		"has_multi": has_multi,
		"has_extends": has_extends
	}
