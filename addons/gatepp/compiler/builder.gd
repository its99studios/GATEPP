@tool
class_name GATEPPBuilder
extends RefCounted

const IGNORE_DIRS := ["addons", ".godot", ".git", ".import"]
const BUILD_DIR := "gatepp_build"
const CACHE_FILE := ".build_cache.json"
const BUILD_PIPELINE_VERSION := "35"

const DoorHeaderProcessor := preload("res://addons/gatepp/compiler/door_header_processor.gd")
const AliasResolver := preload("res://addons/gatepp/compiler/alias_resolver.gd")
const AutoloadAnnotationConverter := preload("res://addons/gatepp/compiler/autoload_annotation_converter.gd")
const TransformerConverter := preload("res://addons/gatepp/compiler/transformer_converter.gd")
const VersioningConverter := preload("res://addons/gatepp/compiler/versioning_converter.gd")

const BlockConverter := preload("res://addons/gatepp/compiler/block_converter.gd")
const FunctionConverter := preload("res://addons/gatepp/compiler/function_converter.gd")
const IncompleteFunctionConverter := preload("res://addons/gatepp/compiler/incomplete_function_converter.gd")
const ParameterTypeGroupingConverter := preload("res://addons/gatepp/compiler/parameter_type_grouping_converter.gd")
const ExplicitConverter := preload("res://addons/gatepp/compiler/explicit_converter.gd")
const InferredVariableConverter := preload("res://addons/gatepp/compiler/inferred_variable_converter.gd")
const VectorShorthandConverter := preload("res://addons/gatepp/compiler/vector_shorthand_converter.gd")
const VectorNConverter := preload("res://addons/gatepp/compiler/vector_n_converter.gd")
const VectorNIndexingConverter := preload("res://addons/gatepp/compiler/vector_n_indexing_converter.gd")
const VectorNOperatorConverter := preload("res://addons/gatepp/compiler/vector_n_operator_converter.gd")
const NodeReferenceShorthandConverter := preload("res://addons/gatepp/compiler/node_reference_shorthand_converter.gd")
const GroupedVariableConverter := preload("res://addons/gatepp/compiler/grouped_variable_converter.gd")
const FunctionSpecificConstantConverter := preload("res://addons/gatepp/compiler/function_specific_constant_converter.gd")
const AccessModifierConverter := preload("res://addons/gatepp/compiler/access_modifier_converter.gd")
const AutoinitConverter := preload("res://addons/gatepp/compiler/autoinit_converter.gd")
const ExportStatsConverter := preload("res://addons/gatepp/compiler/export_stats_converter.gd")
const StrictEqualityConverter := preload("res://addons/gatepp/compiler/strict_equality_converter.gd")
const StringNameConverter := preload("res://addons/gatepp/compiler/string_name_converter.gd")
const BigIntLiteralConverter := preload("res://addons/gatepp/compiler/big_int_literal_converter.gd")
const BigIntExpressionConverter := preload("res://addons/gatepp/compiler/big_int_expression_converter.gd")
const BigIntTypeChecker := preload("res://addons/gatepp/compiler/big_int_type_checker.gd")
const PowerOperatorConverter := preload("res://addons/gatepp/compiler/power_operator_converter.gd")
const MultiValueDictionaryConverter := preload("res://addons/gatepp/compiler/multi_value_dictionary_converter.gd")
const UIDLiteralConverter := preload("res://addons/gatepp/compiler/uid_literal_converter.gd")
const TickCycleDeclarationParser := preload("res://addons/gatepp/compiler/tick_cycle_declaration_parser.gd")
const TickFunctionConverter := preload("res://addons/gatepp/compiler/tick_function_converter.gd")
const TickCycleApiConverter := preload("res://addons/gatepp/compiler/tick_cycle_api_converter.gd")
const IgnoreAnnotationConverter := preload("res://addons/gatepp/compiler/ignore_annotation_converter.gd")
const PlatformAnnotationConverter := preload("res://addons/gatepp/compiler/platform_annotation_converter.gd")


static func find_gatepp_files(root: String) -> PackedStringArray:
	var files := PackedStringArray()
	var ignore := GATEPPIgnore.new()
	ignore.load_file(root)
	_find_gatepp_files(root, files, ignore, root)
	files.sort()
	return files


static func find_door_files(root: String) -> PackedStringArray:
	var files := PackedStringArray()
	_find_files_with_extension(root, "door", files)
	files.sort()
	return files


static func _find_files_with_extension(directory: String, extension: String, files: PackedStringArray) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		var path := directory.path_join(entry)
		if dir.current_is_dir():
			if not entry.begins_with(".") and entry not in IGNORE_DIRS and _can_walk_into(path):
				_find_files_with_extension(path, extension, files)
		elif entry.get_extension().to_lower() == extension:
			files.append(path)
		entry = dir.get_next()
	dir.list_dir_end()


