class_name Minimap
extends Control
## v8 stage 5a: the corner minimap, the full-screen map and the yellow route.
## The map is baked once into a 1024 texture from the game's own road layout (Geo), never rendered live.
## The route is A* over a road graph (ring road centre line + the four avenues) and is recomputed at most
## once a second. Touch handling comes from TouchUI (it owns all multi-touch input).

## v9.3 gate 3: the map covers the playable box of the real-Tehran map (assets/map/index.json).
const BOX := Rect2(-2400.0, -3400.0, 4140.0, 5680.0)   # Phase 10j: map at 1:3   # x, z, width, depth in game metres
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
var map_labels: Array = []         # [name, x, z, size] from assets/map/index.json
var car_pos := Vector3.INF         # the player's car while he is on foot (car icon)
var streamer: Node                 # Streamer: the baked top-down tiles (v9.3 part C)
var _metres := MINI_M              # smoothed minimap span
var _t := 0.0                      # clock for the pulsing target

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
var _idx := -1                     # place among the HUD nodes before the full map opened
## v9.5 A2: the minimap (disc, tiles, route, icons, distance box) is drawn into a SubViewport only when
## something in it changes (position by a pixel, heading, zoom, route, icons, tiles, text); every other
## frame the HUD draws that one texture and the target's pulsing ring on top.
const CACHE_PAD := 22.0
const CACHE_W := MINI + CACHE_PAD * 2.0 + 12.0 + 132.0
var _cv: CanvasItem                # where the draw calls go: self, or the cache canvas
var _cache_vp: SubViewport
var _cache_cv: Control
var _cache_sig := []
var _cache_scale := 1.0
var _no_pulse := false
var _pulses: Array = []            # [position, size] of the target icons, for the live pulse
var cache_redraws := 0             # counted for the profiler and the smoke test

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cv = self
	font = load("res://fonts/Vazirmatn-Bold.ttf")
	tex = load("res://assets/map/overview.png")
	_build_graph()

class CacheCanvas extends Control:
	var mm: Minimap
	func _draw() -> void:
		mm._cv = self
		mm._no_pulse = true
		mm._pulses = []
		mm._draw_mini()
		mm._no_pulse = false
		mm._cv = mm

func _cache_origin() -> Vector2:
	return MINI_POS - Vector2(CACHE_PAD, CACHE_PAD)

func _make_cache() -> void:
	_cache_scale = maxf(get_viewport().get_final_transform().get_scale().x, 1.0)
	_cache_vp = SubViewport.new()
	_cache_vp.transparent_bg = true
	_cache_vp.disable_3d = true
	_cache_vp.size = Vector2i(ceili(CACHE_W * _cache_scale), ceili((MINI + CACHE_PAD * 2.0) * _cache_scale))
	_cache_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_cache_cv = CacheCanvas.new()
	_cache_cv.mm = self
	_cache_cv.scale = Vector2.ONE * _cache_scale
	_cache_cv.position = -_cache_origin() * _cache_scale
	_cache_cv.size = Vector2(1280, 720)
	_cache_cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cache_vp.add_child(_cache_cv)
	add_child(_cache_vp)

func _signature() -> Array:
	var ppm := MINI / _metres
	var q := ppm * _cache_scale
	var sig := [roundi(player_pos.x * q), roundi(player_pos.z * q), roundi(rad_to_deg(heading) * 2.0), roundi(_metres),
		recomputes, route.size(), car_pos, garage, goal, waypoint, goal_is_suspect, missions.size()]
	if not missions.is_empty():
		sig.append(missions[0])
	if goal != Vector3.INF or waypoint != Vector3.INF:
		sig.append(int(distance_left()) if distance_left() < 1000.0 else int(distance_left() / 100.0))
	if streamer:
		sig.append(streamer.bake_count)
	return sig

# ---------------------------------------------------------------- bake

## Texture coordinate (0..1) of a world point on the whole-map image.
static func _uv(x: float, z: float) -> Vector2:
	return Vector2((x - BOX.position.x) / BOX.size.x, (z - BOX.position.y) / BOX.size.y)

