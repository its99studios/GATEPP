extends SceneTree

const GATEPP_TEST_MODE := "isolated"

const Builder := preload("res://addons/gatepp/compiler/builder.gd")

const TEST_ROOT := "user://gatepp_builder_tests"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_remove_test_directory()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))

	var failures := 0

	failures += int(not _test_file_discovery())
	failures += int(not _test_ignore_file())
	failures += int(not _test_ignore_annotation_build())
	failures += int(not _test_ignore_empty_function_body())
	failures += int(not _test_ignore_annotation_multi_scope())
	failures += int(not _test_output_path())
	failures += int(not _test_source_has_no_uid_sidecar())
	failures += int(not _test_single_file_build())
	failures += int(not _test_versioning_build())
	failures += int(not _test_door_header_build())
	failures += int(not _test_source_map_plain_lines())
	failures += int(not _test_source_map_autoinit_helpers())
	failures += int(not _test_source_map_multi_contributors())
	failures += int(not _test_source_map_generated_helpers())
	failures += int(not _test_return_type_first_build())
	failures += int(not _test_parameter_type_grouping_build())
	failures += int(not _test_inferred_variable_build())
	failures += int(not _test_vector_shorthand_build())
	failures += int(not _test_vector_n_build())
	failures += int(not _test_typed_bigint_literal_build())
	failures += int(not _test_bigint_arithmetic_build())
	failures += int(not _test_bigint_comparison_build())
	failures += int(not _test_rejects_bigint_int_literal_mismatch())
	failures += int(not _test_access_modifier_build())
	failures += int(not _test_autoinit_build())
	failures += int(not _test_export_stats_build())
	failures += int(not _test_nested_output())
	failures += int(not _test_failed_build())
	failures += int(not _test_build_all())
	failures += int(not _test_incremental_build())
	failures += int(not _test_force_rebuild())
	failures += int(not _test_deleted_source_cleanup())
	failures += int(not _test_multi_class_build())
	failures += int(not _test_multi_incremental_rebuild())
	failures += int(not _test_multi_invalid_secondary_inheritance())
	failures += int(not _test_multi_deleted_contributor())
	failures += int(not _test_platform_annotation_build_and_cache())

	_remove_test_directory()

	if failures == 0:
		print("GATE++ builder: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ builder: %d test(s) failed." % failures)
		quit(1)


func _test_platform_annotation_build_and_cache() -> bool:
	var platform_root := TEST_ROOT.path_join("platforms")
	var source_path := platform_root.path_join("platform.gatepp")
	_write(
		"platforms/platform.gatepp",
		"extends RefCounted\n@win\npriv void func windows_only() {\n\tpass\n}\n@win\npriv let windows_health = 100\n@linux\npriv void func linux_only() {\n\tpass\n}\n@linux\npriv let linux_health = 100"
	)

	var windows_result := Builder.build_all(platform_root, false, "win")
	var windows_built: PackedStringArray = windows_result.get("built", PackedStringArray())
	var windows_output_path := platform_root.path_join("gatepp_build/platform.gate")
	var windows_output := FileAccess.get_file_as_string(windows_output_path) if FileAccess.file_exists(windows_output_path) else ""

	var linux_result := Builder.build_all(platform_root, false, "linux")
	var linux_built: PackedStringArray = linux_result.get("built", PackedStringArray())
	var linux_output_path := platform_root.path_join("gatepp_build/platform.gate")
	var linux_output := FileAccess.get_file_as_string(linux_output_path) if FileAccess.file_exists(linux_output_path) else ""

	var checks := {
		"Windows build succeeds": bool(windows_result.get("success", false)),
		"Linux build succeeds": bool(linux_result.get("success", false)),
		"Windows source reported built": windows_built.has(source_path),
		"Linux source reported built": linux_built.has(source_path),
		"Windows output has export rebuild marker": windows_output.contains("@if DEBUG || RELEASE"),
		"Windows output includes Windows function and variable": windows_output.contains("windows_only") and windows_output.contains("windows_health"),
		"Windows output excludes Linux function and variable": not windows_output.contains("linux_only") and not windows_output.contains("linux_health"),
		"Linux output has export rebuild marker": linux_output.contains("@if DEBUG || RELEASE"),
		"Linux output includes Linux function and variable": linux_output.contains("linux_only") and linux_output.contains("linux_health"),
		"Linux output excludes Windows function and variable": not linux_output.contains("windows_only") and not linux_output.contains("windows_health")
	}
	var passed := true
	for check in checks:
		if not bool(checks[check]):
			print("FAIL DETAIL: %s" % check)
			passed = false
	if not bool(windows_result.get("success", false)):
		print("Windows builder result: ", windows_result)
	if not bool(linux_result.get("success", false)):
		print("Linux builder result: ", linux_result)
	if not bool(checks["Windows output excludes Linux function and variable"]):
		print("Windows generated output:\n", windows_output)
	if not bool(checks["Linux output excludes Windows function and variable"]):
		print("Linux generated output:\n", linux_output)
	return _report(
		"builds the selected platform variant and invalidates the cache when the target changes",
		passed
	)


