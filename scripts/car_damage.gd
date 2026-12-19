class_name CarDamage
extends RefCounted
## v9 gate 1: real dents. The car's body mesh (shared by every car of its model) is copied for the hit
## car and the vertices around the impact point are pushed inward. From damage stage 2 the lamp glass
## near the hit is split off into its own surface with a dark cracked material: that light is broken.

static var _broken_lamp: StandardMaterial3D

static func broken_lamp_mat() -> StandardMaterial3D:
	if _broken_lamp:
		return _broken_lamp
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	img.fill(Color(0.10, 0.10, 0.11))
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var c := Vector2(64, 64)
	for k in 14:   # radial cracks from a hit point, each with a kink
		var p := c
		var a := rng.randf() * TAU
		for i in 70:
			if i % 18 == 17:
				a += rng.randf_range(-0.6, 0.6)
			p += Vector2.from_angle(a)
			img.set_pixel(int(p.x) & 127, int(p.y) & 127, Color(0.62, 0.64, 0.66))
	var m := StandardMaterial3D.new()
	m.resource_name = "car_broken_lamp"
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 2.5
	m.roughness = 0.35
	m.metallic = 0.2
	_broken_lamp = m
	return m

## Push the body in around world point `hit` toward `inward` by `depth` metres (smooth falloff over
## `radius` metres). `break_lamp` also breaks the lamp glass within reach (v9; v9.3 uses break_headlight).
## v9.3 speed: the car's vertex arrays are read once and kept with a 0.4 m grid of vertex indices, so a hit
## only visits the vertices in the cells round it instead of every vertex of the body.
const CELL := 0.4

static var _shared := {}   # body mesh (shared by a model) -> {"arrays", "mats", "grid"}, built once

## Reads a model's body mesh once (arrays and the grid); main calls it while the loading screen is up.
static func prewarm(mesh: ArrayMesh) -> Dictionary:
	var id := mesh.get_instance_id()
	if _shared.has(id):
		return _shared[id]
	var arrays := []
	var mats := []
	var grid := {}
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		arrays.append(a)
		mats.append(mesh.surface_get_material(s))
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in v.size():
			var k := Vector3i(floori(v[i].x / CELL), floori(v[i].y / CELL), floori(v[i].z / CELL))
			if not grid.has(k):
				grid[k] = PackedInt32Array()
			var l: PackedInt32Array = grid[k]
			l.append((s << 20) | i)
			grid[k] = l
	_shared[id] = {"arrays": arrays, "mats": mats, "grid": grid}
	return _shared[id]

## This car's own copy of the arrays (copy-on-write: only the surfaces a dent touches are copied).
static func _cache(mi: MeshInstance3D) -> Dictionary:
	if mi.has_meta("dent_cache"):
		return mi.get_meta("dent_cache")
	var sh := prewarm(mi.get_meta("orig_mesh"))
	var arrays := []
	for a: Array in sh["arrays"]:
		arrays.append(a.duplicate())
	var c := {"arrays": arrays, "mats": sh["mats"], "grid": sh["grid"], "mesh": mi.mesh}
	mi.set_meta("dent_cache", c)
	return c

