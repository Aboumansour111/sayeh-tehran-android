class_name Npc
extends Node3D
## A pedestrian walking around the square. The suspect is an Npc too.

## F3: RECOVERED was ARRESTED (the parcel is recovered from the suspect); same order, so the values
## are unchanged. ARRESTED stays as an alias constant for old code.
enum State { WALK, PANIC, FLEE, STUN, RECOVERED, DOWN }
const ARRESTED := State.RECOVERED

var state := State.WALK
var body: Person
var grow := 0.0          # which oval it walks on
var ang := 0.0
var dir := 1.0
var walk_speed := 1.4
var flee_speed := 5.4
var timer := 0.0
var flee_from: Node3D
var is_suspect := false
var desc := ""           # what the player sees: e.g. red jacket, black cap

## Camera position, set by main once per frame. Walkers far from it update less often.
static var focus := Vector3.ZERO
## The player's car (the only car that leaves the lanes): walkers never stand inside it.
static var player_car: Car = null
static var player_foot := Vector3(1e6, 0, 1e6)   # 10bl: Arash on foot
static var world: Node = null   # main: told when a walker is run over
var _tick := 0
const FAR_EVERY := 30   # v9.5 A2: beyond 85 m (out of sight) a walker moves every 30th frame
static var _stagger := 0
var _acc := 0.0
var _gasp_cd := 0.0
var _pos := Vector3.ZERO
var fixed := false        # v9.3 mission rider: stands where placed, idle
var off := Vector3.ZERO   # sideways step out of a car's way, eases back to the path

func setup(look: Dictionary, p_grow: float, p_ang: float, p_dir: float, rng: RandomNumberGenerator) -> void:
	_tick = _stagger
	_stagger = (_stagger + 7) % FAR_EVERY
	body = Person.new()
	add_child(body)
	body.build(look)
	grow = p_grow
	ang = p_ang
	dir = p_dir
	walk_speed = rng.randf_range(1.1, 1.6)
	_tick = rng.randi() % 10
	_place(0.0)

## Puts the walker on its oval at `ang` (plus `off`), facing along it, with one transform write.
func _place(delta: float) -> void:
	var p := Geo.ring_point(ang, grow)
	var t := Geo.ring_tangent(ang, grow) * dir
	if off != Vector3.ZERO:
		off = off.move_toward(Vector3.ZERO, delta * 0.6)
	p += off
	p = _out_of_car(p)
	var dpf := p - player_foot   # 10bl: never walk through Arash
	dpf.y = 0.0
	if dpf.length() < 0.8:
		var push := (dpf.normalized() if dpf.length() > 0.05 else Vector3(1, 0, 0)) * (0.8 - dpf.length())
		p += push
		off += push
	_pos = p
	global_transform = Transform3D(Basis.looking_at(t, Vector3.UP) if t.length_squared() > 0.0 else Basis.IDENTITY, p)

## If `p` is inside the player's car (plus 0.35 m), returns the nearest point just outside it and
## keeps that as a sideways offset. A walker inside a car showed its head through the roof.
func _out_of_car(p: Vector3) -> Vector3:
	var c := player_car
	if c == null:
		return p
	var dx := p.x - c.global_position.x
	var dz := p.z - c.global_position.z
	if dx * dx + dz * dz > 16.0:
		return p
	var xf := c.global_transform
	var l := xf.affine_inverse() * p
	var hw := c.half_w + 0.35
	var hl := c.half_l + 0.35
	if absf(l.x) >= hw or absf(l.z) >= hl:
		return p
	if absf(c.speed) > 4.0 and state != State.DOWN and state != State.RECOVERED:
		knock_down(c)
	if hw - absf(l.x) < hl - absf(l.z):
		l.x = hw if l.x >= 0.0 else -hw
	else:
		l.z = hl if l.z >= 0.0 else -hl
	var q := xf * l
	q.y = 0.0
	off += q - p
	return q

func _perimeter_radius() -> float:
	return (Geo.PARK_RX + grow + Geo.PARK_RZ + grow) * 0.5

