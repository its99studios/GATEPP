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
const StrictEqualityConverter := preload("res://addons/gatepp/compiler/strict_equality_converter.gd")
const MultiValueDictionaryConverter := preload("res://addons/gatepp/compiler/multi_value_dictionary_converter.gd")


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

	var group := _get_multi_group(resolved_source, project_root)
	if not bool(group.get("success", false)):
		return ""
	var output_source := String(group.get("primary", resolved_source))
	var relative_path := _relative_source_path(output_source, project_root)
	return _output_path_from_relative(relative_path, project_root)


static func _get_multi_group(source_path: String, project_root: String) -> Dictionary:
	var source_file := FileAccess.open(source_path, FileAccess.READ)
	if source_file == null:
		return {"success": true, "is_multi": false, "primary": source_path, "files": PackedStringArray([source_path])}
	var source_text := source_file.get_as_text()
	source_file.close()

	var source_info := _read_multi_declarations(source_text)
	var class_name_value := String(source_info.get("class_name", ""))
	var source_has_multi := bool(source_info.get("has_multi", false))
	if class_name_value.is_empty():
		if source_has_multi:
			return {"success": false, "error": "@multi requires a class_name declaration: %s" % source_path}
		return {"success": true, "is_multi": false, "primary": source_path, "files": PackedStringArray([source_path])}

	var matching_files := PackedStringArray()
	var declarations: Dictionary = {}
	for candidate in find_gatepp_files(project_root):
		var candidate_file := FileAccess.open(candidate, FileAccess.READ)
		if candidate_file == null:
			continue
		var candidate_text := candidate_file.get_as_text()
		candidate_file.close()
		var info := _read_multi_declarations(candidate_text)
		if String(info.get("class_name", "")) == class_name_value:
			matching_files.append(candidate)
			declarations[candidate] = info

	var primary_files := PackedStringArray()
	for candidate in matching_files:
		var info: Dictionary = declarations[candidate]
		if bool(info.get("has_multi", false)):
			primary_files.append(candidate)

	if primary_files.is_empty():
		if source_has_multi:
			return {"success": false, "error": "@multi could not identify a primary class file: %s" % source_path}
		return {"success": true, "is_multi": false, "primary": source_path, "files": PackedStringArray([source_path])}

	if primary_files.size() != 1:
		return {"success": false, "error": "A @multi class must have exactly one primary file: %s" % class_name_value}

	var primary := primary_files[0]
	var primary_info: Dictionary = declarations[primary]
	if not bool(primary_info.get("has_extends", false)):
		return {"success": false, "error": "The @multi primary file must declare extends: %s" % primary}
	if String(primary_info.get("class_name", "")).is_empty():
		return {"success": false, "error": "The @multi primary file must declare class_name: %s" % primary}

	for candidate in matching_files:
		if candidate == primary:
			continue
		var info: Dictionary = declarations[candidate]
		if bool(info.get("has_extends", false)):
			return {"success": false, "error": "Only the @multi primary file may declare extends: %s" % candidate}

	matching_files.sort()
	matching_files.erase(primary)
	matching_files.insert(0, primary)
	return {
		"success": true,
		"is_multi": true,
		"primary": primary,
		"files": matching_files,
		"class_name": class_name_value
	}


static func _read_multi_declarations(source: String) -> Dictionary:
	var class_name_value := ""
	var has_multi := false
	var has_extends := false
	var lines := source.split("\n")
	var class_pattern := RegEx.new()
	class_pattern.compile("^class_name\\s+([A-Za-z_][A-Za-z0-9_]*)")
	for line in lines:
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


