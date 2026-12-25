extends RefCounted
## Hidden gameplay run timer. Integer milliseconds only; clock is injectable so
## tests are deterministic. Starts on first legal dispatch, pauses for
## background/back-confirm, stops on terminal outcome or auto-finish trigger.

const STATE_IDLE: int = 0
const STATE_RUNNING: int = 1
const STATE_PAUSED: int = 2
const STATE_STOPPED: int = 3

var _clock: Callable
var _state: int = STATE_IDLE
var _elapsed_base_ms: int = 0
var _segment_start_ms: int = 0


func _init(clock: Callable = Callable()) -> void:
	if clock.is_valid():
		_clock = clock
	else:
		_clock = func() -> int: return Time.get_ticks_msec()


func _now_ms() -> int:
	return int(_clock.call())


func start() -> void:
	if _state == STATE_IDLE:
		_state = STATE_RUNNING
		_elapsed_base_ms = 0
		_segment_start_ms = _now_ms()


func pause() -> void:
	if _state == STATE_RUNNING:
		_elapsed_base_ms += max(0, _now_ms() - _segment_start_ms)
		_state = STATE_PAUSED


func resume() -> void:
	if _state == STATE_PAUSED:
		_segment_start_ms = _now_ms()
		_state = STATE_RUNNING


func stop() -> void:
	if _state == STATE_RUNNING:
		_elapsed_base_ms += max(0, _now_ms() - _segment_start_ms)
		_state = STATE_STOPPED
	elif _state == STATE_PAUSED:
		_state = STATE_STOPPED


func reset() -> void:
	_state = STATE_IDLE
	_elapsed_base_ms = 0
	_segment_start_ms = 0


func elapsed_ms() -> int:
	if _state == STATE_RUNNING:
		return _elapsed_base_ms + max(0, _now_ms() - _segment_start_ms)
	return _elapsed_base_ms


func elapsed_seconds() -> float:
	return float(elapsed_ms()) / 1000.0


func is_started() -> bool:
	return _state != STATE_IDLE


func is_running() -> bool:
	return _state == STATE_RUNNING


func is_paused() -> bool:
	return _state == STATE_PAUSED


func state() -> int:
	return _state
