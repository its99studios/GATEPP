extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	var suite_paths := OS.get_cmdline_user_args()
	if suite_paths.is_empty():
		push_error("GATE++ test worker: no suite paths were provided.")
		quit(2)
		return

	for suite_path in suite_paths:
		var resource_path := "res://tests/" + suite_path
		print("\n=== START ", suite_path, " ===")
		var suite_script: Script = load(resource_path)
		if suite_script == null:
			push_error("GATE++ test worker: could not load %s." % resource_path)
			failures += 1
			break

		var suite_constants := suite_script.get_script_constant_map()
		var suite_mode := String(suite_constants.get("GATEPP_TEST_MODE", "isolated"))
		if suite_mode not in ["parallel", "isolated"]:
			push_error("GATE++ test worker: %s has an invalid GATEPP_TEST_MODE." % suite_path)
			failures += 1
			break
		if not bool(suite_constants.get("GATEPP_REUSE_ENGINE", false)):
			push_error("GATE++ test worker: %s does not opt into engine reuse." % suite_path)
			failures += 1
			break

		var suite: Variant = suite_script.new()
		if not suite is RefCounted or not suite.has_method("run"):
			push_error("GATE++ test worker: %s does not implement run()." % suite_path)
			failures += 1
			break

		var status := int(suite.run())
		print("=== ", ("PASS " if status == 0 else "FAIL "), suite_path, " (", status, ") ===")
		suite = null
		if status != 0:
			failures += 1
			break

	quit(1 if failures > 0 else 0)
