class_name City
extends RefCounted
## Ground, Azadi park, the ring road, the avenues and the city around them.

const SEG := 128
## Physics layers: 1 world (walls, trunks, poles), 2 cars, 4 player,
## 8 car-only walls (the tower podium; kerbs are no longer walls), 16 tree crowns (camera only).
const LAYER_KERB := 8
const LAYER_CROWN := 16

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
	# open at the avenue mouths (the sidewalk used to run across them, so the road looked like pavement)
	_ring(walk, Geo.ROAD_W, Geo.ROAD_W + Geo.WALK_W, 0.15, Color(0.95, 0.92, 0.88), true)
	_ring(paint, Geo.ROAD_W - 0.3, Geo.ROAD_W, 0.16, Color(0.85, 0.85, 0.82), true)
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
	# v9.3 gate 3: paved city ground between the streamed blocks (dirt read as desert between streets)
	_ground_part(root, st, MeshKit.ground_mat("muse_sidewalk", 4.0, 0.92, false), "Ground")
	_ground_part(root, road, MeshKit.ground_mat("muse_asphalt", 7.0, 0.9), "Road")
	_ground_part(root, walk, MeshKit.ground_mat("muse_sidewalk", 2.4, 0.85), "Walk")
	var gm := MeshKit.ground_mat("muse_grass", 6.0, 0.95, false)
	gm.set_shader_parameter("patchy", true)   # v9.5 A5: lighter, patchy park grass
	gm.set_shader_parameter("lift", 1.18)
	_ground_part(root, grass, gm, "Grass")
	_ground_part(root, paint, MeshKit.material(0.7), "Paint")
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var wb := WorldBoundaryShape3D.new()
	floor_shape.shape = wb
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	_flowers(root)
	# v8: no invisible kerb walls any more. Kerbs are mountable bumps and the flower beds slow a car
	# down (Main.surface_at, Car.drive); only the tower podium stops cars (Landmarks).
	_buildings(root)
	_trees(root)
	_lamps(root)

