extends Node3D
## Phase 10av: the elevated metro beside the Saeidi expressway after the owner's pack image 16
## (16-saeidi-expressway): a concrete viaduct on T-shaped piers 30 m from the expressway's west
## carriageway (east side, off every road: checked against the map tiles), two rails on the deck, low
## side walls, and a three-car train that runs to the end and back. Our own simple shapes.
## Cost: viaduct one mesh, train one mesh (moves as a whole); two draws in view, ~1.3k tris. The train
## moves only while the camera is within VIEW_END.

const A := Vector2(249.0, 1553.0)     # the expressway's west carriageway, south end ...
const B := Vector2(377.0, 1934.0)     # ... to its north end (map tiles)
const OFFSET := 30.0                  # metres east of that line (columns clear of every road)
const S0 := 10.0
const S1 := 392.0
const DECK_Y := 9.0
const DECK_HALF := 4.5
const PIER_STEP := 30.0
const TRAIN_LEN := 54.0
const TRAIN_SPEED := 16.7             # m/s, about 60 km/h (10cj step 5; was 14)
const VIEW_END := 900.0
const TRAIN_DRAW := 450.0             # 10cj step 5: the train is drawn only this close to the camera
const TRAIN_GLB := "res://assets/models_sk/train_tangara.glb"

var dir := Vector2.ZERO
var nrm := Vector2.ZERO
var train: MeshInstance3D
var _s := S0 + 30.0
var _way := 1.0
var _wait := 0.0
var _near := false
var _check := 0.0

func _init() -> void:
	name = "MetroViaduct"
	dir = (B - A).normalized()
	nrm = Vector2(dir.y, -dir.x)

## The viaduct's axis in the world at distance s from A (y on the deck).
func axis(s: float) -> Vector3:
	var p := A + dir * s + nrm * OFFSET
	return Vector3(p.x, DECK_Y, p.y)

## The yaw and the rectangle that keep city blocks off the line (Streamer.clear_zones).
static func clear_zone() -> Array:
	var d := (B - A).normalized()
	var n := Vector2(d.y, -d.x)
	var c := A + d * ((S0 + S1) * 0.5) + n * OFFSET
	return [c, Vector2((S1 - S0) * 0.5 + 4.0, DECK_HALF + 1.5), -atan2(d.y, d.x)]

func _ready() -> void:
	var yaw := atan2(-dir.x, -dir.y)   # local -z along dir
	var basis := Basis(Vector3.UP, yaw)
	var conc := Color(0.78, 0.76, 0.72)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# deck, side walls and rails in a local frame (z along the line), then placed
	var span := S1 - S0
	var o := axis(S0) - Vector3(0, DECK_Y, 0)
	var loc := SurfaceTool.new()
	loc.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshKit.box(loc, Vector3(-DECK_HALF, DECK_Y - 1.4, -span), Vector3(DECK_HALF, DECK_Y, 0), conc, false)
	for sx in [-1.0, 1.0]:
		MeshKit.box(loc, Vector3(sx * DECK_HALF - 0.25, DECK_Y, -span), Vector3(sx * DECK_HALF + 0.25, DECK_Y + 1.0, 0), conc)
	for rx in [-2.0, -0.6, 0.6, 2.0]:
		MeshKit.box(loc, Vector3(rx - 0.08, DECK_Y, -span), Vector3(rx + 0.08, DECK_Y + 0.18, 0), Color(0.35, 0.33, 0.32))
	var s := PIER_STEP * 0.5
	while s < span:
		MeshKit.box(loc, Vector3(-0.8, 0, -s - 0.8), Vector3(0.8, DECK_Y - 2.2, -s + 0.8), conc)
		MeshKit.box(loc, Vector3(-DECK_HALF + 0.5, DECK_Y - 2.2, -s - 1.0), Vector3(DECK_HALF - 0.5, DECK_Y - 1.4, -s + 1.0), conc)
		s += PIER_STEP
	var deck := MeshKit.mesh_instance(loc, MeshKit.material(0.85))
	deck.name = "Deck"
	deck.transform = Transform3D(basis, o)
	deck.visibility_range_end = VIEW_END + 300.0
	add_child(deck)
	# piers are solid (the deck is high over the street)
	var body := StaticBody3D.new()
	add_child(body)
	s = PIER_STEP * 0.5
	while s < span:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.6, DECK_Y, 1.6)
		cs.shape = bs
		cs.transform = Transform3D(basis, o + basis * Vector3(0, DECK_Y * 0.5, -s))
		body.add_child(cs)
		s += PIER_STEP
	# Phase 10cj step 5: the owner's four-car Tangara train (models_sk), merged into one mesh (one surface
	# per material, the model's own track strip left out), scaled to TRAIN_LEN; the old boxes stay as
	# the fallback when the file cannot be read.
	var tm := _tangara()
	if tm:
		train = MeshInstance3D.new()
		train.mesh = tm
		train.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		train.name = "Train"
		train.visibility_range_end = TRAIN_DRAW
		add_child(train)
		_place_train()
		return
	# the train: three white cars with a blue band and dark windows, along local -z
	var ts := SurfaceTool.new()
	ts.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var z0 := -TRAIN_LEN * 0.5 + k * 18.0
		var z1 := z0 + 17.4
		MeshKit.box(ts, Vector3(-1.45, 0.5, z0), Vector3(1.45, 3.7, z1), Color(0.94, 0.94, 0.95), false)
		MeshKit.box(ts, Vector3(-1.47, 1.0, z0 + 0.4), Vector3(1.47, 1.35, z1 - 0.4), Color(0.12, 0.38, 0.72))
		MeshKit.box(ts, Vector3(-1.48, 1.8, z0 + 1.0), Vector3(1.48, 2.9, z1 - 1.0), Color(0.10, 0.12, 0.15))
		MeshKit.box(ts, Vector3(-1.2, 0.2, z0 + 1.5), Vector3(1.2, 0.5, z1 - 1.5), Color(0.2, 0.2, 0.22))
	train = MeshKit.mesh_instance(ts, MeshKit.material(0.4, 0.2))
	train.name = "Train"
	train.visibility_range_end = VIEW_END
	add_child(train)
	_place_train()

