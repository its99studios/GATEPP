@tool
extends RefCounted

## A source-mapped declaration index for GATE++ editor features.
##
## The index parses the same combined @multi source used by the builder, but
## keeps each declaration anchored to the original .gatepp/.door file and line.
## It intentionally indexes declarations only; reference resolution is layered
## on top of this shared data by the LSP features.

const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const DoorHeaders := preload("res://addons/gatepp/compiler/door_header_processor.gd")
const Aliases := preload("res://addons/gatepp/compiler/alias_resolver.gd")
const TickCycles := preload("res://addons/gatepp/compiler/tick_cycle_declaration_parser.gd")
const UIDLiterals := preload("res://addons/gatepp/compiler/uid_literal_converter.gd")
const GroupedVariables := preload("res://addons/gatepp/compiler/grouped_variable_converter.gd")
const FunctionSpecificConstants := preload("res://addons/gatepp/compiler/function_specific_constant_converter.gd")
const AccessModifiers := preload("res://addons/gatepp/compiler/access_modifier_converter.gd")
const TickFunctions := preload("res://addons/gatepp/compiler/tick_function_converter.gd")
const IncompleteFunctions := preload("res://addons/gatepp/compiler/incomplete_function_converter.gd")
const ParameterGroups := preload("res://addons/gatepp/compiler/parameter_type_grouping_converter.gd")
const Functions := preload("res://addons/gatepp/compiler/function_converter.gd")
const Blocks := preload("res://addons/gatepp/compiler/block_converter.gd")
const Transformers := preload("res://addons/gatepp/compiler/transformer_converter.gd")
const Versioning := preload("res://addons/gatepp/compiler/versioning_converter.gd")
const GateIndex := preload("res://addons/gate/editor/index.gd")
const GateLookup := preload("res://addons/gate/editor/lookup.gd")
const GateAST := preload("res://addons/gate/compiler/ast.gd")