static func dent(mi: MeshInstance3D, hit: Vector3, inward: Vector3, depth: float, radius: float, break_lamp: bool) -> int:
	var mesh := mi.mesh as ArrayMesh
	if mesh == null:
		return 0
	if not mi.has_meta("orig_mesh"):
		mi.set_meta("orig_mesh", mesh)
	var xf := mi.global_transform
	var inv := xf.affine_inverse()
	var hp := inv * hit
	var dir := (inv.basis * inward)
	dir.y = 0.0
	dir = dir.normalized()
	var sc := xf.basis.get_scale().x
	var r := radius / sc
	var dep := depth / sc
	var t0 := Time.get_ticks_usec()
	var c := _cache(mi)
	var t1 := Time.get_ticks_usec()
	var arrays: Array = c["arrays"]
	var grid: Dictionary = c["grid"]
	var verts := []
	for a in arrays:
		verts.append(a[Mesh.ARRAY_VERTEX])
	var moved := 0
	var touched := {}
	var n := ceili(r / CELL)
	var c0 := Vector3i(floori(hp.x / CELL), floori(hp.y / CELL), floori(hp.z / CELL))
	for x in range(c0.x - n, c0.x + n + 1):
		for y in range(c0.y - n, c0.y + n + 1):
			for z in range(c0.z - n, c0.z + n + 1):
				var k := Vector3i(x, y, z)
				if not grid.has(k):
					continue
				for code: int in grid[k]:
					var si := code >> 20
					var i := code & 0xFFFFF
					var v: PackedVector3Array = verts[si]
					var d := v[i].distance_to(hp)
					if d < r:
						var f := 1.0 - d / r
						v[i] += dir * dep * f * f
						verts[si] = v
						moved += 1
						touched[si] = true
	for si in touched:
		(arrays[si] as Array)[Mesh.ARRAY_VERTEX] = verts[si]
	var overrides := []
	for s in mesh.get_surface_count():
		overrides.append(mi.get_surface_override_material(s))
	var out := ArrayMesh.new()
	for s in arrays.size():
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays[s])
		out.surface_set_material(s, c["mats"][s])
	# surfaces split off later (cracked glass, broken lamp) live after the cached ones: keep them
	for s in range(arrays.size(), mesh.get_surface_count()):
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s))
		out.surface_set_material(s, mesh.surface_get_material(s))
	var t2 := Time.get_ticks_usec()
	mi.mesh = out
	c["mesh"] = out
	if OS.has_environment("SAYEH_DEBUG"):
		print("DENT cache %.2f ms, move+rebuild %.2f ms, moved %d" % [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, moved])
	for s in overrides.size():
		if overrides[s]:
			mi.set_surface_override_material(s, overrides[s])
	return moved

static func restore(mi: MeshInstance3D) -> void:
	if mi == null or not mi.has_meta("orig_mesh"):
		return
	var overrides := []
	for s in mi.mesh.get_surface_count():
		overrides.append(mi.get_surface_override_material(s))
	mi.mesh = mi.get_meta("orig_mesh")
	mi.remove_meta("orig_mesh")
	if mi.has_meta("dent_cache"):
		mi.remove_meta("dent_cache")
	for s in mi.mesh.get_surface_count():
		if s < overrides.size() and overrides[s]:
			mi.set_surface_override_material(s, overrides[s])

# ---- v9.3: stage 2 cracks the windscreen and kills one headlight, for every model.

static var _crack: StandardMaterial3D

static func cracked_glass_mat() -> StandardMaterial3D:
	if _crack:
		return _crack
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.16, 0.18, 0.20, 0.55))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for hub in [Vector2(70, 150), Vector2(180, 90)]:
		for k in 18:   # star cracks with kinks, white lines
			var p: Vector2 = hub
			var a := rng.randf() * TAU
			for i in 110:
				if i % 20 == 19:
					a += rng.randf_range(-0.7, 0.7)
				p += Vector2.from_angle(a)
				img.set_pixel(int(p.x) & 255, int(p.y) & 255, Color(0.92, 0.94, 0.96, 0.95))
		for r in [10.0, 22.0, 38.0]:   # rings round the hit
			for i in 90:
				var q: Vector2 = hub + Vector2.from_angle(i * TAU / 90.0 + rng.randf() * 0.05) * r
				img.set_pixel(int(q.x) & 255, int(q.y) & 255, Color(0.85, 0.87, 0.9, 0.85))
	var m := StandardMaterial3D.new()
	m.resource_name = "car_cracked_glass"
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.9
	m.roughness = 0.15
	m.metallic = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_crack = m
	return m

static func _is_glass(mat: Material) -> bool:
	if mat == null:
		return false
	var n := mat.resource_name.to_lower()
	if n.contains("glass") or n.contains("window") or n.contains("jelo") or n.contains("panjare"):
		return true
	return mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
		and not n.contains("shadow") and not n.contains("light") and not n.contains("lamp")

