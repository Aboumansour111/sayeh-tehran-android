class_name Minimap
extends Control
## v8 stage 5a: the corner minimap, the full-screen map and the yellow route.
## The map is baked once into a 1024 texture from the game's own road layout (Geo), never rendered live.
## The route is A* over a road graph (ring road centre line + the four avenues) and is recomputed at most
## once a second. Touch handling comes from TouchUI (it owns all multi-touch input).

## v9.3 gate 3: the map covers the playable box of the real-Tehran map (assets/map/index.json).
const BOX := Rect2(-1440.0, -2040.0, 2480.0, 3400.0)   # x, z, width, depth in game metres
const MINI := 230.0                # minimap size in px (canvas units, 1280x720 base)
const MINI_POS := Vector2(28, 112)
const MINI_M := 260.0              # metres across the minimap at walking speed

const C_BG := Color(0.20, 0.22, 0.20)
const C_GRASS := Color(0.33, 0.47, 0.30)
const C_WALK := Color(0.62, 0.60, 0.56)
const C_ROAD := Color(0.10, 0.10, 0.11)
const C_ROUTE := Color(1.0, 0.82, 0.12)
const C_GOAL := Color(1.0, 0.82, 0.12)
const C_SUSPECT := Color(0.95, 0.20, 0.18)
const C_WAY := Color(0.35, 0.80, 1.0)

## Persian labels on the full map. Avenue names follow the real square (east Azadi St, west the Karaj road,
## north Sheikh Fazlollah Nouri, south Saeedi); the game world is a simplified copy of it.
const LABELS := [
	["میدان آزادی", 0.0, 0.0],
	["خیابان آزادی", 0.0, 420.0],
	["جادهٔ مخصوص کرج", 180.0, 420.0],
	["بزرگراه شیخ فضل‌الله نوری", 90.0, 420.0],
	["بزرگراه سعیدی", 270.0, 420.0],
]

var tex: Texture2D
var astar := AStar3D.new()
var font: Font

# set by Main every frame
var player_pos := Vector3.ZERO
var heading := 0.0                 # yaw: 0 = facing -Z (north)
var speed := 0.0
var goal := Vector3.INF            # mission target (yellow), INF = none
var goal_is_suspect := false
var waypoint := Vector3.INF        # the player's own point from the full map
var garage := Vector3.INF          # repair garage (wrench icon)
var missions: Array = []           # mission starts while roaming (blue icons)
var map_labels: Array = []         # [name, x, z] from assets/map/index.json

var route := PackedVector3Array()
var _route_t := 0.0
var _route_from := Vector3.INF
var _route_to := Vector3.INF
var recomputes := 0                # counted for the smoke test

var full_open := false
var _pan := Vector2.ZERO           # full map centre in world x,z
var _zoom := 0.55                  # screen px per metre on the full map
var _touches := {}                 # index -> position, while the full map is open
var _tap_start := Vector2.ZERO
var _tap_moved := false
var _pinch_d := 0.0
var _redraw_t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = load("res://fonts/Vazirmatn-Bold.ttf")
	tex = load("res://assets/map/overview.png")
	_build_graph()

# ---------------------------------------------------------------- bake

## Texture coordinate (0..1) of a world point on the whole-map image.
static func _uv(x: float, z: float) -> Vector2:
	return Vector2((x - BOX.position.x) / BOX.size.x, (z - BOX.position.y) / BOX.size.y)

# ---------------------------------------------------------------- route

## The route graph made offline with the map (tools/build_map.py): ring road, the four avenues and the
## real network, already joined and split at crossings.
func _build_graph() -> void:
	var g: Dictionary = JSON.parse_string(FileAccess.open("res://assets/map/graph.json", FileAccess.READ).get_as_text())
	var pts: Array = g["points"]
	astar.reserve_space(pts.size())
	for i in pts.size():
		astar.add_point(i, Vector3(pts[i][0], 0, pts[i][1]))
	for e in g["edges"]:
		astar.connect_points(int(e[0]), int(e[1]))
	var idx: Dictionary = JSON.parse_string(FileAccess.open("res://assets/map/index.json", FileAccess.READ).get_as_text())
	for l in idx["labels"]:
		map_labels.append([l["name"], l["x"], l["z"], 18])
	for a in idx["areas"]:
		map_labels.append([a["name"], a["x"], a["z"], 24])

