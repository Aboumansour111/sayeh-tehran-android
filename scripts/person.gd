class_name Person
extends Node3D
## A real rigged character (glTF with PBR textures and a skeleton) that walks,
## runs and idles with baked animation clips. Faces -Z like the rest of the game.
##
## look keys:
##   model  : "arash", "npc_business", "npc_elder", "npc_teen", "npc_worker"
##   skin   : optional variant of the base color texture, e.g. "red" -> baseColor_red.jpg
##   cap    : true to put a dark baseball cap on the head

## H1: people are drawn to 110 m (was 140 m; a few pixels at the phone's render scale)
const VIEW_M := 110.0
const MODELS := ["npc_business", "npc_elder", "npc_teen", "npc_worker", "npc_w_office", "npc_w_coat"]
## Phase 9h: women passers-by (Grab3D CC0, shrunk in sayeh-asset-tools) always wear a headscarf,
## some pulled forward over the hair, some looser with the front hair showing (owner's brief).
## Phase 8b: the player model, built from CC0 MakeHuman assets (sayeh-asset-tools); "arash" is the old one.
const PLAYER_MODEL := "arash"   # Phase 9a: back to the old Arash (owner: the MakeHuman one looked bad, face unreadable)
const CAP_SCENE := "res://assets/props/cap/cap.gltf"

static var _scenes := {}
static var _mats := {}

var model_name := ""
var root: Node3D
var skel: Skeleton3D
var player: AnimationPlayer
var mesh: MeshInstance3D
var meshes: Array[MeshInstance3D] = []
var gun: Node3D
var cap: Node3D
var cur := ""
var aim_w := 0.0
var _arm_bone := -1
var _hand_bone := -1
var _skip := 0
var lod_far := false
var ok := false

static func _scene(name: String) -> PackedScene:
	if not _scenes.has(name):
		_scenes[name] = load("res://assets/people/%s/%s.gltf" % [name, name])
	return _scenes[name]

func build(look: Dictionary) -> void:
	model_name = look.get("model", "npc_business")
	var ps := _scene(model_name)
	if ps == null:
		push_error("Person: missing model " + model_name)
		return
	root = ps.instantiate()
	# glTF characters face +Z; the game faces -Z
	root.rotation.y = PI
	add_child(root)
	skel = _find(root, "Skeleton3D") as Skeleton3D
	player = _find(root, "AnimationPlayer") as AnimationPlayer
	# Phase 8b: the MakeHuman people are several skinned meshes (body, clothes, hair, eyes, brows);
	# `mesh` is the body (most vertices), every part gets the same treatment.
	meshes.clear()
	_all_meshes(root, meshes)
	for m in meshes:
		if mesh == null or m.mesh.surface_get_array_len(0) > mesh.mesh.surface_get_array_len(0):
			mesh = m
	if skel == null or player == null or mesh == null:
		push_error("Person: %s has no skeleton/animation/mesh" % model_name)
		return
	var variant: String = look.get("skin", "")
	if variant != "":
		mesh.set_surface_override_material(0, _variant_mat(model_name, variant, mesh.mesh.surface_get_material(0)))
	# v9.5 A5: the glTF people read plasticky in the sun; every surface gets a matte copy (shared)
	for mi in meshes:
		mi.visibility_range_end = VIEW_M
		mi.visibility_range_end_margin = 10.0
		for si in mi.mesh.get_surface_count():
			var am := mi.get_active_material(si)
			if am is StandardMaterial3D:
				mi.set_surface_override_material(si, _matte(am as StandardMaterial3D))
	# Phase 8: no two passers-by alike: height 94-106%, build 96-104%, and clothes in one of four
	# shades of the model's own texture (shared materials, so no per-person draw cost).
	if not model_name.begins_with("arash"):
		var h := randf_range(0.94, 1.06)
		var w := h * randf_range(0.96, 1.04)
		root.scale = Vector3(w, h, w)
		var shade := randi() % 4
		if shade > 0:
			for mi in meshes:
				if mi != mesh:   # clothes and hair take the shade, skin keeps its colour
					for si in mi.mesh.get_surface_count():
						var am := mi.get_active_material(si)
						if am is StandardMaterial3D:
							mi.set_surface_override_material(si, _shaded(am as StandardMaterial3D, shade))
	_make_idle()
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# 10bw (lag): every Skeleton3D has an internal (inactive) PhysicalBoneSimulator3D, which made each of
	# the ~70 skeletons queue a deferred update every frame even when its animation was not advanced.
	# Manual mode: the skeleton updates only when its pose changes (Godot 4.4+).
	# 10ca: back on Godot 4.3, which has no MANUAL mode (the constant 2 is only set on 4.4+)
	if Engine.get_version_info().hex >= 0x040400:
		skel.set("modifier_callback_mode_process", 2)   # Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_arm_bone = skel.find_bone("RightArm")
	_hand_bone = skel.find_bone("RightHand")
	_play("idle")
	player.seek(randf() * 0.5, true)
	if look.get("cap", false):
		_add_cap()
	if model_name.begins_with("npc_w_"):
		_add_scarf(1 + randi() % 2, randi() % SCARF_COLS.size())
		_add_manto(Color(0.17, 0.17, 0.19) if model_name == "npc_w_office" else Color(0.07, 0.07, 0.08))
	if model_name.begins_with("arash"):
		_add_backpack()   # 10bn: the owner's Arash design (docs/design/arash)
		_add_watch()   # 10bs: the same design's wrist watch
	ok = true

