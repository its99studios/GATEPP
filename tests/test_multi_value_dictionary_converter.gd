extends SceneTree

const Converter := preload("res://addons/gatepp/compiler/multi_value_dictionary_converter.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _expect(
		"flattened initializer",
		"var inventory: Dictionary[String: int, bool] = { \"Gold\": 10, true, \"Potion\": 2, false }",
		"var inventory: Dictionary = { \"Gold\": [10, true], \"Potion\": [2, false] }"
	))
	failures += int(not _expect(
		"array initializer remains valid",
		"var inventory: Dictionary[String: int, bool] = { \"Gold\": [10, true] }",
		"var inventory: Dictionary = { \"Gold\": [10, true] }"
	))
	failures += int(not _expect(
		"single-value typed dictionary",
		"var scores: Dictionary[String: int] = { \"Harley\": 100 }",
		"var scores: Dictionary[String, int] = { \"Harley\": 100 }"
	))
	failures += int(not _expect(
		"empty initializer",
		"var inventory: Dictionary[String: int, bool] = {}",
		"var inventory: Dictionary = {}"
	))
	failures += int(not _expect(
		"annotation without initializer",
		"func get_inventory() -> Dictionary[String: int, bool]:",
		"func get_inventory() -> Dictionary:"
	))
	failures += int(not _expect_failure(
		"wrong flattened value count",
		"var inventory: Dictionary[String: int, bool] = { \"Gold\": 10 }"
	))
	failures += int(not _expect_failure(
		"empty value type",
		"var inventory: Dictionary[String: int, ]"
	))

	failures += int(not _expect(
		"first value access",
		"var players: Dictionary[String: int, String] = {}\nplayers[\"Harley\"]",
		"var players: Dictionary = {}\nplayers[\"Harley\"][0]"
	))
	failures += int(not _expect(
		"indexed value access",
		"var players: Dictionary[String: int, String] = {}\nplayers[\"Harley\", 1]",
		"var players: Dictionary = {}\nplayers[\"Harley\"][1]"
	))
	failures += int(not _expect(
		"all values access",
		"var players: Dictionary[String: int, String] = {}\nplayers[\"Harley\"].all()",
		"var players: Dictionary = {}\nplayers[\"Harley\"]"
	))
	failures += int(not _expect(
		"all values access",
		"var players: Dictionary[String: int, String] = {}\nplayers[\"Harley\"].all().duplicate()",
		"var players: Dictionary = {}\nplayers[\"Harley\"].duplicate()"
	))
	failures += int(not _expect_failure(
		"all values access is terminal",
		"var players: Dictionary[String: int, String] = {}\nplayers[\"Harley\"].all()[1]"
	))
	failures += int(not _expect_contains(
		"whole-entry assignment uses runtime validation",
		"var players: Dictionary[String: int, String] = {}\nplayers[\"Harley\"] = [120, \"Knight\"]",
		"_gatepp_set_multi_value_entry(players, \"Harley\", [120, \"Knight\"], [\"int\", \"String\"], \"String\")"
	))
	failures += int(not _expect_contains(
		"indexed assignment uses runtime validation",
		"var players: Dictionary[String: int, String] = {}\nplayers[\"Harley\", 1] = \"Knight\"",
		"_gatepp_set_multi_value_item(players, \"Harley\", 1, \"Knight\", [\"int\", \"String\"], \"String\")"
	))
	failures += int(not _expect_contains(
		"assignment helpers validate runtime types",
		"var players: Dictionary[String: int, String] = {}\nplayers[\"Harley\"] = [120, \"Knight\"]",
		"_gatepp_matches_multi_value_type"
	))
	failures += int(not _expect(
		"ordinary dictionary access unchanged",
		"var ordinary: Dictionary = {}\nordinary[\"Harley\"]",
		"var ordinary: Dictionary = {}\nordinary[\"Harley\"]"
	))

	if failures == 0:
		print("GATE++ multi-value dictionaries: converter tests passed.")
		quit(0)
	else:
		push_error("GATE++ multi-value dictionaries: %d test(s) failed." % failures)
		quit(1)


func _expect(test_name: String, source: String, expected: String) -> bool:
	var result := Converter.convert(source)
	var actual := String(result.get("output", ""))
	if bool(result.get("success", false)) and actual == expected:
		print("PASS: ", test_name)
		return true
	push_error("FAIL: %s\nExpected:\n%s\nActual:\n%s\nMessage: %s" % [test_name, expected, actual, result.get("message", "")])
	return false


func _expect_contains(test_name: String, source: String, expected: String) -> bool:
	var result := Converter.convert(source)
	var actual := String(result.get("output", ""))
	if bool(result.get("success", false)) and actual.contains(expected):
		print("PASS: ", test_name)
		return true
	push_error("FAIL: %s\nExpected output to contain:\n%s\nActual:\n%s\nMessage: %s" % [test_name, expected, actual, result.get("message", "")])
	return false


func _expect_failure(test_name: String, source: String) -> bool:
	var result := Converter.convert(source)
	if not bool(result.get("success", false)):
		print("PASS: ", test_name)
		return true
	push_error("FAIL: %s\nExpected a conversion error, got:\n%s" % [test_name, result.get("output", "")])
	return false
