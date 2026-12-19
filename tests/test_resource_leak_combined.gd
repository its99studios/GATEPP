extends SceneTree

const Loader := preload("res://addons/gatepp/runtime/resource_loader.gd")
const Registry := preload("res://addons/gatepp/runtime/registry.gd")
const Builder := preload("res://addons/gatepp/compiler/builder.gd")

var _loader: GATEPPResourceLoader


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_loader = Loader.new()
	print("Loader instance: ", _loader)
	print("Registry active: ", Registry.is_active())
	print("Builder output path: ", Builder.get_output_path(
		"res://tests/loader_fixture.gatepp",
		"res://"
	))
	Registry.set_active(false)
	_loader = null
	print("Loader released: ", _loader == null)
	print("Combined dependency diagnostic passed.")
	quit(0)
