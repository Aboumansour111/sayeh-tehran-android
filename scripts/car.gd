class_name Car
extends CharacterBody3D
## One car: parked, driven by the player, or circling the square as traffic.

enum Mode { PARKED, PLAYER, TRAFFIC }

var model := "pride"
var model_fa := ""
var mode := Mode.PARKED:
	set(v):
		mode = v
		set_physics_process(true)   # Phase 10ab: a parked car sleeps until its mode changes or it is hit
		_update_collision()
		if visual:
			sync_lamps()   # Phase 10h: lamps on while driven or in traffic, off when parked
var speed := 0.0
var steer := 0.0
var yaw_rate := 0.0   # 10bg: eased turn rate (rad/s) actually applied to the body
const STEER_RATE_LOW := 7.0    # 10bg: steering speed (units of full lock per second) when slow
const STEER_RATE_HIGH := 4.0   # ... and at top speed
const STEER_RETURN := 8.0      # back toward centre
const STEER_LOCK_TOP := 0.8   # share of full lock left at top speed (full up to 8 m/s)
const YAW_EASE := 10.0
var handbrake := false        # 10bh: held handbrake (the HUD's P button)
const HANDBRAKE_DECEL := 9.0  # m/s^2
const HANDBRAKE_TURN := 1.5   # turn rate factor above 5 m/s (the rear lets go)
var visual: Node3D
var roll := 0.0

# traffic
var lane_grow := 8.0
var lane_angle := 0.0
var cruise := 11.0
# v9.4 street traffic: a car on the real streets follows a route of graph points (right-hand lane)
var path := PackedVector3Array()
var path_i := 0
var path_s := 0.0
const LANE_OFF := 2.6
## Phase 10z: extra metres to the right per path segment (a divided avenue's other carriageway, so the
## car keeps to the right-hand side; main.lane_shift); eased at SIDE_RATE m/s, -1 snaps on placement.
var path_side := PackedFloat32Array()
var _side := -1.0
const CORNER_M := 6.0   # 10cj task 13: corner blend length either side of a path node
var _prev_d := Vector3.ZERO
static var corner_blend := true   # off only in the smoke test, to measure the old jumps
const SIDE_RATE := 3.0
## Task 12: the player asked this traffic car to stop (to borrow it): it eases to a halt in its lane
var pull_over := false
const PULL_DECEL := 4.0   # m/s^2, a gentle stop (BRAKE is the hard one)
## Task 11: the stop lines on this car's route (TrafficLights.plan): [route distance, junction, phase]
## triples, each route point's distance, the next one to watch, the route size they were made for and
## whether the driver has decided to go through the current one (amber too late to stop, or in the junction)
var light_stops := PackedFloat32Array()
var light_cum := PackedFloat32Array()
var light_i := 0
var light_n := -1
var light_go := false
const LIGHT_DECEL := 3.5   # m/s^2: a comfortable stop at a light
const LIGHT_LOOK := 70.0   # metres: a light farther ahead does not slow the car yet
var world: Node  # main, for obstacle queries

const MAX_SPEED := 24.0
const REVERSE_SPEED := 6.0
const ACCEL := 7.5
const PULL := 3.6   # 10br: m/s2 at a standstill for accel 1.0 (Benz 1.5, Porsche 2.0); 10cj (owner): 3.3 -> 3.6, every car pulls a little harder
const DEFAULT_TOP_KMH := 120.0   # 10br (owner): a model with no top_kmh tops out at 120
const QUEUE_GAP := 7.0   # Phase 10v2: stopping distance to the car ahead (centre to centre)
const BRAKE := 22.0   # Phase 10c: owner: stronger brakes (was 16)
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

## v9.3: the three horn files are pitch variants of one recording, so on their own every press sounded
## the same. Each press now also has its own pattern (a short tap, a double tap, a long press, never the
## same pattern twice in a row) on top of a random variant (never twice in a row) and pitch ±4%.
var _horn_last := -1
func honk() -> void:
	if horn_player == null:
		horn_player = AudioStreamPlayer3D.new()
		horn_player.unit_size = 12.0
		horn_player.position = Vector3(0, 0.6, -1.5)
		horn_player.bus = "SFX"
		add_child(horn_player)
	var pat := randi() % 3
	if pat == _horn_last:
		pat = (pat + 1) % 3
	_horn_last = pat
	horn_player.stream = Sfx.variant("horn", 3)
	horn_player.pitch_scale = 1.0 + randf_range(-0.04, 0.04)
	horn_player.play()
	var plan: Array = [[0.28], [0.18, 0.14, 0.24], [0.85]][pat]
	_horn_plan(plan, horn_player.stream)

func _horn_plan(plan: Array, stream: AudioStream) -> void:
	var on := true
	for d: float in plan:
		await get_tree().create_timer(d).timeout
		if not is_instance_valid(horn_player):
			return
		on = not on
		if on:
			horn_player.stream = stream
			horn_player.play(0.05)
		else:
			horn_player.stop()
	if on:
		horn_player.stop()

## Where the camera is (set by main once per frame): traffic far from it updates less often.
static var focus := Vector3.ZERO
const NEAR_M := 60.0     # every physics frame, collisions on
const MID_M := 160.0     # every 2nd frame (still visible up to 160 m; 10cj task 13: was every 3rd, read as stutter)
const OUTER_M := 330.0   # 10cj task 13: every 6th frame between MID_M and this
const WHEEL_M := 45.0    # wheels are hidden beyond this, so they are not rolled
var _tick := 0
static var skipped_frames := 0   # Phase 10aq: bench, frames the fast path skipped
const FAR_EVERY := 30   # v9.5 A2: beyond MID_M (out of sight) a traffic car moves every 30th frame

## H2 (owner, phone at Azadi: physics 7.3 ms, cars 2.6 ms): a street car past NEAR_M that is outside the
## camera's view (more than ~80 degrees off its heading on the ground) steps every BEHIND_EVERY-th frame
## instead of every 2nd; its collision is already off past NEAR_M. Player, parked and near cars unchanged.
## Physics stays at 60 ticks: Godot 4.3 has no 3D physics interpolation (added in 4.4), so 30 ticks
## would show as judder and change the player's handling (docs/AUDIT_FA.md, stage H).
const BEHIND_EVERY := 6
const VIEW_DOT := 0.17
static var focus_fwd := Vector3.ZERO   # camera heading, set by the world with focus (zero: unknown)

static func out_of_view(pos: Vector3) -> bool:
	var f := Vector3(focus_fwd.x, 0.0, focus_fwd.z)
	var to := Vector3(pos.x - focus.x, 0.0, pos.z - focus.z)
	if f.length_squared() < 0.0001 or to.length_squared() < 0.0001:
		return false
	return to.normalized().dot(f.normalized()) < VIEW_DOT

## How often (every n-th physics frame) a street car at pos steps, by distance and view.
static func tier_every(pos: Vector3) -> int:
	var d2 := pos.distance_squared_to(focus)
	if d2 < NEAR_M * NEAR_M:
		return 1
	var every := 2 if d2 < MID_M * MID_M else (6 if d2 < OUTER_M * OUTER_M else FAR_EVERY)
	if every < BEHIND_EVERY and out_of_view(pos):
		return BEHIND_EVERY
	return every
static var _stagger := 0   # spreads the far ticks of all cars over the 30 frames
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

# ---- damage (v9 gate 1, v9.3 more visible), by impact energy, not by the number of hits:
# 0 fine; 1 (first medium hit) a clear 6-10 cm dent with scratches on that panel only; 2 cracked
# windscreen and one headlight out; 3 bonnet sprung open and loose, steady grey smoke, weak engine,
# steering pulls; 4 a bent front wheel (it wobbles, the wheel shakes and the car pulls), thick dark
# smoke, engine limping; health 0: the engine dies (cranks but will not start).
var health := 100.0
var damage_level := 0
signal damaged(level: int)
var _smoke: CPUParticles3D
static var _scratch: Texture2D
var pull := 0.0          # steering pull at stage 3+, toward the side that took the worst hit
var _worst_hit := 0.0
var _worst_side := -1.0
var dents := 0           # vertices moved by dents so far (smoke test)
var dent_ms := 0.0       # slowest dent so far, in milliseconds (smoke test)
var _hits: Array = []    # last four hits for the paint shader: Vector4(model-space centre, radius)
var cracked := 0         # windscreen triangles cracked (stage 2)
var lamp_broken := 0     # headlight triangles broken (stage 2)

const STAGE_HEALTH := [92.0, 60.0, 30.0, 8.0]
static var _paint_shader: Shader

var dead: bool:
	get:
		return health <= 0.0

