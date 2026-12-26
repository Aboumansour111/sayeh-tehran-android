extends Node3D
## Sayeh-ye Tehran: first playable slice. Azadi Square, one mission.

enum Phase { TITLE, GOTO, FIND, CHASE, DONE, FAILED, FREE }

var ui: TouchUI
var player: Player
var title_cam: Camera3D
var cars: Array[Car] = []
var traffic: Array[Car] = []
var npcs: Array[Npc] = []
var suspect: Npc
var marker: Node3D
var street_walkers: StreetWalkers   # v9.5 A5
var view_dir := Vector3.ZERO   # Phase 10aj: where the camera looks (traffic and walkers recycled ahead of it)
var recycled_behind := 0       # smoke test: street cars moved from behind the camera to ahead of it
var phase := Phase.TITLE
var mission_time := 0.0
var penalty := 0.0
var title_t := 0.0
var msg_timer := 0.0
var rng := RandomNumberGenerator.new()
var near_car: Car = null
var _enter_msg := ""   # Phase 10bf: "you got in the X", shown when the get-in ends (it showed while he still stood outside)
var focus_npc: Npc = null

const MARKER_ANGLE := deg_to_rad(62.0)
const MILAD_POS := Geo.MILAD
const START_POS := Geo.START
var bike: Car   # v9.5 gate B
var jawa: Car   # Phase 10cj step 3
var bicycles: Array = []

var gun_sfx: AudioStreamPlayer
var streamer: Streamer
var day_night: DayNight   # phase 5
var alborz_ring: Node3D   # Phase 10h
var collectibles: Collectibles
var missions: Missions
var _last_car: Car = null
var _area := ""
var _area_check := 0.0
var _free_t := -1.0   # seconds until free roam opens after the first case
var music: Music
## Phase 10x (living city, sound): three ambience layers.
## 1 bed: the far city hum (pack v1 ambient-city-loop), follows the hour (density_at), quieter at night.
## 2 street: the near street ambience (pack v3 ambient_street), follows the hour and the place
##   (Streamer.busy_at: louder by shops and squares, softer on quiet streets).
## 3 detail: a far horn now and then (pack v3 horns, 45-90 m away, -20 dB), more often when busy.
## Volumes ease toward their targets (2 dB a second); checked twice a second.
var amb: AudioStreamPlayer
var amb_bed: AudioStreamPlayer
var _amb_t := 0.0
var _amb_horn_t := 6.0
var amb_target := Vector2(-14.0, -24.0)   # street, bed (dB); smoke test
var amb_horns := 0                          # smoke test
func ambience_targets(hour: float, busy: float) -> Vector2:
	var dens := density_at(hour)
	var street := lerpf(-26.0, -12.0, clampf(dens * busy, 0.0, 1.0))
	var bed := lerpf(-32.0, -22.0, clampf((dens - 0.22) / 0.78, 0.0, 1.0))
	return Vector2(street, bed)

func _update_ambience(delta: float) -> void:
	if amb == null or amb_bed == null:
		return
	_amb_t -= delta
	if _amb_t <= 0.0:
		_amb_t = 0.5
		var hour := day_night.hour if day_night else 12.0
		var busy := streamer.busy_at(player.global_position) if streamer and player else 1.0
		amb_target = ambience_targets(hour, busy)
		_amb_horn_t -= 0.5
		if _amb_horn_t <= 0.0 and phase != Phase.TITLE and player:
			var dens := density_at(hour) * busy
			_amb_horn_t = lerpf(22.0, 7.0, clampf(dens, 0.0, 1.0)) * randf_range(0.7, 1.3)
			var ang := randf() * TAU
			var far := Node3D.new()
			add_child(far)
			far.global_position = player.global_position + Vector3(cos(ang), 0.0, sin(ang)) * randf_range(45.0, 90.0)
			var hp := Sfx.play3d(far, Sfx.variant("horn", 3), -20.0, 0.08, 18.0)
			if hp:
				hp.finished.connect(far.queue_free)
			else:
				far.queue_free()
			amb_horns += 1
	amb.volume_db = move_toward(amb.volume_db, amb_target.x, 2.0 * delta)
	amb_bed.volume_db = move_toward(amb_bed.volume_db, amb_target.y, 2.0 * delta)

## Phase 2: save when the phone sends the game to the background or closes it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if phase == Phase.FREE and OS.get_cmdline_user_args().is_empty():
			Progress.save()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and ui != null:   # A2: project.godot quit_on_go_back=false
		if ui.back_pressed() == "quit":
			if phase == Phase.FREE and OS.get_cmdline_user_args().is_empty():
				Progress.save()
			get_tree().quit()

## Godot 4.8 probes round 3 (branch godot-4.8 only): P7 draws no multimesh or particles, P8 draws only
## what the streamer builds (ground, roads, buildings), P9 draws no 3D geometry at all (sky, HUD only).
func _probe_hide(n: Node) -> void:
	match BootTrace.probe:
		"P7":
			if n is MultiMeshInstance3D or n is CPUParticles3D:
				(n as Node3D).visible = false
		"P8":
			if n is GeometryInstance3D and not (streamer != null and streamer.is_ancestor_of(n)):
				(n as Node3D).visible = false
		"P9":
			if n is Camera3D:
				(n as Camera3D).cull_mask = 0

