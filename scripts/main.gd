extends Node3D
## Sayeh-ye Tehran: first playable slice. Azadi Square, one mission.

enum Phase { TITLE, GOTO, FIND, CHASE, DONE, FAILED }

var ui: TouchUI
var player: Player
var title_cam: Camera3D
var cars: Array[Car] = []
var traffic: Array[Car] = []
var npcs: Array[Npc] = []
var suspect: Npc
var marker: Node3D
var phase := Phase.TITLE
var mission_time := 0.0
var penalty := 0.0
var title_t := 0.0
var msg_timer := 0.0
var rng := RandomNumberGenerator.new()
var near_car: Car = null
var focus_npc: Npc = null

const MARKER_ANGLE := deg_to_rad(62.0)
const MILAD_POS := Geo.MILAD
const START_POS := Geo.START

var gun_sfx: AudioStreamPlayer

func _ready() -> void:
	rng.seed = 20261218
	_environment()
	var amb := AudioStreamPlayer.new()
	amb.stream = Sfx.city()
	amb.volume_db = -14.0
	amb.autoplay = true
	add_child(amb)
	gun_sfx = AudioStreamPlayer.new()
	gun_sfx.stream = Sfx.gunshot()
	gun_sfx.volume_db = -4.0
	add_child(gun_sfx)
	City.build(self)
	var tower := Landmarks.azadi_tower()
	add_child(tower)
	var milad := Landmarks.milad_tower()
	milad.position = MILAD_POS
	milad.scale = Vector3.ONE * 2.0  # exaggerated so it reads on a phone screen
	add_child(milad)
	add_child(Landmarks.alborz_backdrop())
	ui = TouchUI.new()
	add_child(ui)
	ui.button.connect(_on_button)
	player = Player.new()
	add_child(player)
	player.setup(ui)
	player.global_position = START_POS
	player.yaw = _yaw_to(START_POS, MILAD_POS)
	_spawn_cars()
	_spawn_people()
	_make_marker()
	title_cam = Camera3D.new()
	title_cam.fov = 62.0
	title_cam.near = 1.0
	title_cam.far = 30000.0
	add_child(title_cam)
	title_cam.current = true
	ui.show_title(true)
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--shot="):
			_shots(a.substr(7))
		elif a == "--smoke":
			_smoke()

# ---------------------------------------------------------------- world setup

func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	# Golden hour over Tehran: deep blue overhead fading to peach and pink at the horizon.
	# Owner's Muse golden-hour panorama. Unrotated, its sun lands in the west (with PI it was east).
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/sky/muse_sky.jpg")
	sm.energy_multiplier = 1.0
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.sky_rotation = Vector3.ZERO
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	# Light warm haze that thickens toward the Alborz and glows around the sun
	env.fog_enabled = true
	env.fog_light_color = Color(0.93, 0.74, 0.64)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.35
	env.fog_density = 0.00006
	env.fog_sky_affect = 0.15
	env.fog_height = 250.0
	env.fog_height_density = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.12
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Low late-afternoon sun from the south-west: long soft shadows, golden light on the travertine.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-10, -90, 0)  # from the west, about 10 degrees up
	sun.light_energy = 1.7
	sun.light_color = Color(1.0, 0.80, 0.58)
	sun.shadow_enabled = true
	sun.shadow_blur = 2.5
	# Phone test (2026-12-18): 17-23 FPS. One shadow pass over 80 m instead of two splits over 160 m.
	sun.directional_shadow_max_distance = 80.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	# Cool sky fill from the opposite side so shaded facades keep their detail.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35, 90, 0)
	fill.light_energy = 0.38
	fill.light_color = Color(0.62, 0.72, 1.0)
	fill.shadow_enabled = false
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(fill)

