class_name Car
extends CharacterBody3D
## One car: parked, driven by the player, or circling the square as traffic.

enum Mode { PARKED, PLAYER, TRAFFIC }

var model := "pride"
var model_fa := ""
var mode := Mode.PARKED:
	set(v):
		mode = v
		_update_collision()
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

## v9: one of the three horn variants (never the same twice in a row), pitch ±4%.
func honk() -> void:
	if horn_player == null:
		horn_player = AudioStreamPlayer3D.new()
		horn_player.unit_size = 12.0
		horn_player.position = Vector3(0, 0.6, -1.5)
		add_child(horn_player)
	horn_player.stream = Sfx.variant("horn", 3)
	horn_player.pitch_scale = 1.0 + randf_range(-0.04, 0.04)
	horn_player.play()

## Where the camera is (set by main once per frame): traffic far from it updates less often.
static var focus := Vector3.ZERO
const NEAR_M := 60.0     # every physics frame, collisions on
const MID_M := 160.0     # every 3rd frame (still visible up to 160 m)
const WHEEL_M := 45.0    # wheels are hidden beyond this, so they are not rolled
var _tick := 0
var _acc := 0.0
var _near := true
var _shape: CollisionShape3D
var half_l := 2.2
var half_w := 0.85

## Collisions only where they matter (phone profile: physics 12.6 ms at the square). A car on rails
## (traffic, or parked and untouched) detects nothing itself (mask 0): the player's car and the player
## still hit it through its layer. The player's car and a car that was shoved collide with everything.
## Traffic beyond NEAR_M leaves the physics world (shape disabled) and only moves along its lane.
func _update_collision() -> void:
	if _shape == null:
		return
	var active := mode == Mode.PLAYER or knock != Vector3.ZERO or knock_spin != 0.0
	collision_mask = (1 | 2 | City.LAYER_KERB) if active else 0
	var off := mode == Mode.TRAFFIC and not _near and not active
	if _shape.disabled != off:
		_shape.set_deferred("disabled", off)

# ---- damage (v9 gate 1), by impact energy, not by the number of hits:
# 0 fine, 1 scratches + small dent, 2 clear panel dent + a broken lamp, 3 grey smoke + weak engine +
# steering pulls to one side, 4 thick dark smoke, engine dead (cranks but will not start).
var health := 100.0
var damage_level := 0
signal damaged(level: int)
var _smoke: GPUParticles3D
var _own_paint := false
static var _scratch: Texture2D
var pull := 0.0          # steering pull at stage 3+, toward the side that took the worst hit
var _worst_hit := 0.0
var dents := 0           # vertices moved by dents so far (smoke test)

const STAGE_HEALTH := [85.0, 60.0, 30.0, 0.0]

## A hit with `closing` m/s at world point `at`. Loss grows with the impact energy (closing squared):
## 6 m/s costs ~3, 10 m/s ~17, 13 m/s 35, capped at 60 per hit. A light hit (under 7 m/s) never takes
## the car past stage 2, so scrapes and bumps never kill the engine.
func take_hit(closing: float, at := Vector3.INF) -> void:
	if closing < 4.0:
		return
	var loss := minf(0.35 * pow(closing - 3.0, 2.0), 60.0)
	var floor_h := 31.0 if closing < 7.0 else 0.0
	health = maxf(minf(health, maxf(health - loss, floor_h)), 0.0)
	if at == Vector3.INF:
		at = global_transform * Vector3(0, 0.7, -half_l)
	if closing >= 6.0:
		var inward := global_position - at
		var mi := visual.get_node_or_null("Body") as MeshInstance3D
		if mi:
			dents += CarDamage.dent(mi, at, inward, clampf(0.02 * closing, 0.05, 0.28), clampf(0.35 + closing * 0.03, 0.4, 0.8),
				damage_level >= 1 or health <= STAGE_HEALTH[1])
	if closing > _worst_hit:
		_worst_hit = closing
		var side := (global_transform.affine_inverse() * at).x
		pull = 0.14 * signf(side if absf(side) > 0.05 else 1.0)
	var lvl := 0
	for i in STAGE_HEALTH.size():
		if health <= STAGE_HEALTH[i]:
			lvl = i + 1
	if lvl > damage_level:
		damage_level = lvl
		_show_damage()
		damaged.emit(lvl)
		if lvl == 4 and mode == Mode.PLAYER:
			Sfx.play3d(self, Sfx.v3("engine_stall"), -2.0, 0.02, 8.0)

