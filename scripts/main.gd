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

func _ready() -> void:
	# Touch the Progress class once on the main thread before any threaded loading starts
	# (bisect: first touching it from the HUD during loading crashed on an Adreno phone).
	Progress.reset()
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
	if prev_boot != "" and (stats_on or BootTrace.prev_last != ""):
		var pl := Label.new()
		pl.text = prev_boot
		pl.add_theme_font_override("font", load("res://fonts/Vazirmatn-Bold.ttf"))
		pl.add_theme_font_size_override("font_size", 14)
		pl.position = Vector2(16, 16)
		pl.size = Vector2(1240, 600)
		pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		loading.add_child(pl)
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
	get_viewport().scaling_3d_scale = maxf(_base_scale * _dyn * _tier_scale, MIN_SCALE)
	_auto_fallback(avg)

## Phase 10o (lag fallbacks): graphics level 0 = automatic, 1 = low, 2 = medium, 3 = high (from the settings).
## high: sun shadows over 80 m and MSAA 2x; medium: shadows over 50 m, no MSAA; low: no sun shadows, no MSAA.
## Automatic starts at high; on a phone, when the dynamic scale is already at its floor and frames still take
## longer than 1/30 s for 5 seconds in a row, it drops one level (never below low, never back up by itself).
var _quality := 0
var _auto_tier := 3
var _slow_s := 0
var _sun_ref: DirectionalLight3D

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

func _apply_tier(t: int) -> void:
	if _sun_ref:
		_sun_ref.directional_shadow_max_distance = 80.0 if t >= 3 else 50.0
	if day_night:
		day_night.shadows_allowed = t >= 2
		day_night._apply()
	# Phase 10p: the low level also halves the street traffic and the sidewalk walkers
	_low_density = t <= 1
	_apply_density()
	# Phase 10r (owner, build 192: the levels looked the same): the levels also change the 3D render
	# scale (phones) and how early meshes drop to their simpler LODs
	_tier_scale = [1.0, 0.8, 0.9, 1.0][clampi(t, 0, 3)]
	get_viewport().mesh_lod_threshold = [1.0, 4.0, 2.0, 1.0][clampi(t, 0, 3)]
	if OS.has_feature("mobile") and not BootTrace.render_is_off("scale"):
		get_viewport().scaling_3d_scale = maxf(_base_scale * _dyn * _tier_scale, MIN_SCALE)
	get_viewport().msaa_3d = Viewport.MSAA_2X if t >= 3 else Viewport.MSAA_DISABLED
	# Phase 10y (roadmap 2-1, 2-2): draw distance of streamed buildings, trees and props, and a frame
	# cap for steadier frames (low 30, medium 45, high 60 FPS); headless smoke keeps its own pace
	if streamer:
		streamer.set_range_scale([1.0, 0.7, 0.85, 1.0][clampi(t, 0, 3)])
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = [60, 30, 45, 60][clampi(t, 0, 3)]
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
	# Light addendum: ACES with balanced exposure so the white travertine and facades do not burn out.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95   # 1.05 left ACES ~12% brighter than Filmic and paled the sidewalks and white cars
	env.tonemap_white = 6.0
	# Light warm haze that thickens toward the Alborz and glows around the sun
	env.fog_enabled = true
	# Phase 10ao (owner's pack images): warmer, more orange haze toward the sun and a little more of it
	# in the distance (same fog pass, only values: nothing new for the GL Compatibility renderer)
	env.fog_light_color = Color(0.92, 0.72, 0.58)   # was 0.86, 0.74, 0.67 (the panorama's horizon row)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.5
	env.fog_density = 0.00008
	env.fog_sky_affect = 0.15
	env.fog_height = 250.0
	env.fog_height_density = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06   # 10ao: a little deeper shade under the low sun (was 1.03)
	env.adjustment_saturation = 1.0   # 10ao: 0.95 -> 1.0 for the sunset colours; still under the old 1.12 the owner found too strong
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
	sun.directional_shadow_max_distance = 80.0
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
		_set_range(c, 160.0)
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
			_set_range(c, 160.0)

## Phase 10cj step 7: the owner's road centre barrier («Urban Road Center Barrier», Graphend, Sketchfab
## Standard, 544 tris) down the four avenue medians, 1 m off the centre line (clear of the median trees),
## at half size (2.2 m panels, 1.25 m high). MultiMesh chunks of 16 panels, each drawn within 170 m.
const BARRIER_GLB := "res://assets/models_sk/road_barrier.glb"
const BARRIER_K := 0.5
var barrier_count := 0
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
	for deg in Geo.AVENUES:
		var a := deg_to_rad(deg)
		var dir := Vector3(cos(a), 0, -sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var start := Geo.ring_point(a, Geo.ROAD_W - 2.0) + side * 1.0
		var xs: Array[Transform3D] = []
		var d := 16.0
		while d < Geo.AVENUE_LEN - 4.0:
			# the model's panel runs along its x: turn x onto the avenue
			xs.append(Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)), start + dir * (d + step * 0.5) + Vector3(0, 0.12, 0)))
			d += step
		var i := 0
		while i < xs.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = panel
			var n := mini(16, xs.size() - i)
			mm.instance_count = n
			for j in n:
				mm.set_instance_transform(j, xs[i + j])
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
		_set_range(c, 160.0)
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
		_set_range(c, 160.0)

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
		_set_range(c, 150.0)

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
		_set_range(c, 160.0)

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
		_set_range(c, 200.0 if heavy else 160.0)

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
	if c == null or c.damage_level == 0 or c.global_position.distance_to(GARAGE_POS) > 4.0 or absf(c.speed) > 3.0:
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

## Phase 5: 15 thousand toman per damage stage (a motorbike or bicycle half of that).
static func repair_cost(c: Car) -> int:
	var per := 8 if c.is_bike else 15
	return per * maxi(c.damage_level, 1)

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
	var p := player.car.global_position if player.car else player.global_position
	Progress.flags["px"] = snappedf(p.x, 0.1)
	Progress.flags["py"] = snappedf(p.y, 0.1)
	Progress.flags["pz"] = snappedf(p.z, 0.1)

## Phase 10ag: back on foot where the last save left him (on foot where his car was).
func _restore_pos() -> void:
	if not (Progress.flags.has("px") and Progress.flags.has("pz")):
		return
	var p := Vector3(float(Progress.flags["px"]), float(Progress.flags.get("py", 0.0)), float(Progress.flags["pz"]))
	if absf(p.x) > 20000.0 or absf(p.z) > 20000.0 or p.y < -5.0:
		return
	player.global_position = p + Vector3(0, 0.6, 0)
	player.velocity = Vector3.ZERO

func _process_timed(delta: float) -> void:
	_dynamic_scale(delta)
	_remember_pos(delta)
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

func _update_prompts() -> void:
	ui.set_drive_mode(player.car != null)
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
			if n.state == Npc.State.ARRESTED or n.state == Npc.State.DOWN:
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
	_set_range(c, 160.0)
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
	borrow_log = {"car": c, "stopped": false, "said": [], "driver_d": 0.0}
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
			r.lane_angle = c.lane_angle + PI   # ring car: the far side of the square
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
		"walk":
			var a: Vector3 = st["a"]
			var p: Vector3 = st["b"]
			b.global_position = cx * a.lerp(p, k)
			var dir := cx.basis * (p - a)
			if dir.length() > 0.05:
				b.global_rotation.y = lerp_angle(b.global_rotation.y, atan2(-dir.x, -dir.z), clampf(delta * 8.0, 0.0, 1.0))
			b.animate(delta, 1.0)
			if st.get("close", false):
				CarModels.set_door(c.visual, side, 1.0 - s)
				if k >= 1.0:
					Sfx.play3d(c, Sfx.v3("door_close"), -6.0, 0.04, 8.0)
		"fade":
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
			var done := _driver_step(delta)
			var b: Person = (_borrow["d"] as Dictionary)["body"]
			var dist := Vector2(b.global_position.x - car.global_position.x, b.global_position.z - car.global_position.z).length()
			borrow_log["driver_d"] = maxf(float(borrow_log["driver_d"]), dist)
			if not _borrow["entered"] and dist > 2.5 and player.busy <= 0.0:
				_borrow["entered"] = true
				player.talking = false
				player.face_to = Vector3.INF
				player.enter(car)
				_enter_msg = "سوار " + car.model_fa + " شدی."
			if done or t > 20.0:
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

func _on_button(id: String) -> void:
	if id != "fire" and id != "horn":
		Sfx.play(self, "ui-click", -10.0)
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
				else:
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
		suspect.arrest()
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

## Waits until the player's getting-in sequence reaches step kind `kind` and has run `frac` of it.
func _until_step(kind: String, frac: float) -> void:
	for i in 900:
		if player.busy <= 0.0:
			return
		var st: Dictionary = player._steps[player._tr["i"]]
		if st["k"] == kind and float(player._tr["t"]) >= float(st["t"]) * frac:
			return
		await get_tree().physics_frame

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

## Physics acceptance (v6 stage 1), simulated at 60 Hz without rendering: 3 minutes of hard
## driving round the ring and up the avenues must never put the car's centre on a kerb-guarded
## zone; a car aimed at a trunk and at a lamp pole must stop in front of it.
func _drive_test() -> String:
	var c := cars[3]
	var dt := 1.0 / 60.0
	var a0 := deg_to_rad(-60.0)
	c.global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(a0, 13.0), Vector3.UP), Geo.ring_point(a0, 13.0))
	c.speed = 0.0
	var bad := 0
	var worst := ""
	var hits := 0
	var path := 0.0
	var last := c.global_position
	# A driver that follows the road but keeps swerving into the kerbs on purpose: 150 s round
	# the ring (target lane swings from the park kerb to the sidewalk kerb), then 30 s up the
	# west avenue weaving from sidewalk to median.
	var av := deg_to_rad(180.0)
	var av_dir := Vector3(cos(av), 0, -sin(av))
	var av_side := Vector3(-av_dir.z, 0, av_dir.x)
	var av_start := Geo.ring_point(av, Geo.ROAD_W - 2.0)
	for i in 180 * 60:
		var t := i * dt
		if i == 150 * 60:
			c.global_transform = Transform3D(Basis.looking_at(av_dir, Vector3.UP), av_start + av_dir * 20.0 + av_side * 7.0)
			c.speed = 0.0
			last = c.global_position
		var p := c.global_position
		var want: Vector3
		if t < 150.0:
			var g := _grow_of(p)
			var ang := atan2(-p.z / (Geo.PARK_RZ + g), p.x / (Geo.PARK_RX + g))
			var target := Geo.ROAD_W * 0.5 + sin(t * 0.45) * (Geo.ROAD_W * 0.5 - 2.0)   # v8: no kerb walls, so swerve lane to lane
			var n := Vector3(p.x / pow(Geo.PARK_RX + g, 2), 0, p.z / pow(Geo.PARK_RZ + g, 2)).normalized()
			want = (Geo.ring_tangent(ang, g) + n * clampf((target - g) * 0.08, -0.8, 0.8)).normalized()
		else:
			var lat := (p - av_start).dot(av_side)
			var tl := 3.0 + (sin(t * 0.6) * 0.5 + 0.5) * (Geo.AVENUE_W * 0.5 - 5.0)
			want = (av_dir + av_side * clampf((tl - lat) * 0.1, -0.8, 0.8)).normalized()
		var f := -c.global_transform.basis.z
		var st := clampf(-atan2(f.cross(want).y, f.dot(want)) * 2.5, -1.0, 1.0)
		var thr := 1.0 if c.speed < 16.0 else 0.0
		c.drive(thr, st, dt)
		if c.get_slide_collision_count() > 0:
			hits += 1
		path += c.global_position.distance_to(last)
		last = c.global_position
		var z := _zone(c.global_position)
		if z != "road":
			bad += 1
			worst = "%s at %s t=%.1f" % [z, str(c.global_position), t]
		if absf(c.global_rotation.x) > 0.01 or absf(c.global_rotation.z) > 0.01 or absf(c.global_position.y) > 0.01:
			return "car tipped at t=%.1f" % t
	print("DRIVE 180s: %.0f m driven, frames touching an obstacle=%d, frames off the road (kerb/flowers/lawn, now allowed)=%d" % [path, hits, bad])
	if path < 400.0:
		return "drive test car got stuck (%.0f m)" % path
	print("DRIVE damage after 180 s: level %d, health %.0f" % [c.damage_level, c.health])
	c.repair()
	# trunk and pole: aim at them from 8 m inside the park / on the sidewalk
	var targets := {}
	for n in ["TrunkBodies", "LampPoles"]:
		var b := find_child(n, true, false) as StaticBody3D
		if b == null or b.get_child_count() == 0:
			return "no " + n
		targets[n] = (b.get_child(b.get_child_count() / 2) as CollisionShape3D).global_position
	# kerbs off for this part, so only the trunk or pole itself can stop the car
	c.collision_mask = 1 | 2
	for n in targets:
		var tp: Vector3 = targets[n]
		tp.y = 0.0
		var ang := atan2(-tp.z / Geo.PARK_RZ, tp.x / Geo.PARK_RX)
		var from := tp + Geo.ring_tangent(ang, 0.0) * 8.0  # along the row, away from walls
		c.global_transform = Transform3D(Basis.looking_at(tp - from, Vector3.UP), from)
		c.speed = 0.0
		c.repair()
		for i in 240:
			c.drive(1.0, 0.0, dt)
		var d := Vector2(c.global_position.x - tp.x, c.global_position.z - tp.z).length()
		var need: float = CarModels.spec(c.model)["len"] * 0.5
		print("DRIVE %s: stopped %.2f m from it (half length %.2f)" % [n, d, need])
		if d < need or d > need + 1.0:
			return "%s: stopped at %.2f m, expected just in front of it" % [n, d]
	c.collision_mask = 1 | 2 | City.LAYER_KERB
	# v8 acceptance 1: a medium-speed hit on the park-edge flower bed slows the car, never stops it.
	c.repair()
	var fa := deg_to_rad(-100.0)
	var fp := Geo.ring_point(fa, 3.0)
	var inward := -Vector3(fp.x / pow(Geo.PARK_RX + 3.0, 2), 0, fp.z / pow(Geo.PARK_RZ + 3.0, 2)).normalized()
	var fdir := (Geo.ring_tangent(fa, 3.0) * 0.8 + inward * 0.6).normalized()
	c.global_transform = Transform3D(Basis.looking_at(fdir, Vector3.UP), fp)
	c.speed = 12.0
	var on_flowers := 0
	var min_sp := 99.0
	var f0 := c.global_position
	for i in 90:
		c.drive(0.4, 0.0, dt)
		if c.surf == 3:
			on_flowers += 1
			min_sp = minf(min_sp, c.speed)
	var fmoved := c.global_position.distance_to(f0)
	print("FLOWERBED: 12 m/s at 37 deg: %d frames on flowers, slowest %.1f m/s there, moved %.1f m in 1.5 s, end %.1f m/s" % [on_flowers, min_sp, fmoved, c.speed])
	if on_flowers == 0:
		return "flowerbed test never reached the bed"
	if min_sp < 3.0 or fmoved < 8.0:
		return "flowerbed stopped the car"
	# v9: light hits never kill the engine: twelve 6 m/s bumps leave the car at stage 2 or less.
	c.repair()
	for k in 12:
		c.take_hit(6.0, c.global_transform * Vector3(0.6, 0.7, -c.half_l))
	print("DAMAGE: twelve light hits -> stage %d, health %.0f, %d vertices dented" % [c.damage_level, c.health, c.dents])
	if c.damage_level > 2 or c.dents == 0:
		return "light hits killed the engine or made no dent"
	c.repair()
	if c.damage_level != 0 or (c.visual.get_node("Body") as MeshInstance3D).has_meta("orig_mesh"):
		return "repair did not restore the car"
	# Hard hits in a row (lamp pole, 13 m/s, head-on) take the car through the stages to a dead engine.
	var pole := find_child("LampPoles", true, false) as StaticBody3D
	var pp := (pole.get_child(pole.get_child_count() / 3) as CollisionShape3D).global_position
	pp.y = 0.0
	var pang := atan2(-pp.z / Geo.PARK_RZ, pp.x / Geo.PARK_RX)
	var levels := []
	for k in 5:
		if c.dead:
			break
		var from := pp + Geo.ring_tangent(pang, 0.0) * 6.0
		c.global_transform = Transform3D(Basis.looking_at(pp - from, Vector3.UP), from)
		c.speed = 13.0
		for i in 60:
			c.drive(0.0, 0.0, dt)
		levels.append(c.damage_level)
	c.global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(a0, 13.0), Vector3.UP), Geo.ring_point(a0, 13.0))
	c.speed = 0.0
	for i in 60:
		c.drive(1.0, 0.0, dt)
	print("DAMAGE: levels after hits %s, health %.0f, speed after 1 s full throttle %.2f m/s" % [str(levels), c.health, c.speed])
	# v9: by energy, ~12 m/s pole hits: the engine survives two, dies within five, stage 3 comes first
	if levels.size() < 3 or levels[-1] < 4 or not levels.has(3) or absf(c.speed) > 0.01:
		return "hard hits did not go through stage 3 and then kill the engine"
	c.repair()
	c.speed = 0.0
	# v9.3: every model at stage 2+: windscreen found and cracked, one headlight broken; dent time
	var seen := {}
	for pc: Car in cars:
		if seen.has(pc.model):
			continue
		seen[pc.model] = true
		pc.repair()
		for k in 4:
			pc.take_hit(12.0, pc.global_transform * Vector3(-0.6, 0.7, -pc.half_l))
		print("DAMAGE93 %s: stage %d, windscreen triangles cracked %d, headlight triangles broken %d, slowest dent %.2f ms (CI CPU), bent wheel %s" % [
			pc.model, pc.damage_level, pc.cracked, pc.lamp_broken, pc.dent_ms, pc.visual.has_meta("bent")])
		pc.repair()
		if pc.lamp_broken != 0 or pc.cracked != 0:
			return "repair left glass or lamp broken"
	return ""

