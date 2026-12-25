extends RefCounted
## Result of a dispatch, auto-finish or rejected action.

var ok: bool = false
var reason: String = ""
var state_after: RefCounted = null
var events: Array = []
var outcome: int = 0


func _init(
	p_ok: bool = false,
	p_reason: String = "",
	p_state_after: RefCounted = null,
	p_events: Array = [],
	p_outcome: int = 0
) -> void:
	ok = p_ok
	reason = p_reason
	state_after = p_state_after
	events = p_events
	outcome = p_outcome
