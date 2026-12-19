extends SceneTree
## Dev probe: the merged body's surfaces per model (material, transparency, triangle count, box).
func _init() -> void:
	for model in ["pride", "405", "samand", "tara"]:
		var v := CarModels.build(model, Color.WHITE)
		root.add_child(v)
		var mi := v.get_node("Body") as MeshInstance3D
		print(model, " box ", v.get_meta("box"))
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var a := mi.mesh.surface_get_arrays(s)
			var vv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bb := AABB(vv[0], Vector3.ZERO)
			for p in vv:
				bb = bb.expand(p)
			var tr := -1
			var tex := false
			if m is BaseMaterial3D:
				tr = (m as BaseMaterial3D).transparency
				tex = (m as BaseMaterial3D).albedo_texture != null
			print("  ", s, " ", m.resource_name if m else "-", " transp=", tr, " tex=", tex, " verts=", vv.size(), " box=", bb)
	quit()
