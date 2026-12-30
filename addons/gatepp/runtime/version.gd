@tool
class_name GATEPPVersion
extends RefCounted

## Shared mutable runtime for custom and built-in GATE++ version systems.

signal change
signal breaking_change

const VersionComponentScript := preload("res://addons/gatepp/runtime/version_component.gd")

var _components: Array = []
var _format := ""
var _suffixes: Array[String] = []
var _values: Dictionary = {}
var _suffix := ""
var _system_id := ""
var _valid := true
var _owner: Object
var _change_callback := ""
var _breaking_callback := ""


func _init(
	components: Array = [],
	format_string: String = "",
	accepted_suffixes: Array = [],
	initial_value: Variant = null,
	system_id: String = ""
) -> void:
	_initialize_version(components, format_string, accepted_suffixes, initial_value, system_id)


## Reinitializes the shared runtime after a generated subclass's default base initialization.
func _initialize_version(
	components: Array,
	format_string: String,
	accepted_suffixes: Array,
	initial_value: Variant,
	system_id: String
) -> void:
	_components.clear()
	_format = format_string
	_suffixes.clear()
	_values.clear()
	_suffix = ""
	_valid = true
	_system_id = system_id + "|" + (get_script().resource_path if get_script() != null else "")
	for definition in components:
		if definition is VersionComponentScript:
			_components.append(definition)
			if not definition.optional:
				_values[definition.name] = _default_value(definition)
	for suffix in accepted_suffixes:
		_suffixes.append(String(suffix))
	if initial_value != null:
		var parsed := _parse_version(str(initial_value))
		if bool(parsed.get("success", false)):
			_values = parsed.values
			_suffix = String(parsed.get("suffix", ""))
		else:
			_valid = false


func configure_callbacks(owner: Object, change_method: String = "", breaking_method: String = "") -> void:
	_owner = owner
	_change_callback = change_method
	_breaking_callback = breaking_method


func is_valid() -> bool:
	return _valid


func _get(property: StringName) -> Variant:
	var key := String(property)
	return _values.get(key) if _values.has(key) else null


func get_component(component: String) -> Variant:
	return _values.get(component)


func has_component(component: String) -> bool:
	return _values.has(component)


func get_suffix() -> String:
	return _suffix


func set_component(component: String, value: Variant) -> bool:
	if not _valid:
		return false
	var definition := _definition(component)
	if definition == null or not definition.validate(value):
		return false
	if _values.get(component) == value:
		return true
	_values[component] = value
	_emit_change(definition.breaking)
	return true


func set_version(value: Variant) -> bool:
	var next_values: Dictionary = {}
	var next_suffix := ""
	if value is GATEPPVersion:
		if not value._valid or value._system_id != _system_id:
			return false
		next_values = value._values.duplicate(true)
		next_suffix = value._suffix
	else:
		return false
	if next_values == _values and next_suffix == _suffix:
		return true
	var breaking_changed := false
	for definition in _components:
		if definition.breaking and next_values.get(definition.name) != _values.get(definition.name):
			breaking_changed = true
	_values = next_values
	_suffix = next_suffix
	_valid = true
	_emit_change(breaking_changed)
	return true


func bump(component: String = "") -> bool:
	if not _valid:
		return false
	var index := _component_index(component)
	if index < 0:
		index = _default_bump_index()
	if index < 0:
		return false
	var previous_values := _values.duplicate(true)
	if not _bump_at(index):
		_values = previous_values
		return false
	var breaking_changed := false
	for definition in _components:
		if definition.breaking and previous_values.get(definition.name) != _values.get(definition.name):
			breaking_changed = true
	_emit_change(breaking_changed)
	return true


