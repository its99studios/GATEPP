extends Node

var received_deltas: Array[float] = []


func _tick_test_cycle(delta: float) -> void:
	received_deltas.append(delta)

var other_received_deltas: Array[float] = []
var test_signal_count := 0
var other_signal_count := 0


func _tick_other_cycle(delta: float) -> void:
	other_received_deltas.append(delta)


func _on_test_cycle() -> void:
	test_signal_count += 1


func _on_other_cycle() -> void:
	other_signal_count += 1


var function_signal_count := 0


func _on_function() -> void:
	function_signal_count += 1
