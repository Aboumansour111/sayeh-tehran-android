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

## One-shot 2D sound on `parent`, freed when done.
static func play(parent: Node, name: String, db := -6.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = file(name)
	p.volume_db = db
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
	return file("ambient-city-loop", true)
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

static func engine() -> AudioStream:
	return file("engine-idle-loop", true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var f := 30.0
	var n := int(RATE / f) * 30  # whole cycles so the loop is seamless
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var ph := fmod(t * f, 1.0)
		var pulse := exp(-ph * 9.0)
		s[i] = (pulse * 0.6 + sin(TAU * f * 2.0 * t) * 0.15 + rng.randf_range(-1, 1) * 0.05) * 0.8
	_cache["engine"] = _wav(s, true)
	return _cache["engine"]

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
