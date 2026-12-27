@tool
class_name GATEPPGeneratedDiagnostics
extends RefCounted

## Formats diagnostics emitted by Godot for generated GDScript.
##
## GATE++'s .gate.map maps .gate lines to .gatepp origins, not the later
## GDScript output. This helper deliberately reports the generated .gd location
## and identifies the contributing .gatepp files without inventing a line map.


static func describe(
	generated_path: String,
	diagnostic: Dictionary,
	source_map: Dictionary,
	generated_source: String
) -> Dictionary:
	var diagnostic_range: Dictionary = diagnostic.get("range", {}) if diagnostic.get("range", {}) is Dictionary else {}
	var start: Dictionary = diagnostic_range.get("start", {}) if diagnostic_range.get("start", {}) is Dictionary else {}
	var line := maxi(1, int(start.get("line", 0)) + 1)
	var column := maxi(1, int(start.get("character", 0)) + 1)
	var lines := generated_source.split("\n", true)
	var excerpt := String(lines[line - 1]).trim_suffix("\r") if line <= lines.size() else ""
	var context := PackedStringArray()
	if not lines.is_empty():
		for line_index in range(maxi(0, line - 2), mini(lines.size(), line + 1)):
			context.append(String(lines[line_index]).trim_suffix("\r"))
	var source_paths := PackedStringArray()
	var sources: Variant = source_map.get("sources", [])
	if sources is Array:
		for source in sources:
			if not source is Dictionary:
				continue
			var source_path := String(source.get("path", ""))
			if not source_path.is_empty() and not source_paths.has(source_path):
				source_paths.append(source_path)
	if source_paths.is_empty():
		var primary := String(source_map.get("source", ""))
		if not primary.is_empty():
			source_paths.append(primary)
	return {
		"generated_path": generated_path,
		"line": line,
		"column": column,
		"excerpt": excerpt,
		"context": context,
		"source_paths": source_paths,
		"severity": int(diagnostic.get("severity", 1)),
		"code": String(diagnostic.get("code", "")),
		"message": String(diagnostic.get("message", "Godot reported a generated GDScript diagnostic."))
	}


static func format(description: Dictionary) -> String:
	var generated_path := String(description.get("generated_path", ""))
	var line := int(description.get("line", 1))
	var column := int(description.get("column", 1))
	var output := "Generated GDScript: %s:%d:%d" % [generated_path, line, column]
	var code := String(description.get("code", ""))
	if not code.is_empty():
		output += " [" + code + "]"
	var source_paths: Variant = description.get("source_paths", PackedStringArray())
	if source_paths is PackedStringArray or source_paths is Array:
		if not source_paths.is_empty():
			output += "\nGATE++ source: " + ", ".join(PackedStringArray(source_paths))
	output += "\n" + String(description.get("message", "Generated GDScript diagnostic."))
	var context: Variant = description.get("context", PackedStringArray())
	if context is PackedStringArray or context is Array:
		var first_line := maxi(1, line - 1)
		for index in context.size():
			var context_line: int = first_line + index
			var marker := ">" if context_line == line else " "
			output += "\n%4d%s | %s" % [context_line, marker, String(context[index])]
			if context_line == line:
				output += "\n     | " + " ".repeat(maxi(0, column - 1)) + "^"
	return output