func _test_file_discovery() -> bool:
	_write("first.gatepp", "func first() {}")
	_write("nested/second.gatepp", "func second() {}")
	_write("notes.txt", "not a GATE++ file")

	var files := Builder.find_gatepp_files(TEST_ROOT)
	var passed: bool = (
		files.size() == 2
		and files.has(TEST_ROOT.path_join("first.gatepp"))
		and files.has(TEST_ROOT.path_join("nested/second.gatepp"))
	)

	return _report("recursive source discovery", passed)


func _test_ignore_file() -> bool:
	_write(".gateignore", "ignored/*\n")
	_write("ignored/skip.gatepp", "func ignored() {}")
	_write("kept.gatepp", "func kept() {}")

	var files := Builder.find_gatepp_files(TEST_ROOT)
	var passed: bool = (
		not files.has(TEST_ROOT.path_join("ignored/skip.gatepp"))
		and files.has(TEST_ROOT.path_join("kept.gatepp"))
	)

	return _report(".gateignore support", passed)


func _test_ignore_annotation_build() -> bool:
	_write(
		"ignore_annotation.gatepp",
		"@ignore(log, warn)\nfunc run() {\n\tprint(\"hidden\")\n\tpush_warn(\"visible warning\")\n\tpush_error(\"visible error\")\n}"
	)
	var error := Builder.build_file(TEST_ROOT.path_join("ignore_annotation.gatepp"), TEST_ROOT)
	var output := _read(TEST_ROOT.path_join("gatepp_build/ignore_annotation.gate"))
	return _report(
		"@ignore removes logging calls but preserves explicit warnings and errors",
		error == OK
		and not output.contains("@ignore")
		and not output.contains("print(\"hidden\")")
		and output.contains("push_warn(\"visible warning\")")
		and output.contains("push_error(\"visible error\")")
	)


func _test_ignore_annotation_multi_scope() -> bool:
	var primary := TEST_ROOT.path_join("ignore_multi/player.gatepp")
	var ignored := TEST_ROOT.path_join("ignore_multi/player_debug.gatepp")
	var normal := TEST_ROOT.path_join("ignore_multi/player_combat.gatepp")
	_write(
		"ignore_multi/player.gatepp",
		"class_name IgnoreMultiFixture\nextends Node\n@multi\nfunc start() {\n\tprint(\"primary visible\")\n}"
	)
	_write(
		"ignore_multi/player_debug.gatepp",
		"class_name IgnoreMultiFixture\n@ignore(log)\nfunc debug() {\n\tprint(\"secondary hidden\")\n}"
	)
	_write(
		"ignore_multi/player_combat.gatepp",
		"class_name IgnoreMultiFixture\nfunc attack() {\n\tprint(\"other contributor visible\")\n}"
	)
	var error := Builder.build_file(primary, TEST_ROOT)
	var output := _read(TEST_ROOT.path_join("gatepp_build/ignore_multi/player.gate"))
	return _report(
		"@ignore in @multi affects only its declaring contributor",
		error == OK
		and output.contains("print(\"primary visible\")")
		and not output.contains("print(\"secondary hidden\")")
		and output.contains("func debug():\n\tpass")
		and output.contains("print(\"other contributor visible\")")
	)


func _test_output_path() -> bool:
	var source := TEST_ROOT.path_join("nested/player.gatepp")
	var expected := TEST_ROOT.path_join("gatepp_build/nested/player.gate")
	var actual := Builder.get_output_path(source, TEST_ROOT)

	return _report("output path mapping", actual == expected)


func _test_source_has_no_uid_sidecar() -> bool:
	var source_path := "res://tests/live_test.gatepp"
	var uid_path := source_path + ".uid"
	var passed := (
		FileAccess.file_exists(source_path)
		and not FileAccess.file_exists(uid_path)
	)

	return _report("GATE++ source files do not have UID sidecars", passed)


func _test_single_file_build() -> bool:
	var source := "func attack() {\n\tprint(\"Attack!\")\n}"
	var source_path := TEST_ROOT.path_join("single.gatepp")
	_write("single.gatepp", source)

	var error := Builder.build_file(source_path, TEST_ROOT)
	var output_path := TEST_ROOT.path_join("gatepp_build/single.gate")
	var output := _read(output_path)
	var passed: bool = (
		error == OK
		and output == "func attack():\n\tprint(\"Attack!\")\n"
	)

	return _report("single-file conversion and writing", passed)




