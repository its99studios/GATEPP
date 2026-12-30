extends SceneTree

const Converter := preload("res://addons/gatepp/compiler/versioning_converter.gd")
const VersionComponent := preload("res://addons/gatepp/runtime/version_component.gd")
const Version := preload("res://addons/gatepp/runtime/version.gd")
const IntVerScript := preload("res://addons/gatepp/runtime/int_ver.gd")
const SemVerScript := preload("res://addons/gatepp/runtime/sem_ver.gd")
const DropVerScript := preload("res://addons/gatepp/runtime/drop_ver.gd")

var _changes := 0
var _breaking_changes := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	failures += int(not _test_indented_declaration())
	failures += int(not _test_c_block_declaration())
	failures += int(not _test_component_options())
	failures += int(not _test_invalid_declarations())
	failures += int(not _test_constructor_rewriting())
	failures += int(not _test_builtin_construction_and_formatting())
	failures += int(not _test_bumping_and_reset())
	failures += int(not _test_setters_and_signals())
	failures += int(not _test_configured_callbacks())
	failures += int(not _test_cross_system_rejection())
	failures += int(not _test_suffix_ordering())
	failures += int(not _test_optional_and_removed_components())
	failures += int(not _test_invalid_runtime_versions())
	failures += int(not _test_rollover_and_no_reset())
	if failures == 0:
		print("GATE++ versioning: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ versioning: %d test(s) failed." % failures)
		quit(1)


func _test_indented_declaration() -> bool:
	var source := "versioning PhaseVer(P, M, m, p):\n\tformat = PM.m.p\n\tP.limit(a, b, g).then_remove()\n\tp.is_bump()"
	var result := Converter.convert(source)
	var output := String(result.get("output", ""))
	return _report(
		"indented versioning declaration",
		bool(result.get("success", false))
		and output.begins_with("@tool\n")
		and output.contains("class PhaseVer extends \"res://addons/gatepp/runtime/version.gd\":")
		and output.contains("_GATEPPVersionComponent.new(\"P\", [\"a\", \"b\", \"g\"], false, false, false, true)")
		and output.contains("configure_callbacks")
		and output.contains("_initialize_version(_get_schema()")
		and not output.contains("super(_get_schema()")
	)


func _test_c_block_declaration() -> bool:
	var source := "versioning PhaseVer(P, M, m, p) {\nformat = PM.m.p\np.is_bump()\n}"
	var result := Converter.convert(source)
	var output := String(result.get("output", ""))
	return _report(
		"C-block versioning declaration",
		bool(result.get("success", false))
		and output.begins_with("@tool\n")
		and output.contains("class PhaseVer extends \"res://addons/gatepp/runtime/version.gd\":")
		and not output.contains("versioning PhaseVer")
	)


func _test_component_options() -> bool:
	var source := "versioning BuildVer(M, m, p, b1, b2):\n\tformat = M.m.p.b1.b2\n\tb1.optional()\n\tb2.no_reset()\n\tp.is_bump()\n\taccept_suffixes(\"devtest\", \"dev\"X)\n\tchange.connect(_on_change)\n\tbreaking_change.connect(_on_breaking)"
	var result := Converter.convert(source)
	var output := String(result.get("output", ""))
	return _report(
		"optional, no_reset, default bump, suffixes, and callbacks",
		bool(result.get("success", false))
		and output.contains("\"b1\", [], true, false, false, false)")
		and output.contains("\"b2\", [], false, true, false, false)")
		and output.contains("\"p\", [], false, false, true, false)")
		and output.contains("[\"devtest\", \"devX\"]")
		and output.contains('_initialize_version(_get_schema(), "M.m.p.b1.b2", ["devtest", "devX"], value, "BuildVer")')
		and not output.contains("Array[String](")
		and output.contains("\"_on_change\"")
		and output.contains("\"_on_breaking\"")
	)


func _test_invalid_declarations() -> bool:
	var missing_format := Converter.convert("versioning Broken(M, m):\n\tm.limit(0, 1)")
	var unknown_component := Converter.convert("versioning Broken(M):\n\tformat = M\n\tx.limit(0, 1)")
	var duplicate_component := Converter.convert("versioning Broken(M, M):\n\tformat = M")
	var dot_limit := Converter.convert("versioning Broken(P):\n\tformat = P\n\tP.limit(\".\", \"x\")")
	var duplicate_system := Converter.convert("versioning SemVer(M):\n\tformat = M")
	return _report(
		"invalid declarations and reserved dot values are rejected",
		not bool(missing_format.get("success", false))
		and not bool(unknown_component.get("success", false))
		and not bool(duplicate_component.get("success", false))
		and not bool(dot_limit.get("success", false))
		and not bool(duplicate_system.get("success", false))
	)


