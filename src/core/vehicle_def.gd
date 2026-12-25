extends RefCounted
## Immutable parsed vehicle definition (rulesVersion 2): oriented footprint
## pose + single forward exit corridor blocker set/mask.

var id: String = ""
var type: String = ""
var color: String = ""
var capacity: int = 0

# Oriented pose in garage design coordinates. x/y are the footprint center;
# angle is integer degrees 0..359 (0 = screen right/east, clockwise positive);
# length is along the heading, width is perpendicular.
var pose_x: int = 0
var pose_y: int = 0
var pose_angle: int = 0
var length: int = 0
var width: int = 0

# exit_paths is the flat list of blocker vehicle IDs in file order.
var exit_paths: Array[String] = []
var blocker_indices: Array[int] = []
var blocker_mask: int = 0


func _init() -> void:
	pass
