extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const Navigation := preload("res://addons/gatepp/editor/lsp_navigation.gd")
const Features := preload("res://addons/gatepp/editor/lsp_features.gd")
const Positions := preload("res://addons/gate/editor/lsp_positions.gd")

const SOURCE_PATH := "user://gatepp_alias_lsp.gatepp"
const MULTI_PRIMARY_PATH := "user://gatepp_alias_multi_primary.gatepp"
const MULTI_MEMBER_PATH := "user://gatepp_alias_multi_member.gatepp"
const SHARED_HEADER_PATH := "user://gatepp_alias_shared.door"
const SHARED_PARENT_HEADER_PATH := "user://gatepp_alias_parent.door"
const UNRELATED_CLASS_PATH := "user://gatepp_alias_unrelated.gatepp"
const SHARED_CONSUMER_A_PATH := "user://gatepp_alias_consumer_a.gatepp"
const SHARED_CONSUMER_B_PATH := "user://gatepp_alias_consumer_b.gatepp"


func run() -> int:
	var failures := 0
	failures += int(not _test_alias_definition())
	failures += int(not _test_alias_hover())
	failures += int(not _test_alias_semantic_tokens())
	failures += int(not _test_alias_references())
	failures += int(not _test_declaration_order_navigation())
	failures += int(not _test_alias_rename())
	failures += int(not _test_ignores_strings_and_comments())
	failures += int(not _test_multi_file_alias_visibility())
	failures += int(not _test_shared_header_alias_scope())
	failures += int(not _test_class_alias_rename_collision())
	failures += int(not _test_header_alias_rename_collision())
	failures += int(not _test_unrelated_header_alias_scope())
	failures += int(not _test_aliases_are_not_inherited())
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


func _test_alias_hover() -> bool:
	var source := _source()
	var overlays := {SOURCE_PATH: source}
	var alias_hover: Variant = Features.hover(
		source, {"line": 0, "character": 19}, Positions.UTF16, SOURCE_PATH, overlays
	)
	var keyword_hover: Variant = Features.hover(
		source, {"line": 0, "character": 14}, Positions.UTF16, SOURCE_PATH, overlays
	)
	var alias_contents := String(alias_hover.get("contents", {}).get("value", "")) if alias_hover is Dictionary else ""
	var keyword_contents := String(keyword_hover.get("contents", {}).get("value", "")) if keyword_hover is Dictionary else ""
	return _report(
		"shows resolved alias hover on declaration and documents aka",
		alias_contents.contains("uid://675747")
		and keyword_contents.contains("compile-time alias")
	)


func _test_alias_semantic_tokens() -> bool:
	var source := _source()
	var overlays := {SOURCE_PATH: source}
	var tokens := Features.semantic_tokens(source, SOURCE_PATH, overlays, Positions.UTF16)
	return _report(
		"semantically highlights alias declarations and references",
		tokens.size() == 15
		and int(tokens[4]) == 1
		and int(tokens[9]) == 0
		and int(tokens[14]) == 0
	)

func _test_alias_references() -> bool:
	var source := _source()
	var overlays := {SOURCE_PATH: source}
	var references := Navigation.references(
		SOURCE_PATH, source, {"line": 1, "character": 20}, overlays, Positions.UTF16, true
	)
	return _report("finds alias declaration and usages", references.size() == 3)


func _test_declaration_order_navigation() -> bool:
	var source := "var before = CurrencyUID\n" + _source()
	var overlays := {SOURCE_PATH: source}
	var earlier_definition: Variant = Navigation.definition(
		SOURCE_PATH, source, {"line": 0, "character": 17}, overlays, Positions.UTF16
	)
	var earlier_references := Navigation.references(
		SOURCE_PATH, source, {"line": 0, "character": 17}, overlays, Positions.UTF16, true
	)
	var edit: Variant = Navigation.rename(
		SOURCE_PATH, source, {"line": 2, "character": 20}, overlays, Positions.UTF16, "MoneyUID"
	)
	var changes: Dictionary = edit.get("changes", {}) if edit is Dictionary else {}
	var uri := "file://" + ProjectSettings.globalize_path(SOURCE_PATH).replace(" ", "%20")
	var edits: Array = changes.get(uri, [])
	return _report(
		"respects declaration order in alias definition, references, and rename",
		earlier_definition == null and earlier_references.is_empty() and edits.size() == 3
	)


