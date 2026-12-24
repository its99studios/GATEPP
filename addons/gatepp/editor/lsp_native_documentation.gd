@tool
extends RefCounted

## Resolves native Godot symbols using documentation fetched from Godot's own LSP.

const Positions := preload("res://addons/gate/editor/lsp_positions.gd")


static func hover(text: String, position: Dictionary, encoding: String, native_classes: Dictionary) -> Variant:
	if native_classes.is_empty():
		return null

	var lines := Positions.lines_of(text)
	var at := Positions.to_gate(
		lines,
		int(position.get("line", 0)),
		int(position.get("character", 0)),
		encoding
	)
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
	var documentation := ""

	var class_symbol: Variant = native_classes.get(word)
	if class_symbol is Dictionary:
		documentation = _format_symbol(word, class_symbol)
	else:
		var owner := _owner_for_word(lines, row, start, native_classes)
		var member: Dictionary = _find_member(native_classes, owner, word)
		if not member.is_empty():
			var member_owner := String(member.get("native_class", owner))
			if member_owner.is_empty():
				member_owner = owner
			documentation = _format_symbol(member_owner + "." + word, member)
		else:
			var global_member: Dictionary = _find_member(native_classes, "@GlobalScope", word)
			if not global_member.is_empty():
				documentation = _format_symbol("@GlobalScope." + word, global_member)
			else:
				var matches: Array[Dictionary] = []
				var seen: Dictionary = {}
				for native_class in native_classes:
					var candidate: Dictionary = _find_direct_member(native_classes[native_class], word)
					if candidate.is_empty():
						continue
					var rendered := _format_symbol(String(native_class) + "." + word, candidate)
					if seen.has(rendered):
						continue
					seen[rendered] = true
					matches.append({"rendered": rendered})
				if matches.size() == 1:
					documentation = String(matches[0].rendered)
				elif matches.size() > 1:
					var sections := PackedStringArray()
					for match_data in matches:
						sections.append(String(match_data.rendered))
					documentation = "\n\n---\n\n".join(sections)

	if documentation.is_empty():
		return null

	return {
		"contents": {"kind": "markdown", "value": documentation},
		"range": {
			"start": Positions.from_gate(lines, row + 1, start + 1, encoding),
			"end": Positions.from_gate(lines, row + 1, finish + 1, encoding)
		}
	}


static func _owner_for_word(lines: PackedStringArray, row: int, start: int, native_classes: Dictionary) -> String:
	var line: String = lines[row]
	var left := line.substr(0, start)
	var dot := left.rfind(".")
	if dot >= 0:
		var receiver := left.substr(0, dot).strip_edges()
		var receiver_start := receiver.length() - 1
		while receiver_start >= 0 and _is_identifier(receiver[receiver_start]):
			receiver_start -= 1
		var receiver_name := receiver.substr(receiver_start + 1)
		if native_classes.has(receiver_name):
			return receiver_name
		var inferred := _declared_type(lines, receiver_name, native_classes)
		if inferred != "":
			return inferred
		if receiver_name == "self":
			return _extended_class(lines, native_classes)
	return _extended_class(lines, native_classes)


static func _declared_type(lines: PackedStringArray, variable_name: String, native_classes: Dictionary) -> String:
	if variable_name.is_empty():
		return ""
	for source_line in lines:
		var line := String(source_line).strip_edges()
		for declaration in ["var " + variable_name, "const " + variable_name]:
			var declaration_start := line.find(declaration)
			if declaration_start < 0:
				continue
			var after_name := declaration_start + declaration.length()
			if after_name < line.length() and line[after_name] == ":":
				var type_text := line.substr(after_name + 1).strip_edges()
				var type_name := ""
				for character in type_text:
					if not _is_identifier(character):
						break
					type_name += character
				if native_classes.has(type_name):
					return type_name
			var assignment := line.find("=", after_name)
			if assignment >= 0:
				var expression := line.substr(assignment + 1).strip_edges()
				var constructor := expression.find(".new(")
				if constructor > 0:
					var inferred_type := expression.substr(0, constructor).strip_edges()
					if native_classes.has(inferred_type):
						return inferred_type
	return ""


static func _extended_class(lines: PackedStringArray, native_classes: Dictionary) -> String:
	for source_line in lines:
		var line := String(source_line).strip_edges()
		if not line.begins_with("extends "):
			continue
		var type_name := line.substr(8).strip_edges()
		var separator := type_name.find(" ")
		if separator >= 0:
			type_name = type_name.substr(0, separator)
		if native_classes.has(type_name):
			return type_name
	return ""


static func _find_member(native_classes: Dictionary, native_class: String, member_name: String) -> Dictionary:
	var current := native_class
	var visited: Dictionary = {}
	while not current.is_empty() and not visited.has(current):
		visited[current] = true
		var symbol: Variant = native_classes.get(current, {})
		var member := _find_direct_member(symbol, member_name)
		if not member.is_empty():
			return member
		if not symbol is Dictionary:
			break
		current = String(symbol.get("inherits", ""))
	return {}


static func _find_direct_member(class_symbol: Variant, member_name: String) -> Dictionary:
	if not class_symbol is Dictionary:
		return {}
	var children: Variant = class_symbol.get("children", [])
	if not children is Array:
		return {}
	for child in children:
		if child is Dictionary and String(child.get("name", "")) == member_name:
			return child
	return {}


static func _format_symbol(identifier: String, symbol: Dictionary) -> String:
	var markdown := "### `%s`" % identifier
	var detail := String(symbol.get("detail", ""))
	if not detail.is_empty():
		markdown += "\n\n`%s`" % detail
	if bool(symbol.get("deprecated", false)):
		markdown += "\n\n**Deprecated.**"
	var description := _to_markdown(String(symbol.get("documentation", "")))
	if not description.is_empty():
		markdown += "\n\n" + description
	return markdown


static func _to_markdown(documentation: String) -> String:
	var markdown := documentation.strip_edges()
	if markdown.is_empty():
		return ""

	markdown = markdown.replace("[lb]", "\\[").replace("[rb]", "\\]")
	markdown = markdown.replace("[br]", "\n\n")
	markdown = markdown.replace("[code]", "`").replace("[/code]", "`")
	markdown = markdown.replace("[kbd]", "`").replace("[/kbd]", "`")
	markdown = markdown.replace("[b]", "**").replace("[/b]", "**")
	markdown = markdown.replace("[i]", "*").replace("[/i]", "*")
	markdown = markdown.replace("[u]", "__").replace("[/u]", "__")
	markdown = markdown.replace("[s]", "~~").replace("[/s]", "~~")
	markdown = markdown.replace("[codeblock]", "```gdscript").replace("[/codeblock]", "```")
	markdown = markdown.replace("[codeblocks]", "").replace("[/codeblocks]", "")
	markdown = markdown.replace("[gdscript]", "```gdscript").replace("[/gdscript]", "```")

	var link_tags := RegEx.new()
	link_tags.compile("\\[(class|method|member|signal|enum|constant|annotation|constructor|operator|theme_item|param) ([^\\]]+)\\]")
	markdown = link_tags.sub(markdown, "`$2`", true)

	var tag_pattern := RegEx.new()
	tag_pattern.compile("\\[/?[a-zA-Z][^\\]]*\\]")
	markdown = tag_pattern.sub(markdown, "", true)
	return markdown.strip_edges()


static func _is_identifier(character: String) -> bool:
	return character == "_" or character.is_valid_identifier() or character.is_valid_int()