## The Tangara model as one ArrayMesh along local -z, centred, its floor on the rails.
func _tangara() -> ArrayMesh:
	if not ResourceLoader.exists(TRAIN_GLB):
		return null
	var ps := load(TRAIN_GLB) as PackedScene
	if ps == null:
		return null
	var root := ps.instantiate() as Node3D
	var parts: Array = []   # [MeshInstance3D, transform relative to root]
	var box := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var mt := mi.mesh.surface_get_material(0)
		if mt and mt.resource_name == "tracks":
			continue
		var xf := Transform3D.IDENTITY
		var q: Node = mi
		while q != root and q is Node3D:
			xf = (q as Node3D).transform * xf
			q = q.get_parent()
		parts.append([mi, xf])
		var bb := xf * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	if parts.is_empty():
		root.free()
		return null
	var k := TRAIN_LEN / box.size.z
	# centre on z and x, floor 0.25 m over the deck; the model's nose points along +z, the line runs -z
	var place := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3(k, k, k)), Vector3.ZERO)
	place = place.translated(Vector3(0, -box.position.y * k + 0.25, 0))
	place = place * Transform3D(Basis.IDENTITY, -Vector3(box.position.x + box.size.x * 0.5, 0, box.position.z + box.size.z * 0.5))
	var tools := {}
	var mats := {}
	for pr: Array in parts:
		var mi := pr[0] as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var mt := mi.mesh.surface_get_material(si)
			var key := mt.get_instance_id() if mt else 0
			if not tools.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[key] = st
				mats[key] = mt
			(tools[key] as SurfaceTool).append_from(mi.mesh, si, place * (pr[1] as Transform3D))
	var out := ArrayMesh.new()
	for key in tools:
		(tools[key] as SurfaceTool).commit(out)
		out.surface_set_material(out.get_surface_count() - 1, mats[key])
	root.free()
	return out

func _place_train() -> void:
	var yaw := atan2(-dir.x, -dir.y)
	var b := Basis(Vector3.UP, yaw)
	# 10cj step 5: on the east track of the two (rails at 0.6 and 2.0 m), not across both
	train.transform = Transform3D(b, axis(_s) + b.x * (1.3 if train.mesh.get_surface_count() > 1 else 0.0))

func _process(delta: float) -> void:
	_check -= delta
	if _check <= 0.0:
		_check = 1.0
		var cam := get_viewport().get_camera_3d()
		_near = cam != null and cam.global_position.distance_to(axis((S0 + S1) * 0.5)) < VIEW_END
		if train:
			train.visible = cam != null and cam.global_position.distance_to(train.global_position) < TRAIN_DRAW + 60.0
	if not _near:
		return
	if _wait > 0.0:   # stands a few seconds at each end
		_wait -= delta
		return
	_s += _way * TRAIN_SPEED * delta
	var lo := S0 + TRAIN_LEN * 0.5 + 2.0
	var hi := S1 - TRAIN_LEN * 0.5 - 2.0
	if _s > hi or _s < lo:
		_s = clampf(_s, lo, hi)
		_way = -_way
		_wait = 6.0
	_place_train()
