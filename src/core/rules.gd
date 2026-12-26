extends RefCounted
## Pure deterministic rules core: setup, legal actions, dispatch, boarding
## cascade, auto-finish and structural outcomes. Never imports scenes, time,
## floats or randomness. The solver uses dispatch_fast (no event allocation).

const LevelDef = preload("res://src/core/level_def.gd")
const GameState = preload("res://src/core/game_state.gd")
const ParkedVehicle = preload("res://src/core/parked_vehicle.gd")
const ActionResult = preload("res://src/core/action_result.gd")
const Geometry = preload("res://src/core/geometry.gd")


static func initial_state(level: LevelDef) -> GameState:
	var w: int = level.waiting_slots_count
	var waiting: Array[String] = []
	for i in range(w):
		if i < level.feed_stream.size():
			waiting.append(level.feed_stream[i])
		else:
			waiting.append("")
	var cursor: int = min(w, level.feed_stream.size())
	return GameState.new(waiting, cursor, level.all_vehicles_mask, [], GameState.OUTCOME_ONGOING, 0)


static func is_parking_full(level: LevelDef, state: GameState) -> bool:
	return state.parked.size() >= level.parking_bays


static func is_unblocked(level: LevelDef, state: GameState, vehicle_id: String) -> bool:
	var idx: int = level.vehicle_index(vehicle_id)
	if idx < 0:
		return false
	if (state.garage_mask & (1 << idx)) == 0:
		return false
	return Geometry.is_unblocked_in_mask(level, state.garage_mask, idx)


static func is_unblocked_index(level: LevelDef, state: GameState, vehicle_index: int) -> bool:
	if vehicle_index < 0 or vehicle_index >= level.vehicles.size():
		return false
	if (state.garage_mask & (1 << vehicle_index)) == 0:
		return false
	return Geometry.is_unblocked_in_mask(level, state.garage_mask, vehicle_index)


static func legal_vehicle_indices_structural(level: LevelDef, state: GameState) -> Array[int]:
	## Legality purely from garage geometry and a free parking bay. Ignores
	## state.outcome (used by the exact solver over raw rules states).
	var out: Array[int] = []
	if is_parking_full(level, state):
		return out
	for idx in range(level.vehicles.size()):
		if (state.garage_mask & (1 << idx)) == 0:
			continue
		if Geometry.is_unblocked_in_mask(level, state.garage_mask, idx):
			out.append(idx)
	return out


static func legal_vehicle_indices(level: LevelDef, state: GameState) -> Array[int]:
	var out: Array[int] = []
	if state.outcome != GameState.OUTCOME_ONGOING:
		return out
	return legal_vehicle_indices_structural(level, state)


static func legal_actions(level: LevelDef, state: GameState) -> Array[String]:
	var out: Array[String] = []
	for idx in legal_vehicle_indices(level, state):
		out.append(level.vehicles[idx].id)
	return out


static func _structural_rejection_reason(level: LevelDef, state: GameState, vehicle_index: int) -> String:
	if vehicle_index < 0 or vehicle_index >= level.vehicles.size():
		return "unknown_vehicle"
	if (state.garage_mask & (1 << vehicle_index)) == 0:
		return "not_in_garage"
	if not Geometry.is_unblocked_in_mask(level, state.garage_mask, vehicle_index):
		return "blocked"
	if is_parking_full(level, state):
		return "parking_full"
	return ""


static func rejection_reason(level: LevelDef, state: GameState, vehicle_id: String) -> String:
	if state.outcome != GameState.OUTCOME_ONGOING:
		return "not_ongoing"
	var idx: int = level.vehicle_index(vehicle_id)
	return _structural_rejection_reason(level, state, idx)


