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
	failures += int(not _test_notification_document_lifecycle())
	failures += int(not _test_feature_request_dispatch())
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


func _test_notification_document_lifecycle() -> bool:
	var server = Server.new()
	_message(server, "initialize")
	var path := ProjectSettings.globalize_path("res://tests/lsp_server_overlay.gatepp").replace("\\\\", "/")
	var uri := "file://" + path
	var opened := {
		"jsonrpc": "2.0",
		"method": "textDocument/didOpen",
		"params": {"textDocument": {"uri": uri, "version": 1, "text": "var health = 100"}}
	}
	var open_reply := server.handle_text(JSON.stringify(opened))
	var documents = server.get("_documents")
	var open_ok: bool = open_reply == "" and documents.is_open("res://tests/lsp_server_overlay.gatepp") \\
		and documents.text_of("res://tests/lsp_server_overlay.gatepp") == "var health = 100"
	var changed := {
		"jsonrpc": "2.0",
		"method": "textDocument/didChange",
		"params": {
			"textDocument": {"uri": uri, "version": 2},
			"contentChanges": [{"text": "var health = 200"}]
		}
	}
	server.handle_text(JSON.stringify(changed))
	var change_ok: bool = documents.text_of("res://tests/lsp_server_overlay.gatepp") == "var health = 200" \\
		and documents.version_of("res://tests/lsp_server_overlay.gatepp") == 2
	var closed := {
		"jsonrpc": "2.0",
		"method": "textDocument/didClose",
		"params": {"textDocument": {"uri": uri}}
	}
	server.handle_text(JSON.stringify(closed))
	var close_ok: bool = not documents.is_open("res://tests/lsp_server_overlay.gatepp")
	server.free()
	return _report("handles didOpen, full didChange and didClose notifications", open_ok and change_ok and close_ok)


func _test_feature_request_dispatch() -> bool:
	var server = Server.new()
	var initialized := _message(server, "initialize")
	var capabilities: Dictionary = initialized.get("result", {}).get("capabilities", {})
	var path := ProjectSettings.globalize_path("res://tests/lsp_feature_request.gatepp").replace("\\\\", "/")
	var uri := "file://" + path
	server.handle_text(JSON.stringify({
		"jsonrpc": "2.0",
		"method": "textDocument/didOpen",
		"params": {"textDocument": {"uri": uri, "version": 1, "text": "@"}}
	}))
	var completion := _message(server, "textDocument/completion", 2, {
		"textDocument": {"uri": uri},
		"position": {"line": 0, "character": 1}
	})
	var items: Array = completion.get("result", {}).get("items", [])
	var has_multi := false
	for item in items:
		if String(item.get("label", "")) == "@multi":
			has_multi = true
	var passed: bool = capabilities.has("completionProvider") and capabilities.get("hoverProvider", false) \\
		and has_multi
	server.free()
	return _report("advertises and dispatches GATE++ completion and hover", passed)

func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
