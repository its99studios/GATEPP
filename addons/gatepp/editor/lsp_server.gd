@tool
extends Node

## Godot-hosted, loopback-only GATE++ language server.

const Protocol := preload("res://addons/gate/editor/lsp_protocol.gd")
const Positions := preload("res://addons/gate/editor/lsp_positions.gd")
const Documents := preload("res://addons/gatepp/editor/lsp_documents.gd")
const Diagnostics := preload("res://addons/gatepp/compiler/diagnostics.gd")
const Features := preload("res://addons/gatepp/editor/lsp_features.gd")
const Navigation := preload("res://addons/gatepp/editor/lsp_navigation.gd")
const NativeDocumentation := preload("res://addons/gatepp/editor/lsp_native_documentation.gd")
const LspProvider := preload("res://addons/gatepp/editor/lsp_provider.gd")

const ENABLED_SETTING := "gatepp/lsp/enabled"
const PORT_SETTING := "gatepp/lsp/port"
const DEFAULT_ENABLED := false
const DEFAULT_PORT := 6105
const BIND_HOST := "127.0.0.1"
const SETTING_POLL_FRAMES := 30
const LOG_ERROR := 1

var _listener := TCPServer.new()
var _peer: StreamPeerTCP
var _reader: RefCounted = Protocol._Reader.new()
var _documents: RefCounted = Documents.new()
var _tx := PackedByteArray()
var _initialized := false
var _shutting_down := false
var _port := 0
var _failed_port := -1
var _polls := 0
var _encoding := Positions.UTF16
var _pending_diagnostics: Dictionary = {}
var _native_documentation: Dictionary = {}
var _door_diagnostics_provider := LspProvider.new()

func _ready() -> void:
	set_process(true)
	_apply_settings()

func _exit_tree() -> void:
	_stop()

func is_listening() -> bool:
	return _listener.is_listening()

func port() -> int:
	return _port


func set_native_documentation(native_class: String, documentation: Dictionary) -> void:
	if native_class.is_empty() or documentation.is_empty():
		return
	_native_documentation[native_class] = documentation


func clear_native_documentation() -> void:
	_native_documentation.clear()

func _process(_delta: float) -> void:
	_polls += 1
	if _polls % SETTING_POLL_FRAMES == 0:
		_apply_settings()
	if not _listener.is_listening():
		return
	_pump()
	_accept()
	_publish_due()

func _apply_settings() -> void:
	var enabled := bool(ProjectSettings.get_setting(ENABLED_SETTING, DEFAULT_ENABLED))
	if not enabled:
		_failed_port = -1
		if _listener.is_listening():
			_stop()
		return

	var wanted := int(ProjectSettings.get_setting(PORT_SETTING, DEFAULT_PORT))
	if wanted < 1 or wanted > 65535:
		push_error("[GATE++] Invalid LSP port %d; expected 1–65535." % wanted)
		return
	if _listener.is_listening() and wanted == _port:
		return
	if wanted == _failed_port:
		return
	_stop()
	var error := _listener.listen(wanted, BIND_HOST)
	if error != OK or _listener.get_local_port() != wanted:
		_failed_port = wanted
		push_error("[GATE++] Could not listen on %s:%d: %s" % [BIND_HOST, wanted, error_string(error)])
		return
	_port = wanted
	_failed_port = -1
	print("[GATE++] LSP listening on %s:%d" % [BIND_HOST, _port])

func _stop() -> void:
	_drop_peer()
	if _listener.is_listening():
		_listener.stop()
	_port = 0

func _accept() -> void:
	while _listener.is_connection_available():
		var incoming := _listener.take_connection()
		if incoming == null:
			continue
		if _peer != null:
			incoming.disconnect_from_host()
			continue
		_peer = incoming
		_peer.set_no_delay(true)
		_reader.reset()
		_documents.clear()
		_tx = PackedByteArray()
		_initialized = false
		_shutting_down = false
		_encoding = Positions.UTF16

func _pump() -> void:
	if _peer == null:
		return
	_peer.poll()
	if _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_drop_peer()
		return
	var available := _peer.get_available_bytes()
	if available > 0:
		var received := _peer.get_partial_data(available)
		if int(received[0]) == OK:
			_reader.feed(received[1])
	while true:
		var body: String = _reader.next_body()
		if body.is_empty():
			break
		var response := handle_text(body)
		if not response.is_empty():
			_tx.append_array(Protocol.frame(response))
	if _reader.fault != "":
		push_warning("[GATE++] LSP connection closed: %s" % _reader.fault)
		_drop_peer()
		return
	_flush()

func _flush() -> void:
	if _peer == null or _tx.is_empty():
		return
	var sent := _peer.put_partial_data(_tx)
	if int(sent[0]) != OK:
		_drop_peer()
		return
	_tx = _tx.slice(int(sent[1]))