static func clear_corridor(level: LevelDef, state: GameState, vehicle_id: String) -> Dictionary:
	## Read-only query for presentation/debug: whether the single forward
	## corridor is clear; returns its heading angle (0..359). Never mutates state.
	var idx: int = level.vehicle_index(vehicle_id)
	if idx < 0 or (state.garage_mask & (1 << idx)) == 0:
		return {"ok": false, "reason": "not_in_garage"}
	var v = level.vehicles[idx]
	if Geometry.is_unblocked_in_mask(level, state.garage_mask, idx):
		return {
			"ok": true,
			"corridor_index": 0,
			"angle": int(v.pose_angle),
		}
	return {"ok": false, "reason": "blocked"}


static func blocked_feedback(level: LevelDef, state: GameState, vehicle_id: String) -> Dictionary:
	## Read-only bump-feedback query: nearest remaining blocker along the
	## vehicle's forward corridor plus exact fixed-point contact distance.
	## Presentation-only; never mutates state.
	var idx: int = level.vehicle_index(vehicle_id)
	if idx < 0:
		return {"ok": false, "reason": "unknown_vehicle", "vehicle_id": vehicle_id}
	if (state.garage_mask & (1 << idx)) == 0:
		return {"ok": false, "reason": "not_in_garage", "vehicle_id": vehicle_id}
	if Geometry.is_unblocked_in_mask(level, state.garage_mask, idx):
		return {"ok": true, "blocked": false, "vehicle_id": vehicle_id}
	var near: Dictionary = Geometry.nearest_blocker(level, state.garage_mask, idx)
	if near.is_empty():
		return {"ok": true, "blocked": true, "vehicle_id": vehicle_id}
	return {
		"ok": true,
		"blocked": true,
		"vehicle_id": vehicle_id,
		"corridor_index": 0,
		"angle": int(near["angle"]),
		"blocker_id": str(near["blocker_id"]),
		"blocker_index": int(near["blocker_index"]),
		"distance_fixed": int(near["distance_fixed"]),
	}


static func can_auto_finish(level: LevelDef, state: GameState) -> bool:
	if state.is_won():
		return false
	if state.garage_mask == 0:
		return false
	var free_bays: int = level.parking_bays - state.parked.size()
	if free_bays < 0:
		return false
	var garage_count: int = _popcount(state.garage_mask, level.vehicles.size())
	if free_bays < garage_count:
		return false
	for idx in range(level.vehicles.size()):
		if (state.garage_mask & (1 << idx)) == 0:
			continue
		if not Geometry.is_unblocked_in_mask(level, state.garage_mask, idx):
			return false
	return true


static func _popcount(mask: int, bit_count: int) -> int:
	var total: int = 0
	for i in range(bit_count):
		if (mask & (1 << i)) != 0:
			total += 1
	return total


