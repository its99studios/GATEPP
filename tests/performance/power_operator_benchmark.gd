extends Control

const ITERATIONS: int = 1_000_000
const WARMUP_ITERATIONS: int = 100_000
const SAMPLE_COUNT: int = 7

@onready var _results: RichTextLabel = %Results
@onready var _run_button: Button = %RunButton
@onready var _copy_button: Button = %CopyButton

var _int_value: int = 17
var _float_value: float = 1.0001
var _int_sink: Variant
var _float_sink: float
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

	var int_square_power: Array[int] = []
	var int_square_multiply: Array[int] = []
	var int_cube_power: Array[int] = []
	var int_cube_multiply: Array[int] = []
	var float_square_power: Array[int] = []
	var float_square_multiply: Array[int] = []
	var float_cube_power: Array[int] = []
	var float_cube_multiply: Array[int] = []

	_run_int_square_power(WARMUP_ITERATIONS)
	_run_int_square_multiply(WARMUP_ITERATIONS)
	_run_int_cube_power(WARMUP_ITERATIONS)
	_run_int_cube_multiply(WARMUP_ITERATIONS)
	_run_float_square_power(WARMUP_ITERATIONS)
	_run_float_square_multiply(WARMUP_ITERATIONS)
	_run_float_cube_power(WARMUP_ITERATIONS)
	_run_float_cube_multiply(WARMUP_ITERATIONS)

	for sample in range(SAMPLE_COUNT):
		if sample % 2 == 0:
			int_square_power.append(_run_int_square_power(ITERATIONS))
			int_square_multiply.append(_run_int_square_multiply(ITERATIONS))
			int_cube_power.append(_run_int_cube_power(ITERATIONS))
			int_cube_multiply.append(_run_int_cube_multiply(ITERATIONS))
			float_square_power.append(_run_float_square_power(ITERATIONS))
			float_square_multiply.append(_run_float_square_multiply(ITERATIONS))
			float_cube_power.append(_run_float_cube_power(ITERATIONS))
			float_cube_multiply.append(_run_float_cube_multiply(ITERATIONS))
		else:
			int_square_multiply.append(_run_int_square_multiply(ITERATIONS))
			int_square_power.append(_run_int_square_power(ITERATIONS))
			int_cube_multiply.append(_run_int_cube_multiply(ITERATIONS))
			int_cube_power.append(_run_int_cube_power(ITERATIONS))
			float_square_multiply.append(_run_float_square_multiply(ITERATIONS))
			float_square_power.append(_run_float_square_power(ITERATIONS))
			float_cube_multiply.append(_run_float_cube_multiply(ITERATIONS))
			float_cube_power.append(_run_float_cube_power(ITERATIONS))

	_results.text = _format_report(
		int_square_power, int_square_multiply,
		int_cube_power, int_cube_multiply,
		float_square_power, float_square_multiply,
		float_cube_power, float_cube_multiply
	)
	_run_button.disabled = false
	_copy_button.disabled = false
	_is_running = false


func _copy_results() -> void:
	DisplayServer.clipboard_set(_results.text)
	_copy_button.text = "Copied!"
	await get_tree().create_timer(1.5).timeout
	_copy_button.text = "Copy Results"


func _run_int_square_power(iterations: int) -> int:
	var result: Variant
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _int_value ** 2
	var elapsed := Time.get_ticks_usec() - start
	_int_sink = result
	return elapsed


func _run_int_square_multiply(iterations: int) -> int:
	var result: Variant
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _int_value * _int_value
	var elapsed := Time.get_ticks_usec() - start
	_int_sink = result
	return elapsed


func _run_int_cube_power(iterations: int) -> int:
	var result: Variant
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _int_value ** 3
	var elapsed := Time.get_ticks_usec() - start
	_int_sink = result
	return elapsed


func _run_int_cube_multiply(iterations: int) -> int:
	var result: Variant
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _int_value * _int_value * _int_value
	var elapsed := Time.get_ticks_usec() - start
	_int_sink = result
	return elapsed


func _run_float_square_power(iterations: int) -> int:
	var result: float
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _float_value ** 2
	var elapsed := Time.get_ticks_usec() - start
	_float_sink = result
	return elapsed


func _run_float_square_multiply(iterations: int) -> int:
	var result: float
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _float_value * _float_value
	var elapsed := Time.get_ticks_usec() - start
	_float_sink = result
	return elapsed


func _run_float_cube_power(iterations: int) -> int:
	var result: float
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _float_value ** 3
	var elapsed := Time.get_ticks_usec() - start
	_float_sink = result
	return elapsed


func _run_float_cube_multiply(iterations: int) -> int:
	var result: float
	var start := Time.get_ticks_usec()
	for _index in range(iterations):
		result = _float_value * _float_value * _float_value
	var elapsed := Time.get_ticks_usec() - start
	_float_sink = result
	return elapsed


func _format_report(
	int_square_power: Array[int],
	int_square_multiply: Array[int],
	int_cube_power: Array[int],
	int_cube_multiply: Array[int],
	float_square_power: Array[int],
	float_square_multiply: Array[int],
	float_cube_power: Array[int],
	float_cube_multiply: Array[int]
) -> String:
	var report := "GATE++ power operator optimization benchmark\n"
	report += "Godot %s | %s iterations | %s measured samples\n" % [
		Engine.get_version_info().get("string", "unknown"),
		_format_integer(ITERATIONS),
		SAMPLE_COUNT
	]
	report += "Warm-up: %s iterations per workload\n\n" % _format_integer(WARMUP_ITERATIONS)
	report += _format_section("int square (x ** 2 vs x * x)", "Power operator", int_square_power, "Multiplication", int_square_multiply)
	report += "\n"
	report += _format_section("int cube (x ** 3 vs x * x * x)", "Power operator", int_cube_power, "Multiplication", int_cube_multiply)
	report += "\n"
	report += _format_section("float square (x ** 2 vs x * x)", "Power operator", float_square_power, "Multiplication", float_square_multiply)
	report += "\n"
	report += _format_section("float cube (x ** 3 vs x * x * x)", "Power operator", float_cube_power, "Multiplication", float_cube_multiply)
	report += "\n"
	report += "The lower time is faster. Speedup compares power-operator median / multiplication median.\n"
	report += "These are local loop microbenchmarks, not whole-game performance measurements. Run in the same Godot build and environment when comparing results."
	return report


func _format_section(
	title: String,
	power_times: Array[int],
	multiplication_times: Array[int]
) -> String:
	var power_stats := _statistics(power_times)
	var multiplication_stats := _statistics(multiplication_times)
	var power_median := float(power_stats["median"])
	var multiplication_median := float(multiplication_stats["median"])
	var speedup := power_median / maxf(multiplication_median, 0.001)

	var output := title + "\n"
	output += "  Power operator: %s median (%s min / %s max)\n" % [
		_format_duration(power_median),
		_format_duration(float(power_stats["min"])),
		_format_duration(float(power_stats["max"]))
	]
	output += "  Multiplication: %s median (%s min / %s max)\n" % [
		_format_duration(multiplication_median),
		_format_duration(float(multiplication_stats["min"])),
		_format_duration(float(multiplication_stats["max"]))
	]
	output += "  Multiplication speedup: %.3fx\n" % speedup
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
