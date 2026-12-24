extends SceneTree

const TransferService := preload("res://addons/gatepp/editor/project_transfer_service.gd")
const ROOT := "res://tests/transfer_fixtures"

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_remove_directory(ROOT)
	_remove_directory(LEGACY_BUILD_FIXTURES)
	_create_directory(ROOT)
	_write("player.gd", "extends Node\n\nfunc value():\n\treturn \"gd\"\n")
	_write("player.gd.uid", "uid://player")
	_write("legacy.gate", "extends Node\nfunc value():\n\treturn \"gate\"\n")
	_write("nested/enemy.gd", "extends Node\n")
	_write("excluded/skip.gd", "extends Node\n")
	_write("skip.gd", "extends Node\n")
	_write("gatepp_build/generated.gd", "extends Node\n")
	_write("already.gd", "extends Node\n")
	_write("already.gatepp", "do not overwrite")
	_write("collision.gd", "extends Node\n")
	_write("collision.gate", "extends Node\n")

	var service := TransferService.new()
	var result: Dictionary = service.convert_project(
		ROOT,
		PackedStringArray(["excluded/", "skip.gd"])
	)

	_expect(bool(result.get("success", false)), "reports success when all eligible renames succeed")
	_expect(FileAccess.file_exists(ROOT + "/player.gatepp"), "renames GDScript files to .gatepp")
	_expect(not FileAccess.file_exists(ROOT + "/player.gd"), "removes the original GDScript path")
	_expect(FileAccess.get_file_as_string(ROOT + "/player.gatepp") == "extends Node\n\nfunc value():\n\treturn \"gd\"\n", "preserves source contents while renaming")
	_expect(FileAccess.file_exists(ROOT + "/player.gatepp.uid"), "renames UID sidecars with their source files")
	_expect(not FileAccess.file_exists(ROOT + "/player.gd.uid"), "removes the original UID sidecar path")
	_expect(FileAccess.file_exists(ROOT + "/legacy.gatepp") and not FileAccess.file_exists(ROOT + "/legacy.gate"), "renames GATE files to .gatepp")
	_expect(FileAccess.file_exists(ROOT + "/nested/enemy.gatepp"), "preserves nested directory structure")
	_expect(not FileAccess.file_exists(ROOT + "/excluded/skip.gatepp") and FileAccess.file_exists(ROOT + "/excluded/skip.gd"), "excludes configured folders")
	_expect(not FileAccess.file_exists(ROOT + "/skip.gatepp") and FileAccess.file_exists(ROOT + "/skip.gd"), "excludes configured files")
	_expect(not FileAccess.file_exists(ROOT + "/gatepp_build/generated.gatepp"), "automatically excludes gatepp_build")
	_expect(FileAccess.get_file_as_string(ROOT + "/already.gatepp") == "do not overwrite" and FileAccess.file_exists(ROOT + "/already.gd"), "does not overwrite existing GATE++ files")
	_expect(not FileAccess.file_exists(ROOT + "/collision.gatepp") and FileAccess.file_exists(ROOT + "/collision.gd") and FileAccess.file_exists(ROOT + "/collision.gate"), "skips ambiguous source pairs without renaming either")
	_expect(PackedStringArray(result.get("existing", [])).size() == 1, "reports existing destination files")
	_expect(PackedStringArray(result.get("conflicts", [])).size() == 2, "reports duplicate destination conflicts")
	_expect(PackedStringArray(result.get("renamed", [])).size() == 3, "reports successfully renamed files")

	_remove_directory(ROOT)
	if _failures == 0:
		print("GATE++ project transfer service: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ project transfer service: %d test(s) failed." % _failures)
		quit(1)


func _write(relative_path: String, content: String) -> void:
	var path := ROOT.path_join(relative_path)
	_create_directory(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_expect(false, "creates fixture " + relative_path)
		return
	file.store_string(content)
	file.close()


func _create_directory(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))


func _remove_directory(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	for file_name in directory.get_files():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path.path_join(file_name)))
	for directory_name in directory.get_directories():
		_remove_directory(path.path_join(directory_name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		_failures += 1
		push_error("FAIL: " + description)