func _process_timed(delta: float) -> void:
	# Tiered update by distance to the camera (phone profile: CPU bound). Near walkers every frame,
	# then every 2nd/4th frame, and beyond their 80 m visibility range every 30th frame (staggered) without
	# animation. Skipped time is added up so they keep their pace.
	if fixed:
		# 10bw: a fixed (posed) figure idles every 2nd frame near the camera, not at all beyond 45 m
		_acc += delta
		_tick += 1
		if _tick % 2 == 0 and global_position.distance_squared_to(focus) < 45.0 * 45.0:
			body.animate(_acc, 0.0)
			_acc = 0.0
		elif _acc > 1.0:
			_acc = 0.0
		return
	_acc += delta
	_tick += 1
	var d2 := _pos.distance_squared_to(focus)
	var every := 1
	if d2 > 85.0 * 85.0:
		every = FAR_EVERY
	elif d2 > 55.0 * 55.0:
		every = 4
	elif d2 > 25.0 * 25.0:
		every = 2
	if _tick % every != 0:
		return
	delta = _acc
	_acc = 0.0
	if d2 > 85.0 * 85.0:
		_move_only(delta)
		return
	_gasp_cd -= delta
	if every == 1:
		_dodge(delta)
		if state == State.STUN or state == State.RECOVERED:
			# standing still: a car can still drive into him (pushed out, or run over when fast)
			var q := _out_of_car(_pos)
			if q != _pos:
				_pos = q
				global_position = q
	match state:
		State.DOWN:
			return
		State.WALK:
			ang += dir * walk_speed * delta / _perimeter_radius()
			_place(delta)
			body.animate(delta, 1.0)
		State.PANIC:
			timer -= delta
			ang += dir * 4.0 * delta / _perimeter_radius()
			_place(delta)
			body.animate(delta, 1.8)
			if timer <= 0.0:
				state = State.WALK
		State.FLEE:
			if flee_from:
				# keep running the way that takes him away from the chaser
				var ahead := Geo.ring_point(ang + 0.05 * dir, grow)
				var behind := Geo.ring_point(ang - 0.05 * dir, grow)
				if ahead.distance_to(flee_from.global_position) < behind.distance_to(flee_from.global_position) and global_position.distance_to(flee_from.global_position) > 4.0:
					dir = -dir
			ang += dir * flee_speed * delta / _perimeter_radius()
			_place(delta)
			body.animate(delta, 2.0)
		State.STUN:
			timer -= delta
			body.animate(delta, 0.0)
			if timer <= 0.0:
				state = State.FLEE
		State.RECOVERED:
			body.animate(delta, 0.0)

## A fast car heading at this walker (within 12 m, its path passing within 2.5 m): step out of
## its way, gasp, run for a moment. A stunned, recovered-from or fallen walker cannot.
func _dodge(delta: float) -> void:
	var c := player_car
	if c == null or absf(c.speed) < 6.0 or not (state == State.WALK or state == State.PANIC):
		return
	var v := -c.global_transform.basis.z * signf(c.speed)
	var d := _pos - c.global_position
	d.y = 0.0
	var ahead := d.dot(v)
	if ahead < 0.0 or ahead > 12.0:
		return
	var side := d - v * ahead
	if side.length() > 2.5:
		return
	var away := side.normalized() if side.length() > 0.05 else Vector3(-v.z, 0, v.x)
	if off.length() < 3.5:
		off += away * 4.5 * delta
	if state == State.WALK:
		state = State.PANIC
		timer = 2.0
	if _gasp_cd <= 0.0:
		_gasp_cd = 4.0
		var p := AudioStreamPlayer3D.new()
		p.stream = Sfx.v2("ped-gasp")
		p.pitch_scale = randf_range(0.9, 1.12)
		p.unit_size = 6.0
		p.bus = "SFX"
		add_child(p)
		p.finished.connect(p.queue_free)
		p.play()

## Hit by a car faster than 4 m/s: falls flat on the ground and stays down (no blood).
func knock_down(c: Car) -> void:
	state = State.DOWN
	body.animate(0.0, 0.0)
	body.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	body.position = Vector3(0, 0.18, 0.9)
	if world:
		world.on_run_over(self, c)

## Far away and hidden: keep walking (or fleeing) along the oval, no skeleton work.
func _move_only(delta: float) -> void:
	if state == State.DOWN:
		return
	match state:
		State.WALK:
			ang += dir * walk_speed * delta / _perimeter_radius()
		State.PANIC:
			ang += dir * 4.0 * delta / _perimeter_radius()
			timer -= delta
			if timer <= 0.0:
				state = State.WALK
		State.FLEE:
			ang += dir * flee_speed * delta / _perimeter_radius()
		State.STUN:
			timer -= delta
			if timer <= 0.0:
				state = State.FLEE
	_place(delta)

func panic(seconds: float) -> void:
	if state == State.WALK:
		state = State.PANIC
		timer = seconds

func flee(from: Node3D) -> void:
	flee_from = from
	state = State.FLEE

func stun(seconds: float) -> void:
	state = State.STUN
	timer = seconds

## F3: the parcel is taken back; the walker stands still, deflated.
func recover() -> void:
	state = State.RECOVERED
	body.pose_recovered()

## F3: old name, kept as an alias.
func arrest() -> void:
	recover()

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _process(delta: float) -> void:
	if not Profiler.on:
		_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_timed(delta)
	Profiler.add("npc", Time.get_ticks_usec() - t0)