static func _build_source_index(files: PackedStringArray, overlays: Dictionary = {}) -> Dictionary:
	var indexed_files := files.duplicate()
	for overlay_path in overlays:
		var path := String(overlay_path)
		if path.get_extension().to_lower() == "gatepp" and not indexed_files.has(path):
			indexed_files.append(path)
	indexed_files.sort()
	var source_index := {
		"files": indexed_files,
		"texts": {},
		"declarations": {},
		"classes": {}
	}
	for source_path in indexed_files:
		var source_text := String(overlays[source_path]) if overlays.has(source_path) else FileAccess.get_file_as_string(source_path)
		source_index["texts"][source_path] = source_text
		var declarations := _read_multi_declarations(source_text)
		source_index["declarations"][source_path] = declarations
		var class_name_value := String(declarations.get("class_name", ""))
		if class_name_value.is_empty():
			continue
		var class_files: PackedStringArray = source_index["classes"].get(class_name_value, PackedStringArray())
		class_files.append(source_path)
		source_index["classes"][class_name_value] = class_files
	return source_index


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


static func get_output_path(source_path: String, project_root: String, source_index: Dictionary = {}) -> String:
	var resolved_source := resolve_source_path(source_path)
	if resolved_source.is_empty():
		return ""

	var group := _get_multi_group(resolved_source, project_root, {}, source_index)
	if not bool(group.get("success", false)):
		return ""
	var output_source := String(group.get("primary", resolved_source))
	var relative_path := _relative_source_path(output_source, project_root)
	return _output_path_from_relative(relative_path, project_root)


static func _get_multi_group(
	source_path: String,
	project_root: String,
	overlays: Dictionary = {},
	source_index: Dictionary = {}
) -> Dictionary:
	var source_text := _indexed_source_text(source_path, overlays, source_index)
	if source_text.is_empty() and not overlays.has(source_path) and not FileAccess.file_exists(source_path):
		return {"success": true, "is_multi": false, "primary": source_path, "files": PackedStringArray([source_path])}

	var source_info: Dictionary = source_index.get("declarations", {}).get(source_path, {})
	if source_info.is_empty():
		source_info = _read_multi_declarations(source_text)
	var class_name_value := String(source_info.get("class_name", ""))
	var source_has_multi := bool(source_info.get("has_multi", false))
	if class_name_value.is_empty():
		if source_has_multi:
			return {"success": false, "error": "@multi requires a class_name declaration: %s" % source_path}
		return {"success": true, "is_multi": false, "primary": source_path, "files": PackedStringArray([source_path])}

	var candidates: PackedStringArray
	if source_index.has("classes"):
		candidates = source_index["classes"].get(class_name_value, PackedStringArray())
	else:
		candidates = find_gatepp_files(project_root)
	var matching_files := PackedStringArray()
	var declarations: Dictionary = {}
	var indexed_classes := source_index.has("classes")
	for candidate in candidates:
		var info: Dictionary = source_index.get("declarations", {}).get(candidate, {})
		if not indexed_classes or info.is_empty():
			var candidate_text := _source_text(candidate, overlays)
			if candidate_text.is_empty() and not overlays.has(candidate) and not FileAccess.file_exists(candidate):
				continue
			info = _read_multi_declarations(candidate_text)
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


## Reads the client's unsaved overlay when one exists, otherwise the indexed project file.
static func _source_text(path: String, overlays: Dictionary) -> String:
	if overlays.has(path):
		return String(overlays[path])
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


static func _indexed_source_text(path: String, overlays: Dictionary, source_index: Dictionary) -> String:
	if overlays.has(path):
		return String(overlays[path])
	var indexed_texts: Dictionary = source_index.get("texts", {})
	if indexed_texts.has(path):
		return String(indexed_texts[path])
	return _source_text(path, overlays)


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


static func _get_build_source(
	source_path: String,
	project_root: String,
	overlays: Dictionary = {},
	source_index: Dictionary = {}
) -> Dictionary:
	var group := _get_multi_group(source_path, project_root, overlays, source_index)
	if not bool(group.get("success", false)):
		return group
	if not bool(group.get("is_multi", false)):
		var plain_source := _indexed_source_text(source_path, overlays, source_index)
		if plain_source.is_empty() and not overlays.has(source_path) and not FileAccess.file_exists(source_path):
			return {"success": false, "error": "Could not read source file: %s" % source_path}
		var plain_origins: Array = []
		for line_index in range(plain_source.split("\n", true).size()):
			plain_origins.append({"source": source_path, "line": line_index + 1, "scope": source_path})
		return {
			"success": true,
			"source": plain_source,
			"primary": source_path,
			"files": group["files"],
			"line_origins": plain_origins
		}

	var combined := ""
	var line_origins: Array = []
	var contributors: PackedStringArray = group["files"]
	for index in range(contributors.size()):
		var contributor := contributors[index]
		var contributor_source := _indexed_source_text(contributor, overlays, source_index)
		if contributor_source.is_empty() and not overlays.has(contributor) and not FileAccess.file_exists(contributor):
			return {"success": false, "error": "Could not read source file: %s" % contributor}
		var output_lines := PackedStringArray()
		var contributor_origins: Array = []
		var source_lines := contributor_source.split("\n", true)
		for line_index in range(source_lines.size()):
			var line: String = source_lines[line_index]
			if line.begins_with("@multi"):
				continue
			if index > 0 and line.begins_with("class_name "):
				continue
			output_lines.append(line)
			contributor_origins.append({"source": contributor, "line": line_index + 1, "scope": contributor})
		var cleaned := "\n".join(output_lines).strip_edges()
		if not cleaned.is_empty():
			if not combined.is_empty():
				combined += "\n\n"
				line_origins.append(null)
			combined += cleaned
			var first_line := 0
			var last_line := output_lines.size() - 1
			while first_line <= last_line and output_lines[first_line].strip_edges().is_empty():
				first_line += 1
			while last_line >= first_line and output_lines[last_line].strip_edges().is_empty():
				last_line -= 1
			for line_index in range(first_line, last_line + 1):
				line_origins.append(contributor_origins[line_index])
	return {
		"success": true,
		"source": combined,
		"primary": String(group["primary"]),
		"files": contributors,
		"line_origins": line_origins
	}


