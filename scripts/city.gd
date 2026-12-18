class_name City
extends RefCounted
## Ground, Azadi park, the ring road, the avenues and the city around them.

const SEG := 128

static func build(root: Node3D) -> void:
	var st := SurfaceTool.new()   # far ground
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walk := SurfaceTool.new()
	walk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grass := SurfaceTool.new()
	grass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	# City ground, reaching under the mountains
	MeshKit.quad(st, Vector3(-40000, -0.3, -26000), Vector3(40000, -0.3, -26000), Vector3(40000, -0.3, 12000),
		Vector3(-40000, -0.3, 12000), Vector3.UP, Color(0.62, 0.58, 0.52))
	# Park (grass) with a lighter stone ring at its edge
	_disc(grass, -3.0, 0.03, Color(0.62, 0.72, 0.52))
	_ring(walk, -3.0, 0.0, 0.04, Color(1.0, 0.97, 0.90))
	# Ring road and outer sidewalk
	_ring(road, 0.0, Geo.ROAD_W, 0.02, Color(0.85, 0.85, 0.85))
	_ring(walk, Geo.ROAD_W, Geo.ROAD_W + Geo.WALK_W, 0.15, Color(0.95, 0.92, 0.88))
	_ring(paint, Geo.ROAD_W - 0.3, Geo.ROAD_W, 0.16, Color(0.85, 0.85, 0.82))
	# Lane dashes
	for lane in [Geo.ROAD_W / 3.0, Geo.ROAD_W * 2.0 / 3.0]:
		var n := 220
		for k in n:
			if k % 2 == 1:
				continue
			var a0 := TAU * k / n
			var a1 := TAU * (k + 0.55) / n
			var p0 := Geo.ring_point(a0, lane - 0.12); var p1 := Geo.ring_point(a1, lane - 0.12)
			var q0 := Geo.ring_point(a0, lane + 0.12); var q1 := Geo.ring_point(a1, lane + 0.12)
			var y := Vector3(0, 0.045, 0)
			MeshKit.quad(paint, p0 + y, p1 + y, q1 + y, q0 + y, Vector3.UP, Color(0.9, 0.9, 0.88))
	# Avenues (asphalt beyond the ring)
	for deg in Geo.AVENUES:
		var a := deg_to_rad(deg)
		var dir := Vector3(cos(a), 0, -sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var start := Geo.ring_point(a, Geo.ROAD_W - 2.0)
		var end := start + dir * Geo.AVENUE_LEN
		var hw := Geo.AVENUE_W * 0.5
		var y1 := Vector3(0, 0.025, 0)
		MeshKit.quad(road, start - side * hw + y1, end - side * hw + y1, end + side * hw + y1, start + side * hw + y1, Vector3.UP, Color(0.85, 0.85, 0.85))
		# median strip with a row of small trees later
		MeshKit.quad(walk, start - side * 1.2 + y1 * 4 + dir * 12, end - side * 1.2 + y1 * 4, end + side * 1.2 + y1 * 4, start + side * 1.2 + y1 * 4 + dir * 12, Vector3.UP, Color(1.0, 0.97, 0.92))
		for s in [-1.0, 1.0]:
			var w0 = start + side * s * hw + dir * 6.0
			var w1 = end + side * s * hw
			var w2 = end + side * s * (hw + 6.0)
			var w3 = start + side * s * (hw + 6.0) + dir * 6.0
			MeshKit.quad(walk, w0 + y1 * 6, w1 + y1 * 6, w2 + y1 * 6, w3 + y1 * 6, Vector3.UP, Color(0.95, 0.92, 0.88))
		for k in range(4, int(Geo.AVENUE_LEN / 6.0), 2):
			for s in [-1.0, 1.0]:
				var c = start + dir * (k * 6.0) + side * s * (hw * 0.5)
				var e := dir * 1.6
				var w := side * 0.12
				MeshKit.quad(paint, c - e - w + y1 * 2, c + e - w + y1 * 2, c + e + w + y1 * 2, c - e + w + y1 * 2, Vector3.UP, Color(0.9, 0.9, 0.88))
	# Park footpaths: a cross and an inner oval
	_ring(walk, -40.0, -36.0, 0.05, Color(1.0, 0.97, 0.90))
	for deg in [0.0, 90.0]:
		var a := deg_to_rad(deg)
		var d := Vector3(cos(a), 0, -sin(a))
		var sd := Vector3(-d.z, 0, d.x)
		var len := Geo.PARK_RX if deg == 0.0 else Geo.PARK_RZ
		var y2 := Vector3(0, 0.05, 0)
		MeshKit.quad(walk, -d * len - sd * 3 + y2, d * len - sd * 3 + y2, d * len + sd * 3 + y2, -d * len + sd * 3 + y2, Vector3.UP, Color(1.0, 0.97, 0.90))
	_ground_part(root, st, MeshKit.ground_mat("aerial_rocks_02", 60.0, 0.95, false), "Ground")
	_ground_part(root, road, MeshKit.ground_mat("muse_asphalt", 7.0, 0.9), "Road")
	_ground_part(root, walk, MeshKit.ground_mat("muse_sidewalk", 2.4, 0.85), "Walk")
	_ground_part(root, grass, MeshKit.ground_mat("leafy_grass", 3.0, 0.95, false), "Grass")
	_ground_part(root, paint, MeshKit.material(0.7), "Paint")
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var wb := WorldBoundaryShape3D.new()
	floor_shape.shape = wb
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	_buildings(root)
	_trees(root)
	_lamps(root)

static func _ground_part(root: Node3D, st: SurfaceTool, mat: Material, nm: String) -> void:
	var mi := MeshKit.mesh_instance(st, mat)
	mi.name = nm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

static func _disc(st: SurfaceTool, grow: float, y: float, col: Color) -> void:
	var c := Vector3(0, y, 0)
	for k in SEG:
		var a0 := TAU * k / SEG
		var a1 := TAU * (k + 1) / SEG
		MeshKit.tri(st, c, Geo.ring_point(a0, grow) + c, Geo.ring_point(a1, grow) + c, Vector3.UP, col)

static func _ring(st: SurfaceTool, g0: float, g1: float, y: float, col: Color) -> void:
	var up := Vector3(0, y, 0)
	for k in SEG:
		var a0 := TAU * k / SEG
		var a1 := TAU * (k + 1) / SEG
		MeshKit.quad(st, Geo.ring_point(a0, g0) + up, Geo.ring_point(a1, g0) + up, Geo.ring_point(a1, g1) + up,
			Geo.ring_point(a0, g1) + up, Vector3.UP, col)

## Tint (rgb) and facade texture (a: 0 = beige stone/plaster, 0.5 = brick, 1 = grey plaster).
const FACADES := [
	Color(1.00, 0.96, 0.88, 0.0), Color(0.92, 0.86, 0.76, 0.0), Color(1.0, 0.95, 0.90, 0.5), Color(0.95, 0.95, 0.95, 1.0),
	Color(0.85, 0.80, 0.74, 0.5), Color(1.00, 0.98, 0.92, 0.0), Color(0.80, 0.72, 0.66, 0.5), Color(0.88, 0.90, 0.92, 1.0),
]

static func _buildings(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1357
	var xforms: Array[Transform3D] = []
	var cols: Array[Color] = []
	var body := StaticBody3D.new()
	body.name = "Buildings"
	root.add_child(body)
	# Front row facing the square
	var a := 0.0
	while a < TAU:
		var grow := Geo.ROAD_W + Geo.WALK_W + 26.0
		var p := Geo.ring_point(a, grow)
		var radius := p.length()
		var w := rng.randf_range(18.0, 34.0)
		if not Geo.near_avenue(a, Geo.AVENUE_W * 0.5 + 10.0 + w * 0.5, radius):
			var d := rng.randf_range(14.0, 22.0)
			var h := rng.randf_range(8.0, 18.0)
			var out := Vector3(p.x / pow(Geo.PARK_RX + grow, 2), 0, p.z / pow(Geo.PARK_RZ + grow, 2)).normalized()
			var centre := p + out * (d * 0.5)
			var basis := Basis.looking_at(-out, Vector3.UP)
			var t := Transform3D(basis.scaled(Vector3(w, h, d)), centre + Vector3(0, h * 0.5, 0))
			xforms.append(t)
			cols.append(FACADES[rng.randi() % FACADES.size()])
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(w, h, d)
			cs.shape = shape
			cs.transform = Transform3D(basis, centre + Vector3(0, h * 0.5, 0))
			body.add_child(cs)
		a += (w + 3.0) / maxf(radius, 1.0)
	# Rows along the avenues
	for deg in Geo.AVENUES:
		var ang := deg_to_rad(deg)
		var dir := Vector3(cos(ang), 0, -sin(ang))
		var side := Vector3(-dir.z, 0, dir.x)
		var start := Geo.ring_point(ang, Geo.ROAD_W + Geo.WALK_W + 14.0)
		for s in [-1.0, 1.0]:
			var along := 0.0
			while along < Geo.AVENUE_LEN - 20.0:
				var w := rng.randf_range(16.0, 30.0)
				var d := rng.randf_range(14.0, 22.0)
				var h := rng.randf_range(12.0, 42.0)
				var centre = start + dir * (along + w * 0.5) + side * s * (Geo.AVENUE_W * 0.5 + 7.0 + d * 0.5)
				var basis := Basis.looking_at(-side * s, Vector3.UP)
				xforms.append(Transform3D(basis.scaled(Vector3(w, h, d)), centre + Vector3(0, h * 0.5, 0)))
				cols.append(FACADES[rng.randi() % FACADES.size()])
				if along < 260.0:
					var cs := CollisionShape3D.new()
					var shape := BoxShape3D.new()
					shape.size = Vector3(w, h, d)
					cs.shape = shape
					cs.transform = Transform3D(basis, centre + Vector3(0, h * 0.5, 0))
					body.add_child(cs)
				along += w + rng.randf_range(2.0, 10.0)
	# The rest of Tehran out to the horizon: blocks on a loose grid
	for i in range(-60, 61):
		for j in range(-70, 45):
			var x := i * 55.0 + rng.randf_range(-12, 12)
			var z := j * 55.0 + rng.randf_range(-12, 12)
			var ex := x / (Geo.PARK_RX + 120.0)
			var ez := z / (Geo.PARK_RZ + 120.0)
			if ex * ex + ez * ez < 2.2:
				continue
			if (absf(z) < 60.0 and absf(x) < Geo.AVENUE_LEN + 260.0) or (absf(x) < 60.0 and absf(z) < Geo.AVENUE_LEN + 240.0):
				continue
			if absf(x) < Geo.AVENUE_LEN + 200.0 and absf(z) < Geo.AVENUE_LEN + 200.0 and (absf(z) < 110.0 or absf(x) < 110.0):
				continue
			var dist := sqrt(x * x + z * z)
			if rng.randf() < clampf((dist - 1500.0) / 4000.0, 0.0, 0.7):
				continue
			var w := rng.randf_range(20.0, 40.0)
			var d := rng.randf_range(18.0, 36.0)
			var h := rng.randf_range(8.0, 28.0) * clampf(dist / 900.0, 0.45, 1.0)
			if rng.randf() < 0.04 and dist > 900.0:
				h = rng.randf_range(45.0, 110.0)
				w = minf(w, 30.0)
				d = minf(d, 30.0)
			var basis := Basis(Vector3.UP, rng.randf_range(-0.12, 0.12))
			xforms.append(Transform3D(basis.scaled(Vector3(w, h, d)), Vector3(x, h * 0.5, z)))
			cols.append(FACADES[rng.randi() % FACADES.size()])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	mm.mesh = bm
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
		mm.set_instance_color(k, cols[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "CityBlocks"
	mmi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/facade.gdshader")
	mat.set_shader_parameter("tex_stone", load("res://assets/tex/beige_wall_001_diff.jpg"))
	mat.set_shader_parameter("tex_brick", load("res://assets/tex/red_brick_03_diff.jpg"))
	mat.set_shader_parameter("tex_plaster", load("res://assets/tex/grey_plaster_diff.jpg"))
	mat.set_shader_parameter("nor_stone", load("res://assets/tex/beige_wall_001_nor.jpg"))
	mat.set_shader_parameter("nor_brick", load("res://assets/tex/red_brick_03_nor.jpg"))
	mat.set_shader_parameter("nor_plaster", load("res://assets/tex/grey_plaster_nor.jpg"))
	mmi.material_override = mat
	root.add_child(mmi)

static func _tree_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.12
	trunk.bottom_radius = 0.2
	trunk.height = 3.0
	trunk.radial_segments = 6
	trunk.rings = 1
	var ta := trunk.get_mesh_arrays()
	var tv: PackedVector3Array = ta[Mesh.ARRAY_VERTEX]
	for k in tv.size():
		tv[k] += Vector3(0, 1.5, 0)
	ta[Mesh.ARRAY_VERTEX] = tv
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ta)
	# Crown: three lumpy spheres merged into one surface
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.9
	for blob in [[Vector3(0, 4.4, 0), 2.1], [Vector3(0.9, 3.8, 0.5), 1.5], [Vector3(-0.8, 3.9, -0.6), 1.6]]:
		var sm := SphereMesh.new()
		sm.radius = blob[1]
		sm.height = blob[1] * 1.8
		sm.radial_segments = 10
		sm.rings = 6
		var a := sm.get_mesh_arrays()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for k in v.size():
			v[k] = v[k] * (1.0 + 0.22 * noise.get_noise_3dv(v[k] * 1.3)) + blob[0]
		a[Mesh.ARRAY_VERTEX] = v
		var tmp := ArrayMesh.new()
		tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		st.append_from(tmp, 0, Transform3D.IDENTITY)
	st.generate_normals()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	mesh.surface_set_material(0, MeshKit.plain(Color(0.30, 0.22, 0.16), 0.9))
	var leaves := MeshKit.tex_mat("leafy_grass", 1.6, 0.9, false)
	leaves.vertex_color_use_as_albedo = false
	leaves.albedo_color = Color(0.55, 0.75, 0.45)
	mesh.surface_set_material(1, leaves)
	return mesh

static func _trees(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2468
	var pts: Array[Vector3] = []
	for k in 150:
		var ang := rng.randf() * TAU
		var g := rng.randf_range(-34.0, -6.0)
		var p := Geo.ring_point(ang, g)
		if p.length() < 52.0:
			continue
		if absf(p.x) < 6.0 or absf(p.z) < 6.0:
			continue
		if Geo.off_sightline(p) < 16.0:
			continue
		pts.append(p)
	for deg in Geo.AVENUES:
		var a := deg_to_rad(deg)
		var dir := Vector3(cos(a), 0, -sin(a))
		var start := Geo.ring_point(a, Geo.ROAD_W + 16.0)
		var k := 0.0
		while k < Geo.AVENUE_LEN - 30.0:
			pts.append(start + dir * k)
			k += 14.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tree_mesh()
	mm.instance_count = pts.size()
	for k in pts.size():
		var s := rng.randf_range(0.8, 1.3)
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), pts[k]))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Trees"
	mmi.multimesh = mm
	root.add_child(mmi)

static func _lamps(root: Node3D) -> void:
	# Poly Haven street_lamp_01 (CC0), one every ~10 degrees along the outer kerb
	var scene: PackedScene = load("res://assets/models/street_lamp_01/street_lamp_01.gltf")
	var n := 44
	for row in [-1.5, Geo.ROAD_W + Geo.WALK_W - 1.2]:
		for k in n:
			var a := TAU * (k + 0.5 * float(row > 0.0)) / n
			var p := Geo.ring_point(a, row)
			if row > 0.0 and Geo.near_avenue(a, Geo.AVENUE_W * 0.5 + 2.0, p.length()):
				continue
			if row < 0.0 and (absf(p.x) < 5.0 or absf(p.z) < 5.0):
				continue
			var lamp := scene.instantiate() as Node3D
			root.add_child(lamp)
			var inward := -Vector3(p.x, 0, p.z).normalized()
			lamp.global_transform = Transform3D(Basis.looking_at(inward, Vector3.UP).scaled(Vector3.ONE * 1.25), p + Vector3(0, 0.15, 0))
