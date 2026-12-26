class_name Streamer
extends Node3D
## v9.3 gate 3: the real Tehran around the square, streamed tile by tile from assets/map
## (made offline by tools/build_map.py from the OpenStreetMap roads, scale 1:5).
## v9.5 A1: a tile within LOAD_M of the focus (or of the point the player reaches in LOOK_AHEAD_S at the
## current velocity) is queued, nearest to that look-ahead point first. The tile JSON is parsed on the
## WorkerThreadPool (with the junction grid for the road paint); the rest is built in small steps on the
## main thread, as many as fit in BUDGET_MS each frame: roads point by point, then sidewalk, asphalt and
## each 80 m paint cell committed as separate steps, one 80 m furniture cell a step, one 160 m building
## cell a step, then the collision boxes in chunks. A tile beyond FREE_M of both points is freed.

const DIR := "res://assets/map/"
const LOAD_M := 900.0
const FREE_M := 1200.0
const BUDGET_MS := 2.5
const LOOK_AHEAD_S := 3.0
const SHAPES_PER_STEP := 32
const POINTS_PER_STEP := 4
const ROAD_SLICE_US := 700   # v9.5 A: a roads step stops after the point that passes this
## B3: a long segment was painted in one go (edge lines, kerb, joob and dashes every 4 m), up to 8.9 ms
## in one step. Segments are now cut into pieces of at most ROAD_PIECE_M (a multiple of the 4 m edge and
## kerb pieces and of the 8 m dash period, so the paint pattern is unchanged); the inserted points get no
## round cap, and each piece is one point of the time-sliced roads step.
const ROAD_PIECE_M := 16.0
const BLOCK_CELL := 160.0
const BLOCK_RANGE := 480.0
const FURN_CELL := 80.0
## Phase 10u (living city, density by place): shop fronts and the squares are busy, side streets quiet.
## A 40 m cell that holds a shops row or a corner building counts as a shop cell (filled as buildings
## are built, main thread). busy_at() is 1.0 within one cell of a shop cell or near a square, else QUIET.
const BUSY_CELL := 40.0
const QUIET := 0.45
const BUSY_SPOTS := [[Vector3(0, 0, 0), 260.0], [Vector3(1601.7, 0, -45), 120.0], [Vector3(1710, 0, -180), 90.0]]
var shop_cells := {}

## Phase 10y (roadmap 2-1, visible levels): how far streamed things are drawn, by graphics level
## (low 0.7, medium 0.85, high 1.0). Every drawn piece of a tile with a range over FAR_FROM metres
## keeps its built range in meta "vr" and is drawn to vr x range_scale; set_range_scale re-applies
## it to the loaded tiles. Near props (under FAR_FROM) are left alone. On the high level (scale 1) a
## finished tile is not walked at all (the walk costs about 2.5 ms a tile on the CI CPU).
const FAR_FROM := 150.0
var range_scale := 1.0
var scaled_nodes := 0   # smoke test
var range_walk_ms := 0.0  # slowest walk of one finished tile (smoke)

func set_range_scale(k: float) -> void:
	if is_equal_approx(k, range_scale):
		return
	range_scale = k
	for f in tiles:
		if tiles[f]["state"] == "ready" and tiles[f].has("node"):
			_scale_ranges(tiles[f]["node"] as Node3D)

func _scale_ranges(n: Node) -> void:
	if n == null:
		return
	for c in n.get_children():
		if c is GeometryInstance3D:
			var g := c as GeometryInstance3D
			if not g.has_meta("vr") and g.visibility_range_end > FAR_FROM:
				g.set_meta("vr", g.visibility_range_end)
			if g.has_meta("vr"):
				g.visibility_range_end = float(g.get_meta("vr")) * range_scale
				scaled_nodes += 1
		if c.get_child_count() > 0:
			_scale_ranges(c)

func busy_at(p: Vector3) -> float:
	for b in BUSY_SPOTS:
		var q: Vector3 = b[0]
		if Vector2(p.x - q.x, p.z - q.z).length() < float(b[1]):
			return 1.0
	var c := Vector2i(floori(p.x / BUSY_CELL), floori(p.z / BUSY_CELL))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			if shop_cells.has(c + Vector2i(dx, dz)):
				return 1.0
	return QUIET
const PAINT_CELL := 80.0
const PAINT_RANGE := 260.0
const JGRID := 32.0                                    # junction grid cell (worker thread)
const ROAD_Y := [0.030, 0.028, 0.026, 0.024, 0.022]   # motorway, trunk, primary, secondary, link
const WALK_EXTRA := 7.0                                # sidewalk strip beyond the asphalt (both sides)
const PAINT_WHITE := Color(0.90, 0.90, 0.86)
const PAINT_GREY := Color(0.62, 0.62, 0.60)
const KERB_YELLOW := Color(0.92, 0.74, 0.12)
const KERB_BLACK := Color(0.08, 0.08, 0.08)
const JOOB_WATER := Color(0.10, 0.15, 0.18)
const JOOB_EDGE := Color(0.58, 0.57, 0.54)
const KERB_Y := 0.034
## v9.3 part C: the minimap is an orthographic render of the scene from above. The map look comes from
## twins of the ground meshes (same mesh, flat colour) on this render layer, which the game cameras skip.
const MAP_LAYER := 1 << 19
const MAP_ROAD := Color(0.64, 0.65, 0.68)
const MAP_WALK := Color(0.30, 0.31, 0.33)
const MAP_BLOCK := Color(0.19, 0.20, 0.22)
const MAP_GRASS := Color(0.24, 0.42, 0.26)
const MAP_BG := Color(0.11, 0.12, 0.13)
const BAKE_PX := 512   # per 640 m tile (1.25 m a pixel); the limit is 1024
const STAGES := ["parse", "roads", "walk", "asphalt", "paint", "names", "furn_plan", "furn_cell", "block_plan", "block_cell", "shapes"]

var index: Dictionary = {}
var focus := Vector3.ZERO
var velocity := Vector3.ZERO   # of the focus, smoothed (look-ahead)
var _last_focus := Vector3.ZERO
var tiles := {}            # file -> {"node": Node3D, "state": "building"|"ready"}
var _queue: Array = []     # files waiting, nearest to the look-ahead point first
var _job: Dictionary = {}  # tile being built
var _check_t := 0.0
var built_total := 0       # tiles built so far (smoke test)
var freed_total := 0       # Phase 10ah: tiles freed so far (walkers re-gather their lines)
var slowest_step_ms := 0.0 # slowest single build step, loading screen included
var slowest_stage := -1    # index into STAGES
var frame_step_ms := 0.0   # slowest single step inside the per-frame budget (gameplay)
var frame_step_stage := -1
var max_frame_build_ms := 0.0  # most build time spent in one frame (gameplay)
var _step_avg_us := 300.0  # running mean of one step's cost (budget planning)
var furniture_total := 0   # trees and lamps placed on streamed streets (v9.4)
var joub_total := 0        # Phase 10m: joub_chenar pieces placed (smoke test)
var kiosk_total := 0       # Phase 10m: news kiosks placed
var booth_total := 0       # Phase 10m: phone booths placed
var parked_total := 0      # parked cars on streamed main streets (v9.5)
## Phase 10h (owner: the cars parked along the streets cannot be got into): every street-parked
## instance as a slot {mi, i, mdl, xf, col, shape}; main swaps a real Car in for the one by the player.
var parked_slots: Array = []
var baked := {}            # file -> {"tex": ImageTexture, "rect": Rect2} (kept after the tile is freed)
var _bake_q: Array = []
var _bake_vp: SubViewport
var _bake_cam: Camera3D
var _bake_wait := 0
var _bake_file := ""
var bake_count := 0
var road_names: Array = [] # [name, a: Vector2, b: Vector2, half width, file] for loaded tiles (area banner)

## v9.5 gate B: [centre: Vector2, half size: Vector2, yaw] round each model of ModelsV2; no procedural
## building whose box reaches into one is built (the 20 m margin is in the half size).
static var clear_zones: Array = []
## v9.5 gate B: other work in the same build budget (ModelsV2.step: 0 waiting, 1 worked, 2 done).
var extra_steps: Array = []

## E4 (graphics stage): road detail in the road paint mesh of each cell (same surface, same material, no
## new draw): worn lane marks (each dash or edge piece faded toward the asphalt by up to WEAR_MAX), dark
## asphalt patches and round manhole covers on some road pieces. Placement is a hash of the position, so a
## tile always looks the same; nothing on a crossing or on another road's asphalt. Same at every level.
const WEAR_MAX := 0.45
const ASPHALT_TONE := Color(0.24, 0.24, 0.25)
const PATCH_COL := Color(0.15, 0.15, 0.16)
const MANHOLE_COL := Color(0.21, 0.20, 0.19)
const PATCH_P := 0.18
const MANHOLE_P := 0.10
static var decals_built := 0   # smoke

static func hash01(p: Vector3, salt: int) -> float:
	return fposmod(sin(p.x * 12.9898 + p.z * 78.233 + salt * 37.719) * 43758.5453, 1.0)

static func worn(col: Color, p: Vector3) -> Color:
	return col.lerp(ASPHALT_TONE, hash01(p, 1) * WEAR_MAX)

## [kind, centre offset along the piece 0..1, side offset in half-widths -1..1, length, half-width] or [].
static func decal_plan(mid: Vector3) -> Array:
	if hash01(mid, 2) < PATCH_P:
		return ["patch", 0.2 + hash01(mid, 3) * 0.6, (hash01(mid, 5) - 0.5) * 1.2, 1.5 + hash01(mid, 6) * 2.0, 0.5 + hash01(mid, 7) * 0.4]
	if hash01(mid, 4) < MANHOLE_P:
		return ["manhole", 0.2 + hash01(mid, 3) * 0.6, 0.5 if hash01(mid, 5) < 0.5 else -0.5, 0.0, 0.33]
	return []

func _road_decal(j: Dictionary, a: Vector3, d: Vector3, side: Vector3, L: float, hw: float, y: float, ri: int) -> void:
	var mid := a + d * (L * 0.5)
	var plan := decal_plan(mid)
	if plan.is_empty():
		return
	var c: Vector3 = a + d * (L * float(plan[1])) + side * (hw * float(plan[2]))
	if _crossing(j, c, ri, d) or _on_other_asphalt(j, c, ri):
		return
	var yy := y + 0.002   # under the dashes (y + 0.004), over the asphalt
	if plan[0] == "patch":
		var hl := minf(float(plan[3]) * 0.5, L * 0.45)
		_paint_quad(j, c - d * hl, c + d * hl, float(plan[4]), yy, PATCH_COL.lerp(ASPHALT_TONE, hash01(c, 8) * 0.3))
	else:
		var st := _paint_st(j, c)
		var r := float(plan[4])
		var up := Vector3(0, yy, 0)
		for k in 8:
			var a0 := TAU * k / 8.0
			var a1 := TAU * (k + 1) / 8.0
			MeshKit.tri(st, c + up, c + up + Vector3(cos(a0), 0, sin(a0)) * r, c + up + Vector3(cos(a1), 0, sin(a1)) * r, Vector3.UP, MANHOLE_COL)
	j["n_paint"] += 1
	decals_built += 1

