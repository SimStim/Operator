extends RefCounted
## Result of an exact solver query.

var winnable: bool = false
var witness: Array[String] = []
var next_winning_action: Dictionary = {"ok": false}
var solution_count: String = "0"
var solution_count_capped: bool = false
var metrics: Dictionary = {}


func _init() -> void:
	pass


func to_solver_json(level: RefCounted) -> Dictionary:
	return {
		"solvedWithRulesVersion": level.rules_version,
		"winnable": winnable,
		"witness": witness,
		"solutionCount": solution_count,
		"solutionCountCapped": solution_count_capped,
		"metrics": metrics,
	}