func _spawn_cars() -> void:
	# A row of parked cars on the outer lane, south side, one of each model
	var names := ["tara", "dena", "samand", "405", "pars", "pride"]
	for i in names.size():
		var c := Car.new()
		add_child(c)
		var taxi: bool = names[i] == "samand"
		c.setup(names[i], CarModels.TAXI_YELLOW if taxi else CarModels.PAINTS[i % CarModels.PAINTS.size()], taxi)
		var a := deg_to_rad(-70.0 - i * 3.4)
		var p := Geo.ring_point(a, Geo.ROAD_W - 2.2)
		c.global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(a, Geo.ROAD_W - 2.2), Vector3.UP), p)
		cars.append(c)
		_set_range(c, 160.0)
	# Traffic in three lanes
	var models := CarModels.model_names()
	for lane in 3:
		var grow := Geo.ROAD_W * (0.17 + lane * 0.27)
		var count := 7 - lane
		for k in count:
			var c := Car.new()
			add_child(c)
			var mdl: String = models[rng.randi() % models.size()]
			var taxi := rng.randf() < 0.25 and mdl != "tara"
			c.setup(mdl, CarModels.TAXI_YELLOW if taxi else CarModels.PAINTS[rng.randi() % CarModels.PAINTS.size()], taxi)
			c.mode = Car.Mode.TRAFFIC
			c.world = self
			c.lane_grow = grow
			c.lane_angle = TAU * k / count + lane * 0.4
			c.cruise = rng.randf_range(9.0, 13.0) - lane * 1.0
			c.speed = c.cruise
			traffic.append(c)
			_set_range(c, 160.0)

func _look(rng2: RandomNumberGenerator) -> Dictionary:
	# everyday Tehran passers-by; the red hoodie is kept for the suspect and his look-alike
	# the businessman and the elder are heavier meshes, so they are rarer
	var pick := rng2.randi() % 8
	match pick:
		0: return {"model": "npc_business"}
		1: return {"model": "npc_elder"}
		2, 3: return {"model": "npc_worker"}
		4: return {"model": "npc_teen", "skin": "grey", "cap": rng2.randf() < 0.3}
		_: return {"model": "npc_teen"}

func _spawn_people() -> void:
	var walk_grow := Geo.ROAD_W + Geo.WALK_W * 0.5
	for k in 26:
		var n := Npc.new()
		add_child(n)
		var g := walk_grow + rng.randf_range(-2.5, 2.5)
		if k % 3 == 0:
			g = -38.0 + rng.randf_range(-1.0, 1.0)
		n.setup(_look(rng), g, rng.randf() * TAU, -1.0 if rng.randf() < 0.5 else 1.0, rng)
		npcs.append(n)
		_set_range(n, 80.0)
	# The suspect (red hoodie, black cap) and two look-alikes, all near the north side
	var specs := [
		{"skin": "red", "cap": true, "suspect": true, "ang": 75.0},
		{"skin": "red", "cap": false, "suspect": false, "ang": 95.0},
		{"skin": "grey", "cap": true, "suspect": false, "ang": 58.0},
	]
	for s in specs:
		var n := Npc.new()
		add_child(n)
		var look := {"model": "npc_teen", "skin": s["skin"], "cap": s["cap"]}
		n.setup(look, walk_grow + rng.randf_range(-1.5, 1.5), deg_to_rad(s["ang"]), 1.0, rng)
		n.is_suspect = s["suspect"]
		npcs.append(n)
		_set_range(n, 80.0)
		if n.is_suspect:
			suspect = n

func _make_marker() -> void:
	marker = Node3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.2
	cm.bottom_radius = 2.2
	cm.height = 24.0
	cm.radial_segments = 20
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.78, 0.2, 0.28)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.position.y = 12.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(mi)
	add_child(marker)
	marker.global_position = Geo.ring_point(MARKER_ANGLE, Geo.ROAD_W + Geo.WALK_W * 0.5)
	marker.visible = false

# ---------------------------------------------------------------- game loop

