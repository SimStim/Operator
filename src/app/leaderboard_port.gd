extends RefCounted
## Base/no-op leaderboard port for the free build. Contains no backend URL,
## game ID, SDK dependency or online command. Paid builds keep any online
## implementation in an isolated directory outside this shared interface.


func is_available() -> bool:
	return false


func submit_score(_level_id: String, _score: int, _assisted: bool) -> bool:
	return false
