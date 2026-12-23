class_name StreetWalkers
extends Node3D
## v9.5 A5: people walking the sidewalks of the streamed streets (the Npc walkers stay round the
## square). COUNT walkers, each on a sidewalk line of a built tile 40-160 m from the player; one that
## ends up more than 200 m away, or reaches the end of its line, is moved to a fresh line. Near walkers
## step every frame, mid ones every 3rd, far ones every 30th (staggered).

const COUNT := 36       # Phase 10p (living city): 12 -> 36
const COUNT_LOW := 18   # low graphics level
var active := COUNT
const SPEED := 1.35
var streamer: Streamer
var focus := Vector3.ZERO
var walkers: Array = []     # {"body": Person, "line": PackedVector3Array, "i": int, "s": float, "dir": int, "acc": float, "tick": int}
var placed_total := 0       # smoke test
## Phase 10v: the car the player drives (set by main each frame, like Npc.player_car). A walker it
## heads at (within 12 m ahead, its path within 2.5 m, faster than 6 m/s) steps out of the way,
## up to 3.5 m off the sidewalk line, and drifts back once it has passed.
static var player_car: Car
var dodges := 0             # smoke test
var _rng := RandomNumberGenerator.new()
var _respawn_t := 0.0

func setup(p_streamer: Streamer, look_fn: Callable) -> void:
	name = "StreetWalkers"
	streamer = p_streamer
	_rng.seed = 9505
	for k in COUNT:
		var body := Person.new()
		add_child(body)
		body.build(look_fn.call(_rng))
		body.visible = false
		walkers.append({"body": body, "line": PackedVector3Array(), "i": 0, "s": 0.0, "dir": 1, "acc": 0.0, "tick": (k * 7) % 30, "off": Vector3.ZERO})

## A sidewalk point of a built tile between lo and hi metres from p: [line, index] or [].
## Phase 10ah (roadmap 2-3): the sidewalk lines of all ready tiles are gathered once and kept until a
## tile is built or freed (gathering them on every pick cost up to 19 ms in one frame on the CI CPU).
var _lines: Array = []
var _cls := PackedInt32Array()
var _lines_key := -1
var picks_tried := 0   # smoke test

func _gather() -> void:
	var key := streamer.built_total * 65536 + streamer.freed_total
	if key == _lines_key:
		return
	_lines_key = key
	_lines = []
	_cls = PackedInt32Array()
	for f in streamer.tiles:
		var t: Dictionary = streamer.tiles[f]
		if t["state"] == "ready" and t.has("walks"):
			var ws: Array = t["walks"]
			var wc: PackedInt32Array = t.get("walk_cls", PackedInt32Array())
			_lines.append_array(ws)
			if wc.size() < ws.size():   # keep both lists in step
				wc = wc.duplicate()
				wc.resize(ws.size())
			_cls.append_array(wc)

func _pick(p: Vector3, lo: float, hi: float) -> Array:
	_gather()
	picks_tried += 1
	var lines := _lines
	var cls := _cls
	if lines.is_empty():
		return []
	# Phase 10u: a spot is kept with the chance of how busy it is (shops and squares full, a quiet
	# secondary street about half); after 30 tries the last spot in range is taken anyway
	var spare: Array = []
	for tries in 30:
		var li := _rng.randi() % lines.size()
		var line: PackedVector3Array = lines[li]
		if line.size() < 2:
			continue
		var i := _rng.randi() % (line.size() - 1)
		var d := Vector2(line[i].x - p.x, line[i].z - p.z).length()
		if d > lo and d < hi:
			var w := streamer.busy_at(line[i])
			if li < cls.size() and cls[li] == 2:
				w = maxf(w, 0.8)   # primary streets stay fairly busy
			if _rng.randf() < w:
				return [line, i]
			spare = [line, i]
	return spare