static var _road_mat: Material
static var _walk_mat: Material
static var _paint_mat: Material

## 10bx: wet asphalt and sidewalk while it rains (DayNight._weather), like the kit's 01b asphalt_wet:
## darker and glossy so the lamps reflect. Two shared materials: no per-tile work.
static var wet_now := 0.0
static func set_wet(r: float) -> void:
	if _road_mat == null or absf(r - wet_now) < 0.01 and not (r == 0.0 and wet_now > 0.0):
		return
	wet_now = r
	(_road_mat as ShaderMaterial).set_shader_parameter("wet", r)
	(_walk_mat as ShaderMaterial).set_shader_parameter("wet", r * 0.6)

func _ready() -> void:
	name = "Streamer"
	var f := FileAccess.open(DIR + "index.json", FileAccess.READ)
	index = JSON.parse_string(f.get_as_text())
	if _road_mat == null:
		_road_mat = MeshKit.ground_mat("muse_asphalt", 7.0, 0.9)
		_walk_mat = MeshKit.ground_mat("muse_sidewalk", 2.4, 0.85)
		_paint_mat = MeshKit.material(0.7)
	_init_fx()
	_edge_walls()

func box() -> Rect2:
	var b: Array = index["box"]
	return Rect2(b[0], b[2], b[1] - b[0], b[3] - b[2])

static func _rect_dist(r: Array, p: Vector3) -> float:
	var dx := maxf(maxf(r[0] - p.x, 0.0), p.x - r[2])
	var dz := maxf(maxf(r[1] - p.z, 0.0), p.z - r[3])
	return sqrt(dx * dx + dz * dz)

func ahead() -> Vector3:
	return focus + velocity * LOOK_AHEAD_S

func _process_timed(delta: float) -> void:
	if delta > 0.0:
		var v := (focus - _last_focus) / delta
		if (focus - _last_focus).length() > 200.0:   # a teleport, not a drive
			v = Vector3.ZERO
			velocity = Vector3.ZERO
		velocity = velocity.lerp(Vector3(v.x, 0, v.z), 0.2)
	_last_focus = focus
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.3
		_update_sets()
	var t0 := Time.get_ticks_usec()
	var budget := int(BUDGET_MS * 1000.0)
	# a step is started only when the usual step still fits in what is left of the budget
	var first := true
	while first or Time.get_ticks_usec() - t0 + int(_step_avg_us) < budget:
		first = false
		if not extra_steps.is_empty():
			var es0 := Time.get_ticks_usec()
			var r: int = (extra_steps[0] as Callable).call()
			if r == 2:
				extra_steps.pop_front()
			var ems := (Time.get_ticks_usec() - es0) / 1000.0
			if ems > frame_step_ms:
				frame_step_ms = ems
				frame_step_stage = -2
			# v9.5 A: no further step once the remaining budget is smaller than the one just taken
			if Time.get_ticks_usec() - t0 + int(ems * 1000.0) >= budget:
				break
			if r != 0:
				continue
		if _job.is_empty():
			if _queue.is_empty():
				break
			_begin(_queue.pop_front())
		var s0 := Time.get_ticks_usec()
		var stage: int = _job["stage"]
		var moved := _step(false)
		var ms := (Time.get_ticks_usec() - s0) / 1000.0
		_step_avg_us = lerpf(_step_avg_us, ms * 1000.0, 0.1)
		if ms > frame_step_ms:
			frame_step_ms = ms
			frame_step_stage = stage
		if not moved:
			break   # waiting for the worker thread
	var used := (Time.get_ticks_usec() - t0) / 1000.0
	if used > max_frame_build_ms:
		max_frame_build_ms = used
	_bake_step()

func _update_sets() -> void:
	var la := ahead()
	var want := []
	for t in index["tiles"]:
		var file: String = t["file"]
		var df := _rect_dist(t["rect"], focus)
		var da := _rect_dist(t["rect"], la)
		if minf(df, da) < LOAD_M and not tiles.has(file):
			want.append([da, file])
		elif df > FREE_M and da > FREE_M and tiles.has(file):
			_free(file)
	want.sort()
	_queue.clear()
	for w in want:
		if _job.is_empty() or _job["file"] != w[1]:
			_queue.append(w[1])

func _free(file: String) -> void:
	freed_total += 1
	var t: Dictionary = tiles[file]
	if not _job.is_empty() and _job["file"] == file:
		_drop_task(_job)
		_job = {}
	if is_instance_valid(t["node"]):
		t["node"].queue_free()
	tiles.erase(file)
	_queue.erase(file)
	var keep := []
	for rn in road_names:
		if rn[4] != file:
			keep.append(rn)
	road_names = keep

static func _drop_task(j: Dictionary) -> void:
	if j.has("task"):
		WorkerThreadPool.wait_for_task_completion(j["task"])
		j.erase("task")

## Build everything within LOAD_M of p at once (loading screen and tests).
func stream_now(p: Vector3) -> void:
	focus = p
	_last_focus = p
	velocity = Vector3.ZERO
	_update_sets()
	while not _queue.is_empty() or not _job.is_empty():
		if _job.is_empty():
			_begin(_queue.pop_front())
		while not _job.is_empty():
			_step(true)

func ready_count() -> int:
	var n := 0
	for k in tiles:
		if tiles[k]["state"] == "ready":
			n += 1
	return n

## Building boxes in a loaded tile (smoke test).
func block_count(file: String) -> int:
	var n := 0
	var bl := (tiles[file]["node"] as Node3D).get_node_or_null("Blocks")
	if bl:
		for c in bl.get_children():
			if c is MultiMeshInstance3D and c.layers != MAP_LAYER:
				n += (c as MultiMeshInstance3D).multimesh.instance_count
	return n

# ---------------------------------------------------------------- one tile, in small steps

func _begin(file: String) -> void:
	var node := Node3D.new()
	node.name = "Tile_" + file.get_basename()
	add_child(node)
	tiles[file] = {"node": node, "state": "building"}
	_job = {"file": file, "node": node, "stage": 0, "data": {}, "shape_i": 0}

## One build step. Returns false only while the tile is still being parsed on the worker thread.
func _step(sync: bool) -> bool:
	var t0 := Time.get_ticks_usec()
	var j := _job
	var stage0: int = j["stage"]
	match stage0:
		0:
			if sync:
				_drop_task(j)
				if not j.has("out"):
					j["out"] = [null]
					Streamer._parse(DIR + j["file"], j["out"])
			elif not j.has("out"):
				j["out"] = [null]
				j["task"] = WorkerThreadPool.add_task(Streamer._parse.bind(DIR + j["file"], j["out"]), false, "tile parse")
				return false
			elif j.has("task"):
				if not WorkerThreadPool.is_task_completed(j["task"]):
					return false
				_drop_task(j)
			var res: Dictionary = j["out"][0]
			j["data"] = res["data"]
			j["marks"] = res["marks"]
			j["segs"] = res["segs"]
			j["grid"] = res["grid"]
			j["walk_lines"] = res["walk_lines"]
			j["kit"] = res.get("kit", {})
			j["kit_cells"] = res.get("kit_cells", {})
			j["stage"] = 1
		1:
			if _roads(j):
				j["stage"] = 2
		2:
			_commit_walk(j)
			j["stage"] = 3
		3:
			_commit_asphalt(j)
			j["stage"] = 4
		4:
			if _commit_paint(j):
				j["stage"] = 5
		5:
			_names(j)
			j["stage"] = 6
		6:
			if _furniture_plan(j):
				j["stage"] = 7
		7:
			if _furniture_cell(j):
				j["stage"] = 8
		8:
			_blocks_plan(j)
			j["stage"] = 9
		9:
			if _blocks_cell(j):
				j["stage"] = 10
		10:
			if _shapes(j):
				tiles[j["file"]]["state"] = "ready"
				built_total += 1
				if not is_equal_approx(range_scale, 1.0):   # Phase 10y: nothing to do on the high level
					var t_r := Time.get_ticks_usec()
					_scale_ranges(j["node"] as Node3D)
					range_walk_ms = maxf(range_walk_ms, (Time.get_ticks_usec() - t_r) / 1000.0)
				if not baked.has(j["file"]) and not _bake_q.has(j["file"]):
					_bake_q.append(j["file"])
				_job = {}
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	if ms > slowest_step_ms:
		slowest_step_ms = ms
		slowest_stage = stage0
	return true

## Worker thread: read and parse the tile, then build the junction grid (every road segment in 32 m
## cells) and find the road ends that enter another road's asphalt (stop line and zebra there).
## No scene access here.
static func _parse(path: String, out: Array) -> void:
	var kit := TrafficLights.add_poles(path, StreetKit.read_tile(path))   # task 11: + the signal poles
	var f := FileAccess.open(path, FileAccess.READ)
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	var segs := PackedFloat32Array()   # ax, az, bx, bz, half width, road index
	var grid := {}
	var roads: Array = data["roads"]
	for ri in roads.size():
		var r: Array = roads[ri]
		var hw := float(r[1]) * 0.5
		var pts: Array = r[2]
		for i in range(1, pts.size() / 2):
			var si := segs.size() / 6
			segs.append_array(PackedFloat32Array([pts[i * 2 - 2], pts[i * 2 - 1], pts[i * 2], pts[i * 2 + 1], hw, ri]))
			var x0 := floori((minf(pts[i * 2 - 2], pts[i * 2]) - hw) / JGRID)
			var x1 := floori((maxf(pts[i * 2 - 2], pts[i * 2]) + hw) / JGRID)
			var z0 := floori((minf(pts[i * 2 - 1], pts[i * 2 + 1]) - hw) / JGRID)
			var z1 := floori((maxf(pts[i * 2 - 1], pts[i * 2 + 1]) + hw) / JGRID)
			for gx in range(x0, x1 + 1):
				for gz in range(z0, z1 + 1):
					var k := Vector2i(gx, gz)
					if not grid.has(k):
						grid[k] = PackedInt32Array()
					var arr: PackedInt32Array = grid[k]
					arr.append(si)
					grid[k] = arr
	var marks := {}   # "ri:0" or "ri:1" -> [end point, inward direction, distance to the other asphalt's edge]
	for ri in roads.size():
		var r: Array = roads[ri]
		var pts: Array = r[2]
		var n := pts.size() / 2
		if n < 2 or float(r[1]) < 6.0:
			continue
		for e in [0, 1]:
			var i0 := 0 if e == 0 else n - 1
			var i1 := 1 if e == 0 else n - 2
			var p := Vector2(pts[i0 * 2], pts[i0 * 2 + 1])
			var q := Vector2(pts[i1 * 2], pts[i1 * 2 + 1])
			var L := p.distance_to(q)
			if L < 4.0:
				continue
			var d := (q - p) / L
			if not _inside_cross(segs, grid, p, ri, d):
				continue
			var s := 1.0
			while s < minf(L - 2.0, 30.0) and _inside_cross(segs, grid, p + d * s, ri, d):
				s += 1.0
			if s < L - 6.0:
				marks["%d:%d" % [ri, e]] = [p, d, s]
	out[0] = {"data": data, "segs": segs, "grid": grid, "marks": marks, "walk_lines": _walk_lines(data),
		"kit": kit, "kit_cells": StreetKit.bake_cells(kit, clear_zones)}   # 10bw: the owner's street kit