func repair() -> void:
	health = 100.0
	damage_level = 0
	pull = 0.0
	_worst_hit = 0.0
	CarDamage.restore(visual.get_node_or_null("Body") as MeshInstance3D)
	if _smoke:
		_smoke.queue_free()
		_smoke = null
	_show_damage()

## Scratched, darker paint (this car's own copy of the shared paint) and engine smoke by level.
func _show_damage() -> void:
	for nm in ["Body", "BodyFar"]:
		var mi := visual.get_node_or_null(nm) as MeshInstance3D
		if mi == null:
			continue
		for i in mi.get_surface_override_material_count():
			var m := mi.get_surface_override_material(i) as StandardMaterial3D
			if m == null or not (m.has_meta("paint") or nm == "BodyFar"):
				continue
			if not m.has_meta("own"):
				m = m.duplicate()
				m.set_meta("own", true)
				m.set_meta("base", m.albedo_color)
				mi.set_surface_override_material(i, m)
			var base: Color = m.get_meta("base")
			m.albedo_color = base.darkened(0.12 * damage_level).lerp(Color(0.35, 0.34, 0.33), 0.08 * damage_level)
			m.roughness = 0.28 + 0.22 * damage_level if nm == "Body" else m.roughness
			if damage_level > 0 and nm == "Body":
				m.albedo_texture = _scratches()
				m.uv1_triplanar = true
				m.uv1_scale = Vector3.ONE * 0.6
			elif nm == "Body":
				m.albedo_texture = null
	if damage_level == 0:
		return
	if _smoke == null:
		_smoke = _make_smoke()
		_smoke.position = Vector3(0, 0.95, -half_l * 0.72)
		add_child(_smoke)
	var pm := _smoke.process_material as ParticleProcessMaterial
	# smoke only from stage 3: grey and steady, then thick and dark when the engine dies
	_smoke.emitting = damage_level >= 3
	_smoke.amount = [1, 1, 1, 24, 40][damage_level]
	pm.color = [Color.WHITE, Color.WHITE, Color.WHITE, Color(0.55, 0.55, 0.55, 0.55), Color(0.10, 0.10, 0.10, 0.8)][damage_level]
	pm.initial_velocity_max = 1.4 if damage_level < 4 else 2.4
	pm.scale_max = 1.6 if damage_level < 4 else 2.4

static func _scratches() -> Texture2D:
	if _scratch:
		return _scratch
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for k in 70:
		var p := Vector2(rng.randf() * 256, rng.randf() * 256)
		var d := Vector2.from_angle(rng.randf_range(-0.4, 0.4) + (PI if rng.randf() < 0.5 else 0.0))
		var g := rng.randf_range(0.55, 0.85)
		for i in rng.randi_range(12, 60):
			var q := p + d * i
			img.set_pixel(int(q.x) & 255, int(q.y) & 255, Color(g, g, g))
	_scratch = ImageTexture.create_from_image(img)
	return _scratch

static func _make_smoke() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.lifetime = 1.6
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 20.0
	pm.gravity = Vector3(0, 0.8, 0)
	pm.initial_velocity_min = 0.6
	pm.scale_min = 0.8
	pm.scale_max = 1.6
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 0.7)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.8))
	g.set_color(1, Color(1, 1, 1, 0))
	soft.gradient = g
	m.albedo_texture = soft
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

## Puts the car back on the nearest lane, upright, stopped (the «برگرداندن ماشین» button).
func reset_to_road() -> void:
	var t: Transform3D = world.road_reset(global_transform) if world else global_transform
	global_transform = t
	speed = 0.0
	knock = Vector3.ZERO
	knock_spin = 0.0
	visual.position.y = 0.0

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
	_shape = cs
	half_l = L * 0.5
	half_w = W * 0.5
	_tick = randi() % 8   # stagger the far updates over frames
	collision_layer = 2
	_update_collision()