## Invisible kerb walls (0.5 m high, cars only): the park edge, the outer sidewalk of the ring
## (open at the avenue mouths), both sidewalks of every avenue and its planted median.
## Phone test: cars drove over kerbs, flower beds and through the median trees.
static func _kerbs(root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Kerbs"
	body.collision_layer = LAYER_KERB
	body.collision_mask = 0
	root.add_child(body)
	const N := 256
	for ring in [[-0.2, false], [Geo.ROAD_W + 0.2, true]]:
		var g: float = ring[0]
		for k in N:
			var a0 := TAU * k / N
			var a1 := TAU * (k + 1) / N
			var p0 := Geo.ring_point(a0, g)
			var p1 := Geo.ring_point(a1, g)
			if ring[1] and (Geo.near_avenue(a0, Geo.AVENUE_W * 0.5, p0.length()) or Geo.near_avenue(a1, Geo.AVENUE_W * 0.5, p1.length())):
				continue
			_wall(body, p0, p1, 0.4)
	for deg in Geo.AVENUES:
		var a := deg_to_rad(deg)
		var dir := Vector3(cos(a), 0, -sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var start := Geo.ring_point(a, Geo.ROAD_W - 2.0)
		var end := start + dir * Geo.AVENUE_LEN
		var hw := Geo.AVENUE_W * 0.5
		for sg in [-1.0, 1.0]:
			_wall(body, start + dir * 2.0 + side * sg * (hw + 0.2), end + side * sg * (hw + 0.2), 0.4)
		_wall(body, start + dir * 12.0, end, 2.4)  # median with flowers and chenars

## One box between a and b on the ground, `thick` metres wide and 0.5 m high.
static func _wall(body: StaticBody3D, a: Vector3, b: Vector3, thick: float) -> void:
	var d := b - a
	d.y = 0.0
	var len := d.length()
	if len < 0.01:
		return
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(thick, 0.5, len + 0.1)
	cs.shape = box
	cs.transform = Transform3D(Basis.looking_at(d / len, Vector3.UP), (a + b) * 0.5 + Vector3(0, 0.25, 0))
	body.add_child(cs)

## Flower beds from the owner's Muse strip texture (top half low hedge, bottom half petunias):
## one bed along the park edge inside the stone ring, one down each avenue median.
static func _flowers(root: Node3D) -> void:
	const TILE := 6.0  # metres of bed per texture repeat (texture is 4:1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := Vector3(0, 0.06, 0)
	var g0 := -4.6
	var g1 := -3.0
	var u := 0.0
	for k in SEG:
		var a0 := TAU * k / SEG
		var a1 := TAU * (k + 1) / SEG
		var p0 := Geo.ring_point(a0, g0) + y; var p1 := Geo.ring_point(a1, g0) + y
		var q0 := Geo.ring_point(a0, g1) + y; var q1 := Geo.ring_point(a1, g1) + y
		var du := p0.distance_to(p1) / TILE
		_uv_quad(st, p0, p1, q1, q0, Vector2(u, 0.0), Vector2(u + du, 0.0), Vector2(u + du, 1.0), Vector2(u, 1.0))
		u += du
	for deg in Geo.AVENUES:
		var a := deg_to_rad(deg)
		var dir := Vector3(cos(a), 0, -sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var start := Geo.ring_point(a, Geo.ROAD_W - 2.0) + dir * 14.0
		var end := Geo.ring_point(a, Geo.ROAD_W - 2.0) + dir * (Geo.AVENUE_LEN - 2.0)
		var ym := Vector3(0, 0.13, 0)
		var len := start.distance_to(end) / TILE
		# flowers only (lower half of the strip) on the narrow median
		_uv_quad(st, start - side * 0.8 + ym, end - side * 0.8 + ym, end + side * 0.8 + ym, start + side * 0.8 + ym,
			Vector2(0, 0.5), Vector2(len, 0.5), Vector2(len, 1.0), Vector2(0, 1.0))
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/tex/muse_flowers_diff.jpg")
	m.roughness = 0.95
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "Flowers"
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

static func _uv_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	for v in [[a, ua], [b, ub], [c, uc], [a, ua], [c, uc], [d, ud]]:
		st.set_normal(Vector3.UP)
		st.set_uv(v[1])
		st.add_vertex(v[0])

static func _ground_part(root: Node3D, st: SurfaceTool, mat: Material, nm: String) -> void:
	var mi := MeshKit.mesh_instance(st, mat)
	mi.name = nm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	# v9.3 part C: the square on the minimap render layer
	var col := {"Road": Streamer.MAP_ROAD, "Walk": Streamer.MAP_WALK, "Grass": Streamer.MAP_GRASS}
	if col.has(nm):
		Streamer.map_twin(mi, col[nm])

static func _disc(st: SurfaceTool, grow: float, y: float, col: Color) -> void:
	var c := Vector3(0, y, 0)
	for k in SEG:
		var a0 := TAU * k / SEG
		var a1 := TAU * (k + 1) / SEG
		MeshKit.tri(st, c, Geo.ring_point(a0, grow) + c, Geo.ring_point(a1, grow) + c, Vector3.UP, col)

static func _ring(st: SurfaceTool, g0: float, g1: float, y: float, col: Color, gap_avenues := false) -> void:
	var up := Vector3(0, y, 0)
	var n := SEG * 2 if gap_avenues else SEG
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		if gap_avenues:
			var r0 := Geo.ring_point(a0, g0).length()
			var r1 := Geo.ring_point(a1, g0).length()
			if Geo.near_avenue(a0, Geo.AVENUE_W * 0.5, r0) or Geo.near_avenue(a1, Geo.AVENUE_W * 0.5, r1):
				continue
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
			var t := Transform3D(basis * Basis.from_scale(Vector3(w, h, d)), centre + Vector3(0, h * 0.5, 0))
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
				xforms.append(Transform3D(basis * Basis.from_scale(Vector3(w, h, d)), centre + Vector3(0, h * 0.5, 0)))
				cols.append(FACADES[rng.randi() % FACADES.size()])
				if along < 260.0:
					var cs := CollisionShape3D.new()
					var shape := BoxShape3D.new()
					shape.size = Vector3(w, h, d)
					cs.shape = shape
					cs.transform = Transform3D(basis, centre + Vector3(0, h * 0.5, 0))
					body.add_child(cs)
				along += w + rng.randf_range(2.0, 10.0)
	# v9.3 gate 3: the loose grid of far blocks ("rest of Tehran") is gone; the real streets and their
	# blocks come tile by tile from the Streamer (assets/map, tools/build_map.py).
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = unit_box()
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "CityBlocks_near"
	mmi.multimesh = mm
	mmi.material_override = facade_mat()
	root.add_child(mmi)
	var tw := MultiMeshInstance3D.new()
	tw.multimesh = mm
	tw.layers = Streamer.MAP_LAYER
	tw.material_override = Streamer.flat(Streamer.MAP_BLOCK)
	tw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tw)

static var _facade: ShaderMaterial
static var _box: BoxMesh
## The facade atlas material shared by the square's blocks and every streamed tile.
static func facade_mat() -> ShaderMaterial:
	if _facade == null:
		_facade = ShaderMaterial.new()
		_facade.shader = load("res://shaders/facade_atlas.gdshader")
		for i in 4:
			_facade.set_shader_parameter("fac%d" % i, MeshKit.mipped("res://assets/tex/facade_%d.jpg" % i))   # F3: mipmaps
		_facade.set_shader_parameter("tex_roof", load("res://assets/tex/grey_plaster_diff.jpg"))
	return _facade

static func unit_box() -> BoxMesh:
	if _box == null:
		_box = BoxMesh.new()
	return _box

## Left and right edge (0..1 across the card) of the crown's opaque pixels in ten bands, top first.
const CROWN_BANDS := [Vector2(0.17, 0.74), Vector2(0.064, 0.865), Vector2(0.01, 0.955), Vector2(0.0, 0.985),
	Vector2(0.0, 1.0), Vector2(0.01, 0.981), Vector2(0.056, 0.942), Vector2(0.066, 0.895), Vector2(0.154, 0.725),
	Vector2(0.377, 0.58)]

static func _tree_mesh() -> ArrayMesh:
	# Chenar (Oriental plane) from the owner's Muse reference sheet: two crossed alpha cards
	# plus a third at 45 degrees so the crown reads from every side. 15 m tall, about 14 m wide.
	var h := 15.0
	var w := h * 760.0 / 818.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ang in [0.0, PI * 0.5, PI * 0.25, PI * 0.75]:
		var r := Vector3(cos(ang), 0, sin(ang)) * (w * 0.5)
		# Up-facing normal: with CULL_DISABLED the back face flips a side normal,
		# which lit the two halves of a crossed card differently (visible seam).
		var n := Vector3.UP
		var p0 := -r; var p1 := r
		# Stage 2 (alpha overdraw): each card is ten horizontal strips cut to the crown's opaque width
		# in that band (measured from chenar_front.png), 24% less transparent area to shade.
		for b in CROWN_BANDS.size():
			var lr: Vector2 = CROWN_BANDS[b]
			var v0 := float(b) / CROWN_BANDS.size()
			var v1 := float(b + 1) / CROWN_BANDS.size()
			var a0 := p0.lerp(p1, lr.x); var a1 := p0.lerp(p1, lr.y)
			var y0 := Vector3(0, h * (1.0 - v1), 0); var y1 := Vector3(0, h * (1.0 - v0), 0)
			var quad := [[a0 + y0, Vector2(lr.x, v1)], [a1 + y0, Vector2(lr.y, v1)], [a1 + y1, Vector2(lr.y, v0)],
				[a0 + y0, Vector2(lr.x, v1)], [a1 + y1, Vector2(lr.y, v0)], [a0 + y1, Vector2(lr.x, v0)]]
			for v in quad:
				st.set_normal(n)
				st.set_uv(v[1])
				st.add_vertex(v[0])
	var mesh := st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foliage_card.gdshader")
	m.set_shader_parameter("albedo_tex", load("res://assets/props/chenar_near.png"))   # v9.3: mipmapped copy
	mesh.surface_set_material(0, m)
	return mesh

## Tapered 10-sided trunk, 4.5 m (in the 15 m card's scale), bark texture wrapped twice around.
static func _trunk_mesh() -> ArrayMesh:
	const SIDES := 10
	var h := 4.5
	var r0 := 0.42
	var r1 := 0.26
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SIDES:
		var a0 := TAU * i / SIDES
		var a1 := TAU * (i + 1) / SIDES
		var u0 := 2.0 * i / SIDES
		var u1 := 2.0 * (i + 1) / SIDES
		var d0 := Vector3(cos(a0), 0, sin(a0)); var d1 := Vector3(cos(a1), 0, sin(a1))
		var b0 := d0 * r0; var b1 := d1 * r0
		var t0 := d0 * r1 + Vector3(0, h, 0); var t1 := d1 * r1 + Vector3(0, h, 0)
		for v in [[b0, d0, Vector2(u0, 1.5)], [t1, d1, Vector2(u1, 0)], [b1, d1, Vector2(u1, 1.5)],
				[b0, d0, Vector2(u0, 1.5)], [t0, d0, Vector2(u0, 0)], [t1, d1, Vector2(u1, 0)]]:
			st.set_normal(v[1])
			st.set_uv(v[2])
			st.add_vertex(v[0])
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/tex/chenar_bark.jpg")   # Phase 9e: mottled plane-tree bark
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mesh.surface_set_material(0, m)
	return mesh

const TREE_CELL := 72.0
const IMPOSTOR_FROM := 60.0

## One upright card for a far chenar (turned to the camera by its shader), the crown texture at 256 px.
static func _impostor_mesh() -> ArrayMesh:
	var h := 15.0
	var w := h * 760.0 / 818.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var q := [[Vector3(-w * 0.5, 0, 0), Vector2(0, 1)], [Vector3(w * 0.5, 0, 0), Vector2(1, 1)], [Vector3(w * 0.5, h, 0), Vector2(1, 0)],
		[Vector3(-w * 0.5, 0, 0), Vector2(0, 1)], [Vector3(w * 0.5, h, 0), Vector2(1, 0)], [Vector3(-w * 0.5, h, 0), Vector2(0, 0)]]
	for v in q:
		st.set_normal(Vector3.UP)
		st.set_uv(v[1])
		st.add_vertex(v[0])
	var mesh := st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foliage_impostor.gdshader")
	# 256 px copy made offline (tools/dev/make_chenar_far.py): leaf colour bled into the clear pixels so
	# the small mip levels do not turn dark at the edges
	m.set_shader_parameter("albedo_tex", load("res://assets/props/chenar_far.png"))
	mesh.surface_set_material(0, m)
	# the card turns: give it a box that holds it in every direction
	mesh.custom_aabb = AABB(Vector3(-w * 0.5, 0, -w * 0.5), Vector3(w, h, w))
	return mesh

## Phase 8 (owner: "every tree looks the same"): one chenar varies per instance without new textures.
## Height and width scale apart, a slight lean, a mirrored crown on half of them (negative x scale; the
## cards are double sided), and an instance colour the foliage shaders read: r = leaf tint (yellow-green
## .. blue-green), g = brightness, b = mirror flag for the camera-facing far card.
static func tree_variant(rng: RandomNumberGenerator, at: Vector3, s0: float, s1: float) -> Array:
	var s := rng.randf_range(s0, s1)
	var sw := s * rng.randf_range(0.82, 1.18)
	var sh := s * rng.randf_range(0.85, 1.28)
	var mirror := rng.randf() < 0.5
	var b := Basis(Vector3.UP, rng.randf() * TAU)
	b = Basis(Vector3(1, 0, 0), rng.randf_range(-0.05, 0.05)) * b
	b = Basis(Vector3(0, 0, 1), rng.randf_range(-0.05, 0.05)) * b
	b = b * Basis.from_scale(Vector3(-sw if mirror else sw, sh, sw))
	var col := Color(rng.randf(), rng.randf(), 1.0 if mirror else 0.0, 1.0)
	return [Transform3D(b, at), col]

static func tree_multimesh(mesh: Mesh, list: Array) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.mesh = mesh
	m.instance_count = list.size()
	for i in list.size():
		m.set_instance_transform(i, list[i][0])
		m.set_instance_color(i, list[i][1])
	return m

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
	# v9.3 (owner's phone: park view 21 FPS, GPU bound by leaf overdraw): trees are grouped in 72 m
	# cells. Each cell draws its full crowns (four crossed cards) only up to IMPOSTOR_FROM metres; beyond
	# that one camera-facing card per tree from a 256 px copy of the crown texture takes over. Trunks
	# stop at 110 m. Visibility ranges work per drawn instance, so the cells are what make this per tree.
	var xfs: Array = []
	for k in pts.size():
		xfs.append(tree_variant(rng, pts[k], 0.55, 0.85))
	var near_mesh := _tree_mesh()
	var far_mesh := _impostor_mesh()
	var trunk_mesh := _trunk_mesh()
	var cells := {}
	for k in xfs.size():
		var o: Vector3 = (xfs[k][0] as Transform3D).origin
		var key := Vector2i(floori(o.x / TREE_CELL), floori(o.z / TREE_CELL))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(xfs[k])
	var trees_root := Node3D.new()
	trees_root.name = "Trees"
	root.add_child(trees_root)
	var trunks_root := Node3D.new()
	trunks_root.name = "Trunks"
	root.add_child(trunks_root)
	for key in cells:
		var list: Array = cells[key]
		for part in [["Near", near_mesh, 0.0, IMPOSTOR_FROM], ["Far", far_mesh, IMPOSTOR_FROM, 0.0], ["Trunk", trunk_mesh, 0.0, 110.0]]:
			var m := tree_multimesh(part[1], list)
			var mi := MultiMeshInstance3D.new()
			mi.name = "%s_%d_%d" % [part[0], key.x, key.y]
			mi.multimesh = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if part[0] == "Far" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			# the cell's centre is up to ~34 m from its farthest tree: ranges are from the cell's box
			if part[2] > 0.0:
				mi.visibility_range_begin = part[2]
				mi.visibility_range_begin_margin = 6.0
			if part[3] > 0.0:
				mi.visibility_range_end = part[3]
				mi.visibility_range_end_margin = 6.0
			(trunks_root if part[0] == "Trunk" else trees_root).add_child(mi)
	var mm := MultiMesh.new()   # transforms only, for the collision shapes below
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = xfs.size()
	for k in xfs.size():
		mm.set_instance_transform(k, xfs[k][0])
	# Solid trunks (cars and people stop) and a crown sphere only the camera arm sees,
	# so the chase camera pulls in instead of passing through the leaf cards.
	var trunks := StaticBody3D.new()
	trunks.name = "TrunkBodies"
	root.add_child(trunks)
	var crowns := StaticBody3D.new()
	crowns.name = "CrownBodies"
	crowns.collision_layer = LAYER_CROWN
	crowns.collision_mask = 0
	root.add_child(crowns)
	for k in pts.size():
		var t := mm.get_instance_transform(k)
		var sc := absf(t.basis.get_scale().y)   # 10by: a mirrored tree gave a negative radius (phone log)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.42 * sc
		cyl.height = 4.5 * sc
		cs.shape = cyl
		cs.position = t.origin + Vector3(0, cyl.height * 0.5, 0)
		trunks.add_child(cs)
		var cc := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 4.6 * sc
		cc.shape = sph
		cc.position = t.origin + Vector3(0, 9.8 * sc, 0)
		crowns.add_child(cc)

static func _lamps(root: Node3D) -> void:
	# Poly Haven street_lamp_01 (CC0), one every ~10 degrees along the outer kerb.
	# Drawn as MultiMeshes (one per lamp mesh) instead of 80+ separate scenes: far fewer draw calls.
	var scene: PackedScene = load("res://assets/models/street_lamp_01/street_lamp_01.gltf")
	var proto := scene.instantiate() as Node3D
	var parts: Array = []
	_collect_meshes(proto, Transform3D.IDENTITY, parts)
	var xs: Array[Transform3D] = []
	var n := 44
	for row in [-1.5, Geo.ROAD_W + Geo.WALK_W - 1.2]:
		for k in n:
			var a := TAU * (k + 0.5 * float(row > 0.0)) / n
			var p := Geo.ring_point(a, row)
			if row > 0.0 and Geo.near_avenue(a, Geo.AVENUE_W * 0.5 + 2.0, p.length()):
				continue
			if row < 0.0 and (absf(p.x) < 5.0 or absf(p.z) < 5.0):
				continue
			var inward := -Vector3(p.x, 0, p.z).normalized()
			xs.append(Transform3D(Basis.looking_at(inward, Vector3.UP).scaled(Vector3.ONE * 1.25), p + Vector3(0, 0.15, 0)))
	for part in parts:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part[0]
		mm.instance_count = xs.size()
		for k in xs.size():
			mm.set_instance_transform(k, xs[k] * (part[1] as Transform3D))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Lamps"
		mmi.multimesh = mm
		root.add_child(mmi)
	proto.free()
	# Solid poles (cars and people stop at them)
	var poles := StaticBody3D.new()
	poles.name = "LampPoles"
	root.add_child(poles)
	for x in xs:
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.2
		cyl.height = 4.8
		cs.shape = cyl
		cs.position = x.origin + Vector3(0, 2.4, 0)
		poles.add_child(cs)

static func _collect_meshes(n: Node, xf: Transform3D, out: Array) -> void:
	var here := xf
	if n is Node3D:
		here = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		out.append([(n as MeshInstance3D).mesh, here])
	for c in n.get_children():
		_collect_meshes(c, here, out)
