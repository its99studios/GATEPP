extends RefCounted

const SymbolIndex := preload("res://addons/gatepp/editor/lsp_symbol_index.gd")
const Navigation := preload("res://addons/gatepp/editor/lsp_navigation.gd")
const Positions := preload("res://addons/gate/editor/lsp_positions.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_indexes_gdscript_declarations())
	failures += int(not _test_indexes_gatepp_function_syntax())
	failures += int(not _test_indexes_transformer_declarations())
	failures += int(not _test_indexes_versioning_declarations())
	failures += int(not _test_resolves_transformer_inheritance())
	failures += int(not _test_preserves_nested_symbols())
	failures += int(not _test_reports_symbol_visibility())
	failures += int(not _test_uses_unsaved_source())
	if failures == 0:
		print("GATE++ LSP symbol index: all tests passed.")
		return 0
	else:
		push_error("GATE++ LSP symbol index: %d test(s) failed." % failures)
		return 1


func _source() -> String:
	return """class_name SymbolFixture
extends RefCounted

var health: int = 100
pub var public_health: int = 90
priv var secret_health: int = 10
const MAX_HEALTH: int = 100
signal died

enum State { IDLE, RUNNING }

class Nested:
	var value: int = 0

void func heal(amount: int):
	pass

pub void func visible_action():
	pass

priv void func hidden_action():
	pass

public func visible_alias():
	pass

private func hidden_alias():
	pass

tick void update(delta: float):
	pass

func void greet() {
	pass
}
"""


func _index() -> Dictionary:
	return SymbolIndex.of_document(
		"res://tests/symbol_fixture.gatepp",
		_source()
	)


func _test_indexes_gdscript_declarations() -> bool:
	var result := _index()
	if not bool(result.get("success", false)):
		return _report("indexes ordinary declarations", false, String(result.get("error", "")))
	var symbols: Array = result.get("symbols", [])
	return _report(
		"indexes class_name, variables, constants, signals and enums",
		_has(symbols, "SymbolFixture")
		and _has(symbols, "health")
		and _has(symbols, "MAX_HEALTH", 14)
		and _has(symbols, "died", 24)
		and _has(symbols, "State", 10)
	)


func _test_indexes_gatepp_function_syntax() -> bool:
	var result := _index()
	if not bool(result.get("success", false)):
		return _report("indexes GATE++ function declarations", false, String(result.get("error", "")))
	var symbols: Array = result.get("symbols", [])
	var has_heal := _has(symbols, "heal", 12)
	var has_update := _has(symbols, "update", 6)
	var has_greet := _has(symbols, "greet", 12)
	return _report(
		"distinguishes ordinary functions from tick methods while preserving written names",
		has_heal and has_update and has_greet,
		"heal=%s, update=%s, greet=%s" % [has_heal, has_update, has_greet]
	)



func _test_indexes_transformer_declarations() -> bool:
	var source := "transformer part String rarity -> int:\n\t\"common\" -> 1\n\telse -> 0\n"
	var result := SymbolIndex.of_document("res://tests/transformer_symbols.gatepp", source)
	if not bool(result.get("success", false)):
		return _report("indexes Transformer declarations", false, String(result.get("error", "")))
	var symbol := _find(result.get("symbols", []), "rarity", 25)
	return _report(
		"indexes Transformer declarations as named outline symbols",
		not symbol.is_empty() and String(symbol.get("detail", "")) == "Transformer"
	)




func _test_indexes_versioning_declarations() -> bool:
	var source := "versioning PhaseVer(P, M, m, p):\n\tformat = PM.m.p\n\tP.limit(a, b).then_remove()\n\tp.is_bump()"
	var result := SymbolIndex.of_document("res://tests/versioning_symbols.gatepp", source)
	if not bool(result.get("success", false)):
		return _report("indexes versioning declarations", false, String(result.get("error", "")))
	var symbol := _find(result.get("symbols", []), "PhaseVer", 3)
	var children: Array = symbol.get("children", []) if not symbol.is_empty() else []
	return _report(
		"indexes versioning declarations as named outline symbols without generated children",
		not symbol.is_empty()
		and String(symbol.get("detail", "")) == "Versioning"
		and children.is_empty(),
		"symbol=%s" % JSON.stringify(symbol)
	)


func _test_resolves_transformer_inheritance() -> bool:
	var source := "transformer whole int ai_model -> int:\n\t3 -> 2\n\telse -> 7\n\ntransformer whole int advanced_model -> int:\n\tsuper.ai_model\n\t5 -> 9\n\telse -> 4"
	var path := "res://tests/transformer_navigation.gatepp"
	var result: Variant = Navigation.definition(
		path,
		source,
		{"line": 5, "character": 8},
		{path: source},
		Positions.UTF16
	)
	return _report(
		"resolves super.Transformer references to their declarations",
		result is Dictionary
		and String(result.get("uri", "")).ends_with("transformer_navigation.gatepp")
		and int(result.get("range", {}).get("start", {}).get("line", -1)) == 0
	)


func _test_preserves_nested_symbols() -> bool:
	var result := _index()
	if not bool(result.get("success", false)):
		return _report("preserves nested symbol hierarchy", false, String(result.get("error", "")))
	var symbols: Array = result.get("symbols", [])
	var nested := _find(symbols, "Nested")
	var children: Array = nested.get("children", []) if not nested.is_empty() else []
	var state := _find(symbols, "State")
	var enum_children: Array = state.get("children", []) if not state.is_empty() else []
	var has_value := _has(children, "value")
	var has_idle := _has(enum_children, "IDLE", 22)
	var has_running := _has(enum_children, "RUNNING", 22)
	return _report(
		"keeps inner class members and enum members nested",
		has_value and has_idle and has_running,
		"value=%s, IDLE=%s, RUNNING=%s" % [has_value, has_idle, has_running]
	)




func _test_reports_symbol_visibility() -> bool:
	var result := _index()
	if not bool(result.get("success", false)):
		return _report("reports symbol visibility", false, String(result.get("error", "")))
	var symbols: Array = result.get("symbols", [])
	var public_variable := _find(symbols, "public_health")
	var private_variable := _find(symbols, "secret_health")
	var public_function := _find(symbols, "visible_action")
	var private_function := _find(symbols, "hidden_action")
	var public_alias := _find(symbols, "visible_alias")
	var private_alias := _find(symbols, "hidden_alias")
	var actual := {
		"public_health": String(public_variable.get("detail", "<missing>")),
		"secret_health": String(private_variable.get("detail", "<missing>")),
		"visible_action": String(public_function.get("detail", "<missing>")),
		"hidden_action": String(private_function.get("detail", "<missing>")),
		"visible_alias": String(public_alias.get("detail", "<missing>")),
		"hidden_alias": String(private_alias.get("detail", "<missing>"))
	}
	var passed: bool = (
		actual.public_health == "public"
		and actual.secret_health == "private"
		and actual.visible_action == "public"
		and actual.hidden_action == "private"
		and actual.visible_alias == "public"
		and actual.hidden_alias == "private"
	)
	return _report(
		"reports public/private visibility for variables and functions",
		passed,
		"actual details: %s" % JSON.stringify(actual)
	)

func _test_uses_unsaved_source() -> bool:
	var changed := _source().replace("var health: int = 100", "var stamina: int = 75")
	var result := SymbolIndex.of_document("res://tests/symbol_fixture.gatepp", changed)
	var symbols: Array = result.get("symbols", [])
	return _report(
		"indexes unsaved editor text rather than disk contents",
		bool(result.get("success", false)) and _has(symbols, "stamina") and not _has(symbols, "health")
	)


func _has(symbols: Array, name: String, kind: int = -1) -> bool:
	return not _find(symbols, name, kind).is_empty()


func _find(symbols: Array, name: String, kind: int = -1) -> Dictionary:
	for symbol in symbols:
		if not (symbol is Dictionary):
			continue
		if String(symbol.get("name", "")) == name and (kind < 0 or int(symbol.get("kind", 0)) == kind):
			return symbol
		var nested := _find(symbol.get("children", []), name, kind)
		if not nested.is_empty():
			return nested
	return {}


func _report(description: String, passed: bool, detail: String = "") -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description, " ", detail)
	return passed
