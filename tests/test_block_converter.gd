extends SceneTree

const BlockConverter = preload("res://addons/gatepp/compiler/block_converter.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures := 0
	var converter := BlockConverter.new()

	failures += int(not _expect_conversion(
		converter,
		"function block",
		"func attack() {\n\tprint(\"Attacking!\")\n}",
		"func attack():\n\tprint(\"Attacking!\")\n"
	))

	failures += int(not _expect_conversion(
		converter,
		"nested blocks",
		"func attack() {\n\tif is_alive {\n\t\tprint(\"Attacking!\")\n\t}\n}",
		"func attack():\n\tif is_alive:\n\t\tprint(\"Attacking!\")\n\t\n"
	))

	failures += int(not _expect_conversion(
		converter,
		"else branch",
		"func attack() {\n\tif is_alive {\n\t\tattack_target()\n\t} else {\n\t\tprint(\"Cannot attack!\")\n\t}\n}",
		"func attack():\n\tif is_alive:\n\t\tattack_target()\n\telse:\n\t\tprint(\"Cannot attack!\")\n\t\n"
	))

	failures += int(not _expect_conversion(
		converter,
		"dictionary literal",
		"var stats = {\n\t\"health\": 100,\n\t\"damage\": 25\n}",
		"var stats = {\n\t\"health\": 100,\n\t\"damage\": 25\n}"
	))

	failures += int(not _expect_conversion(
		converter,
		"braces in strings",
		"var text = \"{ this is not a block }\"\nvar data = '{ still a string }'",
		"var text = \"{ this is not a block }\"\nvar data = '{ still a string }'"
	))

	failures += int(not _expect_conversion(
		converter,
		"braces in comments",
		"var health = 100 # { this is a comment\n# } neither brace is syntax",
		"var health = 100 # { this is a comment\n# } neither brace is syntax"
	))

	failures += int(not _expect_conversion(
		converter,
		"triple-quoted string",
		"var text = \"\"\"\n{ this is string content }\n\"\"\"",
		"var text = \"\"\"\n{ this is string content }\n\"\"\""
	))

	if failures == 0:
		print("GATE++ block converter: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ block converter: %d test(s) failed." % failures)
		quit(1)


func _expect_conversion(
	converter: RefCounted,
	test_name: String,
	source: String,
	expected: String
) -> bool:
	var actual: String = converter.convert(source)

	if actual == expected:
		print("PASS: ", test_name)
		return true

	push_error(
		"FAIL: %s\nExpected:\n%s\nActual:\n%s"
		% [test_name, expected, actual]
	)
	return false