func _test_versioning_build() -> bool:
	_write(
		"versioning.gatepp",
		"versioning PhaseVer(P, M, m, p):\n\tformat = PM.m.p\n\tP.limit(a, b, g).then_remove()\n\tp.is_bump()\nvar editor_version: PhaseVer = a1.5.0\nvar settings_version: SemVer = 3.0.0\nvar enemy_version = SemVer(3.1.0)\nvar shorthand = v2.5.1\neditor_version.bump(M)\neditor_version.set_component(p, 2)"
	)
	var error := Builder.build_file(TEST_ROOT.path_join("versioning.gatepp"), TEST_ROOT, false)
	var output := _read(TEST_ROOT.path_join("gatepp_build/versioning.gate"))
	return _report(
		"custom and built-in version systems are integrated into the build pipeline",
		error == OK
		and output.contains("class PhaseVer extends \"res://addons/gatepp/runtime/version.gd\":")
		and output.contains("PhaseVer.new(\"a1.5.0\")")
		and output.contains("SemVer.new(\"3.0.0\")")
		and output.contains("SemVer.new(\"3.1.0\")")
		and output.contains("SemVer.new(\"2.5.1\")")
		and output.contains("editor_version.bump(\"M\")")
		and output.contains("editor_version.set_component(\"p\", 2)")
	)


func _test_return_type_first_build() -> bool:
	_write("return_type.gatepp", "func int calculate(value: int) {\n\treturn value\n}")
	var error := Builder.build_file(TEST_ROOT.path_join("return_type.gatepp"), TEST_ROOT)
	var output := _read(TEST_ROOT.path_join("gatepp_build/return_type.gate"))
	return _report(
		"return-type-first syntax is integrated into the build pipeline",
		error == OK and output == "func calculate(value: int) -> int:\n\treturn value\n"
	)




func _test_parameter_type_grouping_build() -> bool:
	_write(
		"parameter_grouping.gatepp",
		"func damage(amount; bonus: int) {\n\tpass\n}\nfunc move(speed; acceleration: float) {\n\tpass\n}"
	)
	var error := Builder.build_file(TEST_ROOT.path_join("parameter_grouping.gatepp"), TEST_ROOT)
	var output := _read(TEST_ROOT.path_join("gatepp_build/parameter_grouping.gate"))
	var expected := "func damage(amount: int, bonus: int):\n\tpass\n\nfunc move(speed: float, acceleration: float):\n\tpass\n"
	return _report(
		"parameter type grouping is integrated into the build pipeline",
		error == OK and output == expected
	)


func _test_inferred_variable_build() -> bool:
	_write("inferred_variable.gatepp", "let health = 100\nfunc update():\n\tlet speed = 150.0")
	var error := Builder.build_file(TEST_ROOT.path_join("inferred_variable.gatepp"), TEST_ROOT)
	var output := _read(TEST_ROOT.path_join("gatepp_build/inferred_variable.gate"))
	var expected := "var health := 100\nfunc update():\n\tvar speed := 150.0"
	return _report("inferred variable declarations are integrated into the build pipeline", error == OK and output == expected)


func _test_vector_shorthand_build() -> bool:
	_write(
		"vector_shorthands.gatepp",
		"var x: float = 3.0\nvar y: int = 2\nvar a = v(x, y)\nvar b = v(y, y)\nvar c = f(1, 2, 3)\nvar d = i(1, 2, 3, 4)"
	)
	var error := Builder.build_file(TEST_ROOT.path_join("vector_shorthands.gatepp"), TEST_ROOT)
	var output := _read(TEST_ROOT.path_join("gatepp_build/vector_shorthands.gate"))
	var expected := "var x: float = 3.0\nvar y: int = 2\nvar a = Vector2(x, y)\nvar b = Vector2i(y, y)\nvar c = Vector3(1, 2, 3)\nvar d = Vector4i(1, 2, 3, 4)"
	return _report(
		"vector shorthands are integrated into the build pipeline",
		error == OK and output == expected
	)


