extends RefCounted
## Exact solver tests: sample metrics, witness, next_winning_action, counts,
## capped counting, early doom and brute-force oracle agreement on tiny levels.

const GameState = preload("res://src/core/game_state.gd")
const ParkedVehicle = preload("res://src/core/parked_vehicle.gd")
const Rules = preload("res://src/core/rules.gd")
const Core = preload("res://src/core/core.gd")
const Solver = preload("res://src/core/solver.gd")
const Helpers = preload("res://tests/helpers.gd")

const NO_SHORTCUTS: Dictionary = {"auto_finish": false, "early_doom": false}


static func _reachable_states(level) -> Array:
	var initial = Rules.initial_state(level)
	var seen: Dictionary = {}
	var out: Array = []
	var key: String = Rules.canonical_key(level, initial)
	seen[key] = true
	out.append(initial)
	var head: int = 0
	while head < out.size():
		var state = out[head]
		head += 1
		for idx in Rules.legal_vehicle_indices_structural(level, state):
			var child = Rules.dispatch_fast(level, state, idx)
			if child == null:
				continue
			var ckey: String = Rules.canonical_key(level, child)
			if seen.has(ckey):
				continue
			seen[ckey] = true
			out.append(child)
	return out


static func _check_state_against_oracle(t, level, state, label: String) -> void:
	var oracle_win: bool = Helpers.oracle_winnable(level, state)
	var solver_win: bool = Solver.is_winnable(level, state)
	t.eq(solver_win, oracle_win, "%s: solver winnability matches oracle" % label)
	var key_before: String = Rules.canonical_key(level, state)
	var next: Dictionary = Solver.next_winning_action(level, state)
	t.eq(Rules.canonical_key(level, state), key_before, "%s: next_winning_action read-only" % label)
	if state.is_won():
		t.check(not bool(next.get("ok", true)), "%s: won state has no next action" % label)
		t.eq(str(next.get("reason", "")), "won", "%s: won reason" % label)
		return
	if not oracle_win:
		t.check(not bool(next.get("ok", true)), "%s: unwinnable state has no next action" % label)
		t.eq(str(next.get("reason", "")), "not_winnable", "%s: unwinnable reason" % label)
		return
	t.check(bool(next.get("ok", false)), "%s: winnable state yields a next action" % label)
	var vehicle_id: String = str(next.get("vehicle_id", ""))
	var oracle_actions: Array[String] = Helpers.oracle_winning_action_ids(level, state)
	t.check(oracle_actions.has(vehicle_id), "%s: next action is legal and winning (got %s, oracle %s)" % [label, vehicle_id, str(oracle_actions)])
	var idx: int = level.vehicle_index(vehicle_id)
	var child = Rules.dispatch_fast(level, state, idx)
	t.check(child != null, "%s: next action dispatch succeeds" % label)
	if child != null:
		t.check(child.is_won() or Solver.is_winnable(level, child), "%s: child of next action is winnable" % label)


