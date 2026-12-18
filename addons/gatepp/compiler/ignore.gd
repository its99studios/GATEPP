@tool
class_name GATEPPIgnore
extends RefCounted

const IGNORE_FILE := ".gateignore"

var _patterns: PackedStringArray = []


func load_file(project_root: String) -> void:
	_patterns.clear()

	var path := project_root.path_join(IGNORE_FILE)
	if not FileAccess.file_exists(path):
		return

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("GATE++: Could not open .gateignore.")
		return

	while not file.eof_reached():
		var line := file.get_line().strip_edges()

		if line.is_empty() or line.begins_with("#"):
			continue

		_patterns.append(line)

func is_ignored(path: String, project_root: String) -> bool:
	var relative_path := path.simplify_path().trim_prefix(project_root.simplify_path()).trim_prefix("/")

	relative_path = relative_path.trim_prefix("/")
	relative_path = relative_path.replace("\\", "/")

	for pattern in _patterns:
		var normalized_pattern := pattern.replace("\\", "/")

		if normalized_pattern.ends_with("/"):
			var directory_pattern := normalized_pattern.trim_suffix("/")
			if relative_path == directory_pattern or relative_path.begins_with(directory_pattern + "/"):
				return true
		elif relative_path.match(normalized_pattern):
			return true

	return false