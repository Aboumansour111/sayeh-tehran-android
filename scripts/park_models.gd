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
