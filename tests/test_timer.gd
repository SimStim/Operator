extends RefCounted
## RunTimer deterministic lifecycle tests (fake clock).

const RunTimer = preload("res://src/app/run_timer.gd")


static func run(t) -> void:
	t.begin("timer")
	var now: Array = [10000]
	var timer = RunTimer.new(func() -> int: return int(now[0]))
	t.check(not timer.is_started(), "timer initially not started")
	t.check(not timer.is_running(), "timer initially not running")
	t.eq(timer.elapsed_ms(), 0, "timer initially zero")
	timer.pause()
	timer.resume()
	timer.stop()
	t.eq(timer.elapsed_ms(), 0, "pause/resume/stop before start are no-ops")
	t.check(not timer.is_started(), "timer stays unstarted before first start")

	timer.start()
	t.check(timer.is_started(), "timer started")
	t.check(timer.is_running(), "timer running")
	now[0] += 500
	t.eq(timer.elapsed_ms(), 500, "running elapsed advances with clock")

	timer.pause()
	t.check(timer.is_paused(), "timer paused")
	t.check(not timer.is_running(), "paused timer not running")
	now[0] += 3000
	t.eq(timer.elapsed_ms(), 500, "elapsed frozen while paused")

	timer.resume()
	t.check(timer.is_running(), "timer resumed")
	now[0] += 250
	t.eq(timer.elapsed_ms(), 750, "elapsed accumulates across pause/resume")

	timer.pause()
	now[0] += 400
	timer.stop()
	t.check(timer.is_started(), "stopped timer remains started")
	t.check(not timer.is_running(), "stopped timer not running")
	t.check(not timer.is_paused(), "stopped timer not paused")
	t.eq(timer.elapsed_ms(), 750, "stop freezes elapsed including paused period")
	now[0] += 10000
	t.eq(timer.elapsed_ms(), 750, "stopped elapsed ignores later clock")
	timer.resume()
	t.eq(timer.elapsed_ms(), 750, "resume after stop is no-op")
	t.check(not timer.is_running(), "resume after stop keeps timer stopped")
	timer.start()
	t.eq(timer.elapsed_ms(), 750, "second start after stop is no-op")

	timer.reset()
	t.check(not timer.is_started(), "reset returns to idle")
	t.check(not timer.is_running(), "reset not running")
	t.eq(timer.elapsed_ms(), 0, "reset clears elapsed")
	timer.start()
	now[0] += 123
	t.eq(timer.elapsed_ms(), 123, "timer can start again after reset")
