extends SceneTree

const Parser := preload("res://addons/gatepp/compiler/tick_cycle_declaration_parser.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _test_single_declaration())
	failures += int(not _test_multiple_declarations())
	failures += int(not _test_multiline_and_nested_arguments())
	failures += int(not _test_ignores_comments_strings_and_functions())
	failures += int(not _test_rejects_malformed_declarations())
	failures += int(not _test_strips_annotations_and_preserves_lines())

	if failures == 0:
		print("GATE++ tick cycle declaration parser: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ tick cycle declaration parser: %d test(s) failed." % failures)
		quit(1)


func _test_single_declaration() -> bool:
	var result: Dictionary = Parser.parse('@tick_cycle(0.1, "rust_cycle")')
	var names: PackedStringArray = result.get("cycle_names", PackedStringArray())
	return _report(
		"extracts a single cycle name",
		bool(result.get("success", false))
		and names == PackedStringArray(["rust_cycle"])
	)


func _test_multiple_declarations() -> bool:
	var source := '@tick_cycle(0.1, "rust_cycle")\n@tick_cycle(20hz, "farming_cycle")\n@tick_cycle(1.0, "weather_cycle")'
	var result: Dictionary = Parser.parse(source)
	var names: PackedStringArray = result.get("cycle_names", PackedStringArray())
	return _report(
		"extracts multiple declarations in source order",
		bool(result.get("success", false))
		and names == PackedStringArray(["rust_cycle", "farming_cycle", "weather_cycle"])
	)


func _test_multiline_and_nested_arguments() -> bool:
	var source := '@tick_cycle(\n    maxf(0.1, 1.0), # duration expression\n    "nested_cycle"\n)'
	var result: Dictionary = Parser.parse(source)
	var names: PackedStringArray = result.get("cycle_names", PackedStringArray())
	return _report(
		"parses multiline annotations and nested duration expressions",
		bool(result.get("success", false))
		and names == PackedStringArray(["nested_cycle"])
	)


func _test_ignores_comments_strings_and_functions() -> bool:
	var source := '## @tick_cycle(0.1, "doc_cycle")\nvar text = "@tick_cycle(0.1, \\"string_cycle\\")"\n# @tick_cycle(0.1, "comment_cycle")\nfunc run():\n\t@tick_cycle(0.1, "local_cycle")\n\tpass\n@tick_cycle(0.2, "real_cycle")'
	var result: Dictionary = Parser.parse(source)
	var names: PackedStringArray = result.get("cycle_names", PackedStringArray())
	return _report(
		"ignores comments, strings, and indented function-local annotations",
		bool(result.get("success", false))
		and names == PackedStringArray(["real_cycle"])
	)


func _test_rejects_malformed_declarations() -> bool:
	var missing_name: Dictionary = Parser.parse("@tick_cycle(0.1)")
	var empty_name: Dictionary = Parser.parse('@tick_cycle(0.1, "")')
	var missing_duration: Dictionary = Parser.parse('@tick_cycle(, "missing_duration")')
	var unclosed: Dictionary = Parser.parse('@tick_cycle(0.1, "unclosed"')
	return _report(
		"rejects missing arguments, empty names, and unclosed annotations",
		not bool(missing_name.get("success", false))
		and not bool(empty_name.get("success", false))
		and not bool(missing_duration.get("success", false))
		and not bool(unclosed.get("success", false))
	)


func _test_strips_annotations_and_preserves_lines() -> bool:
	var source := 'extends Node\n@tick_cycle(0.1, "first")\nvar health := 100\n@tick_cycle(\n\t20hz,\n\t"second"\n)\nfunc run():\n\tpass\n'
	var result: Dictionary = Parser.parse(source)
	var output := String(result.get("output", ""))
	var output_lines := output.split("\n", true)
	var source_lines := source.split("\n", true)
	return _report(
		"removes class tick-cycle annotations while preserving source line positions",
		bool(result.get("success", false))
		and output_lines.size() == source_lines.size()
		and output_lines[0] == "extends Node"
		and output_lines[1].is_empty()
		and output_lines[2] == "var health := 100"
		and output_lines[3].is_empty()
		and output_lines[4].is_empty()
		and output_lines[5].is_empty()
		and output_lines[6].is_empty()
		and output_lines[7] == "func run():"
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