## Phase 10v2: a ring car eases in behind a stopped one in its lane and waits in the queue
## (stops 5-10 m from its centre, never touches it).
func _queue_test() -> String:
	var lead: Car = null
	var fol: Car = null
	for t in traffic:
		if t.path.size() < 2 and not street_cars.has(t) and t.mode == Car.Mode.TRAFFIC:
			if lead == null:
				lead = t
			elif t.lane_grow == lead.lane_grow:
				fol = t
				break
	if lead == null or fol == null:
		return "queue test: no two ring cars in one lane"
	var keep_cruise := lead.cruise
	var lg := lead.lane_grow
	var r := (Geo.PARK_RX + lg + Geo.PARK_RZ + lg) * 0.5
	lead.cruise = 0.0
	lead.speed = 0.0
	fol.lane_angle = lead.lane_angle - 32.0 / r
	fol.global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(fol.lane_angle, lg), Vector3.UP), Geo.ring_point(fol.lane_angle, lg))
	fol.speed = fol.cruise
	fol.rejoin = 1.0
	var others: Array[Car] = []
	for t in traffic:
		if t != lead and t != fol:
			others.append(t)
			fol.add_collision_exception_with(t)
			lead.add_collision_exception_with(t)
	var closest := 99.0
	# Phase 10am: up to 3 s more while the follower is still creeping in (with the 2 s shorter
	# get-out the ring pair picked here changed and one still rolled at 0.6 m/s at frame 360)
	for i in 540:
		await get_tree().physics_frame
		lead.speed = 0.0
		closest = minf(closest, fol.global_position.distance_to(lead.global_position))
		if i >= 359 and fol.speed <= 0.3:
			break
	var gap := fol.global_position.distance_to(lead.global_position)
	print("QUEUE: follower stopped %.1f m behind (closest %.1f), speed %.1f m/s" % [gap, closest, fol.speed])
	for t in others:
		fol.remove_collision_exception_with(t)
		lead.remove_collision_exception_with(t)
	lead.cruise = keep_cruise
	if gap < 5.0 or gap > 10.0 or closest < 5.0 or fol.speed > 0.5:
		return "queue test: follower did not line up (gap %.1f m)" % gap
	return ""

## Car-vs-car impact (v6 stage 1, owner: "when I hit cars they just stop"): the 405 rams a parked
## car at full throttle; the parked car must be shoved and turned, the 405 must lose speed and not
## pass through. Then a shoved traffic car must ease back into its lane.
## Phase 10bg: speed-dependent steering. No frame awaits (they shifted the crash test's timing):
## the car is stepped by hand on a straight, then put back where it was.
func _steer_test() -> String:
	var c: Car = cars[3]
	var keep := c.global_transform
	var keep_dmg: int = c.damage_level
	c.damage_level = 0   # a bent wheel from the crash test would pull and shake the steering
	var keep_mode := c.mode
	c.mode = Car.Mode.PLAYER   # a parked or traffic car's wheels follow its turn rate instead
	c.no_tip = true
	var dt := 1.0 / 60.0
	var out := ""
	# slow: full lock reached within about a sixth of a second
	c.speed = 3.0
	c.steer = 0.0
	c.yaw_rate = 0.0
	for i in 12:
		c.drive(0.0, 1.0, dt)
		c.speed = 3.0
		c.global_transform = keep   # stay put: no kerb or car hit (they bend the wheel) during the test
		c.damage_level = 0
	var slow := c.steer
	# fast: one frame moves the wheel at most 4/60 plus a little, and the lock stops near 80%
	c.speed = c.MAX_SPEED
	c.steer = 0.0
	c.yaw_rate = 0.0
	c.drive(0.0, 1.0, dt)
	c.speed = c.MAX_SPEED
	var first := c.steer
	for i in 90:
		c.drive(0.0, 1.0, dt)
		c.speed = c.MAX_SPEED
		c.global_transform = keep
		c.damage_level = 0
	var fast := c.steer
	# release: back to centre at 8/s
	for i in 30:
		c.drive(0.0, 0.0, dt)
		c.speed = c.MAX_SPEED
		c.global_transform = keep
		c.damage_level = 0
	var back := c.steer
	# 10bh: one second of handbrake from 20 m/s, coasting, takes off about 9 m/s (plus drag)
	c.global_transform = keep
	c.velocity = Vector3.ZERO
	c.steer = 0.0
	c.yaw_rate = 0.0
	c.speed = 20.0
	c.handbrake = true
	for i in 60:
		c.drive(0.0, 0.0, dt)
	c.handbrake = false
	var hb := 20.0 - c.speed
	print("SMOKE STEER slow=%.2f first_fast=%.3f fast_lock=%.2f released=%.2f handbrake_drop=%.1f" % [slow, first, fast, back, hb])
	if hb < 8.5:
		out = "handbrake took off %.1f m/s in 1 s" % hb
	if slow < 0.95 or first > 0.08 or fast > 0.85 or fast < 0.75 or absf(back) > 0.02:   # 10bl: lock 80% at top speed, 4/s
		out = "steering (slow %.2f, first %.3f, lock %.2f, back %.2f)" % [slow, first, fast, back]
	c.speed = 0.0
	c.steer = 0.0
	c.yaw_rate = 0.0
	c.global_transform = keep
	c.velocity = Vector3.ZERO
	c.damage_level = keep_dmg
	c.mode = keep_mode
	c.no_tip = false
	return out

func _crash_test() -> String:
	var c := cars[3]
	var tgt := cars[0]  # first in the parked row: nothing behind it
	var tb := tgt.global_transform
	var fwd := -tb.basis.z
	c.global_transform = Transform3D(tb.basis, tb.origin - fwd * 13.0 - tb.basis.x * 0.9)
	c.speed = 0.0
	# 10bg: start clean; a knock or spin left from the drive test's last kerb hit turned the 405 off its line
	c.knock = Vector3.ZERO
	c.knock_spin = 0.0
	c.steer = 0.0
	c.yaw_rate = 0.0
	c.velocity = Vector3.ZERO
	var p0 := tgt.global_position
	var yaw0 := tgt.global_rotation.y
	var hit_speed := 0.0
	var crashes := [0.0]
	var on_crash := func(strength: float): crashes[0] = maxf(crashes[0], strength)
	c.crashed.connect(on_crash)
	# ring traffic passing behind the parked row could clip the 405 first (CI runs 88/89: an early
	# 4 m/s contact turned it past the target); the ram is about the parked car only
	# Phase 10t: street cars (10p) roam near the player and could stop the 405 before the ram
	# (CI: "no impact registered" with the 405 standing short of the target); same exception
	var others: Array[Car] = []
	others.append_array(traffic)
	others.append_array(street_cars)
	others.append_array(cars)   # 10bg: the rest of the parked row too (one stood on the 405's start)
	others.erase(tgt)
	others.erase(c)
	for t0 in others:
		c.add_collision_exception_with(t0)
	c.add_collision_exception_with(player)
	var hit_ms := 0.0
	var tgt_v := 0.0
	for i in 150:
		var t0 := Time.get_ticks_usec()
		var before_hit: bool = float(crashes[0]) == 0.0
		c.drive(1.0, 0.0, 1.0 / 60.0)
		if before_hit and float(crashes[0]) > 0.0:
			hit_ms = (Time.get_ticks_usec() - t0) / 1000.0
		if crashes[0] == 0.0:
			hit_speed = c.speed
		else:
			tgt_v = maxf(tgt_v, tgt.knock.length())
		await get_tree().physics_frame
	c.crashed.disconnect(on_crash)
	for t0 in others:
		c.remove_collision_exception_with(t0)
	c.remove_collision_exception_with(player)
	var moved := tgt.global_position.distance_to(p0)
	var turned := absf(angle_difference(tgt.global_rotation.y, yaw0))
	var ahead := (c.global_position - tgt.global_position).dot(fwd)
	print("CRASH: hit at %.1f m/s (impact %.1f), parked car shoved %.2f m, turned %.0f deg; 405 now %.1f m/s, %.1f m behind its centre"
		% [hit_speed, crashes[0], moved, rad_to_deg(turned), c.speed, -ahead])
	# Phase 10cj 4b: the frame of the hit stays short (no hit-stop, no first-time build) and the parked
	# car is pushed at a believable speed
	print("SMOKE CRASH hit_frame_ms=%.1f other_v=%.1f max=%.1f time_scale=%.2f" % [hit_ms, tgt_v, Car.KNOCK_MAX, Engine.time_scale])
	if crashes[0] < 3.0:
		return "crash test: no impact registered"
	if tgt_v > Car.KNOCK_MAX + 0.01 or Engine.time_scale != 1.0 or hit_ms > 60.0:
		return "crash test: hit frame %.1f ms, other car %.1f m/s, time scale %.2f" % [hit_ms, tgt_v, Engine.time_scale]
	if moved < 1.0:
		return "crash test: parked car was not shoved"
	if ahead > 0.0:
		return "crash test: 405 passed through the parked car"
	var t := traffic[0]
	t.shove(Vector3(-t.global_position.x, 0, -t.global_position.z).normalized() * 7.0, t.global_transform * Vector3(0.5, 0, -1.8))
	await _wait(2)
	var off_max := 0.0
	for i in 420:
		await get_tree().physics_frame
		if i == 30:
			off_max = absf(_grow_of(t.global_position) - t.lane_grow)
	var off := absf(_grow_of(t.global_position) - t.lane_grow)
	print("CRASH: traffic car knocked %.1f m off its lane, %.2f m off after 7 s" % [off_max, off])
	if off_max < 1.0:
		return "crash test: traffic car was not knocked"
	if off > 0.5:
		return "crash test: traffic car did not rejoin its lane"
	return ""

## v8 stage 3: a walker dodges a fast car coming at him; a stunned one is run over, falls and the
## mission fails.
func _pedestrian_test() -> String:
	var c := cars[3]
	c.repair()
	test_car = c
	var n: Npc = null
	for k in npcs:
		if k != suspect and k.state == Npc.State.WALK and absf(k.grow - (Geo.ROAD_W + Geo.WALK_W * 0.5)) < 3.0:
			n = k
			break
	var results := []
	# Phase 10f: the parked row by the square is longer now (five new cars); the test car must not
	# stop against a parked car on its way to the walker
	for pc in cars + traffic:
		if pc != c:
			c.add_collision_exception_with(pc)
	# the walker may stand just past a lamp post on the walk: the test car must reach him
	var poles := get_node_or_null("LampPoles") as PhysicsBody3D
	if poles:
		c.add_collision_exception_with(poles)
	for pass_i in 2:
		if pass_i == 1:
			n.stun(30.0)
		player.global_position = n.global_position + Vector3(0, 0, 0.1)
		await _wait(3)
		var np := n.global_position
		var t := Geo.ring_tangent(n.ang, n.grow) * n.dir
		c.global_transform = Transform3D(Basis.looking_at(t, Vector3.UP), np - t * 16.0)
		c.speed = 12.0
		var min_gap := 99.0
		for i in 120:
			c.drive(0.3, 0.0, 1.0 / 60.0)
			await get_tree().physics_frame
			var l := c.global_transform.affine_inverse() * n.global_position
			min_gap = minf(min_gap, maxf(absf(l.x) - c.half_w, absf(l.z) - c.half_l))
		results.append([n.state, min_gap])
		if pass_i == 1 and n.state != Npc.State.DOWN:
			var col := c.get_last_slide_collision()
			var who: Object = col.get_collider() if col else null
			print("PEDESTRIAN debug: car at %s speed %.1f, walker at %s, last hit %s %s" % [c.global_position, c.speed, n.global_position,
				who, (who as Node).get_path() if who is Node else ""])
		print("PEDESTRIAN pass %d: state %s, closest gap to the car box %.2f m, phase %s" % [pass_i, Npc.State.keys()[n.state], min_gap, Phase.keys()[phase]])
	test_car = null
	c.speed = 0.0
	for pc in cars + traffic:
		if pc != c:
			c.remove_collision_exception_with(pc)
	if poles:
		c.remove_collision_exception_with(poles)
	if results[0][0] == Npc.State.DOWN or results[0][1] < 0.0:
		return "walker did not dodge the car"
	if results[1][0] != Npc.State.DOWN:
		return "stunned walker was not run over"
	return ""

