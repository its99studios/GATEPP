extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const PlatformAnnotations := preload("res://addons/gatepp/compiler/platform_annotation_converter.gd")
const DoorHeaderProcessor := preload("res://addons/gatepp/compiler/door_header_processor.gd")

const TEST_ROOT := "user://gatepp_platform_annotation_tests"


func run() -> int:
	_remove_test_directory()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))

	var failures := 0
	failures += int(not _test_platform_normalization())
	failures += int(not _test_editor_target_selection())
	failures += int(not _test_all_platform_targets())
	failures += int(not _test_same_line_or())
	failures += int(not _test_stacked_last_annotation_wins())
	failures += int(not _test_adjacent_platform_functions())
	failures += int(not _test_function_filtering())
	failures += int(not _test_statement_and_block_filtering())
	failures += int(not _test_private_member_requirement())
	failures += int(not _test_local_declarations())
	failures += int(not _test_multi_contributor_isolation())
	failures += int(not _test_contributor_boundary())
	failures += int(not _test_door_header_uses_consumer_scope())
	failures += int(not _test_ignores_comments_and_strings())
	failures += int(not _test_empty_block_repair())

	_remove_test_directory()
	if failures == 0:
		print("GATE++ platform annotations: all tests passed.")
		return 0
	push_error("GATE++ platform annotations: %d test(s) failed." % failures)
	return 1


func _test_platform_normalization() -> bool:
	return _report(
		"normalizes Godot platform names",
		PlatformAnnotations.normalize_platform("Windows") == "win"
		and PlatformAnnotations.normalize_platform("macOS") == "mac"
		and PlatformAnnotations.normalize_platform("Linux") == "linux"
		and PlatformAnnotations.normalize_platform("Android") == "android"
		and PlatformAnnotations.normalize_platform("iOS") == "ios"
	)


func _test_editor_target_selection() -> bool:
	return _report(
		"resolves the editor target platform setting",
		PlatformAnnotations.editor_target_platform(0) == PlatformAnnotations.host_platform()
		and PlatformAnnotations.editor_target_platform(1) == "win"
		and PlatformAnnotations.editor_target_platform(2) == "mac"
		and PlatformAnnotations.editor_target_platform(3) == "linux"
		and PlatformAnnotations.editor_target_platform(4) == "android"
		and PlatformAnnotations.editor_target_platform(5) == "ios"
	)


func _test_all_platform_targets() -> bool:
	var passed := true
	for platform in PlatformAnnotations.PLATFORMS:
		var source := "@%s\nprivate func %s_only():\n\tpass" % [platform, platform]
		for target in PlatformAnnotations.PLATFORMS:
			var result := PlatformAnnotations.convert(source, target)
			var included := String(result.get("output", "")).contains(platform + "_only")
			passed = passed and bool(result.get("success", false)) and included == (platform == target)
	return _report("filters Windows, macOS, Linux, Android, and iOS targets independently", passed)


func _test_same_line_or() -> bool:
	var source := "@win @mac\nprivate func desktop_only() -> void:\n\tpass"
	var windows := PlatformAnnotations.convert(source, "win")
	var macos := PlatformAnnotations.convert(source, "mac")
	var linux := PlatformAnnotations.convert(source, "linux")
	var inline_source := "@win @mac private func inline_desktop() -> void:\n\tpass"
	var inline_windows := PlatformAnnotations.convert(inline_source, "win")
	var inline_macos := PlatformAnnotations.convert(inline_source, "mac")
	var inline_linux := PlatformAnnotations.convert(inline_source, "linux")
	return _report(
		"uses OR logic for same-line platform annotations",
		bool(windows.get("success", false))
		and bool(macos.get("success", false))
		and bool(linux.get("success", false))
		and String(windows.get("output", "")).contains("desktop_only")
		and String(macos.get("output", "")).contains("desktop_only")
		and not String(linux.get("output", "")).contains("desktop_only")
		and not String(windows.get("output", "")).contains("@win")
		and String(inline_windows.get("output", "")).contains("inline_desktop")
		and String(inline_macos.get("output", "")).contains("inline_desktop")
		and not String(inline_linux.get("output", "")).contains("inline_desktop")
	)


