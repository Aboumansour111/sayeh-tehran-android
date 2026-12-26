extends Node3D
## Godot 4.8 migration probe P5 (round 2): P1 (empty project) ran on the owner's Adreno 710, P2-P4 (the
## game) died after "tex mehrabad_glass_base.png", in the first 3D frames. This draws the game's own
## materials one at a time (each custom shader, skinned people, particles, billboard/rim/clearcoat, a
## landmark model, a car, many lights), 15 frames each, writing user://p5_trace.txt; the next start shows
## the last step reached in big text for a photo. Only runs when res://probe.txt says P5.

const TRACE := "user://p5_trace.txt"
const SHADERS := ["car_paint", "facade", "facade_atlas", "foliage_card", "foliage_impostor", "ground",
	"minimap_remap", "mountain", "travertine_tint"]
var _f: FileAccess
var _lbl: Label
var _head := ""
var _t0 := 0
var _last: Node3D

func _mark(s: String) -> void:
	_f.store_line("%d ms %s" % [Time.get_ticks_msec() - _t0, s])
	_f.flush()
	print("P5 ", s)
	_lbl.text = _head + "\nمرحله: " + s

func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	var prev := ""
	if FileAccess.file_exists(TRACE):
		var t := FileAccess.get_file_as_string(TRACE).strip_edges()
		if t != "" and not t.ends_with("ALL OK"):
			var l := t.split("\n")
			prev = "اجرای قبلی بسته شد. آخرین مرحله:\n" + l[l.size() - 1]
	_f = FileAccess.open(TRACE, FileAccess.WRITE)
	var layer := CanvasLayer.new()
	add_child(layer)
	_lbl = Label.new()
	_lbl.add_theme_font_override("font", load("res://fonts/Vazirmatn-Bold.ttf"))
	_lbl.add_theme_font_size_override("font_size", 30)
	_lbl.add_theme_color_override("font_color", Color.YELLOW)
	_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	_lbl.add_theme_constant_override("outline_size", 8)
	_lbl.position = Vector2(20, 20)
	_lbl.size = Vector2(1240, 680)
	_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layer.add_child(_lbl)
	_head = "کاوشی P5 | گودو %s | %s" % [Engine.get_version_info().get("string", "?"), RenderingServer.get_video_adapter_name()]
	if prev != "":
		_head = prev + "\n\n" + _head
	_mark("0 start")
	await _frames()
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.5, 5)
	add_child(cam)
	cam.look_at(Vector3(0, 0.8, 0))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.3, 0.4, 0.6)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	_mark("1 camera, sun, colour background")
	await _frames()
	for s in SHADERS:
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/%s.gdshader" % s)
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.material_override = sm
		_show(mi)
		_mark("2 shader " + s)
		await _frames()
	for p in ["npc_business", "npc_w_coat", "arash"]:
		var n: Node3D = Person._scene(p).instantiate()
		_show(n)
		var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap and ap.get_animation_list().size() > 0:
			ap.play(ap.get_animation_list()[0])
		_mark("3 skinned person " + p)
		await _frames()
	var pt := CPUParticles3D.new()
	pt.amount = 200
	pt.mesh = BoxMesh.new()
	pt.emitting = true
	_show(pt)
	_mark("4 CPU particles")
	await _frames()
	var bb := StandardMaterial3D.new()
	bb.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bb.rim_enabled = true
	_show(_quad(bb))
	_mark("5 billboard + rim")
	await _frames()
	var cc := StandardMaterial3D.new()
	cc.clearcoat_enabled = true
	cc.metallic = 0.7
	_show(_quad(cc))
	_mark("6 clearcoat")
	await _frames()
	var mt: Node3D = load("res://assets/models_v2/mehrabad_terminal_LOD0.glb").instantiate()
	ModelsV2.apply_materials(mt, "mehrabad_terminal")
	mt.scale = Vector3.ONE * 0.03
	_show(mt)
	_mark("7 Mehrabad terminal with game materials")
	await _frames()
	var car: Node3D = load("res://assets/cars_v2/p206.glb").instantiate()
	_show(car)
	_mark("8 car p206")
	await _frames()
	_last = null
	for i in 8:
		var o := OmniLight3D.new()
		o.position = Vector3(i - 4, 1, 1)
		o.omni_range = 3.0
		add_child(o)
	_mark("9 eight omni lights")
	await _frames()
	sun.shadow_enabled = true
	_mark("10 sun shadow with all of the above")
	await _frames()
	_mark("ALL OK")
	_lbl.text = _head + "\n\nهمهٔ مراحل اجرا شد (ALL OK)"

func _show(n: Node3D) -> void:
	if _last:
		_last.queue_free()
	_last = n
	add_child(n)

func _quad(m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = QuadMesh.new()
	mi.material_override = m
	return mi

func _frames() -> void:
	for i in 15:
		await get_tree().process_frame
