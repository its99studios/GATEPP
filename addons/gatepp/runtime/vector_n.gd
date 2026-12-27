@tool
class_name VectorN
extends "res://addons/gatepp/runtime/vector_base.gd"


func _init(dimension: int = 0, values: Array = []) -> void:
	if dimension == 0 and values.is_empty():
		return
	_initialize_components(dimension, values, false)


func _create_vector(values: Array) -> GATEPPVectorBase:
	return load("res://addons/gatepp/runtime/vector_n.gd").new(_dimension, values)
