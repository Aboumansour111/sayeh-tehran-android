class_name Streamer
extends Node3D
## v9.3 gate 3: the real Tehran around the square, streamed tile by tile from assets/map
## (made offline by tools/build_map.py from the OpenStreetMap roads, scale 1:5).
## A tile within LOAD_M of the focus is queued; its build is spread over several frames
## (parse, roads, buildings, then collision boxes in chunks). A tile beyond FREE_M is freed.

const DIR := "res://assets/map/"
const LOAD_M := 900.0
const FREE_M := 1200.0
const SHAPES_PER_STEP := 64
const ROADS_PER_STEP := 20
const ROAD_Y := [0.030, 0.028, 0.026, 0.024, 0.022]   # motorway, trunk, primary, secondary, link
const WALK_EXTRA := 7.0                                # sidewalk strip beyond the asphalt (both sides)
## v9.3 part C: the minimap is an orthographic render of the scene from above. The map look comes from
## twins of the ground meshes (same mesh, flat colour) on this render layer, which the game cameras skip.
const MAP_LAYER := 1 << 19
const MAP_ROAD := Color(0.64, 0.65, 0.68)
const MAP_WALK := Color(0.30, 0.31, 0.33)
const MAP_BLOCK := Color(0.19, 0.20, 0.22)
const MAP_GRASS := Color(0.24, 0.42, 0.26)
const MAP_BG := Color(0.11, 0.12, 0.13)
const BAKE_PX := 512   # per 640 m tile (1.25 m a pixel); the limit is 1024

var index: Dictionary = {}
var focus := Vector3.ZERO
var tiles := {}            # file -> {"node": Node3D, "state": "queued"|"building"|"ready", "steps": Array}
var _queue: Array = []     # files waiting, nearest first
var _job: Dictionary = {}  # tile being built
var _check_t := 0.0
var built_total := 0       # tiles built so far (smoke test)
var slowest_step_ms := 0.0 # slowest single build step (smoke test, frame-spike check)
var slowest_stage := -1
var furniture_total := 0   # trees and lamps placed on streamed streets (v9.4)    # which stage that was (0 parse, 1 roads, 2 blocks, 3 shapes)
var baked := {}            # file -> {"tex": ImageTexture, "rect": Rect2} (kept after the tile is freed)
var _bake_q: Array = []
var _bake_vp: SubViewport
var _bake_cam: Camera3D
var _bake_wait := 0
var _bake_file := ""
var bake_count := 0
var road_names: Array = [] # [name, a: Vector2, b: Vector2] for loaded tiles (area banner)

static var _road_mat: Material
static var _walk_mat: Material
static var _paint_mat: Material

func _ready() -> void:
	name = "Streamer"
	var f := FileAccess.open(DIR + "index.json", FileAccess.READ)
	index = JSON.parse_string(f.get_as_text())
	if _road_mat == null:
		_road_mat = MeshKit.ground_mat("muse_asphalt", 7.0, 0.9)
		_walk_mat = MeshKit.ground_mat("muse_sidewalk", 2.4, 0.85)
		_paint_mat = MeshKit.material(0.7)
	_edge_walls()

func box() -> Rect2:
	var b: Array = index["box"]
	return Rect2(b[0], b[2], b[1] - b[0], b[3] - b[2])

static func _rect_dist(r: Array, p: Vector3) -> float:
	var dx := maxf(maxf(r[0] - p.x, 0.0), p.x - r[2])
	var dz := maxf(maxf(r[1] - p.z, 0.0), p.z - r[3])
	return sqrt(dx * dx + dz * dz)

func _process(delta: float) -> void:
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.3
		_update_sets()
	if _job.is_empty() and not _queue.is_empty():
		_begin(_queue.pop_front())
	if not _job.is_empty():
		_step()
	_bake_step()

func _update_sets() -> void:
	var want := []
	for t in index["tiles"]:
		var d := _rect_dist(t["rect"], focus)
		var file: String = t["file"]
		if d < LOAD_M and not tiles.has(file):
			want.append([d, file])
		elif d > FREE_M and tiles.has(file):
			_free(file)
	want.sort()
	for w in want:
		if not _queue.has(w[1]) and (_job.is_empty() or _job["file"] != w[1]):
			_queue.append(w[1])

func _free(file: String) -> void:
	var t: Dictionary = tiles[file]
	if not _job.is_empty() and _job["file"] == file:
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

## Build everything within LOAD_M of p at once (loading screen and tests).
func stream_now(p: Vector3) -> void:
	focus = p
	_update_sets()
	while not _queue.is_empty() or not _job.is_empty():
		if _job.is_empty():
			_begin(_queue.pop_front())
		while not _job.is_empty():
			_step()

func ready_count() -> int:
	var n := 0
	for k in tiles:
		if tiles[k]["state"] == "ready":
			n += 1
	return n

# ---------------------------------------------------------------- one tile, a step per frame

func _begin(file: String) -> void:
	var node := Node3D.new()
	node.name = "Tile_" + file.get_basename()
	add_child(node)
	tiles[file] = {"node": node, "state": "building"}
	_job = {"file": file, "node": node, "stage": 0, "data": {}, "shape_i": 0}

