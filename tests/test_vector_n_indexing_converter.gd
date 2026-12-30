extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/vector_n_indexing_converter.gd")
const ShorthandConverter := preload("res://addons/gatepp/compiler/vector_shorthand_converter.gd")
const VectorNConverter := preload("res://addons/gatepp/compiler/vector_n_converter.gd")

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_reads())
	failures += int(not _test_assignments())
	failures += int(not _test_compound_assignments())
	failures += int(not _test_ignores_unrelated_indexing())
	if failures == 0:
		print("GATE++ VectorN indexing conversion: all tests passed.")
		return 0
	push_error("GATE++ VectorN indexing conversion: %d test(s) failed." % failures)
	return 1


func _test_reads() -> bool:
	var source := "var position := nf(1.0, 2.0, 3.0, 4.0, 5.0)\nvar duplicate := position\nvar first = position[0]\nvar fifth = position[index + 1]\nvar copied = duplicate[0]"
	var expected := "var position := VectorN.new(5, [1.0, 2.0, 3.0, 4.0, 5.0])\nvar duplicate := position\nvar first = position.get_component(0)\nvar fifth = position.get_component(index + 1)\nvar copied = duplicate.get_component(0)"
	return _report("converts indexed reads on inferred VectorN variables", _convert_pipeline(source) == expected)


func _test_assignments() -> bool:
	var source := "var values: VectorNi\nvalues[2] = 10"
	var expected := "var values: VectorNi\nvalues.set_component(2, 10)"
	return _report("converts indexed writes to set_component", _convert_pipeline(source) == expected)


func _test_compound_assignments() -> bool:
	var source := "var values: VectorN = nf(1.0, 2.0)\nvar other: VectorN\nvalues[1] += other[0]"
	var expected := "var values: VectorN = VectorN.new(2, [1.0, 2.0])\nvar other: VectorN\nvalues.set_component(1, values.get_component(1) + (other.get_component(0)))"
	return _report("converts compound indexed assignments", _convert_pipeline(source) == expected)


func _test_ignores_unrelated_indexing() -> bool:
	var source := "var values := [1, 2, 3]\nvar vector := ni(1, 2, 3)\nvar item = values[0]\nvar text = \"vector[1]\" # vector[2]"
	var expected := "var values := [1, 2, 3]\nvar vector := VectorNi.new(3, [1, 2, 3])\nvar item = values[0]\nvar text = \"vector[1]\" # vector[2]"
	return _report("leaves arrays, strings, and comments untouched", _convert_pipeline(source) == expected)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed


func _convert_pipeline(source: String) -> String:
	var output := ShorthandConverter.convert(source)
	output = VectorNConverter.convert(output)
	return Converter.convert(output)
