class_name ModelsV2
extends Node3D
## v9.5 gate B: the owner's CC0 models (assets/models_v2) at scale 1.0, LOD0 near and LOD1 far.
## The GLBs are imported without their embedded pictures; both LODs take the one shared, downsized base
## colour texture per material from assets/models_v2/tex (tools/dev/models_v2_tex.py), VRAM-compressed.
## Loading goes through Streamer.extra_steps: threaded loads, then one small step a frame inside the
## streamer's 2.5 ms build budget (no single-frame stall).

const DIR := "res://assets/models_v2/"
const LOD0_END := 120.0
const LOD1_END := 450.0
const MARGIN := 10.0

## id -> [footprint centre offset (x, z) in the model's frame, half size (x, z)]; procedural buildings
## inside the footprint and 20 m round it are not built (Streamer.clear_zones).
const FOOTPRINT := {
	"ut_gate": [Vector2(0, 0), Vector2(20, 4.5)],
	"mehrabad_terminal": [Vector2(0, -4), Vector2(95, 26)],
	"azadi_stadium": [Vector2(0, 0), Vector2(148, 153)],
}

static var _mats := {}   # material name -> shared StandardMaterial3D with the shared texture

var model := ""
var far_lod1 := false     # the stadium: past LOD1_END still drawn with LOD1, without shadows
var collide := true
var lod1_end := LOD1_END   # phase 4: the small story props end sooner
var loaded := false       # smoke test and shots
var _state := 0
var _paths: Array = []
var _lod1: Node3D
var _scenes := {}
var _req := 0

## Puts a model at (x, z) facing yaw (the model's front is -Z) and clears the city round it.
static func place(parent: Node3D, streamer: Node, id: String, at: Vector3, yaw: float, far := false) -> ModelsV2:
	var m := ModelsV2.new()
	m.name = "Model_" + id
	m.model = id
	m.far_lod1 = far
	parent.add_child(m)
	m.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	if FOOTPRINT.has(id):
		var fp: Array = FOOTPRINT[id]
		var c := Vector2(at.x, at.z) + (fp[0] as Vector2).rotated(-yaw)
		Streamer.clear_zones.append([c, (fp[1] as Vector2) + Vector2(20, 20), yaw])
	if streamer != null:
		streamer.extra_steps.append(m.step)
	else:
		m.load_now()
	return m

## Blocking load (tests and tools only).
func load_now() -> void:
	while step() != 2:
		pass

## The tex/ files of a model (named after its first word: azadi_, office_, ...), listed here: opening the res:// folder with DirAccess stopped the game on the owner's
## phone (run 132 and 134 died inside the first model's first step, which only listed this folder).
## tools/dev/models_v2_tex.py writes new files here; add them to this list.
const TEX_FILES := ["azadi_masts_base.png", "azadi_pitch_base.png", "azadi_seating_base.png", "azadi_stadium_base.png", "azadi_track_base.png", "bicycle_frame_base.png", "bicycle_handlebar_base.png", "bicycle_pedals_base.png", "bicycle_wheel_front_base.png", "bicycle_wheel_rear_base.png", "cargo_board_main_base.png", "cargo_board_sign_panel_base.png", "mehrabad_glass_base.png", "mehrabad_terminal_base.png", "motorbike_125_handlebar_base.png", "motorbike_125_wheel_front_base.png", "motorbike_125_wheel_rear_base.png", "motorbike_body_base.png", "office_shop_glass_base.png", "office_shop_main_base.png", "office_shop_sign_panel_base.png", "post_depot_main_base.png", "post_depot_sign_panel_base.png", "race_arch_main_base.png", "race_arch_sign_panel_base.png", "ut_gate_base.png", "ut_gate_booths_base.png", "van_body_base.png", "van_glass_base.png", "van_lights_base.png", "van_wheel_base.png"]
## Phase 5e: the pictures with no committed .import (imported lossless, no mipmaps). Render safe mode
## "tex" (phones) leaves them off and the surfaces keep their imported material.
const LOSSLESS_TEX := ["cargo_board_main_base.png", "cargo_board_sign_panel_base.png", "office_shop_glass_base.png", "office_shop_main_base.png", "office_shop_sign_panel_base.png", "post_depot_main_base.png", "post_depot_sign_panel_base.png", "race_arch_main_base.png", "race_arch_sign_panel_base.png", "van_body_base.png", "van_glass_base.png", "van_lights_base.png", "van_wheel_base.png"]
static func _tex_ok(file: String) -> bool:
	return not (BootTrace.render_is_off("tex") and LOSSLESS_TEX.has(file))

static func _tex_paths(id: String) -> Array:
	var out := []
	var pre := id.split("_")[0] + "_"
	for f in TEX_FILES:
		var n: String = f
		if n.begins_with(pre) and _tex_ok(n):
			out.append(DIR + "tex/" + n)
	return out

## Phase 5: the slowest single step so far, [ms, state, model] (BENCH prints it).
static var slowest := [0.0, -1, ""]

