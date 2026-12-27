@tool
class_name GATEPPVersionComponent
extends RefCounted

## Immutable definition for one component in a version system.

var name: String
var breaking: bool
var optional: bool
var no_reset: bool
var is_bump: bool
var then_remove: bool
var limits: Array


func _init(
	component_name: String = "",
	component_limits: Array = [],
	is_optional: bool = false,
	prevent_reset: bool = false,
	default_bump: bool = false,
	remove_after_limit: bool = false
) -> void:
	name = component_name
	breaking = not component_name.is_empty() and component_name[0] == component_name[0].to_upper() and component_name[0] != component_name[0].to_lower()
	limits = component_limits.duplicate()
	optional = is_optional
	no_reset = prevent_reset
	is_bump = default_bump
	then_remove = remove_after_limit


func validate(value: Variant) -> bool:
	if value is int:
		if value < 0:
			return false
	elif value is String:
		if value == ".":
			return false
		if not limits.is_empty() and not limits.has(value):
			return false
	else:
		return false
	if not limits.is_empty() and not limits.has(value):
		return false
	return true


func compare(left: Variant, right: Variant) -> int:
	if left == null and right != null:
		return -1
	if left != null and right == null:
		return 1
	if typeof(left) == TYPE_INT and typeof(right) == TYPE_INT:
		return int(left) - int(right)
	if limits.has(left) and limits.has(right):
		return limits.find(left) - limits.find(right)
	return str(left).naturalnocasecmp_to(str(right))