func target() -> Vector3:
	return waypoint if waypoint != Vector3.INF else goal

## At most once a second, and only when the player or the target moved.
func update_route(delta: float, force := false) -> void:
	_route_t -= delta
	if _route_t > 0.0 and not force:
		return
	var t := target()
	if t == Vector3.INF:
		route.clear()
		return
	if not force and _route_from != Vector3.INF and player_pos.distance_to(_route_from) < 6.0 \
			and t.distance_to(_route_to) < 4.0:
		return
	_route_t = 1.0
	_route_from = player_pos
	_route_to = t
	recomputes += 1
	var a := astar.get_closest_point(player_pos)
	var b := astar.get_closest_point(t)
	var path := astar.get_point_path(a, b)
	route = PackedVector3Array([player_pos])
	route.append_array(path)
	route.append(t)

func distance_left() -> float:
	if route.size() < 2:
		return player_pos.distance_to(target()) if target() != Vector3.INF else 0.0
	var d := 0.0
	for i in range(1, route.size()):
		d += route[i - 1].distance_to(route[i])
	return d

func _process(delta: float) -> void:
	if not visible:
		return
	update_route(delta)
	# the minimap needs no 60 Hz: 30 redraws a second
	_redraw_t -= delta
	if _redraw_t <= 0.0 or full_open:
		_redraw_t = 1.0 / 30.0
		queue_redraw()

# ---------------------------------------------------------------- drawing

func mini_rect() -> Rect2:
	return Rect2(MINI_POS, Vector2(MINI, MINI))

func _draw() -> void:
	if full_open:
		_draw_full()
	else:
		_draw_mini()

func _draw_mini() -> void:
	var r := mini_rect()
	var c := r.get_center()
	var R := MINI * 0.5
	# zoom out with speed: 260 m across on foot, up to 520 m at 30 m/s
	var metres := MINI_M * lerpf(1.0, 2.0, clampf(absf(speed) / 30.0, 0.0, 1.0))
	var ppm := MINI / metres
	var rot := heading
	draw_circle(c, R + 4.0, Color(0, 0, 0, 0.6))
	# The map is one textured disc (one draw call); each rim vertex maps back to the world, rotated so
	# that the way Arash faces is up. No clipping or stencil needed.
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var n := 40
	for i in n:
		var v := Vector2.from_angle(TAU * i / n) * R
		pts.append(c + v)
		var w := v.rotated(-rot) / ppm
		uvs.append(_uv(player_pos.x + w.x, player_pos.z + w.y))
	draw_polygon(pts, PackedColorArray([Color(1, 1, 1, 0.92)]), uvs, tex)
	if route.size() >= 2:
		var lines := PackedVector2Array()
		for i in range(1, route.size()):
			var a := _mini_pt(route[i - 1], ppm, rot)
			var b := _mini_pt(route[i], ppm, rot)
			var seg := _clip(a, b, R - 3.0)
			if seg.size() == 2:
				lines.append(c + seg[0]); lines.append(c + seg[1])
		if lines.size() > 0:
			draw_multiline(lines, C_ROUTE, 5.0)
	draw_arc(c, R, 0, TAU, 48, Color(1, 1, 1, 0.7), 3.0)
	# target icon (clamped to the rim when off the minimap)
	var t := target()
	if t != Vector3.INF:
		var v := _mini_pt(t, ppm, rot)
		if v.length() > R - 10.0:
			v = v.normalized() * (R - 10.0)
		var col := C_WAY if waypoint != Vector3.INF else (C_SUSPECT if goal_is_suspect else C_GOAL)
		draw_circle(c + v, 9.0, Color(0, 0, 0, 0.85))
		draw_circle(c + v, 7.0, col)
	for mp in missions:
		var mv := _mini_pt(mp, ppm, rot)
		if mv.length() > R - 12.0:
			mv = mv.normalized() * (R - 12.0)
		draw_circle(c + mv, 9.0, Color(0, 0, 0, 0.85))
		draw_circle(c + mv, 7.0, C_WAY)
	if garage != Vector3.INF:
		var gv := _mini_pt(garage, ppm, rot)
		if gv.length() > R - 12.0:
			gv = gv.normalized() * (R - 12.0)
		_wrench(c + gv, 1.0)
	# player arrow, always pointing up
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -12), c + Vector2(8, 9), c + Vector2(0, 4), c + Vector2(-8, 9)]),
		Color(1, 1, 1))
	if t != Vector3.INF:
		var d := distance_left()
		var txt := ("%d متر" % int(d)) if d < 1000.0 else ("%.1f کیلومتر" % (d / 1000.0))
		var bl := Vector2(r.position.x, r.end.y + 34)
		draw_string_outline(font, bl, txt, HORIZONTAL_ALIGNMENT_CENTER, MINI, 22, 5, Color(0, 0, 0, 0.8))
		draw_string(font, bl, txt, HORIZONTAL_ALIGNMENT_CENTER, MINI, 22, Color(1, 1, 1))