## True when q lies on the asphalt of a road other than `ri` that crosses direction d (more than 30
## degrees off; a road continuing in the same line is not a junction).
static func _inside_cross(segs: PackedFloat32Array, grid: Dictionary, q: Vector2, ri: int, d: Vector2) -> bool:
	var k := Vector2i(floori(q.x / JGRID), floori(q.y / JGRID))
	if not grid.has(k):
		return false
	for si in (grid[k] as PackedInt32Array):
		var o := si * 6
		if int(segs[o + 5]) == ri:
			continue
		var a := Vector2(segs[o], segs[o + 1])
		var ab := Vector2(segs[o + 2], segs[o + 3]) - a
		var L2 := ab.length_squared()
		if L2 < 0.01:
			continue
		var t := clampf((q - a).dot(ab) / L2, 0.0, 1.0)
		if q.distance_to(a + ab * t) < segs[o + 4] - 0.3 and absf(ab.normalized().dot(d)) < 0.87:
			return true
	return false

## True when p lies on the asphalt of another road, crossing or running alongside. A road that only
## continues this one end to end does not count: p must project inside that segment, not past its ends.
func _on_other_asphalt(j: Dictionary, p: Vector3, ri: int) -> bool:
	var grid: Dictionary = j["grid"]
	var q := Vector2(p.x, p.z)
	var k := Vector2i(floori(q.x / JGRID), floori(q.y / JGRID))
	if not grid.has(k):
		return false
	var segs: PackedFloat32Array = j["segs"]
	for si in (grid[k] as PackedInt32Array):
		var o := si * 6
		if int(segs[o + 5]) == ri:
			continue
		var a := Vector2(segs[o], segs[o + 1])
		var ab := Vector2(segs[o + 2], segs[o + 3]) - a
		var L2 := ab.length_squared()
		if L2 < 0.01:
			continue
		var t := (q - a).dot(ab) / L2
		if t <= 0.0 or t >= 1.0:
			continue
		if q.distance_to(a + ab * t) < segs[o + 4] - 0.1:
			return true
	return false

func _paint_st(j: Dictionary, p: Vector3) -> SurfaceTool:
	var key := Vector2i(floori(p.x / PAINT_CELL), floori(p.z / PAINT_CELL))
	var cells: Dictionary = j["paint"]
	if not cells.has(key):
		var t := SurfaceTool.new()
		t.begin(Mesh.PRIMITIVE_TRIANGLES)
		cells[key] = t
	return cells[key]

func _paint_quad(j: Dictionary, a: Vector3, b: Vector3, hw: float, y: float, col: Color) -> void:
	var d := b - a
	if d.length_squared() < 0.0001:
		return
	var s := Vector3(-d.z, 0, d.x).normalized() * hw
	var up := Vector3(0, y, 0)
	MeshKit.quad(_paint_st(j, (a + b) * 0.5), a - s + up, b - s + up, b + s + up, a + s + up, Vector3.UP, col)

func _crossing(j: Dictionary, p: Vector3, ri: int, d: Vector3) -> bool:
	return _inside_cross(j["segs"], j["grid"], Vector2(p.x, p.z), ri, Vector2(d.x, d.z))

## Asphalt strips with a sidewalk strip under them and round caps at every bend (no gaps at corners),
## POINTS_PER_STEP road points a step. Paint (v9.5 A3): centre dashes 3 m on, 5 m off on roads 9 m and
## wider, thin grey edge lines on roads 6 m and wider, none of it on a crossing road's asphalt; a stop line
## and a zebra where a road enters another road's asphalt. Returns true when every point is done.
func _roads(j: Dictionary) -> bool:
	var roads: Array = j["data"]["roads"]
	if roads.is_empty():
		return true
	if not j.has("road_i"):
		j["road_i"] = 0
		j["pt_i"] = 0
		j["dash"] = 2.0
		j["paint"] = {}
		j["n_paint"] = 0
		for k in ["road_st", "walk_st"]:
			var t := SurfaceTool.new()
			t.begin(Mesh.PRIMITIVE_TRIANGLES)
			j[k] = t
	var road: SurfaceTool = j["road_st"]
	var walk: SurfaceTool = j["walk_st"]
	var budget := POINTS_PER_STEP
	# v9.5 A: also time-sliced, so a run of long, painted segments does not blow the frame budget
	var rt0 := Time.get_ticks_usec()
	while budget > 0 and j["road_i"] < roads.size() and (budget == POINTS_PER_STEP or Time.get_ticks_usec() - rt0 < ROAD_SLICE_US):
		var ri: int = j["road_i"]
		var r: Array = roads[ri]
		var cls: int = int(r[0])
		var hw: float = float(r[1]) * 0.5
		if int(j.get("piece_ri", -1)) != ri:
			_road_pieces(j, r[2])
			j["piece_ri"] = ri
		var pts: PackedFloat32Array = j["piece_pts"]
		var inserted: PackedByteArray = j["piece_ins"]
		var y: float = ROAD_Y[cls]
		var n := pts.size() / 2
		var i: int = j["pt_i"]
		if i >= n:
			j["road_i"] = ri + 1
			j["pt_i"] = 0
			j["dash"] = 2.0
			continue
		budget -= 1
		j["pt_i"] = i + 1
		var p := Vector3(pts[i * 2], 0, pts[i * 2 + 1])
		if inserted[i] == 0:
			_cap(road, p, hw, y)
			_cap(walk, p, hw + WALK_EXTRA * 0.5, 0.012)
		if i == 0:
			_junction_paint(j, "%d:0" % ri, hw, y)
			continue
		if i == n - 1:
			_junction_paint(j, "%d:1" % ri, hw, y)
		var a := Vector3(pts[i * 2 - 2], 0, pts[i * 2 - 1])
		_strip(road, a, p, hw, y)
		_strip(walk, a, p, hw + WALK_EXTRA * 0.5, 0.012)
		var dv := p - a
		var L := dv.length()
		if L < 1.0 or hw < 3.0:
			continue
		var d := dv / L
		var side := Vector3(-d.z, 0, d.x)
		var py := y + 0.004
		_road_decal(j, a, d, side, L, hw, y, ri)   # E4
		# edge lines in 4 m pieces
		var k := 0.0
		while k < L:
			var k1 := minf(k + 4.0, L)
			var m := a + d * ((k + k1) * 0.5)
			if not _crossing(j, m, ri, d):
				for sg in [-1.0, 1.0]:
					var o: Vector3 = side * (hw - 0.35) * sg
					# v9.5 A: no edge line on any other road's asphalt, a parallel carriageway included
					# (OSM draws a dual carriageway as two ways side by side; their edge lines fell mid-road)
					if _on_other_asphalt(j, a + d * k + o, ri) or _on_other_asphalt(j, m + o, ri) \
							or _on_other_asphalt(j, a + d * k1 + o, ri):
						continue
					_paint_quad(j, a + d * k + o, a + d * k1 + o, 0.06, py, worn(PAINT_GREY, m + o))   # E4: worn
					j["n_paint"] += 1
			k = k1
		# Phase 9d (Tehran street identity): on primary and secondary streets a yellow-and-black kerb
		# along the asphalt edge and a joob (open concrete water channel) between the kerb and the
		# plane trees, in 4 m pieces, skipped at crossings and on any other road's asphalt.
		if cls == 2 or cls == 3:
			var kk := 0.0
			while kk < L:
				var kk1 := minf(kk + 4.0, L)
				var mm := a + d * ((kk + kk1) * 0.5)
				if not _crossing(j, mm, ri, d):
					for sg in [-1.0, 1.0]:
						var ko: Vector3 = side * (hw + 0.12) * sg
						var jo: Vector3 = side * (hw + 0.85) * sg
						if _on_other_asphalt(j, mm + jo, ri) or _on_other_asphalt(j, mm + ko, ri):
							continue
						var kh := minf(kk + 2.0, kk1)
						var yellow := int(floor((j.get("kerb_run", 0.0) + kk) / 2.0)) % 2 == 0
						_paint_quad(j, a + d * kk + ko, a + d * kh + ko, 0.12, KERB_Y, KERB_YELLOW if yellow else KERB_BLACK)
						if kh < kk1:
							_paint_quad(j, a + d * kh + ko, a + d * kk1 + ko, 0.12, KERB_Y, KERB_BLACK if yellow else KERB_YELLOW)
						_paint_quad(j, a + d * kk + jo, a + d * kk1 + jo, 0.24, KERB_Y, JOOB_WATER)
						for e in [-0.30, 0.30]:
							var eo: Vector3 = side * (hw + 0.85 + e) * sg
							_paint_quad(j, a + d * kk + eo, a + d * kk1 + eo, 0.06, KERB_Y + 0.002, JOOB_EDGE)
						j["n_paint"] += 5
				kk = kk1
			j["kerb_run"] = fposmod(j.get("kerb_run", 0.0) + L, 4.0)
		# centre dashes, the 3 on / 5 off rhythm carried over the bends
		if hw >= 4.5:
			var s: float = j["dash"]
			while s < L:
				var e := minf(s + 3.0, L)
				var m := a + d * ((s + e) * 0.5)
				if e - s > 0.5 and not _crossing(j, m, ri, d):
					_paint_quad(j, a + d * s, a + d * e, 0.08, py, worn(PAINT_WHITE, m))   # E4: worn
					j["n_paint"] += 1
				s += 8.0
			j["dash"] = s - L
	return j["road_i"] >= roads.size()