func _test_stacked_last_annotation_wins() -> bool:
	var source := "@win\n@linux\nprivate func linux_only() -> void:\n\tpass"
	var windows := PlatformAnnotations.convert(source, "win")
	var linux := PlatformAnnotations.convert(source, "linux")
	return _report(
		"uses only the last stacked platform annotation",
		bool(windows.get("success", false))
		and bool(linux.get("success", false))
		and not String(windows.get("output", "")).contains("linux_only")
		and String(linux.get("output", "")).contains("linux_only")
	)


func _test_adjacent_platform_functions() -> bool:
	var source := (
		"@win\n" +
		"private func selected_platform_name() -> String:\n" +
		"\treturn \"Windows\"\n" +
		"\n\n\n" +
		"@mac\n" +
		"private func selected_platform_name() -> String:\n" +
		"\treturn \"macOS\"\n" +
		"\n\n\n" +
		"@linux\n" +
		"private func selected_platform_name() -> String:\n" +
		"\treturn \"Linux\"\n" +
		"\n\n\n" +
		"@android\n" +
		"private func selected_platform_name() -> String:\n" +
		"\treturn \"Android\"\n" +
		"\n\n\n" +
		"@ios\n" +
		"private func selected_platform_name() -> String:\n" +
		"\treturn \"iOS\""
	)
	var passed := true
	for platform in PlatformAnnotations.PLATFORMS:
		var result := PlatformAnnotations.convert(source, platform)
		var output := String(result.get("output", ""))
		var expected: String = String({
			"win": "Windows",
			"mac": "macOS",
			"linux": "Linux",
			"android": "Android",
			"ios": "iOS"
		}[platform])
		var count := 0
		for value in ["Windows", "macOS", "Linux", "Android", "iOS"]:
			if output.contains('return "%s"' % value):
				count += 1
		passed = passed and bool(result.get("success", false))
		passed = passed and count == 1 and output.contains('return "%s"' % expected)
	return _report(
		"filters five adjacent platform-specific overloads with blank-line separation",
		passed
	)


func _test_function_filtering() -> bool:
	var source := (
		"@win\n"+
		"private func windows_only() -> void:\n"+
		"\tprint(\"windows\")\n"+
		"\n"+
		"private func shared() -> void:\n"+
		"\tpass"
	)
	var linux := PlatformAnnotations.convert(source, "linux")
	var curly_source := (
		"@win\n"+
		"priv void func curly_windows_only() {\n"+
		"\tprint(\"windows curly body\")\n"+
		"}\n"+
		"private func shared() -> void:\n"+
		"\tpass"
	)
	var curly_linux := PlatformAnnotations.convert(curly_source, "linux")
	var tick_source := (
		"@win\n"+
		"@tick_cycle(0.1, \"fast\")\n"+
		"priv tick fast_cycle(delta):\n"+
		"\tpass"
	)
	var tick_result := PlatformAnnotations.convert(tick_source, "win")
	var nonmatching_tick_result := PlatformAnnotations.convert(tick_source, "linux")
	return _report(
		"removes a nonmatching function and its complete body",
		bool(linux.get("success", false))
		and not String(linux.get("output", "")).contains("windows_only")
		and not String(linux.get("output", "")).contains("windows")
		and String(linux.get("output", "")).contains("shared")
		and bool(curly_linux.get("success", false))
		and not String(curly_linux.get("output", "")).contains("curly_windows_only")
		and not String(curly_linux.get("output", "")).contains("windows curly body")
		and String(curly_linux.get("output", "")).contains("shared")
		and bool(tick_result.get("success", false))
		and String(tick_result.get("output", "")).contains("@tick_cycle")
		and String(tick_result.get("output", "")).contains("fast_cycle")
		and bool(nonmatching_tick_result.get("success", false))
		and not String(nonmatching_tick_result.get("output", "")).contains("@tick_cycle")
		and not String(nonmatching_tick_result.get("output", "")).contains("fast_cycle")
	)


