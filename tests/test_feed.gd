extends RefCounted
## Feed-stream construction and initial setup tests (GAME_RULES 2 / 2.1 / 2.2).

const Feed = preload("res://src/core/feed.gd")
const Rules = preload("res://src/core/rules.gd")
const Helpers = preload("res://tests/helpers.gd")


static func run(t) -> void:
	t.begin("feed")

	# Pattern [0,1] alternates while both queues non-empty, then drains remainder.
	var r1: Dictionary = Feed.build_feed(
		[["a", "b", "c"], ["d", "e"]],
		[0, 1]
	)
	t.arr_eq(r1["stream"], ["a", "d", "b", "e", "c"], "pattern [0,1] alternation + fallback")
	t.arr_eq(r1["sources"], [0, 1, 0, 1, 0], "pattern [0,1] source record")
	t.arr_eq(Feed.build_stream([["a", "b", "c"], ["d", "e"]], [0, 1]), ["a", "d", "b", "e", "c"], "build_stream convenience")

	# Pattern [0] drains queue 0, then queue 1, then queue 2...
	t.arr_eq(
		Feed.build_stream([["a", "b"], ["c", "d"], ["e"]], [0]),
		["a", "b", "c", "d", "e"],
		"pattern [0] drains queues in index order"
	)

	# Pattern blocks [0,0,1,1].
	t.arr_eq(
		Feed.build_stream([["a", "b", "c"], ["d", "e", "f"]], [0, 0, 1, 1]),
		["a", "b", "d", "e", "c", "f"],
		"pattern [0,0,1,1] blocks with fallback"
	)

	# 3+ queues and cyclic fallback scan wrapping around.
	var r3: Dictionary = Feed.build_feed(
		[["a"], ["b1", "b2"], ["c1", "c2"]],
		[1, 2]
	)
	t.arr_eq(r3["stream"], ["b1", "c1", "b2", "c2", "a"], "3 queues cyclic pattern + fallback")
	t.arr_eq(r3["sources"], [1, 2, 1, 2, 0], "3 queues sources")

	# Empty preferred queue falls back to next non-empty queue, wrapping.
	t.arr_eq(
		Feed.build_stream([["a", "b"], [], ["c"]], [1]),
		["c", "a", "b"],
		"fallback scan wraps past empty preferred queue"
	)

	# Fallback to preferred+1 order when there are multiple non-empty queues.
	t.arr_eq(
		Feed.build_stream([["a"], ["b"], ["c"]], [1]),
		["b", "c", "a"],
		"fallback scan uses cyclic index order from preferred"
	)

	# All-empty queue / empty queues do not crash.
	var empty_feed: Dictionary = Feed.build_feed([[], []], [0, 1])
	t.arr_eq(empty_feed["stream"], [], "all-empty queues produce empty feed")
	t.arr_eq(empty_feed["sources"], [], "all-empty queues produce empty sources")
	t.arr_eq(Feed.build_stream([], [0]), [], "no queues produce empty feed")

	# Example level feed and initial setup.
	var level = Helpers.load_example()
	t.check(level != null, "example level parses")
	if level == null:
		return
	var expected_stream: Array[String] = [
		"red", "red", "blue", "blue", "red", "red", "green", "green",
		"red", "red", "blue", "blue", "red", "red", "green", "green",
	]
	t.arr_eq(level.feed_stream, expected_stream, "example feed stream matches documented merge")
	t.eq(level.feed_stream.size(), 16, "example feed length")
	t.eq(level.feed_stream.size(), level.vehicles.size() * 4, "example feed length equals total seats")
	var counts: Dictionary = {}
	for c in level.feed_stream:
		counts[c] = int(counts.get(c, 0)) + 1
	t.eq(int(counts.get("red", 0)), 8, "example red tourist count")
	t.eq(int(counts.get("blue", 0)), 4, "example blue tourist count")
	t.eq(int(counts.get("green", 0)), 4, "example green tourist count")

	var source_counts: Dictionary = {}
	for s in level.feed_sources:
		source_counts[s] = int(source_counts.get(s, 0)) + 1
	t.eq(int(source_counts.get(0, 0)), 8, "queue 0 consumed exactly once")
	t.eq(int(source_counts.get(1, 0)), 8, "queue 1 consumed exactly once")

	var initial = Rules.initial_state(level)
	t.arr_eq(initial.waiting_slots, ["red", "red", "blue"], "initial waiting row is first W feed tourists")
	t.eq(initial.feed_cursor, 3, "initial feed cursor equals W")
	t.eq(initial.garage_mask, level.all_vehicles_mask, "initial garage has every vehicle")
	t.eq(initial.parked.size(), 0, "initial parking empty")
	t.eq(initial.outcome, 0, "initial outcome ongoing")
	t.eq(initial.action_count, 0, "initial action count zero")
	t.check(not Rules.can_auto_finish(level, initial), "example initial state is not auto-finish")

	# W == N fills every waiting slot and exhausts feed; W > N rejected in validator tests.
	var w_eq_n = Helpers.simple_level(
		[{"id": "v0", "color": "red", "capacity": 3}],
		[["red", "red", "red"]],
		[0],
		3,
		1
	)
	t.check(w_eq_n != null, "W == N level parses")
	if w_eq_n != null:
		var init_full = Rules.initial_state(w_eq_n)
		t.arr_eq(init_full.waiting_slots, ["red", "red", "red"], "W == N initial row full")
		t.eq(init_full.feed_cursor, 3, "W == N feed exhausted initially")
