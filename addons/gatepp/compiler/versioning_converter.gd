@tool
class_name GATEPPVersioningConverter
extends RefCounted

const Component := "_GATEPPVersionComponent"


static func convert(source: String) -> Dictionary:
	var lines := source.split("\n", true)
	var output := PackedStringArray()
	var known_systems: Dictionary = {"IntVer": false, "SemVer": false, "DropVer": false}
	var requires_tool := false
	var known_components: Dictionary = {"V": true, "M": true, "m": true, "p": true, "y": true, "d": true}
	var index := 0
	while index < lines.size():
		var header := _parse_header(String(lines[index]))
		if header.is_empty():
			if String(lines[index]).strip_edges().begins_with("versioning"):
				return _failure("Invalid versioning declaration header.", index + 1)
			output.append(String(lines[index]))
			index += 1
			continue
		var declaration_line := index + 1
		var body: Array[String] = []
		if bool(header.c_block):
			index += 1
			while index < lines.size() and String(lines[index]).strip_edges() != "}":
				body.append(String(lines[index]))
				index += 1
			if index >= lines.size():
				return _failure("Unclosed versioning C-block.", declaration_line)
		else:
			var base_indent := _indent(String(lines[index]))
			index += 1
			while index < lines.size():
				var candidate := String(lines[index])
				if candidate.strip_edges().is_empty():
					body.append(candidate)
					index += 1
					continue
				if _indent(candidate) <= base_indent:
					break
				body.append(candidate)
				index += 1
		if known_systems.has(String(header.name)):
			return _failure("Version system '%s' is already defined." % String(header.name), declaration_line)
		var parsed := _parse_body(body, header.components)
		if not bool(parsed.get("success", false)):
			return _failure(String(parsed.get("message", "Invalid versioning declaration.")), declaration_line + int(parsed.get("line", 1)))
		var generated := _generate_class(String(header.name), header.components, parsed)
		output.append(generated)
		requires_tool = true
		known_systems[String(header.name)] = not String(parsed.callbacks.change).is_empty() or not String(parsed.callbacks.breaking_change).is_empty()
		for component in header.components:
			known_components[String(component)] = true
		if bool(header.c_block):
			index += 1
	var converted_source := "\n".join(output)
	if requires_tool and not converted_source.split("\n", true).has("@tool"):
		converted_source = "@tool\n" + converted_source
	return {"success": true, "output": _rewrite_constructors(converted_source, known_systems, known_components)}


static func _parse_header(line: String) -> Dictionary:
	var clean := line.strip_edges()
	if not clean.begins_with("versioning "):
		return {}
	var c_block := clean.ends_with("{")
	var declaration := clean.trim_prefix("versioning ").trim_suffix("{").trim_suffix(":").strip_edges()
	var open := declaration.find("(")
	var close := declaration.rfind(")")
	if open <= 0 or close <= open:
		return {}
	if not declaration.substr(close + 1).strip_edges().is_empty():
		return {}
	var name := declaration.left(open).strip_edges()
	if not name.is_valid_identifier():
		return {}
	var components: Array[String] = []
	for part in declaration.substr(open + 1, close - open - 1).split(","):
		var component := String(part).strip_edges()
		if not component.is_valid_identifier() or components.has(component):
			return {}
		components.append(component)
	if components.is_empty():
		return {}
	return {"name": name, "components": components, "c_block": c_block}