func _test_statement_and_block_filtering() -> bool:
	var statement_source := (
		"private func configure() -> void:\n" +
		"\t@win\n" +
		"\tprint(\"windows statement\")\n" +
		"\tprint(\"shared statement\")"
	)
	var statement_result := PlatformAnnotations.convert(statement_source, "linux")

	var block_source := (
		"private func configure() -> void:\n" +
		"\t@win\n" +
		"\tif enabled:\n" +
		"\t\tprint(\"windows branch\")\n" +
		"\telse:\n" +
		"\t\tprint(\"other branch\")\n" +
		"\tprint(\"shared statement\")"
	)
	var block_result := PlatformAnnotations.convert(block_source, "linux")

	var match_source := (
		"private func match_example(value: int) -> void:\n" +
		"\tmatch value:\n" +
		"\t\t@win\n" +
		"\t\t1:\n" +
		"\t\t\tprint(\"windows match branch\")\n" +
		"\t\t2:\n" +
		"\t\t\tprint(\"shared match branch\")"
	)
	var match_result := PlatformAnnotations.convert(match_source, "linux")
	return _report(
		"filters individual statements, control-flow blocks, and match cases",
		bool(statement_result.get("success", false))
		and not String(statement_result.get("output", "")).contains("windows statement")
		and String(statement_result.get("output", "")).contains("shared statement")
		and bool(block_result.get("success", false))
		and not String(block_result.get("output", "")).contains("windows branch")
		and not String(block_result.get("output", "")).contains("other branch")
		and String(block_result.get("output", "")).contains("shared statement")
		and bool(match_result.get("success", false))
		and not String(match_result.get("output", "")).contains("windows match branch")
		and String(match_result.get("output", "")).contains("shared match branch")
	)


func _test_private_member_requirement() -> bool:
	var public_source := "@win\nfunc visible_method() -> void:\n\tpass"
	var private_source := "@win\nprivate func hidden_method() -> void:\n\tpass"
	var return_type_public_source := "@win\npub void func visible_action():\n\tpass"
	var return_type_private_source := "@win\npriv void func hidden_action():\n\tpass"
	var public_result := PlatformAnnotations.convert(public_source, "win")
	var private_result := PlatformAnnotations.convert(private_source, "win")
	var return_type_public_result := PlatformAnnotations.convert(return_type_public_source, "win")
	var return_type_private_result := PlatformAnnotations.convert(return_type_private_source, "win")
	var export_shorthand_result := PlatformAnnotations.convert(
		"@win\npriv @export health: int = 100",
		"win"
	)
	var explicit_export_result := PlatformAnnotations.convert(
		"@win\n@export\npriv var health: int = 100",
		"win"
	)
	var alias_result := PlatformAnnotations.convert(
		"@win\n\"ignore-demo\" aka WindowsAlias",
		"win"
	)
	return _report(
		"requires private members and supports explicit private export declarations",
		not bool(public_result.get("success", true))
		and String(public_result.get("message", "")).contains("must be private")
		and bool(private_result.get("success", false))
		and not bool(return_type_public_result.get("success", true))
		and bool(return_type_private_result.get("success", false))
		and not bool(export_shorthand_result.get("success", true))
		and String(export_shorthand_result.get("message", "")).contains("own line")
		and bool(explicit_export_result.get("success", false))
		and bool(alias_result.get("success", false))
	)


func _test_local_declarations() -> bool:
	var source := (
		"private func configure() -> void:\n" +
		"\t@win\n" +
		"\tvar local_value: int = 1"
	)
	var result := PlatformAnnotations.convert(source, "win")
	return _report(
		"allows platform-specific local declarations inside functions",
		bool(result.get("success", false))
		and String(result.get("output", "")).contains("local_value")
	)


func _test_multi_contributor_isolation() -> bool:
	var source_lines := PackedStringArray([
		"@win",
		"private func windows_only() -> void:",
		"\tpass",
		"",
		"@linux",
		"private func linux_only() -> void:",
		"\tpass"
	])
	var origins: Array = [
		{"source": "res://primary.gatepp", "line": 1, "scope": "res://primary.gatepp"},
		{"source": "res://primary.gatepp", "line": 2, "scope": "res://primary.gatepp"},
		{"source": "res://primary.gatepp", "line": 3, "scope": "res://primary.gatepp"},
		null,
		{"source": "res://secondary.gatepp", "line": 1, "scope": "res://secondary.gatepp"},
		{"source": "res://secondary.gatepp", "line": 2, "scope": "res://secondary.gatepp"},
		{"source": "res://secondary.gatepp", "line": 3, "scope": "res://secondary.gatepp"}
	]
	var result := PlatformAnnotations.convert("\n".join(source_lines), "linux", origins)
	var output := String(result.get("output", ""))
	return _report(
		"evaluates platform annotations independently for each @multi contributor",
		bool(result.get("success", false))
		and not output.contains("windows_only")
		and output.contains("linux_only")
		and result.get("line_origins", []).size() == source_lines.size()
	)


