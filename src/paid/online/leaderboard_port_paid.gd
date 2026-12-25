extends RefCounted
## Paid-only online leaderboard port placeholder (Milestone 3). Not wired into
## gameplay and contains no network calls yet. Kept in the isolated paid tree
## so free exports never ship the class, endpoint or sync fields.

const PaidEdition = preload("res://src/paid/edition/paid_edition.gd")
const SYNC_QUEUE_FIELD: String = "pendingLeaderboardScores"


func is_available() -> bool:
	return false


func submit_score(_level_id: String, _score: int, _assisted: bool) -> bool:
	# Server-validated paid leaderboard submission is deferred to a later
	# milestone; no fake success is reported here.
	return false


func sync_queue_field() -> String:
	return SYNC_QUEUE_FIELD


func endpoint() -> String:
	return PaidEdition.LEADERBOARD_ENDPOINT
