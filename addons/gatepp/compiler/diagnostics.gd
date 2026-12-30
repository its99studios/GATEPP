@tool
class_name GATEPPDiagnostics
extends RefCounted

## Structured diagnostics from GATE++ conversion and GATE compilation.
##
## Positions are one-based and refer to original .gatepp source files. When
## analyzing an @multi class, callers may provide Builder's line_origins map.
const SOURCE := "gatepp"
const SEVERITY_ERROR := 1
const SEVERITY_WARNING := 2

const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const DoorHeaderProcessor := preload("res://addons/gatepp/compiler/door_header_processor.gd")
const AliasResolver := preload("res://addons/gatepp/compiler/alias_resolver.gd")
const BlockConverter := preload("res://addons/gatepp/compiler/block_converter.gd")
const FunctionConverter := preload("res://addons/gatepp/compiler/function_converter.gd")
const IncompleteFunctionConverter := preload("res://addons/gatepp/compiler/incomplete_function_converter.gd")
const ParameterTypeGroupingConverter := preload("res://addons/gatepp/compiler/parameter_type_grouping_converter.gd")
const ExplicitConverter := preload("res://addons/gatepp/compiler/explicit_converter.gd")
const InferredVariableConverter := preload("res://addons/gatepp/compiler/inferred_variable_converter.gd")
const VectorShorthandConverter := preload("res://addons/gatepp/compiler/vector_shorthand_converter.gd")
const NodeReferenceShorthandConverter := preload("res://addons/gatepp/compiler/node_reference_shorthand_converter.gd")
const GroupedVariableConverter := preload("res://addons/gatepp/compiler/grouped_variable_converter.gd")
const FunctionSpecificConstantConverter := preload("res://addons/gatepp/compiler/function_specific_constant_converter.gd")
const AccessModifierConverter := preload("res://addons/gatepp/compiler/access_modifier_converter.gd")
const AutoinitConverter := preload("res://addons/gatepp/compiler/autoinit_converter.gd")
const ExportStatsConverter := preload("res://addons/gatepp/compiler/export_stats_converter.gd")
const StrictEqualityConverter := preload("res://addons/gatepp/compiler/strict_equality_converter.gd")
const BigIntLiteralConverter := preload("res://addons/gatepp/compiler/big_int_literal_converter.gd")
const BigIntExpressionConverter := preload("res://addons/gatepp/compiler/big_int_expression_converter.gd")
const BigIntTypeChecker := preload("res://addons/gatepp/compiler/big_int_type_checker.gd")
const MultiValueDictionaryConverter := preload("res://addons/gatepp/compiler/multi_value_dictionary_converter.gd")
const UIDLiteralConverter := preload("res://addons/gatepp/compiler/uid_literal_converter.gd")
const TickCycleDeclarationParser := preload("res://addons/gatepp/compiler/tick_cycle_declaration_parser.gd")
const AutoloadAnnotationConverter := preload("res://addons/gatepp/compiler/autoload_annotation_converter.gd")
const TransformerConverter := preload("res://addons/gatepp/compiler/transformer_converter.gd")
const VersioningConverter := preload("res://addons/gatepp/compiler/versioning_converter.gd")
const TickFunctionConverter := preload("res://addons/gatepp/compiler/tick_function_converter.gd")
const TickCycleApiConverter := preload("res://addons/gatepp/compiler/tick_cycle_api_converter.gd")
const GateDiagnostics := preload("res://addons/gate/editor/lsp_diagnostics.gd")
const IgnoreAnnotationConverter := preload("res://addons/gatepp/compiler/ignore_annotation_converter.gd")
const PlatformAnnotationConverter := preload("res://addons/gatepp/compiler/platform_annotation_converter.gd")


