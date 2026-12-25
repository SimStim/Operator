extends RefCounted
## Deterministic property/fuzz tests and auto-finish equivalence on tiny levels.

const LevelDef = preload("res://src/core/level_def.gd")
const GameState = preload("res://src/core/game_state.gd")
const Geometry = preload("res://src/core/geometry.gd")
const Rules = preload("res://src/core/rules.gd")
const Core = preload("res://src/core/core.gd")
const Solver = preload("res://src/core/solver.gd")
const Validator = preload("res://src/core/validator.gd")
const Helpers = preload("res://tests/helpers.gd")

const STRUCTURAL_ONLY: Dictionary = {
	"check_solver": false,
	"verify_hash": false,
	"require_hash": false,
	"require_solver": false,
}


static func _next(rng: Array) -> int:
	rng[0] = (int(rng[0]) * 48271) % 2147483647
	if int(rng[0]) == 0:
		rng[0] = 1
	return int(rng[0])


static func _directions_subset(rng: Array) -> Array:
	var all_dirs: Array = ["left", "right", "up", "down"]
	var count: int = 1 + (_next(rng) % 4)
	if count == 4:
		return all_dirs.duplicate()
	var start: int = _next(rng) % 4
	var out: Array = []
	# Rotate from a random start to get varied single/paired/triple subsets.
	for i in range(count):
		out.append(all_dirs[(start + i) % 4])
	return out


static func _generate_fixture(seed: int) -> Dictionary:
	## Deterministically generates a tiny structurally valid, non-auto-finish
	## level with footprints, feed and multi/single exit corridors.
	var rng: Array = [(seed * 7919 + 17) % 2147483647]
	for attempt in range(120):
		var n: int = 3 + (_next(rng) % 2)  # 3..4 vehicles
		var gw: int = 4
		var gh: int = 4
		var layouts: Array = []
		var specs: Array = []
		var placement_failed: bool = false
		for i in range(n):
			var placed: bool = false
			for place_try in range(12):
				var w: int = 1 + (_next(rng) % 2)
				var h: int = 1 + (_next(rng) % 2)
				var x: int = _next(rng) % (gw - w + 1)
				var y: int = _next(rng) % (gh - h + 1)
				var overlaps: bool = false
				for prev in layouts:
					if Geometry.rects_overlap(x, y, w, h, int(prev["x"]), int(prev["y"]), int(prev["width"]), int(prev["height"])):
						overlaps = true
						break
				if overlaps:
					continue
				layouts.append({"x": x, "y": y, "width": w, "height": h})
				placed = true
				break
			if not placed:
				placement_failed = true
				break
		if placement_failed:
			continue
		for i in range(n):
			var color: String = "red" if (i % 2 == 0) else "blue"
			var cap: int = 1 + (_next(rng) % 2)
			specs.append({
				"id": "v%d" % i,
				"type": "test",
				"color": color,
				"capacity": cap,
				"exitPaths": [],
				"layout": {
					"x": int(layouts[i]["x"]),
					"y": int(layouts[i]["y"]),
					"width": int(layouts[i]["width"]),
					"height": int(layouts[i]["height"]),
					"exitDirections": _directions_subset(rng),
				},
			})
		var data: Dictionary = {
			"schemaVersion": 1,
			"rulesVersion": 1,
			"id": "fuzz-%d" % seed,
			"title": "Fuzz %d" % seed,
			"tier": "tutorial",
			"colors": ["red", "blue"],
			"garage": {"width": gw, "height": gh},
			"feed": {"pattern": [0], "queues": [[]]},
			"waitingSlots": 1,
			"parkingBays": 1,
			"vehicles": specs,
		}
		var derived: Array = Helpers.derive_exit_paths_raw(data)
		for i in range(n):
			specs[i]["exitPaths"] = derived[i]

		var red_count: int = 0
		var blue_count: int = 0
		for spec in specs:
			if str(spec["color"]) == "red":
				red_count += int(spec["capacity"])
			else:
				blue_count += int(spec["capacity"])
		var tourist_colors: Array = []
		while red_count > 0 or blue_count > 0:
			if red_count > 0:
				tourist_colors.append("red")
				red_count -= 1
			if blue_count > 0:
				tourist_colors.append("blue")
				blue_count -= 1
		var total_tourists: int = tourist_colors.size()
		# Deterministic shuffle.
		for i in range(total_tourists - 1, 0, -1):
			var j: int = _next(rng) % (i + 1)
			var tmp = tourist_colors[i]
			tourist_colors[i] = tourist_colors[j]
			tourist_colors[j] = tmp
		var queue_count: int = 1 + (_next(rng) % 2)
		var queues: Array = []
		if queue_count == 1:
			queues.append(tourist_colors)
		else:
			var split: int = 1 + (_next(rng) % (total_tourists - 1))
			queues.append(tourist_colors.slice(0, split))
			queues.append(tourist_colors.slice(split, total_tourists))
		var pattern: Array = []
		var pattern_len: int = 1 + (_next(rng) % 3)
		for i in range(pattern_len):
			pattern.append(_next(rng) % queue_count)
		data["feed"] = {"pattern": pattern, "queues": queues}
		data["waitingSlots"] = 1 + (_next(rng) % min(3, total_tourists))
		data["parkingBays"] = 1 + (_next(rng) % 4)

		var parsed: Dictionary = LevelDef.from_dict(data)
		if not bool(parsed["ok"]):
			continue
		var level = parsed["level"]
		var structural: Dictionary = Validator.validate_dict(data, {}, STRUCTURAL_ONLY)
		if not bool(structural["ok"]):
			continue
		if Rules.can_auto_finish(level, Rules.initial_state(level)):
			continue
		return {"level": level, "seed": seed, "attempt": attempt, "data": data}
	return {}


