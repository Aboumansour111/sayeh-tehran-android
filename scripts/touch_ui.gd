class_name TouchUI
extends CanvasLayer
## Multi-touch controls and the HUD. Left half: floating joystick. Right half: drag to look.
## Buttons are drawn as Controls but hit-tested here so they work with any finger.

signal button(name: String)
signal quality_changed(level: int)   # Phase 10o: 0 automatic, 1 low, 2 medium, 3 high
var gfx_quality := 0
signal resolution_changed(i: int)   # H4: 0 the level's own, 1 0.60, 2 0.70, 3 0.80
var res_choice := 0

var move := Vector2.ZERO
var look := Vector2.ZERO   # accumulated drag since last read
var joy_index := -1
var joy_origin := Vector2.ZERO
var joy_pos := Vector2.ZERO
var look_index := -1
var look_last := Vector2.ZERO
var buttons := {}          # name -> Control
var held := {}             # touch index -> button name
const JOY_R := 90.0

var root: Control
var joy_draw: Control
var objective: Label
var message: Label
var timer_lbl: Label
var fps_lbl: Label
var _fps_t := 0.0
var _max_dt := 0.0   # Phase 10af: slowest frame since the stats line was last written
var _measuring := false
var crosshair: Control
var title_box: Control
var credits_box: Control
var credits_btn: Control
var free_btn: Control
var wallet_lbl: Label   # phase 2: money and reputation, under the minimap
var clock_lbl: Label    # Phase 10h: the game clock over the minimap
var level_lbl: Label    # Phase 10be: top bar level number
var rep_lbl: Label      # Phase 10be: top bar reputation
var hud_text: HudText   # B1
var _paused := false    # Phase 10be: the pause button stopped game time
const TOP_BAR := Rect2(16, 14, 420, 48)
const TOP_AVATAR := Vector2(40, 38)
const TOP_LEVEL_C := Vector2(70, 22)
const TOP_XP := Rect2(84, 42, 66, 8)
const TOP_COIN := Rect2(160, 22, 132, 32)
const TOP_COIN_TEXT := Vector2(196, 24)
const TOP_REP := Rect2(300, 22, 130, 32)
const TOP_REP_TEXT := Vector2(336, 24)
var clock_text := ""
var area_lbl: Label   # v9.3: neighbourhood name, fades in and out at the bottom
var _area_t := 0.0
var font_b: FontFile
var font_r: FontFile
var map: Minimap
var specs := {}            # id -> [offset, size, left, height] as first laid out
## v9.5 A2: every button background except the fire button's is drawn by this one Control, before any
## label, so the renderer batches the backgrounds together and the labels together (HUD draw calls).
var btn_bg: Control
const HudGauges := preload("res://scripts/hud_gauges.gd")
var gauges: Control        # Phase 10an: compass strip and speedometer, one mesh (scripts/hud_gauges.gd)
var btn_styles := {}       # id -> StyleBoxFlat drawn by btn_bg
var _bg_sig := -1
var _bg_mesh: ArrayMesh

# ---- v9 controls settings (saved in user://settings.cfg)
var steer_slider := false  # Phase 8c: arrow buttons are the default again (drawn, GTA-style); slider in settings
var steer_sens := 1.0
var look_sens := 1.0
var left_handed := false   # drive mode: pedals on the left, steering on the right
var btn_scale := 1.0
var music_vol := 0.8
var sfx_vol := 1.0
var station := "drive"     # radio station in the car (Music.STATIONS), saved
var settings_box: Control
## D1: steering by tilting the phone (off by default; saved in the settings file)
var tilt_steer := false
var tilt_override := Vector3.ZERO   # smoke test: a gravity vector used instead of the sensor
const TILT_FULL_DEG := 25.0   # tilt for full lock
const TILT_DEAD_DEG := 3.0

## D1: steering from the gravity vector in screen axes (x right, y up): the phone turned like a wheel,
## right side down, steers right. No sensor (zero vector) gives 0.
static func tilt_from_gravity(g: Vector3, sens := 1.0) -> float:
	var n := g.length()
	if n < 1.0:
		return 0.0
	var deg := rad_to_deg(asin(clampf(g.x / n, -1.0, 1.0)))
	if absf(deg) < TILT_DEAD_DEG:
		return 0.0
	return clampf((deg - signf(deg) * TILT_DEAD_DEG) / (TILT_FULL_DEG - TILT_DEAD_DEG) * sens, -1.0, 1.0)

func tilt_input() -> float:
	if not tilt_steer:
		return 0.0
	var g := tilt_override
	if g == Vector3.ZERO:
		g = Input.get_gravity()
		if g == Vector3.ZERO:
			g = Input.get_accelerometer()
	return tilt_from_gravity(g, steer_sens)
## C2: the garage rows in the pause menu; main sets the provider (returns [[model, text, enabled], ...]).
var garage_rows: Callable
var garage_box: VBoxContainer
const SETTINGS_PATH := "user://settings.cfg"
var show_stats := false

func _ready() -> void:
	font_b = load("res://fonts/Vazirmatn-Bold.ttf")
	font_r = load("res://fonts/Vazirmatn-Regular.ttf")
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	btn_bg = Control.new()
	btn_bg.name = "ButtonBackgrounds"
	btn_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_bg.draw.connect(_draw_btn_bg)
	root.add_child(btn_bg)
	gauges = HudGauges.new()
	gauges.visible = false
	root.add_child(gauges)
	joy_draw = Control.new()
	joy_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	joy_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_draw.draw.connect(_draw_joy)
	root.add_child(joy_draw)
	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.draw.connect(func():
		crosshair.draw_arc(Vector2.ZERO, 9, 0, TAU, 24, Color(1, 1, 1, 0.85), 2.0)
		crosshair.draw_circle(Vector2.ZERO, 2.0, Color(1, 1, 1, 0.9)))
	root.add_child(crosshair)
	objective = _label(font_b, 26, HORIZONTAL_ALIGNMENT_RIGHT)
	objective.anchor_left = 0.35; objective.anchor_right = 1.0
	objective.offset_left = 0; objective.offset_right = -112; objective.offset_top = 96; objective.offset_bottom = 194   # 10an: under the compass; 10be: under the map and pause buttons
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(objective)
	message = _label(font_b, 30, HORIZONTAL_ALIGNMENT_CENTER)
	message.anchor_left = 0.15; message.anchor_right = 0.85; message.anchor_top = 0.62; message.anchor_bottom = 0.62
	message.offset_bottom = 110
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(message)
	timer_lbl = _label(font_r, 22, HORIZONTAL_ALIGNMENT_LEFT)
	timer_lbl.position = Vector2(280, 118)   # 10be: right of the minimap (the top bar took the corner)
	root.add_child(timer_lbl)
	# Debug builds: FPS and draw calls for the owner's phone test (hidden in release).
	fps_lbl = _label(font_r, 18, HORIZONTAL_ALIGNMENT_LEFT)
	fps_lbl.position = Vector2(280, 150)   # 10be: right of the minimap, under the race timer (the top bar took y 14-62)
	# Phase 10aa: the stats line is English with ASCII digits. With the phone's Persian locale the font's
	# locl feature drew some digits Persian and the decimal point as a Persian separator ("17.2" read "۱۷:۲").
	fps_lbl.language = "en"
	fps_lbl.text_direction = Control.TEXT_DIRECTION_LTR
	fps_lbl.visible = show_stats   # Phase 9c: off by default, on from settings
	root.add_child(fps_lbl)
	# Phase 10be: top bar after hud_reference_1 (avatar, level, coins, reputation). Its pills and icons are
	# drawn in the shared button mesh; the three numbers use the clock's font, size and outline and sit next
	# to it in draw order, so their glyphs batch with it.
	wallet_lbl = _label(font_r, 20, HORIZONTAL_ALIGNMENT_LEFT)   # the coins
	wallet_lbl.position = TOP_COIN_TEXT
	wallet_lbl.size = Vector2(92, 28)
	level_lbl = _label(font_r, 20, HORIZONTAL_ALIGNMENT_CENTER)
	level_lbl.position = TOP_LEVEL_C - Vector2(16, 14)
	level_lbl.size = Vector2(32, 28)
	rep_lbl = _label(font_r, 20, HORIZONTAL_ALIGNMENT_LEFT)
	rep_lbl.position = TOP_REP_TEXT
	rep_lbl.size = Vector2(92, 28)
	for tl: Label in [wallet_lbl, level_lbl, rep_lbl]:
		tl.add_theme_constant_override("outline_size", 6)
		tl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tl.visible = false
		root.add_child(tl)
	# Phase 10h: the game clock (Persian digits) over the minimap; same font, size and outline as the
	# wallet line and next to it in draw order, so its glyphs batch with it (no new draw call)
	clock_lbl = _label(font_r, 20, HORIZONTAL_ALIGNMENT_CENTER)
	clock_lbl.position = Vector2(28, 80)
	clock_lbl.size = Vector2(230, 28)
	clock_lbl.add_theme_constant_override("outline_size", 6)
	clock_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	clock_lbl.visible = false
	root.add_child(clock_lbl)
	hud_text = HudText.new()   # B1: draws the five labels above in two canvas draws
	hud_text.name = "HudText"
	hud_text.setup(font_r, [timer_lbl, wallet_lbl, level_lbl, rep_lbl, clock_lbl] as Array[Label])
	root.add_child(hud_text)
	# v8 stage 5a: minimap (tap = full map)
	map = Minimap.new()
	map.visible = false
	root.add_child(map)
	area_lbl = _label(font_b, 40, HORIZONTAL_ALIGNMENT_CENTER)
	area_lbl.anchor_left = 0; area_lbl.anchor_right = 1; area_lbl.anchor_top = 0.80; area_lbl.anchor_bottom = 0.80
	area_lbl.offset_bottom = 60
	area_lbl.add_theme_constant_override("outline_size", 10)
	area_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	area_lbl.modulate.a = 0.0
	root.add_child(area_lbl)
	_add_button("fire", "شلیک", Vector2(-150, -150), 120)
	_add_button("action", "شناسایی", Vector2(-300, -110), 96)
	_add_button("car", "سوار شو", Vector2(-150, -300), 96)
	# Phase 8c: driving controls are drawn icons (arrows, pedals, horn) in the shared button mesh
	_add_button("steer_l", "", Vector2(115, -115), 150, true, 0.0, 0.32)
	_add_button("steer_r", "", Vector2(290, -115), 150, true, 0.0, 0.32)
	_add_button("gas", "", Vector2(-110, -160), 116, false, 200)
	_add_button("brake", "", Vector2(-255, -120), 116, false, 130)
	_add_button("horn", "", Vector2(-300, -265), 84)
	_add_button("hbrake", "", Vector2(-400, -110), 92)   # 10bh: handbrake, left of the brake pedal
	_add_button("cam", "دوربین", Vector2(110, -270), 84, true)
	_add_button("reset", "برگرداندن\nماشین", Vector2(230, -270), 96, true)
	_add_button("settings", "تنظیمات", Vector2.ZERO, 84, true)
	_add_button("map", "نقشه", Vector2.ZERO, 68, true)     # 10be: top right, left of the gear
	_add_button("pause", "توقف", Vector2.ZERO, 68, true)
	_add_button("radio", "رادیو", Vector2(-430, -250), 84)
	# v9.4 on foot, GTA style: jump above the fire button's left, sprint held under the thumb
	_add_button("jump", "پرش", Vector2(-300, -250), 92)
	_add_button("sprint", "دویدن", Vector2(-450, -130), 92)
	for id in DRIVE:
		buttons[id].visible = false
	set_button_visible("action", false)
	_load_settings()
	fps_lbl.visible = show_stats
	Sfx.set_volume("Music", music_vol)
	Sfx.set_volume("SFX", sfx_vol)
	_build_settings()
	_build_pause()
	_apply_layout()
	_build_title()
	_build_credits()