## B3: the road's points with extra points every ROAD_PIECE_M along long segments (flag 1 = inserted).
func _road_pieces(j: Dictionary, pts: Array) -> void:
	var out := PackedFloat32Array()
	var ins := PackedByteArray()
	var n := pts.size() / 2
	for i in n:
		var p := Vector2(pts[i * 2], pts[i * 2 + 1])
		if i > 0:
			var a := Vector2(pts[i * 2 - 2], pts[i * 2 - 1])
			var L := a.distance_to(p)
			var k := ROAD_PIECE_M
			while k < L - 0.5:
				var q := a.lerp(p, k / L)
				out.append(q.x); out.append(q.y)
				ins.append(1)
				k += ROAD_PIECE_M
		out.append(p.x); out.append(p.y)
		ins.append(0)
	j["piece_pts"] = out
	j["piece_ins"] = ins

## Stop line across the incoming half and a zebra between it and the crossing road.
func _junction_paint(j: Dictionary, key: String, hw: float, y: float) -> void:
	var marks: Dictionary = j["marks"]
	if not marks.has(key):
		return
	var m: Array = marks[key]
	var p := Vector3(m[0].x, 0, m[0].y)
	var d := Vector3(m[1].x, 0, m[1].y)     # from the junction into this road
	var s: float = m[2]
	var side := Vector3(-d.z, 0, d.x)
	var py := y + 0.005
	# zebra: 0.5 m bars every 1 m across the road, 3 m long, from 0.8 m past the crossing asphalt
	var w := -hw + 0.6
	while w < hw - 0.6:
		var c := p + side * (w + 0.25)
		_paint_quad(j, c + d * (s + 0.8), c + d * (s + 3.8), 0.25, py, PAINT_WHITE)
		w += 1.0
	# stop line 1.2 m behind the zebra over the lane that drives towards the junction (right-hand traffic)
	# (heading into the junction is -d; its right-hand side is -side)
	var c0 := p + d * (s + 5.0)
	_paint_quad(j, c0, c0 - side * (hw * 0.95), 0.2, py, PAINT_WHITE)
	j["n_paint"] += 1
	# Phase 10aj: the zebra's two kerb ends, for street walkers crossing here
	var t: Dictionary = tiles[j["file"]]
	if not t.has("zebras"):
		t["zebras"] = []
	var zm := p + d * (s + 2.3)
	(t["zebras"] as Array).append(PackedVector3Array([zm + side * (hw + 1.2) + Vector3(0, 0.05, 0), zm - side * (hw + 1.2) + Vector3(0, 0.05, 0)]))

func _commit_walk(j: Dictionary) -> void:
	var mesh := ArrayMesh.new()
	if j.has("walk_st"):
		(j["walk_st"] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(0, _walk_mat)
	j["road_mesh"] = mesh

func _commit_asphalt(j: Dictionary) -> void:
	var mesh: ArrayMesh = j["road_mesh"]
	if not j.has("road_st"):
		return
	(j["road_st"] as SurfaceTool).commit(mesh)
	mesh.surface_set_material(1, _road_mat)
	var node: Node3D = j["node"]
	var mi := MeshInstance3D.new()
	mi.name = "Roads"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	# map twin: sidewalk dark, asphalt light, no paint
	var tw := MeshInstance3D.new()
	tw.mesh = mesh
	tw.layers = MAP_LAYER
	tw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tw.set_surface_override_material(0, flat(MAP_WALK))
	tw.set_surface_override_material(1, flat(MAP_ROAD))
	node.add_child(tw)
	j.erase("road_st")
	j.erase("walk_st")

## One 80 m paint cell a step, each drawn to PAINT_RANGE.
func _commit_paint(j: Dictionary) -> bool:
	var cells: Dictionary = j.get("paint", {})
	if cells.is_empty():
		return true
	var key = cells.keys()[0]
	var st: SurfaceTool = cells[key]
	cells.erase(key)
	var mesh := st.commit()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, _paint_mat)
		var mi := MeshInstance3D.new()
		mi.name = "Paint"
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = PAINT_RANGE
		mi.visibility_range_end_margin = 10.0
		(j["node"] as Node3D).add_child(mi)
	return cells.is_empty()

## 10bw (lag): the sidewalk lines of a tile, cut off the asphalt; runs on the tile-parse worker thread
## (was in the "names" build step on the main thread). Returns [walks, road class of each line].
static func _walk_lines(data: Dictionary) -> Array:
	var walks: Array = []
	var cls_of := PackedInt32Array()   # Phase 10u: road class of each line (2 primary, 3 secondary)
	# 10bv (owner: walkers in the middle of streets and expressways): every road of the tile in a 16 m
	# grid, so the sidewalk lines can be cut wherever they run over asphalt (junctions, a crossing
	# expressway, a wide road beside them); walkers cross only at the zebras
	var grid := {}
	for r in data["roads"]:
		var rp: Array = r[2]
		var hw: float = float(r[1]) * 0.5 + 0.4
		for i in range(0, rp.size() - 2, 2):
			var sg := [float(rp[i]), float(rp[i + 1]), float(rp[i + 2]), float(rp[i + 3]), hw]
			for gx in range(floori((minf(sg[0], sg[2]) - hw) / 16.0), floori((maxf(sg[0], sg[2]) + hw) / 16.0) + 1):
				for gz in range(floori((minf(sg[1], sg[3]) - hw) / 16.0), floori((maxf(sg[1], sg[3]) + hw) / 16.0) + 1):
					var k := Vector2i(gx, gz)
					if grid.has(k):
						(grid[k] as Array).append(sg)
					else:
						grid[k] = [sg]
	for r in data["roads"]:
		var cls: int = int(r[0])
		if cls < 2 or cls > 3:
			continue
		var off: float = float(r[1]) * 0.5 + WALK_EXTRA * 0.5 - 2.6
		var pts: Array = r[2]
		var n := pts.size() / 2
		if n < 2:
			continue
		for sgn in [-1.0, 1.0]:
			var line := PackedVector3Array()
			for i in n:
				var a := Vector3(pts[maxi(i - 1, 0) * 2], 0, pts[maxi(i - 1, 0) * 2 + 1])
				var b := Vector3(pts[mini(i + 1, n - 1) * 2], 0, pts[mini(i + 1, n - 1) * 2 + 1])
				var dv := (b - a).normalized()
				line.append(Vector3(pts[i * 2], 0.05, pts[i * 2 + 1]) + Vector3(-dv.z, 0, dv.x) * off * sgn)
			for run in _off_road_runs(line, grid):
				walks.append(run)
				cls_of.append(cls * int(sgn))   # Phase 10aj: the sign says which side the shops are on
	return [walks, cls_of]

## 10bv: a sidewalk line cut into the stretches (3 m steps, at least 6 m long) that stay off asphalt.
static func _off_road_runs(line: PackedVector3Array, grid: Dictionary) -> Array:
	var runs: Array = []
	var cur := PackedVector3Array()
	for i in line.size():
		var a := line[i]
		var steps := 1
		var b := a
		if i + 1 < line.size():
			b = line[i + 1]
			steps = maxi(1, ceili(a.distance_to(b) / 3.0))
		for k in steps:
			var p := a.lerp(b, float(k) / steps) if i + 1 < line.size() else a
			if _on_asphalt(p, grid):
				if cur.size() >= 3:
					runs.append(cur)
				cur = PackedVector3Array()
			else:
				cur.append(p)
			if i + 1 >= line.size():
				break
	if cur.size() >= 3:
		runs.append(cur)
	return runs

static func _on_asphalt(p: Vector3, grid: Dictionary) -> bool:
	var cell: Array = grid.get(Vector2i(floori(p.x / 16.0), floori(p.z / 16.0)), [])
	for sg in cell:
		var ax: float = sg[0]
		var az: float = sg[1]
		var dx: float = sg[2] - ax
		var dz: float = sg[3] - az
		var l2 := dx * dx + dz * dz
		var t := 0.0 if l2 < 0.0001 else clampf(((p.x - ax) * dx + (p.z - az) * dz) / l2, 0.0, 1.0)
		var ex := p.x - ax - t * dx
		var ez := p.z - az - t * dz
		var hw: float = sg[4]
		if ex * ex + ez * ez < hw * hw:
			return true
	return false

func _names(j: Dictionary) -> void:
	# v9.5 A5: sidewalk lines (both sides of the primary and secondary streets) for the street walkers
	# 10bw: built on the parse thread (_walk_lines); a tile built synchronously makes them here
	if not j.has("walk_lines"):
		j["walk_lines"] = Streamer._walk_lines(j["data"])
	var walks: Array = j["walk_lines"][0]
	var cls_of: PackedInt32Array = j["walk_lines"][1]
	tiles[j["file"]]["walks"] = walks
	tiles[j["file"]]["walk_cls"] = cls_of
	for r in j["data"]["roads"]:
		if r.size() > 3 and String(r[3]) != "":
			var pts: Array = r[2]
			for i in range(1, pts.size() / 2):
				road_names.append([String(r[3]), Vector2(pts[i * 2 - 2], pts[i * 2 - 1]), Vector2(pts[i * 2], pts[i * 2 + 1]), float(r[1]) * 0.5, j["file"]])

## v9.4 (owner: "the city did not really change"): plane trees and street lamps along both sides of
## every primary and secondary street of the tile, a tree every 16 m and a lamp every 48 m, on the
## sidewalk strip. Trees: full crowns to 60 m, one camera card to 220 m, trunks to 110 m, no shadows
## past the square; lamps to 150 m. v9.5: planned in one step, then built one 80 m cell a step.
static var _fx := {}
const TREE_STEP := 16.0
const LAMP_EVERY := 3
## Street furniture meshes, made once (on the loading screen: Streamer._ready).
## Phase 10i (task 5, lag after the five new cars): the street rows draw each car's whole far mesh
## per instance, so a model too heavy for them is listed here. Empty since every Iranian car is
## 15k to 23k triangles (Samand decimated in cars_v2).
const STREET_PARKED_SKIP: Array[String] = []
static func _init_fx() -> void:
	if not _fx.is_empty():
		return
	_fx["near"] = City._tree_mesh()
	_fx["far"] = City._impostor_mesh()
	_fx["trunk"] = City._trunk_mesh()
	var proto := (load("res://assets/models/street_lamp_01/street_lamp_01.gltf") as PackedScene).instantiate() as Node3D
	var parts: Array = []
	City._collect_meshes(proto, Transform3D.IDENTITY, parts)
	_fx["lamp"] = parts
	proto.free()
	_fx["bench"] = _bench_mesh()
	_fx["stop"] = _stop_mesh()
	_fx["sign"] = _sign_mesh()
	var kit_sign := StreetKit.sign_mesh()   # 10bx: the owner's kit sign when it loads
	if kit_sign:
		_fx["sign"] = kit_sign
		sign_text_y = 3.2 * StreetKit.SIGN_SCALE
		sign_text_off = 0.06
		kit_sign_on = true
	StreetKit.warm()   # 10bw: the street kit's merged meshes (loading screen)
	# Phase 10m: the Muse pack's street pieces (loaded here, on the loading screen)
	for nm in [JOUB, KIOSK, BOOTH]:
		Buildings.meshes(nm)
	var cars := {}
	for mdl in CarModels.model_names():
		if STREET_PARKED_SKIP.has(mdl):
			continue
		var built := CarModels.build(mdl, Color.WHITE)
		var far := built.find_child("BodyFar", true, false) as MeshInstance3D
		if far and far.mesh.get_surface_count() >= 2:
			var pm := far.mesh.duplicate() as ArrayMesh   # its own copy: paint from the instance data
			pm.surface_set_material(0, _parked_paint())
			cars[mdl] = pm
		built.free()
	_fx["cars"] = cars

