extends SceneTree

const SchedulerScript := preload("res://addons/gatepp/runtime/tick_scheduler.gd")
const TickProbeScript := preload("res://tests/fixtures/tick_probe.gd")
const DerivedTickProbeScript := preload("res://tests/fixtures/derived_tick_probe.gd")


class ManualProbe extends Node:
	var received_deltas: Array[float] = []

	func _tick_test_cycle(delta: float) -> void:
		received_deltas.append(delta)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scheduler := SchedulerScript.new()
	root.add_child(scheduler)
	scheduler.set_process(false)
	scheduler.call("_configure_cycles", [{"name": "test_cycle", "interval": 0.1}, {"name": "other_cycle", "interval": 0.2}], {"res://tests/fixtures/tick_probe.gd": ["test_cycle", "other_cycle"]})
	var probe: Node = TickProbeScript.new()
	var second_probe: Node = DerivedTickProbeScript.new()
	var manual_probe := ManualProbe.new()
	root.add_child(probe)
	root.add_child(second_probe)
	root.add_child(manual_probe)

	var failures := 0
	scheduler.call("_process", 0.05)
	failures += int(not _expect(Array(probe.get("received_deltas")).is_empty(), "does not tick before interval"))
	scheduler.call("_process", 0.05)
	failures += int(not _expect(Array(probe.get("received_deltas")).size() == 1, "dispatches a global cycle tick"))
	failures += int(not _expect(Array(second_probe.get("received_deltas")).size() == 1, "dispatches inherited tick callbacks to derived Nodes"))
	var probe_deltas: Array = Array(probe.get("received_deltas"))
	failures += int(not _expect(not probe_deltas.is_empty() and is_equal_approx(float(probe_deltas[0]), 0.1), "passes configured interval as delta"))
	failures += int(not _expect(scheduler.call("total_ticks", &"test_cycle") == 1, "maintains a shared tick count"))
	failures += int(not _expect(Array(manual_probe.get("received_deltas")).is_empty(), "does not dispatch a hand-written method without the tick keyword"))

	scheduler.call("pause_cycle", &"test_cycle")
	scheduler.call("_process", 0.5)
	failures += int(not _expect(scheduler.call("total_ticks", &"test_cycle") == 1, "paused cycle does not advance"))
	scheduler.call("unpause_cycle", &"test_cycle")
	scheduler.call("_process", 0.1)
	failures += int(not _expect(scheduler.call("total_ticks", &"test_cycle") == 2, "unpaused cycle resumes"))

	scheduler.call("reset_tick_cycle", &"test_cycle")
	failures += int(not _expect(scheduler.call("total_ticks", &"test_cycle") == 0, "reset clears shared tick count"))

	scheduler.call("pause_cycle", &"test_cycle")
	scheduler.call("_process", 0.05)
	scheduler.call("restart_cycle", &"test_cycle")
	failures += int(not _expect(scheduler.call("total_ticks", &"test_cycle") == 0, "restart clears shared tick count"))
	scheduler.call("_process", 0.05)
	failures += int(not _expect(scheduler.call("total_ticks", &"test_cycle") == 0, "restart clears elapsed time"))
	scheduler.call("_process", 0.05)
	failures += int(not _expect(scheduler.call("total_ticks", &"test_cycle") == 1, "restart unpauses the cycle and starts a fresh interval"))
	scheduler.call("pause_cycle", &"other_cycle")
	scheduler.call("reset_tick_cycle", &"other_cycle")
	ProjectSettings.set_setting("gatepp/max_ticks_in_queue", 2)
	scheduler.set("_current_cycle_name", &"test_cycle")
	scheduler.call("give_tick_signal", probe)
	scheduler.call("give_tick_signal", probe)
	scheduler.call("give_tick_signal", probe)
	scheduler.call("give_tick_signal", second_probe)
	scheduler.set("_current_cycle_name", &"other_cycle")
	scheduler.call("give_tick_signal", probe)
	scheduler.set("_current_cycle_name", &"")
	scheduler.call("give_tick_signal", probe)
	failures += int(not _expect(probe.get("function_signal_count") == 1, "invokes _on_function immediately outside a tick function"))
	scheduler.call("unpause_cycle", &"other_cycle")

	scheduler.call("_process", 0.1)
	failures += int(not _expect(probe.get("test_signal_count") == 1, "drains one queued signal per instance and cycle tick"))
	failures += int(not _expect(second_probe.get("test_signal_count") == 1, "keeps tick-signal queues independent per instance"))
	failures += int(not _expect(probe.get("other_signal_count") == 0, "does not drain a different cycle's queue early"))
	scheduler.call("_process", 0.1)
	failures += int(not _expect(probe.get("test_signal_count") == 2, "caps the queue and discards requests beyond Max Ticks in Queue"))
	failures += int(not _expect(probe.get("other_signal_count") == 1, "drains a cycle's queue only on that cycle's tick"))

	scheduler.set("_current_cycle_name", &"test_cycle")
	scheduler.call("give_tick_signal", probe)
	scheduler.set("_current_cycle_name", &"other_cycle")
	scheduler.call("give_tick_signal", probe)
	scheduler.set("_current_cycle_name", &"")
	scheduler.call("reset_queue", probe, &"test_cycle")
	scheduler.call("_process", 0.1)
	failures += int(not _expect(probe.get("test_signal_count") == 2, "reset_queue clears only the selected instance's selected cycle queue"))
	scheduler.call("_process", 0.1)
	failures += int(not _expect(probe.get("other_signal_count") == 2, "reset_queue preserves the instance's queues for other cycles"))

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