## v9.5 A: HUD draw calls. MSDF fonts were tried (CI run 114) and made it worse (canvas 25 -> 157: the
## Compatibility renderer drew MSDF glyphs with an outline one by one), so the plain fonts stay.
## Button labels sit on their own dark disc and need no outline: without it every button label is one
## glyph texture (Bold 22) and they batch into one draw.
func _label(f: Font, size: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	# A dark outline instead of a drop shadow: with a shadow the Compatibility renderer could not batch
	# the glyphs and drew each one apart (profiled: ~120 draw calls for one objective line, 4 with this).
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", maxi(4, size / 6))
	l.horizontal_alignment = align
	l.text_direction = Control.TEXT_DIRECTION_RTL if align != HORIZONTAL_ALIGNMENT_LEFT else Control.TEXT_DIRECTION_AUTO
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

const DRIVE := ["steer_l", "steer_r", "gas", "brake", "hbrake", "horn", "cam", "reset", "radio"]
var drive_mode := false

## In a car: GTA-style steering arrows bottom-left, gas and brake pedals bottom-right.
func set_drive_mode(v: bool) -> void:
	if v == drive_mode:
		return
	drive_mode = v
	for id in DRIVE:
		buttons[id].visible = v and not (steer_slider and id in ["steer_l", "steer_r"])
	buttons["fire"].visible = not v and fire_allowed
	buttons["jump"].visible = not v
	buttons["sprint"].visible = not v

## F3: the «شلیک» button is off the HUD (a courier game on Bazaar); the same button shows only as the
## camera («دوربین») while a photo job wants a picture. Main sets this from Main.SHOOT_BUTTON.
var fire_allowed := true
func set_fire_allowed(a: bool) -> void:
	if a == fire_allowed:
		return
	fire_allowed = a
	buttons["fire"].visible = a and not drive_mode

func is_held(id: String) -> bool:
	for k in held:
		if held[k] == id:
			return true
	return false

func _add_button(id: String, text: String, from_bottom_right: Vector2, size: float, left := false, height := 0.0, round_k := 0.5) -> void:
	specs[id] = [from_bottom_right, size, left, height]
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.12, 0.55)
	sb.border_color = Color(1, 1, 1, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(size * round_k))
	if id == "fire":   # the fire button keeps its own panel, untouched
		p.add_theme_stylebox_override("panel", sb)
	else:
		p.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		btn_styles[id] = sb
	var ax := 0.0 if left else 1.0
	var hh := height if height > 0.0 else size
	if height > 0.0:
		sb.set_corner_radius_all(int(size * 0.25))
	p.anchor_left = ax; p.anchor_right = ax; p.anchor_top = 1.0; p.anchor_bottom = 1.0
	p.offset_left = from_bottom_right.x - size * 0.5
	p.offset_right = from_bottom_right.x + size * 0.5
	p.offset_top = from_bottom_right.y - hh * 0.5
	p.offset_bottom = from_bottom_right.y + hh * 0.5
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label(font_b, 22, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_constant_override("outline_size", 0)   # v9.5 A: batches with the other button labels
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text = text
	l.name = "Text"
	l.visible = not ICONS.has(id)   # Phase 10g: an icon button shows no text
	p.add_child(l)
	root.add_child(p)
	buttons[id] = p

func set_button_text(id: String, text: String) -> void:
	(buttons[id].get_node("Text") as Label).text = text

func set_button_visible(id: String, v: bool) -> void:
	buttons[id].visible = v

func _build_title() -> void:
	title_box = ColorRect.new()
	(title_box as ColorRect).color = Color(0, 0, 0, 0.0)
	title_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := _label(font_b, 76, HORIZONTAL_ALIGNMENT_CENTER)
	t.text = "سایه‌های تهران"
	t.anchor_left = 0; t.anchor_right = 1; t.anchor_top = 0.12; t.anchor_bottom = 0.12
	t.offset_bottom = 120
	title_box.add_child(t)
	var s := _label(font_r, 28, HORIZONTAL_ALIGNMENT_CENTER)
	s.text = "آرش، پیک جوان تهران"
	s.anchor_left = 0; s.anchor_right = 1; s.anchor_top = 0.12; s.anchor_bottom = 0.12
	s.offset_top = 110; s.offset_bottom = 160
	title_box.add_child(s)
	var hint := _label(font_b, 32, HORIZONTAL_ALIGNMENT_CENTER)
	hint.text = "برای شروع صفحه را لمس کنید"
	hint.anchor_left = 0; hint.anchor_right = 1; hint.anchor_top = 0.82; hint.anchor_bottom = 0.82
	hint.offset_bottom = 60
	hint.name = "Hint"
	title_box.add_child(hint)
	root.add_child(title_box)

const CREDITS_TEXT := """3D models used under Creative Commons Attribution 4.0
(https://creativecommons.org/licenses/by/4.0/), reduced for mobile:

IKCO Samand X7 (Samand, taxi, Dena) - Mpgs.studio3DModels (mpgs.studio)
  sketchfab.com/3d-models/ab580f4bc3c9404d8634bed918d40831
1994 Peugeot 405 GLX (405, Pars) - Mehrdad995GTa
  sketchfab.com/3d-models/b9b69099434c45bdb3265417dd720752
Vehicle_Pride - Los Angeles Crimes (Pride) - vj32621
  sketchfab.com/3d-models/aac345a64be7487a8879f13a8ab78aae
IKCO Tara (Tara) - Nieve5677 (niev)
  sketchfab.com/3d-models/320e7042d6b44271a159bdb307588056
Azadi Tower - Chenzoss
  sketchfab.com/3d-models/0489a7c1820b45c2a6bafbd70b611915
Milad Tower - MHKstudio (mhkstudio)
  sketchfab.com/3d-models/54a1f6ff78214735afc77daffd919701

Sounds: engine idle/mid/start "Kia Ceed - engine and exhaust sound" by Digital Car Promotion, CC BY 3.0;
  engine high "2006 Porsche Cayman S engine sound", CC BY-SA 3.0 (both via Wikimedia Commons).
CC0: people and cap from Grab3D (grab3d.com); textures, sky and street lamp from Poly Haven;
  horns "Car Horn.wav" by 15HPanska_Ruttner_Jan (Wikimedia Commons).
مدل‌های سه‌بعدی تهران (CC0): University of Tehran gate, Mehrabad terminal, Azadi Stadium, 125 motorbike, bicycle
  (assets/models_v2, made for this game by its owner).
Music: calm, drive and chase loops made for this game by synthesis (no samples).
Radio "Sharghi" (CC0, opengameart.org): "Darbuka Delight" by Adiutorium, "Sassy Sultan" by iamoneabe,
  "Ali Khan's Palace" by Spring Spring, "Arabic / Eastern Electronic Synth" by agent178.
Map data (streets of west Tehran, places): (c) OpenStreetMap contributors, ODbL 1.0 (openstreetmap.org/copyright).
Font: Vazirmatn (SIL OFL 1.1). Muse images and textures: the game's owner."""

## Title-screen credits for the CC-BY models (the licence asks for visible attribution).
func _build_credits() -> void:
	credits_btn = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.12, 0.55)
	sb.border_color = Color(1, 1, 1, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	credits_btn.add_theme_stylebox_override("panel", sb)
	credits_btn.position = Vector2(24, 24)
	credits_btn.size = Vector2(150, 52)
	credits_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bl := _label(font_b, 22, HORIZONTAL_ALIGNMENT_CENTER)
	bl.set_anchors_preset(Control.PRESET_FULL_RECT)
	bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bl.text = "سازندگان"
	credits_btn.add_child(bl)
	# v9.3 gate 3: straight to free roam on the real map (the four new jobs)
	free_btn = Panel.new()
	free_btn.add_theme_stylebox_override("panel", sb)
	free_btn.anchor_left = 0.5; free_btn.anchor_right = 0.5; free_btn.anchor_top = 0.66; free_btn.anchor_bottom = 0.66
	free_btn.offset_left = -170; free_btn.offset_right = 170; free_btn.offset_top = 0; free_btn.offset_bottom = 58
	free_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fl := _label(font_b, 24, HORIZONTAL_ALIGNMENT_CENTER)
	fl.set_anchors_preset(Control.PRESET_FULL_RECT)
	fl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fl.text = "گشت آزاد در شهر"
	free_btn.add_child(fl)
	title_box.add_child(credits_btn)
	title_box.add_child(free_btn)
	credits_box = ColorRect.new()
	(credits_box as ColorRect).color = Color(0.03, 0.04, 0.06, 0.88)
	credits_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	credits_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	credits_box.visible = false
	var h := _label(font_b, 36, HORIZONTAL_ALIGNMENT_CENTER)
	h.text = "سازندگان و مجوزها"
	h.anchor_left = 0; h.anchor_right = 1; h.offset_top = 20; h.offset_bottom = 76
	credits_box.add_child(h)
	var body := Label.new()
	body.add_theme_font_override("font", font_r)
	body.add_theme_font_size_override("font_size", 17)
	body.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
	body.text_direction = Control.TEXT_DIRECTION_LTR
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.anchor_left = 0.06; body.anchor_right = 0.94; body.anchor_bottom = 1.0
	body.offset_top = 84; body.offset_bottom = -60
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.text = CREDITS_TEXT
	credits_box.add_child(body)
	var close := _label(font_b, 22, HORIZONTAL_ALIGNMENT_CENTER)
	close.text = "برای بازگشت لمس کنید"
	close.anchor_left = 0; close.anchor_right = 1; close.anchor_top = 1; close.anchor_bottom = 1
	close.offset_top = -52; close.offset_bottom = -14
	credits_box.add_child(close)
	root.add_child(credits_box)

func show_credits(v: bool) -> void:
	credits_box.visible = v

## Title taps: the credits button opens credits, a tap on open credits closes them, anything else starts.
func _title_tap(pos: Vector2) -> void:
	if credits_box.visible:
		credits_box.visible = false
	elif credits_btn.get_global_rect().grow(10).has_point(pos):
		credits_box.visible = true
	elif free_btn.get_global_rect().grow(10).has_point(pos):
		button.emit("free")
	else:
		button.emit("start")

func show_title(v: bool) -> void:
	title_box.visible = v
	if not v:
		credits_box.visible = false
	for id in buttons:
		buttons[id].visible = not v and id != "action" and not DRIVE.has(id)
	objective.visible = not v
	timer_lbl.visible = not v
	wallet_lbl.visible = not v
	level_lbl.visible = not v
	rep_lbl.visible = not v
	clock_lbl.visible = not v
	crosshair.visible = not v
	gauges.visible = not v

## Neighbourhood banner (GTA style): fades in, holds, fades out over 4 s.
func show_area(name: String) -> void:
	area_lbl.text = name
	_area_t = 4.0

## v9.5 A: one mesh for all the backgrounds (fill and border of every visible button, vertex colours):
## a StyleBox each cost one draw call per button (run 116: 8 in the car), the mesh costs one.
func _draw_btn_bg() -> void:
	var o := btn_bg.global_position
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	for id in btn_styles:
		var p: Control = buttons[id]
		if p.is_visible_in_tree():
			var sb: StyleBoxFlat = btn_styles[id]
			var r := Rect2(p.global_position - o, p.size)
			var down := is_held(id)
			var fill := sb.bg_color
			var edge := sb.border_color
			var tint := Color(0, 0, 0, 0)
			if ICONS.has(id):
				# 10an: round buttons after the owner's reference: dark fill, matte gold rim, and the
				# button's colour (gas green, brake red...) as a thin ring just inside the rim
				fill = Color(0.04, 0.05, 0.07, 0.58)
				edge = Color(GOLD.r, GOLD.g, GOLD.b, 0.9)
				tint = ICON_TINT.get(id, Color(0, 0, 0, 0))
			if down:
				var dc: Color = tint if tint.a > 0.0 else Color(1, 1, 1, 1)
				fill = Color(dc.r, dc.g, dc.b, 0.42)
			var rad := float(sb.corner_radius_top_left)
			_round_rect(verts, cols, r, rad, float(sb.border_width_left) + (1.0 if down else 0.5), fill, edge)
			if tint.a > 0.0:
				_round_rect(verts, cols, r.grow(-4.0), maxf(rad - 4.0, 0.0), 3.0, Color(0, 0, 0, 0), Color(tint.r, tint.g, tint.b, 0.9))
			if ICONS.has(id):
				_icon(verts, cols, _icon_key(id), r, Color(1, 1, 1, 0.95 if down else 0.82))
	if wallet_lbl and wallet_lbl.visible:
		_top_bar(verts, cols)
	if verts.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	# kept in a member: a mesh freed at the end of this function leaves nothing to draw (run 119)
	_bg_mesh = ArrayMesh.new()
	_bg_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	btn_bg.draw_mesh(_bg_mesh, null)

## Phase 10be: the top bar after hud_reference_1, in the shared button mesh (no draw call of its own):
## a dark pill with the matte gold rim, the avatar disc with a simple head-and-shoulders mark, a gold
## level badge, the reputation bar, a coin pill and a reputation pill with a blue diamond.
func _top_bar(verts: PackedVector2Array, cols: PackedColorArray) -> void:
	var dark := Color(0.04, 0.05, 0.07, 0.58)
	var rim := Color(GOLD.r, GOLD.g, GOLD.b, 0.9)
	_round_rect(verts, cols, TOP_BAR, 24.0, 2.0, dark, rim)
	_arc(verts, cols, TOP_AVATAR, 0.0, 19.0, 0.0, TAU, Color(0.20, 0.26, 0.32, 0.95), 20)
	_arc(verts, cols, TOP_AVATAR, 19.0, 21.5, 0.0, TAU, rim, 20)
	_arc(verts, cols, TOP_AVATAR + Vector2(0, -5), 0.0, 6.5, 0.0, TAU, Color(0.85, 0.88, 0.92, 0.95), 12)
	_arc(verts, cols, TOP_AVATAR + Vector2(0, 14), 0.0, 11.0, PI, TAU, Color(0.85, 0.88, 0.92, 0.95), 10)
	_arc(verts, cols, TOP_LEVEL_C, 0.0, 11.5, 0.0, TAU, Color(0.80, 0.62, 0.22, 0.98), 14)
	_round_rect(verts, cols, TOP_XP, 4.0, 1.0, Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.35))
	var f := clampf(float(Progress.rep) / 100.0, 0.0, 1.0)
	if f > 0.0:
		_quad(verts, cols, Rect2(TOP_XP.position + Vector2(1, 1), Vector2((TOP_XP.size.x - 2.0) * f, TOP_XP.size.y - 2.0)), Color(0.30, 0.75, 0.95, 0.95))
	for pill in [TOP_COIN, TOP_REP]:
		_round_rect(verts, cols, pill, 16.0, 1.5, Color(0, 0, 0, 0.45), Color(1, 1, 1, 0.25))
	var cc := TOP_COIN.position + Vector2(18, 16)
	_arc(verts, cols, cc, 0.0, 10.0, 0.0, TAU, Color(0.95, 0.75, 0.25, 1.0), 14)
	_arc(verts, cols, cc, 6.0, 7.5, 0.0, TAU, Color(0.75, 0.52, 0.12, 1.0), 14)
	var gc := TOP_REP.position + Vector2(18, 16)
	var gem := Color(0.35, 0.70, 1.0, 1.0)
	_tri(verts, cols, gc + Vector2(-9, -3), gc + Vector2(9, -3), gc + Vector2(0, 10), gem)
	_tri(verts, cols, gc + Vector2(-9, -3), gc + Vector2(-5, -9), gc + Vector2(5, -9), gem.lightened(0.3))
	_tri(verts, cols, gc + Vector2(-9, -3), gc + Vector2(5, -9), gc + Vector2(9, -3), gem.lightened(0.3))