static func of_text(
	source_text: String,
	source_path: String,
	line_origins: Array = []
) -> Array[Dictionary]:
	var diagnostics: Array[Dictionary] = []
	var seen: Dictionary = {}
	var platforms: Array[String] = [PlatformAnnotationConverter.host_platform()]
	for annotation in PlatformAnnotationConverter.PLATFORMS:
		if source_text.contains("@" + String(annotation)):
			platforms = ["win", "mac", "linux", "android", "ios"]
			break
	for platform in platforms:
		var variant_diagnostics := _of_text_for_platform(
			source_text,
			source_path,
			line_origins,
			platform
		)
		for diagnostic in variant_diagnostics:
			var key := "%s|%d|%d|%s|%s" % [
				String(diagnostic.get("path", source_path)),
				int(diagnostic.get("line", 1)),
				int(diagnostic.get("severity", SEVERITY_ERROR)),
				String(diagnostic.get("code", "")),
				String(diagnostic.get("message", ""))
			]
			if seen.has(key):
				continue
			seen[key] = true
			diagnostics.append(diagnostic)
	return diagnostics


static func _of_text_for_platform(
	source_text: String,
	source_path: String,
	line_origins: Array,
	target_platform: String
) -> Array[Dictionary]:
	var source := source_text
	var origins := line_origins.duplicate(true)
	if origins.is_empty():
		for line_index in range(source.split("\n", true).size()):
			origins.append({"source": source_path, "line": line_index + 1, "scope": source_path})

	var platform_result: Dictionary = PlatformAnnotationConverter.convert(
		source,
		target_platform,
		origins
	)
	if not _succeeded(platform_result):
		return _one_diagnostic(platform_result, source_path, origins, "platform")
	source = String(platform_result.get("output", source))
	origins = platform_result.get("line_origins", origins)

	var ignore_result: Dictionary = IgnoreAnnotationConverter.convert(source, origins)
	if not _succeeded(ignore_result):
		return _one_diagnostic(ignore_result, source_path, origins, "ignore")
	var ignore_output := String(ignore_result.get("output", source))
	var ignored_warning_sources: Dictionary = {}
	for ignored_source in ignore_result.get("source_flags", {}):
		if bool(ignore_result.source_flags[ignored_source].get("warn", false)):
			ignored_warning_sources[String(ignored_source)] = true
	origins = ignore_result.get("line_origins", origins)
	source = ignore_output

	var alias_origins: Array = origins.duplicate()
	var alias_result: Dictionary = AliasResolver.resolve(source, origins)
	if not _succeeded(alias_result):
		return _one_diagnostic(alias_result, source_path, origins, "alias")
	var alias_output := String(alias_result.get("output", source))
	origins = Builder._remap_line_origins(source, alias_output, origins)
	source = alias_output

	var autoload_result: Dictionary = AutoloadAnnotationConverter.convert(source)
	if not _succeeded(autoload_result):
		return _one_diagnostic(autoload_result, source_path, origins, "autoload")
	var autoload_output := String(autoload_result.get("output", source))
	origins = Builder._remap_line_origins(source, autoload_output, origins)
	source = autoload_output

	var tick_cycle_result: Dictionary = TickCycleDeclarationParser.parse(source)
	if not _succeeded(tick_cycle_result):
		return _one_diagnostic(tick_cycle_result, source_path, origins, "tick-cycle")
	source = String(tick_cycle_result.get("output", source))

	var uid_result: Dictionary = UIDLiteralConverter.convert(source)
	if not _succeeded(uid_result):
		return _one_diagnostic(uid_result, source_path, origins, "uid-literal")
	var uid_output := String(uid_result.get("output", source))
	origins = Builder._remap_line_origins(source, uid_output, origins)
	source = uid_output

	var bigint_type_result: Dictionary = BigIntTypeChecker.check(source)
	if not _succeeded(bigint_type_result):
		return _one_diagnostic(bigint_type_result, source_path, origins, "bigint-type")

	source = BigIntExpressionConverter.convert(source)
	var bigint_output := BigIntLiteralConverter.convert(source)
	origins = Builder._remap_line_origins(source, bigint_output, origins)
	source = bigint_output

	var node_reference_result: Dictionary = NodeReferenceShorthandConverter.convert(source)
	if not _succeeded(node_reference_result):
		return _one_diagnostic(node_reference_result, source_path, origins, "node-reference-shorthand")
	var node_reference_output := String(node_reference_result.get("output", source))
	origins = Builder._remap_line_origins(source, node_reference_output, origins)
	source = node_reference_output

	var grouped_variable_result: Dictionary = GroupedVariableConverter.convert(source)
	if not _succeeded(grouped_variable_result):
		return _one_diagnostic(grouped_variable_result, source_path, origins, "grouped-variable")
	var grouped_variable_output := String(grouped_variable_result.get("output", source))
	origins = Builder._remap_line_origins(source, grouped_variable_output, origins)
	source = grouped_variable_output

	var function_specific_result: Dictionary = FunctionSpecificConstantConverter.convert(source)
	if not _succeeded(function_specific_result):
		return _one_diagnostic(function_specific_result, source_path, origins, "function-specific-constant")
	var function_specific_output := String(function_specific_result.get("output", source))
	origins = Builder._remap_line_origins(source, function_specific_output, origins)
	source = function_specific_output

	var result: Dictionary = ExplicitConverter.convert(source)
	if not _succeeded(result):
		return _one_diagnostic(result, source_path, origins, "explicit")
	var converted := String(result.get("output", ""))
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted
	source = InferredVariableConverter.convert(source)
	source = VectorShorthandConverter.convert(source)

	result = MultiValueDictionaryConverter.convert(source)
	if not _succeeded(result):
		return _one_diagnostic(result, source_path, origins, "multi-value-dictionary")
	converted = String(result.get("output", ""))
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	result = AutoinitConverter.convert(source)
	if not _succeeded(result):
		return _one_diagnostic(result, source_path, origins, "autoinit")
	converted = String(result.get("output", ""))
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	result = ExportStatsConverter.convert(source)
	if not _succeeded(result):
		return _one_diagnostic(result, source_path, origins, "export-stats")
	converted = String(result.get("output", ""))
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	converted = AccessModifierConverter.convert(source)
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	result = TickFunctionConverter.convert(source)
	if not _succeeded(result):
		return _one_diagnostic(result, source_path, origins, "tick-function")
	converted = String(result.get("output", source))
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	converted = TickCycleApiConverter.convert(source)
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	converted = IncompleteFunctionConverter.convert(source)
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	result = ParameterTypeGroupingConverter.convert(source)
	if not _succeeded(result):
		return _one_diagnostic(result, source_path, origins, "parameter-type-grouping")
	converted = String(result.get("output", source))
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	result = VersioningConverter.convert(source)
	if not _succeeded(result):
		return _one_diagnostic(result, source_path, origins, "versioning")
	converted = String(result.get("output", source))
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	result = TransformerConverter.convert(source)
	if not _succeeded(result):
		return _one_diagnostic(result, source_path, origins, "transformer")
	converted = String(result.get("output", source))
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	converted = FunctionConverter.convert(source)
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	var block_converter := BlockConverter.new()
	converted = block_converter.convert(source)
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	converted = StrictEqualityConverter.convert(source)
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	var diagnostics := _collect_compiler_diagnostics(source, source_path, origins)
	for warning in alias_result.get("warning_diagnostics", []):
		var warning_line := int(warning.get("line", 1))
		var warning_origin: Dictionary = alias_origins[warning_line - 1] if warning_line > 0 and warning_line <= alias_origins.size() and alias_origins[warning_line - 1] is Dictionary else {}
		diagnostics.append({
			"source": SOURCE,
			"path": String(warning_origin.get("source", source_path)),
			"line": int(warning_origin.get("line", warning_line)),
			"column": 1,
			"severity": SEVERITY_WARNING,
			"code": "GATEPP_ALIAS_WARNING",
			"message": String(warning.get("message", "Alias chain detected."))
		})
	if not ignored_warning_sources.is_empty():
		var filtered: Array[Dictionary] = []
		for diagnostic in diagnostics:
			var diagnostic_path := String(diagnostic.get("path", source_path))
			if int(diagnostic.get("severity", SEVERITY_ERROR)) == SEVERITY_WARNING and ignored_warning_sources.has(diagnostic_path):
				continue
			filtered.append(diagnostic)
		diagnostics = filtered
	return diagnostics


