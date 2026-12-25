extends RefCounted
## Deterministic feed-stream construction (GAME_RULES section 2.1).


static func build_feed(queues: Array, pattern: Array) -> Dictionary:
	## Returns {"stream": Array[String], "sources": Array[int]}.
	## Click-free: consumes every tourist from every queue exactly once, falling
	## back to the next non-empty queue in cyclic index order when the preferred
	## queue is empty.
	var stream: Array[String] = []
	var sources: Array[int] = []
	var queue_count: int = queues.size()
	if queue_count == 0:
		return {"stream": stream, "sources": sources}

	var heads: Array[int] = []
	var remaining: int = 0
	for q in queues:
		heads.append(0)
		remaining += q.size()
	if remaining == 0 or pattern.is_empty():
		return {"stream": stream, "sources": sources}

	var pattern_size: int = pattern.size()
	var pattern_cursor: int = 0
	while remaining > 0:
		var raw_preferred: Variant = pattern[pattern_cursor % pattern_size]
		pattern_cursor += 1
		var preferred: int = int(raw_preferred)
		var chosen: int = -1
		if preferred >= 0 and preferred < queue_count:
			if heads[preferred] < queues[preferred].size():
				chosen = preferred
		if chosen == -1:
			# Scan from preferred (wrapping) to the first non-empty queue.
			var start: int = preferred % queue_count
			if start < 0:
				start += queue_count
			for offset in range(1, queue_count + 1):
				var idx: int = (start + offset) % queue_count
				if heads[idx] < queues[idx].size():
					chosen = idx
					break
		if chosen == -1:
			break  # every queue is empty
		stream.append(str(queues[chosen][heads[chosen]]))
		sources.append(chosen)
		heads[chosen] += 1
		remaining -= 1

	return {"stream": stream, "sources": sources}


static func build_stream(queues: Array, pattern: Array) -> Array[String]:
	return build_feed(queues, pattern)["stream"]
