extends RefCounted
## Immutable parsed vehicle definition, including derived corridor blocker masks.

var id: String = ""
var type: String = ""
var color: String = ""
var capacity: int = 0

# Layout data, parsed and validated.
var x: int = 0
var y: int = 0
var width: int = 0
var height: int = 0
var exit_directions: Array[String] = []

# exit_paths[c] is the list of vehicle IDs listed for corridor c, in file order.
var exit_paths: Array = []

# Derived parallel to exit_directions: blockers as vehicle indices and bitmasks.
var corridor_blocker_indices: Array = []
var corridor_blocker_masks: Array = []


func _init() -> void:
	pass
