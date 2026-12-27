@tool
extends RefCounted

## Language intelligence for syntax introduced by GATE++ itself. GATE owns
## completions and navigation for the underlying language; this module only
## contributes GATE++ constructs so the two servers do not compete.

const Positions := preload("res://addons/gate/editor/lsp_positions.gd")
const Documentation := preload("res://addons/gatepp/editor/lsp_documentation.gd")

const ANNOTATIONS := [
	{"label": "@multi", "detail": "Contribute to a multi-file class"},
	{"label": "@explicit", "detail": "Require explicit variable, parameter, and return types"},
	{"label": "@autoinit", "detail": "Generate an initializer"},
	{"label": "@autoload", "detail": "Register this source file as a Godot autoload singleton"},
	{"label": "@autoload_force", "detail": "Force-enable an autoload registered with @autoload"},
	{"label": "@tick_cycle", "detail": "Declare a custom tick cycle"},
	{"label": "@export_stats", "detail": "Declare exported stats"}
]

const EXPLICIT_MODES := [
	{"label": "var", "detail": "Require explicit variable types"},
	{"label": "func", "detail": "Require explicit parameter and return types"}
]

const TRANSFORMER_MODES := [
	{"label": "part", "detail": "Split the input into independently transformed parts"},
	{"label": "additive", "detail": "Transform parts and add their mapped outputs"},
	{"label": "whole", "detail": "Transform the complete input as one value"}
]

const TRANSFORMER_METHODS := [
	{"label": "transform", "detail": "Apply Transformer mappings to a value"},
	{"label": "get_map", "detail": "Retrieve an explicit mapping"},
	{"label": "set_map", "detail": "Change an explicit mapping"}
]

const VERSIONING_METHODS := [
	{"label": "limit", "detail": "Define allowed integer or string component values"},
	{"label": "optional", "detail": "Mark this component as optional"},
	{"label": "no_reset", "detail": "Prevent resets when a higher component changes"},
	{"label": "is_bump", "detail": "Select the default component for bump()"},
	{"label": "then_remove", "detail": "Remove a string component after its final allowed value"}
]

const MODIFIERS := [
	{"label": "public", "detail": "Public member declaration"},
	{"label": "private", "detail": "Private member declaration"},
	{"label": "incomplete func", "detail": "Declare an incomplete function"}
]


static func completion(text: String, position: Dictionary, encoding: String) -> Array:
	var lines := Positions.lines_of(text)
	var at := Positions.to_gate(lines, int(position.get("line", 0)),
		int(position.get("character", 0)), encoding)
	var row := int(at.line) - 1
	if row < 0 or row >= lines.size():
		return []
	var prefix := lines[row].substr(0, mini(int(at.col) - 1, lines[row].length())).strip_edges()
	var candidates: Array = []
	if prefix.begins_with("@explicit(") and not prefix.ends_with(")"):
		candidates = EXPLICIT_MODES
	elif prefix.begins_with("@"):
		candidates = ANNOTATIONS
	elif prefix == "transformer" or prefix.begins_with("transformer "):
		candidates = TRANSFORMER_MODES
	elif prefix.ends_with("."):
		candidates = VERSIONING_METHODS if lines[row].strip_edges().begins_with("versioning ") or _inside_versioning(lines, row) else TRANSFORMER_METHODS
	elif prefix == "" or prefix.ends_with(" ") or prefix in ["pub", "priv", "incomplete", "incomplete f"]:
		candidates = MODIFIERS
	else:
		return []
	var items: Array = []
	for candidate in candidates:
		var label := String(candidate.label)
		var item := {
			"label": label,
			"kind": 14,
			"detail": String(candidate.detail),
			"insertText": label,
			"filterText": label
		}
		var documentation := Documentation.get_topic(label)
		if not documentation.is_empty():
			item["documentation"] = {"kind": "markdown", "value": documentation}
		items.append(item)
	return items


