extends RefCounted
## Frozen content bands for schemaVersion 2 / rulesVersion 2 (Milestone 3).
## These bounds gate shipped levels and tooling; they do not affect runtime
## rules or level content hashes. Synthetic unit-test fixtures may opt out via
## Validator options {"enforce_content_bounds": false}.

const WAITING_SLOTS_MIN: int = 2
const WAITING_SLOTS_MAX: int = 16
const PARKING_BAYS_MIN: int = 4
const PARKING_BAYS_MAX: int = 7

## Per-tier exact-solver search budget (reachable canonical states). Generator
## rejects over-budget candidates before solving; validator enforces it on
## shipped levels. Larger 20-30 vehicle candidates need the fallback strategy
## documented in docs/M4_MEASUREMENTS.md rather than these on-device budgets.
const TIER_MAX_REACHABLE_STATES: Dictionary = {
	"common": 500,
	"uncommon": 3000,
	"rare": 12000,
	"epic": 40000,
	"legendary": 60000,
}

## Recommended per-tier design guidance (documented, not hard-rejected beyond
## the global bands above).
const TIER_GUIDANCE: Dictionary = {
	"common": {"waitingSlots": [2, 4], "parkingBays": [4, 5]},
	"uncommon": {"waitingSlots": [3, 5], "parkingBays": [4, 5]},
	"rare": {"waitingSlots": [3, 6], "parkingBays": [4, 6]},
	"epic": {"waitingSlots": [4, 6], "parkingBays": [5, 7]},
	"legendary": {"waitingSlots": [4, 7], "parkingBays": [5, 7]},
}


static func max_reachable_states(tier: String) -> int:
	return int(TIER_MAX_REACHABLE_STATES.get(tier, 12000))


static func validate_level(level: RefCounted) -> Array[String]:
	var errors: Array[String] = []
	if level.waiting_slots_count < WAITING_SLOTS_MIN or level.waiting_slots_count > WAITING_SLOTS_MAX:
		errors.append(
			"waitingSlots %d is outside frozen content bounds %d..%d"
			% [level.waiting_slots_count, WAITING_SLOTS_MIN, WAITING_SLOTS_MAX]
		)
	if level.parking_bays < PARKING_BAYS_MIN or level.parking_bays > PARKING_BAYS_MAX:
		errors.append(
			"parkingBays %d is outside frozen content bounds %d..%d"
			% [level.parking_bays, PARKING_BAYS_MIN, PARKING_BAYS_MAX]
		)
	return errors
