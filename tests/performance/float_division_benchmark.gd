extends Control

const ITERATIONS: int = 125_000
const OPERATIONS_PER_ITERATION: int = 8
const WARMUP_ITERATIONS: int = 12_500
const SAMPLE_COUNT: int = 7

@onready var _results: RichTextLabel = %Results
@onready var _run_button: Button = %RunButton
@onready var _copy_button: Button = %CopyButton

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
	var value_0: float = 123.4567
	var value_1: float = 124.4567
	var value_2: float = 125.4567
	var value_3: float = 126.4567
	var value_4: float = 127.4567
	var value_5: float = 128.4567
	var value_6: float = 129.4567
	var value_7: float = 130.4567
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		value_0 += 0.000001
		value_0 = value_0 / 2
		value_1 += 0.000001
		value_1 = value_1 / 2
		value_2 += 0.000001
		value_2 = value_2 / 2
		value_3 += 0.000001
		value_3 = value_3 / 2
		value_4 += 0.000001
		value_4 = value_4 / 2
		value_5 += 0.000001
		value_5 = value_5 / 2
		value_6 += 0.000001
		value_6 = value_6 / 2
		value_7 += 0.000001
		value_7 = value_7 / 2
	var elapsed := Time.get_ticks_usec() - start
	_sink = value_0 + value_1 + value_2 + value_3 + value_4 + value_5 + value_6 + value_7
	return elapsed


func _run_multiplication_2(iterations: int) -> int:
	var value_0: float = 123.4567
	var value_1: float = 124.4567
	var value_2: float = 125.4567
	var value_3: float = 126.4567
	var value_4: float = 127.4567
	var value_5: float = 128.4567
	var value_6: float = 129.4567
	var value_7: float = 130.4567
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		value_0 += 0.000001
		value_0 = value_0 * 0.5
		value_1 += 0.000001
		value_1 = value_1 * 0.5
		value_2 += 0.000001
		value_2 = value_2 * 0.5
		value_3 += 0.000001
		value_3 = value_3 * 0.5
		value_4 += 0.000001
		value_4 = value_4 * 0.5
		value_5 += 0.000001
		value_5 = value_5 * 0.5
		value_6 += 0.000001
		value_6 = value_6 * 0.5
		value_7 += 0.000001
		value_7 = value_7 * 0.5
	var elapsed := Time.get_ticks_usec() - start
	_sink = value_0 + value_1 + value_2 + value_3 + value_4 + value_5 + value_6 + value_7
	return elapsed


func _run_division_4(iterations: int) -> int:
	var value_0: float = 123.4567
	var value_1: float = 124.4567
	var value_2: float = 125.4567
	var value_3: float = 126.4567
	var value_4: float = 127.4567
	var value_5: float = 128.4567
	var value_6: float = 129.4567
	var value_7: float = 130.4567
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		value_0 += 0.000001
		value_0 = value_0 / 4
		value_1 += 0.000001
		value_1 = value_1 / 4
		value_2 += 0.000001
		value_2 = value_2 / 4
		value_3 += 0.000001
		value_3 = value_3 / 4
		value_4 += 0.000001
		value_4 = value_4 / 4
		value_5 += 0.000001
		value_5 = value_5 / 4
		value_6 += 0.000001
		value_6 = value_6 / 4
		value_7 += 0.000001
		value_7 = value_7 / 4
	var elapsed := Time.get_ticks_usec() - start
	_sink = value_0 + value_1 + value_2 + value_3 + value_4 + value_5 + value_6 + value_7
	return elapsed


