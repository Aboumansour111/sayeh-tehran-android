class_name Car
extends CharacterBody3D
## One car: parked, driven by the player, or circling the square as traffic.

enum Mode { PARKED, PLAYER, TRAFFIC }

var model := "pride"
var model_fa := ""
var mode := Mode.PARKED
var speed := 0.0
var steer := 0.0
var visual: Node3D
var roll := 0.0

# traffic
var lane_grow := 8.0
var lane_angle := 0.0
var cruise := 11.0
var world: Node  # main, for obstacle queries

const MAX_SPEED := 24.0
const REVERSE_SPEED := 6.0
const ACCEL := 7.5
const BRAKE := 16.0
const DRAG := 2.5

static var _horn: AudioStreamWAV
var horn_player: AudioStreamPlayer3D

## Two-tone car horn (about 420 + 520 Hz), synthesised once so no sound file is needed.
static func horn_stream() -> AudioStreamWAV:
	if _horn:
		return _horn
	var rate := 22050
	var n := int(rate * 0.45)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var tt := float(i) / rate
		var env := clampf(tt / 0.02, 0.0, 1.0) * clampf((0.45 - tt) / 0.06, 0.0, 1.0)
		var s := 0.0
		for f in [420.0, 520.0]:
			# soft square: odd harmonics only, gives the reedy horn buzz
			for h in [1.0, 3.0, 5.0]:
				s += sin(TAU * f * h * tt) / h
		var v := int(clampf(s * 0.22 * env, -1.0, 1.0) * 32000.0)
		data.encode_s16(i * 2, v)
	_horn = AudioStreamWAV.new()
	_horn.format = AudioStreamWAV.FORMAT_16_BITS
	_horn.mix_rate = rate
	_horn.stereo = false
	_horn.data = data
	return _horn

func honk() -> void:
	if horn_player == null:
		horn_player = AudioStreamPlayer3D.new()
		horn_player.stream = Sfx.file("horn")
		horn_player.unit_size = 12.0
		horn_player.position = Vector3(0, 0.6, -1.5)
		add_child(horn_player)
	horn_player.play()

func setup(p_model: String, paint: Color, taxi := false) -> void:
	model = p_model
	model_fa = CarModels.MODELS[model]["fa"]
	visual = CarModels.build(model, paint, taxi)
	add_child(visual)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var L: float = CarModels.MODELS[model]["len"]
	var W: float = CarModels.MODELS[model]["wid"]
	box.size = Vector3(W, 1.2, L)
	cs.shape = box
	cs.position.y = 0.75
	add_child(cs)
	collision_layer = 2
	collision_mask = 1 | 2 | City.LAYER_KERB

# Impacts (arcade, the cars stay CharacterBody3D): a hit car is shoved with `knock` (m/s) and
# spins with `knock_spin` (rad/s) under tyre friction; traffic then eases back into its lane.
var knock := Vector3.ZERO
var knock_spin := 0.0
var rejoin := 1.0   # 0 right after a shove, back to 1 as traffic blends into its lane again
var crash_cool := 0.0
signal crashed(strength: float)

const KNOCK_FRICTION := 7.0
const SPIN_FRICTION := 3.0

## Pushes this car (impulse already divided by mass: m/s) at world point `at`.
func shove(dv: Vector3, at: Vector3) -> void:
	dv.y = 0.0
	knock += dv
	var r := at - global_position
	r.y = 0.0
	# spin from the off-centre hit, capped so a car turns at most about half a circle
	knock_spin = clampf(knock_spin + r.cross(dv).y * 0.35, -4.0, 4.0)
	speed *= 0.4
	rejoin = 0.0

func _impact_sound(strength: float) -> void:
	if crash_cool > 0.0:
		return
	crash_cool = 0.35
	var p := AudioStreamPlayer3D.new()
	p.stream = Sfx.crash()
	p.unit_size = 10.0
	p.volume_db = linear_to_db(clampf(strength / 12.0, 0.25, 1.0))
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	if strength > 7.0:
		var sk := AudioStreamPlayer3D.new()
		sk.stream = Sfx.file("tire-skid")
		sk.volume_db = -8.0
		add_child(sk)
		sk.finished.connect(sk.queue_free)
		sk.play()

## Hit something while moving at `vel`: cars get shoved and spun, both lose speed, the player
## car bounces back; hard hits on walls, trunks and poles also bounce. Returns nothing.
func _handle_hits(vel: Vector3) -> void:
	var hit_any := false
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var n := col.get_normal()
		n.y = 0.0
		if n.length() < 0.1:
			continue
		n = n.normalized()
		var closing := -vel.dot(n)   # speed into the obstacle
		var other := col.get_collider()
		if other is Car:
			var oc := other as Car
			var other_v := oc.knock + (-oc.global_transform.basis.z * oc.speed)
			closing = (other_v - vel).dot(n)
			if closing < 1.0 or hit_any:
				continue
			hit_any = true
			# equal masses, restitution 0.3: the other car takes most of our momentum along n
			var j := closing * 0.65
			oc.shove(-n * j + vel.normalized() * closing * 0.15, col.get_position())
			knock += n * j * 0.35
			speed *= 0.35
			if absf(-global_transform.basis.z.dot(n)) > 0.7 and closing > 6.0:
				speed = -signf(speed) * minf(absf(speed), 3.0)   # head-on: bounce back
			_impact_sound(closing)
			oc._impact_sound(closing)
			crashed.emit(closing)
		elif closing > 1.0 and not hit_any:
			hit_any = true
			var fwd := -global_transform.basis.z * signf(speed)
			if fwd.dot(n) < -0.5:
				speed = -speed * 0.2 if closing > 8.0 else speed * 0.3
			if closing > 5.0:
				_impact_sound(closing)
				crashed.emit(closing)