func _process(delta: float) -> void:
	if phase == Phase.TITLE:
		title_t += delta
		var a := 2.35 + title_t * 0.06
		title_cam.global_position = Vector3(cos(a) * 125.0, 24.0, -sin(a) * 125.0 * 0.95 + 0.0)
		title_cam.look_at(Vector3(0, 26, 0) + Vector3(cos(a + PI), 0, -sin(a + PI)) * 0.0, Vector3.UP)
		return
	if phase in [Phase.GOTO, Phase.FIND, Phase.CHASE]:
		mission_time += delta
	ui.timer_lbl.text = _clock(mission_time + penalty)
	if msg_timer > 0.0:
		msg_timer -= delta
		if msg_timer <= 0.0:
			ui.message.text = ""
	_update_prompts()
	match phase:
		Phase.GOTO:
			if player.global_position.distance_to(marker.global_position) < 7.0:
				phase = Phase.FIND
				marker.visible = false
				ui.objective.text = "مظنون را پیدا کن: سویشرت قرمز، کلاه کپ مشکی. نزدیکش شو و «شناسایی» را بزن."
				say("خبرچین: همین اطراف است. اشتباه نگیری؛ سویشرت قرمز و کلاه کپ مشکی.", 5.0)
		Phase.CHASE:
			if suspect.global_position.distance_to(player.global_position) > 140.0:
				phase = Phase.FAILED
				Sfx.play(self, "mission-fail", -3.0)
				say("مظنون فرار کرد. مأموریت ناموفق بود.", 99.0)
				ui.objective.text = "برای شروع دوباره «از نو» را بزن."
				ui.set_button_text("action", "از نو")
				ui.set_button_visible("action", true)

func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - from.x), -(to.z - from.z))

func _clock(t: float) -> String:
	var s := int(t)
	return "%d:%02d" % [s / 60, s % 60]

## Hide far cars and pedestrians (and their shadows) beyond `end` metres.
func _set_range(n: Node, end: float) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).visibility_range_end = end
		(n as GeometryInstance3D).visibility_range_end_margin = 10.0
	for ch in n.get_children():
		_set_range(ch, end)

func say(text: String, seconds := 3.5) -> void:
	ui.message.text = text
	msg_timer = seconds

func _update_prompts() -> void:
	ui.set_drive_mode(player.car != null)
	# car button
	near_car = null
	if player.car:
		ui.set_button_text("car", "پیاده شو")
		ui.set_button_visible("car", true)
	else:
		# parked cars and traffic alike (traffic stops for the player, GTA style)
		var best := 5.0
		for c in cars + traffic:
			var d := Vector2(c.global_position.x - player.global_position.x, c.global_position.z - player.global_position.z).length()
			if d < best:
				best = d
				near_car = c
		ui.set_button_visible("car", near_car != null)
		if near_car:
			ui.set_button_text("car", "سوار\n" + near_car.model_fa)
	# action button
	if phase == Phase.FAILED or phase == Phase.DONE:
		return
	focus_npc = null
	if player.car == null:
		var cam := player.cam
		var fwd := -cam.global_transform.basis.z
		var best_score := 1e9
		for n in npcs:
			if n.state == Npc.State.ARRESTED:
				continue
			var to := n.global_position + Vector3(0, 1.0, 0) - cam.global_position
			var d := n.global_position.distance_to(player.global_position)
			if d > 8.0:
				continue
			var cosang := fwd.dot(to.normalized())
			if cosang < 0.82:
				continue
			var score := d - cosang * 4.0
			if score < best_score:
				best_score = score
				focus_npc = n
	if phase == Phase.FIND:
		ui.set_button_text("action", "شناسایی")
		ui.set_button_visible("action", focus_npc != null)
	elif phase == Phase.CHASE:
		var close := player.car == null and suspect.global_position.distance_to(player.global_position) < 2.4
		ui.set_button_text("action", "دستگیری")
		ui.set_button_visible("action", close)
	else:
		ui.set_button_visible("action", false)