func _run_multiplication_4(iterations: int) -> int:
	var value_0: float = 123.4567
	var value_1: float = 124.4567
	var value_2: float = 125.4567
	var value_3: float = 126.4567
	var value_4: float = 127.4567
	var value_5: float = 128.4567
	var value_6: float = 129.4567
	var value_7: float = 130.4567
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		value_0 += 0.000001
		value_0 = value_0 * 0.25
		value_1 += 0.000001
		value_1 = value_1 * 0.25
		value_2 += 0.000001
		value_2 = value_2 * 0.25
		value_3 += 0.000001
		value_3 = value_3 * 0.25
		value_4 += 0.000001
		value_4 = value_4 * 0.25
		value_5 += 0.000001
		value_5 = value_5 * 0.25
		value_6 += 0.000001
		value_6 = value_6 * 0.25
		value_7 += 0.000001
		value_7 = value_7 * 0.25
	var elapsed := Time.get_ticks_usec() - start
	_sink = value_0 + value_1 + value_2 + value_3 + value_4 + value_5 + value_6 + value_7
	return elapsed


func _run_division_8(iterations: int) -> int:
	var value_0: float = 123.4567
	var value_1: float = 124.4567
	var value_2: float = 125.4567
	var value_3: float = 126.4567
	var value_4: float = 127.4567
	var value_5: float = 128.4567
	var value_6: float = 129.4567
	var value_7: float = 130.4567
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		value_0 += 0.000001
		value_0 = value_0 / 8
		value_1 += 0.000001
		value_1 = value_1 / 8
		value_2 += 0.000001
		value_2 = value_2 / 8
		value_3 += 0.000001
		value_3 = value_3 / 8
		value_4 += 0.000001
		value_4 = value_4 / 8
		value_5 += 0.000001
		value_5 = value_5 / 8
		value_6 += 0.000001
		value_6 = value_6 / 8
		value_7 += 0.000001
		value_7 = value_7 / 8
	var elapsed := Time.get_ticks_usec() - start
	_sink = value_0 + value_1 + value_2 + value_3 + value_4 + value_5 + value_6 + value_7
	return elapsed


func _run_multiplication_8(iterations: int) -> int:
	var value_0: float = 123.4567
	var value_1: float = 124.4567
	var value_2: float = 125.4567
	var value_3: float = 126.4567
	var value_4: float = 127.4567
	var value_5: float = 128.4567
	var value_6: float = 129.4567
	var value_7: float = 130.4567
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		value_0 += 0.000001
		value_0 = value_0 * 0.125
		value_1 += 0.000001
		value_1 = value_1 * 0.125
		value_2 += 0.000001
		value_2 = value_2 * 0.125
		value_3 += 0.000001
		value_3 = value_3 * 0.125
		value_4 += 0.000001
		value_4 = value_4 * 0.125
		value_5 += 0.000001
		value_5 = value_5 * 0.125
		value_6 += 0.000001
		value_6 = value_6 * 0.125
		value_7 += 0.000001
		value_7 = value_7 * 0.125
	var elapsed := Time.get_ticks_usec() - start
	_sink = value_0 + value_1 + value_2 + value_3 + value_4 + value_5 + value_6 + value_7
	return elapsed


func _run_division_16(iterations: int) -> int:
	var value_0: float = 123.4567
	var value_1: float = 124.4567
	var value_2: float = 125.4567
	var value_3: float = 126.4567
	var value_4: float = 127.4567
	var value_5: float = 128.4567
	var value_6: float = 129.4567
	var value_7: float = 130.4567
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		value_0 += 0.000001
		value_0 = value_0 / 16
		value_1 += 0.000001
		value_1 = value_1 / 16
		value_2 += 0.000001
		value_2 = value_2 / 16
		value_3 += 0.000001
		value_3 = value_3 / 16
		value_4 += 0.000001
		value_4 = value_4 / 16
		value_5 += 0.000001
		value_5 = value_5 / 16
		value_6 += 0.000001
		value_6 = value_6 / 16
		value_7 += 0.000001
		value_7 = value_7 / 16
	var elapsed := Time.get_ticks_usec() - start
	_sink = value_0 + value_1 + value_2 + value_3 + value_4 + value_5 + value_6 + value_7
	return elapsed