## Wrench icon (repair garage): blue disc, white handle and open jaw.
func _wrench(p: Vector2, k: float) -> void:
	draw_circle(p, 11.0 * k, Color(0, 0, 0, 0.85))
	draw_circle(p, 9.0 * k, Color(0.25, 0.55, 0.95))
	var a := p + Vector2(-4, 4) * k
	var b := p + Vector2(3, -3) * k
	draw_line(a, b, Color(1, 1, 1), 2.5 * k)
	draw_arc(b + Vector2(1, -1) * k, 3.2 * k, PI * 0.9, PI * 2.4, 8, Color(1, 1, 1), 2.0 * k)

func _mini_pt(p: Vector3, ppm: float, rot: float) -> Vector2:
	return (Vector2(p.x - player_pos.x, p.z - player_pos.z) * ppm).rotated(rot)

## The part of segment a-b inside a circle of radius R around the origin (empty when outside).
static func _clip(a: Vector2, b: Vector2, R: float) -> PackedVector2Array:
	var d := b - a
	var A := d.dot(d)
	if A < 0.0001:
		return PackedVector2Array()
	var B := 2.0 * a.dot(d)
	var C := a.dot(a) - R * R
	var disc := B * B - 4.0 * A * C
	if disc <= 0.0:
		return PackedVector2Array()
	var sq := sqrt(disc)
	var t0 := maxf((-B - sq) / (2.0 * A), 0.0)
	var t1 := minf((-B + sq) / (2.0 * A), 1.0)
	if t0 >= t1:
		return PackedVector2Array()
	return PackedVector2Array([a + d * t0, a + d * t1])

## The canvas size (1280x720 base, wider on long phones). Read from the viewport so the full map never
## depends on this Control's own layout (CI shot 18 drew into a 0x0 rect).
func _vs() -> Vector2:
	return get_viewport_rect().size

func _w2s(p: Vector3) -> Vector2:
	return _vs() * 0.5 + (Vector2(p.x, p.z) - _pan) * _zoom

func _s2w(s: Vector2) -> Vector3:
	var v := (s - _vs() * 0.5) / _zoom + _pan
	return Vector3(v.x, 0, v.y)

