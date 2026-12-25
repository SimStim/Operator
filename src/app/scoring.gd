extends RefCounted
## Final scoring, scoreVersion = 2 (see GAME_RULES.md section 9 and
## IMPLEMENTATION_PLAN.md section 9.2). Pure deterministic integer/float math
## over the stored offline solver metrics; never runs a solver at runtime.

const SCORE_VERSION: int = 2


static func base_score_from_metrics(metrics: Dictionary) -> int:
	var winning: int = max(1, int(metrics.get("winningStates", 0)))
	var losing: int = max(0, int(metrics.get("losingStates", 0)))
	# 1000 + round_half_up(1000 * losing / winning).
	var rounded: int = int(floor((float(2000 * losing) + float(winning)) / float(2 * winning)))
	return 1000 + rounded


static func base_score(level: RefCounted) -> int:
	if level == null:
		return 1000
	var solver: Dictionary = level.solver_metadata if level.solver_metadata != null else {}
	var metrics: Dictionary = solver.get("metrics", {})
	return base_score_from_metrics(metrics)


static func compute(level: RefCounted, elapsed_ms: int, hint_calls: int = 0) -> Dictionary:
	var base: int = base_score(level)
	return compute_values(base, elapsed_ms, hint_calls)


static func compute_values(base: int, elapsed_ms: int, hint_calls: int = 0) -> Dictionary:
	var safe_base: int = max(0, base)
	var safe_ms: int = max(0, elapsed_ms)
	var calls: int = max(0, hint_calls)
	var elapsed_seconds: int = int(floor(float(safe_ms) / 1000.0))
	var max_time_loss: int = int(floor(float(safe_base * 10) / 100.0))
	var time_loss: int = min(elapsed_seconds, max_time_loss)
	var clean_score: int = max(0, safe_base - time_loss)
	var hint_penalty: int = int(floor(float(clean_score * 10) / 100.0))
	var hint_total_penalty: int = calls * hint_penalty
	var final_score: int = max(0, clean_score - hint_total_penalty)
	return {
		"scoreVersion": SCORE_VERSION,
		"baseScore": safe_base,
		"elapsedMs": safe_ms,
		"elapsedSeconds": elapsed_seconds,
		"timeLoss": time_loss,
		"cleanScore": clean_score,
		"hintCalls": calls,
		"hintPenalty": hint_penalty,
		"hintTotalPenalty": hint_total_penalty,
		"finalScore": final_score,
		"assisted": calls > 0,
	}