# ---------------------------------------------------------------- route

## Owner: the road round Azadi Square is one-way. A graph edge on the ring (both ends in the ring band,
## running along it) is +1 when a->b goes the way the ring traffic drives (Geo.ring_tangent), -1 when
## against it, 0 for every other edge (two-way). Street cars and the GPS route then follow the ring traffic.
static func ring_oneway(pa: Array, pb: Array) -> int:
	if not Geo.RING_ONE_WAY:
		return 0
	for p in [pa, pb]:
		var x: float = p[0]
		var z: float = p[1]
		var r := Vector2(x / Geo.PARK_RX, z / Geo.PARK_RZ).length()
		if r < 1.05 or r > 1.3 or Vector2(x, z).length() > 160.0:
			return 0
	var mx := (float(pa[0]) + float(pb[0])) * 0.5
	var mz := (float(pa[1]) + float(pb[1])) * 0.5
	var t := Geo.ring_tangent(atan2(-mz / Geo.PARK_RZ, mx / Geo.PARK_RX), 0.0)
	var d := Vector3(float(pb[0]) - float(pa[0]), 0.0, float(pb[1]) - float(pa[1]))
	if d.length_squared() < 0.0001:
		return 0
	var c := d.normalized().dot(t)
	if absf(c) < 0.7:
		return 0
	return 1 if c > 0.0 else -1

## The route graph made offline with the map (tools/build_map.py): ring road, the four avenues and the
## real network, already joined and split at crossings.
func _build_graph() -> void:
	var g: Dictionary = JSON.parse_string(FileAccess.open("res://assets/map/graph.json", FileAccess.READ).get_as_text())
	var pts: Array = g["points"]
	astar.reserve_space(pts.size())
	for i in pts.size():
		astar.add_point(i, Vector3(pts[i][0], 0, pts[i][1]))
	for e in g["edges"]:
		var a := int(e[0])
		var b := int(e[1])
		var ow := ring_oneway(pts[a], pts[b])
		if ow == 0:
			astar.connect_points(a, b)
		elif ow > 0:
			astar.connect_points(a, b, false)
		else:
			astar.connect_points(b, a, false)
	# v9.5 gate B: the graph stops short of the university gate model; one link from the nearest
	# street node to the courier's drop in front of the gate, so the GPS route ends there
	var drop := Places.UNIV_DROP
	var near := astar.get_closest_point(drop)
	var id := pts.size()
	astar.add_point(id, drop)
	astar.connect_points(near, id)
	# Phase 10z: right-hand lanes on the divided avenues (tools/lane_sides.py)
	if FileAccess.file_exists("res://assets/map/lanes.json"):
		var ln: Dictionary = JSON.parse_string(FileAccess.open("res://assets/map/lanes.json", FileAccess.READ).get_as_text())
		for e in ln["sides"]:
			_lanes[int(e[0]) * 65536 + int(e[1])] = float(e[2])
	var idx: Dictionary = JSON.parse_string(FileAccess.open("res://assets/map/index.json", FileAccess.READ).get_as_text())
	for l in idx["labels"]:
		map_labels.append([l["name"], l["x"], l["z"], 18])
	for a in idx["areas"]:
		map_labels.append([a["name"], a["x"], a["z"], 24])

## Phase 10z: driving graph point a -> b, how many metres further right than LANE_OFF the car keeps
## (the other carriageway of a divided avenue); 0 on every other road.
var _lanes := {}
func lane_shift(a: int, b: int) -> float:
	return _lanes.get(a * 65536 + b, 0.0)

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