func _step() -> void:
	var t0 := Time.get_ticks_usec()
	var j := _job
	var stage0: int = j["stage"]
	match j["stage"]:
		0:
			var f := FileAccess.open(DIR + j["file"], FileAccess.READ)
			j["data"] = JSON.parse_string(f.get_as_text())
			j["stage"] = 1
		1:
			if _roads(j):
				j["stage"] = 2
		2:
			_blocks(j["node"], j["data"]["bld"])
			_furniture(j)
			j["stage"] = 3
		3:
			if _shapes(j):
				tiles[j["file"]]["state"] = "ready"
				built_total += 1
				if not baked.has(j["file"]) and not _bake_q.has(j["file"]):
					_bake_q.append(j["file"])
				_job = {}
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	if ms > slowest_step_ms:
		slowest_step_ms = ms
		slowest_stage = stage0

## Asphalt strips with a sidewalk strip under them, round caps at every bend (no gaps at corners),
## and a dashed centre line on the wide roads. Three surfaces, one mesh per tile, built ROADS_PER_STEP
## roads a frame; returns true when the mesh is done.
func _roads(j: Dictionary) -> bool:
	var node: Node3D = j["node"]
	var roads: Array = j["data"]["roads"]
	if roads.is_empty():
		return true
	if not j.has("road_i"):
		j["road_i"] = 0
		j["n_paint"] = 0
		for k in ["road_st", "walk_st", "paint_st"]:
			var t := SurfaceTool.new()
			t.begin(Mesh.PRIMITIVE_TRIANGLES)
			j[k] = t
	var road: SurfaceTool = j["road_st"]
	var walk: SurfaceTool = j["walk_st"]
	var paint: SurfaceTool = j["paint_st"]
	var i0: int = j["road_i"]
	var i1 := mini(i0 + ROADS_PER_STEP, roads.size())
	var n_paint: int = j["n_paint"]
	for ri in range(i0, i1):
		var r: Array = roads[ri]
		var cls: int = int(r[0])
		var hw: float = float(r[1]) * 0.5
		var pts: Array = r[2]
		var y: float = ROAD_Y[cls]
		var n := pts.size() / 2
		for i in n:
			var p := Vector3(pts[i * 2], 0, pts[i * 2 + 1])
			_cap(road, p, hw, y)
			_cap(walk, p, hw + WALK_EXTRA * 0.5, 0.012)
			if i == 0:
				continue
			var a := Vector3(pts[i * 2 - 2], 0, pts[i * 2 - 1])
			_strip(road, a, p, hw, y)
			_strip(walk, a, p, hw + WALK_EXTRA * 0.5, 0.012)
			if hw >= 7.0:
				var d := p - a
				var L := d.length()
				if L < 1.0:
					continue
				d /= L
				var s := Vector3(-d.z, 0, d.x) * 0.12
				var k := 2.0
				while k + 3.2 < L:
					var c0 := a + d * k + Vector3(0, y + 0.004, 0)
					var c1 := c0 + d * 3.2
					MeshKit.quad(paint, c0 - s, c1 - s, c1 + s, c0 + s, Vector3.UP, Color(0.9, 0.9, 0.86))
					n_paint += 1
					k += 8.0
	j["road_i"] = i1
	j["n_paint"] = n_paint
	if i1 < roads.size():
		return false
	var mesh := ArrayMesh.new()
	walk.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, _walk_mat)
	road.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, _road_mat)
	if n_paint > 0:
		paint.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _paint_mat)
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
	if mesh.get_surface_count() > 2:
		tw.set_surface_override_material(2, flat(MAP_ROAD))
	node.add_child(tw)
	for r in roads:
		if r.size() > 3 and String(r[3]) != "":
			var pts: Array = r[2]
			for i in range(1, pts.size() / 2):
				road_names.append([String(r[3]), Vector2(pts[i * 2 - 2], pts[i * 2 - 1]), Vector2(pts[i * 2], pts[i * 2 + 1]), float(r[1]) * 0.5, j["file"]])
	return true