## Phase 10m: the Muse pack's street pieces. joub_chenar (10 m of kerb, joob and one plane tree, along
## its X; asphalt at +Z, sidewalk at -Z, origin on the asphalt) runs along both sides of every primary
## and secondary street in place of the procedural trees; the news kiosk and phone booth stand, few,
## on the sidewalk in front of shops. All drawn as MultiMesh per 80 m furniture cell: lod0 to 60 m from
## the cell's middle (a cell's corner is 57 m from it, so the player's own cell is always lod0), lod1 on.
const JOUB := "joub_chenar"
const KIOSK := "news_kiosk"
const BOOTH := "phone_booth"
const JOUB_STEP := 10.0
const JOUB_ALONG := 0.9      # the model's joob centre (local z) sits on the painted joob, hw + 0.85 out
const JOUB_TREE_Z := -1.0    # the model's tree (local x 0)
const PROP_NEAR := 60.0
const JOUB_FAR := 260.0
const KIOSK_FAR := 170.0

static func joub_on() -> bool:
	return not Buildings.meshes(JOUB).is_empty()

## Phase 10ah (roadmap 2-3): planned over several steps, a slice of roads a step (FURN_SLICE_US), the
## plan kept in the job between steps (one tile's whole plan took 20 ms in one frame on the CI CPU).
const FURN_SLICE_US := 1500

func _furniture_plan(j: Dictionary) -> bool:
	var t_in := Time.get_ticks_usec()
	if not j.has("fp"):
		_init_fx()
		var rng0 := RandomNumberGenerator.new()
		rng0.seed = hash(j["file"])
		j["rgrid"] = _road_grid(j["data"]["roads"])   # Phase 10k: the building models face the street
		j["fp"] = {"rng": rng0, "cells": {}, "extra": [], "count": 0, "ri": 0, "joub": joub_on()}
		# 10bw: the street furniture stays off the kit's bus stops and traffic lights
		var keep: Array = []
		var kit: Dictionary = j.get("kit", {})
		for kk in [["bus", 4.6], ["tlight", 1.6]]:
			for it in kit.get(kk[0], []):
				keep.append([Vector2(float(it[0]), float(it[1])), float(kk[1])])
		j["kit_keep"] = keep
		return false
	var fp: Dictionary = j["fp"]
	var joub: bool = fp["joub"]
	var rng: RandomNumberGenerator = fp["rng"]
	var cells: Dictionary = fp["cells"]   # Vector2i -> [trees, lamps]
	var extra: Array = fp["extra"]
	var count_all := 0
	var rgrid: Dictionary = j["rgrid"]
	var roads: Array = j["data"]["roads"]
	var ri: int = fp["ri"] - 1
	while ri + 1 < roads.size():
		if ri + 1 > int(fp["ri"]) and Time.get_ticks_usec() - t_in > FURN_SLICE_US:
			break
		ri += 1
		var r: Array = roads[ri]
		var cls: int = int(r[0])
		if cls < 2 or cls > 3:   # primary and secondary only (motorways have no sidewalk trees)
			continue
		var hw: float = float(r[1]) * 0.5
		var off: float = hw + WALK_EXTRA * 0.5 - 1.2
		var pts: Array = r[2]
		var carry := TREE_STEP * 0.5
		var count := 0
		var stop_carry := 120.0
		var sign_carry := 200.0   # Phase 9d: blue street-name sign near the start, then every ~220 m
		var rname: String = String(r[3]) if r.size() > 3 else ""
		for i in range(1, pts.size() / 2):
			var a := Vector3(pts[i * 2 - 2], 0, pts[i * 2 - 1])
			var b := Vector3(pts[i * 2], 0, pts[i * 2 + 1])
			var L := a.distance_to(b)
			if L < 0.5:
				continue
			var d := (b - a) / L
			var side := Vector3(-d.z, 0, d.x)
			var seg_items: Array = []   # lamps, stops, signs, benches of this segment (no tree on them)
			var k := carry
			while k < L - 6.0:
				var p := a + d * k
				stop_carry += TREE_STEP
				sign_carry += TREE_STEP
				if k > 6.0:   # keep the corners clear
					count += 1
					for sgn in [-1.0, 1.0]:
						var q: Vector3 = p + side * off * sgn
						if _on_road(rgrid, q, -1, 1.0):
							continue   # Phase 10h: a dual carriageway's other half (Azadi St.): no tree on the asphalt
						if _kit_keep(j, q):
							continue   # 10bw: a kit bus stop or traffic light stands here
						var key := Vector2i(floori(q.x / FURN_CELL), floori(q.z / FURN_CELL))
						if not cells.has(key):
							cells[key] = [[], [], [], [], {}, [], []]
						var face := Basis.looking_at(-side * sgn, Vector3.UP)   # towards the road
						if count % LAMP_EVERY == 0:
							cells[key][1].append(Transform3D(face.scaled(Vector3.ONE * 1.25), q + Vector3(0, 0.15, 0)))
							extra.append([q, 0.2])
							seg_items.append(q)
						elif cls == 2 and sgn > 0.0 and stop_carry >= 260.0 and k > 14.0 and k < L - 14.0:
							# v9.5 A5: a bus stop on a main street every ~260 m, on the sidewalk
							stop_carry = 0.0
							var xf := Transform3D(face, q + side * sgn * 0.4)
							cells[key][3].append(xf)
							seg_items.append(xf.origin)
							extra.append(["box", xf * Transform3D(Basis(), Vector3(0, 1.2, 0.75)), Vector3(3.6, 2.4, 0.2)])
						elif rname != "" and sgn > 0.0 and sign_carry >= 220.0 and k > 10.0:
							sign_carry = 0.0
							cells[key][5].append([Transform3D(face, q + side * sgn * 0.6), rname])
							seg_items.append(q)
							extra.append([q + side * sgn * 0.6, 0.08])
						elif count % 5 == 2:
							# v9.5 A5: a bench in place of every fifth tree, facing the road
							var xf := Transform3D(face, q)
							cells[key][2].append(xf)
							seg_items.append(q)
							extra.append(["box", xf * Transform3D(Basis(), Vector3(0, 0.45, 0.0)), Vector3(1.8, 0.9, 0.6)])
						elif not joub:   # Phase 10m: the joub_chenar pieces bring the plane trees
							cells[key][0].append(City.tree_variant(rng, q, 0.5, 0.8))
							extra.append([q, 0.3])
						count_all += 1
					# v9.5 A5: cars parked along the kerb of the main streets (both sides, about half the slots)
					if cls == 2 and count % 3 == 1 and k > 12.0 and k < L - 12.0 and not _cars_fx().is_empty():
						for sgn in [-1.0, 1.0]:
							if rng.randf() < 0.5:
								continue
							var q: Vector3 = p + d * 6.0 + side * (hw - 1.05) * sgn
							if _crossing(j, q, -1, d) or _on_road(rgrid, q, ri, 1.2):
								continue
							var key := Vector2i(floori(q.x / FURN_CELL), floori(q.z / FURN_CELL))
							if not cells.has(key):
								cells[key] = [[], [], [], [], {}, [], []]
							var models: Array = _cars_fx().keys()
							var mdl: String = models[rng.randi() % models.size()]
							var xf := Transform3D(Basis.looking_at(d * sgn, Vector3.UP), q)
							var col: Color = CarModels.PAINTS[rng.randi() % CarModels.PAINTS.size()]
							var bymodel: Dictionary = cells[key][4]
							if not bymodel.has(mdl):
								bymodel[mdl] = []
							var slot := {"mdl": mdl, "xf": xf, "col": col, "mi": null, "i": -1, "shape": null}
							bymodel[mdl].append([xf, col, slot])
							extra.append(["box", xf * Transform3D(Basis(), Vector3(0, 0.75, 0)), Vector3(1.8, 1.5, 4.4), slot])
							parked_total += 1
				k += TREE_STEP
			carry = k - L
			if joub:
				_joub_plan(j, rgrid, ri, hw, a, d, side, L, seg_items, cells, extra)
	furniture_total += count_all
	fp["ri"] = ri + 1
	if ri + 1 < roads.size():
		return false
	_kit_plan(j, cells, extra)
	j["furn"] = cells.values()
	j["extra_shapes"] = extra   # trunks and poles stop cars; added with the other shapes
	j.erase("fp")
	return true

## 10bw: true when q is within a kit bus stop's or traffic light's keep-out circle.
static func _kit_keep(j: Dictionary, q: Vector3) -> bool:
	for k in j.get("kit_keep", []):
		if Vector2(q.x, q.z).distance_to(k[0]) < float(k[1]):
			return true
	return false

static var kit_total := 0   # smoke test: street kit props planned so far
static var kit_kinds := {}  # smoke test: kind -> count

## 10bw: the tile's street kit (StreetKit, placed offline, baked per cell on the parse thread) into the
## 80 m furniture cells (slot 7), with the standing props' collision shapes.
func _kit_plan(j: Dictionary, cells: Dictionary, extra: Array) -> void:
	var kc: Dictionary = j.get("kit_cells", {})
	for key: Vector2i in kc:
		var c: Dictionary = kc[key]
		if int(c["count"]) == 0:
			continue
		if not cells.has(key):
			cells[key] = [[], [], [], [], {}, [], []]
		var cl: Array = cells[key]
		while cl.size() < 8:
			cl.append({})
		cl[7] = c
		extra.append_array(c["shapes"])
		kit_total += int(c["count"])
		for kind in c["kinds"]:
			kit_kinds[kind] = int(kit_kinds.get(kind, 0)) + int(c["kinds"][kind])

