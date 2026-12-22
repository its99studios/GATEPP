class_name GATEPPTickCycleRegistry
extends RefCounted


const DEFAULT_MAX_TICK_CYCLES := 256
const REGISTRY_VERSION := 1


var max_tick_cycles: int = DEFAULT_MAX_TICK_CYCLES

# Entries are keyed by generated .gd resource UID. Each value stores the
# originating .gatepp path and that file's declarations.
var _files: Dictionary = {}
var _cycles: Dictionary = {}


func get_cycle_count() -> int:
	return _cycles.size()


func get_file_count() -> int:
	return _files.size()


func has_cycle(cycle_name: String) -> bool:
	return _cycles.has(cycle_name)


func get_source_path(cycle_name: String) -> String:
	return String(_cycles.get(cycle_name, {}).get("source_path", ""))


func get_cycle_names(source_path: String) -> PackedStringArray:
	var names := PackedStringArray()
	for entry in _files.values():
		var source_declarations: Dictionary = entry.get("source_declarations", {})
		if source_declarations.has(source_path):
			for cycle_name in source_declarations[source_path]:
				names.append(String(cycle_name))
		elif source_declarations.is_empty() and String(entry.get("source_path", "")) == source_path:
			for cycle_name in entry.get("cycle_names", []):
				names.append(String(cycle_name))
	return names


func get_registered_files() -> PackedStringArray:
	var identities := PackedStringArray()
	for identity in _files:
		identities.append(String(identity))
	identities.sort()
	return identities


func set_max_tick_cycles(value: int) -> Dictionary:
	if value < 1:
		return _failure("GATEPP_TICK_CYCLE_LIMIT", "Max Tick Cycles must be at least 1.")
	if _cycles.size() > value:
		return _failure(
			"GATEPP_TICK_CYCLE_LIMIT",
			"Cannot set Max Tick Cycles to %d: the project currently declares %d tick cycles."
			% [value, _cycles.size()]
		)
	max_tick_cycles = value
	return _success()


# Compatibility API for isolated registry tests and path-identified callers.
# Production editor registration uses generated resource UIDs instead.
func register_file(source_path: String, cycle_names: Array) -> Dictionary:
	return replace_file(source_path, cycle_names)


func replace_file(source_path: String, cycle_names: Array) -> Dictionary:
	if source_path.is_empty():
		return _failure("GATEPP_TICK_CYCLE_SOURCE", "A source path is required.")
	var proposed := _files.duplicate(true)
	proposed[source_path] = {"source_path": source_path, "cycle_names": cycle_names.duplicate()}
	var validation := _validate_files(proposed)
	if not bool(validation.get("success", false)):
		return validation
	_commit_files(proposed)
	return _success()


func unregister_file(identity: String) -> bool:
	if not _files.has(identity):
		return false
	var proposed := _files.duplicate(true)
	proposed.erase(identity)
	_commit_files(proposed)
	return true


func rebuild(file_declarations: Dictionary) -> Dictionary:
	var proposed: Dictionary = {}
	for source_path in file_declarations:
		var path := String(source_path)
		var declarations: Variant = file_declarations[source_path]
		if path.is_empty():
			return _failure("GATEPP_TICK_CYCLE_SOURCE", "A source path is required for every registered file.")
		if not declarations is Array:
			return _failure("GATEPP_TICK_CYCLE_DECLARATIONS", "Tick cycle declarations for %s must be an Array." % path)
		proposed[path] = {"source_path": path, "cycle_names": declarations.duplicate()}
	return _replace_all(proposed)


# Production API: generated .gd UIDs are stable across source-file renames.
func rebuild_resources(resources: Dictionary) -> Dictionary:
	var proposed: Dictionary = {}
	for uid in resources:
		var identity := String(uid)
		var entry: Variant = resources[uid]
		if identity.is_empty() or not entry is Dictionary:
			return _failure("GATEPP_TICK_CYCLE_RESOURCE", "Every tick-cycle resource requires a UID and metadata.")
		var source_path := String(entry.get("source_path", ""))
		var source_declarations: Variant = entry.get("source_declarations", {})
		var declarations: Variant = entry.get("cycle_names", [])
		if source_path.is_empty():
			return _failure("GATEPP_TICK_CYCLE_SOURCE", "A source path is required for resource %s." % identity)
		if not declarations is Array:
			return _failure("GATEPP_TICK_CYCLE_DECLARATIONS", "Tick cycle declarations for %s must be an Array." % source_path)
		if source_declarations is Dictionary and not source_declarations.is_empty():
			for registered_path in source_declarations:
				if String(registered_path).is_empty() or not source_declarations[registered_path] is Array:
					return _failure("GATEPP_TICK_CYCLE_SOURCE", "Invalid source declarations for resource %s." % identity)
		elif source_path.is_empty():
			return _failure("GATEPP_TICK_CYCLE_SOURCE", "A source path is required for resource %s." % identity)
		proposed[identity] = {
			"source_path": source_path,
			"source_declarations": source_declarations.duplicate(true) if source_declarations is Dictionary else {},
			"cycle_names": declarations.duplicate()
		}
	return _replace_all(proposed)


