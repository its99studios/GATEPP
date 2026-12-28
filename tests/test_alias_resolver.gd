extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const Resolver := preload("res://addons/gatepp/compiler/alias_resolver.gd")


func run() -> int:
	var failures := 0
	failures += int(not _test_direct_alias())
	failures += int(not _test_declaration_order())
	failures += int(not _test_declaration_alias())
	failures += int(not _test_ignores_strings_and_comments())
	failures += int(not _test_alias_chaining())
	failures += int(not _test_forward_alias_is_not_resolved())
	failures += int(not _test_rejects_string_expressions())
	failures += int(not _test_rejects_trailing_content())
	failures += int(not _test_multiline_strings_are_preserved())
	failures += int(not _test_circular_aliases())
	failures += int(not _test_rejects_expressions())
	failures += int(not _test_rejects_class_collisions())
	failures += int(not _test_detects_declarations_before_multiline_strings())
	failures += int(not _test_door_header_priority())
	failures += int(not _test_duplicate_class_aliases())
	failures += int(not _test_direct_reference_targets())
	failures += int(not _test_single_quoted_and_escaped_strings())
	failures += int(not _test_header_shadowing_metadata())
	if failures == 0:
		print("GATE++ private aliases: all tests passed.")
		return 0
	push_error("GATE++ private aliases: %d test(s) failed." % failures)
	return 1


func _test_direct_alias() -> bool:
	var result := Resolver.resolve("uid://675747 aka CurrencyUID\nvar id = CurrencyUID")
	return _report("resolves direct UID aliases", bool(result.get("success", false)) and String(result.get("output", "")).contains('var id = uid://675747'))


func _test_declaration_order() -> bool:
	var result := Resolver.resolve("var before = CurrencyUID\nuid://675747 aka CurrencyUID\nvar after = CurrencyUID")
	var output := String(result.get("output", ""))
	return _report("does not make aliases visible before their declarations", bool(result.get("success", false)) and output.contains("var before = CurrencyUID") and output.contains("var after = uid://675747"))


func _test_declaration_alias() -> bool:
	var source := "var health aka HP: int = 10\nfunc calculate_damage aka CalculateDamage(amount: int) -> int:\n\treturn amount\nvar current = HP\nvar callback = CalculateDamage"
	var result := Resolver.resolve(source)
	var output := String(result.get("output", ""))
	return _report("preserves declarations and creates declaration aliases", bool(result.get("success", false)) and output.contains("var health: int = 10") and output.contains("func calculate_damage(amount: int) -> int:") and output.contains("var current = health") and output.contains("var callback = calculate_damage"))


func _test_ignores_strings_and_comments() -> bool:
	var source := "var text = \"aka FakeAlias\" # CurrencyUID\n# uid://123 aka CommentAlias\nuid://675747 aka CurrencyUID\nvar value = CurrencyUID"
	var result := Resolver.resolve(source)
	var output := String(result.get("output", ""))
	return _report("does not replace aliases in strings or comments", bool(result.get("success", false)) and output.contains('var text = "aka FakeAlias" # CurrencyUID') and output.contains("var value = uid://675747") and output.contains("aka FakeAlias") and output.contains("CommentAlias"))


func _test_alias_chaining() -> bool:
	var result := Resolver.resolve("uid://675747 aka CurrencyUID\nCurrencyUID aka MainCurrency\nvar id = MainCurrency")
	return _report("resolves alias chains and warns", bool(result.get("success", false)) and String(result.get("output", "")).contains("var id = uid://675747") and result.get("warnings", []).size() == 1)


func _test_forward_alias_is_not_resolved() -> bool:
	var result := Resolver.resolve("LaterAlias aka EarlierAlias\nuid://675747 aka LaterAlias\nvar value = EarlierAlias")
	return _report("does not resolve aliases declared later", bool(result.get("success", false)) and String(result.get("output", "")).contains("var value = LaterAlias"))


func _test_rejects_string_expressions() -> bool:
	var result := Resolver.resolve("\"first\" + \"second\" aka Combined")
	return _report("rejects string concatenation as an alias target", not bool(result.get("success", false)))


func _test_rejects_trailing_content() -> bool:
	var result := Resolver.resolve("uid://675747 aka CurrencyUID unexpected")
	return _report("rejects unexpected content after a direct alias", not bool(result.get("success", false)))