func _test_vector_n_build() -> bool:
	_write(
		"vector_n_build.gatepp",
		"var a: VectorN = nf(1.0, 2.0, 3.0)\n"
		+ "var b: VectorNi = ni(1, 2, 3)\n"
		+ "var c: VectorN = nf(4.0, 5.0, 6.0)\n"
		+ "var first = a[0]\n"
		+ "a[1] += c[2]\n"
		+ "var sum = a + c\n"
		+ "var scaled = 2.0 * a\n"
		+ "var same = a == c\n"
		+ "var integer_sum = b + b\n"
		+ "var integer_remainder = b % 2\n"
		+ "if a:\n\tpass\n"
		+ "if not b:\n\tpass\n"
		+ "var positive = +a"
	)
	var error := Builder.build_file(TEST_ROOT.path_join("vector_n_build.gatepp"), TEST_ROOT, false)
	var output := _read(TEST_ROOT.path_join("gatepp_build/vector_n_build.gate"))
	var expected := (
		"var a: VectorN = VectorN.new(3, [1.0, 2.0, 3.0])\n"
		+ "var b: VectorNi = VectorNi.new(3, [1, 2, 3])\n"
		+ "var c: VectorN = VectorN.new(3, [4.0, 5.0, 6.0])\n"
		+ "var first = a.get_component(0)\n"
		+ "a.set_component(1, a.get_component(1) + (c.get_component(2)))\n"
		+ "var sum = a.add(c)\n"
		+ "var scaled = a.multiply(2.0)\n"
		+ "var same = a.is_equal_to(c)\n"
		+ "var integer_sum = b.add(b)\n"
		+ "var integer_remainder = b.remainder(2)\n"
		+ "if not a.is_zero():\n\tpass\n"
		+ "if b.is_zero():\n\tpass\n"
		+ "var positive = a.duplicate_vector()"
	)
	var valid_build := error == OK and output == expected
	_write(
		"vector_n_dimension_mismatch.gatepp",
		"var a: VectorN = nf(1.0, 2.0)\n"
		+ "var b: VectorN = nf(1.0, 2.0, 3.0)\n"
		+ "var invalid = a + b"
	)
	var mismatch_error := Builder.build_file(
		TEST_ROOT.path_join("vector_n_dimension_mismatch.gatepp"),
		TEST_ROOT,
		false
	)
	var mismatch_path := TEST_ROOT.path_join("vector_n_dimension_mismatch.gatepp")
	var mismatch_output := TEST_ROOT.path_join("gatepp_build/vector_n_dimension_mismatch.gate")
	for path in [mismatch_path, mismatch_output, mismatch_output + ".map"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return _report(
		"VectorN constructors, indexing, operators, and dimension validation integrate in the builder",
		valid_build and mismatch_error == ERR_PARSE_ERROR
	)


func _test_typed_bigint_literal_build() -> bool:
	_write(
		"typed_bigint.gatepp",
		"@explicit\nvar a: BigInt = 12345678901234567890n\nvar b: BigInt = -123n"
	)
	var error := Builder.build_file(TEST_ROOT.path_join("typed_bigint.gatepp"), TEST_ROOT)
	var output := _read(TEST_ROOT.path_join("gatepp_build/typed_bigint.gate"))
	var expected := 'var a: BigInt = BigInt.new("12345678901234567890")\nvar b: BigInt = BigInt.new("-123")'
	return _report(
		"builds explicitly typed BigInt literals under @explicit",
		error == OK and output == expected
	)



func _test_bigint_arithmetic_build() -> bool:
	_write(
		"bigint_arithmetic.gatepp",
		"var a: BigInt = 100n\nvar b: BigInt = 25n\nvar sum: BigInt = a + b\nvar difference: BigInt = a - b\nvar product: BigInt = a * b\nvar quotient: BigInt = a / b\nvar remainder: BigInt = a % b"
	)
	var error := Builder.build_file(TEST_ROOT.path_join("bigint_arithmetic.gatepp"), TEST_ROOT)
	var output := _read(TEST_ROOT.path_join("gatepp_build/bigint_arithmetic.gate"))
	var expected := 'var a: BigInt = BigInt.new("100")\nvar b: BigInt = BigInt.new("25")\nvar sum: BigInt = BigInt.add(a, b)\nvar difference: BigInt = BigInt.subtract(a, b)\nvar product: BigInt = BigInt.multiply(a, b)\nvar quotient: BigInt = BigInt.divide(a, b)\nvar remainder: BigInt = BigInt.modulo(a, b)'
	return _report(
		"BigInt arithmetic lowering is integrated into the build pipeline",
		error == OK and output == expected
	)


func _test_bigint_comparison_build() -> bool:
	_write(
		"bigint_comparison.gatepp",
		"var a: BigInt = 100n\nvar b: BigInt = 25n\nvar less = a < b\nvar greater = a >= b\nvar equal = a == 100\nvar unequal = a != 25\nvar negative = -a\nvar mixed = 2 + a\nvar nested = a + b * 2"
	)
	var error := Builder.build_file(TEST_ROOT.path_join("bigint_comparison.gatepp"), TEST_ROOT)
	var output := _read(TEST_ROOT.path_join("gatepp_build/bigint_comparison.gate"))
	var expected := 'var a: BigInt = BigInt.new("100")\nvar b: BigInt = BigInt.new("25")\nvar less = BigInt.compare(a, b) < 0\nvar greater = BigInt.compare(a, b) >= 0\nvar equal = BigInt.equals(a, 100)\nvar unequal = not BigInt.equals(a, 25)\nvar negative = BigInt.negate(a)\nvar mixed = BigInt.add(2, a)\nvar nested = BigInt.add(a, BigInt.multiply(b, 2))'
	return _report(
		"BigInt comparisons equality unary and mixed expressions reach generated GATE source",
		error == OK and output == expected
	)


func _test_rejects_bigint_int_literal_mismatch() -> bool:
	_write("invalid_bigint.gatepp", "var a: BigInt = 123")
	var bigint_error := Builder.build_file(
		TEST_ROOT.path_join("invalid_bigint.gatepp"),
		TEST_ROOT,
		false
	)
	_write("invalid_int.gatepp", "var a: int = 123n")
	var int_error := Builder.build_file(
		TEST_ROOT.path_join("invalid_int.gatepp"),
		TEST_ROOT,
		false
	)
	_write("invalid_type_first_bigint.gatepp", "BigInt amount = 123")
	var type_first_bigint_error := Builder.build_file(
		TEST_ROOT.path_join("invalid_type_first_bigint.gatepp"),
		TEST_ROOT,
		false
	)
	_write("invalid_type_first_int.gatepp", "int amount = 123n")
	var type_first_int_error := Builder.build_file(
		TEST_ROOT.path_join("invalid_type_first_int.gatepp"),
		TEST_ROOT,
		false
	)
	_write("invalid_bigint_expression.gatepp", "var amount: BigInt = 123 + 1")
	var bigint_expression_error := Builder.build_file(
		TEST_ROOT.path_join("invalid_bigint_expression.gatepp"),
		TEST_ROOT,
		false
	)
	_write("invalid_int_expression.gatepp", "var source: BigInt\nvar amount: int = source + 1")
	var int_expression_error := Builder.build_file(
		TEST_ROOT.path_join("invalid_int_expression.gatepp"),
		TEST_ROOT,
		false
	)
	var passed := (
		bigint_error == ERR_PARSE_ERROR
		and int_error == ERR_PARSE_ERROR
		and type_first_bigint_error == ERR_PARSE_ERROR
		and type_first_int_error == ERR_PARSE_ERROR
		and bigint_expression_error == ERR_PARSE_ERROR
		and int_expression_error == ERR_PARSE_ERROR
	)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_ROOT.path_join("invalid_bigint.gatepp")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_ROOT.path_join("invalid_int.gatepp")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_ROOT.path_join("invalid_type_first_bigint.gatepp")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_ROOT.path_join("invalid_type_first_int.gatepp")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_ROOT.path_join("invalid_bigint_expression.gatepp")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_ROOT.path_join("invalid_int_expression.gatepp")))
	return _report(
		"rejects ordinary integer literals for BigInt and BigInt literals for int",
		passed
	)


