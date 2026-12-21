extends SceneTree

const ExplicitConverter := preload("res://addons/gatepp/compiler/explicit_converter.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _test_typed_var())
	failures += int(not _test_typed_first())
	failures += int(not _test_local_typed_var())
	failures += int(not _test_reject_inferred_assignment())
	failures += int(not _test_reject_inferred_assignment_operator())
	failures += int(not _test_accept_typed_bigint_literal())
	failures += int(not _test_reject_inferred_bigint_literal())
	failures += int(not _test_reject_inferred_bigint_literal_operator())
	failures += int(not _test_reject_untyped_local())
	failures += int(not _test_reject_let())
	failures += int(not _test_annotation_removed())
	failures += int(not _test_unannotated_file_unchanged())

	if failures == 0:
		print("GATE++ explicit declarations: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ explicit declarations: %d test(s) failed." % failures)
		quit(1)


func _convert(source: String) -> Dictionary:
	return ExplicitConverter.convert(source)


func _test_typed_var() -> bool:
	var result := _convert("@explicit\nvar health: int = 100")
	return _report("accepts typed var declarations", bool(result.success))


func _test_typed_first() -> bool:
	var result := _convert("@explicit\nbool is_dead = false")
	return _report("accepts type-first declarations", bool(result.success))


func _test_local_typed_var() -> bool:
	var result := _convert("@explicit\nfunc test():\n\tvar count: int = 0")
	return _report("checks typed local declarations", bool(result.success))


func _test_reject_inferred_assignment() -> bool:
	var result := _convert("@explicit\nvar age = 100")
	return _report("rejects inferred var assignments", not bool(result.success) and int(result.line) == 2)


func _test_reject_inferred_assignment_operator() -> bool:
	var result := _convert("@explicit\nvar age := 100")
	return _report("rejects inferred := declarations", not bool(result.success))




func _test_accept_typed_bigint_literal() -> bool:
	var result := _convert("@explicit\nvar value: BigInt = 12345678901234567890n")
	return _report("accepts explicitly typed BigInt literals", bool(result.success))


func _test_reject_inferred_bigint_literal() -> bool:
	var result := _convert("@explicit\nvar value = 123n")
	return _report(
		"rejects inferred BigInt declarations under @explicit",
		not bool(result.success) and int(result.line) == 2
	)


func _test_reject_inferred_bigint_literal_operator() -> bool:
	var result := _convert("@explicit\nvar value := 123n")
	return _report(
		"rejects inferred BigInt declarations using := under @explicit",
		not bool(result.success) and int(result.line) == 2
	)


func _test_reject_untyped_local() -> bool:
	var result := _convert("@explicit\nfunc test():\n\tvar count = 0")
	return _report("rejects untyped local variables", not bool(result.success))


func _test_reject_let() -> bool:
	var result := _convert("@explicit\nlet health = 100")
	return _report("rejects let declarations under @explicit", not bool(result.success) and int(result.line) == 2)


func _test_annotation_removed() -> bool:
	var result := _convert("@explicit\nvar health: int")
	return _report("removes @explicit from generated source", bool(result.success) and not String(result.output).contains("@explicit"))


func _test_unannotated_file_unchanged() -> bool:
	var source := "var age = 100\nfunc test():\n\tvar count := 0"
	var result := _convert(source)
	return _report("leaves unannotated files unchanged", bool(result.success) and String(result.output) == source)


func _report(name: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", name)
	else:
		push_error("FAIL: ", name)
	return passed