static func run(t) -> void:
	t.begin("solver")
	var cache: Dictionary = Solver.new_cache()

	# --- Sample level exact proof and metrics ---
	var example = Helpers.load_example()
	t.check(example != null, "example parses")
	if example != null:
		var initial = Rules.initial_state(example)
		var solve_result = Solver.solve(example, initial, {"cache": cache, "solution_cap": 1000000})
		t.check(solve_result.winnable, "sample winnable")
		t.arr_eq(solve_result.witness, ["v0", "v1", "v2", "v3"], "sample witness full order")
		t.eq(solve_result.solution_count, "1", "sample exact solution count")
		t.eq(solve_result.solution_count_capped, false, "sample count not capped")
		var expected_metrics: Dictionary = {
			"legalFirstMoves": 1,
			"winningFirstMoves": 1,
			"losingFirstMoves": 0,
			"reachableStates": 5,
			"winningStates": 5,
			"losingStates": 0,
			"decisionStates": 4,
			"forcedStates": 4,
			"trapStates": 0,
			"autoFinishStates": 1,
			"maxSolutionDepth": 4,
		}
		t.eq(solve_result.metrics, expected_metrics, "sample exact metrics")
		t.eq(int(solve_result.metrics["winningStates"]) + int(solve_result.metrics["losingStates"]), int(solve_result.metrics["reachableStates"]), "winning+losing == reachable")
		var next0: Dictionary = solve_result.next_winning_action
		t.check(bool(next0.get("ok", false)), "sample initial has next winning action")
		t.eq(str(next0.get("vehicle_id", "")), "v0", "sample next winning action v0")
		var solve_json: Dictionary = solve_result.to_solver_json(example)
		t.eq(int(solve_json["solvedWithRulesVersion"]), 2, "solver json rules version")
		t.eq(solve_json["winnable"], true, "solver json winnable")
		t.eq(solve_json["solutionCount"], "1", "solver json solutionCount string")

		# Mid-game state solving and next actions.
		var st = initial
		for expected_next in ["v0", "v1", "v2", "v3"]:
			var next_res: Dictionary = Solver.next_winning_action(example, st, cache)
			t.check(bool(next_res.get("ok", false)), "sample next action ok at %s" % expected_next)
			t.eq(str(next_res.get("vehicle_id", "")), expected_next, "sample next action is %s" % expected_next)
			var action_res = Core.apply_action(example, st, expected_next, {"auto_finish": false, "early_doom": false})
			t.check(action_res.ok, "sample replay action %s ok" % expected_next)
			st = action_res.state_after
		t.check(st.is_won(), "sample replay finished won")
		var next_won: Dictionary = Solver.next_winning_action(example, st, cache)
		t.check(not bool(next_won.get("ok", true)), "won state next action false")
		t.eq(str(next_won.get("reason", "")), "won", "won state next action reason")

		# Mid-state witness is the remaining tail.
		var after_v0 = Core.apply_action(example, initial, "v0", NO_SHORTCUTS)
		var mid_witness: Array[String] = Solver.witness(example, after_v0.state_after, cache)
		t.arr_eq(mid_witness, ["v1", "v2", "v3"], "mid-state witness remaining tail")
		var mid_solve = Solver.solve(example, after_v0.state_after, {"cache": Solver.new_cache(), "solution_cap": 1000000})
		t.check(mid_solve.winnable, "mid-state winnable")
		t.eq(mid_solve.solution_count, "1", "mid-state solution count")
		t.eq(int(mid_solve.metrics["legalFirstMoves"]), 1, "mid-state legal first moves")
		t.eq(int(mid_solve.metrics["reachableStates"]), 4, "mid-state reachable states")

	# --- Brute-force oracle agreement across tiny levels/states ---
	var oracle_levels: Array = []
	var multi_solution = Helpers.simple_level(
		[
			{"id": "v0", "color": "red", "capacity": 1},
			{"id": "v1", "color": "red", "capacity": 1},
		],
		[["red", "red"]],
		[0],
		1,
		1
	)
	oracle_levels.append({"name": "multi_solution", "level": multi_solution})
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
	oracle_levels.append({"name": "jam_branch", "level": jam})
	var early_doom = Helpers.parse_level(Helpers.early_doom_data())
	oracle_levels.append({"name": "early_doom", "level": early_doom})
	if example != null:
		oracle_levels.append({"name": "example", "level": example})

	for entry in oracle_levels:
		var lv = entry["level"]
		var lname: String = str(entry["name"])
		t.check(lv != null, "%s fixture parses" % lname)
		if lv == null:
			continue
		var init_lv = Rules.initial_state(lv)
		var oracle_win_lv: bool = Helpers.oracle_winnable(lv, init_lv)
		t.eq(Solver.is_winnable(lv, init_lv), oracle_win_lv, "%s: initial winnability matches oracle" % lname)
		var oracle_count_res: Dictionary = Helpers.oracle_count(lv, init_lv, 1000000)
		var solver_count_res: Dictionary = Solver.count_solutions(lv, init_lv, 1000000)
		t.eq(solver_count_res["count"], oracle_count_res["count"], "%s: solution count matches oracle" % lname)
		t.eq(solver_count_res["capped"], oracle_count_res["capped"], "%s: capped flag matches oracle" % lname)
		if oracle_win_lv:
			var wit: Array[String] = Solver.witness(lv, init_lv)
			t.eq(wit.size(), lv.vehicles.size(), "%s: witness dispatches every vehicle" % lname)
			var unique_ids: Dictionary = {}
			for wid in wit:
				unique_ids[wid] = true
			t.eq(unique_ids.size(), lv.vehicles.size(), "%s: witness has no duplicate vehicle IDs" % lname)
			var wr = Helpers.replay(lv, wit, NO_SHORTCUTS)
			t.check(bool(wr["ok"]) and wr["state"].is_won(), "%s: witness replays to win" % lname)
		else:
			t.arr_eq(Solver.witness(lv, init_lv), [], "%s: unwinnable has empty witness" % lname)
		var states: Array = _reachable_states(lv)
		for si in range(states.size()):
			_check_state_against_oracle(t, lv, states[si], "%s state %d" % [lname, si])

	# --- Exact count, cap behavior and big decimal addition ---
	if multi_solution != null:
		var init_ms = Rules.initial_state(multi_solution)
		var ms_exact: Dictionary = Solver.count_solutions(multi_solution, init_ms, 1000000)
		t.eq(ms_exact["count"], "2", "multi-solution exact count 2")
		t.eq(ms_exact["capped"], false, "multi-solution exact not capped")
		var ms_cap1: Dictionary = Solver.count_solutions(multi_solution, init_ms, 1)
		t.eq(ms_cap1["count"], "1", "capped count stops at cap 1")
		t.eq(ms_cap1["capped"], true, "capped count flag true at cap 1")
		var ms_cap3: Dictionary = Solver.count_solutions(multi_solution, init_ms, 3)
		t.eq(ms_cap3["count"], "2", "count below cap stays exact")
		t.eq(ms_cap3["capped"], false, "count below cap not capped")
		var ms_solve = Solver.solve(multi_solution, init_ms, {"solution_cap": 1000000})
		t.check(ms_solve.winnable, "multi-solution winnable")
		t.eq(ms_solve.solution_count, "2", "solve reports exact count 2")
		t.check(ms_solve.metrics["legalFirstMoves"] >= 2, "multi-solution legal first moves")
		t.eq(ms_solve.metrics["losingFirstMoves"], 0, "multi-solution no losing first moves")
		var next_ms: Dictionary = Solver.next_winning_action(multi_solution, init_ms)
		t.eq(str(next_ms.get("vehicle_id", "")), "v0", "multi-solution deterministic first winning action")

	t.eq(
		Solver._add_decimal("999999999999999999999999999999", "1"),
		"1000000000000000000000000000000",
		"decimal bigint addition carries beyond 64-bit"
	)
	t.eq(Solver._add_decimal("0", "0"), "0", "decimal bigint zero add")
	t.eq(Solver._add_decimal("123", "877"), "1000", "decimal bigint simple add")

	# --- Early doom fixture: legal moves remain but no winning continuation ---
	if early_doom != null:
		var init_ed = Rules.initial_state(early_doom)
		var ed_solve = Solver.solve(early_doom, init_ed, {"solution_cap": 1000000})
		t.check(ed_solve.winnable, "early-doom fixture initial is winnable")
		t.eq(ed_solve.witness, ["B", "C", "A"], "early-doom fixture winning witness")
		t.eq(int(ed_solve.metrics["legalFirstMoves"]), 2, "early-doom legal first moves")
		t.eq(int(ed_solve.metrics["winningFirstMoves"]), 1, "early-doom winning first moves")
		t.eq(int(ed_solve.metrics["losingFirstMoves"]), 1, "early-doom losing first moves")
		t.check(int(ed_solve.metrics["losingStates"]) > 0, "early-doom has losing reachable states")
		t.check(int(ed_solve.metrics["trapStates"]) > 0, "early-doom has trap states")
		var next_ed: Dictionary = Solver.next_winning_action(early_doom, init_ed)
		t.eq(str(next_ed.get("vehicle_id", "")), "B", "early-doom next winning action is B not A")
		# Bad move A leads to a doomed state that still has legal move B.
		var raw_bad = Core.apply_action(early_doom, init_ed, "A", {"auto_finish": true, "early_doom": false})
		t.check(raw_bad.ok, "early-doom bad move A accepted without doom shortcut")
		t.eq(raw_bad.outcome, GameState.OUTCOME_ONGOING, "bad move A still structurally ongoing")
		t.arr_eq(Rules.legal_actions(early_doom, raw_bad.state_after), ["B"], "doomed state still has legal dispatch B")
		t.check(not Solver.is_winnable(early_doom, raw_bad.state_after), "solver proves bad-move state unwinnable")
		var doomed_next: Dictionary = Solver.next_winning_action(early_doom, raw_bad.state_after)
		t.check(not bool(doomed_next.get("ok", true)), "doomed state has no Frank hint")
		var doomed_solve = Solver.solve(early_doom, raw_bad.state_after, {"solution_cap": 1000000})
		t.eq(doomed_solve.winnable, false, "doomed solve result false")
		t.eq(doomed_solve.solution_count, "0", "doomed solution count 0")
		t.arr_eq(doomed_solve.witness, [], "doomed witness empty")
		t.eq(int(doomed_solve.metrics["legalFirstMoves"]), 1, "doomed state legal move count")
		t.eq(int(doomed_solve.metrics["winningFirstMoves"]), 0, "doomed state winning move count")
		# Full runtime action marks DOOMED_LOSS.
		var runtime_bad = Core.apply_action(early_doom, init_ed, "A", {"auto_finish": true, "early_doom": true})
		t.check(runtime_bad.ok, "runtime bad move accepted")
		t.eq(runtime_bad.outcome, GameState.OUTCOME_DOOMED_LOSS, "runtime bad move marks DOOMED_LOSS")
		t.eq(runtime_bad.state_after.outcome, GameState.OUTCOME_DOOMED_LOSS, "state outcome DOOMED_LOSS")
		var last_ev: Dictionary = runtime_bad.events[runtime_bad.events.size() - 1]
		t.eq(str(last_ev.get("type", "")), "outcome_changed", "early doom emits outcome_changed")
		t.eq(str(last_ev.get("to", "")), "DOOMED_LOSS", "early doom outcome event target")
		t.eq(Core.evaluate_outcome(early_doom, raw_bad.state_after, {"solver_cache": cache}), GameState.OUTCOME_DOOMED_LOSS, "Core.evaluate_outcome detects early doom")

	# --- No legal moves / unwinnable direct state ---
	if jam != null:
		var jam_initial = Rules.initial_state(jam)
		var bad_red = Core.apply_action(jam, jam_initial, "red0", {"early_doom": false})
		t.check(bad_red.ok, "jam red move accepted")
		t.eq(bad_red.outcome, GameState.OUTCOME_DEADLOCK_LOSS, "jam red move immediate deadlock")
		t.check(not Solver.is_winnable(jam, bad_red.state_after), "jam state not winnable")
		var jam_next: Dictionary = Solver.next_winning_action(jam, bad_red.state_after)
		t.check(not bool(jam_next.get("ok", true)), "jam state no next winning action")
		var jam_solve = Solver.solve(jam, bad_red.state_after, {"solution_cap": 1000000})
		t.eq(jam_solve.winnable, false, "jam solve unwinnable")
		t.eq(jam_solve.solution_count, "0", "jam solve count zero")
