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
	Registry.set_active(false)
	var accepts_script := _loader._handles_type(&"Script")
	var accepts_gatepp := _loader._recognize_path("res://tests/loader_fixture.gatepp", &"Script")
	var rejects_other := not _loader._recognize_path("res://tests/loader_fixture.txt", &"Script")
	var output_path := Builder.get_output_path(
		"res://tests/loader_fixture.gatepp",
		"res://"
	)
	var passed := accepts_script and accepts_gatepp and rejects_other and not output_path.is_empty()
	print("Loader remains available before GATE++ editor activation: ", accepts_gatepp)
	print("Loader rejects unrelated extensions: ", rejects_other)
	print("Builder output path: ", output_path)
	_loader = null
	print("Loader released: ", _loader == null)
	if not passed:
		push_error("Combined dependency diagnostic failed.")
		quit(1)
		return
	print("Combined dependency diagnostic passed.")
	quit(0)
