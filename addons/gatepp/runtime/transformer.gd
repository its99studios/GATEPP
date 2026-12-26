@tool
class_name GATEPPTransformer
extends RefCounted

## Runtime mapping object emitted by GATE++ Transformer declarations.

var mode: String
var input_type: String
var output_type: String
var _maps: Array[Dictionary] = []
var _fallback: Variant
var _parent: GATEPPTransformer


func _init(
	processing_mode: String = "whole",
	input_type_name: String = "Variant",
	output_type_name: String = "Variant",
	mappings: Array = [],
	fallback: Variant = null,
	parent: GATEPPTransformer = null
) -> void:
	mode = processing_mode
	input_type = input_type_name
	output_type = output_type_name
	_parent = parent
	_fallback = fallback
	for entry in mappings:
		if entry is Dictionary:
			_maps.append(entry.duplicate(true))


func transform(value: Variant) -> Variant:
	if mode == "whole":
		return _apply(value, _find_mapping(value))
	var parts := _split(value)
	if mode == "additive":
		var total: Variant
		var has_total := false
		for part in parts:
			var mapped: Variant = _apply(part, _find_mapping(part))
			if not has_total:
				total = mapped
				has_total = true
			else:
				total = _add(total, mapped)
		return total if has_total else _zero()
	var outputs: Array[Variant] = []
	for part in parts:
		outputs.append(_apply(part, _find_mapping(part)))
	return _concatenate(outputs)


func get_map(key: Variant) -> Variant:
	var index := _find_exact_index(key)
	if index >= 0:
		return _maps[index].get("value")
	if _parent != null:
		return _parent.get_map(key)
	return null


func set_map(key: Variant, value: Variant) -> void:
	var index := _find_exact_index(key)
	if index >= 0:
		_maps[index]["value"] = value
	else:
		_maps.append({"key": key, "value": value, "multiplier": false})


func _find_mapping(value: Variant) -> Dictionary:
	var exact := _find_exact_index(value)
	if exact >= 0:
		return _maps[exact]
	for entry in _maps:
		if bool(entry.get("range", false)):
			var numeric := float(value)
			if numeric >= float(entry.get("from", 0.0)) and numeric <= float(entry.get("to", 0.0)):
				return entry
	var inherited := _find_inherited_mapping(value)
	if not inherited.is_empty():
		return inherited
	return _fallback if _fallback is Dictionary else {"value": _fallback, "multiplier": false, "fallback": true}


func _find_exact_index(key: Variant) -> int:
	for index in range(_maps.size()):
		if bool(_maps[index].get("range", false)):
			continue
		var candidate: Variant = _maps[index].get("key")
		if typeof(candidate) == typeof(key) and candidate == key:
			return index
		if (candidate is int or candidate is float) and (key is int or key is float) and float(candidate) == float(key):
			return index
		if str(candidate) == str(key):
			return index
	return -1


func _apply(value: Variant, mapping: Dictionary) -> Variant:
	var result: Variant = mapping.get("value", _fallback)
	if bool(mapping.get("multiplier", false)):
		if output_type == "BigInt":
			return BigInt.multiply(value, result)
		return value * result
	return result


func _split(value: Variant) -> Array:
	var parts: Array = []
	match input_type:
		"String":
			var whitespace := RegEx.new()
			whitespace.compile("\\S+")
			for word in whitespace.search_all(String(value)):
				parts.append(word.get_string())
		"int", "float", "BigInt":
			var numeric_text: String = value.as_string() if input_type == "BigInt" and value is BigInt else str(value)
			var digits: String = numeric_text.replace(".", "").replace("-", "").replace("+", "")
			for index in digits.length():
				parts.append(int(digits[index]))
		_:
			parts.append(value)
	return parts


func _zero() -> Variant:
	if output_type == "BigInt":
		return BigInt.new(0)
	if output_type == "String":
		return ""
	if output_type == "float":
		return 0.0
	return 0


func _add(left: Variant, right: Variant) -> Variant:
	if output_type == "BigInt":
		return BigInt.add(left, right)
	return left + right


func _concatenate(outputs: Array[Variant]) -> Variant:
	var combined := ""
	for index in range(outputs.size()):
		var piece: String = outputs[index].as_string() if output_type == "BigInt" and outputs[index] is BigInt else str(outputs[index])
		if outputs[index] is float:
			var numeric_output := float(outputs[index])
			if numeric_output == float(round(numeric_output)):
				piece = str(int(round(numeric_output)))
		if index < outputs.size() - 1:
			piece = piece.replace(".", "")
		combined += piece
	match output_type:
		"String":
			return combined
		"float":
			return float(combined)
		"int":
			return int(combined)
		"BigInt":
			return BigInt.from_string(combined)
		_:
			return combined


func _find_inherited_mapping(value: Variant) -> Dictionary:
	if _parent == null:
		return {}
	var exact := _parent._find_exact_index(value)
	if exact >= 0:
		return _parent._maps[exact]
	for entry in _parent._maps:
		if bool(entry.get("range", false)):
			var numeric := float(value)
			if numeric >= float(entry.get("from", 0.0)) and numeric <= float(entry.get("to", 0.0)):
				return entry
	return _parent._find_inherited_mapping(value)
