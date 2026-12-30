@tool
extends RefCounted

## Language intelligence for syntax introduced by GATE++ itself. GATE owns
## completions and navigation for the underlying language; this module only
## contributes GATE++ constructs so the two servers do not compete.

const Positions := preload("res://addons/gate/editor/lsp_positions.gd")
const Documentation := preload("res://addons/gatepp/editor/lsp_documentation.gd")
const VectorIndexing := preload("res://addons/gatepp/compiler/vector_n_indexing_converter.gd")
const Aliases := preload("res://addons/gatepp/compiler/alias_resolver.gd")
const DoorHeaders := preload("res://addons/gatepp/compiler/door_header_processor.gd")
const Builder := preload("res://addons/gatepp/compiler/builder.gd")

const ANNOTATIONS := [
	{"label": "@win", "detail": "Include the next construct only in Windows builds"},
	{"label": "@mac", "detail": "Include the next construct only in macOS builds"},
	{"label": "@linux", "detail": "Include the next construct only in Linux builds"},
	{"label": "@android", "detail": "Include the next construct only in Android builds"},
	{"label": "@ios", "detail": "Include the next construct only in iOS builds"},
	{"label": "@multi", "detail": "Contribute to a multi-file class"},
	{"label": "@explicit", "detail": "Require explicit variable, parameter, and return types"},
	{"label": "@autoinit", "detail": "Generate an initializer"},
	{"label": "@autoload", "detail": "Register this source file as a Godot autoload singleton"},
	{"label": "@autoload_force", "detail": "Force-enable an autoload registered with @autoload"},
	{"label": "@tick_cycle", "detail": "Declare a custom tick cycle"},
	{"label": "@export_stats", "detail": "Declare exported stats"},
	{"label": "@export", "detail": "Expose a variable in the Inspector"},
	{"label": "@export_range", "detail": "Export a numeric variable with a constrained range"},
	{"label": "@export_enum", "detail": "Export a variable with an Inspector dropdown"},
	{"label": "@export_flags", "detail": "Export an integer variable as selectable bit flags"},
	{"label": "@export_flags_2d_physics", "detail": "Export 2D physics collision-layer flags"},
	{"label": "@export_flags_2d_render", "detail": "Export 2D rendering visibility-layer flags"},
	{"label": "@export_flags_2d_navigation", "detail": "Export 2D navigation-layer flags"},
	{"label": "@export_flags_3d_physics", "detail": "Export 3D physics collision-layer flags"},
	{"label": "@export_flags_3d_render", "detail": "Export 3D rendering visibility-layer flags"},
	{"label": "@export_flags_3d_navigation", "detail": "Export 3D navigation-layer flags"},
	{"label": "@export_file", "detail": "Export a file path with an Inspector file picker"},
	{"label": "@export_dir", "detail": "Export a directory path with an Inspector picker"},
	{"label": "@export_global_file", "detail": "Export a global file path"},
	{"label": "@export_global_dir", "detail": "Export a global directory path"},
	{"label": "@export_multiline", "detail": "Export a String with a multiline Inspector editor"},
	{"label": "@export_placeholder", "detail": "Set placeholder text for an exported String"},
	{"label": "@export_node_path", "detail": "Export a NodePath with an optional node-type restriction"},
	{"label": "@export_exp_easing", "detail": "Export a float with an exponential easing editor"},
	{"label": "@export_color_no_alpha", "detail": "Export a Color without alpha editing"},
	{"label": "@export_custom", "detail": "Export a variable with custom property hints"},
	{"label": "@export_storage", "detail": "Serialize a variable without exposing it in the Inspector"},
	{"label": "@export_group", "detail": "Group subsequent exported properties in the Inspector"},
	{"label": "@export_subgroup", "detail": "Create a subgroup of exported properties"},
	{"label": "@export_category", "detail": "Create a top-level Inspector category"}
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

const VERSIONING_DECLARATION_ITEMS := [
	{"label": "format", "detail": "Define the component order and separators"},
	{"label": "accept_suffixes", "detail": "Declare accepted version suffixes and their order"},
	{"label": "change", "detail": "Signal emitted when version values change"},
	{"label": "breaking_change", "detail": "Signal emitted when a breaking component changes"}
]

const VECTOR_CONSTRUCTORS := [
	{"label": "VectorN", "detail": "Construct an arbitrary-dimensional floating-point vector"},
	{"label": "VectorNi", "detail": "Construct an arbitrary-dimensional integer vector"},
	{"label": "nf", "detail": "Construct a floating-point VectorN"},
	{"label": "ni", "detail": "Construct an integer VectorNi"},
	{"label": "n", "detail": "Infer VectorN or VectorNi from component types"},
	{"label": "vecN", "detail": "Construct a floating-point VectorN"},
	{"label": "vecNi", "detail": "Construct an integer VectorNi"}
]

const VECTOR_RUNTIME_METHODS := [
	{"label": "abs", "detail": "Return component-wise absolute values"},
	{"label": "ceil", "detail": "Round each component upward"},
	{"label": "clamp", "detail": "Clamp components between vector bounds"},
	{"label": "clampf", "detail": "Clamp components between floating-point bounds"},
	{"label": "clampi", "detail": "Clamp components between integer bounds"},
	{"label": "floor", "detail": "Round each component downward"},
	{"label": "inverse", "detail": "Return the component-wise reciprocal"},
	{"label": "is_finite", "detail": "Check whether every component is finite"},
	{"label": "is_normalized", "detail": "Check whether the vector has unit length"},
	{"label": "is_zero_approx", "detail": "Check whether every component is approximately zero"},
	{"label": "lerp", "detail": "Linearly interpolate toward another vector"},
	{"label": "max", "detail": "Return component-wise maxima"},
	{"label": "max_axis_index", "detail": "Get the index of the largest component"},
	{"label": "maxf", "detail": "Return component-wise maximum with a float"},
	{"label": "maxi", "detail": "Return component-wise maximum with an integer"},
	{"label": "min", "detail": "Return component-wise minima"},
	{"label": "min_axis_index", "detail": "Get the index of the smallest component"},
	{"label": "minf", "detail": "Return component-wise minimum with a float"},
	{"label": "mini", "detail": "Return component-wise minimum with an integer"},
	{"label": "posmod", "detail": "Apply positive modulo to each component"},
	{"label": "posmodv", "detail": "Apply component-wise positive modulo"},
	{"label": "round", "detail": "Round each component to the nearest integer"},
	{"label": "sign", "detail": "Return the sign of each component"},
	{"label": "snapped", "detail": "Snap each component to vector step values"},
	{"label": "snappedf", "detail": "Snap each component to a floating-point step"},
	{"label": "snappedi", "detail": "Snap each component to an integer step"},
	{"label": "get_component", "detail": "Read a zero-based vector component"},
	{"label": "set_component", "detail": "Write a zero-based vector component"},
	{"label": "get_dimension", "detail": "Get the immutable vector dimension"},
	{"label": "get_components", "detail": "Get a copy of all vector components"},
	{"label": "to_vector_n", "detail": "Convert to floating-point VectorN"},
	{"label": "to_vector_ni", "detail": "Convert to integer VectorNi"},
	{"label": "add", "detail": "Add another vector component-wise"},
	{"label": "subtract", "detail": "Subtract another vector component-wise"},
	{"label": "multiply", "detail": "Multiply by a vector or scalar"},
	{"label": "divide", "detail": "Divide by a vector or scalar"},
	{"label": "remainder", "detail": "Calculate integer component-wise remainder"},
	{"label": "negated", "detail": "Return the negated vector"},
	{"label": "dot", "detail": "Calculate the dot product"},
	{"label": "length", "detail": "Calculate vector length"},
	{"label": "length_squared", "detail": "Calculate squared vector length"},
	{"label": "distance_to", "detail": "Calculate distance to another vector"},
	{"label": "distance_squared_to", "detail": "Calculate squared distance to another vector"},
	{"label": "normalized", "detail": "Return a normalized floating-point vector"},
	{"label": "direction_to", "detail": "Return the normalized direction to another vector"},
	{"label": "abs_vector", "detail": "Return component-wise absolute values"},
	{"label": "is_equal_approx", "detail": "Compare components approximately"},
	{"label": "compare", "detail": "Compare vectors lexicographically"},
	{"label": "is_equal_to", "detail": "Test exact vector equality"},
	{"label": "is_not_equal_to", "detail": "Test exact vector inequality"},
	{"label": "is_less_than", "detail": "Test lexicographic less-than"},
	{"label": "is_less_than_or_equal", "detail": "Test lexicographic less-than-or-equal"},
	{"label": "is_greater_than", "detail": "Test lexicographic greater-than"},
	{"label": "is_greater_than_or_equal", "detail": "Test lexicographic greater-than-or-equal"},
	{"label": "min_vector", "detail": "Return component-wise minima"},
	{"label": "max_vector", "detail": "Return component-wise maxima"},
	{"label": "clamp_vector", "detail": "Clamp each component between vector bounds"},
	{"label": "duplicate_vector", "detail": "Create an independent vector copy"},
	{"label": "is_zero", "detail": "Test whether every component is exactly zero"},
	{"label": "angle", "detail": "Get the 2D vector angle"},
	{"label": "angle_to", "detail": "Get the angle between two vectors"},
	{"label": "angle_to_point", "detail": "Get the angle from this 2D point to another"},
	{"label": "aspect", "detail": "Get the 2D aspect ratio"},
	{"label": "cross", "detail": "Calculate the 2D scalar or 3D vector cross product"},
	{"label": "orthogonal", "detail": "Return a perpendicular 2D vector"},
	{"label": "rotated", "detail": "Rotate a 2D or 3D vector"},
	{"label": "signed_angle_to", "detail": "Get the signed angle to another 3D vector"},
	{"label": "outer", "detail": "Calculate the 3D outer product"},
	{"label": "octahedron_encode", "detail": "Encode a normalized 3D direction"},
	{"label": "bezier_interpolate", "detail": "Interpolate a cubic Bezier curve"},
	{"label": "bezier_derivative", "detail": "Calculate a cubic Bezier derivative"},
	{"label": "cubic_interpolate", "detail": "Perform cubic interpolation"},
	{"label": "cubic_interpolate_in_time", "detail": "Perform time-aware cubic interpolation"},
	{"label": "limit_length", "detail": "Limit vector magnitude"},
	{"label": "move_toward", "detail": "Move toward another vector by a fixed distance"},
	{"label": "project", "detail": "Project onto another vector"},
	{"label": "reflect", "detail": "Reflect against a normal"},
	{"label": "slide", "detail": "Slide along a surface"},
	{"label": "bounce", "detail": "Bounce against a surface"},
	{"label": "slerp", "detail": "Spherically interpolate between vectors"},
	{"label": "from_angle", "detail": "Create a 2D unit vector from an angle"},
	{"label": "octahedron_decode", "detail": "Decode a 2D octahedral coordinate into 3D"}
]

const VERSION_RUNTIME_METHODS := [
	{"label": "bump", "detail": "Advance the default or named version component"},
	{"label": "set_component", "detail": "Validate and update one component"},
	{"label": "set_version", "detail": "Copy values from another instance of the same version system"},
	{"label": "get_component", "detail": "Read one component value"},
	{"label": "has_component", "detail": "Check whether an optional component is present"},
	{"label": "get_suffix", "detail": "Read the accepted version suffix"},
	{"label": "is_valid", "detail": "Check whether the version value parsed successfully"},
	{"label": "compare", "detail": "Compare two instances of the same version system"},
	{"label": "is_greater_than", "detail": "Check whether this version is greater than another"},
	{"label": "is_less_than", "detail": "Check whether this version is less than another"},
	{"label": "is_equal_to", "detail": "Check whether two versions are equal"}
]

const MODIFIERS := [
	{"label": "public", "detail": "Public member declaration"},
	{"label": "private", "detail": "Private member declaration"},
	{"label": "incomplete func", "detail": "Declare an incomplete function"}
]


static func completion(text: String, position: Dictionary, encoding: String, source_path: String = "", overlays: Dictionary = {}) -> Array:
	var lines := Positions.lines_of(text)
	var at := Positions.to_gate(lines, int(position.get("line", 0)),
		int(position.get("character", 0)), encoding)
	var row := int(at.line) - 1
	if row < 0 or row >= lines.size():
		return []
	if not _is_code_position(lines, row, int(at.col) - 1):
		return []
	var prefix := lines[row].substr(0, mini(int(at.col) - 1, lines[row].length())).strip_edges()
	var candidates: Array = []
	var current_line := String(lines[row])
	var inside_versioning := _inside_versioning(lines, row)
	if prefix.begins_with("@explicit(") and not prefix.ends_with(")"):
		candidates = EXPLICIT_MODES
	elif prefix.begins_with("@"):
		candidates = ANNOTATIONS
	elif prefix in ["VectorN", "VectorNi", "nf", "ni", "n", "vecN", "vecNi"]:
		candidates = VECTOR_CONSTRUCTORS
	elif prefix == "transformer" or prefix.begins_with("transformer "):
		candidates = TRANSFORMER_MODES
	elif prefix.ends_with("."):
		if current_line.strip_edges().begins_with("versioning ") or inside_versioning:
			candidates = VERSIONING_METHODS
		else:
			var parts := prefix.trim_suffix(".").split(".")
			var receiver := String(parts[parts.size() - 1]) if not parts.is_empty() else ""
			if _is_vector_receiver(text, receiver):
				candidates = VECTOR_RUNTIME_METHODS
			elif _is_version_receiver(text, receiver):
				candidates = VERSION_RUNTIME_METHODS
			else:
				candidates = TRANSFORMER_METHODS
	elif inside_versioning and (current_line.begins_with("\t") or current_line.begins_with(" ")) and (prefix.is_empty() or prefix.ends_with(" ")):
		candidates = VERSIONING_DECLARATION_ITEMS
	elif prefix == "" or prefix.ends_with(" ") or prefix in ["pub", "priv", "incomplete", "incomplete f"]:
		candidates = MODIFIERS
	else:
		candidates = []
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
	var visible_aliases := _visible_aliases(text, row, source_path, overlays)
	var typed_prefix := ""
	var word_pattern := RegEx.new()
	word_pattern.compile("([A-Za-z_][A-Za-z0-9_]*)$")
	var word_match := word_pattern.search(prefix)
	if word_match != null:
		typed_prefix = word_match.get_string(1)
	for alias_name in visible_aliases:
		if not typed_prefix.is_empty() and not String(alias_name).begins_with(typed_prefix):
			continue
		items.append({
			"label": String(alias_name),
			"kind": 13,
			"detail": "Private alias → %s" % String(visible_aliases[alias_name]),
			"insertText": String(alias_name),
			"filterText": String(alias_name)
		})
	return items


static func hover(text: String, position: Dictionary, encoding: String, source_path: String = "", overlays: Dictionary = {}) -> Variant:
	var lines := Positions.lines_of(text)
	var at := Positions.to_gate(lines, int(position.get("line", 0)),
		int(position.get("character", 0)), encoding)
	var row := int(at.line) - 1
	if row < 0 or row >= lines.size():
		return null
	if not _is_code_position(lines, row, int(at.col) - 1):
		return null
	var line: String = lines[row]
	var column := clampi(int(at.col) - 1, 0, line.length())
	var annotation_start := column
	var annotation_cursor_on_symbol := column < line.length() and line[column] == "@"
	if annotation_cursor_on_symbol:
		annotation_start = column + 1
	else:
		while annotation_start > 0 and _is_identifier(line[annotation_start - 1]):
			annotation_start -= 1
	if annotation_cursor_on_symbol or (annotation_start > 0 and line[annotation_start - 1] == "@"):
		var annotation_end := annotation_start
		while annotation_end < line.length() and _is_identifier(line[annotation_end]):
			annotation_end += 1
		var annotation_topic := "@" + line.substr(annotation_start, annotation_end - annotation_start)
		var annotation_documentation := Documentation.get_topic(annotation_topic)
		if not annotation_documentation.is_empty():
			var annotation_range_start := annotation_start
			if annotation_cursor_on_symbol:
				annotation_range_start = annotation_start - 1
			return _hover_result(lines, row, annotation_range_start, annotation_end, annotation_documentation, encoding)
	var special_documentation := _special_topic_at(line, column)
	if not special_documentation.is_empty():
		return _hover_result(lines, row, column, mini(column + 1, line.length()), special_documentation, encoding)
	var start := column
	while start > 0 and _is_identifier(line[start - 1]):
		start -= 1
	var finish := column
	while finish < line.length() and _is_identifier(line[finish]):
		finish += 1
	if start >= finish:
		return null
	var word := line.substr(start, finish - start)
	if word == "aka":
		return _hover_result(lines, row, start, finish,
			"**aka** — declares a private compile-time alias.\n\nSyntax: `target aka AliasName`. The alias can refer to a direct value or reference. Class aliases are private to their class; aliases in `.door` headers are shared with files using that header. Aliases are resolved at compile time and are not runtime values.", encoding)
	var visible_aliases := _visible_aliases(text, row, source_path, overlays)
	if visible_aliases.has(word):
		var target := String(visible_aliases[word])
		return _hover_result(
			lines, row, start, finish,
			"**%s** — private compile-time alias.\n\nResolves to `%s`." % [word, target],
			encoding
		)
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


static func _alias_context(text: String, source_path: String, overlays: Dictionary) -> Dictionary:
	var expanded_source := text
	var origins: Array = []
	if not source_path.is_empty():
		var active_overlays := overlays.duplicate()
		active_overlays[source_path] = text
		var declarations := Builder._read_multi_declarations(text)
		var expanded: Dictionary = {}
		if String(declarations.get("class_name", "")).is_empty():
			expanded = DoorHeaders.expand(text, source_path, active_overlays)
		else:
			var source_index := Builder._build_source_index(Builder.find_gatepp_files("res://"), active_overlays)
			var build_source := Builder._get_build_source(source_path, "res://", active_overlays, source_index)
			if not bool(build_source.get("success", false)):
				return {}
			expanded = DoorHeaders.expand(
				String(build_source.get("source", text)),
				String(build_source.get("primary", source_path)),
				active_overlays,
				Array(build_source.get("line_origins", []))
			)
		if not bool(expanded.get("success", false)):
			return {}
		expanded_source = String(expanded.get("output", text))
		origins = expanded.get("line_origins", [])
	var resolved := Aliases.resolve(expanded_source, origins)
	if not bool(resolved.get("success", false)):
		return {}
	return {"resolved": resolved, "origins": origins}


static func _combined_line_for_source_row(row: int, source_path: String, origins: Array) -> int:
	if source_path.is_empty():
		return row + 1
	for index in range(origins.size()):
		var origin: Variant = origins[index]
		if origin is Dictionary and String(origin.get("source", "")) == source_path and int(origin.get("line", 0)) == row + 1:
			return index + 1
	return 0


static func _visible_aliases(text: String, row: int, source_path: String,
		overlays: Dictionary) -> Dictionary:
	var context := _alias_context(text, source_path, overlays)
	if context.is_empty():
		return {}
	var combined_line := _combined_line_for_source_row(row, source_path, context.get("origins", []))
	if combined_line == 0:
		return {}
	var visible: Dictionary = {}
	for declaration in context.resolved.get("alias_declarations", []):
		if int(declaration.get("line", 1)) <= combined_line:
			visible[String(declaration.get("name", ""))] = String(declaration.get("resolved_target", ""))
	return visible

static func semantic_tokens(text: String, source_path: String, overlays: Dictionary, encoding: String) -> Array:
	var lines := Positions.lines_of(text)
	var context := _alias_context(text, source_path, overlays)
	if context.is_empty():
		return []
	var declarations: Array = context.resolved.get("alias_declarations", [])
	var tokens: Array[Dictionary] = []
	var word_pattern := RegEx.new()
	word_pattern.compile("\\b[A-Za-z_][A-Za-z0-9_]*\\b")
	for row in range(lines.size()):
		var combined_line := _combined_line_for_source_row(row, source_path, context.get("origins", []))
		if combined_line == 0:
			continue
		var visible_aliases: Dictionary = {}
		var declaration_names: Dictionary = {}
		for declaration in declarations:
			var declaration_line := int(declaration.get("line", 1))
			var declaration_name := String(declaration.get("name", ""))
			if declaration_line <= combined_line:
				visible_aliases[declaration_name] = true
			if declaration_line == combined_line:
				declaration_names[declaration_name] = true
		if visible_aliases.is_empty():
			continue
		var line := String(lines[row])
		for match in word_pattern.search_all(line):
			var word := match.get_string()
			if not visible_aliases.has(word):
				continue
			var start := match.get_start()
			var finish := match.get_end()
			if not _is_code_position(lines, row, start):
				continue
			var is_declaration := declaration_names.has(word)
			var token_start: Dictionary = Positions.from_gate(lines, row + 1, start + 1, encoding)
			var token_end: Dictionary = Positions.from_gate(lines, row + 1, finish + 1, encoding)
			tokens.append({
				"line": int(token_start.get("line", row)),
				"character": int(token_start.get("character", start)),
				"length": int(token_end.get("character", finish)) - int(token_start.get("character", start)),
				"type": 0,
				"modifiers": 1 if is_declaration else 0
			})
	tokens.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.line) == int(b.line):
			return int(a.character) < int(b.character)
		return int(a.line) < int(b.line)
	)
	var data: Array[int] = []
	var previous_line := 0
	var previous_character := 0
	for token in tokens:
		var token_line := int(token.line)
		var token_character := int(token.character)
		var delta_line := token_line - previous_line
		var delta_character := token_character - previous_character if delta_line == 0 else token_character
		data.append_array([delta_line, delta_character, int(token.length), int(token.type), int(token.modifiers)])
		previous_line = token_line
		previous_character = token_character
	return data