## Rounded rectangle as 2D triangles: a fan for the fill and a ring of quads for the border.
static func _round_rect(verts: PackedVector2Array, cols: PackedColorArray, r: Rect2, rad: float, bw: float, fill: Color, edge: Color) -> void:
	rad = minf(rad, minf(r.size.x, r.size.y) * 0.5)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	const SEG := 8
	var cs := [r.position + Vector2(r.size.x - rad, rad), r.position + Vector2(r.size.x - rad, r.size.y - rad),
		r.position + Vector2(rad, r.size.y - rad), r.position + Vector2(rad, rad)]
	for k in 4:
		for i in SEG + 1:
			var a := -PI * 0.5 + (k + float(i) / SEG) * PI * 0.5
			var d := Vector2(cos(a), sin(a))
			outer.append(cs[k] + d * rad)
			inner.append(cs[k] + d * maxf(rad - bw, 0.0))
	var c := r.get_center()
	var m := outer.size()
	for i in m:
		var j := (i + 1) % m
		if fill.a > 0.0:   # 10an: a ring alone (the coloured inner ring) has no fill
			for v in [c, inner[i], inner[j]]:
				verts.append(v)
				cols.append(fill)
		for v in [inner[i], outer[i], outer[j], inner[i], outer[j], inner[j]]:
			verts.append(v)
			cols.append(edge)

