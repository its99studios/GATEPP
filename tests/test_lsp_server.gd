extends SceneTree

const Server := preload("res://addons/gatepp/editor/lsp_server.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var failures := 0
	failures += int(not _test_requires_initialization())
	failures += int(not _test_initialize_capabilities())
	failures += int(not _test_rejects_duplicate_initialize())
	failures += int(not _test_unknown_method())
	failures += int(not _test_shutdown_state())
	if failures == 0:
		print("GATE++ LSP server: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ LSP server: %d test(s) failed." % failures)
		quit(1)

func _message(server: Node, method: String, id: int = 1, params: Dictionary = {}) -> Dictionary:
	var response: Variant = JSON.parse_string(server.handle_text(JSON.stringify({
		"jsonrpc": "2.0",
		"id": id,
		"method": method,
		"params": params
	})))
	return response if response is Dictionary else {}

func _test_requires_initialization() -> bool:
	var server = Server.new()
	var response := _message(server, "textDocument/hover")
	var passed: bool = int(response.get("error", {}).get("code", 0)) == -32002
	server.free()
	return _report("requires initialize before requests", passed)

func _test_initialize_capabilities() -> bool:
	var server = Server.new()
	var response := _message(server, "initialize", 1, {})
	var capabilities: Dictionary = response.get("result", {}).get("capabilities", {})
	var sync: Dictionary = capabilities.get("textDocumentSync", {})
	var passed: bool = capabilities.get("positionEncoding", "") == "utf-16" and bool(sync.get("openClose", false)) and int(sync.get("change", 0)) == 1
	server.free()
	return _report("advertises full document synchronization and UTF-16 positions", passed)

func _test_rejects_duplicate_initialize() -> bool:
	var server = Server.new()
	_message(server, "initialize")
	var response := _message(server, "initialize", 2)
	var passed: bool = int(response.get("error", {}).get("code", 0)) == -32600
	server.free()
	return _report("rejects duplicate initialization", passed)

func _test_unknown_method() -> bool:
	var server = Server.new()
	_message(server, "initialize")
	var response := _message(server, "workspace/executeCommand", 2)
	var passed: bool = int(response.get("error", {}).get("code", 0)) == -32601
	server.free()
	return _report("returns method-not-found for unsupported requests", passed)


func _test_shutdown_state() -> bool:
	var server = Server.new()
	_message(server, "initialize")
	var shutdown := _message(server, "shutdown", 2)
	var after_shutdown := _message(server, "textDocument/hover", 3)
	var passed: bool = shutdown.has("result") and int(after_shutdown.get("error", {}).get("code", 0)) == -32600
	server.free()
	return _report("rejects requests after shutdown", passed)

func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