func _on_button(id: String) -> void:
	if id != "fire" and id != "horn":
		Sfx.play(self, "ui-click", -10.0)
	match id:
		"start":
			if phase == Phase.TITLE:
				_start()
		"car":
			if player.car:
				player.leave()
			elif near_car:
				player.enter(near_car)
				say("سوار " + near_car.model_fa + " شدی.", 2.0)
		"fire":
			if player.car == null:
				_fire()
		"horn":
			if player.car:
				player.car.honk()
		"cam":
			if player.car:
				player.toggle_cam()
		"action":
			_action()

func _start() -> void:
	phase = Phase.GOTO
	ui.show_title(false)
	player.cam.current = true
	title_cam.current = false
	marker.visible = true
	ui.objective.text = "گزارش رسیده: یک کیف‌قاپ در ضلع شمالی میدان آزادی. به نشانهٔ زرد برو."
	say("تو «آرش» هستی، مأمور مخفی. با لباس شخصی کار می‌کنی.", 4.5)

func _action() -> void:
	if phase == Phase.FAILED:
		get_tree().reload_current_scene()
		return
	if phase == Phase.FIND and focus_npc:
		if focus_npc.is_suspect:
			phase = Phase.CHASE
			suspect.flee(player)
			ui.objective.text = "خودش است! فرار کرد. دنبالش برو و دستگیرش کن."
			say("ایست! پلیس!", 2.0)
			for n in npcs:
				if n != suspect and n.global_position.distance_to(player.global_position) < 20.0:
					n.panic(3.0)
		else:
			penalty += 10.0
			say("اشتباه بود؛ این یک شهروند عادی است. (۱۰ ثانیه جریمه)", 3.0)
	elif phase == Phase.CHASE and suspect.global_position.distance_to(player.global_position) < 2.4 and player.car == null:
		phase = Phase.DONE
		Sfx.play(self, "mission-success", -3.0)
		suspect.arrest()
		ui.set_button_visible("action", false)
		ui.objective.text = "مأموریت انجام شد."
		say("مظنون دستگیر شد. زمان: " + _clock(mission_time + penalty) + "\nمأموریت بعدی در نسخهٔ بعد.", 99.0)

func _fire() -> void:
	player.aim()
	gun_sfx.play()
	var cam := player.cam
	var from := cam.global_position
	var dir := -cam.global_transform.basis.z
	var hit: Npc = null
	var hit_t := 70.0
	for n in npcs:
		# vertical capsule from 0.2 to 1.8 m, radius 0.35
		var base := n.global_position
		var t := (base - from).dot(dir)
		if t < 0.5 or t > hit_t:
			continue
		var p := from + dir * t
		var horiz := Vector2(p.x - base.x, p.z - base.z).length()
		if horiz < 0.4 and p.y > base.y + 0.1 and p.y < base.y + 1.9:
			hit = n
			hit_t = t
	if hit:
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * hit_t)
		q.collision_mask = 1 | 2
		if player.car:
			q.exclude = [player.car.get_rid()]
		var r := get_world_3d().direct_space_state.intersect_ray(q)
		if not r.is_empty():
			hit = null
	for n in npcs:
		if n.global_position.distance_to(player.global_position) < 25.0 and n != hit and n != suspect:
			n.panic(4.0)
	if hit == null:
		if phase == Phase.FIND and suspect.global_position.distance_to(player.global_position) < 30.0:
			phase = Phase.CHASE
			suspect.flee(player)
			ui.objective.text = "صدای تیر مظنون را ترساند و فرار کرد. دستگیرش کن."
		return
	if hit == suspect and phase == Phase.CHASE:
		suspect.stun(2.5)
		say("مظنون زمین‌گیر شد. زود دستگیرش کن!", 2.0)
	elif hit != suspect:
		phase = Phase.FAILED
		Sfx.play(self, "mission-fail", -3.0)
		hit.stun(999.0)
		say("به یک شهروند شلیک کردی. مأموریت ناموفق بود.", 99.0)
		ui.set_button_text("action", "از نو")
		ui.set_button_visible("action", true)
	else:
		say("هنوز مطمئن نیستی او مظنون است. اول شناسایی کن.", 2.5)

