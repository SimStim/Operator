extends RefCounted
## Public core-rules facade shared by runtime, solver, validator and tests.
## Adds exact-solver early-doom evaluation on top of Rules structural outcomes.

const LevelDef = preload("res://src/core/level_def.gd")
const GameState = preload("res://src/core/game_state.gd")
const ActionResult = preload("res://src/core/action_result.gd")
const Rules = preload("res://src/core/rules.gd")
const Solver = preload("res://src/core/solver.gd")


static func initial_state(level: LevelDef) -> GameState:
	return Rules.initial_state(level)


static func legal_actions(level: LevelDef, state: GameState) -> Array[String]:
	return Rules.legal_actions(level, state)


static func is_unblocked(level: LevelDef, state: GameState, vehicle_id: String) -> bool:
	return Rules.is_unblocked(level, state, vehicle_id)


static func blocked_feedback(level: LevelDef, state: GameState, vehicle_id: String) -> Dictionary:
	return Rules.blocked_feedback(level, state, vehicle_id)


static func clear_corridor(level: LevelDef, state: GameState, vehicle_id: String) -> Dictionary:
	return Rules.clear_corridor(level, state, vehicle_id)


static func rejection_reason(level: LevelDef, state: GameState, vehicle_id: String) -> String:
	return Rules.rejection_reason(level, state, vehicle_id)


static func is_parking_full(level: LevelDef, state: GameState) -> bool:
	return Rules.is_parking_full(level, state)


static func can_auto_finish(level: LevelDef, state: GameState) -> bool:
	return Rules.can_auto_finish(level, state)


static func auto_finish(level: LevelDef, state: GameState) -> ActionResult:
	return Rules.auto_finish(level, state)


static func evaluate_outcome(level: LevelDef, state: GameState, options: Dictionary = {}) -> int:
	## Exact outcome order at rest: win -> auto-finish trigger -> immediate
	## deadlock -> exact-solver early doom -> ongoing. Does not mutate state.
	var structural: int = Rules.evaluate_outcome(level, state, options)
	if structural != GameState.OUTCOME_ONGOING:
		return structural
	if not bool(options.get("early_doom", true)):
		return structural
	var cache: Variant = options.get("solver_cache", null)
	if not Solver.is_winnable(level, state, cache):
		return GameState.OUTCOME_DOOMED_LOSS
	return GameState.OUTCOME_ONGOING


static func apply_action(level: LevelDef, state: GameState, vehicle_id: String, options: Dictionary = {}) -> ActionResult:
	## Full runtime transition: raw rules dispatch + outcome order
	## (win -> auto-finish trigger -> immediate deadlock -> early doom).
	## options: auto_finish (default true), early_doom (default true),
	## solver_cache (optional Dictionary shared across actions).
	var result: ActionResult = Rules.apply_action(level, state, vehicle_id, options)
	if not result.ok:
		return result
	var early_doom_enabled: bool = bool(options.get("early_doom", true))
	if result.outcome == GameState.OUTCOME_ONGOING and early_doom_enabled:
		var cache: Variant = options.get("solver_cache", null)
		if not Solver.is_winnable(level, result.state_after, cache):
			result.state_after.outcome = GameState.OUTCOME_DOOMED_LOSS
			result.outcome = GameState.OUTCOME_DOOMED_LOSS
			result.events.append(Rules.make_outcome_changed_event(GameState.OUTCOME_ONGOING, GameState.OUTCOME_DOOMED_LOSS))
	return result


static func resolve_dispatch(level: LevelDef, state: GameState, vehicle_id: String, options: Dictionary = {}) -> ActionResult:
	## Alias for apply_action used by replay tooling; pass
	## {"auto_finish": false, "early_doom": false} for pure witness replay.
	return apply_action(level, state, vehicle_id, options)


static func canonical_key(level: LevelDef, state: GameState) -> String:
	return Rules.canonical_key(level, state)


static func new_solver_cache() -> Dictionary:
	return Solver.new_cache()
