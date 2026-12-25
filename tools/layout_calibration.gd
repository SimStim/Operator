extends SceneTree
## Headless layout calibration report (Milestone 3).
## Usage: godot --headless --path . --script res://tools/layout_calibration.gd

const BoardLayout = preload("res://src/presentation/board_layout.gd")
const LayoutGenerator = preload("res://tools/layout_generator.gd")

const PHONE_SIZES: Array = [
	{"name": "9:16", "size": Vector2(720, 1280)},
	{"name": "9:19.5", "size": Vector2(720, 1560)},
	{"name": "9:20 (1080x2400 logical)", "size": Vector2(720, 1600)},
	{"name": "9:21", "size": Vector2(720, 1680)},
]

const TYPE_FOOTPRINTS: Dictionary = {
	"car": Vector2i(170, 75),
	"minibus": Vector2i(210, 85),
	"coaster": Vector2i(250, 95),
	"long_bus": Vector2i(290, 100),
	"double_decker": Vector2i(330, 110),
}


func _initialize() -> void:
	var report: Dictionary = {"phoneLayouts": [], "denseGarageProbe": {}}
	for entry in PHONE_SIZES:
		var size: Vector2 = entry["size"]
		var m: Dictionary = BoardLayout.layout_metrics(size)
		var parking_rect: Rect2 = m["parking_rect"]
		var waiting_rect: Rect2 = m["waiting_rect"]
		var garage_rect: Rect2 = m["garage_rect"]
		var row: Dictionary = {
			"aspect": str(entry["name"]),
			"size": [int(size.x), int(size.y)],
			"garage_rect_h": snappedf(garage_rect.size.y, 0.1),
			"waiting_slot_min_w_W7": snappedf(BoardLayout.waiting_slot_rect(waiting_rect, 7, float(m["gap"]), 0).size.x, 0.1),
			"parking": {},
		}
		for p in range(4, 8):
			var info: Dictionary = BoardLayout.parking_bay_layout(parking_rect, p, float(m["gap"]))
			var bay: Rect2 = BoardLayout.parking_bay_rect(parking_rect, p, float(m["gap"]), p - 1)
			var min_short: float = 9999.0
			var sizes: Dictionary = {}
			for type_id in TYPE_FOOTPRINTS.keys():
				var vis: Dictionary = BoardLayout.parking_vehicle_visual(parking_rect, p, float(m["gap"]), p - 1, TYPE_FOOTPRINTS[type_id])
				var vsize: Vector2 = vis["size"]
				var short_side: float = min(vsize.x, vsize.y)
				min_short = min(min_short, short_side)
				sizes[type_id] = [snappedf(vsize.x, 0.1), snappedf(vsize.y, 0.1)]
			row["parking"][str(p)] = {
				"rows": int(info["rows"]),
				"cols": int(info["cols"]),
				"bay": [snappedf(bay.size.x, 0.1), snappedf(bay.size.y, 0.1)],
				"vehicleMinShortSide": snappedf(min_short, 0.1),
				"vehicleSizes": sizes,
				"laneH": snappedf(float(info["lane_h"]), 0.1),
				"slotAngleDeg": float(info["slot_angle_deg"]),
			}
		var gm: Dictionary = BoardLayout.garage_view_metrics(size, 1000, 700)
		var dense_short: float = 9999.0
		var dense_long: float = 0.0
		for i in range(30):
			var col: int = i % 5
			var rowi: int = i / 5
			var vdata: Dictionary = BoardLayout.garage_vehicle_visual_rect(100 + col * 200, 60 + rowi * 115, 0, 170, 75, gm)
			var vsize: Vector2 = vdata["size"]
			dense_short = min(dense_short, min(vsize.x, vsize.y))
			dense_long = max(dense_long, max(vsize.x, vsize.y))
		row["garageScale"] = snappedf(float(gm["scale"]), 0.001)
		row["dense30CarDisplayed"] = [snappedf(dense_long, 0.1), snappedf(dense_short, 0.1)]
		report["phoneLayouts"].append(row)

	# Procedural dense garage probe: deterministically attempt 20/30 car layouts.
	for n in [20, 30]:
		var specs: Array = []
		for i in range(n):
			specs.append({"id": "v%d" % i, "length": 170, "width": 75})
		var started: int = Time.get_ticks_usec()
		var res: Dictionary = LayoutGenerator.generate_poses(specs, 1000, 700, 1000 + n, {
			"max_attempts": 120,
			"placement_attempts": 400,
			"require_some_blocked": true,
		})
		report["denseGarageProbe"][str(n)] = {
			"ok": bool(res.get("ok", false)),
			"attempts": int(res.get("attempts", 0)),
			"reason": str(res.get("reason", "")),
			"elapsedMs": snappedf(float(Time.get_ticks_usec() - started) / 1000.0, 0.1),
		}
	print(JSON.stringify(report, "  ", false))
	quit(0)
