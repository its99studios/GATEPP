extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/multi_value_dictionary_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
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

	failures += int(not _expect_generated_script_runs())
	failures += int(not _expect_generated_dictionary_methods_work())
	failures += int(not _expect_generated_mutation_methods_work())
	failures += int(not _expect_generated_invalid_mutations_are_rejected())

	if failures == 0:
		print("GATE++ multi-value dictionaries: converter tests passed.")
		return 0
	else:
		push_error("GATE++ multi-value dictionaries: %d test(s) failed." % failures)
		return 1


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

func _expect_generated_script_runs() -> bool:
	var source := "var players: Dictionary[String: int, String] = {}\n"
	source += "func exercise() -> Array:\n"
	source += "\tplayers[\"Harley\"] = [120, \"Knight\"]\n"
	source += "\tplayers[\"Harley\", 1] = \"Mage\"\n"
	source += "\treturn players[\"Harley\"].all()\n"
	var result := Converter.convert(source)
	if not bool(result.get("success", false)):
		push_error("FAIL: generated script runtime test could not convert source: %s" % result.get("message", ""))
		return false

	var script := GDScript.new()
	script.source_code = "extends RefCounted\n" + String(result["output"])
	var compile_error := script.reload()
	if compile_error != OK:
		push_error("FAIL: generated multi-value Dictionary script did not compile.")
		return false

	var instance: RefCounted = script.new()
	var actual: Variant = instance.call("exercise")
	if actual == [120, "Mage"]:
		print("PASS: generated script compiles and assignments execute")
		return true
	push_error("FAIL: generated script returned %s; expected [120, \"Mage\"]." % [actual])
	return false



func _expect_generated_dictionary_methods_work() -> bool:
	var source := "var players: Dictionary[String: int, String] = {}\n"
	source += "func exercise_methods() -> bool:\n"
	source += "\tplayers[\"Harley\"] = [120, \"Knight\"]\n"
	source += "\tplayers[\"Mira\"] = [80, \"Mage\"]\n"
	source += "\tvar copied: Dictionary = players.duplicate(true)\n"
	source += "\tif copied.values() != [[120, \"Knight\"], [80, \"Mage\"]]:\n"
	source += "\t\treturn false\n"
	source += "\tif copied.keys() != [\"Harley\", \"Mira\"] or not copied.has(\"Harley\"):\n"
	source += "\t\treturn false\n"
	source += "\tvar iterated_keys: Array = []\n"
	source += "\tfor key in copied:\n"
	source += "\t\titerated_keys.append(key)\n"
	source += "\tif iterated_keys != [\"Harley\", \"Mira\"]:\n"
	source += "\t\treturn false\n"
	source += "\tif copied.get(\"Harley\") != [120, \"Knight\"]:\n"
	source += "\t\treturn false\n"
	source += "\tcopied.erase(\"Harley\")\n"
	source += "\tif copied.has(\"Harley\"):\n"
	source += "\t\treturn false\n"
	source += "\tcopied.clear()\n"
	source += "\treturn copied.is_empty() and players.has(\"Harley\")\n"
	var result := Converter.convert(source)
	if not bool(result.get("success", false)):
		push_error("FAIL: dictionary methods test could not convert source: %s" % result.get("message", ""))
		return false

	var script := GDScript.new()
	script.source_code = "extends RefCounted\n" + String(result["output"])
	if script.reload() != OK:
		push_error("FAIL: generated dictionary methods script did not compile.")
		return false

	var instance: RefCounted = script.new()
	if bool(instance.call("exercise_methods")):
		print("PASS: values, keys, iteration, get, duplicate, erase, and clear")
		return true
	push_error("FAIL: compatible dictionary methods did not preserve multi-value entries.")
	return false