func _place(w: Dictionary) -> bool:
	var pk := _pick(focus, 30.0, 140.0)
	if pk.is_empty():
		return false
	w["line"] = pk[0]
	w["i"] = pk[1]
	w["s"] = 0.0
	w["dir"] = 1 if _rng.randf() < 0.5 else -1
	if w["dir"] < 0:
		w["i"] = pk[1] + 1
	(w["body"] as Person).visible = true
	(w["body"] as Person).global_position = (pk[0] as PackedVector3Array)[w["i"]]
	placed_total += 1
	return true

func _process_timed(delta: float) -> void:
	if streamer == null:
		return
	_respawn_t -= delta
	var may_place := _respawn_t <= 0.0
	if may_place:
		_respawn_t = 0.25
	var tries_left := 2   # Phase 10ah: a failed placing no longer passes the turn to every other walker
	for wi in walkers.size():
		var w: Dictionary = walkers[wi]
		var body: Person = w["body"]
		var line: PackedVector3Array = w["line"]
		if wi >= active:
			if body.visible and body.global_position.distance_squared_to(focus) > 120.0 * 120.0:
				body.visible = false
				w["line"] = PackedVector3Array()
			if not body.visible:
				continue
		if line.size() < 2:
			if may_place and tries_left > 0:
				tries_left -= 1
				may_place = not _place(w)
			continue
		var d2 := body.global_position.distance_squared_to(focus)
		if d2 > 170.0 * 170.0:
			if may_place and _place(w):
				may_place = false
			continue
		w["acc"] += delta
		w["tick"] += 1
		var every := 1 if d2 < 60.0 * 60.0 else (3 if d2 < 110.0 * 110.0 else 30)
		if w["tick"] % every != 0:
			continue
		var dt: float = w["acc"]
		w["acc"] = 0.0
		_walk(w, dt, d2 < 110.0 * 110.0)

func _walk(w: Dictionary, dt: float, animate: bool) -> void:
	var line: PackedVector3Array = w["line"]
	var body: Person = w["body"]
	var i: int = w["i"]
	var dir: int = w["dir"]
	var j := i + dir
	if j < 0 or j >= line.size():
		w["line"] = PackedVector3Array()   # end of the line: placed again
		body.visible = false
		return
	var a := line[i]
	var b := line[j]
	var L := maxf(a.distance_to(b), 0.01)
	var s: float = w["s"] + SPEED * dt
	if s >= L:
		w["i"] = j
		w["s"] = 0.0
		return
	var p := a.lerp(b, s / L)
	var off: Vector3 = w.get("off", Vector3.ZERO)
	var away := _dodge_dir(p + off)
	if away != Vector3.ZERO:
		if off.length() < 3.5:
			off += away * 4.5 * dt
			if w.get("off", Vector3.ZERO) == Vector3.ZERO:
				dodges += 1
		s = float(w["s"])   # stands aside, does not walk on into the car's path
		p = a.lerp(b, s / L)
	elif off != Vector3.ZERO:
		off = off.move_toward(Vector3.ZERO, 1.2 * dt)
	w["off"] = off
	w["s"] = s
	var fwd := (b - a).normalized()
	var face := fwd if away == Vector3.ZERO else away
	body.global_transform = Transform3D(Basis.looking_at(face, Vector3.UP), p + off)
	if animate:
		body.animate(dt, 1.0 if away == Vector3.ZERO else 1.6)

## Phase 10v: the side to step to when the player's car is coming at q, else zero.
func _dodge_dir(q: Vector3) -> Vector3:
	var c := player_car
	if c == null or not is_instance_valid(c) or absf(c.speed) < 6.0:
		return Vector3.ZERO
	var v := -c.global_transform.basis.z * signf(c.speed)
	v.y = 0.0
	v = v.normalized()
	var d := q - c.global_position
	d.y = 0.0
	var ahead := d.dot(v)
	if ahead < 0.0 or ahead > 12.0:
		return Vector3.ZERO
	var side := d - v * ahead
	if side.length() > 2.5:
		return Vector3.ZERO
	return side.normalized() if side.length() > 0.05 else Vector3(-v.z, 0, v.x)

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _process(delta: float) -> void:
	if not Profiler.on:
		_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_timed(delta)
	Profiler.add("walkers", Time.get_ticks_usec() - t0)
