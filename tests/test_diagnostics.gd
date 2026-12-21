extends SceneTree

const Diagnostics := preload("res://addons/gatepp/compiler/diagnostics.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _test_explicit_diagnostic())
	failures += int(not _test_explicit_access_modifiers())
	failures += int(not _test_bigint_type_diagnostics())
	failures += int(not _test_multi_value_dictionary_diagnostic())
	failures += int(not _test_autoinit_diagnostic())
	failures += int(not _test_multi_source_location())
	failures += int(not _test_generated_line_is_ignored())
	failures += int(not _test_gate_compiler_diagnostic())
	failures += int(not _test_gate_compiler_source_mapping())

	if failures == 0:
		print("GATE++ diagnostics: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ diagnostics: %d test(s) failed." % failures)
		quit(1)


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
	var bigint_result := Diagnostics.of_text(
		"var a: BigInt = 123",
		"res://player.gatepp"
	)
	var int_result := Diagnostics.of_text(
		"var a: int = 123n",
		"res://player.gatepp"
	)
	var type_first_bigint_result := Diagnostics.of_text(
		"public BigInt amount = 123",
		"res://player.gatepp"
	)
	var type_first_int_result := Diagnostics.of_text(
		"priv int amount = 123n",
		"res://player.gatepp"
	)
	var bigint_from_int_expression := Diagnostics.of_text(
		"var amount: BigInt = 123 + 1",
		"res://player.gatepp"
	)
	var int_from_bigint_expression := Diagnostics.of_text(
		"var source: BigInt\nvar amount: int = source + 1",
		"res://player.gatepp"
	)
	var bigint_from_boolean_expression := Diagnostics.of_text(
		"var source: BigInt\nvar amount: BigInt = source > 1",
		"res://player.gatepp"
	)
	var int_compound_with_bigint := Diagnostics.of_text(
		"var amount: int = 1\namount += 2n",
		"res://player.gatepp"
	)
	var bigint_compound_with_float := Diagnostics.of_text(
		"var amount: BigInt = 1n\namount += 2.5",
		"res://player.gatepp"
	)
	var valid_bigint_compound := Diagnostics.of_text(
		"var amount: BigInt = 1n\namount += 2",
		"res://player.gatepp"
	)
	var bigint_reassigned_to_int := Diagnostics.of_text(
		"var amount: BigInt = 1n\namount = 2",
		"res://player.gatepp"
	)
	var int_reassigned_to_bigint := Diagnostics.of_text(
		"var amount: int = 1\namount = 2n",
		"res://player.gatepp"
	)
	var valid_bigint_reassignment := Diagnostics.of_text(
		"var amount: BigInt = 1n\namount = amount + 2",
		"res://player.gatepp"
	)
	var valid_bigint_expression := Diagnostics.of_text(
		"var source: BigInt\nvar amount: BigInt = source + 1",
		"res://player.gatepp"
	)
	return _report(
		"reports BigInt/int literal mismatches across declaration styles",
		bigint_result.size() == 1
		and int_result.size() == 1
		and type_first_bigint_result.size() == 1
		and type_first_int_result.size() == 1
		and bigint_result[0].line == 1
		and int_result[0].line == 1
		and String(bigint_result[0].code) == "GATEPP_BIGINT_TYPE"
		and String(int_result[0].code) == "GATEPP_BIGINT_TYPE"
		and String(type_first_bigint_result[0].code) == "GATEPP_BIGINT_TYPE"
		and String(type_first_int_result[0].code) == "GATEPP_BIGINT_TYPE"
		and bigint_from_int_expression.size() == 1
		and String(bigint_from_int_expression[0].code) == "GATEPP_BIGINT_TYPE"
		and int_from_bigint_expression.size() == 1
		and String(int_from_bigint_expression[0].code) == "GATEPP_BIGINT_TYPE"
		and valid_bigint_expression.is_empty()
		and bigint_from_boolean_expression.size() == 1
		and String(bigint_from_boolean_expression[0].code) == "GATEPP_BIGINT_TYPE"
		and int_compound_with_bigint.size() == 1
		and String(int_compound_with_bigint[0].code) == "GATEPP_BIGINT_TYPE"
		and bigint_compound_with_float.size() == 1
		and String(bigint_compound_with_float[0].code) == "GATEPP_BIGINT_TYPE"
		and valid_bigint_compound.is_empty()
		and bigint_reassigned_to_int.size() == 1
		and String(bigint_reassigned_to_int[0].code) == "GATEPP_BIGINT_TYPE"
		and int_reassigned_to_bigint.size() == 1
		and String(int_reassigned_to_bigint[0].code) == "GATEPP_BIGINT_TYPE"
		and valid_bigint_reassignment.is_empty()
	)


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


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
