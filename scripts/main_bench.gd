extends "res://scripts/main.gd"
## Phase 10aq: split out of main.gd (no change in behaviour): the CPU bench (--bench, BENCH lines in CI when
## the commit message says [bench]) and the dev shots (--shot=, --shots93=). Reads and drives Main's state
## through inheritance.

## CPU benchmark (owner's phone shows the CPU is the bottleneck): average script (process) and
## physics time per frame over `frames` frames in three views, at a fixed 60 FPS so every view
## runs one physics step per frame. Headless in CI, so the numbers are CPU only and relative to
## the CI machine, never the phone. Prints "BENCH <view> script=.. physics=.." lines.
func _bench_view(label: String, frames: int) -> String:
	await _wait(30)
	# 10bw: Performance.TIME_PROCESS is the slowest frame of the last second, so wait a full second first;
	# otherwise the warm-up frame before "ready" (~1.3 s, not gameplay) leaked into foot_square's average.
	await get_tree().create_timer(1.1).timeout
	var proc := 0.0
	var phys := 0.0
	Profiler.force = true   # Phase 10aa: script time by part over the same frames
	await get_tree().process_frame
	Profiler.part_line()
	for i in frames:
		await get_tree().process_frame
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var line := "BENCH %s script=%.3f physics=%.3f ms (CPU, relative; CI machine, not the phone) active=%d pairs=%d" % [
		label, proc / frames, phys / frames, Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)]
	print(line)
	print("BENCH parts %s ms/frame: %s (CPU, relative)" % [label, Profiler.part_line()])
	Profiler.force = false
	return line

func bench() -> String:
	var old_fps := Engine.max_fps
	Engine.max_fps = 60
	if phase == Phase.TITLE:
		_start()
	var out: Array[String] = []
	# 1) on foot at the square (spawn view)
	player.global_position = START_POS
	out.append(await _bench_view("foot_square", 300))
	# 2) driving round the square in traffic (the phone's worst view: 27 FPS)
	player.global_position = cars[3].global_position + Vector3(2, 0, 0)
	player.enter(cars[3], true)
	player.bot = true
	var a0 := deg_to_rad(-60.0)
	cars[3].global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(a0, 13.0), Vector3.UP), Geo.ring_point(a0, 13.0))
	out.append(await _bench_view("drive_square", 300))
	# Phase 10aq: headless CI draws nothing (dummy renderer), so draw calls cannot be counted here; as a
	# stand-in, the visible meshes and multimeshes within 250 m of the square, and the frames street cars skipped.
	var near_mesh := 0
	var near_mm := 0
	for gi in find_children("*", "GeometryInstance3D", true, false):
		var g3 := gi as GeometryInstance3D
		if not g3.is_visible_in_tree() or g3.global_position.distance_to(START_POS) > 250.0:
			continue
		if g3 is MultiMeshInstance3D:
			near_mm += 1
		else:
			near_mesh += 1
	var de: Array = ShadowPolicy.draw_estimate(self, get_viewport().get_camera_3d().global_position, _sun_ref.directional_shadow_max_distance)
	print("BENCH draw_estimate drive_square colour=%d shadow=%d casters_total=%d casters_before_H1=%d tree_cells_casting=%d (estimate: ranges only, no frustum; headless, not the phone)" % [de[0], de[1], ShadowPolicy.count_casters(self), shadow_casters_before, ShadowPolicy.update_trees(get_viewport().get_camera_3d().global_position)])
	print("BENCH square_scene meshes=%d multimeshes=%d car_frames_skipped=%d (stand-in for draw calls; headless)" % [near_mesh, near_mm, Car.skipped_frames])
	player.bot = false
	player.leave(true)
	# 3) on foot in the park
	player.global_position = Geo.ring_point(deg_to_rad(225.0), -24.0)
	out.append(await _bench_view("foot_park", 300))
	# 4) v9.3 gate 3: streaming under stress, the focus crossing the map at 5 m a frame (~1100 km/h at 60 FPS)
	var p0 := Vector3(-2200, 0.1, -20)   # Phase 10j: map at 1:3
	player.global_position = p0
	streamer.stream_now(p0)
	var mover := func():
		for i in 330:
			player.global_position = p0 + Vector3(5.0 * i, 0, 0)
			await get_tree().process_frame
	mover.call()
	out.append(await _bench_view("stream_cross", 300))
	print("BENCH stream_cross tiles_built=%d slowest_step=%.1f ms (%s, loading included) in_frame_slowest_step=%.2f ms (%s) max_build_per_frame=%.2f ms budget=%.1f (CPU, relative)" % [
		streamer.built_total, streamer.slowest_step_ms, Streamer.STAGES[maxi(streamer.slowest_stage, 0)],
		streamer.frame_step_ms, ("models" if streamer.frame_step_stage == -2 else Streamer.STAGES[maxi(streamer.frame_step_stage, 0)]), streamer.max_frame_build_ms, Streamer.BUDGET_MS])
	print("BENCH models slowest_step=%.2f ms (state %d, %s)" % [ModelsV2.slowest[0], ModelsV2.slowest[1], ModelsV2.slowest[2]])
	player.global_position = START_POS
	Engine.max_fps = old_fps
	return "\n".join(out)