static func hover(text: String, position: Dictionary, encoding: String) -> Variant:
	var lines := Positions.lines_of(text)
	var at := Positions.to_gate(lines, int(position.get("line", 0)),
		int(position.get("character", 0)), encoding)
	var row := int(at.line) - 1
	if row < 0 or row >= lines.size():
		return null
	var line: String = lines[row]
	var column := clampi(int(at.col) - 1, 0, line.length())
	if column < line.length() and line[column] == "@":
		var annotation_end := column + 1
		while annotation_end < line.length() and _is_identifier(line[annotation_end]):
			annotation_end += 1
		var annotation_topic := "@" + line.substr(column + 1, annotation_end - column - 1)
		var annotation_documentation := Documentation.get_topic(annotation_topic)
		if not annotation_documentation.is_empty():
			return _hover_result(lines, row, column, annotation_end, annotation_documentation, encoding)
	var special := _special_topic_at(line, column)
	if not special.is_empty():
		return _hover_result(lines, row, column, column + 1, special, encoding)
	var start := column
	while start > 0 and _is_identifier(line[start - 1]):
		start -= 1
	var finish := column
	while finish < line.length() and _is_identifier(line[finish]):
		finish += 1
	if start >= finish:
		return null
	var word := line.substr(start, finish - start)
	var topic := word
	if start > 0 and line[start - 1] == "@":
		topic = "@" + word
	var documentation := Documentation.get_topic(topic)
	if documentation.is_empty() and topic == "incomplete":
		documentation = Documentation.get_topic("incomplete")
	if documentation.is_empty():
		for modifier in MODIFIERS:
			if word == String(modifier.label).get_slice(" ", 0):
				documentation = "**%s**\n\n%s" % [modifier.label, modifier.detail]
				var modifier_topic := Documentation.get_topic(word)
				if not modifier_topic.is_empty():
					documentation += "\n\n" + modifier_topic
				break
	if documentation.is_empty():
		return null
	return _hover_result(lines, row, start, finish, documentation, encoding)


static func _hover_result(lines: PackedStringArray, row: int, start: int, finish: int,
		documentation: String, encoding: String) -> Dictionary:
	return {
		"contents": {"kind": "markdown", "value": documentation},
		"range": {
			"start": Positions.from_gate(lines, row + 1, start + 1, encoding),
			"end": Positions.from_gate(lines, row + 1, finish + 1, encoding)
		}
	}


static func _special_topic_at(line: String, column: int) -> String:
	var trimmed := line.strip_edges()
	if trimmed.begins_with("func ") and column < line.length() and line[column] == ";":
		return Documentation.get_topic("@parameter_grouping")
	if trimmed.begins_with("const ") and trimmed.contains("= ("):
		return Documentation.get_topic("@function_constants")
	if trimmed.contains("():"):
		return Documentation.get_topic("@function_constants")
	for operator_text in ["===", "!=="]:
		var index := line.find(operator_text)
		while index >= 0:
			if column >= index and column < index + operator_text.length():
				return Documentation.get_topic(operator_text)
			index = line.find(operator_text, index + 1)
	if line.contains("$("):
		var node_index := line.find("$(")
		if column == node_index:
			return Documentation.get_topic("@node")
	if line.contains("^uid://") and column >= line.find("^uid://") and column < line.find("^uid://") + 7:
		return Documentation.get_topic("@uid")
	if line.contains("uid://"):
		var uid_index := line.find("uid://")
		if column >= uid_index and column < uid_index + 6:
			return Documentation.get_topic("@uid")
	if line.contains("###") and column >= line.find("###") and column < line.find("###") + 3:
		return Documentation.get_topic("###")
	return ""


static func _inside_versioning(lines: PackedStringArray, row: int) -> bool:
	for index in range(row, -1, -1):
		var line := String(lines[index]).strip_edges()
		if line.begins_with("versioning "):
			return true
		if line == "}" or (not line.is_empty() and not String(lines[index]).begins_with("\\t") and not String(lines[index]).begins_with(" ")):
			return false
	return false


static func _is_identifier(character: String) -> bool:
	return character == "_" or character.is_valid_identifier() or character.is_valid_int()
