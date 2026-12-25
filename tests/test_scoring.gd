extends RefCounted
## Milestone 5 tests: final scoring (scoreVersion 2), hint/clean score ranking,
## Frank quip table rotation and score-version save resets.

const Scoring = preload("res://src/app/scoring.gd")
const SaveStore = preload("res://src/app/save_store.gd")
const FrankQuips = preload("res://src/app/frank_quips.gd")


static func _remove(path: String) -> void:
	var abs_path: String = ProjectSettings.globalize_path(path)
	for suffix in ["", ".tmp", ".bak"]:
		var p: String = abs_path + str(suffix)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


static func run(t) -> void:
	t.begin("scoring")
	t.eq(Scoring.SCORE_VERSION, 2, "scoreVersion 2")
	t.eq(Scoring.base_score_from_metrics({"winningStates": 42, "losingStates": 43}), 2024, "base score uses losing/winning ratio rounded half-up")
	t.eq(Scoring.base_score_from_metrics({"winningStates": 0, "losingStates": 0}), 1000, "base score min ratio 0")
	t.eq(Scoring.base_score_from_metrics({"winningStates": 8, "losingStates": 1}), 1125, "exact quarter ratio")
	t.eq(Scoring.base_score_from_metrics({"winningStates": 2000, "losingStates": 1}), 1001, "half-up rounding (.5 rounds up)")

	var fast: Dictionary = Scoring.compute_values(7356, 0, 0)
	t.eq(int(fast["baseScore"]), 7356, "compute base")
	t.eq(int(fast["timeLoss"]), 0, "no time loss at zero elapsed")
	t.eq(int(fast["cleanScore"]), 7356, "clean equals base at zero elapsed")
	t.eq(int(fast["finalScore"]), 7356, "clean final")
	t.check(not bool(fast["assisted"]), "zero calls not assisted")

	var one_hint: Dictionary = Scoring.compute_values(7356, 0, 1)
	t.eq(int(one_hint["hintCalls"]), 1, "one hint call")
	t.eq(int(one_hint["hintPenalty"]), 735, "10% of clean score floored (7356 -> 735)")
	t.eq(int(one_hint["hintTotalPenalty"]), 735, "single hint total penalty")
	t.eq(int(one_hint["finalScore"]), 6621, "one hint final score")
	t.check(bool(one_hint["assisted"]), "hint marks assisted")

	var many_hints: Dictionary = Scoring.compute_values(7356, 0, 6)
	t.eq(int(many_hints["hintPenalty"]), 735, "hint step stays fixed at 10% of clean score")
	t.eq(int(many_hints["finalScore"]), 7356 - 6 * 735, "linear hint penalty per call")
	var capped_hints: Dictionary = Scoring.compute_values(7356, 0, 20)
	t.eq(int(capped_hints["finalScore"]), 0, "hint final score floors at zero")

	var slow: Dictionary = Scoring.compute_values(2000, 5000 * 1000, 0)
	t.eq(int(slow["elapsedSeconds"]), 5000, "elapsed whole seconds floor")
	t.eq(int(slow["timeLoss"]), 200, "time loss capped at 10% of base score")
	t.eq(int(slow["cleanScore"]), 1800, "clean score after capped time loss")

	var partial_ms: Dictionary = Scoring.compute_values(2000, 1999, 0)
	t.eq(int(partial_ms["elapsedSeconds"]), 1, "elapsed floors milliseconds to seconds")
	t.eq(int(partial_ms["cleanScore"]), 1999, "1 second deduction")
	var timed_hint: Dictionary = Scoring.compute_values(2000, 3000, 2)
	t.eq(int(timed_hint["cleanScore"]), 1997, "clean after 3s wait")
	t.eq(int(timed_hint["hintPenalty"]), 199, "hint penalty uses clean score (floor 199.7)")
	t.eq(int(timed_hint["finalScore"]), 1997 - 2 * 199, "final combines time loss and hint penalty")

	# Frank quip table: non-empty, rotating, localized fallback, reset.
	var quips = FrankQuips.new()
	t.check(quips.count() >= 5, "Frank quip table has multiple entries")
	var q1: String = quips.next_quip()
	var q2: String = quips.next_quip()
	t.check(q1 != "" and q2 != "", "Frank quips non-empty")
	t.check(q1 != q2, "Frank quips rotate")
	quips.reset_rotation()
	t.eq(quips.next_quip(), q1, "Frank quip rotation can reset")
	t.eq(quips.billboard_text(), "Better Call Frank", "Frank billboard text loaded")
	quips._billboard = {}
	t.eq(quips.billboard_text(), "Better Call Frank", "Frank billboard text fallback")
	var missing = FrankQuips.new("res://data/i18n/does-not-exist.json")
	t.eq(missing.count(), 0, "missing quip file yields no quips without crashing")
	t.eq(missing.billboard_text(), "Better Call Frank", "missing quip file still has billboard fallback")

	# Clean scores rank above hinted scores even if a hinted run scores higher raw.
	var base: String = "user://test_scoring_rank_%d" % OS.get_process_id()
	var path: String = base + ".json"
	_remove(path)
	var store = SaveStore.new(path)
	store.load_save()
	var hinted_only: Dictionary = store.record_win("rank-level", 3000, 2, 2, true)
	t.eq(int(hinted_only["bestHintedScore"]), 3000, "hinted best stored")
	t.eq(int(hinted_only["bestScore"]), 3000, "hinted-only headline best is hinted score")
	var clean_after: Dictionary = store.record_win("rank-level", 2000, 2, 2, false)
	t.eq(int(clean_after["bestCleanScore"]), 2000, "clean best stored")
	t.eq(int(clean_after["bestHintedScore"]), 3000, "hinted best preserved")
	t.eq(int(clean_after["bestScore"]), 2000, "headline best prefers clean over raw higher hinted")
	var hinted_lower: Dictionary = store.record_win("rank-level", 1500, 2, 2, true)
	t.eq(int(hinted_lower["bestScore"]), 2000, "lower hinted score keeps clean headline")
	# scoreVersion change resets incomparable bests.
	var versioned: Dictionary = store.record_win("rank-level", 1000, 2, 3, false)
	t.eq(int(versioned["bestScore"]), 1000, "scoreVersion change resets bestScore")
	t.eq(int(versioned["bestCleanScore"]), 1000, "scoreVersion change resets clean best")
	t.check(versioned["bestHintedScore"] == null, "scoreVersion change clears hinted best")
	_remove(path)
