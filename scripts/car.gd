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
	CarModels.roll_wheels(visual, roll)
	for i in wheels.size():
		var w := wheels[i]
		w.rotation.x -= speed / r * delta
		if i < 2:
			w.rotation.y = -steer * 0.45

func _physics_process(delta: float) -> void:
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