func _test_ignores_strings_and_comments() -> bool:
	var source := _source() + "\nvar text = \"CurrencyUID\" # CurrencyUID\nvar block = \"\"\"\nCurrencyUID\n\"\"\""
	var overlays := {SOURCE_PATH: source}
	var string_references := Navigation.references(
		SOURCE_PATH, source, {"line": 4, "character": 15}, overlays, Positions.UTF16, true
	)
	var string_hover: Variant = Features.hover(
		source, {"line": 4, "character": 15}, Positions.UTF16, SOURCE_PATH, overlays
	)
	var string_completions := Features.completion(
		source, {"line": 4, "character": 15}, Positions.UTF16, SOURCE_PATH, overlays
	)
	var edit: Variant = Navigation.rename(
		SOURCE_PATH, source, {"line": 1, "character": 20}, overlays, Positions.UTF16, "MoneyUID"
	)
	var changes: Dictionary = edit.get("changes", {}) if edit is Dictionary else {}
	var uri := "file://" + ProjectSettings.globalize_path(SOURCE_PATH).replace(" ", "%20")
	var edits: Array = changes.get(uri, [])
	return _report(
		"ignores alias-like text in strings and comments during navigation",
		string_references.is_empty() and string_hover == null and string_completions.is_empty() and edits.size() == 3
	)


func _test_multi_file_alias_visibility() -> bool:
	var primary := "@multi\nclass_name AliasMulti\nextends Node\nuid://675747 aka CurrencyUID"
	var member := "class_name AliasMulti\nvar value = CurrencyUID"
	var overlays := {
		MULTI_PRIMARY_PATH: primary,
		MULTI_MEMBER_PATH: member
	}
	var visible := Features._visible_aliases(member, 1, MULTI_MEMBER_PATH, overlays)
	var context := Navigation._alias_context(MULTI_MEMBER_PATH, member, overlays, "CurrencyUID")
	var scope := Navigation._alias_scope_paths(MULTI_MEMBER_PATH, context, overlays)
	var rename: Variant = Navigation.rename(
		MULTI_MEMBER_PATH, member, {"line": 1, "character": 20},
		overlays, Positions.UTF16, "MoneyUID"
	)
	var changes: Dictionary = rename.get("changes", {}) if rename is Dictionary else {}
	var primary_uri := "file://" + ProjectSettings.globalize_path(MULTI_PRIMARY_PATH).replace(" ", "%20")
	var member_uri := "file://" + ProjectSettings.globalize_path(MULTI_MEMBER_PATH).replace(" ", "%20")
	var primary_edits: Array = changes.get(primary_uri, [])
	var member_edits: Array = changes.get(member_uri, [])
	return _report(
		"resolves and renames private aliases across @multi class files",
		visible.get("CurrencyUID", "") == "uid://675747"
		and context.get("declaration_path", "") == MULTI_PRIMARY_PATH
		and scope.has(MULTI_PRIMARY_PATH)
		and scope.has(MULTI_MEMBER_PATH)
		and primary_edits.size() == 1
		and member_edits.size() == 1
	)


