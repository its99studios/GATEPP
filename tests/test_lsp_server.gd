extends SceneTree

const GATEPP_TEST_MODE := "isolated"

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
	failures += int(not _test_native_hover_dispatch())
	failures += int(not _test_definition_ignores_non_identifiers())
	failures += int(not _test_cross_file_definition())
	failures += int(not _test_lsp_enable_setting())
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
	var passed: bool = capabilities.get("positionEncoding", "") == "utf-16" and bool(sync.get("openClose", false)) and int(sync.get("change", 0)) == 1 \
		and bool(capabilities.get("definitionProvider", false)) and bool(capabilities.get("documentSymbolProvider", false))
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
	var path := ProjectSettings.globalize_path("res://tests/lsp_server_overlay.gatepp").replace("\\", "/")
	var uri := "file://" + path
	var opened := {
		"jsonrpc": "2.0",
		"method": "textDocument/didOpen",
		"params": {"textDocument": {"uri": uri, "version": 1, "text": "var health = 100"}}
	}
	var open_reply := server.handle_text(JSON.stringify(opened))
	var documents = server.get("_documents")
	var open_ok: bool = open_reply == "" and documents.is_open("res://tests/lsp_server_overlay.gatepp") \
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
	var change_ok: bool = documents.text_of("res://tests/lsp_server_overlay.gatepp") == "var health = 200" \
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
	var path := ProjectSettings.globalize_path("res://tests/lsp_feature_request.gatepp").replace("\\", "/")
	var uri := "file://" + path
	var source := """@multi
class_name LspFeatureRequest
extends RefCounted

func heal():
	pass

func revive():
	heal()
"""
	server.handle_text(JSON.stringify({
		"jsonrpc": "2.0",
		"method": "textDocument/didOpen",
		"params": {"textDocument": {"uri": uri, "version": 1, "text": source}}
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
	var symbols_response := _message(server, "textDocument/documentSymbol", 3, {
		"textDocument": {"uri": uri}
	})
	var symbols: Array = symbols_response.get("result", [])
	var has_class := _has_symbol(symbols, "LspFeatureRequest")
	var has_heal := _has_symbol(symbols, "heal")
	var definition := _message(server, "textDocument/definition", 4, {
		"textDocument": {"uri": uri},
		"position": {"line": 8, "character": 2}
	})
	var location: Dictionary = definition.get("result", {}) if definition.get("result", {}) is Dictionary else {}
	var range: Dictionary = location.get("range", {})
	var start_position: Dictionary = range.get("start", {})
	var passed: bool = (
		capabilities.has("completionProvider")
		and capabilities.get("hoverProvider", false)
		and has_multi
		and has_class
		and has_heal
		and String(location.get("uri", "")) == uri
		and int(start_position.get("line", -1)) == 4
	)
	server.free()
	return _report("advertises and dispatches completion, hover, document symbols and definition", passed)


func _test_native_hover_dispatch() -> bool:
	var server = Server.new()
	_message(server, "initialize")
	server.set_native_documentation("Node2D", {
		"name": "Node2D",
		"documentation": "A native 2D node.",
		"children": []
	})
	var path := ProjectSettings.globalize_path("res://tests/lsp_native_hover.gatepp").replace("\\", "/")
	var uri := "file://" + path
	server.handle_text(JSON.stringify({
		"jsonrpc": "2.0",
		"method": "textDocument/didOpen",
		"params": {"textDocument": {"uri": uri, "version": 1, "text": "extends Node2D"}}
	}))
	var response := _message(server, "textDocument/hover", 2, {
		"textDocument": {"uri": uri},
		"position": {"line": 0, "character": 10}
	})
	var contents: Dictionary = response.get("result", {}).get("contents", {})
	var passed: bool = String(contents.get("value", "")).contains("A native 2D node.")
	server.free()
	return _report("serves cached native documentation through LSP hover", passed)


func _has_symbol(symbols: Array, name: String) -> bool:
	for symbol in symbols:
		if symbol is Dictionary:
			if String(symbol.get("name", "")) == name:
				return true
			if _has_symbol(symbol.get("children", []), name):
				return true
	return false


func _test_definition_ignores_non_identifiers() -> bool:
	var server = Server.new()
	_message(server, "initialize")
	var path := ProjectSettings.globalize_path("res://tests/lsp_definition_empty.gatepp").replace("\\", "/")
	var uri := "file://" + path
	server.handle_text(JSON.stringify({
		"jsonrpc": "2.0",
		"method": "textDocument/didOpen",
		"params": {"textDocument": {"uri": uri, "version": 1, "text": "var health: int = 100"}}
	}))
	var response := _message(server, "textDocument/definition", 2, {
		"textDocument": {"uri": uri},
		"position": {"line": 0, "character": 16}
	})
	var passed: bool = response.has("result") and response.result == null
	server.free()
	return _report("returns null when the caret is not on an identifier", passed)


func _test_cross_file_definition() -> bool:
	var server = Server.new()
	_message(server, "initialize")
	var source_path := ProjectSettings.globalize_path("res://tests/lsp_definition_source.gatepp").replace("\\", "/")
	var source_uri := "file://" + source_path
	var source := "func invoke():\n\tremote_method()\n"
	var target_path := ProjectSettings.globalize_path("res://tests/lsp_definition_target.gatepp").replace("\\", "/")
	var target_uri := "file://" + target_path
	server.handle_text(JSON.stringify({
		"jsonrpc": "2.0",
		"method": "textDocument/didOpen",
		"params": {"textDocument": {"uri": target_uri, "version": 1, "text": "func remote_method():\n\tpass\n"}}
	}))
	server.handle_text(JSON.stringify({
		"jsonrpc": "2.0",
		"method": "textDocument/didOpen",
		"params": {"textDocument": {"uri": source_uri, "version": 1, "text": source}}
	}))
	var response := _message(server, "textDocument/definition", 2, {
		"textDocument": {"uri": source_uri},
		"position": {"line": 1, "character": 3}
	})
	var location: Dictionary = response.get("result", {}) if response.get("result", {}) is Dictionary else {}
	var range: Dictionary = location.get("range", {})
	var start_position: Dictionary = range.get("start", {})
	var passed: bool = (
		String(location.get("uri", "")) == target_uri
		and int(start_position.get("line", -1)) == 0
		and int(start_position.get("character", -1)) == 5
	)
	server.free()
	return _report("resolves definitions in another project .gatepp file", passed)


func _test_lsp_enable_setting() -> bool:
	const enabled_setting := "gatepp/lsp/enabled"
	const port_setting := "gatepp/lsp/port"
	var had_enabled := ProjectSettings.has_setting(enabled_setting)
	var previous_enabled: Variant = ProjectSettings.get_setting(enabled_setting) if had_enabled else null
	var had_port := ProjectSettings.has_setting(port_setting)
	var previous_port: Variant = ProjectSettings.get_setting(port_setting) if had_port else null

	var probe := TCPServer.new()
	var probe_error := probe.listen(0, "127.0.0.1")
	if probe_error != OK:
		return _report("starts and stops LSP when its enable setting changes", false)
	var available_port := probe.get_local_port()
	probe.stop()

	ProjectSettings.set_setting(enabled_setting, false)
	ProjectSettings.set_setting(port_setting, available_port)
	var server = Server.new()
	server._apply_settings()
	var disabled_by_default: bool = not server.is_listening()

	ProjectSettings.set_setting(enabled_setting, true)
	server._apply_settings()
	var enabled: bool = server.is_listening() and server.port() == available_port

	ProjectSettings.set_setting(enabled_setting, false)
	server._apply_settings()
	var disabled_at_runtime: bool = not server.is_listening()

	server.free()
	if had_enabled:
		ProjectSettings.set_setting(enabled_setting, previous_enabled)
	else:
		ProjectSettings.clear(enabled_setting)
	if had_port:
		ProjectSettings.set_setting(port_setting, previous_port)
	else:
		ProjectSettings.clear(port_setting)

	return _report(
		"starts and stops LSP when its enable setting changes",
		disabled_by_default and enabled and disabled_at_runtime
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
