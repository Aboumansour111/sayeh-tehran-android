class_name StoryProps
extends RefCounted
## Phase 4: small code-built places for chapter 1, so the story spots are more than a marker on a street:
## Arash's office by Azadi Square, the Ekbatan post depot, the airport's lost-cargo board, and the club
## race arches. The meshes are the owner's CC0 pack v3 (assets/models_v2, README-v3-fa.md), loaded through
## ModelsV2 inside the streamer's budget (LOD0 to 120 m, LOD1 to 300 m, 2-3 draws each); their sign panels
## are blank and the game puts the Persian text on them. Set beside the road (not on it) using the route
## graph's direction there; an arch spans the road.

const LOD1_END := 300.0
const SIGN_RANGE := 120.0
const SIDE := 15.0   # metres from the road's centre line

static var _streamer: Node
static var zones := 0   # clear zones added (smoke test)
static var office_sign: Label3D   # "for rent" until the office is bought

static func build(parent: Node3D, points: Dictionary, astar: AStar3D, streamer: Node = null) -> int:
	_streamer = streamer
	var root := Node3D.new()
	root.name = "StoryProps"
	parent.add_child(root)
	var n := 0
	n += _place(root, _office(), points, astar, "azadi_north", "office")
	n += _place(root, _depot(), points, astar, "ekbatan", "depot")
	n += _place(root, _board(), points, astar, "airport_cargo", "cargo")
	for k in ["azadi_west", "ekbatan_west", "enghelab_west", "eram"]:   # phase 5: the chapter 2 and 3 races too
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

## The owner's model, loaded in the streamer's budget (or at once without a streamer, in tools).
static func _model(n: Node3D, id: String) -> void:
	var m := ModelsV2.new()
	m.name = "Model_" + id
	m.model = id
	m.collide = false   # the prop's own boxes below
	m.lod1_end = LOD1_END
	n.add_child(m)
	if _streamer != null:
		_streamer.extra_steps.append(m.step)
	else:
		m.load_now()

## Persian text on a blank sign panel, read from the road side (-Z) or, with back, from behind.
static func _sign(text: String, at: Vector3, size := 64, back := false) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = load("res://fonts/Vazirmatn-Bold.ttf")
	l.font_size = size
	l.pixel_size = 0.02
	l.outline_size = 10
	l.position = at
	l.rotation.y = 0.0 if back else PI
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

## Arash's office: the ground floor of a two-storey brick house (8 x 6 m, 7 m), orange awning.
static func _office() -> Node3D:
	var n := Node3D.new()
	_model(n, "office_shop")
	office_sign = _sign("", Vector3(-0.8, 4.05, -0.21), 52)
	n.add_child(office_sign)
	_body(n, Vector3(8.2, 7.0, 6.0), Vector3(0, 3.5, 3.0))
	return n

## The post depot: a metal shed (18 x 10 m) with two roller doors and a loading dock.
static func _depot() -> Node3D:
	var n := Node3D.new()
	_model(n, "post_depot")
	n.add_child(_sign("انبار پست", Vector3(0, 4.55, -0.19), 56))
	_body(n, Vector3(18.6, 6.0, 10.0), Vector3(0, 3.0, 5.0))
	_body(n, Vector3(16.0, 1.0, 2.4), Vector3(0, 0.5, -1.2))
	return n

## The airport's lost-cargo board: a 6 x 2.5 m panel on two posts, trolleys and suitcases.
static func _board() -> Node3D:
	var n := Node3D.new()
	_model(n, "cargo_board")
	n.add_child(_sign("بار جامانده", Vector3(0, 3.35, -0.03), 44))
	_body(n, Vector3(6.2, 4.0, 0.6), Vector3(0, 2.0, 0.06))
	return n

## A club race arch across the road: two truss columns 26 m apart, a 7.5 m banner, start lights.
static func _arch(text: String) -> Node3D:
	var n := Node3D.new()
	_model(n, "race_arch")
	n.add_child(_sign(text, Vector3(0, 6.75, -0.03), 72))
	n.add_child(_sign(text, Vector3(0, 6.75, 0.11), 72, true))
	for x in [-13.6, 13.6]:
		_body(n, Vector3(1.2, 7.5, 1.6), Vector3(x, 3.75, 0.0))
	return n
