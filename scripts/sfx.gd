class_name Sfx
extends RefCounted
## Placeholder sounds synthesised in code (no audio files yet): city ambience, engine loop, gunshot.
## Meant to be replaced by recorded CC0 sounds later.

const RATE := 22050
static var _cache := {}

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

## Distant traffic rumble: smoothed (brown) noise, faded at the loop point so it loops cleanly.
static func city() -> AudioStreamWAV:
	if _cache.has("city"):
		return _cache["city"]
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

## Four-cylinder idle at ~30 Hz firing rate; pitch is raised with speed by the player.
static func engine() -> AudioStreamWAV:
	if _cache.has("engine"):
		return _cache["engine"]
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
