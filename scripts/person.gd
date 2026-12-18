class_name Person
extends Node3D
## A real rigged character (glTF with PBR textures and a skeleton) that walks,
## runs and idles with baked animation clips. Faces -Z like the rest of the game.
##
## look keys:
##   model  : "arash", "npc_business", "npc_elder", "npc_teen", "npc_worker"
##   skin   : optional variant of the base color texture, e.g. "red" -> baseColor_red.jpg
##   cap    : true to put a dark baseball cap on the head

const MODELS := ["npc_business", "npc_elder", "npc_teen", "npc_worker"]
const CAP_SCENE := "res://assets/props/cap/cap.gltf"

static var _scenes := {}
static var _mats := {}

var model_name := ""
var root: Node3D
var skel: Skeleton3D
var player: AnimationPlayer
var mesh: MeshInstance3D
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
	mesh = _find(root, "MeshInstance3D") as MeshInstance3D
	if skel == null or player == null or mesh == null:
		push_error("Person: %s has no skeleton/animation/mesh" % model_name)
		return
	mesh.visibility_range_end = 140.0
	mesh.visibility_range_end_margin = 10.0
	var variant: String = look.get("skin", "")
	if variant != "":
		mesh.set_surface_override_material(0, _variant_mat(model_name, variant, mesh.mesh.surface_get_material(0)))
	_make_idle()
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_arm_bone = skel.find_bone("RightArm")
	_hand_bone = skel.find_bone("RightHand")
	_play("idle")
	player.seek(randf() * 0.5, true)
	if look.get("cap", false):
		_add_cap()
	ok = true

static func _variant_mat(mname: String, variant: String, base: Material) -> Material:
	var key := mname + ":" + variant
	if not _mats.has(key):
		var m := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.albedo_texture = load("res://assets/people/%s/baseColor_%s.jpg" % [mname, variant])
		_mats[key] = m
	return _mats[key]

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
		_play("run", clampf(amount / 2.0, 0.8, 1.3))
	# far away people update their skeleton less often
	if lod_far:
		_skip += 1
		if _skip % 3 != 0:
			return
		delta *= 3.0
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

func pose_arrested() -> void:
	_play("idle")
	if player:
		player.speed_scale = 0.3
