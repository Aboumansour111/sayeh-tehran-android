class_name Player
extends CharacterBody3D
## Arash, the undercover officer. Walks, runs, aims, and drives.

var body: Person
var ui: TouchUI
var car: Car = null
var yaw := 0.0
var pitch := -0.25
var aim_timer := 0.0
var rig: Node3D
var arm: SpringArm3D
var cam: Camera3D
var col: CollisionShape3D

const WALK := 2.6
const RUN := 5.2
## Ground speed (m/s) the walk and run clips were authored for (estimated).
const CLIP_WALK := 1.45
const CLIP_RUN := 3.9
const GRAVITY := 20.0

func setup(p_ui: TouchUI) -> void:
	ui = p_ui
	body = Person.new()
	add_child(body)
	body.build({"model": "arash"})
	body.add_gun()
	var cs := CollisionShape3D.new()
	col = cs
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	collision_layer = 4
	collision_mask = 1 | 2
	rig = Node3D.new()
	rig.top_level = true
	add_child(rig)
	arm = SpringArm3D.new()
	arm.spring_length = 4.2
	arm.margin = 0.3
	arm.collision_mask = 1 | City.LAYER_CROWN
	var sph := SphereShape3D.new()
	sph.radius = 0.25
	arm.shape = sph
	rig.add_child(arm)
	cam = Camera3D.new()
	cam.fov = 68.0
	cam.near = 0.25
	cam.far = 30000.0
	arm.add_child(cam)

func _physics_process(delta: float) -> void:
	var look := ui.take_look() if ui else Vector2.ZERO
	yaw -= look.x * 0.0055
	pitch = clampf(pitch - look.y * 0.004, -1.1, 0.35)
	var mv := ui.read_move() if ui else Vector2.ZERO
	if car:
		var thr := -mv.y
		var steer := mv.x
		if bot:
			# benchmark driver: hold the ring road lane at ~14 m/s
			var gp := car.global_position
			var ang := atan2(-gp.z / (Geo.PARK_RZ + 13.0), gp.x / (Geo.PARK_RX + 13.0))
			var want := Geo.ring_tangent(ang + 0.08, 13.0)
			var f := -car.global_transform.basis.z
			steer = clampf(-atan2(f.cross(want).y, f.dot(want)) * 2.5, -1.0, 1.0)
			thr = 1.0 if car.speed < 14.0 else 0.0
		if ui:
			thr += float(ui.is_held("gas")) - float(ui.is_held("brake"))
			steer += float(ui.is_held("steer_r")) - float(ui.is_held("steer_l"))
		car.drive(clampf(thr, -1.0, 1.0), clampf(steer, -1.0, 1.0), delta)
		global_position = car.global_position
		# camera eases behind the car unless the player is looking around
		if look == Vector2.ZERO and absf(car.speed) > 2.0:
			var car_yaw := car.global_rotation.y
			yaw = lerp_angle(yaw, car_yaw, clampf(delta * 1.5, 0.0, 1.0))
		if cam_inside:
			# hood camera, looking down the road; drag looks around
			look_off = clampf(look_off - look.x * 0.0055, -2.2, 2.2)
			if look == Vector2.ZERO:
				look_off = lerpf(look_off, 0.0, clampf(delta * 1.2, 0.0, 1.0))
			yaw = car.global_rotation.y + look_off
			var L: float = CarModels.MODELS[car.model]["len"]
			rig.global_position = car.global_transform * Vector3(0.0, EYE_Y, -L * 0.27)
			arm.spring_length = 0.0
		else:
			rig.global_position = car.global_position + Vector3(0, 1.8, 0)
			arm.spring_length = lerpf(arm.spring_length, 7.5, clampf(delta * 3.0, 0.0, 1.0))
	else:
		var basis := Basis(Vector3.UP, yaw)
		var wish := basis * Vector3(mv.x, 0, mv.y)
		var amount := clampf(mv.length(), 0.0, 1.0)
		# Walk speed follows the stick gently, run is a separate gait; the clip's play rate follows
		# the real ground speed so the feet do not slide (phone test: movement looked jerky).
		var spd := WALK * clampf(amount / 0.6, 0.45, 1.0) if amount < 0.75 else RUN
		var horiz := wish.normalized() * spd if amount > 0.12 else Vector3.ZERO
		velocity.x = horiz.x
		velocity.z = horiz.z
		velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
		move_and_slide()
		# Azadi plaza podium (0.8 m, |x|<34, |z|<44 around the tower): walk on its top, not through it
		# (phone test: the player sank to the waist there). Tower base sits at the origin.
		if absf(global_position.x) < 34.0 and absf(global_position.z) < 44.0 and global_position.y < 0.8:
			global_position.y = 0.8
			velocity.y = 0.0
		aim_timer = maxf(0.0, aim_timer - delta)
		if aim_timer > 0.0:
			body.rotation.y = lerp_angle(body.rotation.y, yaw, clampf(delta * 18.0, 0.0, 1.0))
		elif horiz.length() > 0.1:
			body.rotation.y = lerp_angle(body.rotation.y, atan2(-horiz.x, -horiz.z), clampf(delta * 10.0, 0.0, 1.0))
		var v := horiz.length()
		var anim := 0.0
		if v > 0.1:
			anim = clampf(v / CLIP_WALK, 0.5, 1.35) if amount < 0.75 else 2.0 * clampf(v / CLIP_RUN, 0.8, 1.3)
		body.animate(delta, anim, aim_timer > 0.0)
		# Footsteps (v8, owner's pack v2): quiet, one per stride (longer strides when running), asphalt
		# or grass under the feet, a random variant and a slight pitch jitter. One pooled player.
		if v > 0.1 and is_on_floor():
			step_t -= delta * v
			if step_t <= 0.0:
				step_t = 0.55 + 0.25 * v
				var gp := global_position
				var e := pow(gp.x / (Geo.PARK_RX - 3.0), 2) + pow(gp.z / (Geo.PARK_RZ - 3.0), 2)
				var kind := "grass" if e < 1.0 and (absf(gp.x) > 36.0 or absf(gp.z) > 46.0) else "asphalt"
				if step_sfx == null:
					step_sfx = AudioStreamPlayer.new()
					add_child(step_sfx)
				# v9: pack v3, six step variants, never the same twice in a row, pitch ±5%; softer on grass
				step_sfx.stream = Sfx.variant("step", 6)
				step_sfx.pitch_scale = randf_range(0.95, 1.05)
				step_sfx.volume_db = (-18.0 if v < 3.0 else -14.0) + (-4.0 if kind == "grass" else 0.0) + randf_range(-1.5, 1.5)
				step_sfx.play()
		rig.global_position = global_position + Vector3(0, 1.65, 0) + Basis(Vector3.UP, yaw) * Vector3(0.45, 0, 0)
		arm.spring_length = lerpf(arm.spring_length, 4.2, clampf(delta * 3.0, 0.0, 1.0))
	rig.rotation = Vector3(pitch, yaw, 0)
	# short camera shake after a crash
	if shake > 0.0:
		shake = maxf(shake - delta * 1.8, 0.0)
		cam.h_offset = randf_range(-1.0, 1.0) * shake * 0.35
		cam.v_offset = randf_range(-1.0, 1.0) * shake * 0.25
	elif cam.h_offset != 0.0 or cam.v_offset != 0.0:
		cam.h_offset = 0.0
		cam.v_offset = 0.0

