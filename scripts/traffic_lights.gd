class_name TrafficLights
extends Node3D
## Task 11: working traffic lights at the junctions (tools/traffic_lights.py -> assets/map/lights.json):
## every junction on a main street (class 2), the busier side-street junctions (about 30 %, four arms or
## more first) and Enghelab Square; none round Azadi Square (one-way ring) or on the expressways.
## One clock for the whole city: each junction runs the same two-phase cycle (green GREEN s, amber AMBER s,
## all red ALL_RED s, then the crossing direction) shifted by its own offset, so state() is plain
## arithmetic and nothing runs per light. The poles are the street kit's traffic light (StreetKit "tlight"),
## added to the tile's kit props on the parse thread (Streamer._parse -> add_poles), so they bake into the
## kit's furniture cells with their collision; the lamps are ONE MultiMesh (three per head) whose shader
## reads the clock and each lamp's junction offset, phase and colour from its custom data. Rebuilt for the
## heads within LAMP_R of the camera in streamed tiles, when the camera has moved or a tile came or went.
## Street cars (Car._light_cap) stop at the stop line on amber (when they can stop comfortably) and red;
## the queue behind follows Main.lead_ahead. The player's car ignores the lights.

const GREEN := 12.0
const AMBER := 3.0
const ALL_RED := 1.0
const HALF := GREEN + AMBER + ALL_RED   # one direction's share
const CYCLE := HALF * 2.0
const LAMP_R := 160.0                   # StreetKit.RANGE: the poles are drawn that far
const REBUILD_MOVE := 30.0
const DATA := "res://assets/map/lights.json"
const TILE := 640.0
## kit model (StreetKit "tlight", z-mirrored): the three lamps at x 3, their faces toward local -z
const KIT_LAMPS := [Vector3(3.0, 4.55, -0.21), Vector3(3.0, 4.22, -0.21), Vector3(3.0, 3.89, -0.21)]

static var clock := 0.0
static var loaded := false
static var centers := PackedVector2Array()
static var offsets := PackedFloat32Array()
static var kinds := PackedInt32Array()      # 1 main, 0 side, 2 Enghelab
static var approaches := {}                 # from * 65536 + to -> Vector3(junction, phase, stop_d)
static var rows: Array = []                 # junction -> [[from, to, phase, stop_d, x, z, yaw, pole], ...]
static var _poles := {}                     # tile file -> [[x, z, yaw], ...] new poles (pole == 1)
static var _heads: Array = []               # [Transform3D of the pole or head frame, junction, phase, tile file, lamp list]
static var n_main := 0
static var n_side := 0
static var _mat: ShaderMaterial

var streamer: Streamer
var _mmi: MultiMeshInstance3D
var _last_focus := Vector3(1e9, 0, 0)
var _last_tiles := -1
var _last_scale := 1.0
var _t := 0.0
var lamps_shown := 0   # smoke test
var rebuild_us := 0    # smoke test: the last lamp rebuild

static func load_data() -> void:
	if loaded:
		return
	loaded = true
	if not FileAccess.file_exists(DATA):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not d is Dictionary:
		return
	for j: Array in d["junctions"]:
		var ji := centers.size()
		centers.append(Vector2(float(j[0]), float(j[1])))
		kinds.append(int(j[2]))
		offsets.append(float(j[3]))
		if int(j[2]) == 0:
			n_side += 1
		else:
			n_main += 1
		rows.append(j[4])
		for r: Array in j[4]:
			approaches[int(r[0]) * 65536 + int(r[1])] = Vector3(ji, float(r[2]), float(r[3]))
			if int(r[7]) == 0:
				continue
			var x := float(r[4])
			var z := float(r[5])
			var file := tile_file(x, z)
			if int(r[7]) == 1:
				if not _poles.has(file):
					_poles[file] = []
				(_poles[file] as Array).append([x, z, float(r[6])])
			_heads.append([Transform3D(Basis(Vector3.UP, float(r[6])), Vector3(x, 0, z)), ji, int(r[2]), file, KIT_LAMPS])
		if int(j[2]) == 2:
			_enghelab_heads(ji)