static func ensure_output_directory(output_path: String) -> Error:
	var directory := output_path.get_base_dir()
	return DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(directory)
	)


static func build_file(
	source_path: String,
	project_root: String = "res://",
	report_errors: bool = true,
	source_index: Dictionary = {},
	target_platform: String = ""
) -> Error:
	var effective_platform := PlatformAnnotationConverter.normalize_platform(target_platform)
	if effective_platform.is_empty():
		effective_platform = PlatformAnnotationConverter.host_platform()

	var resolved_source := resolve_source_path(source_path)
	if resolved_source.is_empty():
		if report_errors:
			push_error("GATE++: Could not resolve source UID: %s" % source_path)
		return ERR_DOES_NOT_EXIST

	if not resolved_source.ends_with(".gatepp"):
		if report_errors:
			push_error("GATE++: Source file must use the .gatepp extension: %s" % resolved_source)
		return ERR_INVALID_PARAMETER

	var build_source := _get_build_source(resolved_source, project_root, {}, source_index)
	if not bool(build_source.get("success", false)):
		if report_errors:
			push_error("GATE++: %s" % String(build_source.get("error", "Could not prepare source.")))
		return ERR_PARSE_ERROR

	var source := String(build_source["source"])
	var line_origins: Array = build_source.get("line_origins", [])
	var door_result: Dictionary = DoorHeaderProcessor.expand(source, resolved_source, {}, line_origins)
	if not bool(door_result.get("success", false)):
		if report_errors:
			push_error("GATE++: %s (line %d)" % [String(door_result.get("message", "Door Header expansion failed.")), int(door_result.get("line", 1))])
		return ERR_PARSE_ERROR
	source = String(door_result.get("output", source))
	line_origins = door_result.get("line_origins", line_origins)

	var platform_result: Dictionary = PlatformAnnotationConverter.convert(
		source,
		effective_platform,
		line_origins
	)
	if not bool(platform_result.get("success", false)):
		if report_errors:
			var platform_error_line := int(platform_result.get("line", 1))
			var platform_error_origin: Dictionary = (
				line_origins[platform_error_line - 1]
				if platform_error_line > 0
				and platform_error_line <= line_origins.size()
				and line_origins[platform_error_line - 1] is Dictionary
				else {}
			)
			push_error(
				"GATE++: %s (%s:%d)"
				% [
					String(platform_result.get("message", "Platform annotation filtering failed.")),
					String(platform_error_origin.get("source", resolved_source)),
					int(platform_error_origin.get("line", platform_error_line))
				]
			)
		return ERR_PARSE_ERROR
	source = String(platform_result.get("output", source))
	line_origins = platform_result.get("line_origins", line_origins)

	var ignore_result: Dictionary = IgnoreAnnotationConverter.convert(source, line_origins)
	if not bool(ignore_result.get("success", false)):
		if report_errors:
			push_error("GATE++: %s (line %d)" % [String(ignore_result.get("message", "Invalid @ignore annotation.")), int(ignore_result.get("line", 1))])
		return ERR_PARSE_ERROR
	var ignore_output := String(ignore_result.get("output", source))
	line_origins = ignore_result.get("line_origins", line_origins)
	source = ignore_output

	var alias_origins: Array = line_origins.duplicate()
	var alias_result: Dictionary = AliasResolver.resolve(source, line_origins)
	if not bool(alias_result.get("success", false)):
		if report_errors:
			var alias_error_line := int(alias_result.get("line", 1))
			var alias_error_origin: Dictionary = alias_origins[alias_error_line - 1] if alias_error_line > 0 and alias_error_line <= alias_origins.size() and alias_origins[alias_error_line - 1] is Dictionary else {}
			push_error(
				"GATE++: %s (%s:%d)"
				% [
					String(alias_result.get("message", "Alias resolution failed.")),
					String(alias_error_origin.get("source", resolved_source)),
					int(alias_error_origin.get("line", alias_error_line))
				]
			)
		return ERR_PARSE_ERROR
	if report_errors:
		var ignore_source_flags: Dictionary = ignore_result.get("source_flags", {})
		for alias_warning in alias_result.get("warning_diagnostics", []):
			var warning_line := int(alias_warning.get("line", 1))
			var warning_origin: Dictionary = alias_origins[warning_line - 1] if warning_line > 0 and warning_line <= alias_origins.size() and alias_origins[warning_line - 1] is Dictionary else {}
			var warning_source := String(warning_origin.get("source", resolved_source))
			if bool(ignore_source_flags.get(warning_source, {}).get("warn", false)):
				continue
			push_warning(
				"GATE++: %s (%s:%d)"
				% [
					String(alias_warning.get("message", "Alias chain detected.")),
					String(warning_origin.get("source", resolved_source)),
					int(warning_origin.get("line", warning_line))
				]
			)
	var alias_output := String(alias_result.get("output", source))
	line_origins = _remap_line_origins(source, alias_output, line_origins)
	source = alias_output

	var autoload_result: Dictionary = AutoloadAnnotationConverter.convert(source)
	if not bool(autoload_result.get("success", false)):
		if report_errors:
			push_error("GATE++: %s (line %d)" % [String(autoload_result.get("message", "Autoload annotation validation failed.")), int(autoload_result.get("line", 0))])
		return ERR_PARSE_ERROR
	var autoload_output := String(autoload_result.get("output", source))
	line_origins = _remap_line_origins(source, autoload_output, line_origins)
	source = autoload_output

	var tick_cycle_result: Dictionary = TickCycleDeclarationParser.parse(source)
	if not bool(tick_cycle_result.get("success", false)):
		if report_errors:
			push_error("GATE++: %s (line %d)" % [String(tick_cycle_result.get("message", "Invalid @tick_cycle() declaration.")), int(tick_cycle_result.get("line", 0))])
		return ERR_PARSE_ERROR
	source = String(tick_cycle_result.get("output", source))

	var uid_result: Dictionary = UIDLiteralConverter.convert(source)
	if not bool(uid_result.get("success", false)):
		if report_errors:
			push_error("GATE++: %s (line %d)" % [String(uid_result.get("message", "Invalid resource UID literal.")), int(uid_result.get("line", 0))])
		return ERR_PARSE_ERROR
	var uid_output := String(uid_result.get("output", source))
	line_origins = _remap_line_origins(source, uid_output, line_origins)
	source = uid_output

	var bigint_type_result: Dictionary = BigIntTypeChecker.check(source)
	if not bool(bigint_type_result.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [String(bigint_type_result.get("message", "BigInt type checking failed.")), int(bigint_type_result.get("line", 0))]
			)
		return ERR_PARSE_ERROR

	source = PowerOperatorConverter.convert(source)
	source = BigIntExpressionConverter.convert(source)
	var bigint_output := BigIntLiteralConverter.convert(source)
	line_origins = _remap_line_origins(source, bigint_output, line_origins)
	source = bigint_output

	var node_reference_result: Dictionary = NodeReferenceShorthandConverter.convert(source)
	if not bool(node_reference_result.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [
					String(node_reference_result.get("message", "Node Reference Shorthand conversion failed.")),
					int(node_reference_result.get("line", 0))
				]
			)
		return ERR_PARSE_ERROR
	var node_reference_output := String(node_reference_result.get("output", source))
	line_origins = _remap_line_origins(source, node_reference_output, line_origins)
	source = node_reference_output

	var grouped_variable_result: Dictionary = GroupedVariableConverter.convert(source)
	if not bool(grouped_variable_result.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [
					String(grouped_variable_result.get("message", "Grouped variable declaration conversion failed.")),
					int(grouped_variable_result.get("line", 0))
				]
			)
		return ERR_PARSE_ERROR
	var grouped_variable_output := String(grouped_variable_result.get("output", source))
	line_origins = _remap_line_origins(source, grouped_variable_output, line_origins)
	source = grouped_variable_output

	var function_specific_result: Dictionary = FunctionSpecificConstantConverter.convert(source)
	if not bool(function_specific_result.get("success", false)):
		if report_errors:
			push_error("GATE++: %s (line %d)" % [String(function_specific_result.get("message", "Function-specific constant conversion failed.")), int(function_specific_result.get("line", 0))])
		return ERR_PARSE_ERROR
	var function_specific_output := String(function_specific_result.get("output", source))
	line_origins = _remap_line_origins(source, function_specific_output, line_origins)
	source = function_specific_output

	var explicit_result: Dictionary = ExplicitConverter.convert(source)
	if not bool(explicit_result.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [String(explicit_result.get("message", "Explicit declaration validation failed.")), int(explicit_result.get("line", 0))]
			)
		return ERR_PARSE_ERROR

	var converted_source := String(explicit_result["output"])
	line_origins = _remap_line_origins(source, converted_source, line_origins)
	source = converted_source
	source = InferredVariableConverter.convert(source)
	source = VectorShorthandConverter.convert(source)
	var vector_n_validation: Dictionary = VectorNConverter.validate(source)
	if not bool(vector_n_validation.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [String(vector_n_validation.get("message", "Invalid VectorN constructor.")), int(vector_n_validation.get("line", 1))]
			)
		return ERR_PARSE_ERROR
	var vector_n_output := VectorNConverter.convert(source)
	line_origins = _remap_line_origins(source, vector_n_output, line_origins)
	source = vector_n_output
	var vector_n_indexing_output := VectorNIndexingConverter.convert(source)
	line_origins = _remap_line_origins(source, vector_n_indexing_output, line_origins)
	source = vector_n_indexing_output
	var vector_n_operator_validation: Dictionary = VectorNOperatorConverter.validate(source)
	if not bool(vector_n_operator_validation.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [String(vector_n_operator_validation.get("message", "Vector dimension mismatch.")), int(vector_n_operator_validation.get("line", 1))]
			)
		return ERR_PARSE_ERROR
	var vector_n_operator_output := VectorNOperatorConverter.convert(source)
	line_origins = _remap_line_origins(source, vector_n_operator_output, line_origins)
	source = vector_n_operator_output

	var multi_value_result: Dictionary = MultiValueDictionaryConverter.convert(source)
	if not bool(multi_value_result.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [String(multi_value_result.get("message", "Multi-value Dictionary conversion failed.")), int(multi_value_result.get("line", 0))]
			)
		return ERR_PARSE_ERROR

	converted_source = String(multi_value_result["output"])
	line_origins = _remap_line_origins(source, converted_source, line_origins)
	source = converted_source

	var autoinit_result: Dictionary = AutoinitConverter.convert(source)
	if not bool(autoinit_result.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [String(autoinit_result.get("message", "@autoinit conversion failed.")), int(autoinit_result.get("line", 0))]
			)
		return ERR_PARSE_ERROR

	converted_source = String(autoinit_result["output"])
	line_origins = _remap_line_origins(source, converted_source, line_origins)
	source = converted_source

	var export_stats_result: Dictionary = ExportStatsConverter.convert(source)
	if not bool(export_stats_result.get("success", false)):
		if report_errors:
			push_error(
				"GATE++: %s (line %d)"
				% [String(export_stats_result.get("message", "@export_stats conversion failed.")), int(export_stats_result.get("line", 0))]
			)
		return ERR_PARSE_ERROR

	converted_source = String(export_stats_result["output"])
	line_origins = _remap_line_origins(source, converted_source, line_origins)
	source = converted_source

	var access_converted := AccessModifierConverter.convert(source)
	line_origins = _remap_line_origins(source, access_converted, line_origins)
	var tick_function_result: Dictionary = TickFunctionConverter.convert(access_converted)
	if not bool(tick_function_result.get("success", false)):
		if report_errors:
			push_error("GATE++: %s (line %d)" % [String(tick_function_result.get("message", "Tick function conversion failed.")), int(tick_function_result.get("line", 0))])
		return ERR_PARSE_ERROR
	var tick_function_output := String(tick_function_result.get("output", access_converted))
	line_origins = _remap_line_origins(access_converted, tick_function_output, line_origins)
	var tick_api_output := TickCycleApiConverter.convert(tick_function_output)
	line_origins = _remap_line_origins(tick_function_output, tick_api_output, line_origins)
	var incomplete_converted := IncompleteFunctionConverter.convert(tick_api_output)
	line_origins = _remap_line_origins(tick_api_output, incomplete_converted, line_origins)
	var parameter_result: Dictionary = ParameterTypeGroupingConverter.convert(incomplete_converted)
	if not bool(parameter_result.get("success", false)):
		if report_errors:
			push_error("GATE++: %s (line %d)" % [String(parameter_result.get("message", "Parameter type grouping failed.")), int(parameter_result.get("line", 0))])
		return ERR_PARSE_ERROR
	var parameter_converted := String(parameter_result.get("output", incomplete_converted))
	line_origins = _remap_line_origins(incomplete_converted, parameter_converted, line_origins)
	var versioning_result: Dictionary = VersioningConverter.convert(parameter_converted)
	if not bool(versioning_result.get("success", false)):
		if report_errors:
			push_error("GATE++: %s (line %d)" % [String(versioning_result.get("message", "Versioning conversion failed.")), int(versioning_result.get("line", 1))])
		return ERR_PARSE_ERROR
	var versioning_output := String(versioning_result.get("output", parameter_converted))
	line_origins = _remap_line_origins(parameter_converted, versioning_output, line_origins)
	var transformer_result: Dictionary = TransformerConverter.convert(versioning_output)
	if not bool(transformer_result.get("success", false)):
		if report_errors:
			push_error("GATE++: %s (line %d)" % [String(transformer_result.get("message", "Transformer conversion failed.")), int(transformer_result.get("line", 1))])
		return ERR_PARSE_ERROR
	var transformer_output := String(transformer_result.get("output", versioning_output))
	line_origins = _remap_line_origins(versioning_output, transformer_output, line_origins)
	var function_converted := FunctionConverter.convert(transformer_output)
	line_origins = _remap_line_origins(transformer_output, function_converted, line_origins)
	var converter := BlockConverter.new()
	var output := converter.convert(function_converted)
	line_origins = _remap_line_origins(function_converted, output, line_origins)
	var strict_output := StrictEqualityConverter.convert(output)
	line_origins = _remap_line_origins(output, strict_output, line_origins)
	output = strict_output
	var string_name_output := StringNameConverter.convert(output)
	line_origins = _remap_line_origins(output, string_name_output, line_origins)
	output = string_name_output
	if bool(platform_result.get("removed_construct", false)):
		var block_body_result: Dictionary = PlatformAnnotationConverter.ensure_block_bodies(
			output,
			line_origins
		)
		output = String(block_body_result.get("output", output))
		line_origins = block_body_result.get("line_origins", line_origins)
	var output_lines := output.split("\n", true)
	IgnoreAnnotationConverter._ensure_function_bodies(output_lines)
	var valid_output := "\n".join(output_lines)
	line_origins = _remap_line_origins(output, valid_output, line_origins)
	output = valid_output

	if bool(platform_result.get("changed", false)):
		# GATE's export plugin recompiles files containing @if directives. This always-true
		# guard makes it recompile the platform-filtered .gate output for the export preset,
		# even when the file contains no other GATE conditional code.
		output = "@if DEBUG || RELEASE\n@endif\n" + output
		line_origins.insert(0, null)
		line_origins.insert(1, null)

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

	var source_files: PackedStringArray = build_source.get("files", PackedStringArray())
	for dependency in door_result.get("dependencies", PackedStringArray()):
		if not source_files.has(dependency):
			source_files.append(dependency)
	var map_error := _write_source_map(
		output_path,
		output,
		String(build_source["source"]),
		source_files,
		line_origins
	)
	if map_error != OK:
		if report_errors:
			push_error("GATE++: Could not write source map: %s.map" % output_path)
		return map_error
	return OK