## Minimap route: A* finds a route from the start to the marker, and walking along it recomputes it
## at most once a second.
func _map_test() -> String:
	_feed_map()
	var m := ui.map
	m.update_route(0.0, true)
	if m.route.size() < 3:
		return "map: no route to the marker"
	var d0 := m.distance_left()
	var n0 := m.recomputes
	var p0 := player.global_position
	for i in 120:   # two seconds, the player moving 20 m/s toward the marker
		player.global_position = p0.move_toward(marker.global_position, 20.0 * (i + 1) / 60.0)
		_feed_map()
		m.update_route(1.0 / 60.0)
		await get_tree().process_frame
	var n := m.recomputes - n0
	player.global_position = p0
	print("MAP route %d points, %.0f m to the marker; %d recomputes in 2 s of movement" % [m.route.size(), d0, n])
	if n > 3 or n < 1:
		return "map: %d route recomputes in 2 s (want 1 to 3)" % n
	return ""

## v9.3: a car parked tight against the driver's side: Arash must use the passenger door, slide across,
## and nothing of him may pass through either car.
func _passenger_door_test() -> String:
	var c := cars[0]
	var o := cars[2]
	var keep := o.global_transform
	o.global_transform = Transform3D(c.global_transform.basis, c.global_transform * Vector3(-(c.half_w + o.half_w + 0.35), 0.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var side := player.door_side(c)
	player.global_position = c.global_transform * Vector3(c.half_w + 1.6, 0.0, 1.0)
	player.enter(c)
	var through := 0
	var n := 0
	while player.busy > 0.0 and n < 900:
		await get_tree().physics_frame
		through += player.through_body(c) + player.through_body(o)
		n += 1
	print("PASSENGER DOOR: side %s, %d frames, joints through a shell %d, in the car %s" % [side, n, through, player.car == c])
	player.leave(true)
	o.global_transform = keep
	if side != "R" or through > 0 or player.car != null:
		return "passenger door: side %s, %d joints through" % [side, through]
	return ""

## v9.3 engine sound: full throttle from rest to top speed, then off the throttle. The rev counter must
## climb through the gears without jumps, and each layer's pitch must stay in its band.
func _engine_test() -> String:
	var c := cars[0]
	var keep := c.global_transform
	c.mode = Car.Mode.PLAYER
	c.speed = 0.0
	c._start_t = 0.0
	var dt := 1.0 / 60.0
	var last := -1.0
	var max_jump := 0.0
	var gears := {}
	var pmin := [9.0, 9.0, 9.0]
	var pmax := [0.0, 0.0, 0.0]
	for i in 900:
		var thr := 1.0 if i < 720 else 0.0
		c.drive(thr, 0.0, dt)
		c.global_position = keep.origin   # stays put: only the speed matters here
		c._engine_sound(dt)
		if last >= 0.0:
			max_jump = maxf(max_jump, absf(c.rpm - last))
		last = c.rpm
		gears[c.gear] = true
		for k in 3:
			pmin[k] = minf(pmin[k], c._eng[k].pitch_scale)
			pmax[k] = maxf(pmax[k], c._eng[k].pitch_scale)
	var bp := c.base_pitch()
	print("ENGINE %s: base pitch %.2f, top %.1f m/s, gears %s, rpm now %.0f, biggest step %.0f rpm/frame, pitch idle %.2f-%.2f mid %.2f-%.2f high %.2f-%.2f" % [
		c.model, bp, c.speed, str(gears.keys()), c.rpm, max_jump, pmin[0], pmax[0], pmin[1], pmax[1], pmin[2], pmax[2]])
	c._engine_stop()
	c.mode = Car.Mode.PARKED
	c.speed = 0.0
	c.global_transform = keep
	if max_jump > 160.0 or gears.size() < 4:
		return "engine rpm jumps (%.0f) or too few gears" % max_jump
	if pmin[0] < 0.899 * bp or pmax[0] > 1.151 * bp or pmin[1] < 0.949 * bp or pmax[1] > 1.201 * bp or absf(pmax[2] - bp) > 0.001:
		return "engine pitch out of its band"
	return ""

## v9.3 gate 3: tiles load and free with the focus, the route graph reaches every mission, the edge wall
## stops a car, and each of the four jobs can be won (the chase suspect really drives its route).
## v9.5 gate B: the three landmark models load (no build step over the budget is checked by BENCH),
## the city is cleared round them, the motorbike is got on with the animation, rolls its wheels, turns
## its handlebar and leans in a turn, the rider sits on the seat, and gets off again.
func _gate_b_test() -> String:
	for i in 900:
		if streamer.extra_steps.is_empty():
			break
		await get_tree().process_frame
	if find_child("Place_univ_tehran", true, false) == null:   # Phase 10h: the gate is code-built now
		return "university gate missing"
	for id in ["mehrabad_terminal", "azadi_stadium"]:
		var m := find_child("Model_" + id, true, false) as ModelsV2
		if m == null or not m.loaded:
			return "model %s not loaded" % id
		if m.get_node_or_null("LOD0") == null or m.get_node_or_null("LOD1") == null:
			return "model %s has no LOD0/LOD1" % id
		if not is_equal_approx(m.scale.x, 1.0):
			return "model %s scale %.2f" % [id, m.scale.x]
	if Streamer.clear_zones.size() != 7 + StoryProps.zones:   # the owner's three models, Enghelab Square (10h), the Science and Research campus (10ar), the Saeidi metro viaduct (10av), the Punak mall (10ba) + the story props
		return "clear zones %d" % Streamer.clear_zones.size()
	if bicycles.size() < 8:
		return "bicycles %d" % bicycles.size()
	var bk := bike
	player.global_position = bk.global_transform * Vector3(-2.5, 0.1, 0.0)
	await _wait(2)
	player.enter(bk)
	for i in 600:
		if player.car == bk:
			break
		await get_tree().physics_frame
	if player.car != bk:
		return "did not get on the motorbike"
	if not player.body.visible:
		return "rider hidden on the motorbike"
	var wf := bk.visual.find_child("wheel_front", true, false) as Node3D
	var hb := bk.visual.find_child("handlebar", true, false) as Node3D
	var w0 := wf.transform
	var h0 := hb.transform
	var maxlean := 0.0
	# Phase 10u: busier streets by the square (density by place) can put a car in the bike's circle
	# (local smoke: a parked 206sd stopped it at 0.4 m/s); the lean check is about the bike alone
	var near: Array[Car] = []
	near.append_array(traffic)
	near.append_array(cars)
	near.erase(bk)
	for t0 in near:
		bk.add_collision_exception_with(t0)
	# 10bg: the rider's own drive call (steer 0) would pull the rate-limited steering back to centre
	# every frame, so the bike ran straight into the kerb; only the test steers here
	player.set_physics_process(false)
	for i in 180:
		bk.drive(0.8 if bk.speed < 9.0 else 0.0, 0.6, 1.0 / 60.0)
		await get_tree().physics_frame
		maxlean = maxf(maxlean, absf(bk.lean))
	player.set_physics_process(true)
	for t0 in near:
		bk.remove_collision_exception_with(t0)
	if wf.transform.is_equal_approx(w0):
		return "motorbike wheel did not roll"
	if hb.transform.is_equal_approx(h0):
		return "handlebar did not turn"
	if maxlean < deg_to_rad(5.0) or maxlean > deg_to_rad(21.0):
		return "motorbike lean %.1f deg" % rad_to_deg(maxlean)
	var hips := player.body.bone_world("Hips")
	var seat := bk.global_transform * Vector3(0, float(CarModels.spec(bk.model)["seat_y"]), 0)
	print("BIKE lean max %.1f deg, hips %.2f m over the ground (seat %.2f), speed %.1f" % [rad_to_deg(maxlean), hips.y - bk.global_position.y, seat.y - bk.global_position.y, bk.speed])
	if hips.y < seat.y:
		return "rider sinks into the motorbike (hips %.2f, seat %.2f)" % [hips.y, seat.y]
	for i in 120:
		bk.drive(-1.0, 0.0, 1.0 / 60.0)
		await get_tree().physics_frame
	player.leave()
	for i in 600:
		if player.busy <= 0.0:
			break
		await get_tree().physics_frame
	if player.car != null or not player.body.visible:
		return "did not get off the motorbike"
	return ""

func _gate3_test() -> String:
	var near0 := streamer.ready_count()
	var blocks := 0
	for t in streamer.tiles:
		blocks += streamer.block_count(t)
	if near0 < 4 or blocks < 300:
		return "streaming: %d tiles, %d blocks around the start" % [near0, blocks]
	var far := missions.points["student_pickup"] as Vector3
	streamer.stream_now(far)
	var left_near := 0
	for t in streamer.tiles:
		if Streamer._rect_dist(_tile_rect(t), far) > Streamer.FREE_M:
			left_near += 1
	print("STREAM %d tiles round the start (%d blocks); at Punak %d tiles; slowest build step %.1f ms (stage %d); tiles built %d" % [
		near0, blocks, streamer.ready_count(), streamer.slowest_step_ms, streamer.slowest_stage, streamer.built_total])
	if left_near > 0:
		return "streaming: %d tiles beyond the free distance stayed loaded" % left_near
	var an := streamer.area_at(START_POS)
	var rn := streamer.road_at(Vector3(missions.points["chase_start"].x, 0, missions.points["chase_start"].z))
	street_walkers.focus = far
	for i in 60:
		street_walkers._process(0.3)
	print("FURNITURE trees, lamps, benches and bus stops on streamed streets: %d; parked cars %d; street walkers placed %d" % [streamer.furniture_total, streamer.parked_total, street_walkers.placed_total])
	if streamer.parked_total == 0 or street_walkers.placed_total == 0:
		return "street props: no parked cars or no street walkers"
	# Phase 10v: a sidewalk walker steps aside from the player's car coming at it
	var dw: Dictionary = {}
	for w0 in street_walkers.walkers:
		var ln: PackedVector3Array = w0["line"]
		var j0: int = int(w0["i"]) + int(w0["dir"])
		if ln.size() >= 2 and (w0["body"] as Person).visible and j0 >= 0 and j0 < ln.size() and ln[w0["i"]].distance_to(ln[j0]) > 4.0:
			dw = w0
			break
	if not dw.is_empty():
		dw["s"] = 0.0   # from the start of a segment over 4 m, so the walker stays on it for the test
		var dcar: Car = cars[3]
		var keep := dcar.global_transform
		var wp: Vector3 = (dw["line"] as PackedVector3Array)[dw["i"]]
		dcar.global_transform = Transform3D(Basis.looking_at(Vector3(1, 0, 0), Vector3.UP), wp - Vector3(8, 0, 0))
		var keep_speed := dcar.speed
		dcar.speed = 10.0
		StreetWalkers.player_car = dcar
		for i in 30:
			street_walkers._walk(dw, 1.0 / 30.0, false)
		var off_len := (dw["off"] as Vector3).length()
		print("WALKER DODGE: stepped %.2f m aside, dodges %d" % [off_len, street_walkers.dodges])
		dcar.speed = keep_speed
		dcar.global_transform = keep
		StreetWalkers.player_car = null
		if off_len < 0.5:
			return "street walker did not step out of the car's way"
	var err10aj := _test_walker_life()
	if err10aj != "":
		return err10aj
	for i in 4:
		_street_t = 0.0
		_update_street_traffic(0.1)
	var placed := 0
	for c in street_cars:
		if c.path.size() >= 2:
			placed += 1
	var c0: Car = street_cars[0]
	var p0 := c0.global_position
	for i in 60:
		c0._traffic(1.0 / 30.0)
	print("STREET traffic: %d of %d cars on routes; first moved %.1f m in 2 s" % [placed, street_cars.size(), p0.distance_to(c0.global_position)])
	# Phase 10cj task 13: no sudden hops along a route (corners, route changes). 40 s of driving,
	# once the old way and once with the corner blend: the worst step beyond speed x dt and the worst
	# heading change in one 1/30 s step.
	var jr := []
	for blend in [false, true]:
		Car.corner_blend = blend
		seed(77)
		c0.global_position = p0
		c0._prev_d = Vector3.ZERO
		next_route(c0)
		c0.path_s = 0.0
		c0._side = -1.0
		var keep_cruise := c0.cruise
		c0.cruise = 11.0
		c0.speed = 11.0
		c0._follow_path(0.0, false)
		# task 11: start on the new route's heading (a car held at a red light may face another way at
		# p0; the first steps then measured that turn-in, not a hop along the route)
		var d0 := c0._seg_dir(c0.path_i)
		if d0 != Vector3.ZERO:
			c0.global_transform = Transform3D(Basis.looking_at(d0, Vector3.UP), c0.global_position)
		var worst := 0.0
		var worst_yaw := 0.0
		var worst_at := -1
		var corners := 0
		var last_i := c0.path_i
		for i in 1200:
			var q0 := c0.global_position
			var f0 := -c0.global_transform.basis.z
			c0.speed = 11.0
			c0._follow_path(1.0 / 30.0, false)
			var step := Vector2(c0.global_position.x - q0.x, c0.global_position.z - q0.z).length()
			worst = maxf(worst, step - 11.0 / 30.0)
			var f1 := -c0.global_transform.basis.z
			var yw := absf(Vector2(f0.x, f0.z).angle_to(Vector2(f1.x, f1.z)))
			if yw > worst_yaw:
				worst_yaw = yw
				worst_at = i
			if c0.path_i != last_i:
				corners += 1
				last_i = c0.path_i
		c0.cruise = keep_cruise
		jr.append([worst, worst_yaw, corners, worst_at])
	Car.corner_blend = true
	print("SMOKE TRAFFICJUMP old_hop=%.2f old_yaw=%.2f new_hop=%.2f new_yaw=%.2f nodes=%d worst_yaw_step=%d" % [jr[0][0], jr[0][1], jr[1][0], jr[1][1], jr[1][2], jr[1][3]])
	if jr[1][0] > 0.35 or jr[1][1] > 0.30:
		return "traffic jump: hop %.2f m, yaw step %.2f rad" % [jr[1][0], jr[1][1]]
	# Phase 10z: on a divided avenue's wrong carriageway the car keeps to the right of the other one
	var lk: Array = ui.map._lanes.keys()
	if lk.size() < 500:
		return "lanes: only %d right-hand shifts loaded" % lk.size()
	var la := int(lk[0]) / 65536
	var lb := int(lk[0]) % 65536
	var pa: Vector3 = ui.map.astar.get_point_position(la)
	var pb: Vector3 = ui.map.astar.get_point_position(lb)
	var keep_path := c0.path
	var keep_side := c0.path_side
	c0.path = PackedVector3Array([pa, pb])
	c0.path_side = PackedFloat32Array([ui.map.lane_shift(la, lb)])
	c0.path_i = 0
	c0.path_s = 0.5
	c0._side = -1.0
	c0._prev_d = Vector3.ZERO
	c0._follow_path(0.0, false)
	var ld := (pb - pa).normalized()
	var lat := (c0.global_position - pa).dot(Vector3(-ld.z, 0, ld.x))
	print("LANES: %d shifts; car %.1f m right of its line (shift %.1f)" % [lk.size(), lat, ui.map.lane_shift(la, lb)])
	c0.path = keep_path
	c0.path_side = keep_side
	if absf(lat - Car.LANE_OFF - ui.map.lane_shift(la, lb)) > 0.3:
		return "lanes: car not on the right-hand carriageway"
	if placed < 4:
		return "street traffic: only %d cars on routes" % placed
	print("AREA at the start: %s; street at the chase start: %s" % [an, rn])
	if an != "میدان آزادی":
		return "area name at the start is '%s'" % an
	# route graph: from the square to every mission point
	var m := ui.map
	for k in missions.points:
		var p: Vector3 = missions.points[k]
		var path := m.astar.get_point_path(m.astar.get_closest_point(START_POS), m.astar.get_closest_point(p))
		if path.size() < 2 or path[path.size() - 1].distance_to(p) > 30.0:
			return "graph: no route to " + k
	# the four jobs
	var c := cars[1]
	missions.force_enabled["chase"] = true   # phase 2: the old chase is off in the story, still tested
	var money0 := Progress.money
	_start_free()
	player.global_position = c.global_position + Vector3(2, 0, 0)
	player.enter(c, true)
	for i in Missions.DEFS.size():
		var d: Dictionary = Missions.DEFS[i]
		var sp: Vector3 = missions.points[d["start"]]
		streamer.stream_now(sp)
		c.global_transform = Transform3D(Basis.IDENTITY, sp + Vector3(0, 0, 1.5))
		c.speed = 0.0
		await _wait(2)   # phase 2: the player is at the new start before the markers open (two share spots)
		missions.open()
		await _wait(3)
		if missions.current != i:
			return "mission %s did not start at its marker" % d["id"]
		if d["id"] == "chase":
			var s0: Vector3 = missions.suspect_car.global_position
			for k in 240:
				await get_tree().physics_frame
			var moved := missions.suspect_car.global_position.distance_to(s0)
			print("MISSION chase: suspect drove %.0f m in 4 s, route %d points" % [moved, missions._route.size()])
			if moved < 10.0:   # v9.5: what held the suspect (one local run in six stopped at 4 m)
				var sc: Node3D = missions.suspect_car
				print("CHASE-HELD suspect at ", sc.global_position, " player car at ", c.global_position, " speed ", sc.get("speed"))
				for o in cars + traffic:
					if o != sc and o.global_position.distance_to(sc.global_position) < 10.0:
						print("CHASE-HELD near car ", o.name, " ", o.global_position.distance_to(sc.global_position))

			if moved < 25.0:
				return "chase suspect did not drive (%.0f m)" % moved
			for k in 260:
				var sc := missions.suspect_car
				if sc == null:
					break
				c.global_transform = Transform3D(sc.global_transform.basis, sc.global_position + sc.global_transform.basis.z * 8.0)
				c.speed = 0.0
				await get_tree().physics_frame
		elif d["kind"] == "photo":
			var gp: Vector3 = missions.points[d["goal"]]
			streamer.stream_now(gp)
			player.leave(true)
			player.global_position = gp + Vector3(3, 0, 0)
			await _wait(3)
			missions.take_photo()
			await _wait(2)
			c.global_transform = Transform3D(Basis.IDENTITY, gp + Vector3(0, 0, 4))
			player.global_position = c.global_position + Vector3(2, 0, 0)
			player.enter(c, true)
			await _wait(2)
		elif d["kind"] == "follow":
			# Phase 10aq: the lead pickup drives, waits while Arash is far behind, and the job ends behind it
			var lc: Car = missions.lead_car
			if lc == null:
				return "follow %s: no lead car" % d["id"]
			var l0 := lc.global_position
			for k in 240:
				c.global_transform = Transform3D(lc.global_transform.basis, lc.global_position + lc.global_transform.basis.z * 9.0)
				c.speed = 0.0
				await get_tree().physics_frame
			var lmoved := lc.global_position.distance_to(l0)
			c.global_transform = Transform3D(Basis.IDENTITY, lc.global_position + Vector3(0, 0, 90.0))
			c.speed = 0.0
			for k in 150:
				await get_tree().physics_frame
			var lspeed := absf(lc.speed)
			print("MISSION follow %s: lead drove %.0f m in 4 s, speed %.1f m/s while Arash was 90 m behind, route %d points" % [d["id"], lmoved, lspeed, missions._route.size()])
			if lmoved < 15.0 or lspeed > 1.5:
				return "follow %s: lead moved %.0f m, did not wait (%.1f m/s)" % [d["id"], lmoved, lspeed]
			var endp: Vector3 = missions._route[missions._route.size() - 1]
			streamer.stream_now(endp)
			missions._route_i = missions._route.size() - 1
			lc.global_transform = Transform3D(Basis.IDENTITY, endp + Vector3(0, 0.3, 0))
			lc.speed = 0.0
			c.global_transform = Transform3D(Basis.IDENTITY, endp + Vector3(0, 0, 14.0))
			c.speed = 0.0
			await _wait(4)
		elif d["kind"] == "smooth":
			# Phase 10aq: a sudden jolt costs comfort, the load still arrives
			await _wait(2)
			c.speed = 0.0
			await _wait(2)
			var cf0 := missions.comfort
			c.speed = 9.0
			await get_tree().process_frame
			await get_tree().process_frame
			c.speed = 0.0
			await _wait(2)
			var cf1 := missions.comfort
			var gp2: Vector3 = missions.points[d["goal"]]
			streamer.stream_now(gp2)
			c.global_transform = Transform3D(Basis.IDENTITY, gp2 + Vector3(0, 0, 1.5))
			c.speed = 0.0
			await _wait(4)
			print("MISSION smooth %s: comfort %.0f -> %.0f after a jolt" % [d["id"], cf0, cf1])
			if cf1 >= cf0 or cf1 <= 0.0:
				return "smooth %s: comfort %.0f -> %.0f" % [d["id"], cf0, cf1]
		elif d["kind"] == "multi":
			# Phase 10ak: each drop in turn
			for k in d["stops"].size():
				var sp2: Vector3 = missions.points[String(d["stops"][k])]
				streamer.stream_now(sp2)
				c.global_transform = Transform3D(Basis.IDENTITY, sp2 + Vector3(0, 0, 1.5))
				c.speed = 0.0
				await _wait(3)
			print("MISSION multi: %d drops" % missions.stop_i)
		elif d["kind"] == "race":
			print("MISSION race: %d checkpoints" % missions.cps_total)
			if missions.cps_total < 3:
				return "race: only %d checkpoints" % missions.cps_total
			var guard := 0
			while missions.state == Missions.State.RUN and not missions.cps.is_empty() and guard < 60:
				guard += 1
				var cp: Vector3 = missions.cps[0]
				streamer.stream_now(cp)
				c.global_transform = Transform3D(Basis.IDENTITY, cp + Vector3(0, 0, 1.5))
				c.speed = 0.0
				await _wait(2)
		else:
			await _wait(3)
			if missions.state == Missions.State.PICKUP:
				await _wait(3)
			var gp: Vector3 = missions.points["rush_goal"] if d["kind"] == "rush" else missions.points[d["goal"]]
			if d["kind"] == "rush":
				print("MISSION rush: drop %.0f m away" % missions._flat(missions.points[d["start"]], gp))
			streamer.stream_now(gp)
			c.global_transform = Transform3D(Basis.IDENTITY, gp + Vector3(0, 0, 1.5))
			c.speed = 0.0
			await _wait(4)
		print("MISSION %s: %s" % [d["id"], missions.result])
		if missions.result != "ok:" + String(d["id"]):
			return "mission %s not won (%s, state %d)" % [d["id"], missions.result, missions.state]
	missions.force_enabled.clear()
	var cd := await _smoke_clean_driving(c)
	if cd != "":
		return cd
	day_night.set_hour(23.0)
	var night_sun := day_night._sun.light_energy
	var night_shadow := day_night._sun.shadow_enabled
	day_night.set_hour(12.0)
	print("DAYNIGHT 23:00 sun %.2f shadow %s, 12:00 sun %.2f shadow %s, clock %s" % [night_sun, night_shadow, day_night._sun.light_energy, day_night._sun.shadow_enabled, day_night.clock_fa()])
	if night_sun > 0.4 or night_shadow or day_night._sun.light_energy < 1.0 or not day_night._sun.shadow_enabled:
		return "day/night does not change the light"
	# Phase 10ao: golden hour. At 18:00 the sun is lower and more orange than at noon, and the windows glow a little.
	var noon_up := -day_night._sun.rotation_degrees.x
	var noon_g := day_night._sun.light_color.g
	day_night.set_hour(18.0)
	var dusk_up := -day_night._sun.rotation_degrees.x
	var dusk_g := day_night._sun.light_color.g
	var win: float = City.facade_mat().get_shader_parameter("night")
	print("GOLDEN noon sun %.1f deg green %.2f, 18:00 sun %.1f deg green %.2f windows %.2f" % [noon_up, noon_g, dusk_up, dusk_g, win])
	if not (dusk_up < noon_up and dusk_g < noon_g and win > 0.2 and win < 0.6):
		return "golden hour light"
	day_night.set_hour(DayNight.START_HOUR)
	var m0 := Progress.money
	var got := collectibles.collect_near(collectibles.points[0])
	print("MARKS %d placed, picked %d, +%d, found %d" % [collectibles.points.size(), got, Progress.money - m0, collectibles.found()])
	if collectibles.points.size() < 20 or got != 0 or Progress.money - m0 != Collectibles.REWARD:
		return "hidden marks: %d placed, picked %d" % [collectibles.points.size(), got]
	var nvan := 0
	for sc in street_cars:
		if sc.model == CarModels.VAN:
			nvan += 1
	var v0: Car = vans[0] if vans.size() > 0 else null
	var wheel_moved := false
	if v0:
		var spin: Array = v0.visual.get_meta("spin")
		var wn := (spin[0] as Dictionary)["node"] as Node3D
		var b0 := wn.transform
		CarModels.roll_wheels(v0.visual, 1.0, 0.3)
		wheel_moved = not wn.transform.is_equal_approx(b0)
		CarModels.roll_wheels(v0.visual, 0.0, 0.0)
	day_night.set_hour(23.0)
	var lamp_night := CarModels.van_lamp.emission_energy_multiplier if CarModels.van_lamp else 0.0
	day_night.set_hour(DayNight.START_HOUR)
	print("VANS street %d, parked %d, wheels turn %s, lamps at 23:00 %.1f" % [nvan, vans.size(), wheel_moved, lamp_night])
	if nvan < 1 or vans.size() < 2 or not wheel_moved or (CarModels.VAN == "van_pickup" and lamp_night < 1.0):
		return "vans: street %d parked %d wheels %s lamps %.1f" % [nvan, vans.size(), wheel_moved, lamp_night]
	print("CHAPTER 2 end: %s, univ contract %s; CHAPTER 3 end: %s, stadium %s, letters %s" % [missions.chapter2_end, Progress.flags.get("univ_contract", false), missions.chapter3_end, Progress.flags.get("stadium_contract", false), Progress.flags.get("letters_home", false)])
	if not missions.chapter2_end or not Progress.flags.get("chapter2_done", false):
		return "chapter 2 did not end"
	if not missions.chapter3_end or not Progress.flags.get("chapter3_done", false):
		return "chapter 3 did not end"
	# Phase 10ak: the debug test switch opens chapter 4's first jobs without chapter 3
	var keep_done: Dictionary = Progress.get("done") if Progress.get("done") is Dictionary else {}
	var a13d: Dictionary = {}
	for dd in Missions.DEFS:
		if dd["id"] == "b5":
			a13d = dd
	var saved := keep_done.duplicate()
	for k in ["a12", "b4", "c6"]:
		keep_done.erase(k)
	var locked := not missions.available(a13d)
	Missions.test_unlock_ch4 = true
	var opened := missions.available(a13d)
	Missions.test_unlock_ch4 = false
	for k in saved:
		keep_done[k] = saved[k]
	print("CH4 TEST SWITCH: locked without chapter 3 %s, open with the switch %s" % [locked, opened])
	if not opened:
		return "chapter 4 test switch did not open b5"
	print("CHAPTER 4 end: %s, mehdi %s" % [missions.chapter4_end, Progress.flags.get("mehdi_joined", false)])
	if not missions.chapter4_end or not Progress.flags.get("chapter4_done", false):
		return "chapter 4 did not end"
	print("CHAPTER 1 end: %s, office %s; story props %d, office sign '%s'" % [missions.chapter_end, Progress.flags.get("office", false), missions.props_total, StoryProps.office_sign.text])
	for i in 900:
		if streamer.extra_steps.is_empty():
			break
		await get_tree().process_frame
	var story_models := 0   # pack v3 models loaded with both LODs
	for sm in find_children("Model_*", "ModelsV2", true, false):
		if (sm as ModelsV2).model in ["office_shop", "post_depot", "cargo_board", "race_arch"] and (sm as ModelsV2).loaded and sm.get_node_or_null("LOD1") != null:
			story_models += 1
	print("STORY MODELS loaded %d" % story_models)
	if story_models < 7:
		return "story models loaded %d" % story_models
	if missions.props_total < 5 or StoryProps.office_sign.text != "پیک آرش":
		return "story props: %d placed, sign '%s'" % [missions.props_total, StoryProps.office_sign.text]
	if not missions.chapter_end or not Progress.flags.get("office", false):
		return "chapter 1 did not end (or no office)"
	print("PROGRESS after the jobs: money %d (was %d), rep %d, done %s" % [Progress.money, money0, Progress.rep, str(Progress.done)])
	if Progress.money <= money0:
		return "progress: the jobs paid nothing"
	var perr := _progress_test()
	if perr != "":
		return perr
	missions.open()
	for i in Missions.DEFS.size():
		if Missions.DEFS[i]["id"] == "chase" and missions.starts[i].visible:
			return "phase 2: the old chase is still on the map"
	# edge of the world: drive at the west wall
	var b := streamer.box()
	var wp := Vector3(b.position.x + 30.0, 0, missions.points["taxi_pickup"].z)
	streamer.stream_now(wp)
	c.global_transform = Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), wp)
	c.speed = 0.0
	for i in 240:
		c.drive(1.0, 0.0, 1.0 / 60.0)
		await get_tree().physics_frame
	print("EDGE: car stopped at x=%.1f (wall at %.1f)" % [c.global_position.x, b.position.x])
	if c.global_position.x < b.position.x:
		return "edge wall: car got out at x=%.1f" % c.global_position.x
	player.leave(true)
	streamer.stream_now(START_POS)
	return ""