func _ready() -> void:
	# Touch the Progress class once on the main thread before any threaded loading starts
	# (bisect: first touching it from the HUD during loading crashed on an Adreno phone).
	Progress.reset()
	if BootTrace.probe == "P5":   # Godot 4.8 probe round 2 (branch godot-4.8 only): the material steps, no game
		add_child(load("res://scripts/probe_steps.gd").new())
		return
	if BootTrace.probe in ["P7", "P8", "P9"]:   # 4.8 probes round 3: leave parts of the world out of the first frames
		get_tree().node_added.connect(_probe_hide)
	rng.seed = 20261218
	# Loading screen first: building the city takes a few seconds on a phone, then shaders are warmed up
	# behind it so the first car or walker that comes into view does not stall a frame.
	set_process(false)
	var prev_boot := BootTrace.previous()   # phase 5: what stopped the last run, for a screenshot
	# Safe mode is kept across starts until one reaches the title: each start that dies adds the step it
	# died in, so two different steps cannot take turns killing the game (run 138 did that).
	var safe := BootTrace.safe_flags()
	# phase 5f: the first start of a new build clears the flags that older builds' deaths left
	var new_build := str(safe.get("safe_build", "")) != BootTrace.SAFE_BUILD
	if new_build:
		safe = {"safe_build": BootTrace.SAFE_BUILD}
	else:
		if BootTrace.prev_last.contains(" model ") or BootTrace.prev_last.contains("tex "):
			safe["models"] = true
		if BootTrace.prev_last.contains("warm") or BootTrace.prev_last.contains("frame "):
			safe["warm"] = true
		if BootTrace.prev_last.contains("van"):
			safe["vans"] = true
	var render_line := BootTrace.render_safe(safe, BootTrace.prev_last != "" and not new_build)   # phones only
	BootTrace.save_safe(safe)
	if render_line != "":
		prev_boot += ("\n" if prev_boot != "" else "") + render_line
	if safe.get("models", false):
		ModelsV2.disabled = true
		prev_boot += "\nحالت امن: مدل‌های بزرگ بار نمی‌شوند."
	if safe.get("warm", false):
		_skip_warm = true
		BootTrace.safe_warm = true
		prev_boot += "\nحالت امن: آماده‌سازی شیدرها رد می‌شود."
	if safe.get("vans", false):
		CarModels.no_vans = true
		prev_boot += "\nحالت امن: وانت ساخته نمی‌شود."
	BootTrace.start()
	var loading := _loading_screen()
	# Phase 9c: the safe-mode/trace line is for the owner's tests only (settings: technical stats)
	var cf := ConfigFile.new()
	var stats_on := cf.load(TouchUI.SETTINGS_PATH) == OK and bool(cf.get_value("controls", "show_stats", false))
	# 10bw: shown without the stats setting too when the last start died (for a screenshot to the owner)
	if BootTrace.probe != "":   # 4.8 probes: always show the probe, engine and GPU, big, for a photo
		prev_boot = "کاوشی %s | گودو %s | %s | %s\n" % [BootTrace.probe, Engine.get_version_info().get("string", "?"),
			RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()] + prev_boot
	if prev_boot != "" and (stats_on or BootTrace.probe != "" or BootTrace.prev_last != ""):
		var pl := Label.new()
		pl.text = prev_boot
		pl.add_theme_font_override("font", load("res://fonts/Vazirmatn-Bold.ttf"))
		pl.add_theme_font_size_override("font_size", 22 if BootTrace.probe != "" else 14)
		pl.position = Vector2(16, 16)
		pl.size = Vector2(1240, 230 if BootTrace.driver_report != "" else 600)
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		loading.add_child(pl)
	if BootTrace.driver_report != "":
		var report_scroll := ScrollContainer.new()
		report_scroll.name = "DriverErrorScroll"
		report_scroll.position = Vector2(16, 255)
		report_scroll.size = Vector2(1248, 350)
		report_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		report_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		var report_label := Label.new()
		report_label.text = BootTrace.driver_report
		report_label.add_theme_font_override("font", load("res://fonts/Vazirmatn-Bold.ttf"))
		report_label.add_theme_font_size_override("font_size", 12)
		report_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var report_height := 0
		for report_line in BootTrace.driver_report.split("\n"):
			report_height += maxi(1, ceili(float(report_line.length()) / 145.0))
		report_label.custom_minimum_size = Vector2(1210, maxf(350.0, float(report_height * 19)))
		report_label.size = report_label.custom_minimum_size
		report_scroll.add_child(report_label)
		loading.add_child(report_scroll)
	BootTrace.mark("main scene, loading screen built")
	await get_tree().process_frame
	await get_tree().process_frame
	BootTrace.mark("loading screen drawn")   # 10bw: the first 2D frames got through the GPU driver
	_render_scale()
	BootTrace.mark("render scale")
	_environment()
	BootTrace.mark("environment")
	Sfx.buses()
	music = Music.new()
	add_child(music)
	music.play("calm")   # Phase 9a: music from the loading screen on (owner: silent loading)
	amb = AudioStreamPlayer.new()
	amb.bus = "SFX"
	amb.stream = Sfx.city()
	amb.volume_db = -14.0
	amb.autoplay = true
	add_child(amb)
	# Phase 10x: three-layer ambience (bed, street, far horns); see _update_ambience
	amb_bed = AudioStreamPlayer.new()
	amb_bed.bus = "SFX"
	amb_bed.stream = Sfx.file("ambient-city-loop", true)
	amb_bed.volume_db = -24.0
	amb_bed.autoplay = true
	add_child(amb_bed)
	BootTrace.mark("audio")
	await _load_step(0.12)
	gun_sfx = AudioStreamPlayer.new()
	gun_sfx.bus = "SFX"
	gun_sfx.stream = Sfx.gunshot()
	gun_sfx.volume_db = -4.0
	add_child(gun_sfx)
	City.build(self)
	_median_barriers()
	BootTrace.mark("city")
	await _load_step(0.3)
	var tower := Landmarks.azadi_tower()
	add_child(tower)
	var milad := Landmarks.milad_tower()
	milad.position = MILAD_POS
	add_child(milad)   # v9.3: real height at its real (1:5) place; no longer scaled up
	BootTrace.mark("landmarks")
	var mb := StaticBody3D.new()
	var mcs := CollisionShape3D.new()
	var mcy := CylinderShape3D.new()
	mcy.radius = 16.0
	mcy.height = 60.0
	mcs.shape = mcy
	mcs.position = Vector3(0, 30.0, 0)
	mb.add_child(mcs)
	milad.add_child(mb)
	TrafficLights.load_data()   # task 11: before the first tile parse (its signal poles join the kit props)
	streamer = Streamer.new()
	add_child(streamer)
	lights = TrafficLights.new()
	lights.name = "TrafficLights"
	lights.streamer = streamer
	add_child(lights)
	Places.build(self, streamer.index)
	BootTrace.mark("places")
	# H1: small structures stop casting the sun's shadow; ring trees cast only near the camera
	shadow_casters_before = ShadowPolicy.count_casters(self)
	ShadowPolicy.apply(self)
	shadow_casters_after = ShadowPolicy.count_casters(self)
	get_tree().node_added.connect(func(n: Node) -> void: ShadowPolicy.note_added(n))   # models placed later
	ShadowPolicy.register_trees(self)
	ShadowPolicy.update_trees(START_POS)
	await _load_step(0.42)
	_park_bicycles()   # v9.5 gate B; Phase 10: rideable
	BootTrace.mark("bicycles")
	var alborz := Landmarks.alborz_backdrop()
	add_child(alborz)
	alborz_ring = alborz
	if day_night:
		day_night.backdrop = (alborz.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D
		day_night._apply()
	ui = TouchUI.new()
	add_child(ui)
	ui.button.connect(_on_button)
	ui.quality_changed.connect(apply_quality)
	ui.garage_rows = garage_rows   # C2
	if ui.gfx_quality != 0:
		apply_quality(ui.gfx_quality)
	elif OS.has_feature("mobile"):
		_auto_tier = detect_tier(RenderingServer.get_video_adapter_name())   # Phase 10ae (roadmap 2-4)
		apply_quality(0)
	player = Player.new()
	add_child(player)
	player.setup(ui)
	player.thrown.connect(func(): say("محکم خوردی و از موتور پرت شدی!", 2.5))
	BootTrace.mark("ui and player")
	await _load_step(0.52)
	BootTrace.mark("first 3D frame drawn")   # 10bz: the phone crashes of builds 274 and 276 came in this frame
	player.global_position = START_POS
	player.yaw = _yaw_to(START_POS, MILAD_POS)
	_spawn_cars()
	for bc: Car in bicycles:
		cars.append(bc)
	BootTrace.mark("cars")
	_spawn_street_traffic()
	_spawn_special_traffic()   # Phase 10cj step 2
	BootTrace.mark("traffic")
	await _load_step(0.62)
	_spawn_people()
	BootTrace.mark("people")
	street_walkers = StreetWalkers.new()
	add_child(street_walkers)
	street_walkers.setup(streamer, _look)
	BootTrace.mark("walkers")
	_make_marker()
	_make_garage()
	ui.map.streamer = streamer
	missions = Missions.new()
	add_child(missions)
	missions.setup(self, streamer.index)
	BootTrace.mark("missions")
	await _load_step(0.72)
	collectibles = Collectibles.new()   # phase 5: the hidden marks
	add_child(collectibles)
	collectibles.setup(self, ui.map.astar)
	_park_vans()
	BootTrace.mark("marks")
	streamer.stream_now(START_POS)
	BootTrace.mark("stream")
	BootTrace.mark("buildings warmed %d" % Buildings.warm())
	await _load_step(0.85)
	title_cam = Camera3D.new()
	title_cam.fov = 62.0
	title_cam.cull_mask &= ~Streamer.MAP_LAYER
	title_cam.near = 1.0
	title_cam.far = 30000.0
	add_child(title_cam)
	title_cam.current = true
	ui.show_title(true)
	music.play("calm")
	BootTrace.mark("warm up")
	# phase 5f: the first frames with the 3D view on are traced when the GPU has drawn them, so the next
	# trace tells a crash while drawing ("warm car X" with no "frame" after it) from one between frames
	var drawn := [0]
	var on_drawn := func():
		drawn[0] += 1
		if drawn[0] <= 40:
			BootTrace.mark("frame %d drawn" % drawn[0])
	RenderingServer.frame_post_draw.connect(on_drawn)
	await _warm_up()
	RenderingServer.frame_post_draw.disconnect(on_drawn)
	BootTrace.mark("ready")
	await _load_step(1.0)
	loading.queue_free()
	set_process(true)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():   # phase 5: tests and shots keep the golden hour unless they set the time
		day_night.paused = true
		day_night.set_hour(DayNight.START_HOUR)
	for a in args:
		if a.begins_with("--shot="):
			_shots(a.substr(7))
		elif a.begins_with("--shots93="):
			_shots93_only(a.substr(10))
		elif a == "--smoke":
			_smoke()
		elif a == "--bench":
			await bench()
			get_tree().quit(0)

# ---------------------------------------------------------------- world setup

func _loading_screen() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.06, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	# Phase 9c: key art of a west Tehran street at dusk (first thing a judge sees), a dark band at the
	# bottom for the title, a real progress bar driven by the build steps and a rotating tip.
	var tex := load("res://assets/ui/loading.jpg") as Texture2D
	if tex:
		var art := TextureRect.new()
		art.texture = tex
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.add_child(art)
	var band := ColorRect.new()
	band.color = Color(0, 0, 0, 0.55)
	band.anchor_left = 0; band.anchor_right = 1; band.anchor_top = 0.70; band.anchor_bottom = 1
	layer.add_child(band)
	var font := load("res://fonts/Vazirmatn-Bold.ttf")
	var l := Label.new()
	l.text = "سایه‌های تهران"
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", 54)
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.anchor_left = 0; l.anchor_right = 1; l.anchor_top = 0.71; l.anchor_bottom = 0.71
	l.offset_bottom = 80
	layer.add_child(l)
	var tip := Label.new()
	tip.name = "Tip"
	tip.text = LOAD_TIPS[randi() % LOAD_TIPS.size()]
	tip.add_theme_font_override("font", font)
	tip.add_theme_font_size_override("font_size", 22)
	tip.modulate = Color(1, 1, 1, 0.85)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.anchor_left = 0.1; tip.anchor_right = 0.9; tip.anchor_top = 0.83; tip.anchor_bottom = 0.83
	tip.offset_bottom = 40
	layer.add_child(tip)
	var bar_bg := ColorRect.new()
	bar_bg.color = Color(1, 1, 1, 0.18)
	bar_bg.anchor_left = 0.3; bar_bg.anchor_right = 0.7; bar_bg.anchor_top = 0.92; bar_bg.anchor_bottom = 0.92
	bar_bg.offset_bottom = 8
	layer.add_child(bar_bg)
	var bar := ColorRect.new()
	bar.name = "Bar"
	bar.color = Color(0.98, 0.72, 0.30)
	bar.anchor_left = 0; bar.anchor_right = 0.02; bar.anchor_top = 0; bar.anchor_bottom = 1
	bar_bg.add_child(bar)
	_load_bar = bar
	add_child(layer)
	return layer

const LOAD_TIPS := [
	"کنار هر ماشین یا موتور، دکمهٔ «سوار» ظاهر می‌شود.",
	"نقشهٔ گوشهٔ صفحه را لمس کن تا کل شهر را ببینی.",
	"تعمیرگاه‌ها با نشان آچار روی نقشه‌اند.",
	"با رادیو ایستگاه موسیقی رانندگی را عوض کن.",
	"تصادف محکم با موتور، سوار را زمین می‌زند؛ آرام برو!",
]
var _load_bar: ColorRect

## Phase 9c: moves the loading bar to `f` (0..1) and lets one frame draw it.
func _load_step(f: float) -> void:
	if _load_bar and is_instance_valid(_load_bar):
		_load_bar.anchor_right = clampf(f, 0.02, 1.0)
	await get_tree().process_frame

## Phones: draw the 3D world at about 720 lines and upscale it; the HUD stays at full resolution.
## The owner's phone (2652x1220 screen) shaded 2.9x more pixels than that per frame.
## v9.5 A2: the 3D view is never drawn below 0.60 of the screen (the owner's phone looked blurred at 0.5).
const MIN_SCALE := 0.60
var _base_scale := 1.0
var _dyn := 1.0
var _dyn_t := 0.0
var _dyn_acc := 0.0
var _dyn_n := 0

func _render_scale() -> void:
	if not OS.has_feature("mobile") or BootTrace.render_is_off("scale"):
		return
	var h := float(DisplayServer.window_get_size().y)
	if h > 0.0:
		_base_scale = clampf(720.0 / h, MIN_SCALE, 1.0)
		get_viewport().scaling_3d_scale = _base_scale

## v9.3 dynamic resolution (phones only): once a second, if frames took longer than 1/30 s on average
## the 3D view renders 5% smaller (down to 0.8 of its size), and back up when they are under 1/40 s.
func _dynamic_scale(delta: float) -> void:
	if not OS.has_feature("mobile") or BootTrace.render_is_off("scale"):
		return
	_dyn_acc += delta
	_dyn_n += 1
	_dyn_t += delta
	if _dyn_t < 1.0:
		return
	var avg := _dyn_acc / maxf(_dyn_n, 1)
	_dyn_t = 0.0
	_dyn_acc = 0.0
	_dyn_n = 0
	if avg > 1.0 / 30.0:
		_dyn = maxf(_dyn - 0.05, 0.8)
	elif avg < 1.0 / 40.0:
		_dyn = minf(_dyn + 0.05, 1.0)
	get_viewport().scaling_3d_scale = tier_render_scale(_base_scale * _dyn, _tier)
	_auto_fallback(avg)

## Phase 10o (lag fallbacks): graphics level 0 = automatic, 1 = low, 2 = medium, 3 = high (from the settings).
## high: sun shadows over 80 m and MSAA 2x; medium: shadows over 50 m, no MSAA; low: no sun shadows, no MSAA.
## Automatic starts at high; on a phone, when the dynamic scale is already at its floor and frames still take
## longer than 1/30 s for 5 seconds in a row, it drops one level (never below low, never back up by itself).
var _quality := 0
var _auto_tier := 3
var _slow_s := 0
var _sun_ref: DirectionalLight3D
var shadow_casters_before := 0   # H1: casters before ShadowPolicy (smoke and bench print it)
var shadow_casters_after := 0
var _tree_shadow_t := 0.0

## Phase 10ae (roadmap 2-4): the automatic level's first guess from the phone's GPU name; the
## automatic drop (Phase 10o) still lowers it when frames stay slow. Adreno 7xx and 650+ start at high,
## other Adreno 6xx and Mali-G7x / G6xx / Immortalis at medium, older or unknown GPUs at medium too
## except clearly old ones (Adreno 5xx and below, Mali-T, Mali-G5x and below, PowerVR) at low.
static func detect_tier(gpu: String) -> int:
	var g := gpu.to_lower()
	var rx := RegEx.new()
	rx.compile("adreno[^0-9]*([0-9]{3})")
	var m := rx.search(g)
	if m:
		var n := int(m.get_string(1))
		return 3 if n >= 650 else (2 if n >= 600 else 1)
	if g.contains("immortalis"):
		return 2
	rx.compile("mali-g([0-9]+)")
	m = rx.search(g)
	if m:
		var k := int(m.get_string(1))
		return 2 if k >= 60 or (k >= 6 and k < 10) else 1   # G6x/G7x/G610/G710/G720... vs G51/G52/G57
	if g.contains("mali-t") or g.contains("powervr"):
		return 1
	return 2

func apply_quality(q: int) -> void:
	_quality = clampi(q, 0, 3)
	_apply_tier(_auto_tier if _quality == 0 else _quality)

## D2: the graphics levels in one table (index 1 low, 2 medium, 3 high; 0 is unused). "mult" is the old
## multiplier on the phone's base render scale and "cap" the most the 3D scale may be at that level
## (AUDIT_FA.md, Android: economy 0.6, mid-range 0.75), so no level renders more pixels than before;
## "shadow_px" is the sun's shadow map size (high keeps the project's 2048). The high level is unchanged.
## H1 (owner, draw 218 at Azadi on high): the high level's sun shadow reaches 60 m (was 80), one split.
## D2 fix (owner, phone at Azadi: high 45 FPS, low 30): low had a 30 FPS cap and medium a 45 cap (Phase 10y
## "steadier frames"), so low could never pass 30. Every level now has the same cap as high (60, the
## screen's own rate); the lower levels only do less work.
const QUALITY_LEVELS := [
	{},
	{"mult": 0.8, "cap": 0.6, "shadows": false, "shadow_px": 512, "shadow_m": 50.0, "msaa": false, "lod": 4.0, "range": 0.7, "fps": 60, "low_density": true},
	{"mult": 0.9, "cap": 0.75, "shadows": true, "shadow_px": 1024, "shadow_m": 50.0, "msaa": false, "lod": 2.0, "range": 0.85, "fps": 60, "low_density": false},
	{"mult": 1.0, "cap": 1.0, "shadows": true, "shadow_px": 2048, "shadow_m": 60.0, "msaa": true, "lod": 1.0, "range": 1.0, "fps": 60, "low_density": false},
]
var _tier := 3

static func tier_render_scale(base_dyn: float, t: int) -> float:
	var q: Dictionary = QUALITY_LEVELS[clampi(t, 1, 3)]
	return maxf(minf(base_dyn * float(q["mult"]), float(q["cap"])), MIN_SCALE)

func _apply_tier(t: int) -> void:
	t = clampi(t, 1, 3)
	_tier = t
	var q: Dictionary = QUALITY_LEVELS[t]
	if _sun_ref:
		_sun_ref.directional_shadow_max_distance = float(q["shadow_m"])
	RenderingServer.directional_shadow_atlas_set_size(int(q["shadow_px"]), true)
	if day_night:
		day_night.shadows_allowed = bool(q["shadows"])
		day_night._apply()
	# Phase 10p: the low level also halves the street traffic and the sidewalk walkers
	_low_density = bool(q["low_density"])
	_apply_density()
	# Phase 10r: the levels also change the 3D render scale (phones) and how early meshes drop to LODs
	_tier_scale = float(q["mult"])
	get_viewport().mesh_lod_threshold = float(q["lod"])
	if OS.has_feature("mobile") and not BootTrace.render_is_off("scale"):
		get_viewport().scaling_3d_scale = tier_render_scale(_base_scale * _dyn, _tier)
	get_viewport().msaa_3d = Viewport.MSAA_2X if bool(q["msaa"]) else Viewport.MSAA_DISABLED
	# Phase 10y: draw distance of streamed buildings, trees and props, and a frame cap (headless keeps its pace)
	if streamer:
		streamer.set_range_scale(float(q["range"]))
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = int(q["fps"])
	print("QUALITY level %d (setting %d)" % [t, _quality])

## Phase 10p (living city, step 2): how busy the streets are by the hour. Phase 10cj task 10 (owner: busier
## by day, quieter at night): a bigger pool (STREET_CARS 32 -> 40, walkers 36 -> 44) and a steeper curve:
## rush hours (7-10, 17-20) full, the day 90%, early evening 75%, late evening (22-24) 50%, dawn (5-6)
## 40%, the night (0-5) 22%. Times the graphics level's own cap; the low level keeps its old pools.
var _low_density := false
var _tier_scale := 1.0
static func density_at(h: float) -> float:
	h = fposmod(h, 24.0)
	if (h >= 7.0 and h < 10.0) or (h >= 17.0 and h < 20.0):
		return 1.0
	if h >= 6.0 and h < 17.0:
		return 0.9
	if h >= 20.0 and h < 22.0:
		return 0.75
	if h >= 22.0:
		return 0.5
	if h >= 5.0:
		return 0.4
	return 0.22

func _apply_density() -> void:
	var f := density_at(day_night.hour) if day_night else 1.0
	street_active = int(round((STREET_CARS_LOW if _low_density else STREET_CARS) * f))
	if street_walkers:
		street_walkers.active = int(round((StreetWalkers.COUNT_LOW if _low_density else StreetWalkers.COUNT) * f))

func _auto_fallback(avg: float) -> void:
	if _quality != 0:
		_slow_s = 0
		return
	if _dyn <= 0.801 and avg > 1.0 / 30.0:
		_slow_s += 1
	else:
		_slow_s = 0
	if _slow_s >= 5 and _auto_tier > 1:
		_auto_tier -= 1
		_slow_s = 0
		_dyn = 1.0
		_apply_tier(_auto_tier)

## Compile every car, walker and finish shader once while the loading screen covers the view:
## one of each car model and person, 6 m in front of the camera, colour and shadow pass, 3 frames.
var _skip_warm := false
func _warm_up() -> void:
	# v9.3: each model's body read once for dents (a first hit used to stall ~6-17 ms reading it)
	for c: Car in cars + traffic:
		var bm := c.visual.get_node_or_null("Body") as MeshInstance3D
		if bm and bm.mesh is ArrayMesh:
			CarDamage.prewarm(bm.mesh as ArrayMesh)
	BootTrace.mark("warm up: car bodies read")
	var cam := get_viewport().get_camera_3d()
	# Headless (CI smoke test) has no renderer: nothing to compile, and frame_post_draw never fires.
	if cam == null or DisplayServer.get_name() == "headless" or _skip_warm:
		return
	# Phone crash (run 136 trace stopped right after "car bodies read"): each item is traced and drawn
	# for a frame on its own, so the next trace names the model or material that kills the driver.
	var hold := Node3D.new()
	add_child(hold)
	var x := -6.0
	hold.global_transform = cam.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, -1.0, -12.0))
	var warm_cars: Array = CarModels.model_names() + CarModels.premium_names()
	for sm: String in CarModels.TRAFFIC_RULES:   # Phase 10cj: the special street cars
		warm_cars.append(sm)
	for sm: String in CarModels.extra_names():   # test build: the parked showcase row too
		if SHOWCASE and not warm_cars.has(sm):
			warm_cars.append(sm)
	if not CarModels.no_vans:
		if not warm_cars.has(CarModels.VAN):
			warm_cars.append(CarModels.VAN)
	for m in warm_cars:
		BootTrace.mark("warm car " + m)
		var c := CarModels.build(m, CarModels.PAINTS[1], m == "samand")
		hold.add_child(c)
		c.position = Vector3(x, 0, 0)
		x += 2.5
		# Phase 10al: read every model's body for dents here (build 222: a 222 ms hitch on the first crash
		# in a car model that was not on the streets at start)
		var wbm := c.get_node_or_null("Body") as MeshInstance3D
		if wbm and wbm.mesh is ArrayMesh:
			CarDamage.prewarm(wbm.mesh as ArrayMesh)
		# Phase 10cj 4b: the damaged-paint shader drawn on this very body once, so the first hit in
		# this model compiles nothing (the crash lag on the phone, build 297)
		if wbm:
			for si in wbm.get_surface_override_material_count():
				var pm := wbm.get_surface_override_material(si)
				if pm is BaseMaterial3D and pm.has_meta("paint"):
					wbm.set_surface_override_material(si, Car._paint_mat_for(pm as BaseMaterial3D))
		await get_tree().process_frame
	for pm in Person.MODELS + [Person.PLAYER_MODEL]:
		BootTrace.mark("warm person " + str(pm))
		var p := Person.new()
		hold.add_child(p)
		p.build({"model": pm})
		p.position = Vector3(x, 0, 0)
		x += 1.0
		await get_tree().process_frame
	BootTrace.mark("warm damage shaders")
	# v9.3 damage materials (paint shader, cracked glass, broken lamp) compiled behind the loading screen
	var paint_sm := ShaderMaterial.new()
	paint_sm.shader = load("res://shaders/car_paint.gdshader")
	for wm: Material in [CarDamage.cracked_glass_mat(), CarDamage.broken_lamp_mat(), paint_sm]:
		var q := MeshInstance3D.new()
		q.mesh = BoxMesh.new()
		q.material_override = wm
		q.position = Vector3(x, 0.5, 0)
		x += 1.0
		hold.add_child(q)
	hold.global_transform = cam.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, -1.0, -12.0))
	for i in 4:
		await get_tree().process_frame
	hold.queue_free()

