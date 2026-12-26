extends RefCounted

const ExportStatsConverter := preload("res://addons/gatepp/compiler/export_stats_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_generates_exported_stats())
	failures += int(not _test_supports_type_first_syntax())
	failures += int(not _test_supports_nested_defaults())
	failures += int(not _test_supports_function_call_defaults())
	failures += int(not _test_generates_live_parent_first_accessors())
	failures += int(not _test_rejects_malformed_stat())
	failures += int(not _test_rejects_duplicate_stats())
	failures += int(not _test_rejects_existing_accessors())
	failures += int(not _test_leaves_unannotated_source_unchanged())

	if failures == 0:
		print("GATE++ @export_stats: all tests passed.")
		return 0
	else:
		push_error("GATE++ @export_stats: %d test(s) failed." % failures)
		return 1


func _test_generates_exported_stats() -> bool:
	var source := "extends Node\n@export_stats(\n\tmax_health: int = 6,\n\tdamage: int = 1\n)"
	var result: Dictionary = ExportStatsConverter.convert(source)
	var output := String(result.get("output", ""))
	return _report(
		"generates exported variables from name: Type declarations",
		bool(result.success)
		and output.contains("@export var max_health: int = 6")
		and output.contains("@export var damage: int = 1")
		and not output.contains("@export_stats")
	)


func _test_supports_type_first_syntax() -> bool:
	var result: Dictionary = ExportStatsConverter.convert(
		"extends Node\n@export_stats(\n\tfloat move_speed = 150.0\n\tint walk_range = 300\n)"
	)
	var output := String(result.get("output", ""))
	return _report(
		"supports Type name declarations",
		bool(result.success)
		and output.contains("@export var move_speed: float = 150.0")
		and output.contains("@export var walk_range: int = 300")
	)


func _test_supports_nested_defaults() -> bool:
	var result: Dictionary = ExportStatsConverter.convert(
		"extends Node\n@export_stats(value: Array[int] = [1, 2], label: String = \"a,b\")"
	)
	var output := String(result.get("output", ""))
	return _report(
		"preserves commas in nested defaults and strings",
		bool(result.success)
		and output.contains("@export var value: Array[int] = [1, 2]")
		and output.contains("@export var label: String = \"a,b\"")
	)



func _test_supports_function_call_defaults() -> bool:
	var result: Dictionary = ExportStatsConverter.convert(
		"extends Node\n@export_stats(position: Vector2 = Vector2(1, 2), amount: int = clamp(10, 0, 5))"
	)
	var output := String(result.get("output", ""))
	return _report(
		"supports nested function-call defaults",
		bool(result.success)
		and output.contains("Vector2(1, 2)")
		and output.contains("clamp(10, 0, 5)")
	)


func _test_generates_live_parent_first_accessors() -> bool:
	var result: Dictionary = ExportStatsConverter.convert(
		"extends Node\n@export_stats(health: int = 6)"
	)
	var output := String(result.get("output", ""))
	return _report(
		"generates dynamic stat collection through the script inheritance chain",
		bool(result.success)
		and output.contains("script.get_base_script()")
		and output.contains("hierarchy.push_front(script)")
		and output.contains("instance.get(StringName(stat_name))")
		and output.contains("func get_stats() -> Array:")
		and output.contains("func get_stat(index: int) -> Variant:")
	)


func _test_rejects_malformed_stat() -> bool:
	var result: Dictionary = ExportStatsConverter.convert(
		"extends Node\n@export_stats(health)"
	)
	return _report(
		"rejects stats without a type and default",
		not bool(result.success) and String(result.message).contains("type and default")
	)


func _test_rejects_duplicate_stats() -> bool:
	var result: Dictionary = ExportStatsConverter.convert(
		"extends Node\n@export_stats(health: int = 6, health: int = 10)"
	)
	return _report(
		"rejects duplicate stat names",
		not bool(result.success) and String(result.message).contains("Duplicate")
	)


func _test_rejects_existing_accessors() -> bool:
	var result: Dictionary = ExportStatsConverter.convert(
		"extends Node\n@export_stats(health: int = 6)\nfunc get_stats():\n\treturn []"
	)
	return _report(
		"rejects conflicting generated accessors",
		not bool(result.success) and String(result.message).contains("get_stats")
	)


func _test_leaves_unannotated_source_unchanged() -> bool:
	var source := "extends Node\nvar health: int = 6"
	var result: Dictionary = ExportStatsConverter.convert(source)
	return _report(
		"leaves files without @export_stats unchanged",
		bool(result.success) and String(result.output) == source
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: %s" % description)
	return passed