## Phase 2: save file round trip, a broken file and a newer version both start a new game.
func _progress_test() -> String:
	var path := "user://sayeh_save_test.json"
	var m := Progress.money
	var r := Progress.rep
	var d := Progress.done.duplicate()
	if not Progress.save(path):
		return "progress: cannot save"
	Progress.reset()
	if not Progress.load_game(path) or Progress.money != m or Progress.rep != r or Progress.done.size() != d.size():
		return "progress: load did not give back the saved game"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	if Progress.load_game(path) or Progress.money != Progress.START_MONEY:
		return "progress: a broken file was not a new game"
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": Progress.VERSION + 1, "money": 5}))
	f.close()
	if Progress.load_game(path):
		return "progress: a newer save version was accepted"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	# put the played game back for the rest of the test
	Progress.money = m
	Progress.rep = r
	Progress.done = d
	print("PROGRESS save/load ok (v%d)" % Progress.VERSION)
	return ""

func _tile_rect(file: String) -> Array:
	for t in streamer.index["tiles"]:
		if t["file"] == file:
			return t["rect"]
	return [0, 0, 0, 0]

## Phase 10aq: the stop-line test (red crosses, green does not), a red light during a job (reputation,
## bonus gone) and the clean-driving bonus. Returns "" when it passes.
func _smoke_clean_driving(c: Car) -> String:
	var astar: AStar3D = ui.map.astar
	var line_ok := false
	var red_hit := false
	var green_hit := true
	for ji in TrafficLights.centers.size():
		var lines: Array = TrafficLights._stop_lines(ji, astar)
		if lines.is_empty():
			continue
		var sp: Vector2 = lines[0][0]
		var dir: Vector2 = lines[0][1]
		var phase: int = lines[0][2]
		var a := Vector3(sp.x - dir.x * 2.0, 0, sp.y - dir.y * 2.0)
		var b := Vector3(sp.x + dir.x * 2.0, 0, sp.y + dir.y * 2.0)
		var keep := TrafficLights.clock
		TrafficLights.clock = fposmod(16.5 - TrafficLights.offsets[ji] + phase * TrafficLights.HALF, TrafficLights.CYCLE)
		red_hit = TrafficLights.crossed_red(a, b, astar)
		TrafficLights.clock = fposmod(0.5 - TrafficLights.offsets[ji] + phase * TrafficLights.HALF, TrafficLights.CYCLE)
		green_hit = TrafficLights.crossed_red(a, b, astar)
		TrafficLights.clock = keep
		line_ok = true
		break
	var idx := -1
	for i in Missions.DEFS.size():
		if Missions.DEFS[i]["id"] == "courier":
			idx = i
	if idx < 0 or player.car == null:
		return "clean driving: no courier job or no car"
	missions.begin(idx)
	var rep0: int = Progress.rep
	missions.red_light()
	var reds := missions.reds
	var rep_lost := rep0 - int(Progress.rep)
	var red_clean := missions.clean
	missions.fail("smoke")
	missions.begin(idx)
	missions._drove = true
	missions.clean = true
	var m0 := Progress.money
	missions.succeed("")
	var want := maxi(Missions.CLEAN_MIN, int(int(Missions.DEFS[idx]["reward"]) * Missions.CLEAN_SHARE))
	print("CLEANDRIVE stop line red %s green %s; red light during a job: reps %d, reputation -%d, clean %s; clean bonus +%d (want %d), paid %d" % [
		red_hit, green_hit, reds, rep_lost, red_clean, missions.clean_paid, want, Progress.money - m0])
	missions.open()
	if not line_ok or not red_hit or green_hit:
		return "clean driving: stop line red %s green %s" % [red_hit, green_hit]
	if red_clean or (rep_lost != Missions.RED_REP and rep0 > 0):
		return "clean driving: red light kept the bonus or reputation (-%d)" % rep_lost
	if missions.clean_paid != want:
		return "clean driving: bonus %d, want %d" % [missions.clean_paid, want]
	return ""

