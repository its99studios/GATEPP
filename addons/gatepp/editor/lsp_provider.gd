@tool
extends RefCounted

## GATE++ language dialect registered with GATE's LSP host.
## The shared host owns transport and document synchronization; this provider owns
## GATE++ language intelligence and diagnostics.

const Positions := preload("res://addons/gate/editor/lsp_positions.gd")
const Features := preload("res://addons/gatepp/editor/lsp_features.gd")
const Navigation := preload("res://addons/gatepp/editor/lsp_navigation.gd")
const NativeDocumentation := preload("res://addons/gatepp/editor/lsp_native_documentation.gd")
const Diagnostics := preload("res://addons/gatepp/compiler/diagnostics.gd")
const DoorHeaders := preload("res://addons/gatepp/compiler/door_header_processor.gd")

var _native_documentation: Dictionary = {}


func handles(method: String) -> bool:
	return method in [
		"textDocument/completion",
		"textDocument/signatureHelp",
		"textDocument/hover",
		"textDocument/definition",
		"textDocument/documentSymbol",
		"textDocument/references",
		"textDocument/rename",
		"textDocument/semanticTokens/full",
	]


func answer(method: String, path: String, source: String, params: Dictionary,
		documents: RefCounted, encoding: String) -> Variant:
	var overlays := _overlays(documents)
	var position: Dictionary = params.get("position", {}) if params.get("position", {}) is Dictionary else {}
	match method:
		"textDocument/completion":
			return {
				"isIncomplete": false,
				"items": Features.completion(source, position, encoding, path, overlays)
			}
		"textDocument/signatureHelp":
			return null
		"textDocument/hover":
			var hover: Variant = Features.hover(source, position, encoding, path, overlays)
			if hover == null:
				hover = NativeDocumentation.hover(source, position, encoding, _native_documentation)
			return hover
		"textDocument/definition":
			return Navigation.definition(path, source, position, overlays, encoding)
		"textDocument/documentSymbol":
			return Navigation.document_symbols(path, source, overlays, encoding)
		"textDocument/references":
			var context: Dictionary = params.get("context", {}) if params.get("context", {}) is Dictionary else {}
			return Navigation.references(path, source, position, overlays, encoding,
				bool(context.get("includeDeclaration", true)))
		"textDocument/rename":
			return Navigation.rename(path, source, position, overlays, encoding,
				String(params.get("newName", "")))
		"textDocument/semanticTokens/full":
			return {"data": Features.semantic_tokens(source, path, overlays, encoding)}
	return null


func document_paths(path: String, documents: RefCounted) -> PackedStringArray:
	if path.get_extension().to_lower() == "door":
		return PackedStringArray([path])
	return Diagnostics.document_paths(path, _overlays(documents))


func diagnostics(path: String, documents: RefCounted, encoding: String) -> Array:
	var overlays := _overlays(documents)
	var raw: Array[Dictionary] = []
	if path.get_extension().to_lower() == "gatepp":
		raw = Diagnostics.of_document(path, overlays)
	elif path.get_extension().to_lower() == "door":
		var expanded: Dictionary = DoorHeaders.expand(documents.call("text_of", path), path, overlays)
		if not bool(expanded.get("success", false)):
			var line := int(expanded.get("line", 1))
			raw = [{
				"source": "gatepp",
				"path": path,
				"line": line,
				"column": 1,
				"severity": Diagnostics.SEVERITY_ERROR,
				"code": "GATEPP_DOOR_HEADER",
				"message": String(expanded.get("message", "Door Header expansion failed."))
			}]
		else:
			raw = Diagnostics.of_text(
				String(expanded.get("output", "")),
				path,
				Array(expanded.get("line_origins", []))
			)
	var out: Array = []
	for item in raw:
		if String(item.get("path", path)) != path:
			continue
		var source := String(documents.call("text_of", path))
		var lines := Positions.lines_of(source)
		var line := int(item.get("line", 1))
		var column := int(item.get("column", 1))
		var start := Positions.from_gate(lines, line, column, encoding)
		var end_column := lines[line - 1].length() + 1 if line > 0 and line <= lines.size() else column + 1
		var finish := Positions.from_gate(lines, line, end_column, encoding)
		out.append({
			"range": {"start": start, "end": finish},
			"severity": int(item.get("severity", Diagnostics.SEVERITY_ERROR)),
			"source": "gatepp",
			"code": String(item.get("code", "")),
			"message": String(item.get("message", "GATE++ diagnostic"))
		})
	return out


func set_native_documentation(native_class: String, documentation: Dictionary) -> void:
	if native_class.is_empty() or documentation.is_empty():
		return
	_native_documentation[native_class] = documentation


func clear_native_documentation() -> void:
	_native_documentation.clear()


func _overlays(documents: RefCounted) -> Dictionary:
	var overlays: Dictionary = {}
	for path in documents.call("paths"):
		overlays[String(path)] = documents.call("text_of", String(path))
	return overlays