## Phase 10g (task 4, part 1): every round button but the mission ones (fire, action) is an icon drawn
## in this one mesh, our own simple shapes (nothing copied): no label, so fewer HUD draw calls.
const ICONS := ["steer_l", "steer_r", "gas", "brake", "hbrake", "horn", "jump", "sprint", "cam", "reset", "settings", "radio", "car", "fire", "action", "map", "pause"]
const GOLD := Color(0.74, 0.62, 0.40)   # the minimap's matte gold rim (Minimap.C_GOLD)
const ICON_TINT := {"steer_l": Color(1, 1, 1, 0.55), "steer_r": Color(1, 1, 1, 0.55),
	"gas": Color(0.35, 0.95, 0.55, 0.75), "brake": Color(1.0, 0.38, 0.32, 0.75), "hbrake": Color(1.0, 0.55, 0.30, 0.8), "horn": Color(1.0, 0.85, 0.35, 0.7),
	"car": Color(0.45, 0.80, 1.0, 0.75), "fire": Color(1.0, 0.62, 0.25, 0.75), "action": Color(0.55, 0.95, 0.90, 0.75)}

static func _arc(verts: PackedVector2Array, cols: PackedColorArray, c: Vector2, r0: float, r1: float, a0: float, a1: float, col: Color, seg := 16) -> void:
	for i in seg:
		var t0 := a0 + (a1 - a0) * i / seg
		var t1 := a0 + (a1 - a0) * (i + 1) / seg
		var d0 := Vector2(cos(t0), sin(t0))
		var d1 := Vector2(cos(t1), sin(t1))
		_tri(verts, cols, c + d0 * r0, c + d0 * r1, c + d1 * r1, col)
		_tri(verts, cols, c + d0 * r0, c + d1 * r1, c + d1 * r0, col)

static func _disc(verts: PackedVector2Array, cols: PackedColorArray, c: Vector2, r: float, col: Color, seg := 16) -> void:
	for i in seg:
		var t0 := TAU * i / seg
		var t1 := TAU * (i + 1) / seg
		_tri(verts, cols, c, c + Vector2(cos(t0), sin(t0)) * r, c + Vector2(cos(t1), sin(t1)) * r, col)

