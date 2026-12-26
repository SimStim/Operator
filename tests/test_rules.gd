extends RefCounted
## Core rules tests: setup, cascade, boarding priority, outcomes, auto-finish,
## rejection feedback, determinism and witness replay.

const GameState = preload("res://src/core/game_state.gd")
const ParkedVehicle = preload("res://src/core/parked_vehicle.gd")
const Rules = preload("res://src/core/rules.gd")
const Core = preload("res://src/core/core.gd")
const Solver = preload("res://src/core/solver.gd")
const Helpers = preload("res://tests/helpers.gd")

const NO_SHORTCUTS: Dictionary = {"auto_finish": false, "early_doom": false}


static func _event_types(events: Array) -> Array[String]:
	var out: Array[String] = []
	for ev in events:
		out.append(str(ev.get("type", "")))
	return out


static func run(t) -> void:
	t.begin("rules")

	# --- Single bus boards multiple matching tourists incl. refills, departs ---
	var single = Helpers.simple_level(
		[{"id": "v0", "color": "red", "capacity": 4}],
		[["red", "red", "red", "red"]],
		[0],
		1,
		1
	)
	t.check(single != null, "single-bus level parses")
	if single != null:
		var init_s = Rules.initial_state(single)
		var res = Core.apply_action(single, init_s, "v0", NO_SHORTCUTS)
		t.check(res.ok, "single bus dispatch accepted")
		t.eq(res.outcome, GameState.OUTCOME_WIN, "single bus cascade wins")
		t.arr_eq(
			_event_types(res.events),
			[
				"vehicle_dispatched",
				"tourist_boarded", "slot_refilled",
				"tourist_boarded", "slot_refilled",
				"tourist_boarded", "slot_refilled",
				"tourist_boarded", "vehicle_departed",
				"outcome_changed",
			],
			"single bus event order"
		)
		var onboard_counts: Array[int] = []
		for ev in res.events:
			if str(ev["type"]) == "tourist_boarded":
				onboard_counts.append(int(ev["onboard"]))
		t.arr_eq(onboard_counts, [1, 2, 3, 4], "onboard increases one tourist at a time")
		var final = res.state_after
		t.check(final.is_won(), "single bus final state won")
		t.arr_eq(final.waiting_slots, [""], "feed exhausted leaves empty slot")
		t.eq(final.feed_cursor, 4, "feed cursor at end")
		t.eq(final.parked.size(), 0, "departed vehicle leaves parking")
		t.eq(final.action_count, 1, "action count increments")

	# --- Refill triggers older parked bus; chain across vehicles/departures ---
	var chain = Helpers.simple_level(
		[
			{"id": "A", "color": "red", "capacity": 2},
			{"id": "B", "color": "blue", "capacity": 1},
		],
		[["red", "blue", "red"]],
		[0],
		1,
		2
	)
	t.check(chain != null, "chain level parses")
	if chain != null:
		var state_c = Rules.initial_state(chain)
		var step1 = Core.apply_action(chain, state_c, "A", NO_SHORTCUTS)
		t.check(step1.ok, "chain step A accepted")
		t.eq(step1.outcome, GameState.OUTCOME_ONGOING, "chain step A ongoing")
		t.arr_eq(step1.state_after.waiting_slots, ["blue"], "step A refill blue")
		t.eq(step1.state_after.parked.size(), 1, "A remains parked partially filled")
		t.eq(int(step1.state_after.parked[0].onboard), 1, "A boarded one red")
		var step2 = Core.apply_action(chain, step1.state_after, "B", NO_SHORTCUTS)
		t.check(step2.ok, "chain step B accepted")
		t.eq(step2.outcome, GameState.OUTCOME_WIN, "chain step B wins")
		t.arr_eq(
			_event_types(step2.events),
			[
				"vehicle_dispatched",
				"tourist_boarded", "vehicle_departed", "slot_refilled",
				"tourist_boarded", "vehicle_departed",
				"outcome_changed",
			],
			"chain cascade event order"
		)
		t.eq(str(step2.events[1]["vehicle_id"]), "B", "B boards blue and departs")
		t.eq(str(step2.events[2]["vehicle_id"]), "B", "B departs before refill phase")
		t.eq(str(step2.events[4]["vehicle_id"]), "A", "refilled red triggers older A and departs")
		t.check(step2.state_after.is_won(), "chain final state won")

	# --- Parallel cycle: all waiting slots board in one cycle before full buses leave ---
	var cycle_level = Helpers.simple_level(
		[
			{"id": "A", "color": "blue", "capacity": 2},
			{"id": "B", "color": "red", "capacity": 2},
		],
		[["blue", "blue", "red", "red"]],
		[0],
		2,
		2
	)
	t.check(cycle_level != null, "cycle level parses")
	if cycle_level != null:
		var init_cy = Rules.initial_state(cycle_level)
		var res_cy = Core.apply_action(cycle_level, init_cy, "A", NO_SHORTCUTS)
		t.check(res_cy.ok, "cycle dispatch accepted")
		t.arr_eq(
			_event_types(res_cy.events),
			[
				"vehicle_dispatched",
				"tourist_boarded", "tourist_boarded", "vehicle_departed",
				"slot_refilled", "slot_refilled",
			],
			"both waiting slots board, full bus departs, then slots refill in cycle 1"
		)
		var board_cycles: Array[int] = []
		var dep_cycles: Array[int] = []
		for ev in res_cy.events:
			if str(ev["type"]) == "tourist_boarded":
				board_cycles.append(int(ev.get("cycle", 0)))
				t.eq(str(ev.get("vehicle_id", "")), "A", "blue slots board blue A")
			elif str(ev["type"]) == "vehicle_departed":
				dep_cycles.append(int(ev.get("cycle", 0)))
				t.eq(str(ev.get("vehicle_id", "")), "A", "A leaves after cycle sweep")
		t.arr_eq(board_cycles, [1, 1], "parallel slots board in the same cycle")
		t.arr_eq(dep_cycles, [1], "full bus departs at end of that cycle")
		t.arr_eq(res_cy.state_after.waiting_slots, ["red", "red"], "both slots refilled in slot order")
		t.eq(res_cy.state_after.feed_cursor, 4, "feed cursor advanced for both refills")
		t.eq(res_cy.state_after.parked.size(), 0, "A departed from parking")

	# --- Priority: fewest remaining seats beats older parked vehicle ---
	var priority = Helpers.simple_level(
		[
			{"id": "A", "color": "blue", "capacity": 4},
			{"id": "B", "color": "blue", "capacity": 2},
			{"id": "C", "color": "red", "capacity": 1},
		],
		[["blue", "red"]],
		[0],
		1,
		3
	)
	t.check(priority != null, "priority level parses")
	if priority != null:
		var parked_p: Array = [
			ParkedVehicle.new(0, 2, 0),  # A rem 2, older
			ParkedVehicle.new(1, 1, 1),  # B rem 1, newer
		]
		var st_p = GameState.new(["blue"], 1, 1 << 2, parked_p, GameState.OUTCOME_ONGOING, 2)
		var res_p = Core.apply_action(priority, st_p, "C", NO_SHORTCUTS)
		t.check(res_p.ok, "priority dispatch C accepted")
		var first_board: Dictionary = {}
		for ev in res_p.events:
			if str(ev["type"]) == "tourist_boarded":
				first_board = ev
				break
		t.eq(str(first_board.get("vehicle_id", "")), "B", "fewer remaining seats B pre-empts older A")
		t.eq(int(first_board.get("onboard", -1)), 2, "B reaches 2 onboard")
		# B departs; A stays parked with 2 onboard; C boards red and departs.
		t.eq(res_p.state_after.parked.size(), 1, "only A remains parked")
		t.eq(res_p.state_after.parked[0].vehicle_index, 0, "remaining parked is A")
		t.eq(int(res_p.state_after.parked[0].onboard), 2, "A onboard unchanged")

	# --- Priority tie: equal remaining seats -> oldest parked wins ---
	var tie_priority = Helpers.simple_level(
		[
			{"id": "A", "color": "blue", "capacity": 3},
			{"id": "B", "color": "blue", "capacity": 2},
			{"id": "C", "color": "red", "capacity": 1},
		],
		[["blue", "red"]],
		[0],
		1,
		3
	)
	t.check(tie_priority != null, "tie priority level parses")
	if tie_priority != null:
		var parked_t: Array = [
			ParkedVehicle.new(0, 1, 0),  # A rem 2, older
			ParkedVehicle.new(1, 0, 1),  # B rem 2, newer
		]
		var st_t = GameState.new(["blue"], 1, 1 << 2, parked_t, GameState.OUTCOME_ONGOING, 2)
		var res_t = Core.apply_action(tie_priority, st_t, "C", NO_SHORTCUTS)
		t.check(res_t.ok, "tie priority dispatch C accepted")
		var first_board_t: Dictionary = {}
		for ev in res_t.events:
			if str(ev["type"]) == "tourist_boarded":
				first_board_t = ev
				break
		t.eq(str(first_board_t.get("vehicle_id", "")), "A", "equal remaining seats picks oldest A")
		t.eq(res_t.state_after.parked.size(), 2, "both A and B still parked")
		t.eq(int(res_t.state_after.parked[0].onboard), 2, "A now has 2 onboard")
		t.eq(int(res_t.state_after.parked[1].onboard), 0, "B still has 0 onboard")

	# --- Newly arriving vehicle is newest and has no batch shortcut ---
	var newest = Helpers.simple_level(
		[
			{"id": "A", "color": "blue", "capacity": 2},
			{"id": "B", "color": "blue", "capacity": 2},
		],
		[["blue"]],
		[0],
		1,
		2
	)
	t.check(newest != null, "newest level parses")
	if newest != null:
		var parked_n: Array = [ParkedVehicle.new(0, 1, 0)]  # A rem 1
		var st_n = GameState.new(["blue"], 1, 1 << 1, parked_n, GameState.OUTCOME_ONGOING, 1)
		var res_n = Core.apply_action(newest, st_n, "B", NO_SHORTCUTS)
		t.check(res_n.ok, "newest dispatch B accepted")
		var board_vehicle: String = ""
		for ev in res_n.events:
			if str(ev["type"]) == "tourist_boarded":
				board_vehicle = str(ev["vehicle_id"])
				break
		t.eq(board_vehicle, "A", "older A with fewer remaining boards instead of newly arrived B")
		t.eq(res_n.state_after.parked.size(), 1, "new vehicle B remains parked")
		t.eq(res_n.state_after.parked[0].vehicle_index, 1, "B is the remaining parked vehicle")
		t.eq(int(res_n.state_after.parked[0].onboard), 0, "B has boarded nobody")

	# --- Parked unmatched vehicle stays parked across multiple dispatches ---
	var stay = Helpers.simple_level(
		[
			{"id": "A", "color": "blue", "capacity": 1},
			{"id": "B", "color": "red", "capacity": 1},
			{"id": "C", "color": "red", "capacity": 1},
		],
		[["red", "red", "blue"]],
		[0],
		1,
		2
	)
	t.check(stay != null, "stay level parses")
	if stay != null:
		var st_stay = Rules.initial_state(stay)
		var r_a = Core.apply_action(stay, st_stay, "A", NO_SHORTCUTS)
		t.check(r_a.ok, "stay dispatch A accepted")
		t.eq(r_a.state_after.parked.size(), 1, "A parks unmatched")
		var r_b = Core.apply_action(stay, r_a.state_after, "B", NO_SHORTCUTS)
		t.check(r_b.ok, "stay dispatch B accepted")
		t.eq(r_b.state_after.parked.size(), 1, "A still parked after B")
		t.eq(r_b.state_after.parked[0].vehicle_index, 0, "A still parked")
		var r_c = Core.apply_action(stay, r_b.state_after, "C", NO_SHORTCUTS)
		t.check(r_c.ok, "stay dispatch C accepted")
		t.eq(r_c.outcome, GameState.OUTCOME_WIN, "blue arrives and A departs to win")

	# --- Departure frees bay; parking never exceeds P ---
	var free_bay = Helpers.simple_level(
		[
			{"id": "red0", "color": "red", "capacity": 1},
			{"id": "blue0", "color": "blue", "capacity": 1},
		],
		[["red", "blue"]],
		[0],
		1,
		1
	)
	t.check(free_bay != null, "free-bay level parses")
	if free_bay != null:
		var r1 = Core.apply_action(free_bay, Rules.initial_state(free_bay), "red0", NO_SHORTCUTS)
		t.check(r1.ok, "first bay dispatch accepted")
		t.eq(r1.state_after.parked.size(), 0, "departure freed the only bay")
		var r2 = Core.apply_action(free_bay, r1.state_after, "blue0", NO_SHORTCUTS)
		t.check(r2.ok, "second dispatch accepted after bay free")
		t.eq(r2.outcome, GameState.OUTCOME_WIN, "second dispatch wins")

	# --- Full parking at rest and not won -> immediate deadlock loss ---
	var jam = Helpers.simple_level(
		[
			{"id": "red0", "color": "red", "capacity": 1},
			{"id": "blue0", "color": "blue", "capacity": 1},
		],
		[["blue", "red"]],
		[0],
		1,
		1
	)
	t.check(jam != null, "parking-jam level parses")
	if jam != null:
		var r_jam = Core.apply_action(jam, Rules.initial_state(jam), "red0", {"early_doom": false})
		t.check(r_jam.ok, "red dispatch accepted")
		t.eq(r_jam.outcome, GameState.OUTCOME_DEADLOCK_LOSS, "full parking at rest causes deadlock loss")
		t.eq(r_jam.state_after.parked.size(), 1, "parked red remains")
		t.eq(r_jam.state_after.garage_mask, 1 << 1, "blue remains in garage")
		t.eq(_event_types(r_jam.events)[-1], "outcome_changed", "deadlock emits outcome_changed")

	# --- Garage empty with unfinished parked vehicle -> immediate deadlock loss ---
	var unfinished = Helpers.simple_level(
		[{"id": "v0", "color": "red", "capacity": 2}],
		[["red", "red"]],
		[0],
		1,
		2
	)
	t.check(unfinished != null, "unfinished-level parses")
	if unfinished != null:
		var st_u = GameState.new(
			[""], 2, 0, [ParkedVehicle.new(0, 1, 0)], GameState.OUTCOME_ONGOING, 1
		)
		t.eq(Rules.evaluate_outcome(unfinished, st_u, {"auto_finish": false}), GameState.OUTCOME_DEADLOCK_LOSS, "garage empty unfinished parked is deadlock")
		t.eq(Core.evaluate_outcome(unfinished, st_u, {"auto_finish": false}), GameState.OUTCOME_DEADLOCK_LOSS, "Core classify agrees on garage-empty deadlock")

	# --- Rejections are pure no-ops; blocked vs parking-full reasons distinct ---
	var example = Helpers.load_example()
	t.check(example != null, "example parses for rejection tests")
	if example != null:
		var init_e = Rules.initial_state(example)
		var key_e: String = Rules.canonical_key(example, init_e)
		var blocked_res = Core.apply_action(example, init_e, "v3")
		t.check(not blocked_res.ok, "blocked dispatch rejected")
		t.eq(blocked_res.reason, "blocked", "blocked rejection reason")
		t.eq(blocked_res.events.size(), 0, "blocked rejection emits no events")
		t.eq(Rules.canonical_key(example, blocked_res.state_after), key_e, "blocked rejection state unchanged")
		t.eq(blocked_res.state_after.action_count, 0, "blocked rejection does not increment action count")

		var unknown_res = Core.apply_action(example, init_e, "nope")
		t.check(not unknown_res.ok, "unknown vehicle rejected")
		t.eq(unknown_res.reason, "unknown_vehicle", "unknown vehicle reason")
		t.eq(unknown_res.events.size(), 0, "unknown rejection no events")

		var not_garage_state = GameState.new(init_e.waiting_slots, init_e.feed_cursor, 0, [], GameState.OUTCOME_ONGOING, 0)
		var ng_res = Core.apply_action(example, not_garage_state, "v0")
		t.check(not ng_res.ok, "vehicle not in garage rejected")
		t.eq(ng_res.reason, "not_in_garage", "not_in_garage reason")

		var won_state = GameState.new(["", "", ""], 16, 0, [], GameState.OUTCOME_WIN, 4)
		var won_res = Core.apply_action(example, won_state, "v0")
		t.check(not won_res.ok, "action after terminal outcome rejected")
		t.eq(won_res.reason, "not_ongoing", "not_ongoing reason")
		t.eq(won_res.events.size(), 0, "not_ongoing no events")

	if jam != null:
		var jam_state = GameState.new(
			["blue"], 1, 1 << 1, [ParkedVehicle.new(0, 0, 0)], GameState.OUTCOME_ONGOING, 1
		)
		t.eq(Rules.rejection_reason(jam, jam_state, "blue0"), "parking_full", "unblocked vehicle with full parking reports parking_full")
		var full_res = Core.apply_action(jam, jam_state, "blue0", NO_SHORTCUTS)
		t.check(not full_res.ok, "parking-full dispatch rejected")
		t.eq(full_res.reason, "parking_full", "parking-full reason distinct from blocked")
		t.eq(full_res.events.size(), 0, "parking-full rejection no events")
		t.eq(Rules.canonical_key(jam, full_res.state_after), Rules.canonical_key(jam, jam_state), "parking-full state unchanged")
		# A blocked vehicle in a full parking state still reports blocked.
		t.eq(Rules.rejection_reason(example if example != null else jam, Rules.initial_state(example) if example != null else jam_state, "v3"), "blocked", "blocked takes precedence for blocked-tap feedback")

	# --- Empty feed / exhausted slots ---
	var tiny = Helpers.simple_level(
		[{"id": "v0", "color": "green", "capacity": 1}],
		[["green"]],
		[0],
		1,
		1
	)
	t.check(tiny != null, "tiny empty-feed level parses")
	if tiny != null:
		var res_tiny = Core.apply_action(tiny, Rules.initial_state(tiny), "v0", NO_SHORTCUTS)
		t.check(res_tiny.ok, "tiny dispatch accepted")
		t.eq(res_tiny.outcome, GameState.OUTCOME_WIN, "tiny wins")
		t.arr_eq(res_tiny.state_after.waiting_slots, [""], "exhausted feed leaves empty slot without error")

	# --- Determinism and witness replay ---
	if example != null:
		var replay_a = Helpers.replay(example, ["v0", "v1", "v2", "v3"], NO_SHORTCUTS)
		var replay_b = Helpers.replay(example, ["v0", "v1", "v2", "v3"], NO_SHORTCUTS)
		t.check(bool(replay_a["ok"]), "sample witness replay accepted")
		t.check(bool(replay_b["ok"]), "sample witness replay repeated accepted")
		t.eq(replay_a["state"].outcome, GameState.OUTCOME_WIN, "witness replay ends WIN")
		t.eq(replay_a["state"].is_won(), true, "witness replay board empty")
		t.eq(replay_a["state"].feed_cursor, example.feed_stream.size(), "witness replay exhausts feed")
		t.eq(Rules.canonical_key(example, replay_a["state"]), Rules.canonical_key(example, replay_b["state"]), "replay state deterministic")
		t.eq(Helpers.events_signature(replay_a["events"]), Helpers.events_signature(replay_b["events"]), "replay event list deterministic")

		# Runtime auto-finish trigger after v2 vs full witness with auto-finish disabled.
		var rt_state = Rules.initial_state(example)
		var rt1 = Core.apply_action(example, rt_state, "v0", {"solver_cache": Solver.new_cache()})
		t.check(rt1.ok, "runtime v0 accepted")
		t.eq(rt1.outcome, GameState.OUTCOME_ONGOING, "runtime after v0 ongoing")
		var rt2 = Core.apply_action(example, rt1.state_after, "v1", {"solver_cache": Solver.new_cache()})
		t.check(rt2.ok, "runtime v1 accepted")
		t.eq(rt2.outcome, GameState.OUTCOME_ONGOING, "runtime after v1 ongoing")
		var rt3 = Core.apply_action(example, rt2.state_after, "v2", {"solver_cache": Solver.new_cache()})
		t.check(rt3.ok, "runtime v2 accepted")
		t.eq(rt3.outcome, GameState.OUTCOME_AUTO_FINISH, "runtime after v2 triggers auto-finish")
		t.check(Rules.can_auto_finish(example, rt3.state_after), "auto-finish predicate true at trigger")
		var disabled_replay = Helpers.replay(example, ["v0", "v1", "v2", "v3"], NO_SHORTCUTS)
		t.check(bool(disabled_replay["ok"]) and disabled_replay["state"].is_won(), "full witness replay works with auto-finish disabled")

		# Auto-finish conditions on sample states.
		t.check(not Rules.can_auto_finish(example, Rules.initial_state(example)), "initial not auto-finish")
		t.check(not Rules.can_auto_finish(example, rt1.state_after), "after v0 not auto-finish")
		t.check(not Rules.can_auto_finish(example, rt2.state_after), "after v1 not auto-finish")
		t.check(Rules.can_auto_finish(example, rt3.state_after), "after v2 auto-finish")
		var two_remaining = GameState.new(
			example.feed_stream.slice(3, 6), 6,
			(1 << 2) | (1 << 3), [], GameState.OUTCOME_ONGOING, 2
		)
		t.check(not Rules.can_auto_finish(example, two_remaining), "blocked remaining garage vehicle prevents auto-finish")
		var empty_garage = GameState.new([""], 16, 0, [ParkedVehicle.new(0, 0, 0)], GameState.OUTCOME_ONGOING, 1)
		t.check(not Rules.can_auto_finish(example, empty_garage), "empty garage is not auto-finish")
		t.check(not Rules.can_auto_finish(example, replay_a["state"]), "won state is not auto-finish")

		# auto_finish resolves to WIN and matches manual remaining dispatch events.
		var auto_res = Core.auto_finish(example, rt3.state_after)
		t.check(auto_res.ok, "auto_finish accepted on trigger state")
		t.eq(auto_res.outcome, GameState.OUTCOME_WIN, "auto_finish returns WIN")
		t.check(auto_res.state_after.is_won(), "auto_finish empties board")
		var manual_from_trigger = GameState.new(
			rt3.state_after.waiting_slots, rt3.state_after.feed_cursor,
			rt3.state_after.garage_mask, rt3.state_after.parked, GameState.OUTCOME_ONGOING,
			rt3.state_after.action_count
		)
		var manual_res = Core.apply_action(example, manual_from_trigger, "v3", NO_SHORTCUTS)
		t.check(manual_res.ok, "manual remaining dispatch accepted")
		t.eq(Rules.canonical_key(example, auto_res.state_after), Rules.canonical_key(example, manual_res.state_after), "auto_finish board matches manual dispatch")
		t.eq(auto_res.state_after.action_count, manual_res.state_after.action_count, "auto_finish action count matches")
		var auto_core_events: Array = []
		for ev in auto_res.events:
			if str(ev["type"]) != "outcome_changed":
				auto_core_events.append(ev)
		var manual_core_events: Array = []
		for ev2 in manual_res.events:
			if str(ev2["type"]) != "outcome_changed":
				manual_core_events.append(ev2)
		t.eq(Helpers.events_signature(auto_core_events), Helpers.events_signature(manual_core_events), "auto_finish event stream matches manual dispatch events")
		# auto_finish rejects states not satisfying the condition.
		var bad_auto = Core.auto_finish(example, Rules.initial_state(example))
		t.check(not bad_auto.ok, "auto_finish rejected when condition false")
		t.eq(bad_auto.reason, "cannot_auto_finish", "auto_finish rejection reason")
		t.eq(bad_auto.events.size(), 0, "rejected auto_finish emits no events")

	# --- Tiny-level auto-finish: free bays < garage count prevents trigger ---
	var small_two = Helpers.simple_level(
		[
			{"id": "a", "color": "red", "capacity": 1},
			{"id": "b", "color": "red", "capacity": 1},
		],
		[["red", "red"]],
		[0],
		1,
		1
	)
	t.check(small_two != null, "small two-vehicle level parses")
	if small_two != null:
		t.check(not Rules.can_auto_finish(small_two, Rules.initial_state(small_two)), "free bays < garage count prevents auto-finish")