static func _preserve_renamed_uids(
	files: PackedStringArray,
	previous_hashes: Dictionary,
	project_root: String
) -> int:
	var old_by_hash: Dictionary = {}
	var new_by_hash: Dictionary = {}

	for old_relative in previous_hashes:
		if not String(old_relative).ends_with(".gatepp"):
			continue
		var old_source := project_root.path_join(String(old_relative))
		if files.has(old_source) or FileAccess.file_exists(old_source):
			continue
		var old_hash := String(previous_hashes[old_relative])
		if old_hash.is_empty():
			continue
		if not old_by_hash.has(old_hash):
			old_by_hash[old_hash] = PackedStringArray()
		old_by_hash[old_hash].append(String(old_relative))

	for new_source in files:
		var new_relative := _relative_source_path(new_source, project_root)
		if new_relative.is_empty() or previous_hashes.has(new_relative):
			continue
		var new_hash := FileAccess.get_md5(new_source)
		if new_hash.is_empty():
			continue
		if not new_by_hash.has(new_hash):
			new_by_hash[new_hash] = PackedStringArray()
		new_by_hash[new_hash].append(new_relative)

	var transferred := 0
	for content_hash in old_by_hash:
		if not new_by_hash.has(content_hash):
			continue
		var old_paths: PackedStringArray = old_by_hash[content_hash]
		var new_paths: PackedStringArray = new_by_hash[content_hash]
		if old_paths.size() != 1 or new_paths.size() != 1:
			continue

		var old_output := _output_path_from_relative(old_paths[0], project_root)
		var new_output := _output_path_from_relative(new_paths[0], project_root)
		if old_output.is_empty() or new_output.is_empty():
			continue
		var old_script := old_output.trim_suffix(".gate") + ".gd"
		var new_script := new_output.trim_suffix(".gate") + ".gd"
		var old_uid := old_script + ".uid"
		var new_uid := new_script + ".uid"
		if not FileAccess.file_exists(old_script) or not FileAccess.file_exists(old_uid):
			continue
		if FileAccess.file_exists(new_uid):
			continue

		var directory_error := DirAccess.make_dir_recursive_absolute(
			ProjectSettings.globalize_path(new_uid.get_base_dir())
		)
		if directory_error != OK:
			continue
		var move_error := DirAccess.rename_absolute(
			ProjectSettings.globalize_path(old_uid),
			ProjectSettings.globalize_path(new_uid)
		)
		if move_error == OK:
			var uid_file := FileAccess.open(new_uid, FileAccess.READ)
			if uid_file != null:
				var uid_text := uid_file.get_as_text().strip_edges()
				uid_file.close()
				var uid := ResourceUID.text_to_id(uid_text)
				if uid != ResourceUID.INVALID_ID:
					ResourceUID.remove_id(uid)
					ResourceUID.add_id(uid, new_script)
			transferred += 1
		else:
			push_warning(
				"GATE++: Could not preserve generated script UID while renaming %s to %s."
				% [old_paths[0], new_paths[0]]
			)

	return transferred


