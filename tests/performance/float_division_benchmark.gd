extends Control

const ITERATIONS: int = 1_000_000
const WARMUP_ITERATIONS: int = 100_000
const SAMPLE_COUNT: int = 7

@onready var _results: RichTextLabel = %Results
@onready var _run_button: Button = %RunButton
@onready var _copy_button: Button = %CopyButton

var _value: float = 123.4567
var _sink: float
var _is_running: bool = false


func _ready() -> void:
	_run_button.pressed.connect(_run_benchmark)
	_copy_button.pressed.connect(_copy_results)
	call_deferred("_run_benchmark")


func _run_benchmark() -> void:
	if _is_running:
		return
	_is_running = true
	_run_button.disabled = true
	_copy_button.disabled = true
	_results.text = "Warming up and measuring…"
	await get_tree().process_frame

	var division_2: Array[int] = []
	var multiplication_2: Array[int] = []
	var division_4: Array[int] = []
	var multiplication_4: Array[int] = []
	var division_8: Array[int] = []
	var multiplication_8: Array[int] = []
	var division_16: Array[int] = []
	var multiplication_16: Array[int] = []

	_run_division_2(WARMUP_ITERATIONS)
	_run_multiplication_2(WARMUP_ITERATIONS)
	_run_division_4(WARMUP_ITERATIONS)
	_run_multiplication_4(WARMUP_ITERATIONS)
	_run_division_8(WARMUP_ITERATIONS)
	_run_multiplication_8(WARMUP_ITERATIONS)
	_run_division_16(WARMUP_ITERATIONS)
	_run_multiplication_16(WARMUP_ITERATIONS)

	for sample in range(SAMPLE_COUNT):
		if sample % 2 == 0:
			division_2.append(_run_division_2(ITERATIONS))
			multiplication_2.append(_run_multiplication_2(ITERATIONS))
			division_4.append(_run_division_4(ITERATIONS))
			multiplication_4.append(_run_multiplication_4(ITERATIONS))
			division_8.append(_run_division_8(ITERATIONS))
			multiplication_8.append(_run_multiplication_8(ITERATIONS))
			division_16.append(_run_division_16(ITERATIONS))
			multiplication_16.append(_run_multiplication_16(ITERATIONS))
		else:
			multiplication_2.append(_run_multiplication_2(ITERATIONS))
			division_2.append(_run_division_2(ITERATIONS))
			multiplication_4.append(_run_multiplication_4(ITERATIONS))
			division_4.append(_run_division_4(ITERATIONS))
			multiplication_8.append(_run_multiplication_8(ITERATIONS))
			division_8.append(_run_division_8(ITERATIONS))
			multiplication_16.append(_run_multiplication_16(ITERATIONS))
			division_16.append(_run_division_16(ITERATIONS))

	_results.text = _format_report(
		division_2, multiplication_2,
		division_4, multiplication_4,
		division_8, multiplication_8,
		division_16, multiplication_16
	)
	_run_button.disabled = false
	_copy_button.disabled = false
	_is_running = false


func _copy_results() -> void:
	DisplayServer.clipboard_set(_results.text)
	_copy_button.text = "Copied!"
	await get_tree().create_timer(1.5).timeout
	_copy_button.text = "Copy Results"


func _run_division_2(iterations: int) -> int:
	var result: float
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _value / 2
	var elapsed := Time.get_ticks_usec() - start
	_sink = result
	return elapsed


func _run_multiplication_2(iterations: int) -> int:
	var result: float
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _value * 0.5
	var elapsed := Time.get_ticks_usec() - start
	_sink = result
	return elapsed


func _run_division_4(iterations: int) -> int:
	var result: float
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _value / 4
	var elapsed := Time.get_ticks_usec() - start
	_sink = result
	return elapsed


func _run_multiplication_4(iterations: int) -> int:
	var result: float
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _value * 0.25
	var elapsed := Time.get_ticks_usec() - start
	_sink = result
	return elapsed


func _run_division_8(iterations: int) -> int:
	var result: float
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _value / 8
	var elapsed := Time.get_ticks_usec() - start
	_sink = result
	return elapsed


func _run_multiplication_8(iterations: int) -> int:
	var result: float
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _value * 0.125
	var elapsed := Time.get_ticks_usec() - start
	_sink = result
	return elapsed


func _run_division_16(iterations: int) -> int:
	var result: float
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _value / 16
	var elapsed := Time.get_ticks_usec() - start
	_sink = result
	return elapsed


func _run_multiplication_16(iterations: int) -> int:
	var result: float
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _value * 0.0625
	var elapsed := Time.get_ticks_usec() - start
	_sink = result
	return elapsed


func _format_report(
	division_2: Array[int], multiplication_2: Array[int],
	division_4: Array[int], multiplication_4: Array[int],
	division_8: Array[int], multiplication_8: Array[int],
	division_16: Array[int], multiplication_16: Array[int]
) -> String:
	var report := "GATE++ float division optimization benchmark\n"
	report += "Godot %s | %s iterations | %s measured samples\n" % [
		Engine.get_version_info().get("string", "unknown"),
		_format_integer(ITERATIONS),
		SAMPLE_COUNT
	]
	report += "Warm-up: %s iterations per workload\n\n" % _format_integer(WARMUP_ITERATIONS)
	report += _format_section("float division by 2 (x / 2 vs x * 0.5)", division_2, multiplication_2)
	report += "\n"
	report += _format_section("float division by 4 (x / 4 vs x * 0.25)", division_4, multiplication_4)
	report += "\n"
	report += _format_section("float division by 8 (x / 8 vs x * 0.125)", division_8, multiplication_8)
	report += "\n"
	report += _format_section("float division by 16 (x / 16 vs x * 0.0625)", division_16, multiplication_16)
	report += "\n"
	report += "The lower time is faster. Speedup compares division median / multiplication median.\n"
	report += "These are local loop microbenchmarks; compare runs in the same Godot build and environment."
	return report


func _format_section(title: String, division_times: Array[int], multiplication_times: Array[int]) -> String:
	var division_stats := _statistics(division_times)
	var multiplication_stats := _statistics(multiplication_times)
	var division_median := float(division_stats["median"])
	var multiplication_median := float(multiplication_stats["median"])
	var speedup := division_median / maxf(multiplication_median, 0.001)

	var output := title + "\n"
	output += "  Division: %s median (%s min / %s max)\n" % [
		_format_duration(division_median),
		_format_duration(float(division_stats["min"])),
		_format_duration(float(division_stats["max"]))
	]
	output += "  Multiplication: %s median (%s min / %s max)\n" % [
		_format_duration(multiplication_median),
		_format_duration(float(multiplication_stats["min"])),
		_format_duration(float(multiplication_stats["max"]))
	]
	output += "  Multiplication speedup: %.3fx" % speedup
	if speedup > 1.0:
		output += " (%.1f%% faster)" % ((speedup - 1.0) * 100.0)
	elif speedup < 1.0:
		output += " (%.1f%% slower)" % ((1.0 - speedup) * 100.0)
	else:
		output += " (no measured difference)"
	output += "\n"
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
