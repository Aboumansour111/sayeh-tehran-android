class_name StreetWalkers
extends Node3D
## v9.5 A5: people walking the sidewalks of the streamed streets (the Npc walkers stay round the
## square). COUNT walkers, each on a sidewalk line of a built tile 40-160 m from the player; one that
## ends up more than 200 m away, or reaches the end of its line, is moved to a fresh line. Near walkers
## step every frame, mid ones every 3rd, far ones every 30th (staggered).

const COUNT := 44       # Phase 10p (living city): 12 -> 36; 10cj task 10: 44
const COUNT_LOW := 18   # low graphics level
var active := COUNT
const SPEED := 1.35
var streamer: Streamer
var focus := Vector3.ZERO
var walkers: Array = []     # {"body": Person, "line": PackedVector3Array, "i": int, "s": float, "dir": int, "acc": float, "tick": int, "st": int, ...}
var placed_total := 0       # smoke test
## Phase 10aj (roadmap stage 1, living city): what a walker is doing. WALK along its sidewalk line;
## SHOP stands at a shop front facing it for a few seconds; TALK, two walkers meeting on a line stop and
## face each other; TO_ZEBRA / WAIT / CROSS, at the end of its line a walker goes to a zebra close by,
## waits until no car is near it and crosses to the other kerb, then walks on along the sidewalk there.
enum { WALK, SHOP, TALK, TO_ZEBRA, WAIT, CROSS }
## The cars a waiting walker looks out for (main sets it: street traffic and the player's car).
static var cars_ref: Array = []
## Which way the camera looks (main sets it): walkers left behind the camera are moved ahead of it.
var view_dir := Vector3.ZERO
var shop_stops := 0         # smoke test counts
var talks := 0
var crossings := 0
var crossed := 0
var recycled_behind := 0
var _talk_t := 0.0
## Phase 10v: the car the player drives (set by main each frame, like Npc.player_car). A walker it
## heads at (within 12 m ahead, its path within 2.5 m, faster than 6 m/s) steps out of the way,
## up to 3.5 m off the sidewalk line, and drifts back once it has passed.
static var player_car: Car
static var player_foot := Vector3(1e6, 0, 1e6)   # 10bl: Arash on foot (far away while he drives)
const PERSONAL := 0.8   # 10bl: how close a walker comes to Arash's centre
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
		walkers.append({"body": body, "line": PackedVector3Array(), "i": 0, "s": 0.0, "dir": 1, "acc": 0.0, "tick": (k * 7) % 30, "off": Vector3.ZERO,
			"st": WALK, "t": 0.0, "sg": 1, "face": Vector3.FORWARD, "za": Vector3.ZERO, "zb": Vector3.ZERO})

## A sidewalk point of a built tile between lo and hi metres from p: [line, index] or [].
## Phase 10ah (roadmap 2-3): the sidewalk lines of all ready tiles are gathered once and kept until a
## tile is built or freed (gathering them on every pick cost up to 19 ms in one frame on the CI CPU).
var _lines: Array = []
var _cls := PackedInt32Array()
var _zebras: Array = []   # Phase 10aj: [kerb a, kerb b] of every zebra on the ready tiles
var _lines_key := -1
var picks_tried := 0   # smoke test

func _gather() -> void:
	var key := streamer.built_total * 65536 + streamer.freed_total
	if key == _lines_key:
		return
	_lines_key = key
	_lines = []
	_cls = PackedInt32Array()
	_zebras = []
	for f in streamer.tiles:
		var t: Dictionary = streamer.tiles[f]
		if t["state"] == "ready" and t.has("zebras"):
			_zebras.append_array(t["zebras"])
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
	var ahead := view_dir
	ahead.y = 0.0
	for tries in 30:
		var li := _rng.randi() % lines.size()
		var line: PackedVector3Array = lines[li]
		if line.size() < 2:
			continue
		var i := _rng.randi() % (line.size() - 1)
		var d := Vector2(line[i].x - p.x, line[i].z - p.z).length()
		if d > lo and d < hi:
			# Phase 10aj: the first 20 tries only take spots in front of the camera
			if tries < 20 and ahead != Vector3.ZERO and (line[i] - p).dot(ahead) < 0.0:
				continue
			var w := streamer.busy_at(line[i])
			if li < cls.size() and absi(cls[li]) == 2:
				w = maxf(w, 0.8)   # primary streets stay fairly busy
			if _rng.randf() < w:
				return [line, i, cls[li] if li < cls.size() else 1]
			spare = [line, i, cls[li] if li < cls.size() else 1]
	return spare

