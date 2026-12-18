@tool
extends RefCounted

const ACTIVE_META: StringName = &"gatepp_active"


static func is_active() -> bool:
	return bool(Engine.get_meta(ACTIVE_META, false))


static func set_active(value: bool) -> void:
	Engine.set_meta(ACTIVE_META, value)
