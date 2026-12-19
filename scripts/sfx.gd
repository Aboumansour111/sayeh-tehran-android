class_name Sfx
extends RefCounted
## Sounds: the owner's sound pack v1 in assets/sfx (ambience, engine, horn, doors, steps, mission, UI);
## only the gunshot is still synthesised in code.

const RATE := 22050
static var _cache := {}

## Loads assets/sfx/<name>.wav; `loop` loops the whole file.
static func file(name: String, loop := false) -> AudioStream:
	var key := name + ("_loop" if loop else "")
	if _cache.has(key):
		return _cache[key]
	var s: AudioStreamWAV = load("res://assets/sfx/%s.wav" % name)
	if loop:
		s = s.duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	_cache[key] = s
	return s

## Owner's sound pack v2 (assets/sfx/v2/<name>.ogg); `loop` loops it.
static func v2(name: String, loop := false) -> AudioStream:
	var key := "v2:" + name + ("_loop" if loop else "")
	if not _cache.has(key):
		var s: AudioStreamOggVorbis = load("res://assets/sfx/v2/%s.ogg" % name)
		if loop:
			s = s.duplicate()
			s.loop = true
		_cache[key] = s
	return _cache[key]

## Owner's sound pack v3 (v9; assets/sfx/v3/<name>.ogg); `loop` loops it.
static func v3(name: String, loop := false) -> AudioStream:
	var key := "v3:" + name + ("_loop" if loop else "")
	if not _cache.has(key):
		var s: AudioStreamOggVorbis = load("res://assets/sfx/v3/%s.ogg" % name)
		if loop:
			s = s.duplicate()
			s.loop = true
		_cache[key] = s
	return _cache[key]

## v9 anti-repeat: a random variant of `base`_1.._n, never the same one twice in a row.
static var _last := {}
static func variant(base: String, n: int) -> AudioStream:
	var k := randi() % n + 1
	if n > 1 and _last.get(base, 0) == k:
		k = k % n + 1
	_last[base] = k
	return v3("%s_%d" % [base, k])

## One-shot positional sound from pack v3 on `parent` (pitch jitter ±`jitter`), freed when done.
static func play3d(parent: Node3D, stream: AudioStream, db := 0.0, jitter := 0.04, unit := 10.0, bus := "SFX") -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = db
	p.unit_size = unit
	p.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	p.bus = bus
	parent.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p

## Buses (v9.3): "Music" and "SFX" under Master, each with its own volume slider in the settings; the
## player's engine has its own "Engine" bus under SFX with a 6 kHz low-pass that is always on (it takes
## the whistle off the top of the loops) and a 900 Hz one that is switched on with the in-car camera.
static func buses() -> void:
	if AudioServer.get_bus_index("SFX") != -1:
		return
	for nm in ["SFX", "Music"]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, nm)
		AudioServer.set_bus_send(i, "Master")
	AudioServer.add_bus()
	var e := AudioServer.bus_count - 1
	AudioServer.set_bus_name(e, "Engine")
	AudioServer.set_bus_send(e, "SFX")
	var top := AudioEffectLowPassFilter.new()
	top.cutoff_hz = 6000.0
	AudioServer.add_bus_effect(e, top)
	var inside := AudioEffectLowPassFilter.new()
	inside.cutoff_hz = 900.0
	AudioServer.add_bus_effect(e, inside)
	AudioServer.set_bus_effect_enabled(e, 1, false)

static func engine_bus() -> String:
	buses()
	return "Engine"

## Volume of a bus from a 0..1 slider (0 is silent).
static func set_volume(bus: String, v: float) -> void:
	buses()
	var i := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(i, v <= 0.001)

static func set_inside(v: bool) -> void:
	var i := AudioServer.get_bus_index(engine_bus())
	AudioServer.set_bus_effect_enabled(i, 1, v)
	AudioServer.set_bus_volume_db(i, -3.0 if v else 0.0)

## One-shot 2D sound on `parent`, freed when done.
static func play(parent: Node, name: String, db := -6.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = file(name)
	p.volume_db = db
	p.bus = "SFX"
	parent.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

static func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = samples.size()
	return w

static func city() -> AudioStream:
	return v3("ambient_street", true)   # v9: pack v3 street ambience
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var n := RATE * 4
	var s := PackedFloat32Array()
	s.resize(n)
	var b := 0.0
	for i in n:
		b = clampf(b * 0.995 + rng.randf_range(-1.0, 1.0) * 0.05, -1.0, 1.0)
		s[i] = b * 0.9
	var x := RATE / 5
	for i in x:  # crossfade the tail into the head
		var k := float(i) / x
		s[i] = s[i] * k + s[n - x + i] * (1.0 - k)
	s.resize(n - x)
	_cache["city"] = _wav(s, true)
	return _cache["city"]

static func gunshot() -> AudioStreamWAV:
	if _cache.has("gun"):
		return _cache["gun"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var n := int(RATE * 0.35)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lp * 0.6 + rng.randf_range(-1, 1) * 0.4
		s[i] = lp * exp(-t * 14.0) * 1.6 + sin(TAU * 90.0 * t) * exp(-t * 20.0) * 0.5
	_cache["gun"] = _wav(s, false)
	return _cache["gun"]

## Car impact: low body thump plus a metallic crunch (noise with a few clanky partials).
## The sound pack has no crash sound yet, so this one is synthesised.
static func crash() -> AudioStreamWAV:
	if _cache.has("crash"):
		return _cache["crash"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var n := int(RATE * 0.6)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lp * 0.75 + rng.randf_range(-1, 1) * 0.25
		var clank := (sin(TAU * 410.0 * t) + sin(TAU * 655.0 * t) * 0.7 + sin(TAU * 1170.0 * t) * 0.4) * exp(-t * 9.0)
		s[i] = lp * exp(-t * 7.0) * 2.2 + sin(TAU * 55.0 * t) * exp(-t * 12.0) * 0.9 + clank * 0.25
	_cache["crash"] = _wav(s, false)
	return _cache["crash"]