static func _parse_body(body: Array[String], components: Array[String]) -> Dictionary:
	var format := ""
	var suffixes: Array[String] = []
	var definitions: Dictionary = {}
	var callbacks := {"change": "", "breaking_change": ""}
	var seen_format := false
	for index in range(body.size()):
		var line := _strip_comment(String(body[index])).strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		if line.begins_with("format ") or line.begins_with("format="):
			var equal := line.find("=")
			if equal < 0 or seen_format:
				return _error(index, "A versioning system must declare exactly one format.")
			format = line.substr(equal + 1).strip_edges()
			seen_format = true
			continue
		if line.begins_with("accept_suffixes("):
			var close := line.rfind(")")
			if close < 0:
				return _error(index, "Invalid accept_suffixes() declaration.")
			var suffix_arguments := _split_arguments(line.substr(16, close - 16))
			if suffix_arguments.is_empty():
				return _error(index, "accept_suffixes() requires at least one suffix.")
			for suffix in suffix_arguments:
				var clean_suffix := String(suffix).strip_edges()
				if clean_suffix.begins_with('"') and clean_suffix.ends_with('"'):
					clean_suffix = clean_suffix.substr(1, clean_suffix.length() - 2)
				elif clean_suffix.begins_with('"') and clean_suffix.ends_with('"X'):
					clean_suffix = clean_suffix.substr(1, clean_suffix.length() - 3) + "X"
				elif clean_suffix.begins_with("'") and clean_suffix.ends_with("'"):
					clean_suffix = clean_suffix.substr(1, clean_suffix.length() - 2)
				if clean_suffix.is_empty() or suffixes.has(clean_suffix):
					return _error(index, "Suffixes must be non-empty and unique.")
				suffixes.append(clean_suffix)
			continue
		if line.begins_with("change.connect(") or line.begins_with("breaking_change.connect("):
			var signal_name := "change" if line.begins_with("change.") else "breaking_change"
			var open := line.find("(")
			var close := line.rfind(")")
			if close < 0 or not String(line.substr(open + 1, close - open - 1)).strip_edges().is_valid_identifier():
				return _error(index, "Signal connections require a method name.")
			callbacks[signal_name] = String(line.substr(open + 1, close - open - 1)).strip_edges()
			continue
		var dot := line.find(".")
		var open := line.find("(", dot)
		var close := line.find(")", open)
		if dot <= 0 or open < 0 or close < 0:
			return _error(index, "Unrecognized version component configuration.")
		var component := line.left(dot).strip_edges()
		if not components.has(component):
			return _error(index, "Unknown version component '%s'." % component)
		var method := line.substr(dot + 1, open - dot - 1).strip_edges()
		var arguments := _split_arguments(line.substr(open + 1, close - open - 1))
		var definition: Dictionary = definitions.get(component, {"limits": [], "optional": false, "no_reset": false, "is_bump": false, "then_remove": false})
		match method:
			"limit":
				if not definition.limits.is_empty():
					return _error(index, "A component can only declare limit() once.")
				if arguments.is_empty():
					return _error(index, "limit() requires at least one allowed value.")
				var values: Array = []
				for argument in arguments:
					var value := _parse_value(String(argument).strip_edges())
					if value == null:
						return _error(index, "Version limits must be integer or string values; '.' is reserved.")
					if values.has(value):
						return _error(index, "Version limits cannot contain duplicates.")
					values.append(value)
				definition.limits = values
				var tail := line.substr(close + 1).strip_edges()
				if not tail.is_empty() and tail != ".then_remove()":
					return _error(index, "Only then_remove() may follow limit().")
				definition.then_remove = tail == ".then_remove()"
			"optional":
				if not arguments.is_empty() or not line.substr(close + 1).strip_edges().is_empty():
					return _error(index, "optional() does not accept arguments.")
				definition.optional = true
			"no_reset":
				if not arguments.is_empty() or not line.substr(close + 1).strip_edges().is_empty():
					return _error(index, "no_reset() does not accept arguments.")
				definition.no_reset = true
			"is_bump":
				if not arguments.is_empty() or not line.substr(close + 1).strip_edges().is_empty():
					return _error(index, "is_bump() does not accept arguments.")
				definition.is_bump = true
			_:
				return _error(index, "Unknown version component option '%s'." % method)
		definitions[component] = definition
	if not seen_format or format.is_empty():
		return {"success": false, "line": maxi(1, body.size()), "message": "A versioning system must declare a format."}
	var format_cursor := 0
	for component in components:
		var position := format.find(component, format_cursor)
		if position < 0:
			return {"success": false, "line": 1, "message": "Every version component must appear once in declaration order in format."}
		if format.find(component, position + component.length()) >= 0:
			return {"success": false, "line": 1, "message": "A version component may only appear once in format."}
		format_cursor = position + component.length()
	var bump_components := 0
	for component in definitions:
		if bool(definitions[component].is_bump):
			bump_components += 1
		var values: Array = definitions[component].limits
		if bool(definitions[component].then_remove) and (values.is_empty() or not values[0] is String):
			return {"success": false, "line": 1, "message": "then_remove() can only be used with string component limits."}
		if not values.is_empty() and values[0] is String:
			for value in values:
				if not value is String:
					return {"success": false, "line": 1, "message": "A component limit cannot mix strings and integers."}
		else:
			for value in values:
				if not value is int:
					return {"success": false, "line": 1, "message": "A component limit cannot mix strings and integers."}
	if bump_components > 1:
		return {"success": false, "line": 1, "message": "Only one version component can be marked as the default bump."}
	var schema: Array[Dictionary] = []
	for component in components:
		var definition: Dictionary = definitions.get(component, {})
		schema.append({
			"name": component,
			"limits": definition.get("limits", []),
			"optional": bool(definition.get("optional", false)),
			"no_reset": bool(definition.get("no_reset", false)),
			"is_bump": bool(definition.get("is_bump", false)),
			"then_remove": bool(definition.get("then_remove", false))
		})
	return {"success": true, "format": format, "suffixes": suffixes, "schema": schema, "callbacks": callbacks}


