extends Node

signal cycle_ticked(cycle_name: StringName, total: int)

const MANIFEST_PATH := "res://gatepp_build/tick_cycles.json"

var _cycles: Dictionary = {}
var _participants: Dictionary = {}
var _signal_queues: Dictionary = {}
var _script_cycles: Dictionary = {}
var _current_cycle_name: StringName = &""


func _ready() -> void:
	_load_manifest()
	var tree := get_tree()
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)
	if not tree.node_removed.is_connected(_on_node_removed):
		tree.node_removed.connect(_on_node_removed)
	_register_subtree(tree.root)


func _exit_tree() -> void:
	var tree := get_tree()
	if tree != null:
		if tree.node_added.is_connected(_on_node_added):
			tree.node_added.disconnect(_on_node_added)
		if tree.node_removed.is_connected(_on_node_removed):
			tree.node_removed.disconnect(_on_node_removed)


func _process(delta: float) -> void:
	for cycle_name in _cycles.keys():
		_process_cycle(StringName(cycle_name), delta)


func give_tick_signal(instance: Node) -> void:
	if not is_instance_valid(instance):
		return
	if _current_cycle_name.is_empty():
		if instance.has_method("_on_function"):
			instance.call("_on_function")
		return
	var instance_queues: Dictionary = _signal_queues.get(instance, {})
	var queued := int(instance_queues.get(_current_cycle_name, 0))
	var queue_limit := maxi(1, int(ProjectSettings.get_setting("gatepp/features/max_ticks_in_queue", 64)))
	if queued >= queue_limit:
		push_warning(
			"GATE++ TICK OVERFLOW: Instance '%s' exceeded the queue limit for cycle '%s'."
			% [instance.name, String(_current_cycle_name)]
		)
		return
	instance_queues[_current_cycle_name] = queued + 1
	_signal_queues[instance] = instance_queues


func reset_queue(instance: Node, cycle_name: StringName) -> void:
	if not is_instance_valid(instance) or not _signal_queues.has(instance):
		return
	var instance_queues: Dictionary = _signal_queues[instance]
	instance_queues.erase(cycle_name)
	if instance_queues.is_empty():
		_signal_queues.erase(instance)
	else:
		_signal_queues[instance] = instance_queues


func total_ticks(cycle_name: StringName) -> int:
	if not _cycles.has(cycle_name):
		return 0
	return int(_cycles[cycle_name].get("total_ticks", 0))


func next_tick(cycle_name: StringName) -> void:
	if not _cycles.has(cycle_name):
		return
	var tick_event: Array = await cycle_ticked
	while tick_event.size() < 1 or StringName(tick_event[0]) != cycle_name:
		tick_event = await cycle_ticked


func wait_tick_length(cycle_name: StringName = &"") -> void:
	var interval := tick_length(cycle_name)
	if interval > 0.0:
		await get_tree().create_timer(interval).timeout


func tick_length(cycle_name: StringName = &"") -> float:
	var resolved_name := cycle_name if not cycle_name.is_empty() else _current_cycle_name
	if resolved_name.is_empty() or not _cycles.has(resolved_name):
		return 0.0
	return float(_cycles[resolved_name].get("interval", 0.0))


func pause_cycle(cycle_name: StringName) -> void:
	if _cycles.has(cycle_name):
		_cycles[cycle_name]["paused"] = true


func unpause_cycle(cycle_name: StringName) -> void:
	if _cycles.has(cycle_name):
		_cycles[cycle_name]["paused"] = false


func reset_tick_cycle(cycle_name: StringName) -> void:
	if not _cycles.has(cycle_name):
		return
	_cycles[cycle_name]["elapsed"] = 0.0
	_cycles[cycle_name]["total_ticks"] = 0


func restart_cycle(cycle_name: StringName) -> void:
	if not _cycles.has(cycle_name):
		return
	_cycles[cycle_name]["elapsed"] = 0.0
	_cycles[cycle_name]["total_ticks"] = 0
	_cycles[cycle_name]["paused"] = false