static func _variant_mat(mname: String, variant: String, base: Material) -> Material:
	var key := mname + ":" + variant
	if not _mats.has(key):
		var m := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.albedo_texture = load("res://assets/people/%s/baseColor_%s.jpg" % [mname, variant])
		_mats[key] = m
	return _mats[key]

static var _mattes := {}
static func _matte(src: StandardMaterial3D) -> StandardMaterial3D:
	var key := src.get_instance_id()
	if not _mattes.has(key):
		var m := src.duplicate() as StandardMaterial3D
		m.metallic = 0.0
		m.metallic_texture = null
		m.roughness = maxf(src.roughness, 0.88)
		m.roughness_texture = null
		m.metallic_specular = 0.25
		m.clearcoat_enabled = false
		# Phase 8 (owner: people look artificial): a soft rim of sky light on the silhouette, as cloth
		# and skin catch it, instead of the flat cut-out look.
		m.rim_enabled = true
		m.rim = 0.35
		m.rim_tint = 0.6
		_mattes[key] = m
	return _mattes[key]

const SHADES := [Color(1, 1, 1), Color(0.86, 0.88, 0.95), Color(1.0, 0.93, 0.84), Color(0.80, 0.80, 0.80)]
static var _shades := {}
static func _shaded(src: StandardMaterial3D, shade: int) -> StandardMaterial3D:
	var key := "%d:%d" % [src.get_instance_id(), shade]
	if not _shades.has(key):
		var m := src.duplicate() as StandardMaterial3D
		m.albedo_color = src.albedo_color * SHADES[shade]
		_shades[key] = m
	return _shades[key]

static func _all_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append(n)
	for c in n.get_children():
		_all_meshes(c, out)

static func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var f := _find(c, cls)
		if f:
			return f
	return null

## An idle pose made from the walk clip: the average of every bone over the
## whole cycle stands the character up straight with arms down, then the
## chest breathes slowly on top of it.
func _make_idle() -> void:
	var lib := player.get_animation_library("")
	if lib == null or lib.has_animation("idle") or not lib.has_animation("walk"):
		return
	var walk := lib.get_animation("walk")
	var idle := Animation.new()
	idle.length = 3.2
	idle.loop_mode = Animation.LOOP_LINEAR
	var steps := 24
	for t in walk.get_track_count():
		var path := walk.track_get_path(t)
		var typ := walk.track_get_type(t)
		if typ == Animation.TYPE_ROTATION_3D:
			var acc := Vector4.ZERO
			var first := Quaternion.IDENTITY
			for s in steps:
				var q: Quaternion = walk.rotation_track_interpolate(t, walk.length * s / steps)
				if s == 0:
					first = q
				elif first.dot(q) < 0.0:
					q = -q
				acc += Vector4(q.x, q.y, q.z, q.w)
			var avg := Quaternion(acc.x, acc.y, acc.z, acc.w).normalized()
			var nt := idle.add_track(Animation.TYPE_ROTATION_3D)
			idle.track_set_path(nt, path)
			var bone := String(path.get_concatenated_subnames())
			if bone.begins_with("Spine"):
				var tilt := Quaternion(Vector3.RIGHT, 0.025)
				idle.rotation_track_insert_key(nt, 0.0, avg)
				idle.rotation_track_insert_key(nt, 1.6, avg * tilt)
				idle.rotation_track_insert_key(nt, 3.2, avg)
			else:
				idle.rotation_track_insert_key(nt, 0.0, avg)
		elif typ == Animation.TYPE_POSITION_3D:
			var p := Vector3.ZERO
			for s in steps:
				p += walk.position_track_interpolate(t, walk.length * s / steps)
			p /= float(steps)
			var nt := idle.add_track(Animation.TYPE_POSITION_3D)
			idle.track_set_path(nt, path)
			idle.position_track_insert_key(nt, 0.0, p)
	lib.add_animation("idle", idle)
	for n in ["walk", "run"]:
		if lib.has_animation(n):
			lib.get_animation(n).loop_mode = Animation.LOOP_LINEAR

func _play(n: String, speed := 1.0) -> void:
	if cur != n:
		cur = n
		player.play(n, 0.25)
	player.speed_scale = speed