## Traffic asks whether something is right in front of it.
func blocked_ahead(c: Car) -> bool:
	var fwd := -c.global_transform.basis.z
	var pos := c.global_position
	var others: Array[Vector3] = [player.global_position]
	for t in traffic:
		if t != c:
			others.append(t.global_position)
	for o in others:
		var to := o - pos
		to.y = 0.0
		var d := to.length()
		if d < 10.0 and d > 0.1 and fwd.dot(to / d) > 0.85:
			return true
	return false

# ---------------------------------------------------------------- testing hooks

func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame

func _save(dir: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir.path_join(name + ".png"))
	print("SHOT ", name)

func _shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await _wait(60)
	await _save(dir, "01_title")
	_start()
	ui.message.text = ""
	player.yaw = _yaw_to(START_POS, MILAD_POS)
	player.pitch = 0.02
	await _wait(40)
	await _save(dir, "02_start")
	# Phase A shots: facing west (sun), Alborz from the north side, avenue with chenars
	player.yaw = PI * 0.5
	player.pitch = 0.06
	await _wait(20)
	await _save(dir, "12_west")
	title_cam.current = true
	ui.root.visible = false
	title_cam.fov = 65
	title_cam.global_position = Geo.ring_point(PI * 0.5, Geo.ROAD_W + 30.0) + Vector3(-8.0, 2.2, 0)
	title_cam.look_at(title_cam.global_position + Vector3(0, 0.12, -1), Vector3.UP)
	await _wait(20)
	await _save(dir, "13_alborz_north")
	var wdir := Vector3(-1, 0, 0)
	var wst := Geo.ring_point(PI, Geo.ROAD_W + 40.0)
	title_cam.global_position = wst + Vector3(0, 1.7, Geo.AVENUE_W * 0.5 + 3.0)
	title_cam.look_at(title_cam.global_position + wdir * 10.0 + Vector3(0, 0.6, -1.5), Vector3.UP)
	await _wait(20)
	await _save(dir, "14_chenar_street")
	player.cam.current = true
	title_cam.current = false
	ui.root.visible = true
	player.yaw = _yaw_to(START_POS, MILAD_POS)
	player.pitch = 0.02
	# Wide view from the south edge, looking north: tower, Milad, Alborz
	title_cam.current = true
	ui.root.visible = false
	title_cam.global_position = Vector3(-80, 2.0, 62)
	title_cam.look_at(MILAD_POS + Vector3(-250, 380, 0), Vector3.UP)
	title_cam.fov = 70
	await _wait(20)
	await _save(dir, "03_skyline")
	# Parked cars close-up
	var c0 := cars[0].global_position
	var c5 := cars[5].global_position
	var mid := (c0 + c5) * 0.5
	var out := Vector3(mid.x, 0, mid.z).normalized()
	title_cam.global_position = mid + out * 9.0 + Vector3(0, 2.6, 0) + (c5 - c0).normalized() * -6.0
	title_cam.look_at(mid + Vector3(0, 0.7, 0), Vector3.UP)
	title_cam.fov = 55
	await _wait(20)
	await _save(dir, "04_cars")
	# Tower close from below
	title_cam.global_position = Vector3(48, 2.0, 30)
	title_cam.look_at(Vector3(0, 22, 0), Vector3.UP)
	title_cam.fov = 70
	await _wait(10)
	await _save(dir, "05_tower")
	# Driving
	ui.root.visible = true
	player.cam.current = true
	player.enter(cars[3])
	for i in 90:
		cars[3].drive(1.0, 0.15, 1.0 / 60.0)
		await get_tree().physics_frame
	await _wait(10)
	await _save(dir, "06_drive")
	player.toggle_cam()
	await _wait(10)
	await _save(dir, "06b_incar")
	player.toggle_cam()
	player.leave()
	# Find phase near the suspect
	player.global_position = Geo.ring_point(deg_to_rad(80.0), Geo.ROAD_W + Geo.WALK_W * 0.5 + 3.0)
	phase = Phase.FIND
	marker.visible = false
	ui.objective.text = "مظنون را پیدا کن: سویشرت قرمز، کلاه کپ مشکی. نزدیکش شو و «شناسایی» را بزن."
	var to := suspect.global_position - player.global_position
	player.yaw = atan2(-to.x, -to.z)
	player.pitch = -0.15
	await _wait(30)
	await _save(dir, "07_find")
	# People close-ups: Arash, then the suspect and his look-alikes
	title_cam.current = true
	ui.root.visible = false
	title_cam.fov = 40
	var pp := player.global_position
	var side := Vector3(pp.x, 0, pp.z).normalized()
	title_cam.global_position = pp + side * 3.2 + Vector3(0, 1.4, 0)
	title_cam.look_at(pp + Vector3(0, 1.0, 0), Vector3.UP)
	player.aim()
	await _wait(12)
	await _save(dir, "08_arash")
	var sp := suspect.global_position
	var so := Vector3(sp.x, 0, sp.z).normalized()
	suspect.stun(30.0)
	title_cam.global_position = sp + so * 2.6 + Vector3(0, 1.5, 0)
	title_cam.look_at(sp + Vector3(0, 1.2, 0), Vector3.UP)
	await _wait(6)
	await _save(dir, "09_suspect")
	title_cam.fov = 60
	title_cam.global_position = sp + so * 10.0 + Vector3(0, 2.2, 0)
	title_cam.look_at(sp + Vector3(0, 1.0, 0), Vector3.UP)
	await _wait(6)
	await _save(dir, "10_crowd")
	# Credits screen (CC-BY attribution)
	ui.root.visible = true
	ui.show_credits(true)
	await _wait(4)
	await _save(dir, "11_credits")
	get_tree().quit()