func _test_access_modifier_build() -> bool:
	_write(
		"access_modifiers.gatepp",
		"public int health = 100\nprivate var _target: Node2D? = null"
	)
	var error := Builder.build_file(
		TEST_ROOT.path_join("access_modifiers.gatepp"),
		TEST_ROOT
	)
	var output := _read(TEST_ROOT.path_join("gatepp_build/access_modifiers.gate"))
	return _report(
		"access modifiers are integrated into the build pipeline",
		error == OK
		and output == "pub int health = 100\npriv var _target: Node2D? = null"
	)


func _test_autoinit_build() -> bool:
	_write(
		"autoinit.gatepp",
		"extends CharacterBody2D\n@autoinit(health: int, speed: float)\n\nvar health: int\nvar speed: float"
	)
	var error := Builder.build_file(TEST_ROOT.path_join("autoinit.gatepp"), TEST_ROOT)
	var output := _read(TEST_ROOT.path_join("gatepp_build/autoinit.gate"))
	var expected := "extends CharacterBody2D\n\nfunc _init(health: int, speed: float):\n\tself.health = health\n\tself.speed = speed\n\nvar health: int\nvar speed: float"
	return _report(
		"@autoinit is integrated into the build pipeline",
		error == OK and output == expected
	)



func _test_export_stats_build() -> bool:
	_write(
		"export_stats.gatepp",
		"extends Node\n@export_stats(\n\tmax_health: int = 6,\n\tdamage: int = 1\n\tfloat move_speed = 150.0\n)\n"
	)
	var error := Builder.build_file(TEST_ROOT.path_join("export_stats.gatepp"), TEST_ROOT, false)
	var output := _read(TEST_ROOT.path_join("gatepp_build/export_stats.gate"))
	return _report(
		"@export_stats generates exported properties and stat accessors",
		error == OK
		and output.contains("@export var max_health: int = 6")
		and output.contains("@export var damage: int = 1")
		and output.contains("@export var move_speed: float = 150.0")
		and output.contains("func get_stats() -> Array:")
		and output.contains("func get_stat(index: int) -> Variant:")
	)

func _test_nested_output() -> bool:
	_write("characters/player.gatepp", "func player() {}")

	var error := Builder.build_file(
		TEST_ROOT.path_join("characters/player.gatepp"),
		TEST_ROOT
	)
	var output_path := TEST_ROOT.path_join("gatepp_build/characters/player.gate")

	return _report(
		"nested output directory creation",
		error == OK and FileAccess.file_exists(output_path)
	)


func _test_failed_build() -> bool:
	var error := Builder.build_file(
		TEST_ROOT.path_join("does_not_exist.gatepp"),
		TEST_ROOT,
		false
	)

	return _report("failed build returns an error", error != OK)


func _test_build_all() -> bool:
	_write("batch/one.gatepp", "func one() {}")
	_write("batch/two.gatepp", "func two() {}")

	var result: Dictionary = Builder.build_all(TEST_ROOT)
	var built: PackedStringArray = result.get("built", PackedStringArray())
	var failed: PackedStringArray = result.get("failed", PackedStringArray())

	var passed: bool = (
		bool(result.get("success", false))
		and failed.is_empty()
		and built.has(TEST_ROOT.path_join("batch/one.gatepp"))
		and built.has(TEST_ROOT.path_join("batch/two.gatepp"))
		and FileAccess.file_exists(
			TEST_ROOT.path_join("gatepp_build/batch/one.gate")
		)
		and FileAccess.file_exists(
			TEST_ROOT.path_join("gatepp_build/batch/two.gate")
		)
	)

	return _report("project-wide build", passed)


