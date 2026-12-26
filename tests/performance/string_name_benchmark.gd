extends Control

const ITERATIONS: int = 1_000_000
const WARMUP_ITERATIONS: int = 100_000
const SAMPLE_COUNT: int = 7
const GROUP_NAME: StringName = &"gatepp_benchmark_group"

@onready var _results: RichTextLabel = %Results
@onready var _run_button: Button = %RunButton
@onready var _copy_button: Button = %CopyButton

var _target: Node = Node.new()
var _string_value: String = "gatepp_benchmark_group"
var _string_name_value: StringName = &"gatepp_benchmark_group"
var _comparison_sink: bool = false
var _api_sink: bool = false
var _conversion_sink: StringName
var _is_running: bool = false


func _ready() -> void:
	_target.add_to_group(GROUP_NAME)
	_run_button.pressed.connect(_run_benchmark)
	_copy_button.pressed.connect(_copy_results)
	call_deferred("_run_benchmark")


func _exit_tree() -> void:
	_target.free()


func _run_benchmark() -> void:
	if _is_running:
		return
	_is_running = true
	_run_button.disabled = true
	_copy_button.disabled = true
	_results.text = "Warming up and measuring…"
	await get_tree().process_frame

	var constant_comparison_string: Array[int] = []
	var constant_comparison_string_name: Array[int] = []
	var variable_comparison_string: Array[int] = []
	var variable_comparison_string_name: Array[int] = []
	var constant_api_string: Array[int] = []
	var constant_api_string_name: Array[int] = []
	var variable_api_string: Array[int] = []
	var variable_api_string_name: Array[int] = []
	var conversion_each_time: Array[int] = []
	var reuse_string_name: Array[int] = []

	_run_comparison_string(WARMUP_ITERATIONS)
	_run_comparison_string_name(WARMUP_ITERATIONS)
	_run_variable_comparison_string(WARMUP_ITERATIONS)
	_run_variable_comparison_string_name(WARMUP_ITERATIONS)
	_run_api_string(WARMUP_ITERATIONS)
	_run_api_string_name(WARMUP_ITERATIONS)
	_run_variable_api_string(WARMUP_ITERATIONS)
	_run_variable_api_string_name(WARMUP_ITERATIONS)
	_run_string_name_conversion(WARMUP_ITERATIONS)
	_run_string_name_reuse(WARMUP_ITERATIONS)

	for sample in range(SAMPLE_COUNT):
		if sample % 2 == 0:
			constant_comparison_string.append(_run_comparison_string(ITERATIONS))
			constant_comparison_string_name.append(_run_comparison_string_name(ITERATIONS))
			variable_comparison_string.append(_run_variable_comparison_string(ITERATIONS))
			variable_comparison_string_name.append(_run_variable_comparison_string_name(ITERATIONS))
			constant_api_string.append(_run_api_string(ITERATIONS))
			constant_api_string_name.append(_run_api_string_name(ITERATIONS))
			variable_api_string.append(_run_variable_api_string(ITERATIONS))
			variable_api_string_name.append(_run_variable_api_string_name(ITERATIONS))
			conversion_each_time.append(_run_string_name_conversion(ITERATIONS))
			reuse_string_name.append(_run_string_name_reuse(ITERATIONS))
		else:
			constant_comparison_string_name.append(_run_comparison_string_name(ITERATIONS))
			constant_comparison_string.append(_run_comparison_string(ITERATIONS))
			variable_comparison_string_name.append(_run_variable_comparison_string_name(ITERATIONS))
			variable_comparison_string.append(_run_variable_comparison_string(ITERATIONS))
			constant_api_string_name.append(_run_api_string_name(ITERATIONS))
			constant_api_string.append(_run_api_string(ITERATIONS))
			variable_api_string_name.append(_run_variable_api_string_name(ITERATIONS))
			variable_api_string.append(_run_variable_api_string(ITERATIONS))
			reuse_string_name.append(_run_string_name_reuse(ITERATIONS))
			conversion_each_time.append(_run_string_name_conversion(ITERATIONS))

	_results.text = _format_report(
		constant_comparison_string,
		constant_comparison_string_name,
		variable_comparison_string,
		variable_comparison_string_name,
		constant_api_string,
		constant_api_string_name,
		variable_api_string,
		variable_api_string_name,
		conversion_each_time,
		reuse_string_name
	)
	_run_button.disabled = false
	_copy_button.disabled = false
	_is_running = false


func _copy_results() -> void:
	DisplayServer.clipboard_set(_results.text)
	_copy_button.text = "Copied!"
	await get_tree().create_timer(1.5).timeout
	_copy_button.text = "Copy Results"


func _run_comparison_string(iterations: int) -> int:
	var matched: bool = false
	var start: int = Time.get_ticks_usec()
	for _index in range(iterations):
		matched = GROUP_NAME == "gatepp_benchmark_group"
	var elapsed: int = Time.get_ticks_usec() - start
	_comparison_sink = matched
	return elapsed


func _run_comparison_string_name(iterations: int) -> int:
	var matched: bool = false
	var start: int = Time.get_ticks_usec()
	for _index in range(iterations):
		matched = GROUP_NAME == &"gatepp_benchmark_group"
	var elapsed: int = Time.get_ticks_usec() - start
	_comparison_sink = matched
	return elapsed


func _run_variable_comparison_string(iterations: int) -> int:
	var matched: bool = false
	var start: int = Time.get_ticks_usec()
	for _index in range(iterations):
		matched = GROUP_NAME == _string_value
	var elapsed: int = Time.get_ticks_usec() - start
	_comparison_sink = matched
	return elapsed