## A hit with `closing` m/s at world point `at`. Loss grows with the impact energy (closing squared):
## 6 m/s costs ~3, 8 m/s ~9 (stage 1 at once), 10 m/s ~17, 13 m/s 35, capped at 60 per hit. A light hit
## (under 7 m/s) never takes the car past stage 2, so scrapes and bumps never kill the engine.
func take_hit(closing: float, at := Vector3.INF) -> void:
	set_physics_process(true)   # Phase 10ab: wake a sleeping parked car (jolt)
	if closing < 4.0:
		return
	var loss := minf(0.35 * pow(closing - 3.0, 2.0), 60.0)
	var floor_h := 31.0 if closing < 7.0 else 0.0
	var was_dead := dead
	health = maxf(minf(health, maxf(health - loss, floor_h)), 0.0)
	if at == Vector3.INF:
		at = global_transform * Vector3(0, 0.7, -half_l)
	var mi := visual.get_node_or_null("Body") as MeshInstance3D
	var local := visual.global_transform.affine_inverse() * at
	# Phase 9f: spring jolt, sparks and (on a hard hit) glass
	if not is_bike:
		var jz := -signf(local.z) if absf(local.z) > half_l * 0.4 else 0.0
		var jx := signf(local.x) if absf(local.x) > half_w * 0.5 else 0.0
		_jolt_v += Vector2(-jz * closing * 0.05, jx * closing * 0.045)
	if closing >= 6.0 and global_position.distance_squared_to(focus) < 60.0 * 60.0:
		CarFx.burst(get_parent(), at, global_position, closing)
	if closing >= 6.0 and mi:
		var inward := global_position - at
		var depth := clampf(0.06 + 0.008 * (closing - 6.0), 0.06, 0.10)
		var radius := clampf(0.40 + closing * 0.025, 0.45, 0.75)
		var t0 := Time.get_ticks_usec()
		dents += CarDamage.dent(mi, at, inward, depth, radius, false)
		dent_ms = maxf(dent_ms, (Time.get_ticks_usec() - t0) / 1000.0)
		_hits.append(Vector4(local.x, local.y, local.z, radius * 1.5))
		if _hits.size() > 4:
			_hits.pop_front()
	if closing > _worst_hit:
		_worst_hit = closing
		_worst_side = signf(local.x) if absf(local.x) > 0.2 else -1.0
		pull = 0.14 * signf(local.x if absf(local.x) > 0.05 else 1.0)
	var lvl := 0
	for i in STAGE_HEALTH.size():
		if health <= STAGE_HEALTH[i]:
			lvl = i + 1
	if lvl > damage_level:
		damage_level = lvl
		damaged.emit(lvl)
	_show_damage()
	if dead and not was_dead and mode == Mode.PLAYER:
		Sfx.play3d(self, Sfx.v3("engine_stall"), -2.0, 0.02, 8.0)

func repair() -> void:
	health = 100.0
	damage_level = 0
	pull = 0.0
	_worst_hit = 0.0
	_hits.clear()
	cracked = 0
	lamp_broken = 0
	CarDamage.restore(visual.get_node_or_null("Body") as MeshInstance3D)
	visual.remove_meta("bent")
	CarModels.roll_wheels(visual, roll, -steer * 0.45)
	if _smoke:
		_smoke.queue_free()
		_smoke = null
	_show_damage()

## The damaged paint: this car's own shader copy of its paint (scratches round the hits, bonnet lift).
static func _paint_mat_for(src: BaseMaterial3D) -> ShaderMaterial:
	if _paint_shader == null:
		_paint_shader = load("res://shaders/car_paint.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _paint_shader
	m.set_meta("paint", true)
	m.set_meta("src_paint", src)
	m.set_shader_parameter("paint", src.albedo_color)
	m.set_shader_parameter("use_tex", src.albedo_texture != null)
	if src.albedo_texture:
		m.set_shader_parameter("base_tex", src.albedo_texture)
	m.set_shader_parameter("metal", src.metallic)
	m.set_shader_parameter("rough", src.roughness)
	m.set_shader_parameter("scratch_tex", _scratches())
	return m

## Shows the damage of the current stage: paint (shader) on the body and doors, glass and lamp at
## stage 2, bonnet at 3, bent wheel at 4, engine smoke.
func _show_damage() -> void:
	var box: AABB = visual.get_meta("box") if visual.has_meta("box") else AABB(Vector3(-half_w, 0, -half_l), Vector3(half_w * 2, 1.4, half_l * 2))
	var hits := PackedVector4Array()
	for i in 4:
		hits.append(_hits[i] if i < _hits.size() else Vector4.ZERO)
	var hood := Vector4(box.position.z + box.size.z * 0.30, box.position.z, box.position.y + box.size.y * 0.50, 0.0)
	if damage_level >= 3:
		hood.w = 0.10
	var nodes := [visual.get_node_or_null("Body"), visual.get_node_or_null("DoorL/Mesh"), visual.get_node_or_null("DoorR/Mesh")]
	for mi: MeshInstance3D in nodes:
		if mi == null:
			continue
		for i in mi.get_surface_override_material_count():
			var m := mi.get_surface_override_material(i)
			if m == null or not m.has_meta("paint"):
				continue
			if damage_level == 0 and _hits.is_empty():
				if m is ShaderMaterial:
					mi.set_surface_override_material(i, m.get_meta("src_paint"))
				continue
			if not (m is ShaderMaterial):
				m = _paint_mat_for(m as BaseMaterial3D)
				mi.set_surface_override_material(i, m)
			var sm := m as ShaderMaterial
			sm.set_shader_parameter("hits", hits)
			sm.set_shader_parameter("wear", float(damage_level))
			sm.set_shader_parameter("hood", hood if mi.name == "Body" else Vector4(0, 0, 99, 0))
			sm.set_shader_parameter("hood_half_w", box.size.x * 0.36)
	var body := visual.get_node_or_null("Body") as MeshInstance3D
	if damage_level >= 2 and body and cracked == 0 and lamp_broken == 0:
		cracked = CarDamage.crack_windscreen(body, box)
		lamp_broken = CarDamage.break_headlight(body, box, _worst_side)
		if lamp_broken == 0:
			lamp_broken = CarDamage.break_headlight(body, box, -_worst_side)
	if damage_level >= 4 and not visual.has_meta("bent"):
		visual.set_meta("bent", {"side": _worst_side, "camber": 0.16})
		CarModels.roll_wheels(visual, roll, -steer * 0.45)
	if damage_level == 0:
		return
	if _smoke == null:
		_smoke = _make_smoke()
		_smoke.position = Vector3(0, 0.95, -half_l * 0.72)
		add_child(_smoke)
	# smoke from stage 3: grey and steady, then thick and dark (stage 4 and a dead engine)
	# (CPU particles: the GPU ones did not show in the CI renderer and cost a shader compile on phones)
	_smoke.emitting = damage_level >= 3
	_smoke.amount = [1, 1, 1, 24, 40][damage_level]
	_smoke.color = [Color.WHITE, Color.WHITE, Color.WHITE, Color(0.6, 0.6, 0.6, 0.6), Color(0.12, 0.12, 0.12, 0.85)][damage_level]
	_smoke.initial_velocity_max = 1.4 if damage_level < 4 else 2.4
	_smoke.scale_amount_max = 1.6 if damage_level < 4 else 2.4

var _shake_last := -1.0
func _hood_shake(v: float) -> void:
	if absf(v - _shake_last) < 0.05:
		return
	_shake_last = v
	var mi := visual.get_node_or_null("Body") as MeshInstance3D
	if mi == null:
		return
	for i in mi.get_surface_override_material_count():
		var m := mi.get_surface_override_material(i)
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("hood_shake", v)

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

static func _make_smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.lifetime = 1.6
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 20.0
	p.gravity = Vector3(0, 0.8, 0)
	p.initial_velocity_min = 0.6
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.6
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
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
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

## Puts the car back on the nearest lane, upright, stopped (the «برگرداندن ماشین» button).
## Phase 9a: stays where the car is (the old version jumped to the ring road from anywhere on the
## map, which on the far tiles streamed a whole new area in one go: owner's phone stalled and quit).
## Upright on the ground under it, heading kept, nudged 2 m back if a wall is right in front.
func reset_to_road() -> void:
	var p := global_position
	var yaw := global_rotation.y
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var space := get_world_3d().direct_space_state
	var ahead := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.8, 0), p + Vector3(0, 0.8, 0) + fwd * (half_l + 1.0))
	ahead.collision_mask = 1 | 2
	ahead.exclude = [get_rid()]
	if not space.intersect_ray(ahead).is_empty():
		p -= fwd * 2.0
	var down := PhysicsRayQueryParameters3D.create(p + Vector3(0, 4.0, 0), p - Vector3(0, 6.0, 0))
	down.collision_mask = 1
	down.exclude = [get_rid()]
	var r := space.intersect_ray(down)
	p.y = (r["position"] as Vector3).y + 0.05 if not r.is_empty() else maxf(p.y, 0.0)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), p)
	fallen = false
	flipped = false
	_tip_t = 0.0
	speed = 0.0
	knock = Vector3.ZERO
	knock_spin = 0.0
	visual.position.y = 0.0