func _test_incremental_build() -> bool:
	var cache_path := TEST_ROOT.path_join("gatepp_build/.build_cache.json")
	if FileAccess.file_exists(cache_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cache_path))

	var first := TEST_ROOT.path_join("batch/one.gatepp")
	var second := TEST_ROOT.path_join("batch/two.gatepp")
	_write("batch/one.gatepp", "func one() {}")
	_write("batch/two.gatepp", "func two() {}")

	var first_result: Dictionary = Builder.build_all(TEST_ROOT, false)
	var second_result: Dictionary = Builder.build_all(TEST_ROOT, false)
	var missing_map_result: Dictionary
	var changed_result: Dictionary

	var missing_map := TEST_ROOT.path_join("gatepp_build/batch/two.gate.map")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(missing_map))
	missing_map_result = Builder.build_all(TEST_ROOT, false)

	_write("batch/one.gatepp", "func one() {\n\tprint(1)\n}")
	changed_result = Builder.build_all(TEST_ROOT, false)

	var first_built: PackedStringArray = first_result.get("built", PackedStringArray())
	var second_built: PackedStringArray = second_result.get("built", PackedStringArray())
	var second_unchanged: PackedStringArray = second_result.get("unchanged", PackedStringArray())
	var missing_map_built: PackedStringArray = missing_map_result.get("built", PackedStringArray())
	var missing_map_unchanged: PackedStringArray = missing_map_result.get("unchanged", PackedStringArray())
	var changed_built: PackedStringArray = changed_result.get("built", PackedStringArray())
	var changed_unchanged: PackedStringArray = changed_result.get("unchanged", PackedStringArray())

	var passed := (
		first_built.has(first)
		and first_built.has(second)
		and second_built.is_empty()
		and second_unchanged.has(first)
		and second_unchanged.has(second)
		and missing_map_built.size() == 1
		and missing_map_built.has(second)
		and missing_map_unchanged.has(first)
		and changed_built.size() == 1
		and changed_built.has(first)
		and changed_unchanged.has(second)
	)

	return _report("incremental builds skip unchanged sources and rebuild missing maps", passed)


func _test_force_rebuild() -> bool:
	var result := Builder.build_all(TEST_ROOT, false, "", true)
	var built: PackedStringArray = result.get("built", PackedStringArray())
	var unchanged: PackedStringArray = result.get("unchanged", PackedStringArray())
	return _report(
		"force rebuild recompiles every unchanged GATE++ source",
		bool(result.get("success", false))
		and built.has(TEST_ROOT.path_join("batch/one.gatepp"))
		and built.has(TEST_ROOT.path_join("batch/two.gatepp"))
		and unchanged.is_empty()
	)


func _test_deleted_source_cleanup() -> bool:
	var source := TEST_ROOT.path_join("batch/two.gatepp")
	var output := TEST_ROOT.path_join("gatepp_build/batch/two.gate")
	if FileAccess.file_exists(source):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(source))

	var result: Dictionary = Builder.build_all(TEST_ROOT, false)
	var removed: PackedStringArray = result.get("removed", PackedStringArray())

	return _report(
		"deleted sources remove stale outputs and source maps",
		removed.has(output)
		and not FileAccess.file_exists(output)
		and not FileAccess.file_exists(output + ".map")
	)



func _test_multi_class_build() -> bool:
	_write(
		"multi/player.gatepp",
		"class_name MultiFixture\nextends Node\n@multi\n\nvar health: int"
	)
	_write(
		"multi/player_combat.gatepp",
		"class_name MultiFixture\n\nfunc attack() {\n\tpass\n}"
	)
	var primary := TEST_ROOT.path_join("multi/player.gatepp")
	var secondary := TEST_ROOT.path_join("multi/player_combat.gatepp")
	var expected_path := TEST_ROOT.path_join("gatepp_build/multi/player.gate")
	var mapped_secondary := Builder.get_output_path(secondary, TEST_ROOT)
	var error := Builder.build_file(secondary, TEST_ROOT)
	var output := _read(expected_path)
	var expected := "class_name MultiFixture\nextends Node\n\nvar health: int\n\nfunc attack():\n\tpass\n"
	var passed := (
		mapped_secondary == expected_path
		and error == OK
		and FileAccess.file_exists(expected_path)
		and output == expected
		and Builder.get_output_path(primary, TEST_ROOT) == expected_path
	)
	if not passed:
		print("DEBUG @multi build: mapped=", mapped_secondary, " expected=", expected_path)
		print("DEBUG @multi build error: ", error)
		print("DEBUG @multi output: ", output)
	return _report("@multi combines same-class files into the primary output", passed)