func _smoke() -> void:
	await _wait(5)
	_start()
	assert(phase == Phase.GOTO)
	var map_err := await _map_test()
	if map_err != "":
		push_error("SMOKE FAIL: " + map_err)
		get_tree().quit(1)
		return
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
	# run the pedestrian test while the mission is still on, so a run-over must fail it
	phase = Phase.GOTO
	var ped_err: String = await _pedestrian_test()
	if ped_err != "" or phase != Phase.FAILED:
		push_error("SMOKE FAIL: " + (ped_err if ped_err != "" else "run-over did not fail the mission"))
		get_tree().quit(1)
		return
	player.global_position = cars[0].global_position + Vector3(2, 0, 0)
	await _wait(2)
	_on_button("car")
	# v9: getting in is animated (walk to the door, sit down): no car yet, no jump
	var p_in := player.global_position
	var max_step := 0.0
	var steps := 0
	var through := 0
	while player.busy > 0.0 and steps < 600:
		await get_tree().physics_frame
		max_step = maxf(max_step, player.global_position.distance_to(p_in))
		p_in = player.global_position
		through += player.through_body(cars[0])
		steps += 1
	print("ENTER: %d frames to get in, largest jump between frames %.2f m, joints through the shell %d" % [steps, max_step, through])
	# Phase 10bf: getting in about 0.7 s (owner: as fast as getting out, no long sit-down), at most 0.9 s here
	print("ENTER TIME: %.2f s (%d frames)" % [steps / float(Engine.physics_ticks_per_second), steps])
	if steps > int(0.9 * Engine.physics_ticks_per_second):
		push_error("SMOKE FAIL: getting in took %d frames (about 0.7 s wanted)" % steps)
		get_tree().quit(1)
		return
	if player.car == null or steps < 24 or max_step > 0.3 or through > 0:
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
	var steps_out := 0
	var through_out := 0
	while player.busy > 0.0 and steps_out < 600:
		await get_tree().physics_frame
		through_out += player.through_body(cars[0])
		steps_out += 1
	print("EXIT: %d frames to get out, on foot at %.1f m from the car, joints through the shell %d" % [steps_out, player.global_position.distance_to(cars[0].global_position), through_out])
	if player.car != null or steps_out < 30 or not player.body.visible or through_out > 0:
		push_error("SMOKE FAIL: getting out")
		get_tree().quit(1)
		return
	# Phase 10am: standing on the ground once out: the seated pose is gone (weights zero, thighs hang
	# below the hips) and the feet are within 5 cm of the ground, right away and a few frames later
	var fr0 := player.feet_report()
	for i in 6:
		await get_tree().physics_frame
	var fr1 := player.feet_report()
	print("EXIT FEET: %.2f s, at once root %.3f m toe %.3f m sit %.2f hip-knee %.2f; after 6 frames root %.3f m toe %.3f m sit %.2f air %.2f hip-knee %.2f floor %s" % [
		steps_out / float(Engine.physics_ticks_per_second), fr0["root_gap"], fr0["toe_gap"], fr0["sit_w"], fr0["hip_over_knee"],
		fr1["root_gap"], fr1["toe_gap"], fr1["sit_w"], fr1["air_w"], fr1["hip_over_knee"], fr1["on_floor"]])
	for fr: Dictionary in [fr0, fr1]:
		if fr["sit_w"] > 0.0 or fr["lean_w"] > 0.0 or fr["air_w"] > 0.01 or fr["hip_over_knee"] < 0.3 \
				or absf(fr["root_gap"]) > 0.05 or (fr == fr1 and absf(fr["toe_gap"]) > 0.05):
			push_error("SMOKE FAIL: getting out left Arash seated or off the ground %s" % [fr])
			get_tree().quit(1)
			return
	if steps_out > int(1.0 * Engine.physics_ticks_per_second):
		push_error("SMOKE FAIL: getting out took %d frames (about 0.6 s wanted)" % steps_out)
		get_tree().quit(1)
		return
	var side_err: String = await _passenger_door_test()
	if side_err != "":
		push_error("SMOKE FAIL: " + side_err)
		get_tree().quit(1)
		return
	var eng_err := _engine_test()
	if eng_err != "":
		push_error("SMOKE FAIL: " + eng_err)
		get_tree().quit(1)
		return
	var drive_err := _drive_test()
	if drive_err != "":
		push_error("SMOKE FAIL: " + drive_err)
		get_tree().quit(1)
		return
	var crash_err: String = await _crash_test()
	if crash_err == "":
		crash_err = await _queue_test()
	if crash_err != "":
		push_error("SMOKE FAIL: " + crash_err)
		get_tree().quit(1)
		return
	var roll_err := _rollover_test()
	if roll_err != "":
		push_error("SMOKE FAIL: " + roll_err)
		get_tree().quit(1)
		return
	var steer_err := _steer_test()
	if steer_err != "":
		push_error("SMOKE FAIL: " + steer_err)
		get_tree().quit(1)
		return
	var g3_err: String = await _gate3_test()
	if g3_err != "":
		push_error("SMOKE FAIL: " + g3_err)
		get_tree().quit(1)
		return
	var gb_err: String = await _gate_b_test()
	if gb_err != "":
		push_error("SMOKE FAIL: " + gb_err)
		get_tree().quit(1)
		return
	var jw_err: String = await _jawa_test()
	if jw_err != "":
		push_error("SMOKE FAIL: " + jw_err)
		get_tree().quit(1)
		return
	var people_ok := player.body.ok
	for n in npcs:
		people_ok = people_ok and n.body.ok
	if not people_ok or suspect.body.cap == null:
		push_error("SMOKE FAIL: rigged people did not load")
		get_tree().quit(1)
		return
	var nc_err := _new_cars_test()
	if nc_err == "":
		nc_err = _parked_lamps_test()
	if nc_err == "":
		nc_err = _street_swap_test()
	if nc_err == "":
		nc_err = await _extra_cars_test()
	if nc_err == "":
		nc_err = await _borrow_test()   # task 12
	if nc_err == "":
		nc_err = await _lights_test()   # task 11
	if nc_err != "":
		push_error("SMOKE FAIL: " + nc_err)
		get_tree().quit(1)
		return
	# Phase 10o: graphics levels (low -> no sun shadow, no MSAA; back to automatic = high)
	var dn_paused := day_night.paused
	day_night.hour = 12.0
	apply_quality(1)
	var low_ok := not _sun_ref.shadow_enabled and get_viewport().msaa_3d == Viewport.MSAA_DISABLED and get_viewport().mesh_lod_threshold == 4.0 and street_active <= STREET_CARS_LOW and is_equal_approx(streamer.range_scale, 0.7)
	print("SMOKE RANGE low scale %.2f, far pieces re-ranged %d, slowest tile walk %.2f ms" % [streamer.range_scale, streamer.scaled_nodes, streamer.range_walk_ms])
	if streamer.scaled_nodes == 0:
		low_ok = false
	apply_quality(2)
	var mid_ok := _sun_ref.shadow_enabled and _sun_ref.directional_shadow_max_distance == 50.0
	apply_quality(0)
	var high_ok := _sun_ref.shadow_enabled and _sun_ref.directional_shadow_max_distance == 80.0 and get_viewport().msaa_3d == Viewport.MSAA_2X
	print("SMOKE DENSITY rush=%.2f day=%.2f night=%.2f" % [density_at(8.0), density_at(13.0), density_at(3.0)])
	var a_rush := ambience_targets(8.0, 1.0)
	var a_quiet := ambience_targets(13.0, Streamer.QUIET)
	var a_night := ambience_targets(3.0, 1.0)
	print("SMOKE AMBIENCE street rush %.1f / quiet %.1f / night %.1f dB, bed rush %.1f / night %.1f dB, far horns so far %d" % [
		a_rush.x, a_quiet.x, a_night.x, a_rush.y, a_night.y, amb_horns])
	if not (a_rush.x > a_quiet.x and a_quiet.x > a_night.x - 4.0 and a_rush.y > a_night.y) or amb_bed == null or amb_bed.stream == null:
		print("SMOKE FAIL: ambience layers")
		get_tree().quit(1)
		return
	if streamer:   # Phase 10u: density by place
		var quiet := 0
		for k in 200:
			if streamer.busy_at(Vector3(_srng.randf_range(-1500, 1500), 0, _srng.randf_range(-1500, 1500))) < 1.0:
				quiet += 1
		print("SMOKE PLACE shop_cells=%d square=%.2f quiet_share=%d/200" % [streamer.shop_cells.size(), streamer.busy_at(Vector3(0, 0, 150)), quiet])
		if streamer.busy_at(Vector3(0, 0, 150)) < 1.0 or streamer.shop_cells.is_empty():
			print("SMOKE FAIL: place density")
			get_tree().quit(1)
			return
	var det := [detect_tier("Adreno (TM) 740"), detect_tier("Adreno (TM) 618"), detect_tier("Adreno (TM) 506"),
		detect_tier("Mali-G610 MC6"), detect_tier("Mali-G57 MC2"), detect_tier("Maleoon 910"), detect_tier("PowerVR Rogue GE8320")]
	print("SMOKE GPUTIER %s" % [det])
	var east := Music.stream("east") as AudioStreamPlaylist
	var east_ok := east != null and east.stream_count == Music.RADIO_TRACKS
	if east_ok:
		for i in Music.RADIO_TRACKS:
			east_ok = east_ok and east.get_list_stream(i) != null
	print("SMOKE RADIO east=%s" % east_ok)
	if not east_ok:
		push_error("SMOKE FAIL: radio east")
		get_tree().quit(1)
		return
	if det != [3, 2, 1, 2, 1, 2, 1]:
		push_error("SMOKE FAIL: gpu tier %s" % [det])
		get_tree().quit(1)
		return
	print("SMOKE QUALITY low=%s medium=%s auto_high=%s" % [low_ok, mid_ok, high_ok])
	day_night.paused = dn_paused
	if not (low_ok and mid_ok and high_ok):
		print("SMOKE FAIL: graphics levels")
		get_tree().quit(1)
		return
	# Phase 10be: top bar (avatar, level, coins, reputation) in the shared button mesh, map and pause buttons
	var tv := PackedVector2Array()
	var tc := PackedColorArray()
	ui._top_bar(tv, tc)
	Progress.changed = true
	ui._process_timed(0.0)
	var tb_ok: bool = tv.size() > 0 and tv.size() == tc.size() and ui.buttons.has("map") and ui.buttons.has("pause") and ui.level_lbl.text != ""
	print("SMOKE TOPBAR verts=%d level=%s coins=%s rep=%s ok=%s" % [tv.size(), ui.level_lbl.text, ui.wallet_lbl.text, ui.rep_lbl.text, tb_ok])
	if not tb_ok:
		print("SMOKE FAIL: top bar")
		get_tree().quit(1)
		return
	# Phase 10an: compass and speedometer. West (heading +90 degrees) at 20 m/s must read W / 72 km/h,
	# and the whole of it is one mesh (one HUD draw call).
	var gg = ui.gauges
	gg.feed(PI * 0.5, 20.0, true, 0.5, true)   # 10bk: half energy, handbrake held (P)
	var g_ok: bool = roundi(gg.bearing) == 270 and roundi(gg.kmh) == 72 and gg.in_car and gg.parked and absf(gg.hp - 0.5) < 0.01
	var g_t0 := Time.get_ticks_usec()
	gg.build()
	var g_us := Time.get_ticks_usec() - g_t0
	var g_verts: int = gg._v.size()
	print("SMOKE HUDGAUGES bearing=%d kmh=%d verts=%d build=%.2f ms ok=%s" % [roundi(gg.bearing), roundi(gg.kmh), g_verts, g_us / 1000.0, g_ok and g_verts > 0])
	# 10bf: the compass sits top centre, clear of the top bar, the minimap, the objective and the top-right buttons
	var vw: float = ui.root.get_viewport_rect().size.x
	var cr: Rect2 = gg.compass_rect()
	var right_btns := Rect2(vw - 248.0, 20.0, 228.0, 68.0)
	var obj_top: float = ui.objective.get_global_rect().position.y if ui.objective.size.y > 0.0 else 96.0
	var c_ok: bool = absf(cr.get_center().x - vw * 0.5) < 1.0 and not cr.intersects(ui.TOP_BAR) and not cr.intersects(right_btns) \
		and cr.end.y < obj_top and cr.position.x > ui.TOP_BAR.end.x + 8.0
	print("SMOKE COMPASS rect=%s vw=%d gauges_w=%d ok=%s" % [cr, vw, gg.size.x, c_ok])
	if not c_ok:
		print("SMOKE FAIL: compass placement")
		get_tree().quit(1)
		return
	if not (g_ok and g_verts > 0):
		print("SMOKE FAIL: hud gauges")
		get_tree().quit(1)
		return
	# Phase 10ap: Eram Park's Ferris wheel and lake (owner's pack images 05 and 14)
	var eram := get_node_or_null("Places/Place_eram_park")
	var fw: Node3D = eram.get_node_or_null("FerrisWheel") if eram else null
	var fw_tris := 0
	if fw:
		for part in ["Frame", "Wheel"]:
			fw_tris += (fw.get_node(part) as MeshInstance3D).mesh.get_faces().size() / 3
		fw_tris += (fw.get_node("Cabins") as MultiMeshInstance3D).multimesh.mesh.get_faces().size() / 3 * Places.FerrisWheel.CABINS
	var lake_ok: bool = eram != null and eram.get_node_or_null("Lake") != null and eram.get_node_or_null("EramFront/EramName") != null   # 10au: and the name sign
	print("SMOKE ERAM wheel=%s tris=%d lake=%s" % [fw != null, fw_tris, lake_ok])
	# Phase 10aq: Mehrabad's control tower (owner's pack image 05)
	var tower := get_node_or_null("Places/Place_mehrabad_airport/ControlTower") as Node3D
	var tw_tris := 0
	if tower:
		for c in tower.get_children():
			if c is MeshInstance3D:
				tw_tris += (c as MeshInstance3D).mesh.get_faces().size() / 3
	print("SMOKE ATC tower=%s at=%s tris=%d" % [tower != null, tower.global_position if tower else Vector3.ZERO, tw_tris])
	if tower == null or tw_tris > 5000:
		print("SMOKE FAIL: control tower")
		get_tree().quit(1)
		return
	# Phase 10ar: the Science and Research campus (owner's pack image 13)
	var campus := get_node_or_null("Places/Place_science_research")
	var cp_tris := 0
	if campus:
		for c in campus.get_children():
			if c is MeshInstance3D:
				cp_tris += (c as MeshInstance3D).mesh.get_faces().size() / 3
	var cp_name: bool = campus != null and campus.get_node_or_null("CampusName") != null
	print("SMOKE CAMPUS name=%s tris=%d" % [cp_name, cp_tris])
	# Phase 10as/10ax: the green overhead signs over Azadi Street (pack image 03) and the Lashgari
	# expressway (pack image 05); their posts must stand off the asphalt
	for gi in [["AzadiGantry", Places.GANTRY_HALF], ["MehrabadGantry", Places.MEHRABAD_HALF], ["NavvabGantry", Places.NAVVAB_HALF]]:
		var gantry := get_node_or_null("Places/" + String(gi[0])) as Node3D
		var posts_clear := gantry != null
		var near_segs := 0
		if gantry:
			for rn in streamer.road_names:
				if (rn[1] as Vector2).distance_to(Vector2(gantry.global_position.x, gantry.global_position.z)) < 120.0:
					near_segs += 1
			for sz in [-1.0, 1.0]:
				var q: Vector3 = gantry.global_transform * Vector3(0, 0, sz * float(gi[1]))   # 10bc: the Navvab one is turned
				for rn in streamer.road_names:   # on the asphalt itself (road_at adds a 4 m margin for the sidewalk)
					var a2: Vector2 = rn[1]
					var ab: Vector2 = rn[2] - a2
					var t2 := 0.0 if ab.length_squared() < 0.01 else clampf((Vector2(q.x, q.z) - a2).dot(ab) / ab.length_squared(), 0.0, 1.0)
					var dist := Vector2(q.x, q.z).distance_to(a2 + ab * t2)
					if dist < float(rn[3]) + 0.8:
						posts_clear = false
						print("GANTRY post on road %s at %s (%.1f m from its middle)" % [rn[0], q, dist])
		print("SMOKE GANTRY %s sign=%s posts_off_road=%s road_segments_near=%d" % [gi[0], gantry != null and gantry.get_node_or_null("SignEast") != null, posts_clear, near_segs])
		if gantry == null or not posts_clear or gantry.get_node_or_null("SignEast") == null:
			print("SMOKE FAIL: gantry " + String(gi[0]))
			get_tree().quit(1)
			return
	# Phase 10ay: Enghelab Square fountain and plane trees (pack image 02); no tree in the junction itself
	var sq := get_node_or_null("Places/Place_enghelab_sq") as Node3D
	var sq_trees := 0
	var trees_out := true
	if sq and sq.get_node_or_null("SquareCrowns"):
		sq_trees = (sq.get_node("SquareCrowns") as MultiMeshInstance3D).multimesh.instance_count
		for o: Vector3 in Places.square_trees:
			if absf(o.x) < Places.ENG_ROAD.x + 1.0 or absf(o.z) < Places.ENG_ROAD.y + 1.0:
				trees_out = false
				print("SQUARE tree in junction at ", o)
	var fountain_ok: bool = sq != null and sq.get_node_or_null("FountainWater") != null and sq.get_node_or_null("FountainSpray") != null
	print("SMOKE ENGHELAB fountain=%s trees=%d outside_junction=%s" % [fountain_ok, sq_trees, trees_out])
	if not fountain_ok or sq_trees == 0 or not trees_out:
		print("SMOKE FAIL: enghelab fountain/trees")
		get_tree().quit(1)
		return
	# Phase 10az: Ekbatan shop strip (pack image 04): on the sidewalk, off the asphalt
	var ek := get_node_or_null("Places/EkbatanShops") as Node3D
	var ek_clear := ek != null
	for i in Places.EKB_SPOTS.size():
		var xo := Places.ekb_spot(i)
		for lp in [Vector3(-1.2, 0, 0.6), Vector3(1.2, 0, 0.6)]:   # the street-side corners
			var w3: Vector3 = xo * lp
			var q4 := Vector2(w3.x, w3.z)
			for rn in streamer.road_names:
				var a4: Vector2 = rn[1]
				var ab4: Vector2 = rn[2] - a4
				var t4 := 0.0 if ab4.length_squared() < 0.01 else clampf((q4 - a4).dot(ab4) / ab4.length_squared(), 0.0, 1.0)
				if q4.distance_to(a4 + ab4 * t4) < float(rn[3]):
					ek_clear = false
					print("EKBATAN stand on road %s at %s" % [rn[0], q4])
	print("SMOKE EKBATAN spots=%d signs=%s off_road=%s first_at=%s" % [Places.EKB_SPOTS.size(), ek != null and ek.get_node_or_null("EkbatanSign3") != null, ek_clear, Places.ekb_spot(0).origin])
	if ek == null or not ek_clear or ek.get_node_or_null("EkbatanSign3") == null:
		print("SMOKE FAIL: ekbatan shops")
		get_tree().quit(1)
		return
	# Phase 10ba: Punak Shopping Center (pack image 10)
	var pk := get_node_or_null("Places/PunakMall") as Node3D
	var pk_ok: bool = pk != null and pk.get_child_count() == 2 and pk.get_child(0).get_node_or_null("MallName") != null and pk.get_child(1).get_node_or_null("TotemName") != null
	print("SMOKE PUNAK mall=%s at=%s" % [pk_ok, (pk.get_child(0) as Node3D).global_position if pk_ok else Vector3.ZERO])
	if not pk_ok:
		print("SMOKE FAIL: punak mall")
		get_tree().quit(1)
		return
	# Phase 10bb: Apadana playground and café (pack image 12): sidewalk pieces off the asphalt
	var ap := get_node_or_null("Places/Apadana") as Node3D
	var ap_clear := ap != null
	for i in Places.APA_SPOTS.size():
		for lp in [Vector3(-1.3, 0, 0.6), Vector3(1.3, 0, 0.6)]:
			var w5: Vector3 = Places.apa_spot(i) * lp
			var q5 := Vector2(w5.x, w5.z)
			for rn in streamer.road_names:
				var a5: Vector2 = rn[1]
				var ab5: Vector2 = rn[2] - a5
				var t5 := 0.0 if ab5.length_squared() < 0.01 else clampf((q5 - a5).dot(ab5) / ab5.length_squared(), 0.0, 1.0)
				if q5.distance_to(a5 + ab5 * t5) < float(rn[3]):
					ap_clear = false
					print("APADANA piece on road %s at %s" % [rn[0], q5])
	var ap_ok: bool = ap != null and ap.get_node_or_null("ApadanaSign2") != null and ap.get_node_or_null("ApadanaMesh") != null
	print("SMOKE APADANA ok=%s off_road=%s first_at=%s" % [ap_ok, ap_clear, Places.apa_spot(0).origin])
	if not ap_ok or not ap_clear:
		print("SMOKE FAIL: apadana")
		get_tree().quit(1)
		return
	# Phase 10at: Enghelab Street book stalls (owner's pack images 02, 17): on the sidewalk, off the asphalt
	var stalls := get_node_or_null("Places/BookStalls") as Node3D
	var stalls_clear := stalls != null
	for sx in Places.STALL_XS:
		for dz in [-0.9, 1.0]:   # back and front edges (the awning reaches z +0.85)
			var q2 := Vector2(sx, Places.STALL_Z + dz)
			for rn in streamer.road_names:
				var a3: Vector2 = rn[1]
				var ab3: Vector2 = rn[2] - a3
				var t3 := 0.0 if ab3.length_squared() < 0.01 else clampf((q2 - a3).dot(ab3) / ab3.length_squared(), 0.0, 1.0)
				if q2.distance_to(a3 + ab3 * t3) < float(rn[3]):
					stalls_clear = false
					print("STALL on road %s at %s" % [rn[0], q2])
	# Phase 10aw: Yaftabad furniture on the sidewalk (owner's pack image 11)
	var yf := get_node_or_null("Places/YaftabadFurniture") as Node3D
	var van_clear := true   # 10bd: the loading van's street-side corners stay off the asphalt
	for lp in [Vector3(-3.6, 0, 0.9), Vector3(2.2, 0, 0.9)]:
		var w6: Vector3 = Places.yaft_van() * lp
		var q6 := Vector2(w6.x, w6.z)
		for rn in streamer.road_names:
			var a6: Vector2 = rn[1]
			var ab6: Vector2 = rn[2] - a6
			var t6 := 0.0 if ab6.length_squared() < 0.01 else clampf((q6 - a6).dot(ab6) / ab6.length_squared(), 0.0, 1.0)
			if q6.distance_to(a6 + ab6 * t6) < float(rn[3]):
				van_clear = false
				print("YAFTABAD van on road %s at %s" % [rn[0], q6])
	var yf_more: bool = yf != null and yf.get_node_or_null("LoadingVan") != null and yf.get_node_or_null("ShopBoard4") != null
	print("SMOKE YAFTABAD displays=%d sign=%s boards_van=%s van_off_road=%s first_at=%s" % [Places.YAFT_SPOTS.size(), yf != null and yf.get_node_or_null("FurnitureSign0") != null, yf_more, van_clear, Places.yaft_spot(0).origin])
	if yf == null or not yf_more or not van_clear:
		print("SMOKE FAIL: yaftabad furniture")
		get_tree().quit(1)
		return
	# Phase 10av: the elevated metro by the Saeidi expressway (owner's pack image 16)
	var mv := get_node_or_null("Places/MetroViaduct") as Node3D
	var mv_tris := 0
	if mv:
		mv_tris = (mv.get_node("Deck") as MeshInstance3D).mesh.get_faces().size() / 3 + (mv.get_node("Train") as MeshInstance3D).mesh.get_faces().size() / 3
	var tangara := mv != null and (mv.get_node("Train") as MeshInstance3D).mesh.get_surface_count() > 1
	# 10cj step 7: the median barriers and the owner's Pars
	var pars_ok: bool = CarModels.spec("pars").get("file", "") == "car_pars" and ResourceLoader.exists("res://assets/models_sk/car_pars.glb")
	print("SMOKE STEP7 barriers=%d pars=%s" % [barrier_count, pars_ok])
	if barrier_count < 100 or not pars_ok:
		print("SMOKE FAIL: step 7 barriers or pars")
		get_tree().quit(1)
		return
	print("SMOKE METRO viaduct=%s tris=%d train_at=%s tangara=%s" % [mv != null, mv_tris, (mv.get_node("Train") as Node3D).global_position if mv else Vector3.ZERO, tangara])
	# 10cj step 5: the owner's Tangara train (about 11k tris, drawn only within 450 m)
	if mv == null or mv_tris > 16000 or not tangara:
		print("SMOKE FAIL: metro viaduct")
		get_tree().quit(1)
		return
	print("SMOKE BOOKSTALLS stalls=%d signs=%s off_road=%s" % [Places.STALL_XS.size(), stalls != null and stalls.get_node_or_null("BookSign1") != null, stalls_clear])
	if stalls == null or not stalls_clear:
		print("SMOKE FAIL: book stalls")
		get_tree().quit(1)
		return
	if not cp_name or cp_tris > 8000:
		print("SMOKE FAIL: campus")
		get_tree().quit(1)
		return
	if fw == null or not lake_ok or fw_tris > 25000:
		print("SMOKE FAIL: eram wheel")
		get_tree().quit(1)
		return
	print("SMOKE OK: cars=%d traffic=%d npcs=%d speed=%.1f" % [cars.size(), traffic.size(), npcs.size(), sp])
	get_tree().quit(0)