static func _dispatch_core(level: LevelDef, state: GameState, vehicle_index: int, collect_events: bool) -> Dictionary:
	var reason: String = _structural_rejection_reason(level, state, vehicle_index)
	if reason != "":
		return {"ok": false, "reason": reason, "state": state, "events": []}

	var events: Array = []
	var waiting: Array[String] = []
	for slot in state.waiting_slots:
		waiting.append(slot)
	var parked: Array = []
	for p in state.parked:
		parked.append(ParkedVehicle.new(p.vehicle_index, p.onboard, p.bay))
	var feed_cursor: int = state.feed_cursor
	var garage_mask: int = state.garage_mask & ~(1 << vehicle_index)

	# Deterministic visual bay: leftmost free bay.
	var occupied_bays: Dictionary = {}
	for p2 in parked:
		occupied_bays[p2.bay] = true
	var bay: int = -1
	for b in range(level.parking_bays):
		if not occupied_bays.has(b):
			bay = b
			break
	if bay == -1:
		return {"ok": false, "reason": "parking_full", "state": state, "events": []}

	var dispatched_def = level.vehicles[vehicle_index]
	parked.append(ParkedVehicle.new(vehicle_index, 0, bay))
	if collect_events:
		events.append({
			"type": "vehicle_dispatched",
			"vehicle_id": dispatched_def.id,
			"vehicle_index": vehicle_index,
			"bay": bay,
		})

	# Parallel-friendly boarding cycle: each cycle sweeps every waiting slot
	# (a slot may board at most one tourist per cycle and is left empty during
	# the sweep), then removes full buses and frees their platforms, then in a
	# separate refill phase sweeps vacant slots left-to-right to pull feed
	# replacements. Repeat until no waiting tourist can board any present bus.
	# Bus choice stays deterministic: fewest remaining seats, tie -> oldest
	# parked (parked order).
	var cycle: int = 0
	while true:
		cycle += 1
		var boarded_any: bool = false
		for slot in range(waiting.size()):
			var slot_color: String = waiting[slot]
			if slot_color == "":
				continue
			var best_pos: int = -1
			var best_remaining: int = 0
			for pos in range(parked.size()):
				var p = parked[pos]
				var vdef = level.vehicles[p.vehicle_index]
				if vdef.color != slot_color:
					continue
				var remaining: int = vdef.capacity - p.onboard
				if remaining <= 0:
					continue
				if best_pos == -1 or remaining < best_remaining:
					best_pos = pos
					best_remaining = remaining
			if best_pos == -1:
				continue
			var chosen = parked[best_pos]
			var chosen_def = level.vehicles[chosen.vehicle_index]
			waiting[slot] = ""
			chosen.onboard += 1
			boarded_any = true
			if collect_events:
				events.append({
					"type": "tourist_boarded",
					"vehicle_id": chosen_def.id,
					"color": chosen_def.color,
					"slot": slot,
					"onboard": chosen.onboard,
					"capacity": chosen_def.capacity,
					"cycle": cycle,
				})
		# End of waiting-slot sweep: full buses leave, freeing their bays.
		var pos2: int = 0
		while pos2 < parked.size():
			var pchk = parked[pos2]
			var pchk_def = level.vehicles[pchk.vehicle_index]
			if pchk.onboard >= pchk_def.capacity:
				if collect_events:
					events.append({
						"type": "vehicle_departed",
						"vehicle_id": pchk_def.id,
						"vehicle_index": pchk.vehicle_index,
						"bay": pchk.bay,
						"cycle": cycle,
					})
				parked.remove_at(pos2)
			else:
				pos2 += 1
		# Separate refill phase: sweep vacant waiting slots left-to-right and
		# pull replacement tourists from the feed before the next cycle.
		if boarded_any:
			for slot in range(waiting.size()):
				if waiting[slot] != "" or feed_cursor >= level.feed_stream.size():
					continue
				var refill_color: String = level.feed_stream[feed_cursor]
				feed_cursor += 1
				waiting[slot] = refill_color
				if collect_events:
					events.append({
						"type": "slot_refilled",
						"slot": slot,
						"color": refill_color,
						"cycle": cycle,
					})
		if not boarded_any:
			break

	var next_state := GameState.new(
		waiting,
		feed_cursor,
		garage_mask,
		parked,
		state.outcome,
		state.action_count + 1
	)
	return {"ok": true, "reason": "", "state": next_state, "events": events}


static func dispatch_fast(level: LevelDef, state: GameState, vehicle_index: int) -> GameState:
	## Solver transition: applies one legal dispatch and cascade without events
	## or outcome shortcuts. Returns null if the dispatch is illegal.
	var result: Dictionary = _dispatch_core(level, state, vehicle_index, false)
	if not bool(result["ok"]):
		return null
	return result["state"]


static func make_outcome_changed_event(from_outcome: int, to_outcome: int) -> Dictionary:
	return {
		"type": "outcome_changed",
		"from": GameState.outcome_name(from_outcome),
		"to": GameState.outcome_name(to_outcome),
	}