func _expect_generated_mutation_methods_work() -> bool:
	var source := "var players: Dictionary[String: int, String] = {}\n"
	source += "func exercise_mutations() -> bool:\n"
	source += "\tplayers.merge({\"Harley\": [120, \"Knight\"], \"Mira\": [80, \"Mage\"]})\n"
	source += "\tplayers[\"Troy\"] = [60, \"Rogue\"]\n"
	source += "\tif players.get_or_add(\"Harley\", [0, \"Unknown\"]) != [120, \"Knight\"]:\n"
	source += "\t\treturn false\n"
	source += "\tif players.get_or_add(\"Troy\", [60, \"Rogue\"]) != [60, \"Rogue\"]:\n"
	source += "\t\treturn false\n"
	source += "\tvar replacement: Dictionary = {\"Ellie\": [95, \"Archer\"]}\n"
	source += "\tplayers.assign(replacement)\n"
	source += "\treturn players.size() == 1 and players[\"Ellie\"].all() == [95, \"Archer\"]\n"
	var result := Converter.convert(source)
	if not bool(result.get("success", false)):
		push_error("FAIL: mutation methods test could not convert source: %s" % result.get("message", ""))
		return false
	var output := String(result["output"])
	if not output.contains("_gatepp_merge_multi_value_dictionary") or not output.contains("_gatepp_assign_multi_value_dictionary") or not output.contains("_gatepp_get_or_add_multi_value_entry"):
		push_error("FAIL: mutating Dictionary methods were not routed through validation helpers.")
		return false
	var script := GDScript.new()
	script.source_code = "extends RefCounted\n" + output
	if script.reload() != OK:
		push_error("FAIL: generated mutation-method script did not compile.")
		return false
	var instance: RefCounted = script.new()
	if bool(instance.call("exercise_mutations")):
		print("PASS: merge, assign, and get_or_add preserve multi-value entries")
		return true
	push_error("FAIL: multi-value Dictionary mutation methods returned unexpected results.")
	return false



func _expect_generated_invalid_mutations_are_rejected() -> bool:
	var source := "var players: Dictionary[String: int, String] = {}\n"
	source += "func exercise_invalid_mutations() -> bool:\n"
	source += "\tplayers[\"Stable\"] = [10, \"Knight\"]\n"
	source += "\tplayers.merge({\"BadMerge\": [20, false]})\n"
	source += "\tif players.has(\"BadMerge\"):\n"
	source += "\t\treturn false\n"
	source += "\tvar invalid_replacement: Dictionary = {\"BadAssign\": [30, false]}\n"
	source += "\tplayers.assign(invalid_replacement)\n"
	source += "\tif players.size() != 1 or not players.has(\"Stable\"):\n"
	source += "\t\treturn false\n"
	source += "\tvar invalid_default: Variant = players.get_or_add(\"BadDefault\", [40, false])\n"
	source += "\tif invalid_default != null or players.has(\"BadDefault\"):\n"
	source += "\t\treturn false\n"
	source += "\tplayers[\"BadEntry\"] = [50, false]\n"
	source += "\tif players.has(\"BadEntry\"):\n"
	source += "\t\treturn false\n"
	source += "\tplayers[\"Stable\", 0] = \"NotAnInteger\"\n"
	source += "\treturn players[\"Stable\", 0] == 10 and players[\"Stable\"].all() == [10, \"Knight\"]\n"
	var result := Converter.convert(source)
	if not bool(result.get("success", false)):
		push_error("FAIL: invalid mutation test could not convert source: %s" % result.get("message", ""))
		return false
	var script := GDScript.new()
	script.source_code = "extends RefCounted\n" + String(result["output"])
	if script.reload() != OK:
		push_error("FAIL: generated invalid-mutation script did not compile.")
		return false
	var instance: RefCounted = script.new()
	if bool(instance.call("exercise_invalid_mutations")):
		print("PASS: invalid merge, assign, get_or_add, entry, and indexed mutations are rejected")
		return true
	push_error("FAIL: an invalid mutation changed the multi-value Dictionary.")
	return false