## Enghelab Square (Places._square): four corner poles, each head with three lamps toward the traffic
## along Kargar (z, phase 0) and three toward Azadi Street (x, phase 1); its lamp boxes are drawn dark.
static func _enghelab_heads(ji: int) -> void:
	var c := Places.ENGHELAB
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var hp := c + Vector3(sx * (Places.ENG_ROAD.x + 1.0), 3.16, sz * (Places.ENG_ROAD.y + 1.0))
			for face in [[Vector3(0, 0, -sz), 0], [Vector3(-sx, 0, 0), 1]]:
				var n: Vector3 = face[0]
				# head frame: local -z along the lamps' facing, the lamps 0.255 m out from the head's centre
				var lamps := [Vector3(0, 1.0, -0.255), Vector3(0, 0.62, -0.255), Vector3(0, 0.24, -0.255)]
				_heads.append([Transform3D(Basis.looking_at(n, Vector3.UP), hp), ji, int(face[1]), "", lamps])

static func tile_file(x: float, z: float) -> String:
	return "t_%d_%d.json" % [floori(x / TILE), floori(z / TILE)]

## 0 green, 1 amber, 2 red (all red included) for one direction of junction ji.
static func state(ji: int, phase: int) -> int:
	var t := fposmod(clock + offsets[ji] - float(phase) * HALF, CYCLE)
	if t < GREEN:
		return 0
	return 1 if t < GREEN + AMBER else 2

## Phase 10aq: stop lines for cars that drive by hand (the player, a mission's lead car). Built once per
## junction from the route graph: [stop point (x, z), approach direction (x, z), phase] for each row.
static var _lines := {}

static func _stop_lines(ji: int, astar: AStar3D) -> Array:
	if _lines.has(ji):
		return _lines[ji]
	var out := []
	for r: Array in rows[ji]:
		var a := int(r[0])
		var b := int(r[1])
		if not (astar.has_point(a) and astar.has_point(b)):
			continue
		var pa := astar.get_point_position(a)
		var pb := astar.get_point_position(b)
		var dir := Vector2(pb.x - pa.x, pb.z - pa.z)
		if dir.length() < 0.5:
			continue
		dir = dir.normalized()
		out.append([Vector2(pb.x, pb.z) - dir * float(r[3]), dir, int(r[2])])
	_lines[ji] = out
	return out

## Phase 10aq: the junction with lights within `r` m of p, or -1.
static func junction_near(p: Vector3, r := 45.0) -> int:
	var q := Vector2(p.x, p.z)
	var best := -1
	var bd := r * r
	for i in centers.size():
		var d2 := centers[i].distance_squared_to(q)
		if d2 < bd:
			bd = d2
			best = i
	return best

## Phase 10aq: true when the move from a to b (one frame of a car) crossed a stop line on red, driving
## along that line's approach (within 45 degrees) and within 7 m of its lane centre. Amber is not red.
static func crossed_red(a: Vector3, b: Vector3, astar: AStar3D) -> bool:
	if centers.is_empty() or astar == null:
		return false
	var ji := junction_near(b)
	if ji < 0:
		return false
	var mv := Vector2(b.x - a.x, b.z - a.z)
	if mv.length() < 0.01:
		return false
	var md := mv.normalized()
	for l: Array in _stop_lines(ji, astar):
		var sp: Vector2 = l[0]
		var dir: Vector2 = l[1]
		if md.dot(dir) < 0.7:
			continue
		var da := (Vector2(a.x, a.z) - sp).dot(dir)
		var db := (Vector2(b.x, b.z) - sp).dot(dir)
		if da < 0.0 and db >= 0.0 and absf((Vector2(b.x, b.z) - sp).cross(dir)) < 7.0 and state(ji, int(l[2])) == 2:
			return true
	return false

## Phase 10aq: true when a red (or amber) stop line lies within `ahead` m in front of p along fwd, for a
## lead car that keeps to the lights.
static func stop_ahead(p: Vector3, fwd: Vector3, ahead: float, astar: AStar3D) -> bool:
	if centers.is_empty() or astar == null:
		return false
	var ji := junction_near(p, 60.0)
	if ji < 0:
		return false
	var f := Vector2(fwd.x, fwd.z).normalized()
	var q := Vector2(p.x, p.z)
	for l: Array in _stop_lines(ji, astar):
		var dir: Vector2 = l[1]
		if f.dot(dir) < 0.7:
			continue
		var sp: Vector2 = l[0]
		var d := (sp - q).dot(dir)
		if d > 0.5 and d < ahead and absf((q - sp).cross(dir)) < 7.0 and state(ji, int(l[2])) != 0:
			return true
	return false

## Parse thread (Streamer._parse): the tile's kit props plus the new signal poles standing in it.
static func add_poles(tile_path: String, kit: Dictionary) -> Dictionary:
	var file := tile_path.get_file()
	if not _poles.has(file):
		return kit
	var list: Array = (kit.get("tlight", []) as Array).duplicate()
	list.append_array(_poles[file])
	kit["tlight"] = list
	return kit

