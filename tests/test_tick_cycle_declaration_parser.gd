extends RefCounted

const Parser := preload("res://addons/gatepp/compiler/tick_cycle_declaration_parser.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_single_declaration())
	failures += int(not _test_multiple_declarations())
	failures += int(not _test_multiline_and_nested_arguments())
	failures += int(not _test_ignores_comments_strings_and_functions())
	failures += int(not _test_ignores_multiline_strings())
	failures += int(not _test_rejects_malformed_declarations())
	failures += int(not _test_strips_annotations_and_preserves_lines())
	failures += int(not _test_parses_intervals())
	failures += int(not _test_rejects_invalid_intervals())

	if failures == 0:
		print("GATE++ tick cycle declaration parser: all tests passed.")
		return 0
	else:
		push_error("GATE++ tick cycle declaration parser: %d test(s) failed." % failures)
		return 1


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
	var source := '@tick_cycle(\n    20hz, # frequency\n    "nested_cycle"\n)'
	var result: Dictionary = Parser.parse(source)
	var names: PackedStringArray = result.get("cycle_names", PackedStringArray())
	return _report(
		"parses multiline annotations and nested layout",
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
	var invalid_name: Dictionary = Parser.parse('@tick_cycle(0.1, "not a method")')
	var missing_duration: Dictionary = Parser.parse('@tick_cycle(, "missing_duration")')
	var unclosed: Dictionary = Parser.parse('@tick_cycle(0.1, "unclosed"')
	return _report(
		"rejects missing arguments, empty names, and unclosed annotations",
		not bool(missing_name.get("success", false))
		and not bool(empty_name.get("success", false))
		and not bool(invalid_name.get("success", false))
		and not bool(missing_duration.get("success", false))
		and not bool(unclosed.get("success", false))
	)


func _test_parses_intervals() -> bool:
	var seconds: Dictionary = Parser.parse('@tick_cycle(0.1, "seconds")')
	var frequency: Dictionary = Parser.parse('@tick_cycle(20hz, "frequency")')
	var seconds_declarations: Array = seconds.get("cycle_declarations", [])
	var frequency_declarations: Array = frequency.get("cycle_declarations", [])
	return _report(
		"normalizes seconds and hz declarations to intervals",
		bool(seconds.get("success", false))
		and bool(frequency.get("success", false))
		and seconds_declarations.size() == 1
		and frequency_declarations.size() == 1
		and is_equal_approx(float(seconds_declarations[0]["interval"]), 0.1)
		and is_equal_approx(float(frequency_declarations[0]["interval"]), 0.05)
	)


func _test_rejects_invalid_intervals() -> bool:
	var zero: Dictionary = Parser.parse('@tick_cycle(0, "zero")')
	var negative: Dictionary = Parser.parse('@tick_cycle(-1, "negative")')
	var expression: Dictionary = Parser.parse('@tick_cycle(maxf(0.1, 1.0), "expression")')
	return _report(
		"rejects zero, negative, and non-constant durations",
		not bool(zero.get("success", false))
		and not bool(negative.get("success", false))
		and not bool(expression.get("success", false))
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



func _test_ignores_multiline_strings() -> bool:
	var source := 'var text = """\n@tick_cycle(0.1, "fake_cycle")\n"""\n@tick_cycle(0.2, "real_cycle")'
	var result: Dictionary = Parser.parse(source)
	var names: PackedStringArray = result.get("cycle_names", PackedStringArray())
	return _report(
		"ignores class-level-looking annotations inside multiline strings",
		bool(result.get("success", false))
		and names == PackedStringArray(["real_cycle"])
	)