static func build_all(
	project_root: String = "res://",
	report_errors: bool = true,
	target_platform: String = "",
	force_rebuild: bool = false
) -> Dictionary:
	var effective_platform := PlatformAnnotationConverter.normalize_platform(target_platform)
	if effective_platform.is_empty():
		effective_platform = PlatformAnnotationConverter.host_platform()
	var files := find_gatepp_files(project_root)
	var source_index := _build_source_index(files)
	var previous_hashes := _load_cache(project_root)
	_preserve_renamed_uids(files, previous_hashes, project_root)
	var door_files := find_door_files(project_root)
	var door_fingerprint_parts := PackedStringArray()
	for door_path in door_files:
		door_fingerprint_parts.append(_relative_generic_path(door_path, project_root) + ":" + FileAccess.get_md5(door_path))
	var door_fingerprint := "\n".join(door_fingerprint_parts).sha256_text()
	var current_hashes: Dictionary = {
		"__pipeline_version__": BUILD_PIPELINE_VERSION,
		"__door_headers__": door_fingerprint,
		"__target_platform__": effective_platform
	}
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

		var group := _get_multi_group(source_path, project_root, {}, source_index)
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

		var group_unchanged: bool = not force_rebuild and previous_hashes.get("__pipeline_version__", "") == BUILD_PIPELINE_VERSION and previous_hashes.get("__door_headers__", "") == door_fingerprint and previous_hashes.get("__target_platform__", "") == effective_platform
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
		if group_unchanged and FileAccess.file_exists(output_path) and _source_map_has_annotations(output_path + ".map"):
			for member in group_files:
				var member_relative := _relative_source_path(member, project_root)
				current_hashes[member_relative] = FileAccess.get_md5(member)
				unchanged.append(member)
			if bool(group.get("is_multi", false)):
				current_hashes[group_cache_key] = group_membership_hash
			continue

		var error := build_file(primary, project_root, report_errors, source_index, effective_platform)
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
			var old_map := old_output + ".map"
			if FileAccess.file_exists(old_map):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(old_map))
		elif report_errors:
			push_error("GATE++: Could not remove stale output: %s" % old_output)

	_save_cache(project_root, current_hashes)
	return {
		"built": built,
		"unchanged": unchanged,
		"failed": failed,
		"removed": removed_paths,
		"files": files,
		"source_index": source_index,
		"success": failed.is_empty()
}

