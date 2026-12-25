extends Control
## Phase 10an: the rest of the HUD after the owner's reference (docs/design/hud_reference_1.webp):
## a compass strip at the top centre (NW .. N .. NE, a gold diamond over the heading) and, in a car, a
## round speedometer bottom right (dark dial, matte gold rim, blue-to-red speed arc, the speed in big
## digits, km/h and the gear under it). Our own shapes, nothing copied.
##
## HUD draw calls: everything here, letters and digits included, is triangles in ONE mesh drawn with one
## draw_mesh (no font texture, no StyleBox), so the whole of it is a single canvas draw call. The mesh is
## rebuilt only when the shown heading (whole degrees) or the shown speed (whole km/h) changes.

const C_GOLD := Color(0.74, 0.62, 0.40)
const C_DARK := Color(0.04, 0.05, 0.07, 0.62)
const C_BLUE := Color(0.20, 0.62, 1.0)
const C_RED := Color(0.95, 0.22, 0.20)
const C_GREEN := Color(0.35, 0.90, 0.45)

const COMPASS_W := 360.0       # px at the 1280x720 base (10bf: 360, so at 1280 wide it spans 460..820, clear of the top bar and the top-right buttons)
const COMPASS_H := 34.0
const COMPASS_TOP := 14.0
const PX_PER_DEG := 3.4        # about +-60 degrees in view
const DIAL_R := 70.0
const DIAL_OFF := Vector2(-410, -108)   # from the bottom-right corner, like the drive buttons
const KMH_FULL := 300.0        # the arc is full at this speed (10bo: top speeds up to 300)

## F4 (hud_reference_1 gear box): Iranian cars are manual, so the box shows the gear the speed would be
## in (1-5) instead of a plain D; P with the handbrake held, R in reverse.
const GEAR_KMH := [0.0, 20.0, 40.0, 65.0, 95.0]   # lowest speed of gears 1..5
static func gear_for(k: float, rev: bool, park: bool) -> String:
	if park:
		return "P"
	if rev:
		return "R"
	var g := 1
	for i in GEAR_KMH.size():
		if absf(k) >= float(GEAR_KMH[i]):
			g = i + 1
	return str(g)

var bearing := 0.0             # degrees clockwise from north
var kmh := 0.0
var reverse := false
var hp := 1.0                  # 10bk: the car's health, 1 whole .. 0 wrecked (energy bar)
var parked := false            # 10bk: handbrake held, the gear box shows P
var in_car := false
var left_handed := false
var btn_scale := 1.0

var _sig := []
var _last_ms := -1000
var _mesh: ArrayMesh
var _v := PackedVector2Array()
var _c := PackedColorArray()

func _ready() -> void:
	name = "Gauges"
	# 10bf: anchors AND offsets. Set in _ready (already in the tree) set_anchors_preset kept the old
	# zero-size rect, so size.x was 0 and the compass was centred on x = 0 (top left, over the top bar).
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Main calls this each frame with the way Arash (or his car) faces and the car's speed.
func feed(heading_rad: float, speed_ms: float, car: bool, health := 1.0, hbrake := false) -> void:
	bearing = fposmod(-rad_to_deg(heading_rad), 360.0)
	in_car = car
	kmh = absf(speed_ms) * 3.6 if car else 0.0
	reverse = car and speed_ms < -0.3
	hp = clampf(health, 0.0, 1.0)
	parked = car and hbrake
	var sig := [roundi(bearing), roundi(kmh), in_car, reverse, size, left_handed, btn_scale, roundi(hp * 20.0), parked]
	# rebuilt at most 12 times a second (script time is the phone's biggest cost)
	var now := Time.get_ticks_msec()
	if sig != _sig and now - _last_ms >= 80:
		_sig = sig
		_last_ms = now
		queue_redraw()

## The screen size in HUD pixels (the viewport's when the control has not been laid out yet).
func screen() -> Vector2:
	return size if size.x > 1.0 else get_viewport_rect().size

## The compass strip's rectangle (top centre), for the layout and the smoke check.
func compass_rect() -> Rect2:
	return Rect2(screen().x * 0.5 - COMPASS_W * 0.5, COMPASS_TOP - 9.0, COMPASS_W, COMPASS_H + 9.0)

