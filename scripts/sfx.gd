class_name Sfx
extends Node
## All audio is synthesised at start-up, so there are no sound files to load.

const RATE := 22050

var muted := false
var _engine: AudioStreamPlayer
var _wash: AudioStreamPlayer
var _shots: Array[AudioStreamPlayer] = []
var _bank := {}
var _next := 0


func _ready() -> void:
	_engine = _player(_wav(_engine_wave(), true), -60.0)
	_wash = _player(_wav(_noise_wave(1.2, 0.35, false), true), -60.0)
	_bank["splash"] = _wav(_noise_wave(0.7, 0.5, true), false)
	_bank["pop"] = _wav(_tone([[260.0, 620.0]], 0.13, 0.5), false)
	_bank["star"] = _wav(_tone([[1046.0, 1046.0], [1568.0, 1568.0]], 0.13, 0.3), false)
	_bank["good"] = _wav(_tone([[523.0, 523.0], [659.0, 659.0], [784.0, 784.0]], 0.1, 0.32), false)
	_bank["big"] = _wav(_tone([[523.0, 523.0], [659.0, 659.0], [784.0, 784.0], [1046.0, 1046.0]], 0.13, 0.34), false)
	_bank["miss"] = _wav(_tone([[330.0, 210.0], [220.0, 120.0]], 0.18, 0.35), false)
	_bank["click"] = _wav(_tone([[700.0, 900.0]], 0.05, 0.3), false)
	for i in 6:
		_shots.append(_player(null, 0.0))


func start_loops() -> void:
	if not _engine.playing:
		_engine.play()
		_wash.play()


## Update the looping engine and wash sounds from the ride's rpm and spray.
func loops(rpm: float, spray: float) -> void:
	_engine.pitch_scale = clampf(rpm, 0.4, 2.0)
	_engine.volume_db = -60.0 if muted or rpm <= 0.0 else -19.0
	_wash.volume_db = -60.0 if muted else lerpf(-26.0, -9.0, clampf(spray, 0.0, 1.0))
	_wash.pitch_scale = 0.85 + spray * 0.4


## Silence the looping sounds (used when paused or on the menu).
func quiet() -> void:
	_engine.volume_db = -60.0
	_wash.volume_db = -60.0


## Play a one-shot sound, round-robin across a small pool of players so
## overlapping shots don't cut each other off.
func shot(sound: String, volume_db := -6.0, pitch := 1.0) -> void:
	if muted:
		return
	var p := _shots[_next]
	_next = (_next + 1) % _shots.size()
	p.stream = _bank[sound]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func _player(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	add_child(p)
	return p


func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = samples.size()
	return w


func _engine_wave() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := RATE / 2 # whole number of cycles for every partial
	out.resize(n)
	for i in n:
		var t := i / float(RATE)
		out[i] = 0.32 * sin(TAU * 62.0 * t) + 0.24 * sin(TAU * 124.0 * t + 0.6) + 0.14 * sin(TAU * 186.0 * t + 1.1) \
			+ 0.1 * sin(TAU * 31.0 * 2.0 * 5.0 * t) * (0.6 + 0.4 * sin(TAU * 16.0 * t))
	return out


func _noise_wave(length: float, soft: float, decay: bool) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		lp = lerpf(rng.randf_range(-1, 1), lp, soft)
		out[i] = lp * (pow(1.0 - float(i) / n, 2.2) if decay else 0.5)
	if not decay: # cross-fade the seam
		var k := RATE / 10
		for i in k:
			out[i] = lerpf(out[n - k + i], out[i], float(i) / k)
		out = out.slice(0, n - k)
	return out


func _tone(notes: Array, each: float, level: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for note: Array in notes:
		var n := int(each * RATE)
		var ph := 0.0
		for i in n:
			var t := float(i) / n
			ph += TAU * lerpf(note[0], note[1], t) / RATE
			out.append((sin(ph) + 0.3 * sin(ph * 2.0)) * level * minf(t * 30.0, 1.0) * (1.0 - t))
	return out
