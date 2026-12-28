extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const Navigation := preload("res://addons/gatepp/editor/lsp_navigation.gd")
const Positions := preload("res://addons/gate/editor/lsp_positions.gd")

const SOURCE_PATH := "user://gatepp_alias_lsp.gatepp"


func run() -> int:
	var failures := 0
	failures += int(not _test_alias_definition())
	failures += int(not _test_alias_references())
	failures += int(not _test_alias_rename())
	failures += int(not _test_ignores_strings_and_comments())
	if failures == 0:
		print("GATE++ alias LSP navigation: all tests passed.")
		return 0
	push_error("GATE++ alias LSP navigation: %d test(s) failed." % failures)
	return 1


func _source() -> String:
	return "uid://675747 aka CurrencyUID\nvar currency_id = CurrencyUID\nfunc get_currency():\n\treturn CurrencyUID"



func _test_alias_definition() -> bool:
	var source := _source()
	var overlays := {SOURCE_PATH: source}
	var definition: Variant = Navigation.definition(
		SOURCE_PATH, source, {"line": 1, "character": 20}, overlays, Positions.UTF16
	)
	return _report(
		"navigates alias usages to their alias declarations",
		definition is Dictionary
		and String(definition.get("uri", "")).contains("gatepp_alias_lsp.gatepp")
		and int(definition.get("range", {}).get("start", {}).get("line", -1)) == 0
	)


func _test_alias_references() -> bool:
	var source := _source()
	var overlays := {SOURCE_PATH: source}
	var references := Navigation.references(
		SOURCE_PATH, source, {"line": 1, "character": 20}, overlays, Positions.UTF16, true
	)
	return _report("finds alias declaration and usages", references.size() == 3)


func _test_ignores_strings_and_comments() -> bool:
	var source := _source() + "\nvar text = \"CurrencyUID\" # CurrencyUID\nvar block = \"\"\"\nCurrencyUID\n\"\"\""
	var overlays := {SOURCE_PATH: source}
	var string_references := Navigation.references(
		SOURCE_PATH, source, {"line": 4, "character": 15}, overlays, Positions.UTF16, true
	)
	var edit: Variant = Navigation.rename(
		SOURCE_PATH, source, {"line": 1, "character": 20}, overlays, Positions.UTF16, "MoneyUID"
	)
	var changes: Dictionary = edit.get("changes", {}) if edit is Dictionary else {}
	var uri := "file://" + ProjectSettings.globalize_path(SOURCE_PATH).replace(" ", "%20")
	var edits: Array = changes.get(uri, [])
	return _report(
		"ignores alias-like text in strings and comments during navigation",
		string_references.is_empty() and edits.size() == 3
	)


func _test_alias_rename() -> bool:
	var source := _source()
	var overlays := {SOURCE_PATH: source}
	var edit: Variant = Navigation.rename(
		SOURCE_PATH, source, {"line": 1, "character": 20}, overlays, Positions.UTF16, "MoneyUID"
	)
	if not (edit is Dictionary):
		return _report("renames alias declarations and usages", false)
	var changes: Dictionary = edit.get("changes", {})
	var uri := "file://" + ProjectSettings.globalize_path(SOURCE_PATH).replace(" ", "%20")
	var edits: Array = changes.get(uri, [])
	return _report(
		"renames alias declarations and usages",
		edits.size() == 3 and String(edits[0].get("newText", "")) == "MoneyUID"
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
