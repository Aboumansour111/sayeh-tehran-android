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
## `radius` metres). `break_lamp` also breaks the lamp glass within reach.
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
	var overrides := []
	for s in mesh.get_surface_count():
		overrides.append(mi.get_surface_override_material(s))
	var out := ArrayMesh.new()
	var extra := []   # [arrays, material] of broken lamp pieces, added after the original surfaces
	var moved := 0
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in v.size():
			var d := v[i].distance_to(hp)
			if d < r:
				var k := 1.0 - d / r
				v[i] += dir * dep * k * k
				moved += 1
		a[Mesh.ARRAY_VERTEX] = v
		var mat := mesh.surface_get_material(s)
		if break_lamp and mat and mat.resource_name.begins_with("car_flat_lamp"):
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if idx.is_empty():
				for i in v.size():
					idx.append(i)
			var keep := PackedInt32Array()
			var gone := PackedInt32Array()
			for t in range(0, idx.size() - 2, 3):
				var cc := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
				var dst := gone if cc.distance_to(hp) < r * 1.4 else keep
				dst.append(idx[t]); dst.append(idx[t + 1]); dst.append(idx[t + 2])
			if not gone.is_empty():
				var b := a.duplicate()
				b[Mesh.ARRAY_INDEX] = gone
				b[Mesh.ARRAY_COLOR] = null
				extra.append(b)
				if keep.is_empty():
					keep = PackedInt32Array([0, 0, 0])   # a surface may not be empty
				a[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(s, mat)
	for b in extra:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
		out.surface_set_material(out.get_surface_count() - 1, broken_lamp_mat())
	mi.mesh = out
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
	for s in mi.mesh.get_surface_count():
		if s < overrides.size() and overrides[s]:
			mi.set_surface_override_material(s, overrides[s])