func _test_constructor_rewriting() -> bool:
	var source := "versioning PhaseVer(P, M, m, p):\n\tformat = PM.m.p\n\tP.limit(a, b)\n\taccept_suffixes(\"dev\"X)\n\tchange.connect(_on_change)\nvar custom: PhaseVer = a1.2.3\nvar prerelease: PhaseVer = a1.2.3-dev4\nvar semver: SemVer = 2.5.1\nvar explicit = SemVer(3.0.0)\nvar shorthand = v4.0.0\nvar integer = IntVer(3)\nvar note = \"v1.2.3 SemVer(2.0.0)\" # v4.0.0\nfunc pass_version(value):\n\treturn value\npass_version(3.0.0)\nversion.bump(M)\nversion.set_component(p, 2)"
	var result := Converter.convert(source)
	var output := String(result.get("output", ""))
	return _report(
		"typed literals, explicit constructors, and v shorthand",
		bool(result.get("success", false))
		and output.contains("PhaseVer.new(\"a1.2.3\", self)")
		and output.contains("PhaseVer.new(\"a1.2.3-dev4\", self)")
		and output.contains("SemVer.new(\"2.5.1\")")
		and output.contains("SemVer.new(\"3.0.0\")")
		and output.contains("SemVer.new(\"4.0.0\")")
		and output.contains("IntVer.new(\"3\")")
		and output.contains("note = \"v1.2.3 SemVer(2.0.0)\" # v4.0.0")
		and output.contains("pass_version(3.0.0)")
		and output.contains("version.bump(\"M\")")
		and output.contains("version.set_component(\"p\", 2)")
	)


func _test_builtin_construction_and_formatting() -> bool:
	var integer_version: Variant = IntVerScript.new(3)
	var semantic_version: Variant = SemVerScript.new("2.5.1")
	var drop_version: Variant = DropVerScript.new("26.1.2")
	return _report(
		"built-in version construction and formatting",
		str(integer_version) == "3"
		and str(semantic_version) == "2.5.1"
		and semantic_version.M == 2
		and str(drop_version) == "26.1.2"
	)


func _test_bumping_and_reset() -> bool:
	var version: Variant = SemVerScript.new("2.5.1")
	var patch_bumped: bool = version.bump()
	var patch_result := str(version)
	var major_bumped: bool = version.bump("M")
	var configured: Variant = Version.new(
		[
			VersionComponent.new("M"),
			VersionComponent.new("m"),
			VersionComponent.new("p", [], false, false, true),
			VersionComponent.new("b1")
		],
		"M.m.p.b1",
		[],
		"1.2.3.4",
		"ConfiguredBumpTest"
	)
	var configured_bump: bool = configured.bump()
	return _report(
		"default and explicit bumping with lower-component reset",
		patch_bumped and patch_result == "2.5.2"
		and major_bumped and str(version) == "3.0.0"
		and configured_bump and str(configured) == "1.2.4.0"
	)


func _test_setters_and_signals() -> bool:
	_changes = 0
	_breaking_changes = 0
	var version: Variant = SemVerScript.new("2.5.1")
	version.change.connect(_on_change)
	version.breaking_change.connect(_on_breaking_change)
	var valid: bool = version.set_component("m", 6)
	var invalid: bool = version.set_component("m", -1)
	var breaking: bool = version.set_component("M", 3)
	var unchanged: bool = version.set_component("M", 3)
	return _report(
		"validated setters and change signals",
		valid and not invalid and breaking and unchanged
		and _changes == 2 and _breaking_changes == 1
		and str(version) == "3.6.1"
	)



func _test_configured_callbacks() -> bool:
	_changes = 0
	_breaking_changes = 0
	var version: Variant = SemVerScript.new("1.0.0")
	version.configure_callbacks(self, "_on_change", "_on_breaking_change")
	var changed: bool = version.set_component("M", 2)
	return _report(
		"configured version change callbacks",
		changed and _changes == 1 and _breaking_changes == 1
	)


func _test_cross_system_rejection() -> bool:
	var semantic: Variant = SemVerScript.new("1.2.3")
	var drop: Variant = DropVerScript.new("1.2.3")
	return _report(
		"versions from different systems cannot be assigned or compared",
		not semantic.set_version(drop)
		and not semantic.is_less_than(drop)
		and not semantic.is_equal_to(drop)
		and semantic.get_component("M") == 1
	)



