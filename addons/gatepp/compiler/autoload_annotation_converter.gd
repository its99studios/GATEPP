@tool
class_name GATEPPAutoloadAnnotationConverter
extends RefCounted


static func convert(source: String) -> Dictionary:
	var lines := source.split("\n", true)
	var output_lines := PackedStringArray()
	var class_name_count := 0
	var has_autoload := false
	var has_force := false
	var autoload_line := 0
	var force_line := 0
	var class_name_regex := RegEx.new()
	class_name_regex.compile("^class_name\\s+")

	for index in range(lines.size()):
		var line: String = lines[index]
		var trimmed := line.strip_edges()
		if line == trimmed:
			if trimmed == "@autoload":
				if has_autoload:
					return _failure("Duplicate @autoload annotation.", index + 1)
				has_autoload = true
				autoload_line = index + 1
				output_lines.append("")
				continue
			if trimmed == "@autoload_force":
				if has_force:
					return _failure("Duplicate @autoload_force annotation.", index + 1)
				has_force = true
				force_line = index + 1
				output_lines.append("")
				continue
			if trimmed.begins_with("@autoload") or trimmed.begins_with("@autoload_force"):
				return _failure("Autoload annotations do not accept arguments.", index + 1)

			if class_name_regex.search(trimmed) != null:
				class_name_count += 1

		output_lines.append(line)

	if not has_autoload and not has_force:
		return {
			"success": true,
			"output": source,
			"autoload": false,
			"force": false,
			"class_name": ""
		}

	if has_force and not has_autoload:
		return _failure("@autoload_force requires @autoload.", force_line)
	if class_name_count > 0:
		return _failure("@autoload cannot be used in a file that declares class_name.", autoload_line)

	return {
		"success": true,
		"output": "\n".join(output_lines),
		"autoload": true,
		"force": has_force,
		"class_name": ""
	}


static func _failure(message: String, line: int) -> Dictionary:
	return {
		"success": false,
		"message": message,
		"line": line
	}