## Task 12 smoke: the car button by a moving traffic car asks to borrow it: the car stops, Arash asks,
## the driver agrees, gets out and walks off (more than 2 m from the car), and Arash ends up driving it.
func _borrow_test() -> String:
	if player.car:
		player.leave(true)
	var c: Car = null
	for t in traffic:
		if t.mode == Car.Mode.TRAFFIC and not t.is_bike and t.path.size() < 2 and not street_cars.has(t) and t.knock == Vector3.ZERO:
			c = t   # a ring car round the square (always on the road)
			break
	if c == null:
		return "borrow: no traffic car"
	c.speed = c.cruise
	player.global_position = c.global_transform * Vector3(-(c.half_w + 1.4), 0.3, -0.5)
	player.velocity = Vector3.ZERO
	_drivers_t = 0.0
	await get_tree().physics_frame
	await get_tree().process_frame
	var nc := _nearest_car()
	if _can_borrow(nc):
		c = nc   # a car in the next lane may be nearer: the button takes the nearest
	var had_driver := false
	for d: Dictionary in _drivers:
		had_driver = had_driver or d["car"] == c
	var v0 := c.speed
	_on_button("car")
	if _borrow.is_empty() or _borrow["car"] != c:
		return "borrow: the car button did not ask the traffic car (nearest %s)" % [_nearest_car()]
	var n := 0
	while not _borrow.is_empty() and n < 3000:
		await get_tree().physics_frame
		n += 1
	while player.busy > 0.0 and n < 3200:
		await get_tree().physics_frame
		n += 1
	var said: Array = borrow_log.get("said", [])
	var in_car := player.car == c
	var out_d: float = borrow_log.get("driver_d", 0.0)
	print("SMOKE BORROW seated_driver=%s v0=%.1f stopped=%s said=%s driver_out=%.1f m in_car=%s left_traffic=%s traffic=%d frames=%d" % [
		had_driver, v0, borrow_log.get("stopped", false), said, out_d, in_car, not traffic.has(c) and cars.has(c), traffic.size(), n])
	var ok: bool = borrow_log.get("stopped", false) and said == ["ask", "yes"] and out_d > 2.0 and in_car and not traffic.has(c) and had_driver
	if player.car:
		player.leave(true)
	if not ok:
		return "borrow: stopped=%s said=%s driver_out=%.1f in_car=%s driver_seated=%s" % [borrow_log.get("stopped", false), said, out_d, in_car, had_driver]
	return ""