func _process_timed(delta: float) -> void:
	if not visible:
		return
	_t += delta
	# zoom follows speed, smoothly: 260 m across on foot, up to 560 m at 30 m/s
	var want := MINI_M * lerpf(1.0, 2.15, clampf(absf(speed) / 30.0, 0.0, 1.0))
	_metres = lerpf(_metres, want, 1.0 - exp(-delta * 1.8))
	update_route(delta)
	if full_open:
		queue_redraw()
		return
	if _cache_vp == null:
		_make_cache()
	var sig := _signature()
	if sig != _cache_sig:
		_cache_sig = sig
		_cache_cv.queue_redraw()
		_cache_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		cache_redraws += 1
		queue_redraw()
	# the target's ring pulses: 30 redraws a second of the texture and the rings only
	_redraw_t -= delta
	if _redraw_t <= 0.0 and (goal != Vector3.INF or waypoint != Vector3.INF):
		_redraw_t = 1.0 / 30.0
		queue_redraw()

# ---------------------------------------------------------------- drawing

func mini_rect() -> Rect2:
	return Rect2(MINI_POS, Vector2(MINI, MINI))

func _draw() -> void:
	_cv = self
	if full_open:
		_draw_full()
	elif _cache_vp == null:
		_draw_mini()
	else:
		draw_texture_rect(_cache_vp.get_texture(), Rect2(_cache_origin(), Vector2(_cache_vp.size) / _cache_scale), false)
		for pk in _pulses:
			_pulse(pk[0], pk[1])

func _draw_mini() -> void:
	var r := mini_rect()
	var c := r.get_center()
	var R := MINI * 0.5
	var ppm := MINI / _metres
	var rot := heading
	_cv.draw_circle(c, R + 5.0, Color(0, 0, 0, 0.65))
	# Base: the whole-map image as one textured disc; each rim vertex maps back to the world, rotated
	# so that the way Arash faces is up. Then the baked top-down renders of the tiles in view, each
	# clipped to the disc (Geometry2D), on top.
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var n := 40
	for i in n:
		var v := Vector2.from_angle(TAU * i / n) * R
		pts.append(c + v)
		var w := v.rotated(-rot) / ppm
		uvs.append(_uv(player_pos.x + w.x, player_pos.z + w.y))
	_cv.draw_polygon(pts, PackedColorArray([Color(1, 1, 1, 0.95)]), uvs, tex)
	if streamer:
		var view := Rect2(player_pos.x - R / ppm * 1.42, player_pos.z - R / ppm * 1.42, R / ppm * 2.84, R / ppm * 2.84)
		for k in streamer.baked:
			var b: Dictionary = streamer.baked[k]
			var tr: Rect2 = b["rect"]
			if not tr.intersects(view):
				continue
			var quad := PackedVector2Array()
			for corner in [tr.position, Vector2(tr.end.x, tr.position.y), tr.end, Vector2(tr.position.x, tr.end.y)]:
				quad.append(c + _mini_pt(Vector3(corner.x, 0, corner.y), ppm, rot))
			for poly in Geometry2D.intersect_polygons(pts, quad):
				var puv := PackedVector2Array()
				for q in poly:
					var w := (q - c).rotated(-rot) / ppm
					puv.append(Vector2((player_pos.x + w.x - tr.position.x) / tr.size.x, (player_pos.z + w.y - tr.position.y) / tr.size.y))
				_cv.draw_polygon(poly, PackedColorArray([Color(1, 1, 1, 0.95)]), puv, b["tex"])
	# GPS route: yellow dashes along the streets
	if route.size() >= 2:
		var sp := PackedVector2Array()
		for q in route:
			sp.append(c + _mini_pt(q, ppm, rot))
		_dashes(sp, c, R - 3.0, 5.0, 11.0, 7.0)
	_cv.draw_arc(c, R, 0, TAU, 56, Color(1, 1, 1, 0.75), 3.0)
	# north on the rim
	var nv := Vector2(0, -1).rotated(rot) * R
	_cv.draw_circle(c + nv, 13.0, Color(0.06, 0.07, 0.08, 0.95))
	_cv.draw_arc(c + nv, 13.0, 0, TAU, 20, Color(1, 1, 1, 0.8), 1.5)
	_cv.draw_string(font, c + nv + Vector2(-13, 8), "N", HORIZONTAL_ALIGNMENT_CENTER, 26, 20, Color(1, 1, 1))
	# icons, clamped to the rim when off the map
	for mp in missions:
		_mission_icon(c + _rim(_mini_pt(mp, ppm, rot), R - 13.0), 1.0)
	if garage != Vector3.INF:
		_wrench(c + _rim(_mini_pt(garage, ppm, rot), R - 13.0), 1.0)
	if car_pos != Vector3.INF:
		_car_icon(c + _rim(_mini_pt(car_pos, ppm, rot), R - 12.0), 1.0)
	var t := target()
	if t != Vector3.INF:
		var v := _mini_pt(t, ppm, rot)
		_goal_icon(c + _rim(v, R - 12.0), 1.0)
	# player arrow, always pointing up
	_cv.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -13), c + Vector2(9, 10), c + Vector2(0, 5), c + Vector2(-9, 10)]),
		Color(0, 0, 0, 0.6))
	_cv.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -11), c + Vector2(7, 8), c + Vector2(0, 4), c + Vector2(-7, 8)]),
		Color(1, 1, 1))
	# distance to the target, beside the minimap
	if t != Vector3.INF:
		var d := distance_left()
		var txt := ("%d متر" % int(d)) if d < 1000.0 else ("%.1f کیلومتر" % (d / 1000.0))
		var box := Rect2(Vector2(r.end.x + 12.0, c.y - 24.0), Vector2(132, 48))
		_cv.draw_rect(box, Color(0.05, 0.06, 0.07, 0.75))
		_goal_icon(box.position + Vector2(20, 24), 0.8)
		_cv.draw_string(font, box.position + Vector2(34, 33), txt, HORIZONTAL_ALIGNMENT_CENTER, 96, 22, Color(1, 1, 1))

