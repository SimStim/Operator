extends RefCounted
## Immutable-by-convention record of one parked vehicle in a GameState.
## `bay` is presentation/determinism metadata; it is not part of the solver's
## canonical rules state key.

var vehicle_index: int = -1
var onboard: int = 0
var bay: int = -1


func _init(p_vehicle_index: int = -1, p_onboard: int = 0, p_bay: int = -1) -> void:
	vehicle_index = p_vehicle_index
	onboard = p_onboard
	bay = p_bay


func copy() -> RefCounted:
	return get_script().new(vehicle_index, onboard, bay)
