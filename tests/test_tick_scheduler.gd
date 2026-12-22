extends SceneTree

const SchedulerScript := preload("res://addons/gatepp/runtime/tick_scheduler.gd")


class TickProbe extends Node:
	var received_deltas: Array[float] = []

	func _tick_test_cycle(delta: float) -> void:
		received_deltas.append(delta)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scheduler := SchedulerScript.new()
	root.add_child(scheduler)
	scheduler.set_process(false)
	scheduler.call("_configure_cycles", [{"name": "test_cycle", "interval": 0.1}])
	var probe := TickProbe.new()
	var second_probe := TickProbe.new()
	root.add_child(probe)
	root.add_child(second_probe)

	var failures := 0
	scheduler.call("_process", 0.05)
	failures += int(not _expect(probe.received_deltas.is_empty(), "does not tick before interval"))
	scheduler.call("_process", 0.05)
	failures += int(not _expect(probe.received_deltas.size() == 1, "dispatches a global cycle tick"))
	failures += int(not _expect(second_probe.received_deltas.size() == 1, "dispatches the same global tick to every participating node"))
	failures += int(not _expect(is_equal_approx(probe.received_deltas[0], 0.1), "passes configured interval as delta"))
	failures += int(not _expect(scheduler.call("total_ticks", &"test_cycle") == 1, "maintains a shared tick count"))

	scheduler.call("pause_cycle", &"test_cycle")
	scheduler.call("_process", 0.5)
	failures += int(not _expect(scheduler.call("total_ticks", &"test_cycle") == 1, "paused cycle does not advance"))
	scheduler.call("unpause_cycle", &"test_cycle")
	scheduler.call("_process", 0.1)
	failures += int(not _expect(scheduler.call("total_ticks", &"test_cycle") == 2, "unpaused cycle resumes"))

	scheduler.call("reset_tick_cycle", &"test_cycle")
	failures += int(not _expect(scheduler.call("total_ticks", &"test_cycle") == 0, "reset clears shared tick count"))
	scheduler.queue_free()
	if failures == 0:
		print("GATE++ tick scheduler: all tests passed.")
		quit(0)
	else:
		push_error("GATE++ tick scheduler: %d test(s) failed." % failures)
		quit(1)


func _expect(condition: bool, description: String) -> bool:
	if condition:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return condition