static func _get_build_source(source_path: String, project_root: String) -> Dictionary:
	var group := _get_multi_group(source_path, project_root)
	if not bool(group.get("success", false)):
		return group
	if not bool(group.get("is_multi", false)):
		var file := FileAccess.open(source_path, FileAccess.READ)
		if file == null:
			return {"success": false, "error": "Could not read source file: %s" % source_path}
		var plain_source := file.get_as_text()
		file.close()
		return {"success": true, "source": plain_source, "primary": source_path, "files": group["files"]}

	var combined := ""
	var contributors: PackedStringArray = group["files"]
	for index in range(contributors.size()):
		var contributor := contributors[index]
		var file := FileAccess.open(contributor, FileAccess.READ)
		if file == null:
			return {"success": false, "error": "Could not read source file: %s" % contributor}
		var contributor_source := file.get_as_text()
		file.close()
		var output_lines := PackedStringArray()
		for line in contributor_source.split("\n"):
			if line.begins_with("@multi"):
				continue
			if index > 0 and line.begins_with("class_name "):
				continue
			output_lines.append(line)
		var cleaned := "\n".join(output_lines).strip_edges()
		if not cleaned.is_empty():
			if not combined.is_empty():
				combined += "\n\n"
			combined += cleaned
	return {
		"success": true,
		"source": combined,
		"primary": String(group["primary"]),
		"files": contributors
	}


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

	var build_source := _get_build_source(resolved_source, project_root)
	if not bool(build_source.get("success", false)):
		if report_errors:
			push_error("GATE++: %s" % String(build_source.get("error", "Could not prepare source.")))
		return ERR_PARSE_ERROR

	var source := String(build_source["source"])
	var explicit_result: Dictionary = ExplicitConverter.convert(source)
	if not bool(explicit_result.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [String(explicit_result.get("message", "Explicit declaration validation failed.")), int(explicit_result.get("line", 0))]
			)
		return ERR_PARSE_ERROR

	var multi_value_result: Dictionary = MultiValueDictionaryConverter.convert(String(explicit_result["output"]))
	if not bool(multi_value_result.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [String(multi_value_result.get("message", "Multi-value Dictionary conversion failed.")), int(multi_value_result.get("line", 0))]
			)
		return ERR_PARSE_ERROR

	var autoinit_result: Dictionary = AutoinitConverter.convert(String(multi_value_result["output"]))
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
	output = StrictEqualityConverter.convert(output)
	var output_source := String(build_source["primary"])
	var output_path := _output_path_from_relative(_relative_source_path(output_source, project_root), project_root)

	if output_path.is_empty():
		if report_errors:
			push_error("GATE++: Could not determine output path for: %s" % output_source)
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
	var processed_groups: Dictionary = {}

	for source_path in files:
		var relative_path := _relative_source_path(source_path, project_root)
		if relative_path.is_empty():
			failed.append(source_path)
			continue

		var group := _get_multi_group(source_path, project_root)
		if not bool(group.get("success", false)):
			failed.append(source_path)
			if report_errors:
				push_error("GATE++: %s" % String(group.get("error", "Invalid @multi declaration.")))
			if previous_hashes.has(relative_path):
				current_hashes[relative_path] = previous_hashes[relative_path]
			continue

		var group_files: PackedStringArray = group.get("files", PackedStringArray([source_path]))
		var primary := String(group.get("primary", source_path))
		if processed_groups.has(primary):
			continue
		processed_groups[primary] = true

		var group_unchanged := true
		var group_relatives := PackedStringArray()
		for member in group_files:
			group_relatives.append(_relative_source_path(member, project_root))
		var group_cache_key := "__multi_group__/" + _relative_source_path(primary, project_root)
		var group_membership_hash := "\n".join(group_relatives).sha256_text()
		if bool(group.get("is_multi", false)) and previous_hashes.get(group_cache_key, "") != group_membership_hash:
			group_unchanged = false
		for member in group_files:
			var member_relative := _relative_source_path(member, project_root)
			var member_hash := FileAccess.get_md5(member)
			if member_relative.is_empty() or previous_hashes.get(member_relative, "") != member_hash:
				group_unchanged = false
				break

		var output_path := _output_path_from_relative(_relative_source_path(primary, project_root), project_root)
		if group_unchanged and FileAccess.file_exists(output_path):
			for member in group_files:
				var member_relative := _relative_source_path(member, project_root)
				current_hashes[member_relative] = FileAccess.get_md5(member)
				unchanged.append(member)
			if bool(group.get("is_multi", false)):
				current_hashes[group_cache_key] = group_membership_hash
			continue

		var error := build_file(primary, project_root, report_errors)
		if error == OK:
			for member in group_files:
				var member_relative := _relative_source_path(member, project_root)
				current_hashes[member_relative] = FileAccess.get_md5(member)
				built.append(member)
			if bool(group.get("is_multi", false)):
				current_hashes[group_cache_key] = group_membership_hash
		else:
			for member in group_files:
				var member_relative := _relative_source_path(member, project_root)
				if previous_hashes.has(member_relative):
					current_hashes[member_relative] = previous_hashes[member_relative]
			failed.append(primary)

	for old_relative_path in previous_hashes:
		if current_hashes.has(old_relative_path) or files.has(project_root.path_join(String(old_relative_path))):
			continue

		var old_output := _output_path_from_relative(String(old_relative_path), project_root)
		if old_output.is_empty() or not FileAccess.file_exists(old_output):
			continue

		var remove_error := DirAccess.remove_absolute(ProjectSettings.globalize_path(old_output))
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