func _bone_to_root(bone: int) -> Transform3D:
	# skeleton space -> this node's space (through the Armature scale and the 180 turn)
	var t := Transform3D.IDENTITY
	var n: Node = skel
	while n != null and n != self:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t * skel.get_bone_global_rest(bone)

func _add_cap() -> void:
	var head := skel.find_bone("Head")
	var cs: PackedScene = load(CAP_SCENE)
	if head < 0 or cs == null:
		return
	var att := BoneAttachment3D.new()
	att.bone_name = "Head"
	skel.add_child(att)
	cap = cs.instantiate()
	att.add_child(cap)
	# top of the head in skeleton space, from the skinned mesh bounds
	var top := mesh.get_aabb().end.y
	var hr := skel.get_bone_global_rest(head)
	var sk_scale := 1.0
	var n: Node = skel
	while n != null and n != self:
		if n is Node3D:
			sk_scale *= (n as Node3D).scale.x
		n = n.get_parent()
	var inv := 1.0 / maxf(sk_scale, 0.0001)
	# the skinned mesh is in metres while the skeleton is in the Armature's units
	top *= inv
	# cap origin sits at its band; drop it a little so it hugs the skull
	var want := Transform3D(Basis().scaled(Vector3.ONE * inv * 1.08), Vector3(hr.origin.x, top - 0.085 * inv, hr.origin.z + 0.005 * inv))
	cap.transform = hr.affine_inverse() * want

## Phase 10cj step 3: Arash's motorbike helmet (assets/models_sk/helmet_arash.glb, CC-BY), on the head bone
## while he rides a motorbike, hidden otherwise. 0.30 m tall, visor to the face (the file's -Z, the
## skeleton's +Z), centred a little below the top of the head so it covers the skull.
const HELMET_SCENE := "res://assets/models_sk/helmet_arash.glb"
const HELMET_H := 0.30
var helmet: Node3D
func set_helmet(on: bool) -> void:
	if helmet == null:
		if not on:
			return
		var head := skel.find_bone("Head") if skel else -1
		var hs: PackedScene = load(HELMET_SCENE) if ResourceLoader.exists(HELMET_SCENE) else null
		if head < 0 or hs == null:
			return
		var att := BoneAttachment3D.new()
		att.bone_name = "Head"
		skel.add_child(att)
		helmet = hs.instantiate()
		att.add_child(helmet)
		var hb := AABB()
		var first := true
		for mi in helmet.find_children("*", "MeshInstance3D", true, false):
			var b := CarModels._rel_xform(mi as Node3D, helmet) * (mi as MeshInstance3D).get_aabb()
			hb = b if first else hb.merge(b)
			first = false
		var top := mesh.get_aabb().end.y
		var hr := skel.get_bone_global_rest(head)
		var sk_scale := 1.0
		var n: Node = skel
		while n != null and n != self:
			if n is Node3D:
				sk_scale *= (n as Node3D).scale.x
			n = n.get_parent()
		var inv := 1.0 / maxf(sk_scale, 0.0001)
		top *= inv
		var k := HELMET_H / maxf(hb.size.y, 0.0001) * inv
		var basis := Basis(Vector3.UP, PI).scaled(Vector3.ONE * k)
		var centre := Vector3(hr.origin.x, top - (HELMET_H * 0.5 - 0.05) * inv, hr.origin.z)
		var want := Transform3D(basis, centre - basis * hb.get_center())
		helmet.transform = hr.affine_inverse() * want
		for mi in helmet.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	helmet.visible = on

# ---- Phase 9h: headscarf, made here (no asset): a hood over the skull with an opening for the face and
# a drape to the shoulders. Style 1 covers the hairline, style 2 sits back and leaves the neck freer.
const SCARF_COLS := [Color(0.08, 0.08, 0.09), Color(0.12, 0.15, 0.28), Color(0.62, 0.52, 0.40),
	Color(0.38, 0.10, 0.14), Color(0.42, 0.43, 0.45), Color(0.20, 0.30, 0.26), Color(0.70, 0.62, 0.55)]
static var _scarf_meshes := {}
static var _scarf_mats := {}

