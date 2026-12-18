class_name CarModels
extends RefCounted
## Iranian cars as low-poly side profiles (metres, x from the rear bumper forward, y up).

const MODELS := {
	"pride": {
		"fa": "پراید", "len": 3.60, "wid": 1.60, "wheel_r": 0.27, "axles": [0.62, 2.95],
		"lower": [Vector2(0.0, 0.26), Vector2(0.0, 0.90), Vector2(2.50, 0.95), Vector2(3.52, 0.80), Vector2(3.62, 0.52), Vector2(3.56, 0.26)],
		"cabin": [Vector2(0.06, 0.90), Vector2(0.28, 1.39), Vector2(1.90, 1.42), Vector2(2.50, 0.95)],
	},
	"405": {
		"fa": "پژو ۴۰۵", "len": 4.41, "wid": 1.70, "wheel_r": 0.30, "axles": [0.86, 3.53],
		"lower": [Vector2(0.0, 0.30), Vector2(0.0, 0.92), Vector2(0.92, 0.96), Vector2(3.22, 0.98), Vector2(4.36, 0.78), Vector2(4.41, 0.50), Vector2(4.34, 0.30)],
		"cabin": [Vector2(0.88, 0.96), Vector2(1.36, 1.39), Vector2(2.70, 1.41), Vector2(3.22, 0.98)],
	},
	"pars": {
		"fa": "پژو پارس", "len": 4.48, "wid": 1.72, "wheel_r": 0.30, "axles": [0.88, 3.56],
		"lower": [Vector2(0.0, 0.31), Vector2(0.0, 0.95), Vector2(0.98, 0.99), Vector2(3.25, 1.00), Vector2(4.40, 0.80), Vector2(4.48, 0.52), Vector2(4.40, 0.30)],
		"cabin": [Vector2(0.92, 0.99), Vector2(1.40, 1.42), Vector2(2.76, 1.44), Vector2(3.25, 1.00)],
	},
	"samand": {
		"fa": "سمند", "len": 4.50, "wid": 1.74, "wheel_r": 0.31, "axles": [0.90, 3.56],
		"lower": [Vector2(0.0, 0.33), Vector2(0.02, 0.98), Vector2(0.96, 1.01), Vector2(3.28, 1.01), Vector2(4.44, 0.82), Vector2(4.50, 0.50), Vector2(4.42, 0.31)],
		"cabin": [Vector2(0.90, 1.01), Vector2(1.46, 1.46), Vector2(2.80, 1.48), Vector2(3.28, 1.01)],
	},
	"tara": {
		"fa": "تارا", "len": 4.45, "wid": 1.78, "wheel_r": 0.32, "axles": [0.86, 3.54],
		"lower": [Vector2(0.0, 0.36), Vector2(0.02, 1.00), Vector2(0.80, 1.03), Vector2(3.18, 1.04), Vector2(4.38, 0.86), Vector2(4.45, 0.55), Vector2(4.36, 0.33)],
		"cabin": [Vector2(0.74, 1.03), Vector2(1.50, 1.47), Vector2(2.62, 1.49), Vector2(3.18, 1.04)],
	},
	"dena": {
		"fa": "دنا", "len": 4.50, "wid": 1.76, "wheel_r": 0.31, "axles": [0.88, 3.58],
		"lower": [Vector2(0.0, 0.34), Vector2(0.02, 0.98), Vector2(0.88, 1.01), Vector2(3.24, 1.02), Vector2(4.44, 0.84), Vector2(4.50, 0.52), Vector2(4.42, 0.32)],
		"cabin": [Vector2(0.84, 1.01), Vector2(1.42, 1.46), Vector2(2.70, 1.48), Vector2(3.24, 1.02)],
	},
}

const PAINTS := [
	Color(0.94, 0.94, 0.93), Color(0.94, 0.94, 0.93), Color(0.94, 0.94, 0.93), Color(0.70, 0.72, 0.74),
	Color(0.10, 0.10, 0.11), Color(0.45, 0.47, 0.50), Color(0.55, 0.12, 0.12), Color(0.16, 0.24, 0.40),
]
const TAXI_YELLOW := Color(0.96, 0.77, 0.12)

static func model_names() -> Array:
	return MODELS.keys()

## Returns a Node3D with the body mesh and four wheel nodes named Wheel0..Wheel3. Front is -Z.
static func build(model: String, paint: Color, taxi := false) -> Node3D:
	var m: Dictionary = MODELS[model]
	var L: float = m["len"]
	var W: float = m["wid"]
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lower := PackedVector2Array(m["lower"])
	var cabin := PackedVector2Array(m["cabin"])
	var ofs := L * 0.5
	MeshKit.extrude_profile(st, lower, W * 0.5, W * 0.47, ofs, paint)
	var glass := Color(0.10, 0.13, 0.16)
	MeshKit.extrude_profile(st, cabin, W * 0.455, W * 0.38, ofs, glass)
	# Roof panel and pillars in body colour
	var roof_f: Vector2 = cabin[2]
	var roof_r: Vector2 = cabin[1]
	MeshKit.box(st, Vector3(-W * 0.385, roof_r.y - 0.02, ofs - roof_f.x + 0.06), Vector3(W * 0.385, roof_r.y + 0.035, ofs - roof_r.x - 0.06), paint)
	var b_x := (roof_f.x + roof_r.x) * 0.5
	for s in [-1.0, 1.0]:
		MeshKit.box(st, Vector3(s * W * 0.43 - 0.04, cabin[0].y, ofs - b_x - 0.07), Vector3(s * W * 0.43 + 0.04, roof_r.y, ofs - b_x + 0.07), paint)
	# Bumpers
	var dark := Color(0.16, 0.16, 0.17)
	var front_x: float = L
	MeshKit.box(st, Vector3(-W * 0.49, 0.30, ofs - front_x - 0.04), Vector3(W * 0.49, 0.50, ofs - front_x + 0.10), dark)
	MeshKit.box(st, Vector3(-W * 0.49, 0.30, ofs - 0.10), Vector3(W * 0.49, 0.50, ofs + 0.04), dark)
	# Number plate (white with blue strip) front and back
	for z in [ofs - front_x - 0.06, ofs + 0.06]:
		MeshKit.box(st, Vector3(-0.26, 0.38, z - 0.01), Vector3(0.26, 0.49, z + 0.01), Color(0.95, 0.95, 0.95))
		MeshKit.box(st, Vector3(-0.26, 0.38, z - 0.015), Vector3(-0.20, 0.49, z + 0.015), Color(0.10, 0.25, 0.65))
	var mesh := MeshKit.mesh_instance(st, MeshKit.material(0.35, 0.15))
	mesh.name = "Body"
	root.add_child(mesh)
	# Lights
	var head := MeshKit.plain(Color(1, 1, 0.92), 0.2, 0.0, Color(1.0, 0.98, 0.85))
	var tail := MeshKit.plain(Color(0.75, 0.05, 0.05), 0.3, 0.0, Color(0.5, 0.0, 0.0))
	var light_y: float = lower[lower.size() - 2].y + 0.06
	for s in [-1.0, 1.0]:
		var hl := MeshInstance3D.new()
		var hb := BoxMesh.new()
		hb.size = Vector3(0.34 if model != "405" else 0.40, 0.12, 0.05)
		hl.mesh = hb
		hl.material_override = head
		hl.position = Vector3(s * W * 0.33, light_y, ofs - front_x + 0.03)
		root.add_child(hl)
		var tl := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(0.34, 0.14, 0.05)
		tl.mesh = tb
		tl.material_override = tail
		tl.position = Vector3(s * W * 0.36, lower[1].y - 0.12, ofs + 0.01)
		root.add_child(tl)
	# Wheels
	var r: float = m["wheel_r"]
	var tyre := MeshKit.plain(Color(0.07, 0.07, 0.07), 0.9)
	var hub := MeshKit.plain(Color(0.72, 0.73, 0.75), 0.3, 0.6)
	var axles: Array = m["axles"]
	var wi := 0
	for ax in axles:
		for s in [-1.0, 1.0]:
			var wn := Node3D.new()
			wn.name = "Wheel%d" % wi
			wi += 1
			wn.position = Vector3(s * (W * 0.5 - 0.12), r, ofs - float(ax))
			var t := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = r
			cm.bottom_radius = r
			cm.height = 0.2
			cm.radial_segments = 12
			cm.rings = 1
			t.mesh = cm
			t.material_override = tyre
			t.rotation.z = PI * 0.5
			wn.add_child(t)
			var h := MeshInstance3D.new()
			var hm := CylinderMesh.new()
			hm.top_radius = r * 0.55
			hm.bottom_radius = r * 0.55
			hm.height = 0.22
			hm.radial_segments = 10
			hm.rings = 1
			h.mesh = hm
			h.material_override = hub
			h.rotation.z = PI * 0.5
			wn.add_child(h)
			root.add_child(wn)
	if taxi:
		var sign := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.55, 0.18, 0.22)
		sign.mesh = sb
		sign.material_override = MeshKit.plain(Color(0.15, 0.55, 0.25), 0.5, 0.0, Color(0.05, 0.25, 0.1))
		sign.position = Vector3(0, roof_r.y + 0.12, ofs - b_x)
		root.add_child(sign)
		for s in [-1.0, 1.0]:
			var lbl := Label3D.new()
			lbl.text = "تاکسی"
			lbl.font = load("res://fonts/Vazirmatn-Bold.ttf")
			lbl.font_size = 48
			lbl.pixel_size = 0.0022
			lbl.modulate = Color(1, 1, 1)
			lbl.outline_size = 0
			lbl.position = Vector3(0, roof_r.y + 0.12, ofs - b_x + s * 0.115)
			lbl.rotation.y = 0.0 if s > 0 else PI
			root.add_child(lbl)
	return root
