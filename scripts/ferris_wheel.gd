extends Node3D
## Phase 10ap: the Ferris wheel of Eram Park after the owner's pack images (05-mehrabad-eram,
## 14-eram-park-night): a white steel wheel on two A-frames, a ring of coloured lamps on each rim and
## twelve coloured cabins that stay level while the wheel turns slowly. Our own simple shapes.
## Cost: the turning wheel is one mesh with two surfaces (steel, lamps), the cabins one MultiMesh, the
## frame one mesh: four draws when in view, none past VIEW_END. The cabins are moved only while the
## camera is near (12 transforms a frame).

const R := 20.0               # rim radius, m
const HUB_H := 23.5           # hub height
const HALF_W := 1.3           # half the wheel's thickness (the two rims)
const CABINS := 12
const SPIN := 0.045           # rad/s, about one turn in 2.3 minutes
const VIEW_END := 900.0
const STEEL := Color(0.92, 0.93, 0.95)
const CABIN_COLS := [Color(0.93, 0.25, 0.22), Color(0.98, 0.72, 0.18), Color(0.25, 0.62, 0.95), Color(0.35, 0.78, 0.40),
	Color(0.85, 0.35, 0.75), Color(0.98, 0.50, 0.20)]

var wheel: MeshInstance3D
var cabins: MultiMeshInstance3D
var angle := 0.0
var _near := true
var _check := 0.0

func _ready() -> void:
	name = "FerrisWheel"
	_build()

