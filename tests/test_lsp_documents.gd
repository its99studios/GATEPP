extends RefCounted

const Documents := preload("res://addons/gatepp/editor/lsp_documents.gd")
const GateDocuments := preload("res://addons/gate/editor/lsp_documents.gd")
const GateLspRegistry := preload("res://addons/gate/editor/lsp_registry.gd")

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_project_gatepp_uri())
	failures += int(not _test_project_door_uri())
	failures += int(not _test_gate_dialect_registration())
	failures += int(not _test_rejects_other_extensions())
	failures += int(not _test_rejects_outside_project())
	failures += int(not _test_document_overlay_lifecycle())
	if failures == 0:
		print("GATE++ LSP documents: all tests passed.")
		return 0
	else:
		push_error("GATE++ LSP documents: %d test(s) failed." % failures)
		return 1

func _uri(path: String) -> String:
	return "file://" + ProjectSettings.globalize_path(path).replace("\\", "/")

func _test_project_gatepp_uri() -> bool:
	var found := Documents.path_of(_uri("res://sample.gatepp"))
	return _report("accepts project .gatepp document URIs", found.fault == "" and found.path == "res://sample.gatepp")

func _test_project_door_uri() -> bool:
	var found := Documents.path_of(_uri("res://sample.door"))
	return _report("accepts project .door document URIs", found.fault == "" and found.path == "res://sample.door")

func _test_gate_dialect_registration() -> bool:
	var provider := RefCounted.new()
	var gatepp_registered := GateLspRegistry.register_provider("gatepp", provider)
	var door_registered := GateLspRegistry.register_provider("door", provider)
	var gatepp := GateDocuments.path_of(_uri("res://registered.gatepp"))
	var door := GateDocuments.path_of(_uri("res://registered.door"))
	var unregistered := GateDocuments.path_of(_uri("res://unregistered.other"))
	GateLspRegistry.unregister_provider("gatepp", provider)
	GateLspRegistry.unregister_provider("door", provider)
	return _report(
		"GATE accepts registered .gatepp and .door dialects only",
		gatepp_registered and door_registered
		and gatepp.fault == "" and gatepp.path == "res://registered.gatepp"
		and door.fault == "" and door.path == "res://registered.door"
		and unregistered.fault != ""
	)

func _test_rejects_other_extensions() -> bool:
	var found := Documents.path_of(_uri("res://sample.gd"))
	return _report("rejects non-GATE++ source extensions", found.fault != "")

func _test_rejects_outside_project() -> bool:
	var found := Documents.path_of("file:///tmp/outside.gatepp")
	return _report("rejects documents outside the Godot project", found.fault != "")

func _test_document_overlay_lifecycle() -> bool:
	var documents = Documents.new()
	var uri := _uri("res://overlay.gatepp")
	var opened := documents.open(uri, "var health = 100", 1)
	var initial_ok: bool = opened.fault == "" and documents.is_open(opened.path) and documents.text_of(opened.path) == "var health = 100"
	var changed := documents.change(uri, "var health = 200", 2)
	var changed_ok: bool = changed.fault == "" and documents.text_of(changed.path) == "var health = 200" and documents.version_of(changed.path) == 2
	var closed := documents.close(uri)
	var closed_ok: bool = closed.fault == "" and not documents.is_open(closed.path)
	return _report("tracks unsaved document text through open, change and close", initial_ok and changed_ok and closed_ok)

func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