## Icon glyphs as triangles in the same mesh as the backgrounds (no extra draw call).
static func _tri(verts: PackedVector2Array, cols: PackedColorArray, a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	verts.append(a); verts.append(b); verts.append(c)
	cols.append(col); cols.append(col); cols.append(col)

static func _quad(verts: PackedVector2Array, cols: PackedColorArray, r: Rect2, col: Color) -> void:
	_tri(verts, cols, r.position, r.position + Vector2(r.size.x, 0), r.end, col)
	_tri(verts, cols, r.position, r.end, r.position + Vector2(0, r.size.y), col)

## Phase 10h: fire and action change meaning with the mission, so their icon follows the label text.
func _icon_key(id: String) -> String:
	if id == "fire" or id == "action":
		var t := (buttons[id].get_node("Text") as Label).text
		if t.contains("دوربین"):
			return "cam"
		if t.contains("از نو"):
			return "reset"
		if t.contains("دستگیر") or t.contains("پس گرفتن"):
			return "hold"
		if t.contains("شناسایی"):
			return "eye"
		return "burst"
	return id

static func _icon(verts: PackedVector2Array, cols: PackedColorArray, id: String, r: Rect2, col: Color) -> void:
	var c := r.get_center()
	var s := minf(r.size.x, r.size.y)
	match id:
		"steer_l", "steer_r":
			# a bold double chevron, pointing out of the screen edge it sits nearer to
			var d := -1.0 if id == "steer_l" else 1.0
			for k in 2:
				var x0 := c.x + d * (s * (-0.16 + 0.2 * k))
				var tip := Vector2(x0 + d * s * 0.16, c.y)
				var t := s * 0.07
				var top := Vector2(x0 - d * s * 0.06, c.y - s * 0.24)
				var bot := Vector2(x0 - d * s * 0.06, c.y + s * 0.24)
				var a := col if k == 1 else Color(col.r, col.g, col.b, col.a * 0.55)
				_tri(verts, cols, top, tip, tip - Vector2(d * t * 2.0, 0), a)
				_tri(verts, cols, top, tip - Vector2(d * t * 2.0, 0), top - Vector2(d * t * 2.0, 0), a)
				_tri(verts, cols, tip, bot, bot - Vector2(d * t * 2.0, 0), a)
				_tri(verts, cols, tip, bot - Vector2(d * t * 2.0, 0), tip - Vector2(d * t * 2.0, 0), a)
		"gas", "brake":
			# a pedal: plate with grip ridges, and an arrow (up for gas, down for brake)
			var w := r.size.x * 0.5
			var h := r.size.y * (0.56 if id == "gas" else 0.42)
			var plate := Rect2(c - Vector2(w * 0.5, h * 0.5) + Vector2(0, r.size.y * 0.06), Vector2(w, h))
			_quad(verts, cols, plate, Color(col.r, col.g, col.b, col.a * 0.30))
			var n := 5 if id == "gas" else 3
			for i in n:
				var y := plate.position.y + plate.size.y * (i + 0.5) / n - 3.0
				_quad(verts, cols, Rect2(Vector2(plate.position.x + 6.0, y), Vector2(plate.size.x - 12.0, 6.0)), col)
			var ay := r.position.y + r.size.y * 0.13
			var dir := -1.0 if id == "gas" else 1.0
			var tipy := ay + (0.0 if id == "gas" else s * 0.12)
			_tri(verts, cols, Vector2(c.x, tipy + dir * 0.0), Vector2(c.x - s * 0.13, tipy - dir * s * 0.12), Vector2(c.x + s * 0.13, tipy - dir * s * 0.12), col)
		"hbrake":
			# 10bh: handbrake, a ring (the drum) with a bold P inside
			_arc(verts, cols, c, s * 0.24, s * 0.30, 0.0, TAU, col, 20)
			var pw := s * 0.07
			_quad(verts, cols, Rect2(c + Vector2(-s * 0.10, -s * 0.15), Vector2(pw, s * 0.30)), col)
			_arc(verts, cols, c + Vector2(-s * 0.03, -s * 0.06), s * 0.03, s * 0.09 + pw * 0.2, -PI * 0.5, PI * 0.5, col, 10)
			_quad(verts, cols, Rect2(c + Vector2(-s * 0.10, -s * 0.15), Vector2(s * 0.08, pw * 0.85)), col)
			_quad(verts, cols, Rect2(c + Vector2(-s * 0.10, s * 0.01), Vector2(s * 0.08, pw * 0.85)), col)
		"horn":
			# a horn: mouthpiece and flared bell, with two sound arcs as short bars
			_quad(verts, cols, Rect2(c + Vector2(-s * 0.28, -s * 0.07), Vector2(s * 0.16, s * 0.14)), col)
			_tri(verts, cols, c + Vector2(-s * 0.12, -s * 0.07), c + Vector2(s * 0.10, -s * 0.22), c + Vector2(s * 0.10, s * 0.22), col)
			_tri(verts, cols, c + Vector2(-s * 0.12, -s * 0.07), c + Vector2(s * 0.10, s * 0.22), c + Vector2(-s * 0.12, s * 0.07), col)
			_quad(verts, cols, Rect2(c + Vector2(s * 0.17, -s * 0.12), Vector2(s * 0.05, s * 0.24)), Color(col.r, col.g, col.b, col.a * 0.7))
			_quad(verts, cols, Rect2(c + Vector2(s * 0.27, -s * 0.18), Vector2(s * 0.05, s * 0.36)), Color(col.r, col.g, col.b, col.a * 0.45))
		"jump":
			# an arrow up over a short ground bar
			_tri(verts, cols, c + Vector2(0, -s * 0.30), c + Vector2(-s * 0.20, -s * 0.06), c + Vector2(s * 0.20, -s * 0.06), col)
			_quad(verts, cols, Rect2(c + Vector2(-s * 0.06, -s * 0.07), Vector2(s * 0.12, s * 0.22)), col)
			_quad(verts, cols, Rect2(c + Vector2(-s * 0.24, s * 0.22), Vector2(s * 0.48, s * 0.05)), Color(col.r, col.g, col.b, col.a * 0.6))
		"sprint":
			# three chevrons forward (up), fading back, like speed
			for k in 3:
				var y := c.y + s * (0.16 - 0.15 * k)
				var a := Color(col.r, col.g, col.b, col.a * (0.4 + 0.3 * k))
				var w := s * 0.22
				var t := s * 0.07
				_tri(verts, cols, Vector2(c.x - w, y + s * 0.08), Vector2(c.x, y - s * 0.06), Vector2(c.x, y - s * 0.06 + t), a)
				_tri(verts, cols, Vector2(c.x - w, y + s * 0.08), Vector2(c.x, y - s * 0.06 + t), Vector2(c.x - w, y + s * 0.08 + t), a)
				_tri(verts, cols, Vector2(c.x + w, y + s * 0.08), Vector2(c.x, y - s * 0.06 + t), Vector2(c.x, y - s * 0.06), a)
				_tri(verts, cols, Vector2(c.x + w, y + s * 0.08), Vector2(c.x + w, y + s * 0.08 + t), Vector2(c.x, y - s * 0.06 + t), a)
		"cam":
			# a camera: body, lens ring, viewfinder bump
			_quad(verts, cols, Rect2(c + Vector2(-s * 0.26, -s * 0.13), Vector2(s * 0.52, s * 0.32)), Color(col.r, col.g, col.b, col.a * 0.35))
			_quad(verts, cols, Rect2(c + Vector2(-s * 0.10, -s * 0.21), Vector2(s * 0.20, s * 0.08)), col)
			_arc(verts, cols, c + Vector2(0, s * 0.03), s * 0.08, s * 0.13, 0.0, TAU, col)
		"reset":
			# a circular arrow (three quarters round) with its head
			_arc(verts, cols, c, s * 0.15, s * 0.22, -PI * 0.35, PI * 1.25, col)
			var hp := c + Vector2(cos(-PI * 0.35), sin(-PI * 0.35)) * s * 0.185
			_tri(verts, cols, hp + Vector2(-s * 0.13, -s * 0.02), hp + Vector2(s * 0.05, -s * 0.12), hp + Vector2(s * 0.05, s * 0.10), col)
		"map":   # 10be: a folded map, three panels in a zigzag, and a pin
			var w := s * 0.16
			for k in 3:
				var x0 := c.x - w * 1.5 + w * k
				var up := -s * 0.04 if k % 2 == 0 else s * 0.04
				_tri(verts, cols, Vector2(x0, c.y - s * 0.20 + up), Vector2(x0 + w, c.y - s * 0.20 - up), Vector2(x0 + w, c.y + s * 0.20 - up), Color(col.r, col.g, col.b, col.a * (0.9 if k == 1 else 0.6)))
				_tri(verts, cols, Vector2(x0, c.y - s * 0.20 + up), Vector2(x0 + w, c.y + s * 0.20 - up), Vector2(x0, c.y + s * 0.20 + up), Color(col.r, col.g, col.b, col.a * (0.9 if k == 1 else 0.6)))
			_arc(verts, cols, c + Vector2(0, -s * 0.04), 0.0, s * 0.07, 0.0, TAU, Color(0.93, 0.25, 0.20, col.a), 10)
		"pause":   # 10be: two bars
			_quad(verts, cols, Rect2(c + Vector2(-s * 0.13, -s * 0.18), Vector2(s * 0.09, s * 0.36)), col)
			_quad(verts, cols, Rect2(c + Vector2(s * 0.04, -s * 0.18), Vector2(s * 0.09, s * 0.36)), col)
		"settings":
			# a gear: ring with eight teeth and a hole
			_arc(verts, cols, c, s * 0.09, s * 0.20, 0.0, TAU, col)
			for k in 8:
				var a := TAU * k / 8.0
				var d := Vector2(cos(a), sin(a))
				var n := Vector2(-d.y, d.x)
				var p0 := c + d * s * 0.18
				var p1 := c + d * s * 0.28
				_tri(verts, cols, p0 - n * s * 0.05, p1 - n * s * 0.035, p1 + n * s * 0.035, col)
				_tri(verts, cols, p0 - n * s * 0.05, p1 + n * s * 0.035, p0 + n * s * 0.05, col)
		"radio":
			# a radio: box, speaker disc, dial bar, antenna
			_quad(verts, cols, Rect2(c + Vector2(-s * 0.26, -s * 0.10), Vector2(s * 0.52, s * 0.30)), Color(col.r, col.g, col.b, col.a * 0.35))
			_disc(verts, cols, c + Vector2(-s * 0.10, s * 0.05), s * 0.09, col)
			_quad(verts, cols, Rect2(c + Vector2(s * 0.04, -s * 0.03), Vector2(s * 0.16, s * 0.04)), col)
			_quad(verts, cols, Rect2(c + Vector2(s * 0.04, s * 0.06), Vector2(s * 0.16, s * 0.04)), col)
			_tri(verts, cols, c + Vector2(s * 0.14, -s * 0.10), c + Vector2(s * 0.24, -s * 0.30), c + Vector2(s * 0.19, -s * 0.10), col)
		"eye":
			# identify: an eye, two lid arcs as a lens shape, a dark iris ring and a pupil (our own design)
			for k in 10:
				var x0 := -0.26 + 0.052 * k
				var x1 := x0 + 0.052
				var y0 := 0.15 * (1.0 - pow(x0 / 0.26, 2))
				var y1 := 0.15 * (1.0 - pow(x1 / 0.26, 2))
				var a := Color(col.r, col.g, col.b, col.a * 0.35)
				_tri(verts, cols, c + Vector2(x0, -y0) * s, c + Vector2(x1, -y1) * s, c + Vector2(x1, y1) * s, a)
				_tri(verts, cols, c + Vector2(x0, -y0) * s, c + Vector2(x1, y1) * s, c + Vector2(x0, y0) * s, a)
			_arc(verts, cols, c, s * 0.07, s * 0.11, 0.0, TAU, col)
			_disc(verts, cols, c, s * 0.04, col, 10)
		"hold":
			# stop and hold: two chevrons closing in on a dot (our own design, no badge, no cuffs)
			for d: float in [-1.0, 1.0]:
				var x: float = c.x - d * s * 0.24
				var t := s * 0.06
				_tri(verts, cols, Vector2(x, c.y - s * 0.16), Vector2(x + d * s * 0.12, c.y), Vector2(x + d * s * 0.12 - d * t, c.y), col)
				_tri(verts, cols, Vector2(x, c.y - s * 0.16), Vector2(x + d * s * 0.12 - d * t, c.y), Vector2(x - d * t, c.y - s * 0.16), col)
				_tri(verts, cols, Vector2(x + d * s * 0.12, c.y), Vector2(x, c.y + s * 0.16), Vector2(x - d * t, c.y + s * 0.16), col)
				_tri(verts, cols, Vector2(x + d * s * 0.12, c.y), Vector2(x - d * t, c.y + s * 0.16), Vector2(x + d * s * 0.12 - d * t, c.y), col)
			_disc(verts, cols, c, s * 0.06, col, 12)
		"burst":
			# fire: an eight-ray burst round a disc
			_disc(verts, cols, c, s * 0.08, col, 12)
			for k in 8:
				var a := TAU * k / 8.0 + PI / 8.0
				var d := Vector2(cos(a), sin(a))
				var n := Vector2(-d.y, d.x)
				var ray := 0.30 if k % 2 == 0 else 0.22
				_tri(verts, cols, c + d * s * 0.11 - n * s * 0.035, c + d * s * ray, c + d * s * 0.11 + n * s * 0.035, col)
		"car":
			# a car door with its window and handle (get in / get out)
			_quad(verts, cols, Rect2(c + Vector2(-s * 0.20, -s * 0.06), Vector2(s * 0.40, s * 0.30)), Color(col.r, col.g, col.b, col.a * 0.45))
			_tri(verts, cols, c + Vector2(-s * 0.20, -s * 0.06), c + Vector2(-s * 0.06, -s * 0.28), c + Vector2(s * 0.20, -s * 0.28), col)
			_tri(verts, cols, c + Vector2(-s * 0.20, -s * 0.06), c + Vector2(s * 0.20, -s * 0.28), c + Vector2(s * 0.20, -s * 0.06), col)
			_quad(verts, cols, Rect2(c + Vector2(s * 0.04, s * 0.03), Vector2(s * 0.11, s * 0.04)), col)

## Phase 8c: the arrow buttons steer smoothly (about 0.2 s to full lock, quicker back to centre).
var _btn_steer := 0.0
func button_steer(delta: float) -> float:
	var want := float(is_held("steer_r")) - float(is_held("steer_l"))
	var rate := 10.0 if absf(want) < absf(_btn_steer) or want * _btn_steer < 0.0 else 8.0   # 10al: was 9 / 5.5
	_btn_steer = move_toward(_btn_steer, want, rate * delta)
	return _btn_steer

## Redraws the shared backgrounds when a button shows, hides, moves or is pressed.
func _check_btn_bg() -> void:
	var sig := 17
	for id in btn_styles:
		var p: Control = buttons[id]
		sig = sig * 31 + (1 if p.is_visible_in_tree() else 0) + (2 if is_held(id) else 0)
		if p.is_visible_in_tree():
			sig = sig * 31 + hash(p.global_position) + hash(p.size)
	if sig != _bg_sig:
		_bg_sig = sig
		btn_bg.queue_redraw()

func _process_timed(_d: float) -> void:
	_check_btn_bg()
	if wallet_lbl and wallet_lbl.visible and Progress.changed:   # only after the title, never during loading
		Progress.changed = false
		wallet_lbl.text = Progress.fa_num(Progress.money)
		level_lbl.text = Progress.fa_num(Progress.level())
		rep_lbl.text = Progress.fa_num(Progress.rep)
		_bg_sig = -1   # the reputation bar is in the button mesh
	if clock_lbl and clock_lbl.visible and clock_lbl.text != clock_text:
		clock_lbl.text = clock_text   # main sets clock_text; written only when the minute changes
	if _area_t > 0.0:
		_area_t = maxf(_area_t - _d, 0.0)
		area_lbl.modulate.a = clampf(minf((4.0 - _area_t) / 0.6, _area_t / 0.9), 0.0, 1.0)
	area_lbl.visible = _area_t > 0.0   # B1: a faded-out area name is not drawn at all
	if hud_text:
		hud_text.refresh()
	Profiler.on = fps_lbl.visible or Profiler.force   # Phase 10aa: per-part script timing only while the stats line shows (or BENCH)
	if Profiler.on:
		Profiler.frame()
	if fps_lbl.visible:
		_fps_t -= _d
		_max_dt = maxf(_max_dt, _d)
		if _fps_t <= 0.0:
			# On-device profiler (debug builds): draw calls of the colour and shadow passes, frame time,
			# script and physics time, render-thread CPU time. Read twice a second. (The Compatibility renderer
			# counts shadow-pass draws with the colour pass.)
			_fps_t = 0.5
			var vp := get_viewport().get_viewport_rid()
			if not _measuring:
				RenderingServer.viewport_set_measure_render_time(vp, true)
				_measuring = true
			var d := Profiler.draws(get_viewport())
			fps_lbl.text = "FPS %d  %.1f ms  max %.0f  draw %d (3D+shadow %d, HUD %d)  tris %dk  res %.2f  %s\ncpu: worst frame/s (process+draw) %.1f  physics %.1f  render %.1f ms\nscript ms/frame: %s" % [
				Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0), _max_dt * 1000.0,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), d[0] + d[1], d[2],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
				get_viewport().scaling_3d_scale, mem_text(),
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				RenderingServer.viewport_get_measured_render_time_cpu(vp), Profiler.part_line()]
			_max_dt = 0.0
	if title_box.visible:
		var h := title_box.get_node("Hint") as Label
		h.modulate.a = 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.004)

