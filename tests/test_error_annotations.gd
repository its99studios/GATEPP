extends SceneTree

const Manager := preload("res://addons/gatepp/runtime/error_annotations.gd")

const FIXTURE_DIR := "res://tests/error_annotation_fixtures"
const PRIMARY_PATH := FIXTURE_DIR + "/runtime_annotation_primary.gatepp"
const SECONDARY_PATH := FIXTURE_DIR + "/runtime_annotation_secondary.gatepp"
const GATE_PATH := FIXTURE_DIR + "/gatepp_build/runtime_annotation_primary.gate"
const GD_PATH := FIXTURE_DIR + "/gatepp_build/runtime_annotation_primary.gd"

var _manager: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_make_directory(FIXTURE_DIR)
	_make_directory(FIXTURE_DIR + "/gatepp_build")
	_create_fixtures()

	var resolved := Manager.resolve_annotation(GD_PATH, 5)
	var mapping_passed := resolved == "Player initialization is incomplete."
	_report("resolves a generated GDScript location through both source maps", mapping_passed)

	var original_gd := _read(GD_PATH)
	_write(GD_PATH, original_gd + "\n# changed after compilation")
	var stale_map_rejected := Manager.resolve_annotation(GD_PATH, 5).is_empty()
	_write(GD_PATH, original_gd)
	_report("rejects stale generated-script maps", stale_map_rejected)

	for source_path in [PRIMARY_PATH, SECONDARY_PATH, GATE_PATH]:
		if FileAccess.file_exists(source_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(source_path))
	var source_free_resolution := Manager.resolve_annotation(GD_PATH, 5)
	var source_free_passed := source_free_resolution == "Player initialization is incomplete."
	_report("resolves annotations without shipping .gatepp or .gate source files", source_free_passed)

	_manager = Manager.new()
	root.add_child(_manager)
	var script := load(GD_PATH) as GDScript
	var runtime_passed := false
	if script != null:
		var instance: Object = script.new()
		instance.call("initialize_player")
		for _frame in 3:
			await process_frame
		runtime_passed = String(_manager.get("_last_note")) == "Player initialization is incomplete."
	_report("prints the annotation beside a captured runtime error", runtime_passed)

	_manager.queue_free()
	await process_frame
	_remove_fixtures()

	if mapping_passed and stale_map_rejected and source_free_passed and runtime_passed:
		print("GATE++ error annotations: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ error annotations: one or more tests failed.")
		quit(1)


func _create_fixtures() -> void:
	var primary_text := "\n".join([
		"class_name RuntimeAnnotationFixture",
		"extends RefCounted",
		"@multi"
	])
	var secondary_text := "\n".join([
		"class_name RuntimeAnnotationFixture",
		"### Player initialization is incomplete.",
		"func initialize_player() -> void:",
		"\tvar values: Array = []",
		"\tvar value: Variant = values[1]"
	])
	var gate_text := "\n".join([
		"class_name RuntimeAnnotationFixture",
		"extends RefCounted",
		"### Player initialization is incomplete.",
		"func initialize_player() -> void:",
		"\tvar values: Array = []",
		"\tvar value: Variant = values[1]"
	])
	var gd_text := "\n".join([
		"extends RefCounted",
		"",
		"func initialize_player() -> void:",
		"\tvar values: Array = []",
		"\tvar value: Variant = values[1]"
	])

	_write(PRIMARY_PATH, primary_text)
	_write(SECONDARY_PATH, secondary_text)
	_write(GATE_PATH, gate_text)
	_write(GD_PATH, gd_text)

	var gate_lines: Array = [
		{"source": PRIMARY_PATH, "line": 1},
		{"source": PRIMARY_PATH, "line": 2},
		{"source": SECONDARY_PATH, "line": 2},
		{"source": SECONDARY_PATH, "line": 3},
		{"source": SECONDARY_PATH, "line": 4},
		{"source": SECONDARY_PATH, "line": 5}
	]
	_write_json(GATE_PATH + ".map", {
		"version": 1,
		"source": PRIMARY_PATH,
		"generated": GATE_PATH,
		"source_sha256": (primary_text + "\n\n" + secondary_text).sha256_text(),
		"generated_sha256": gate_text.sha256_text(),
		"sources": [
			{"path": PRIMARY_PATH, "sha256": primary_text.sha256_text()},
			{"path": SECONDARY_PATH, "sha256": secondary_text.sha256_text()}
		],
		"lines": gate_lines,
		"annotations": [
			{
				"source": SECONDARY_PATH,
				"start_line": 3,
				"end_line": 5,
				"message": "Player initialization is incomplete."
			}
		]
	})
	_write_json(GD_PATH + ".map", {
		"version": 1,
		"source": GATE_PATH,
		"generated": GD_PATH,
		"source_sha256": gate_text.sha256_text(),
		"gd_sha256": gd_text.sha256_text(),
		"lines": [0, 0, 4, 5, 6]
	})


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write error-annotation fixture: " + path)
		return
	file.store_string(content)
	file.close()


func _write_json(path: String, value: Dictionary) -> void:
	_write(path, JSON.stringify(value, "\t"))


func _read(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var content := file.get_as_text()
	file.close()
	return content


func _make_directory(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))


func _remove_fixtures() -> void:
	for path in [
		GD_PATH + ".map",
		GD_PATH + ".uid",
		GD_PATH,
		GATE_PATH + ".map",
		GATE_PATH + ".uid",
		GATE_PATH,
		PRIMARY_PATH + ".uid",
		PRIMARY_PATH,
		SECONDARY_PATH + ".uid",
		SECONDARY_PATH
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_remove_directory(FIXTURE_DIR + "/gatepp_build")
	_remove_directory(FIXTURE_DIR)


func _remove_directory(path: String) -> void:
	var absolute_path := ProjectSettings.globalize_path(path)
	if DirAccess.dir_exists_absolute(absolute_path):
		DirAccess.remove_absolute(absolute_path)


func _report(test_name: String, passed: bool) -> void:
	if passed:
		print("PASS: ", test_name)
	else:
		push_error("FAIL: " + test_name)