func _test_suffix_ordering() -> bool:
	var definitions: Array = [
		VersionComponent.new("M"),
		VersionComponent.new("m"),
		VersionComponent.new("p")
	]
	var plain: Variant = Version.new(definitions, "M.m.p", ["devtest", "devX"], "1.2.3", "SuffixTest")
	var devtest: Variant = Version.new(definitions, "M.m.p", ["devtest", "devX"], "1.2.3-devtest", "SuffixTest")
	var dev_three: Variant = Version.new(definitions, "M.m.p", ["devtest", "devX"], "1.2.3-dev3", "SuffixTest")
	return _report(
		"accepted suffix parsing and configured suffix ordering",
		plain.is_less_than(devtest)
		and devtest.is_less_than(dev_three)
		and str(dev_three) == "1.2.3-dev3"
	)


func _test_optional_and_removed_components() -> bool:
	var definitions: Array = [
		VersionComponent.new("P", ["a", "b"], false, false, false, true),
		VersionComponent.new("M"),
		VersionComponent.new("m"),
		VersionComponent.new("p"),
		VersionComponent.new("b1", [], true),
		VersionComponent.new("b2", [], false, true)
	]
	var version: Variant = Version.new(definitions, "PM.m.p.b1.b2", [], "a1.2.3.4", "PhaseVerTest")
	var optional_added: bool = version.bump("b1")
	var optional_value: Variant = version.get_component("b1")
	var automatic_bump: bool = version.bump()
	var removal_version: Variant = Version.new(definitions, "PM.m.p.b1.b2", [], "b1.2.3.4", "PhaseVerTest")
	var removed: bool = removal_version.bump("P")
	return _report(
		"optional components can be explicitly bumped and then_remove removes the component",
		optional_added and optional_value == 0
		and automatic_bump and str(version) == "a1.2.3.0.5"
		and removed and not removal_version.has_component("P")
		and str(removal_version) == "1.2.3.4"
	)



func _test_invalid_runtime_versions() -> bool:
	var valid: Variant = SemVerScript.new("1.2.3")
	var invalid: Variant = SemVerScript.new("1.2")
	return _report(
		"invalid version strings are rejected without mutating valid versions",
		valid.is_valid() and not invalid.is_valid()
		and not invalid.bump()
		and not valid.set_version(invalid)
		and str(valid) == "1.2.3"
	)



func _test_rollover_and_no_reset() -> bool:
	var rollover_definitions: Array = [
		VersionComponent.new("M", [0, 1]),
		VersionComponent.new("m", [0, 1]),
		VersionComponent.new("p"),
		VersionComponent.new("b2", [], false, true)
	]
	var rollover: Variant = Version.new(rollover_definitions, "M.m.p.b2", [], "0.1.0.4", "RolloverTest")
	var carried: bool = rollover.bump("m")
	var first_component: Variant = Version.new(
		[VersionComponent.new("M", [0, 1])],
		"M",
		[],
		"1",
		"FirstOverflowTest"
	)
	var first_overflow: bool = first_component.bump("M")
	var cascading: Variant = Version.new(
		[
			VersionComponent.new("M", [0, 1]),
			VersionComponent.new("m", [0, 1]),
			VersionComponent.new("p", [0, 1])
		],
		"M.m.p",
		[],
		"1.1.1",
		"CascadingOverflowTest"
	)
	var cascading_overflow: bool = cascading.bump("p")
	var reset_definitions: Array = [
		VersionComponent.new("M"),
		VersionComponent.new("m"),
		VersionComponent.new("p"),
		VersionComponent.new("b2", [], false, true)
	]
	var reset_version: Variant = Version.new(reset_definitions, "M.m.p.b2", [], "1.2.3.4", "NoResetTest")
	var reset: bool = reset_version.bump("M")
	return _report(
		"integer rollover carries left, first-component overflow fails, and no_reset preserves values",
		carried and str(rollover) == "1.0.0.4"
		and not first_overflow and str(first_component) == "1"
		and not cascading_overflow and str(cascading) == "1.1.1"
		and reset and str(reset_version) == "2.0.0.4"
	)


func _on_change() -> void:
	_changes += 1


func _on_breaking_change() -> void:
	_breaking_changes += 1


func _report(label: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", label)
	else:
		push_error("FAIL: ", label)
	return passed
