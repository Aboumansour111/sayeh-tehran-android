class_name StreetKit
extends RefCounted
## Phase 10bw: the owner's street kit (docs/design/streets_kit, tehran-streets-models) in the streamed city.
## tools/street_kit_place.py places the props offline from assets/map/t_*.json (0.5 m off every asphalt,
## 0.3 m off every building; side-street sidewalks with their lamps and plane trees kept clear) and writes
## assets/map/k_X_Z.json beside each tile; Streamer reads it on the tile-parse thread and draws each kind
## as one MultiMesh per 80 m furniture cell, near the camera only, no shadows.
## Every model is merged on the loading screen into ONE surface (material colours baked into vertex
## colours, one shared material). On the parse thread all the kit props of an 80 m furniture cell are
## then baked into one mesh (bake_cells): one draw call per cell for every kind together, no
## per-instance work on the main thread.

const DIR := "res://assets/models_v2/props/"
## kind -> [file, its own visibility range (m); since the per-cell bake all kinds share RANGE]
const KINDS := {
	"rail": ["guardrail_8m", 130.0],     # 09_prop_guardrail_8m: expressways (class 1), both sides
	"pole": ["light_pole", 170.0],       # 09_prop_light_pole: expressways, every 40 m
	"ptree": ["plane_tree", 150.0],      # 09_prop_plane_tree: expressway verges, between the poles
	"tlight": ["traffic_light", 140.0],  # 09_prop_traffic_light: main streets into a junction
	"bump": ["speed_bump", 70.0],        # 09_prop_speed_bump: side streets (class 3)
	"hole": ["manhole", 45.0],           # 09_prop_manhole: side streets
	"bus": ["bus_stop", 160.0],          # 09_prop_bus_stop: a few more main streets
	"fount": ["roundabout_fountain", 160.0],  # 10bx 08_roundabout_fountain: island, basin and trees only,
	                                          # in a few roundabouts where the island fits (scaled 0.5-1)
	"mkt": ["market_street", 160.0],     # 10cc 06_market_street: one side's four shops (building, glass,
	                                     # sign board, awning, windows, crates) along Sattarkhan
	"old": ["south_street", 160.0],      # 10ce 07_south_tehran_street: one side's four old brick houses
	                                     # (blue metal doors, couriers' motorbikes) on south side streets
	"blv": ["boulevard_marzdaran", 160.0],  # 10cf 05_boulevard_marzdaran: one side's three tall shop
	                                        # buildings (awnings, sign boards) along Marzdaran Boulevard
}
const ORDER := ["rail", "pole", "ptree", "tlight", "bump", "hole", "bus", "fount", "mkt", "old", "blv"]
## 10ce: the house row of 07 the same way as the market row: its -x side, fronts on local x = 0 facing +x
## (motorbikes out to x 1.0, houses back to x -6.05), the 28 m row centred on z = 0; no alley, no pole.
const SIDE_ROWS := {"mkt": [["road", "dash", "sidewalk", "light_"], Vector3(6.5, 0.0, -16.0)],
	"old": [["road", "utility_"], Vector3(2.95, 0.0, -14.0)],
	"blv": [["road", "dash", "sidewalk", "light_", "tree_"], Vector3(11.97, 0.0, -20.0)]}
## 10cc: the market module's own road, paint, sidewalks and lamps are left out, and only its -x side is
## kept, moved so the shop fronts stand on local x = 0 facing +x (awnings and crates out to x 1.45, the
## buildings back to x -6.0) and the 32 m row is centred on z = 0.

## 10bx: the fountain module's own asphalt and lane paint are left out (the map's roads are already there)
const SKIP_MATS := {"fount": ["asphalt", "lane_line_white"]}

static var _meshes := {}
static var _arrs := {}   # kind -> [verts, normals, colours, indices] of its merged mesh (read by the parse thread)
static var _mat: StandardMaterial3D
static var loaded := 0   # smoke test: kinds whose mesh was made