## E1 (graphics stage): distance haze and a mild grade for the golden hour, values only on passes that
## were already on at every level (fog, adjustments, ACES): no new pass, no glow (owner rule), same cost.
## Phase 10ao values were fog 0.00008, scatter 0.5, saturation 1.0.
const GRADE := {"fog_density": 0.00012, "fog_sun_scatter": 0.6, "saturation": 1.03, "contrast": 1.06, "exposure": 0.95, "white": 6.0}
var env_ref: Environment

func _environment() -> void:
	var env := Environment.new()
	env_ref = env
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
	# Light addendum: ACES with balanced exposure so the white travertine and facades do not burn out.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = GRADE["exposure"]   # 1.05 left ACES ~12% brighter than Filmic and paled the sidewalks and white cars
	env.tonemap_white = GRADE["white"]
	env.glow_enabled = false   # owner rule: no glow
	# Light warm haze that thickens toward the Alborz and glows around the sun
	env.fog_enabled = true
	# Phase 10ao (owner's pack images): warmer, more orange haze toward the sun and a little more of it
	# in the distance (same fog pass, only values: nothing new for the GL Compatibility renderer)
	env.fog_light_color = Color(0.92, 0.72, 0.58)   # was 0.86, 0.74, 0.67 (the panorama's horizon row)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = GRADE["fog_sun_scatter"]
	env.fog_density = GRADE["fog_density"]   # E1: a little more haze in the distance (softens the far streaming edge)
	env.fog_sky_affect = 0.15
	env.fog_height = 250.0
	env.fog_height_density = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = GRADE["contrast"]   # 10ao: a little deeper shade under the low sun (was 1.03)
	env.adjustment_saturation = GRADE["saturation"]   # E1: 1.03; 10ao: 0.95 -> 1.0 for the sunset colours; still under the old 1.12 the owner found too strong
	# Phase 5e render safe mode (phones only, see BootTrace.RENDER_KEYS)
	if BootTrace.render_is_off("adjust"):
		env.adjustment_enabled = false
	if BootTrace.render_is_off("fog"):
		env.fog_enabled = false
	if BootTrace.render_is_off("msaa"):   # 10bw
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	if BootTrace.render_is_off("sky"):
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.72, 0.68, 0.68)   # about the panorama's average
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	# 10bz: "skybg" (phones): no sky in the renderer at all (no sky pass, no radiance filtering, the
	# GLES copy/cubemap shaders the 4.8 driver failed to link); the panorama is drawn on a plain unshaded
	# dome instead, so the picture stays close to the sky. DayNight tints it in place of the sky energy.
	if BootTrace.render_is_off("skybg"):
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.55, 0.52, 0.60)
		env.sky = null
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.72, 0.68, 0.68)
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		var dome := MeshInstance3D.new()
		dome.name = "SkyDome"
		var sph := SphereMesh.new()
		sph.radius = 24000.0
		sph.height = 48000.0
		sph.radial_segments = 32
		sph.rings = 16
		dome.mesh = sph
		var dm := StandardMaterial3D.new()
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.cull_mode = BaseMaterial3D.CULL_FRONT
		dm.disable_fog = true
		dm.albedo_texture = sm.panorama
		dm.uv1_scale = Vector3(-1, 1, 1)   # seen from inside: not mirrored
		dome.material_override = dm
		dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dome.extra_cull_margin = 16384.0
		add_child(dome)
		DayNight.dome_mat = dm
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Low late-afternoon sun from the south-west: long soft shadows, golden light on the travertine.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-10, -90, 0)  # from the west, about 10 degrees up
	sun.light_energy = 1.6
	sun.light_color = Color(1.0, 0.75, 0.50)   # 10ao: more orange (was 1.0, 0.80, 0.58); DayNight warms it further toward sunset
	sun.shadow_enabled = not BootTrace.render_is_off("shadow")   # 10bz: phone render test key
	sun.shadow_blur = 3.0
	# Phone test (2026-12-18): 17-23 FPS. One shadow pass over 80 m instead of two splits over 160 m.
	sun.directional_shadow_max_distance = ShadowPolicy.SUN_SHADOW_M_HIGH   # H1: 60 m (was 80)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	_sun_ref = sun
	# Cool sky fill from the opposite side so shaded facades keep their detail.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35, 90, 0)
	fill.light_energy = 0.40
	fill.light_color = Color(0.58, 0.64, 1.0)   # 10ao: cool violet-blue shade against the orange sun
	fill.shadow_enabled = false
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(fill)
	day_night = DayNight.new(env, sm, sun, fill)   # phase 5
	add_child(day_night)

func _spawn_cars() -> void:
	# A row of parked cars on the outer lane, south side, one of each model
	var names := ["tara", "dena", "samand", "405", "pars", "pride"] + CarModels.premium_names() + CarModels.NEW_CARS   # Phase 9j, 10f
	for i in names.size():
		var c := Car.new()
		add_child(c)
		var taxi: bool = names[i] == "samand"
		c.setup(names[i], CarModels.TAXI_YELLOW if taxi else CarModels.PAINTS[i % CarModels.PAINTS.size()], taxi)
		var a := deg_to_rad(-70.0 - i * 3.4)
		var p := Geo.ring_point(a, Geo.ROAD_W - 2.2)
		c.global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(a, Geo.ROAD_W - 2.2), Vector3.UP), p)
		c.world = self
		c.damaged.connect(_on_damaged.bind(c))
		cars.append(c)
		_set_range(c, CAR_VIEW_M)
	# v9.5 gate B: a 125 motorbike parked at the end of the row
	var bk := Car.new()
	add_child(bk)
	bk.setup("motorbike_125", Color.WHITE)
	var ba := deg_to_rad(-70.0 - names.size() * 3.4)
	bk.global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(ba, Geo.ROAD_W - 2.2), Vector3.UP), Geo.ring_point(ba, Geo.ROAD_W - 2.2))
	bk.world = self
	bk.damaged.connect(_on_damaged.bind(bk))
	cars.append(bk)
	bike = bk
	_add_delivery_box(bk)
	# Phase 10cj step 3: the JAWA parked one place further along the row, ridden the same way
	var jw := Car.new()
	add_child(jw)
	jw.setup("bike_jawa", Color.WHITE)
	var ja := deg_to_rad(-70.0 - (names.size() + 1) * 3.4)
	jw.global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(ja, Geo.ROAD_W - 2.2), Vector3.UP), Geo.ring_point(ja, Geo.ROAD_W - 2.2))
	jw.world = self
	jw.damaged.connect(_on_damaged.bind(jw))
	cars.append(jw)
	jawa = jw
	if SHOWCASE:
		_park_showcase()
	# Traffic in three lanes
	var models := CarModels.model_names()
	for lane in 3:
		var grow := Geo.ROAD_W * (0.17 + lane * 0.27)
		var count := 7 - lane
		for k in count:
			var c := Car.new()
			add_child(c)
			var mdl: String = models[rng.randi() % models.size()]
			var taxi := rng.randf() < 0.25 and mdl != "tara" and mdl != "zamyad"
			c.setup(mdl, CarModels.TAXI_YELLOW if taxi else CarModels.PAINTS[rng.randi() % CarModels.PAINTS.size()], taxi)
			c.mode = Car.Mode.TRAFFIC
			c.world = self
			c.damaged.connect(_on_damaged.bind(c))
			c.lane_grow = grow
			c.lane_angle = TAU * k / count + lane * 0.4
			c.cruise = rng.randf_range(9.0, 13.0) - lane * 1.0
			c.speed = c.cruise
			traffic.append(c)
			_set_range(c, CAR_VIEW_M)

## Phase 10cj step 7: the owner's road centre barrier («Urban Road Center Barrier», Graphend, Sketchfab
## Standard, 544 tris) down the avenue median, 1 m off the centre line (clear of the median trees),
## at half size (2.2 m panels, 1.25 m high). MultiMesh chunks of 16 panels, each drawn within 170 m.
## F1 (owner, 2026-12-26): the green-and-yellow railing stood on all four avenues of the square, which
## lead into ordinary streets, and cars drove through it. It now stands only where Tehran has one: along
## Azadi Street (the BRT line, east avenue) and on avenues that continue a wide road with a real median.
## The rule, read offline from assets/map/t_*.json at each avenue's far end: the road it runs into must
## be the Azadi Street BRT line, or a class <= 2 street at least RAILING_MIN_W m wide in total (both
## carriageways). East -> «خیابان آزادی» (BRT): yes. West -> «بزرگراه لشگری» (class 1 expressway, kit
## guardrails, no planted median): no. North and south -> class 4 local streets (11 m): no.
## Each straight piece is one BoxShape on one StaticBody3D (cars only, like the kerbs), so cars stop at
## it; it leaves a gap at the ring and RAILING_END_GAP m before the avenue end, where traffic and the
## player turn into the real streets.
const BARRIER_GLB := "res://assets/models_sk/road_barrier.glb"
const BARRIER_K := 0.5
const RAILING_MIN_W := 24.0
const RAILING_AVENUES := [0.0]      # degrees of Geo.AVENUES that qualify (see above)
const RAILING_START := 20.0         # metres from the avenue mouth (ring traffic stays clear)
const RAILING_END_GAP := 40.0       # open before the avenue end (turns onto Azadi Street)
const RAILING_SIDE := 1.0           # metres right of the centre line, as before
const RAILING_THICK := 0.5
var barrier_count := 0
var railing_segs: Array = []        # [a, b] of each solid piece (smoke test)
var railing_panels := PackedVector3Array()   # every panel's place (smoke test; the dummy renderer keeps no MultiMesh data)
func _median_barriers() -> void:
	var ps := load(BARRIER_GLB) as PackedScene
	if ps == null:
		return
	var src := ps.instantiate() as Node3D
	var st_by_mat := {}
	var mats := {}
	for n in src.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var mt := mi.mesh.surface_get_material(si)
			var key := mt.get_instance_id() if mt else 0
			if not st_by_mat.has(key):
				var t := SurfaceTool.new()
				t.begin(Mesh.PRIMITIVE_TRIANGLES)
				st_by_mat[key] = t
				mats[key] = mt
			(st_by_mat[key] as SurfaceTool).append_from(mi.mesh, si, Transform3D(Basis().scaled(Vector3.ONE * BARRIER_K), Vector3.ZERO) * mi.transform)
	var panel := ArrayMesh.new()
	for key in st_by_mat:
		(st_by_mat[key] as SurfaceTool).commit(panel)
		panel.surface_set_material(panel.get_surface_count() - 1, mats[key])
	src.free()
	var step := 4.44 * BARRIER_K
	var root := Node3D.new()
	root.name = "MedianBarriers"
	add_child(root)
	var body := StaticBody3D.new()
	body.name = "RailingBody"
	body.collision_layer = City.LAYER_KERB   # cars only: Arash on foot walks round the ends
	body.collision_mask = 0
	root.add_child(body)
	for deg in RAILING_AVENUES:
		var a := deg_to_rad(deg)
		var dir := Vector3(cos(a), 0, -sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var start := Geo.ring_point(a, Geo.ROAD_W - 2.0) + side * RAILING_SIDE
		var xs: Array[Transform3D] = []
		var d := RAILING_START
		while d + step < Geo.AVENUE_LEN - RAILING_END_GAP:
			# the model's panel runs along its x: turn x onto the avenue
			xs.append(Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)), start + dir * (d + step * 0.5) + Vector3(0, 0.12, 0)))
			d += step
		# the avenue is straight: one box for the whole run (no per-panel bodies)
		var pa := start + dir * RAILING_START
		var pb := start + dir * d
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(RAILING_THICK, 1.2, pa.distance_to(pb))
		cs.shape = box
		cs.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), (pa + pb) * 0.5 + Vector3(0, 0.6, 0))
		body.add_child(cs)
		railing_segs.append([pa, pb])
		var i := 0
		while i < xs.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = panel
			var n := mini(16, xs.size() - i)
			mm.instance_count = n
			for j in n:
				mm.set_instance_transform(j, xs[i + j])
				railing_panels.append(xs[i + j].origin)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = 170.0
			root.add_child(mmi)
			barrier_count += n
			i += n

## Phase 10cj step 6: Arash's courier box (assets/models_muse/delivery_box.glb, 0.47 m) on the rack
## behind the 125's seat; two draws, only on this one bike.
func _add_delivery_box(bk: Car) -> void:
	var ps := load("res://assets/models_muse/delivery_box.glb") as PackedScene
	if ps == null or bk.visual == null:
		return
	var box := ps.instantiate() as Node3D
	box.name = "DeliveryBox"
	var holder: Node3D = bk.visual.get_node_or_null("Lean") as Node3D
	(holder if holder else bk.visual).add_child(box)   # leans with the bike
	box.position = Vector3(0, 0.82, 0.70)
	for mi in box.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Phase 10cj test build (owner: «همه ماشین های خفن دور میدون آزادی فعلا پارک بشن برای تست»): one of
## every CarModels.EXTRA car parked on the outer lane of the ring, north side, between the avenues
## (10..80 and 100..170 degrees), spaced by each car's length. SHOWCASE off puts it back as it was.
const SHOWCASE := true
var showcase: Array[Car] = []
func _park_showcase() -> void:
	var g := Geo.ROAD_W - 2.2
	var spans := [[10.0, 80.0], [100.0, 170.0]]
	var si := 0
	var a := deg_to_rad(spans[0][0])
	for m: String in CarModels.extra_names():
		if showcase.any(func(x: Car): return x.model == m):
			continue
		var ln := float(CarModels.spec(m).get("len", 4.5))
		var arc := Vector2((Geo.PARK_RX + g) * sin(a), (Geo.PARK_RZ + g) * cos(a)).length()
		var mid := a + (ln * 0.5 + 1.2) / arc
		if mid + (ln * 0.5 + 1.2) / arc > deg_to_rad(spans[si][1]):
			si += 1
			if si >= spans.size():
				break
			a = deg_to_rad(spans[si][0])
			mid = a + (ln * 0.5 + 1.2) / arc
		var c := Car.new()
		add_child(c)
		c.setup(m, CarModels.PAINTS[showcase.size() % CarModels.PAINTS.size()])
		c.global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(mid, g), Vector3.UP), Geo.ring_point(mid, g))
		c.world = self
		c.damaged.connect(_on_damaged.bind(c))
		cars.append(c)
		showcase.append(c)
		_set_range(c, CAR_VIEW_M)
		a = mid + (ln * 0.5 + 1.2) / arc
	print("SHOWCASE parked %d of %d extra cars" % [showcase.size(), CarModels.extra_names().size()])

# ---- v9.4 street traffic: STREET_CARS cars on the real streets round the player. A car more than
# 450 m away is moved to a street point 180-380 m from him with a fresh route; at a route's end the
# car gets the next one from where it is.
const STREET_CARS := 40   # Phase 10p (living city): 14 -> 32; 10cj task 10: 40; the low graphics level uses STREET_CARS_LOW
const STREET_CARS_LOW := 16
var street_active := STREET_CARS
const STREET_LANE := 999.0
var street_cars: Array[Car] = []
var lights: TrafficLights   # task 11
var _street_ids := PackedInt64Array()
var _street_t := 0.0
var _srng := RandomNumberGenerator.new()