func _test_multi_incremental_rebuild() -> bool:
	var primary := TEST_ROOT.path_join("multi/player.gatepp")
	var secondary := TEST_ROOT.path_join("multi/player_combat.gatepp")
	var first := Builder.build_all(TEST_ROOT, false)
	var unchanged := Builder.build_all(TEST_ROOT, false)
	_write(
		"multi/player_combat.gatepp",
		"class_name MultiFixture\n\nfunc attack() {\n\tpass\n}\n\nfunc defend() {\n\tpass\n}"
	)
	var changed := Builder.build_all(TEST_ROOT, false)
	var output := _read(TEST_ROOT.path_join("gatepp_build/multi/player.gate"))
	var first_built: PackedStringArray = first.get("built", PackedStringArray())
	var unchanged_files: PackedStringArray = unchanged.get("unchanged", PackedStringArray())
	var changed_built: PackedStringArray = changed.get("built", PackedStringArray())
	var passed := (
		first_built.has(primary)
		and first_built.has(secondary)
		and unchanged_files.has(primary)
		and unchanged_files.has(secondary)
		and changed_built.has(primary)
		and changed_built.has(secondary)
		and output.contains("func defend():")
	)
	if not passed:
		print("DEBUG @multi first built: ", first_built)
		print("DEBUG @multi unchanged: ", unchanged_files)
		print("DEBUG @multi changed built: ", changed_built)
		print("DEBUG @multi changed failed: ", changed.get("failed", PackedStringArray()))
		print("DEBUG @multi output: ", output)
	return _report("@multi rebuilds the shared output when a secondary file changes", passed)


func _test_multi_invalid_secondary_inheritance() -> bool:
	_write(
		"multi/player_combat.gatepp",
		"class_name MultiFixture\nextends Node\n\nfunc attack() {}"
	)
	var error := Builder.build_file(
		TEST_ROOT.path_join("multi/player.gatepp"),
		TEST_ROOT,
		false
	)
	return _report(
		"@multi rejects inheritance declarations in secondary files",
		error == ERR_PARSE_ERROR
	)



func _test_multi_deleted_contributor() -> bool:
	var secondary := TEST_ROOT.path_join("multi/player_combat.gatepp")
	var output_path := TEST_ROOT.path_join("gatepp_build/multi/player.gate")
	if FileAccess.file_exists(secondary):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(secondary))
	var result: Dictionary = Builder.build_all(TEST_ROOT, false)
	var built: PackedStringArray = result.get("built", PackedStringArray())
	var output := _read(output_path)
	return _report(
		"@multi rebuilds the primary output after a contributor is deleted",
		bool(result.get("success", false))
		and built.has(TEST_ROOT.path_join("multi/player.gatepp"))
		and not output.contains("func attack():")
		and output.contains("class_name MultiFixture")
	)


func _write(relative_path: String, content: String) -> void:
	var path := TEST_ROOT.path_join(relative_path)
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(path.get_base_dir())
	)

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not create test file: %s" % path)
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
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(TEST_ROOT)):
		return

	_remove_directory_contents(ProjectSettings.globalize_path(TEST_ROOT))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_ROOT))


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