## H3: memory on the stats line: RAM is the engine's own static memory (debug builds count it), VRAM the
## renderer's video memory and, in brackets, the part held by textures. In MB.
static func mem_text() -> String:
	return "RAM %d MB  VRAM %d MB (tex %d)" % [OS.get_static_memory_usage() / 1048576,
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0)]

func _hit_button(pos: Vector2) -> String:
	for id in buttons:
		var c: Control = buttons[id]
		if c.visible and c.get_global_rect().grow(10).has_point(pos):
			return id
	return ""

func _input(event: InputEvent) -> void:
	if map.full_open:
		map.full_input(event)
		return
	if (settings_box and settings_box.visible) or (pause_box and pause_box.visible):
		return   # the panel's own sliders and buttons take the touches
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			if map.visible and map.mini_rect().grow(6).has_point(e.position) and not title_box.visible:
				map.open_full(true)
				return
			if title_box.visible:
				_title_tap(e.position)
				return
			var b := _hit_button(e.position)
			if b == "settings":
				show_settings(true)
				return
			if b == "map":   # 10be: the same full map the minimap opens
				map.open_full(true)
				return
			if b == "pause":   # 10be: game time stops; F3: the separate pause menu, «ادامه» resumes
				show_pause(true)
				return
			if b != "":
				held[e.index] = b
				button.emit(b)
				(buttons[b] as Control).modulate = Color(1.3, 1.3, 1.3)
			elif _in_stick_zone(e.position) and joy_index == -1:
				joy_index = e.index
				joy_origin = e.position
				joy_pos = e.position
			elif look_index == -1:
				look_index = e.index
				look_last = e.position
		else:
			if held.has(e.index):
				(buttons[held[e.index]] as Control).modulate = Color(1, 1, 1)
				held.erase(e.index)
			if e.index == joy_index:
				joy_index = -1
				move = Vector2.ZERO
			if e.index == look_index:
				look_index = -1
		joy_draw.queue_redraw()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == joy_index:
			joy_pos = d.position
			if drive_mode and steer_slider:
				# analog steering slider: sideways only, sensitivity from the settings
				move = Vector2(clampf((joy_pos.x - joy_origin.x) / (JOY_R * 1.2) * steer_sens, -1.0, 1.0), 0.0)
			else:
				var v := (joy_pos - joy_origin) / JOY_R
				if v.length() > 1.0:
					v = v.normalized()
				move = v
			joy_draw.queue_redraw()
		elif d.index == look_index:
			look += (d.position - look_last) * look_sens
			look_last = d.position
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if credits_box.visible:
			credits_box.visible = false
		elif title_box.visible:
			button.emit("start")
		elif k == KEY_SPACE:
			button.emit("fire")
		elif k == KEY_E:
			button.emit("action")
		elif k == KEY_F:
			button.emit("car")
		elif k == KEY_C:
			button.emit("jump")
		elif k == KEY_M:
			map.open_full(not map.full_open)

