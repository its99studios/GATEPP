@tool
class_name VectorN
extends "res://addons/gatepp/runtime/vector_base.gd"


func _init(dimension: int = 0, values: Array = []) -> void:
	if dimension == 0 and values.is_empty():
		return
	_initialize_components(dimension, values, false)


func _create_vector(values: Array) -> GATEPPVectorBase:
	return load("res://addons/gatepp/runtime/vector_n.gd").new(_dimension, values)



static func from_angle(angle: float) -> VectorN:
	return VectorN.new(2, [cos(angle), sin(angle)])


static func octahedron_decode(uv: Vector2) -> VectorN:
	var decoded := Vector3.octahedron_decode(uv)
	return VectorN.new(3, [decoded.x, decoded.y, decoded.z])


static func from_angle(angle: float) -> VectorN:
	var result := Vector2.from_angle(angle)
	return VectorN.new(2, [result.x, result.y])


static func octahedron_decode(uv: Vector2) -> VectorN:
	var result := Vector3.octahedron_decode(uv)
	return VectorN.new(3, [result.x, result.y, result.z])