static func _collect_error_annotations(source_path: String, source_text: String) -> Array:
	var annotations: Array = []
	var lines := source_text.split("\n", true)
	for function_index in range(lines.size()):
		var declaration: String = lines[function_index].strip_edges()
		if not (declaration.begins_with("func ") or declaration.begins_with("static func ")):
			continue

		var message_parts: Array[String] = []
		var cursor := function_index - 1
		while cursor >= 0:
			var trimmed: String = lines[cursor].strip_edges()
			if trimmed.is_empty():
				cursor -= 1
				continue
			if not trimmed.begins_with("###"):
				break
			message_parts.push_front(trimmed.substr(3).strip_edges())
			cursor -= 1

		if message_parts.is_empty():
			continue
		annotations.append({
			"source": source_path,
			"start_line": function_index + 1,
			"end_line": _function_end_line(lines, function_index),
			"message": "\n".join(message_parts).strip_edges()
		})
	return annotations


static func _function_end_line(lines: PackedStringArray, function_index: int) -> int:
	var declaration: String = lines[function_index]
	if _brace_delta(declaration) > 0:
		var depth := 0
		for line_index in range(function_index, lines.size()):
			depth += _brace_delta(lines[line_index])
			if line_index > function_index and depth <= 0:
				return line_index + 1
		return lines.size()

	var function_indent := _indent_width(declaration)
	for line_index in range(function_index + 1, lines.size()):
		if lines[line_index].strip_edges().is_empty():
			continue
		if _indent_width(lines[line_index]) <= function_indent:
			return line_index
	return lines.size()


