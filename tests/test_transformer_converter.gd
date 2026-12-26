extends SceneTree

const Converter := preload("res://addons/gatepp/compiler/transformer_converter.gd")
const Transformer := preload("res://addons/gatepp/runtime/transformer.gd")
const BigInteger := preload("res://addons/gatepp/runtime/big_int.gd")
const Builder := preload("res://addons/gatepp/compiler/builder.gd")

const TEST_ROOT := "user://gatepp_transformer_tests"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _test_indentation_syntax())
	failures += int(not _test_builder_integration())
	failures += int(not _test_generated_script_executes())
	failures += int(not _test_c_block_syntax())
	failures += int(not _test_modes_and_defaults())
	failures += int(not _test_float_multiplier_parts())
	failures += int(not _test_float_digit_splitting())
	failures += int(not _test_string_whitespace_parts())
	failures += int(not _test_bigint_parts())
	failures += int(not _test_additive_and_whole())
	failures += int(not _test_ranges())
	failures += int(not _test_inheritance_and_fallback())
	failures += int(not _test_runtime_mapping_changes())
	failures += int(not _test_missing_fallback())
	failures += int(not _test_overlapping_ranges())
	failures += int(not _test_invalid_header())
	failures += int(not _test_invalid_inheritance())
	if failures == 0:
		print("GATE++ Transformers: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ Transformers: %d test(s) failed." % failures)
		quit(1)


func _test_indentation_syntax() -> bool:
	var source := "transformer part String rarity -> int:\n\t\"common\" -> 1\n\t\"rare\": 3\n\telse -> 0\n\nfunc read():\n\treturn rarity.transform(\"common rare\")"
	var result := Converter.convert(source)
	return _report("traditional Transformer syntax", bool(result.get("success", false)) and String(result.output).contains("var rarity = GATEPPTransformer.new") and String(result.output).contains("func read()"))



func _test_builder_integration() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_ROOT))
	var source_path := TEST_ROOT.path_join("rarity.gatepp")
	var file := FileAccess.open(source_path, FileAccess.WRITE)
	if file == null:
		return _report("Transformer build pipeline integration", false)
	file.store_string("transformer part String rarity -> int:\n\t\"common\" -> 1\n\t\"rare\" -> 3\n\telse -> 0\n")
	file.close()
	var error := Builder.build_file(source_path, TEST_ROOT)
	var output_path := TEST_ROOT.path_join("gatepp_build/rarity.gate")
	var output := FileAccess.get_file_as_string(output_path) if FileAccess.file_exists(output_path) else ""
	return _report(
		"Transformer declarations are lowered by the build pipeline",
		error == OK and output.contains("GATEPPTransformer.new") and not output.contains("transformer part")
	)



func _test_generated_script_executes() -> bool:
	var source := "transformer part String rarity -> int:\n\t\"common\" -> 1\n\t\"rare\" -> 3\n\telse -> 0\nfunc read_rarity() -> int:\n\treturn rarity.transform(\"common rare\")"
	var result := Converter.convert(source)
	if not bool(result.get("success", false)):
		return _report("generated Transformer GDScript executes", false)
	var script := GDScript.new()
	script.source_code = "extends RefCounted\nconst GATEPPTransformer = preload(\"res://addons/gatepp/runtime/transformer.gd\")\n" + String(result.output)
	var compile_error := script.reload()
	if compile_error != OK:
		return _report("generated Transformer GDScript executes", false)
	var instance: RefCounted = script.new()
	return _report("generated Transformer GDScript executes", int(instance.call("read_rarity")) == 13)


func _test_c_block_syntax() -> bool:
	var source := "transformer part float int ai_model {\n\t3.0 -> 2\n\t4.0 -> 5\n\telse -> 7\n}\nfunc read():\n\treturn ai_model.transform(3.0)"
	var result := Converter.convert(source)
	return _report("optional C-block Transformer syntax", bool(result.get("success", false)) and String(result.output).contains("var ai_model = GATEPPTransformer.new") and String(result.output).contains("func read()"))


func _test_modes_and_defaults() -> bool:
	var source := "transformer whole ai_model -> int:\n\t3 -> 2\n\telse -> 7"
	var result := Converter.convert(source)
	return _report("whole mode and inferred input type", bool(result.get("success", false)) and String(result.output).contains('"int", "int"'))


func _test_float_multiplier_parts() -> bool:
	var mappings: Array[Dictionary] = [
		{"key": 3, "value": 2.0, "multiplier": true},
		{"key": 4, "value": 4.2, "multiplier": true}
	]
	var fallback := {"value": 7.0, "multiplier": true}
	var part := Transformer.new("part", "int", "float", mappings, fallback)
	return _report("float multiplier part concatenation", is_equal_approx(float(part.transform(34)), 616.8) and is_equal_approx(float(part.transform(43)), 1686.0))