## v9.3 shots only (dev and CI): getting in from three sides, the four damage stages, the park.
func _shots93_only(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await _wait(20)
	_start()
	ui.message.text = ""
	await _shots93(dir)
	get_tree().quit()

## Park north of the square at eye height (owner's phone: 21 FPS here), with the profiler.
func _shot_park(dir: String) -> void:
	var pn := Geo.ring_point(deg_to_rad(90.0), -22.0)
	title_cam.fov = 68
	title_cam.global_position = pn + Vector3(0, 1.7, 0)
	# along the park's north arc, through the chenars (the phone's 21 FPS view)
	title_cam.look_at(pn + Geo.ring_tangent(deg_to_rad(90.0), -22.0) * 40.0 + Vector3(0, 2.5, 0), Vector3.UP)
	await _wait(10)
	await _save(dir, "26_park_north")
	await Profiler.report(self, "26_park_north", dir.path_join("profile.txt"))
	# the same spot looking out over the park toward the avenue (most of the chenars in view)
	title_cam.look_at(pn * 3.0 + Vector3(0, 4.0, 0), Vector3.UP)
	await _wait(10)
	await _save(dir, "27_park_north_out")
	await Profiler.report(self, "27_park_north_out", dir.path_join("profile.txt"), false)

func _shots93(dir: String) -> void:
	var only := OS.get_environment("SAYEH_ONLY")
	if only == "park":
		title_cam.current = true
		ui.root.visible = false
		await _shot_park(dir)
		return
	# getting in (v9.3): Arash sat on the seat edge in the open door, from the front, side and rear
	var ec := cars[1]
	player.global_position = ec.global_transform * Vector3(-(ec.half_w + 2.0), 0.0, 1.6)
	player.pitch = -0.2
	await _wait(3)
	player.enter(ec)
	await _until_step("slide", 0.0)
	player.hold = true
	title_cam.current = true
	ui.root.visible = false
	title_cam.fov = 50
	var ex := ec.global_transform
	for v in [["21_enter_front", Vector3(-2.9, 1.3, -3.9)], ["22_enter_side", Vector3(-4.6, 1.3, -0.1)], ["23_enter_rear", Vector3(-1.9, 1.4, 4.4)]]:
		title_cam.global_position = ex * (v[1] as Vector3)
		title_cam.look_at(ex * Vector3(-0.8, 0.7, -0.2), Vector3.UP)
		await _wait(8)
		await _save(dir, v[0])
		print("ENTER shot %s: step %d %s t=%.2f sit=%.2f body_y=%.2f" % [v[0], player._tr["i"], player._steps[player._tr["i"]]["k"], player._tr["t"], player.body.sit_w, player.body.position.y])
	player.hold = false
	await _until_step("slide", 0.5)
	player.hold = true
	title_cam.global_position = ex * Vector3(-3.2, 2.6, -2.2)
	title_cam.look_at(ex * Vector3(-0.5, 0.6, -0.1), Vector3.UP)
	await _wait(8)
	await _save(dir, "24_enter_slide")
	player.hold = false
	while player.busy > 0.0:
		await get_tree().physics_frame
	player.leave(true)
	if OS.get_environment("SAYEH_ONLY") == "enter":
		return
	# damage stages (v9.3): the same car, the same camera, after each stage's hits
	var dc := cars[2]
	dc.repair()
	var dx := dc.global_transform
	title_cam.fov = 48
	title_cam.global_position = dx * Vector3(-2.6, 1.5, -3.6)
	title_cam.look_at(dx * Vector3(-0.3, 0.6, -1.1), Vector3.UP)
	var plan := [[8.0, Vector3(-0.75, 0.75, -dc.half_l)], [12.5, Vector3(-0.3, 0.8, -dc.half_l)], [12.5, Vector3(0.5, 0.7, -dc.half_l)], [11.0, Vector3(-dc.half_w, 0.6, -dc.half_l + 0.7)]]
	for k in 4:
		dc.take_hit(plan[k][0], dx * (plan[k][1] as Vector3))
		print("STAGE shot %d: damage stage %d, health %.0f" % [k + 1, dc.damage_level, dc.health])
		await _wait(30)
		await _save(dir, "25_damage_stage%d" % (k + 1))
	dc.repair()
	await _shot_park(dir)
	player.cam.current = true
	title_cam.current = false
	ui.root.visible = true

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
	await Profiler.report(self, "02_start", dir.path_join("profile.txt"))
	# v8 stage 5a: minimap with the route to the marker, then the full map with a waypoint
	player.yaw = PI * 0.75
	_feed_map()
	ui.map.update_route(0.0, true)
	await _wait(20)
	await _save(dir, "17_minimap")
	await Profiler.report(self, "17_minimap", dir.path_join("profile.txt"))
	ui.map.open_full(true)
	ui.map._zoom = 0.5
	ui.map._pan = Vector2(80, 0)
	await _wait(2)
	ui.map.tap(ui.map._w2s(Geo.ring_point(0.0, Geo.ROAD_W + 300.0)))
	await _wait(10)
	await _save(dir, "18_fullmap")
	ui.map.open_full(false)
	ui.map.waypoint = Vector3.INF
	player.yaw = _yaw_to(START_POS, MILAD_POS)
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
	await Profiler.report(self, "14_chenar_street", dir.path_join("profile.txt"), false)
	# Inside the park, eye height, looking across the lawn and chenars to the tower
	var pk := Geo.ring_point(deg_to_rad(225.0), -24.0)
	title_cam.global_position = pk + Vector3(0, 1.7, 0)
	title_cam.look_at(Vector3(0, 8.0, 0), Vector3.UP)
	await _wait(20)
	await _save(dir, "15_park")
	await Profiler.report(self, "15_park", dir.path_join("profile.txt"), false)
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
	await Profiler.report(self, "04_cars", dir.path_join("profile.txt"), false)
	# Tara close-up from its side: wheels in the arches (it used to stand on huge flat discs)
	var tb := cars[0].global_transform
	title_cam.global_position = tb * Vector3(-6.5, 1.1, 0.4)
	title_cam.look_at(tb * Vector3(0, 0.6, 0), Vector3.UP)
	title_cam.fov = 45
	await _wait(10)
	await _save(dir, "04b_tara")
	# Pride from behind: the Iranian-style plate that replaced the source model's US novelty plate
	var pb := cars[5].global_transform
	title_cam.global_position = pb * Vector3(0.6, 1.2, 5.6)
	title_cam.look_at(pb * Vector3(0, 0.5, 1.6), Vector3.UP)
	title_cam.fov = 32
	await _wait(10)
	await _save(dir, "04c_pride_plate")
	# Tower close from below
	title_cam.global_position = Vector3(48, 2.0, 30)
	title_cam.look_at(Vector3(0, 22, 0), Vector3.UP)
	title_cam.fov = 70
	await _wait(10)
	await _save(dir, "05_tower")
	# Driving
	ui.root.visible = true
	player.cam.current = true
	player.enter(cars[3], true)
	for i in 90:
		cars[3].drive(1.0, 0.15, 1.0 / 60.0)
		await get_tree().physics_frame
	await _wait(10)
	await _save(dir, "06_drive")
	await Profiler.report(self, "06_drive", dir.path_join("profile.txt"))
	player.toggle_cam()
	await _wait(10)
	await _save(dir, "06b_incar")
	player.toggle_cam()
	player.leave(true)
	# Kerb: drive the 405 at the outer kerb at 35 degrees; it must stop on the road edge
	var ka := deg_to_rad(-125.0)
	var kp := Geo.ring_point(ka, Geo.ROAD_W - 7.0)
	var kn := Vector3(kp.x / pow(Geo.PARK_RX + Geo.ROAD_W - 7.0, 2), 0, kp.z / pow(Geo.PARK_RZ + Geo.ROAD_W - 7.0, 2)).normalized()
	var kt := Geo.ring_tangent(ka, Geo.ROAD_W - 7.0)
	cars[3].global_transform = Transform3D(Basis.looking_at((kt * 0.82 + kn * 0.57).normalized(), Vector3.UP), kp)
	cars[3].speed = 0.0
	for i in 150:
		cars[3].drive(1.0, 0.0, 1.0 / 60.0)
		await get_tree().physics_frame
	title_cam.current = true
	ui.root.visible = false
	var kc := cars[3].global_position
	title_cam.global_position = kc - kt * 9.0 - kn * 4.0 + Vector3(0, 4.5, 0)
	title_cam.look_at(kc + Vector3(0, 0.4, 0), Vector3.UP)
	title_cam.fov = 60
	await _wait(10)
	await _save(dir, "06c_kerb")
	# v8 damage: the same 405 after two hard hits (scratched paint, heavy smoke)
	cars[3].take_hit(13.0, cars[3].global_transform * Vector3(-0.7, 0.7, -cars[3].half_l))
	cars[3].take_hit(13.0, cars[3].global_transform * Vector3(0.8, 0.7, -cars[3].half_l + 0.4))
	var cf := cars[3].global_transform
	title_cam.global_position = cf * Vector3(-2.6, 1.6, -cars[3].half_l - 3.2)   # front-left: dents, broken lamp, smoke
	title_cam.look_at(kc + Vector3(0, 0.8, 0), Vector3.UP)
	await _wait(60)
	await _save(dir, "16_damaged")
	cars[3].repair()
	player.cam.current = true
	title_cam.current = false
	ui.root.visible = true
	# Find phase near the suspect
	player.global_position = Geo.ring_point(deg_to_rad(80.0), Geo.ROAD_W + Geo.WALK_W * 0.5 + 3.0)
	phase = Phase.FIND
	marker.visible = false
	ui.objective.text = "کیف‌قاپ را پیدا کن: سویشرت قرمز، کلاه کپ مشکی. نزدیکش شو و «شناسایی» را بزن."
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
	# v9: getting in, half way (Arash sliding into the seat), then the controls settings panel
	ui.root.visible = true
	player.cam.current = true
	title_cam.current = false
	var ec := cars[1]
	player.global_position = ec.global_transform * Vector3(-(ec.half_w + 2.2), 0.0, 0.6)
	player.yaw = ec.global_rotation.y + PI * 0.35
	player.pitch = -0.2
	await _wait(5)
	player.enter(ec)
	for i in 34:
		await get_tree().physics_frame
	await _save(dir, "19_enter")
	while player.busy > 0.0:
		await get_tree().physics_frame
	# v9.3: radio button in the car (drive mode HUD)
	_on_button("radio")
	_update_prompts()
	await _wait(8)
	await _save(dir, "28_radio")
	player.leave(true)
	await _shots93(dir)
	await _shots_map(dir)
	ui.show_settings(true)
	await _wait(6)
	await _save(dir, "20_settings")
	ui.settings_box.visible = false
	# Credits screen (CC-BY attribution)
	ui.root.visible = true
	ui.show_credits(true)
	await _wait(4)
	await _save(dir, "11_credits")
	get_tree().quit()

## v9.3 gate 3 and part C: real streets, places, the edge wall, the minimap and the full map.
func _shots_map(dir: String) -> void:
	var c := cars[2]
	_start_free()
	var m := ui.map
	# a street east of the square on the courier route, car facing along it
	var path: PackedVector3Array = m.astar.get_point_path(m.astar.get_closest_point(Vector3(400, 0, 0)), m.astar.get_closest_point(missions.points["courier_drop"]))
	var k := mini(6, path.size() - 2)
	var p0 := path[k]
	streamer.stream_now(p0)
	await _wait_bakes()
	player.global_position = c.global_position + Vector3(2, 0, 0)
	player.enter(c, true)
	c.global_transform = Transform3D(Basis.looking_at((path[k + 1] - p0).normalized(), Vector3.UP), p0)
	missions.open()
	missions.begin(0)
	ui.message.text = ""
	_feed_map()
	m.update_route(0.0, true)
	ui.show_area(streamer.road_at(p0) if streamer.road_at(p0) != "" else "خیابان آزادی")
	await _wait(40)
	await _save(dir, "30_street_minimap")
	await Profiler.report(self, "30_street_minimap", dir.path_join("profile.txt"))
	m.open_full(true)
	m._zoom = 0.32
	m._pan = Vector2(p0.x, p0.z)
	await _wait(4)
	await _save(dir, "31_fullmap_legend")
	m._zoom = 1.2
	await _wait(4)
	await _save(dir, "32_fullmap_zoom")
	m.open_full(false)
	missions.fail("")
	# places, on foot
	player.leave(true)
	var views := [["33_univ_gate", Vector3(1710, 0.1, -120), Vector3(1710, 10, -158)],
		["34_milad", Vector3(1009, 0.1, -1423), Vector3(1123, 120, -1658)],
		["35_airport", Vector3(-1080, 0.1, 289), Vector3(-1080, 9, 373)],
		["36_stadium", Vector3(-1882, 0.1, -765), Vector3(-1882, 10, -913)],
		["37_edge_wall", Vector3(-2340, 0.1, -60), Vector3(-2400, 4, -60)]]   # Phase 10j: 1:3
	for v in views:
		streamer.stream_now(v[1])
		player.global_position = v[1]
		player.yaw = _yaw_to(v[1], v[2])
		player.pitch = 0.05
		ui.message.text = ""
		await _wait(30)
		for i in 600:   # v9.5 gate B: the landmark models load in the streamer's budget
			if streamer.extra_steps.is_empty():
				break
			await get_tree().process_frame
		await _save(dir, v[0])
		if v[0] in ["33_univ_gate", "35_airport", "36_stadium"]:
			await Profiler.report(self, v[0], dir.path_join("profile.txt"), false)
	await Profiler.report(self, "34_milad", dir.path_join("profile.txt"))
	# phase 4: the chapter 1 places with the owner's pack v3 models
	for sv in [["40_story_office", "Story_office", Vector3(5, 0.1, -16)], ["41_story_depot", "Story_depot", Vector3(6, 0.1, -22)],
			["42_story_arch", "Story_arch", Vector3(6, 0.1, -24)]]:
		var prop := find_child(sv[1], true, false) as Node3D
		if prop == null:
			continue
		var eye: Vector3 = prop.global_transform * (sv[2] as Vector3)
		streamer.stream_now(eye)
		player.global_position = eye
		player.yaw = _yaw_to(eye, prop.global_transform * Vector3(0, 3, 0))
		player.pitch = 0.05
		ui.message.text = ""
		await _wait(30)
		for i in 600:
			if streamer.extra_steps.is_empty():
				break
			await get_tree().process_frame
		await _save(dir, sv[0])
		if sv[0] == "40_story_office":
			await Profiler.report(self, sv[0], dir.path_join("profile.txt"), false)
	# phase 5: the same street at night (shadow pass off)
	day_night.set_hour(23.0)
	streamer.stream_now(START_POS)
	player.global_position = START_POS
	await _wait(20)
	await _save(dir, "43_night")
	await Profiler.report(self, "43_night", dir.path_join("profile.txt"), false)
	day_night.set_hour(DayNight.START_HOUR)
	# v9.5 gate B: riding the 125 round the square (leaning into the curve), then a parked bicycle
	player.global_position = bike.global_position
	streamer.stream_now(bike.global_position)
	player.enter(bike, true)
	for i in 240:   # away from the kerb in a right-hand curve, as in the smoke test
		bike.drive(0.8 if bike.speed < 9.0 else 0.0, 0.6, 1.0 / 60.0)
		await get_tree().physics_frame
	print("BIKE speed %.1f lean %.1f deg" % [bike.speed, rad_to_deg(bike.lean)])
	await _wait(2)
	await _save(dir, "38_motorbike_ride")
	player.leave(true)
	if not bicycles.is_empty():
		var bc: Node3D = bicycles[0]
		var at := bc.global_position + bc.global_transform.basis.x * 2.6 - bc.global_transform.basis.z * 2.6 + Vector3(0, 0.1, 0)
		player.global_position = at
		player.yaw = _yaw_to(at, bc.global_position)
		player.pitch = -0.25
		await _wait(20)
		await _save(dir, "39_bicycle_parked")
	player.global_position = START_POS
	streamer.stream_now(START_POS)
