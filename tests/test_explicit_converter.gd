extends RefCounted

const ExplicitConverter := preload("res://addons/gatepp/compiler/explicit_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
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

	failures += int(not _test_default_mode_is_var())
	failures += int(not _test_func_accepts_fully_typed_signature())
	failures += int(not _test_func_accepts_return_type_first_signature())
	failures += int(not _test_func_rejects_untyped_parameter())
	failures += int(not _test_func_rejects_missing_return_type())
	failures += int(not _test_func_checks_nested_parameters())
	failures += int(not _test_var_mode_does_not_check_functions())
	failures += int(not _test_func_mode_does_not_check_variables())
	failures += int(not _test_both_modes())
	failures += int(not _test_rejects_unknown_mode())
	failures += int(not _test_rejects_empty_mode_list())
	failures += int(not _test_func_rejects_empty_return_type())

	if failures == 0:
		print("GATE++ explicit declarations: all tests passed.")
		return 0
	else:
		push_error("GATE++ explicit declarations: %d test(s) failed." % failures)
		return 1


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

func _test_default_mode_is_var() -> bool:
	var result := _convert("@explicit\nvar age = 100")
	return _report("bare @explicit defaults to var mode", not bool(result.success))


func _test_func_accepts_fully_typed_signature() -> bool:
	var result := _convert("@explicit(func)\nfunc take_damage(amount: int, bonus: float) -> void:\n\tpass")
	return _report("accepts fully typed function signatures", bool(result.success))


func _test_func_accepts_return_type_first_signature() -> bool:
	var result := _convert("@explicit(func)\nfunc void greet(name: String):\n\tpass")
	return _report("accepts return-type-first function signatures", bool(result.success))


func _test_func_rejects_untyped_parameter() -> bool:
	var result := _convert("@explicit(func)\nfunc take_damage(amount, bonus: int) -> void:\n\tpass")
	return _report("rejects untyped function parameters", not bool(result.success) and int(result.line) == 2)


func _test_func_rejects_missing_return_type() -> bool:
	var result := _convert("@explicit(func)\nfunc greet(name: String):\n\tpass")
	return _report("rejects missing function return types", not bool(result.success) and int(result.line) == 2)


func _test_func_checks_nested_parameters() -> bool:
	var result := _convert("@explicit(func)\nfunc configure(options: Dictionary = {}, callback: Callable = Callable()) -> void:\n\tpass")
	return _report("handles nested/default parameter expressions", bool(result.success))


func _test_var_mode_does_not_check_functions() -> bool:
	var result := _convert("@explicit(var)\nfunc greet(name) -> void:\n\tpass")
	return _report("var mode does not enforce function signatures", bool(result.success))


func _test_func_mode_does_not_check_variables() -> bool:
	var result := _convert("@explicit(func)\nvar age = 100\nfunc greet() -> void:\n\tpass")
	return _report("func mode does not enforce variable declarations", bool(result.success))


func _test_both_modes() -> bool:
	var result := _convert("@explicit(var, func)\nvar age: int = 100\nfunc greet(name: String) -> void:\n\tpass")
	return _report("enables variable and function checks together", bool(result.success))


func _test_rejects_unknown_mode() -> bool:
	var result := _convert("@explicit(const)\nvar age: int")
	return _report("rejects unknown @explicit modes", not bool(result.success) and int(result.line) == 1)



func _test_rejects_empty_mode_list() -> bool:
	var result := _convert("@explicit()\nvar age: int")
	return _report("rejects an empty @explicit mode list", not bool(result.success) and int(result.line) == 1)


func _test_func_rejects_empty_return_type() -> bool:
	var result := _convert("@explicit(func)\nfunc greet() -> :\n\tpass")
	return _report("rejects an empty function return type", not bool(result.success) and int(result.line) == 2)