func _run_multiplication_16(iterations: int) -> int:
	var value_0: float = 123.4567
	var value_1: float = 124.4567
	var value_2: float = 125.4567
	var value_3: float = 126.4567
	var value_4: float = 127.4567
	var value_5: float = 128.4567
	var value_6: float = 129.4567
	var value_7: float = 130.4567
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		value_0 += 0.000001
		value_0 = value_0 * 0.0625
		value_1 += 0.000001
		value_1 = value_1 * 0.0625
		value_2 += 0.000001
		value_2 = value_2 * 0.0625
		value_3 += 0.000001
		value_3 = value_3 * 0.0625
		value_4 += 0.000001
		value_4 = value_4 * 0.0625
		value_5 += 0.000001
		value_5 = value_5 * 0.0625
		value_6 += 0.000001
		value_6 = value_6 * 0.0625
		value_7 += 0.000001
		value_7 = value_7 * 0.0625
	var elapsed := Time.get_ticks_usec() - start
	_sink = value_0 + value_1 + value_2 + value_3 + value_4 + value_5 + value_6 + value_7
	return elapsed


func _format_report(
	division_2: Array[int], multiplication_2: Array[int],
	division_4: Array[int], multiplication_4: Array[int],
	division_8: Array[int], multiplication_8: Array[int],
	division_16: Array[int], multiplication_16: Array[int]
) -> String:
	var total_operations := ITERATIONS * OPERATIONS_PER_ITERATION
	var report := "GATE++ float division optimization benchmark (unrolled loops)\\n"
	report += "Godot %s | %s loop iterations | %s arithmetic operations per sample | %s measured samples\\n" % [
		Engine.get_version_info().get("string", "unknown"),
		_format_integer(ITERATIONS),
		OPERATIONS_PER_ITERATION,
		SAMPLE_COUNT
	]
	report += "Warm-up: %s loop iterations per workload\\n\\n" % _format_integer(WARMUP_ITERATIONS)
	report += _format_section("float division by 2 (x / 2 vs x * 0.5)", division_2, multiplication_2, total_operations)
	report += "\\n"
	report += _format_section("float division by 4 (x / 4 vs x * 0.25)", division_4, multiplication_4, total_operations)
	report += "\\n"
	report += _format_section("float division by 8 (x / 8 vs x * 0.125)", division_8, multiplication_8, total_operations)
	report += "\\n"
	report += _format_section("float division by 16 (x / 16 vs x * 0.0625)", division_16, multiplication_16, total_operations)
	report += "\\n"
	report += "Each loop iteration performs 8 independent state updates; arithmetic operation count is normalized in ns/op.\\n"
	report += "The lower time is faster. Speedup compares division median / multiplication median.\\n"
	report += "These are local loop microbenchmarks; compare runs in the same Godot build and environment."
	return report


func _format_section(title: String, division_times: Array[int], multiplication_times: Array[int], total_operations: int) -> String:
	var division_stats := _statistics(division_times)
	var multiplication_stats := _statistics(multiplication_times)
	var division_median := float(division_stats["median"])
	var multiplication_median := float(multiplication_stats["median"])
	var speedup := division_median / maxf(multiplication_median, 0.001)

	var output := title + "\\n"
	output += "  Division: %s median (%s min / %s max)\\n" % [
		_format_duration(division_median, total_operations),
		_format_duration(float(division_stats["min"]), total_operations),
		_format_duration(float(division_stats["max"]), total_operations)
	]
	output += "  Multiplication: %s median (%s min / %s max)\\n" % [
		_format_duration(multiplication_median, total_operations),
		_format_duration(float(multiplication_stats["min"]), total_operations),
		_format_duration(float(multiplication_stats["max"]), total_operations)
	]
	output += "  Multiplication speedup: %.3fx" % speedup
	if speedup > 1.0:
		output += " (%.1f%% faster)" % ((speedup - 1.0) * 100.0)
	elif speedup < 1.0:
		output += " (%.1f%% slower)" % ((1.0 - speedup) * 100.0)
	else:
		output += " (no measured difference)"
	output += "\\n"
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


func _format_duration(microseconds: float, operations: int) -> String:
	return "%.3f ms (%.2f ns/op)" % [
		microseconds / 1000.0,
		microseconds * 1000.0 / operations
	]


func _format_integer(value: int) -> String:
	return String.num_int64(value)