## B5: a lending driver who walked to the sidewalk joins the walkers: his body takes the place of the
## walker farthest from the player (not shopping or talking), on the sidewalk line nearest to him, and
## that walker's body is handed back for the driver pool. The walker count does not change. Returns the
## freed body, or null when there is no sidewalk line within 2 m (the driver then fades as before).
var adopted := 0   # smoke test
var adopt_note := ""   # smoke test: why the last adopt did not happen

## B5: the nearest sidewalk point of the ready tiles within r metres of pos, or Vector3.INF.
func nearest_walk(pos: Vector3, r: float) -> Vector3:
	_gather()
	var best := r * r
	var out := Vector3.INF
	for line: PackedVector3Array in _lines:
		for q in line:
			var d2 := Vector2(q.x - pos.x, q.z - pos.z).length_squared()
			if d2 < best:
				best = d2
				out = q
	return out

func adopt(body: Person, pos: Vector3) -> Person:
	_gather()
	var best := 4.0
	var bl := PackedVector3Array()
	var bi := -1
	var bc := 1
	for li in _lines.size():
		var line: PackedVector3Array = _lines[li]
		for i in line.size():
			var d2 := Vector2(line[i].x - pos.x, line[i].z - pos.z).length_squared()
			if d2 < best:
				best = d2
				bl = line
				bi = i
				bc = _cls[li] if li < _cls.size() else 1
	if bi < 0 or bl.size() < 2:
		adopt_note = "no sidewalk within 2 m (lines %d)" % _lines.size()
		return null
	var w: Dictionary = {}
	var far := -1.0
	for k: Dictionary in walkers:
		if int(k["st"]) != WALK:
			continue
		var kb: Person = k["body"]
		var d := 1e6 if not kb.visible else kb.global_position.distance_to(focus)
		if d > far:
			far = d
			w = k
	if w.is_empty():
		adopt_note = "no walker free to swap"
		return null
	var old: Person = w["body"]
	old.visible = false
	var gx := body.global_transform
	if body.get_parent() != self:
		body.get_parent().remove_child(body)
		add_child(body)
	body.global_transform = gx
	w["body"] = body
	w["line"] = bl
	w["i"] = mini(bi, bl.size() - 2)
	w["s"] = 0.0
	w["dir"] = 1
	w["st"] = WALK
	w["sg"] = 1 if bc >= 0 else -1
	w["acc"] = 0.0
	w["off"] = Vector3.ZERO
	adopted += 1
	return old

func _place(w: Dictionary) -> bool:
	var pk := _pick(focus, 30.0, 140.0)
	if pk.is_empty():
		return false
	w["line"] = pk[0]
	w["i"] = pk[1]
	w["s"] = 0.0
	w["dir"] = 1 if _rng.randf() < 0.5 else -1
	w["st"] = WALK
	w["sg"] = 1 if int(pk[2]) >= 0 else -1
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
		# Phase 10aj: a walker 70 m off behind the camera is out of sight: it is moved in front of it
		if may_place and d2 > 70.0 * 70.0 and int(w["st"]) == WALK and view_dir != Vector3.ZERO \
				and (body.global_position - focus).dot(view_dir) < -20.0:
			if _place(w):
				may_place = false
				recycled_behind += 1
			continue
		w["acc"] += delta
		w["tick"] += 1
		var every := 1 if d2 < 60.0 * 60.0 else (3 if d2 < 110.0 * 110.0 else 30)
		if w["tick"] % every != 0:
			continue
		var dt: float = w["acc"]
		w["acc"] = 0.0
		if int(w["st"]) == WALK:
			_walk(w, dt, d2 < 110.0 * 110.0)
		else:
			_act(w, dt, d2 < 110.0 * 110.0)
	_talk_t -= delta
	if _talk_t <= 0.0:
		_talk_t = 0.5
		_meet()