func save_to_file(path: String) -> Error:
	var directory_error := DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(path.get_base_dir())
	)
	if directory_error != OK:
		return directory_error
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var data := {"version": REGISTRY_VERSION, "files": _files}
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return OK


func load_from_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _success({"loaded": false})
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _failure("GATEPP_TICK_CYCLE_REGISTRY_IO", "Could not read tick-cycle registry: %s" % path)
	var json := JSON.new()
	var parse_error := json.parse(file.get_as_text())
	file.close()
	if parse_error != OK or not json.data is Dictionary:
		return _failure("GATEPP_TICK_CYCLE_REGISTRY_FORMAT", "Tick-cycle registry is invalid JSON.")
	var data: Dictionary = json.data
	if int(data.get("version", -1)) != REGISTRY_VERSION or not data.get("files", {}) is Dictionary:
		return _failure("GATEPP_TICK_CYCLE_REGISTRY_VERSION", "Tick-cycle registry has an unsupported format.")
	var result := rebuild_resources(data["files"])
	if bool(result.get("success", false)):
		result["loaded"] = true
	return result


func clear() -> void:
	_files.clear()
	_cycles.clear()


func _replace_all(proposed: Dictionary) -> Dictionary:
	var validation := _validate_files(proposed)
	if not bool(validation.get("success", false)):
		return validation
	_commit_files(proposed)
	return _success()


func _validate_files(files: Dictionary) -> Dictionary:
	var proposed_cycles: Dictionary = {}
	for identity in files:
		var entry: Variant = files[identity]
		if not entry is Dictionary or not entry.get("cycle_names", []) is Array:
			return _failure("GATEPP_TICK_CYCLE_DECLARATIONS", "Invalid tick-cycle registry entry: %s" % String(identity))
		var source_declarations: Dictionary = entry.get("source_declarations", {})
		var declarations_by_source: Dictionary = source_declarations
		if declarations_by_source.is_empty():
			declarations_by_source[String(entry.get("source_path", ""))] = entry["cycle_names"]
		for declaration_source in declarations_by_source:
			for declaration in declarations_by_source[declaration_source]:
				if not declaration is String or String(declaration).is_empty():
					return _failure("GATEPP_TICK_CYCLE_NAME", "Every tick cycle declaration must have a non-empty String name.")
				var cycle_name := String(declaration)
				if proposed_cycles.has(cycle_name):
					var first: Dictionary = proposed_cycles[cycle_name]
					return _failure(
						"GATEPP_TICK_CYCLE_DUPLICATE",
						"Tick cycle name '%s' is already declared in %s (also found in %s)."
						% [cycle_name, String(first.get("source_path", "")), String(declaration_source)],
						{"cycle_name": cycle_name, "first_source": String(first.get("source_path", "")), "duplicate_source": String(declaration_source)}
					)
				proposed_cycles[cycle_name] = {"source_path": String(declaration_source), "identity": String(identity)}
	if proposed_cycles.size() > max_tick_cycles:
		return _failure(
			"GATEPP_TICK_CYCLE_LIMIT",
			"Project declares %d tick cycles, exceeding the Max Tick Cycles limit of %d."
			% [proposed_cycles.size(), max_tick_cycles],
			{"cycle_count": proposed_cycles.size(), "max_tick_cycles": max_tick_cycles}
		)
	return _success({"cycles": proposed_cycles})


func _commit_files(files: Dictionary) -> void:
	_files = files.duplicate(true)
	_cycles = {}
	for identity in _files:
		var entry: Dictionary = _files[identity]
		var source_declarations: Dictionary = entry.get("source_declarations", {})
		if source_declarations.is_empty():
			source_declarations[String(entry.get("source_path", ""))] = entry.get("cycle_names", [])
		for declaration_source in source_declarations:
			for cycle_name in source_declarations[declaration_source]:
				_cycles[String(cycle_name)] = {
					"source_path": String(declaration_source),
					"identity": String(identity)
				}


static func _success(data: Dictionary = {}) -> Dictionary:
	var result := {"success": true, "code": "", "message": ""}
	result.merge(data, true)
	return result


static func _failure(code: String, message: String, data: Dictionary = {}) -> Dictionary:
	var result := {"success": false, "code": code, "message": message}
	result.merge(data, true)
	return result