## Phase 5: a pickup van parked by Arash's office and one at the post depot (the player can take them).
var vans: Array = []
func _park_vans() -> void:
	if CarModels.no_vans:
		return
	for spot in [["Story_office", Vector3(7.5, 0, -3.5)], ["Story_depot", Vector3(-12.5, 0, -6.0)]]:
		var prop := missions.find_child(spot[0], true, false) as Node3D
		if prop == null:
			continue
		var c := Car.new()
		add_child(c)
		c.setup(CarModels.VAN, CarModels.VAN_PAINT)
		c.world = self
		c.damaged.connect(_on_damaged.bind(c))
		c.global_transform = prop.global_transform * Transform3D(Basis(Vector3.UP, PI * 0.5), spot[1])
		cars.append(c)
		vans.append(c)
		_set_range(c, CAR_VIEW_M)

## Phase 10 (task 4): the bicycles are Cars of the "bicycle" model, parked like the 125 and got on the
## same way (they were static decoration before).
func _park_bicycles() -> void:
	for spot: Array in ModelsV2.bicycle_spots():
		var c := Car.new()
		add_child(c)
		c.setup("bicycle", Color.WHITE)
		c.global_transform = Transform3D(Basis(Vector3.UP, float(spot[1])), spot[0] as Vector3)
		c.world = self
		c.damaged.connect(_on_damaged.bind(c))
		bicycles.append(c)   # joined to `cars` after the parked row (the tests index the row)
		_set_range(c, CAR_VIEW_M)

func _spawn_street_traffic() -> void:
	_srng.seed = 9413
	var models := CarModels.model_names()
	for k in STREET_CARS:
		var c := Car.new()
		add_child(c)
		var mdl: String = models[_srng.randi() % models.size()]
		if k % 6 == 2 and not CarModels.no_vans:
			mdl = CarModels.VAN   # phase 5: one street car in six is a pickup van (10al: Zamyad)
		var taxi := _srng.randf() < 0.3 and mdl != "tara" and mdl != "zamyad" and mdl != "van_pickup"
		c.setup(mdl, CarModels.TAXI_YELLOW if taxi else CarModels.PAINTS[_srng.randi() % CarModels.PAINTS.size()], taxi)
		c.mode = Car.Mode.TRAFFIC
		c.world = self
		c.damaged.connect(_on_damaged.bind(c))
		c.lane_grow = STREET_LANE
		c.cruise = _srng.randf_range(9.0, 14.0)
		c.speed = c.cruise
		c.global_position = Vector3(0, -50, 0)   # parked under the world until placed
		traffic.append(c)
		street_cars.append(c)
		_set_range(c, CAR_VIEW_M)

## Phase 10cj step 2: special street cars (CarModels.TRAFFIC_RULES): one Car per entry, kept under the
## world until its rule lets it drive (hour, rarity); buses only on the main roads (_main_astar). Every
## SPECIAL_TRY seconds a waiting one asks again. On the low graphics level only the first half are used.
const SPECIAL_TRY := 20.0
var special_cars: Array[Car] = []
var _special_clock := 0.0
func _spawn_special_traffic() -> void:
	for mdl: String in CarModels.traffic_specials():
		var c := Car.new()
		add_child(c)
		c.setup(mdl, CarModels.PAINTS[_srng.randi() % CarModels.PAINTS.size()])
		c.mode = Car.Mode.TRAFFIC
		c.world = self
		c.damaged.connect(_on_damaged.bind(c))
		c.lane_grow = STREET_LANE
		var heavy: bool = CarModels.spec(mdl).get("heavy", false)
		c.cruise = _srng.randf_range(7.5, 10.0) if heavy else _srng.randf_range(10.0, 14.0)
		c.speed = 0.0
		c.global_position = Vector3(0, -50, 0)
		c.set_meta("next_try", _srng.randf_range(2.0, SPECIAL_TRY))
		traffic.append(c)
		special_cars.append(c)
		_set_range(c, CAR_VIEW_HEAVY_M if heavy else CAR_VIEW_M)

## Main roads: the divided avenues (assets/map/lanes.json, one-way per carriageway), as their own graph
## so a bus route never leaves them.
var _main_astar: AStar3D
func _main_graph() -> AStar3D:
	if _main_astar == null and ui.map.astar:
		_main_astar = AStar3D.new()
		for key: int in ui.map._lanes:
			var a := key / 65536
			var b := key % 65536
			for id in [a, b]:
				if not _main_astar.has_point(id):
					_main_astar.add_point(id, ui.map.astar.get_point_position(id))
			_main_astar.connect_points(a, b, false)
	return _main_astar

## A route for car c from main-road point from_id, staying on the main roads; false when none.
func _give_main_route(c: Car, from_id: int) -> bool:
	var g := _main_graph()
	if g == null or not g.has_point(from_id):
		return false
	# the carriageways are one-way and broken at the map's edges: walk what is reachable from here
	# (breadth first, up to 400 points) and pick a goal 200-900 m away among those
	var p := g.get_point_position(from_id)
	var seen := {from_id: true}
	var queue: Array = [from_id]
	var goals: Array = []
	var best := -1
	var best_d := 0.0
	while not queue.is_empty() and seen.size() < 400:
		var cur: int = queue.pop_front()
		for nb in g.get_point_connections(cur):
			if seen.has(nb):
				continue
			seen[nb] = true
			queue.append(nb)
			var dn := g.get_point_position(nb).distance_to(p)
			if dn > 200.0 and dn < 900.0:
				goals.append(nb)
			if dn > best_d:
				best_d = dn
				best = nb
	if goals.is_empty() and best_d > 120.0:
		goals.append(best)
	for t in mini(goals.size(), 6):
		var to: int = goals[_srng.randi() % goals.size()]
		var ids := g.get_id_path(from_id, to)
		if ids.size() < 2:
			continue
		var route := PackedVector3Array()
		var side := PackedFloat32Array()
		for k in ids.size():
			route.append(g.get_point_position(ids[k]))
			if k > 0:
				side.append(ui.map.lane_shift(ids[k - 1], ids[k]))
		c.path = route
		c.path_side = side
		c.path_i = 0
		c.path_s = 0.0
		TrafficLights.plan(c, ids)
		return true
	return false

## A main-road point between lo and hi metres from p, or -1.
func _main_point_near(p: Vector3, lo: float, hi: float) -> int:
	var g := _main_graph()
	if g == null or g.get_point_count() == 0:
		return -1
	var ids := g.get_point_ids()
	for t in 32:
		var id: int = ids[_srng.randi() % ids.size()]
		var q := g.get_point_position(id)
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d > lo and d < hi:
			return id
	return -1

func _update_special_traffic(delta: float) -> void:
	if special_cars.is_empty() or ui.map.astar == null:
		return
	_special_clock += delta
	var pp := player.global_position
	var hour := day_night.hour if day_night else 12.0
	var limit := special_cars.size() if street_active >= STREET_CARS else special_cars.size() / 2
	var placed := 0
	for k in special_cars.size():
		var c: Car = special_cars[k]
		if c.mode != Car.Mode.TRAFFIC or c.knock != Vector3.ZERO:
			continue
		var under := c.global_position.y < -40.0
		var dist := Vector2(c.global_position.x - pp.x, c.global_position.z - pp.z).length()
		if not under and (dist > 360.0 or c.path.size() < 2):
			c.path = PackedVector3Array()   # out of sight: back under the world, it asks again later
			c.global_position = Vector3(0, -50, 0)
			c.speed = 0.0
			c.set_meta("next_try", _special_clock + SPECIAL_TRY)
			continue
		if not under or k >= limit or placed > 0 or _special_clock < float(c.get_meta("next_try", 0.0)):
			continue
		c.set_meta("next_try", _special_clock + SPECIAL_TRY)
		# test build: every special car at least every other try (SHOWCASE)
		var chance := maxf(CarModels.traffic_chance(c.model, hour), 0.5) if SHOWCASE else CarModels.traffic_chance(c.model, hour)
		if _srng.randf() >= chance:
			continue
		var main_only: bool = CarModels.traffic_rule(c.model).get("main_only", false)
		var id := _main_point_near(pp, 110.0, 260.0) if main_only else _street_point_near(pp, 110.0, 260.0, true, view_dir)
		var ok := id >= 0 and (_give_main_route(c, id) if main_only else _give_route(c, id))
		if ok:
			c.global_position = c.path[0]
			c._side = -1.0
			c.speed = c.cruise
			c.rejoin = 1.0
			placed += 1

func _street_points() -> PackedInt64Array:
	if _street_ids.is_empty() and ui.map.astar:
		_street_ids = ui.map.astar.get_point_ids()
	return _street_ids

## A graph point between lo and hi metres from p (ten tries), or -1.
## Phase 10u: with busy, a point is kept with the chance Streamer.busy_at gives (shops and squares
## full, quiet streets about half); the last point in range is the fallback.
## Phase 10aj: with ahead set, the first 16 tries only take points in front of the camera.
func _street_point_near(p: Vector3, lo: float, hi: float, busy := false, ahead := Vector3.ZERO) -> int:
	var ids := _street_points()
	if ids.is_empty():
		return -1
	var spare := -1
	for t in 24:
		var id := ids[_srng.randi() % ids.size()]
		var q: Vector3 = ui.map.astar.get_point_position(id)
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d > lo and d < hi:
			if t < 16 and ahead != Vector3.ZERO and Vector2(q.x - p.x, q.z - p.z).dot(Vector2(ahead.x, ahead.z)) < 0.0:
				continue
			if not busy or streamer == null or _srng.randf() < streamer.busy_at(q):
				return id
			spare = id
	return spare

func _give_route(c: Car, from_id: int) -> bool:
	var to := _street_point_near(ui.map.astar.get_point_position(from_id), 250.0, 700.0)
	if to < 0:
		return false
	var ids: PackedInt64Array = ui.map.astar.get_id_path(from_id, to)
	if ids.size() < 2:
		return false
	var route := PackedVector3Array()
	var side := PackedFloat32Array()
	for k in ids.size():
		route.append(ui.map.astar.get_point_position(ids[k]))
		if k > 0:
			side.append(ui.map.lane_shift(ids[k - 1], ids[k]))
	c.path = route
	c.path_side = side
	c.path_i = 0
	c.path_s = 0.0
	TrafficLights.plan(c, ids)   # task 11: the stop lines along it
	return true

## Car: called at the end of a route.
func next_route(c: Car) -> void:
	if CarModels.traffic_rule(c.model).get("main_only", false):
		# Phase 10cj: a bus keeps to the main roads; with no main route left it waits under the world
		var g := _main_graph()
		if g == null or not _give_main_route(c, g.get_closest_point(c.global_position)):
			c.path = PackedVector3Array()
		return
	var from := ui.map.astar.get_closest_point(c.global_position)
	if not _give_route(c, from):
		c.path = PackedVector3Array()

func _update_street_traffic(delta: float) -> void:
	_street_t -= delta
	if _street_t > 0.0 or street_cars.is_empty() or ui.map.astar == null:
		return
	_street_t = 0.25   # Phase 10af: twice as often, one route a tick (was four every 0.5 s: up to four A* in one frame)
	_apply_density()
	var pp := player.global_position
	var moved := 0
	for k in street_cars.size():
		var c: Car = street_cars[k]
		if c.mode != Car.Mode.TRAFFIC or c.knock != Vector3.ZERO:
			continue
		# Phase 10p: nearer ring (110-260 m, recycled past 320 m) so the streets in view are busier
		var dist := Vector2(c.global_position.x - pp.x, c.global_position.z - pp.z).length()
		var far := dist > 320.0
		# Phase 10aj: a car 150 m off behind the camera is out of sight: it is taken for a spot ahead
		var behind := dist > 150.0 and view_dir != Vector3.ZERO and (c.global_position - pp).dot(view_dir) < -40.0
		if behind and not far and k < street_active and moved < 1 and c.path.size() >= 2:
			recycled_behind += 1
		far = far or behind
		if k >= street_active:   # low graphics level: the extra cars wait under the world once out of sight
			if far and c.global_position.y > -40.0:
				c.path = PackedVector3Array()
				c.global_position = Vector3(0, -50, 0)
			continue
		if (far or c.path.size() < 2) and moved < 1:   # Phase 10af: one a tick (A* up to 0.7 ms each on CI)
			var id := _street_point_near(pp, 110.0, 260.0, true, view_dir)
			if id >= 0 and _give_route(c, id):
				c.global_position = c.path[0]
				c._side = -1.0   # Phase 10z: placed straight into its lane
				c.speed = c.cruise
				c.rejoin = 1.0
				moved += 1

func _look(rng2: RandomNumberGenerator) -> Dictionary:
	# everyday Tehran passers-by; the red hoodie is kept for the suspect and his look-alike
	# the businessman and the elder are heavier meshes, so they are rarer
	# Phase 9h: about four in ten are women (two models, headscarf in two styles and seven colours)
	var pick := rng2.randi() % 13
	match pick:
		0: return {"model": "npc_business"}
		1: return {"model": "npc_elder"}
		2, 3: return {"model": "npc_worker"}
		4: return {"model": "npc_teen", "skin": "grey", "cap": rng2.randf() < 0.3}
		5, 6: return {"model": "npc_teen"}
		7, 8, 9: return {"model": "npc_w_office"}
		_: return {"model": "npc_w_coat"}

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
	marker = GoalMarker.new(Color(1.0, 0.78, 0.2), 2.2)   # v9.5 A4 (was a 24 m see-through cylinder)
	add_child(marker)
	marker.global_position = Geo.ring_point(MARKER_ANGLE, Geo.ROAD_W + Geo.WALK_W * 0.5)
	marker.visible = false

## v9 gate 1: a repair garage on the west avenue (wrench on the minimap). Stop a damaged car in the
## blue circle: the ratchet sounds and the car is like new.
const GARAGE_POS := Vector3(-(Geo.PARK_RX + Geo.ROAD_W - 2.0) - 120.0, 0.0, Geo.AVENUE_W * 0.5 - 5.0)
var _repair_t := 0.0
func _make_garage() -> void:
	var g := Node3D.new()
	g.name = "Garage"
	var cm := CylinderMesh.new()
	cm.top_radius = 3.5
	cm.bottom_radius = 3.5
	cm.height = 5.0
	cm.radial_segments = 20
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.7, 1.0, 0.25)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.position.y = 2.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(mi)
	var l := Label3D.new()
	l.text = "تعمیرگاه"
	l.font = load("res://fonts/Vazirmatn-Bold.ttf")
	l.font_size = 96
	l.pixel_size = 0.01
	l.outline_size = 18
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = 5.6
	g.add_child(l)
	add_child(g)
	g.global_position = GARAGE_POS
	ui.map.garage = GARAGE_POS