static func _scarf_mesh(style: int) -> ArrayMesh:
	if _scarf_meshes.has(style):
		return _scarf_meshes[style]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const R := 0.138
	const COLS := 20
	var rows := [-0.95, -0.6, -0.25, 0.1, 0.45, 0.8, 1.15, 1.57]
	var win_t := 0.95 if style == 1 else 1.05
	var win_p := 0.50 if style == 1 else 0.70
	var pt := func(th: float, ph: float) -> Vector3:
		return Vector3(sin(th) * cos(ph) * R, sin(ph) * R * 1.15, cos(th) * cos(ph) * R * 1.12)
	for ri in rows.size() - 1:
		for ci in COLS:
			var t0 := TAU * ci / COLS - PI
			var t1 := TAU * (ci + 1) / COLS - PI
			var p0: float = rows[ri]
			var p1: float = rows[ri + 1]
			var tc := (t0 + t1) * 0.5
			var pc := (p0 + p1) * 0.5
			if absf(tc) < win_t and pc < win_p:
				continue   # the face
			if style == 2 and cos(tc) * cos(pc) > 0.82 and pc > 0.3 and pc < 0.9:
				continue   # pushed back a little: a band of front hair shows (owner: half-and-half, never bare)
			var a: Vector3 = pt.call(t0, p0)
			var b: Vector3 = pt.call(t1, p0)
			var c: Vector3 = pt.call(t1, p1)
			var d: Vector3 = pt.call(t0, p1)
			MeshKit.quad(st, a, b, c, d, (a + c) * 0.5, Color.WHITE)
	# drape from under the hood to the shoulders, open at the front
	var y0: float = sin(-0.95) * R * 1.15
	var win_d := 0.45 if style == 1 else 0.7
	for ci in COLS:
		var t0 := TAU * ci / COLS - PI
		var t1 := TAU * (ci + 1) / COLS - PI
		if absf((t0 + t1) * 0.5) < win_d:
			continue
		var r0 := R * cos(-0.95)
		var back0 := maxf(0.0, -cos(t0))
		var back1 := maxf(0.0, -cos(t1))
		var a := Vector3(sin(t0) * r0, y0, cos(t0) * r0 * 1.12)
		var b := Vector3(sin(t1) * r0, y0, cos(t1) * r0 * 1.12)
		var c := Vector3(sin(t1) * 0.19, -0.27 - 0.08 * back1, cos(t1) * 0.15)
		var d := Vector3(sin(t0) * 0.19, -0.27 - 0.08 * back0, cos(t0) * 0.15)
		MeshKit.quad(st, a, b, c, d, (a + c) * 0.5 + Vector3(0, 0.1, 0), Color.WHITE)
	var m := st.commit()
	_scarf_meshes[style] = m
	return m

static func _scarf_mat(ci: int) -> StandardMaterial3D:
	if not _scarf_mats.has(ci):
		var m := StandardMaterial3D.new()
		m.albedo_color = SCARF_COLS[ci]
		m.roughness = 0.95
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.rim_enabled = true
		m.rim = 0.3
		_scarf_mats[ci] = m
	return _scarf_mats[ci]

func _add_scarf(style: int, ci: int) -> void:
	var head := skel.find_bone("Head")
	if head < 0:
		return
	var att := BoneAttachment3D.new()
	att.bone_name = "Head"
	skel.add_child(att)
	var mi := MeshInstance3D.new()
	mi.mesh = _scarf_mesh(style)
	mi.material_override = _scarf_mat(ci)
	mi.visibility_range_end = VIEW_M
	att.add_child(mi)
	var top := mesh.get_aabb().end.y
	var hr := skel.get_bone_global_rest(head)
	var sk_scale := 1.0
	var n: Node = skel
	while n != null and n != self:
		if n is Node3D:
			sk_scale *= (n as Node3D).scale.x
		n = n.get_parent()
	var inv := 1.0 / maxf(sk_scale, 0.0001)
	top *= inv
	# skeleton space faces +Z (glTF); the hood's centre a little below the crown
	var want := Transform3D(Basis().scaled(Vector3.ONE * inv), Vector3(hr.origin.x, top - 0.13 * inv, hr.origin.z + 0.0 * inv))
	mi.transform = hr.affine_inverse() * want

# Phase 9h2 (owner: the coats must be longer): the jacket goes on as a manto to the knee, a flared
# tube from the hips down, on the Hips bone, coloured like the jacket.
static var _manto_mesh: ArrayMesh
static var _manto_mats := {}

static func _manto() -> ArrayMesh:
	if _manto_mesh:
		return _manto_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const COLS := 18
	for ci in COLS:
		var t0 := TAU * ci / COLS
		var t1 := TAU * (ci + 1) / COLS
		var a := Vector3(sin(t0) * 0.185, 0.04, cos(t0) * 0.135)
		var b := Vector3(sin(t1) * 0.185, 0.04, cos(t1) * 0.135)
		var c := Vector3(sin(t1) * 0.225, -0.44, cos(t1) * 0.185)
		var d := Vector3(sin(t0) * 0.225, -0.44, cos(t0) * 0.185)
		MeshKit.quad(st, a, b, c, d, (a + c) * 0.5 * Vector3(1, 0, 1), Color.WHITE)
	_manto_mesh = st.commit()
	return _manto_mesh

