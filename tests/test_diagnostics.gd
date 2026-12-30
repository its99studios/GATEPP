extends RefCounted

const Diagnostics := preload("res://addons/gatepp/compiler/diagnostics.gd")
const GeneratedDiagnostics := preload("res://addons/gatepp/compiler/generated_diagnostics.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_ignore_warning_diagnostics())
	failures += int(not _test_platform_private_declaration_diagnostic())
	failures += int(not _test_ignore_warning_multi_scope())
	failures += int(not _test_invalid_ignore_annotation())
	failures += int(not _test_explicit_diagnostic())
	failures += int(not _test_explicit_access_modifiers())
	failures += int(not _test_inferred_variable_explicit_diagnostic())
	failures += int(not _test_bigint_type_diagnostics())
	failures += int(not _test_multi_value_dictionary_diagnostic())
	failures += int(not _test_autoinit_diagnostic())
	failures += int(not _test_autoload_diagnostics())
	failures += int(not _test_export_stats_diagnostic())
	failures += int(not _test_parameter_grouping_diagnostic())
	failures += int(not _test_transformer_diagnostics())
	failures += int(not _test_versioning_diagnostics())
	failures += int(not _test_vector_shorthand_diagnostic())
	failures += int(not _test_multi_source_location())
	failures += int(not _test_generated_line_is_ignored())
	failures += int(not _test_gate_compiler_diagnostic())
	failures += int(not _test_gate_compiler_source_mapping())
	failures += int(not _test_generated_gdscript_diagnostic())

	if failures == 0:
		print("GATE++ diagnostics: all tests passed.")
		return 0
	else:
		push_error("GATE++ diagnostics: %d test(s) failed." % failures)
		return 1


func _test_ignore_warning_diagnostics() -> bool:
	var visible := Diagnostics.of_text(
		"uid://675747 aka CurrencyUID\nCurrencyUID aka MoneyUID",
		"res://aliases.gatepp"
	)
	var ignored := Diagnostics.of_text(
		"@ignore(warn)\nuid://675747 aka CurrencyUID\nCurrencyUID aka MoneyUID",
		"res://aliases.gatepp"
	)
	return _report(
		"@ignore(warn) suppresses warning diagnostics without changing errors",
		not visible.is_empty()
		and ignored.is_empty()
	)


func _test_platform_private_declaration_diagnostic() -> bool:
	var diagnostics := Diagnostics.of_text(
		"@win\nfunc visible_method() -> void:\n\tpass",
		"res://platform_diagnostics.gatepp"
	)
	return _report(
		"reports non-private platform-specific member declarations",
		diagnostics.size() == 1
		and String(diagnostics[0].get("code", "")) == "GATEPP_PLATFORM"
		and String(diagnostics[0].get("message", "")).contains("must be private")
	)


func _test_ignore_warning_multi_scope() -> bool:
	var source_lines := PackedStringArray()
	var origins: Array = []
	_append_ignore_fixture(
		source_lines,
		origins,
		"res://ignore_log.gatepp",
		"@ignore(log)\nfunc debug_only() {\n\tprint(\"stripped\")\n}\n\"ignore-demo\" aka LogAlias\nLogAlias aka LogAliasChain"
	)
	_append_ignore_fixture(
		source_lines,
		origins,
		"res://ignore_warn.gatepp",
		"@ignore(warn)\n\"ignore-demo\" aka WarnAlias\nWarnAlias aka WarnAliasChain"
	)
	_append_ignore_fixture(
		source_lines,
		origins,
		"res://ignore_both.gatepp",
		"@ignore(log, warn)\nfunc debug_only() {\n\tprint(\"stripped\")\n}\n\"ignore-demo\" aka BothAlias\nBothAlias aka BothAliasChain"
	)
	_append_ignore_fixture(
		source_lines,
		origins,
		"res://ignore_bare.gatepp",
		"@ignore\n\"ignore-demo\" aka BareAlias\nBareAlias aka BareAliasChain"
	)
	_append_ignore_fixture(
		source_lines,
		origins,
		"res://ignore_multiple.gatepp",
		"@ignore(warn)\n@ignore(log)\n\"ignore-demo\" aka MultipleAlias\nMultipleAlias aka MultipleAliasChain"
	)
	_append_ignore_fixture(
		source_lines,
		origins,
		"res://ignore_unfiltered.gatepp",
		"\"ignore-demo\" aka NormalAlias\nNormalAlias aka NormalAliasChain"
	)

	var diagnostics := Diagnostics.of_text(
		"\n".join(source_lines),
		"res://ignore_primary.gatepp",
		origins
	)
	var visible_paths := PackedStringArray()
	for diagnostic in diagnostics:
		if String(diagnostic.get("code", "")) == "GATEPP_ALIAS_WARNING":
			visible_paths.append(String(diagnostic.get("path", "")))

	return _report(
		"@ignore(warn) filters only its own @multi contributor after generated pass insertion",
		visible_paths.size() == 2
		and visible_paths.has("res://ignore_log.gatepp")
		and visible_paths.has("res://ignore_unfiltered.gatepp")
	)


func _append_ignore_fixture(
	source_lines: PackedStringArray,
	origins: Array,
	path: String,
	fixture: String
) -> void:
	var fixture_lines := fixture.split("\n", true)
	for line_index in range(fixture_lines.size()):
		source_lines.append(fixture_lines[line_index])
		origins.append({"source": path, "line": line_index + 1})
	source_lines.append("")
	origins.append(null)


func _test_invalid_ignore_annotation() -> bool:
	var result := Diagnostics.of_text("@ignore()\nfunc run():\n\tpass", "res://invalid_ignore.gatepp")
	return _report(
		"rejects empty @ignore option lists",
		result.size() == 1
		and String(result[0].get("code", "")) == "GATEPP_IGNORE"
	)


func _test_explicit_diagnostic() -> bool:
	var result := Diagnostics.of_text(
		"@explicit\nvar health = 100",
		"res://player.gatepp"
	)
	return _report(
		"reports @explicit errors with structured source locations",
		result.size() == 1
		and result[0].path == "res://player.gatepp"
		and int(result[0].line) == 2
		and int(result[0].column) == 1
		and String(result[0].code) == "GATEPP_EXPLICIT"
	)



func _test_inferred_variable_explicit_diagnostic() -> bool:
	var result := Diagnostics.of_text("@explicit\nlet health = 100", "res://player.gatepp")
	return _report("reports let declarations forbidden under @explicit", result.size() == 1 and int(result[0].line) == 2 and String(result[0].code) == "GATEPP_EXPLICIT")


func _test_explicit_access_modifiers() -> bool:
	var result := Diagnostics.of_text(
		"@explicit\npublic int health = 100\nprivate var _target: Node2D? = null\npub int score = 0\npriv var _state = 0",
		"res://player.gatepp"
	)
	return _report(
		"checks inferred declarations after public/private and pub/priv modifiers",
		result.size() == 1
		and result[0].path == "res://player.gatepp"
		and int(result[0].line) == 5
		and String(result[0].code) == "GATEPP_EXPLICIT"
	)



func _test_bigint_type_diagnostics() -> bool:
	var results := {
		"BigInt rejects an ordinary integer literal": Diagnostics.of_text(
			"var a: BigInt = 123", "res://player.gatepp"
		),
		"int rejects a BigInt literal": Diagnostics.of_text(
			"var a: int = 123n", "res://player.gatepp"
		),
		"type-first BigInt rejects an ordinary integer literal": Diagnostics.of_text(
			"public BigInt amount = 123", "res://player.gatepp"
		),
		"type-first int rejects a BigInt literal": Diagnostics.of_text(
			"priv int amount = 123n", "res://player.gatepp"
		),
		"BigInt rejects an int arithmetic initializer": Diagnostics.of_text(
			"var amount: BigInt = 123 + 1", "res://player.gatepp"
		),
		"int rejects BigInt arithmetic initializer": Diagnostics.of_text(
			"var source: BigInt\nvar amount: int = source + 1", "res://player.gatepp"
		),
		"BigInt rejects boolean comparison initializer": Diagnostics.of_text(
			"var source: BigInt\nvar amount: BigInt = source > 1", "res://player.gatepp"
		),
		"int rejects compound assignment from BigInt": Diagnostics.of_text(
			"var amount: int = 1\namount += 2n", "res://player.gatepp"
		),
		"BigInt rejects compound assignment from float": Diagnostics.of_text(
			"var amount: BigInt = 1n\namount += 2.5", "res://player.gatepp"
		),
		"BigInt accepts compound assignment from int": Diagnostics.of_text(
			"func test() -> void:\n\tvar amount: BigInt = 1n\n\tamount += 2", "res://player.gatepp"
		),
		"BigInt rejects reassignment from int": Diagnostics.of_text(
			"var amount: BigInt = 1n\namount = 2", "res://player.gatepp"
		),
		"int rejects reassignment from BigInt": Diagnostics.of_text(
			"var amount: int = 1\namount = 2n", "res://player.gatepp"
		),
		"BigInt accepts reassignment from BigInt expression": Diagnostics.of_text(
			"func test() -> void:\n\tvar amount: BigInt = 1n\n\tamount = amount + 2", "res://player.gatepp"
		),
		"BigInt accepts BigInt arithmetic initializer": Diagnostics.of_text(
			"var source: BigInt\nvar amount: BigInt = source + 1", "res://player.gatepp"
		)
	}

	var passed := true
	for description in results:
		var result: Array = results[description]
		var should_report: bool = description in [
			"BigInt rejects an ordinary integer literal",
			"int rejects a BigInt literal",
			"type-first BigInt rejects an ordinary integer literal",
			"type-first int rejects a BigInt literal",
			"BigInt rejects an int arithmetic initializer",
			"int rejects BigInt arithmetic initializer",
			"BigInt rejects boolean comparison initializer",
			"int rejects compound assignment from BigInt",
			"BigInt rejects compound assignment from float",
			"BigInt rejects reassignment from int",
			"int rejects reassignment from BigInt"
		]
		var valid := false
		if should_report:
			valid = result.size() == 1 and String(result[0].get("code", "")) == "GATEPP_BIGINT_TYPE"
		else:
			valid = result.is_empty()
		passed = _report(description, valid) and passed
	return passed


func _test_multi_value_dictionary_diagnostic() -> bool:
	var result := Diagnostics.of_text(
		"var values: Dictionary[String: int, String]\nvalues[key] = 1",
		"res://player.gatepp"
	)
	return _report(
		"reports multi-value Dictionary conversion errors",
		result.size() == 1
		and int(result[0].line) == 2
		and String(result[0].code) == "GATEPP_MULTI_VALUE_DICTIONARY"
	)


func _test_autoinit_diagnostic() -> bool:
	var result := Diagnostics.of_text(
		"extends RefCounted\n@autoinit(missing: int)",
		"res://player.gatepp"
	)
	return _report(
		"reports @autoinit validation errors",
		result.size() == 1
		and int(result[0].line) == 2
		and String(result[0].code) == "GATEPP_AUTOINIT"
	)



func _test_autoload_diagnostics() -> bool:
	var force_result := Diagnostics.of_text(
		"@autoload_force\nextends Node",
		"res://game_manager.gatepp"
	)
	var class_result := Diagnostics.of_text(
		"@autoload\nclass_name GameManager\nextends Node",
		"res://game_manager.gatepp"
	)
	var valid_result := Diagnostics.of_text(
		"@autoload\nextends Node",
		"res://game_manager.gatepp"
	)
	var forced_result := Diagnostics.of_text(
		"@autoload\n@autoload_force\nextends Node",
		"res://forced_manager.gatepp"
	)
	return _report(
		"reports invalid autoload combinations and does not pass valid autoload annotations to GATE",
		valid_result.is_empty()
		and forced_result.is_empty()
		and force_result.size() == 1
		and int(force_result[0].line) == 1
		and String(force_result[0].code) == "GATEPP_AUTOLOAD"
		and String(force_result[0].message).contains("@autoload")
		and class_result.size() == 1
		and int(class_result[0].line) == 1
		and String(class_result[0].code) == "GATEPP_AUTOLOAD"
		and String(class_result[0].message).contains("class_name")
	)


func _test_export_stats_diagnostic() -> bool:
	var result := Diagnostics.of_text(
		"@export_stats(health)\n",
		"res://player.gatepp"
	)
	return _report(
		"reports malformed @export_stats declarations",
		result.size() == 1
		and int(result[0].line) == 1
		and String(result[0].code) == "GATEPP_EXPORT_STATS"
	)

func _test_parameter_grouping_diagnostic() -> bool:
	var result := Diagnostics.of_text(
		"func example(a; b):\n\tpass",
		"res://player.gatepp"
	)
	return _report(
		"reports incomplete parameter type groups",
		result.size() == 1
		and result[0].path == "res://player.gatepp"
		and int(result[0].line) == 1
		and String(result[0].code) == "GATEPP_PARAMETER_TYPE_GROUPING"
	)



func _test_transformer_diagnostics() -> bool:
	var missing := Diagnostics.of_text("transformer part int rating -> int:\n\t3 -> 2", "res://player.gatepp")
	var overlap := Diagnostics.of_text("transformer whole float rating -> int:\n\t1.0-3.0 -> 2\n\t3.0-4.0 -> 3\n\telse -> 0", "res://player.gatepp")
	return _report(
		"reports missing Transformer fallbacks and overlapping ranges",
		missing.size() == 1
		and String(missing[0].get("code", "")) == "GATEPP_TRANSFORMER"
		and String(missing[0].get("message", "")).contains("else fallback")
		and overlap.size() == 1
		and String(overlap[0].get("code", "")) == "GATEPP_TRANSFORMER"
		and String(overlap[0].get("message", "")).contains("overlap")
	)



func _test_versioning_diagnostics() -> bool:
	var missing_format := Diagnostics.of_text(
		"versioning PhaseVer(P, M):\n\tP.limit(a, b)",
		"res://version.gatepp"
	)
	var invalid_dot := Diagnostics.of_text(
		"versioning PhaseVer(P):\n\tformat = P\n\tP.limit(\".\", \"a\")",
		"res://version.gatepp"
	)
	return _report(
		"reports invalid versioning declarations",
		missing_format.size() == 1
		and String(missing_format[0].get("code", "")) == "GATEPP_VERSIONING"
		and String(missing_format[0].get("message", "")).contains("format")
		and invalid_dot.size() == 1
		and String(invalid_dot[0].get("code", "")) == "GATEPP_VERSIONING"
		and String(invalid_dot[0].get("message", "")).contains("reserved")
	)


func _test_vector_shorthand_diagnostic() -> bool:
	var result := Diagnostics.of_text(
		"var x: float = 1.0\nvar point = v(x, 2)",
		"res://player.gatepp"
	)
	return _report(
		"vector shorthand diagnostics use the lowered native vector constructors",
		result.is_empty()
	)


func _test_multi_source_location() -> bool:
	var origins: Array = [
		{"source": "res://primary.gatepp", "line": 1},
		{"source": "res://contributor.gatepp", "line": 8}
	]
	var result := Diagnostics.of_text(
		"@explicit\nvar health = 100",
		"res://primary.gatepp",
		origins
	)
	return _report(
		"maps @multi diagnostics to the contributing source file",
		result.size() == 1
		and result[0].path == "res://contributor.gatepp"
		and int(result[0].line) == 8
	)


func _test_generated_line_is_ignored() -> bool:
	var origins: Array = [
		{"source": "res://primary.gatepp", "line": 1},
		null
	]
	var result := Diagnostics.of_text(
		"@explicit\nvar health = 100",
		"res://primary.gatepp",
		origins
	)
	return _report(
		"does not report diagnostics on generated lines",
		result.is_empty()
	)


func _test_gate_compiler_diagnostic() -> bool:
	var result := Diagnostics.of_text(
		"extends RefCounted\nfunc broken(:\n\tpass",
		"res://broken.gatepp"
	)
	var found := false
	for item in result:
		if String(item.get("code", "")) == "GATE_COMPILER":
			found = true
			break
	return _report("reports GATE compiler errors", found)


func _test_gate_compiler_source_mapping() -> bool:
	var origins: Array = [
		{"source": "res://primary.gatepp", "line": 1},
		{"source": "res://contributor.gatepp", "line": 12},
		{"source": "res://contributor.gatepp", "line": 13}
	]
	var result := Diagnostics.of_text(
		"extends RefCounted\nfunc broken(:\n\tpass",
		"res://primary.gatepp",
		origins
	)
	for item in result:
		if String(item.get("code", "")) == "GATE_COMPILER":
			return _report(
				"maps GATE compiler errors back to original .gatepp contributors",
				item.path == "res://contributor.gatepp"
				and int(item.line) == 12
			)
	return _report("maps GATE compiler errors back to original .gatepp contributors", false)


func _test_generated_gdscript_diagnostic() -> bool:
	var description := GeneratedDiagnostics.describe(
		"res://gatepp_build/player.gd.rejected",
		{
			"range": {
				"start": {"line": 2, "character": 4},
				"end": {"line": 2, "character": 8}
			},
			"severity": 1,
			"code": "PARSER_ERROR",
			"message": "Cannot call on an expression."
		},
		{
			"source": "res://player.gatepp",
			"sources": [
				{"path": "res://player.gatepp"},
				{"path": "res://shared.gatepp"}
			]
		},
		"extends Node\nvar previous := 0\nvar value := 1\nvalue()"
	)
	var formatted := GeneratedDiagnostics.format(description)
	return _report(
		"reports generated GDScript errors with generated coordinates and contributing source files",
		int(description.get("line", 0)) == 3
		and int(description.get("column", 0)) == 5
		and String(description.get("excerpt", "")) == "var value := 1"
		and description.get("source_paths", PackedStringArray()).size() == 2
		and formatted.contains("player.gd.rejected:3:5")
		and formatted.contains("res://player.gatepp")
		and formatted.contains("res://shared.gatepp")
		and formatted.contains("Cannot call on an expression.")
		and formatted.contains("var previous := 0")
		and formatted.contains("value()")
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
