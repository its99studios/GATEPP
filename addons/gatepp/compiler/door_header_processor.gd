@tool
class_name GATEPPDoorHeaderProcessor
extends RefCounted


const REJECTED_DECLARATIONS := ["extends", "class_name"]


static func expand(
	source: String,
	source_path: String,
	overlays: Dictionary = {},
	source_origins: Array = []
) -> Dictionary:
	var dependencies: Array[String] = []
	var expanded := _expand_file(
		source,
		source_path,
		overlays,
		PackedStringArray(),
		dependencies,
		source_origins,
		source_path
	)
	if not bool(expanded.get("success", false)):
		return expanded
	return {
		"success": true,
		"output": String(expanded.get("output", "")),
		"line_origins": expanded.get("line_origins", []),
		"dependencies": dependencies
	}


static func _expand_file(
	source: String,
	source_path: String,
	overlays: Dictionary,
	stack: PackedStringArray,
	dependencies: Array[String],
	source_origins: Array = [],
	scope_path: String = ""
) -> Dictionary:
	var normalized_path := source_path.simplify_path()
	if stack.has(normalized_path):
		return {
			"success": false,
			"line": 1,
			"source": normalized_path,
			"message": "Circular Door Header inclusion detected: %s" % normalized_path
		}

	var next_stack := stack.duplicate()
	next_stack.append(normalized_path)

	var output_lines := PackedStringArray()
	var line_origins: Array = []
	var lines := source.split("\n", true)
	var include_pattern := RegEx.new()
	include_pattern.compile('^([ \\t]*)include[ \\t]+"([^"]+)"[ \\t]*(?:#.*)?$')
	var multiline_delimiter := ""

	for index in range(lines.size()):
		var line: String = lines[index]
		var origin: Variant = (
			source_origins[index]
			if index < source_origins.size()
			else {"source": normalized_path, "line": index + 1}
		)
		if index < source_origins.size() and origin == null:
			output_lines.append(line)
			line_origins.append(null)
			continue
		var line_source_path := normalized_path
		var source_line := index + 1
		var line_scope := scope_path if not scope_path.is_empty() else normalized_path
		var mapped_origin: Dictionary = {}
		if origin is Dictionary:
			mapped_origin = origin.duplicate()
			line_source_path = String(origin.get("source", normalized_path))
			source_line = int(origin.get("line", index + 1))
			line_scope = String(origin.get("scope", line_scope))
		mapped_origin["scope"] = line_scope

		var trimmed := line.strip_edges()

		# Do not interpret text inside multiline strings as directives or declarations.
		if not multiline_delimiter.is_empty():
			if line.contains(multiline_delimiter):
				multiline_delimiter = ""
			output_lines.append(line)
			line_origins.append(mapped_origin)
			continue

		if trimmed.begins_with("#"):
			output_lines.append(line)
			line_origins.append(mapped_origin)
			continue

		var triple_double := line.find("\"\"\"")
		var triple_single := line.find("'''")
		var triple_position := -1
		if triple_double >= 0 and (triple_single < 0 or triple_double < triple_single):
			multiline_delimiter = "\"\"\""
			triple_position = triple_double
		elif triple_single >= 0:
			multiline_delimiter = "'''"
			triple_position = triple_single
		if triple_position >= 0:
			if line.find(multiline_delimiter, triple_position + 3) >= 0:
				multiline_delimiter = ""
			output_lines.append(line)
			line_origins.append(mapped_origin)
			continue

		if line_source_path.ends_with(".door"):
			var rejected_declaration := _get_rejected_declaration(trimmed)
			if not rejected_declaration.is_empty():
				return {
					"success": false,
					"line": source_line,
					"source": line_source_path,
					"message": "Door Headers cannot declare '%s'." % rejected_declaration
				}

		var include_match := include_pattern.search(line)
		if include_match == null:
			output_lines.append(line)
			line_origins.append(mapped_origin)
			continue

		var include_spec := include_match.get_string(2).strip_edges()
		var include_path := _resolve_include_path(include_spec, line_source_path)
		if include_path.is_empty() or not include_path.ends_with(".door"):
			return {
				"success": false,
				"line": source_line,
				"source": line_source_path,
				"message": 'Door Header includes must resolve to a ".door" file: %s' % include_spec
			}

		if next_stack.has(include_path):
			return {
				"success": false,
				"line": source_line,
				"source": line_source_path,
				"message": "Circular Door Header inclusion detected: %s" % include_path
			}

		var header_text := ""
		if overlays.has(include_path):
			header_text = String(overlays[include_path])
		elif FileAccess.file_exists(include_path):
			header_text = FileAccess.get_file_as_string(include_path)
		else:
			return {
				"success": false,
				"line": source_line,
				"source": line_source_path,
				"message": "Door Header not found: %s" % include_path
			}

		if not dependencies.has(include_path):
			dependencies.append(include_path)

		var nested := _expand_file(
			header_text,
			include_path,
			overlays,
			next_stack,
			dependencies,
			[],
			line_scope
		)
		if not bool(nested.get("success", false)):
			return nested

		var nested_lines := String(nested.get("output", "")).split("\n", true)
		var nested_origins: Array = nested.get("line_origins", [])
		for nested_index in range(nested_lines.size()):
			output_lines.append(nested_lines[nested_index])
			line_origins.append(
				nested_origins[nested_index]
				if nested_index < nested_origins.size()
				else null
			)

	return {
		"success": true,
		"output": "\n".join(output_lines),
		"line_origins": line_origins
	}


static func _get_rejected_declaration(line: String) -> String:
	for declaration in REJECTED_DECLARATIONS:
		if line == declaration:
			return declaration
		if line.begins_with(declaration + " ") or line.begins_with(declaration + "\t"):
			return declaration
	return ""


static func _resolve_include_path(include_spec: String, including_path: String) -> String:
	if include_spec.begins_with("uid://"):
		var resolved_uid := ResourceUID.ensure_path(include_spec)
		return resolved_uid.simplify_path() if not resolved_uid.is_empty() else ""
	if include_spec.begins_with("res://") or include_spec.begins_with("user://"):
		return include_spec.simplify_path()
	return including_path.get_base_dir().path_join(include_spec).simplify_path()
