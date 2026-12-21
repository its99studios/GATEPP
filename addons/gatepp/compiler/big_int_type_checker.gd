@tool
class_name GATEPPBigIntTypeChecker
extends RefCounted

## Validates assignments between BigInt and int numeric literals.
## This runs before BigIntLiteralConverter so the original literal suffix is
## still available for type checking.

static func check(source: String) -> Dictionary:
	var declaration := RegEx.new()
	declaration.compile("^\\s*(?:var|const)\\s+[A-Za-z_][A-Za-z0-9_]*\\s*:\\s*(BigInt|int)\\s*=\\s*([+-]?[0-9][0-9_]*)(n?)\\s*(?:#.*)?$")
	var lines := source.split("\n", true)
	for index in range(lines.size()):
		var line := String(lines[index])
		var match_result := declaration.search(line)
		if match_result == null:
			continue

		var declared_type := match_result.get_string(1)
		var has_bigint_suffix := match_result.get_string(3) == "n"
		if declared_type == "BigInt" and not has_bigint_suffix:
			return {
				"success": false,
				"line": index + 1,
				"message": "A BigInt variable must be initialized with a BigInt literal ending in 'n'; ordinary integer literals have type int."
			}
		if declared_type == "int" and has_bigint_suffix:
			return {
				"success": false,
				"line": index + 1,
				"message": "A BigInt literal cannot initialize an int variable; use an ordinary integer literal without the 'n' suffix."
			}

	return {"success": true, "output": source}