func compare(other: GATEPPVersion) -> int:
	if not _valid or other == null or not other._valid or other._system_id != _system_id:
		push_error("GATE++: Cannot compare versions from different versioning systems.")
		return ERR_INVALID_PARAMETER
	for definition in _components:
		var result: int = int(definition.compare(_values.get(definition.name), other._values.get(definition.name)))
		if result != 0:
			return result
	if _suffix.is_empty() and not other._suffix.is_empty():
		return -1
	if not _suffix.is_empty() and other._suffix.is_empty():
		return 1
	if _suffix.is_empty():
		return 0
	var left_rank := _suffix_rank(_suffix)
	var right_rank := _suffix_rank(other._suffix)
	if left_rank != right_rank:
		return left_rank - right_rank
	var left_number := _suffix_number(_suffix)
	var right_number := _suffix_number(other._suffix)
	return left_number - right_number


func is_greater_than(other: GATEPPVersion) -> bool:
	return other != null and other._valid and _valid and other._system_id == _system_id and compare(other) > 0


func is_less_than(other: GATEPPVersion) -> bool:
	return other != null and other._valid and _valid and other._system_id == _system_id and compare(other) < 0


func is_equal_to(other: GATEPPVersion) -> bool:
	return other != null and other._valid and _valid and other._system_id == _system_id and compare(other) == 0


func _emit_change(is_breaking: bool) -> void:
	change.emit()
	if _owner != null and not _change_callback.is_empty() and _owner.has_method(_change_callback):
		_owner.call(_change_callback)
	if is_breaking:
		breaking_change.emit()
		if _owner != null and not _breaking_callback.is_empty() and _owner.has_method(_breaking_callback):
			_owner.call(_breaking_callback)


func _bump_at(index: int) -> bool:
	if index < 0 or index >= _components.size():
		return false
	var definition: Variant = _components[index]
	if not _values.has(definition.name) and definition.optional:
		_values[definition.name] = _default_value(definition)
		_reset_lower_components(index)
		return true
	var current: Variant = _values.get(definition.name)
	var next_value: Variant
	var overflow := false
	if definition.limits.is_empty():
		if current is int:
			next_value = int(current) + 1
		else:
			return false
	else:
		var current_index: int = definition.limits.find(current)
		if current_index < 0:
			return false
		if current_index + 1 < definition.limits.size():
			next_value = definition.limits[current_index + 1]
		else:
			overflow = true
			if index == 0 and not definition.then_remove:
				return false
			if definition.then_remove:
				_values.erase(definition.name)
			else:
				next_value = definition.limits[0]
	if overflow:
		if index == 0:
			return true
		if not definition.then_remove:
			_values[definition.name] = next_value
		_reset_lower_components(index)
		return _bump_at(index - 1)
	_values[definition.name] = next_value
	_reset_lower_components(index)
	return true


func _reset_lower_components(index: int) -> void:
	for lower_index in range(index + 1, _components.size()):
		var lower: Variant = _components[lower_index]
		if lower.no_reset or (lower.optional and not _values.has(lower.name)) or (lower.then_remove and not _values.has(lower.name)):
			continue
		_values[lower.name] = _default_value(lower)


func _default_bump_index() -> int:
	for index in range(_components.size() - 1, -1, -1):
		if _components[index].is_bump and not _components[index].optional and _values.has(_components[index].name):
			return index
	for index in range(_components.size() - 1, -1, -1):
		if not _components[index].optional and _values.has(_components[index].name):
			return index
	return -1


func _component_index(component: String) -> int:
	if component.is_empty():
		return -1
	for index in range(_components.size()):
		if _components[index].name == component:
			return index
	return -1


func _definition(component: String) -> Variant:
	for definition in _components:
		if definition.name == component:
			return definition
	return null


func _default_value(definition: Variant) -> Variant:
	if not definition.limits.is_empty():
		return definition.limits[0]
	return 0


func _suffix_rank(value: String) -> int:
	for index in range(_suffixes.size()):
		var accepted := _suffixes[index]
		if accepted == value:
			return index
		if accepted.ends_with("X") and value.begins_with(accepted.trim_suffix("X")):
			var number_text := value.trim_prefix(accepted.trim_suffix("X"))
			if number_text.is_valid_int():
				return index
	return -1


