class_name Car
extends CharacterBody3D
## One car: parked, driven by the player, or circling the square as traffic.

enum Mode { PARKED, PLAYER, TRAFFIC }

var model := "pride"
var model_fa := ""
var mode := Mode.PARKED
var speed := 0.0
var steer := 0.0
var wheels: Array[Node3D] = []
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
	for c in visual.get_children():
		if c.name.begins_with("Wheel"):
			wheels.append(c)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var L: float = CarModels.MODELS[model]["len"]
	var W: float = CarModels.MODELS[model]["wid"]
	box.size = Vector3(W, 1.2, L)
	cs.shape = box
	cs.position.y = 0.75
	add_child(cs)
	collision_layer = 2
	collision_mask = 1 | 2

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
	velocity = -global_transform.basis.z * speed
	velocity.y = 0.0
	move_and_slide()
	if get_slide_collision_count() > 0:
		var n := get_slide_collision(0).get_normal()
		if n.dot(-global_transform.basis.z * signf(speed)) < -0.5:
			speed *= 0.3
	global_position.y = 0.0
	_spin(delta)

func _spin(delta: float) -> void:
	var r: float = CarModels.MODELS[model]["wheel_r"]
	roll -= speed / r * delta
	CarModels.roll_wheels(visual, roll, -steer * 0.45)
	for i in wheels.size():
		var w := wheels[i]
		w.rotation.x -= speed / r * delta
		if i < 2:
			w.rotation.y = -steer * 0.45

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
	if mode == Mode.TRAFFIC:
		_traffic(delta)

func _traffic(delta: float) -> void:
	var target := cruise
	if world and world.has_method("blocked_ahead") and world.blocked_ahead(self):
		target = 0.0
	speed = move_toward(speed, target, (ACCEL if target > speed else BRAKE) * delta)
	var r := (Geo.PARK_RX + lane_grow + Geo.PARK_RZ + lane_grow) * 0.5
	lane_angle += speed * delta / r
	var p := Geo.ring_point(lane_angle, lane_grow)
	var t := Geo.ring_tangent(lane_angle, lane_grow)
	global_transform = Transform3D(Basis.looking_at(t, Vector3.UP), p)
	_spin(delta)
