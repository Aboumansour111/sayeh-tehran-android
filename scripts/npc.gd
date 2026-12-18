class_name Npc
extends Node3D
## A pedestrian walking around the square. The suspect is an Npc too.

enum State { WALK, PANIC, FLEE, STUN, ARRESTED }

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

func setup(look: Dictionary, p_grow: float, p_ang: float, p_dir: float, rng: RandomNumberGenerator) -> void:
	body = Person.new()
	add_child(body)
	body.build(look)
	grow = p_grow
	ang = p_ang
	dir = p_dir
	walk_speed = rng.randf_range(1.1, 1.6)
	_place(0.0)

func _place(delta: float) -> void:
	var p := Geo.ring_point(ang, grow)
	var t := Geo.ring_tangent(ang, grow) * dir
	global_position = p
	if t.length_squared() > 0.0:
		look_at(p + t, Vector3.UP)

func _perimeter_radius() -> float:
	return (Geo.PARK_RX + grow + Geo.PARK_RZ + grow) * 0.5

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		body.lod_far = cam.global_position.distance_squared_to(global_position) > 45.0 * 45.0
	match state:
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
		State.ARRESTED:
			body.animate(delta, 0.0)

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

func arrest() -> void:
	state = State.ARRESTED
	body.pose_arrested()
