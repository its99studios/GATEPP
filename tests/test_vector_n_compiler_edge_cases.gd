extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const ConstructorConverter := preload("res://addons/gatepp/compiler/vector_n_converter.gd")
const IndexingConverter := preload("res://addons/gatepp/compiler/vector_n_indexing_converter.gd")
const OperatorConverter := preload("res://addons/gatepp/compiler/vector_n_operator_converter.gd")
const ShorthandConverter := preload("res://addons/gatepp/compiler/vector_shorthand_converter.gd")


func run() -> int:
	var failures := 0
	failures += int(not _test_nested_constructor_arguments())
	failures += int(not _test_comments_inside_constructor_arguments())
	failures += int(not _test_constructor_validation_boundaries())
	failures += int(not _test_nested_index_expressions_and_aliases())
	failures += int(not _test_indexed_assignment_expressions())
	failures += int(not _test_operator_precedence_and_chaining())
	failures += int(not _test_operator_strings_and_comments())
	if failures == 0:
		print("GATE++ VectorN compiler edge cases: all tests passed.")
		return 0
	push_error("GATE++ VectorN compiler edge cases: %d test(s) failed." % failures)
	return 1


func _test_nested_constructor_arguments() -> bool:
	var source := "VectorN(3: Vector2(1, 2).x, clampf(4.0, 0.0, 3.0), 5.0)\nnf(\") , (\", 2.0)"
	var expected := "VectorN.new(3, [Vector2(1, 2).x, clampf(4.0, 0.0, 3.0), 5.0])\nVectorN.new(2, [\") , (\", 2.0])"
	return _report("parses nested calls, commas, and delimiters inside strings", ConstructorConverter.convert(source) == expected)


func _test_comments_inside_constructor_arguments() -> bool:
	var source := "nf(1.0, # ) must not close the constructor\n 2.0)"
	var expected := "VectorN.new(2, [1.0, # ) must not close the constructor\n 2.0])"
	return _report("ignores parentheses inside comments while parsing constructors", ConstructorConverter.convert(source) == expected)


func _test_constructor_validation_boundaries() -> bool:
	var previous: Variant = ProjectSettings.get_setting("gatepp/vectors/max_dimensions", 128)
	ProjectSettings.set_setting("gatepp/vectors/max_dimensions", 4)
	var valid_min := ConstructorConverter.validate("VectorN(1: 1.0)")
	var valid_max := ConstructorConverter.validate("VectorN(4: 1.0, 2.0, 3.0, 4.0)")
	var invalid_zero := ConstructorConverter.validate("VectorN(0:)")
	var invalid_over := ConstructorConverter.validate("VectorN(5: 1, 2, 3, 4, 5)")
	var invalid_count := ConstructorConverter.validate("VectorNi(3: 1, 2)")
	var dynamic_dimension := ConstructorConverter.validate("VectorN(count: values...)")
	ProjectSettings.set_setting("gatepp/vectors/max_dimensions", previous)
	return _report(
		"validates minimum, maximum, overflow, and component counts",
		bool(valid_min.get("success", false))
		and bool(valid_max.get("success", false))
		and not bool(invalid_zero.get("success", true))
		and not bool(invalid_over.get("success", true))
		and not bool(invalid_count.get("success", true))
		and bool(dynamic_dimension.get("success", false))
	)


func _test_nested_index_expressions_and_aliases() -> bool:
	var source := "func read(vector: VectorN, indices: Array):\n\tvar duplicate := vector\n\tvar first = duplicate[indices[0]]\n\tvar nested = vector[indices[1] + indices[2]]\n\tvar array_value = indices[vector[0]]"
	var expected := "func read(vector: VectorN, indices: Array):\n\tvar duplicate := vector\n\tvar first = duplicate.get_component(indices[0])\n\tvar nested = vector.get_component(indices[1] + indices[2])\n\tvar array_value = indices[vector.get_component(0)]"
	return _report(
		"rewrites nested vector indexes in parameters, aliases, and array expressions",
		IndexingConverter.convert(source) == expected
	)


func _test_indexed_assignment_expressions() -> bool:
	var source := "var vector: VectorN\nvar other: VectorN\nvector[1] = other[0] + 2.0\nvector[2] *= other[1] # keep this comment"
	var expected := "var vector: VectorN\nvar other: VectorN\nvector.set_component(1, other.get_component(0) + 2.0)\nvector.set_component(2, vector.get_component(2) * (other.get_component(1))) # keep this comment"
	var converted := IndexingConverter.convert(source)
	return _report("rewrites indexed assignments and preserves trailing comments", converted == expected)


func _test_operator_precedence_and_chaining() -> bool:
	var source := "var a: VectorN\nvar b: VectorN\nvar c: VectorN\nvar chained = a + b + c\nvar nested = a + (b * 2.0)"
	var converted := OperatorConverter.convert(source)
	var chained_ok := converted.contains("a.add(b).add(c)")
	var nested_ok := converted.contains("a.add(b.multiply(2.0))")
	return _report("preserves precedence and chaining in vector operator expressions", chained_ok and nested_ok)


func _test_operator_strings_and_comments() -> bool:
	var source := "var a: VectorN\nvar b: VectorN\nvar text = \"a + b\" # a + b\nvar result = a + b"
	var expected := "var a: VectorN\nvar b: VectorN\nvar text = \"a + b\" # a + b\nvar result = a.add(b)"
	return _report("leaves strings and comments untouched during operator conversion", OperatorConverter.convert(source) == expected)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