func _smoke() -> void:
	await _wait(5)
	_start()
	assert(phase == Phase.GOTO)
	player.global_position = marker.global_position
	await _wait(3)
	if phase != Phase.FIND:
		push_error("SMOKE FAIL: marker")
		get_tree().quit(1)
		return
	player.global_position = suspect.global_position + Vector3(0, 0, 3)
	focus_npc = suspect
	_on_button("action")
	if phase != Phase.CHASE:
		push_error("SMOKE FAIL: identify")
		get_tree().quit(1)
		return
	suspect.stun(5.0)
	player.global_position = suspect.global_position + Vector3(0.5, 0, 0.5)
	await _wait(2)
	_on_button("action")
	if phase != Phase.DONE:
		push_error("SMOKE FAIL: arrest")
		get_tree().quit(1)
		return
	player.global_position = cars[0].global_position + Vector3(2, 0, 0)
	await _wait(2)
	_on_button("car")
	if player.car == null:
		push_error("SMOKE FAIL: car")
		get_tree().quit(1)
		return
	_on_button("horn")
	_on_button("cam")
	if not player.cam_inside:
		push_error("SMOKE FAIL: in-car camera")
		get_tree().quit(1)
		return
	for i in 60:
		cars[0].drive(1.0, 0.6, 1.0 / 60.0)
		await get_tree().physics_frame
	var sp := cars[0].speed
	_on_button("cam")
	_on_button("car")
	var people_ok := player.body.ok
	for n in npcs:
		people_ok = people_ok and n.body.ok
	if not people_ok or suspect.body.cap == null:
		push_error("SMOKE FAIL: rigged people did not load")
		get_tree().quit(1)
		return
	print("SMOKE OK: cars=%d traffic=%d npcs=%d speed=%.1f" % [cars.size(), traffic.size(), npcs.size(), sp])
	get_tree().quit(0)