# Impacts (arcade, the cars stay CharacterBody3D): a hit car is shoved with `knock` (m/s) and
# spins with `knock_spin` (rad/s) under tyre friction; traffic then eases back into its lane.
var knock := Vector3.ZERO
var knock_spin := 0.0
var rejoin := 1.0
var _honk_cool := 3.0   # 0 right after a shove, back to 1 as traffic blends into its lane again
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
	_update_collision()

func _impact_sound(strength: float) -> void:
	if crash_cool > 0.0:
		return
	crash_cool = 0.35
	var n := "crash_light" if strength < 7.0 else ("crash_medium" if strength < 12.0 else "crash_heavy")
	Sfx.play3d(self, Sfx.v3(n), linear_to_db(clampf(strength / 14.0, 0.35, 1.0)) - 1.0, 0.06, 10.0)
	if strength > 9.0:
		_skid(clampf(strength / 18.0, 0.0, 1.0))

## Tyre skid (v9): one of three variants chosen by how hard the slide is.
var _skid_cool := 0.0
func _skid(intensity: float) -> void:
	if _skid_cool > 0.0:
		return
	_skid_cool = 1.1
	var k := 1 if intensity < 0.45 else (2 if intensity < 0.75 else 3)
	Sfx.play3d(self, Sfx.v3("skid_%d" % k), -10.0 + intensity * 6.0, 0.05, 10.0)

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
			# v8: softer (owner: crashes too violent). A glancing hit keeps most of the speed.
			var j := closing * 0.5
			oc.shove(-n * j + vel.normalized() * closing * 0.1, col.get_position())
			knock += n * j * 0.2
			var head := absf(-global_transform.basis.z.dot(n))
			speed *= lerpf(0.85, 0.4, head)
			if head > 0.8 and closing > 9.0:
				speed = -signf(speed) * minf(absf(speed), 1.5)   # hard head-on: small bounce back
			take_hit(closing, col.get_position())
			oc.take_hit(closing * 0.8, col.get_position())
			_impact_sound(closing)
			crashed.emit(closing)
		elif closing > 1.0 and not hit_any:
			hit_any = true
			# v8: slide along walls, never lock: speed drops with how square-on the hit is, and a
			# glancing hit turns the car a little along the wall.
			var fwd := -global_transform.basis.z * signf(speed)
			var head := clampf(-fwd.dot(n), 0.0, 1.0)
			speed *= lerpf(0.94, 0.2, head * head)
			if head > 0.9 and closing > 10.0:
				speed = -speed * 0.12
			elif head < 0.75:
				var along := fwd - n * fwd.dot(n)
				var turn := atan2(fwd.cross(along).y, fwd.dot(along))
				rotate_y(clampf(turn, -0.05, 0.05))
			if closing > 4.0:
				take_hit(closing, col.get_position())
				_impact_sound(closing)
				crashed.emit(closing)