func _drop_peer() -> void:
	if _peer != null:
		_peer.disconnect_from_host()
	_peer = null
	_reader.reset()
	_documents.clear()
	_pending_diagnostics.clear()
	_tx = PackedByteArray()
	_initialized = false
	_shutting_down = false

func handle_text(body: String) -> String:
	var parser := JSON.new()
	if parser.parse(body) != OK or not parser.data is Dictionary:
		return JSON.stringify(Protocol.failure(null, Protocol.PARSE_ERROR, "Invalid JSON-RPC message."))
	var message: Dictionary = parser.data
	var fault: String = Protocol.envelope_fault(message)
	if fault != "":
		return JSON.stringify(Protocol.failure(message.get("id", null), Protocol.INVALID_REQUEST, fault))
	var method := String(message.method)
	var params: Dictionary = message.get("params", {}) if message.get("params", {}) is Dictionary else {}
	if not message.has("id"):
		_notify(method, params)
		return ""
	return JSON.stringify(_answer(method, message.id, params))

func _answer(method: String, id: Variant, params: Dictionary) -> Dictionary:
	if method == "initialize":
		if _initialized:
			return Protocol.failure(id, Protocol.INVALID_REQUEST, "The LSP connection is already initialized.")
		_initialized = true
		var capabilities: Dictionary = params.get("capabilities", {})
		var general: Dictionary = capabilities.get("general", {}) if capabilities.get("general", {}) is Dictionary else {}
		_encoding = Positions.choose_encoding(general.get("positionEncodings", []))
		return Protocol.result(id, {
			"capabilities": {
				"positionEncoding": _encoding,
				"textDocumentSync": {"openClose": true, "change": 1, "save": {"includeText": false}},
				"completionProvider": {"triggerCharacters": ["@", " ", "."]},
				"hoverProvider": true,
				"definitionProvider": true,
				"referencesProvider": true,
				"renameProvider": true,
				"documentSymbolProvider": true,
				"semanticTokensProvider": {
					"legend": {"tokenTypes": ["type"], "tokenModifiers": ["declaration"]},
					"full": true
				}
			},
			"serverInfo": {"name": "GATE++", "version": "0.1.0"}
		})
	if not _initialized:
		return Protocol.failure(id, Protocol.SERVER_NOT_INITIALIZED, "Send initialize before other requests.")
	if _shutting_down:
		return Protocol.failure(id, Protocol.INVALID_REQUEST, "The LSP connection has been shut down.")
	if method == "shutdown":
		_shutting_down = true
		return Protocol.result(id, null)
	if method == "textDocument/semanticTokens/full" or method == "textDocument/completion" or method == "textDocument/hover" \
			or method == "textDocument/definition" or method == "textDocument/documentSymbol" \
			or method == "textDocument/references" or method == "textDocument/rename":
		var document: Dictionary = params.get("textDocument", {}) if params.get("textDocument", {}) is Dictionary else {}
		var found: Dictionary = Documents.path_of(String(document.get("uri", "")))
		if String(found.get("fault", "")) != "":
			return Protocol.failure(id, Protocol.INVALID_PARAMS, String(found.fault))
		var path := String(found.path)
		var source: String = _documents.text_of(path)
		var overlays := _document_overlays()
		if method == "textDocument/semanticTokens/full":
			return Protocol.result(id, {"data": Features.semantic_tokens(source, path, overlays, _encoding)})
		if method == "textDocument/completion":
			return Protocol.result(id, {
				"isIncomplete": false,
				"items": Features.completion(source, params.get("position", {}), _encoding, path, overlays)
			})
		if method == "textDocument/hover":
			var hover: Variant = Features.hover(source, params.get("position", {}), _encoding, path, overlays)
			if hover == null:
				hover = NativeDocumentation.hover(source, params.get("position", {}), _encoding, _native_documentation)
			return Protocol.result(id, hover)
		if method == "textDocument/documentSymbol":
			return Protocol.result(id, Navigation.document_symbols(path, source, overlays, _encoding))
		if method == "textDocument/references":
			var context: Dictionary = params.get("context", {}) if params.get("context", {}) is Dictionary else {}
			return Protocol.result(id, Navigation.references(
				path, source, params.get("position", {}), overlays, _encoding,
				bool(context.get("includeDeclaration", true))
			))
		if method == "textDocument/rename":
			return Protocol.result(id, Navigation.rename(
				path, source, params.get("position", {}), overlays, _encoding,
				String(params.get("newName", ""))
			))
		return Protocol.result(id, Navigation.definition(
			path, source, params.get("position", {}), overlays, _encoding
		))
	return Protocol.failure(id, Protocol.METHOD_NOT_FOUND, "GATE++ does not implement %s yet." % method)