func _garage(delta: float) -> void:
	var c := player.car
	if c == null or (c.damage_level == 0 and c.health >= 100.0) or c.global_position.distance_to(GARAGE_POS) > 4.0 or absf(c.speed) > 3.0:
		_repair_t = 0.0
		return
	var cost := repair_cost(c)   # phase 5: the garage charges by the damage
	if _repair_t == 0.0:
		if Progress.money < cost:
			_repair_t = -1.0   # said once until the car leaves the bay
			say("تعمیر %s هزار تومان است؛ پولت کافی نیست." % Progress.fa_num(cost), 3.0)
			return
		Sfx.play3d(c, Sfx.v3("repair_ratchet"), -2.0, 0.03, 8.0)
		say("در حال تعمیر... %s هزار تومان" % Progress.fa_num(cost), 1.5)
	if _repair_t < 0.0:
		return
	_repair_t += delta
	if _repair_t >= 1.5:
		c.repair()
		Progress.add_money(-cost)
		Progress.save()
		_repair_t = 0.0
		say("ماشین تعمیر شد. -%s هزار تومان" % Progress.fa_num(cost), 2.0)
		repairs_done += 1

var repairs_done := 0   # smoke test

## C2: Arash's own car is handed over here, a few metres along the street from the repair bay. One at a
## time: releasing another (or the same again) takes the last one back unless Arash is sitting in it.
const OWNED_POS := GARAGE_POS + Vector3(9.0, 0.0, 0.0)
var owned_car: Car = null

func garage_rows() -> Array:
	var out := []
	for r in Progress.GARAGE_CARS:
		var m: String = r["model"]
		if Progress.owns(m):
			out.append([m, "%s: مال توست، تحویل بگیر" % r["fa"], true])
		else:
			var ok: bool = Progress.money >= int(r["price"]) and Progress.rep >= int(r["rep"])
			out.append([m, "%s: %s هزار تومان، اعتبار %s+" % [r["fa"], Progress.fa_num(int(r["price"])), Progress.fa_num(int(r["rep"]))], ok])
	return out

func garage_press(model: String) -> void:
	if not Progress.owns(model):
		var why := Progress.buy_car(model)
		if why == "rep":
			say("اعتبارت برای این ماشین کافی نیست.", 2.5)
			return
		if why == "money":
			say("پولت برای این ماشین کافی نیست.", 2.5)
			return
		if why != "":
			return
		Progress.save()
	if release_car(model):
		say("%s کنار تعمیرگاه تحویلت داده شد." % Progress.garage_row(model)["fa"], 3.0)

func release_car(model: String) -> Car:
	if not Progress.owns(model):
		return null
	if is_instance_valid(owned_car) and owned_car != player.car:
		cars.erase(owned_car)
		owned_car.queue_free()
	var c := Car.new()
	add_child(c)
	c.setup(model, CarModels.PAINTS[0])
	c.global_transform = Transform3D(Basis.looking_at(Vector3(1, 0, 0), Vector3.UP), OWNED_POS)
	c.world = self
	c.damaged.connect(_on_damaged.bind(c))
	cars.append(c)
	_set_range(c, CAR_VIEW_M)
	owned_car = c
	return c

## Phase 5: 15 thousand toman per damage stage (a motorbike or bicycle half of that).
## C1: plus money for the car's health: 3 thousand toman per 10% missing (a bike half of that), so a car
## that only lost health (no visible stage yet) is repaired too, and a worse car costs more.
static func repair_cost(c: Car) -> int:
	var per := 8 if c.is_bike else 15
	var by_health := ceili(maxf(100.0 - c.health, 0.0) * (0.15 if c.is_bike else 0.3))
	return per * maxi(c.damage_level, 1) + by_health

# ---------------------------------------------------------------- game loop

var _prompt_t := 0.0
var test_car: Car = null   # smoke test: a car driven without the player in it

## Arash is police: running over a citizen (or the suspect) ends the mission.
func on_run_over(n: Npc, c: Car) -> void:
	if c != player.car and c != test_car:
		return
	if phase == Phase.FREE:
		missions.on_run_over()
		return
	if phase in [Phase.GOTO, Phase.FIND, Phase.CHASE]:
		phase = Phase.FAILED
		Sfx.play(self, "mission-fail", -3.0)
		say(("کیف‌قاپ" if n == suspect else "یک شهروند") + " را زیر گرفتی. یک پیک درست‌کار هرگز مردم را زیر نمی‌گیرد. مأموریت ناموفق بود.", 99.0)
		ui.objective.text = "برای شروع دوباره «از نو» را بزن."
		ui.set_button_text("action", "از نو")
		ui.set_button_visible("action", true)
	else:
		say("یک شهروند را زیر گرفتی!", 3.0)
var _clock_s := -1

var _clock_min := -1
## Phase 10ag (roadmap 6-5): the player's place goes into the save's flags every 3 s of free roam,
## so every save (mission end, app paused or closed) also keeps where Arash was.
var _pos_t := 0.0
func _remember_pos(delta: float) -> void:
	_pos_t -= delta
	if _pos_t > 0.0 or phase != Phase.FREE or player == null:
		return
	_pos_t = 3.0
	remember_pos_now()

## C3: written at once too, right before a mission's end saves (so the game goes on where the job ended).
func remember_pos_now() -> void:
	if player == null:
		return
	var p := player.car.global_position if player.car else player.global_position
	Progress.flags["px"] = snappedf(p.x, 0.1)
	Progress.flags["py"] = snappedf(p.y, 0.1)
	Progress.flags["pz"] = snappedf(p.z, 0.1)

## The saved place, or Vector3.INF when the save has none (an old save) or it is out of the map.
static func saved_pos() -> Vector3:
	if not (Progress.flags.has("px") and Progress.flags.has("pz")):
		return Vector3.INF
	var p := Vector3(float(Progress.flags["px"]), float(Progress.flags.get("py", 0.0)), float(Progress.flags["pz"]))
	if absf(p.x) > 20000.0 or absf(p.z) > 20000.0 or p.y < -5.0:
		return Vector3.INF
	return p

## Phase 10ag: back on foot where the last save left him (on foot where his car was).
func _restore_pos() -> void:
	var p := saved_pos()
	if p == Vector3.INF:
		return
	player.global_position = p + Vector3(0, 0.6, 0)
	player.velocity = Vector3.ZERO

## C3: the guided first job, a few short lines that follow what Arash does: get in a car, go to the
## first blue mark, follow the yellow mark. It ends when the first order is delivered and is not shown
## again (tutorial_done in the settings file, as before); a save where the first job is done skips it.
const TUTOR_LINES := ["",
	"راهنما: کنار یک ماشین یا موتور برو و «سوار» را بزن.",
	"راهنما: به نشانهٔ آبی «اولین سفارش» روی نقشه برو.",
	"راهنما: دنبال نشانهٔ زرد برو و سفارش را برسان."]
const TUTOR_FIRST := "a1_first_order"
var tutor_step := -1   # -1 off, 1..3 the line shown, 0 finished
var _tutor_t := 0.0

static func tutor_step_for(in_car: bool, job_active: bool, first_done: bool) -> int:
	if first_done:
		return 0
	if job_active:
		return 3
	return 2 if in_car else 1

func _tutor_begin() -> void:
	var cf := ConfigFile.new()
	cf.load(TouchUI.SETTINGS_PATH)
	if bool(cf.get_value("progress", "tutorial_done", false)) or Progress.is_done(TUTOR_FIRST):
		return
	tutor_step = 99
	_tutor_t = 0.0

func _tutor_tick(delta: float) -> void:
	if tutor_step < 1:
		return
	_tutor_t -= delta
	if _tutor_t > 0.0:
		return
	_tutor_t = 0.5
	var st := tutor_step_for(player.car != null, missions.active(), Progress.is_done(TUTOR_FIRST))
	if st == tutor_step:
		return
	tutor_step = st
	if st == 0:
		say("آموزش تمام شد. حالا شهر مال توست.", 3.0)
		if OS.get_cmdline_user_args().is_empty():
			var cf := ConfigFile.new()
			cf.load(TouchUI.SETTINGS_PATH)
			cf.set_value("progress", "tutorial_done", true)
			cf.save(TouchUI.SETTINGS_PATH)
	else:
		say(TUTOR_LINES[st], 6.0)

func _process_timed(delta: float) -> void:
	_dynamic_scale(delta)
	_remember_pos(delta)
	_tutor_tick(delta)   # C3
	if day_night:   # Phase 10h: the HUD clock, rebuilt only when the game minute changes
		var mins := int(day_night.hour * 60.0)
		if mins != _clock_min:
			_clock_min = mins
			ui.clock_text = day_night.clock_fa()
	var t_tr := Time.get_ticks_usec()
	_update_street_traffic(delta)
	_update_special_traffic(delta)
	_update_drivers(delta)   # task 12
	_update_borrow(delta)
	var t_amb := Time.get_ticks_usec()
	_update_ambience(delta)
	if Profiler.on:   # Phase 10aa: moved from 'main' to their own parts
		var t_end := Time.get_ticks_usec()
		Profiler.add("traffic", t_amb - t_tr)
		Profiler.add("sound", t_end - t_amb)
		Profiler.add("main", t_tr - t_end)
	var cam := get_viewport().get_camera_3d()
	if cam:
		Car.focus = cam.global_position
		Car.focus_fwd = -cam.global_transform.basis.z   # H2: far traffic out of view steps less often
		_tree_shadow_t -= delta   # H1: ring tree cells cast only within 30 m, checked 4 times a second
		if _tree_shadow_t <= 0.0:
			_tree_shadow_t = 0.25
			ShadowPolicy.flush()
			ShadowPolicy.update_trees(cam.global_position, _sun_ref == null or _sun_ref.shadow_enabled)
		if alborz_ring:   # Phase 10h: the horizon ring stays centred on the camera
			alborz_ring.position = Vector3(Car.focus.x, 0.0, Car.focus.z)
		Npc.focus = Car.focus
	Npc.player_car = player.car if player.car else test_car
	StreetWalkers.player_car = Npc.player_car   # Phase 10v
	# 10bl (owner: bodies walked through Arash): walkers step around Arash on foot
	StreetWalkers.player_foot = player.global_position if player.car == null else Vector3(1e6, 0, 1e6)
	Npc.player_foot = StreetWalkers.player_foot
	Npc.world = self
	streamer.focus = player.global_position if phase != Phase.TITLE else Vector3.ZERO
	street_walkers.focus = streamer.focus
	StreetWalkers.cars_ref = traffic   # Phase 10aj: walkers wait at a zebra for these
	if cam:
		street_walkers.view_dir = -cam.global_transform.basis.z
		view_dir = street_walkers.view_dir
	if phase == Phase.TITLE:
		title_t += delta
		var a := 2.35 + title_t * 0.06
		title_cam.global_position = Vector3(cos(a) * 125.0, 24.0, -sin(a) * 125.0 * 0.95 + 0.0)
		title_cam.look_at(Vector3(0, 26, 0) + Vector3(cos(a + PI), 0, -sin(a + PI)) * 0.0, Vector3.UP)
		return
	if phase in [Phase.GOTO, Phase.FIND, Phase.CHASE]:
		mission_time += delta
	_feed_map()
	var secs := int(mission_time + penalty)
	if secs != _clock_s and phase != Phase.FREE:
		_clock_s = secs
		ui.timer_lbl.text = _clock(mission_time + penalty)
	if msg_timer > 0.0:
		msg_timer -= delta
		if msg_timer <= 0.0:
			ui.message.text = ""
	# buttons and prompts 10 times a second, not every frame (phone: CPU bound)
	_prompt_t -= delta
	if _prompt_t <= 0.0:
		_prompt_t = 0.1
		_update_prompts()
		_garage(0.1)
	if phase == Phase.DONE and _free_t > 0.0:
		_free_t -= delta
		if _free_t <= 0.0:
			_start_free()
	match phase:
		Phase.GOTO:
			if player.global_position.distance_to(marker.global_position) < 7.0:
				phase = Phase.FIND
				marker.visible = false
				ui.objective.text = "کیف‌قاپ را پیدا کن: سویشرت قرمز، کلاه کپ مشکی. نزدیکش شو و «شناسایی» را بزن."
				say("خبرچین: همین اطراف است. اشتباه نگیری؛ سویشرت قرمز و کلاه کپ مشکی.", 5.0)
		Phase.CHASE:
			if suspect.global_position.distance_to(player.global_position) > 140.0:
				phase = Phase.FAILED
				Sfx.play(self, "mission-fail", -3.0)
				say("کیف‌قاپ با بسته فرار کرد. مأموریت ناموفق بود.", 99.0)
				ui.objective.text = "برای شروع دوباره «از نو» را بزن."
				ui.set_button_text("action", "از نو")
				ui.set_button_visible("action", true)

## v8 stage 5a: what the minimap shows. Yellow = the mission marker; red = the suspect during the chase.
func _feed_map() -> void:
	var m := ui.map
	m.visible = true
	m.player_pos = player.global_position
	m.heading = player.car.global_rotation.y if player.car else player.yaw
	m.speed = player.car.speed if player.car else 0.0
	m.bar = clampf(player.car.health / 100.0, 0.0, 1.0) if player.car else -1.0   # phase 10al
	m.energy = clampf(absf(player.car.speed) / (Car.MAX_SPEED * 1.25), 0.0, 1.0) if player.car else 0.0   # 10al: blue arc
	ui.gauges.feed(m.heading, player.car.speed if player.car else 0.0, player.car != null,
		1.0 - float(player.car.damage_level) / 4.0 if player.car else 1.0, player.car.handbrake if player.car else false)   # 10an; 10bk energy bar and P
	if _enter_msg != "" and player.busy <= 0.0:
		if player.car:
			say(_enter_msg, 2.0)
		_enter_msg = ""
	if player.car:
		_last_car = player.car
	m.car_pos = _last_car.global_position if _last_car and player.car == null and is_instance_valid(_last_car) else Vector3.INF
	_area_check -= get_process_delta_time()
	if _area_check <= 0.0:
		_area_check = 0.5
		var a := streamer.area_at(player.global_position)
		if a == "":
			a = streamer.road_at(player.global_position)
		if a != "" and a != _area:
			ui.show_area(a)
		_area = a
	m.goal_is_suspect = phase == Phase.CHASE or (phase == Phase.FREE and missions.active() and missions.def()["id"] == "chase")
	m.missions = missions.start_icons() if phase == Phase.FREE else []
	match phase:
		Phase.GOTO:
			m.goal = marker.global_position
		Phase.CHASE:
			m.goal = suspect.global_position
		Phase.FREE:
			m.goal = missions.goal()
		_:
			m.goal = Vector3.INF
	if m.waypoint != Vector3.INF and player.global_position.distance_to(m.waypoint) < 10.0:
		m.waypoint = Vector3.INF
		say("به نقطهٔ مسیر رسیدی.", 2.0)

func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - from.x), -(to.z - from.z))

func _clock(t: float) -> String:
	var s := int(t)
	return "%d:%02d" % [s / 60, s % 60]

## H1: how far cars are drawn (were 160 m, heavy vehicles 200 m, one group 150 m). At the phone's 0.6
## render scale a car past 130 m is a few pixels; the far LOD (one draw) takes over from 45 m as before.
const CAR_VIEW_M := 130.0
const CAR_VIEW_HEAVY_M := 170.0
## Hide far cars and pedestrians (and their shadows) beyond `end` metres.
func _set_range(n: Node, end: float) -> void:
	if n is GeometryInstance3D:
		var gi := n as GeometryInstance3D
		# small parts (wheels, taxi sign) keep their own shorter range set by CarModels
		gi.visibility_range_end = minf(end, gi.visibility_range_end) if gi.visibility_range_end > 0.0 else end
		(n as GeometryInstance3D).visibility_range_end_margin = 10.0
	for ch in n.get_children():
		_set_range(ch, end)