## Phase 10m: joub_chenar pieces end to end along one road segment, both sides, 6 m clear of its ends;
## a piece is left out on a crossing, on any other road's asphalt (a dual carriageway's other half) or
## where its tree would stand on a lamp, bus stop, sign or bench.
func _joub_plan(j: Dictionary, rgrid: Dictionary, ri: int, hw: float, a: Vector3, d: Vector3, side: Vector3,
		L: float, seg_items: Array, cells: Dictionary, extra: Array) -> void:
	var n_p := floori((L - 12.0) / JOUB_STEP)
	if n_p < 1:
		return
	var start := (L - n_p * JOUB_STEP) * 0.5
	for pi in n_p:
		var c := a + d * (start + (pi + 0.5) * JOUB_STEP)
		if _crossing(j, c, ri, d):
			continue
		for sgn in [-1.0, 1.0]:
			var out: Vector3 = side * sgn
			var o: Vector3 = c + out * (hw + 0.85 + JOUB_ALONG)
			var ok := true
			for t in [-4.5, 0.0, 4.5]:
				if _on_road(rgrid, c + d * t + out * (hw + 0.85), ri, 0.3):
					ok = false
					break
			if not ok:
				continue
			# model +Z (asphalt) towards the road, X along it, Y up (right-handed)
			var zx: Vector3 = -out
			var xx: Vector3 = d if sgn < 0.0 else -d
			var xf := Transform3D(Basis(xx, Vector3.UP, zx), o + Vector3(0, 0.01, 0))
			var tree: Vector3 = xf * Vector3(0, 0, JOUB_TREE_Z)
			if _kit_keep(j, tree) or _kit_keep(j, o):
				continue
			for q: Vector3 in seg_items:
				if Vector2(q.x - tree.x, q.z - tree.z).length() < 1.8:
					ok = false
					break
			if not ok:
				continue
			var key := Vector2i(floori(o.x / FURN_CELL), floori(o.z / FURN_CELL))
			if not cells.has(key):
				cells[key] = [[], [], [], [], {}, [], []]
			cells[key][6].append(xf)
			extra.append([tree, 0.3])
			joub_total += 1

## Phase 10m: lod0 and lod1 MultiMeshes of one street piece in a furniture cell.
static func _prop_pair(node: Node3D, mname: String, xfs: Array, far_end: float) -> void:
	var ms := Buildings.meshes(mname)
	if ms.is_empty() or xfs.is_empty():
		return
	for part in ["near", "far"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = ms[part]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mi := MultiMeshInstance3D.new()
		mi.name = "Prop_%s_%s" % [mname, part]
		mi.set_meta("prop", mname)
		mi.add_to_group("street_props_" + part)
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part == "near":
			mi.visibility_range_end = PROP_NEAR
			mi.visibility_range_end_margin = 6.0
		else:
			mi.visibility_range_begin = PROP_NEAR
			mi.visibility_range_begin_margin = 6.0
			mi.visibility_range_end = far_end
			mi.visibility_range_end_margin = 10.0
		node.add_child(mi)

## Phase 10h: every road segment of a tile in 32 m cells, for "is this point on the asphalt".
const RGRID := 32.0
static func _road_grid(roads: Array) -> Dictionary:
	var g := {}
	for i in roads.size():
		var r: Array = roads[i]
		var hw := float(r[1]) * 0.5
		var pts: Array = r[2]
		for k in range(1, pts.size() / 2):
			var a := Vector2(pts[k * 2 - 2], pts[k * 2 - 1])
			var b := Vector2(pts[k * 2], pts[k * 2 + 1])
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(hw + 2.0, hw + 2.0)
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(hw + 2.0, hw + 2.0)
			for cx in range(floori(lo.x / RGRID), floori(hi.x / RGRID) + 1):
				for cz in range(floori(lo.y / RGRID), floori(hi.y / RGRID) + 1):
					var key := Vector2i(cx, cz)
					if not g.has(key):
						g[key] = []
					g[key].append([a, b, hw, i])
	return g

## True when q lies on a road of the grid (within its half width + margin), road `skip` aside.
static func _on_road(g: Dictionary, q: Vector3, skip: int, margin: float) -> bool:
	var p := Vector2(q.x, q.z)
	var key := Vector2i(floori(p.x / RGRID), floori(p.y / RGRID))
	if not g.has(key):
		return false
	for sg: Array in g[key]:
		if int(sg[3]) == skip:
			continue
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var ab := b - a
		var t := 0.0 if ab.length_squared() < 0.0001 else clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if p.distance_to(a + ab * t) < float(sg[2]) + margin:
			return true
	return false

## Visibility ranges are measured to each instance's box centre, so the street furniture is cut into
## 80 m cells (a whole 640 m tile would vanish while its trees stood right beside the camera).
func _furniture_cell(j: Dictionary) -> bool:
	var cells: Array = j["furn"]
	if cells.is_empty():
		return true
	var cell: Array = cells.pop_back()
	var node: Node3D = j["node"]
	var trees: Array = cell[0]
	var lamps: Array = cell[1]
	if not trees.is_empty():
		for part in [["near", 0.0, City.IMPOSTOR_FROM + 40.0], ["far", City.IMPOSTOR_FROM + 40.0, 260.0], ["trunk", 0.0, 150.0]]:
			var mm := City.tree_multimesh(_fx[part[0]], trees)
			var mi := MultiMeshInstance3D.new()
			mi.name = "Trees_" + part[0]
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if part[1] > 0.0:
				mi.visibility_range_begin = part[1]
				mi.visibility_range_begin_margin = 6.0
			mi.visibility_range_end = part[2]
			mi.visibility_range_end_margin = 6.0
			node.add_child(mi)
	if not lamps.is_empty():
		for part in _fx["lamp"]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part[0]
			mm.instance_count = lamps.size()
			for i in lamps.size():
				mm.set_instance_transform(i, (lamps[i] as Transform3D) * (part[1] as Transform3D))
			var mi := MultiMeshInstance3D.new()
			mi.name = "Lamps"
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 190.0
			mi.visibility_range_end_margin = 6.0
			node.add_child(mi)
	# Phase 9g: a warm pool of light on the ground under every lamp at night (one additive MultiMesh
	# per cell, hidden in the day; no real lights, the Compatibility renderer pays per light).
	if not lamps.is_empty():
		var pm := MultiMesh.new()
		pm.transform_format = MultiMesh.TRANSFORM_3D
		pm.mesh = _pool_mesh()
		pm.instance_count = lamps.size()
		for i in lamps.size():
			var lx: Transform3D = lamps[i]
			var toward := -lx.basis.z.normalized()
			toward.y = 0.0
			pm.set_instance_transform(i, Transform3D(Basis(), Vector3(lx.origin.x, 0.05, lx.origin.z) + toward * 2.2))
		var pmi := MultiMeshInstance3D.new()
		pmi.name = "LampPools"
		pmi.multimesh = pm
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pmi.visibility_range_end = 160.0
		pmi.visible = night_on
		pmi.add_to_group("lamp_pools")
		node.add_child(pmi)
	var props := [[cell[2], "bench", 120.0], [cell[3], "stop", 220.0]]
	for pr in props:
		var list: Array = pr[0]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _fx[pr[1]]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mi := MultiMeshInstance3D.new()
		mi.name = "Props_" + pr[1]
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = pr[2]
		mi.visibility_range_end_margin = 8.0
		node.add_child(mi)
	if cell.size() > 5 and not (cell[5] as Array).is_empty():
		_street_signs(node, cell[5])
	if cell.size() > 6:
		_prop_pair(node, JOUB, cell[6], JOUB_FAR)
	if cell.size() > 7 and not (cell[7] as Dictionary).is_empty():
		node.add_child(StreetKit.cell_node(cell[7]))
	var bymodel: Dictionary = cell[4]
	for mdl in bymodel:
		var list: Array = bymodel[mdl]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _cars_fx()[mdl]
		mm.instance_count = list.size()
		var mi := MultiMeshInstance3D.new()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_custom_data(i, list[i][1])
			if list[i].size() > 2:
				var slot: Dictionary = list[i][2]
				slot["mi"] = mi
				slot["i"] = i
				parked_slots.append(slot)
		mi.name = "Parked"
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 170.0
		mi.visibility_range_end_margin = 10.0
		node.add_child(mi)
	return cells.is_empty()

## Phase 9d: Tehran's blue street-name signs (white border, white Persian name, on a grey pole):
## pole and panel in one MultiMesh, the name a Label3D on each face, all drawn to 70 m.
const SIGN_RANGE := 70.0
static var sign_text_y := 2.40     # 10bx: board centre and text offset of the sign mesh in use
static var sign_text_off := 0.035
static var kit_sign_on := false
static var _sign_font: Font

func _street_signs(node: Node3D, list: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _fx["sign"]
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i][0])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Props_sign"
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = SIGN_RANGE
	mi.visibility_range_end_margin = 5.0
	node.add_child(mi)
	if _sign_font == null:
		_sign_font = load("res://fonts/Vazirmatn-Bold.ttf")
	for it in list:
		var xf: Transform3D = it[0]
		var txt: String = it[1]
		var px := minf(0.0045, 1.65 / (maxf(float(txt.length()), 1.0) * 26.0))
		for back in [false, true]:
			var l := Label3D.new()
			l.text = txt
			l.font = _sign_font
			l.font_size = 48
			l.pixel_size = px
			l.double_sided = false
			l.outline_size = 0
			# 10bx: the kit sign's back is its white plate, so the back text is dark blue there
			l.modulate = Color(0.07, 0.24, 0.62) if back and sign_text_off > 0.05 else Color(1, 1, 1)
			l.visibility_range_end = SIGN_RANGE
			var b := xf.basis if not back else xf.basis * Basis(Vector3.UP, PI)
			l.transform = Transform3D(b, xf.origin + b.z * sign_text_off + Vector3(0, sign_text_y, 0))
			node.add_child(l)

static func _sign_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshKit.box(st, Vector3(-0.04, 0, -0.06), Vector3(0.04, 2.12, 0.02), Color(0.45, 0.47, 0.49))
	MeshKit.box(st, Vector3(-1.0, 2.10, -0.02), Vector3(1.0, 2.70, 0.02), Color(0.95, 0.95, 0.95))
	MeshKit.box(st, Vector3(-0.95, 2.15, -0.03), Vector3(0.95, 2.65, 0.03), Color(0.07, 0.24, 0.62))
	var m := st.commit()
	m.surface_set_material(0, MeshKit.material(0.5))
	return m

static var night_on := false
static var _pool: PlaneMesh

static func _pool_mesh() -> PlaneMesh:
	if _pool == null:
		_pool = PlaneMesh.new()
		_pool.size = Vector2(9.0, 9.0)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.albedo_color = Color(1.0, 0.74, 0.42, 0.55)
		var g := GradientTexture2D.new()
		g.width = 64
		g.height = 64
		g.fill = GradientTexture2D.FILL_RADIAL
		g.fill_from = Vector2(0.5, 0.5)
		g.fill_to = Vector2(1.0, 0.5)
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 1))
		gr.set_color(1, Color(1, 1, 1, 0))
		g.gradient = gr
		m.albedo_texture = g
		_pool.material = m
	return _pool

