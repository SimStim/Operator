extends Node
## Presentation audio cues + tiny procedural music loop (Milestone 5).
## All sounds are synthesized in memory as AudioStreamWAV, so the repository
## carries no binary audio assets. Audio never gates gameplay or input.

const SAMPLE_RATE: int = 22050
const SFX_PLAYERS: int = 3

var sound_enabled: bool = true
var music_enabled: bool = true
var last_cue: String = ""
var cues_played: int = 0
var _sfx_streams: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _music_player: AudioStreamPlayer = null
var _music_stream: AudioStreamWAV = null


func _ready() -> void:
	for i in range(SFX_PLAYERS):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_sfx_players.append(p)
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Master"
	_music_player.volume_db = -21.0
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)
	if music_enabled:
		_ensure_music()
		_music_player.play()


func _on_music_finished() -> void:
	# The music stream is intentionally non-looping: Godot 4.8 Android crashes
	# in AudioTrack when looping a runtime-generated AudioStreamWAV. Restarting
	# the one-shot on `finished` keeps the soft loop without that engine bug.
	if not music_enabled or not is_inside_tree() or _music_stream == null:
		return
	if _music_player != null:
		_music_player.play()


func configure(sound_on: bool, music_on: bool) -> void:
	sound_enabled = sound_on
	music_enabled = music_on
	if _music_player == null:
		return
	if music_enabled:
		_ensure_music()
		if _music_stream != null and not _music_player.playing:
			_music_player.play()
	else:
		_music_player.stop()


func set_sound_enabled(enabled: bool) -> void:
	sound_enabled = enabled


func set_music_enabled(enabled: bool) -> void:
	music_enabled = enabled
	if _music_player == null:
		return
	if enabled:
		_ensure_music()
		if _music_stream != null:
			_music_player.play()
	else:
		_music_player.stop()


func _ensure_music() -> void:
	if _music_stream != null:
		return
	_music_stream = _build_music()
	if _music_player != null:
		_music_player.stream = _music_stream


func play_cue(cue_name: String, variation: int = 0) -> void:
	last_cue = cue_name
	cues_played += 1
	if not sound_enabled or _sfx_players.is_empty():
		return
	var key: String = cue_name
	if cue_name == "boarding":
		key = "boarding_%d" % clampi(variation, 0, 11)
	elif cue_name == "refill":
		key = "refill"
	if not _sfx_streams.has(key):
		var stream: AudioStreamWAV = _build_cue(key)
		if stream == null:
			return
		_sfx_streams[key] = stream
	var player: AudioStreamPlayer = _sfx_players[_next_player % _sfx_players.size()]
	_next_player += 1
	player.stream = _sfx_streams[key]
	player.play()


func _build_cue(key: String) -> AudioStreamWAV:
	match key:
		"dispatch":
			return _tone(230.0, 130.0, 0.14, "square", 0.20)
		"boarded":
			return _tone(700.0, 760.0, 0.05, "triangle", 0.16)
		"refill":
			return _tone(880.0, 990.0, 0.028, "sine", 0.07)
		"blocked":
			return _tone(120.0, 62.0, 0.11, "square", 0.22)
		"parking_full":
			return _sequence([[175.0, 0.055], [118.0, 0.075]], "square", 0.20)
		"departure":
			return _sequence([[660.0, 0.075], [990.0, 0.105]], "triangle", 0.18)
		"win":
			return _sequence([[523.25, 0.09], [659.25, 0.09], [783.99, 0.09], [1046.5, 0.22]], "triangle", 0.22)
		"fail":
			return _sequence([[246.94, 0.14], [196.0, 0.14], [123.47, 0.24]], "square", 0.18)
		"vault":
			return _whoosh(0.55, 0.18)
		"frank":
			return _sequence([[880.0, 0.07], [1175.0, 0.07], [146.8, 0.16]], "triangle", 0.17)
		"click":
			return _tone(520.0, 500.0, 0.025, "sine", 0.10)
		"settings":
			return _tone(440.0, 440.0, 0.035, "sine", 0.10)
	if key.begins_with("boarding_"):
		var idx: int = int(key.substr(9))
		var semis: Array[int] = [0, 2, 4, 5, 7, 9, 11, 12, 14, 16, 17, 19]
		var freq: float = 523.25 * pow(2.0, float(semis[clampi(idx, 0, semis.size() - 1)]) / 12.0)
		return _tone(freq, freq * 1.02, 0.05, "triangle", 0.13)
	return null


