@tool
class_name GATEPPBigIntTypeChecker
extends RefCounted

## Validates direct numeric literal initializers for BigInt and int declarations.
## This runs before BigIntLiteralConverter so the original suffix is available.

static func check(source: String) -> Dictionary:
	var patterns: Array[RegEx] = []
	var typed_declaration := RegEx.new()
	typed_declaration.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?(?:var|const)\\s+[A-Za-z_][A-Za-z0-9_]*\\s*:\\s*(BigInt|int)\\s*=\\s*([+-]?[0-9][0-9_]*)(n?)\\s*(?:#.*)?$")
	patterns.append(typed_declaration)

	var type_first_declaration := RegEx.new()
	type_first_declaration.compile("^\\s*(?:(?:public|private|pub|priv)\\s+)?(BigInt|int)\\s+[A-Za-z_][A-Za-z0-9_]*\\s*=\\s*([+-]?[0-9][0-9_]*)(n?)\\s*(?:#.*)?$")
	patterns.append(type_first_declaration)

	var lines := source.split("\n", true)
	for index in range(lines.size()):
		var line := String(lines[index])
		for pattern in patterns:
			var match_result := pattern.search(line)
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
			break

	return {"success": true, "output": source}