static func _is_code_position(lines: PackedStringArray, target_row: int, target_column: int) -> bool:
	var source := "\n".join(lines)
	var target_index := clampi(target_column, 0, lines[target_row].length())
	for index in range(target_row):
		target_index += lines[index].length() + 1
	var cursor := 0
	var quote := ""
	var triple_quote := ""
	var escaped := false
	var in_comment := false
	while cursor < target_index:
		var character: String = source[cursor]
		if not triple_quote.is_empty():
			if source.substr(cursor, 3) == triple_quote:
				cursor += 3
				triple_quote = ""
				continue
			cursor += 1
			continue
		if in_comment:
			if character == "\n":
				in_comment = false
			cursor += 1
			continue
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			cursor += 1
			continue
		if character == "#":
			in_comment = true
			cursor += 1
			continue
		var possible_triple := source.substr(cursor, 3)
		if possible_triple == "\"\"\"" or possible_triple == "'''":
			triple_quote = possible_triple
			cursor += 3
			continue
		if character == "\"" or character == "'":
			quote = character
		cursor += 1
	return quote.is_empty() and triple_quote.is_empty() and not in_comment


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
		if line == "}" or (not line.is_empty() and not String(lines[index]).begins_with("\t") and not String(lines[index]).begins_with(" ")):
			return false
	return false