func setup(p_model: String, paint: Color, p_taxi := false) -> void:
	_tick = _stagger
	_stagger = (_stagger + 7) % FAR_EVERY
	taxi = p_taxi
	model = p_model
	model_fa = CarModels.spec(model)["fa"]
	is_bike = CarModels.BIKES.has(model)
	pedal = CarModels.spec(model).get("pedal", false)
	visual = CarModels.build(model, paint, p_taxi)
	add_child(visual)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var L: float = CarModels.spec(model)["len"]
	var W: float = CarModels.spec(model)["wid"]
	box.size = Vector3(W, 1.0 if is_bike else 1.2, L)
	cs.shape = box
	cs.position.y = 0.75
	add_child(cs)
	_shape = cs
	half_l = L * 0.5
	half_w = W * 0.5
	_add_lamps()
	_collect_glass()
	add_to_group("lamp_cars")
	sync_lamps()
	_tick = randi() % 8   # stagger the far updates over frames
	collision_layer = 2
	_update_collision()

## Phase 10 (task 3): head and tail lights for the night, and white reversing lights. No real lights
## (the Compatibility renderer pays per light): small unshaded patches fitted onto the body (each one
## placed on the front-most / rear-most body vertex at its spot, so it sits on the shell instead of
## floating), and a soft additive pool on the road ahead. Head/tail lamps and the pool are in the
## "car_lamps" group, shown only at night (Streamer.set_night); the reversing lamps light whenever the
## car rolls backwards. The vans have their own lamps (CarModels.set_van_lamps); bicycles have none.
static var _lamp_meshes := {}
static var _lamp_mat: StandardMaterial3D
var _rev_lamps: MeshInstance3D
var _brake_lamps: MeshInstance3D
var _prev_speed := 0.0
var _brake_hold := 0.0

static func _lamp_material() -> StandardMaterial3D:
	if _lamp_mat == null:
		_lamp_mat = StandardMaterial3D.new()
		_lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lamp_mat.vertex_color_use_as_albedo = true
		_lamp_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _lamp_mat

## Body vertices in the car's frame (the merged "Body" mesh), for fitting the lamps.
func _body_points() -> PackedVector3Array:
	var pts := PackedVector3Array()
	var body := visual.find_child("Body", true, false) as MeshInstance3D
	if body == null or body.mesh == null:
		return pts
	var xf := CarModels._rel_xform(body, visual)
	for si in body.mesh.get_surface_count():
		var arr := body.mesh.surface_get_arrays(si)
		for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
			pts.append(xf * v)
	return pts

## z of the shell at (x, y): front-most (front) or rear-most vertex within a small window, else `fb`.
static func _shell_z1(pts: PackedVector3Array, x: float, y: float, front: bool, fb: float) -> float:
	var best := INF if front else -INF
	for v in pts:
		if absf(v.x - x) < 0.05 and absf(v.y - y) < 0.05:
			best = minf(best, v.z) if front else maxf(best, v.z)
	return fb if is_inf(best) else best

## Phase 10c: the lamp's face goes at the most recessed of its centre and corners (owner: still a gap
## off the body), so no part of the patch stands proud of the shell; a bulging bumper may cover an edge.
static func _shell_z(pts: PackedVector3Array, x: float, y: float, front: bool, fb: float, sx := 0.1, sy := 0.05) -> float:
	var zs: Array = []
	for o: Vector2 in [Vector2.ZERO, Vector2(-sx, -sy), Vector2(sx, -sy), Vector2(-sx, sy), Vector2(sx, sy)]:
		var z := _shell_z1(pts, x + o.x, y + o.y, front, INF)
		if not is_inf(z):
			zs.append(z)
	if zs.is_empty():
		return fb
	return float(zs.max()) if front else float(zs.min())

## Phase 10d (owner, build 170: lamps still apart from the body): the lamp patches go on the model's
## own lamp surfaces. Triangles of the merged Body whose material is a lamp (the "lamp"/"headl" flat
## finishes, or a source material named light/lamp/tail/brake) in the front or rear fifth of the car
## are grouped by side; each group gives the patch's centre and size. A group not found keeps the old
## fitted spot. Returns {"f-1": [centre, half_size], "f1": ..., "r-1": ..., "r1": ...}.
static func _is_lamp_mat(mat: Material) -> bool:
	if mat == null:
		return false
	var n := mat.resource_name.to_lower()
	return n.begins_with("car_flat_lamp") or n.begins_with("car_flat_headl") or n.contains("headl") \
		or n.contains("light") or n.contains("lamp") or n.contains("tail") or n.contains("brake")

func _lamp_spots(lo: Vector3, hi: Vector3) -> Dictionary:
	var out := {}
	if is_bike or visual == null:
		return out
	var body := visual.find_child("Body", true, false) as MeshInstance3D
	if body == null or body.mesh == null:
		return out
	var xf := CarModels._rel_xform(body, visual)
	var fifth := (hi.z - lo.z) * 0.2
	var boxes := {}
	for si in body.mesh.get_surface_count():
		if not _is_lamp_mat(body.mesh.surface_get_material(si)):
			continue
		var a := body.mesh.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var n := idx.size() if not idx.is_empty() else v.size()
		for t in range(0, n - 2, 3):
			var p0 := xf * v[idx[t] if not idx.is_empty() else t]
			var p1 := xf * v[idx[t + 1] if not idx.is_empty() else t + 1]
			var p2 := xf * v[idx[t + 2] if not idx.is_empty() else t + 2]
			var c := (p0 + p1 + p2) / 3.0
			var end := ""
			if c.z < lo.z + fifth:
				end = "f"
			elif c.z > hi.z - fifth:
				end = "r"
			if end == "" or absf(c.x) < (hi.x - lo.x) * 0.12:
				continue
			var key := end + ("-1" if c.x < 0.0 else "1")
			if not boxes.has(key):
				boxes[key] = AABB(p0, Vector3.ZERO)
			var b: AABB = boxes[key]
			boxes[key] = b.expand(p0).expand(p1).expand(p2)
	for key in boxes:
		var b: AABB = boxes[key]
		if b.size.x < 0.03 or b.size.y < 0.02:
			continue
		out[key] = [b.get_center(), Vector2(clampf(b.size.x * 0.5, 0.05, 0.24), clampf(b.size.y * 0.5, 0.035, 0.12))]
	return out