static func _rim(v: Vector2, lim: float) -> Vector2:
	return v.normalized() * lim if v.length() > lim else v

## Dashes along a screen polyline, kept inside a circle (radius R round c) when R > 0.
func _dashes(sp: PackedVector2Array, c: Vector2, R: float, width: float, dash: float, gap: float) -> void:
	var lines := PackedVector2Array()
	var phase := fmod(_t * 18.0, dash + gap)   # the dashes crawl toward the target
	var carry := -phase
	for i in range(1, sp.size()):
		var a := sp[i - 1]
		var b := sp[i]
		var L := a.distance_to(b)
		if L < 0.01:
			continue
		var d := (b - a) / L
		var s := carry
		while s < L:
			var s0 := maxf(s, 0.0)
			var s1 := minf(s + dash, L)
			if s1 > s0:
				var p0 := a + d * s0
				var p1 := a + d * s1
				if R > 0.0:
					var seg := _clip(p0 - c, p1 - c, R)
					if seg.size() == 2:
						lines.append(c + seg[0]); lines.append(c + seg[1])
				else:
					lines.append(p0); lines.append(p1)
			s += dash + gap
		carry = s - L
	if lines.size() > 0:
		_cv.draw_multiline(lines, Color(0, 0, 0, 0.55), width + 3.0)
		_cv.draw_multiline(lines, C_ROUTE, width)

## Target: yellow disc with a ring that pulses outward (red for a suspect, blue for the player's point).
func _goal_icon(p: Vector2, k: float) -> void:
	var col := C_WAY if waypoint != Vector3.INF else (C_SUSPECT if goal_is_suspect else C_GOAL)
	if _no_pulse:
		_pulses.append([p, k])
	else:
		_pulse(p, k)
	_cv.draw_circle(p, 9.0 * k, Color(0, 0, 0, 0.85))
	_cv.draw_circle(p, 7.0 * k, col)
	_cv.draw_circle(p, 2.5 * k, Color(0, 0, 0, 0.7))

func _pulse(p: Vector2, k: float) -> void:
	var col := C_WAY if waypoint != Vector3.INF else (C_SUSPECT if goal_is_suspect else C_GOAL)
	var ph := fmod(_t * 1.3, 1.0)
	_cv.draw_arc(p, (9.0 + ph * 12.0) * k, 0, TAU, 24, Color(col.r, col.g, col.b, 1.0 - ph), 2.5 * k)