static func evaluate_outcome(level: LevelDef, state: GameState, options: Dictionary = {}) -> int:
	## Structural outcome order: win -> auto-finish trigger -> immediate
	## deadlock -> ongoing. Early doom is layered on by Core.evaluate_outcome.
	if state.is_won():
		return GameState.OUTCOME_WIN
	if bool(options.get("auto_finish", true)) and can_auto_finish(level, state):
		return GameState.OUTCOME_AUTO_FINISH
	if legal_vehicle_indices_structural(level, state).is_empty():
		return GameState.OUTCOME_DEADLOCK_LOSS
	return GameState.OUTCOME_ONGOING


static func apply_action(level: LevelDef, state: GameState, vehicle_id: String, options: Dictionary = {}) -> ActionResult:
	## Raw core transition with structural outcome evaluation (win, optional
	## auto-finish trigger, immediate deadlock). Early doom is added by Core.
	if state.outcome != GameState.OUTCOME_ONGOING:
		return ActionResult.new(false, "not_ongoing", state, [], state.outcome)
	var idx: int = level.vehicle_index(vehicle_id)
	var result: Dictionary = _dispatch_core(level, state, idx, true)
	if not bool(result["ok"]):
		return ActionResult.new(false, str(result["reason"]), state, [], state.outcome)
	var next_state: GameState = result["state"]
	var events: Array = result["events"]
	var previous_outcome: int = state.outcome
	var new_outcome: int = evaluate_outcome(level, next_state, options)
	next_state.outcome = new_outcome
	if new_outcome != previous_outcome:
		events.append(make_outcome_changed_event(previous_outcome, new_outcome))
	return ActionResult.new(true, "", next_state, events, new_outcome)


static func resolve_dispatch(level: LevelDef, state: GameState, vehicle_id: String, options: Dictionary = {}) -> ActionResult:
	## Core.resolve_dispatch compatibility alias: dispatch + cascade + structural
	## outcome evaluation (no early-doom check).
	return apply_action(level, state, vehicle_id, options)


static func auto_finish(level: LevelDef, state: GameState) -> ActionResult:
	## Only valid when can_auto_finish is true. Equivalent to dispatching every
	## remaining garage vehicle in deterministic level order with normal
	## cascade semantics, then declaring WIN. Emits the same runtime event types.
	if not can_auto_finish(level, state):
		return ActionResult.new(false, "cannot_auto_finish", state, [], state.outcome)
	var remaining_indices: Array[int] = []
	for idx in range(level.vehicles.size()):
		if (state.garage_mask & (1 << idx)) != 0:
			remaining_indices.append(idx)
	var current_state: GameState = state
	var all_events: Array = []
	for idx2 in remaining_indices:
		var result: Dictionary = _dispatch_core(level, current_state, idx2, true)
		if not bool(result["ok"]):
			return ActionResult.new(false, str(result["reason"]), current_state, all_events, current_state.outcome)
		current_state = result["state"]
		for ev in result["events"]:
			all_events.append(ev)
	if not current_state.is_won():
		return ActionResult.new(false, "auto_finish_did_not_win", current_state, all_events, current_state.outcome)
	var previous_outcome: int = state.outcome
	current_state.outcome = GameState.OUTCOME_WIN
	all_events.append(make_outcome_changed_event(previous_outcome, GameState.OUTCOME_WIN))
	return ActionResult.new(true, "", current_state, all_events, GameState.OUTCOME_WIN)


static func canonical_key(level: LevelDef, state: GameState) -> String:
	## Canonical rules-state key for solver memoisation. Excludes presentation
	## bay assignment and outcome/action_count; includes waiting slot order,
	## feed cursor, remaining garage mask and parked order/onboard counts.
	var key: String = "g" + str(state.garage_mask) + "|f" + str(state.feed_cursor) + "|w"
	for slot in state.waiting_slots:
		key += str(slot.length()) + ":" + slot
	key += "|p"
	for p in state.parked:
		key += str(p.vehicle_index) + ":" + str(p.onboard) + ";"
	return key