func _add_manto(col: Color) -> void:
	var hips := skel.find_bone("Hips")
	if hips < 0:
		return
	var key := col.to_html()
	if not _manto_mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.92
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.rim_enabled = true
		m.rim = 0.3
		_manto_mats[key] = m
	var att := BoneAttachment3D.new()
	att.bone_name = "Hips"
	skel.add_child(att)
	var mi := MeshInstance3D.new()
	mi.mesh = _manto()
	mi.material_override = _manto_mats[key]
	mi.visibility_range_end = VIEW_M
	att.add_child(mi)
	var hr := skel.get_bone_global_rest(hips)
	var sk_scale := 1.0
	var n: Node = skel
	while n != null and n != self:
		if n is Node3D:
			sk_scale *= (n as Node3D).scale.x
		n = n.get_parent()
	var inv := 1.0 / maxf(sk_scale, 0.0001)
	mi.transform = hr.affine_inverse() * Transform3D(Basis().scaled(Vector3.ONE * inv), hr.origin)

## Phase 10bn (owner's Arash design, docs/design/arash): an olive courier backpack with an orange
## reflective strip, a roll top and a light grey paper-plane patch, on the upper spine. One small vertex-
## coloured mesh (shared), only on Arash. The model's facing in its rest pose is read from its left arm,
## so the pack always sits on the back.
static var _pack_mesh: ArrayMesh
static var _pack_mat: StandardMaterial3D
func _add_backpack() -> void:
	var bname := ""
	for b in ["Spine02", "Spine2", "Spine01", "Spine1", "Spine"]:
		if skel.find_bone(b) >= 0:
			bname = b
			break
	if bname == "":
		return
	var bi := skel.find_bone(bname)
	if _pack_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var olive := Color(0.353, 0.369, 0.247)
		var dark := Color(0.20, 0.21, 0.15)
		var orange := Color(0.85, 0.42, 0.17)
		# 10bo-c (owner: "not very pretty"): softer shape. Body built from stacked slabs that round off
		# the edges, a rolled top with an orange buckle strap, side pockets, padded straps that run over
		# the shoulders, and the paper-plane patch on a darker front pocket. +z is away from the back.
		var olive2 := olive.darkened(0.12)
		MeshKit.box(st, Vector3(-0.15, -0.28, 0.01), Vector3(0.15, 0.12, 0.16), olive, false)       # core
		MeshKit.box(st, Vector3(-0.16, -0.25, 0.02), Vector3(0.16, 0.09, 0.15), olive, false)       # rounded sides
		MeshKit.box(st, Vector3(-0.14, -0.30, 0.02), Vector3(0.14, 0.14, 0.15), olive, false)       # rounded top and bottom
		MeshKit.box(st, Vector3(-0.13, 0.12, 0.03), Vector3(0.13, 0.20, 0.14), olive2, false)       # roll top
		MeshKit.box(st, Vector3(-0.12, 0.19, 0.04), Vector3(0.12, 0.215, 0.13), olive2, false)
		MeshKit.box(st, Vector3(-0.018, -0.02, 0.155), Vector3(0.018, 0.21, 0.175), orange, false)   # buckle strap
		MeshKit.box(st, Vector3(-0.03, -0.03, 0.17), Vector3(0.03, 0.01, 0.18), dark, false)       # buckle
		MeshKit.box(st, Vector3(-0.155, -0.10, 0.03), Vector3(0.155, -0.085, 0.152), orange, false)   # reflective band
		MeshKit.box(st, Vector3(-0.11, -0.26, 0.15), Vector3(0.11, -0.12, 0.185), olive2, false)      # front pocket
		MeshKit.box(st, Vector3(-0.035, -0.215, 0.185), Vector3(0.035, -0.165, 0.19), Color(0.88, 0.88, 0.85), false)   # paper plane patch
		for sx in [-1.0, 1.0]:
			MeshKit.box(st, Vector3(sx * 0.165 - 0.025, -0.27, 0.04), Vector3(sx * 0.165 + 0.025, -0.12, 0.12), olive2, false)   # side pocket
			var x0: float = sx * 0.07 - 0.025
			MeshKit.box(st, Vector3(x0, 0.06, -0.03), Vector3(x0 + 0.05, 0.16, 0.02), dark, false)        # strap up the back
			MeshKit.box(st, Vector3(x0, 0.13, -0.235), Vector3(x0 + 0.05, 0.17, -0.02), dark, false)       # over the shoulder
			MeshKit.box(st, Vector3(x0, -0.12, -0.255), Vector3(x0 + 0.05, 0.15, -0.225), dark, false)      # down the chest
		_pack_mesh = st.commit()
		_pack_mat = StandardMaterial3D.new()
		_pack_mat.vertex_color_use_as_albedo = true
		_pack_mat.roughness = 0.85
	var att := BoneAttachment3D.new()
	att.bone_name = bname
	skel.add_child(att)
	var mi := MeshInstance3D.new()
	mi.mesh = _pack_mesh
	mi.material_override = _pack_mat
	mi.visibility_range_end = VIEW_M
	att.add_child(mi)
	var br := skel.get_bone_global_rest(bi)
	var sk_scale := 1.0
	var n: Node = skel
	while n != null and n != self:
		if n is Node3D:
			sk_scale *= (n as Node3D).scale.x
		n = n.get_parent()
	var inv := 1.0 / maxf(sk_scale, 0.0001)
	# rest pose facing: the left arm is on +x when the model looks along +z, so its back is -z
	var la := skel.find_bone("LeftArm")
	var faces_pz := la < 0 or skel.get_bone_global_rest(la).origin.x > 0.0
	var turn := Basis(Vector3.UP, PI) if faces_pz else Basis()
	var back := Vector3(0, 0, -0.11 if faces_pz else 0.11) * inv
	mi.transform = br.affine_inverse() * Transform3D(turn.scaled(Vector3.ONE * inv), br.origin + back)