var shake := 0.0
var bot := false   # benchmark auto-driver (main.bench)

func _on_crash(strength: float) -> void:
	shake = maxf(shake, clampf(strength / 26.0, 0.08, 0.4))   # v8: gentler (owner: too violent)

## In-car camera, like San Andreas' close view: chase view or a hood camera just above the bonnet.
## (A driver's-seat eye was tried; the models' tinted glass is opaque in the Compatibility renderer.)
const EYE_Y := 1.18
var cam_inside := false
var step_t := 0.0
var step_sfx: AudioStreamPlayer
var look_off := 0.0

func toggle_cam() -> void:
	cam_inside = not cam_inside
	look_off = 0.0
	cam.near = 0.05 if cam_inside else 0.25
	Sfx.set_inside(cam_inside)
	if cam_inside:
		pitch = -0.04

func aim() -> void:
	aim_timer = 0.8

func enter(c: Car) -> void:
	car = c
	Sfx.play3d(c, Sfx.v3("door_open"), -4.0, 0.04, 8.0)
	get_tree().create_timer(0.45).timeout.connect(func():
		Sfx.play3d(c, Sfx.v3("door_close"), -4.0, 0.04, 8.0)
		if car == c:
			c.start_engine())
	c.mode = Car.Mode.PLAYER
	if not c.crashed.is_connected(_on_crash):
		c.crashed.connect(_on_crash)
	body.visible = false
	col.disabled = true
	arm.add_excluded_object(c.get_rid())
	yaw = c.global_rotation.y

func leave() -> void:
	if car == null:
		return
	var c := car
	car = null
	Sfx.play3d(c, Sfx.v3("door_open"), -4.0, 0.04, 8.0)
	Sfx.set_inside(false)
	if cam_inside:
		toggle_cam()
	c.mode = Car.Mode.PARKED
	c.speed = 0.0
	if c.crashed.is_connected(_on_crash):
		c.crashed.disconnect(_on_crash)
	global_position = _exit_spot(c)
	body.visible = true
	col.disabled = false
	arm.clear_excluded_objects()

## A free spot beside the car to step out to: driver's side, then passenger side, behind, in front.
## (Stepping out blindly 1.6 m to the left could put Arash inside the next car, head through its roof.)
func _exit_spot(c: Car) -> Vector3:
	var b := c.global_transform.basis
	var tries := [-b.x * (c.half_w + 0.7), b.x * (c.half_w + 0.7), b.z * (c.half_l + 0.8), -b.z * (c.half_l + 0.8)]
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := CapsuleShape3D.new()
	sh.radius = 0.32
	sh.height = 1.7
	q.shape = sh
	q.collision_mask = 1 | 2
	q.exclude = [c.get_rid(), get_rid()]
	for o: Vector3 in tries:
		var p := c.global_position + o
		p.y = 0.0
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.95, 0))
		if space.intersect_shape(q, 1).is_empty():
			return p
	var f: Vector3 = c.global_position + tries[0]
	f.y = 0.0
	return f