## Task 11 smoke: the lit junctions (main / side), the lamps built round one, and two street cars sent
## along an approach on red: the first stops within 10 m before the stop line, the second queues behind
## it; on green the first drives on.
func _lights_test() -> String:
	var nj := TrafficLights.centers.size()
	if nj == 0 or lights == null:
		return "lights: no junction data"
	if player.car:
		player.leave(true)
	var astar: AStar3D = ui.map.astar
	# the lit approach nearest the player with 90 m of plain road behind it (not Enghelab's own)
	var pick: Array = []
	var best := INF
	for ji in nj:
		if TrafficLights.kinds[ji] == 2:
			continue
		var d := TrafficLights.centers[ji].distance_to(Vector2(player.global_position.x, player.global_position.z))
		if d > best:
			continue
		for r: Array in TrafficLights.rows[ji]:
			if int(r[7]) == 0:
				continue
			var back := PackedInt64Array([int(r[1]), int(r[0])])
			var run := astar.get_point_position(int(r[0])).distance_to(astar.get_point_position(int(r[1])))
			while run < 90.0 and back.size() < 40:
				var cur := back[back.size() - 1]
				var prev := back[back.size() - 2]
				var nb := astar.get_point_connections(cur)
				if nb.size() != 2:
					break
				var nx: int = nb[0] if nb[1] == prev else nb[1]
				run += astar.get_point_position(cur).distance_to(astar.get_point_position(nx))
				back.append(nx)
			if run < 90.0:
				continue
			var exit := -1
			for nb in astar.get_point_connections(int(r[1])):
				if nb != int(r[0]) and not TrafficLights.approaches.has(int(r[1]) * 65536 + nb):
					exit = nb
			if exit < 0:
				for nb in astar.get_point_connections(int(r[1])):
					if nb != int(r[0]):
						exit = nb
			if exit < 0:
				continue
			back.reverse()
			back.append(exit)
			pick = [ji, r, back]
			best = d
			break
	if pick.is_empty():
		return "lights: no approach with 90 m of road behind it"
	var ji: int = pick[0]
	var row: Array = pick[1]
	var ids: PackedInt64Array = pick[2]
	var phase := int(row[2])
	var cars2: Array[Car] = []
	for k in street_cars.size():
		var c: Car = street_cars[k]
		if k < street_active and c.mode == Car.Mode.TRAFFIC and c.knock == Vector3.ZERO and not c.is_bike and cars2.size() < 2:
			cars2.append(c)
	if cars2.size() < 2:
		return "lights: no two street cars"
	var keep_pos := player.global_position
	var jc := Vector3(TrafficLights.centers[ji].x, 0, TrafficLights.centers[ji].y)
	var pole := Vector3(float(row[4]), 0, float(row[5]))
	player.global_position = pole + (pole - jc).normalized() * 3.0 + Vector3(0, 0.3, 0)
	player.velocity = Vector3.ZERO
	streamer.stream_now(jc)
	lights.rebuild(jc)
	var lamps := lights.lamps_shown
	# red for this direction for the next 15.5 s
	TrafficLights.clock = fposmod(16.5 - TrafficLights.offsets[ji] + phase * TrafficLights.HALF, TrafficLights.CYCLE)
	var route := PackedVector3Array()
	var side := PackedFloat32Array()
	for k in ids.size():
		route.append(astar.get_point_position(ids[k]))
		if k > 0:
			side.append(ui.map.lane_shift(ids[k - 1], ids[k]))
	var start_s := [0.0, 16.0]
	for q in 2:
		var c := cars2[q]
		c.path = route
		c.path_side = side
		TrafficLights.plan(c, ids)
		c.path_i = 0
		c.path_s = 0.0
		# start (stop line - 60 m) for the first car, 16 m behind it for the second
		var want: float = c.light_stops[0] - 60.0 - start_s[q] if c.light_stops.size() > 0 else 0.0
		while c.path_i < route.size() - 2 and c.light_cum[c.path_i + 1] < want:
			c.path_i += 1
		c.path_s = maxf(want - c.light_cum[c.path_i], 0.0)
		c._side = -1.0
		c._prev_d = Vector3.ZERO
		c.rejoin = 1.0
		c.speed = c.cruise
		c._follow_path(0.0, false)
	if cars2[0].light_stops.is_empty():
		return "lights: no stop line on the test route"
	var a := cars2[0]
	var b := cars2[1]
	var n := 0
	while n < 900:
		await get_tree().physics_frame
		n += 1
		if n > 120 and a.speed < 0.2 and b.speed < 0.2:
			break
	var line := a.light_stops[0]
	var a_gap := line - (a.light_cum[a.path_i] + a.path_s + a.half_l)
	var q_gap := a.global_position.distance_to(b.global_position)
	var red_state := TrafficLights.state(ji, phase)
	var stopped := a.speed < 0.3 and a_gap >= -0.5 and a_gap <= 10.0
	var queued := b.speed < 0.3 and q_gap < 12.0
	var p_red := a.global_position
	var a_v := a.speed
	var b_v := b.speed
	TrafficLights.clock = fposmod(0.5 - TrafficLights.offsets[ji] + phase * TrafficLights.HALF, TrafficLights.CYCLE)
	for i in 240:
		await get_tree().physics_frame
	var moved := a.global_position.distance_to(p_red)
	var green_state := TrafficLights.state(ji, phase)
	print("SMOKE LIGHTS junctions=%d main=%d side=%d approaches=%d lamps_here=%d rebuild=%.2f ms junction=%d kind=%d red=%d: car stopped %.1f m before the line (v %.2f, %d frames), queue of 2 gap %.1f m (v %.2f); green=%d: moved %.1f m in 4 s" % [
		nj, TrafficLights.n_main, TrafficLights.n_side, TrafficLights.approaches.size(), lamps, lights.rebuild_us / 1000.0, ji, TrafficLights.kinds[ji],
		red_state, a_gap, a_v, n, q_gap, b_v, green_state, moved])
	for c in cars2:
		c.path = PackedVector3Array()   # back to the street traffic's own routes
	player.global_position = keep_pos
	if TrafficLights.n_main < 30 or TrafficLights.n_side < 10 or lamps < 3:
		return "lights: %d main, %d side junctions, %d lamps" % [TrafficLights.n_main, TrafficLights.n_side, lamps]
	if not stopped or not queued or moved < 5.0:
		return "lights: stopped=%s (%.1f m) queued=%s (%.1f m) moved on green %.1f m" % [stopped, a_gap, queued, q_gap, moved]
	return ""

## Phase 10h smoke: walking up to a car parked along a street swaps in a real Car the button finds.
func _street_swap_test() -> String:
	var live: Array = streamer.parked_slots.filter(func(sl): return is_instance_valid(sl["mi"]))
	if live.is_empty():
		print("SMOKE STREETSWAP no street-parked slot loaded, skipped")
		return ""
	var slot: Dictionary = live[0]
	var keep := player.global_position
	var o: Vector3 = (slot["xf"] as Transform3D).origin
	player.global_position = o + Vector3(3.0, 0.0, 0.0)
	_swap_t = 0.0
	_swap_street_parked(1.0)
	var c: Car = slot.get("car")
	var found := _nearest_car()
	var ok: bool = c != null and found == c and c.model == String(slot["mdl"])
	if c:
		_unswap(c)
	player.global_position = keep
	print("SMOKE STREETSWAP model=%s swapped=%s nearest=%s" % [slot["mdl"], c != null, ok])
	# Phase 10k: catalog building models placed in the loaded cells (0 while the catalog is empty)
	var bld_nodes := 0
	for n in streamer.find_children("Bld_*", "MultiMeshInstance3D", true, false):
		bld_nodes += (n as MultiMeshInstance3D).multimesh.instance_count
	print("SMOKE BUILDINGS catalog=%d instances=%d" % [Buildings.CATALOG.size(), bld_nodes])
	# Phase 10m: the pack's street pieces (joub_chenar, kiosks, phone booths) in the loaded cells
	var prop := {"joub_chenar": 0, "news_kiosk": 0, "phone_booth": 0}
	var prop_mmi := 0
	for part in ["near", "far"]:
		for n in get_tree().get_nodes_in_group("street_props_" + part):
			prop_mmi += 1
			if part == "near":
				prop[String(n.get_meta("prop"))] += (n as MultiMeshInstance3D).multimesh.instance_count
	print("SMOKE STREETPROPS joub=%d kiosk=%d booth=%d multimeshes=%d planned joub=%d kiosk=%d booth=%d" % [prop["joub_chenar"], prop["news_kiosk"], prop["phone_booth"], prop_mmi, streamer.joub_total, streamer.kiosk_total, streamer.booth_total])
	# 10bw: the owner's street kit (StreetKit, placed offline into assets/map/k_*.json): every kind's
	# merged one-surface mesh, the props planned in the loaded tiles and their MultiMeshes (no frames awaited)
	var kit_mm := 0
	var kit_inst := 0
	for n in get_tree().get_nodes_in_group("street_kit"):
		kit_mm += 1
		kit_inst += int(n.get_meta("kit_count", 0))
	var kit_meshes := 0
	for k in StreetKit.ORDER:
		var km := StreetKit.mesh(k)
		if km != null and km.get_surface_count() == 1:
			kit_meshes += 1
	var kt := StreetKit.read_tile("res://assets/map/t_0_-1.json")
	print("SMOKE STREETKIT meshes=%d/%d planned=%d %s cell_meshes=%d props_in_them=%d tile_0_-1=%s" % [kit_meshes,
		StreetKit.ORDER.size(), Streamer.kit_total, str(Streamer.kit_kinds), kit_mm, kit_inst,
		str(kt.keys())])
	print("SMOKE PARKMODELS placed=%d in_tree=%d parks=%s blocks=%d" % [ParkModels.placed, get_tree().get_nodes_in_group("park_models").size(), str(ParkModels.data().get("parks", {}).keys()), (ParkModels.data().get("blocks", []) as Array).size()])
	var tree_mm := get_tree().get_nodes_in_group("park_trees").size()
	var td := ParkModels.tree_data()
	var t_planned: int = (td.get("boulevards", []) as Array).size()
	for pid in td.get("parks", {}):
		t_planned += (td["parks"][pid] as Array).size()
	print("SMOKE TREES placed=%d planned=%d multimeshes=%d" % [ParkModels.trees_placed, t_planned, tree_mm])
	if ParkModels.trees_placed < 30 or tree_mm < 2:
		return "park trees placed %d multimeshes %d" % [ParkModels.trees_placed, tree_mm]
	print("SMOKE MARKET signs_loaded=%d rows_planned=%d" % [get_tree().get_nodes_in_group("market_signs").size(), int(Streamer.kit_kinds.get("mkt", 0))])
	if kit_meshes != StreetKit.ORDER.size() or kt.get("rail", []).is_empty() or Streamer.kit_total == 0 or kit_mm == 0:
		return "street kit: meshes %d, planned %d" % [kit_meshes, Streamer.kit_total]
	return "" if ok else "street parked car not swapped in"

## Phase 10h smoke: at night a parked car shows no lamps and its headlamp glass is the dark twin;
## the same car lights up once driven and goes dark again when left; a traffic car is lit.
func _parked_lamps_test() -> String:
	day_night.set_hour(23.0)
	var c: Car = cars[0]
	var t: Car = traffic[0] if traffic.size() > 0 else null
	var parked_on := c._night_nodes.any(func(n): return n.visible)
	c.mode = Car.Mode.PLAYER
	var driven_on := c._night_nodes.is_empty() or c._night_nodes.any(func(n): return n.visible)
	c.mode = Car.Mode.PARKED
	var left_on := c._night_nodes.any(func(n): return n.visible)
	var traffic_on := t == null or t._night_nodes.is_empty() or t._night_nodes.any(func(n): return n.visible)
	var dark_glass := 0
	for mi in c._glass:
		for s in mi.mesh.get_surface_count():
			if Car._lit.has(mi.get_active_material(s)):
				dark_glass += 1
	day_night.set_hour(DayNight.START_HOUR)
	# 10bt: the rain starts, follows the camera and stops (no frames awaited)
	day_night.rain = 1.0
	day_night._rain_follow()
	var rain_ok: bool = day_night._rain_fx != null and day_night._rain_fx.emitting
	day_night.rain = 0.0
	day_night._rain_follow()
	print("SMOKE RAIN ok=%s stopped=%s" % [rain_ok, not day_night._rain_fx.emitting if day_night._rain_fx else false])
	if not rain_ok:
		push_error("SMOKE FAIL: rain")
	# 10bx: wet streets in the rain and the owner's kit sign for the street names
	Streamer.set_wet(1.0)
	var wet_ok := is_equal_approx(float((Streamer._road_mat as ShaderMaterial).get_shader_parameter("wet")), 1.0)
	Streamer.set_wet(0.0)
	var dry_ok := is_equal_approx(float((Streamer._road_mat as ShaderMaterial).get_shader_parameter("wet")), 0.0)
	print("SMOKE KIT10BX wet=%s dry=%s kit_sign=%s" % [wet_ok, dry_ok, Streamer.kit_sign_on])
	if not (wet_ok and dry_ok and Streamer.kit_sign_on):
		push_error("SMOKE FAIL: wet streets or kit sign")
	print("SMOKE PARKEDLAMPS parked=%s driven=%s left=%s traffic=%s dark_glass=%d" % [parked_on, driven_on, left_on, traffic_on, dark_glass])
	if parked_on or not driven_on or left_on or not traffic_on:
		return "parked lamps: parked=%s driven=%s left=%s traffic=%s" % [parked_on, driven_on, left_on, traffic_on]
	return ""

