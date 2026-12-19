extends SceneTree

const Features := preload("res://addons/gatepp/editor/lsp_features.gd")
const Positions := preload("res://addons/gate/editor/lsp_positions.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _test_annotation_completion())
	failures += int(not _test_modifier_completion())
	failures += int(not _test_annotation_hover())
	failures += int(not _test_modifier_hover())
	failures += int(not _test_unicode_positions())
	if failures == 0:
		print("GATE++ LSP features: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ LSP features: %d test(s) failed." % failures)
		quit(1)


func _test_annotation_completion() -> bool:
	var items := Features.completion("@", {"line": 0, "character": 1}, Positions.UTF16)
	var labels: Array[String] = []
	for item in items:
		labels.append(String(item.get("label", "")))
	return _report("offers GATE++ annotations after @", "@multi" in labels and "@explicit" in labels and "@autoinit" in labels)


func _test_modifier_completion() -> bool:
	var items := Features.completion("pub", {"line": 0, "character": 3}, Positions.UTF16)
	var found := false
	for item in items:
		if String(item.get("label", "")) == "public":
			found = true
	return _report("offers GATE++ access modifiers while typing", found)


func _test_annotation_hover() -> bool:
	var result: Variant = Features.hover("@autoinit", {"line": 0, "character": 5}, Positions.UTF16)
	return _report(
		"explains GATE++ annotations on hover",
		result is Dictionary
		and String(result.get("contents", {}).get("value", "")).contains("Generates an _init()")
		and int(result.get("range", {}).get("start", {}).get("character", -1)) == 1
	)


func _test_modifier_hover() -> bool:
	var result: Variant = Features.hover("public var health: int", {"line": 0, "character": 3}, Positions.UTF16)
	return _report(
		"explains GATE++ access modifiers on hover",
		result is Dictionary
		and String(result.get("contents", {}).get("value", "")).contains("Public member declaration")
	)


func _test_unicode_positions() -> bool:
	var lines := Positions.lines_of("😀x")
	var utf16 := Positions.to_gate(lines, 0, 2, Positions.UTF16)
	var utf8 := Positions.to_gate(lines, 0, 4, Positions.UTF8)
	var utf16_back := Positions.from_gate(lines, 1, 2, Positions.UTF16)
	var utf8_back := Positions.from_gate(lines, 1, 2, Positions.UTF8)
	return _report(
		"converts UTF-16 and UTF-8 positions around non-BMP characters",
		int(utf16.col) == 2 and int(utf8.col) == 2
		and int(utf16_back.character) == 2 and int(utf8_back.character) == 4
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