static func of_document(source_path: String, source_text: String,
		overlays: Dictionary = {}, source_index: Dictionary = {}) -> Dictionary:
	var active_overlays := overlays.duplicate()
	active_overlays[source_path] = source_text
	var build_source := Builder._get_build_source(source_path, "res://", active_overlays, source_index)
	if not bool(build_source.get("success", false)):
		return _failure(String(build_source.get("error", "Could not prepare GATE++ source.")))

	var source := String(build_source.get("source", ""))
	var origins: Array = build_source.get("line_origins", [])
	var door_result: Dictionary = DoorHeaders.expand(
		source, source_path, active_overlays, origins
	)
	if not bool(door_result.get("success", false)):
		return _failure(String(door_result.get("message", "Could not expand Door Headers.")))
	source = String(door_result.get("output", source))
	origins = door_result.get("line_origins", origins)

	var alias_origins: Array = origins.duplicate()
	var alias_result: Dictionary = Aliases.resolve(source, origins)
	if not bool(alias_result.get("success", false)):
		return _failure(String(alias_result.get("message", "Could not resolve aliases.")))
	var alias_declarations: Array = alias_result.get("alias_declarations", [])
	var alias_output := String(alias_result.get("output", source))
	origins = Builder._remap_line_origins(source, alias_output, origins)
	source = alias_output

	var tick_cycle_result: Dictionary = TickCycles.parse(source)
	if bool(tick_cycle_result.get("success", false)):
		var tick_cycle_output := String(tick_cycle_result.get("output", source))
		origins = Builder._remap_line_origins(source, tick_cycle_output, origins)
		source = tick_cycle_output

	var uid_result: Dictionary = UIDLiterals.convert(source)
	if bool(uid_result.get("success", false)):
		var uid_output := String(uid_result.get("output", source))
		origins = Builder._remap_line_origins(source, uid_output, origins)
		source = uid_output

	var grouped_result: Dictionary = GroupedVariables.convert(source)
	if bool(grouped_result.get("success", false)):
		var grouped_output := String(grouped_result.get("output", source))
		origins = Builder._remap_line_origins(source, grouped_output, origins)
		source = grouped_output

	var specific_result: Dictionary = FunctionSpecificConstants.convert(source)
	if bool(specific_result.get("success", false)):
		var specific_output := String(specific_result.get("output", source))
		origins = Builder._remap_line_origins(source, specific_output, origins)
		source = specific_output

	var access_output := AccessModifiers.convert(source)
	origins = Builder._remap_line_origins(source, access_output, origins)
	source = access_output

	var tick_result: Dictionary = TickFunctions.convert(source)
	if bool(tick_result.get("success", false)):
		var tick_output := String(tick_result.get("output", source))
		origins = Builder._remap_line_origins(source, tick_output, origins)
		source = tick_output

	var incomplete_output := IncompleteFunctions.convert(source)
	origins = Builder._remap_line_origins(source, incomplete_output, origins)
	source = incomplete_output

	var parameter_result := ParameterGroups.convert(source)
	if bool(parameter_result.get("success", false)):
		var parameter_output := String(parameter_result.get("output", source))
		origins = Builder._remap_line_origins(source, parameter_output, origins)
		source = parameter_output

	var versioning_result: Dictionary = Versioning.convert(source)
	if bool(versioning_result.get("success", false)):
		var versioning_output := String(versioning_result.get("output", source))
		origins = Builder._remap_line_origins(source, versioning_output, origins)
		source = versioning_output

	var transformer_result: Dictionary = Transformers.convert(source)
	if bool(transformer_result.get("success", false)):
		var transformer_output := String(transformer_result.get("output", source))
		origins = Builder._remap_line_origins(source, transformer_output, origins)
		source = transformer_output

	var function_output := Functions.convert(source)
	origins = Builder._remap_line_origins(source, function_output, origins)
	source = function_output

	var block_output := Blocks.new().convert(source)
	origins = Builder._remap_line_origins(source, block_output, origins)
	source = block_output

	var module := GateIndex.module_for(source, source_path, GateIndex.registry())
	if module == null:
		return _failure("GATE could not parse the prepared GATE++ source.")

	var source_lines := source_text.split("\n", true)
	var source_texts := active_overlays.duplicate()
	source_texts[source_path] = source_text
	var symbols: Array[Dictionary] = []
	if not module.class_name_decl.is_empty():
		var class_origin := _origin_for(origins, module.class_name_line, source_path)
		symbols.append(_entry(
			module.class_name_decl, 5, class_origin, source_lines,
			[], module.class_name_line, source_path, source_texts
		))
	symbols.append_array(_symbols_for(module.members, origins, source_path, source_lines, source_texts))
	for alias_declaration in alias_declarations:
		var alias_line := int(alias_declaration.get("line", 1))
		var alias_origin := _origin_for(alias_origins, alias_line, source_path)
		var alias_name := String(alias_declaration.get("name", ""))
		if alias_name.is_empty():
			continue
		symbols.append(_entry(
			alias_name, 13, alias_origin, source_lines, [], alias_line,
			source_path, source_texts, {}, "Alias → %s" % String(alias_declaration.get("resolved_target", ""))
		))
	return {
		"success": true,
		"symbols": symbols,
		"source": source,
		"line_origins": origins
	}


static func _failure(message: String) -> Dictionary:
	return {"success": false, "error": message, "symbols": []}