## Mesh 0: head and tail lamps. Mesh 1: reversing lamps.
const LAMP_MAX_UP := 0.6   # F2: lamps no higher than 60% of the body height
func _lamp_meshes_for() -> Array:
	if _lamp_meshes.has(model):
		return _lamp_meshes[model]
	var pts := PackedVector3Array() if is_bike else _body_points()
	var lo := Vector3(-half_w, 0.0, -half_l)
	var hi := Vector3(half_w, 1.4, half_l)
	if not pts.is_empty():
		lo = pts[0]
		hi = pts[0]
		for v in pts:
			lo = lo.min(v)
			hi = hi.max(v)
	var hy := 0.95 if is_bike else lo.y + (hi.y - lo.y) * 0.36
	var ty := 0.85 if is_bike else lo.y + (hi.y - lo.y) * 0.42
	var hw := (hi.x - lo.x) * 0.5
	var xs: Array = [0.0] if is_bike else [-hw * 0.70, hw * 0.70]
	var sx := 0.07 if is_bike else 0.12
	var sy := 0.06 if is_bike else 0.065
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rv := SurfaceTool.new()
	rv.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bs := SurfaceTool.new()
	bs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spots := _lamp_spots(lo, hi)
	# F2 (owner: a white Pride showed a red light on its roof, which reads as a police beacon): a lamp
	# spot found high on the body (a third brake lamp, a roof piece in a lamp material) is not used; the
	# lamp then sits at the fitted tail/head height. No car carries a roof light of any kind.
	for key in spots.keys():
		var sc: Vector3 = spots[key][0]
		if sc.y > lo.y + (hi.y - lo.y) * LAMP_MAX_UP:
			spots.erase(key)
	for x0: float in xs:
		var side := "-1" if x0 < 0.0 else "1"
		# front: the model's own headlamp when found, else the fitted spot
		var x := x0
		var y := hy
		var fx := sx
		var fy := sy
		if spots.has("f" + side):
			var c: Vector3 = spots["f" + side][0]
			var h: Vector2 = spots["f" + side][1]
			x = c.x
			y = c.y
			fx = h.x
			fy = h.y
		var fz := _shell_z(pts, x, y, true, lo.z, fx * 0.8, fy * 0.8) - 0.004
		MeshKit.quad(st, Vector3(x - fx, y - fy, fz), Vector3(x + fx, y - fy, fz), Vector3(x + fx, y + fy, fz), Vector3(x - fx, y + fy, fz), Vector3.FORWARD, Color(1.0, 0.97, 0.85))
		# rear: the model's own tail lamp when found
		x = x0
		y = ty
		fx = sx
		fy = sy
		if spots.has("r" + side):
			var c2: Vector3 = spots["r" + side][0]
			var h2: Vector2 = spots["r" + side][1]
			x = c2.x
			y = c2.y
			fx = h2.x
			fy = h2.y
		var bz := _shell_z(pts, x, y, false, hi.z, fx * 0.8, fy * 0.8) + 0.004
		MeshKit.quad(st, Vector3(x - fx, y - fy, bz), Vector3(x + fx, y - fy, bz), Vector3(x + fx, y + fy, bz), Vector3(x - fx, y + fy, bz), Vector3.BACK, Color(0.55, 0.04, 0.03))
		# brake lamp: a little bigger and full red, a hair behind the tail lamp so it draws over it
		var bk := 1.15
		MeshKit.quad(bs, Vector3(x - fx * bk, y - fy * bk, bz + 0.003), Vector3(x + fx * bk, y - fy * bk, bz + 0.003), Vector3(x + fx * bk, y + fy * bk, bz + 0.003), Vector3(x - fx * bk, y + fy * bk, bz + 0.003), Vector3.BACK, Color(1.0, 0.06, 0.04))
		if not is_bike:
			var rx := x * 0.55
			var rz := _shell_z(pts, rx, y, false, hi.z, 0.07, 0.05) + 0.006
			MeshKit.quad(rv, Vector3(rx - 0.07, y - 0.05, rz), Vector3(rx + 0.07, y - 0.05, rz), Vector3(rx + 0.07, y + 0.05, rz), Vector3(rx - 0.07, y + 0.05, rz), Vector3.BACK, Color(1.0, 1.0, 1.0))
	var m := st.commit()
	m.surface_set_material(0, _lamp_material())
	var r: ArrayMesh = null
	if not is_bike:
		r = rv.commit()
		r.surface_set_material(0, _lamp_material())
	var bm := bs.commit()
	bm.surface_set_material(0, _lamp_material())
	_lamp_meshes[model] = [m, r, lo.z, bm, lo.y, hi.y, is_bike]   # F2: body height for the smoke test
	return _lamp_meshes[model]

func _add_lamps() -> void:
	if CarModels.VANS.has(model) or CarModels.spec(model).get("pedal", false):
		return
	var lm := _lamp_meshes_for()
	# Phase 10d (owner: lamps stayed put on screen while the car rocked): every lamp is a child of the
	# body itself (the visual root, which pitches, rolls and lifts on kerbs, or the bike's Lean pivot),
	# never of the car root and never top_level, so it moves and tilts with the body.
	var holder: Node3D = visual
	var lp := visual.get_node_or_null("Lean") as Node3D
	if lp:
		holder = lp
	var lamps := MeshInstance3D.new()
	lamps.name = "Lamps"
	lamps.mesh = lm[0]
	lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamps.visibility_range_end = 140.0
	lamps.visible = false   # Phase 10h: sync_lamps decides (night and not parked)
	_night_nodes.append(lamps)
	holder.add_child(lamps)
	if lm[1] != null:
		_rev_lamps = MeshInstance3D.new()
		_rev_lamps.name = "ReverseLamps"
		_rev_lamps.mesh = lm[1]
		_rev_lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rev_lamps.visibility_range_end = 80.0
		_rev_lamps.visible = false
		holder.add_child(_rev_lamps)
	_brake_lamps = MeshInstance3D.new()
	_brake_lamps.name = "BrakeLamps"
	_brake_lamps.mesh = lm[3]
	_brake_lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_brake_lamps.visibility_range_end = 120.0
	_brake_lamps.visible = false
	holder.add_child(_brake_lamps)
	var pool := MeshInstance3D.new()
	pool.name = "LampPool"
	pool.mesh = Streamer._pool_mesh()
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.scale = Vector3(0.3, 1.0, 0.7) if is_bike else Vector3(0.5, 1.0, 0.8)
	pool.position = Vector3(0, 0.06, float(lm[2]) - (2.6 if is_bike else 3.4))
	pool.visibility_range_end = 70.0
	pool.visible = false
	_night_nodes.append(pool)
	visual.add_child(pool)

## Phase 10h (owner, build 178: parked cars had their lamps on at night): only the player's car and
## traffic light up. Streamer.set_night calls sync_lamps on every car in "lamp_cars" when the night
## flag flips, and the mode setter calls it on getting in or out. The head/tail patches and the road
## pool are hidden on a parked car; the model's own headlamp glass (the shared "headl" flat finish, or
## the van's van_lamp) gets a dark twin of the same material on a parked car (same shader, energy 0,
## so swapping never recompiles and adds no draw call).
var _night_nodes: Array[Node3D] = []
var _glass: Array[MeshInstance3D] = []
static var _dark := {}    # lit material -> dark twin
static var _lit := {}     # dark twin -> lit material

static func _is_glow(m: Material) -> bool:
	if m == null:
		return false
	if m == CarModels.van_lamp:
		return true
	return m is StandardMaterial3D and m.resource_name.begins_with("car_flat_headl") and not _lit.has(m)

static func _dark_twin(m: StandardMaterial3D) -> StandardMaterial3D:
	if not _dark.has(m):
		var d := m.duplicate() as StandardMaterial3D
		d.resource_name = m.resource_name + "_off"
		d.emission_energy_multiplier = 0.0
		_dark[m] = d
		_lit[d] = m
	return _dark[m]

func _collect_glass() -> void:
	_glass.clear()
	if visual == null:
		return
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or _night_nodes.has(mi):
			continue
		for s in mi.mesh.get_surface_count():
			if _is_glow(mi.get_active_material(s)):
				_glass.append(mi)
				break

func sync_lamps() -> void:
	var lit := mode != Mode.PARKED
	var on := lit and Streamer.lamps_on
	for n in _night_nodes:
		if is_instance_valid(n) and n.visible != on:
			n.visible = on
	for mi in _glass:
		if not is_instance_valid(mi) or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var cur := mi.get_active_material(s)
			var base: Material = _lit.get(cur, cur)
			if not _is_glow(base):
				continue
			var want: Material = base if lit else _dark_twin(base as StandardMaterial3D)
			if cur != want:
				mi.set_surface_override_material(s, want)

## Reversing lamps follow the gear: on while the car rolls backwards (checked every physics frame,
## one compare; the visibility is written only when it changes).
func _reverse_lamps() -> void:
	if _rev_lamps:
		var on := speed < -0.3 and not dead
		if _rev_lamps.visible != on:
			_rev_lamps.visible = on
	# Phase 10c: brake lamps, day and night: on while the car slows harder than rolling (pedal or
	# traffic stopping), held 0.25 s so they do not flicker
	if _brake_lamps:
		var dt := get_physics_process_delta_time()
		var slowing := absf(_prev_speed) - absf(speed) > DRAG * 1.4 * dt and absf(speed) > 0.3
		if (_thr < -0.05 and speed > 0.3) or slowing:
			_brake_hold = 0.25
		else:
			_brake_hold = maxf(_brake_hold - dt, 0.0)
		var bon := _brake_hold > 0.0 and not dead
		if _brake_lamps.visible != bon:
			_brake_lamps.visible = bon
		_prev_speed = speed

# Impacts (arcade, the cars stay CharacterBody3D): a hit car is shoved with `knock` (m/s) and
# spins with `knock_spin` (rad/s) under tyre friction; traffic then eases back into its lane.
var knock := Vector3.ZERO
var knock_spin := 0.0
var rejoin := 1.0
var _honk_cool := 3.0   # 0 right after a shove, back to 1 as traffic blends into its lane again
var crash_cool := 0.0
signal crashed(strength: float)

const KNOCK_FRICTION := 8.0   # 4b: was 7 (sliding tyres hold about 0.8 g)
const SPIN_FRICTION := 3.5    # 4b: was 3
const KNOCK_MAX := 9.0
const SPIN_MAX := 1.8