func _test_float_digit_splitting() -> bool:
	var mappings: Array[Dictionary] = [
		{"key": 3, "value": 1, "multiplier": false},
		{"key": 4, "value": 2, "multiplier": false},
		{"key": 5, "value": 3, "multiplier": false}
	]
	var transformer := Transformer.new("part", "float", "int", mappings, {"value": 0, "multiplier": false})
	return _report("float inputs split into digits while ignoring the decimal point", int(transformer.transform(34.5)) == 123)


func _test_string_whitespace_parts() -> bool:
	var mappings: Array[Dictionary] = [
		{"key": "common", "value": 1, "multiplier": false},
		{"key": "rare", "value": 3, "multiplier": false},
		{"key": "legendary", "value": 4, "multiplier": false}
	]
	var transformer := Transformer.new("part", "String", "int", mappings, {"value": 0, "multiplier": false})
	return _report("String parts split on spaces, tabs, and newlines", int(transformer.transform("common\trare\nlegendary")) == 134)


func _test_bigint_parts() -> bool:
	var mappings: Array[Dictionary] = [
		{"key": 3, "value": BigInteger.new(6), "multiplier": false},
		{"key": 4, "value": BigInteger.new(16), "multiplier": false}
	]
	var transformer := Transformer.new("part", "BigInt", "BigInt", mappings, {"value": BigInteger.new(0), "multiplier": false})
	var result: Variant = transformer.transform(BigInteger.new("34"))
	return _report("BigInt input and output split and concatenate digits", result is Object and result.as_string() == "616")


func _test_additive_and_whole() -> bool:
	var mappings: Array[Dictionary] = [
		{"key": 3, "value": 2.0, "multiplier": true},
		{"key": 4, "value": 4.2, "multiplier": true}
	]
	var fallback := {"value": 7.0, "multiplier": true}
	var additive := Transformer.new("additive", "int", "float", mappings, fallback)
	var whole := Transformer.new("whole", "int", "float", mappings, fallback)
	return _report("additive and whole multiplier behavior", is_equal_approx(float(additive.transform(34)), 22.8) and is_equal_approx(float(additive.transform(43)), 22.8) and is_equal_approx(float(whole.transform(34)), 238.0) and is_equal_approx(float(whole.transform(43)), 301.0))


func _test_ranges() -> bool:
	var mappings: Array[Dictionary] = [
		{"range": true, "from": 3.0, "to": 4.0, "value": 2, "multiplier": false}
	]
	var transformer := Transformer.new("whole", "float", "int", mappings, {"value": 7, "multiplier": false})
	return _report("inclusive numeric range mapping", int(transformer.transform(3.0)) == 2 and int(transformer.transform(4.0)) == 2 and int(transformer.transform(4.1)) == 7)


func _test_inheritance_and_fallback() -> bool:
	var parent := Transformer.new("part", "int", "int", [{"key": 3, "value": 2, "multiplier": false}], {"value": 7, "multiplier": false})
	var child := Transformer.new("part", "int", "int", [{"key": 5, "value": 9, "multiplier": false}], {"value": 4, "multiplier": false}, parent)
	return _report("inherit explicit mappings while retaining child fallback", int(child.transform(3)) == 2 and int(child.transform(5)) == 9 and int(child.transform(8)) == 4)


func _test_runtime_mapping_changes() -> bool:
	var transformer := Transformer.new("whole", "int", "int", [{"key": 3, "value": 2, "multiplier": false}], {"value": 7, "multiplier": false})
	transformer.set_map(3, 9)
	return _report("get_map and set_map update explicit mappings only", int(transformer.get_map(3)) == 9 and int(transformer.transform(3)) == 9 and int(transformer.transform(8)) == 7)


func _test_missing_fallback() -> bool:
	var result := Converter.convert("transformer part int test -> int:\n\t3 -> 2")
	return _report("missing fallback is rejected", not bool(result.get("success", false)) and String(result.get("message", "")).contains("else fallback"))


func _test_overlapping_ranges() -> bool:
	var source := "transformer whole float test -> int:\n\t1.0-3.0 -> 10\n\t3.0-5.0 -> 20\n\telse -> 0"
	var result := Converter.convert(source)
	return _report("overlapping inclusive ranges are rejected", not bool(result.get("success", false)) and String(result.get("message", "")).contains("overlap"))


func _test_invalid_header() -> bool:
	var result := Converter.convert("transformer unknown int test -> int:\n\telse -> 0")
	return _report("invalid Transformer mode is rejected", not bool(result.get("success", false)))




func _test_invalid_inheritance() -> bool:
	var source := "transformer whole int child -> int:\n\tsuper.missing_parent\n\telse -> 0"
	var result := Converter.convert(source)
	return _report("unknown Transformer inheritance is rejected", not bool(result.get("success", false)) and String(result.get("message", "")).contains("inheritance"))

func _report(label: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", label)
	else:
		push_error("FAIL: ", label)
	return passed