## Where the dial's centre is on screen (mirrored with the pedals for left-handed play).
func dial_center() -> Vector2:
	var off := DIAL_OFF * lerpf(1.0, btn_scale, 0.6)
	var sz := screen()
	# 10bl (owner): bottom centre, between the arrows and the pedals (it covered the handbrake)
	return Vector2(sz.x * 0.5, sz.y + off.y)

## Fills _v/_c with the triangles of the compass (and the dial in a car).
func build() -> void:
	_v.clear()
	_c.clear()
	_compass()
	if in_car:
		_dial()

func _draw() -> void:
	build()
	if _v.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_COLOR] = _c
	_mesh = ArrayMesh.new()   # kept in a member, a mesh freed at the end of _draw draws nothing
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	draw_mesh(_mesh, null)

# ---------------------------------------------------------------- compass

const NAMES := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}

func _compass() -> void:
	var cx := screen().x * 0.5
	var top := COMPASS_TOP
	var half := COMPASS_W * 0.5
	var mid := top + COMPASS_H * 0.5
	# the dark band, fading out at both ends
	var n := 10
	for i in n:
		var x0 := cx - half + COMPASS_W * i / n
		var x1 := cx - half + COMPASS_W * (i + 1) / n
		var a0 := _fade(absf(x0 - cx) / half)
		var a1 := _fade(absf(x1 - cx) / half)
		_quad4(Vector2(x0, top), Vector2(x1, top), Vector2(x1, top + COMPASS_H), Vector2(x0, top + COMPASS_H),
			Color(C_DARK, C_DARK.a * a0), Color(C_DARK, C_DARK.a * a1))
		# thin gold edges top and bottom
		_quad4(Vector2(x0, top), Vector2(x1, top), Vector2(x1, top + 1.5), Vector2(x0, top + 1.5),
			Color(C_GOLD, 0.7 * a0), Color(C_GOLD, 0.7 * a1))
		_quad4(Vector2(x0, top + COMPASS_H - 1.5), Vector2(x1, top + COMPASS_H - 1.5), Vector2(x1, top + COMPASS_H), Vector2(x0, top + COMPASS_H),
			Color(C_GOLD, 0.45 * a0), Color(C_GOLD, 0.45 * a1))
	# ticks every 5 degrees, longer every 15, letters every 45
	var span := half / PX_PER_DEG
	var d0 := int(floor((bearing - span) / 5.0)) * 5
	var d := d0
	while d <= bearing + span:
		var x := cx + (d - bearing) * PX_PER_DEG
		var k := absf(x - cx) / half
		if k < 1.0:
			var a := _fade(k)
			var deg := posmod(d, 360)
			if NAMES.has(deg):
				var txt: String = NAMES[deg]
				var hgt := 15.0 if txt.length() == 1 else 12.0
				var col := Color(1, 1, 1, a) if deg != 0 else Color(1.0, 0.93, 0.75, a)
				_text(txt, Vector2(x, mid), hgt, 2.4 if txt.length() == 1 else 1.9, col, true)
			elif deg % 15 == 0:
				_rect(Rect2(x - 1.0, mid - 7.0, 2.0, 14.0), Color(1, 1, 1, 0.75 * a))
			else:
				_rect(Rect2(x - 0.75, mid - 3.5, 1.5, 7.0), Color(1, 1, 1, 0.45 * a))
		d += 5
	# the gold diamond over the heading
	var t := Vector2(cx, top - 1.0)
	_tri(t + Vector2(0, -8), t + Vector2(8, 0), t + Vector2(0, 8), C_GOLD)
	_tri(t + Vector2(0, -8), t + Vector2(0, 8), t + Vector2(-8, 0), C_GOLD)
	_tri(t + Vector2(0, -4), t + Vector2(4, 0), t + Vector2(0, 4), Color(1.0, 0.92, 0.6))
	_tri(t + Vector2(0, -4), t + Vector2(0, 4), t + Vector2(-4, 0), Color(1.0, 0.92, 0.6))
	_rect(Rect2(cx - 1.0, top + COMPASS_H - 6.0, 2.0, 6.0), C_GOLD)

static func _fade(k: float) -> float:
	return clampf((1.0 - k) / 0.35, 0.0, 1.0)

