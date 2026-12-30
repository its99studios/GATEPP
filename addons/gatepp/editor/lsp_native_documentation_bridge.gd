@tool
extends Node

## Uses Godot's GDScript LSP for generated-script diagnostics and native documentation.

const Protocol := preload("res://addons/gate/editor/lsp_protocol.gd")
const GeneratedDiagnostics := preload("res://addons/gatepp/compiler/generated_diagnostics.gd")

const HOST := "127.0.0.1"
const DEFAULT_PORT := 6005
const RETRY_SECONDS := 3.0
const GENERATED_SYNC_INTERVAL := 0.5

class _FrameReader extends RefCounted:
	const MAX_CONTENT_LENGTH := 4 * 1024 * 1024
	const _CR := 13
	const _LF := 10

	var fault := ""
	var _buffer := PackedByteArray()

	func feed(bytes: PackedByteArray) -> void:
		_buffer.append_array(bytes)

	func reset() -> void:
		_buffer = PackedByteArray()
		fault = ""

	func next_body() -> String:
		if fault != "":
			return ""
		var header_end := -1
		var index := 0
		while index + 3 < _buffer.size():
			if _buffer[index] == _CR and _buffer[index + 1] == _LF \
			and _buffer[index + 2] == _CR and _buffer[index + 3] == _LF:
				header_end = index
				break
			index += 1
		if header_end < 0:
			return ""

		var content_length := -1
		var header := _buffer.slice(0, header_end).get_string_from_utf8()
		for header_line in header.split("\r\n"):
			var separator := header_line.find(":")
			if separator < 0:
				continue
			if header_line.substr(0, separator).strip_edges().to_lower() != "content-length":
				continue
			var value := header_line.substr(separator + 1).strip_edges()
			if not value.is_valid_int():
				fault = "Godot LSP sent an invalid Content-Length."
				return ""
			content_length = int(value)
		if content_length < 0:
			fault = "Godot LSP sent a frame without Content-Length."
			return ""
		if content_length > MAX_CONTENT_LENGTH:
			fault = "Godot LSP sent a frame larger than the 4 MiB limit."
			return ""

		var body_start := header_end + 4
		if _buffer.size() - body_start < content_length:
			return ""
		var body := _buffer.slice(body_start, body_start + content_length).get_string_from_utf8()
		_buffer = _buffer.slice(body_start + content_length)
		return body


var lsp_server: Node
var lsp_provider: RefCounted
var _peer: StreamPeerTCP
var _reader := _FrameReader.new()
var _tx := PackedByteArray()
var _retry_elapsed := RETRY_SECONDS
var _initialize_sent := false
var _initialized := false
var _next_request_id := 2
var _pending_classes: Array[String] = []
var _pending_requests: Dictionary = {}
var _requested_classes: Dictionary = {}
var _native_class_parents: Dictionary = {}
var _loaded_class_count := 0
var _generated_sync_elapsed := 0.0
var _native_capabilities: Dictionary = {}
var _native_classes_queued := false
var _generated_script_paths := PackedStringArray()
var _last_connection_warning := ""
var _connection_attempt_logged := false
var _open_generated_documents: Dictionary = {}
var _reported_generated_diagnostics: Dictionary = {}



func _has_lsp_consumer() -> bool:
	if lsp_provider != null and is_instance_valid(lsp_provider):
		return true
	return lsp_server != null and is_instance_valid(lsp_server) and bool(lsp_server.call("is_listening"))


func _ready() -> void:
	set_process(true)


func _exit_tree() -> void:
	_disconnect()