static func document_paths(source_path: String, overlays: Dictionary = {}) -> PackedStringArray:
	var group: Dictionary = Builder._get_multi_group(source_path, "res://", overlays)
	if not bool(group.get("success", false)):
		return PackedStringArray([source_path])
	return group.get("files", PackedStringArray([source_path]))


## Analyze the requested document together with its @multi contributors. The
## builder supplies the same combined text and line origins used for real builds,
## while overlays ensure unsaved editor buffers take precedence over disk.
static func of_document(source_path: String, overlays: Dictionary = {}) -> Array[Dictionary]:
	var build_source: Dictionary = Builder._get_build_source(source_path, "res://", overlays)
	if not bool(build_source.get("success", false)):
		return [{
			"source": SOURCE,
			"path": source_path,
			"line": 1,
			"column": 1,
			"severity": SEVERITY_ERROR,
			"code": "GATEPP_MULTI",
			"message": String(build_source.get("error", "Could not prepare @multi source."))
		}]
	var door_result: Dictionary = DoorHeaderProcessor.expand(
		String(build_source.get("source", "")),
		String(build_source.get("primary", source_path)),
		overlays,
		Array(build_source.get("line_origins", []))
	)
	if not bool(door_result.get("success", false)):
		return [{
			"source": SOURCE,
			"path": String(door_result.get("source", source_path)),
			"line": int(door_result.get("line", 1)),
			"column": 1,
			"severity": SEVERITY_ERROR,
			"code": "GATEPP_DOOR_HEADER",
			"message": String(door_result.get("message", "Door Header expansion failed."))
		}]
	return of_text(
		String(door_result.get("output", "")),
		String(build_source.get("primary", source_path)),
		Array(door_result.get("line_origins", []))
	)