func _suffix_number(value: String) -> int:
	for accepted in _suffixes:
		if accepted.ends_with("X") and value.begins_with(accepted.trim_suffix("X")):
			return value.trim_prefix(accepted.trim_suffix("X")).to_int()
	return 0


func _parse_version(text: String) -> Dictionary:
	var raw := text.strip_edges()
	var suffix := ""
	for accepted in _suffixes:
		var marker := "-" + accepted
		if accepted.ends_with("X"):
			var prefix := "-" + accepted.trim_suffix("X")
			var suffix_position := raw.rfind(prefix)
			if suffix_position >= 0:
				var number_text := raw.substr(suffix_position + prefix.length())
				if number_text.is_valid_int() and number_text.to_int() >= 0:
					suffix = accepted.trim_suffix("X") + number_text
					raw = raw.substr(0, suffix_position)
					break
		elif raw.ends_with(marker):
			suffix = accepted
			raw = raw.trim_suffix(marker)
			break
	if raw.is_empty() or raw.begins_with("-"):
		return {"success": false}
	var parsed := _parse_components(0, 0, raw, {})
	if not bool(parsed.get("success", false)):
		return {"success": false}
	return {"success": true, "values": parsed.values, "suffix": suffix}


func _parse_components(index: int, cursor: int, raw: String, values: Dictionary) -> Dictionary:
	if index >= _components.size():
		return {"success": cursor == raw.length(), "values": values}
	var definition: Variant = _components[index]
	var separator := _separator_after(definition.name)
	var candidates: Array = []
	if not definition.limits.is_empty() and definition.limits[0] is String:
		for allowed in definition.limits:
			var candidate := String(allowed)
			if raw.substr(cursor, candidate.length()) == candidate:
				candidates.append({"value": candidate, "end": cursor + candidate.length()})
	else:
		var candidate_end := raw.length()
		if not separator.is_empty():
			var separator_position := raw.find(separator, cursor)
			if separator_position >= 0:
				candidate_end = separator_position
		else:
			while candidate_end > cursor and raw[candidate_end - 1] in ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]:
				candidate_end -= 1
			candidate_end = raw.length() if candidate_end == cursor else candidate_end
		var numeric_text := raw.substr(cursor, candidate_end - cursor)
		if numeric_text.is_valid_int():
			candidates.append({"value": numeric_text.to_int(), "end": candidate_end})
	for candidate in candidates:
		var value: Variant = candidate.value
		if not definition.validate(value):
			continue
		var next_cursor := int(candidate.end)
		if not separator.is_empty() and raw.substr(next_cursor, separator.length()) == separator:
			next_cursor += separator.length()
		var next_values := values.duplicate(true)
		next_values[definition.name] = value
		var attempt := _parse_components(index + 1, next_cursor, raw, next_values)
		if bool(attempt.get("success", false)):
			return attempt
	if definition.optional:
		return _parse_components(index + 1, cursor, raw, values)
	return {"success": false}


func _separator_after(component: String) -> String:
	var format_cursor := 0
	for index in range(_components.size()):
		var name: String = String(_components[index].name)
		var position := _format.find(name, format_cursor)
		if position < 0:
			continue
		if name == component:
			if index >= _components.size() - 1:
				return ""
			var next_name: String = String(_components[index + 1].name)
			var next_position := _format.find(next_name, position + name.length())
			if next_position < 0:
				return ""
			return _format.substr(position + name.length(), next_position - position - name.length())
		format_cursor = position + name.length()
	return ""


func _to_string() -> String:
	var result := ""
	var format_cursor := 0
	var previous_present := false
	for index in range(_components.size()):
		var definition: Variant = _components[index]
		var name_position := _format.find(definition.name, format_cursor)
		if name_position < 0:
			continue
		var separator := _format.substr(format_cursor, name_position - format_cursor)
		var present := _values.has(definition.name)
		if present:
			if previous_present:
				result += separator
			result += str(_values[definition.name])
			previous_present = true
		format_cursor = name_position + definition.name.length()
	if not _suffix.is_empty():
		result += "-" + _suffix
	return result
