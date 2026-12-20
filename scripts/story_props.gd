class_name StoryProps
extends RefCounted
## Phase 4: small code-built places for chapter 1, so the story spots are more than a marker on a street:
## Arash's office by Azadi Square, the Ekbatan post depot, the airport's lost-cargo board, and the club
## race arches. Each is one vertex-coloured mesh (one draw) plus at most one sign, drawn only nearby,
## set beside the road (not on it) using the route graph's direction there.

const RANGE := 260.0
const SIGN_RANGE := 120.0
const SIDE := 15.0   # metres from the road's centre line

static var _mat: StandardMaterial3D
static var zones := 0   # clear zones added (smoke test)
static var office_sign: Label3D   # "for rent" until the office is bought

static func build(parent: Node3D, points: Dictionary, astar: AStar3D) -> int:
	if _mat == null:
		_mat = MeshKit.material(0.8)
	var root := Node3D.new()
	root.name = "StoryProps"
	parent.add_child(root)
	var n := 0
	n += _place(root, _office(), points, astar, "azadi_north", "office")
	n += _place(root, _depot(), points, astar, "ekbatan", "depot")
	n += _place(root, _board(), points, astar, "airport_cargo", "cargo")
	for k in ["azadi_west", "ekbatan_west"]:
		n += _place(root, _arch("شروع مسابقه"), points, astar, k, "arch", true)
	set_office(Progress.flags.get("office", false))
	return n

static func set_office(bought: bool) -> void:
	if is_instance_valid(office_sign):
		office_sign.text = "پیک آرش" if bought else "اجاره داده می‌شود"

## Puts a prop beside the road at a point (or across it for an arch), facing the road.
static func _place(root: Node3D, prop: Node3D, points: Dictionary, astar: AStar3D, key: String, nm: String, across := false) -> int:
	if not points.has(key):
		prop.free()
		return 0
	var p: Vector3 = points[key]
	var id := astar.get_closest_point(p)
	var dir := Vector3.FORWARD
	var con := astar.get_point_connections(id)
	if con.size() > 0:
		var q := astar.get_point_position(con[0])
		var dv := Vector3(q.x - p.x, 0, q.z - p.z)
		if dv.length() > 0.5:
			dir = dv.normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	prop.name = "Story_" + nm
	root.add_child(prop)
	if across:
		# the arch spans the road: its x axis across the road
		prop.global_transform = Transform3D(Basis(side, Vector3.UP, -dir), p)
	else:
		# the front (-Z) looks at the road
		var at := p + side * SIDE
		prop.global_transform = Transform3D(Basis(dir, Vector3.UP, side), at)
		# keep the generated city blocks off it (same zones as the owner's models)
		zones += 1
		Streamer.clear_zones.append([Vector2(at.x, at.z) + Vector2(side.x, side.z) * 4.0, Vector2(14, 14), 0.0])
	return 1

static func _mesh(st: SurfaceTool) -> MeshInstance3D:
	var mi := MeshKit.mesh_instance(st, _mat)
	mi.visibility_range_end = RANGE
	mi.visibility_range_end_margin = 10.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _sign(text: String, y: float, size := 64) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = load("res://fonts/Vazirmatn-Bold.ttf")
	l.font_size = size
	l.pixel_size = 0.02
	l.outline_size = 10
	l.position = Vector3(0, y, -0.05)
	l.rotation.y = PI   # reads from the road side (-Z)
	l.visibility_range_end = SIGN_RANGE
	return l

static func _body(n: Node3D, size: Vector3, at: Vector3) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = at
	b.add_child(cs)
	n.add_child(b)

## A narrow shopfront office: walls, a glass front, an awning in the company's orange.
static func _office() -> Node3D:
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall := Color(0.86, 0.82, 0.74)
	var glass := Color(0.32, 0.42, 0.48)
	var orange := Color(0.92, 0.48, 0.14)
	MeshKit.box(st, Vector3(-4, 0, 0), Vector3(4, 4.2, 6), wall)
	MeshKit.box(st, Vector3(-3.2, 0.3, -0.05), Vector3(3.2, 2.7, 0.0), glass)
	MeshKit.box(st, Vector3(-4.2, 2.9, -1.6), Vector3(4.2, 3.1, 0), orange)
	MeshKit.box(st, Vector3(-4.2, 3.3, -0.2), Vector3(4.2, 4.0, 0), Color(0.15, 0.15, 0.17))
	n.add_child(_mesh(st))
	office_sign = _sign("", 3.65, 56)
	n.add_child(office_sign)
	_body(n, Vector3(8, 4.2, 6), Vector3(0, 2.1, 3))
	return n

## A long post shed with a roller door and a loading ramp.
static func _depot() -> Node3D:
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshKit.box(st, Vector3(-9, 0, 0), Vector3(9, 5.5, 10), Color(0.70, 0.72, 0.70))
	MeshKit.box(st, Vector3(-9.3, 5.5, -0.5), Vector3(9.3, 5.9, 10.5), Color(0.38, 0.40, 0.42))
	for x in [-5.0, 2.0]:
		MeshKit.box(st, Vector3(x - 2.4, 0, -0.06), Vector3(x + 2.4, 3.8, 0), Color(0.55, 0.57, 0.58))
	MeshKit.box(st, Vector3(-8, 0, -2.5), Vector3(8, 1.0, 0), Color(0.62, 0.60, 0.56))
	MeshKit.box(st, Vector3(-3.2, 4.2, -0.1), Vector3(3.2, 5.2, 0), Color(0.10, 0.36, 0.62))
	n.add_child(_mesh(st))
	n.add_child(_sign("انبار پست", 4.7, 56))
	_body(n, Vector3(18, 5.5, 10), Vector3(0, 2.75, 5))
	return n

## The lost-cargo notice board: a framed panel on two posts.
static func _board() -> Node3D:
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in [-3.1, 2.9]:
		MeshKit.box(st, Vector3(x, 0, 0), Vector3(x + 0.2, 3.6, 0.2), Color(0.25, 0.26, 0.28))
	MeshKit.box(st, Vector3(-3.2, 1.2, -0.05), Vector3(3.2, 3.6, 0.15), Color(0.95, 0.95, 0.92))
	MeshKit.box(st, Vector3(-3.2, 3.3, -0.07), Vector3(3.2, 3.6, 0.0), Color(0.85, 0.20, 0.15))
	for r in 4:
		MeshKit.box(st, Vector3(-2.8, 1.5 + r * 0.42, -0.08), Vector3(1.6 - r * 0.5, 1.7 + r * 0.42, -0.05), Color(0.30, 0.30, 0.32))
	n.add_child(_mesh(st))
	n.add_child(_sign("بار جامانده", 3.95, 48))
	return n

## A club race arch across the road: two posts and a banner, 12 m high so trucks pass.
static func _arch(text: String) -> Node3D:
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 13.0
	for s in [-1.0, 1.0]:
		MeshKit.box(st, Vector3(s * w - 0.4, 0, -0.4), Vector3(s * w + 0.4, 7.5, 0.4), Color(0.12, 0.12, 0.14))
	MeshKit.box(st, Vector3(-w - 0.4, 6.0, -0.15), Vector3(w + 0.4, 7.5, 0.15), Color(0.95, 0.78, 0.15))
	n.add_child(_mesh(st))
	n.add_child(_sign(text, 6.75, 72))
	return n