## One build step: 0 = waiting for the loader thread, 1 = did some work, 2 = finished.
## Safe mode: when the previous run died while loading a landmark model, this run skips them all so the
## game opens (the trace on the loading screen still shows where it died).
static var disabled := false

var _reqd := 0   # Phase 10ah: files requested so far

func step() -> int:
	if disabled:
		return 2
	var st := _state
	var t0 := Time.get_ticks_usec()
	if st in [0, 2, 4, 8]:
		BootTrace.mark("model %s state %d" % [model, st])
	var r := _step()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	if ms > float(slowest[0]):
		slowest = [ms, st, model]
	return r

func _step() -> int:
	match _state:
		0:
			# Phase 6: the model's shared pictures load on the loader thread again (2f68f25's load-hitch fix),
			# now from the TEX_FILES list, never a DirAccess folder listing. The real phone crash was the
			# static-only Progress class (fixed in ff647e6).
			# Phase 10ah (roadmap 2-3): one request a step (all at once took 17 ms in one frame on the CI CPU)
			if _paths.is_empty():
				_paths = [DIR + model + "_LOD0.glb", DIR + model + "_LOD1.glb"]
				_paths.append_array(_tex_paths(model))
				_reqd = 0
			if BootTrace.probe == "P6":   # 4.8 probe: no loader thread (models and their textures load on the main thread)
				_req = 0
				_state = 10
				return 1
			ResourceLoader.load_threaded_request(_paths[_reqd])
			_reqd += 1
			if _reqd >= _paths.size():
				BootTrace.mark("model %s: %d files requested" % [model, _paths.size()])
				_state = 1
			return 1
		10:
			# Not used since phase 5f (kept for a later test): one file a step, on the main thread.
			var p: String = _paths[_req]
			_scenes[p] = load(p)
			_req += 1
			if _req >= _paths.size():
				_state = 1
			return 1
		1:
			for p in _paths:
				if _scenes.has(p):
					continue
				var s := ResourceLoader.load_threaded_get_status(p)
				if s == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					return 0
				if s != ResourceLoader.THREAD_LOAD_LOADED:
					push_error("ModelsV2: cannot load " + p)
					_state = 9
					return 2
			for p in _paths:
				if not _scenes.has(p):
					_scenes[p] = ResourceLoader.load_threaded_get(p)
			BootTrace.mark("model %s: loaded" % model)
			_state = 2
			return 1
		2:
			_pending = _inst(_paths[0])
			_queue_meshes(_pending, 0.0, LOD0_END, true)
			_state = 3
			return 1
		3:
			if _work_slice():
				add_child(_pending)
				_state = 4
			return 1
		4:
			_lod1 = _inst(_paths[1])
			_pending = _lod1
			_queue_meshes(_lod1, LOD0_END, lod1_end, true)
			_state = 5
			return 1
		5:
			if _work_slice():
				add_child(_pending)
				_state = 6 if far_lod1 else 8
			return 1
		6:
			var f := _inst(_paths[1])
			f.name = "LOD1_far"
			_pending = f
			_queue_meshes(f, LOD1_END, 0.0, false)
			_state = 7
			return 1
		7:
			if _work_slice():
				add_child(_pending)
				_state = 8
			return 1
		8:
			if collide:
				_collision(_lod1)
			loaded = true
			_state = 9
			return 2
	return 2

## v9.5 A (stream budget): instantiating, putting on the shared materials and setting the visibility
## ranges are separate steps; the materials and ranges go a few meshes at a time (SLICE_MS), and the
## copy joins the scene only when all its meshes are done.
const SLICE_MS := 0.8
var _pending: Node3D
var _work: Array = []    # [GeometryInstance3D, begin, end, shadow]

func _inst(path: String) -> Node3D:
	var ps: PackedScene = _scenes[path]
	var n: Node3D = ps.instantiate()
	n.name = "LOD0" if path.ends_with("LOD0.glb") else "LOD1"
	return n

func _queue_meshes(n: Node, begin: float, end: float, shadow: bool) -> void:
	if n is GeometryInstance3D:
		_work.append([n, begin, end, shadow])
	for c in n.get_children():
		_queue_meshes(c, begin, end, shadow)

## Materials and ranges for the queued meshes until SLICE_MS is used; true when the queue is empty.
func _work_slice() -> bool:
	var t0 := Time.get_ticks_usec()
	while not _work.is_empty():
		var w: Array = _work.pop_back()
		var g := w[0] as GeometryInstance3D
		if g is MeshInstance3D:
			var mi := g as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(s)
				if m != null:
					mi.set_surface_override_material(s, _shared(m, model))
		_range_one(g, w[1], w[2], w[3])
		if Time.get_ticks_usec() - t0 > int(SLICE_MS * 1000.0):
			break
	return _work.is_empty()