static func _generate_class(name: String, components: Array[String], parsed: Dictionary) -> String:
	var component_expressions := PackedStringArray()
	for definition in parsed.schema:
		component_expressions.append(
			"%s.new(%s, %s, %s, %s, %s, %s)" % [
				Component,
				JSON.stringify(String(definition.name)),
				var_to_str(definition.limits),
				str(bool(definition.optional)),
				str(bool(definition.no_reset)),
				str(bool(definition.is_bump)),
				str(bool(definition.then_remove))
			]
		)
	var suffix_values := PackedStringArray()
	for suffix in parsed.suffixes:
		suffix_values.append(JSON.stringify(String(suffix)))
	var suffix_expression := "[" + ", ".join(suffix_values) + "]"
	var callbacks: Dictionary = parsed.callbacks
	var result := "class %s extends \"res://addons/gatepp/runtime/version.gd\":\n" % name
	result += "\tconst %s = preload(\"res://addons/gatepp/runtime/version_component.gd\")\n" % Component
	result += "\tstatic var _SCHEMA: Array = []\n"
	result += "\tstatic func _get_schema() -> Array:\n"
	result += "\t\tif _SCHEMA.is_empty():\n"
	result += "\t\t\t_SCHEMA = [%s]\n" % ", ".join(component_expressions)
	result += "\t\treturn _SCHEMA\n"
	result += "\tfunc _init(value: Variant = null, owner: Object = null) -> void:\n"
	result += "\t\t_initialize_version(_get_schema(), %s, %s, value, %s)\n" % [
		JSON.stringify(String(parsed.format)),
		suffix_expression,
		JSON.stringify(name)
	]
	result += "\t\tconfigure_callbacks(owner, %s, %s)\n" % [
		JSON.stringify(String(callbacks.change)),
		JSON.stringify(String(callbacks.breaking_change))
	]
	return result


static func _split_arguments(value: String) -> Array[String]:
	var result: Array[String] = []
	var current := ""
	var quote := ""
	var depth := 0
	for character in value:
		if not quote.is_empty():
			current += character
			if character == quote:
				quote = ""
			continue
		if character == '"' or character == "'":
			quote = character
			current += character
		elif character in ["(", "[", "{"]:
			depth += 1
			current += character
		elif character in [")", "]", "}"]:
			depth -= 1
			current += character
		elif character == "," and depth == 0:
			result.append(current.strip_edges())
			current = ""
		else:
			current += character
	if not current.strip_edges().is_empty():
		result.append(current.strip_edges())
	return result


static func _parse_value(value: String) -> Variant:
	var clean := value.strip_edges()
	if clean.is_valid_int():
		var integer := clean.to_int()
		return integer if integer >= 0 else null
	if clean == ".":
		return null
	if (clean.begins_with('"') and clean.ends_with('"')) or (clean.begins_with("'") and clean.ends_with("'")):
		var quoted_value := clean.substr(1, clean.length() - 2)
		return null if quoted_value == "." else quoted_value
	if clean.is_valid_identifier():
		return clean
	return null


static func _error(index: int, message: String) -> Dictionary:
	return {"success": false, "line": index + 1, "message": message}


static func _failure(message: String, line: int) -> Dictionary:
	return {"success": false, "message": message, "line": line}


static func _indent(line: String) -> int:
	var count := 0
	for character in line:
		if character == "\t" or character == " ":
			count += 1
		else:
			break
	return count



