extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/tick_cycle_api_converter.gd")


const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var failures := 0
	failures += int(not _expect(
		"rewrites tick-cycle API calls and literals",
		'var count = total_ticks(@"farming_cycle")\nawait next_tick(@"farming_cycle")\nawait tick_length(@"farming_cycle")\nawait tick_length()\nvar interval = tick_length()\npause_cycle(@"farming_cycle")\nunpause_cycle(@"farming_cycle")\nreset_tick_cycle(@"farming_cycle")\nrestart_cycle(@"farming_cycle")\ngive_tick_signal()\nreset_queue(@"farming_cycle")',
		'var count = GATEPPTickScheduler.total_ticks(&"farming_cycle")\nawait GATEPPTickScheduler.next_tick(&"farming_cycle")\nawait GATEPPTickScheduler.wait_tick_length(&"farming_cycle")\nawait GATEPPTickScheduler.wait_tick_length()\nvar interval = GATEPPTickScheduler.tick_length()\nGATEPPTickScheduler.pause_cycle(&"farming_cycle")\nGATEPPTickScheduler.unpause_cycle(&"farming_cycle")\nGATEPPTickScheduler.reset_tick_cycle(&"farming_cycle")\nGATEPPTickScheduler.restart_cycle(&"farming_cycle")\nGATEPPTickScheduler.give_tick_signal(self)\nGATEPPTickScheduler.reset_queue(self, &"farming_cycle")'
	))
	failures += int(not _expect(
		"ignores tick APIs inside multiline strings",
		'var doc = """\ntotal_ticks(@"ignored")\n"""\nvar count = total_ticks(@"real")',
		'var doc = """\ntotal_ticks(@"ignored")\n"""\nvar count = GATEPPTickScheduler.total_ticks(&"real")'
	))
	failures += int(not _expect(
		"preserves member calls, declarations, strings, and comments",
		'func total_ticks(name):\n\tpass\nvar text = "total_ticks(@\\"x\\")"\n# next_tick(@"ignored")\nnode.total_ticks(@"member")',
		'func total_ticks(name):\n\tpass\nvar text = "total_ticks(@\\"x\\")"\n# next_tick(@"ignored")\nnode.total_ticks(&"member")'
	))
	if failures == 0:
		print("GATE++ tick-cycle API converter: all tests passed.")
		return 0
	else:
		push_error("GATE++ tick-cycle API converter: %d test(s) failed." % failures)
		return 1


func _expect(description: String, source: String, expected: String) -> bool:
	var actual := Converter.convert(source)
	var passed := actual == expected
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: %s\nExpected: %s\nActual: %s" % [description, expected, actual])
	return passed