## Moves a shoved car: knock velocity and spin with friction, colliding with everything.
func _knocked(delta: float) -> bool:
	crash_cool = maxf(crash_cool - delta, 0.0)
	if knock.length() < 0.05 and absf(knock_spin) < 0.05:
		knock = Vector3.ZERO
		knock_spin = 0.0
		return false
	rotate_y(knock_spin * delta)
	velocity = knock + (-global_transform.basis.z * speed)
	velocity.y = 0.0
	var before := velocity
	move_and_slide()
	global_position.y = 0.0
	if get_slide_collision_count() > 0:
		var n := get_slide_collision(0).get_normal()
		n.y = 0.0
		if n.length() > 0.1 and knock.dot(n) < 0.0:
			knock -= n.normalized() * knock.dot(n.normalized()) * 1.3   # small bounce off walls
		var other := get_slide_collision(0).get_collider()
		if other is Car and before.length() > 2.0 and (other as Car).mode != Mode.PLAYER:
			(other as Car).shove(before * 0.4, get_slide_collision(0).get_position())
			knock *= 0.5
	knock = knock.move_toward(Vector3.ZERO, KNOCK_FRICTION * delta)
	knock_spin = move_toward(knock_spin, 0.0, SPIN_FRICTION * delta)
	return true

func drive(throttle: float, steer_in: float, delta: float) -> void:
	# throttle: +1 forward, -1 brake/reverse
	if throttle > 0.05:
		if speed < 0.0:
			speed = minf(speed + BRAKE * delta, 0.0)
		else:
			speed = minf(speed + ACCEL * throttle * delta, MAX_SPEED)
	elif throttle < -0.05:
		if speed > 0.0:
			speed = maxf(speed - BRAKE * -throttle * delta, 0.0)
		else:
			speed = maxf(speed - ACCEL * 0.6 * -throttle * delta, -REVERSE_SPEED)
	else:
		speed = move_toward(speed, 0.0, DRAG * delta)
	steer = lerpf(steer, steer_in, clampf(delta * 6.0, 0.0, 1.0))
	var turn := steer * clampf(absf(speed) / 6.0, 0.0, 1.0) * lerpf(1.6, 0.7, clampf(absf(speed) / MAX_SPEED, 0.0, 1.0))
	rotate_y(-turn * delta * signf(speed if absf(speed) > 0.01 else 1.0))
	crash_cool = maxf(crash_cool - delta, 0.0)
	rotate_y(knock_spin * delta)
	velocity = -global_transform.basis.z * speed + knock
	velocity.y = 0.0
	var before := velocity
	move_and_slide()
	_handle_hits(before)
	knock = knock.move_toward(Vector3.ZERO, KNOCK_FRICTION * delta)
	knock_spin = move_toward(knock_spin, 0.0, SPIN_FRICTION * delta)
	global_position.y = 0.0
	_spin(delta)

func _spin(delta: float) -> void:
	var r: float = CarModels.MODELS[model]["wheel_r"]
	roll -= speed / r * delta
	# roll_wheels sets each wheel's whole transform (the old per-node rotation on top of it
	# fought it and twisted Tara's borrowed wheels)
	CarModels.roll_wheels(visual, roll, -steer * 0.45)

var engine_sfx: AudioStreamPlayer3D

## Engine loop only for the player's car; pitch follows speed.
func _engine_sound() -> void:
	if mode == Mode.PLAYER:
		if engine_sfx == null:
			engine_sfx = AudioStreamPlayer3D.new()
			engine_sfx.stream = Sfx.engine()
			engine_sfx.unit_size = 8.0
			engine_sfx.volume_db = -6.0
			add_child(engine_sfx)
		if not engine_sfx.playing:
			engine_sfx.play()
		# recorded idle loop: gentle pitch rise with speed (the old synth sounded like a moped)
		engine_sfx.pitch_scale = 0.9 + absf(speed) / MAX_SPEED * 1.1
	elif engine_sfx and engine_sfx.playing:
		engine_sfx.stop()

func _physics_process(delta: float) -> void:
	_engine_sound()
	if mode == Mode.PLAYER:
		return
	if _knocked(delta):
		return
	if mode == Mode.TRAFFIC:
		_traffic(delta)

func _traffic(delta: float) -> void:
	var target := cruise
	if world and world.has_method("blocked_ahead") and world.blocked_ahead(self):
		target = 0.0
	speed = move_toward(speed, target, (ACCEL if target > speed else BRAKE) * delta)
	if rejoin < 1.0:
		# after a shove: continue from where the car ended up, then ease back into the lane
		if rejoin == 0.0:
			var gp := global_position
			lane_angle = atan2(-gp.z / (Geo.PARK_RZ + lane_grow), gp.x / (Geo.PARK_RX + lane_grow))
		rejoin = minf(rejoin + delta * 0.5, 1.0)
	var r := (Geo.PARK_RX + lane_grow + Geo.PARK_RZ + lane_grow) * 0.5
	lane_angle += speed * delta / r
	var p := Geo.ring_point(lane_angle, lane_grow)
	var t := Geo.ring_tangent(lane_angle, lane_grow)
	var goal := Transform3D(Basis.looking_at(t, Vector3.UP), p)
	if rejoin < 1.0:
		var k := clampf(delta * (1.0 + rejoin * 4.0), 0.0, 1.0)
		var cur := global_transform
		goal = Transform3D(cur.basis.orthonormalized().slerp(goal.basis, k), cur.origin.lerp(goal.origin, k))
		speed = minf(speed, 3.0 + rejoin * cruise)
	global_transform = goal
	_spin(delta)