func say(text: String, seconds := 3.5) -> void:
	ui.message.text = text
	msg_timer = seconds
	if music:
		music.duck(minf(seconds, 6.0))   # v9.3: a message lowers the music by 30%

## v9.3 music by situation: the title has the calm theme; in a car the radio station the player chose;
## on foot the street ambience only, except in a chase, which keeps the chase theme.
func _music_for_state() -> String:
	if phase == Phase.TITLE:
		return "calm"
	if player.car != null or (player.busy > 0.0 and player._tr.get("kind", "") == "in"):
		return ui.station
	if phase == Phase.CHASE:
		return "chase"
	# on foot too: the owner wants music from the moment the game starts (silence read as broken)
	return "calm"

## F3 (owner delegated): no «شلیک» button on the HUD; the old shooting code stays behind this flag.
const SHOOT_BUTTON := false
func _update_prompts() -> void:
	ui.set_drive_mode(player.car != null)
	ui.set_fire_allowed(SHOOT_BUTTON or (phase == Phase.FREE and missions.wants_photo()))
	# Phase 9g: «برگرداندن ماشین» only when the car is wedged (gas held 1.5 s without moving) or wrecked
	if player.car:
		ui.set_button_visible("reset", player.car.stuck_t > 1.5 or player.car.dead)
	music.play(_music_for_state())
	ui.set_button_text("radio", "رادیو\n" + Music.STATION_FA[ui.station])
	# car button
	near_car = null
	if player.car:
		ui.set_button_text("car", "پیاده شو")
		ui.set_button_visible("car", true)
	else:
		_swap_street_parked(get_process_delta_time())
		near_car = _nearest_car()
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
			if n.state == Npc.State.RECOVERED or n.state == Npc.State.DOWN:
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
		ui.set_button_text("action", "پس گرفتن")
		ui.set_button_visible("action", close)
	else:
		ui.set_button_visible("action", false)

## Parked cars and traffic alike within 5 m (traffic stops for the player, GTA style).
## Phase 10h (owner, build 178: the cars parked along the streets could not be got into): the street
## rows are MultiMesh pictures. Four times a second on foot, the one within SWAP_R of the player is
## swapped for a real Car of its model and paint (its instance hidden, its collision box off), so
## the car button finds it. At most SWAP_MAX such cars; the farthest unused one gives way (its
## picture comes back when it was not moved).
const SWAP_R := 9.0
const SWAP_MAX := 3
var street_parked: Array[Car] = []
var _swap_t := 0.0
func _swap_street_parked(delta: float) -> void:
	_swap_t -= delta
	if _swap_t > 0.0 or streamer == null or player == null:
		return
	_swap_t = 0.25
	var pp := player.global_position
	var best: Dictionary = {}
	var bd := SWAP_R * SWAP_R
	var live: Array = []
	for slot: Dictionary in streamer.parked_slots:
		if not is_instance_valid(slot["mi"]):
			continue
		live.append(slot)
		if slot.get("car") != null or slot.get("gone", false):
			continue
		var o: Vector3 = (slot["xf"] as Transform3D).origin
		var d2 := (o.x - pp.x) * (o.x - pp.x) + (o.z - pp.z) * (o.z - pp.z)
		if d2 < bd:
			bd = d2
			best = slot
	streamer.parked_slots = live   # drop the slots of unloaded tiles
	if best.is_empty():
		return
	if street_parked.size() >= SWAP_MAX:
		var far: Car = null
		var fd := 60.0 * 60.0
		for c in street_parked:
			if c == player.car:
				continue
			var d2 := c.global_position.distance_squared_to(pp)
			if d2 > fd:
				fd = d2
				far = c
		if far == null:
			return
		_unswap(far)
	var mdl: String = best["mdl"]
	var c := Car.new()
	add_child(c)
	c.setup(mdl, best["col"], false)
	c.world = self
	c.damaged.connect(_on_damaged.bind(c))
	c.global_transform = best["xf"]
	c.set_meta("slot", best)
	best["car"] = c
	var mm := (best["mi"] as MultiMeshInstance3D).multimesh
	var xf: Transform3D = best["xf"]
	mm.set_instance_transform(int(best["i"]), Transform3D(Basis().scaled(Vector3(0.001, 0.001, 0.001)), xf.origin - Vector3(0, 5, 0)))
	if is_instance_valid(best.get("shape")):
		(best["shape"] as CollisionShape3D).set_deferred("disabled", true)
	_set_range(c, CAR_VIEW_M)
	street_parked.append(c)

func _unswap(c: Car) -> void:
	street_parked.erase(c)
	var slot: Dictionary = c.get_meta("slot", {})
	if not slot.is_empty():
		slot["car"] = null
		var xf: Transform3D = slot["xf"]
		if is_instance_valid(slot["mi"]) and c.global_position.distance_to(xf.origin) < 0.6 and c.damage_level == 0:
			(slot["mi"] as MultiMeshInstance3D).multimesh.set_instance_transform(int(slot["i"]), xf)
			if is_instance_valid(slot.get("shape")):
				(slot["shape"] as CollisionShape3D).set_deferred("disabled", false)
		else:
			slot["gone"] = true
	c.queue_free()

# ---- Task 12: drivers in the traffic cars near Arash, and borrowing a traffic car politely.
# A small pool of seated people (DRIVER_MAX) is moved into the nearest traffic cars within DRIVER_R m
# of the player four times a second and hidden otherwise. Pressing the car button by a traffic car
# asks it to stop (Car.pull_over, a gentle stop); Arash steps to the window and asks, the driver
# agrees, gets out on the side away from Arash (the kerb side when Arash stands on the road side),
# walks off towards the sidewalk and fades out; then Arash gets in with the usual get-in. The car
# leaves the traffic pool (a fresh car of the same model takes its slot, so the density is kept)
# and joins `cars` as a parked car.
const DRIVER_R := 40.0
const DRIVER_MAX := 3
const DRIVER_LOOKS := [{"model": "npc_worker"}, {"model": "npc_w_office"}, {"model": "npc_business"}]
const DRIVER_WALK := 1.35
const BORROW_ASK := "ببخشید، یه کار فوری برام پیش اومده. ماشینتون رو لازم دارم، می‌شه ازش استفاده کنم؟"
const BORROW_YES := "آره، چرا نمی‌شه!"
var _drivers: Array = []   # {"body": Person, "car": Car or null, "hip": float, "busy": bool}
var _drivers_t := 0.0
var _borrow := {}           # the borrow in progress (empty when none)
var borrow_log := {}        # smoke test: what the last borrow did

func _can_borrow(c: Car) -> bool:
	return c != null and c.mode == Car.Mode.TRAFFIC and not c.is_bike and traffic.has(c)

## B5: height of the static ground under p (kerb, podium, road), or fallback.
func _ground_under(p: Vector3, c: Car, fallback: float) -> float:
	return player._ground_y(p, c, fallback)

## B5: lifts a body whose lower toe is under the ground back onto it (getting out of a seat).
func _feet_on_ground(b: Person, c: Car, fallback: float) -> void:
	if not b.ok:
		return
	var g := _ground_under(b.global_position, c, fallback)
	var toe := minf(b.bone_world("LeftToeBase").y, b.bone_world("RightToeBase").y)
	if toe < g:
		b.global_position.y += g - toe
	borrow_log["sink_fixed"] = maxf(float(borrow_log.get("sink_fixed", 0.0)), g - toe)   # smoke: how deep he would have been

func _hip_of(b: Person) -> float:
	var hip := 0.9
	if b.ok and b.skel.find_bone("Hips") >= 0:
		var y := b.bone_world("Hips").y - b.global_position.y
		if y > 0.5 and y < 1.3:
			hip = y
	return hip

func _make_drivers() -> void:
	for look: Dictionary in DRIVER_LOOKS:
		var b := Person.new()
		add_child(b)
		b.build(look)
		b.visible = false
		var hip := 0.9
		if b.ok and b.skel.find_bone("Hips") >= 0:
			var y := b.bone_world("Hips").y - b.global_position.y
			if y > 0.5 and y < 1.3:
				hip = y
		_drivers.append({"body": b, "car": null, "hip": hip, "busy": false})

func _seat_driver(d: Dictionary, c: Car) -> void:
	var b: Person = d["body"]
	if b.get_parent() != c:
		b.get_parent().remove_child(b)
		c.add_child(b)
	var dd := player._door(c, "L")
	var seat: Vector3 = dd["seat"]
	b.position = Vector3(seat.x, float(dd["seat_h"]) - float(d["hip"]), seat.z)
	b.rotation = Vector3.ZERO
	for mi in b.meshes:
		mi.transparency = 0.0
	if b.ok:
		b.clear_sit()
		b.sit_w = 1.0
		b.reach_w = 1.0   # B5: hands forward to the wheel, not hanging by the seat
		b.animate(0.0, 0.0)   # the seated pose, set once (the skeleton keeps it)
	b.visible = true
	d["car"] = c

func _free_driver(d: Dictionary) -> void:
	var b: Person = d["body"]
	if b.get_parent() != self:
		b.get_parent().remove_child(b)
		add_child(b)
	b.visible = false
	d["car"] = null
	d["busy"] = false

func _update_drivers(delta: float) -> void:
	_drivers_t -= delta
	if _drivers_t > 0.0 or player == null:
		return
	_drivers_t = 0.25
	if _drivers.is_empty():
		_make_drivers()
	var pp := player.global_position
	var near: Array = []
	for t in traffic:
		if t.mode != Car.Mode.TRAFFIC or t.is_bike or t.global_position.y < -40.0:
			continue
		var gp := t.global_position
		var d2 := (gp.x - pp.x) * (gp.x - pp.x) + (gp.z - pp.z) * (gp.z - pp.z)
		if d2 < DRIVER_R * DRIVER_R:
			near.append([d2, t])
	near.sort_custom(func(a, b): return a[0] < b[0])
	var want: Array = []
	for i in mini(near.size(), DRIVER_MAX):
		want.append(near[i][1])
	for d: Dictionary in _drivers:
		var c = d["car"]
		if d["busy"]:
			if c != null:
				want.erase(c)
			continue
		if c != null and (not is_instance_valid(c) or not want.has(c)):
			_free_driver(d)
		elif c != null:
			want.erase(c)
	for d: Dictionary in _drivers:
		if want.is_empty():
			break
		if d["car"] == null and not d["busy"]:
			_seat_driver(d, want.pop_front())

func _start_borrow(c: Car) -> void:
	if _drivers.is_empty():
		_make_drivers()
	var drv: Dictionary = {}
	for d: Dictionary in _drivers:
		if d["car"] == c:
			drv = d
	if drv.is_empty():   # no driver seated yet (the pool updates 4 times a second): take a free one, else the farthest
		var far_d := -1.0
		for d: Dictionary in _drivers:
			if d["busy"]:
				continue
			var dist := 1e9 if d["car"] == null else (d["car"] as Car).global_position.distance_to(player.global_position)
			if dist > far_d:
				far_d = dist
				drv = d
		if drv.is_empty():
			player.enter(c)   # every driver is busy (cannot happen with one borrow at a time)
			return
		_seat_driver(drv, c)
	drv["busy"] = true
	c.pull_over = true
	var p0 := c.global_transform.affine_inverse() * player.global_position
	var a_side := "L" if p0.x < 0.0 else "R"   # the window Arash talks at
	_borrow = {"car": c, "d": drv, "stage": "stop", "t": 0.0, "a_side": a_side, "side": "R" if a_side == "L" else "L", "entered": false}
	borrow_log = {"car": c, "stopped": false, "said": [], "driver_d": 0.0, "reach": (drv["body"] as Person).reach_w > 0.0, "drv_body": drv["body"]}
	player.talking = true
	player.walk_goal = Vector3.INF
	player.face_to = Vector3.INF

## Takes a stopped traffic car out of the traffic pool: a fresh car of the same model takes its place in
## traffic (and street_cars / special_cars) under the world or on the far side of the ring, so the number
## of moving cars stays the same; the borrowed one becomes an ordinary parked car in `cars`.
func _take_from_traffic(c: Car) -> void:
	var r := Car.new()
	add_child(r)
	var heavy: bool = CarModels.spec(c.model).get("heavy", false)
	r.setup(c.model, CarModels.TAXI_YELLOW if c.taxi else CarModels.PAINTS[_srng.randi() % CarModels.PAINTS.size()], c.taxi)
	r.mode = Car.Mode.TRAFFIC
	r.world = self
	r.damaged.connect(_on_damaged.bind(r))
	r.lane_grow = c.lane_grow
	r.cruise = c.cruise
	var k := special_cars.find(c)
	if k >= 0:
		special_cars[k] = r
		r.speed = 0.0
		r.global_position = Vector3(0, -50, 0)
		r.set_meta("next_try", _special_clock + SPECIAL_TRY)
	else:
		k = street_cars.find(c)
		if k >= 0:
			street_cars[k] = r
			r.speed = r.cruise
			r.global_position = Vector3(0, -50, 0)   # the street update gives it a route ahead
		else:
			# ring car: the far side of the square, B5: at an angle the camera does not see (it popped
			# into view across the square)
			r.lane_angle = _unseen_ring_angle(c.lane_angle, r.lane_grow)
			r.global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(r.lane_angle, r.lane_grow), Vector3.UP), Geo.ring_point(r.lane_angle, r.lane_grow))
			r.speed = r.cruise
	traffic[traffic.find(c)] = r
	_set_range(r, 200.0 if heavy else 160.0)
	c.pull_over = false
	c.mode = Car.Mode.PARKED
	c.speed = 0.0
	c.velocity = Vector3.ZERO
	c.path = PackedVector3Array()
	c.path_i = 0
	c.path_s = 0.0
	cars.append(c)

func _unseen_ring_angle(from: float, grow: float) -> float:
	var cam := get_viewport().get_camera_3d()
	for off in [PI, PI * 0.75, PI * 1.25, PI * 0.5, PI * 1.5, PI * 0.25, PI * 1.75]:
		var a: float = from + off
		var p := Geo.ring_point(a, grow) + Vector3(0, 1.0, 0)
		if cam == null or not cam.is_position_in_frustum(p):
			borrow_log["ring_unseen"] = true
			return a
	borrow_log["ring_unseen"] = false
	return from + PI

func _end_borrow() -> void:
	var c = _borrow.get("car")
	if c != null and is_instance_valid(c):
		(c as Car).pull_over = false
	var d: Dictionary = _borrow.get("d", {})
	if not d.is_empty():
		_free_driver(d)
	player.talking = false
	player.walk_goal = Vector3.INF
	player.face_to = Vector3.INF
	_borrow = {}

## The driver's way out, in the car's frame: slide to the door, rise, step clear, then walk towards
## the sidewalk (the car's right, +X); from the road-side door round the back of the car.
func _driver_plan(c: Car, side: String, hip: float) -> Array:
	var dd := player._door(c, side)
	var seat0: Vector3 = player._door(c, "L")["seat"]
	var seat_y := float(dd["seat_h"]) - hip
	var mid := Vector3(float(dd["edge"]) * 0.55, 0.0, float(dd["seat_z"]))
	var stand: Vector3 = dd["stand"]
	var wait: Vector3 = dd["wait"]
	var pts: Array = [wait]
	if side == "R":
		pts.append_array([wait + Vector3(2.0, 0, 0.5), wait + Vector3(5.5, 0, 1.0)])
	else:
		var back := c.half_l + 0.9
		pts.append_array([Vector3(-(c.half_w + 0.8), 0, back), Vector3(c.half_w + 1.2, 0, back), Vector3(c.half_w + 4.5, 0, back - 0.5)])
	var steps: Array = [
		{"k": "slide", "t": 0.45 if side == "L" else 0.8, "a": Vector3(seat0.x, seat_y, seat0.z), "b": Vector3(mid.x, seat_y, mid.z), "door": true},
		{"k": "rise", "t": 0.35, "a": Vector3(mid.x, seat_y, mid.z), "b": stand},
		{"k": "walk", "t": maxf(stand.distance_to(wait) / DRIVER_WALK, 0.2), "a": stand, "b": wait, "close": true},
	]
	for i in pts.size() - 1:
		steps.append({"k": "walk", "t": (pts[i] as Vector3).distance_to(pts[i + 1]) / DRIVER_WALK, "a": pts[i], "b": pts[i + 1]})
	steps.append({"k": "fade", "t": 0.6})
	return steps