## Moves a shoved car: knock velocity and spin with friction, colliding with everything.
func _knocked(delta: float) -> bool:
	crash_cool = maxf(crash_cool - delta, 0.0)
	if knock == Vector3.ZERO and knock_spin == 0.0:
		return false
	if knock.length() < 0.05 and absf(knock_spin) < 0.05:
		knock = Vector3.ZERO
		knock_spin = 0.0
		_update_collision()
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
	if collision_mask == 0:
		collision_mask = 1 | 2 | City.LAYER_KERB   # driven (also by the smoke test while PARKED)
	_skid_cool = maxf(_skid_cool - delta, 0.0)
	_crank_cool = maxf(_crank_cool - delta, 0.0)
	if damage_level >= 4:
		if throttle > 0.3 and _crank_cool <= 0.0 and mode == Mode.PLAYER:
			_crank_cool = 2.6
			Sfx.play3d(self, Sfx.v3("engine_crank_fail"), -3.0, 0.03, 8.0)
		throttle = minf(throttle, 0.0) if speed > 0.0 else 0.0   # engine dead: brake only
	if _start_t > 0.0:
		_start_t -= delta
		throttle = minf(throttle, 0.0)   # starter still turning
	_thr = throttle
	var acc_k := 0.55 if damage_level == 3 else 1.0
	var top := MAX_SPEED * (0.7 if damage_level == 3 else 1.0)
	if damage_level >= 3 and absf(speed) > 2.0:
		steer_in = clampf(steer_in + pull, -1.0, 1.0)   # bent suspension pulls to one side
	# throttle: +1 forward, -1 brake/reverse
	if throttle > 0.05:
		if speed < 0.0:
			speed = minf(speed + BRAKE * delta, 0.0)
		else:
			speed = minf(speed + ACCEL * acc_k * throttle * delta, maxf(top, speed - DRAG * delta))
	elif throttle < -0.05:
		if speed > 0.0:
			speed = maxf(speed - BRAKE * -throttle * delta, 0.0)
		else:
			speed = maxf(speed - ACCEL * 0.6 * -throttle * delta, -REVERSE_SPEED)
	else:
		speed = move_toward(speed, 0.0, DRAG * delta)
	steer = lerpf(steer, steer_in, clampf(delta * 6.0, 0.0, 1.0))
	# hard cornering or braking hard at speed: tyre skid, variant by how hard
	if mode == Mode.PLAYER:
		var slip := maxf(absf(steer) * absf(speed) / MAX_SPEED * 1.3, (0.9 if throttle < -0.6 and speed > 9.0 else 0.0))
		if slip > 0.55:
			_skid(clampf((slip - 0.55) / 0.5, 0.0, 1.0))
	var turn := steer * clampf(absf(speed) / 6.0, 0.0, 1.0) * lerpf(1.6, 0.7, clampf(absf(speed) / MAX_SPEED, 0.0, 1.0))
	rotate_y(-turn * delta * signf(speed if absf(speed) > 0.01 else 1.0))
	crash_cool = maxf(crash_cool - delta, 0.0)
	rotate_y(knock_spin * delta)
	_surface(delta)
	velocity = -global_transform.basis.z * speed + knock
	velocity.y = 0.0
	var before := velocity
	move_and_slide()
	_handle_hits(before)
	knock = knock.move_toward(Vector3.ZERO, KNOCK_FRICTION * delta)
	knock_spin = move_toward(knock_spin, 0.0, SPIN_FRICTION * delta)
	global_position.y = 0.0
	_spin(delta)

## Soft ground (v8): kerbs are bumps, flower beds slow the car to ~5 m/s and get flattened,
## lawn slows it a little. Main.surface_at: 0 road, 1 raised walk, 2 grass, 3 flowers.
var surf := 0
signal bumped
func _surface(delta: float) -> void:
	if world == null:
		return
	var s: int = world.surface_at(global_position)
	if s != surf:
		if (s == 1 or surf == 1) and absf(speed) > 2.0:
			speed *= 0.92
			bumped.emit()
		surf = s
	var cap := 99.0
	if s == 3:
		cap = 5.0
		world.crush_flowers(global_transform)
	elif s == 2:
		cap = 12.0
	if absf(speed) > cap:
		speed = move_toward(speed, signf(speed) * cap, 14.0 * delta)
	visual.position.y = move_toward(visual.position.y, 0.15 if s == 1 else 0.0, delta * 2.0)

func _spin(delta: float) -> void:
	var r: float = CarModels.MODELS[model]["wheel_r"]
	roll -= speed / r * delta
	# roll_wheels sets each wheel's whole transform (the old per-node rotation on top of it
	# fought it and twisted Tara's borrowed wheels)
	CarModels.roll_wheels(visual, roll, -steer * 0.45)

## Engine sound (v9, pack v3): three loops (engine_idle, engine_mid, engine_high) crossfaded by a
## virtual rev counter that climbs through five gears; each layer's pitch moves at most ±15%. Under load
## (throttle) the sound is a little louder and harsher; off the throttle at speed the exhaust drops.
## The loops go through the "Engine" bus, muffled by a low-pass filter with the in-car camera.
var _eng: Array[AudioStreamPlayer3D] = []
var _thr := 0.0
var rpm := 0.0
var _start_t := 0.0
var _crank_cool := 0.0
const GEARS := [0.0, 6.0, 11.0, 16.0, 21.0, 26.0]
const LAYER_RPM := [0.12, 0.5, 0.88]

