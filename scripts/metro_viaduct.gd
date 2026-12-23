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
const TRAIN_SPEED := 14.0             # m/s
const VIEW_END := 900.0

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

func _place_train() -> void:
	var yaw := atan2(-dir.x, -dir.y)
	train.transform = Transform3D(Basis(Vector3.UP, yaw), axis(_s))

func _process(delta: float) -> void:
	_check -= delta
	if _check <= 0.0:
		_check = 1.0
		var cam := get_viewport().get_camera_3d()
		_near = cam != null and cam.global_position.distance_to(axis((S0 + S1) * 0.5)) < VIEW_END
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
