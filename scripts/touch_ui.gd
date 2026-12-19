class_name TouchUI
extends CanvasLayer
## Multi-touch controls and the HUD. Left half: floating joystick. Right half: drag to look.
## Buttons are drawn as Controls but hit-tested here so they work with any finger.

signal button(name: String)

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
var _measuring := false
var crosshair: Control
var title_box: Control
var credits_box: Control
var credits_btn: Control
var font_b: FontFile
var font_r: FontFile
var map: Minimap

func _ready() -> void:
	font_b = load("res://fonts/Vazirmatn-Bold.ttf")
	font_r = load("res://fonts/Vazirmatn-Regular.ttf")
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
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
	objective.offset_left = 0; objective.offset_right = -28; objective.offset_top = 22; objective.offset_bottom = 120
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(objective)
	message = _label(font_b, 30, HORIZONTAL_ALIGNMENT_CENTER)
	message.anchor_left = 0.15; message.anchor_right = 0.85; message.anchor_top = 0.62; message.anchor_bottom = 0.62
	message.offset_bottom = 110
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(message)
	timer_lbl = _label(font_r, 22, HORIZONTAL_ALIGNMENT_LEFT)
	timer_lbl.position = Vector2(28, 22)
	root.add_child(timer_lbl)
	# Debug builds: FPS and draw calls for the owner's phone test (hidden in release).
	fps_lbl = _label(font_r, 18, HORIZONTAL_ALIGNMENT_LEFT)
	fps_lbl.position = Vector2(28, 52)
	fps_lbl.visible = OS.is_debug_build()
	root.add_child(fps_lbl)
	# v8 stage 5a: minimap (tap = full map)
	map = Minimap.new()
	map.visible = false
	root.add_child(map)
	_add_button("fire", "شلیک", Vector2(-150, -150), 120)
	_add_button("action", "شناسایی", Vector2(-300, -110), 96)
	_add_button("car", "سوار شو", Vector2(-150, -300), 96)
	_add_button("steer_l", "چپ", Vector2(110, -120), 130, true)
	_add_button("steer_r", "راست", Vector2(270, -120), 130, true)
	_add_button("gas", "گاز", Vector2(-110, -150), 110, false, 190)
	_add_button("brake", "ترمز", Vector2(-250, -110), 110, false, 120)
	_add_button("horn", "بوق", Vector2(-300, -250), 84)
	_add_button("cam", "دوربین", Vector2(110, -270), 84, true)
	_add_button("reset", "برگرداندن\nماشین", Vector2(230, -270), 96, true)
	for id in DRIVE:
		buttons[id].visible = false
	set_button_visible("action", false)
	_build_title()
	_build_credits()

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

const DRIVE := ["steer_l", "steer_r", "gas", "brake", "horn", "cam", "reset"]
var drive_mode := false

## In a car: GTA-style steering arrows bottom-left, gas and brake pedals bottom-right.
func set_drive_mode(v: bool) -> void:
	if v == drive_mode:
		return
	drive_mode = v
	for id in DRIVE:
		buttons[id].visible = v
	buttons["fire"].visible = not v

func is_held(id: String) -> bool:
	for k in held:
		if held[k] == id:
			return true
	return false

func _add_button(id: String, text: String, from_bottom_right: Vector2, size: float, left := false, height := 0.0) -> void:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.12, 0.55)
	sb.border_color = Color(1, 1, 1, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(size * 0.5))
	p.add_theme_stylebox_override("panel", sb)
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
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text = text
	l.name = "Text"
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
	s.text = "یک مأمور مخفی در میدان آزادی"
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

CC0: people and cap from Grab3D (grab3d.com); textures, sky and street lamp from Poly Haven.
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
	title_box.add_child(credits_btn)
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
	crosshair.visible = not v

func _process(_d: float) -> void:
	if fps_lbl.visible:
		_fps_t -= _d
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
			fps_lbl.text = "FPS %d  %.1f ms  draw %d (3D+shadow %d, HUD %d)\ncpu: script %.1f  physics %.1f  render %.1f ms" % [
				Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), d[0] + d[1], d[2],
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				RenderingServer.viewport_get_measured_render_time_cpu(vp)]
	if title_box.visible:
		var h := title_box.get_node("Hint") as Label
		h.modulate.a = 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.004)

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
			if b != "":
				held[e.index] = b
				button.emit(b)
				(buttons[b] as Control).modulate = Color(1.3, 1.3, 1.3)
			elif e.position.x < get_viewport().get_visible_rect().size.x * 0.45 and joy_index == -1:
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
			var v := (joy_pos - joy_origin) / JOY_R
			if v.length() > 1.0:
				v = v.normalized()
			move = v
			joy_draw.queue_redraw()
		elif d.index == look_index:
			look += d.position - look_last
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
	joy_draw.draw_circle(joy_origin, JOY_R, Color(1, 1, 1, 0.12))
	joy_draw.draw_arc(joy_origin, JOY_R, 0, TAU, 40, Color(1, 1, 1, 0.5), 2.0)
	joy_draw.draw_circle(joy_origin + move * JOY_R, 34, Color(1, 1, 1, 0.45))