static func _is_identifier(character: String) -> bool:
	return character == "_" or character.is_valid_identifier() or character.is_valid_int()



static func _is_version_receiver(source: String, receiver: String) -> bool:
	if receiver.is_empty():
		return false
	if receiver in ["IntVer", "SemVer", "DropVer"]:
		return true
	var custom_types: Array[String] = []
	for source_line in source.split("\n", true):
		var line := String(source_line).strip_edges()
		if line.begins_with("versioning "):
			var declaration := line.trim_prefix("versioning ")
			var open := declaration.find("(")
			if open > 0:
				custom_types.append(declaration.left(open).strip_edges())
	if receiver in custom_types:
		return true
	for source_line in source.split("\n", true):
		var line := String(source_line).strip_edges()
		if not line.begins_with("var " + receiver):
			continue
		var declaration := line.trim_prefix("var " + receiver).strip_edges()
		if declaration.begins_with(":"):
			var type_name := declaration.trim_prefix(":").split("=")[0].strip_edges()
			if type_name in ["IntVer", "SemVer", "DropVer"] or type_name in custom_types:
				return true
		if declaration.begins_with(":=") or declaration.begins_with("="):
			var version_types: Array[String] = ["IntVer", "SemVer", "DropVer"]
			version_types.append_array(custom_types)
			for type_name in version_types:
				if declaration.contains(type_name + ".new("):
					return true
	return false


static func _is_vector_receiver(source: String, receiver: String) -> bool:
	if receiver in ["VectorN", "VectorNi"]:
		return true
	return VectorIndexing._collect_vector_names(source).has(receiver)
