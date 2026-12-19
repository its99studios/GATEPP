@tool
class_name GATEPPDiagnostics
extends RefCounted

## Structured diagnostics from GATE++'s source-to-source conversion passes.
##
## Positions are one-based and refer to original .gatepp source files. When
## analyzing an @multi class, callers may provide Builder's line_origins map.
const SOURCE := "gatepp"
const SEVERITY_ERROR := 1

const Builder := preload("res://addons/gatepp/compiler/builder.gd")
const ExplicitConverter := preload("res://addons/gatepp/compiler/explicit_converter.gd")
const MultiValueDictionaryConverter := preload("res://addons/gatepp/compiler/multi_value_dictionary_converter.gd")
const AutoinitConverter := preload("res://addons/gatepp/compiler/autoinit_converter.gd")


static func of_text(
	source_text: String,
	source_path: String,
	line_origins: Array = []
) -> Array[Dictionary]:
	var source := source_text
	var origins := line_origins.duplicate(true)
	if origins.is_empty():
		for line_index in range(source.split("\n", true).size()):
			origins.append({"source": source_path, "line": line_index + 1})

	var result: Dictionary = ExplicitConverter.convert(source)
	if not _succeeded(result):
		return _one_diagnostic(result, source_path, origins, "explicit")
	var converted := String(result.get("output", ""))
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	result = MultiValueDictionaryConverter.convert(source)
	if not _succeeded(result):
		return _one_diagnostic(result, source_path, origins, "multi-value-dictionary")
	converted = String(result.get("output", ""))
	origins = Builder._remap_line_origins(source, converted, origins)
	source = converted

	result = AutoinitConverter.convert(source)
	if not _succeeded(result):
		return _one_diagnostic(result, source_path, origins, "autoinit")

	return []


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