func _process(delta: float) -> void:
	if lsp_server != null and not is_instance_valid(lsp_server):
		lsp_server = null

	if _peer == null:
		_retry_elapsed += delta
		if _retry_elapsed >= RETRY_SECONDS:
			_retry_elapsed = 0.0
			_connect()
		return

	_peer.poll()
	var status := _peer.get_status()
	if status == StreamPeerTCP.STATUS_CONNECTING:
		return
	if status != StreamPeerTCP.STATUS_CONNECTED:
		_disconnect()
		return

	if not _initialize_sent:
		_send_initialize()

	_read()
	if _initialized:
		if not _native_classes_queued and not _native_capabilities.is_empty() \
		and _has_lsp_consumer():
			_queue_native_classes(_native_capabilities)
			_native_classes_queued = true
		_generated_sync_elapsed += delta
		if _generated_sync_elapsed >= GENERATED_SYNC_INTERVAL:
			_generated_sync_elapsed = 0.0
			_sync_generated_documents()
	if _reader.fault != "":
		_disconnect()
		return
	_flush()


func _connect() -> void:
	var port := int(ProjectSettings.get_setting("gatepp/lsp/gdscript_port", DEFAULT_PORT))
	if port < 1 or port > 65535:
		_warn_connection_once("[GATE++] GDScript LSP bridge has an invalid port: %d." % port)
		return
	_peer = StreamPeerTCP.new()
	var error := _peer.connect_to_host(HOST, port)
	if error != OK:
		_warn_connection_once("[GATE++] Could not connect to Godot's GDScript LSP on %s:%d: %s" % [HOST, port, error_string(error)])
		_peer = null
		return
	_last_connection_warning = ""
	_peer.set_no_delay(true)
	if not _connection_attempt_logged:
		print("[GATE++] Connecting to Godot's GDScript LSP on %s:%d." % [HOST, port])
		_connection_attempt_logged = true


func _warn_connection_once(message: String) -> void:
	if message == _last_connection_warning:
		return
	_last_connection_warning = message
	push_warning(message)


func _send_initialize() -> void:
	_initialize_sent = true
	var root_path := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var root_uri_path := root_path.uri_encode().replace("%2F", "/").replace("%3A", ":")
	if root_uri_path.length() > 1 and root_uri_path[1] == ":":
		root_uri_path = "/" + root_uri_path
	var root_uri := "file://" + root_uri_path
	_send({
		"jsonrpc": "2.0",
		"id": 1,
		"method": "initialize",
		"params": {
			"processId": OS.get_process_id(),
			"rootPath": root_path,
			"rootUri": root_uri,
			"capabilities": {
				"general": {"positionEncodings": ["utf-16"]}
			},
			"clientInfo": {"name": "GATE++ Native Documentation Bridge", "version": "1.0"}
		}
	})


func _read() -> void:
	var available := _peer.get_available_bytes()
	if available > 0:
		var received := _peer.get_partial_data(available)
		if int(received[0]) == OK:
			_reader.feed(received[1])

	while true:
		var body: String = _reader.next_body()
		if body.is_empty():
			break
		var parsed: Variant = JSON.parse_string(body)
		if parsed is Dictionary:
			_handle_message(parsed)


func _handle_message(message: Dictionary) -> void:
	if message.has("method"):
		var method := String(message.method)
		if method == "textDocument/publishDiagnostics":
			_handle_generated_diagnostics(message.get("params", {}))
			return
		if method == "gdscript/capabilities":
			var params: Variant = message.get("params", {})
			var class_count: int = -1
			if params is Dictionary:
				var native_classes: Variant = params.get("native_classes", [])
				if native_classes is Array:
					class_count = native_classes.size()
			print("[GATE++] Received Godot native documentation capabilities (%d classes)." % class_count)
			if params is Dictionary:
				_native_capabilities = params.duplicate(true)
			if _has_lsp_consumer():
				_queue_native_classes(_native_capabilities)
				_native_classes_queued = true
		return

	if not message.has("id"):
		return

	var request_id := int(message.id)
	if request_id == 1:
		if message.has("error"):
			push_warning("[GATE++] Godot GDScript LSP initialization failed: %s" % JSON.stringify(message.error))
		else:
			_initialized = true
			print("[GATE++] Initialized connection to Godot's GDScript LSP.")
			_send({
				"jsonrpc": "2.0",
				"method": "initialized",
				"params": {}
			})
			_sync_generated_documents()
		return

	if not _pending_requests.has(request_id):
		return

	var native_class := String(_pending_requests[request_id])
	_pending_requests.erase(request_id)
	var result: Variant = message.get("result", null)
	if message.has("error"):
		push_warning("[GATE++] Godot native documentation request failed for %s: %s" % [native_class, JSON.stringify(message.error)])
	if result is Dictionary and _has_lsp_consumer():
		var native_documentation: Dictionary = result.duplicate(true)
		native_documentation["inherits"] = String(_native_class_parents.get(native_class, ""))
		if lsp_provider != null and is_instance_valid(lsp_provider):
			lsp_provider.call("set_native_documentation", native_class, native_documentation)
		if lsp_server != null and is_instance_valid(lsp_server) and bool(lsp_server.call("is_listening")):
			lsp_server.call("set_native_documentation", native_class, native_documentation)
		_loaded_class_count += 1
	elif not message.has("error"):
		push_warning("[GATE++] Godot returned no native documentation for %s." % native_class)
	_send_next_class_request()
	if _pending_classes.is_empty() and _pending_requests.is_empty() and not _requested_classes.is_empty():
		print("[GATE++] Cached native Godot documentation for %d classes." % _loaded_class_count)