static func _brace_delta(line: String) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	for index in line.length():
		var character: String = line[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "#":
			break
		if character == "\"" or character == "'":
			quote = character
		elif character == "{":
			depth += 1
		elif character == "}":
			depth -= 1
	return depth


static func _indent_width(line: String) -> int:
	var width := 0
	for index in line.length():
		if line[index] == "\t":
			width += 1
		elif line[index] == " ":
			width += 1
		else:
			break
	return width


static func _source_map_has_annotations(map_path: String) -> bool:
	if not FileAccess.file_exists(map_path):
		return false
	var map_file := FileAccess.open(map_path, FileAccess.READ)
	if map_file == null:
		return false
	var json := JSON.new()
	var error := json.parse(map_file.get_as_text())
	map_file.close()
	if error != OK or not (json.data is Dictionary):
		return false
	var annotations: Variant = json.data.get("annotations")
	return annotations is Array


static func _relative_generic_path(source_path: String, project_root: String) -> String:
	var normalized_root := project_root.simplify_path().trim_suffix("/") + "/"
	var normalized_source := source_path.simplify_path()
	if not normalized_source.begins_with(normalized_root):
		return ""
	return normalized_source.trim_prefix(normalized_root)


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


static func _remap_line_origins(
	previous_source: String,
	next_source: String,
	previous_origins: Array
) -> Array:
	var previous_lines := previous_source.split("\n", true)
	var next_lines := next_source.split("\n", true)
	var mapped: Array = []
	var previous_cursor := 0
	var next_cursor := 0

	while next_cursor < next_lines.size():
		var anchor_previous := -1
		var anchor_next := -1
		for next_index in range(next_cursor, next_lines.size()):
			var next_line: String = next_lines[next_index]
			if next_line.strip_edges().is_empty():
				continue
			for previous_index in range(previous_cursor, previous_lines.size()):
				if previous_lines[previous_index] == next_line:
					anchor_previous = previous_index
					anchor_next = next_index
					break
			if anchor_previous >= 0:
				break

		if anchor_previous < 0:
			_append_unmatched_origins(
				mapped,
				previous_lines,
				previous_origins,
				previous_cursor,
				previous_lines.size(),
				next_lines.size() - next_cursor
			)
			break

		_append_unmatched_origins(
			mapped,
			previous_lines,
			previous_origins,
			previous_cursor,
			anchor_previous,
			anchor_next - next_cursor
		)
		mapped.append(
			previous_origins[anchor_previous]
			if anchor_previous < previous_origins.size()
			else null
		)
		previous_cursor = anchor_previous + 1
		next_cursor = anchor_next + 1

	if mapped.size() < next_lines.size():
		while mapped.size() < next_lines.size():
			mapped.append(null)

	# Multi-value dictionary validation helpers are generated by GATE++ and have
	# no corresponding user-authored source line.
	var helper_start := -1
	for line_index in range(next_lines.size()):
		if next_lines[line_index].begins_with("static func _gatepp_"):
			helper_start = line_index
			break
	if helper_start >= 0:
		for line_index in range(helper_start, mapped.size()):
			mapped[line_index] = null

	return mapped


static func _append_unmatched_origins(
	target: Array,
	previous_lines: PackedStringArray,
	previous_origins: Array,
	previous_start: int,
	previous_end: int,
	next_count: int
) -> void:
	if next_count <= 0:
		return
	var previous_count := previous_end - previous_start
	var generated_annotation := false
	for index in range(previous_start, previous_end):
		if previous_lines[index].strip_edges().begins_with("@autoinit"):
			generated_annotation = true
			break
	for index in range(next_count):
		if generated_annotation or index >= previous_count:
			target.append(null)
		else:
			var origin_index := previous_start + index
			target.append(
				previous_origins[origin_index]
				if origin_index < previous_origins.size()
				else null
			)


static func _write_source_map(
	output_path: String,
	output: String,
	combined_source: String,
	source_files: PackedStringArray,
	line_origins: Array
) -> Error:
	var sources: Array = []
	var annotations: Array = []
	for source_path in source_files:
		var source_file := FileAccess.open(source_path, FileAccess.READ)
		if source_file == null:
			return FileAccess.get_open_error()
		var source_text := source_file.get_as_text()
		source_file.close()
		sources.append({
			"path": source_path,
			"sha256": source_text.sha256_text()
		})
		annotations.append_array(_collect_error_annotations(source_path, source_text))

	var output_lines := output.split("\n", true)
	while line_origins.size() < output_lines.size():
		line_origins.append(null)
	if line_origins.size() > output_lines.size():
		line_origins.resize(output_lines.size())

	var mapped_line_origins := line_origins.duplicate(true)
	for line_index in range(mapped_line_origins.size()):
		if mapped_line_origins[line_index] is Dictionary:
			var origin: Dictionary = mapped_line_origins[line_index]
			origin.erase("scope")
			mapped_line_origins[line_index] = origin

	var map_data := {
		"version": 1,
		"source": String(source_files[0]) if not source_files.is_empty() else "",
		"generated": output_path,
		"source_sha256": combined_source.sha256_text(),
		"generated_sha256": output.sha256_text(),
		"sources": sources,
		"lines": mapped_line_origins,
		"annotations": annotations
	}
	var map_path := output_path + ".map"
	var map_file := FileAccess.open(map_path, FileAccess.WRITE)
	if map_file == null:
		return FileAccess.get_open_error()
	map_file.store_string(JSON.stringify(map_data, "\t"))
	map_file.close()
	return OK