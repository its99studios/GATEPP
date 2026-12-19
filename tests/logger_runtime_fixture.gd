extends RefCounted


func trigger_runtime_error() -> void:
	_call_failing_function()


func _call_failing_function() -> void:
	var values: Array = []
	var value: Variant = values[1]
