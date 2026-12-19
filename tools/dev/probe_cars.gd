extends SceneTree
## Dev probe (not used by the game): prints each car model's size in root space and, for the Pride,
## the root-space box of its separate door meshes before the body merge.
func _init() -> void:
	for model in ["pride", "405", "samand", "tara"]:
		var m: Dictionary = CarModels.MODELS[model]
		var inst: Node3D = CarModels._scene(m["file"]).instantiate()
		var meshes: Array = []
		CarModels._meshes(inst, meshes)
		var boxes := {}
		var all := AABB()
		var first := true
		for mi: MeshInstance3D in meshes:
			var b := CarModels._rel_xform(mi, inst) * mi.get_aabb()
			all = b if first else all.merge(b)
			first = false
			for key in ["Door_Left", "Glass_FL", "Door_Right", "Hood", "Glass_F_", "Glass_Lights_FL", "Seats"]:
				if String(mi.name).begins_with(key):
					boxes[key] = boxes[key].merge(b) if boxes.has(key) else b
		print(model, " raw box ", all)
		for k in boxes:
			print("  ", k, " ", boxes[k])
		inst.free()
	quit()
