class_name ParkModels
extends RefCounted
## Phase 10cg: the owner's park and neighbourhood pack (assets/models/park_neighborhoods, 25 glTF, each
## one mesh at game metres, origin on the ground in its middle). tools/park_models_place.py places them
## offline into assets/map/park_models.json: the park models on the lawns of Laleh and Eram parks
## (park-local), the neighbourhood blocks in their own areas, clear of every road, sidewalk, building and
## street kit prop. Each model is merged once on the loading screen into ONE vertex-coloured surface
## (StreetKit._merge, its named materials' colours baked in), so every placed copy is one draw call,
## drawn only near (parks 200 m, blocks 450 m; the heavy Ekbatan block 400 m).

const DIR := "res://assets/models/park_neighborhoods/"
const DATA := "res://assets/map/park_models.json"
const PARK_RANGE := 200.0
const BLOCK_RANGE := 450.0
const RANGES := {"block_ekbatan": 400.0}
## park models a walker or a car should not pass through (the open courts and lawns are left walkable)
const SOLID := ["park_tea_house", "park_statue", "park_entrance_gate"]

static var _data := {}
static var _meshes := {}
static var placed := 0   # smoke test

static func data() -> Dictionary:
	if _data.is_empty() and FileAccess.file_exists(DATA):
		var d = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if d is Dictionary:
			_data = d
	return _data

static func mesh(model: String) -> ArrayMesh:
	if _meshes.has(model):
		return _meshes[model]
	var am: ArrayMesh = null
	var path := DIR + model + ".gltf"
	var ps: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if ps:
		var root := ps.instantiate()
		am = StreetKit._merge(root, Vector3.ONE)
		root.free()
		if am.get_surface_count() == 0:
			am = null
	_meshes[model] = am
	return am

## Circles the park's own trees keep out of: [park-local position, radius] for each model on its lawn.
static func keep(pid: String) -> Array:
	var out: Array = []
	for it in data().get("parks", {}).get(pid, []):
		var m := mesh(String(it[0]))
		if m == null:
			continue
		var ab := m.get_aabb()
		var c := Basis(Vector3.UP, float(it[3])) * ab.get_center()
		out.append([Vector3(float(it[1]) + c.x, 0, float(it[2]) + c.z), 0.5 * Vector2(ab.size.x, ab.size.z).length() + 1.5])
	return out

## The park's models as children of its node (park-local positions).
static func add_park(n: Node3D, pid: String) -> void:
	var body := StaticBody3D.new()
	body.name = "ParkModelsBody"
	n.add_child(body)
	for it in data().get("parks", {}).get(pid, []):
		_add(n, body, String(it[0]), Vector3(float(it[1]), 0, float(it[2])), float(it[3]), PARK_RANGE, false)

## The neighbourhood blocks (world positions), minus any inside a clear zone of a landmark.
static func add_blocks(parent: Node3D) -> void:
	var n := Node3D.new()
	n.name = "NeighbourhoodBlocks"
	parent.add_child(n)
	var body := StaticBody3D.new()
	n.add_child(body)
	for it in data().get("blocks", []):
		var p := Vector2(float(it[1]), float(it[2]))
		if StreetKit._in_zone(Streamer.clear_zones, p, 10.0):
			continue
		var model := String(it[0])
		_add(n, body, model, Vector3(p.x, 0, p.y), float(it[3]), float(RANGES.get(model, BLOCK_RANGE)), true)

static func _add(n: Node3D, body: StaticBody3D, model: String, pos: Vector3, yaw: float, rng: float, block: bool) -> void:
	var m := mesh(model)
	if m == null:
		return
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	var mi := MeshInstance3D.new()
	mi.name = model
	mi.mesh = m
	mi.transform = xf
	mi.visibility_range_end = rng
	mi.visibility_range_end_margin = 10.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if block else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("park_models")
	n.add_child(mi)
	placed += 1
	if block or model in SOLID:
		var ab := m.get_aabb()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = ab.size * Vector3(0.95, 1.0, 0.95)
		cs.shape = bs
		cs.transform = xf * Transform3D(Basis(), ab.get_center())
		body.add_child(cs)

