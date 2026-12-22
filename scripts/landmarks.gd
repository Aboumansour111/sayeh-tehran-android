class_name Landmarks
extends RefCounted
## Azadi Tower, Milad Tower and the Alborz range, built in code.

const MARBLE := Color(1.0, 0.98, 0.94)  # tints the owner's travertine texture
const TILE := Color(0.20, 0.47, 0.52)
const DARK := Color(0.16, 0.20, 0.24)

# --- Azadi Tower -------------------------------------------------------------
# Wide facades (63 m) face east and west; the great arch runs east-west, the small arches north-south.
# hz = half extent along z (wide), hx = half extent along x, az = half-width of the great arch, bx = small arch.

static func _hz(y: float) -> float:
	return 14.0 + 17.5 * pow(maxf(0.0, 1.0 - y / 30.0), 1.7)

static func _hx(y: float) -> float:
	return 10.5 + 10.5 * pow(maxf(0.0, 1.0 - y / 30.0), 1.7)

static func _az(y: float) -> float:
	return 11.5 * pow(maxf(0.0, 1.0 - y / 23.0), 0.55)

static func _bx(y: float) -> float:
	return 7.0 * pow(maxf(0.0, 1.0 - y / 15.0), 0.55)

static func azadi_tower_coded() -> Node3D:
	var root := Node3D.new()
	root.name = "AzadiTower"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0.8
	# Plaza podium
	MeshKit.box(st, Vector3(-34, 0, -44), Vector3(34, base, 44), Color(0.82, 0.80, 0.74))
	MeshKit.box(st, Vector3(-36, 0, -46), Vector3(36, base * 0.5, 46), Color(0.74, 0.72, 0.66))
	var levels: Array[float] = []
	var y := 0.0
	while y < 30.0:
		levels.append(y)
		y += 1.0
	levels.append(30.0)
	for extra in [15.0, 23.0]:
		if not levels.has(extra):
			levels.append(extra)
	levels.sort()
	for i in levels.size() - 1:
		var y0: float = levels[i]
		var y1: float = levels[i + 1]
		var rects0 := _sections(y0, y1, y0)
		var rects1 := _sections(y0, y1, y1)
		for k in rects0.size():
			MeshKit.loft(st, rects0[k], y0 + base, rects1[k], y1 + base, MARBLE, TILE)
	# Upper block and crown
	var tiers := [
		[30.0, 36.0, 14.0, 13.2, 10.5, 10.0],
		[36.0, 39.5, 13.2, 11.5, 10.0, 8.8],
		[39.5, 44.0, 11.5, 4.5, 8.8, 3.6],
	]
	for t in tiers:
		var r0 := Vector4(-t[4], t[4], -t[2], t[2])
		var r1 := Vector4(-t[5], t[5], -t[3], t[3])
		MeshKit.loft(st, r0, t[0] + base, r1, t[1] + base, MARBLE, MARBLE)
	MeshKit.cap(st, Vector4(-3.6, 3.6, -4.5, 4.5), 44.0 + base, true, MARBLE)
	# A band of turquoise tiles and a row of small arched windows on the upper block
	for sx in [-1.0, 1.0]:
		var x = sx * 10.45
		MeshKit.quad(st, Vector3(x + sx * 0.08, 30.2 + base, -13.8), Vector3(x + sx * 0.08, 30.2 + base, 13.8),
			Vector3(x + sx * 0.08, 31.0 + base, 13.8), Vector3(x + sx * 0.08, 31.0 + base, -13.8), Vector3(sx, 0, 0), TILE)
		for w in 7:
			var zc := -10.5 + w * 3.5
			MeshKit.quad(st, Vector3(x + sx * 0.1, 32.0 + base, zc - 0.8), Vector3(x + sx * 0.1, 32.0 + base, zc + 0.8),
				Vector3(x + sx * 0.1, 34.8 + base, zc + 0.8), Vector3(x + sx * 0.1, 34.8 + base, zc - 0.8), Vector3(sx, 0, 0), DARK)
	for sz in [-1.0, 1.0]:
		var z = sz * 13.95
		for w in 5:
			var xc := -7.0 + w * 3.5
			MeshKit.quad(st, Vector3(xc - 0.8, 32.0 + base, z + sz * 0.1), Vector3(xc + 0.8, 32.0 + base, z + sz * 0.1),
				Vector3(xc + 0.8, 34.8 + base, z + sz * 0.1), Vector3(xc - 0.8, 34.8 + base, z + sz * 0.1), Vector3(0, 0, sz), DARK)
	var mi := MeshKit.mesh_instance(st, MeshKit.tex_mat("muse_travertine", 4.0, 0.6))
	mi.name = "TowerMesh"
	root.add_child(mi)
	# Collision: four legs and the podium
	var body := StaticBody3D.new()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(12.0, 30.0, 16.0)
			cs.shape = shape
			cs.position = Vector3(sx * 14.0, 15.0, sz * 22.0)
			body.add_child(cs)
	root.add_child(body)
	return root