## Every surface takes the shared material of its name: imported settings (transparency, colour factor)
## kept, the shared base colour texture put on.
static func apply_materials(n: Node, id: String) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m != null:
				mi.set_surface_override_material(s, _shared(m, id))
	for c in n.get_children():
		apply_materials(c, id)

static func _shared(m: Material, id: String) -> Material:
	var key := id + "/" + m.resource_name
	if _mats.has(key):
		return _mats[key]
	var out := m
	if m is BaseMaterial3D:
		var sm := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
		var base := m.resource_name.trim_suffix("_baked")
		for p in [DIR + "tex/" + id + "_" + base + "_base.png", DIR + "tex/" + base + "_base.png"]:
			if ResourceLoader.exists(p) and _tex_ok(p.get_file()):
				BootTrace.mark("tex " + p.get_file())
				sm.albedo_texture = load(p)
				break
		sm.normal_enabled = false
		sm.normal_texture = null
		sm.orm_texture = null
		sm.roughness_texture = null
		sm.metallic_texture = null
		sm.metallic = 0.0
		sm.roughness = 0.8 if sm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED else 0.15
		sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		out = sm
	_mats[key] = out
	return out

static func _ranges(n: Node, begin: float, end: float, shadow: bool) -> void:
	if n is GeometryInstance3D:
		_range_one(n as GeometryInstance3D, begin, end, shadow)
	for c in n.get_children():
		_ranges(c, begin, end, shadow)

static func _range_one(g: GeometryInstance3D, begin: float, end: float, shadow: bool) -> void:
	g.visibility_range_begin = begin
	g.visibility_range_begin_margin = MARGIN if begin > 0.0 else 0.0
	g.visibility_range_end = end
	g.visibility_range_end_margin = MARGIN if end > 0.0 else 0.0
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Box collision in the model's frame (the headless smoke test has no mesh data for trimeshes):
## the gate's two halves leave its 13 m middle passage open for people on foot; the terminal is one
## block; the stadium's outer wall is a ring of boxes.
const BOXES := {
	"ut_gate": [[Vector3(-12, 7.15, 0), Vector3(11, 14.3, 8)], [Vector3(12, 7.15, 0), Vector3(11, 14.3, 8)]],
	"mehrabad_terminal": [[Vector3(0, 7.5, 1.5), Vector3(180, 15, 37)]],
}

func _collision(_lod: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Body"
	add_child(body)
	var boxes: Array = BOXES.get(model, [])
	if model == "azadi_stadium":
		const N := 40
		for k in N:
			var a0 := TAU * k / N
			var a1 := TAU * (k + 1) / N
			var o0 := Vector3(cos(a0) * 141.0, 0, sin(a0) * 113.5)
			var o1 := Vector3(cos(a1) * 141.0, 0, sin(a1) * 113.5)
			boxes.append([(o0 + o1) * 0.5 + Vector3(0, 15, 0), Vector3(2.5, 30, o0.distance_to(o1) + 1.0), atan2(o1.x - o0.x, o1.z - o0.z)])
	for bx in boxes:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = bx[1]
		cs.shape = sh
		cs.transform = Transform3D(Basis(Vector3.UP, bx[2] if bx.size() > 2 else 0.0), bx[0])
		body.add_child(cs)

## v9.5 gate B: a bicycle parked on its stand (LOD0 to 30 m, LOD1 to 150 m) with one box to bump into.
static func bicycle(parent: Node3D, at: Vector3, yaw: float) -> Node3D:
	var n := Node3D.new()
	n.name = "Bicycle"
	parent.add_child(n)
	n.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	for lod in 2:
		var inst: Node3D = load("%sbicycle_LOD%d.glb" % [DIR, lod]).instantiate()
		inst.name = "LOD%d" % lod
		n.add_child(inst)
		apply_materials(inst, "bicycle")
		_ranges(inst, 0.0 if lod == 0 else 30.0, 30.0 if lod == 0 else 150.0, lod == 0)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.6, 1.1, 1.8)
	cs.shape = sh
	cs.position.y = 0.55
	body.add_child(cs)
	n.add_child(body)
	return n

## Bicycles at the kerb round the square's sidewalk and at the edges of the two parks: [position, yaw]
## pairs. Phase 10: main parks a rideable Car ("bicycle") on each (they were decoration before).
static func bicycle_spots() -> Array:
	var out: Array = []
	for i in 5:
		var a := deg_to_rad(-120.0 + i * 7.0)
		var p := Geo.ring_point(a, Geo.ROAD_W + 3.0)
		var t := Geo.ring_tangent(a, Geo.ROAD_W + 3.0)
		out.append([Vector3(p.x, 0, p.z), atan2(-t.x, -t.z) + PI * 0.5])
	for park in [[Vector3(1655, 0, -433.3), 82.0], [Vector3(-1460, 0, -860), 107.0]]:   # Phase 10j: 1:3
		for i in 4:
			var a := PI * 0.5 + i * 0.09
			var c: Vector3 = park[0]
			out.append([c + Vector3(cos(a), 0, sin(a)) * float(park[1]), a])
	return out