static func _reachable_states(level) -> Array:
	var initial = Rules.initial_state(level)
	var seen: Dictionary = {}
	var out: Array = []
	seen[Rules.canonical_key(level, initial)] = true
	out.append(initial)
	var head: int = 0
	while head < out.size():
		var state = out[head]
		head += 1
		for idx in Rules.legal_vehicle_indices_structural(level, state):
			var child = Rules.dispatch_fast(level, state, idx)
			if child == null:
				continue
			var key: String = Rules.canonical_key(level, child)
			if seen.has(key):
				continue
			seen[key] = true
			out.append(child)
	return out


static func _brute_can_auto_finish(level, state) -> bool:
	if state.is_won() or state.garage_mask == 0:
		return false
	var garage_count: int = 0
	var all_unblocked: bool = true
	for i in range(level.vehicles.size()):
		if (state.garage_mask & (1 << i)) == 0:
			continue
		garage_count += 1
		if not Geometry.is_unblocked_in_mask(level, state.garage_mask, i):
			all_unblocked = false
	if not all_unblocked:
		return false
	return (level.parking_bays - state.parked.size()) >= garage_count


static func _check_state_invariants(t, level, state, label: String) -> void:
	t.check(state.waiting_slots.size() == level.waiting_slots_count, "%s: waiting slot count preserved" % label)
	t.check(state.parked.size() <= level.parking_bays, "%s: parking never exceeds P" % label)
	if state.parked.size() > 0:
		for slot in state.waiting_slots:
			if slot == "":
				t.eq(state.feed_cursor, level.feed_stream.size(), "%s: empty waiting slot only after feed exhausted" % label)
				break
	var parked_mask: int = 0
	for p in state.parked:
		var pbit: int = 1 << p.vehicle_index
		t.check((state.garage_mask & pbit) == 0, "%s: parked vehicle not still in garage" % label)
		t.check((parked_mask & pbit) == 0, "%s: no duplicate parked vehicle" % label)
		parked_mask |= pbit
		var vdef = level.vehicles[p.vehicle_index]
		t.check(p.onboard >= 0 and p.onboard < vdef.capacity, "%s: parked vehicle has free seat" % label)
	t.check((state.garage_mask & parked_mask) == 0, "%s: garage and parked sets disjoint" % label)
	var union_mask: int = state.garage_mask | parked_mask
	t.check((union_mask & ~level.all_vehicles_mask) == 0, "%s: no unknown vehicle bits" % label)
	if state.garage_mask != 0:
		var any_unblocked: bool = false
		for i in range(level.vehicles.size()):
			if (state.garage_mask & (1 << i)) != 0 and Geometry.is_unblocked_in_mask(level, state.garage_mask, i):
				any_unblocked = true
				break
		t.check(any_unblocked, "%s: unblocked invariant holds while garage non-empty" % label)
	# Per-colour conservation: remaining tourists == remaining free seats.
	var tourist_counts: Dictionary = {}
	for slot in state.waiting_slots:
		if slot != "":
			tourist_counts[slot] = int(tourist_counts.get(slot, 0)) + 1
	for ci in range(state.feed_cursor, level.feed_stream.size()):
		var c: String = level.feed_stream[ci]
		tourist_counts[c] = int(tourist_counts.get(c, 0)) + 1
	var seat_counts: Dictionary = {}
	for i in range(level.vehicles.size()):
		var v = level.vehicles[i]
		if (state.garage_mask & (1 << i)) != 0:
			seat_counts[v.color] = int(seat_counts.get(v.color, 0)) + v.capacity
	for p2 in state.parked:
		var v2 = level.vehicles[p2.vehicle_index]
		seat_counts[v2.color] = int(seat_counts.get(v2.color, 0)) + (v2.capacity - p2.onboard)
	for color in level.colors:
		t.eq(
			int(tourist_counts.get(color, 0)),
			int(seat_counts.get(color, 0)),
			"%s: per-colour conservation for %s" % [label, color]
		)