func read_move() -> Vector2:
	var m := move
	var k := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	if k != Vector2.ZERO:
		m = k.normalized() * (1.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 0.6)
	return m

func take_look() -> Vector2:
	var l := look
	look = Vector2.ZERO
	return l

func _draw_joy() -> void:
	if joy_index == -1:
		return
	if drive_mode and steer_slider:
		var w := JOY_R * 1.2
		joy_draw.draw_rect(Rect2(joy_origin + Vector2(-w, -16), Vector2(w * 2.0, 32)), Color(1, 1, 1, 0.12))
		joy_draw.draw_rect(Rect2(joy_origin + Vector2(-w, -16), Vector2(w * 2.0, 32)), Color(1, 1, 1, 0.5), false, 2.0)
		joy_draw.draw_line(joy_origin + Vector2(0, -22), joy_origin + Vector2(0, 22), Color(1, 1, 1, 0.4), 2.0)
		joy_draw.draw_circle(joy_origin + Vector2(move.x * w / steer_sens if steer_sens > 0.0 else 0.0, 0), 30, Color(1, 1, 1, 0.5))
		return
	joy_draw.draw_circle(joy_origin, JOY_R, Color(1, 1, 1, 0.12))
	joy_draw.draw_arc(joy_origin, JOY_R, 0, TAU, 40, Color(1, 1, 1, 0.5), 2.0)
	joy_draw.draw_circle(joy_origin + move * JOY_R, 34, Color(1, 1, 1, 0.45))


# ---------------------------------------------------------------- v9 controls and settings

## Where a touch starts the stick: on foot the left part of the screen; driving, the steering side
## (left, or right when left-handed); the other side drags the camera.
func _in_stick_zone(p: Vector2) -> bool:
	var w := get_viewport().get_visible_rect().size.x
	if drive_mode and left_handed:
		return p.x > w * 0.55
	return p.x < w * 0.45

## Lay the buttons out again: size from the settings, and in left-handed mode the drive buttons swap sides.
func _apply_layout() -> void:
	for id in specs:
		var sp: Array = specs[id]
		var p: Control = buttons[id]
		if id == "settings" or id == "map" or id == "pause":   # Phase 10h: a round gear in the top-right corner; 10be: map and pause left of it
			var k := ["settings", "pause", "map"].find(id)
			p.anchor_left = 1.0; p.anchor_right = 1.0; p.anchor_top = 0.0; p.anchor_bottom = 0.0
			p.offset_left = -88 - 80 * k; p.offset_right = -20 - 80 * k; p.offset_top = 20; p.offset_bottom = 88
			continue
		if id == "car":   # Phase 10h: get in / out at the top right, under the gear
			var cs: float = sp[1] * btn_scale
			p.anchor_left = 1.0; p.anchor_right = 1.0; p.anchor_top = 0.0; p.anchor_bottom = 0.0
			p.offset_left = -54 - cs * 0.5; p.offset_right = -54 + cs * 0.5
			p.offset_top = 104; p.offset_bottom = 104 + cs
			continue
		var off: Vector2 = sp[0]
		var size: float = sp[1] * btn_scale
		var left: bool = sp[2]
		var hh: float = (sp[3] if sp[3] > 0.0 else sp[1]) * btn_scale
		if left_handed and DRIVE.has(id):
			left = not left
			off.x = -off.x
		off *= lerpf(1.0, btn_scale, 0.6)
		var ax := 0.0 if left else 1.0
		p.anchor_left = ax; p.anchor_right = ax; p.anchor_top = 1.0; p.anchor_bottom = 1.0
		p.offset_left = off.x - size * 0.5
		p.offset_right = off.x + size * 0.5
		p.offset_top = off.y - hh * 0.5
		p.offset_bottom = off.y + hh * 0.5
	gauges.left_handed = left_handed
	gauges.btn_scale = btn_scale
	gauges.queue_redraw()
	set_drive_mode_refresh()

func set_drive_mode_refresh() -> void:
	if drive_mode:
		for id in DRIVE:
			buttons[id].visible = not (steer_slider and id in ["steer_l", "steer_r"])

func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) != OK:
		return
	steer_slider = cf.get_value("controls", "steer_slider_v2", false)
	steer_sens = cf.get_value("controls", "steer_sens", 1.0)
	look_sens = cf.get_value("controls", "look_sens", 1.0)
	left_handed = cf.get_value("controls", "left_handed", false)
	btn_scale = cf.get_value("controls", "btn_scale", 1.0)
	music_vol = cf.get_value("audio", "music", 0.8)
	sfx_vol = cf.get_value("audio", "sfx", 1.0)
	station = cf.get_value("audio", "station", "drive")
	show_stats = cf.get_value("controls", "show_stats", false)
	gfx_quality = clampi(cf.get_value("graphics", "quality", 0), 0, 3)
	res_choice = clampi(cf.get_value("graphics", "resolution", 0), 0, 3)
	tilt_steer = bool(cf.get_value("controls", "tilt_steer", false))
	if not station in Music.STATIONS:
		station = "drive"
	if not OS.is_debug_build():
		show_stats = false   # H4: the English stats line never shows in a release build

func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("controls", "steer_slider_v2", steer_slider)
	cf.set_value("controls", "steer_sens", steer_sens)
	cf.set_value("controls", "look_sens", look_sens)
	cf.set_value("controls", "left_handed", left_handed)
	cf.set_value("controls", "btn_scale", btn_scale)
	cf.set_value("audio", "music", music_vol)
	cf.set_value("audio", "sfx", sfx_vol)
	cf.set_value("audio", "station", station)
	cf.set_value("controls", "show_stats", show_stats)
	cf.set_value("graphics", "quality", gfx_quality)
	cf.set_value("graphics", "resolution", res_choice)
	cf.set_value("controls", "tilt_steer", tilt_steer)
	var old := ConfigFile.new()
	if old.load(SETTINGS_PATH) == OK and old.has_section_key("progress", "tutorial_done"):
		cf.set_value("progress", "tutorial_done", old.get_value("progress", "tutorial_done"))
	cf.save(SETTINGS_PATH)

## A2: the Android back button. First press: the pause menu (F3: its own small menu, game time stopped);
## the map closes first when it is open, and the settings screen goes back to where it was opened from.
## A press while the pause menu is open shows the exit hint, and one more press within 3 s asks main.gd
## to save and quit ("quit"). Returns what it did, for the smoke.
var back_hint: Label
var _back_armed_ms := -100000
func back_pressed() -> String:
	if map and map.full_open:
		map.open_full(false)
		return "map"
	if settings_box.visible:
		show_settings(false)
		return "settings"
	if pause_box.visible:
		if Time.get_ticks_msec() - _back_armed_ms < 3000:
			return "quit"
		_back_armed_ms = Time.get_ticks_msec()
		back_hint.visible = true
		return "exit_prompt"
	show_pause(true)
	return "pause"

## F3 (owner delegated): a separate pause menu: «ادامه» (resume), «گاراژ», «تنظیمات», «خروج». Hidden
## during play (no HUD draws); game time stops while it is open. Settings and the garage opened from it
## come back to it when closed.
var pause_box: Control
var settings_scroll: ScrollContainer
var _settings_from_pause := false
func show_pause(v: bool) -> void:
	pause_box.visible = v
	back_hint.visible = false
	_back_armed_ms = -100000
	if v:
		_paused = true
		Engine.time_scale = 0.0
	elif _paused and not settings_box.visible:
		_paused = false
		Engine.time_scale = 1.0

func _pause_open(what: String) -> void:
	match what:
		"resume":
			show_pause(false)
		"garage", "settings":
			_settings_from_pause = true
			pause_box.visible = false
			show_settings(true)
			if what == "garage" and settings_scroll and garage_box:
				settings_scroll.ensure_control_visible.call_deferred(garage_box)
		"exit":
			button.emit("quit_game")

