class_name GATEPPTickCycleRegistry
extends RefCounted


const DEFAULT_MAX_TICK_CYCLES := 256


var max_tick_cycles: int = DEFAULT_MAX_TICK_CYCLES

var _files: Dictionary = {}
var _cycles: Dictionary = {}


func get_cycle_count() -> int:
	return _cycles.size()


func get_file_count() -> int:
	return _files.size()


func has_cycle(cycle_name: String) -> bool:
	return _cycles.has(cycle_name)


func get_source_path(cycle_name: String) -> String:
	return String(_cycles.get(cycle_name, ""))


func get_cycle_names(source_path: String) -> PackedStringArray:
	var names := PackedStringArray()
	var registered: Array = _files.get(source_path, [])
	for cycle_name in registered:
		names.append(String(cycle_name))
	return names


func get_registered_files() -> PackedStringArray:
	var paths := PackedStringArray()
	for source_path in _files:
		paths.append(String(source_path))
	paths.sort()
	return paths


func set_max_tick_cycles(value: int) -> Dictionary:
	if value < 1:
		return _failure(
			"GATEPP_TICK_CYCLE_LIMIT",
			"Max Tick Cycles must be at least 1."
		)
	if _cycles.size() > value:
		return _failure(
			"GATEPP_TICK_CYCLE_LIMIT",
			"Cannot set Max Tick Cycles to %d: the project currently declares %d tick cycles."
			% [value, _cycles.size()]
		)

	max_tick_cycles = value
	return _success()


func register_file(source_path: String, cycle_names: Array) -> Dictionary:
	return replace_file(source_path, cycle_names)


func replace_file(source_path: String, cycle_names: Array) -> Dictionary:
	if source_path.is_empty():
		return _failure("GATEPP_TICK_CYCLE_SOURCE", "A source path is required.")

	var proposed_files: Dictionary = _files.duplicate(true)
	proposed_files[source_path] = cycle_names.duplicate()
	var validation := _validate_files(proposed_files)
	if not bool(validation.get("success", false)):
		return validation

	_commit_files(proposed_files)
	return _success()


func unregister_file(source_path: String) -> bool:
	if not _files.has(source_path):
		return false

	var proposed_files: Dictionary = _files.duplicate(true)
	proposed_files.erase(source_path)
	_commit_files(proposed_files)
	return true


func rebuild(file_declarations: Dictionary) -> Dictionary:
	var proposed_files: Dictionary = {}
	for source_path in file_declarations:
		var path := String(source_path)
		if path.is_empty():
			return _failure(
				"GATEPP_TICK_CYCLE_SOURCE",
				"A source path is required for every registered file."
			)
		var declarations: Variant = file_declarations[source_path]
		if not declarations is Array:
			return _failure(
				"GATEPP_TICK_CYCLE_DECLARATIONS",
				"Tick cycle declarations for %s must be an Array." % path
			)
		proposed_files[path] = declarations.duplicate()

	var validation := _validate_files(proposed_files)
	if not bool(validation.get("success", false)):
		return validation

	_commit_files(proposed_files)
	return _success()


func clear() -> void:
	_files.clear()
	_cycles.clear()


func _validate_files(files: Dictionary) -> Dictionary:
	var proposed_cycles: Dictionary = {}

	for source_path in files:
		var declarations: Variant = files[source_path]
		if not declarations is Array:
			return _failure(
				"GATEPP_TICK_CYCLE_DECLARATIONS",
				"Tick cycle declarations for %s must be an Array." % String(source_path)
			)

		for declaration in declarations:
			if not declaration is String or String(declaration).is_empty():
				return _failure(
					"GATEPP_TICK_CYCLE_NAME",
					"Every tick cycle declaration must have a non-empty String name."
				)

			var cycle_name := String(declaration)
			if proposed_cycles.has(cycle_name):
				return _failure(
					"GATEPP_TICK_CYCLE_DUPLICATE",
					"Tick cycle name '%s' is already declared in %s (also found in %s)."
					% [cycle_name, String(proposed_cycles[cycle_name]), String(source_path)],
					{
						"cycle_name": cycle_name,
						"first_source": String(proposed_cycles[cycle_name]),
						"duplicate_source": String(source_path)
					}
				)

			proposed_cycles[cycle_name] = String(source_path)

	if proposed_cycles.size() > max_tick_cycles:
		return _failure(
			"GATEPP_TICK_CYCLE_LIMIT",
			"Project declares %d tick cycles, exceeding the Max Tick Cycles limit of %d."
			% [proposed_cycles.size(), max_tick_cycles],
			{
				"cycle_count": proposed_cycles.size(),
				"max_tick_cycles": max_tick_cycles
			}
		)

	return _success({"cycles": proposed_cycles})


func _commit_files(files: Dictionary) -> void:
	_files = files.duplicate(true)
	_cycles = {}

	for source_path in _files:
		for cycle_name in _files[source_path]:
			_cycles[String(cycle_name)] = String(source_path)


static func _success(data: Dictionary = {}) -> Dictionary:
	var result := {
		"success": true,
		"code": "",
		"message": ""
	}
	result.merge(data, true)
	return result


static func _failure(code: String, message: String, data: Dictionary = {}) -> Dictionary:
	var result := {
		"success": false,
		"code": code,
		"message": message
	}
	result.merge(data, true)
	return result