## One frame of the driver getting out and walking off; true once he has faded out.
func _driver_step(delta: float) -> bool:
	var c: Car = _borrow["car"]
	var b: Person = (_borrow["d"] as Dictionary)["body"]
	var steps: Array = _borrow["steps"]
	var i: int = _borrow["si"]
	if i >= steps.size():
		return true
	var st: Dictionary = steps[i]
	_borrow["st"] += delta
	var k := clampf(float(_borrow["st"]) / float(st["t"]), 0.0, 1.0)
	var s := k * k * (3.0 - 2.0 * k)
	var cx: Transform3D = _borrow["cx"]
	var side: String = _borrow["side"]
	var cy := cx.basis.get_euler().y
	var out_yaw := cy + (PI * 0.5 if side == "L" else -PI * 0.5)
	match st["k"]:
		"slide":
			b.global_position = cx * (st["a"] as Vector3).lerp(st["b"], s)
			b.global_rotation = Vector3(0, lerp_angle(cy, out_yaw, s * 0.5), 0)
			CarModels.set_door(c.visual, side, s)
		"rise":
			var a: Vector3 = st["a"]
			var p := (st["b"] as Vector3)
			b.global_position = cx * Vector3(lerpf(a.x, p.x, s), lerpf(a.y, 0.0, s), lerpf(a.z, p.z, s))
			b.global_rotation = Vector3(0, lerp_angle(cy, out_yaw, 0.5 + s * 0.5), 0)
			b.sit_w = 1.0 - s
			b.animate(delta, 0.0)
			if k >= 1.0:
				b.clear_sit()
			_feet_on_ground(b, c, cx.origin.y)   # B5: he sank into the road for the 0.35 s of this step
		"walk":
			var a: Vector3 = st["a"]
			var p: Vector3 = st["b"]
			b.global_position = cx * a.lerp(p, k)
			b.global_position.y = _ground_under(b.global_position, c, cx.origin.y)   # B5: on the kerb or road, not at the car's height
			var dir := cx.basis * (p - a)
			if dir.length() > 0.05:
				b.global_rotation.y = lerp_angle(b.global_rotation.y, atan2(-dir.x, -dir.z), clampf(delta * 8.0, 0.0, 1.0))
			b.animate(delta, 1.0)
			if st.get("close", false):
				CarModels.set_door(c.visual, side, 1.0 - s)
				if k >= 1.0:
					Sfx.play3d(c, Sfx.v3("door_close"), -6.0, 0.04, 8.0)
		"fade":
			# B5: he joins the walkers on the nearest sidewalk instead of fading out (a walker far from
			# the player gives up his body to the driver pool); fades only with no sidewalk near
			if k == 0.0 or float(_borrow["st"]) <= delta:
				# first a walk to the nearest sidewalk point within 40 m (on the square that is the pavement
				# round it), then he takes a walker's place there
				if street_walkers and not _borrow.has("to_walk"):
					var q := street_walkers.nearest_walk(b.global_position, 40.0)
					_borrow["to_walk"] = true
					if q != Vector3.INF and Vector2(q.x - b.global_position.x, q.z - b.global_position.z).length() > 1.5:
						var inv := cx.affine_inverse()
						var a0 := inv * b.global_position
						var q0 := inv * q
						a0.y = 0.0
						q0.y = 0.0
						steps.insert(i, {"k": "walk", "t": a0.distance_to(q0) / DRIVER_WALK, "a": a0, "b": q0})
						_borrow["st"] = 0.0
						return false
				var freed: Person = street_walkers.adopt(b, b.global_position) if street_walkers else null
				if freed != null:
					var d: Dictionary = _borrow["d"]
					d["body"] = freed
					d["hip"] = _hip_of(freed)
					if freed.get_parent() != self:
						freed.get_parent().remove_child(freed)
						add_child(freed)
					freed.visible = false
					borrow_log["joined"] = true
					_borrow["si"] = steps.size()
					return true
			# B5: no sidewalk line near (on Azadi Square the ring walkers are another system): he walks
			# on along the pavement, parallel to the traffic, and fades only once the camera does not see
			# him or he is 45 m away (at most 60 m of walking)
			var cam := get_viewport().get_camera_3d()
			var seen := cam != null and cam.is_position_in_frustum(b.global_position + Vector3(0, 1.0, 0)) \
				and cam.global_position.distance_to(b.global_position) < 45.0
			if seen and float(_borrow.get("stroll", 0.0)) < 60.0 and float(_borrow["st"]) <= delta:
				var inv := cx.affine_inverse()
				var a0 := inv * b.global_position
				a0.y = 0.0
				var q0 := a0 + Vector3(0, 0, -10.0)
				steps.insert(i, {"k": "walk", "t": 10.0 / DRIVER_WALK, "a": a0, "b": q0})
				_borrow["stroll"] = float(_borrow.get("stroll", 0.0)) + 10.0
				borrow_log["strolled"] = _borrow["stroll"]
				_borrow["st"] = 0.0
				return false
			if float(_borrow["st"]) <= delta:
				borrow_log["fade_seen"] = seen
			b.animate(delta, 0.0)
			for mi in b.meshes:
				mi.transparency = s
	if k >= 1.0:
		_borrow["si"] = i + 1
		_borrow["st"] = 0.0
	return false

func _update_borrow(delta: float) -> void:
	if _borrow.is_empty():
		return
	var c = _borrow["car"]
	if c == null or not is_instance_valid(c) or player.down_t > 0.0 or (player.car != null and player.car != c):
		_end_borrow()
		return
	var car: Car = c
	_borrow["t"] += delta
	var t: float = _borrow["t"]
	var sx := -1.0 if _borrow["a_side"] == "L" else 1.0
	match _borrow["stage"]:
		"stop":
			# he steps up to the window on his side while the car slows down gently
			var dd := player._door(car, _borrow["a_side"])
			player.walk_goal = car.global_transform * Vector3(sx * (car.half_w + 0.75), 0.0, float(dd["seat_z"]) - 0.1)
			if car.speed <= 0.05 or t > 8.0 or car.knock != Vector3.ZERO:
				car.speed = 0.0
				borrow_log["stopped"] = car.speed <= 0.05
				_take_from_traffic(car)
				_borrow["stage"] = "walk_up"
				_borrow["t"] = 0.0
		"walk_up":
			var dd := player._door(car, _borrow["a_side"])
			var goal := car.global_transform * Vector3(sx * (car.half_w + 0.75), 0.0, float(dd["seat_z"]) - 0.1)
			player.walk_goal = goal
			if Vector2(goal.x - player.global_position.x, goal.z - player.global_position.z).length() < 0.4 or t > 5.0:
				player.walk_goal = Vector3.INF
				player.face_to = car.global_position
				say(BORROW_ASK, 4.0)
				(borrow_log["said"] as Array).append("ask")
				_borrow["stage"] = "ask"
				_borrow["t"] = 0.0
		"ask":
			if t >= 3.8:
				say(BORROW_YES, 2.5)
				(borrow_log["said"] as Array).append("yes")
				_borrow["stage"] = "yes"
				_borrow["t"] = 0.0
		"yes":
			if t >= 1.4:
				var d: Dictionary = _borrow["d"]
				var b: Person = d["body"]
				var gx := b.global_transform
				b.get_parent().remove_child(b)
				add_child(b)
				b.global_transform = gx
				_borrow["cx"] = car.global_transform
				_borrow["steps"] = _driver_plan(car, _borrow["side"], float(d["hip"]))
				_borrow["si"] = 0
				_borrow["st"] = 0.0
				Sfx.play3d(car, Sfx.v3("door_open"), -6.0, 0.04, 8.0)
				_borrow["stage"] = "out"
				_borrow["t"] = 0.0
		"out":
			var b: Person = (_borrow["d"] as Dictionary)["body"]
			var done := _driver_step(delta)
			var dist := Vector2(b.global_position.x - car.global_position.x, b.global_position.z - car.global_position.z).length()
			borrow_log["driver_d"] = maxf(float(borrow_log["driver_d"]), dist)
			if not _borrow["entered"] and dist > 2.5 and player.busy <= 0.0:
				_borrow["entered"] = true
				player.talking = false
				player.face_to = Vector3.INF
				player.enter(car)
				_enter_msg = "سوار " + car.model_fa + " شدی."
			if done or t > (75.0 if _borrow.has("to_walk") else 20.0):
				if not _borrow["entered"]:
					player.talking = false
					player.enter(car)
				_end_borrow()

func _nearest_car() -> Car:
	var best := 25.0
	var found: Car = null
	var pp := player.global_position
	for list in [cars, traffic, street_parked]:
		for c: Car in list:
			var gp := c.global_position
			var d2 := (gp.x - pp.x) * (gp.x - pp.x) + (gp.z - pp.z) * (gp.z - pp.z)
			if d2 < best:
				best = d2
				found = c
	return found

var quit_presses := 0   # F3: smoke test
func _on_button(id: String) -> void:
	if id != "fire" and id != "horn":
		Sfx.play(self, "ui-click", -10.0)
	if id.begins_with("garage_"):
		garage_press(id.substr(7))
		return
	if id == "quit_game":   # F3: «ذخیره و خروج» in the pause menu (the smoke test only counts it)
		quit_presses += 1
		if OS.get_cmdline_user_args().is_empty():
			if phase == Phase.FREE:
				Progress.save()
			get_tree().quit()
		return
	match id:
		"start", "free":
			# Phase 2 (new story): both title taps open the city; the old undercover case (_start) is
			# kept for the smoke test only.
			if phase == Phase.TITLE:
				ui.show_title(false)
				player.cam.current = true
				title_cam.current = false
				var had := Progress.load_game()
				StoryProps.set_office(Progress.flags.get("office", false))
				if had and Progress.flags.has("hour"):
					day_night.set_hour(float(Progress.flags["hour"]))   # phase 5
				if had:
					say("خوش برگشتی، آرش. کارهای تازه روی نقشه منتظرند.", 4.0)
					_restore_pos()
				else:
					say("تو «آرش» هستی، پیک جوانی که می‌خواهد شرکت پیک خودش را راه بیندازد. از کارهای کوچک شروع کن.", 5.5)
				_start_free()
				if OS.get_cmdline_user_args().is_empty():
					get_tree().create_timer(6.0).timeout.connect(_tutor_begin)   # C3: after the welcome line
		"car":
			if player.busy > 0.0 or not _borrow.is_empty():
				return
			if player.car:
				player.leave()
			else:
				near_car = _nearest_car()
				if _can_borrow(near_car):
					_start_borrow(near_car)   # task 12: a traffic car is asked for, politely
				elif near_car:
					player.enter(near_car)
					_enter_msg = "سوار " + near_car.model_fa + " شدی."   # 10bf: said once he is in the seat
			_update_prompts()
		"fire":
			if player.car == null:
				if phase == Phase.FREE:
					# phase 4 (new story): the button is Niloufar's camera; the old _fire is kept for the old case
					Sfx.play(self, "ui-click", -4.0)
					if not missions.take_photo() and not missions.wants_photo():
						say("دوربین: اینجا چیزی برای عکس گرفتن نیست.", 2.0)
				elif SHOOT_BUTTON:
					_fire()
		"jump":
			player.jump()
		"horn":
			if player.car:
				player.car.honk()
		"radio":
			if player.car:
				var i := (Music.STATIONS.find(ui.station) + 1) % Music.STATIONS.size()
				ui.station = Music.STATIONS[i]
				ui._save_settings()
				ui.set_button_text("radio", "رادیو\n" + Music.STATION_FA[ui.station])
				say("رادیو: " + Music.STATION_FA[ui.station], 1.5)
		"cam":
			if player.car:
				player.toggle_cam()
		"reset":
			if player.car:
				player.car.reset_to_road()
		"action":
			_action()

func _start() -> void:
	phase = Phase.GOTO
	ui.show_title(false)
	player.cam.current = true
	title_cam.current = false
	marker.visible = true
	ui.objective.text = "یک کیف‌قاپ بستهٔ مشتری‌ات را در ضلع شمالی میدان آزادی قاپید. به نشانهٔ زرد برو."
	say("تو «آرش» هستی، پیک شهر. بسته‌ها را سالم و سر وقت می‌رسانی.", 4.5)
	_tutorial()

## Phase 9c: three short hints on the first play only (judges had no idea what the blue marks were).
func _tutorial() -> void:
	var cf := ConfigFile.new()
	cf.load(TouchUI.SETTINGS_PATH)
	if bool(cf.get_value("progress", "tutorial_done", false)) or not OS.get_cmdline_user_args().is_empty():
		return
	cf.set_value("progress", "tutorial_done", true)
	cf.save(TouchUI.SETTINGS_PATH)
	var hints := [
		[5.0, "راهنما: با نیمهٔ چپ صفحه راه برو، با کشیدن نیمهٔ راست دور و برت را ببین."],
		[11.0, "راهنما: کنار هر ماشین یا موتور، دکمهٔ «سوار» ظاهر می‌شود."],
		[17.0, "راهنما: نقشهٔ گوشه را لمس کن؛ نشانه‌های رنگی مأموریت‌ها هستند."],
	]
	for h in hints:
		get_tree().create_timer(h[0]).timeout.connect(func(): say(h[1], 5.0))

func _action() -> void:
	if phase == Phase.FAILED:
		get_tree().reload_current_scene()
		return
	if phase == Phase.FIND and focus_npc:
		if focus_npc.is_suspect:
			phase = Phase.CHASE
			suspect.flee(player)
			ui.objective.text = "خودش است! فرار کرد. دنبالش برو و بسته را پس بگیر."
			say("آهای! بستهٔ مشتری را پس بده!", 2.0)
			for n in npcs:
				if n != suspect and n.global_position.distance_to(player.global_position) < 20.0:
					n.panic(3.0)
		else:
			penalty += 10.0
			say("اشتباه بود؛ این یک شهروند عادی است. (۱۰ ثانیه جریمه)", 3.0)
	elif phase == Phase.CHASE and suspect.global_position.distance_to(player.global_position) < 2.4 and player.car == null:
		phase = Phase.DONE
		Sfx.play(self, "mission-success", -3.0)
		suspect.recover()
		ui.set_button_visible("action", false)
		ui.objective.text = "مأموریت انجام شد."
		say("بسته را پس گرفتی. زمان: " + _clock(mission_time + penalty) + "\nچهار مأموریت تازه روی نقشه منتظر توست.", 5.0)
		_free_t = 5.0

