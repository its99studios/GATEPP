extends SceneTree

const SymbolIndex := preload("res://addons/gatepp/editor/lsp_symbol_index.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _test_indexes_gdscript_declarations())
	failures += int(not _test_indexes_gatepp_function_syntax())
	failures += int(not _test_preserves_nested_symbols())
	failures += int(not _test_uses_unsaved_source())
	if failures == 0:
		print("GATE++ LSP symbol index: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ LSP symbol index: %d test(s) failed." % failures)
		quit(1)


func _source() -> String:
	return """class_name SymbolFixture
extends RefCounted

var health: int = 100
const MAX_HEALTH: int = 100
signal died

enum State { IDLE, RUNNING }

class Nested:
	var value: int = 0

void func heal(amount: int):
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
	var has_update := _has(symbols, "update", 12)
	var has_greet := _has(symbols, "greet", 12)
	return _report(
		"indexes return-type-first, tick, and brace-style functions using their written names",
		has_heal and has_update and has_greet,
		"heal=%s, update=%s, greet=%s" % [has_heal, has_update, has_greet]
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