## Pushes this car (impulse already divided by mass: m/s) at world point `at`.
func shove(dv: Vector3, at: Vector3) -> void:
	set_physics_process(true)   # Phase 10ab: wake a sleeping parked car
	dv.y = 0.0
	knock += dv
	# Phase 10cj 4b (owner: the car in front flew off unnaturally): a shove never leaves a car sliding
	# faster than KNOCK_MAX (about 32 km/h), and the spin from an off-centre hit is a third of before,
	# capped at SPIN_MAX (about 100 degrees a second)
	knock = knock.limit_length(KNOCK_MAX)
	var r := at - global_position
	r.y = 0.0
	knock_spin = clampf(knock_spin + r.cross(dv).y * 0.12, -SPIN_MAX, SPIN_MAX)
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
	_skid_cool = 3.0
	var k := 1 if intensity < 0.45 else (2 if intensity < 0.75 else 3)
	Sfx.play3d(self, Sfx.v3("skid_%d" % k), -16.0 + intensity * 6.0, 0.05, 10.0)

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
			# Phase 9f: momentum shared by mass (a motorbike hitting a car bounces off, a van ploughs on)
			var share := mass() / (mass() + oc.mass())
			# 4b: momentum along the hit line with restitution 0.15, the glancing push 0.05 (was 0.1)
			var j := closing * share * 1.15
			oc.shove(-n * j + vel.normalized() * closing * 0.05, col.get_position())
			knock += n * closing * (1.0 - share) * 0.4
			var head := absf(-global_transform.basis.z.dot(n))
			speed *= lerpf(0.85, 0.4, head)
			if head > 0.8 and closing > 9.0:
				speed = -signf(speed) * minf(absf(speed), 1.5)   # hard head-on: small bounce back
			take_hit(closing, col.get_position())
			oc.take_hit(closing * 0.8, col.get_position())
			_impact_sound(closing)
			_crash_tip(closing, n, oc.mass() / mass())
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

## Phase 9g: seconds the driver has held gas or reverse without moving (wedged); the reset button
## shows only then.
var stuck_t := 0.0

func drive(throttle: float, steer_in: float, delta: float) -> void:
	stuck_t = stuck_t + delta if absf(throttle) > 0.3 and absf(speed) < 1.2 else maxf(stuck_t - delta * 2.0, 0.0)
	if collision_mask == 0:
		collision_mask = 1 | 2 | City.LAYER_KERB   # driven (also by the smoke test while PARKED)
	_skid_cool = maxf(_skid_cool - delta, 0.0)
	_crank_cool = maxf(_crank_cool - delta, 0.0)
	if dead:
		if throttle > 0.3 and _crank_cool <= 0.0 and mode == Mode.PLAYER:
			_crank_cool = 2.6
			Sfx.play3d(self, Sfx.v3("engine_crank_fail"), -3.0, 0.03, 8.0)
		throttle = minf(throttle, 0.0) if speed > 0.0 else 0.0   # engine dead: brake only
	if _start_t > 0.0:
		_start_t -= delta
		throttle = minf(throttle, 0.0)   # starter still turning
	if flipped:
		_flip_step(delta)
		return
	_thr = throttle
	var sp: Dictionary = CarModels.spec(model)   # Phase 9j: per-model top speed and pull
	var acc_k: float = [1.0, 1.0, 1.0, 0.55, 0.4][damage_level] * float(sp.get("accel", 1.0))
	var base_top: float = float(sp["top_kmh"]) / 3.6 if sp.has("top_kmh") else DEFAULT_TOP_KMH / 3.6
	var top: float = base_top * float([1.0, 1.0, 1.0, 0.7, 0.55][damage_level])
	# 10br (owner): no more jumping to 200 at a touch. The pull is per model (spec accel) and fades as the
	# car nears its top speed, so a 405 needs about ten seconds to 100 and much longer to 200, a Pride
	# struggles past 100, and only the 190 and the 75 pull hard all the way up.
	_turbo_step(throttle, sp, delta)
	if boost_t > 0.0:
		top *= TURBO_TOP
	acc_k *= PULL / ACCEL * clampf(1.0 - pow(maxf(speed, 0.0) / maxf(top, 1.0), 1.7), 0.06, 1.0)
	if boost_t > 0.0:
		acc_k *= TURBO_ACC
	if damage_level >= 3 and absf(speed) > 2.0:
		steer_in = clampf(steer_in + pull, -1.0, 1.0)   # bent suspension pulls to one side
	if damage_level >= 3:
		_hood_shake(clampf(absf(speed) / 10.0, 0.0, 1.0))
	if damage_level >= 4 and absf(speed) > 1.0:
		# bent front wheel: the steering shakes with every turn of the wheel
		steer_in = clampf(steer_in + sin(roll * 1.0) * 0.10 * clampf(absf(speed) / 8.0, 0.0, 1.0), -1.0, 1.0)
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
	if handbrake:
		speed = move_toward(speed, 0.0, HANDBRAKE_DECEL * delta)
	# Phase 10bg (owner: smoother, more predictable steering): the wheel turns at a speed-dependent rate
	# (6/s parked down to 2.6/s at top speed; back to centre at 8/s), and the lock shrinks with speed
	# (full up to 8 m/s, 55% at top speed), so a flick of the thumb at speed no longer snaps the car.
	var spd_k := clampf(absf(speed) / MAX_SPEED, 0.0, 1.0)
	var lock := lerpf(1.0, STEER_LOCK_TOP, clampf((absf(speed) - 8.0) / (MAX_SPEED - 8.0), 0.0, 1.0))
	var want_steer := clampf(steer_in, -1.0, 1.0) * lock
	var centring := absf(want_steer) < absf(steer) or signf(want_steer) * signf(steer) < 0.0
	# G1 (owner: the foreign cars steer far too little pulling away): per-model low-speed steering
	# (CarModels spec steer_low / steer_rate / steer_ramp, foreign cars only). Full boost up to 6 m/s,
	# fading to none by 16 m/s, so the 10bg speed-sensitive lock and rate still keep them calm when fast.
	var low_k := 1.0 - clampf((absf(speed) - 6.0) / 10.0, 0.0, 1.0)
	var st_low: float = lerpf(1.0, float(sp.get("steer_low", 1.0)), low_k)
	var st_rate: float = lerpf(1.0, float(sp.get("steer_rate", 1.0)), low_k)
	var st_ramp: float = float(sp.get("steer_ramp", 4.0))
	var srate: float = STEER_RETURN if centring else lerpf(STEER_RATE_LOW, STEER_RATE_HIGH, spd_k) * st_rate
	steer = move_toward(steer, want_steer, srate * delta)
	# Phase 7: no tyre squeal from steering or braking at all (owner: it still whistled on turns).
	# Only a crash knock (_knock) still plays a skid.
	# Phase 10al (owner: cars turn too little): full turn rate from 4 m/s (was 6), 2.0 -> 0.95 rad/s (was 1.6 -> 0.7)
	# 10bl (owner: the 10bg cars turned less; he wants them to turn more): 2.4 -> 1.35 rad/s (was 2.0 -> 0.95)
	var turn := steer * clampf(absf(speed) / st_ramp, 0.0, 1.0) * lerpf(2.4, 1.35, clampf(absf(speed) / MAX_SPEED, 0.0, 1.0)) * st_low
	if handbrake and absf(speed) > 5.0:
		turn *= HANDBRAKE_TURN
	# Phase 10ch: the tyres hold only so much sideways pull at speed (per model, CarModels.HANDLING);
	# in town (under ~15 m/s) the limit opens up so slow corners keep the 10bl turn rate. A cheap car
	# asked for more than its tipping pull above its tipping speed rolls over (player only).
	if not is_bike and absf(speed) > 1.0:
		var hd: Dictionary = CarModels.handling(model)
		var want_lat := absf(turn * speed)
		var lat_cap: float = float(hd["grip"]) * (1.0 + maxf(15.0 - absf(speed), 0.0) / 5.0)
		if want_lat > lat_cap:
			turn *= lat_cap / want_lat
		# Phase 10cj 4b (owner: the Iranian cars rolled over far too easily, 81% of a sweep of hard turns
		# at 60..140 km/h): the body is loaded by the pull the tyres actually give (they slide past their
		# grip) plus a small share of what the wheel asks beyond it, and the tipping pull is TIP_MARGIN
		# times the model's (a lower centre of mass), held TIP_HOLD s. Now about a fifth as often (smoke).
		var got_lat := minf(want_lat, lat_cap)
		_tip_check(got_lat + maxf(want_lat - got_lat, 0.0) * TIP_OVER, turn, hd, delta)
	# 10bg: the yaw rate itself is eased too, so the body follows the wheels without a jerk
	yaw_rate = lerpf(yaw_rate, turn * signf(speed if absf(speed) > 0.01 else 1.0), clampf(delta * YAW_EASE, 0.0, 1.0))
	# a standing car cannot keep yawing (a teleported or stopped car kept its old rate: CI 250 crash test)
	var yaw_lim := 3.0 * st_low * clampf(absf(speed) / st_ramp, 0.0, 1.0)   # G1: per-model low-speed boost
	yaw_rate = clampf(yaw_rate, -yaw_lim, yaw_lim)
	rotate_y(-yaw_rate * delta)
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

