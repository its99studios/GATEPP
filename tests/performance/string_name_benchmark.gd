extends Control

const ITERATIONS: int = 1_000_000
const WARMUP_ITERATIONS: int = 100_000
const SAMPLE_COUNT: int = 7
const GROUP_NAME: StringName = &"gatepp_benchmark_group"

@onready var _results: RichTextLabel = %Results
@onready var _run_button: Button = %RunButton
@onready var _copy_button: Button = %CopyButton

var _target: Node = Node.new()
var _comparison_sink: bool = false
var _api_sink: bool = false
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

	var comparison_string: Array[int] = []
	var comparison_string_name: Array[int] = []
	var api_string: Array[int] = []
	var api_string_name: Array[int] = []

	_run_comparison_string(WARMUP_ITERATIONS)
	_run_comparison_string_name(WARMUP_ITERATIONS)
	_run_api_string(WARMUP_ITERATIONS)
	_run_api_string_name(WARMUP_ITERATIONS)

	for sample in range(SAMPLE_COUNT):
		if sample % 2 == 0:
			comparison_string.append(_run_comparison_string(ITERATIONS))
			comparison_string_name.append(_run_comparison_string_name(ITERATIONS))
			api_string.append(_run_api_string(ITERATIONS))
			api_string_name.append(_run_api_string_name(ITERATIONS))
		else:
			comparison_string_name.append(_run_comparison_string_name(ITERATIONS))
			comparison_string.append(_run_comparison_string(ITERATIONS))
			api_string_name.append(_run_api_string_name(ITERATIONS))
			api_string.append(_run_api_string(ITERATIONS))

	_results.text = _format_report(
		comparison_string,
		comparison_string_name,
		api_string,
		api_string_name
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


func _format_report(
	comparison_string: Array[int],
	comparison_string_name: Array[int],
	api_string: Array[int],
	api_string_name: Array[int]
) -> String:
	var report := "GATE++ StringName optimization benchmark\n"
	report += "Godot %s | %s iterations | %s measured samples\n" % [
		Engine.get_version_info().get("string", "unknown"),
		_format_integer(ITERATIONS),
		SAMPLE_COUNT
	]
	report += "Warm-up: %s iterations per workload\n\n" % _format_integer(WARMUP_ITERATIONS)
	report += _format_section("StringName equality comparison", comparison_string, comparison_string_name)
	report += "\n"
	report += _format_section("Godot API call (Node.is_in_group)", api_string, api_string_name)
	report += "\n"
	report += "The lower time is faster. Speedup compares the median String time with the median StringName time.\n"
	report += "These are local microbenchmarks; rerun in the same build and environment when comparing changes."
	return report


func _format_section(title: String, string_times: Array[int], string_name_times: Array[int]) -> String:
	var string_stats := _statistics(string_times)
	var string_name_stats := _statistics(string_name_times)
	var string_median: float = float(string_stats["median"])
	var string_name_median: float = float(string_name_stats["median"])
	var speedup: float = string_median / maxf(string_name_median, 0.001)

	var output := title + "\n"
	output += "  String:     %s median (%s min / %s max)\n" % [
		_format_duration(string_median),
		_format_duration(float(string_stats["min"])),
		_format_duration(float(string_stats["max"]))
	]
	output += "  StringName: %s median (%s min / %s max)\n" % [
		_format_duration(string_name_median),
		_format_duration(float(string_name_stats["min"])),
		_format_duration(float(string_name_stats["max"]))
	]
	output += "  StringName speedup: %.3fx\n" % speedup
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