static func run(t) -> void:
	t.begin("properties")

	var fixtures: Array = []
	var example = Helpers.load_example()
	if example != null:
		fixtures.append({"name": "example", "level": example})
	var early_doom = Helpers.parse_level(Helpers.early_doom_data())
	if early_doom != null:
		fixtures.append({"name": "early_doom", "level": early_doom})
	var generated_count: int = 0
	var seed: int = 1
	var attempts: int = 0
	while generated_count < 6 and attempts < 120:
		var fixture: Dictionary = _generate_fixture(seed)
		seed += 1
		attempts += 1
		if fixture.is_empty():
			continue
		generated_count += 1
		fixtures.append({
			"name": "fuzz-seed-%d" % int(fixture["seed"]),
			"level": fixture["level"],
		})
	t.check(generated_count >= 4, "generated at least 4 valid random tiny fixtures (got %d)" % generated_count)

	for entry in fixtures:
		var fname: String = str(entry["name"])
		var level = entry["level"]
		var initial = Rules.initial_state(level)
		t.check(not Rules.can_auto_finish(level, initial), "%s: initial not auto-finish" % fname)
		t.check(Helpers.every_nonempty_subset_has_unblocked(level), "%s: every non-empty subset peels" % fname)
		# Independent geometry oracle agrees for all corridors.
		for i in range(level.vehicles.size()):
			var v = level.vehicles[i]
			for c in range(v.exit_directions.size()):
				var brute: Array[String] = Helpers.brute_corridor_blocker_ids(level, i, v.exit_directions[c])
				var geom: Array[String] = Geometry.corridor_blockers_ids(level, i, v.exit_directions[c])
				t.arr_eq(geom, brute, "%s: geometry matches cell oracle %s/%s" % [fname, v.id, v.exit_directions[c]])

		# Deterministic random legal dispatch walk + invariants.
		var rng: Array = [1234 + fname.length() * 97]
		var walk_state = Rules.initial_state(level)
		var walk_actions: Array[String] = []
		var walk_events: Array = []
		var steps: int = 0
		while steps < level.vehicles.size() + 1:
			steps += 1
			_check_state_invariants(t, level, walk_state, "%s walk step %d" % [fname, steps])
			if walk_state.outcome != GameState.OUTCOME_ONGOING:
				break
			var legal: Array[int] = Rules.legal_vehicle_indices(level, walk_state)
			if legal.is_empty():
				break
			var pick: int = legal[_next(rng) % legal.size()]
			var vid: String = level.vehicles[pick].id
			var before_key: String = Rules.canonical_key(level, walk_state)
			var res = Rules.apply_action(level, walk_state, vid, {"auto_finish": false})
			t.check(res.ok, "%s: random legal dispatch accepted" % fname)
			t.eq(Rules.canonical_key(level, walk_state), before_key, "%s: dispatch leaves prior state immutable" % fname)
			t.eq(res.state_after.action_count, walk_state.action_count + 1, "%s: action_count increments once" % fname)
			walk_actions.append(vid)
			for ev in res.events:
				walk_events.append(ev)
			walk_state = res.state_after
			# Replay the same prefix must produce identical state and events.
			var replay_prefix = Helpers.replay(level, walk_actions, {"auto_finish": false, "early_doom": false})
			t.check(bool(replay_prefix["ok"]), "%s: random prefix replay accepted" % fname)
			t.eq(Rules.canonical_key(level, replay_prefix["state"]), Rules.canonical_key(level, walk_state), "%s: random prefix state deterministic" % fname)
			t.eq(Helpers.events_signature(replay_prefix["events"]), Helpers.events_signature(walk_events), "%s: random prefix events deterministic" % fname)
			if res.outcome != GameState.OUTCOME_ONGOING:
				break

		# Reachable-state sweep: outcomes, solver oracle, auto-finish properties.
		var states: Array = _reachable_states(level)
		t.check(states.size() >= 1, "%s: reachable states collected" % fname)
		var cache: Dictionary = Solver.new_cache()
		for si in range(states.size()):
			var st = states[si]
			var slabel: String = "%s state %d" % [fname, si]
			_check_state_invariants(t, level, st, slabel)
			var brute_af: bool = _brute_can_auto_finish(level, st)
			t.eq(Rules.can_auto_finish(level, st), brute_af, "%s: auto-finish predicate matches brute condition" % slabel)
			var oracle_win: bool = Helpers.oracle_winnable(level, st)
			t.eq(Solver.is_winnable(level, st, cache), oracle_win, "%s: solver winnability matches oracle" % slabel)
			# Outcome priority check: win -> auto-finish -> deadlock -> doom -> ongoing.
			var expected_outcome: int = GameState.OUTCOME_ONGOING
			if st.is_won():
				expected_outcome = GameState.OUTCOME_WIN
			elif brute_af:
				expected_outcome = GameState.OUTCOME_AUTO_FINISH
			elif Rules.legal_vehicle_indices_structural(level, st).is_empty():
				expected_outcome = GameState.OUTCOME_DEADLOCK_LOSS
			elif not oracle_win:
				expected_outcome = GameState.OUTCOME_DOOMED_LOSS
			t.eq(Core.evaluate_outcome(level, st, {"solver_cache": cache}), expected_outcome, "%s: outcome order matches expected" % slabel)
			if brute_af:
				t.check(oracle_win, "%s: auto-finish state is winnable" % slabel)
				var auto_res = Core.auto_finish(level, st)
				t.check(auto_res.ok, "%s: auto_finish succeeds on auto-finish state" % slabel)
				t.eq(auto_res.outcome, GameState.OUTCOME_WIN, "%s: auto_finish outcome WIN" % slabel)
				t.check(auto_res.state_after.is_won(), "%s: auto_finish leaves board empty" % slabel)
				var auto_res_repeat = Core.auto_finish(level, st)
				t.eq(Helpers.events_signature(auto_res.events), Helpers.events_signature(auto_res_repeat.events), "%s: auto_finish events deterministic" % slabel)
				t.eq(Rules.canonical_key(level, auto_res.state_after), Rules.canonical_key(level, auto_res_repeat.state_after), "%s: auto_finish state deterministic" % slabel)
				# Consistency with manual ascending dispatch order.
				var manual_state = GameState.new(
					st.waiting_slots, st.feed_cursor, st.garage_mask, st.parked,
					GameState.OUTCOME_ONGOING, st.action_count
				)
				var manual_events: Array = []
				for idx in range(level.vehicles.size()):
					if (manual_state.garage_mask & (1 << idx)) == 0:
						continue
					var mr = Rules.apply_action(level, manual_state, level.vehicles[idx].id, {"auto_finish": false})
					t.check(mr.ok, "%s: manual auto-finish order dispatch ok" % slabel)
					for ev in mr.events:
						manual_events.append(ev)
					manual_state = mr.state_after
				t.check(manual_state.is_won(), "%s: manual full dispatch wins" % slabel)
				t.eq(Helpers.events_signature(auto_res.events), Helpers.events_signature(manual_events), "%s: auto_finish events match manual dispatch" % slabel)
			# Next action oracle check on reachable tiny states.
			var next: Dictionary = Solver.next_winning_action(level, st, cache)
			if st.is_won():
				t.check(not bool(next.get("ok", true)), "%s: won no hint" % slabel)
			elif not oracle_win:
				t.check(not bool(next.get("ok", true)), "%s: doomed no hint" % slabel)
			else:
				t.check(bool(next.get("ok", false)), "%s: winnable state hint available" % slabel)
				var winning_ids: Array[String] = Helpers.oracle_winning_action_ids(level, st)
				t.check(winning_ids.has(str(next.get("vehicle_id", ""))), "%s: hint is a legal winning action" % slabel)

		# Solver count/witness vs oracle on each fixture.
		var oracle_count = Helpers.oracle_count(level, initial, 1000000)
		var solver_count = Solver.count_solutions(level, initial, 1000000)
		t.eq(solver_count["count"], oracle_count["count"], "%s: solution count matches oracle" % fname)
		t.eq(solver_count["capped"], oracle_count["capped"], "%s: count capped flag matches oracle" % fname)
		if Solver.is_winnable(level, initial, cache):
			var wit: Array[String] = Solver.witness(level, initial, cache)
			var replay_w = Helpers.replay(level, wit, {"auto_finish": false, "early_doom": false})
			t.check(bool(replay_w["ok"]) and replay_w["state"].is_won(), "%s: solver witness replays to win" % fname)