## v9.5 gate B: a motorbike leans into a turn, at most about 20 degrees (from speed and turn rate).
var is_bike := false
var pedal := false   # Phase 10: a bicycle (no engine)
var lean := 0.0
var fallen := false
var _yaw_last := 0.0

func _spin(delta: float) -> void:
	var r: float = CarModels.spec(model)["wheel_r"]
	roll -= speed / r * delta
	if not is_bike and delta > 0.0:
		_body_motion(delta)
	if is_bike and delta > 0.0:
		var yr := wrapf(global_rotation.y - _yaw_last, -PI, PI) / delta
		_yaw_last = global_rotation.y
		var want := clampf(atan(speed * yr / 9.8), -0.35, 0.35)
		if fallen:
			want = 1.35   # Phase 9a: thrown rider, the bike lies on its side
			yr = 0.0
		lean = lerpf(lean, want, clampf(delta * 6.0, 0.0, 1.0))
		var lp := visual.get_node_or_null("Lean") as Node3D
		if lp:
			lp.rotation.z = lean
	# roll_wheels sets each wheel's whole transform (the old per-node rotation on top of it
	# fought it and twisted Tara's borrowed wheels)
	CarModels.roll_wheels(visual, roll, -steer * 0.45)

## Engine sound (v9.3, pack v3): a real rev counter (800 rpm idle, five gears, a 200 rpm dip over 150 ms
## at each upshift), smoothed so the sound never jumps, and three loops mixed by a table of rpm points:
## 800 idle only; 1500 idle with a little mid; 2500 mid; 3500 mid and high; 4500 and up high. Layer
## volumes follow the table through a 300 ms crossfade. Pitch moves only in narrow bands (idle 0.90..1.15,
## mid 0.95..1.20); engine_high keeps its pitch and comes in by volume only. Each model has its own base
## pitch (CarModels.MODELS "pitch"; a taxi sounds like a Pride). Under throttle the engine is 15% louder.
## The "Engine" bus always has a 6 kHz low-pass (whistle); the 900 Hz one is for the in-car camera only.
var _eng: Array[AudioStreamPlayer3D] = []
var _thr := 0.0
# G2 (owner): turbo boost. A model marked "turbo" in CarModels (porsche930, p3008, vgt) driven by the
# player boosts when the gas is pressed twice within TURBO_TAP s: TURBO_ACC times the pull for
# TURBO_TIME s, top speed +25% (it eases back by drag afterwards), then TURBO_COOL s before the next one.
# Exhaust flames are two tiny unshaded additive cones per pipe, built on the first boost and hidden
# otherwise (no draw when idle; no light, no glow). Traffic never boosts.
const TURBO_TAP := 0.35
const TURBO_TIME := 2.0
const TURBO_COOL := 6.0
const TURBO_ACC := 5.0
const TURBO_TOP := 1.25
var boost_t := 0.0        # seconds of boost left
var boost_cool := 0.0     # seconds until the next boost may start
var boost_count := 0      # boosts started (smoke)
var _gas_was := false
var _gas_tap_t := 99.0    # seconds since the last gas press
var _flames: Node3D

func _turbo_step(throttle: float, sp: Dictionary, delta: float) -> void:
	var gas := throttle > 0.5
	_gas_tap_t += delta
	if mode != Mode.PLAYER:
		boost_t = 0.0
	if boost_t > 0.0:
		boost_t = maxf(boost_t - delta, 0.0)
		if boost_t == 0.0:
			boost_cool = TURBO_COOL
	elif boost_cool > 0.0:
		boost_cool = maxf(boost_cool - delta, 0.0)
	if gas and not _gas_was:
		if _gas_tap_t <= TURBO_TAP and boost_t == 0.0 and boost_cool == 0.0 and mode == Mode.PLAYER \
				and bool(sp.get("turbo", false)) and not dead:
			boost_t = TURBO_TIME
			boost_count += 1
			_gas_tap_t = 99.0
		else:
			_gas_tap_t = 0.0
	_gas_was = gas
	_flame_step()

func _flame_step() -> void:
	var on := boost_t > 0.0 and visual != null
	if not on:
		if _flames:
			_flames.visible = false
		return
	if _flames == null:
		_flames = _make_flames(CarModels.spec(model).get("exhaust_x", [0.35]))
		add_child(_flames)
	_flames.visible = true
	var f := 0.8 + 0.4 * absf(sin(float(Time.get_ticks_msec()) * 0.037))
	for k in _flames.get_children():
		(k as Node3D).scale = Vector3(1.0, f, 1.0)

func _make_flames(xs: Array) -> Node3D:
	var root := Node3D.new()
	root.name = "TurboFlames"
	for x in xs:
		for inner in [false, true]:
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.07 if inner else 0.11
			cm.height = 0.28 if inner else 0.55
			cm.radial_segments = 8
			cm.rings = 1
			cm.cap_top = false
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.no_depth_test = false
			m.albedo_color = Color(0.35, 0.55, 1.0) if inner else Color(1.0, 0.45, 0.1)
			cm.material = m
			var mi := MeshInstance3D.new()
			mi.mesh = cm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.rotation_degrees = Vector3(90, 0, 0)   # cone tip points backwards (+Z, the rear)
			mi.position = Vector3(float(x), 0.32, half_l + cm.height * 0.5)
			root.add_child(mi)
	root.visible = false
	return root
var rpm := 800.0
var gear := 1
var _rpm_s := 800.0
var _dip := 0.0
var _lay := [0.0, 0.0, 0.0]
var _start_t := 0.0
var _crank_cool := 0.0
var taxi := false
const GEARS := [0.0, 6.0, 11.0, 16.0, 21.0, 26.0]
const RPM_IDLE := 800.0
const RPM_MAX := 5600.0
## rpm -> [idle, mid, high] layer gain (linear)
const RPM_TABLE := [[800.0, [1.0, 0.0, 0.0]], [1500.0, [0.75, 0.30, 0.0]], [2500.0, [0.15, 1.0, 0.0]],
	[3500.0, [0.0, 0.70, 0.55]], [4500.0, [0.0, 0.25, 1.0]], [6000.0, [0.0, 0.15, 1.0]]]
const HIGH_DB := -4.0   # engine_high is the Porsche flat-six: kept lower (its 2-6 kHz whine)

static func layer_gains(r: float) -> Array:
	if r <= RPM_TABLE[0][0]:
		return (RPM_TABLE[0][1] as Array).duplicate()
	for i in range(1, RPM_TABLE.size()):
		if r <= RPM_TABLE[i][0]:
			var k: float = (r - RPM_TABLE[i - 1][0]) / (RPM_TABLE[i][0] - RPM_TABLE[i - 1][0])
			var a: Array = RPM_TABLE[i - 1][1]
			var b: Array = RPM_TABLE[i][1]
			return [lerpf(a[0], b[0], k), lerpf(a[1], b[1], k), lerpf(a[2], b[2], k)]
	return (RPM_TABLE[-1][1] as Array).duplicate()

## Target rpm for road speed `v` (m/s) and throttle `load`; also returns the gear in `gear`.
func _target_rpm(v: float, load: float) -> float:
	if v < 0.3:
		gear = 1
		return RPM_IDLE + load * 2200.0   # revving at a standstill
	var g := GEARS.size() - 1
	for i in range(1, GEARS.size()):
		if v <= GEARS[i]:
			g = i
			break
	if g > gear:
		_dip = 0.15   # upshift: short drop of 200 rpm
	gear = g
	var lo: float = GEARS[g - 1]
	var hi: float = GEARS[g]
	var k := clampf((v - lo) / maxf(hi - lo, 0.1), 0.0, 1.2)
	var base := 1200.0 if g == 1 else 2300.0
	return clampf(base + k * (4800.0 - base) + load * 250.0, RPM_IDLE, RPM_MAX)

func base_pitch() -> float:
	return float(CarModels.spec("pride" if taxi else model).get("pitch", 1.0))

## Turning the key when the player gets in: engine_start, or a failed crank if the engine is dead.
func start_engine() -> void:
	if dead:
		Sfx.play3d(self, Sfx.v3("engine_crank_fail"), -3.0, 0.03, 8.0)
		_crank_cool = 2.6
		return
	Sfx.play3d(self, Sfx.v3("engine_start"), -4.0, 0.02, 8.0, Sfx.engine_bus())
	_start_t = 0.6