static func _symbols_for(nodes: Array, origins: Array, fallback_path: String,
		primary_lines: PackedStringArray, source_texts: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for node in nodes:
		if not (node is GateAST._ASTNode):
			continue
		var name := ""
		var kind := 0
		var detail := ""
		var children: Array[Dictionary] = []
		if node is GateAST._ClassDecl:
			name = node.name
			kind = 5
			var class_origin := _origin_for(origins, node.line, fallback_path)
			var class_line := _line_for(class_origin, fallback_path, primary_lines, source_texts).strip_edges()
			if class_line.begins_with("versioning ") or _has_versioning_declaration(name, source_texts, fallback_path, primary_lines):
				kind = 3
				detail = "Versioning"
			else:
				children = _symbols_for(node.members, origins, fallback_path, primary_lines, source_texts)
		elif node is GateAST._FuncDecl:
			name = node.name
			kind = 12
			detail = "private" if node.visibility == "priv" else "public"
			var function_origin := _origin_for(origins, node.line, fallback_path)
			var original_line := _line_for(function_origin, fallback_path, primary_lines, source_texts)
			if original_line.begins_with("tick "):
				kind = 6
				name = name.trim_prefix("_tick_")
		elif node is GateAST._VarDecl:
			name = node.name
			var var_origin := _origin_for(origins, node.line, fallback_path)
			var var_line := _line_for(var_origin, fallback_path, primary_lines, source_texts).strip_edges()
			var is_transformer := var_line.begins_with("transformer ")
			kind = 25 if is_transformer else (14 if node.is_const else 8)
			detail = "Transformer" if is_transformer else ("private" if node.visibility == "priv" else "public")
		elif node is GateAST._SignalDecl:
			name = node.name
			kind = 24
		elif node is GateAST._EnumDecl:
			name = node.name
			kind = 10
			for key_index in range(node.keys.size()):
				var key_name := String(node.keys[key_index])
				var key_line: int = int(node.key_lines[key_index]) if key_index < node.key_lines.size() else int(node.line)
				var key_origin := _origin_for(origins, key_line, fallback_path)
				children.append(_entry(key_name, 22, key_origin, primary_lines, [], key_line, fallback_path, source_texts))
		elif node is GateAST._TypeAliasDecl:
			name = node.name
			kind = 13
		if name.is_empty() or kind == 0:
			continue
		var declaration_origin := _origin_for(origins, node.line, fallback_path)
		var end_transformed_line := GateLookup._extent(node)
		if node is GateAST._EnumDecl:
			end_transformed_line = maxi(end_transformed_line, int(node.end_line))
		var end_origin := _origin_for(origins, end_transformed_line, fallback_path)
		result.append(_entry(
			name, kind, declaration_origin, primary_lines, children, node.line,
			fallback_path, source_texts, end_origin, detail
		))
	return result


static func _has_versioning_declaration(name: String, source_texts: Dictionary,
		fallback_path: String, primary_lines: PackedStringArray) -> bool:
	var candidate_paths := PackedStringArray()
	for path in source_texts:
		candidate_paths.append(String(path))
	if not candidate_paths.has(fallback_path):
		candidate_paths.append(fallback_path)
	for path in candidate_paths:
		var source_text := String(source_texts[path]) if source_texts.has(path) else ""
		if source_text.is_empty() and path == fallback_path:
			source_text = "\n".join(primary_lines)
		for line in source_text.split("\n", true):
			var declaration := String(line).strip_edges()
			if declaration.begins_with("versioning " + name + "("):
				return true
	return false


static func _entry(name: String, kind: int, origin: Dictionary,
		primary_lines: PackedStringArray, children: Array, source_line: int,
		fallback_path: String, source_texts: Dictionary,
		end_origin: Dictionary = {}, detail: String = "") -> Dictionary:
	var path := String(origin.get("source", ""))
	var line := int(origin.get("line", source_line))
	var written := _line_for(origin, fallback_path, primary_lines, source_texts).trim_suffix("\r")
	var column := _name_column(written, name)
	var end_path := String(end_origin.get("source", path))
	var finish_origin := end_origin if not end_origin.is_empty() and end_path == path else origin
	var end_line := int(finish_origin.get("line", line))
	var end_written := _line_for(finish_origin, fallback_path, primary_lines, source_texts).trim_suffix("\r")
	if end_written.is_empty():
		end_written = written
	return {
		"name": name,
		"kind": kind,
		"path": path,
		"line": line,
		"column": column,
		"end_line": maxi(line, end_line),
		"end_column": end_written.length() + 1,
		"detail": detail,
		"children": children
	}


static func _origin_for(origins: Array, line: int, fallback_path: String) -> Dictionary:
	var index := line - 1
	if index >= 0 and index < origins.size() and origins[index] is Dictionary:
		return origins[index]
	return {"source": fallback_path, "line": line}


static func _line_for(origin: Dictionary, fallback_path: String,
		primary_lines: PackedStringArray, source_texts: Dictionary) -> String:
	var path := String(origin.get("source", fallback_path))
	var line := int(origin.get("line", 0))
	if path == fallback_path or path.is_empty():
		return primary_lines[line - 1] if line > 0 and line <= primary_lines.size() else ""
	var text := String(source_texts[path]) if source_texts.has(path) else (
		FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	)
	if text.is_empty():
		return ""
	var lines := text.split("\n", true)
	return lines[line - 1] if line > 0 and line <= lines.size() else ""


static func _name_column(line: String, name: String) -> int:
	var column := line.find(name)
	if column < 0:
		return 1
	return column + 1
