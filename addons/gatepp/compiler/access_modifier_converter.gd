@tool
class_name GATEPPAccessModifierConverter
extends RefCounted


static func convert(source: String) -> String:
	var lines := source.split("\n", true)

	for index in range(lines.size()):
		var line := lines[index]
		var indentation_length := line.length() - line.lstrip(" \t").length()
		var indentation := line.left(indentation_length)
		var declaration := line.substr(indentation_length)

		if declaration.begins_with("public ") or declaration.begins_with("public\t"):
			lines[index] = indentation + "pub" + declaration.substr(6)
		elif declaration.begins_with("private ") or declaration.begins_with("private\t"):
			lines[index] = indentation + "priv" + declaration.substr(7)

	return "\n".join(lines)
