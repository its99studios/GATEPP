extends RefCounted

const NativeDocumentation := preload("res://addons/gatepp/editor/lsp_native_documentation.gd")
const NativeDocumentationBridge := preload("res://addons/gatepp/editor/lsp_native_documentation_bridge.gd")
const Protocol := preload("res://addons/gate/editor/lsp_protocol.gd")
const Positions := preload("res://addons/gate/editor/lsp_positions.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_native_class_hover())
	failures += int(not _test_inherited_member_hover())
	failures += int(not _test_typed_receiver_hover())
	failures += int(not _test_global_scope_hover())
	failures += int(not _test_bbcode_markdown())
	failures += int(not _test_unknown_symbol())
	failures += int(not _test_bridge_frame_reader())
	if failures == 0:
		print("GATE++ native documentation: all tests passed.")
		return 0
	else:
		push_error("GATE++ native documentation: %d test(s) failed." % failures)
		return 1


func _native_classes() -> Dictionary:
	return {
		"Node2D": {
			"name": "Node2D",
			"detail": "Node2D",
			"inherits": "CanvasItem",
			"documentation": "[b]A 2D node.[/b]",
			"children": []
		},
		"CanvasItem": {
			"name": "CanvasItem",
			"inherits": "Node",
			"children": [
				{
					"name": "position",
					"native_class": "CanvasItem",
					"detail": "position: Vector2",
					"documentation": "Position in local coordinates."
				}
			]
		},
		"Node": {"name": "Node", "inherits": "Object", "children": []},
		"Object": {"name": "Object", "children": []},
		"CharacterBody2D": {
			"name": "CharacterBody2D",
			"detail": "CharacterBody2D",
			"documentation": "A 2D physics body.",
			"children": [
				{
					"name": "move_and_slide",
					"detail": "move_and_slide() -> bool",
					"documentation": "[b]Moves the body.[/b]"
				}
			]
		},
		"@GlobalScope": {
			"name": "@GlobalScope",
			"detail": "@GlobalScope",
			"documentation": "Global functions and constants.",
			"children": [
				{
					"name": "print",
					"detail": "print(...args)",
					"documentation": "Prints the arguments."
				}
			]
		}
	}


func _test_native_class_hover() -> bool:
	var result: Variant = NativeDocumentation.hover(
		"extends Node2D",
		{"line": 0, "character": 10},
		Positions.UTF16,
		_native_classes()
	)
	return _report(
		"shows native class documentation",
		result is Dictionary
		and String(result.get("contents", {}).get("value", "")).contains("A 2D node.")
	)


func _test_inherited_member_hover() -> bool:
	var source := "extends Node2D\nfunc _ready():\n\tposition = Vector2.ZERO"
	var result: Variant = NativeDocumentation.hover(
		source,
		{"line": 2, "character": 4},
		Positions.UTF16,
		_native_classes()
	)
	return _report(
		"resolves inherited native members from extends",
		result is Dictionary
		and String(result.get("contents", {}).get("value", "")).contains("Position in local coordinates.")
	)


func _test_typed_receiver_hover() -> bool:
	var source := "var body: CharacterBody2D\nfunc _ready():\n\tbody.move_and_slide()"
	var result: Variant = NativeDocumentation.hover(
		source,
		{"line": 2, "character": 8},
		Positions.UTF16,
		_native_classes()
	)
	return _report(
		"resolves native methods from typed receivers",
		result is Dictionary
		and String(result.get("contents", {}).get("value", "")).contains("Moves the body.")
	)


func _test_global_scope_hover() -> bool:
	var source := "func test():\n\tprint(\"hello\")"
	var result: Variant = NativeDocumentation.hover(
		source,
		{"line": 1, "character": 4},
		Positions.UTF16,
		_native_classes()
	)
	return _report(
		"resolves GlobalScope functions",
		result is Dictionary
		and String(result.get("contents", {}).get("value", "")).contains("Prints the arguments.")
	)


func _test_bbcode_markdown() -> bool:
	var result: Variant = NativeDocumentation.hover(
		"extends Node2D",
		{"line": 0, "character": 10},
		Positions.UTF16,
		{
			"Node2D": {
				"name": "Node2D",
				"documentation": "[b]See [method queue_free].[/b]"
			}
		}
	)
	var value := String(result.get("contents", {}).get("value", "")) if result is Dictionary else ""
	return _report("converts native BBCode documentation to Markdown", value.contains("**See `queue_free`.**"))


func _test_unknown_symbol() -> bool:
	var result: Variant = NativeDocumentation.hover(
		"var unknown = 1",
		{"line": 0, "character": 5},
		Positions.UTF16,
		_native_classes()
	)
	return _report("returns no hover for unknown native symbols", result == null)


func _test_bridge_frame_reader() -> bool:
	var reader = NativeDocumentationBridge._FrameReader.new()
	var first := '{"jsonrpc":"2.0","id":1}'
	var second := '{"jsonrpc":"2.0","id":2}'
	var combined := Protocol.frame(first)
	combined.append_array(Protocol.frame(second))
	reader.feed(combined.slice(0, 12))
	var waits_for_complete_frame: bool = reader.next_body().is_empty() and reader.fault.is_empty()
	reader.feed(combined.slice(12))
	var reads_both_frames: bool = reader.next_body() == first and reader.next_body() == second
	var oversized = NativeDocumentationBridge._FrameReader.new()
	var oversized_header := "Content-Length: %d" % (4 * 1024 * 1024 + 1)
	oversized_header += String.chr(13) + String.chr(10) + String.chr(13) + String.chr(10)
	oversized.feed(oversized_header.to_utf8_buffer())
	oversized.next_body()
	return _report(
		"parses fragmented native LSP frames and rejects oversized documentation",
		waits_for_complete_frame and reads_both_frames and not oversized.fault.is_empty()
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