# ---- Phase 10cj step 4: the owner's low-poly park trees (assets/models_sk/tree_park_1/2.glb, CC-BY), placed
# offline by tools/tree_place.py into assets/map/park_trees.json: on the lawns of Laleh and Eram (park-local)
# and along some boulevards (world). One MultiMesh per model and group (two draws each, bark and leaves,
# textures kept), trunk colliders, no shadow, drawn to TREE_RANGE.
const TREES := "res://assets/map/park_trees.json"
const TREE_DIR := "res://assets/models_sk/"
const TREE_RANGE := 260.0
static var _tree_data := {}
static var _tree_meshes := {}
static var trees_placed := 0   # smoke test

static func tree_data() -> Dictionary:
	if _tree_data.is_empty() and FileAccess.file_exists(TREES):
		var d = JSON.parse_string(FileAccess.get_file_as_string(TREES))
		if d is Dictionary:
			_tree_data = d
	return _tree_data

## The tree's meshes merged by material, base on the ground at the origin (built once).
static func tree_mesh(model: String) -> ArrayMesh:
	if _tree_meshes.has(model):
		return _tree_meshes[model]
	var path := TREE_DIR + model + ".glb"
	var am: ArrayMesh = null
	var ps: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if ps:
		var root: Node3D = ps.instantiate()
		var ms: Array = []
		CarModels._meshes(root, ms)
		var tools := {}
		var mats := {}
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in ms:
			if mi.mesh == null:
				continue
			var b := CarModels._rel_xform(mi, root) * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var lift := Transform3D(Basis.IDENTITY, Vector3(-box.get_center().x, -box.position.y, -box.get_center().z))
		for mi: MeshInstance3D in ms:
			if mi.mesh == null:
				continue
			var xf := lift * CarModels._rel_xform(mi, root)
			for si in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(si)
				var key := mat.get_instance_id() if mat else 0
				if not tools.has(key):
					tools[key] = SurfaceTool.new()
					mats[key] = mat
				(tools[key] as SurfaceTool).append_from(mi.mesh, si, xf)
		am = ArrayMesh.new()
		for key in tools:
			am = (tools[key] as SurfaceTool).commit(am)
			am.surface_set_material(am.get_surface_count() - 1, mats[key])
		root.free()
	_tree_meshes[model] = am
	return am

## Circles the park's own chenar trees keep out of: one per owner's tree (park-local).
static func keep_trees(pid: String) -> Array:
	var out: Array = []
	for it in tree_data().get("parks", {}).get(pid, []):
		out.append([Vector3(float(it[1]), 0, float(it[2])), 3.0 * float(it[4])])
	return out

static func add_park_trees(n: Node3D, pid: String) -> void:
	_add_trees(n, tree_data().get("parks", {}).get(pid, []), "ParkTrees", false)

## Boulevard trees (world), minus any inside a landmark's clear zone.
static func add_boulevard_trees(parent: Node3D) -> void:
	var n := Node3D.new()
	n.name = "BoulevardTrees"
	parent.add_child(n)
	_add_trees(n, tree_data().get("boulevards", []), "BoulevardTrees", true)

static func _add_trees(n: Node3D, items: Array, label: String, zones: bool) -> void:
	var by: Dictionary = {}
	for it in items:
		var p := Vector2(float(it[1]), float(it[2]))
		if zones and StreetKit._in_zone(Streamer.clear_zones, p, 2.0):
			continue
		var s := float(it[4])
		var xf := Transform3D(Basis(Vector3.UP, float(it[3])).scaled(Vector3.ONE * s), Vector3(p.x, 0, p.y))
		if not by.has(it[0]):
			by[it[0]] = []
		(by[it[0]] as Array).append(xf)
	var body := StaticBody3D.new()
	body.name = label + "Body"
	n.add_child(body)
	for model: String in by:
		var m := tree_mesh(model)
		if m == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		var xfs: Array = by[model]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
			var cs := CollisionShape3D.new()
			var cy := CylinderShape3D.new()
			cy.radius = 0.3
			cy.height = 3.0
			cs.shape = cy
			cs.position = (xfs[i] as Transform3D).origin + Vector3(0, 1.5, 0)
			body.add_child(cs)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = label + "_" + model
		mmi.multimesh = mm
		mmi.visibility_range_end = TREE_RANGE
		mmi.visibility_range_end_margin = 20.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.add_to_group("park_trees")
		n.add_child(mmi)
		trees_placed += xfs.size()
