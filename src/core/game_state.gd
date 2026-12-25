extends RefCounted
## Immutable-by-convention snapshot of a level's rules state.
## All functions that change state return a new GameState; presentation reads
## snapshots; the solver treats them as values.

const OUTCOME_ONGOING: int = 0
const OUTCOME_WIN: int = 1
const OUTCOME_AUTO_FINISH: int = 2
const OUTCOME_DEADLOCK_LOSS: int = 3
const OUTCOME_DOOMED_LOSS: int = 4

const OUTCOME_NAMES: Dictionary = {
	OUTCOME_ONGOING: "ONGOING",
	OUTCOME_WIN: "WIN",
	OUTCOME_AUTO_FINISH: "AUTO_FINISH",
	OUTCOME_DEADLOCK_LOSS: "DEADLOCK_LOSS",
	OUTCOME_DOOMED_LOSS: "DOOMED_LOSS",
}

var waiting_slots: Array[String] = []
var feed_cursor: int = 0
var garage_mask: int = 0
var parked: Array = []  # Array of ParkedVehicle, oldest first
var outcome: int = OUTCOME_ONGOING
var action_count: int = 0


func _init(
	p_waiting_slots: Array = [],
	p_feed_cursor: int = 0,
	p_garage_mask: int = 0,
	p_parked: Array = [],
	p_outcome: int = OUTCOME_ONGOING,
	p_action_count: int = 0
) -> void:
	waiting_slots = []
	for slot in p_waiting_slots:
		waiting_slots.append(str(slot))
	feed_cursor = p_feed_cursor
	garage_mask = p_garage_mask
	parked = []
	for p in p_parked:
		parked.append(p)
	outcome = p_outcome
	action_count = p_action_count


func is_won() -> bool:
	# Every vehicle has departed iff the garage and parked set are both empty.
	return garage_mask == 0 and parked.is_empty()


func parked_mask() -> int:
	var mask: int = 0
	for p in parked:
		mask |= 1 << p.vehicle_index
	return mask


func departed_mask(all_vehicles_mask: int) -> int:
	return all_vehicles_mask & ~(garage_mask | parked_mask())


func parked_vehicle_position(vehicle_index: int) -> int:
	for i in range(parked.size()):
		if parked[i].vehicle_index == vehicle_index:
			return i
	return -1


static func outcome_name(value: int) -> String:
	return str(OUTCOME_NAMES.get(value, "UNKNOWN"))