func _report(test_name: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", test_name)
	else:
		push_error("FAIL: %s" % test_name)

	return passed



func _test_door_header_build() -> bool:
	_write("headers/currencies.door", "const COPPEN = 10\nconst ORO = 20")
	_write(
		"door_header_consumer.gatepp",
		"extends Node\ninclude \"headers/currencies.door\"\nvar price = COPPEN"
	)
	var source_path := TEST_ROOT.path_join("door_header_consumer.gatepp")
	var output_path := TEST_ROOT.path_join("gatepp_build/door_header_consumer.gate")
	var error := Builder.build_file(source_path, TEST_ROOT, false)
	var output := _read(output_path)
	var map_data := _read_map(output_path + ".map")
	var header_is_mapped := false
	for origin in map_data.get("lines", []):
		if origin is Dictionary and origin.get("source") == TEST_ROOT.path_join("headers/currencies.door"):
			header_is_mapped = true
	return _report(
		"Door Headers compile into the including GATE++ source and appear in source maps",
		error == OK
		and output.contains("const COPPEN = 10")
		and output.contains("const ORO = 20")
		and output.contains("var price")
		and map_data.get("sources", []).size() == 2
		and header_is_mapped
	)


func _test_source_map_plain_lines() -> bool:
	var source_path := TEST_ROOT.path_join("mapped_plain.gatepp")
	_write("mapped_plain.gatepp", "func plain():\n\tprint(\"plain\")\n")
	var error := Builder.build_file(source_path, TEST_ROOT)
	var output_path := TEST_ROOT.path_join("gatepp_build/mapped_plain.gate")
	var map_data := _read_map(output_path + ".map")
	var lines: Array = map_data.get("lines", [])
	var first_line: Variant = lines[0] if not lines.is_empty() else null
	var second_line: Variant = lines[1] if lines.size() > 1 else null
	var passed: bool = (
		error == OK
		and map_data.get("version", 0) == 1
		and map_data.get("generated") == output_path
		and map_data.get("generated_sha256") == _read(output_path).sha256_text()
		and first_line is Dictionary
		and first_line.get("source") == source_path
		and first_line.get("line") == 1
		and second_line is Dictionary
		and second_line.get("source") == source_path
		and second_line.get("line") == 2
	)
	return _report("source map records original file and line locations", passed)


func _test_source_map_autoinit_helpers() -> bool:
	var source_path := TEST_ROOT.path_join("mapped_autoinit.gatepp")
	_write(
		"mapped_autoinit.gatepp",
		"extends Node\n@autoinit(health: int)\n\nvar health: int"
	)
	var error := Builder.build_file(source_path, TEST_ROOT)
	var output_path := TEST_ROOT.path_join("gatepp_build/mapped_autoinit.gate")
	var output_lines := _read(output_path).split("\n", true)
	var map_data := _read_map(output_path + ".map")
	var mapped_lines: Array = map_data.get("lines", [])
	var generated_lines_are_unmapped := true
	for index in range(output_lines.size()):
		if output_lines[index].begins_with("func _init(") or output_lines[index].begins_with("\tself.health"):
			if index >= mapped_lines.size() or mapped_lines[index] != null:
				generated_lines_are_unmapped = false
	return _report(
		"generated @autoinit lines have no false source location",
		error == OK and generated_lines_are_unmapped
	)


func _test_source_map_multi_contributors() -> bool:
	var primary := TEST_ROOT.path_join("mapped_multi/player.gatepp")
	var secondary := TEST_ROOT.path_join("mapped_multi/player_combat.gatepp")
	_write(
		"mapped_multi/player.gatepp",
		"class_name MappedFixture\nextends Node\n@multi\n\nvar health: int"
	)
	_write(
		"mapped_multi/player_combat.gatepp",
		"class_name MappedFixture\n\n### Combat initialization is incomplete.\nfunc attack() {\n\tpass\n}"
	)
	var error := Builder.build_file(primary, TEST_ROOT)
	var output_path := TEST_ROOT.path_join("gatepp_build/mapped_multi/player.gate")
	var map_data := _read_map(output_path + ".map")
	var mapped_secondary_line := false
	for entry in map_data.get("lines", []):
		if entry is Dictionary and entry.get("source") == secondary and entry.get("line") == 3:
			mapped_secondary_line = true
	var annotation_found := false
	for annotation in map_data.get("annotations", []):
		if annotation is Dictionary:
			if annotation.get("source") == secondary and annotation.get("start_line") == 4:
				annotation_found = annotation.get("message") == "Combat initialization is incomplete."
	return _report(
		"@multi source maps retain contributor locations and embedded annotations",
		error == OK
		and map_data.get("sources", []).size() == 2
		and mapped_secondary_line
		and annotation_found
	)


func _read_map(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var json := JSON.new()
	var parse_error := json.parse(file.get_as_text())
	file.close()
	if parse_error != OK or not json.data is Dictionary:
		return {}
	return json.data

func _test_source_map_generated_helpers() -> bool:
	_write(
		"mapped_helpers.gatepp",
		"var values: Dictionary[String: int, bool] = {'Gold': 10, true}\nfunc update() -> void:\n\tvalues['Gold', 0] = 11"
	)
	var error := Builder.build_file(TEST_ROOT.path_join("mapped_helpers.gatepp"), TEST_ROOT)
	var output_path := TEST_ROOT.path_join("gatepp_build/mapped_helpers.gate")
	var output_lines := _read(output_path).split("\n", true)
	var mapped_lines: Array = _read_map(output_path + ".map").get("lines", [])
	var helper_start := -1
	for index in range(output_lines.size()):
		if output_lines[index].begins_with("static func _gatepp_"):
			helper_start = index
			break
	var helpers_are_unmapped := helper_start >= 0
	for index in range(helper_start, output_lines.size()):
		if index >= mapped_lines.size() or mapped_lines[index] != null:
			helpers_are_unmapped = false
	return _report(
		"generated multi-value Dictionary helpers are unmapped",
		error == OK and helpers_are_unmapped
	)

func _test_ignore_empty_function_body() -> bool:
	_write(
		"ignore_empty_function.gatepp",
		"@ignore(log)\nfunc debug_only() {\n\t# This comment must not count as a function body.\n\tprint(\"hidden\")\n}\nfunc next_function() {\n\tpass\n}"
	)
	var error := Builder.build_file(
		TEST_ROOT.path_join("ignore_empty_function.gatepp"),
		TEST_ROOT
	)
	var output := _read(TEST_ROOT.path_join("gatepp_build/ignore_empty_function.gate"))
	return _report(
		"@ignore(log) preserves syntactically valid empty function bodies",
		error == OK
		and output.contains("func debug_only():\n\tpass")
		and output.contains("func next_function():\n\tpass")
		and not output.contains('print("hidden")')
	)