func _notify(method: String, params: Dictionary) -> void:
	if method == "exit":
		_drop_peer()
		return
	if not _initialized or _shutting_down:
		return
	var document: Dictionary = params.get("textDocument", {}) if params.get("textDocument", {}) is Dictionary else {}
	var uri := String(document.get("uri", ""))
	if method == "textDocument/didOpen":
		var opened: Dictionary = _documents.open(uri, String(document.get("text", "")), int(document.get("version", 0)))
		if opened.fault == "":
			_schedule_diagnostics(String(opened.path), 1)
		else:
			_log_error(String(opened.fault))
	elif method == "textDocument/didChange":
		var changes: Array = params.get("contentChanges", [])
		if changes.is_empty():
			return
		var last: Dictionary = changes.back() if changes.back() is Dictionary else {}
		if last.has("range"):
			_log_error("GATE++ requires full document synchronization; ranged changes were ignored.")
			return
		var changed: Dictionary = _documents.change(uri, String(last.get("text", "")), int(document.get("version", 0)))
		if changed.fault == "":
			_schedule_diagnostics(String(changed.path), 3)
		else:
			_log_error(String(changed.fault))
	elif method == "textDocument/didSave":
		var saved := Documents.path_of(uri)
		if saved.fault == "":
			_schedule_diagnostics(String(saved.path), 1)
	elif method == "textDocument/didClose":
		var closed: Dictionary = _documents.close(uri)
		if closed.fault == "":
			_pending_diagnostics.erase(String(closed.path))
			_push("textDocument/publishDiagnostics", {"uri": uri, "diagnostics": []})
			_schedule_diagnostics(String(closed.path), 1)

func _schedule_diagnostics(path: String, polls: int) -> void:
	if path.get_extension().to_lower() == "door":
		if _documents.is_open(path):
			_pending_diagnostics[path] = polls
		return
	var overlays := _document_overlays()
	for affected_path in Diagnostics.document_paths(path, overlays):
		if _documents.is_open(affected_path):
			_pending_diagnostics[affected_path] = polls

func _document_overlays() -> Dictionary:
	var overlays: Dictionary = {}
	for open_path in _documents.paths():
		overlays[String(open_path)] = _documents.text_of(String(open_path))
	return overlays

func _publish_due() -> void:
	for path in _pending_diagnostics.keys():
		if not _pending_diagnostics.has(path):
			continue
		var remaining := int(_pending_diagnostics[path]) - 1
		if remaining > 0:
			_pending_diagnostics[path] = remaining
			continue
		_pending_diagnostics.erase(path)
		_publish_diagnostics(String(path))

func _publish_diagnostics(path: String) -> void:
	if not _documents.is_open(path):
		return
	if path.get_extension().to_lower() == "door":
		_push("textDocument/publishDiagnostics", {
			"uri": _documents.uri_of(path),
			"version": _documents.version_of(path),
			"diagnostics": _door_diagnostics_provider.diagnostics(path, _documents, _encoding)
		})
		return
	var overlays := _document_overlays()
	var affected_paths := Diagnostics.document_paths(path, overlays)
	var grouped: Dictionary = {}
	for affected_path in affected_paths:
		if _documents.is_open(affected_path):
			grouped[String(affected_path)] = []
	for diagnostic in Diagnostics.of_document(path, overlays):
		var diagnostic_path := String(diagnostic.get("path", path))
		if not grouped.has(diagnostic_path):
			continue
		var source: String = _documents.text_of(diagnostic_path)
		var lines := Positions.lines_of(source)
		var line := int(diagnostic.get("line", 1))
		var column := int(diagnostic.get("column", 1))
		var start := Positions.from_gate(lines, line, column, _encoding)
		var end_column := lines[line - 1].length() + 1 if line > 0 and line <= lines.size() else column + 1
		var finish := Positions.from_gate(lines, line, end_column, _encoding)
		grouped[diagnostic_path].append({
			"range": {"start": start, "end": finish},
			"severity": int(diagnostic.get("severity", 1)),
			"source": "gatepp",
			"code": String(diagnostic.get("code", "")),
			"message": String(diagnostic.get("message", "GATE++ diagnostic"))
		})
	for target_path in grouped:
		_pending_diagnostics.erase(String(target_path))
		_push("textDocument/publishDiagnostics", {
			"uri": _documents.uri_of(String(target_path)),
			"version": _documents.version_of(String(target_path)),
			"diagnostics": grouped[target_path]
		})

func _push(method: String, params: Dictionary) -> void:
	if _peer == null:
		return
	_tx.append_array(Protocol.frame(JSON.stringify(Protocol.notification_of(method, params))))

func _log_error(message: String) -> void:
	_push("window/logMessage", {"type": LOG_ERROR, "message": "[GATE++] " + message})