## Phase 10bs (owner's Arash design): a dark wrist watch with a steel case on the left wrist, built
## along the forearm's rest direction just before the hand. One tiny shared vertex-coloured mesh.
static var _watch_mesh: ArrayMesh
func _add_watch() -> void:
	var hb := skel.find_bone("LeftHand")
	var fb := skel.find_bone("LeftForeArm")
	if hb < 0 or fb < 0:
		return
	if _watch_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var band := Color(0.10, 0.10, 0.11)
		var r := 0.034
		for k in 8:   # an octagonal strap around the arm axis (local x)
			var a0 := TAU * k / 8.0
			var a1 := TAU * (k + 1) / 8.0
			var p0 := Vector3(0, cos(a0) * r, sin(a0) * r)
			var p1 := Vector3(0, cos(a1) * r, sin(a1) * r)
			var nn := Vector3(0, cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5))
			var w := Vector3(0.012, 0, 0)
			MeshKit.quad(st, p0 - w, p1 - w, p1 + w, p0 + w, nn, band)
		MeshKit.box(st, Vector3(-0.017, r - 0.004, -0.017), Vector3(0.017, r + 0.008, 0.017), Color(0.72, 0.73, 0.75), false)   # steel case
		MeshKit.box(st, Vector3(-0.013, r + 0.008, -0.013), Vector3(0.013, r + 0.010, 0.013), Color(0.05, 0.12, 0.20), false)   # dial
		_watch_mesh = st.commit()
	var att := BoneAttachment3D.new()
	att.bone_name = "LeftForeArm"
	skel.add_child(att)
	var mi := MeshInstance3D.new()
	mi.mesh = _watch_mesh
	mi.material_override = _pack_mat
	mi.visibility_range_end = 60.0
	att.add_child(mi)
	var fr := skel.get_bone_global_rest(fb)
	var hp := skel.get_bone_global_rest(hb).origin
	var sk_scale := 1.0
	var n: Node = skel
	while n != null and n != self:
		if n is Node3D:
			sk_scale *= (n as Node3D).scale.x
		n = n.get_parent()
	var inv := 1.0 / maxf(sk_scale, 0.0001)
	var d := hp - fr.origin
	var dist := d.length()
	if dist < 0.0001:
		return
	var x := d / dist
	var y := (Vector3.UP - x * x.dot(Vector3.UP))
	y = y.normalized() if y.length() > 0.01 else Vector3.FORWARD
	var b := Basis(x, y, x.cross(y)).scaled(Vector3.ONE * inv)
	mi.transform = fr.affine_inverse() * Transform3D(b, hp - x * minf(0.05 * inv, dist * 0.2))

func add_gun() -> void:
	if _hand_bone < 0:
		return
	var att := BoneAttachment3D.new()
	att.bone_name = "RightHand"
	skel.add_child(att)
	gun = Node3D.new()
	att.add_child(gun)
	var sk_scale := 1.0
	var n: Node = skel
	while n != null and n != self:
		if n is Node3D:
			sk_scale *= (n as Node3D).scale.x
		n = n.get_parent()
	gun.scale = Vector3.ONE / maxf(sk_scale, 0.0001)
	var b := BoxMesh.new()
	b.size = Vector3(0.035, 0.13, 0.20)
	var mi := MeshInstance3D.new()
	mi.mesh = b
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.07, 0.07, 0.08)
	m.metallic = 0.6
	m.roughness = 0.35
	mi.material_override = m
	mi.position = Vector3(0, 0.08, 0.06)
	gun.add_child(mi)
	gun.visible = false