## One merged, vertex-coloured mesh of a kind (null when its file is missing).
static func mesh(kind: String) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var am: ArrayMesh = null
	var path: String = DIR + str(KINDS[kind][0]) + ".glb"
	var ps: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if ps:
		var root := ps.instantiate()
		if SIDE_ROWS.has(kind):
			_side_row(root, SIDE_ROWS[kind][0], SIDE_ROWS[kind][1])
		# the traffic light's lamps are on its +z face: mirrored in z so they face the drivers while
		# the arm (+x) reaches over the road from the right-hand kerb
		am = _merge(root, Vector3(1, 1, -1) if kind == "tlight" else Vector3.ONE, SKIP_MATS.get(kind, []))
		root.free()
		if am.get_surface_count() > 0:
			var a := am.surface_get_arrays(0)
			_arrs[kind] = [a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_COLOR], a[Mesh.ARRAY_INDEX]]
		loaded += 1
	_meshes[kind] = am
	return am

## 10cc: keeps a street module's -x row (market shops, old houses), minus its road pieces, moved by shift.
static func _side_row(root: Node, drops: Array, shift: Vector3) -> void:
	for c in root.get_children():
		var drop := not (c is Node3D) or (c as Node3D).position.x > 0.0
		for pre: String in drops:
			if String(c.name).begins_with(pre):
				drop = true
		if drop:
			root.remove_child(c)
			c.free()
	if root is Node3D:
		(root as Node3D).position += shift

## 10bx: the kit's Persian street-name sign (09_prop_persian_sign) for Streamer's street signs, scaled
## 0.8 so its board (2.0 x 0.96 m, centre 2.56 m) matches the old one; mirrored in z so the blue face is on
## +z (the white backing plate behind it). null when the file is missing (Streamer keeps its own box sign).
const SIGN_SCALE := 0.8
static func sign_mesh() -> ArrayMesh:
	var path := DIR + "persian_sign.glb"
	var ps: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if ps == null:
		return null
	var root := ps.instantiate()
	var am := _merge(root, Vector3(SIGN_SCALE, SIGN_SCALE, -SIGN_SCALE))
	root.free()
	return am if am.get_surface_count() > 0 else null

static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.8
		_mat.albedo_color = Color(1, 1, 1)
	return _mat

static func _merge(root: Node, mirror: Vector3, skip: Array = []) -> ArrayMesh:
	var parts: Array = []
	_collect(root, Transform3D.IDENTITY, parts)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var flip := mirror.x * mirror.y * mirror.z < 0.0
	var mx := Basis.from_scale(mirror)
	for it in parts:
		var m: Mesh = it[0]
		var xf: Transform3D = it[1]
		var mi: MeshInstance3D = it[2]
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nrm = arr[Mesh.ARRAY_NORMAL]
			var ind = arr[Mesh.ARRAY_INDEX]
			var col := Color(0.6, 0.6, 0.6)
			var mat := mi.get_active_material(s)
			if mat and not skip.is_empty() and (mat.resource_name in skip):
				continue
			if mat is BaseMaterial3D:
				col = (mat as BaseMaterial3D).albedo_color
				if (mat as BaseMaterial3D).emission_enabled:
					col = col.lerp((mat as BaseMaterial3D).emission, 0.5)
			col.a = 1.0
			var base := verts.size()
			var nb := xf.basis.inverse().transposed()
			for k in v.size():
				verts.append(mx * (xf * v[k]))
				var n := Vector3.UP
				if nrm is PackedVector3Array and k < (nrm as PackedVector3Array).size():
					n = (mx * (nb * (nrm as PackedVector3Array)[k])).normalized()
				norms.append(n)
				cols.append(col)
			if ind is PackedInt32Array and (ind as PackedInt32Array).size() > 0:
				var ii: PackedInt32Array = ind
				for t in range(0, ii.size() - 2, 3):
					if flip:
						idx.append_array([base + ii[t], base + ii[t + 2], base + ii[t + 1]])
					else:
						idx.append_array([base + ii[t], base + ii[t + 1], base + ii[t + 2]])
			else:
				for t in range(0, v.size() - 2, 3):
					if flip:
						idx.append_array([base + t, base + t + 2, base + t + 1])
					else:
						idx.append_array([base + t, base + t + 1, base + t + 2])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	if verts.is_empty():
		return am
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	am.surface_set_material(0, material())
	return am

