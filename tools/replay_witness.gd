extends SceneTree
## Replays a level's stored witness through runtime rules with auto-finish and
## early-doom shortcuts disabled (normal single-dispatch semantics).
## Usage: godot --headless --path . --script res://tools/replay_witness.gd [-- level.json]

const LevelDef = preload("res://src/core/level_def.gd")
const GameState = preload("res://src/core/game_state.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const Rules = preload("res://src/core/rules.gd")
const Core = preload("res://src/core/core.gd")
const Solver = preload("res://src/core/solver.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"
const DEFAULT_LEVEL: String = "res://data/levels/proto-example.json"


func _initialize() -> void:
	var types_res: Dictionary = VehicleTypes.load_file(TYPES_PATH)
	if not bool(types_res["ok"]):
		printerr("vehicle type table error: " + str(types_res["errors"]))
		quit(1)
		return
	var capacities: Dictionary = types_res["capacities"]
	var level_path: String = DEFAULT_LEVEL
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		level_path = str(args[0])
		if not level_path.begins_with("res://") and not level_path.begins_with("/"):
			level_path = "res://" + level_path
	var parsed: Dictionary = LevelDef.from_file(level_path, capacities)
	if not bool(parsed["ok"]):
		printerr("level parse failed: " + str(parsed["errors"]))
		quit(1)
		return
	var level = parsed["level"]
	var witness_ids: Array[String] = []
	if level.solver_metadata.has("witness") and typeof(level.solver_metadata["witness"]) == TYPE_ARRAY:
		for wid in level.solver_metadata["witness"]:
			witness_ids.append(str(wid))
	else:
		witness_ids = Solver.witness(level, Rules.initial_state(level))
	if witness_ids.is_empty():
		printerr("no witness available")
		quit(1)
		return

	var state = Rules.initial_state(level)
	print("Replay %s witness=%s" % [level.id, str(witness_ids)])
	for i in range(witness_ids.size()):
		var vid: String = witness_ids[i]
		var res = Core.apply_action(level, state, vid, {"auto_finish": false, "early_doom": false})
		if not res.ok:
			printerr("step %d ('%s') rejected: %s" % [i, vid, res.reason])
			quit(1)
			return
		print("  %d. %s -> outcome=%s events=%d" % [i + 1, vid, GameState.outcome_name(res.outcome), res.events.size()])
		for ev in res.events:
			if str(ev.get("type", "")) != "slot_refilled" and str(ev.get("type", "")) != "tourist_boarded":
				print("      " + str(ev))
		state = res.state_after
	var won: bool = state.is_won() and state.outcome == GameState.OUTCOME_WIN
	print("Result: %s (garage_mask=%d, parked=%d)" % ["WIN" if won else "NOT WIN", state.garage_mask, state.parked.size()])
	quit(0 if won else 1)
