extends SceneTree

const Loader := preload("res://addons/gatepp/runtime/resource_loader.gd")
const Registry := preload("res://addons/gatepp/runtime/registry.gd")
const Builder := preload("res://addons/gatepp/compiler/builder.gd")

const SOURCE_PATH := "res://tests/loader_cache_fixture.gatepp"
const GENERATED_SOURCE := """extends RefCounted

func get_test_value() -> String:
	return "cache diagnostic"
"""

var _loader: GATEPPResourceLoader
var _generated_script_path := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_loader = Loader.new()
	_generated_script_path = Builder.get_output_path(SOURCE_PATH, "res://").get_basename() + ".gd"
	_create_fixtures()

	var args := OS.get_cmdline_user_args()
	var mode := args[0] if not args.is_empty() else ""
	if mode not in ["direct", "custom"]:
		push_error("Pass either 'direct' or 'custom' as the test argument.")
		_cleanup()
		quit(2)
		return

	Registry.set_active(true)
	var load_path := _generated_script_path if mode == "direct" else SOURCE_PATH
	print("CACHE DIAGNOSTIC MODE: ", mode)
	print("Loading: ", load_path)

	var script := ResourceLoader.load(
		load_path,
		"GDScript",
		ResourceLoader.CACHE_MODE_IGNORE
	) as GDScript

	print("Loaded script: ", script)
	if script != null:
		print("Loaded resource path: ", script.resource_path)
		print("Loaded reference count: ", script.get_reference_count())
		var instance: Variant = script.new()
		print("Instance result: ", instance.get_test_value())
		instance = null
	script = null

	print("Generated path cached after release: ", ResourceLoader.has_cached(_generated_script_path))
	var cached := ResourceLoader.get_cached_ref(_generated_script_path)
	if cached != null:
		print("Cached resource path: ", cached.resource_path)
		print("Cached reference count: ", cached.get_reference_count())
	cached = null

	_cleanup()
	quit(0)


func _create_fixtures() -> void:
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(_generated_script_path.get_base_dir())
	)
	var source_file := FileAccess.open(SOURCE_PATH, FileAccess.WRITE)
	if source_file != null:
		source_file.store_string("func cache_test() {}\\n")
		source_file.close()
	var generated_file := FileAccess.open(_generated_script_path, FileAccess.WRITE)
	if generated_file != null:
		generated_file.store_string(GENERATED_SOURCE)
		generated_file.close()


func _cleanup() -> void:
	Registry.set_active(false)
	for path in [SOURCE_PATH, _generated_script_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_loader = null