static func _rewrite_constructors(source: String, known_systems: Dictionary, known_components: Dictionary) -> String:
	var output := source
	var masked := _mask_non_code(source)
	var constructor_regex := RegEx.new()
	constructor_regex.compile("(?<![A-Za-z0-9_.])([A-Za-z_][A-Za-z0-9_]*)\\(([A-Za-z]+[0-9]+(?:\\.[0-9]+)*|[0-9]+(?:\\.[0-9]+)*)(?:-([A-Za-z][A-Za-z0-9]*))?\\)")
	var replacements: Array[Dictionary] = []
	for match in constructor_regex.search_all(masked):
		var name := match.get_string(1)
		if not known_systems.has(name):
			continue
		replacements.append({
			"start": match.get_start(),
			"end": match.get_end(),
			"text": "%s.new(%s%s)" % [name, JSON.stringify(match.get_string(2) + ("-" + match.get_string(3) if not match.get_string(3).is_empty() else "")), ", self" if bool(known_systems.get(name, false)) else ""]
		})
	var shorthand_regex := RegEx.new()
	shorthand_regex.compile("(?<![A-Za-z0-9_])v([0-9]+(?:\\.[0-9]+)+)(?:-([A-Za-z][A-Za-z0-9]*))?")
	for match in shorthand_regex.search_all(masked):
		replacements.append({
			"start": match.get_start(),
			"end": match.get_end(),
			"text": "SemVer.new(%s)" % JSON.stringify(match.get_string(1) + ("-" + match.get_string(2) if not match.get_string(2).is_empty() else ""))
		})
	var assignment_regex := RegEx.new()
	var system_names := PackedStringArray(["IntVer", "SemVer", "DropVer"])
	for system_name in known_systems:
		if not system_names.has(String(system_name)):
			system_names.append(String(system_name))
	assignment_regex.compile("(:\\s*)(" + "|".join(system_names) + ")\\s*=\\s*([A-Za-z]+[0-9]+(?:\\.[0-9]+)*|[0-9]+(?:\\.[0-9]+)*)(?:-([A-Za-z][A-Za-z0-9]*))?")
	for match in assignment_regex.search_all(masked):
		replacements.append({
			"start": match.get_start(3),
			"end": match.get_end(3),
			"text": "%s.new(%s%s)" % [match.get_string(2), JSON.stringify(match.get_string(3) + ("-" + match.get_string(4) if not match.get_string(4).is_empty() else "")), ", self" if bool(known_systems.get(match.get_string(2), false)) else ""]
		})
	replacements.sort_custom(func(left: Dictionary, right: Dictionary) -> bool: return int(left.start) > int(right.start))
	for replacement in replacements:
		output = output.substr(0, int(replacement.start)) + String(replacement.text) + output.substr(int(replacement.end))
	return _rewrite_component_arguments(output, known_components)


static func _rewrite_component_arguments(source: String, known_components: Dictionary) -> String:
	var output := source
	var masked := _mask_non_code(source)
	var expression := RegEx.new()
	expression.compile("(\\.(?:bump|get_component|set_component|has_component)\\s*\\(\\s*)([A-Za-z_][A-Za-z0-9_]*)(\\s*(?:,|\\)))")
	var replacements: Array[Dictionary] = []
	for match in expression.search_all(masked):
		var component := match.get_string(2)
		if not known_components.has(component):
			continue
		replacements.append({"start": match.get_start(2), "end": match.get_end(2), "text": JSON.stringify(component)})
	replacements.sort_custom(func(left: Dictionary, right: Dictionary) -> bool: return int(left.start) > int(right.start))
	for replacement in replacements:
		output = output.substr(0, int(replacement.start)) + String(replacement.text) + output.substr(int(replacement.end))
	return output


static func _mask_non_code(source: String) -> String:
	var output := ""
	var quote := ""
	var triple_quote := false
	var escaped := false
	var in_comment := false
	var index := 0
	while index < source.length():
		var character := source[index]
		if in_comment:
			if character == "\n":
				in_comment = false
				output += "\n"
			else:
				output += " "
			index += 1
			continue
		if not quote.is_empty():
			if triple_quote and source.substr(index, 3) == quote + quote + quote:
				output += "   "
				index += 3
				quote = ""
				triple_quote = false
				escaped = false
				continue
			if not triple_quote and character == quote and not escaped:
				quote = ""
			if character == "\n":
				output += "\n"
			else:
				output += " "
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			index += 1
			continue
		if character == "#":
			in_comment = true
			output += " "
		elif character == '"' or character == "'":
			if source.substr(index, 3) == character + character + character:
				quote = character
				triple_quote = true
				output += "   "
				index += 3
				continue
			quote = character
			output += " "
		else:
			output += character
		index += 1
	return output

static func _strip_comment(line: String) -> String:
	var quote := ""
	var escaped := false
	for index in range(line.length()):
		var character := line[index]
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == '"' or character == "'":
			quote = character
		elif character == "#":
			return line.left(index)
	return line
