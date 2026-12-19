extends SceneTree
## Dev probe (not used by the game): each model with its driver's door open, seen from the front-left.
func _init() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	w.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.6, 0.65)
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	w.add_child(env)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.current = true
	await process_frame
	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp/doors"
	DirAccess.make_dir_recursive_absolute(dir)
	for model in ["pride", "405", "samand", "tara"]:
		var v := CarModels.build(model, Color(0.7, 0.72, 0.74))
		w.add_child(v)
		var e: Dictionary = CarModels._bodies[model]
		print(model, " box ", e["box"], " L ", e.get("door_L", {}).get("box"), " hinge ", e.get("door_L", {}).get("hinge"))
		CarModels.set_door(v, "L", 1.0)
		for view in [["fl", Vector3(-3.4, 1.5, -2.2)], ["rl", Vector3(-3.0, 1.4, 2.4)]]:
			cam.global_position = view[1]
			cam.look_at(Vector3(-0.6, 0.6, 0), Vector3.UP)
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%s.png" % [dir, model, view[0]])
		v.queue_free()
		await process_frame
	quit()