func _walk(w: Dictionary, dt: float, animate: bool) -> void:
	var line: PackedVector3Array = w["line"]
	var body: Person = w["body"]
	var i: int = w["i"]
	var dir: int = w["dir"]
	var j := i + dir
	if j < 0 or j >= line.size():
		if _to_zebra(w):   # Phase 10aj: crosses the street at a zebra close by
			return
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
		# Phase 10aj: on a shopping street one walker in ten stops at a shop front (near ones only)
		if animate and streamer.busy_at(b) >= 0.99 and _rng.randf() < 0.1:
			start_shop(w)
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
	off = _clear_of_player(p, off)
	w["off"] = off
	w["s"] = s
	var fwd := (b - a).normalized()
	var face := fwd if away == Vector3.ZERO else away
	body.global_transform = Transform3D(Basis.looking_at(face, Vector3.UP), p + off)
	if animate:
		body.animate(dt, 1.0 if away == Vector3.ZERO else 1.6)

## 10bl: pushes a walker's sideways offset out of Arash's body (they walked through him).
static func _clear_of_player(p: Vector3, off: Vector3) -> Vector3:
	var d := p + off - player_foot
	d.y = 0.0
	var l := d.length()
	if l >= PERSONAL:
		return off
	var n := d / l if l > 0.05 else Vector3(1, 0, 0)
	return off + n * (PERSONAL - l)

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

# ---- Phase 10aj: shop fronts, talks and zebra crossings ----

## Stands at the shop front: turned away from the road, for 4 to 9 s.
func start_shop(w: Dictionary) -> void:
	var line: PackedVector3Array = w["line"]
	var i: int = w["i"]
	var k := mini(i + 1, line.size() - 1)
	var a := line[k - 1] if k > 0 else line[0]
	var fwd := (line[k] - a)
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return
	fwd = fwd.normalized()
	# the line lies on the side Vector3(-fwd.z, 0, fwd.x) * sg of the road: the shops are further out
	w["face"] = Vector3(-fwd.z, 0, fwd.x) * float(w["sg"])
	w["st"] = SHOP
	w["t"] = _rng.randf_range(4.0, 9.0)
	shop_stops += 1

## Two walking near walkers less than 2.5 m apart, heading opposite ways, stop and talk (one in three).
func _meet() -> void:
	var n := mini(active, walkers.size())
	for a in n:
		var wa: Dictionary = walkers[a]
		if int(wa["st"]) != WALK or not (wa["body"] as Person).visible:
			continue
		var pa := (wa["body"] as Person).global_position
		if pa.distance_squared_to(focus) > 60.0 * 60.0:
			continue
		for b in range(a + 1, n):
			var wb: Dictionary = walkers[b]
			if int(wb["st"]) != WALK or not (wb["body"] as Person).visible:
				continue
			var pb := (wb["body"] as Person).global_position
			if pa.distance_squared_to(pb) > 2.5 * 2.5 or wa["line"] != wb["line"] or int(wa["dir"]) == int(wb["dir"]):
				continue
			if _rng.randf() < 0.35:
				start_talk(wa, wb)
			break

func start_talk(wa: Dictionary, wb: Dictionary) -> void:
	var pa := (wa["body"] as Person).global_position
	var pb := (wb["body"] as Person).global_position
	var ab := pb - pa
	ab.y = 0.0
	if ab.length() < 0.05:
		ab = Vector3(1, 0, 0)
	ab = ab.normalized()
	var t := _rng.randf_range(6.0, 14.0)
	wa["st"] = TALK
	wa["t"] = t
	wa["face"] = ab
	wb["st"] = TALK
	wb["t"] = t
	wb["face"] = -ab
	talks += 1

## At the end of a line: the nearest zebra kerb within 14 m, the walker heads there. False when none.
func _to_zebra(w: Dictionary) -> bool:
	_gather()
	var p := (w["body"] as Person).global_position
	var best := 14.0 * 14.0
	var za := Vector3.ZERO
	var zb := Vector3.ZERO
	for z: PackedVector3Array in _zebras:
		for e in 2:
			var d2 := Vector2(z[e].x - p.x, z[e].z - p.z).length_squared()
			if d2 < best:
				best = d2
				za = z[e]
				zb = z[1 - e]
	if za == Vector3.ZERO and zb == Vector3.ZERO:
		return false
	w["za"] = za
	w["zb"] = zb
	w["st"] = TO_ZEBRA
	w["t"] = 15.0   # gives up (placed again) if it has not crossed in time
	crossings += 1
	return true