func _test_multiline_strings_are_preserved() -> bool:
	var source := "var text = \"\"\"\nCurrencyUID\n\"\"\"\nuid://675747 aka CurrencyUID\nvar value = CurrencyUID"
	var result := Resolver.resolve(source)
	var output := String(result.get("output", ""))
	return _report("does not replace alias names inside multiline strings", bool(result.get("success", false)) and output.contains("\"\"\"\nCurrencyUID\n\"\"\"") and output.contains("var value = uid://675747"))


func _test_circular_aliases() -> bool:
	var result := Resolver.resolve("Second aka First\nFirst aka Second")
	return _report("rejects circular aliases", not bool(result.get("success", false)) and String(result.get("message", "")).contains("Circular"))


func _test_rejects_expressions() -> bool:
	var result := Resolver.resolve("(10 + 20) aka MyValue")
	return _report("rejects expression targets", not bool(result.get("success", false)))



func _test_rejects_class_collisions() -> bool:
	var result := Resolver.resolve("var CurrencyUID: int\nuid://675747 aka CurrencyUID")
	return _report("rejects aliases that collide with class declarations", not bool(result.get("success", false)) and String(result.get("message", "")).contains("conflicts"))


func _test_detects_declarations_before_multiline_strings() -> bool:
	var source := "var CurrencyUID = \"\"\"\ntext\n\"\"\"\nuid://675747 aka CurrencyUID"
	var result := Resolver.resolve(source)
	return _report("detects class declarations whose values contain multiline strings", not bool(result.get("success", false)))


func _test_door_header_priority() -> bool:
	var source := "uid://111 aka Shared\nuid://222 aka Shared\nuid://333 aka Shared\nvar value = Shared"
	var origins: Array = [
		{"source": "res://first.door", "line": 1},
		{"source": "res://second.door", "line": 1},
		{"source": "res://class.gatepp", "line": 1},
		{"source": "res://class.gatepp", "line": 2}
	]
	var result := Resolver.resolve(source, origins)
	return _report("prioritizes class aliases, then the first Door Header", bool(result.get("success", false)) and String(result.get("output", "")).contains("var value = uid://333") and not String(result.get("output", "")).contains("aka") and result.get("warnings", []).size() == 2)


func _test_duplicate_class_aliases() -> bool:
	var result := Resolver.resolve("uid://111 aka Shared\nuid://222 aka Shared")
	return _report(
		"rejects duplicate aliases declared by the same class",
		not bool(result.get("success", false))
		and String(result.get("message", "")).contains("Duplicate class alias")
	)


func _test_direct_reference_targets() -> bool:
	var source := "CurrencyResource.Path[0] aka ResourceEntry\nvar a = ResourceEntry"
	var result := Resolver.resolve(source)
	return _report(
		"accepts direct member and indexed reference targets",
		bool(result.get("success", false))
		and String(result.get("output", "")).contains("var a = CurrencyResource.Path[0]")
	)


func _test_single_quoted_and_escaped_strings() -> bool:
	var source := "uid://675747 aka CurrencyUID\nvar single = 'CurrencyUID'\nvar escaped = \\"CurrencyUID\\\" # CurrencyUID\nvar actual = CurrencyUID"
	var result := Resolver.resolve(source)
	var output := String(result.get("output", ""))
	return _report(
		"preserves single-quoted, escaped, and commented alias-like text",
		bool(result.get("success", false))
		and output.contains("var single = 'CurrencyUID'")
		and output.contains('var escaped = \\"CurrencyUID\\\" # CurrencyUID')
		and output.contains("var actual = uid://675747")
	)


func _test_header_shadowing_metadata() -> bool:
	var source := "uid://111 aka Shared\nuid://222 aka Shared\nvar value = Shared"
	var origins: Array = [
		{"source": "res://first.door", "line": 4},
		{"source": "res://second.door", "line": 9},
		{"source": "res://class.gatepp", "line": 1}
	]
	var result := Resolver.resolve(source, origins)
	var declarations: Array = result.get("alias_declarations", [])
	var warning_diagnostics: Array = result.get("warning_diagnostics", [])
	return _report(
		"retains first-header alias origin and reports later-header shadowing",
		bool(result.get("success", false))
		and String(result.get("output", "")).contains("var value = uid://111")
		and declarations.size() == 1
		and int(declarations[0].get("line", 0)) == 1
		and bool(declarations[0].get("is_header", false))
		and warning_diagnostics.size() == 1
		and String(warning_diagnostics[0].get("message", "")).contains("earlier header")
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