static func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	var here := xf
	if n is Node3D:
		here = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append([(n as MeshInstance3D).mesh, here, n])
	for c in n.get_children():
		_collect(c, here, out)

## Every kind's mesh, made on the loading screen (Streamer._init_fx), before any tile is parsed.
static var warmed := false
static func warm() -> void:
	for k in ORDER:
		mesh(k)
	warmed = true

const CELL := 80.0       # Streamer.FURN_CELL
const RANGE := 160.0     # one range for the cell's whole kit mesh

## Parse thread: the tile's props, minus those in a clear zone (Streamer.clear_zones, set on the loading
## screen), baked per 80 m cell: {Vector2i: {"v", "n", "c", "i": arrays, "count": props, "shapes": [...]}}.
static func bake_cells(kit: Dictionary, zones: Array) -> Dictionary:
	var out := {}
	if not warmed:
		return out
	for kind in ORDER:
		if not kit.has(kind) or not _arrs.has(kind):
			continue
		var src: Array = _arrs[kind]
		var sv: PackedVector3Array = src[0]
		var sn: PackedVector3Array = src[1]
		var sc: PackedColorArray = src[2]
		var si: PackedInt32Array = src[3]
		for it in kit[kind]:
			var xf := xform(kind, it)
			var p2 := Vector2(xf.origin.x, xf.origin.z)
			if _in_zone(zones, p2, 4.0):
				continue
			var key := Vector2i(floori(p2.x / CELL), floori(p2.y / CELL))
			if not out.has(key):
				out[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(),
					"i": PackedInt32Array(), "count": 0, "shapes": [], "kinds": {}}
			var c: Dictionary = out[key]
			var v: PackedVector3Array = c["v"]
			var n: PackedVector3Array = c["n"]
			var base := v.size()
			var scaled: bool = (it as Array).size() > 3
			for k in sv.size():
				v.append(xf * sv[k])
				n.append((xf.basis * sn[k]).normalized() if scaled else xf.basis * sn[k])
			var col: PackedColorArray = c["c"]
			col.append_array(sc)
			var ind: PackedInt32Array = c["i"]
			for k in si.size():
				ind.append(base + si[k])
			c["v"] = v
			c["n"] = n
			c["c"] = col
			c["i"] = ind
			c["count"] = int(c["count"]) + 1
			c["kinds"][kind] = int(c["kinds"].get(kind, 0)) + 1
			var sh := shape(kind, xf)
			if not sh.is_empty():
				(c["shapes"] as Array).append(sh)
			if kind == "mkt" or kind == "blv":   # 10cd: a Persian name on each of the row's sign boards
				if not c.has("signs"):
					c["signs"] = []
				var h := absi(hash(Vector2i(roundi(p2.x), roundi(p2.y))))
				var nb := 4 if kind == "mkt" else 3
				for b in nb:
					var bz := -12.0 + 8.0 * b if kind == "mkt" else -13.0 + 13.0 * b
					var bxf := xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.11, 2.7, bz))
					(c["signs"] as Array).append([bxf, MKT_NAMES[(h + b * 5) % MKT_NAMES.size()]])
	return out

## 10cd: shop names for the market rows' sign boards (goods only)
const MKT_NAMES := ["خشکبار", "پارچه‌فروشی", "ظروف مسی", "ادویه‌جات", "کیف و کفش", "لوازم‌التحریر",
	"عطاری", "قنادی", "کاموا و نخ", "اسباب‌بازی", "پوشاک", "چای و قهوه", "فرش و گلیم", "ساعت‌فروشی"]
const SIGN_RANGE := 70.0
static var _font: Font

static func _in_zone(zones: Array, p: Vector2, r: float) -> bool:
	for z in zones:
		var q: Vector2 = (p - (z[0] as Vector2)).rotated(float(z[2]))
		var h: Vector2 = z[1]
		if absf(q.x) < h.x + r and absf(q.y) < h.y + r:
			return true
	return false