func _build_pause() -> void:
	var bg := ColorRect.new()
	bg.name = "PauseMenu"
	bg.color = Color(0.03, 0.04, 0.06, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.visible = false
	pause_box = bg
	var box := VBoxContainer.new()
	box.anchor_left = 0.34; box.anchor_right = 0.66; box.anchor_top = 0.16; box.anchor_bottom = 0.86
	box.add_theme_constant_override("separation", 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	bg.add_child(box)
	var h := _label(font_b, 34, HORIZONTAL_ALIGNMENT_CENTER)
	h.text = "توقف"
	box.add_child(h)
	for it in [["resume", "ادامه"], ["garage", "گاراژ آرش"], ["settings", "تنظیمات"], ["exit", "ذخیره و خروج"]]:
		var b := Button.new()
		b.name = "Pause_" + str(it[0])
		b.text = it[1]
		b.add_theme_font_override("font", font_b)
		b.add_theme_font_size_override("font_size", 28)
		b.custom_minimum_size = Vector2(0, 64)
		var what: String = it[0]
		b.pressed.connect(func(): _pause_open(what))
		box.add_child(b)
	back_hint.get_parent().remove_child(back_hint)
	bg.add_child(back_hint)
	root.add_child(bg)

func show_settings(v: bool) -> void:
	settings_box.visible = v
	if v:
		refresh_garage()
	if back_hint:
		back_hint.visible = false
	_back_armed_ms = -100000
	if not v and _settings_from_pause:
		_settings_from_pause = false
		pause_box.visible = true   # F3: back to the pause menu, still paused
	elif not v and _paused:
		_paused = false
		Engine.time_scale = 1.0
	if not v:
		_save_settings()
		_apply_layout()

func _build_settings() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.06, 0.9)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.visible = false
	settings_box = bg
	# Phase 10o: one more row (graphics level); the rows scroll when they are taller than the screen
	var scroll := ScrollContainer.new()
	scroll.anchor_left = 0.2; scroll.anchor_right = 0.8; scroll.anchor_top = 0.04; scroll.anchor_bottom = 0.96
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bg.add_child(scroll)
	settings_scroll = scroll
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)
	var h := _label(font_b, 30, HORIZONTAL_ALIGNMENT_CENTER)
	h.text = "تنظیمات کنترل"
	box.add_child(h)
	_slider_row(box, "حساسیت فرمان", steer_sens, 0.5, 2.0, func(v): steer_sens = v)
	_slider_row(box, "حساسیت دوربین", look_sens, 0.5, 2.0, func(v): look_sens = v)
	_slider_row(box, "اندازهٔ دکمه‌ها", btn_scale, 0.8, 1.3, func(v): btn_scale = v)
	_toggle_row(box, "فرمان", ["لغزنده (آنالوگ)", "دکمهٔ چپ و راست"], 0 if steer_slider else 1, func(i): steer_slider = i == 0)
	_toggle_row(box, "فرمان با شیب گوشی", ["خاموش", "روشن"], 1 if tilt_steer else 0, func(i): tilt_steer = i == 1)
	_toggle_row(box, "چیدمان رانندگی", ["فرمان چپ، پدال راست", "فرمان راست، پدال چپ"], 1 if left_handed else 0, func(i): left_handed = i == 1)
	if OS.is_debug_build():   # H4: the English stats line is for test builds only
		_toggle_row(box, "آمار فنی (FPS)", ["خاموش", "روشن"], 1 if show_stats else 0, func(i):
			show_stats = i == 1
			if fps_lbl:
				fps_lbl.visible = show_stats)
	_toggle_row(box, "کیفیت گرافیک", ["خودکار", "کم", "متوسط", "زیاد"], gfx_quality, func(i):
		gfx_quality = i
		quality_changed.emit(i))
	_toggle_row(box, "وضوح تصویر", ["پیش‌فرض", "۰٫۶۰", "۰٫۷۰", "۰٫۸۰"], res_choice, func(i):
		res_choice = i
		resolution_changed.emit(i))
	_slider_row(box, "بلندی موسیقی", music_vol, 0.0, 1.0, func(v):
		music_vol = v
		Sfx.set_volume("Music", v))
	_slider_row(box, "بلندی افکت‌ها", sfx_vol, 0.0, 1.0, func(v):
		sfx_vol = v
		Sfx.set_volume("SFX", v))
	# C2: Arash's garage (buy with money and reputation; an owned car is handed over by the repair bay)
	var gh := _label(font_b, 26, HORIZONTAL_ALIGNMENT_CENTER)
	gh.text = "گاراژ آرش (تحویل کنار تعمیرگاه)"
	box.add_child(gh)
	garage_box = VBoxContainer.new()
	garage_box.add_theme_constant_override("separation", 4)
	box.add_child(garage_box)
	# Phase 10ak: debug builds only, for the owner's phone tests: opens chapter 4 without playing chapter 3
	if OS.is_debug_build():
		var t4 := Button.new()
		t4.text = "تست: فصل ۴ باز است" if Missions.test_unlock_ch4 else "تست: باز کردن فصل ۴"
		t4.add_theme_font_override("font", font_r)
		t4.add_theme_font_size_override("font_size", 22)
		t4.custom_minimum_size = Vector2(0, 50)
		t4.pressed.connect(func():
			Missions.test_unlock_ch4 = true
			t4.text = "تست: فصل ۴ باز است"
			var m := get_tree().root.find_child("Missions", true, false)
			if m and m.state == Missions.State.IDLE:
				m.open())
		box.add_child(t4)
	var close := Button.new()
	close.text = "ذخیره و بازگشت"
	close.add_theme_font_override("font", font_b)
	close.add_theme_font_size_override("font_size", 26)
	close.custom_minimum_size = Vector2(0, 54)
	close.pressed.connect(func(): show_settings(false))
	# v9.3: top right, clear of the screen edge (it sat on the bottom edge under the last slider)
	close.anchor_left = 1.0; close.anchor_right = 1.0; close.anchor_top = 0.0; close.anchor_bottom = 0.0
	close.offset_left = -250; close.offset_right = -24; close.offset_top = 20; close.offset_bottom = 74
	bg.add_child(close)
	back_hint = _label(font_b, 24, HORIZONTAL_ALIGNMENT_CENTER)
	back_hint.text = "برای خروج از بازی، دوباره دکمهٔ برگشت را بزنید"
	back_hint.anchor_left = 0.0; back_hint.anchor_right = 1.0; back_hint.anchor_top = 1.0; back_hint.anchor_bottom = 1.0
	back_hint.offset_top = -60; back_hint.offset_bottom = -16
	back_hint.visible = false
	bg.add_child(back_hint)   # F3: moved onto the pause menu by _build_pause
	root.add_child(bg)

func refresh_garage() -> void:
	if garage_box == null or not garage_rows.is_valid():
		return
	for ch in garage_box.get_children():
		ch.queue_free()
	for r in garage_rows.call():
		var b := Button.new()
		b.text = r[1]
		b.disabled = not r[2]
		b.add_theme_font_override("font", font_r)
		b.add_theme_font_size_override("font_size", 22)
		b.custom_minimum_size = Vector2(0, 50)
		var model: String = r[0]
		b.pressed.connect(func():
			button.emit("garage_" + model)
			refresh_garage())
		garage_box.add_child(b)

func _slider_row(box: Control, title: String, value: float, lo: float, hi: float, set_fn: Callable) -> void:
	var l := _label(font_b, 22, HORIZONTAL_ALIGNMENT_RIGHT)
	l.text = "%s: %.1f" % [title, value]
	box.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = 0.1
	sl.value = value
	sl.custom_minimum_size = Vector2(0, 40)
	var track := StyleBoxFlat.new()   # the empty part of the track was invisible on the dark panel
	track.bg_color = Color(1, 1, 1, 0.25)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	sl.add_theme_stylebox_override("slider", track)
	sl.value_changed.connect(func(v):
		set_fn.call(v)
		l.text = "%s: %.1f" % [title, v])
	box.add_child(sl)

func _toggle_row(box: Control, title: String, options: Array, current: int, set_fn: Callable) -> void:
	var l := _label(font_b, 22, HORIZONTAL_ALIGNMENT_RIGHT)
	l.text = title
	box.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var group := ButtonGroup.new()
	for i in options.size():
		var b := Button.new()
		b.text = options[i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == current
		b.add_theme_font_override("font", font_r)
		b.add_theme_font_size_override("font_size", 22)
		b.custom_minimum_size = Vector2(0, 50)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		b.pressed.connect(func(): set_fn.call(idx))
		row.add_child(b)
	box.add_child(row)

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _process(_d: float) -> void:
	if not Profiler.on:
		_process_timed(_d)
		return
	var t0 := Time.get_ticks_usec()
	_process_timed(_d)
	Profiler.add("ui", Time.get_ticks_usec() - t0)