## Phase 9g: day_night calls this; the pools fade in with the night.
## Phase 10: car head/tail lamps come on later than the street lamps (owner: at dusk they read as
## floating squares), and the groups are only walked when a flag flips, not on every day/night step.
static var lamps_on := false
static var _flags := -1
static func set_night(tree: SceneTree, n: float, windows := -1.0) -> void:
	night_on = n > 0.05
	lamps_on = n > 0.3
	if _pool and _pool.material:
		(_pool.material as StandardMaterial3D).albedo_color = Color(1.0, 0.74, 0.42, 0.6 * n)
	var flags := (1 if night_on else 0) + (2 if lamps_on else 0)
	if tree and flags != _flags:
		_flags = flags
		tree.call_group("lamp_pools", "set_visible", night_on)
		tree.call_group("lamp_cars", "sync_lamps")   # Phase 10h: head/tail lights, only cars not parked
	CarModels.set_flat_lamps(n if lamps_on else 0.0)   # Phase 10d: the models' own headlamp glass glows
	City.facade_mat().set_shader_parameter("night", n if windows < 0.0 else windows)   # Phase 10: lit windows (10ao: some at dusk)

static func _cars_fx() -> Dictionary:
	return _fx.get("cars", {})

## Parked cars are the far LOD of the traffic models (paint surface + vertex-coloured rest) in one
## MultiMesh per model and cell; each car's paint comes from its instance custom data.
static var _ppaint: ShaderMaterial
static func _parked_paint() -> ShaderMaterial:
	if _ppaint == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