## Cross-sections of the tower between y0 and y1, evaluated at height h. Same count for both ends.
static func _sections(y0: float, y1: float, h: float) -> Array[Vector4]:
	var hz := _hz(h); var hx := _hx(h); var az := _az(h); var bx := _bx(h)
	var out: Array[Vector4] = []
	if y1 <= 15.0:
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var xa = bx * sx; var xb = hx * sx
				var za = az * sz; var zb = hz * sz
				out.append(Vector4(minf(xa, xb), maxf(xa, xb), minf(za, zb), maxf(za, zb)))
	elif y1 <= 23.0:
		for sz in [-1.0, 1.0]:
			var za = az * sz; var zb = hz * sz
			out.append(Vector4(-hx, hx, minf(za, zb), maxf(za, zb)))
	else:
		out.append(Vector4(-hx, hx, -hz, hz))
	return out

# --- Milad Tower -------------------------------------------------------------

static func milad_tower_coded() -> Node3D:
	var root := Node3D.new()
	root.name = "MiladTower"
	var concrete := MeshKit.plain(Color(0.88, 0.87, 0.84), 0.6)
	concrete.rim_enabled = true
	concrete.rim = 0.3
	var glass := MeshKit.plain(Color(0.30, 0.45, 0.58), 0.12, 0.6)
	var dark := MeshKit.plain(Color(0.25, 0.27, 0.30), 0.5, 0.2)
	var parts := [
		# [y_centre, height, top_r, bottom_r, material]
		[10.0, 20.0, 34.0, 52.0, concrete],
		[24.0, 8.0, 22.0, 34.0, glass],
		[150.0, 248.0, 9.0, 15.0, concrete],
		[256.0, 10.0, 24.0, 12.0, concrete],
		[266.0, 10.0, 34.0, 24.0, concrete],
		[278.0, 14.0, 36.0, 34.0, glass],
		[287.5, 5.0, 36.0, 36.0, dark],
		[294.0, 8.0, 30.0, 36.0, glass],
		[300.5, 5.0, 22.0, 30.0, concrete],
		[307.0, 8.0, 16.0, 20.0, glass],
		[314.0, 6.0, 8.0, 16.0, concrete],
		[365.0, 96.0, 1.0, 4.0, concrete],
		[414.0, 2.0, 0.3, 1.0, MeshKit.plain(Color(0.9, 0.2, 0.15), 0.5, 0.0, Color(1.0, 0.2, 0.1))],
	]
	for p in parts:
		var cm := CylinderMesh.new()
		cm.height = p[1]
		cm.top_radius = p[2]
		cm.bottom_radius = p[3]
		cm.radial_segments = 40
		cm.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = p[4]
		mi.position.y = p[0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	# four buttress fins at the base of the shaft
	for k in 4:
		var bm := BoxMesh.new()
		bm.size = Vector3(4.0, 60.0, 30.0)
		var fin := MeshInstance3D.new()
		fin.mesh = bm
		fin.material_override = concrete
		fin.position = Vector3(0, 40.0, 0)
		fin.rotation.y = k * PI * 0.5 + PI * 0.25
		fin.translate_object_local(Vector3(0, 0, 18.0))
		fin.scale = Vector3(1, 1, 1)
		root.add_child(fin)
	return root

# --- Alborz ------------------------------------------------------------------

static func alborz() -> MeshInstance3D:
	var noise := FastNoiseLite.new()
	noise.seed = 1404
	noise.frequency = 0.00022
	noise.fractal_octaves = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 161
	var nz := 34
	var x0 := -40000.0; var x1 := 40000.0
	var z0 := -8000.0; var z1 := -22000.0
	for j in nz:
		for i in nx:
			var x := lerpf(x0, x1, float(i) / (nx - 1))
			var z := lerpf(z0, z1, float(j) / (nz - 1))
			var t := clampf((-z - 8000.0) / 8000.0, 0.0, 1.0)
			var ridge := 1.0 - absf(noise.get_noise_2d(x, z))
			var h := 2800.0 * smoothstep(0.0, 1.0, t) * (0.55 + 0.6 * ridge) + 220.0 * noise.get_noise_2d(x * 4.0, z * 4.0)
			if j == 0:
				h = -5.0
			var col: Color
			var snow := smoothstep(2250.0, 2700.0, h + 250.0 * noise.get_noise_2d(x * 6.0, z * 6.0))
			var earth := Color(0.95, 0.72, 0.52).lerp(Color(0.80, 0.66, 0.55), clampf(h / 1800.0, 0.0, 1.0))
			col = earth.lerp(Color(0.95, 0.96, 0.99), snow)
			st.set_color(col)
			st.set_uv(Vector2(i, j))
			st.add_vertex(Vector3(x, h, z))
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			# rows go north (more negative z) as j grows; clockwise from above = front face up
			st.add_index(a); st.add_index(c); st.add_index(b)
			st.add_index(b); st.add_index(c); st.add_index(d)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Alborz"
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/mountain.gdshader")
	m.set_shader_parameter("rock", load("res://assets/tex/aerial_rocks_02_diff.jpg"))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# --- Real models (Sketchfab, CC-BY; see CREDITS.md) ---------------------------

static func _all_meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_all_meshes(c, out)

## Loads a glTF scene and fits it: `height` metres tall, centred on X/Z, base at y = `base_y`,
## long horizontal axis turned to Z when `long_z`.
static func _fit_model(path: String, height: float, base_y: float, long_z: bool) -> Node3D:
	var holder := Node3D.new()
	var pivot := Node3D.new()
	holder.add_child(pivot)
	var inst: Node3D = (load(path) as PackedScene).instantiate()
	pivot.add_child(inst)
	var ms: Array = []
	_all_meshes(inst, ms)
	var aabb := AABB()
	var first := true
	for mi: MeshInstance3D in ms:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var t := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != pivot:
			if cur is Node3D:
				t = (cur as Node3D).transform * t
			cur = cur.get_parent()
		var box := t * mi.get_aabb()
		aabb = box if first else aabb.merge(box)
		first = false
	var k := height / maxf(aabb.size.y, 0.001)
	var turn := 0.0
	if long_z and aabb.size.x > aabb.size.z:
		turn = PI * 0.5
	pivot.scale = Vector3.ONE * k
	pivot.rotation.y = turn
	var c := aabb.get_center()
	var off := Basis(Vector3.UP, turn) * Vector3(-c.x, 0.0, -c.z) * k
	pivot.position = Vector3(off.x, base_y - aabb.position.y * k, off.z)
	return holder

## The model's baked stone reads grey-brown; swap its textured materials for the travertine tint shader.
static func _whiten(model: Node3D) -> void:
	var sh: Shader = load("res://shaders/travertine_tint.gdshader")
	var ms: Array = []
	_all_meshes(model, ms)
	for mi: MeshInstance3D in ms:
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as StandardMaterial3D
			if src == null or src.albedo_texture == null:
				continue
			var m := ShaderMaterial.new()
			m.shader = sh
			m.set_shader_parameter("albedo_tex", src.albedo_texture)
			m.set_shader_parameter("base_color", src.albedo_color)
			if src.normal_enabled and src.normal_texture != null:
				m.set_shader_parameter("normal_tex", src.normal_texture)
				m.set_shader_parameter("use_normal", true)
			mi.set_surface_override_material(s, m)

static func azadi_tower() -> Node3D:
	var root := Node3D.new()
	root.name = "AzadiTower"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0.8
	# Travertine plaza podium
	MeshKit.box(st, Vector3(-34, 0, -44), Vector3(34, base, 44), Color(0.96, 0.94, 0.90))
	MeshKit.box(st, Vector3(-36, 0, -46), Vector3(36, base * 0.5, 46), Color(0.90, 0.88, 0.84))
	var pod := MeshKit.mesh_instance(st, MeshKit.tex_mat("muse_travertine", 3.0, 0.6))
	pod.name = "Podium"
	root.add_child(pod)
	# v9.5 A2: the model's flat underside (1,600 vertices within 5 cm of its lowest point) lay exactly on
	# the podium top and z-fought with it, which read as a jagged edge round the base; sunk 6 cm.
	var tower := _fit_model("res://assets/models/azadi_tower.glb", 45.0, base - 0.06, true)
	tower.name = "TowerModel"
	_whiten(tower)
	root.add_child(tower)
	var body := StaticBody3D.new()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(12.0, 30.0, 16.0)
			cs.shape = shape
			cs.position = Vector3(sx * 14.0, 15.0, sz * 22.0)
			body.add_child(cs)
	root.add_child(body)
	# The 0.8 m podium stops cars (cars can now cross the soft flower beds into the park). Cars only:
	# people walk up it (Player lifts itself onto the top).
	var pod_body := StaticBody3D.new()
	pod_body.name = "PodiumWall"
	pod_body.collision_layer = City.LAYER_KERB
	pod_body.collision_mask = 0
	var pcs := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(72.0, 1.0, 92.0)
	pcs.shape = pbox
	pcs.position.y = 0.5
	pod_body.add_child(pcs)
	root.add_child(pod_body)
	return root

static func milad_tower() -> Node3D:
	var root := _fit_model("res://assets/models/milad_tower.glb", 435.0, 0.0, false)
	root.name = "MiladTower"
	return root

## Owner's Muse Alborz painting (alpha already cut) round the whole horizon. Phase 10h (owner, build
## 178: the range stopped on the right and a flat cream wall showed): one ring mesh (one draw call)
## of radius RING_R that main keeps centred on the camera, so its edge is never seen. Full height in
## the north (the Alborz), easing down to low hills in the other directions; the painting repeats
## every RING_SPAN degrees with its highest peak due north.
const RING_R := 2600.0
const RING_H := 1200.0
const RING_SPAN := 90.0
static func alborz_backdrop() -> Node3D:
	var root := Node3D.new()
	root.name = "Alborz"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 96
	var prev := {}
	for i in N + 1:
		var deg := -180.0 + 360.0 * i / N
		var a := deg_to_rad(deg)
		var dir := Vector3(sin(a), 0.0, -cos(a))   # 0 deg is north (-z)
		var k := 1.0 - smoothstep(60.0, 115.0, absf(deg))
		var h := RING_H * lerpf(0.28, 1.0, k)
		var u := deg / RING_SPAN + 0.5
		var cur := {"b": dir * RING_R + Vector3(0, -40.0, 0), "t": dir * RING_R + Vector3(0, h - 40.0, 0), "u": u}
		if not prev.is_empty():
			for v in [[prev["t"], prev["u"], 0.0], [cur["t"], cur["u"], 0.0], [cur["b"], cur["u"], 1.0],
					[prev["t"], prev["u"], 0.0], [cur["b"], cur["u"], 1.0], [prev["b"], prev["u"], 1.0]]:
				st.set_uv(Vector2(v[1], v[2]))
				st.add_vertex(v[0])
		prev = cur
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/sky/muse_alborz.png")
	m.texture_repeat = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.97, 0.93, 0.90)
	m.disable_receive_shadows = true
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0
	root.add_child(mi)
	return root
