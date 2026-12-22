class_name GoalMarker
extends Node3D
## v9.5 A4: a mission or target marker in place of the old 30 m see-through cylinder: a thin 6 m light
## column that fades out upward, a ground ring that pulses, and an arrow floating over it. Closer than
## NEAR_M to the camera only the ring stays (the column and arrow would fill the view).

const NEAR_M := 20.0
const COLUMN_H := 6.0
var colour := Color(1, 0.78, 0.2)
var radius := 2.4
var _ring: MeshInstance3D
var _column: MeshInstance3D
var _arrow: MeshInstance3D
var _t := 0.0

static var _mats := {}

func _init(p_colour := Color(1, 0.78, 0.2), p_radius := 2.4) -> void:
	colour = Color(p_colour.r, p_colour.g, p_colour.b, 1.0)
	radius = p_radius
	name = "GoalMarker"

func _ready() -> void:
	var mat := _mat(colour)
	# column: a thin open tube, alpha 0.55 at the foot to 0 at the top
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.35
	const N := 12
	for k in N:
		var a0 := TAU * k / N
		var a1 := TAU * (k + 1) / N
		var p0 := Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, 0, sin(a1) * r)
		var h := Vector3(0, COLUMN_H, 0)
		var lo := Color(1, 1, 1, 0.55)
		var hi := Color(1, 1, 1, 0.0)
		for v in [[p0, lo], [p1, lo], [p1 + h, hi], [p0, lo], [p1 + h, hi], [p0 + h, hi]]:
			st.set_color(v[1])
			st.set_normal((v[0] as Vector3) * Vector3(1, 0, 1))
			st.add_vertex(v[0])
	_column = MeshInstance3D.new()
	_column.mesh = st.commit()
	_column.material_override = mat
	_column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_column)
	# ground ring: a flat annulus 0.4 m wide, its inner edge brighter
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const M := 40
	for k in M:
		var a0 := TAU * k / M
		var a1 := TAU * (k + 1) / M
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var i0 := d0 * (radius - 0.4)
		var i1 := d1 * (radius - 0.4)
		var o0 := d0 * radius
		var o1 := d1 * radius
		var ci := Color(1, 1, 1, 0.9)
		var co := Color(1, 1, 1, 0.35)
		for v in [[i0, ci], [o0, co], [o1, co], [i0, ci], [o1, co], [i1, ci]]:
			st.set_color(v[1])
			st.set_normal(Vector3.UP)
			st.add_vertex((v[0] as Vector3) + Vector3(0, 0.06, 0))
	_ring = MeshInstance3D.new()
	_ring.mesh = st.commit()
	_ring.material_override = mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	# arrow: a four-sided point aimed down, floating over the column
	var cm := CylinderMesh.new()
	cm.top_radius = 0.75
	cm.bottom_radius = 0.0
	cm.height = 1.3
	cm.radial_segments = 4
	cm.rings = 1
	_arrow = MeshInstance3D.new()
	_arrow.mesh = cm
	var am := StandardMaterial3D.new()
	am.albedo_color = colour
	am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arrow.material_override = am
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_arrow)

static func _mat(c: Color) -> StandardMaterial3D:
	var k := c.to_html()
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.disable_receive_shadows = true
		_mats[k] = m
	return _mats[k]

func _process_timed(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	# the ring breathes (1.4 s), the arrow bobs and turns
	var ph := fmod(_t / 1.4, 1.0)
	var s := 1.0 + 0.18 * sin(ph * TAU)
	_ring.scale = Vector3(s, 1.0, s)
	_arrow.position = Vector3(0, COLUMN_H + 1.6 + 0.35 * sin(_t * 2.4), 0)
	_arrow.rotation.y = _t * 1.2
	var cam := get_viewport().get_camera_3d()
	var far := cam == null or cam.global_position.distance_to(global_position) > NEAR_M
	_column.visible = far
	_arrow.visible = far

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _process(delta: float) -> void:
	if not Profiler.on:
		_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_timed(delta)
	Profiler.add("other", Time.get_ticks_usec() - t0)
