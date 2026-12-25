class_name Buildings
## Phase 10k/10l: real building models (the owner's Muse pack v5, CC0) in place of the facade boxes.
## A tile building is a box (centre, width along the road, depth, height, yaw). It takes the catalog
## model whose height and depth fit it, repeated side by side along its width (a 24 m box takes two
## 12 m apartments), each copy scaled to its share. A box no model fits stays a facade box.
## Per 160 m cell each model draws as one MultiMesh per LOD: lod0 to its NEAR distance, lod1 to FAR,
## and from FAR out the modelled buildings are facade boxes again, so far cells cost one draw call.
##
## Adding a model: put <name>_lod0.glb and <name>_lod1.glb in res://assets/buildings/ and add a line
## to CATALOG (no DirAccess on res://: it stopped the game on the owner's phone). GLB spec: metres,
## Y up, street front facing -Z, origin at the middle of the ground floor, one material.

const DIR := "res://assets/buildings/"
## Distances are to a cell's middle (Godot measures a MultiMesh as a whole), so lod0 reaches at
## least 130 m: a 160 m cell's corner is 113 m from its middle and the player's own cell is always lod0.
## name -> [width (x), height, depth (z), lod0 distance, how far the depth may stretch, family]
## Copies of one family alternate (stone and brick apartments side by side).
const CATALOG := {
	"apt_stone": [12.0, 17.4, 16.2, 130.0, 1.4, "apt"],
	"apt_brick": [12.0, 17.4, 16.2, 130.0, 1.4, "apt"],
	"corner_building": [13.0, 12.4, 11.1, 130.0, 1.6, ""],
	"shops_row": [20.0, 4.6, 7.1, 130.0, 3.0, ""],
	"office_glass": [24.0, 34.1, 20.2, 180.0, 1.3, ""],
	"ekbatan_tower": [40.0, 48.3, 14.9, 180.0, 1.5, ""],
}
const FAR := 300.0               # lod1 to here; facade boxes beyond

static var _cache := {}          # name -> {"near": Mesh, "far": Mesh}
static var _failed := {}

static func enabled() -> bool:
	return not CATALOG.is_empty()

## [name, copies] for a box (w along the road, d deep, h high), or [] for a facade box.
## `pick` is a stable number per building so neighbours of one size still differ.
static func choose(w: float, d: float, h: float, pick: int) -> Array:
	var fits := []
	for name: String in CATALOG:
		if _failed.has(name):
			continue
		var c: Array = CATALOG[name]
		var sy := h / float(c[1])
		if sy < 0.7 or sy > 1.4:
			continue
		var sz := d / float(c[2])
		if sz < 0.75 or sz > float(c[4]):
			continue
		var n := maxi(1, roundi(w / float(c[0])))
		var sx := w / (n * float(c[0]))
		if sx < 0.75 or sx > 1.35:
			continue
		fits.append([name, n])
	if fits.is_empty():
		return []
	return fits[pick % fits.size()]

## The other model of a family (brick next to stone), or the same name.
static func sibling(name: String, i: int) -> String:
	var fam: String = CATALOG[name][5]
	if fam == "" or i % 2 == 0:
		return name
	for other: String in CATALOG:
		if other != name and CATALOG[other][5] == fam and not _failed.has(other):
			return other
	return name

## Transforms of the copies filling a box; the model's -Z front turned to the box's street side.
static func copies(name: String, n: int, c: Vector3, yaw: float, w: float, d: float, h: float, front: float) -> Array:
	var m: Array = CATALOG[name]
	var sx := w / (n * float(m[0]))
	var sz := d / float(m[2])
	var sy := clampf(h / float(m[1]), 0.8, 1.25)
	var turn := yaw + (0.0 if front > 0.0 else PI)
	var basis := Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(sx, sy, sz))
	var along := Basis(Vector3.UP, yaw) * Vector3(1, 0, 0)
	var out := []
	for i in n:
		var off := (-0.5 * w + (i + 0.5) * w / n)
		out.append(Transform3D(basis, c + along * off))
	return out