## Main thread: the baked cell as one MeshInstance3D (one draw), drawn to RANGE, no shadows.
static func cell_node(c: Dictionary) -> MeshInstance3D:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = c["v"]
	a[Mesh.ARRAY_NORMAL] = c["n"]
	a[Mesh.ARRAY_COLOR] = c["c"]
	a[Mesh.ARRAY_INDEX] = c["i"]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	am.surface_set_material(0, material())
	var mi := MeshInstance3D.new()
	mi.name = "StreetKit"
	mi.mesh = am
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = RANGE
	mi.visibility_range_end_margin = 10.0
	mi.set_meta("kit_count", int(c["count"]))
	if c.has("signs"):   # 10cd: the market boards' names, white on the blue board, near only
		if _font == null:
			_font = load("res://fonts/Vazirmatn-Bold.ttf")
		for sg in c["signs"]:
			var l := Label3D.new()
			l.name = "MarketSign"
			l.text = sg[1]
			l.font = _font
			l.font_size = 48
			l.pixel_size = 0.009
			l.modulate = Color(1.0, 0.98, 0.92)
			l.outline_size = 0
			l.double_sided = false
			l.transform = sg[0]
			l.visibility_range_end = SIGN_RANGE
			l.add_to_group("market_signs")
			mi.add_child(l)
	mi.add_to_group("street_kit")
	return mi

## The props of one tile (parse thread): {kind: [[x, z, yaw], ...]} from k_X_Z.json, or {}.
static func read_tile(tile_path: String) -> Dictionary:
	var kp := tile_path.get_base_dir().path_join("k_" + tile_path.get_file().trim_prefix("t_"))
	if not FileAccess.file_exists(kp):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(kp))
	if not (d is Dictionary):
		return {}
	for k in DROP_KINDS:
		(d as Dictionary).erase(k)
	return d

## F3 (owner delegated): trees on boulevards and side streets, not on highways or freeways. The kit's
## plane trees ("ptree") were placed only on the expressway verges (class 1), so none are planted now.
const DROP_KINDS := ["ptree"]

## The transform of one placed prop: the kit's models stand on y = 0; the road props sit on the asphalt.
static func xform(kind: String, it: Array) -> Transform3D:
	var y := 0.0
	if kind == "bump" or kind == "hole":
		y = 0.012   # just above the asphalt and its paint
	var b := Basis(Vector3.UP, float(it[2]))
	if (it as Array).size() > 3:   # 10bx: a scaled prop (the fountain island)
		b = b.scaled(Vector3.ONE * float(it[3]))
	return Transform3D(b, Vector3(float(it[0]), y, float(it[1])))

## Collision for the standing props (the extra shapes of the tile), in Streamer's format.
static func shape(kind: String, xf: Transform3D) -> Array:
	match kind:
		"rail":
			return ["box", xf * Transform3D(Basis(), Vector3(0, 0.35, 4.0)), Vector3(0.14, 0.7, 8.0)]
		"pole", "tlight":
			return [xf.origin, 0.12]
		"ptree":
			return [xf.origin, 0.2]
		"bus":
			return ["box", xf * Transform3D(Basis(), Vector3(-0.9, 1.3, 0)), Vector3(0.3, 2.6, 6.3)]
		"fount":
			return [xf.origin, 3.2 * xf.basis.get_scale().x]   # the basin
		"mkt":
			return ["box", xf * Transform3D(Basis(), Vector3(-3.0, 2.0, 0)), Vector3(6.0, 4.0, 31.0)]   # the buildings
		"blv":
			return ["box", xf * Transform3D(Basis(), Vector3(-3.03, 2.0, 0)), Vector3(6.0, 4.0, 37.6)]   # the buildings
		"old":
			return ["box", xf * Transform3D(Basis(), Vector3(-3.05, 2.0, 0)), Vector3(6.0, 4.0, 27.6)]   # the houses
	return []