func _engine_sound(delta: float = 1.0 / 60.0) -> void:
	if mode != Mode.PLAYER or dead or _start_t > 0.0 or pedal:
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
	var load := maxf(_thr, 0.0)
	var target := _target_rpm(absf(speed), load)
	# smoothed (time constant 0.15 s) and rate-limited to 5000 rpm/s, so the sound never jumps
	var nxt := lerpf(_rpm_s, target, 1.0 - exp(-delta / 0.15))
	_rpm_s = move_toward(_rpm_s, nxt, 5000.0 * delta)
	var dip := 0.0
	if _dip > 0.0:
		_dip = maxf(_dip - delta, 0.0)
		dip = 200.0 * sin(PI * (1.0 - _dip / 0.15))
	rpm = _rpm_s - dip
	var want := layer_gains(rpm)
	var bp := base_pitch()
	var loud := 1.15 if load > 0.1 else (0.8 if absf(speed) > 5.0 else 1.0)
	for i in 3:
		_lay[i] = move_toward(_lay[i], want[i], delta / 0.3)   # 300 ms crossfade
		var p := _eng[i]
		if not p.playing:
			p.play(randf() * 3.0)
		p.volume_db = linear_to_db(maxf(_lay[i] * loud, 0.0001)) - 7.0 + (HIGH_DB if i == 2 else 0.0)
	_eng[0].pitch_scale = bp * clampf(0.90 + (rpm - RPM_IDLE) / (2500.0 - RPM_IDLE) * 0.25, 0.90, 1.15)
	_eng[1].pitch_scale = bp * clampf(0.95 + (rpm - 1500.0) / (4500.0 - 1500.0) * 0.25, 0.95, 1.20)
	_eng[2].pitch_scale = bp

func _engine_stop() -> void:
	for p in _eng:
		if p.playing:
			p.stop()

## Phase 10ai (owner: better driving and crash animation): the body sits on its springs while driving.
## The nose dips under braking and lifts under throttle (about 2 degrees at most), and the body rolls
## out of a turn (about 2.5 degrees at most). The rest point of the hit spring below moves there. Traffic
## also turns its front wheels into its curves (steer from the turn rate; it used to keep them straight).
var _body_target := Vector2.ZERO
var _acc_f := 0.0          # smoothed forward acceleration (m/s2)
var _speed_last := 0.0
var _yaw_body := 0.0
const PITCH_PER_ACC := 0.0032
const ROLL_PER_LAT := 0.0045

func _body_motion(delta: float) -> void:
	var yr := wrapf(global_rotation.y - _yaw_body, -PI, PI) / delta
	_yaw_body = global_rotation.y
	if absf(yr) > 3.0:   # a teleport or a placement, not a turn
		yr = 0.0
	var a := clampf((speed - _speed_last) / delta, -14.0, 10.0)
	_speed_last = speed
	_acc_f = lerpf(_acc_f, a, clampf(delta * 5.0, 0.0, 1.0))
	var lat := clampf(absf(speed) * yr, -9.0, 9.0)
	var rk := ROLL_PER_LAT
	var lift := 0.0
	if mode == Mode.PLAYER:
		# Phase 10ch: the player's car rolls per model, and past its lift pull the inside wheels come up
		var hd: Dictionary = CarModels.handling(model)
		rk = float(hd["roll"])
		lift = maxf(absf(lat) - float(hd["lift"]), 0.0) * 0.035
	lat = clampf(absf(speed) * yr, -14.0, 14.0)
	var rl := clampf(-lat * rk - signf(lat) * lift, -0.16, 0.16)
	_body_target = Vector2(clampf(_acc_f * PITCH_PER_ACC, -0.035, 0.03), rl)
	if mode != Mode.PLAYER and absf(speed) > 0.5:
		var wb := half_l * 1.2
		steer = lerpf(steer, clampf(atan(wb * yr / absf(speed)) / 0.45, -1.0, 1.0), clampf(delta * 6.0, 0.0, 1.0))

## Phase 10ch: rolling over. Asked for more sideways pull than its tipping pull for 0.3 s above its
## tipping speed, the player's car tips onto its side (or its roof past 1.5 times that pull), slides to
## a stop, and after 3.5 s puts itself back on its wheels (or at once with the «برگرداندن ماشین» button).
var flipped := false
var no_tip := false   # the smoke steering test measures the wheel alone
var _tip_t := 0.0
var _flip_t := 0.0
var _flip_side := 1.0
var _flip_to := PI * 0.5
signal rolled_over
const TIP_MARGIN := 1.55
const TIP_OVER := 0.15
const TIP_HOLD := 0.6

## 4b: a hard side hit at speed can still roll a cheap car (the player's): struck on its flank at
## CRASH_TIP closing speed or more by something at least as heavy.
const CRASH_TIP := 16.0   # m/s, about 58 km/h
func _crash_tip(closing: float, n: Vector3, heavier: float) -> void:
	if no_tip or flipped or is_bike or mode != Mode.PLAYER or closing < CRASH_TIP or heavier < 0.9:
		return
	var hd: Dictionary = CarModels.handling(model)
	if float(hd["flip_kmh"]) <= 0.0:
		return
	var side := global_transform.basis.x.dot(n)
	if absf(side) < 0.6:
		return
	flipped = true
	_flip_t = 0.0
	_tip_t = 0.0
	_flip_side = -signf(side)
	_flip_to = PI * 0.5
	_jolt = Vector2.ZERO
	_jolt_v = Vector2.ZERO
	rolled_over.emit()

func _tip_check(lat: float, turn: float, hd: Dictionary, delta: float) -> void:
	if no_tip or mode != Mode.PLAYER or float(hd["flip_kmh"]) <= 0.0 or absf(speed) * 3.6 < float(hd["flip_kmh"]):
		_tip_t = maxf(_tip_t - delta * 2.0, 0.0)
		return
	var flip_at := float(hd["flip"]) * TIP_MARGIN
	if lat > flip_at:
		_tip_t += delta
		if _tip_t >= TIP_HOLD:
			flipped = true
			_flip_t = 0.0
			_tip_t = 0.0
			_flip_side = signf(turn) if turn != 0.0 else 1.0
			_flip_to = PI if lat > flip_at * 1.5 else PI * 0.5
			_jolt = Vector2.ZERO
			_jolt_v = Vector2.ZERO
			rolled_over.emit()
			_impact_sound(10.0)
	else:
		_tip_t = maxf(_tip_t - delta, 0.0)

func _flip_step(delta: float) -> void:
	_flip_t += delta
	speed = move_toward(speed, 0.0, 9.0 * delta)
	yaw_rate = 0.0
	steer = 0.0
	_thr = 0.0
	velocity = -global_transform.basis.z * speed
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0
	if visual:
		var a := minf(_flip_t / 0.6, 1.0)
		var ang := _flip_to * (1.0 - pow(1.0 - a, 3.0))
		visual.rotation.x = 0.0
		visual.rotation.z = ang * _flip_side
		# lifted so the body turns about its lower edge instead of sinking into the road
		visual.position.y = half_w * absf(sin(ang)) + 1.35 * clampf((ang - PI * 0.5) / (PI * 0.5), 0.0, 1.0)
	if _flip_t >= 3.5:
		reset_to_road()
		if visual:
			visual.rotation = Vector3.ZERO

## Phase 9f: the body rocks on its springs after a hit (pitch for front/rear, roll for side hits).
var _jolt := Vector2.ZERO     # x pitch, y roll (rad)
var _jolt_v := Vector2.ZERO
const JOLT_K := 90.0
const JOLT_C := 7.0

func _jolt_step(delta: float) -> void:
	if flipped:
		return
	if mode == Mode.PARKED:
		_body_target = Vector2.ZERO
	elif _body_target != Vector2.ZERO:
		# eases back to level unless _spin sets it again this frame (far traffic does not)
		_body_target *= maxf(0.0, 1.0 - delta * 4.0)
		if _body_target.length() < 0.002:
			_body_target = Vector2.ZERO
	if _jolt == Vector2.ZERO and _jolt_v == Vector2.ZERO and _body_target == Vector2.ZERO:
		return
	_jolt_v += (-JOLT_K * (_jolt - _body_target) - JOLT_C * _jolt_v) * delta
	_jolt += _jolt_v * delta
	_jolt = _jolt.clamp(Vector2(-0.12, -0.18), Vector2(0.12, 0.18))
	if _body_target == Vector2.ZERO and _jolt.length() < 0.0005 and _jolt_v.length() < 0.005:
		_jolt = Vector2.ZERO
		_jolt_v = Vector2.ZERO
	if visual:
		visual.rotation.x = _jolt.x
		visual.rotation.z = _jolt.y

## Relative mass from the footprint (a motorbike about a quarter of a saloon, a van heavier).
func mass() -> float:
	return half_l * half_w * 4.0 / 7.9 * (0.3 if is_bike else 1.0)

## Phase 10d: a two-wheeler's kickstand is down only while parked; ridden, it is folded away (hidden).
var _stand_down := true
func _update_stand() -> void:
	if not is_bike or visual == null:
		return
	var down := mode != Mode.PLAYER
	if down == _stand_down:
		return
	_stand_down = down
	for st: Node3D in visual.get_meta("stands", []):
		st.visible = down