## Phase 10ah (roadmap 2-3): every catalogue model loaded and merged on the loading screen, so a street
## that first shows a model mid-drive does not load and merge it in one frame. Returns how many it loaded.
static func warm() -> int:
	var n := 0
	for name: String in CATALOG:
		if not _cache.has(name) and not _failed.has(name):
			meshes(name)
			n += 1
	return n

static func meshes(name: String) -> Dictionary:
	if _cache.has(name):
		return _cache[name]
	var out := {}
	for part in ["near", "far"]:
		var path := DIR + name + ("_lod1" if part == "far" else "_lod0") + ".glb"
		var ps: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
		if ps == null:
			if part == "far" and out.has("near"):
				out["far"] = out["near"]
				continue
			_failed[name] = true
			return {}
		var root := ps.instantiate()
		out[part] = _merge(root)
		if CATALOG.has(name):
			out[part] = base_shade(out[part])   # E3
		root.free()
	_cache[name] = out
	return out

## E3 (graphics stage): a cheap ambient-occlusion feel. The lowest AO_H metres of a building's walls are
## darkened toward AO_MIN by a vertex colour baked once when the model is first loaded (a multiply in the
## same material, no new pass, no new draw, the same at every quality level). ShaderMaterial surfaces are
## left as they are.
const AO_MIN := 0.62
const AO_H := 1.8
static var _ao_mats := {}
static func ao_factor(y: float, base_y: float) -> float:
	return lerpf(AO_MIN, 1.0, clampf((y - base_y) / AO_H, 0.0, 1.0))

static func base_shade(src: ArrayMesh) -> ArrayMesh:
	if src == null or src.get_surface_count() == 0:
		return src
	var base_y := src.get_aabb().position.y
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arr := src.surface_get_arrays(s)
		var mat := src.surface_get_material(s)
		var bm := mat as BaseMaterial3D
		if bm != null:
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var had: bool = arr[Mesh.ARRAY_COLOR] != null and bm.vertex_color_use_as_albedo
			var old: PackedColorArray = arr[Mesh.ARRAY_COLOR] if had else PackedColorArray()
			var cols := PackedColorArray()
			cols.resize(v.size())
			for i in v.size():
				var k := ao_factor(v[i].y, base_y)
				var c := old[i] if had else Color.WHITE
				cols[i] = Color(c.r * k, c.g * k, c.b * k, c.a)
			arr[Mesh.ARRAY_COLOR] = cols
			if not bm.vertex_color_use_as_albedo:
				if not _ao_mats.has(bm):
					var d := bm.duplicate() as BaseMaterial3D
					d.vertex_color_use_as_albedo = true
					d.vertex_color_is_srgb = false
					_ao_mats[bm] = d
				mat = _ao_mats[bm]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(s, mat)
	return out

## Every MeshInstance3D of a model baked into one mesh in the model's frame (one surface per source surface).
static func _merge(root: Node) -> ArrayMesh:
	var am := ArrayMesh.new()
	var list := []
	_collect(root, Transform3D.IDENTITY, list)
	for it in list:
		var m: Mesh = it[0]
		for s in m.get_surface_count():
			var st := SurfaceTool.new()
			st.append_from(m, s, it[1])
			st.commit(am)
			var mat: Material = (it[2] as MeshInstance3D).get_active_material(s)
			am.surface_set_material(am.get_surface_count() - 1, mat)
	return am

static func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	var here := xf
	if n is Node3D:
		here = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append([(n as MeshInstance3D).mesh, here, n])
	for c in n.get_children():
		_collect(c, here, out)

## Which way the street is: +1 when the box's local -Z side faces a road, -1 when its +Z side does,
## chosen by testing a point just outside each long side against the tile's roads.
static func front_sign(rgrid: Dictionary, c: Vector3, yaw: float, d: float) -> float:
	var back := Basis(Vector3.UP, yaw) * Vector3(0, 0, 1)
	var probe := d * 0.5 + 9.0
	if Streamer._on_road(rgrid, c - back * probe, -1, 2.0):
		return 1.0
	if Streamer._on_road(rgrid, c + back * probe, -1, 2.0):
		return -1.0
	return 1.0