## Phase 10f smoke: each new car's GLB is in the build, has its four wheel_* nodes, stands in the parked
## row, can be driven, and is in the traffic pool.
## Phase 10ch: a Pride at 100 km/h with the wheel hard over rolls over; a Classic 190 does not.
## Traffic never rolls over.
func _rollover_test() -> String:
	var got := {}
	for m in ["pride", "benz190", "traffic"]:
		var c := Car.new()
		add_child(c)
		c.setup("pride" if m == "traffic" else m, Color(0.8, 0.8, 0.8), false)
		c.world = self
		c.global_transform = Transform3D(Basis(), Vector3(9000, 0, 9000))
		if m != "traffic":
			c.mode = Car.Mode.PLAYER
		c.speed = 100.0 / 3.6
		var was := false
		for i in 90:
			c.drive(0.3, 1.0, 1.0 / 60.0)
			was = was or c.flipped
		got[m] = was
		var hd: Dictionary = CarModels.handling(c.model)
		print("SMOKE ROLLOVER %s flipped=%s speed_after=%.1f grip=%.1f flip=%.1f" % [m, was, c.speed, hd["grip"], hd["flip"]])
		c.queue_free()
	if not got["pride"] or got["benz190"] or got["traffic"]:
		return "rollover: pride=%s benz190=%s traffic=%s" % [got["pride"], got["benz190"], got["traffic"]]
	# Phase 10cj step 4b: how often the cheap Iranian cars tip over, over a sweep of speeds (60..140
	# km/h) and wheel inputs (0.3..1.0) held for 1.5 s. Before 4b this was ROLL_RATE_OLD of the tries.
	var tries := 0
	var flips := 0
	for m in ROLL_SWEEP_MODELS:
		for kmh in range(60, 150, 10):
			for st10 in range(3, 11):
				var c := Car.new()
				add_child(c)
				c.setup(m, Color(0.8, 0.8, 0.8), false)
				c.world = self
				c.global_transform = Transform3D(Basis(), Vector3(9000, 0, 9000))
				c.mode = Car.Mode.PLAYER
				c.speed = float(kmh) / 3.6
				var f := false
				for i in 90:
					c.drive(0.3, float(st10) / 10.0, 1.0 / 60.0)
					f = f or c.flipped
				tries += 1
				flips += 1 if f else 0
				c.queue_free()
	var rate := float(flips) / float(tries)
	print("SMOKE ROLLOVER sweep flips=%d tries=%d rate=%.3f old=%.3f ratio=%.2f" % [flips, tries, rate, ROLL_RATE_OLD, rate / ROLL_RATE_OLD])
	if rate / ROLL_RATE_OLD > 0.3 or flips == 0:
		return "rollover sweep: rate %.3f (old %.3f)" % [rate, ROLL_RATE_OLD]
	return ""

const ROLL_SWEEP_MODELS := ["pride", "paykan", "paykan_pickup", "tondar", "206", "405", "pars", "samand", "taxi_sk"]
const ROLL_RATE_OLD := 0.812   # build 297 (1898496): 526 of 648 tries

func _new_cars_test() -> String:
	var pool := CarModels.model_names()
	for m: String in CarModels.NEW_CARS:
		var file: String = CarModels.spec(m)["file"]
		var path := "res://assets/cars_v2/%s.glb" % file
		if not ResourceLoader.exists(path):
			return "new car %s: %s missing" % [m, path]
		var inst := (load(path) as PackedScene).instantiate()
		var wheels := inst.find_children("wheel_*", "", true, false).size()
		inst.free()
		var parked: Car = null
		for c in cars:
			if c.model == m:
				parked = c
		if parked == null:
			return "new car %s not in the parked row" % m
		var before := parked.global_position
		parked.mode = Car.Mode.PLAYER
		for i in 30:
			parked.drive(1.0, 0.0, 1.0 / 60.0)
		var moved := absf(parked.speed) > 0.5
		parked.speed = 0.0
		parked.mode = Car.Mode.PARKED
		parked.global_position = before
		print("SMOKE NEWCAR %s file=%s wheels=%d parked=yes drives=%s traffic_pool=%s" % [m, file, wheels, moved, pool.has(m)])
		if wheels != 4 or not moved or not pool.has(m):
			return "new car %s: wheels=%d drives=%s pool=%s" % [m, wheels, moved, pool.has(m)]
	return ""

## Phase 10cj step 3 smoke: Arash gets on the JAWA like on the 125, rides it, wears the helmet on his
## head while riding (its centre 0 to 35 cm above the head bone) and not after getting off.
func _jawa_test() -> String:
	var jw := jawa
	if jw == null:
		return "jawa not parked"
	var keep := player.global_position
	jw.global_position = jw.global_position   # parked by the row
	player.global_position = jw.global_transform * Vector3(-2.5, 0.1, 0.0)
	await _wait(2)
	player.enter(jw)
	for i in 600:
		if player.car == jw:
			break
		await get_tree().physics_frame
	if player.car != jw:
		return "did not get on the jawa"
	await _wait(3)
	var hv := player.body.helmet != null and player.body.helmet.visible
	var head_top := player.body.global_position.y
	var hc := Vector3.ZERO
	if player.body.helmet:
		var hb := AABB()
		var first := true
		for mi in player.body.helmet.find_children("*", "MeshInstance3D", true, false):
			var b := (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			hb = b if first else hb.merge(b)
			first = false
		hc = hb.get_center()
		var sk := player.body.skel
		var hbone := sk.find_bone("Head")
		head_top = (sk.global_transform * sk.get_bone_global_pose(hbone)).origin.y   # the head bone (neck end of the skull)
	var on_head := hv and hc.y - head_top > -0.05 and hc.y - head_top < 0.35 and Vector2(hc.x - jw.global_position.x, hc.z - jw.global_position.z).length() < 1.2
	var p0 := jw.global_position
	for i in 60:
		jw.drive(1.0, 0.0, 1.0 / 60.0)
	var rides := jw.speed > 1.0
	jw.speed = 0.0
	player.leave(true)
	var off := player.body.helmet == null or not player.body.helmet.visible
	jw.global_position = p0
	player.global_position = keep
	print("SMOKE JAWA rider=%s helmet=%s helmet_y=%.2f head_bone_y=%.2f rides=%s helmet_off=%s" % [player.body.visible, hv, hc.y, head_top, rides, off])
	if not (on_head and rides and off):
		return "jawa: helmet=%s on_head=%s rides=%s off=%s" % [hv, on_head, rides, off]
	return ""

## Phase 10cj step 2 smoke: one line per new model (models_sk, models_muse): it builds, its body is
## its real length (front to back along Z) and not wider than long, a model with its own wheels has two
## at the front (-Z), it drives, and its top speed is the owner's. Then the traffic rules.
const EXTRA_TOP := {"paykan": 120, "citybus": 85, "garbage": 80, "ambulance": 140, "firetruck": 140,
	"p3008": 200, "fairlady": 210, "dodge": 320, "vgt": 330}
func _extra_cars_test() -> String:
	var pride_top := float(CarModels.spec("pride")["top_kmh"])
	var spot := player.global_position + Vector3(0, 0, 0)
	for m: String in CarModels.extra_names():
		var sp: Dictionary = CarModels.spec(m)
		var path := "res://assets/%s/%s.glb" % [CarModels.EXTRA_DIRS[sp["dir"]], sp["file"]]
		if not ResourceLoader.exists(path):
			return "extra car %s: %s missing" % [m, path]
		var c := Car.new()
		add_child(c)
		c.setup(m, CarModels.PAINTS[1])
		c.global_position = spot + Vector3(0, 0, -400.0)
		var box: AABB = c.visual.get_meta("box") if c.visual.has_meta("box") else AABB()
		var L: float = sp["len"]
		var len_ok := absf(box.size.z - L) < L * 0.12 and box.size.x < box.size.z and box.size.y > 0.5
		var spin: Array = c.visual.get_meta("spin") if c.visual.has_meta("spin") else []
		var fronts := 0
		for w: Dictionary in spin:
			if w.get("front", false):
				fronts += 1
		var wheels_ok := spin.is_empty() or (spin.size() == 4 and fronts == 2)
		c.mode = Car.Mode.PLAYER
		c.no_tip = true
		for i in 30:
			c.drive(1.0, 0.0, 1.0 / 60.0)
		var drives := c.speed > 0.5
		var top := float(sp["top_kmh"])
		var top_ok: bool = not EXTRA_TOP.has(m) or is_equal_approx(top, float(EXTRA_TOP[m]))
		if not sp.get("heavy", false) and not sp.get("work", false) and m != "paykan" and top < pride_top:
			top_ok = false   # the Pride stays the slowest new car (10cj, owner: Pride 150, the old Paykan 120 under it)
		print("SMOKE EXTRACAR %s dir=%s len=%.2f/%.2f wid=%.2f h=%.2f wheels=%d front=%d drives=%s top=%d ok=%s" % [
			m, sp["dir"], box.size.z, L, box.size.x, box.size.y, spin.size(), fronts, drives, int(top), len_ok and wheels_ok and drives and top_ok])
		c.queue_free()
		if not (len_ok and wheels_ok and drives and top_ok):
			return "extra car %s: len %.2f/%.2f wid %.2f wheels %d front %d drives %s top %d" % [m, box.size.z, L, box.size.x, spin.size(), fronts, drives, int(top)]
	await get_tree().process_frame
	# traffic rules
	var sb_night := CarModels.traffic_chance("schoolbus", 3.0)
	var sb_morning := CarModels.traffic_chance("schoolbus", 7.5)
	var sb_noon := CarModels.traffic_chance("schoolbus", 13.0)
	var gb_early := CarModels.traffic_chance("garbage", 6.0)
	var gb_day := CarModels.traffic_chance("garbage", 14.0)
	var rare := maxf(CarModels.traffic_chance("dodge", 12.0), CarModels.traffic_chance("vgt", 12.0))
	var g := _main_graph()
	var bus: Car = null
	for c: Car in special_cars:
		if c.model == "citybus":
			bus = c
			break
	var on_main := false
	if bus != null and g != null:
		var got := false
		for t in 20:   # some carriageway ends are dead ends: try other starts as the game does later
			var id := _main_point_near(player.global_position, 0.0, 1.0e6)
			if id >= 0 and _give_main_route(bus, id):
				got = true
				break
		if got:
			on_main = true
			for k in range(1, bus.path.size()):
				var a := ui.map.astar.get_closest_point(bus.path[k - 1])
				var b := ui.map.astar.get_closest_point(bus.path[k])
				if ui.map.lane_shift(a, b) == 0.0 and not ui.map._lanes.has(a * 65536 + b):
					on_main = false
			bus.path = PackedVector3Array()
	var no_police := not CarModels.EXTRA.has("police") and not CarModels.MODELS.has("police")
	var tip_ok := true
	for c: Car in special_cars:
		tip_ok = tip_ok and c.mode == Car.Mode.TRAFFIC   # traffic never tips (Car tips in PLAYER mode only)
	var rules_ok := sb_night == 0.0 and sb_morning > 0.5 and sb_noon > 0.5 and gb_early > 3.0 * gb_day and rare < 0.05 \
		and on_main and no_police and tip_ok and special_cars.size() == CarModels.traffic_specials().size()
	print("SMOKE TRAFFICRULES specials=%d main_nodes=%d bus_on_main=%s school 3h=%.2f 7h30=%.2f 13h=%.2f garbage 6h=%.2f 14h=%.2f rare=%.3f no_police=%s ok=%s" % [
		special_cars.size(), g.get_point_count() if g else 0, on_main, sb_night, sb_morning, sb_noon, gb_early, gb_day, rare, no_police, rules_ok])
	if not rules_ok:
		return "traffic rules"
	return ""

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _process(delta: float) -> void:
	if not Profiler.on:
		_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_timed(delta)
	Profiler.add("main", Time.get_ticks_usec() - t0)

## Phase 10aj smoke test: a walker stops at a shop front and walks on, two walkers talk and walk on,
## and a walker at a zebra crosses to the other kerb (waiting while a moving car is near).
func _test_walker_life() -> String:
	var sw := street_walkers
	var vis: Array = []
	for w in sw.walkers:
		if (w["body"] as Person).visible and (w["line"] as PackedVector3Array).size() >= 2 and int(w["st"]) == StreetWalkers.WALK:
			vis.append(w)
	if vis.size() < 3:
		return "walker life: fewer than 3 walkers placed"
	var w0: Dictionary = vis[0]
	sw.start_shop(w0)
	var shop_ok := int(w0["st"]) == StreetWalkers.SHOP
	for i in 40:
		sw._act(w0, 0.25, false)
	shop_ok = shop_ok and int(w0["st"]) == StreetWalkers.WALK
	var w1: Dictionary = vis[1]
	var w2: Dictionary = vis[2]
	sw.start_talk(w1, w2)
	var talk_ok := int(w1["st"]) == StreetWalkers.TALK and (w1["face"] as Vector3).dot(w2["face"]) < -0.9
	for i in 60:
		sw._act(w1, 0.25, false)
		sw._act(w2, 0.25, false)
	talk_ok = talk_ok and int(w1["st"]) == StreetWalkers.WALK and int(w2["st"]) == StreetWalkers.WALK
	sw._gather()
	var cross_ok := true
	var waited := false
	if not sw._zebras.is_empty():
		var z: PackedVector3Array = sw._zebras[0]
		var wc: Dictionary = vis[0]
		(wc["body"] as Person).global_position = z[0] + Vector3(3, 0, 0)
		cross_ok = sw._to_zebra(wc)
		# a moving car on the zebra: the walker waits
		var dcar: Car = cars[3]
		var keep := dcar.global_transform
		var keep_speed := dcar.speed
		dcar.global_position = (z[0] + z[1]) * 0.5
		dcar.speed = 8.0
		StreetWalkers.player_car = dcar
		for i in 40:
			sw._act(wc, 0.1, false)
		waited = int(wc["st"]) == StreetWalkers.WAIT
		dcar.speed = keep_speed
		dcar.global_transform = keep
		StreetWalkers.player_car = null
		var before := sw.crossed
		for i in 600:
			if int(wc["st"]) == StreetWalkers.WALK:
				break
			sw._act(wc, 0.1, false)
		cross_ok = cross_ok and waited and sw.crossed == before + 1
	print("WALKER LIFE: shop stop %s, talk %s, zebras %d, waited for car %s, crossed %s; pool %d walkers, %d street cars (fixed); counts %s; recycled behind: walkers %d, cars %d" % [
		shop_ok, talk_ok, sw._zebras.size(), waited, cross_ok, sw.walkers.size(), street_cars.size(), sw.state_counts(), sw.recycled_behind, recycled_behind])
	if not shop_ok:
		return "walker did not stop at a shop front and walk on"
	if not talk_ok:
		return "two walkers did not talk and walk on"
	if not cross_ok:
		return "walker did not wait and cross at the zebra"
	return ""
