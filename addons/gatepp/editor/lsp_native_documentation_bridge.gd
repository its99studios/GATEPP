@tool
extends Node

## Retrieves native Godot documentation through the editor's own GDScript LSP.

const Protocol := preload("res://addons/gate/editor/lsp_protocol.gd")

const HOST := "127.0.0.1"
const DEFAULT_PORT := 6005
const RETRY_SECONDS := 3.0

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


func _ready() -> void:
	set_process(true)


func _exit_tree() -> void:
	_disconnect()


func _process(delta: float) -> void:
	if not bool(ProjectSettings.get_setting("gatepp/lsp/enabled", false)):
		_disconnect()
		return
	if lsp_server == null or not is_instance_valid(lsp_server) or not bool(lsp_server.call("is_listening")):
		_disconnect()
		return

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
	if _reader.fault != "":
		_disconnect()
		return
	_flush()


func _connect() -> void:
	var port := int(ProjectSettings.get_setting("gatepp/lsp/gdscript_port", DEFAULT_PORT))
	if port < 1 or port > 65535:
		push_warning("[GATE++] Native documentation bridge has an invalid GDScript LSP port: %d." % port)
		return
	_peer = StreamPeerTCP.new()
	var error := _peer.connect_to_host(HOST, port)
	if error != OK:
		push_warning("[GATE++] Could not connect to the GDScript LSP on %s:%d: %s" % [HOST, port, error_string(error)])
		_peer = null
		return
	_peer.set_no_delay(true)
	print("[GATE++] Connecting to Godot's GDScript LSP on %s:%d." % [HOST, port])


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
		if String(message.method) == "gdscript/capabilities":
			var params: Variant = message.get("params", {})
			var class_count: int = -1
			if params is Dictionary:
				var native_classes: Variant = params.get("native_classes", [])
				if native_classes is Array:
					class_count = native_classes.size()
			print("[GATE++] Received Godot native documentation capabilities (%d classes)." % class_count)
			_queue_native_classes(params)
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
		return

	if not _pending_requests.has(request_id):
		return

	var native_class := String(_pending_requests[request_id])
	_pending_requests.erase(request_id)
	var result: Variant = message.get("result", null)
	if _loaded_class_count < 3:
		print("[GATE++] Native documentation response for %s: result_type=%s, result_keys=%s, has_error=%s." % [
			native_class,
			type_string(typeof(result)),
			JSON.stringify(result.keys()) if result is Dictionary else "[]",
			str(message.has("error"))
		])
	if message.has("error"):
		push_warning("[GATE++] Godot native documentation request failed for %s: %s" % [native_class, JSON.stringify(message.error)])
	if result is Dictionary and lsp_server != null and is_instance_valid(lsp_server):
		var native_documentation: Dictionary = result.duplicate(true)
		native_documentation["inherits"] = String(_native_class_parents.get(native_class, ""))
		lsp_server.call("set_native_documentation", native_class, native_documentation)
		_loaded_class_count += 1
	elif not message.has("error"):
		push_warning("[GATE++] Godot returned no native documentation for %s." % native_class)
	_send_next_class_request()
	if _pending_classes.is_empty() and _pending_requests.is_empty() and not _requested_classes.is_empty():
		print("[GATE++] Cached native Godot documentation for %d classes." % _loaded_class_count)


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
	var queued_before := _pending_classes.size()
	for entry in native_classes:
		if not entry is Dictionary:
			continue
		var native_class := String(entry.get("name", ""))
		if native_class.is_empty() or _requested_classes.has(native_class):
			continue
		_requested_classes[native_class] = true
		_native_class_parents[native_class] = String(entry.get("inherits", ""))
		_pending_classes.append(native_class)
	print("[GATE++] Queued %d native classes (%d new); first=%s." % [
		_pending_classes.size(),
		_pending_classes.size() - queued_before,
		_pending_classes[0] if not _pending_classes.is_empty() else "<none>"
	])
	_send_next_class_request()


func _send_next_class_request() -> void:
	if not _initialized or not _pending_requests.is_empty() or _pending_classes.is_empty():
		if not _pending_classes.is_empty() and _pending_requests.is_empty():
			print("[GATE++] Native request queue waiting: initialized=%s." % str(_initialized))
		return
	var native_class := _pending_classes.pop_front()
	var request_id := _next_request_id
	_next_request_id += 1
	_pending_requests[request_id] = native_class
	if request_id <= 4:
		print("[GATE++] Sending nativeSymbol request id=%d class=%s." % [request_id, native_class])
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
	_retry_elapsed = 0.0
