class_name ShadowPolicy
## H1 (owner, phone at Azadi on high: draw 218, of which 3D + shadow 201): which meshes put themselves in
## the sun's shadow pass. Small street structures (kiosks, railings, signs, lamps, benches, stalls) stop
## casting; the ring trees cast only while their cell is within TREE_SHADOW_M of the camera; the sun's
## shadow reaches SUN_SHADOW_M_HIGH metres on the high level (one orthogonal split, as before).
## The University and Enghelab Square models, the towers, cars and people are left exactly as they were.

const SUN_SHADOW_M_HIGH := 60.0
const TREE_SHADOW_M := 30.0
## name parts (lower case) of small structures; matched on the mesh or any parent up to the world root
const SMALL_KEYS := ["lamp", "pole", "kiosk", "stall", "sign", "fence", "rail", "bench", "board", "gantry",
	"totem", "booth", "bollard", "barrier", "light", "flower", "planter", "playground"]
## subtrees never touched (owner: do not touch the Enghelab and University models; towers keep their shadow)
const KEEP_ROOTS := ["Place_univ_tehran", "Place_enghelab_sq", "Place_science_research", "AzadiTower", "MiladTower", "Alborz"]
## a mesh this small (largest side of one instance, metres) is a small structure whatever its name
const SMALL_SIDE := 3.0

static var trimmed := 0
static var _trees: Array = []   # [MultiMeshInstance3D, Rect2 of its cell on the ground]

static func casts(g: GeometryInstance3D) -> bool:
	return g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Shadow casters in the tree that would be drawn (visible in tree).
static func count_casters(root: Node) -> int:
	var n := 0
	if root is GeometryInstance3D and casts(root as GeometryInstance3D) and (root as Node3D).is_visible_in_tree():
		n += 1
	for c in root.get_children():
		n += count_casters(c)
	return n

static func _local_size(g: GeometryInstance3D) -> Vector3:
	var aabb := AABB()
	if g is MultiMeshInstance3D:
		var mm := (g as MultiMeshInstance3D).multimesh
		if mm and mm.mesh:
			aabb = mm.mesh.get_aabb()
	elif g is MeshInstance3D and (g as MeshInstance3D).mesh:
		aabb = (g as MeshInstance3D).mesh.get_aabb()
	var s := g.global_transform.basis.get_scale()
	return Vector3(aabb.size.x * absf(s.x), aabb.size.y * absf(s.y), aabb.size.z * absf(s.z))

static func is_small(g: GeometryInstance3D, keyed: bool) -> bool:
	var sz := _local_size(g)
	if sz == Vector3.ZERO:
		return keyed
	var side := maxf(sz.x, maxf(sz.y, sz.z))
	var foot := minf(sz.x, sz.z)
	# a keyed structure up to 12 m tall (lamp, sign gantry leg) or anything up to 3 m, or a thin post
	return (keyed and sz.y <= 12.0) or side <= SMALL_SIDE or (foot <= 1.0 and sz.y <= 12.0 and maxf(sz.x, sz.z) <= 1.0)

## Turns the shadow off on the small structures under root; returns how many meshes it changed.
## Skips the KEEP_ROOTS subtrees and every car, bike, person and physics body that moves.
static func apply(root: Node) -> int:
	var n := _walk(root, false)
	trimmed += n
	return n

static func _walk(n: Node, keyed: bool) -> int:
	if KEEP_ROOTS.has(String(n.name)) or n is RigidBody3D or n is CharacterBody3D or n is VehicleBody3D or n is Person or n is Npc:
		return 0
	var nm := String(n.name).to_lower()
	if not keyed:
		for k: String in SMALL_KEYS:
			if nm.contains(k):
				keyed = true
				break
	var out := 0
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		# the ring trees are handled by distance (register_trees), streamed tiles are already shadow-free
		if casts(g) and not nm.begins_with("near_") and not nm.begins_with("trunk_") and is_small(g, keyed):
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out += 1
	for c in n.get_children():
		out += _walk(c, keyed)
	return out