# ---------------------------------------------------------------- speedometer

const A0 := PI * 0.75          # arc start (bottom left), clockwise...
const A1 := PI * 2.25          # ...to bottom right: 270 degrees

func _dial() -> void:
	var s := lerpf(1.0, btn_scale, 0.6)
	var c := dial_center()
	var R := DIAL_R * s
	# soft shadow, dark dial, matte gold rim
	_ring(c + Vector2(0, 2), R + 2.0, R + 8.0, 0.0, TAU, Color(0, 0, 0, 0.25), 40)
	_disc(c, R, C_DARK, 40)
	_ring(c, R, R + 3.0, 0.0, TAU, C_GOLD, 48)
	# the speed track and the arc over it, blue going to red as it fills
	var r0 := R - 13.0 * s
	var r1 := R - 5.0 * s
	_ring(c, r0, r1, A0, A1, Color(1, 1, 1, 0.10), 36)
	var f := clampf(kmh / KMH_FULL, 0.0, 1.0)
	var segs := maxi(int(36 * f), 1)
	for i in segs:
		var u0 := f * i / segs
		var u1 := f * (i + 1) / segs
		var col := C_BLUE.lerp(C_RED, smoothstep(0.45, 0.95, u1))
		_ring(c, r0, r1, A0 + (A1 - A0) * u0, A0 + (A1 - A0) * u1, col, 1)
	# a tick every 20 km/h just inside the track
	var kk := 0.0
	while kk <= KMH_FULL + 0.1:
		var a := A0 + (A1 - A0) * kk / KMH_FULL
		var dv := Vector2.from_angle(a)
		var w := 1.0 * s
		var p0 := c + dv * (r0 - 6.0 * s)
		var p1 := c + dv * (r0 - 1.5 * s)
		var nrm := Vector2(-dv.y, dv.x) * w
		_quad4(p0 - nrm, p1 - nrm, p1 + nrm, p0 + nrm, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.55))
		kk += 50.0
	# the number, km/h and the gear
	var txt := str(roundi(kmh))
	_text(txt, c + Vector2(0, -8.0 * s), 34.0 * s, 5.0 * s, Color(1, 1, 1), true)
	_text("km/h", c + Vector2(0, 21.0 * s), 9.0 * s, 1.6 * s, Color(1, 1, 1, 0.8), false)
	var gb := Rect2(c + Vector2(-10, 33) * s, Vector2(20, 20) * s)
	_rect(gb, Color(C_GOLD, 0.85))
	_rect(gb.grow(-1.5 * s), Color(0.04, 0.05, 0.07, 0.95))
	var gear := gear_for(kmh, reverse, parked)
	var gcol := Color(1, 0.62, 0.30) if parked else (Color(1, 0.4, 0.35) if reverse else Color(1, 1, 1))
	_text(gear, gb.get_center(), 12.0 * s, 2.0 * s, gcol, false)
	# 10bk (hud_reference_1): the car's energy as a short bar in the dial's open bottom, outside the rim,
	# green when whole, amber then red as the damage stages climb; its dim track always shows
	var e0 := PI * 0.33
	var e1 := PI * 0.67
	var er0 := R + 5.0 * s
	var er1 := R + 9.0 * s
	_ring(c, er0, er1, e0, e1, Color(1, 1, 1, 0.12), 12)
	if hp > 0.01:
		var ecol := C_RED.lerp(Color(1.0, 0.75, 0.25), smoothstep(0.15, 0.5, hp)).lerp(C_GREEN, smoothstep(0.55, 0.95, hp))
		# fills from the right (clockwise end) towards the left as in the reference
		_ring(c, er0, er1, e1 - (e1 - e0) * hp, e1, ecol, maxi(int(12 * hp), 1))