## Turning the key when the player gets in: engine_start, or a failed crank if the engine is dead.
func start_engine() -> void:
	if damage_level >= 4:
		Sfx.play3d(self, Sfx.v3("engine_crank_fail"), -3.0, 0.03, 8.0)
		_crank_cool = 2.6
		return
	Sfx.play3d(self, Sfx.v3("engine_start"), -4.0, 0.02, 8.0, Sfx.engine_bus())
	_start_t = 0.6

func _engine_sound() -> void:
	if mode != Mode.PLAYER or damage_level >= 4 or _start_t > 0.0:
		_engine_stop()
		return
	if _eng.is_empty():
		for n in ["engine_idle", "engine_mid", "engine_high"]:
			var p := AudioStreamPlayer3D.new()
			p.stream = Sfx.v3(n, true)
			p.unit_size = 8.0
			p.volume_db = -60.0
			p.bus = Sfx.engine_bus()
			p.position = Vector3(0, 0.6, -half_l * 0.6)
			add_child(p)
			_eng.append(p)
	var v := absf(speed)
	var gear_rpm := 0.0
	if v > 0.3:
		for g in range(1, GEARS.size()):
			if v <= GEARS[g] or g == GEARS.size() - 1:
				var lo: float = GEARS[g - 1]
				var hi: float = GEARS[g]
				gear_rpm = 0.3 + 0.65 * clampf((v - lo) / maxf(hi - lo, 0.1), 0.0, 1.0)
				break
	var load := maxf(_thr, 0.0)
	var target := clampf(gear_rpm + load * 0.12, 0.0, 1.0)
	if v < 0.3:
		target = 0.05 + load * 0.35   # revving at a standstill
	rpm = lerpf(rpm, target, 0.12)
	var gain := 2.0 * load if load > 0.1 else (-3.0 if v > 5.0 else 0.0)
	for i in 3:
		var p := _eng[i]
		var w := clampf(1.0 - absf(rpm - LAYER_RPM[i]) / 0.42, 0.0, 1.0)
		if not p.playing:
			p.play(randf() * 3.0)
		p.volume_db = linear_to_db(maxf(w, 0.0001)) - 7.0 + gain
		p.pitch_scale = clampf(1.0 + (rpm - LAYER_RPM[i]) * 0.36 + load * 0.03, 0.85, 1.15)

func _engine_stop() -> void:
	for p in _eng:
		if p.playing:
			p.stop()

func _physics_process(delta: float) -> void:
	if mode == Mode.PLAYER:
		_engine_sound()
		return
	if not _eng.is_empty() and _eng[0].playing:
		_engine_stop()
	if _knocked(delta):
		return
	if mode != Mode.TRAFFIC:
		return
	# Tiered update by distance to the camera: near every frame, then every 3rd, then every 8th
	# frame with the skipped time added up (the car is on rails, so a bigger step is exact).
	_acc += delta
	_tick += 1
	var d2 := global_position.distance_squared_to(focus)
	var every := 1 if d2 < NEAR_M * NEAR_M else (3 if d2 < MID_M * MID_M else 8)
	if _tick % every != 0:
		return
	var near := d2 < NEAR_M * NEAR_M
	if near != _near:
		_near = near
		_update_collision()
	_traffic(_acc, d2 < WHEEL_M * WHEEL_M)
	_acc = 0.0

func _traffic(delta: float, wheels := true) -> void:
	var target := cruise
	if world and world.blocked_ahead(self):
		target = 0.0
		# v9: a held-up driver sometimes honks (one of three horns, attenuated with distance)
		_honk_cool -= delta
		if _honk_cool <= 0.0:
			_honk_cool = randf_range(4.0, 12.0)
			if randf() < 0.45 and global_position.distance_squared_to(focus) < NEAR_M * NEAR_M:
				honk()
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
	if wheels:
		_spin(delta)