## Mission start: blue disc with a white exclamation mark.
func _mission_icon(p: Vector2, k: float) -> void:
	_cv.draw_circle(p, 11.0 * k, Color(0, 0, 0, 0.85))
	_cv.draw_circle(p, 9.0 * k, C_WAY)
	_cv.draw_line(p + Vector2(0, -5) * k, p + Vector2(0, 1.5) * k, Color(1, 1, 1), 2.6 * k)
	_cv.draw_circle(p + Vector2(0, 4.5) * k, 1.5 * k, Color(1, 1, 1))

## The player's car (when on foot): a small white car seen from above on a dark disc.
func _car_icon(p: Vector2, k: float) -> void:
	_cv.draw_circle(p, 11.0 * k, Color(0, 0, 0, 0.85))
	_cv.draw_circle(p, 9.0 * k, Color(0.30, 0.34, 0.40))
	_cv.draw_rect(Rect2(p + Vector2(-3.5, -6.5) * k, Vector2(7, 13) * k), Color(1, 1, 1))
	_cv.draw_rect(Rect2(p + Vector2(-2.5, -3.5) * k, Vector2(5, 3) * k), Color(0.30, 0.34, 0.40))

## Wrench icon (repair garage): blue disc, white handle and open jaw.
func _wrench(p: Vector2, k: float) -> void:
	_cv.draw_circle(p, 11.0 * k, Color(0, 0, 0, 0.85))
	_cv.draw_circle(p, 9.0 * k, Color(0.25, 0.55, 0.95))
	var a := p + Vector2(-4, 4) * k
	var b := p + Vector2(3, -3) * k
	_cv.draw_line(a, b, Color(1, 1, 1), 2.5 * k)
	_cv.draw_arc(b + Vector2(1, -1) * k, 3.2 * k, PI * 0.9, PI * 2.4, 8, Color(1, 1, 1), 2.0 * k)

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
	_cv.draw_rect(Rect2(Vector2.ZERO, _vs()), Color(0.06, 0.07, 0.07, 0.97))
	var tl := _w2s(Vector3(BOX.position.x, 0, BOX.position.y))
	_cv.draw_texture_rect(tex, Rect2(tl, BOX.size * _zoom), false)
	if streamer:
		for k in streamer.baked:
			var b: Dictionary = streamer.baked[k]
			var tr: Rect2 = b["rect"]
			_cv.draw_texture_rect(b["tex"], Rect2(_w2s(Vector3(tr.position.x, 0, tr.position.y)), tr.size * _zoom), false)
	if route.size() >= 2:
		var sp := PackedVector2Array()
		for q in route:
			sp.append(_w2s(q))
		_dashes(sp, Vector2.ZERO, 0.0, 6.0, 14.0, 9.0)
	# icons first, names last so a name is never hidden under an icon (owner's v9.2 report)
	var icons: Array[Vector2] = []
	for mp in missions:
		_mission_icon(_w2s(mp), 1.3)
		icons.append(_w2s(mp))
	if garage != Vector3.INF:
		_wrench(_w2s(garage), 1.3)
		icons.append(_w2s(garage))
	if car_pos != Vector3.INF:
		_car_icon(_w2s(car_pos), 1.3)
		icons.append(_w2s(car_pos))
	var t := target()
	if t != Vector3.INF:
		_goal_icon(_w2s(t), 1.3)
		icons.append(_w2s(t))
	var pc := _w2s(player_pos)
	var tri := PackedVector2Array([Vector2(0, -14), Vector2(9, 10), Vector2(0, 5), Vector2(-9, 10)])
	for i in tri.size():
		tri[i] = pc + tri[i].rotated(-heading)
	_cv.draw_colored_polygon(tri, Color(1, 1, 1))
	icons.append(pc)
	var minor := _zoom < 0.45   # zoomed out: district names only
	for l in map_labels:
		if minor and int(l[3]) < 24:
			continue
		var s := _w2s(Vector3(l[1], 0, l[2]))
		if s.x < -200 or s.y < -20 or s.x > _vs().x + 200 or s.y > _vs().y + 20:
			continue
		# a name that would sit on an icon moves above it
		for ic in icons:
			if absf(ic.x - s.x) < 90.0 and absf(ic.y - s.y) < 22.0:
				s.y = ic.y - 26.0
		var at := s + Vector2(-200, 8)
		draw_string_outline(font, at, l[0], HORIZONTAL_ALIGNMENT_CENTER, 400, l[3], 6, Color(0, 0, 0, 0.9))
		_cv.draw_string(font, at, l[0], HORIZONTAL_ALIGNMENT_CENTER, 400, l[3], Color(1, 1, 1) if l[3] >= 24 else Color(0.85, 0.87, 0.9))
	_legend()
	var hint := "کشیدن: جابه‌جایی  •  دو انگشت: زوم  •  لمس: نقطهٔ مسیر"
	draw_string_outline(font, Vector2(0, _vs().y - 22), hint, HORIZONTAL_ALIGNMENT_CENTER, _vs().x, 20, 5, Color(0, 0, 0, 0.8))
	_cv.draw_string(font, Vector2(0, _vs().y - 22), hint, HORIZONTAL_ALIGNMENT_CENTER, _vs().x, 20, Color(1, 1, 1, 0.85))
	_cv.draw_rect(close_rect(), Color(0.08, 0.10, 0.12, 0.85))
	_cv.draw_rect(close_rect(), Color(1, 1, 1, 0.6), false, 2.0)
	_cv.draw_string(font, close_rect().position + Vector2(0, 40), "بستن", HORIZONTAL_ALIGNMENT_CENTER, close_rect().size.x, 26, Color(1, 1, 1))