func _physics_process_timed(delta: float) -> void:
	# Phase 10aq: a street car at rest on its springs, not knocked and with no brake lamp held, skips the
	# lamp, spring and stand work on the frames its distance tier skips anyway (the time adds up in _acc
	# as before). Near cars (every frame) never take this path.
	if mode == Mode.TRAFFIC and not flipped and knock == Vector3.ZERO and knock_spin == 0.0 \
			and _jolt == Vector2.ZERO and _jolt_v == Vector2.ZERO and _body_target == Vector2.ZERO \
			and _brake_hold == 0.0 and (_eng.is_empty() or not _eng[0].playing):
		var fev := tier_every(global_position)
		if fev > 1:
			if (_tick + 1) % fev != 0:
				_tick += 1
				_acc += delta
				crash_cool = maxf(crash_cool - delta, 0.0)
				skipped_frames += 1
				return
	_jolt_step(delta)
	_reverse_lamps()
	_update_stand()
	if mode == Mode.PLAYER:
		_engine_sound(delta)
		return
	if not _eng.is_empty() and _eng[0].playing:
		_engine_stop()
	if _knocked(delta):
		return
	# Phase 10ab: a parked car at rest (no jolt, knock, crash cool-down, brake lamp or engine sound) stops
	# its physics tick; the hundreds of parked cars near Azadi each cost a few calls per frame on the phone.
	# mode changes, shove() and take_hit() wake it.
	if mode == Mode.PARKED:
		if _jolt == Vector2.ZERO and _jolt_v == Vector2.ZERO and crash_cool == 0.0 and _brake_hold == 0.0 \
				and (_eng.is_empty() or not _eng[0].playing):
			set_physics_process(false)
		return
	if mode != Mode.TRAFFIC:
		return
	# Tiered update by distance to the camera: near every frame, then every 3rd, then every 30th (staggered)
	# frame with the skipped time added up (the car is on rails, so a bigger step is exact).
	_acc += delta
	_tick += 1
	var d2 := global_position.distance_squared_to(focus)
	# 10cj task 13: cars stay drawn to 450 m (LOD1), so the old every-30th-frame tier past 160 m showed as
	# 5-10 m hops; 160-330 m (where street traffic is recycled) now moves every 6th frame
	var every := tier_every(global_position)   # H2: also every 6th frame when out of the camera's view
	if _tick % every != 0:
		return
	var near := d2 < NEAR_M * NEAR_M
	if near != _near:
		_near = near
		_update_collision()
	_traffic(_acc, d2 < WHEEL_M * WHEEL_M)
	_acc = 0.0

## Street traffic (v9.4): along the route, kept LANE_OFF to the right of its centre line, turning
## smoothly at corners; at the end the world hands out the next route (or recycles the car).
func _follow_path(delta: float, wheels: bool) -> void:
	path_s += speed * delta
	while path_i < path.size() - 1:
		var L := path[path_i].distance_to(path[path_i + 1])
		if path_s < L:
			break
		path_s -= L
		path_i += 1
	if path_i >= path.size() - 1:
		var last := _seg_dir(path.size() - 2)
		if world and world.has_method("next_route"):
			world.next_route(self)
		if path.size() < 2:
			return
		path_i = mini(path_i, path.size() - 2)
		_prev_d = last   # 10cj task 13: the new route's first corner blends with the old route's last leg
	var a := path[path_i]
	var b := path[path_i + 1]
	var seg := a.distance_to(b)
	var d := _seg_dir(path_i)
	if d == Vector3.ZERO:
		return
	var want := LANE_OFF + (path_side[path_i] if path_i < path_side.size() else 0.0)
	_side = want if _side < 0.0 else move_toward(_side, want, SIDE_RATE * delta)
	# Phase 10cj task 13 (owner: traffic sometimes jumps): the lane offset used to follow each leg's own
	# normal, so at every corner the car jumped sideways (up to 3.7 m at a right angle) and snapped its
	# heading. Within CORNER_M of a node the direction now blends half-way into the neighbouring leg, so
	# offset and heading are continuous through the corner and into the next route.
	var dd := d
	var r := minf(CORNER_M, seg * 0.5) if corner_blend else 0.0
	if r > 0.01:
		if path_s > seg - r and path_i + 1 < path.size() - 1:
			var dn := _seg_dir(path_i + 1)
			if dn != Vector3.ZERO:
				dd = d.lerp(dn, 0.5 * smoothstep(seg - r, seg, path_s))
		elif path_s < r:
			var dp := _seg_dir(path_i - 1) if path_i > 0 else _prev_d
			if dp != Vector3.ZERO:
				dd = d.lerp(dp, 0.5 * (1.0 - smoothstep(0.0, r, path_s)))
	if dd.length() < 0.05:
		dd = d   # a U-turn: no blend
	dd = dd.normalized()
	var p := a.lerp(b, clampf(path_s / maxf(seg, 0.01), 0.0, 1.0)) + Vector3(-dd.z, 0, dd.x) * _side
	p.y = 0.0
	var goal := Basis.looking_at(dd, Vector3.UP)
	var k := clampf(delta * (2.0 + rejoin * 4.0), 0.0, 1.0)
	if rejoin < 1.0:
		rejoin = minf(rejoin + delta * 0.5, 1.0)
		speed = minf(speed, 3.0 + rejoin * cruise)
		global_transform = Transform3D(global_transform.basis.orthonormalized().slerp(goal, k), global_position.lerp(p, k))
	else:
		global_transform = Transform3D(global_transform.basis.orthonormalized().slerp(goal, clampf(delta * 5.0, 0.0, 1.0)), p)
	if wheels:
		_spin(delta)

## Task 11: the speed this car may still drive for the next traffic light on its route: INF when the
## light is green, far, already passed or the car goes through it; else what lets it stop with its front
## on the stop line at LIGHT_DECEL (0 once there). Amber: stop only when that is comfortable.
func _light_cap() -> float:
	if light_stops.is_empty() or light_n != path.size() or path_i >= light_cum.size():
		return INF
	var s := light_cum[path_i] + path_s + half_l   # the car's front, along the route
	while light_i < light_stops.size() and s > light_stops[light_i] + 1.0:
		light_i += 3
		light_go = false
	if light_i >= light_stops.size():
		return INF
	var gap := light_stops[light_i] - s
	if gap > LIGHT_LOOK:
		return INF
	var st := TrafficLights.state(int(light_stops[light_i + 1]), int(light_stops[light_i + 2]))
	if st == 0:
		light_go = false
		return INF
	if light_go:
		return INF
	if gap < 0.0 or (st == 1 and speed * speed / (2.0 * LIGHT_DECEL) > gap + 1.0):
		light_go = true   # over the line already, or amber too late to stop: go on through
		return INF
	return 0.0 if gap < 0.4 else sqrt(2.0 * LIGHT_DECEL * gap)

## Flat unit direction of path leg i (zero for a degenerate or missing leg).
func _seg_dir(i: int) -> Vector3:
	if i < 0 or i >= path.size() - 1:
		return Vector3.ZERO
	var d := path[i + 1] - path[i]
	d.y = 0.0
	return d.normalized() if d.length() > 0.01 else Vector3.ZERO

func _traffic(delta: float, wheels := true) -> void:
	var target := cruise
	# Phase 10v2 (queues): ease in behind the car ahead (stop 7 m from its centre, match its speed
	# by 22 m) instead of the old stop/go at 10 m, so held-up cars line up in a queue
	var lead: Vector3 = world.lead_ahead(self) if world and world.has_method("lead_ahead") else Vector3(-1, 0, 0)
	if lead.x >= 0.0:
		target = minf(cruise, lead.y + maxf(lead.x - QUEUE_GAP, 0.0) * 0.6) if lead.x > QUEUE_GAP else 0.0
	target = minf(target, _light_cap())
	if pull_over:
		target = 0.0
	elif target < 0.5 and lead.x >= 0.0:
		# v9: a held-up driver sometimes honks (one of three horns, attenuated with distance);
		# Phase 10v2: likelier when the player is in the way than at the back of a queue
		_honk_cool -= delta
		if _honk_cool <= 0.0:
			_honk_cool = randf_range(4.0, 12.0)
			if randf() < (0.6 if lead.z > 0.5 else 0.2) and global_position.distance_squared_to(focus) < NEAR_M * NEAR_M:
				honk()
	speed = move_toward(speed, target, (ACCEL if target > speed else (PULL_DECEL if pull_over else BRAKE)) * delta)
	if path.size() >= 2:
		_follow_path(delta, wheels)
		return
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

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _physics_process(delta: float) -> void:
	if not Profiler.on:
		_physics_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_physics_process_timed(delta)
	Profiler.add("cars", Time.get_ticks_usec() - t0)