## Sets the generated scripts whose GDScript diagnostics should be collected.
## Paths are the expected .gd outputs; if GATE rejected a script, its
## corresponding .gd.rejected file is inspected instead.
func set_generated_scripts(paths: PackedStringArray) -> void:
	_generated_script_paths = paths.duplicate()
	if _initialized:
		_sync_generated_documents()


func _sync_generated_documents() -> void:
	if not _initialized or _peer == null:
		return
	var wanted: Dictionary = {}
	for generated_path in _generated_script_paths:
		var validation_path := String(generated_path)
		var rejected_path := validation_path + ".rejected"
		var has_generated := FileAccess.file_exists(validation_path)
		var has_rejected := FileAccess.file_exists(rejected_path)
		if has_rejected and (
				not has_generated
				or FileAccess.get_modified_time(rejected_path) >= FileAccess.get_modified_time(validation_path)
		):
			validation_path = rejected_path
		elif not has_generated:
			continue
		var source := FileAccess.get_file_as_string(validation_path)
		# Keep the URI on the .gd path so Godot's GDScript LSP recognizes the
		# document even when its contents came from GATE's .gd.rejected artifact.
		var uri := _path_to_uri(String(generated_path))
		wanted[uri] = true
		var content_hash := source.sha256_text()
		var previous: Dictionary = _open_generated_documents.get(uri, {})
		if String(previous.get("sha256", "")) == content_hash:
			continue
		if not previous.is_empty():
			_reported_generated_diagnostics.erase(uri)
			_send({
				"jsonrpc": "2.0",
				"method": "textDocument/didClose",
				"params": {"textDocument": {"uri": uri}}
			})
		_send({
			"jsonrpc": "2.0",
			"method": "textDocument/didOpen",
			"params": {
				"textDocument": {
					"uri": uri,
					"languageId": "gdscript",
					"version": int(previous.get("version", 0)) + 1,
					"text": source
				}
			}
		})
		_open_generated_documents[uri] = {
			"path": validation_path,
			"generated_path": String(generated_path),
			"sha256": content_hash,
			"version": int(previous.get("version", 0)) + 1
		}
	for uri in _open_generated_documents.keys():
		if wanted.has(uri):
			continue
		_send({
			"jsonrpc": "2.0",
			"method": "textDocument/didClose",
			"params": {"textDocument": {"uri": String(uri)}}
		})
		_open_generated_documents.erase(uri)
		_reported_generated_diagnostics.erase(uri)


