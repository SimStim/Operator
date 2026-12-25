extends RefCounted
## Paid-edition-only metadata and build-isolation sentinel (Milestone 3).
## This file is physically excluded from free exports and must never be
## referenced by shared code. The endpoint/ID values are placeholders used to
## verify free-artifact exclusion until the paid leaderboard route is wired.

const OPERATOR_PAID_SENTINEL: String = "OPERATOR_PAID_SENTINEL_v1"
const EDITION_ID: String = "paid"
const LEADERBOARD_ENDPOINT: String = "https://leaderboards.operator.invalid/v1/scores"
const LEADERBOARD_GAME_ID: String = "operator-paid-sentinel-game-id"


static func edition_id() -> String:
	return EDITION_ID


static func is_paid() -> bool:
	return true