# ---------------------------------------------------------------- stroke letters and digits
## Each glyph is polylines in a box 1 unit high (y down); width given by the first value.
const GLYPHS := {
	"N": [0.6, [[Vector2(0, 1), Vector2(0, 0), Vector2(0.6, 1), Vector2(0.6, 0)]]],
	"E": [0.55, [[Vector2(0.55, 0), Vector2(0, 0), Vector2(0, 1), Vector2(0.55, 1)], [Vector2(0, 0.5), Vector2(0.45, 0.5)]]],
	"S": [0.6, [[Vector2(0.6, 0.12), Vector2(0.48, 0), Vector2(0.12, 0), Vector2(0, 0.12), Vector2(0, 0.38), Vector2(0.12, 0.5),
		Vector2(0.48, 0.5), Vector2(0.6, 0.62), Vector2(0.6, 0.88), Vector2(0.48, 1), Vector2(0.12, 1), Vector2(0, 0.88)]]],
	"W": [0.8, [[Vector2(0, 0), Vector2(0.2, 1), Vector2(0.4, 0.4), Vector2(0.6, 1), Vector2(0.8, 0)]]],
	"D": [0.6, [[Vector2(0, 0), Vector2(0, 1), Vector2(0.35, 1), Vector2(0.6, 0.75), Vector2(0.6, 0.25), Vector2(0.35, 0), Vector2(0, 0)]]],
	"P": [0.6, [[Vector2(0, 1), Vector2(0, 0), Vector2(0.45, 0), Vector2(0.6, 0.14), Vector2(0.6, 0.36), Vector2(0.45, 0.5), Vector2(0, 0.5)]]],
	"R": [0.6, [[Vector2(0, 1), Vector2(0, 0), Vector2(0.45, 0), Vector2(0.6, 0.14), Vector2(0.6, 0.36), Vector2(0.45, 0.5), Vector2(0, 0.5)],
		[Vector2(0.3, 0.5), Vector2(0.6, 1)]]],
	"k": [0.5, [[Vector2(0, 0), Vector2(0, 1)], [Vector2(0.5, 0.35), Vector2(0, 0.75)], [Vector2(0.17, 0.62), Vector2(0.5, 1)]]],
	"m": [0.7, [[Vector2(0, 1), Vector2(0, 0.38)], [Vector2(0, 0.5), Vector2(0.12, 0.38), Vector2(0.25, 0.38), Vector2(0.35, 0.48), Vector2(0.35, 1)],
		[Vector2(0.35, 0.48), Vector2(0.47, 0.38), Vector2(0.6, 0.38), Vector2(0.7, 0.5), Vector2(0.7, 1)]]],
	"/": [0.4, [[Vector2(0.4, 0), Vector2(0, 1)]]],
	"h": [0.55, [[Vector2(0, 0), Vector2(0, 1)], [Vector2(0, 0.5), Vector2(0.15, 0.38), Vector2(0.43, 0.38), Vector2(0.55, 0.5), Vector2(0.55, 1)]]],
	"0": [0.55, [[Vector2(0.12, 0), Vector2(0.43, 0), Vector2(0.55, 0.12), Vector2(0.55, 0.88), Vector2(0.43, 1), Vector2(0.12, 1), Vector2(0, 0.88), Vector2(0, 0.12), Vector2(0.12, 0)]]],
	"1": [0.4, [[Vector2(0.05, 0.2), Vector2(0.3, 0), Vector2(0.3, 1)]]],
	"2": [0.55, [[Vector2(0, 0.14), Vector2(0.12, 0), Vector2(0.43, 0), Vector2(0.55, 0.12), Vector2(0.55, 0.38), Vector2(0, 1), Vector2(0.55, 1)]]],
	"3": [0.55, [[Vector2(0, 0.1), Vector2(0.12, 0), Vector2(0.43, 0), Vector2(0.55, 0.12), Vector2(0.55, 0.36), Vector2(0.43, 0.48), Vector2(0.15, 0.48)],
		[Vector2(0.43, 0.48), Vector2(0.55, 0.6), Vector2(0.55, 0.88), Vector2(0.43, 1), Vector2(0.12, 1), Vector2(0, 0.9)]]],
	"4": [0.55, [[Vector2(0.42, 1), Vector2(0.42, 0), Vector2(0, 0.68), Vector2(0.55, 0.68)]]],
	"5": [0.55, [[Vector2(0.55, 0), Vector2(0.05, 0), Vector2(0, 0.45), Vector2(0.42, 0.42), Vector2(0.55, 0.55), Vector2(0.55, 0.88), Vector2(0.43, 1), Vector2(0.12, 1), Vector2(0, 0.9)]]],
	"6": [0.55, [[Vector2(0.5, 0.02), Vector2(0.2, 0), Vector2(0, 0.25), Vector2(0, 0.88), Vector2(0.12, 1), Vector2(0.43, 1), Vector2(0.55, 0.88),
		Vector2(0.55, 0.6), Vector2(0.43, 0.48), Vector2(0.12, 0.48), Vector2(0, 0.6)]]],
	"7": [0.55, [[Vector2(0, 0), Vector2(0.55, 0), Vector2(0.18, 1)]]],
	"8": [0.55, [[Vector2(0.12, 0.47), Vector2(0, 0.36), Vector2(0, 0.11), Vector2(0.12, 0), Vector2(0.43, 0), Vector2(0.55, 0.11), Vector2(0.55, 0.36),
		Vector2(0.43, 0.47), Vector2(0.12, 0.47), Vector2(0, 0.59), Vector2(0, 0.88), Vector2(0.12, 1), Vector2(0.43, 1), Vector2(0.55, 0.88),
		Vector2(0.55, 0.59), Vector2(0.43, 0.47)]]],
	"9": [0.55, [[Vector2(0.55, 0.4), Vector2(0.43, 0.52), Vector2(0.12, 0.52), Vector2(0, 0.4), Vector2(0, 0.12), Vector2(0.12, 0), Vector2(0.43, 0),
		Vector2(0.55, 0.12), Vector2(0.55, 0.75), Vector2(0.35, 1), Vector2(0.05, 0.98)]]],
}

