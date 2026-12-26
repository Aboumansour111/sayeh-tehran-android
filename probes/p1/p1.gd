extends Node3D
## P1 probe: draws one engine feature at a time, 20 frames each, and writes each step to
## user://p1_trace.txt (flushed). After a crash, the next start shows the last step reached in big text.

const TRACE := "user://p1_trace.txt"
var _f: FileAccess
var _lbl: Label
var _t0 := 0

func _mark(s: String) -> void:
	_f.store_line("%d ms %s" % [Time.get_ticks_msec() - _t0, s])
	_f.flush()
	print("P1 ", s)
	_lbl.text = _head + "\nمرحله: " + s

var _head := ""

func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	var prev := ""
	if FileAccess.file_exists(TRACE):
		var t := FileAccess.get_file_as_string(TRACE).strip_edges()
		if t != "" and not t.ends_with("ALL OK"):
			var l := t.split("\n")
			prev = "اجرای قبلی بسته شد. آخرین مرحلهٔ موفق:\n" + l[l.size() - 1]
	_f = FileAccess.open(TRACE, FileAccess.WRITE)
	var layer := CanvasLayer.new()
	add_child(layer)
	_lbl = Label.new()
	_lbl.add_theme_font_override("font", load("res://Vazirmatn-Bold.ttf"))
	_lbl.add_theme_font_size_override("font_size", 30)
	_lbl.add_theme_color_override("font_color", Color.YELLOW)
	_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	_lbl.add_theme_constant_override("outline_size", 8)
	_lbl.position = Vector2(20, 20)
	_lbl.size = Vector2(1240, 680)
	_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layer.add_child(_lbl)
	var vi := Engine.get_version_info()
	_head = "کاوشی P1 | گودو %s | %s\nGPU: %s | %s" % [vi.get("string", "?"), OS.get_model_name(),
		RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()]
	if prev != "":
		_head = prev + "\n\n" + _head
	_mark("1 text (2D)")
	await _frames()
	var cam := Camera3D.new()
	cam.position = Vector3(0, 2, 6)
	add_child(cam)
	cam.look_at(Vector3.ZERO)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.3, 0.4, 0.6)
	add_child(env)
	var unsh := StandardMaterial3D.new()
	unsh.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	unsh.albedo_color = Color.RED
	_cube(Vector3(-2, 0, 0), unsh)
	_mark("2 first 3D frame: unshaded cube, color background")
	await _frames()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Color.WHITE
	_cube(Vector3(0, 0, 0), lit)
	_mark("3 lit cube + sun")
	await _frames()
	var tex := StandardMaterial3D.new()
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	img.fill(Color.GREEN)
	img.generate_mipmaps()
	tex.albedo_texture = ImageTexture.create_from_image(img)
	_cube(Vector3(2, 0, 0), tex)
	_mark("4 textured cube (mipmaps)")
	await _frames()
	var mm := MultiMeshInstance3D.new()
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.mesh = BoxMesh.new()
	m.instance_count = 50
	for i in 50:
		m.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.2), Vector3(i * 0.3 - 7, -1.5, -2)))
		m.set_instance_color(i, Color(randf(), randf(), randf()))
	mm.multimesh = m
	mm.material_override = lit
	add_child(mm)
	_mark("5 multimesh 50 boxes")
	await _frames()
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nuniform vec4 tint : source_color = vec4(1.0, 0.6, 0.2, 1.0);\nvoid fragment() { ALBEDO = tint.rgb * (0.5 + 0.5 * UV.x); ROUGHNESS = 0.4; METALLIC = 0.2; }\n"
	sm.shader = sh
	_cube(Vector3(0, 2, 0), sm)
	_mark("6 custom spatial shader")
	await _frames()
	var trans := StandardMaterial3D.new()
	trans.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trans.albedo_color = Color(0.6, 0.8, 1.0, 0.4)
	trans.metallic = 0.8
	trans.roughness = 0.1
	_cube(Vector3(-2, 2, 0), trans)
	_mark("7 transparent glass cube")
	await _frames()
	sun.shadow_enabled = true
	_mark("8 sun shadow on")
	await _frames()
	env.environment.fog_enabled = true
	env.environment.fog_density = 0.01
	_mark("9 fog on")
	await _frames()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.sky = sky
	env.environment.background_mode = Environment.BG_SKY
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_mark("10 procedural sky + sky reflections")
	await _frames()
	get_viewport().msaa_3d = Viewport.MSAA_2X
	_mark("11 MSAA 2x")
	await _frames()
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	get_viewport().scaling_3d_scale = 0.6
	_mark("12 3D render scale 0.6")
	await _frames()
	env.environment.adjustment_enabled = true
	env.environment.adjustment_saturation = 1.1
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_mark("13 adjustment + filmic tonemap")
	await _frames()
	_mark("ALL OK")
	_lbl.text = _head + "\n\nهمهٔ مراحل اجرا شد (ALL OK)"

func _cube(p: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.material_override = mat
	mi.position = p
	add_child(mi)

func _frames() -> void:
	for i in 20:
		await get_tree().process_frame