static func _collect_compiler_diagnostics(
	gate_source: String,
	source_path: String,
	line_origins: Array
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var gate_path := Builder.get_output_path(source_path, "res://")
	if gate_path.is_empty():
		gate_path = source_path.trim_suffix(".gatepp") + ".gate"
	for item in GateDiagnostics.compiled(gate_source, gate_path):
		var diagnostic := _map_compiler_diagnostic(item, source_path, line_origins)
		if diagnostic.is_empty():
			continue
		diagnostic["source"] = SOURCE
		diagnostic["code"] = "GATE_COMPILER"
		# The current .gate.map format maps lines, not columns. Do not present a
		# generated-code column as if it were an exact .gatepp source column.
		diagnostic["column"] = 1
		diagnostic["message"] = String(item.get("message", "GATE compilation failed."))
		var hint := String(item.get("hint", ""))
		if hint != "":
			diagnostic["hint"] = hint
		out.append(diagnostic)
	return out


static func _map_compiler_diagnostic(
	item: Dictionary,
	default_path: String,
	line_origins: Array
) -> Dictionary:
	var generated_line := int(item.get("line", 0))
	if generated_line < 1 or generated_line > line_origins.size():
		return {}
	var origin: Variant = line_origins[generated_line - 1]
	if not origin is Dictionary:
		# Generated helper lines intentionally have no user-authored location.
		return {}
	var level := int(item.get("level", 1))
	var severity := int(GateDiagnostics._severity(level))
	return {
		"path": String(origin.get("source", default_path)),
		"line": int(origin.get("line", generated_line)),
		"severity": severity,
	}


static func _succeeded(result: Dictionary) -> bool:
	return bool(result.get("success", false))


static func _one_diagnostic(
	result: Dictionary,
	default_path: String,
	line_origins: Array,
	code: String
) -> Array[Dictionary]:
	var line := int(result.get("line", 0))
	if line < 1:
		return []

	var origin_index := line - 1
	if origin_index >= line_origins.size():
		return []

	var origin: Variant = line_origins[origin_index]
	if not origin is Dictionary:
		# Generated lines have no user-authored location to report.
		return []

	var diagnostic := {
		"source": SOURCE,
		"path": String(origin.get("source", default_path)),
		"line": int(origin.get("line", line)),
		"column": 1,
		"severity": SEVERITY_ERROR,
		"code": "GATEPP_%s" % code.to_upper().replace("-", "_"),
		"message": String(result.get("message", "GATE++ conversion failed."))
	}
	return [diagnostic]