## v9.4 (owner: "the city did not really change"): plane trees and street lamps along both sides of
## every primary and secondary street of the tile, a tree every 16 m and a lamp every 48 m, on the
## sidewalk strip. Trees: full crowns to 60 m, one camera card to 220 m, trunks to 110 m, no shadows
## past the square; lamps to 150 m. One MultiMesh per part per tile.
static var _fx := {}
const TREE_STEP := 16.0
const LAMP_EVERY := 3
func _furniture(j: Dictionary) -> void:
	if _fx.is_empty():
		_fx["near"] = City._tree_mesh()
		_fx["far"] = City._impostor_mesh()
		_fx["trunk"] = City._trunk_mesh()
		var proto := (load("res://assets/models/street_lamp_01/street_lamp_01.gltf") as PackedScene).instantiate() as Node3D
		var parts: Array = []
		City._collect_meshes(proto, Transform3D.IDENTITY, parts)
		_fx["lamp"] = parts
		proto.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(j["file"])
	var trees: Array[Transform3D] = []
	var lamps: Array[Transform3D] = []
	for r in j["data"]["roads"]:
		var cls: int = int(r[0])
		if cls < 2 or cls > 3:   # primary and secondary only (motorways have no sidewalk trees)
			continue
		var off: float = float(r[1]) * 0.5 + WALK_EXTRA * 0.5 - 1.2
		var pts: Array = r[2]
		var carry := TREE_STEP * 0.5
		var count := 0
		for i in range(1, pts.size() / 2):
			var a := Vector3(pts[i * 2 - 2], 0, pts[i * 2 - 1])
			var b := Vector3(pts[i * 2], 0, pts[i * 2 + 1])
			var L := a.distance_to(b)
			if L < 0.5:
				continue
			var d := (b - a) / L
			var side := Vector3(-d.z, 0, d.x)
			var k := carry
			while k < L - 6.0:
				var p := a + d * k
				if k > 6.0:   # keep the corners clear
					count += 1
					for sgn in [-1.0, 1.0]:
						var q: Vector3 = p + side * off * sgn
						if count % LAMP_EVERY == 0:
							lamps.append(Transform3D(Basis.looking_at(-side * sgn, Vector3.UP).scaled(Vector3.ONE * 1.25), q + Vector3(0, 0.15, 0)))
						else:
							var s := rng.randf_range(0.5, 0.8)
							trees.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), q))
				k += TREE_STEP
			carry = k - L
	var node: Node3D = j["node"]
	# Visibility ranges are measured to each instance's box centre, so the street furniture is cut into
	# 80 m cells (a whole 640 m tile would vanish while its trees stood right beside the camera).
	for cell in _cells(trees):
		var list: Array = cell
		for part in [["near", 0.0, City.IMPOSTOR_FROM + 40.0], ["far", City.IMPOSTOR_FROM + 40.0, 260.0], ["trunk", 0.0, 150.0]]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _fx[part[0]]
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, list[i])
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
	for cell in _cells(lamps):
		var list: Array = cell
		for part in _fx["lamp"]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part[0]
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, (list[i] as Transform3D) * (part[1] as Transform3D))
			var mi := MultiMeshInstance3D.new()
			mi.name = "Lamps"
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 190.0
			mi.visibility_range_end_margin = 6.0
			node.add_child(mi)
	# trunks and poles stop cars; added with the other shapes in stage 3
	var extra: Array = j.get("extra_shapes", [])
	for t in trees:
		extra.append([t.origin, 0.3])
	for t in lamps:
		extra.append([t.origin, 0.2])
	j["extra_shapes"] = extra
	furniture_total += trees.size() + lamps.size()

static func _cells(xs: Array[Transform3D]) -> Array:
	var cells := {}
	for t in xs:
		var key := Vector2i(floori(t.origin.x / 80.0), floori(t.origin.z / 80.0))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(t)
	return cells.values()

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

## Building boxes, one MultiMesh per tile with the square's facade atlas. Only the near blocks cast shadows
## (Main keeps the shadow distance short), so far tiles cost one draw each.
func _blocks(node: Node3D, b: Array) -> void:
	var n := b.size() / 7
	if n == 0:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = City.unit_box()
	mm.instance_count = n
	for i in n:
		var k := i * 7
		var h: float = b[k + 4]
		var basis := Basis(Vector3.UP, b[k + 5]).scaled(Vector3(b[k + 2], h, b[k + 3]))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(b[k], h * 0.5, b[k + 1])))
		mm.set_instance_color(i, City.FACADES[int(b[k + 6]) % City.FACADES.size()])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Blocks"
	mmi.multimesh = mm
	mmi.material_override = City.facade_mat()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mmi)
	var tw := MultiMeshInstance3D.new()
	tw.multimesh = mm
	tw.layers = MAP_LAYER
	tw.material_override = flat(MAP_BLOCK)
	tw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(tw)
	var body := StaticBody3D.new()
	body.name = "BlockBodies"
	node.add_child(body)

## Collision boxes, SHAPES_PER_STEP a frame. Returns true when the tile is done.
func _shapes(j: Dictionary) -> bool:
	var b: Array = j["data"]["bld"]
	var n := b.size() / 7
	var body := (j["node"] as Node3D).get_node_or_null("BlockBodies") as StaticBody3D
	if body == null:
		return true
	var i0: int = j["shape_i"]
	var i1 := mini(i0 + SHAPES_PER_STEP, n)
	for i in range(i0, i1):
		var k := i * 7
		var h: float = b[k + 4]
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(b[k + 2], h, b[k + 3])
		cs.shape = shape
		cs.transform = Transform3D(Basis(Vector3.UP, b[k + 5]), Vector3(b[k], h * 0.5, b[k + 1]))
		body.add_child(cs)
	j["shape_i"] = i1
	if i1 < n:
		return false
	# then the tree trunks and lamp poles, as many per frame
	var ex: Array = j.get("extra_shapes", [])
	var e0: int = j.get("extra_i", 0)
	var e1 := mini(e0 + SHAPES_PER_STEP, ex.size())
	for i in range(e0, e1):
		var cs := CollisionShape3D.new()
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
	if DisplayServer.get_name() == "headless":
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
