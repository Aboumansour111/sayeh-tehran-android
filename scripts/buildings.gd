class_name Buildings
## Phase 10k: real building models (the owner's Muse set) in place of the facade boxes.
## Each tile building (a box: centre, width along the road, depth, height, yaw) takes the catalog
## model of its height class whose footprint fits best, scaled to the box; a box with no model of
## its class stays a facade box. Every model's near mesh and far mesh draw as one MultiMesh each
## per 160 m cell, so the draw calls grow by two per model kind in a cell, not per building.
##
## Adding a model: put <name>.glb and <name>_far.glb in res://assets/buildings/ and add a line to
## CATALOG (no DirAccess on res://: it stopped the game on the owner's phone). GLB spec: metres,
## Y up, street front facing -Z, origin at the middle of the ground floor, one material.
## While CATALOG is empty nothing changes: every building is a facade box as before.

const DIR := "res://assets/buildings/"
## name -> [kind, model width (x), height, depth (z)]; kinds: "low" up to 14 m, "mid" to 32 m, "tower" above.
const CATALOG := {
}
const NEAR_END := 160.0          # near mesh to here, far mesh from here to Streamer.BLOCK_RANGE

static var _cache := {}          # name -> {"near": Mesh, "far": Mesh}
static var _failed := {}

static func enabled() -> bool:
	return not CATALOG.is_empty()

static func kind_of(h: float) -> String:
	return "low" if h <= 14.0 else ("mid" if h <= 32.0 else "tower")

## The catalog model for a box (w along the road, d deep, h high), or "" for a facade box. `pick` is a
## stable number per building so neighbours of one size still differ.
static func choose(w: float, d: float, h: float, pick: int) -> String:
	var kind := kind_of(h)
	var fits := []
	for name: String in CATALOG:
		var c: Array = CATALOG[name]
		if c[0] != kind or _failed.has(name):
			continue
		var sx := w / float(c[1])
		var sz := d / float(c[3])
		if sx < 0.6 or sx > 1.6 or sz < 0.6 or sz > 1.6:
			continue
		fits.append(name)
	if fits.is_empty():
		return ""
	return fits[pick % fits.size()]

## Scale for a model in a box: footprint fitted exactly, height kept near the model's own floors.
static func scale_for(name: String, w: float, d: float, h: float) -> Vector3:
	var c: Array = CATALOG[name]
	var sx := w / float(c[1])
	var sz := d / float(c[3])
	var sy := clampf(h / float(c[2]), 0.85 * minf(sx, sz), 1.15 * maxf(sx, sz))
	return Vector3(sx, sy, sz)

static func meshes(name: String) -> Dictionary:
	if _cache.has(name):
		return _cache[name]
	var out := {}
	for part in ["near", "far"]:
		var path := DIR + name + ("_far" if part == "far" else "") + ".glb"
		if not ResourceLoader.exists(path):
			if part == "near":
				_failed[name] = true
				return {}
			out["far"] = out["near"]
			continue
		var ps := load(path) as PackedScene
		if ps == null:
			_failed[name] = true
			return {}
		var root := ps.instantiate()
		out[part] = _merge(root)
		root.free()
	_cache[name] = out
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

## Which way the street is: +1 when the box's local -Z side faces a road (the model's front), -1 when
## its +Z side does, chosen by testing a point just outside each long side against the tile's roads.
static func front_sign(rgrid: Dictionary, c: Vector3, yaw: float, d: float) -> float:
	var back := Basis(Vector3.UP, yaw) * Vector3(0, 0, 1)
	var probe := d * 0.5 + 9.0
	if Streamer._on_road(rgrid, c - back * probe, -1, 2.0):
		return 1.0
	if Streamer._on_road(rgrid, c + back * probe, -1, 2.0):
		return -1.0
	return 1.0
