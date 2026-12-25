extends RefCounted
## Milestone 2 placeholder only. The final scoring formula is Milestone 5
## (scoreVersion = 1); this exists so the win panel can show icon/number data.

const SCORE_VERSION: int = 1


static func compute(_level: RefCounted, elapsed_ms: int) -> int:
	var base: int = 1000
	var elapsed_seconds: int = int(elapsed_ms / 1000)
	var bonus: int = clampi(200 - elapsed_seconds * 10, 50, 200)
	return base + bonus
