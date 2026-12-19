@tool
extends RefCounted

## Language intelligence for syntax introduced by GATE++ itself. GATE owns
## completions and navigation for the underlying language; this module only
## contributes GATE++ constructs so the two servers do not compete.

const Positions := preload("res://addons/gate/editor/lsp_positions.gd")

const ANNOTATIONS := [
	{
		"label": "@multi",
		"detail": "Contribute to a multi-file class",
		"documentation": "Marks the primary file of a multi-file class. The primary file declares the class_name and extends; contributing files declare the same class_name."
	},
	{
		"label": "@explicit",
		"detail": "Require explicit variable types",
		"documentation": "Requires variable declarations in the remainder of the file to include an explicit type."
	},
	{
		"label": "@autoinit",
		"detail": "Generate an initializer",
		"documentation": "Generates an _init() method from declared member variables. It must appear after extends and cannot be used when the file already defines _init()."
	}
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
	if prefix.begins_with("@"):
		candidates = ANNOTATIONS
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
		if candidate.has("documentation"):
			item["documentation"] = {"kind": "markdown", "value": String(candidate.documentation)}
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
	var start := column
	while start > 0 and _is_identifier(line[start - 1]):
		start -= 1
	var finish := column
	while finish < line.length() and _is_identifier(line[finish]):
		finish += 1
	if start >= finish:
		return null
	var word := line.substr(start, finish - start)
	for annotation in ANNOTATIONS:
		if word == String(annotation.label).trim_prefix("@") and start > 0 and line[start - 1] == "@":
			return {
				"contents": {
					"kind": "markdown",
					"value": "**%s**\n\n%s" % [annotation.label, annotation.documentation]
				},
				"range": {
					"start": Positions.from_gate(lines, row + 1, start + 1, encoding),
					"end": Positions.from_gate(lines, row + 1, finish + 1, encoding)
				}
			}
	for modifier in MODIFIERS:
		if word == String(modifier.label).get_slice(" ", 0):
			return {
				"contents": {"kind": "markdown", "value": "**%s**\n\n%s" % [modifier.label, modifier.detail]},
				"range": {
					"start": Positions.from_gate(lines, row + 1, start + 1, encoding),
					"end": Positions.from_gate(lines, row + 1, finish + 1, encoding)
				}
			}
	return null


static func _is_identifier(character: String) -> bool:
	return character == "_" or character.is_valid_identifier() or character.is_valid_int()
