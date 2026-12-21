extends SceneTree

const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const GateCompiler := preload("res://addons/gate/compiler/compiler.gd")
const GateProject := preload("res://addons/gate/compiler/project.gd")
const BigIntClass := preload("res://addons/gatepp/runtime/big_int.gd")

const TEST_ROOT := "user://gatepp_bigint_integration"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_remove_test_directory()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))

	var source := (
		"func calculate() -> String:\n"
		+ "\tvar a: BigInt = 100n\n"
		+ "\tvar b: BigInt = 25n\n"
		+ "\tvar result = a + b * 2\n"
		+ "\treturn result.as_string()\n"
		+ "func compare() -> bool:\n"
		+ "\tvar a: BigInt = 100n\n"
		+ "\tvar b: BigInt = 25n\n"
		+ "\treturn a > b and a != 0\n"
		+ "func mixed_order() -> String:\n"
		+ "\tvar ordinary: int = 2\n"
		+ "\tvar big: BigInt = 100n\n"
		+ "\treturn (ordinary + big).as_string()\n"
		+ "func negative() -> String:\n"
		+ "\tvar value: BigInt = 123n\n"
		+ "\treturn (-value).as_string()\n"
	)
	var source_path := TEST_ROOT.path_join("integration.gatepp")
	_write(source_path, source)

	var build_error := Builder.build_file(source_path, TEST_ROOT, false)
	if build_error != OK:
		_report("GATE++ BigInt source builds", false)
		_remove_test_directory()
		quit(1)
		return

	var gate_path := TEST_ROOT.path_join("gatepp_build/integration.gate")
	var gate_source := _read(gate_path)
	if gate_source.is_empty():
		_report("GATE++ emits intermediate GATE source", false)
		_remove_test_directory()
		quit(1)
		return

	var compiler := GateCompiler.new()
	var registry = GateProject.new().index("res://")
	var compile_result = compiler.compile(gate_source, gate_path, registry)
	if not compile_result.ok:
		_report("GATE compiles generated BigInt source", false, compile_result.error_text())
		_remove_test_directory()
		quit(1)
		return

	var script := GDScript.new()
	script.source_code = "extends RefCounted\n" + compile_result.source
	var reload_error := script.reload()
	if reload_error != OK:
		_report("generated BigInt GDScript loads", false)
		_remove_test_directory()
		quit(1)
		return

	var instance: RefCounted = script.new()
	var failures := 0
	failures += int(not _expect("arithmetic and precedence execute", String(instance.call("calculate")), "150"))
	failures += int(not _expect("comparisons and boolean operators execute", str(instance.call("compare")), "true"))
	failures += int(not _expect("mixed int and BigInt operand order executes", String(instance.call("mixed_order")), "102"))
	failures += int(not _expect("unary BigInt negation executes", String(instance.call("negative")), "-123"))

	_remove_test_directory()
	if failures == 0:
		print("GATE++ BigInt integration: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ BigInt integration: %d test(s) failed." % failures)
		quit(1)


func _write(path: String, content: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not create BigInt integration source: %s" % path)
		return
	file.store_string(content)
	file.close()


func _read(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var content := file.get_as_text()
	file.close()
	return content


func _remove_test_directory() -> void:
	var absolute_path := ProjectSettings.globalize_path(TEST_ROOT)
	if not DirAccess.dir_exists_absolute(absolute_path):
		return
	_remove_directory_contents(absolute_path)
	DirAccess.remove_absolute(absolute_path)


func _remove_directory_contents(directory: String) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		var path := directory.path_join(entry)
		if dir.current_is_dir():
			_remove_directory_contents(path)
			DirAccess.remove_absolute(path)
		else:
			DirAccess.remove_absolute(path)
		entry = dir.get_next()
	dir.list_dir_end()


func _expect(test_name: String, actual: String, expected: String) -> bool:
	if actual == expected:
		print("PASS: ", test_name)
		return true
	push_error("FAIL: %s; expected '%s', got '%s'." % [test_name, expected, actual])
	return false


func _report(test_name: String, passed: bool, detail: String = "") -> void:
	if passed:
		print("PASS: ", test_name)
	else:
		push_error("FAIL: %s%s" % [test_name, "\n" + detail if not detail.is_empty() else ""])