## The stop lines along a car's route (ids are its graph points, in order): Car.light_stops holds
## [distance along the route of the stop line, junction, phase] triples, Car.light_cum each point's distance.
static func plan(c: Car, ids: PackedInt64Array) -> void:
	c.light_stops = PackedFloat32Array()
	c.light_cum = PackedFloat32Array()
	c.light_i = 0
	c.light_go = false
	c.light_n = c.path.size()
	if approaches.is_empty() or ids.size() != c.path.size():
		return
	var s := 0.0
	c.light_cum.resize(ids.size())
	c.light_cum[0] = 0.0
	for k in range(1, ids.size()):
		s += c.path[k - 1].distance_to(c.path[k])
		c.light_cum[k] = s
		var key := int(ids[k - 1]) * 65536 + int(ids[k])
		if approaches.has(key):
			var v: Vector3 = approaches[key]
			c.light_stops.append_array(PackedFloat32Array([s - v.z, v.x, v.y]))

static func material() -> ShaderMaterial:
	if _mat == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
uniform float clock = 0.0;
uniform float half_t = 16.0;
uniform float green_t = 12.0;
uniform float amber_t = 3.0;
varying float lit;
varying vec3 col;
void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float t = mod(clock + c.r - c.g * half_t, half_t * 2.0);
	float k = c.b;
	lit = 0.0;
	if (k < 0.5) { col = vec3(1.0, 0.10, 0.06); lit = step(green_t + amber_t, t); }
	else if (k < 1.5) { col = vec3(1.0, 0.62, 0.04); lit = step(green_t, t) * (1.0 - step(green_t + amber_t, t)); }
	else { col = vec3(0.12, 1.0, 0.38); lit = 1.0 - step(green_t, t); }
}
void fragment() {
	if (length(UV - vec2(0.5)) > 0.5) { discard; }
	ALBEDO = mix(col * 0.10 + vec3(0.03), col, lit);
}
"""
		_mat = ShaderMaterial.new()
		_mat.shader = sh
		_mat.set_shader_parameter("half_t", HALF)
		_mat.set_shader_parameter("green_t", GREEN)
		_mat.set_shader_parameter("amber_t", AMBER)
	return _mat

func _ready() -> void:
	load_data()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(0.24, 0.24)
	mm.mesh = q
	mm.instance_count = 0
	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "SignalLamps"
	_mmi.multimesh = mm
	_mmi.material_override = material()
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mmi)

func _process(delta: float) -> void:
	clock = fposmod(clock + delta, CYCLE * 1000.0)
	_mat.set_shader_parameter("clock", clock)
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	var f := Car.focus
	var tiles := streamer.built_total + streamer.freed_total if streamer else 0
	var sc := streamer.range_scale if streamer else 1.0
	if f.distance_to(_last_focus) < REBUILD_MOVE and tiles == _last_tiles and sc == _last_scale:
		return
	rebuild(f)
	_last_tiles = tiles
	_last_scale = sc

## The lamps of every head within LAMP_R of p whose tile is streamed in (Enghelab's always).
func rebuild(p: Vector3) -> void:
	_last_focus = p
	var t0 := Time.get_ticks_usec()
	var buf := PackedFloat32Array()
	var n := 0
	# the poles' kit cells are drawn to StreetKit.RANGE x the graphics level's range scale (cell size slack)
	var rr := LAMP_R * (streamer.range_scale if streamer else 1.0)
	var r2 := rr * rr
	for h: Array in _heads:
		var xf: Transform3D = h[0]
		if Vector2(xf.origin.x - p.x, xf.origin.z - p.z).length_squared() > r2:
			continue
		var file: String = h[3]
		if file != "" and streamer and not (streamer.tiles.has(file) and streamer.tiles[file].get("state", "") == "ready"):
			continue
		var lamps: Array = h[4]
		# the quad faces its local +z: turned to the head's facing (local -z of the frame)
		var b := xf.basis * Basis(Vector3.UP, PI)
		for k in 3:
			var o: Vector3 = xf * (lamps[k] as Vector3)
			buf.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
				offsets[int(h[1])], float(h[2]), float(k), 0.0]))
			n += 1
	var mm := _mmi.multimesh
	mm.instance_count = n
	if n > 0:
		mm.buffer = buf
	lamps_shown = n
	rebuild_us = Time.get_ticks_usec() - t0