## amount: 0 idle .. 1 walk .. 2 run. aiming raises the right arm.
func animate(delta: float, amount: float, aiming := false) -> void:
	if not ok:
		return
	if amount < 0.1:
		_play("idle")
	elif amount < 1.4:
		_play("walk", clampf(amount, 0.5, 1.35))
	else:
		_play("run", clampf(amount / 2.0, 0.8, 1.6))
	player.advance(delta)
	aim_w = move_toward(aim_w, 1.0 if aiming else 0.0, delta * 6.0)
	if aim_w > 0.0 and _arm_bone >= 0:
		# swing the upper arm forward to shoulder height
		var rest := skel.get_bone_pose_rotation(_arm_bone)
		var parent_g := skel.get_bone_global_pose(skel.get_bone_parent(_arm_bone))
		var fwd_local := parent_g.basis.inverse() * Vector3(0, 0, 1)
		var cur_dir := (rest * Vector3(0, 1, 0)).normalized()
		var want := Quaternion(cur_dir, fwd_local.normalized()) * rest
		skel.set_bone_pose_rotation(_arm_bone, rest.slerp(want, aim_w))
	if gun:
		gun.visible = aim_w > 0.5
	if sit_w > 0.0 or lean_w > 0.0:
		_pose_sit()

# ---- sitting (v9.3): Arash has only walk/run clips, so the seated pose is made here on top of the idle
# pose: thighs swing forward to the horizontal, shins hang down from the knee, the upper body leans
# forward by `lean_w` (ducking under the door frame). No external animation is used.
var sit_w := 0.0
var lean_w := 0.0
## v9.5 gate B: astride a motorbike: knees apart round the tank, thighs down along it
var straddle := 0.0
var _to_person := Basis()
var _to_person_ok := false

func _skel_basis() -> Basis:
	if not _to_person_ok:
		var t := Transform3D.IDENTITY
		var n: Node = skel
		while n != null and n != self:
			if n is Node3D:
				t = (n as Node3D).transform * t
			n = n.get_parent()
		_to_person = t.basis.orthonormalized()
		_to_person_ok = true
	return _to_person

## Turns bone `b` (by a global-space rotation q applied at weight w) given its parent's global pose.
func _turn(b: int, parent_g: Transform3D, q: Quaternion, w: float) -> Transform3D:
	var local := skel.get_bone_pose(b)
	var g := parent_g * local
	var want := Basis(q) * g.basis
	var nl := (parent_g.basis.inverse() * want).get_rotation_quaternion()
	var r := local.basis.get_rotation_quaternion().slerp(nl, w)
	skel.set_bone_pose_rotation(b, r)
	return parent_g * Transform3D(Basis(r).scaled(local.basis.get_scale()), local.origin)

func _pose_sit() -> void:
	var inv := _skel_basis().inverse()
	var fwd := (inv * Vector3(0, 0, -1)).normalized()
	var down := (inv * Vector3(0, -1, 0)).normalized()
	var right := (inv * Vector3(1, 0, 0)).normalized()
	var hips := skel.find_bone("Hips")
	if hips < 0:
		return
	var hips_g := skel.get_bone_global_pose(skel.get_bone_parent(hips)) * skel.get_bone_pose(hips) if skel.get_bone_parent(hips) >= 0 else skel.get_bone_pose(hips)
	for side in ["Left", "Right"]:
		var up := skel.find_bone(side + "UpLeg")
		var knee := skel.find_bone(side + "Leg")
		var foot := skel.find_bone(side + "Foot")
		if up < 0 or knee < 0 or foot < 0:
			continue
		var up_g := hips_g * skel.get_bone_pose(up)
		var knee_g := up_g * skel.get_bone_pose(knee)
		var cur := (knee_g.origin - up_g.origin).normalized()
		var sp := 0.10 + 0.42 * straddle
		var spread := right * (sp if side == "Right" else -sp)
		var q1 := Quaternion(cur, (fwd * (0.97 - 0.30 * straddle) + down * (0.10 + 0.55 * straddle) + spread).normalized())
		up_g = _turn(up, hips_g, q1, sit_w)
		knee_g = up_g * skel.get_bone_pose(knee)
		var foot_g := knee_g * skel.get_bone_pose(foot)
		var cur2 := (foot_g.origin - knee_g.origin).normalized()
		var q2 := Quaternion(cur2, (down * 0.94 + fwd * 0.30).normalized())
		_turn(knee, up_g, q2, sit_w)
	var spine := skel.find_bone("Spine")
	if spine >= 0 and lean_w > 0.0:
		_turn(spine, hips_g, Quaternion(right, -0.55), lean_w)
	# Phase 9a: hands on the real grips (two-bone IK to the handlebar ends the player passes in).
	if straddle > 0.0 and grip_w > 0.0:
		_grip_ik(right)
	# Phase 7: on a motorbike or bicycle both hands reach forward to the handlebar (the arms hung down).
	elif straddle > 0.0 or reach_w > 0.0:   # B5: reach_w, a car driver's hands forward to the wheel
		var arm_w := maxf(straddle, reach_w) * sit_w
		skel.force_update_all_bone_transforms()
		for side in ["Left", "Right"]:
			var arm := skel.find_bone(side + "Arm")
			var fore := skel.find_bone(side + "ForeArm")
			var hand := skel.find_bone(side + "Hand")
			if arm < 0 or fore < 0 or hand < 0:
				continue
			var sgn := 1.0 if side == "Right" else -1.0
			var par_g := skel.get_bone_global_pose(skel.get_bone_parent(arm))
			var arm_g := par_g * skel.get_bone_pose(arm)
			var fore_g := arm_g * skel.get_bone_pose(fore)
			var cur := (fore_g.origin - arm_g.origin).normalized()
			var q1 := Quaternion(cur, (fwd * 0.70 + down * 0.62 + right * (0.16 * sgn)).normalized())
			arm_g = _turn(arm, par_g, q1, arm_w)
			fore_g = arm_g * skel.get_bone_pose(fore)
			var hand_g := fore_g * skel.get_bone_pose(hand)
			var cur2 := (hand_g.origin - fore_g.origin).normalized()
			var q2 := Quaternion(cur2, (fwd * 0.92 + down * 0.30 - right * (0.12 * sgn)).normalized())
			_turn(fore, arm_g, q2, arm_w)

