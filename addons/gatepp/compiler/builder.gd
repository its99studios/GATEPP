@tool
class_name GATEPPBuilder
extends RefCounted

const IGNORE_DIRS := ["addons", ".godot", ".git", ".import"]
const BUILD_DIR := ".gatepp_build"

static func find_gatepp_files(root: String) -> PackedStringArray:
	var files := PackedStringArray()
	var ignore := GATEPPIgnore.new()
	ignore.load_file(root)

	_find_gatepp_files(root, files, ignore, root)

	return files

static func _find_gatepp_files(
	directory: String,
	files: PackedStringArray,
	ignore: GATEPPIgnore,
	root: String
) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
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
	if DirAccess.is_link(directory):
		return false

	if FileAccess.file_exists(directory.path_join(".gdignore")):
		return false

	if FileAccess.file_exists(directory.path_join("project.godot")):
		return false

	return true

static func get_output_path(source_path: String, project_root: String) -> String:
	var relative_path := project_root.simplify_path().path_to(source_path.simplify_path())
	var output_path := project_root.path_join(BUILD_DIR).path_join(relative_path)

	return output_path.trim_suffix(".gatepp") + ".gate"

static func ensure_output_directory(output_path: String) -> Error:
	var directory := output_path.get_base_dir()
	return DirAccess.make_dir_recursive_absolute(directory)