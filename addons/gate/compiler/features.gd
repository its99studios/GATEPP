@tool
class_name GateFeatures
extends RefCounted

## Every GATE flag, in one table. Project Settings registration, the value the
## compiler reads, and the build-cache key all come from this - a new flag is one
## row here plus the code that checks it.

const GROUP_FEATURES := "gate/features"
const GROUP_EXPERIMENTS := "gate/experiments"

const ROWS := [
	{"id": "shorthand_types", "group": GROUP_FEATURES, "default": true},
	{"id": "type_names_as_values", "group": GROUP_FEATURES, "default": false},
	{"id": "type_first", "group": GROUP_FEATURES, "default": true},
	{"id": "multidim_arrays", "group": GROUP_FEATURES, "default": false},
	{"id": "pipe_operator", "group": GROUP_EXPERIMENTS, "default": false},
]

## Settings that are not compiler flags: they change how the plugin behaves, not
## what it emits, so they are registered here beside the flags and stay out of
## cache_key(). Turning the language server on must not rebuild the project.
const PLUGIN_ROWS := [
	{"key": "gate/lsp/enabled", "default": false, "type": TYPE_BOOL, "basic": true},
	{"key": "gate/lsp/port", "default": 6100, "type": TYPE_INT, "basic": false},
]


static func _row(id: String) -> Dictionary:
	for row in ROWS:
		if row["id"] == id:
			return row
	return {}


static func _plugin_row(key: String) -> Dictionary:
	for row in PLUGIN_ROWS:
		if row["key"] == key:
			return row
	return {}


## The value a plugin setting falls back to when the project does not carry it.
static func plugin_default(key: String) -> Variant:
	return _plugin_row(key).get("default", null)


## The live value of a plugin setting. Read fresh, unlike a flag: nothing about a
## compile depends on it, and the server has to notice the setting being switched
## off while the editor is running.
static func plugin_setting(key: String) -> Variant:
	var row: Dictionary = _plugin_row(key)
	if row.is_empty():
		return null
	return ProjectSettings.get_setting(key, row["default"])


static func setting_path(id: String) -> String:
	var row: Dictionary = _row(id)
	return "%s/%s" % [row["group"], id] if not row.is_empty() else ""


static func default_of(id: String) -> bool:
	return bool(_row(id).get("default", false))


## A default is never written to project.godot: set_initial_value only tells Godot
## what "unchanged" means, and this never calls ProjectSettings.save() itself.
static func register_settings() -> void:
	for row in ROWS:
		var key: String = setting_path(row["id"])
		if not ProjectSettings.has_setting(key):
			ProjectSettings.set_setting(key, row["default"])
		ProjectSettings.set_initial_value(key, row["default"])
		ProjectSettings.add_property_info({"name": key, "type": TYPE_BOOL})
		ProjectSettings.set_as_basic(key, row["group"] == GROUP_FEATURES)
	for row in PLUGIN_ROWS:
		var plugin_key: String = row["key"]
		if not ProjectSettings.has_setting(plugin_key):
			ProjectSettings.set_setting(plugin_key, row["default"])
		ProjectSettings.set_initial_value(plugin_key, row["default"])
		ProjectSettings.add_property_info({"name": plugin_key, "type": row["type"]})
		ProjectSettings.set_as_basic(plugin_key, row["basic"])


static var _current: Dictionary = {}


## Read once, at the start of a compile, so parsing, checking and emitting one
## file always agree, whatever else touches Project Settings in between.
## GATE++ defaults apply only to generated .gate files. A value explicitly saved
## in project.godot, or changed at runtime from GATE's own default, wins.
static func overrides_for_path(path: String, project_config: ConfigFile = null) -> Dictionary:
	var normalized: String = "/" + path.trim_prefix("res://").trim_prefix("/")
	if not normalized.contains("/gatepp_build/"):
		return {}
	var config: ConfigFile = project_config
	if config == null:
		config = ConfigFile.new()
		config.load("res://project.godot")
	var has_project_config: bool = true
	var overrides: Dictionary = {}
	for row in ROWS:
		if row["group"] != GROUP_FEATURES:
			continue
		var id: String = String(row["id"])
		var key: String = setting_path(id)
		var explicitly_saved: bool = has_project_config and config.has_section_key("gate", "features/" + id)
		var live_value: bool = bool(ProjectSettings.get_setting(key, row["default"]))
		var changed_at_runtime: bool = live_value != bool(row["default"])
		if not explicitly_saved and not changed_at_runtime:
			overrides[id] = true
	return overrides


## Read once, at the start of a compile, so parsing, checking and emitting this
## file always agree, whatever else touches Project Settings in between.
static func snapshot(overrides: Dictionary = {}) -> void:
	_current = {}
	for row in ROWS:
		var id: String = String(row["id"])
		var key: String = setting_path(id)
		_current[id] = bool(overrides[id]) if overrides.has(id) else bool(ProjectSettings.get_setting(key, row["default"]))


static func enabled(id: String) -> bool:
	if _current.has(id):
		return bool(_current[id])
	return default_of(id)


## `id=1,id=2,...` in table order, read fresh: the build-cache key. Any flag
## flipping changes this string, so it invalidates every file's cache entry the
## same way a registry change does.
static func cache_key() -> String:
	return _cache_key_with(overrides_for_path(""))

## Per-source cache key: generated GATE++ outputs and ordinary GATE sources
## can coexist without sharing compiler feature state.
static func cache_key_for_path(path: String) -> String:
	return _cache_key_with(overrides_for_path(path))


static func _cache_key_with(overrides: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for row in ROWS:
		var id: String = String(row["id"])
		var key: String = setting_path(id)
		var v: bool = bool(overrides[id]) if overrides.has(id) else bool(ProjectSettings.get_setting(key, row["default"]))
		parts.append("%s=%s" % [id, "1" if v else "0"])
	return ",".join(parts)
