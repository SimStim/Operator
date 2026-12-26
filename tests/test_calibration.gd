extends RefCounted
## Milestone 3 calibration/app-meta tests: phone aspect layouts, two-row
## parking, dense garage readability, frozen vehicle types/content bounds and
## pack manifests.

const BoardLayout = preload("res://src/presentation/board_layout.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const ContentBounds = preload("res://src/core/content_bounds.gd")
const LevelPack = preload("res://src/app/level_pack.gd")
const LeaderboardPort = preload("res://src/app/leaderboard_port.gd")
const Helpers = preload("res://tests/helpers.gd")

const PHONE_SIZES: Array[Vector2] = [
	Vector2(720, 1280),  # 9:16
	Vector2(720, 1560),  # 9:19.5
	Vector2(720, 1600),  # 9:20 (1080x2400 device logical size)
	Vector2(720, 1680),  # 9:21
]

const TYPE_FOOTPRINTS: Dictionary = {
	"car": Vector2i(170, 75),
	"minibus": Vector2i(210, 85),
	"coaster": Vector2i(250, 95),
	"long_bus": Vector2i(290, 100),
	"double_decker": Vector2i(330, 110),
}


static func _rects_overlap(a: Rect2, b: Rect2, eps: float = 0.01) -> bool:
	return a.position.x < b.end.x - eps and b.position.x < a.end.x - eps \
		and a.position.y < b.end.y - eps and b.position.y < a.end.y - eps


static func run(t) -> void:
	t.begin("calibration")
	t.eq(BoardLayout.QUEUE_TOKEN_DIAMETER, 44.0, "queue tourist diameter is fixed independent of feed length")
	# Frozen vehicle capacity table + loader checks.
	var types_res: Dictionary = VehicleTypes.load_file("res://data/vehicle_types.json")
	t.check(bool(types_res.get("ok", false)), "frozen vehicle_types.json loads")
	var caps: Dictionary = types_res.get("capacities", {})
	t.eq(caps, {"car": 4, "minibus": 8, "coaster": 12, "long_bus": 16, "double_decker": 24}, "frozen capacity table 4/8/12/16/24")
	var bad_types: Dictionary = VehicleTypes.capacities_from_dict({
		"schemaVersion": 2,
		"types": {"car": {"capacity": 0}},
	})
	t.check(not bool(bad_types["ok"]), "vehicle types rejects wrong schema")
	var bad_cap: Dictionary = VehicleTypes.capacities_from_dict({
		"schemaVersion": 1,
		"types": {"car": {"capacity": 0}},
	})
	t.check(not bool(bad_cap["ok"]), "vehicle types rejects non-positive capacity")

	# Frozen content bounds are enforced via ContentBounds helper.
	var example = Helpers.load_example()
	t.check(example != null, "example parses for bounds tests")
	if example != null:
		t.arr_eq(ContentBounds.validate_level(example), [], "shipped example satisfies content bounds")
		var saved_w: int = example.waiting_slots_count
		var saved_p: int = example.parking_bays
		example.waiting_slots_count = 1
		t.check(not ContentBounds.validate_level(example).is_empty(), "rejects W below bound")
		example.waiting_slots_count = 31
		t.check(not ContentBounds.validate_level(example).is_empty(), "rejects W above bound")
		example.waiting_slots_count = saved_w
		example.parking_bays = 3
		t.check(not ContentBounds.validate_level(example).is_empty(), "rejects P below 4")
		example.parking_bays = 8
		t.check(not ContentBounds.validate_level(example).is_empty(), "rejects P above 7")
		example.parking_bays = saved_p

	for size in PHONE_SIZES:
		var label: String = "%dx%d" % [int(size.x), int(size.y)]
		var m: Dictionary = BoardLayout.layout_metrics(size)
		var queue_rect: Rect2 = m["queue_rect"]
		var waiting_rect: Rect2 = m["waiting_rect"]
		var parking_rect: Rect2 = m["parking_rect"]
		var garage_rect: Rect2 = m["garage_rect"]
		var whole := Rect2(Vector2.ZERO, size)
		for rect_name in ["queue_rect", "waiting_rect", "parking_rect", "garage_rect"]:
			var r: Rect2 = m[rect_name]
			t.check(r.size.x > 100.0 and r.size.y > 40.0, "%s %s has positive size" % [label, rect_name])
			t.check(whole.encloses(r), "%s %s inside board" % [label, rect_name])
		t.check(queue_rect.end.y <= waiting_rect.position.y + 0.01, "%s queue before waiting" % label)
		t.check(waiting_rect.end.y <= parking_rect.position.y + 0.01, "%s waiting before parking" % label)
		t.check(parking_rect.end.y <= garage_rect.position.y + 0.01, "%s parking before garage" % label)
		t.check(garage_rect.size.y >= size.y * 0.24, "%s garage retains usable height" % label)

		# Billboard sits in the upper queue area; tourist columns span the full
		# queue panel and may continue behind the billboard/vault header.
		var billboard_rect: Rect2 = BoardLayout.queue_billboard_rect(queue_rect)
		var tokens_rect: Rect2 = BoardLayout.queue_tokens_rect(queue_rect)
		t.check(queue_rect.grow(0.01).encloses(billboard_rect), "%s billboard inside queue area" % label)
		t.check(queue_rect.grow(0.01).encloses(tokens_rect), "%s queue tokens area inside queue panel" % label)
		t.check(tokens_rect.position.y <= billboard_rect.position.y + 0.01, "%s queue tokens can extend behind billboard" % label)
		t.check(tokens_rect.end.y >= billboard_rect.end.y, "%s queue tokens span header height" % label)
		t.check(billboard_rect.size.y >= 50.0, "%s billboard readable height" % label)
		t.check(tokens_rect.size.y >= 90.0, "%s queue token area retains usable height" % label)

		# Waiting slots and queue columns at max frozen widths stay non-overlapping.
		var w_rects: Array[Rect2] = []
		for slot in range(ContentBounds.WAITING_SLOTS_MAX):
			var wr: Rect2 = BoardLayout.waiting_slot_rect(waiting_rect, ContentBounds.WAITING_SLOTS_MAX, float(m["gap"]), slot)
			t.check(waiting_rect.grow(0.05).encloses(wr), "%s waiting slot %d inside row" % [label, slot])
			t.check(wr.size.x >= 29.0, "%s waiting slot width >= 29" % label)
			for prev in w_rects:
				t.check(not _rects_overlap(wr, prev), "%s waiting slots do not overlap" % label)
			w_rects.append(wr)
		var q_rects: Array[Rect2] = []
		for qi in range(4):
			var qr: Rect2 = BoardLayout.queue_column_rect(queue_rect, 4, float(m["gap"]), qi)
			t.check(queue_rect.encloses(qr), "%s queue column %d inside" % [label, qi])
			t.check(qr.size.x >= 60.0, "%s queue column width >= 60" % label)
			for prev2 in q_rects:
				t.check(not _rects_overlap(qr, prev2), "%s queue columns do not overlap" % label)
			q_rects.append(qr)

		for p in range(ContentBounds.PARKING_BAYS_MIN, ContentBounds.PARKING_BAYS_MAX + 1):
			var info: Dictionary = BoardLayout.parking_bay_layout(parking_rect, p, float(m["gap"]))
			t.eq(int(info["rows"]), 1, "%s P=%d terminal calibrated to one row" % [label, p])
			t.eq(int(info["cols"]), p, "%s P=%d all platforms in one line" % [label, p])
			var lane: Rect2 = BoardLayout.parking_lane_rect(parking_rect, p, float(m["gap"]))
			t.check(parking_rect.grow(0.01).encloses(lane), "%s P=%d drive lane inside terminal" % [label, p])
			t.check(lane.position.y >= parking_rect.position.y + float(info["platform_h"]) - 1.0, "%s P=%d lane below platforms" % [label, p])
			var bay_rects: Array[Rect2] = []
			var centers_y: Array[float] = []
			for bay in range(p):
				var br: Rect2 = BoardLayout.parking_bay_rect(parking_rect, p, float(m["gap"]), bay)
				t.check(parking_rect.grow(0.01).encloses(br), "%s P=%d bay %d inside parking" % [label, p, bay])
				centers_y.append(BoardLayout.parking_platform_center(parking_rect, p, float(m["gap"]), bay).y)
				for prev_b in bay_rects:
					t.check(not _rects_overlap(br, prev_b), "%s P=%d bay cells do not overlap" % [label, p])
				bay_rects.append(br)
			for cy in centers_y:
				t.check(abs(cy - centers_y[0]) < 0.01, "%s P=%d platform centers share one horizontal line" % [label, p])
			var pitch: float = float(info["pitch"])
			for type_id in TYPE_FOOTPRINTS.keys():
				var fp: Vector2i = TYPE_FOOTPRINTS[type_id]
				var vis_last: Dictionary = BoardLayout.parking_vehicle_visual(parking_rect, p, float(m["gap"]), p - 1, fp)
				var size_last: Vector2 = vis_last["size"]
				var bbox_last: Rect2 = BoardLayout.parking_vehicle_rect(parking_rect, p, float(m["gap"]), p - 1, fp)
				t.check(Rect2(Vector2.ZERO, size).grow(0.01).encloses(bbox_last), "%s P=%d %s vehicle on-screen" % [label, p, type_id])
				t.check(min(size_last.x, size_last.y) >= 26.0, "%s P=%d %s readable short side (%.1f)" % [label, p, type_id, min(size_last.x, size_last.y)])
				t.eq(float(vis_last["angle"]), BoardLayout.TERMINAL_HEADING_DEG, "%s P=%d %s angled platform heading" % [label, p, type_id])
				# Parallel 45-degree vehicles must not overlap: perpendicular centre spacing >= width.
				var perp_space: float = pitch * sin(deg_to_rad(45.0))
				t.check(size_last.y <= perp_space + 0.01, "%s P=%d %s fits perpendicular platform pitch (%.1f <= %.1f)" % [label, p, type_id, size_last.y, perp_space])

		# Dense 30-vehicle garage readability with a 1000x700 design rectangle.
		var gm: Dictionary = BoardLayout.garage_view_metrics(size, 1000, 700)
		var dense_rects: Array[Rect2] = []
		for i in range(30):
			var col: int = i % 5
			var row: int = i / 5
			var vdata: Dictionary = BoardLayout.garage_vehicle_visual_rect(100 + col * 200, 60 + row * 115, 0, 170, 75, gm)
			var vsize: Vector2 = vdata["size"]
			var center_board: Vector2 = vdata["center"]
			var vrect := Rect2(center_board - vsize * 0.5, vsize)
			t.check(garage_rect.grow(0.01).encloses(vrect), "%s dense vehicle %d inside garage viewport" % [label, i])
			t.check(min(vsize.x, vsize.y) >= 40.0, "%s dense vehicle %d readable short side (%.1f)" % [label, i, min(vsize.x, vsize.y)])
			for prev3 in dense_rects:
				t.check(not _rects_overlap(vrect, prev3), "%s dense vehicles do not overlap" % label)
			dense_rects.append(vrect)

	# Pack manifests: source tree exposes free + paid; direct validation paths.
	var packs_res: Dictionary = LevelPack.load_all()
	t.check(bool(packs_res.get("ok", false)), "source pack manifests load: " + str(packs_res.get("errors", [])))
	var pack_ids: Dictionary = {}
	var free_pack: Dictionary = {}
	var paid_pack: Dictionary = {}
	for pack in packs_res.get("packs", []):
		pack_ids[str(pack["id"])] = true
		if str(pack["id"]) == "free":
			free_pack = pack
		elif str(pack["id"]) == "paid":
			paid_pack = pack
	t.check(pack_ids.has("free"), "free pack manifest present")
	t.check(pack_ids.has("paid"), "paid pack manifest present in source tree")
	t.check(not free_pack.is_empty() and bool(free_pack["levels"].has("level-0001")), "free pack includes level-0001")
	t.check(not free_pack.is_empty() and not bool(free_pack.get("paidOnly", false)), "free pack not marked paidOnly")
	t.check(not paid_pack.is_empty() and bool(paid_pack.get("paidOnly", false)), "paid pack marked paidOnly")
	if not free_pack.is_empty() and not paid_pack.is_empty():
		for lid in free_pack["levels"]:
			t.check((paid_pack["levels"] as Array).has(lid), "paid pack includes free level %s" % str(lid))
			t.check(FileAccess.file_exists("res://data/levels/%s.json" % str(lid)), "pack level file exists: %s" % str(lid))
	var bad_pack: Dictionary = LevelPack.load_dict({"schemaVersion": 1, "id": "x", "levels": ["a", "a"]})
	t.check(not bool(bad_pack["ok"]), "pack loader rejects duplicate levels")
	var bad_pack_schema: Dictionary = LevelPack.load_dict({"schemaVersion": 2, "id": "x", "levels": []})
	t.check(not bool(bad_pack_schema["ok"]), "pack loader rejects unknown schema")

	# Free/base leaderboard port is a no-op with no backend capability.
	var port = LeaderboardPort.new()
	t.eq(port.is_available(), false, "base leaderboard port unavailable")
	t.eq(port.submit_score("level-0001", 1000, false), false, "base leaderboard port never submits")