## Icon key on the full map (top left).
func _legend() -> void:
	var box := Rect2(Vector2(24, 24), Vector2(230, 214))
	_cv.draw_rect(box, Color(0.05, 0.06, 0.07, 0.85))
	_cv.draw_rect(box, Color(1, 1, 1, 0.35), false, 1.5)
	var rows := [["شما", "you"], ["ماشین شما", "car"], ["تعمیرگاه", "garage"], ["شروع مأموریت", "mission"], ["مقصد / هدف", "goal"], ["مسیر", "route"]]
	for i in rows.size():
		var y := box.position.y + 22.0 + i * 33.0
		var ip := Vector2(box.end.x - 26.0, y)
		match rows[i][1]:
			"you":
				_cv.draw_colored_polygon(PackedVector2Array([ip + Vector2(0, -11), ip + Vector2(7, 8), ip + Vector2(0, 4), ip + Vector2(-7, 8)]), Color(1, 1, 1))
			"car": _car_icon(ip, 1.0)
			"garage": _wrench(ip, 1.0)
			"mission": _mission_icon(ip, 1.0)
			"goal": _goal_icon(ip, 1.0)
			"route":
				_cv.draw_line(ip + Vector2(-12, 0), ip + Vector2(-3, 0), C_ROUTE, 5.0)
				_cv.draw_line(ip + Vector2(3, 0), ip + Vector2(12, 0), C_ROUTE, 5.0)
		_cv.draw_string(font, Vector2(box.position.x + 8.0, y + 8.0), rows[i][0], HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 52.0, 20, Color(1, 1, 1))

func close_rect() -> Rect2:
	return Rect2(Vector2(_vs().x - 150, 24), Vector2(120, 60))

# ---------------------------------------------------------------- full map input (from TouchUI)

func open_full(v: bool) -> void:
	full_open = v
	_cache_sig = []
	_touches.clear()
	if v:
		_idx = get_index()
		move_to_front()   # above the touch buttons (the fire button showed through the full map)
	elif _idx >= 0:
		get_parent().move_child(self, _idx)   # back under the settings and credits screens
		_idx = -1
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

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _process(delta: float) -> void:
	if not Profiler.on:
		_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_timed(delta)
	Profiler.add("map", Time.get_ticks_usec() - t0)
