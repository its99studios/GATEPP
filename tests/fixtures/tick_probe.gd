extends Node

var received_deltas: Array[float] = []


func _tick_test_cycle(delta: float) -> void:
	received_deltas.append(delta)