func _build() -> void:
	# the frame: a base, two A-frames (one each side) up to the axle, the axle
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hub := Vector3(0, HUB_H, 0)
	MeshKit.box(st, Vector3(-4.5, 0, -9), Vector3(4.5, 0.6, 9), Color(0.55, 0.53, 0.50))
	for sx in [-1.0, 1.0]:
		var top := hub + Vector3(sx * (HALF_W + 0.9), 0, 0)
		for sz in [-1.0, 1.0]:
			_beam(st, Vector3(sx * 3.6, 0.6, sz * 8.0), top, 0.7, STEEL)
		_beam(st, Vector3(sx * 3.0, 9.0, -6.2), Vector3(sx * 3.0, 9.0, 6.2), 0.4, STEEL)
	_beam(st, hub + Vector3(-HALF_W - 1.2, 0, 0), hub + Vector3(HALF_W + 1.2, 0, 0), 1.1, Color(0.7, 0.72, 0.75))
	var frame := MeshKit.mesh_instance(st, MeshKit.material(0.5, 0.3))
	frame.name = "Frame"
	add_child(frame)
	# the turning wheel, built round the origin and placed at the hub: steel and lamps
	var sw := SurfaceTool.new()
	sw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sl := SurfaceTool.new()
	sl.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEG := 36
	for sx in [-HALF_W, HALF_W]:
		for i in SEG:
			var a0 := TAU * i / SEG
			var a1 := TAU * (i + 1) / SEG
			_beam(sw, _rim(sx, a0, R), _rim(sx, a1, R), 0.45, STEEL)
			_beam(sw, _rim(sx, a0, R * 0.62), _rim(sx, a1, R * 0.62), 0.25, STEEL)
			# a lamp on the rim between every segment, in a rainbow round the wheel
			var lc := Color.from_hsv(float(i) / SEG, 0.75, 1.0)
			var lp := _rim(sx * 1.08, a0, R + 0.35)
			MeshKit.box(sl, lp - Vector3(0.22, 0.22, 0.22), lp + Vector3(0.22, 0.22, 0.22), lc, false)
		for i in CABINS:
			var a := TAU * i / CABINS
			_beam(sw, Vector3(sx, 0, 0), _rim(sx, a, R), 0.3, STEEL)
			_beam(sw, Vector3(sx, 0, 0), _rim(sx, a + PI / CABINS, R * 0.62), 0.18, STEEL)
	for i in CABINS:
		var a := TAU * i / CABINS
		_beam(sw, _rim(-HALF_W, a, R), _rim(HALF_W, a, R), 0.3, STEEL)
	var mesh := sw.commit()
	sl.commit(mesh)
	wheel = MeshInstance3D.new()
	wheel.name = "Wheel"
	wheel.mesh = mesh
	wheel.set_surface_override_material(0, MeshKit.material(0.45, 0.3))
	var lamp := StandardMaterial3D.new()
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.vertex_color_use_as_albedo = true
	lamp.vertex_color_is_srgb = true
	wheel.set_surface_override_material(1, lamp)
	wheel.position = hub
	add_child(wheel)
	# cabins: one MultiMesh, each hangs level under its point on the rim
	var sc := SurfaceTool.new()
	sc.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshKit.box(sc, Vector3(-1.0, -2.6, -1.1), Vector3(1.0, -0.6, 1.1), Color(1, 1, 1), false)
	MeshKit.box(sc, Vector3(-1.1, -0.6, -1.2), Vector3(1.1, -0.35, 1.2), Color(0.85, 0.85, 0.88), false)
	_beam(sc, Vector3(0, -0.35, 0), Vector3(0, 0, 0), 0.15, STEEL)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = sc.commit()
	mm.instance_count = CABINS
	for i in CABINS:
		mm.set_instance_color(i, CABIN_COLS[i % CABIN_COLS.size()])
	cabins = MultiMeshInstance3D.new()
	cabins.name = "Cabins"
	cabins.multimesh = mm
	var cm := MeshKit.material(0.5, 0.1)
	cabins.material_override = cm
	add_child(cabins)
	# the base and the four feet are solid (the wheel itself is high over the path)
	var body := StaticBody3D.new()
	add_child(body)
	for part in [[Vector3(9, 0.6, 18), Vector3(0, 0.3, 0)], [Vector3(1, 6, 1), Vector3(-3.3, 3, -7.2)], [Vector3(1, 6, 1), Vector3(3.3, 3, -7.2)],
			[Vector3(1, 6, 1), Vector3(-3.3, 3, 7.2)], [Vector3(1, 6, 1), Vector3(3.3, 3, 7.2)]]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = part[0]
		cs.shape = bs
		cs.position = part[1]
		body.add_child(cs)
	for gi: GeometryInstance3D in [frame, wheel, cabins]:
		gi.visibility_range_end = VIEW_END
	_place_cabins()

static func _rim(x: float, a: float, r: float) -> Vector3:
	return Vector3(x, sin(a) * r, cos(a) * r)

## A square beam of width w from a to b (any direction).
static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var d := b - a
	if d.length() < 0.001:
		return
	var f := d.normalized()
	var up := Vector3.UP if absf(f.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var s := f.cross(up).normalized() * (w * 0.5)
	var u := s.cross(f).normalized() * (w * 0.5)
	var c := [-s - u, s - u, s + u, -s + u]
	for k in 4:
		var p0: Vector3 = c[k]
		var p1: Vector3 = c[(k + 1) % 4]
		MeshKit.quad(st, a + p0, a + p1, b + p1, b + p0, (p0 + p1).normalized(), col)

func _place_cabins() -> void:
	wheel.rotation = Vector3(angle, 0, 0)
	var mm := cabins.multimesh
	for i in CABINS:
		var p := Vector3(0, HUB_H, 0) + _rim(0, TAU * i / CABINS - angle, R)   # the wheel's x-rotation turns rim angle a into a - angle
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))

func _process(delta: float) -> void:
	_check -= delta
	if _check <= 0.0:
		_check = 1.0
		var cam := get_viewport().get_camera_3d()
		_near = cam != null and cam.global_position.distance_to(global_position) < VIEW_END
	if not _near:
		return
	angle = fposmod(angle + SPIN * delta, TAU)
	_place_cabins()