func _tone(freq_start: float, freq_end: float, duration: float, wave: String, volume: float) -> AudioStreamWAV:
	var count: int = max(1, int(round(duration * float(SAMPLE_RATE))))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(max(1, count - 1))
		var freq: float = lerpf(freq_start, freq_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var s: float = _wave_sample(wave, phase)
		var env: float = _envelope(t, duration)
		samples[i] = s * env * volume
	return _pcm_from_samples(samples, false)


func _sequence(notes: Array, wave: String, volume: float) -> AudioStreamWAV:
	var total: int = 0
	for note in notes:
		total += max(1, int(round(float(note[1]) * float(SAMPLE_RATE))))
	var samples := PackedFloat32Array()
	samples.resize(total)
	var offset: int = 0
	for note2 in notes:
		var n: int = max(1, int(round(float(note2[1]) * float(SAMPLE_RATE))))
		var freq: float = float(note2[0])
		var phase: float = 0.0
		for i in range(n):
			var t: float = float(i) / float(max(1, n - 1))
			phase += TAU * freq / float(SAMPLE_RATE)
			samples[offset + i] = _wave_sample(wave, phase) * _envelope(t, float(note2[1])) * volume
		offset += n
	return _pcm_from_samples(samples, false)


func _whoosh(duration: float, volume: float) -> AudioStreamWAV:
	var count: int = max(1, int(round(duration * float(SAMPLE_RATE))))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng: int = 987654321
	var filtered: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(max(1, count - 1))
		rng = (rng * 48271) % 2147483647
		if rng == 0:
			rng = 1
		var raw: float = float(rng % 2001) / 1000.0 - 1.0
		var tone_phase: float = TAU * lerpf(180.0, 720.0, t * t) * float(i) / float(SAMPLE_RATE)
		filtered = lerpf(filtered, raw, 0.18)
		var env: float = sin(t * PI)
		samples[i] = (filtered * 0.65 + sin(tone_phase) * 0.35) * env * volume
	return _pcm_from_samples(samples, false)


func _build_music() -> AudioStreamWAV:
	# Soft 4-second loop: gentle arpeggio over a low drone, low volume.
	var duration: float = 4.0
	var count: int = int(round(duration * float(SAMPLE_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var step: int = count / 16
	var notes: Array[float] = [
		220.0, 261.63, 329.63, 293.66, 220.0, 293.66, 329.63, 392.0,
		220.0, 261.63, 329.63, 293.66, 196.0, 246.94, 293.66, 329.63,
	]
	for i in range(count):
		var t: float = float(i) / float(count)
		var step_idx: int = i / max(1, step)
		var local_t: float = float(i % max(1, step)) / float(max(1, step))
		var freq: float = notes[clampi(step_idx, 0, notes.size() - 1)]
		var phase_arp: float = TAU * freq * float(i % max(1, step)) / float(SAMPLE_RATE)
		var env: float = sin(local_t * PI) * 0.45 + 0.12 * (1.0 - local_t)
		var drone: float = sin(TAU * 110.0 * float(i) / float(SAMPLE_RATE)) * 0.25
		var s: float = (sin(phase_arp) * 0.55 + _wave_sample("triangle", phase_arp) * 0.25) * env + drone * 0.20
		# Smooth fade at both ends to avoid clicks when the one-shot restarts.
		var loop_fade: float = min(1.0, min(t * 40.0, (1.0 - t) * 40.0))
		samples[i] = s * loop_fade * 0.16
	return _pcm_from_samples(samples, false)


func _wave_sample(wave: String, phase: float) -> float:
	match wave:
		"square":
			return 1.0 if sin(phase) >= 0.0 else -1.0
		"triangle":
			var x: float = fmod(phase / TAU, 1.0)
			return 4.0 * abs(x - 0.5) - 1.0
		_:
			return sin(phase)


func _envelope(t: float, _duration: float) -> float:
	var attack: float = clampf(t / 0.08, 0.0, 1.0)
	var release: float = clampf((1.0 - t) / 0.35, 0.0, 1.0)
	return attack * release


func _pcm_from_samples(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = int(round(clampf(samples[i], -1.0, 1.0) * 32767.0))
		bytes.encode_s16(i * 2, v)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = bytes
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream
