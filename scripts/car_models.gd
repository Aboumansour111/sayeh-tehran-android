class_name CarModels
extends RefCounted
## Iranian cars as real glTF models (CC-BY, see CREDITS.md). Each model is
## normalised at load time: scaled to its real length, turned so the front
## faces -Z, centred on X/Z and set on the ground.

const MODELS := {
	"pride": {"fa": "پراید", "len": 3.90, "wid": 1.60, "wheel_r": 0.27, "file": "pride", "front_pos_z": true, "paint": ["Pride_Body"]},
	"405": {"fa": "پژو ۴۰۵", "len": 4.41, "wid": 1.70, "wheel_r": 0.30, "file": "p405", "front_pos_z": true, "paint": ["405_Body"]},
	"pars": {"fa": "پژو پارس", "len": 4.48, "wid": 1.72, "wheel_r": 0.30, "file": "p405", "front_pos_z": true, "paint": ["405_Body"]},
	"samand": {"fa": "سمند", "len": 4.50, "wid": 1.74, "wheel_r": 0.31, "file": "samand", "front_pos_z": false, "paint": ["wire_006134113"]},
	"tara": {"fa": "تارا", "len": 4.45, "wid": 1.78, "wheel_r": 0.31, "file": "tara", "front_pos_z": true, "paint": ["paint1"],
		# No wheels in the model: body lifted by its ground clearance, borrowed wheels set in the
		# wheel arches measured from the mesh (axle z in metres from the body centre, front first).
		"clearance": 0.20, "axles": [-1.342, 1.231], "track": 0.71, "tyre_w": 0.20},
	"dena": {"fa": "دنا", "len": 4.50, "wid": 1.76, "wheel_r": 0.31, "file": "samand", "front_pos_z": false, "paint": ["wire_006134113"]},
}
## Helper meshes some models ship with that must not be drawn.
const HIDDEN := ["Collision", "ShadowCaster"]

const PAINTS := [
	Color(0.94, 0.94, 0.93), Color(0.94, 0.94, 0.93), Color(0.94, 0.94, 0.93), Color(0.70, 0.72, 0.74),
	Color(0.10, 0.10, 0.11), Color(0.45, 0.47, 0.50), Color(0.55, 0.12, 0.12), Color(0.16, 0.24, 0.40),
]
const TAXI_YELLOW := Color(0.96, 0.77, 0.12)

static var _scenes := {}

static func model_names() -> Array:
	return MODELS.keys()

static func _scene(file: String) -> PackedScene:
	if not _scenes.has(file):
		_scenes[file] = load("res://assets/cars/%s.glb" % file)
	return _scenes[file]

static func _meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)

static func _rel_xform(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t

## Returns a Node3D holding the car model. Front is -Z, wheels on y = 0.
## The models carry their own wheels, so no Wheel nodes are returned.
static func build(model: String, paint: Color, taxi := false) -> Node3D:
	var m: Dictionary = MODELS[model]
	var root := Node3D.new()
	var pivot := Node3D.new()
	pivot.name = "Model"
	root.add_child(pivot)
	var inst: Node3D = _scene(m["file"]).instantiate()
	pivot.add_child(inst)
	var meshes: Array = []
	_meshes(inst, meshes)
	var spin: Array = []
	var aabb := AABB()
	var first := true
	var body_col := TAXI_YELLOW if taxi else paint
	for mi: MeshInstance3D in meshes:
		var hide := false
		for h in HIDDEN:
			if String(mi.name).contains(h):
				hide = true
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(s)
				if mat == null:
					continue
				for h in HIDDEN:
					if mat.resource_name.contains(h):
						hide = true
				if m.get("two_sided", false) and mat is BaseMaterial3D and mi.get_surface_override_material(s) == null:
					var ds: BaseMaterial3D = mat.duplicate()
					ds.cull_mode = BaseMaterial3D.CULL_DISABLED
					mi.set_surface_override_material(s, ds)
				for key in m["paint"]:
					if mat.resource_name.contains(key) and mat is BaseMaterial3D:
						var nm: BaseMaterial3D = mat.duplicate()
						if m.get("two_sided", false):
							nm.cull_mode = BaseMaterial3D.CULL_DISABLED
						nm.albedo_color = body_col
						nm.metallic = 0.35
						nm.roughness = 0.28
						mi.set_surface_override_material(s, nm)
		if hide:
			mi.visible = false
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var box := _rel_xform(mi, pivot) * mi.get_aabb()
		if first:
			aabb = box
			first = false
		else:
			aabb = aabb.merge(box)
	# Long horizontal axis becomes Z.
	var turn := 0.0
	if aabb.size.x > aabb.size.z:
		turn = PI * 0.5
	if m["front_pos_z"]:
		turn += PI
	var long_len := maxf(aabb.size.x, aabb.size.z)
	var k: float = m["len"] / maxf(long_len, 0.001)
	pivot.scale = Vector3.ONE * k
	pivot.rotation.y = turn
	var c := aabb.get_center()
	var off := Basis(Vector3.UP, turn) * Vector3(-c.x, 0.0, -c.z) * k
	var lift: float = m.get("clearance", 0.0)
	pivot.position = Vector3(off.x, -aabb.position.y * k + lift, off.z)
	var height := aabb.size.y * k + lift
	_find_wheels(inst, spin)
	# Front wheels (root-space z < 0) also steer, about the car's up axis expressed in the wheel's frame.
	for w: Dictionary in spin:
		var g: Node3D = w["node"]
		var to_root := pivot.transform * _rel_xform(g, pivot)
		var centre_root: Vector3 = to_root * (w["centre"] as Vector3)
		w["front"] = centre_root.z < 0.0
		var parent_to_root := pivot.transform * _rel_xform(g, pivot) * g.transform.affine_inverse()
		w["up"] = (parent_to_root.basis.inverse() * Vector3.UP).normalized()
	if spin.is_empty():
		_borrow_wheels(root, m, spin)
	root.set_meta("spin", spin)
	_merge_body(root, pivot, spin)
	# Performance (owner's phone: 650 draw calls near the parked row): each wheel is several
	# meshes and surfaces, drawn again in the shadow pass. Wheels cast no shadow (the body's
	# shadow covers them) and are not drawn beyond 45 m, where they are a few pixels.
	for w: Dictionary in spin:
		var wm: Array = []
		_meshes(w["node"], wm)
		for mi: MeshInstance3D in wm:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 45.0
			mi.visibility_range_end_margin = 5.0
	if taxi:
		var sign := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.55, 0.18, 0.22)
		sign.mesh = sb
		sign.material_override = MeshKit.plain(Color(0.15, 0.55, 0.25), 0.5, 0.0, Color(0.05, 0.25, 0.1))
		sign.position = Vector3(0, height + 0.08, 0.2)
		sign.visibility_range_end = 60.0
		sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(sign)
		for s in [-1.0, 1.0]:
			var lbl := Label3D.new()
			lbl.text = "تاکسی"
			lbl.font = load("res://fonts/Vazirmatn-Bold.ttf")
			lbl.font_size = 48
			lbl.pixel_size = 0.0022
			lbl.modulate = Color(1, 1, 1)
			lbl.outline_size = 0
			lbl.position = Vector3(0, height + 0.08, 0.2 + s * 0.115)
			lbl.rotation.y = 0.0 if s > 0 else PI
			lbl.visibility_range_end = 35.0
			root.add_child(lbl)
	return root

## Performance: the Sketchfab cars are split into dozens of meshes (Samand 121, Pride 67), each a
## draw call per pass. Merge every visible non-wheel mesh into one mesh with one surface per material.
static func _merge_body(root: Node3D, pivot: Node3D, spin: Array) -> void:
	var wheel_nodes: Array = []
	for w: Dictionary in spin:
		wheel_nodes.append(w["node"])
	var meshes: Array = []
	_meshes(pivot, meshes)
	var tools := {}   # key -> SurfaceTool
	var mats := {}    # key -> Material
	var done: Array = []
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null or not mi.visible:
			continue
		var in_wheel := false
		var cur: Node = mi
		while cur != null and cur != pivot:
			if wheel_nodes.has(cur):
				in_wheel = true
				break
			cur = cur.get_parent()
		if in_wheel:
			continue
		var xf := pivot.transform * _rel_xform(mi, pivot)
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var mat := mi.get_active_material(s)
			var fmt: int = mi.mesh.surface_get_format(s) & (Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2)
			var key := "%d_%d" % [mat.get_instance_id() if mat else 0, fmt]
			if not tools.has(key):
				var st := SurfaceTool.new()
				tools[key] = st
				mats[key] = mat
			(tools[key] as SurfaceTool).append_from(mi.mesh, s, xf)
		done.append(mi)
	if done.is_empty():
		return
	var merged := ArrayMesh.new()
	var keys := tools.keys()
	for k in keys:
		var st: SurfaceTool = tools[k]
		merged = st.commit(merged)
		merged.surface_set_material(merged.get_surface_count() - 1, mats[k])
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = merged
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(body)
	for mi: MeshInstance3D in done:
		mi.get_parent().remove_child(mi)
		mi.free()

static var _wheel_src: Node3D

## Tara's model has no wheels at all: borrow the 405's front-left wheel, scaled to Tara's tyre,
## one per corner (mirrored on the right), so it rolls and steers like the others.
static func _borrow_wheels(root: Node3D, m: Dictionary, spin: Array) -> void:
	if _wheel_src == null:
		var inst: Node3D = _scene("p405").instantiate()
		var found: Array = []
		_find_wheels(inst, found)
		if found.is_empty():
			return
		var g: Node3D = found[0]["node"]
		var ms: Array = []
		_meshes(g, ms)
		var src := Node3D.new()
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in ms:
			var xf := _rel_xform(mi, g)
			var c := mi.duplicate() as MeshInstance3D
			c.transform = xf
			src.add_child(c)
			var b := xf * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		inst.free()
		# Centre it, 1 m diameter, axle along X. The axle is the thinnest side of the wheel's box,
		# the diameter the largest (the old code divided by the box height, which in the 405's
		# frame is the tyre width: huge flat discs lying on their side).
		var sz := box.size
		var turn := Basis.IDENTITY
		if sz.y < sz.x and sz.y < sz.z:
			turn = Basis(Vector3.BACK, PI * 0.5)   # axle Y -> X
		elif sz.z < sz.x and sz.z < sz.y:
			turn = Basis(Vector3.UP, PI * 0.5)     # axle Z -> X
		var k := 1.0 / maxf(maxf(sz.x, sz.y), maxf(sz.z, 0.001))
		var fit := Transform3D(turn.scaled(Vector3.ONE * k), turn * (-box.get_center() * k))
		src.set_meta("width", minf(minf(sz.x, sz.y), sz.z) * k)
		for c in src.get_children():
			(c as Node3D).transform = fit * (c as Node3D).transform
		_wheel_src = src
	var r: float = m["wheel_r"]
	var L: float = m["len"]
	var W: float = m["wid"]
	var axles: Array = m.get("axles", [-L * 0.31, L * 0.31])
	var track: float = m.get("track", W * 0.5 - 0.17)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var holder := Node3D.new()
		holder.name = "Wheel%d" % spin.size()
		holder.position = Vector3(corner.x * track, r, axles[0] if corner.y < 0.0 else axles[1])
		var w := _wheel_src.duplicate() as Node3D
		w.scale = Vector3.ONE * (2.0 * r)
		if m.has("tyre_w"):  # the 405 rim is wider than Tara's tyre: narrow it so it stays inside the arch
			w.scale.x = float(m["tyre_w"]) / maxf(float(_wheel_src.get_meta("width")), 0.01)
		if corner.x > 0.0:
			w.rotation.y += PI
		holder.add_child(w)
		root.add_child(holder)
		spin.append({"node": holder, "base": holder.transform, "axis": Vector3.RIGHT, "centre": Vector3.ZERO,
			"front": corner.y < 0.0, "up": Vector3.UP})

## Turns the model's own wheels by `angle` radians (accumulated roll).
## `steer_angle` (radians about the car's up axis) turns the front wheels.
static func roll_wheels(visual: Node3D, angle: float, steer_angle := 0.0) -> void:
	if visual == null or not visual.has_meta("spin"):
		return
	for w: Dictionary in visual.get_meta("spin"):
		var base: Transform3D = w["base"]
		var c: Vector3 = w["centre"]
		var b := Basis(w["axis"], angle)
		var t := base * Transform3D(b, c - b * c)
		if w.get("front", false) and absf(steer_angle) > 0.0001:
			# steer about the up axis in the parent frame, through the wheel centre
			var pc := base * c
			var s := Basis(w["up"], steer_angle)
			t = Transform3D(s, pc - s * pc) * t
		(w["node"] as Node3D).transform = t

static func _is_wheel(n: Node) -> bool:
	var low := String(n.name).to_lower()
	return low.contains("wheel") or low.begins_with("tire")

## Collects the model's wheels (a mesh or a group named Wheel*/Tire*), outermost match only.
## A match that holds all four wheels (Pride's "_WheelMesh": its box is long, not round) is split
## into its children, one wheel each; rolling it as one spun all four round the car's centre.
static func _find_wheels(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Node3D and _is_wheel(c):
			_add_wheel(c as Node3D, out, true)
		else:
			_find_wheels(c, out)

static func _add_wheel(group: Node3D, out: Array, may_split: bool) -> void:
	var ms: Array = []
	_meshes(group, ms)
	var wb := AABB()
	var first := true
	for mi: MeshInstance3D in ms:
		var box: AABB = (mi.get_aabb() if mi == group else _rel_xform(mi, group) * mi.get_aabb())
		wb = box if first else wb.merge(box)
		first = false
	if first:
		return
	var dims := [wb.size.x, wb.size.y, wb.size.z]
	dims.sort()
	if dims[2] > 1.6 * dims[1]:
		# not one round wheel: several wheels in one node, or a strip of details
		if may_split:
			for c in group.get_children():
				if c is Node3D:
					_add_wheel(c as Node3D, out, false)
		return
	# Axle = thinnest axis of the wheel's box, through its centre.
	var axis := Vector3.RIGHT
	if wb.size.y < wb.size.x and wb.size.y < wb.size.z:
		axis = Vector3.UP
	elif wb.size.z < wb.size.x and wb.size.z < wb.size.y:
		axis = Vector3.BACK
	out.append({"node": group, "base": group.transform, "axis": axis, "centre": wb.get_center()})
