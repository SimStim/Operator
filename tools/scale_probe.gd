extends SceneTree
## Offline scale probe for 12-30 vehicle individually-placed candidates
## (Milestone 4). Measures reachable-state search under a fixed cap, elapsed
## time, memory delta and displayed vehicle/garage density at the 720x1600
## logical phone viewport. Usage:
##   godot --headless --path . --script res://tools/scale_probe.gd

const LevelPipeline = preload("res://tools/level_pipeline.gd")
const BoardLayout = preload("res://src/presentation/board_layout.gd")
const Rules = preload("res://src/core/rules.gd")
const LevelDef = preload("res://src/core/level_def.gd")
const Validator = preload("res://src/core/validator.gd")

const CANDIDATES: Array = [
	{"n": 12, "gw": 1200, "gh": 900},
	{"n": 16, "gw": 1300, "gh": 1000},
	{"n": 20, "gw": 1400, "gh": 1100},
	{"n": 24, "gw": 1500, "gh": 1200},
	{"n": 30, "gw": 1600, "gh": 1300},
]
const STATE_CAP: int = 20000
const PHONE_SIZE := Vector2(720, 1600)


func _initialize() -> void:
	var caps: Dictionary = LevelPipeline.load_capacities()
	var colors: Array = ["red", "blue", "green", "yellow", "purple"]
	var results: Array = []
	for cand in CANDIDATES:
		var n: int = int(cand["n"])
		var vehicles: Array = []
		for i in range(n):
			vehicles.append({"type": "car", "color": colors[i % colors.size()]})
		var spec: Dictionary = {
			"id": "scale-%d" % n,
			"title": "Scale %d" % n,
			"tier": "epic",
			"colors": colors,
			"vehicles": vehicles,
			"feed": {"strategy": "shuffled", "queues": 2, "split": "chunks", "pattern": [0, 1]},
			"waitingSlots": 5,
			"parkingBays": 5,
			"garage": {"width": int(cand["gw"]), "height": int(cand["gh"])},
			"layout": {"max_attempts": 80, "placement_attempts": 400, "require_some_blocked": true},
		}
		var tpl_res: Dictionary = LevelPipeline.build_template_data(spec, caps, 7)
		if not bool(tpl_res.get("ok", false)):
			printerr("template failed for %d: %s" % [n, str(tpl_res.get("reason", ""))])
			continue
		var template: Dictionary = tpl_res["data"]
		var lay: Dictionary = LevelPipeline.LayoutGenerator.generate_for_level_data(template, 7, spec["layout"])
		if not bool(lay.get("ok", false)):
			results.append({"vehicles": n, "garage": [int(cand["gw"]), int(cand["gh"])], "ok": false, "reason": str(lay.get("reason", "layout_failed"))})
			print("scale n=%d layout failed (%s)" % [n, str(lay.get("reason", ""))])
			continue
		var parsed: Dictionary = LevelDef.from_dict(lay["data"], caps)
		if not bool(parsed.get("ok", false)):
			printerr("parse failed for %d: %s" % [n, str(parsed.get("errors", []))])
			continue
		var level: LevelDef = parsed["level"]
		var val: Dictionary = Validator.validate_dict(lay["data"], caps, {
			"check_solver": false,
			"verify_hash": false,
			"require_hash": false,
			"require_solver": false,
			"enforce_content_bounds": false,
		})
		if not bool(val.get("ok", false)):
			printerr("structural failed for %d: %s" % [n, str(val.get("errors", []))])
			continue
		var initial = Rules.initial_state(level)
		var quality: Dictionary = LevelPipeline.layout_quality(level)
		var mem_before: int = OS.get_static_memory_usage()
		var t0: int = Time.get_ticks_usec()
		var quick: Dictionary = LevelPipeline.count_reachable_capped(level, initial, STATE_CAP)
		var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		var mem_after: int = OS.get_static_memory_usage()
		var gm: Dictionary = BoardLayout.garage_view_metrics(PHONE_SIZE, level.garage_width, level.garage_height)
		var vrect: Dictionary = BoardLayout.garage_vehicle_visual_rect(500, 300, 45, 170, 75, gm)
		var displayed: Vector2 = vrect["size"]
		var result: Dictionary = {
			"vehicles": n,
			"garage": [level.garage_width, level.garage_height],
			"ok": true,
			"hasBlockedVehicle": int(quality.get("blockedVehicles", 0)) > 0,
			"distinctAngles": int(quality.get("distinctAngles", 0)),
			"initialUnblocked": int(quality.get("initialUnblocked", 0)),
			"stateCap": STATE_CAP,
			"statesReached": int(quick.get("reachable", -1)),
			"capped": not bool(quick.get("ok", false)),
			"elapsedMs": snappedf(elapsed_ms, 0.1),
			"msPer1000States": snappedf(elapsed_ms / max(1.0, float(quick.get("reachable", 1))) * 1000.0, 0.1),
			"memoryDeltaBytes": mem_after - mem_before,
			"garageScale": snappedf(float(gm["scale"]), 0.001),
			"displayedCar": [snappedf(displayed.x, 0.1), snappedf(displayed.y, 0.1)],
		}
		results.append(result)
		print("scale n=%d states=%d capped=%s time=%.1fms memDelta=%dKB carDisplayed=%.1fx%.1f angles=%d unblocked=%d" % [
			n, int(result["statesReached"]), str(result["capped"]),
			elapsed_ms, int(round(float(result["memoryDeltaBytes"]) / 1024.0)),
			displayed.x, displayed.y, int(result["distinctAngles"]), int(result["initialUnblocked"]),
		])
	print(JSON.stringify({"stateCap": STATE_CAP, "phone": [int(PHONE_SIZE.x), int(PHONE_SIZE.y)], "results": results}, "  ", false))
	quit(0)
