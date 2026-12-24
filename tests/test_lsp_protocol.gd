extends SceneTree

const Protocol := preload("res://addons/gate/editor/lsp_protocol.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _test_utf8_byte_length())
	failures += int(not _test_fragmented_frame())
	failures += int(not _test_multiple_frames())
	failures += int(not _test_missing_content_length())
	failures += int(not _test_oversized_frame())
	failures += int(not _test_custom_frame_limit())
	if failures == 0:
		print("GATE++ LSP protocol: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ LSP protocol: %d test(s) failed." % failures)
		quit(1)


func _test_utf8_byte_length() -> bool:
	var body := "{\"text\":\"😀\"}"
	var frame := Protocol.frame(body)
	var header_end := frame.get_string_from_utf8().find("\r\n\r\n")
	var header := frame.slice(0, header_end).get_string_from_utf8()
	var announced := int(header.trim_prefix("Content-Length: "))
	return _report("counts UTF-8 bytes rather than String characters", announced == body.to_utf8_buffer().size())


func _test_fragmented_frame() -> bool:
	var reader = Protocol._Reader.new()
	var frame := Protocol.frame("{\"method\":\"initialize\"}")
	reader.feed(frame.slice(0, 8))
	var waiting: bool = reader.next_body().is_empty() and reader.fault.is_empty()
	reader.feed(frame.slice(8))
	var body := reader.next_body()
	return _report("waits for a complete frame split across TCP reads", waiting and body == "{\"method\":\"initialize\"}" and reader.fault.is_empty())


func _test_multiple_frames() -> bool:
	var reader = Protocol._Reader.new()
	var first := "{\"id\":1}"
	var second := "{\"id\":2}"
	var combined := Protocol.frame(first)
	combined.append_array(Protocol.frame(second))
	reader.feed(combined)
	return _report("reads multiple frames from one TCP read", reader.next_body() == first and reader.next_body() == second)


func _test_missing_content_length() -> bool:
	var reader = Protocol._Reader.new()
	reader.feed("Content-Type: application/vscode-jsonrpc; charset=utf-8\r\n\r\n{}".to_utf8_buffer())
	reader.next_body()
	return _report("rejects frames without Content-Length", not reader.fault.is_empty())


func _test_oversized_frame() -> bool:
	var reader = Protocol._Reader.new()
	reader.feed(("Content-Length: %d\r\n\r\n" % (Protocol.MAX_CONTENT_LENGTH + 1)).to_utf8_buffer())
	reader.next_body()
	return _report("rejects frames over the protocol size limit", not reader.fault.is_empty())


func _test_custom_frame_limit() -> bool:
	var reader = Protocol._Reader.new(8)
	reader.feed("Content-Length: 9\\r\\n\\r\\n".to_utf8_buffer())
	reader.next_body()
	return _report("supports a per-reader frame size limit", not reader.fault.is_empty())


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