## v9.3 gate 3: free roam on the real map, with the four new jobs (Missions).
func _start_free() -> void:
	phase = Phase.FREE
	marker.visible = false
	ui.set_button_visible("action", false)
	ui.timer_lbl.text = ""
	ui.objective.text = "گشت آزاد: به یکی از نشانه‌های آبی روی نقشه برو."
	Progress.changed = true
	ui.set_button_text("fire", "دوربین")
	missions.open()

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
			ui.objective.text = "کیف‌قاپ ترسید و فرار کرد. بهش برس و بسته را پس بگیر."
		return
	if hit == suspect and phase == Phase.CHASE:
		suspect.stun(2.5)
		say("کیف‌قاپ زمین خورد. زود بسته را پس بگیر!", 2.0)
	elif hit != suspect:
		phase = Phase.FAILED
		Sfx.play(self, "mission-fail", -3.0)
		hit.stun(999.0)
		say("به یک شهروند شلیک کردی. مأموریت ناموفق بود.", 99.0)
		ui.set_button_text("action", "از نو")
		ui.set_button_visible("action", true)
	else:
		say("هنوز مطمئن نیستی خودش است. اول شناسایی کن.", 2.5)

func _on_damaged(level: int, c: Car) -> void:
	if c != player.car:
		return
	if c.is_bike:
		# Phase 9a: a motorbike has no body panels or headlamp cluster to dent (owner)
		match level:
			1: say("موتور خط و خش برداشت.", 2.0)
			2: say("گلگیر و دسته‌ی موتور ضربه خورد.", 2.5)
			3: say("موتور بد کار می‌کند و کند شده. تعمیرگاه (آچار) روی نقشه است.", 3.5)
			4: say("موتور خاموش شد. تعمیرگاه یا یک وسیله‌ی دیگر.", 3.5)
		return
	match level:
		1: say("ماشین خط و خش برداشت.", 2.0)
		2: say("بدنه فرو رفت و یک چراغ شکست.", 2.5)
		3: say("موتور دود می‌کند؛ ماشین کند شده و فرمان می‌کشد. تعمیرگاه (آچار) روی نقشه است.", 3.5)
		4: say("موتور خاموش شد. تعمیرگاه یا یک ماشین دیگر.", 3.5)

## Ground under a car (v8 soft obstacles): 0 road (or open city), 1 raised walk/kerb, 2 lawn,
## 3 flower bed (park edge band and avenue medians).
func surface_at(p: Vector3) -> int:
	for deg in Geo.AVENUES:
		var a := deg_to_rad(deg)
		var dir := Vector3(cos(a), 0, -sin(a))
		var start := Geo.ring_point(a, Geo.ROAD_W - 2.0)
		var rel := p - start
		var along := rel.x * dir.x + rel.z * dir.z
		if along < 2.0 or along > Geo.AVENUE_LEN:
			continue
		var lat := absf(rel.x * -dir.z + rel.z * dir.x)
		if lat < Geo.AVENUE_W * 0.5:
			if along > 14.0 and lat < 0.8:
				return 3
			return 1 if along > 12.0 and lat < 1.2 else 0
		if lat < Geo.AVENUE_W * 0.5 + 6.0:
			return 1
	var g := _grow_of(p)
	if g < -4.6:
		return 2
	if g < -3.0:
		return 3
	if g < 0.0:
		return 1
	if g < Geo.ROAD_W:
		return 0
	if g < Geo.ROAD_W + Geo.WALK_W:
		return 1
	return 0

var _crush: MultiMeshInstance3D
var _crush_n := 0
var _crush_last := Vector3(1e9, 0, 0)

## Flattened flowers where a car drove over a bed: up to 96 dark patches, one draw call.
func crush_flowers(xf: Transform3D) -> void:
	if xf.origin.distance_squared_to(_crush_last) < 1.0:
		return
	_crush_last = xf.origin
	if _crush == null:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.instance_count = 96
		mm.visible_instance_count = 0
		var q := PlaneMesh.new()
		q.size = Vector2(1.9, 1.5)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.30, 0.31, 0.17, 0.85)
		m.roughness = 1.0
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var soft := GradientTexture2D.new()
		soft.fill = GradientTexture2D.FILL_RADIAL
		soft.fill_from = Vector2(0.5, 0.5)
		soft.fill_to = Vector2(1.0, 0.5)
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 1))
		gr.set_color(1, Color(1, 1, 1, 0))
		soft.gradient = gr
		m.albedo_texture = soft
		q.material = m
		mm.mesh = q
		_crush = MultiMeshInstance3D.new()
		_crush.name = "FlowerCrush"
		_crush.multimesh = mm
		_crush.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_crush)
	var mm2 := _crush.multimesh
	var y := 0.145 if _grow_of(xf.origin) > 0.0 else 0.075
	var t := Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y), Vector3(xf.origin.x, y, xf.origin.z))
	mm2.set_instance_transform(_crush_n % 96, t)
	_crush_n += 1
	mm2.visible_instance_count = mini(_crush_n, 96)

## Nearest lane transform for the reset button: an avenue lane if the car is on an avenue,
## otherwise the ring road (middle lane), facing the way the car was roughly heading.
func road_reset(xf: Transform3D) -> Transform3D:
	var p := xf.origin
	var fwd := -xf.basis.z
	for deg in Geo.AVENUES:
		var a := deg_to_rad(deg)
		var dir := Vector3(cos(a), 0, -sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var start := Geo.ring_point(a, Geo.ROAD_W - 2.0)
		var along := (p - start).dot(dir)
		var lat := (p - start).dot(side)
		if along > 20.0 and along < Geo.AVENUE_LEN - 5.0 and absf(lat) < Geo.AVENUE_W * 0.5 + 8.0:
			var s := signf(lat) if lat != 0.0 else 1.0
			var q := start + dir * along + side * s * clampf(absf(lat), 4.0, Geo.AVENUE_W * 0.5 - 2.5)
			var f := dir if fwd.dot(dir) >= 0.0 else -dir
			return Transform3D(Basis.looking_at(f, Vector3.UP), q)
	var g := clampf(_grow_of(p), 0.0, Geo.ROAD_W)
	var ang := atan2(-p.z / (Geo.PARK_RZ + g), p.x / (Geo.PARK_RX + g))
	var lane := clampf(g, 4.0, Geo.ROAD_W - 4.0)
	var t := Geo.ring_tangent(ang, lane)
	if fwd.dot(t) < 0.0:
		t = -t
	return Transform3D(Basis.looking_at(t, Vector3.UP), Geo.ring_point(ang, lane))

## Traffic asks whether something is right in front of it.
## No allocation: this runs for every traffic car on every update (phone: CPU bound).
func blocked_ahead(c: Car) -> bool:
	var fwd := -c.global_transform.basis.z
	var pos := c.global_position
	if _ahead(pos, fwd, player.global_position):
		return true
	for t in traffic:
		# another lane cannot block, unless that car was knocked out of it
		if t == c or (t.lane_grow != c.lane_grow and t.rejoin >= 1.0 and c.rejoin >= 1.0):
			continue
		if _ahead(pos, fwd, t.global_position):
			return true
	return false

## Phase 10v2 (queues): the nearest thing ahead in this car's lane within LEAD_M, as
## Vector3(distance, its speed, 1 if it is the player else 0); x is -1 when the way is clear.
const LEAD_M := 22.0
func lead_ahead(c: Car) -> Vector3:
	var fwd := -c.global_transform.basis.z
	var pos := c.global_position
	var best := Vector3(-1.0, 0.0, 0.0)
	# 10bv (owner's phone: a street car drove straight through his car standing across the lane): the
	# player, his car and any car he left in the road block by lane width, not only dead ahead
	var dp := _block_dist(pos, fwd, player.global_position, 2.6 if player.car else 1.4)
	if dp >= 0.0:
		best = Vector3(dp, absf(player.car.speed) if player.car else 0.0, 1.0)
	# 10bw (phone: cars 5.0 ms worst frame): the parked / abandoned cars near the player are collected
	# once per physics frame (_lead_grid_update), not looped over in full for every traffic car
	_lead_grid_update()
	for pc: Car in _lead_blockers:
		if pc == c:
			continue
		var dpc := _block_dist(pos, fwd, pc.global_position, 2.6)
		if dpc >= 0.0 and (best.x < 0.0 or dpc < best.x):
			best = Vector3(dpc, 0.0, 1.0)
	# Phase 10ac: only the traffic in the 3x3 grid cells (LEAD_M wide) around this car, instead of all
	# of it for every car (O(n^2)); phone at Azadi showed cars ~5-7 ms/frame.
	var cx := floori(pos.x / LEAD_M)
	var cz := floori(pos.z / LEAD_M)
	for gx in range(cx - 1, cx + 2):
		for gz in range(cz - 1, cz + 2):
			var cell: Array = _lead_grid.get(Vector2i(gx, gz), [])
			for t: Car in cell:
				if t == c or (t.lane_grow != c.lane_grow and t.rejoin >= 1.0 and c.rejoin >= 1.0):
					continue
				var d := _ahead_dist(pos, fwd, t.global_position)
				if d >= 0.0 and (best.x < 0.0 or d < best.x):
					best = Vector3(d, maxf(t.speed, 0.0), 0.0)
	return best

var _lead_grid := {}
var _lead_grid_frame := -1
## 10bw: the non-traffic cars (parked, left in the road) within LEAD_BLOCK_M of the player, this frame.
var _lead_blockers: Array[Car] = []
const LEAD_BLOCK_M := 80.0   # a street car farther than this from the player is never near one of them

## Phase 10ac: traffic bucketed by LEAD_M cells, rebuilt once per physics frame on first use.
func _lead_grid_update() -> void:
	var f := Engine.get_physics_frames()
	if f == _lead_grid_frame:
		return
	_lead_grid_frame = f
	_lead_grid.clear()
	_lead_blockers.clear()
	var pp := player.global_position
	for pc: Car in cars:
		if not is_instance_valid(pc) or pc.mode == Car.Mode.TRAFFIC or pc == player.car:
			continue
		if pc.global_position.distance_squared_to(pp) < LEAD_BLOCK_M * LEAD_BLOCK_M:
			_lead_blockers.append(pc)
	for t in traffic:
		if not is_instance_valid(t):
			continue
		var p := t.global_position
		var k := Vector2i(floori(p.x / LEAD_M), floori(p.z / LEAD_M))
		if _lead_grid.has(k):
			(_lead_grid[k] as Array).append(t)
		else:
			_lead_grid[k] = [t]

static func _ahead_dist(pos: Vector3, fwd: Vector3, o: Vector3) -> float:
	var dx := o.x - pos.x
	var dz := o.z - pos.z
	var d2 := dx * dx + dz * dz
	if d2 > LEAD_M * LEAD_M or d2 < 0.01:
		return -1.0
	var d := sqrt(d2)
	return d if fwd.x * dx + fwd.z * dz > 0.9 * d else -1.0

## 10bv: distance along the lane to something within half_w of the car's path, or -1.
static func _block_dist(pos: Vector3, fwd: Vector3, o: Vector3, half_w: float) -> float:
	var dx := o.x - pos.x
	var dz := o.z - pos.z
	if dx * dx + dz * dz > LEAD_M * LEAD_M:
		return -1.0
	var along := fwd.x * dx + fwd.z * dz
	if along <= 0.5:
		return -1.0
	var lat := absf(fwd.x * dz - fwd.z * dx)
	return along if lat < half_w else -1.0

static func _ahead(pos: Vector3, fwd: Vector3, o: Vector3) -> bool:
	var dx := o.x - pos.x
	var dz := o.z - pos.z
	var d2 := dx * dx + dz * dz
	if d2 > 100.0 or d2 < 0.01:
		return false
	return fwd.x * dx + fwd.z * dz > 0.85 * sqrt(d2)

# ---------------------------------------------------------------- testing hooks


## Waits until the player's getting-in sequence reaches step kind `kind` and has run `frac` of it.
func _until_step(kind: String, frac: float) -> void:
	for i in 900:
		if player.busy <= 0.0:
			return
		var st: Dictionary = player._steps[player._tr["i"]]
		if st["k"] == kind and float(player._tr["t"]) >= float(st["t"]) * frac:
			return
		await get_tree().physics_frame


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _wait_bakes() -> void:
	for i in 400:
		if streamer._bake_q.is_empty() and streamer._bake_file == "":
			break
		await get_tree().process_frame
	print("SHOTS bakes done: %d tiles baked" % streamer.bake_count)

## Grow (metres beyond the park edge) of the ellipse through p, by bisection.
func _grow_of(p: Vector3) -> float:
	var lo := -Geo.PARK_RZ + 0.1
	var hi := 3000.0
	for i in 26:
		var g := (lo + hi) * 0.5
		var e := pow(p.x / (Geo.PARK_RX + g), 2) + pow(p.z / (Geo.PARK_RZ + g), 2)
		if e > 1.0:
			lo = g
		else:
			hi = g
	return (lo + hi) * 0.5

## Where a car centre is: "road", "park", "walk" (outer or avenue sidewalk) or "median".
func _zone(p: Vector3) -> String:
	for deg in Geo.AVENUES:
		var a := deg_to_rad(deg)
		var dir := Vector3(cos(a), 0, -sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var start := Geo.ring_point(a, Geo.ROAD_W - 2.0)
		var along := (p - start).dot(dir)
		var lat := absf((p - start).dot(side))
		if along > -8.0 and along < Geo.AVENUE_LEN and lat < Geo.AVENUE_W * 0.5:
			return "median" if along > 12.0 and lat < 1.2 else "road"  # includes the avenue mouth
		if along > 2.0 and along < Geo.AVENUE_LEN:
			if lat < Geo.AVENUE_W * 0.5:
				return "median" if along > 12.0 and lat < 1.2 else "road"
			if lat < Geo.AVENUE_W * 0.5 + 6.0:
				return "walk"
	var g := _grow_of(p)
	if g < 0.0:
		return "park"
	if g > Geo.ROAD_W:
		return "walk"
	return "road"


func _tile_rect(file: String) -> Array:
	for t in streamer.index["tiles"]:
		if t["file"] == file:
			return t["rect"]
	return [0, 0, 0, 0]


const ROLL_SWEEP_MODELS := ["pride", "paykan", "paykan_pickup", "tondar", "206", "405", "pars", "samand", "taxi_sk"]
const ROLL_RATE_OLD := 0.812   # build 297 (1898496): 526 of 648 tries


## Phase 10cj step 2 smoke: one line per new model (models_sk, models_muse): it builds, its body is
## its real length (front to back along Z) and not wider than long, a model with its own wheels has two
## at the front (-Z), it drives, and its top speed is the owner's. Then the traffic rules.
const EXTRA_TOP := {"paykan": 120, "citybus": 85, "garbage": 80, "ambulance": 140, "firetruck": 140,
	"p3008": 200, "fairlady": 210, "dodge": 320, "vgt": 330}

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _process(delta: float) -> void:
	if not Profiler.on:
		_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_timed(delta)
	Profiler.add("main", Time.get_ticks_usec() - t0)

# ---------------------------------------------------------------- Phase 10aq: tests live in their own files

## Phase 10aq: main.gd was split by job. The game stays here; the CPU bench and the dev shots are in
## main_bench.gd (extends this file) and the smoke test with its checks in main_tests.gd (extends
## main_bench.gd), which is the script main.tscn runs. These stubs are what the command-line switches call;
## the subclasses replace them. Behaviour and the save format did not change.
func _shots(_dir: String) -> void:
	await get_tree().process_frame

func _shots93_only(_dir: String) -> void:
	await get_tree().process_frame

func _smoke() -> void:
	await get_tree().process_frame

func bench() -> String:
	await get_tree().process_frame
	return ""