## H1 fix (run 354): models placed after loading (the stadium, the story props, lazily loaded places) get
## the same rule: every mesh that enters the tree casting is checked on the next flush (4 times a second).
static var _pending: Array = []
static func note_added(n: Node) -> void:
	if n is GeometryInstance3D and casts(n as GeometryInstance3D):
		_pending.append(n)

## The same decision as apply(), for one mesh, from its parents' names (null: leave it).
static func would_trim(g: GeometryInstance3D) -> bool:
	if not casts(g) or not g.is_inside_tree():
		return false
	var nm := String(g.name).to_lower()
	if nm.begins_with("near_") or nm.begins_with("trunk_"):
		return false
	var keyed := false
	var n: Node = g
	while n != null:
		if KEEP_ROOTS.has(String(n.name)) or n is RigidBody3D or n is CharacterBody3D or n is VehicleBody3D or n is Person or n is Npc:
			return false
		if not keyed:
			var low := String(n.name).to_lower()
			for k: String in SMALL_KEYS:
				if low.contains(k):
					keyed = true
					break
		n = n.get_parent()
	return is_small(g, keyed)

static func flush() -> int:
	var out := 0
	for n in _pending:
		if is_instance_valid(n) and would_trim(n as GeometryInstance3D):
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out += 1
	_pending.clear()
	trimmed += out
	return out

## Casting meshes the rule would still trim (smoke: 0 after a flush).
static func left_small(root: Node) -> Array:
	var out: Array = []
	for gi in root.find_children("*", "GeometryInstance3D", true, false):
		if would_trim(gi as GeometryInstance3D):
			out.append(gi)
	return out

## The ring's tree cells (City: Trees/Near_*, Trunks/Trunk_*): remembered with their ground rectangle.
static func register_trees(root: Node) -> int:
	_trees.clear()
	for holder in ["Trees", "Trunks"]:
		var h := root.get_node_or_null(holder)
		if h == null:
			continue
		for c in h.get_children():
			var mi := c as MultiMeshInstance3D
			if mi == null or not casts(mi):
				continue
			var box := mi.global_transform * mi.get_aabb()
			_trees.append([mi, Rect2(box.position.x, box.position.z, box.size.x, box.size.z)])
	return _trees.size()

## Ground distance from p to a rectangle (0 inside).
static func rect_dist(r: Rect2, p: Vector2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return Vector2(dx, dy).length()

## Called a few times a second: a tree cell casts only while the camera is within TREE_SHADOW_M of it.
## Returns how many cells cast now.
static func update_trees(cam: Vector3, shadows_on := true) -> int:
	var p := Vector2(cam.x, cam.z)
	var on := 0
	for e in _trees:
		var mi := e[0] as MultiMeshInstance3D
		if not is_instance_valid(mi):
			continue
		var near := shadows_on and rect_dist(e[1], p) <= TREE_SHADOW_M
		var want: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.cast_shadow != want:
			mi.cast_shadow = want
		if near:
			on += 1
	return on

static func tree_cells() -> int:
	return _trees.size()

## Headless stand-in for draw calls (CI has no GPU; estimate, not the phone): meshes in the tree whose
## visibility range holds at `cam` (no frustum test, so an upper bound), and those of them that cast
## within the sun's shadow distance. Returns [colour draws, shadow draws].
static func draw_estimate(root: Node, cam: Vector3, shadow_m: float) -> Array:
	var col := 0
	var sh := 0
	for gi in root.find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var box := g.global_transform * g.get_aabb()
		var d := box.get_center().distance_to(cam)
		if g.visibility_range_end > 0.0 and d > g.visibility_range_end:
			continue
		if g.visibility_range_begin > 0.0 and d < g.visibility_range_begin:
			continue
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			col += 1
		if casts(g) and d - box.size.length() * 0.5 <= shadow_m:
			sh += 1
	return [col, sh]