varying vec3 paint;
void vertex() { paint = INSTANCE_CUSTOM.rgb; }
void fragment() { ALBEDO = paint; ROUGHNESS = 0.35; METALLIC = 0.2; }
"""
		_ppaint = ShaderMaterial.new()
		_ppaint.shader = sh
	return _ppaint

## A park bench, 1.8 m: two concrete feet, a wooden seat and back.
static func _bench_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var conc := Color(0.62, 0.61, 0.58)
	var wood := Color(0.45, 0.30, 0.18)
	for x in [-0.75, 0.65]:
		MeshKit.box(st, Vector3(x, 0, -0.25), Vector3(x + 0.1, 0.45, 0.25), conc)
	MeshKit.box(st, Vector3(-0.9, 0.42, -0.25), Vector3(0.9, 0.48, 0.22), wood)
	MeshKit.box(st, Vector3(-0.9, 0.55, 0.20), Vector3(0.9, 0.90, 0.26), wood)
	var m := st.commit()
	m.surface_set_material(0, MeshKit.material(0.85))
	return m

## A bus shelter, 3.6 m: two posts, a roof, a dark glass back and a bench, the open side to the road.
static func _stop_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal := Color(0.30, 0.33, 0.36)
	for x in [-1.75, 1.65]:
		MeshKit.box(st, Vector3(x, 0, 0.6), Vector3(x + 0.1, 2.5, 0.7), metal)
	MeshKit.box(st, Vector3(-1.9, 2.5, -0.3), Vector3(1.9, 2.62, 0.95), Color(0.20, 0.45, 0.70))
	MeshKit.box(st, Vector3(-1.7, 0.2, 0.68), Vector3(1.7, 2.4, 0.74), Color(0.12, 0.16, 0.20))
	MeshKit.box(st, Vector3(-1.4, 0.45, 0.3), Vector3(1.4, 0.52, 0.65), Color(0.55, 0.56, 0.58))
	var m := st.commit()
	m.surface_set_material(0, MeshKit.material(0.6))
	return m

static func _strip(st: SurfaceTool, a: Vector3, b: Vector3, hw: float, y: float) -> void:
	var d := b - a
	if d.length_squared() < 0.0001:
		return
	var s := Vector3(-d.z, 0, d.x).normalized() * hw
	var up := Vector3(0, y, 0)
	MeshKit.quad(st, a - s + up, b - s + up, b + s + up, a + s + up, Vector3.UP, Color(0.85, 0.85, 0.85))

static func _cap(st: SurfaceTool, p: Vector3, r: float, y: float) -> void:
	var c := p + Vector3(0, y, 0)
	const N := 8
	for k in N:
		var a0 := TAU * k / N
		var a1 := TAU * (k + 1) / N
		MeshKit.tri(st, c, c + Vector3(cos(a0), 0, -sin(a0)) * r, c + Vector3(cos(a1), 0, -sin(a1)) * r, Vector3.UP, Color(0.85, 0.85, 0.85))

## Building boxes with the square's facade atlas in 160 m MultiMesh cells drawn to BLOCK_RANGE, one cell
## a step. The map twin of each cell shares its MultiMesh and has no range (the map camera is high up).
func _blocks_plan(j: Dictionary) -> void:
	var b: Array = j["data"]["bld"]
	var cells := {}
	for i in b.size() / 7:
		if cleared(b, i):
			continue
		var key := Vector2i(floori(b[i * 7] / BLOCK_CELL), floori(b[i * 7 + 1] / BLOCK_CELL))
		if not cells.has(key):
			cells[key] = PackedInt32Array()
		var arr: PackedInt32Array = cells[key]
		arr.append(i)
		cells[key] = arr
	j["bcells"] = cells.values()
	var node: Node3D = j["node"]
	var parent := Node3D.new()
	parent.name = "Blocks"
	node.add_child(parent)
	var body := StaticBody3D.new()
	body.name = "BlockBodies"
	node.add_child(body)

## True when building i of a tile's "bld" list reaches into a model's clear zone.
static func cleared(b: Array, i: int) -> bool:
	if clear_zones.is_empty():
		return false
	var k := i * 7
	var c := Vector2(b[k], b[k + 1])
	var r := 0.5 * Vector2(b[k + 2], b[k + 3]).length()   # the box's corner radius
	for z in clear_zones:
		var q: Vector2 = (c - (z[0] as Vector2)).rotated(float(z[2]))
		var h: Vector2 = z[1]
		if absf(q.x) < h.x + r and absf(q.y) < h.y + r:
			return true
	return false

func _blocks_cell(j: Dictionary) -> bool:
	var cells: Array = j["bcells"]
	if cells.is_empty():
		return true
	var ids: PackedInt32Array = cells.pop_back()
	var b: Array = j["data"]["bld"]
	var all_ids := ids
	if Buildings.enabled():
		ids = _model_buildings(j, ids)   # Phase 10k: the boxes a model took are drawn as that model
	var mm := _box_multimesh(b, ids)
	var parent := (j["node"] as Node3D).get_node("Blocks")
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BlockCell"
	mmi.multimesh = mm
	mmi.material_override = City.facade_mat()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = BLOCK_RANGE
	mmi.visibility_range_end_margin = 20.0
	parent.add_child(mmi)
	var tw := MultiMeshInstance3D.new()
	# the map twin keeps a box for every building, modelled ones included (the map camera is high up)
	tw.multimesh = mm if all_ids.size() == ids.size() else _box_multimesh(b, all_ids)
	tw.layers = MAP_LAYER
	tw.material_override = flat(MAP_BLOCK)
	tw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(tw)
	return cells.is_empty()

static func _box_multimesh(b: Array, ids: PackedInt32Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = City.unit_box()
	mm.instance_count = ids.size()
	for n in ids.size():
		var k := ids[n] * 7
		var h: float = b[k + 4]
		# Phase 10k: scale in the box's own axes (Basis.scaled() scales in the parent's axes, which
		# sheared every turned box away from its collision box)
		var basis := Basis(Vector3.UP, b[k + 5]) * Basis.from_scale(Vector3(b[k + 2], h, b[k + 3]))
		mm.set_instance_transform(n, Transform3D(basis, Vector3(b[k], h * 0.5, b[k + 1])))
		mm.set_instance_color(n, City.FACADES[int(b[k + 6]) % City.FACADES.size()])
	return mm

## Phase 10k: the buildings of one cell that a catalog model fits, drawn as one lod0 and one lod1
## MultiMesh per model and, from Buildings.FAR out, as facade boxes; returns the ids left for the
## always-drawn facade boxes. Collision stays the tile's boxes.
func _model_buildings(j: Dictionary, ids: PackedInt32Array) -> PackedInt32Array:
	var b: Array = j["data"]["bld"]
	var rgrid: Dictionary = j.get("rgrid", {})
	var left := PackedInt32Array()
	var took := PackedInt32Array()
	var by_model := {}   # name -> Array of Transform3D
	var props := {}      # Phase 10m: 80 m furniture cell -> {kiosk: [], booth: []}
	for n in ids.size():
		var k := ids[n] * 7
		var w: float = b[k + 2]
		var d: float = b[k + 3]
		var h: float = b[k + 4]
		var ch := Buildings.choose(w, d, h, ids[n] * 31 + int(b[k + 6]))
		if ch.is_empty() or Buildings.meshes(ch[0]).is_empty():
			left.append(ids[n])
			continue
		took.append(ids[n])
		var c := Vector3(b[k], 0, b[k + 1])
		var yaw: float = b[k + 5]
		var front := Buildings.front_sign(rgrid, c, yaw, d)
		var xfs := Buildings.copies(ch[0], ch[1], c, yaw, w, d, h, front)
		_shop_props(j, rgrid, ids[n], ch[0], c, yaw, w, d, front, props)
		for i in xfs.size():
			var name := Buildings.sibling(ch[0], i + ids[n])
			if Buildings.meshes(name).is_empty():
				name = ch[0]
			if not by_model.has(name):
				by_model[name] = []
			(by_model[name] as Array).append(xfs[i])
	var parent := (j["node"] as Node3D).get_node("Blocks")
	for name: String in by_model:
		var xfs: Array = by_model[name]
		var ms := Buildings.meshes(name)
		var near_end: float = Buildings.CATALOG[name][3]
		for part in ["near", "far"]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = ms[part]
			mm.instance_count = xfs.size()
			for i in xfs.size():
				mm.set_instance_transform(i, xfs[i])
			var mi := MultiMeshInstance3D.new()
			mi.name = "Bld_%s_%s" % [name, part]
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if part == "near":
				mi.visibility_range_end = near_end
				mi.visibility_range_end_margin = 8.0
			else:
				mi.visibility_range_begin = near_end
				mi.visibility_range_begin_margin = 8.0
				mi.visibility_range_end = Buildings.FAR
				mi.visibility_range_end_margin = 15.0
			parent.add_child(mi)
	for key in props:
		_prop_pair(parent, KIOSK, props[key][KIOSK], KIOSK_FAR)
		_prop_pair(parent, BOOTH, props[key][BOOTH], KIOSK_FAR)
	if not took.is_empty():
		var far := MultiMeshInstance3D.new()
		far.name = "BlockCellFar"
		far.multimesh = _box_multimesh(b, took)
		far.material_override = City.facade_mat()
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		far.visibility_range_begin = Buildings.FAR
		far.visibility_range_begin_margin = 15.0
		far.visibility_range_end = BLOCK_RANGE
		far.visibility_range_end_margin = 20.0
		parent.add_child(far)
	return left

## Phase 10m: few news kiosks and phone booths, on the street side of a shops row or a corner building:
## a kiosk in front of about one such building in sixteen and a booth by another one in sixteen,
## 2.2 m out from the front, facing the street, never on a road. Their boxes stop cars.
func _shop_props(j: Dictionary, rgrid: Dictionary, id: int, mname: String, c: Vector3, yaw: float,
		w: float, d: float, front: float, props: Dictionary) -> void:
	if mname != "shops_row" and mname != "corner_building":
		return
	var sc := Vector2i(floori(c.x / BUSY_CELL), floori(c.z / BUSY_CELL))   # Phase 10u: busy by place
	shop_cells[sc] = int(shop_cells.get(sc, 0)) + 1
	var hsh := (id * 7919 + 13) % 16
	var want: Array = []
	if hsh == 0:
		want.append([KIOSK, -0.25, Vector3(3.0, 2.8, 2.6)])
	elif hsh == 8:
		want.append([BOOTH, 0.3, Vector3(1.2, 2.5, 1.2)])
	if want.is_empty() or Buildings.meshes(want[0][0]).is_empty():
		return
	var turn := yaw + (0.0 if front > 0.0 else PI)
	var basis := Basis(Vector3.UP, turn)
	var fwd := basis * Vector3(0, 0, -1)   # towards the street
	var along := Basis(Vector3.UP, yaw) * Vector3(1, 0, 0)
	for wt in want:
		var size: Vector3 = wt[2]
		var p: Vector3 = c + fwd * (d * 0.5 + 0.8 + size.z * 0.5) + along * (w * float(wt[1]))
		if _on_road(rgrid, p, -1, 0.6):
			continue
		var xf := Transform3D(basis, p + Vector3(0, 0.01, 0))
		var key := Vector2i(floori(p.x / FURN_CELL), floori(p.z / FURN_CELL))
		if not props.has(key):
			props[key] = {KIOSK: [], BOOTH: []}
		(props[key][wt[0]] as Array).append(xf)
		if j.has("extra_shapes"):
			(j["extra_shapes"] as Array).append(["box", xf * Transform3D(Basis(), Vector3(0, size.y * 0.5, 0)), size])
		if wt[0] == KIOSK:
			kiosk_total += 1
		else:
			booth_total += 1

## Collision boxes, SHAPES_PER_STEP a step, then the tree trunks and lamp poles. True when done.
func _shapes(j: Dictionary) -> bool:
	var b: Array = j["data"]["bld"]
	var n := b.size() / 7
	var body := (j["node"] as Node3D).get_node_or_null("BlockBodies") as StaticBody3D
	if body == null:
		return true
	var i0: int = j["shape_i"]
	if i0 < n:
		var i1 := mini(i0 + SHAPES_PER_STEP, n)
		for i in range(i0, i1):
			if cleared(b, i):
				continue
			var k := i * 7
			var h: float = b[k + 4]
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(b[k + 2], h, b[k + 3])
			cs.shape = shape
			cs.transform = Transform3D(Basis(Vector3.UP, b[k + 5]), Vector3(b[k], h * 0.5, b[k + 1]))
			body.add_child(cs)
		j["shape_i"] = i1
		return false
	var ex: Array = j.get("extra_shapes", [])
	var e0: int = j.get("extra_i", 0)
	var e1 := mini(e0 + SHAPES_PER_STEP, ex.size())
	for i in range(e0, e1):
		var cs := CollisionShape3D.new()
		if ex[i][0] is String:   # ["box", transform, size]: benches, bus stops, parked cars
			var bx := BoxShape3D.new()
			bx.size = ex[i][2]
			cs.shape = bx
			cs.transform = ex[i][1]
			if ex[i].size() > 3:
				(ex[i][3] as Dictionary)["shape"] = cs   # Phase 10h: a parked car's box, off while swapped
		else:
			var cyl := CylinderShape3D.new()
			cyl.radius = ex[i][1]
			cyl.height = 4.0
			cs.shape = cyl
			cs.position = (ex[i][0] as Vector3) + Vector3(0, 2.0, 0)
		body.add_child(cs)
	j["extra_i"] = e1
	return e1 >= ex.size()

# ---------------------------------------------------------------- edge of the world

## A 4 m concrete wall all round the playable box (cars and people stop at it), with a sign
## wherever a real road leaves the box.
func _edge_walls() -> void:
	var r := box()
	var body := StaticBody3D.new()
	body.name = "EdgeWalls"
	add_child(body)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector3(r.position.x, 0, r.position.y), Vector3(r.end.x, 0, r.position.y),
		Vector3(r.end.x, 0, r.end.y), Vector3(r.position.x, 0, r.end.y)]
	for i in 4:
		var a: Vector3 = corners[i]
		var c: Vector3 = corners[(i + 1) % 4]
		var d := c - a
		var L := d.length()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.0, 6.0, L + 2.0)
		cs.shape = bs
		cs.transform = Transform3D(Basis.looking_at(d / L, Vector3.UP), (a + c) * 0.5 + Vector3(0, 3.0, 0))
		body.add_child(cs)
		var s := Vector3(-d.z, 0, d.x) / L * 0.5
		var h := Vector3(0, 4.0, 0)
		for sg in [-1.0, 1.0]:
			var o: Vector3 = s * sg
			MeshKit.quad(st, a + o, c + o, c + o + h, a + o + h, o.normalized(), Color(0.80, 0.78, 0.74))
		MeshKit.quad(st, a - s + h, c - s + h, c + s + h, a + s + h, Vector3.UP, Color(0.85, 0.30, 0.20))
	var mi := MeshKit.mesh_instance(st, MeshKit.tex_mat("grey_plaster", 3.0, 0.9, false))
	mi.name = "EdgeWallMesh"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var font := load("res://fonts/Vazirmatn-Bold.ttf")
	for e in index.get("exits", []):
		var l := Label3D.new()
		l.text = "پایان محدوده"
		l.font = font
		l.font_size = 96
		l.pixel_size = 0.03
		l.outline_size = 16
		l.modulate = Color(1.0, 0.92, 0.6)
		l.position = Vector3(e[0], 5.5, e[1])
		l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		l.visibility_range_end = 260.0
		add_child(l)

## Neighbourhood name at p (nearest landmark area whose radius covers p), or "".
func area_at(p: Vector3) -> String:
	var best := ""
	var bd := 1e9
	for a in index["areas"]:
		var d := Vector2(p.x - a["x"], p.z - a["z"]).length()
		if d < a["r"] and d < bd:
			bd = d
			best = a["name"]
	return best

# ---------------------------------------------------------------- map layer and bakes

static var _flats := {}
## Unshaded flat colour for the map twins (shared per colour).
static func flat(c: Color) -> StandardMaterial3D:
	var k := c.to_html()
	if not _flats.has(k):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		m.disable_fog = true
		_flats[k] = m
	return _flats[k]

## A twin of mesh instance `mi` on the map layer in a flat colour (City and Places use it too).
static func map_twin(mi: MeshInstance3D, c: Color) -> MeshInstance3D:
	var tw := MeshInstance3D.new()
	tw.mesh = mi.mesh
	tw.layers = MAP_LAYER
	tw.material_override = flat(c)
	tw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tw.transform = mi.transform
	mi.get_parent().add_child(tw)   # mi must already have its parent
	return tw

## Each finished tile is rendered once from straight above (orthographic, map layer only) into a
## BAKE_PX texture; the minimap and the full map draw these. No bakes on the headless test runner.
func _bake_step() -> void:
	if _bake_q.is_empty() and _bake_file == "":
		return
	if DisplayServer.get_name() == "headless" or BootTrace.probe in ["P10", "P12"]:   # P10/P12: no bake SubViewport
		_bake_q.clear()
		return
	if _bake_vp == null:
		_bake_vp = SubViewport.new()
		_bake_vp.size = Vector2i(BAKE_PX, BAKE_PX)
		_bake_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_bake_vp.msaa_3d = Viewport.MSAA_DISABLED
		_bake_vp.positional_shadow_atlas_size = 0
		_bake_cam = Camera3D.new()
		_bake_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_bake_cam.size = 640.0
		_bake_cam.near = 1.0
		_bake_cam.far = 1000.0
		_bake_cam.cull_mask = MAP_LAYER
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = MAP_BG
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color.WHITE
		_bake_cam.environment = env
		_bake_vp.add_child(_bake_cam)
		add_child(_bake_vp)
	if _bake_file == "":
		_bake_file = _bake_q.pop_front()
		if not tiles.has(_bake_file) or tiles[_bake_file]["state"] != "ready":
			_bake_file = ""
			return
		var r: Array = _tile_rect(_bake_file)
		_bake_cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3((r[0] + r[2]) * 0.5, 500.0, (r[1] + r[3]) * 0.5))
		_bake_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_bake_wait = 2
		return
	_bake_wait -= 1
	if _bake_wait > 0:
		return
	var img := _bake_vp.get_texture().get_image()
	if img != null and not img.is_empty():
		img.convert(Image.FORMAT_RGB8)
		var r: Array = _tile_rect(_bake_file)
		baked[_bake_file] = {"tex": ImageTexture.create_from_image(img), "rect": Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1])}
		bake_count += 1
	_bake_file = ""

func _tile_rect(file: String) -> Array:
	for t in index["tiles"]:
		if t["file"] == file:
			return t["rect"]
	return [0, 0, 0, 0]

## The named street under p (within its half width + 4 m) among the loaded tiles, or "".
func road_at(p: Vector3) -> String:
	var q := Vector2(p.x, p.z)
	for rn in road_names:
		var a: Vector2 = rn[1]
		var b: Vector2 = rn[2]
		var ab := b - a
		var L := ab.length_squared()
		var t := 0.0 if L < 0.01 else clampf((q - a).dot(ab) / L, 0.0, 1.0)
		if q.distance_to(a + ab * t) < rn[3] + 4.0:
			return rn[0]
	return ""

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _process(delta: float) -> void:
	if not Profiler.on:
		_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_timed(delta)
	Profiler.add("stream", Time.get_ticks_usec() - t0)