func _handle_generated_diagnostics(params: Variant) -> void:
	if not params is Dictionary:
		return
	var uri := String(params.get("uri", ""))
	if not _open_generated_documents.has(uri):
		return
	var document: Dictionary = _open_generated_documents[uri]
	var diagnostics: Variant = params.get("diagnostics", [])
	if not diagnostics is Array:
		return
	var signature := JSON.stringify(diagnostics)
	if String(_reported_generated_diagnostics.get(uri, "")) == signature:
		return
	_reported_generated_diagnostics[uri] = signature
	if diagnostics.is_empty():
		return
	var validation_path := String(document.get("path", ""))
	var generated_path := String(document.get("generated_path", validation_path))
	var generated_source := FileAccess.get_file_as_string(validation_path)
	var gate_path := generated_path.trim_suffix(".gd") + ".gate"
	var source_map := _read_source_map(gate_path + ".map")
	for item in diagnostics:
		if not item is Dictionary:
			continue
		var severity := int(item.get("severity", 1))
		if severity > 2:
			continue
		var description := GeneratedDiagnostics.describe(
			validation_path,
			item,
			source_map,
			generated_source
		)
		var message := "[GATE++] " + GeneratedDiagnostics.format(description)
		if severity == 1:
			push_error(message)
		else:
			push_warning(message)


func _read_source_map(map_path: String) -> Dictionary:
	if not FileAccess.file_exists(map_path):
		return {}
	var file := FileAccess.open(map_path, FileAccess.READ)
	if file == null:
		return {}
	var parser := JSON.new()
	var error := parser.parse(file.get_as_text())
	file.close()
	if error != OK or not parser.data is Dictionary:
		return {}
	return parser.data


func _path_to_uri(path: String) -> String:
	var absolute_path := ProjectSettings.globalize_path(path)
	var encoded_path := absolute_path.uri_encode().replace("%2F", "/").replace("%3A", ":")
	if encoded_path.length() > 1 and encoded_path[1] == ":":
		encoded_path = "/" + encoded_path
	return "file://" + encoded_path


func _queue_native_classes(params: Variant) -> void:
	if not params is Dictionary:
		return
	var native_classes: Variant = params.get("native_classes", [])
	if not native_classes is Array:
		push_warning("[GATE++] Godot's GDScript LSP sent an invalid native class list.")
		return
	if native_classes.is_empty():
		push_warning("[GATE++] Godot's GDScript LSP reported no native classes.")
		return
	for entry in native_classes:
		if not entry is Dictionary:
			continue
		var native_class := String(entry.get("name", ""))
		if native_class.is_empty() or _requested_classes.has(native_class):
			continue
		_requested_classes[native_class] = true
		_native_class_parents[native_class] = String(entry.get("inherits", ""))
		_pending_classes.append(native_class)
	_send_next_class_request()


func _send_next_class_request() -> void:
	if not _initialized or not _pending_requests.is_empty() or _pending_classes.is_empty():
		return
	var native_class := _pending_classes.pop_front()
	var request_id := _next_request_id
	_next_request_id += 1
	_pending_requests[request_id] = native_class
	_send({
		"jsonrpc": "2.0",
		"id": request_id,
		"method": "textDocument/nativeSymbol",
		"params": {
			"native_class": native_class,
			"symbol_name": ""
		}
	})


func _send(message: Dictionary) -> void:
	if _peer == null:
		return
	_tx.append_array(Protocol.frame(JSON.stringify(message)))


func _flush() -> void:
	if _peer == null or _tx.is_empty():
		return
	var sent := _peer.put_partial_data(_tx)
	if int(sent[0]) != OK:
		_disconnect()
		return
	_tx = _tx.slice(int(sent[1]))


func _disconnect() -> void:
	if _peer != null:
		_peer.disconnect_from_host()
	_peer = null
	_reader.reset()
	_tx = PackedByteArray()
	_initialize_sent = false
	_initialized = false
	_next_request_id = 2
	_pending_classes.clear()
	_pending_requests.clear()
	_requested_classes.clear()
	_native_class_parents.clear()
	_loaded_class_count = 0
	_generated_sync_elapsed = 0.0
	_native_capabilities.clear()
	_native_classes_queued = false
	_open_generated_documents.clear()
	_reported_generated_diagnostics.clear()
	_retry_elapsed = 0.0
