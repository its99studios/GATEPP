extends RefCounted

const Features := preload("res://addons/gatepp/editor/lsp_features.gd")
const Positions := preload("res://addons/gate/editor/lsp_positions.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _test_annotation_completion())
	failures += int(not _test_platform_annotation_completion_and_hover())
	failures += int(not _test_export_annotation_completion_and_hover())
	failures += int(not _test_alias_completion_and_hover())
	failures += int(not _test_transformer_completion_and_hover())
	failures += int(not _test_versioning_completion_and_hover())
	failures += int(not _test_version_runtime_completion())
	failures += int(not _test_vector_runtime_completion_and_hover())
	failures += int(not _test_vector_native_api_completion())
	failures += int(not _test_explicit_mode_completion())
	failures += int(not _test_parameter_grouping_and_function_constant_hover())
	failures += int(not _test_explicit_completion_and_hover())
	failures += int(not _test_modifier_completion())
	failures += int(not _test_annotation_hover())
	failures += int(not _test_modifier_hover())
	failures += int(not _test_language_feature_hover())
	failures += int(not _test_operator_hover())
	failures += int(not _test_node_reference_hover())
	failures += int(not _test_unicode_positions())
	if failures == 0:
		print("GATE++ LSP features: all tests passed.")
		return 0
	else:
		push_error("GATE++ LSP features: %d test(s) failed." % failures)
		return 1


func _test_annotation_completion() -> bool:
	var items := Features.completion("@", {"line": 0, "character": 1}, Positions.UTF16)
	var labels: Array[String] = []
	for item in items:
		labels.append(String(item.get("label", "")))
	return _report(
		"offers GATE++ annotations after @",
		"@multi" in labels
		and "@explicit" in labels
		and "@autoinit" in labels
		and "@autoload" in labels
		and "@autoload_force" in labels
		and "@tick_cycle" in labels
		and "@export_stats" in labels
	)




func _test_platform_annotation_completion_and_hover() -> bool:
	var expected := ["@win", "@mac", "@linux", "@android", "@ios"]
	var items := Features.completion("@", {"line": 0, "character": 1}, Positions.UTF16)
	var labels: Array[String] = []
	for item in items:
		labels.append(String(item.get("label", "")))
	var completions_ok := _contains_all(labels, expected)
	var hovers_ok := true
	for annotation in expected:
		var hover: Variant = Features.hover(
			annotation + " private func void platform_only():",
			{"line": 0, "character": 2},
			Positions.UTF16
		)
		if not (hover is Dictionary):
			hovers_ok = false
			break
		var documentation := String(hover.get("contents", {}).get("value", ""))
		if not documentation.contains("target platform") or not documentation.contains("transpilation"):
			hovers_ok = false
			break
	if not completions_ok:
		for annotation in expected:
			if not labels.has(annotation):
				print("MISSING PLATFORM COMPLETION: ", annotation)
	if not hovers_ok:
		for annotation in expected:
			var detail: Variant = Features.hover(
				annotation + " private func void platform_only():",
				{"line": 0, "character": 2},
				Positions.UTF16
			)
			print("PLATFORM HOVER ", annotation, ": ", detail)
	return _report(
		"completes and documents all five platform annotations",
		completions_ok and hovers_ok
	)


func _test_export_annotation_completion_and_hover() -> bool:
	var items := Features.completion("@", {"line": 0, "character": 1}, Positions.UTF16)
	var labels: Array[String] = []
	for item in items:
		labels.append(String(item.get("label", "")))
	var expected := [
		"@export", "@export_range", "@export_enum", "@export_flags",
		"@export_flags_2d_physics", "@export_flags_2d_render", "@export_flags_2d_navigation",
		"@export_flags_3d_physics", "@export_flags_3d_render", "@export_flags_3d_navigation",
		"@export_file", "@export_dir", "@export_global_file", "@export_global_dir",
		"@export_multiline", "@export_placeholder", "@export_node_path",
		"@export_exp_easing", "@export_color_no_alpha", "@export_custom", "@export_storage",
		"@export_group", "@export_subgroup", "@export_category"
	]
	var completions_ok := _contains_all(labels, expected)
	var hovers_ok := true
	for annotation in expected:
		var hover: Variant = Features.hover(annotation + " value: int", {"line": 0, "character": 2}, Positions.UTF16)
		if not (hover is Dictionary) or String(hover.get("contents", {}).get("value", "")).is_empty():
			hovers_ok = false
			break
	return _report(
		"completes and documents variable-level export and Inspector organization annotations",
		completions_ok and hovers_ok
	)


func _test_alias_completion_and_hover() -> bool:
	var source := "uid://675747 aka CurrencyUID\nvar id = Cur\nvar resource = CurrencyUID"
	var items := Features.completion(source, {"line": 1, "character": 12}, Positions.UTF16)
	var labels: Array[String] = []
	for item in items:
		labels.append(String(item.get("label", "")))
	var hover: Variant = Features.hover(source, {"line": 2, "character": 16}, Positions.UTF16)
	var local_passed := _report(
		"offers visible private aliases and documents their original targets",
		"CurrencyUID" in labels
		and hover is Dictionary
		and String(hover.get("contents", {}).get("value", "")).contains("uid://675747")
	)
	var header_source := "include \"aliases.door\"\nvar id = Cur"
	var header_overlays := {"user://aliases.door": "uid://123456 aka CurrencyUID"}
	var header_items := Features.completion(
		header_source, {"line": 1, "character": 12}, Positions.UTF16,
		"user://alias_consumer.gatepp", header_overlays
	)
	var header_labels: Array[String] = []
	for item in header_items:
		header_labels.append(String(item.get("label", "")))
	return local_passed and _report(
		"offers aliases imported from Door Headers after inclusion",
		"CurrencyUID" in header_labels
	)


func _test_transformer_completion_and_hover() -> bool:
	var items := Features.completion("transformer ", {"line": 0, "character": 11}, Positions.UTF16)
	var labels: Array[String] = []
	for item in items:
		labels.append(String(item.get("label", "")))
	var methods := Features.completion("rarity.", {"line": 0, "character": 7}, Positions.UTF16)
	var method_labels: Array[String] = []
	for item in methods:
		method_labels.append(String(item.get("label", "")))
	var declaration_hover: Variant = Features.hover("transformer part String rarity -> int:", {"line": 0, "character": 3}, Positions.UTF16)
	var mode_hover: Variant = Features.hover("transformer part String rarity -> int:", {"line": 0, "character": 13}, Positions.UTF16)
	var method_hover: Variant = Features.hover("rarity.transform(\"rare\")", {"line": 0, "character": 10}, Positions.UTF16)
	return _report(
		"offers Transformer modes and documents declarations, modes, and runtime methods",
		"part" in labels and "additive" in labels and "whole" in labels
		and "transform" in method_labels and "get_map" in method_labels and "set_map" in method_labels
		and declaration_hover is Dictionary
		and String(declaration_hover.get("contents", {}).get("value", "")).contains("runtime mapping object")
		and mode_hover is Dictionary
		and String(mode_hover.get("contents", {}).get("value", "")).contains("Splits an input")
		and method_hover is Dictionary
		and String(method_hover.get("contents", {}).get("value", "")).contains("Applies explicit mappings")
	)



func _test_versioning_completion_and_hover() -> bool:
	var items := Features.completion("versioning PhaseVer(P).", {"line": 0, "character": 23}, Positions.UTF16)
	var labels: Array[String] = []
	for item in items:
		labels.append(String(item.get("label", "")))
	var hover: Variant = Features.hover("versioning PhaseVer(P, M, m, p):", {"line": 0, "character": 2}, Positions.UTF16)
	var builtin_hover: Variant = Features.hover("var version: SemVer", {"line": 0, "character": 15}, Positions.UTF16)
	var bump_hover: Variant = Features.hover("version.bump()", {"line": 0, "character": 9}, Positions.UTF16)
	return _report(
		"offers versioning component methods and documents declarations, built-ins, and runtime methods",
		"limit" in labels and "optional" in labels and "no_reset" in labels
		and "is_bump" in labels and "then_remove" in labels
		and hover is Dictionary
		and String(hover.get("contents", {}).get("value", "")).contains("custom version system")
		and builtin_hover is Dictionary
		and String(builtin_hover.get("contents", {}).get("value", "")).contains("semantic version system")
		and bump_hover is Dictionary
		and String(bump_hover.get("contents", {}).get("value", "")).contains("Advances the configured default component")
	)


func _test_version_runtime_completion() -> bool:
	var typed_source := "var release: SemVer = SemVer(1.2.3)\nrelease."
	var runtime_items := Features.completion(typed_source, {"line": 1, "character": 8}, Positions.UTF16)
	var runtime_labels: Array[String] = []
	for item in runtime_items:
		runtime_labels.append(String(item.get("label", "")))
	var declaration_source := "versioning ReleaseVer(M, m, p):\n\t"
	var declaration_items := Features.completion(declaration_source, {"line": 1, "character": 1}, Positions.UTF16)
	var declaration_labels: Array[String] = []
	for item in declaration_items:
		declaration_labels.append(String(item.get("label", "")))
	return _report(
		"offers runtime version APIs for typed version values and declaration-body completions",
		"bump" in runtime_labels and "set_component" in runtime_labels
		and "set_version" in runtime_labels and "compare" in runtime_labels
		and "is_equal_to" in runtime_labels
		and "format" in declaration_labels and "accept_suffixes" in declaration_labels
		and "change" in declaration_labels and "breaking_change" in declaration_labels
	)



func _test_vector_runtime_completion_and_hover() -> bool:
	var typed_source := "var position: VectorN\nposition."
	var items := Features.completion(typed_source, {"line": 1, "character": 9}, Positions.UTF16)
	var labels: Array[String] = []
	for item in items:
		labels.append(String(item.get("label", "")))
	var inferred_source := "var position := nf(1.0, 2.0)\nposition."
	var inferred_items := Features.completion(inferred_source, {"line": 1, "character": 9}, Positions.UTF16)
	var inferred_labels: Array[String] = []
	for item in inferred_items:
		inferred_labels.append(String(item.get("label", "")))
	var constructor_items := Features.completion("nf", {"line": 0, "character": 2}, Positions.UTF16)
	var constructor_labels: Array[String] = []
	for item in constructor_items:
		constructor_labels.append(String(item.get("label", "")))
	var type_hover: Variant = Features.hover("var position: VectorN", {"line": 0, "character": 16}, Positions.UTF16)
	var shorthand_hover: Variant = Features.hover("var position := nf(1.0, 2.0)", {"line": 0, "character": 16}, Positions.UTF16)
	return _report(
		"offers VectorN APIs for typed and inferred receivers and documents vector types and shorthands",
		"get_component" in labels and "set_component" in labels
		and "normalized" in labels and "dot" in labels and "is_less_than" in labels
		and "get_component" in inferred_labels and "multiply" in inferred_labels
		and "VectorN" in constructor_labels and "VectorNi" in constructor_labels
		and "nf" in constructor_labels and "ni" in constructor_labels
		and type_hover is Dictionary
		and String(type_hover.get("contents", {}).get("value", "")).contains("arbitrary-dimensional floating-point vector")
		and shorthand_hover is Dictionary
		and String(shorthand_hover.get("contents", {}).get("value", "")).contains("Constructs a floating-point VectorN")
	)


func _test_vector_native_api_completion() -> bool:
	var float_items := Features.completion(
		"var position: VectorN\nposition.",
		{"line": 1, "character": 9},
		Positions.UTF16
	)
	var integer_items := Features.completion(
		"var position: VectorNi\nposition.",
		{"line": 1, "character": 9},
		Positions.UTF16
	)
	var static_items := Features.completion("VectorN.", {"line": 0, "character": 8}, Positions.UTF16)
	var float_labels: Array[String] = []
	var integer_labels: Array[String] = []
	var static_labels: Array[String] = []
	for item in float_items:
		float_labels.append(String(item.get("label", "")))
	for item in integer_items:
		integer_labels.append(String(item.get("label", "")))
	for item in static_items:
		static_labels.append(String(item.get("label", "")))
	var required_float := [
		"abs", "angle", "angle_to_point", "aspect", "bezier_derivative", "bezier_interpolate", "bounce", "ceil", "clamp", "clampf", "cross", "cubic_interpolate",
		"cubic_interpolate_in_time", "direction_to", "distance_squared_to",
		"distance_to", "dot", "floor", "inverse", "is_equal_approx",
		"is_finite", "is_normalized", "is_zero", "is_zero_approx", "length",
		"length_squared", "lerp", "limit_length", "max", "max_axis_index",
		"maxf", "min", "min_axis_index", "minf", "move_toward",
		"normalized", "octahedron_encode", "orthogonal", "outer", "posmod", "posmodv", "project", "reflect", "rotated",
		"round", "sign", "signed_angle_to", "slerp", "slide", "snapped", "snappedf",
		"angle_to"
	]
	var required_integer := [
		"abs", "aspect", "clamp", "clampi", "distance_squared_to", "distance_to",
		"is_zero", "length", "length_squared", "max", "max_axis_index", "maxi",
		"min", "min_axis_index", "mini", "sign", "snapped", "snappedi"
	]
	var required_static := ["from_angle", "octahedron_decode"]
	var all_completions := _contains_all(float_labels, required_float) and _contains_all(integer_labels, required_integer) and _contains_all(static_labels, required_static)
	var all_hovers := true
	for method_name in required_float:
		var source: String = "var position: VectorN\nposition." + method_name
		var hover: Variant = Features.hover(
			source,
			{"line": 1, "character": ("position." + method_name).length()},
			Positions.UTF16
		)
		if not (hover is Dictionary) or String(hover.get("contents", {}).get("value", "")).is_empty():
			all_hovers = false
			break
	for method_name in required_static:
		var source: String = "VectorN." + method_name
		var hover: Variant = Features.hover(source, {"line": 0, "character": source.length()}, Positions.UTF16)
		if not (hover is Dictionary) or String(hover.get("contents", {}).get("value", "")).is_empty():
			all_hovers = false
			break
	return _report(
		"offers native-compatible float and integer APIs with method hovers",
		all_completions and all_hovers
	)


func _contains_all(actual: Array, required: Array) -> bool:
	for label in required:
		if not actual.has(label):
			return false
	return true


func _test_explicit_mode_completion() -> bool:
	var items := Features.completion("@explicit(", {"line": 0, "character": 10}, Positions.UTF16)
	var labels: Array[String] = []
	for item in items:
		labels.append(String(item.get("label", "")))
	return _report("offers @explicit mode completions", "var" in labels and "func" in labels)


func _test_parameter_grouping_and_function_constant_hover() -> bool:
	var grouping: Variant = Features.hover("func damage(amount; bonus: int):", {"line": 0, "character": 18}, Positions.UTF16)
	var constant: Variant = Features.hover("const PRECISION: float = (", {"line": 0, "character": 6}, Positions.UTF16)
	var mapping: Variant = Features.hover("calculate_physics(): 0.001", {"line": 0, "character": 8}, Positions.UTF16)
	return _report(
		"explains parameter type grouping and function-specific constants",
		grouping is Dictionary
		and String(grouping.get("contents", {}).get("value", "")).contains("Parameter Type Grouping")
		and constant is Dictionary
		and String(constant.get("contents", {}).get("value", "")).contains("Function-Specific Constant Values")
		and mapping is Dictionary
		and String(mapping.get("contents", {}).get("value", "")).contains("compile-time values")
	)


func _test_explicit_completion_and_hover() -> bool:
	var items := Features.completion("@", {"line": 0, "character": 1}, Positions.UTF16)
	var detail := ""
	for item in items:
		if String(item.get("label", "")) == "@explicit":
			detail = String(item.get("detail", ""))
	var result: Variant = Features.hover("@explicit(var, func)", {"line": 0, "character": 2}, Positions.UTF16)
	var documentation := String(result.get("contents", {}).get("value", "")) if result is Dictionary else ""
	return _report(
		"documents all @explicit modes in completion and hover",
		detail.contains("variable, parameter, and return types")
		and documentation.contains("`@explicit(var)`")
		and documentation.contains("`@explicit(func)`")
		and documentation.contains("`@explicit(var, func)`")
		and documentation.contains("Every parameter and the return type")
		and documentation.contains("return-type-first syntax")
	)


func _test_modifier_completion() -> bool:
	var items := Features.completion("pub", {"line": 0, "character": 3}, Positions.UTF16)
	var found := false
	for item in items:
		if String(item.get("label", "")) == "public":
			found = true
	return _report("offers GATE++ access modifiers while typing", found)


func _test_annotation_hover() -> bool:
	var result: Variant = Features.hover("@autoinit", {"line": 0, "character": 5}, Positions.UTF16)
	var symbol_result: Variant = Features.hover("@tick_cycle(0.1, \"cycle\")", {"line": 0, "character": 0}, Positions.UTF16)
	var export_result: Variant = Features.hover("@export_stats", {"line": 0, "character": 8}, Positions.UTF16)
	var autoload_result: Variant = Features.hover("@autoload", {"line": 0, "character": 3}, Positions.UTF16)
	var force_result: Variant = Features.hover("@autoload_force", {"line": 0, "character": 8}, Positions.UTF16)
	return _report(
		"explains GATE++ annotations on hover, including the @ symbol",
		result is Dictionary
		and String(result.get("contents", {}).get("value", "")).contains("Generates an")
		and String(result.get("contents", {}).get("value", "")).contains("_init()")
		and int(result.get("range", {}).get("start", {}).get("character", -1)) == 1
		and symbol_result is Dictionary
		and String(symbol_result.get("contents", {}).get("value", "")).contains("custom tick cycle")
		and int(symbol_result.get("range", {}).get("start", {}).get("character", -1)) == 0
		and export_result is Dictionary
		and String(export_result.get("contents", {}).get("value", "")).contains("exported variables")
		and autoload_result is Dictionary
		and String(autoload_result.get("contents", {}).get("value", "")).contains("filename")
		and String(autoload_result.get("contents", {}).get("value", "")).contains("`class_name`")
		and force_result is Dictionary
		and String(force_result.get("contents", {}).get("value", "")).contains("does not register")
		and String(force_result.get("contents", {}).get("value", "")).contains("`@autoload`")
	)


func _test_modifier_hover() -> bool:
	var result: Variant = Features.hover("public var health: int", {"line": 0, "character": 3}, Positions.UTF16)
	return _report(
		"explains GATE++ access modifiers on hover",
		result is Dictionary
		and String(result.get("contents", {}).get("value", "")).contains("alternative spelling")
		and String(result.get("contents", {}).get("value", "")).contains("GATE's `pub`")
	)


func _test_language_feature_hover() -> bool:
	var let_result: Variant = Features.hover("let health = 100", {"line": 0, "character": 1}, Positions.UTF16)
	var tick_result: Variant = Features.hover("tick process(delta: float):", {"line": 0, "character": 1}, Positions.UTF16)
	var bigint_result: Variant = Features.hover("var value: BigInt = 10n", {"line": 0, "character": 16}, Positions.UTF16)
	return _report(
		"explains GATE++ declarations, tick functions, and BigInt",
		let_result is Dictionary
		and String(let_result.get("contents", {}).get("value", "")).contains("inferred type")
		and tick_result is Dictionary
		and String(tick_result.get("contents", {}).get("value", "")).contains("named tick cycle")
		and bigint_result is Dictionary
		and String(bigint_result.get("contents", {}).get("value", "")).contains("runtime objects")
	)


func _test_operator_hover() -> bool:
	var result: Variant = Features.hover("if a === b:", {"line": 0, "character": 6}, Positions.UTF16)
	return _report(
		"explains strict equality operators",
		result is Dictionary
		and String(result.get("contents", {}).get("value", "")).contains("Strict equality")
	)


func _test_node_reference_hover() -> bool:
	var result: Variant = Features.hover("$(sprite, Sprite)", {"line": 0, "character": 0}, Positions.UTF16)
	return _report(
		"explains Node Reference Shorthand",
		result is Dictionary
		and String(result.get("contents", {}).get("value", "")).contains("Node Reference Shorthand")
	)


func _test_unicode_positions() -> bool:
	var lines := Positions.lines_of("😀x")
	var utf16 := Positions.to_gate(lines, 0, 2, Positions.UTF16)
	var utf8 := Positions.to_gate(lines, 0, 4, Positions.UTF8)
	var utf16_back := Positions.from_gate(lines, 1, 2, Positions.UTF16)
	var utf8_back := Positions.from_gate(lines, 1, 2, Positions.UTF8)
	return _report(
		"converts UTF-16 and UTF-8 positions around non-BMP characters",
		int(utf16.col) == 2 and int(utf8.col) == 2
		and int(utf16_back.character) == 2 and int(utf8_back.character) == 4
	)


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