func _load_manifest() -> void:
	_cycles.clear()
	_participants.clear()
	if not FileAccess.file_exists(MANIFEST_PATH):
		return
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		push_error("GATE++: Could not read tick-cycle runtime manifest.")
		return
	var json := JSON.new()
	var parse_error := json.parse(file.get_as_text())
	file.close()
	if parse_error != OK or not json.data is Dictionary:
		push_error("GATE++: Tick-cycle runtime manifest is invalid.")
		return
	if int(json.data.get("version", 0)) != 1:
		push_error("GATE++: Tick-cycle runtime manifest version is unsupported.")
		return
	var declarations: Variant = json.data.get("cycles", [])
	var scripts: Variant = json.data.get("scripts", {})
	if not declarations is Array or not scripts is Dictionary:
		push_error("GATE++: Tick-cycle runtime manifest has an invalid cycles list.")
		return
	_configure_cycles(declarations, scripts)


func _configure_cycles(declarations: Array, scripts: Dictionary = {}) -> void:
	_cycles.clear()
	_participants.clear()
	_script_cycles = scripts.duplicate(true)
	for declaration in declarations:
		if not declaration is Dictionary:
			continue
		var cycle_name := StringName(String(declaration.get("name", "")))
		var interval := float(declaration.get("interval", 0.0))
		if cycle_name.is_empty() or not is_finite(interval) or interval <= 0.0:
			push_error("GATE++: Ignoring an invalid tick-cycle manifest entry.")
			continue
		if _cycles.has(cycle_name):
			push_error("GATE++: Duplicate runtime tick cycle '%s'." % String(cycle_name))
			_cycles.clear()
			_participants.clear()
			return
		_cycles[cycle_name] = {
			"interval": interval,
			"elapsed": 0.0,
			"total_ticks": 0,
			"paused": false
		}
		_participants[cycle_name] = {}
	_register_subtree(get_tree().root)


func _process_cycle(cycle_name: StringName, frame_delta: float) -> void:
	if not _cycles.has(cycle_name):
		return
	if bool(_cycles[cycle_name].get("paused", false)):
		return

	_cycles[cycle_name]["elapsed"] = float(_cycles[cycle_name]["elapsed"]) + frame_delta
	var interval := float(_cycles[cycle_name]["interval"])
	while _cycles.has(cycle_name) and not bool(_cycles[cycle_name].get("paused", false)):
		var elapsed := float(_cycles[cycle_name].get("elapsed", 0.0))
		if elapsed < interval:
			break
		_cycles[cycle_name]["elapsed"] = elapsed - interval
		_cycles[cycle_name]["total_ticks"] = int(_cycles[cycle_name]["total_ticks"]) + 1
		var total := int(_cycles[cycle_name]["total_ticks"])
		cycle_ticked.emit(cycle_name, total)
		_dispatch_cycle(cycle_name, interval)


func _dispatch_cycle(cycle_name: StringName, interval: float) -> void:
	var method_name := "_tick_" + String(cycle_name)
	var nodes: Array = _participants.get(cycle_name, {}).keys()
	var previous_cycle := _current_cycle_name
	_current_cycle_name = cycle_name
	for node in nodes:
		if not is_instance_valid(node) or not node.is_inside_tree() or not node.can_process():
			continue
		_drain_signal_queue(node, cycle_name)
		if node.has_method(method_name):
			node.call(method_name, interval)
	_current_cycle_name = previous_cycle


func _drain_signal_queue(node: Node, cycle_name: StringName) -> void:
	if not _signal_queues.has(node):
		return
	var instance_queues: Dictionary = _signal_queues[node]
	var queued := int(instance_queues.get(cycle_name, 0))
	if queued <= 0:
		return
	if queued == 1:
		instance_queues.erase(cycle_name)
	else:
		instance_queues[cycle_name] = queued - 1
	if instance_queues.is_empty():
		_signal_queues.erase(node)
	else:
		_signal_queues[node] = instance_queues
	var signal_method := "_on_" + String(cycle_name)
	if node.has_method(signal_method):
		node.call(signal_method)


func _register_subtree(node: Node) -> void:
	_register_node(node)
	for child in node.get_children():
		_register_subtree(child)


func _on_node_added(node: Node) -> void:
	_register_node(node)


func _on_node_removed(node: Node) -> void:
	_signal_queues.erase(node)
	for cycle_name in _participants:
		_participants[cycle_name].erase(node)


func _register_node(node: Node) -> void:
	var script := node.get_script() as Script
	while script != null:
		var script_path := script.resource_path
		var declared_cycles: Array = _script_cycles.get(script_path, [])
		for cycle_name in declared_cycles:
			var cycle_key := StringName(String(cycle_name))
			var method_name := "_tick_" + String(cycle_key)
			if _cycles.has(cycle_key) and node.has_method(method_name):
				_participants[cycle_key][node] = true
		script = script.get_base_script()