## Phase 9a: world positions of the left and right handlebar grips; grip_w 0 = old pose.
var grip_l := Vector3.ZERO
var grip_r := Vector3.ZERO
var grip_w := 0.0
## B5: a seated car driver's hands reach forward to the steering wheel (they hung down by the seat)
var reach_w := 0.0

## Two-bone IK, shoulder -> elbow -> hand, in skeleton space. The elbow bends down and out.
func _grip_ik(right: Vector3) -> void:
	skel.force_update_all_bone_transforms()
	var to_skel := skel.global_transform.affine_inverse()
	var down := (_skel_basis().inverse() * Vector3(0, -1, 0)).normalized()
	for side in ["Left", "Right"]:
		var arm := skel.find_bone(side + "Arm")
		var fore := skel.find_bone(side + "ForeArm")
		var hand := skel.find_bone(side + "Hand")
		if arm < 0 or fore < 0 or hand < 0:
			continue
		var sgn := 1.0 if side == "Right" else -1.0
		var target: Vector3 = to_skel * (grip_r if side == "Right" else grip_l)
		var par_g := skel.get_bone_global_pose(skel.get_bone_parent(arm))
		var arm_g := par_g * skel.get_bone_pose(arm)
		var fore_g := arm_g * skel.get_bone_pose(fore)
		var hand_g := fore_g * skel.get_bone_pose(hand)
		var s0 := arm_g.origin
		var a := (fore_g.origin - s0).length()
		var b := (hand_g.origin - fore_g.origin).length()
		if a < 0.01 or b < 0.01:
			continue
		var to := target - s0
		var d := clampf(to.length(), absf(a - b) + 0.01, a + b - 0.005)
		var dir := to.normalized()
		var pole := (down + right * (0.6 * sgn)).normalized()
		var perp := pole - dir * pole.dot(dir)
		if perp.length() < 0.001:
			continue
		perp = perp.normalized()
		var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
		var elbow := s0 + dir * (a * cos_a) + perp * (a * sqrt(1.0 - cos_a * cos_a))
		var q1 := Quaternion((fore_g.origin - s0).normalized(), (elbow - s0).normalized())
		arm_g = _turn(arm, par_g, q1, grip_w)
		fore_g = arm_g * skel.get_bone_pose(fore)
		hand_g = fore_g * skel.get_bone_pose(hand)
		var hand_to := s0 + dir * d
		var q2 := Quaternion((hand_g.origin - fore_g.origin).normalized(), (hand_to - fore_g.origin).normalized())
		_turn(fore, arm_g, q2, grip_w)

## World position of a bone (smoke test: nothing of the body may pass through a car's shell).
## Phase 10am: leave the seated pose for good: weights to zero and every bone back on the idle clip
## (the seated pose is written onto the bones by hand, so it must not linger after getting out).
func clear_sit() -> void:
	sit_w = 0.0
	lean_w = 0.0
	straddle = 0.0
	grip_w = 0.0
	reach_w = 0.0
	if not ok:
		return
	skel.reset_bone_poses()
	cur = ""
	_play("idle")
	player.seek(player.current_animation_position, true)

func bone_world(name: String) -> Vector3:
	var b := skel.find_bone(name)
	if b < 0:
		return global_position
	skel.force_update_all_bone_transforms()
	return skel.global_transform * skel.get_bone_global_pose(b).origin

## F3: old name pose_arrested, kept as an alias below.
func pose_recovered() -> void:
	_play("idle")
	if player:
		player.speed_scale = 0.3

func pose_arrested() -> void:
	pose_recovered()