func _draw_full() -> void:
	draw_rect(Rect2(Vector2.ZERO, _vs()), Color(0.06, 0.07, 0.07, 0.96))
	var tl := _w2s(Vector3(BOX.position.x, 0, BOX.position.y))
	draw_texture_rect(tex, Rect2(tl, BOX.size * _zoom), false)
	if route.size() >= 2:
		var pts := PackedVector2Array()
		for p in route:
			pts.append(_w2s(p))
		draw_polyline(pts, C_ROUTE, 6.0)
	for l in map_labels:
		var s := _w2s(Vector3(l[1], 0, l[2])) + Vector2(-200, 8)
		if s.x < -200 or s.y < -20 or s.x > _vs().x or s.y > _vs().y + 20:
			continue
		draw_string_outline(font, s, l[0], HORIZONTAL_ALIGNMENT_CENTER, 400, l[3], 6, Color(0, 0, 0, 0.85))
		draw_string(font, s, l[0], HORIZONTAL_ALIGNMENT_CENTER, 400, l[3], Color(1, 1, 1))
	for mp in missions:
		draw_circle(_w2s(mp), 11.0, C_WAY)
	if goal != Vector3.INF:
		draw_circle(_w2s(goal), 11.0, C_SUSPECT if goal_is_suspect else C_GOAL)
	if waypoint != Vector3.INF:
		draw_circle(_w2s(waypoint), 11.0, C_WAY)
	if garage != Vector3.INF:
		_wrench(_w2s(garage), 1.3)
	var pc := _w2s(player_pos)
	var tri := PackedVector2Array([Vector2(0, -14), Vector2(9, 10), Vector2(0, 5), Vector2(-9, 10)])
	for i in tri.size():
		tri[i] = pc + tri[i].rotated(-heading)
	draw_colored_polygon(tri, Color(1, 1, 1))
	var hint := "کشیدن: جابه‌جایی  •  دو انگشت: زوم  •  لمس: نقطهٔ مسیر  •  دکمهٔ بستن"
	draw_string_outline(font, Vector2(0, _vs().y - 24), hint, HORIZONTAL_ALIGNMENT_CENTER, _vs().x, 20, 5, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(0, _vs().y - 24), hint, HORIZONTAL_ALIGNMENT_CENTER, _vs().x, 20, Color(1, 1, 1, 0.85))
	draw_rect(close_rect(), Color(0.08, 0.10, 0.12, 0.85))
	draw_rect(close_rect(), Color(1, 1, 1, 0.6), false, 2.0)
	draw_string(font, close_rect().position + Vector2(0, 40), "بستن", HORIZONTAL_ALIGNMENT_CENTER, close_rect().size.x, 26, Color(1, 1, 1))

func close_rect() -> Rect2:
	return Rect2(Vector2(_vs().x - 150, 24), Vector2(120, 60))

# ---------------------------------------------------------------- full map input (from TouchUI)

func open_full(v: bool) -> void:
	full_open = v
	_touches.clear()
	if v:
		_pan = Vector2(player_pos.x, player_pos.z)
	queue_redraw()

## Returns true when the event was used by the full map.
func full_input(event: InputEvent) -> bool:
	if not full_open:
		return false
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			_touches[e.index] = e.position
			if _touches.size() == 1:
				_tap_start = e.position
				_tap_moved = false
			elif _touches.size() == 2:
				var k := _touches.values()
				_pinch_d = (k[0] as Vector2).distance_to(k[1])
				_tap_moved = true
		else:
			if _touches.size() == 1 and not _tap_moved:
				tap(e.position)
			_touches.erase(e.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if not _touches.has(d.index):
			return true
		_touches[d.index] = d.position
		if _touches.size() == 1:
			if d.position.distance_to(_tap_start) > 12.0:
				_tap_moved = true
			_pan -= d.relative / _zoom
		elif _touches.size() >= 2:
			var k := _touches.values()
			var nd := (k[0] as Vector2).distance_to(k[1])
			if _pinch_d > 1.0:
				_zoom = clampf(_zoom * nd / _pinch_d, 0.25, 4.0)
			_pinch_d = nd
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = clampf(_zoom * 1.15, 0.25, 4.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clampf(_zoom / 1.15, 0.25, 4.0)
	queue_redraw()
	return true

## A tap on the full map: the close button, or a waypoint (a tap on the waypoint again clears it).
func tap(pos: Vector2) -> void:
	if close_rect().grow(10).has_point(pos):
		open_full(false)
		return
	var w := _s2w(pos)
	if waypoint != Vector3.INF and _w2s(waypoint).distance_to(pos) < 30.0:
		waypoint = Vector3.INF
	else:
		# snap to the nearest road point so the route ends on a street
		waypoint = astar.get_point_position(astar.get_closest_point(w)) if w.length() > 0.0 else w
		var direct := w
		if direct.distance_to(waypoint) < 40.0:
			waypoint = direct
	update_route(0.0, true)