func _test_contributor_boundary() -> bool:
	var source := "@win\nprivate func secondary() -> void:\n\tpass"
	var origins: Array = [
		{"source": "res://primary.gatepp", "line": 1, "scope": "res://primary.gatepp"},
		{"source": "res://secondary.gatepp", "line": 1, "scope": "res://secondary.gatepp"},
		{"source": "res://secondary.gatepp", "line": 2, "scope": "res://secondary.gatepp"}
	]
	var result := PlatformAnnotations.convert(source, "win", origins)
	return _report(
		"prevents a platform annotation from leaking into another @multi contributor",
		not bool(result.get("success", true))
		and String(result.get("message", "")).contains("same @multi contributor")
	)


func _test_door_header_uses_consumer_scope() -> bool:
	var header_path := TEST_ROOT.path_join("platform_header.door")
	var consumer_path := TEST_ROOT.path_join("consumer.gatepp")
	_write(
		"platform_header.door",
		"@win\nprivate func header_only() -> void:\n\tpass"
	)
	var expanded := DoorHeaderProcessor.expand(
		"include \"platform_header.door\"",
		consumer_path
	)
	var origins: Array = expanded.get("line_origins", [])
	var origin_scope := ""
	if not origins.is_empty() and origins[0] is Dictionary:
		origin_scope = String(origins[0].get("scope", ""))
	var windows := PlatformAnnotations.convert(
		String(expanded.get("output", "")),
		"win",
		origins
	)
	var linux := PlatformAnnotations.convert(
		String(expanded.get("output", "")),
		"linux",
		origins
	)
	return _report(
		"applies the consuming script's platform context to Door Header code",
		bool(expanded.get("success", false))
		and origin_scope == consumer_path
		and bool(windows.get("success", false))
		and String(windows.get("output", "")).contains("header_only")
		and bool(linux.get("success", false))
		and not String(linux.get("output", "")).contains("header_only")
	)


func _test_ignores_comments_and_strings() -> bool:
	var source := (
		"var text := \"\"\"\n" +
		"@win\n" +
		"\"\"\"\n" +
		"# @linux\n" +
		"private var shared_value: int = 1"
	)
	var result := PlatformAnnotations.convert(source, "ios")
	return _report(
		"does not interpret platform annotation text inside comments or multiline strings",
		bool(result.get("success", false))
		and String(result.get("output", "")) == source
	)


func _test_empty_block_repair() -> bool:
	var source := (
		"private func configure() -> void:\n" +
		"\t@win\n" +
		"\tprint(\"only statement\")"
	)
	var filtered := PlatformAnnotations.convert(source, "linux")
	var repaired := PlatformAnnotations.ensure_block_bodies(String(filtered.get("output", "")))
	return _report(
		"inserts pass when platform filtering empties a function body",
		bool(filtered.get("success", false))
		and String(repaired.get("output", "")).contains("\tpass")
	)


func _write(relative_path: String, content: String) -> void:
	var path := TEST_ROOT.path_join(relative_path)
	var directory_error := DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(path.get_base_dir())
	)
	if directory_error != OK:
		push_error("Could not create test directory: %s" % path.get_base_dir())
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write test file: %s" % path)
		return
	file.store_string(content)
	file.close()


func _remove_test_directory() -> void:
	var absolute := ProjectSettings.globalize_path(TEST_ROOT)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	_remove_directory_contents(absolute)
	DirAccess.remove_absolute(absolute)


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


func _report(test_name: String, success: bool) -> bool:
	if success:
		print("PASS: ", test_name)
	else:
		push_error("FAIL: %s" % test_name)
	return success