## Text centred on `at`, `h` px high, strokes `w` px wide; `outline` adds a dark edge under it.
func _text(txt: String, at: Vector2, h: float, w: float, col: Color, outline: bool) -> void:
	var gap := 0.22
	var total := 0.0
	for ch in txt:
		total += float(GLYPHS.get(ch, [0.5, []])[0]) + gap
	total -= gap
	var x := at.x - total * h * 0.5
	var y := at.y - h * 0.5
	for pass_i in (2 if outline else 1):
		var cx := x
		var ww := w + 2.2 if pass_i == 0 and outline else w
		var cc := Color(0, 0, 0, 0.55 * col.a) if pass_i == 0 and outline else col
		for ch in txt:
			var g: Array = GLYPHS.get(ch, [0.5, []])
			for line: Array in g[1]:
				for i in range(1, line.size()):
					_stroke(Vector2(cx, y) + line[i - 1] * h, Vector2(cx, y) + line[i] * h, ww, cc)
				for p: Vector2 in line:
					_disc(Vector2(cx, y) + p * h, ww * 0.5, cc, 6)
			cx += (float(g[0]) + gap) * h

# ---------------------------------------------------------------- triangles

func _tri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	_v.append(a); _v.append(b); _v.append(c)
	_c.append(col); _c.append(col); _c.append(col)

func _quad4(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color) -> void:
	# a,d take colour ca; b,c take cb (left-to-right gradients)
	_v.append(a); _v.append(b); _v.append(c); _v.append(a); _v.append(c); _v.append(d)
	_c.append(ca); _c.append(cb); _c.append(cb); _c.append(ca); _c.append(cb); _c.append(ca)

func _rect(r: Rect2, col: Color) -> void:
	_quad4(r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), col, col)

func _stroke(a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var d := b - a
	if d.length_squared() < 0.0001:
		return
	var n := Vector2(-d.y, d.x).normalized() * (w * 0.5)
	_quad4(a - n, b - n, b + n, a + n, col, col)

func _disc(c: Vector2, r: float, col: Color, seg := 16) -> void:
	for i in seg:
		_tri(c, c + Vector2.from_angle(TAU * i / seg) * r, c + Vector2.from_angle(TAU * (i + 1) / seg) * r, col)

func _ring(c: Vector2, r0: float, r1: float, a0: float, a1: float, col: Color, seg := 24) -> void:
	for i in seg:
		var u0 := a0 + (a1 - a0) * i / seg
		var u1 := a0 + (a1 - a0) * (i + 1) / seg
		var d0 := Vector2.from_angle(u0)
		var d1 := Vector2.from_angle(u1)
		_quad4(c + d0 * r0, c + d0 * r1, c + d1 * r1, c + d1 * r0, col, col)