## A car within 12 m of the zebra's middle, moving: the walker waits.
func _car_near(q: Vector3) -> bool:
	for c in cars_ref:
		if c == null or not is_instance_valid(c):
			continue
		var car := c as Car
		if absf(car.speed) > 1.0 and car.global_position.distance_squared_to(q) < 12.0 * 12.0:
			return true
	var pc := player_car
	return pc != null and is_instance_valid(pc) and absf(pc.speed) > 1.0 and pc.global_position.distance_squared_to(q) < 12.0 * 12.0

## Every state but WALK, one step.
func _act(w: Dictionary, dt: float, animate: bool) -> void:
	var body: Person = w["body"]
	var st: int = w["st"]
	w["t"] = float(w["t"]) - dt
	var p := body.global_position
	match st:
		SHOP, TALK:
			if float(w["t"]) <= 0.0:
				w["st"] = WALK
				return
			body.global_transform = Transform3D(Basis.looking_at(w["face"], Vector3.UP), p)
			if animate:
				body.animate(dt, 0.0)
			return
		WAIT:
			var mid: Vector3 = (Vector3(w["za"]) + Vector3(w["zb"])) * 0.5
			if not _car_near(mid):
				w["st"] = CROSS
				# time to walk over, plus a margin
				w["t"] = Vector3(w["za"]).distance_to(w["zb"]) / SPEED + 6.0
			elif float(w["t"]) <= 0.0:
				_give_up(w)
			elif animate:
				body.animate(dt, 0.0)
			return
	if float(w["t"]) <= 0.0:
		_give_up(w)
		return
	var to: Vector3 = w["za"] if st == TO_ZEBRA else w["zb"]
	var d := to - p
	d.y = 0.0
	var step := SPEED * dt
	if d.length() <= step:
		body.global_position = Vector3(to.x, p.y, to.z)
		if st == TO_ZEBRA:
			w["st"] = WAIT
			w["face"] = (Vector3(w["zb"]) - Vector3(w["za"])).normalized()
		else:
			_after_cross(w)
		return
	var f := d.normalized()
	body.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), p + f * step)
	if animate:
		body.animate(dt, 1.0)

## Over the street: walks on along the nearest sidewalk point within 15 m, else is placed again.
func _after_cross(w: Dictionary) -> void:
	crossed += 1
	var p := (w["body"] as Person).global_position
	var best := 15.0 * 15.0
	var bl := -1
	var bi := -1
	for li in _lines.size():
		var line: PackedVector3Array = _lines[li]
		for i in line.size():
			var d2 := Vector2(line[i].x - p.x, line[i].z - p.z).length_squared()
			if d2 < best:
				best = d2
				bl = li
				bi = i
	if bl < 0:
		_give_up(w)
		return
	var ln: PackedVector3Array = _lines[bl]
	w["line"] = ln
	w["sg"] = 1 if bl >= _cls.size() or _cls[bl] >= 0 else -1
	# walks away from the junction it just crossed: towards the far end of the line
	w["dir"] = 1 if bi < ln.size() / 2 else -1
	w["i"] = bi
	w["s"] = 0.0
	w["st"] = WALK
	(w["body"] as Person).global_position = ln[bi]

func _give_up(w: Dictionary) -> void:
	w["st"] = WALK
	w["line"] = PackedVector3Array()
	(w["body"] as Person).visible = false

## Smoke test: how many walkers are in each state.
func state_counts() -> Dictionary:
	var out := {"walk": 0, "shop": 0, "talk": 0, "cross": 0}
	for w in walkers:
		if not (w["body"] as Person).visible:
			continue
		match int(w["st"]):
			WALK: out["walk"] += 1
			SHOP: out["shop"] += 1
			TALK: out["talk"] += 1
			_: out["cross"] += 1
	return out