func _test_shared_header_alias_scope() -> bool:
	var header := "uid://675747 aka CurrencyUID"
	var parent_header := "include \"gatepp_alias_shared.door\"\nvar parent_value = CurrencyUID"
	var consumer_a := "include \"gatepp_alias_parent.door\"\nvar value = CurrencyUID"
	var consumer_b := "include \"gatepp_alias_shared.door\"\nvar total = CurrencyUID"
	var overlays := {
		SHARED_HEADER_PATH: header,
		SHARED_PARENT_HEADER_PATH: parent_header,
		SHARED_CONSUMER_A_PATH: consumer_a,
		SHARED_CONSUMER_B_PATH: consumer_b
	}
	var visible := Features._visible_aliases(consumer_a, 1, SHARED_CONSUMER_A_PATH, overlays)
	overlays[UNRELATED_CLASS_PATH] = "uid://999 aka CurrencyUID"
	var context := Navigation._alias_context(SHARED_CONSUMER_A_PATH, consumer_a, overlays, "CurrencyUID")
	var definition: Variant = Navigation.definition(
		SHARED_CONSUMER_A_PATH, consumer_a, {"line": 1, "character": 17},
		overlays, Positions.UTF16
	)
	var scope := Navigation._alias_scope_paths(SHARED_CONSUMER_A_PATH, context, overlays)
	var rename: Variant = Navigation.rename(
		SHARED_CONSUMER_A_PATH, consumer_a, {"line": 1, "character": 17},
		overlays, Positions.UTF16, "MoneyUID"
	)
	var changes: Dictionary = rename.get("changes", {}) if rename is Dictionary else {}
	var header_uri := "file://" + ProjectSettings.globalize_path(SHARED_HEADER_PATH).replace(" ", "%20")
	var parent_uri := "file://" + ProjectSettings.globalize_path(SHARED_PARENT_HEADER_PATH).replace(" ", "%20")
	var a_uri := "file://" + ProjectSettings.globalize_path(SHARED_CONSUMER_A_PATH).replace(" ", "%20")
	var b_uri := "file://" + ProjectSettings.globalize_path(SHARED_CONSUMER_B_PATH).replace(" ", "%20")
	var header_edits: Array = changes.get(header_uri, [])
	var parent_edits: Array = changes.get(parent_uri, [])
	var a_edits: Array = changes.get(a_uri, [])
	var b_edits: Array = changes.get(b_uri, [])
	return _report(
		"shares Door Header aliases across every including class",
		visible.get("CurrencyUID", "") == "uid://675747"
		and context.get("declaration_path", "") == SHARED_HEADER_PATH
		and definition is Dictionary
		and String(definition.get("uri", "")).contains("gatepp_alias_shared.door")
		and scope.has(SHARED_HEADER_PATH)
		and scope.has(SHARED_PARENT_HEADER_PATH)
		and scope.has(SHARED_CONSUMER_A_PATH)
		and scope.has(SHARED_CONSUMER_B_PATH)
		and header_edits.size() == 1
		and parent_edits.size() == 1
		and a_edits.size() == 1
		and b_edits.size() == 1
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


func _test_class_alias_rename_collision() -> bool:
	var source := "uid://675747 aka CurrencyUID\nvar MoneyUID: int\nvar value = CurrencyUID"
	var overlays := {SOURCE_PATH: source}
	var edit: Variant = Navigation.rename(
		SOURCE_PATH, source, {"line": 2, "character": 20},
		overlays, Positions.UTF16, "MoneyUID"
	)
	return _report(
		"rejects renaming a class-private alias into a class declaration",
		edit == null
	)


func _test_header_alias_rename_collision() -> bool:
	var header := "uid://675747 aka CurrencyUID"
	var consumer := "include \"gatepp_alias_shared.door\"\nvar MoneyUID: int\nvar value = CurrencyUID"
	var overlays := {
		SHARED_HEADER_PATH: header,
		SHARED_CONSUMER_A_PATH: consumer
	}
	var edit: Variant = Navigation.rename(
		SHARED_CONSUMER_A_PATH, consumer, {"line": 2, "character": 20},
		overlays, Positions.UTF16, "MoneyUID"
	)
	return _report(
		"rejects renaming a shared header alias into a consuming class declaration",
		edit == null
	)


func _test_unrelated_header_alias_scope() -> bool:
	var header := "uid://675747 aka CurrencyUID"
	var consumer := "include \"gatepp_alias_shared.door\"\nvar value = CurrencyUID"
	var unrelated := "uid://999 aka CurrencyUID\nvar unrelated = CurrencyUID"
	var overlays := {
		SHARED_HEADER_PATH: header,
		SHARED_CONSUMER_A_PATH: consumer,
		UNRELATED_CLASS_PATH: unrelated
	}
	var context := Navigation._alias_context(
		SHARED_CONSUMER_A_PATH, consumer, overlays, "CurrencyUID"
	)
	var scope := Navigation._alias_scope_paths(
		SHARED_CONSUMER_A_PATH, context, overlays
	)
	var edit: Variant = Navigation.rename(
		SHARED_CONSUMER_A_PATH, consumer, {"line": 1, "character": 17},
		overlays, Positions.UTF16, "MoneyUID"
	)
	var changes: Dictionary = edit.get("changes", {}) if edit is Dictionary else {}
	var unrelated_uri := "file://" + ProjectSettings.globalize_path(UNRELATED_CLASS_PATH).replace(" ", "%20")
	return _report(
		"keeps same-named aliases in unrelated classes outside a Door Header rename",
		not scope.has(UNRELATED_CLASS_PATH) and not changes.has(unrelated_uri)
	)


func _test_aliases_are_not_inherited() -> bool:
	var base_path := "user://gatepp_alias_base.gatepp"
	var derived_path := "user://gatepp_alias_derived.gatepp"
	var base := "class_name AliasBase\nuid://675747 aka CurrencyUID"
	var derived := "class_name AliasDerived\nextends AliasBase\nvar value = CurrencyUID"
	var overlays := {
		base_path: base,
		derived_path: derived
	}
	var visible := Features._visible_aliases(
		derived, 2, derived_path, overlays
	)
	return _report(
		"does not inherit class-private aliases through class inheritance",
		not visible.has("CurrencyUID")
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