func _run_variable_comparison_string_name(iterations: int) -> int:
	var matched: bool = false
	var start: int = Time.get_ticks_usec()
	for _index in range(iterations):
		matched = GROUP_NAME == _string_name_value
	var elapsed: int = Time.get_ticks_usec() - start
	_comparison_sink = matched
	return elapsed


func _run_api_string(iterations: int) -> int:
	var matched: bool = false
	var start: int = Time.get_ticks_usec()
	for _index in range(iterations):
		matched = _target.is_in_group("gatepp_benchmark_group")
	var elapsed: int = Time.get_ticks_usec() - start
	_api_sink = matched
	return elapsed


func _run_api_string_name(iterations: int) -> int:
	var matched: bool = false
	var start: int = Time.get_ticks_usec()
	for _index in range(iterations):
		matched = _target.is_in_group(&"gatepp_benchmark_group")
	var elapsed: int = Time.get_ticks_usec() - start
	_api_sink = matched
	return elapsed


func _run_variable_api_string(iterations: int) -> int:
	var matched: bool = false
	var start: int = Time.get_ticks_usec()
	for _index in range(iterations):
		matched = _target.is_in_group(_string_value)
	var elapsed: int = Time.get_ticks_usec() - start
	_api_sink = matched
	return elapsed


func _run_variable_api_string_name(iterations: int) -> int:
	var matched: bool = false
	var start: int = Time.get_ticks_usec()
	for _index in range(iterations):
		matched = _target.is_in_group(_string_name_value)
	var elapsed: int = Time.get_ticks_usec() - start
	_api_sink = matched
	return elapsed


func _run_string_name_conversion(iterations: int) -> int:
	var converted: StringName
	var start: int = Time.get_ticks_usec()
	for _index in range(iterations):
		converted = StringName(_string_value)
	var elapsed: int = Time.get_ticks_usec() - start
	_conversion_sink = converted
	return elapsed


func _run_string_name_reuse(iterations: int) -> int:
	var reused: StringName
	var start: int = Time.get_ticks_usec()
	for _index in range(iterations):
		reused = _string_name_value
	var elapsed: int = Time.get_ticks_usec() - start
	_conversion_sink = reused
	return elapsed


func _format_report(
	constant_comparison_string: Array[int],
	constant_comparison_string_name: Array[int],
	variable_comparison_string: Array[int],
	variable_comparison_string_name: Array[int],
	constant_api_string: Array[int],
	constant_api_string_name: Array[int],
	variable_api_string: Array[int],
	variable_api_string_name: Array[int],
	conversion_each_time: Array[int],
	reuse_string_name: Array[int]
) -> String:
	var report := "GATE++ StringName optimization benchmark\n"
	report += "Godot %s | %s iterations | %s measured samples\n" % [
		Engine.get_version_info().get("string", "unknown"),
		_format_integer(ITERATIONS),
		SAMPLE_COUNT
	]
	report += "Warm-up: %s iterations per workload\n\n" % _format_integer(WARMUP_ITERATIONS)
	report += _format_section("Constant equality comparison", "String", constant_comparison_string, "StringName", constant_comparison_string_name)
	report += "\n"
	report += _format_section("Variable equality comparison", "String variable", variable_comparison_string, "StringName variable", variable_comparison_string_name)
	report += "\n"
	report += _format_section("Godot API call (Node.is_in_group, constant)", "String literal", constant_api_string, "StringName literal", constant_api_string_name)
	report += "\n"
	report += _format_section("Godot API call (Node.is_in_group, variable)", "String variable", variable_api_string, "StringName variable", variable_api_string_name)
	report += "\n"
	report += _format_section("StringName creation vs reuse", "Convert String each iteration", conversion_each_time, "Reuse StringName", reuse_string_name)
	report += "\n"
	report += "The lower time is faster. Speedup compares the left-hand median with the right-hand median.\n"
	report += "These are local loop microbenchmarks; rerun in the same build and environment when comparing changes."
	return report


func _format_section(
	title: String,
	left_label: String,
	left_times: Array[int],
	right_label: String,
	right_times: Array[int]
) -> String:
	var left_stats := _statistics(left_times)
	var right_stats := _statistics(right_times)
	var left_median: float = float(left_stats["median"])
	var right_median: float = float(right_stats["median"])
	var speedup: float = left_median / maxf(right_median, 0.001)

	var output := title + "\n"
	output += "  %s: %s median (%s min / %s max)\n" % [
		left_label,
		_format_duration(left_median),
		_format_duration(float(left_stats["min"])),
		_format_duration(float(left_stats["max"]))
	]
	output += "  %s: %s median (%s min / %s max)\n" % [
		right_label,
		_format_duration(right_median),
		_format_duration(float(right_stats["min"])),
		_format_duration(float(right_stats["max"]))
	]
	output += "  Right-hand speedup: %.3fx\n" % speedup
	return output


func _statistics(values: Array[int]) -> Dictionary:
	var sorted: Array[int] = values.duplicate()
	sorted.sort()
	var middle: int = sorted.size() / 2
	return {
		"min": sorted.front(),
		"median": sorted[middle],
		"max": sorted.back()
	}


func _format_duration(microseconds: float) -> String:
	return "%.3f ms (%.2f ns/op)" % [
		microseconds / 1000.0,
		microseconds * 1000.0 / ITERATIONS
	]


func _format_integer(value: int) -> String:
	return String.num_int64(value)