static func _is_lamp(mat: Material) -> bool:
	if mat == null:
		return false
	var n := mat.resource_name.to_lower()
	return n.begins_with("car_flat_lamp") or n.contains("headl") or (n.contains("light") and not n.contains("brake") and not n.contains("reverse") and not n.contains("tail"))

## Moves the triangles of surfaces matching `pick` (material test) whose centre and normal pass `want`
## into their own surface with material `to`. Returns the number of triangles moved.
static func _split_off(mi: MeshInstance3D, pick: Callable, want: Callable, to: Material) -> int:
	var mesh := mi.mesh as ArrayMesh
	if mesh == null:
		return 0
	if not mi.has_meta("orig_mesh"):
		mi.set_meta("orig_mesh", mesh)
	var overrides := []
	for s in mesh.get_surface_count():
		overrides.append(mi.get_surface_override_material(s))
	var out := ArrayMesh.new()
	var extra := []
	var moved := 0
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var mat := mesh.surface_get_material(s)
		if pick.call(mat):
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var nrm: PackedVector3Array = a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if idx.is_empty():
				for i in v.size():
					idx.append(i)
			var keep := PackedInt32Array()
			var gone := PackedInt32Array()
			for t in range(0, idx.size() - 2, 3):
				var cc := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
				var nn := (v[idx[t + 1]] - v[idx[t]]).cross(v[idx[t + 2]] - v[idx[t]]).normalized()
				if not nrm.is_empty():
					nn = (nrm[idx[t]] + nrm[idx[t + 1]] + nrm[idx[t + 2]]).normalized()
				var dst := gone if want.call(cc, nn) else keep
				dst.append(idx[t]); dst.append(idx[t + 1]); dst.append(idx[t + 2])
			if not gone.is_empty():
				moved += gone.size() / 3
				var b := a.duplicate()
				b[Mesh.ARRAY_INDEX] = gone
				b[Mesh.ARRAY_COLOR] = null
				extra.append(b)
				if keep.is_empty():
					keep = PackedInt32Array([0, 0, 0])
				a[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(s, mat)
	for b in extra:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
		out.surface_set_material(out.get_surface_count() - 1, to)
	mi.mesh = out
	for s in overrides.size():
		if overrides[s]:
			mi.set_surface_override_material(s, overrides[s])
	return moved

## The windscreen: glass in the front half, high up, facing forward and up. Returns triangles cracked.
static func crack_windscreen(mi: MeshInstance3D, box: AABB) -> int:
	var y_min := box.position.y + box.size.y * 0.5
	var n0 := _split_off(mi, _is_glass, func(c: Vector3, n: Vector3) -> bool:
		return c.z < box.get_center().z and c.y > y_min and absf(n.z) > 0.25 and absf(n.y) > 0.15, cracked_glass_mat())
	if n0 > 0:
		return n0
	# no glass material (the 405's windows are painted into its plastic texture, the Pride's glass is
	# not part of the drawn body): the sloped panel above the bonnet, between the pillars, any material
	var y_ws := box.position.y + box.size.y * 0.62
	var z0 := box.position.z + box.size.z * 0.22
	return _split_off(mi, func(m: Material) -> bool: return m != null and not m.has_meta("paint") and not m.resource_name.contains("Shadow") \
			and not m.resource_name.begins_with("car_flat_lamp") and not m.resource_name.contains("Body") and not m.resource_name.contains("paint"),
		func(c: Vector3, n: Vector3) -> bool:
			return c.z > z0 and c.z < box.get_center().z and c.y > y_ws and absf(c.x) < box.size.x * 0.40 and absf(n.z) > 0.3 and absf(n.y) > 0.2,
		cracked_glass_mat())

## The headlight on `side` (-1 left, +1 right): lamp material in the front fifth of the car, on that side.
static func break_headlight(mi: MeshInstance3D, box: AABB, side: float) -> int:
	var z_max := box.position.z + box.size.z * 0.2
	return _split_off(mi, _is_lamp, func(c: Vector3, _n: Vector3) -> bool:
		return c.z < z_max and c.x * side > box.size.x * 0.12 and c.y < box.position.y + box.size.y * 0.75, broken_lamp_mat())
