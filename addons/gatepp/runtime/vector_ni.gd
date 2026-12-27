@tool
class_name VectorNi
extends "res://addons/gatepp/runtime/vector_base.gd"


func _init(dimension: int = 0, values: Array = []) -> void:
	if dimension == 0 and values.is_empty():
		return
	_initialize_components(dimension, values, true)


func _coerce_component(value: Variant) -> Variant:
	return int(value)


func _is_integer_vector() -> bool:
	return true


func _create_vector(values: Array) -> GATEPPVectorBase:
	return load("res://addons/gatepp/runtime/vector_ni.gd").new(_dimension, values)
