class_name Collectibles
extends Node3D
## Phase 5: the hidden marks - small orange courier stickers ("پیک") left round the city by an old
## courier. COUNT of them on route-graph points spread over the map (fixed seed, at least MIN_GAP m apart),
## drawn as one MultiMesh (one draw), each shown only within SHOW_M of the player. Walk or drive through
## one to collect it: a small reward, and the set is kept in the save (flags "mark_<n>").

const COUNT := 24
const MIN_GAP := 260.0
const PICK_R := 3.5
const SHOW_M := 90.0
const REWARD := 10       # thousand toman
const ALL_BONUS := 200   # for the whole set

var points: Array = []   # Vector3
var _mm: MultiMesh
var _check := 0.0
var main: Node

func setup(p_main: Node, astar: AStar3D) -> void:
	main = p_main
	name = "Collectibles"
	var rng := RandomNumberGenerator.new()
	rng.seed = 1404
	var ids := astar.get_point_ids()
	var tries := 0
	while points.size() < COUNT and tries < 4000:
		tries += 1
		var p := astar.get_point_position(ids[rng.randi() % ids.size()])
		var ok := true
		for q in points:
			if (q as Vector3).distance_to(p) < MIN_GAP:
				ok = false
				break
		if ok:
			points.append(p)
	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.9, 0.9, 0.18)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.55, 0.12)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.05)
	mat.emission_energy_multiplier = 0.8   # visible at night too
	mesh.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = mesh
	_mm.instance_count = points.size()
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_refresh(Vector3.ZERO)

func found() -> int:
	var n := 0
	for i in points.size():
		if Progress.flags.get("mark_%d" % i, false):
			n += 1
	return n

## Shows the marks near pos (scale 0 hides one), turned a little each check so they catch the eye.
func _refresh(pos: Vector3) -> void:
	var spin := Time.get_ticks_msec() * 0.002
	for i in points.size():
		var p: Vector3 = points[i]
		var show: bool = not Progress.flags.get("mark_%d" % i, false) and p.distance_to(pos) < SHOW_M
		var s := 1.0 if show else 0.0
		_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, spin + i).scaled(Vector3(s, s, s)), p + Vector3(0, 1.3, 0)))

func _process_timed(delta: float) -> void:
	_check += delta
	if _check < 0.1:
		return
	_check = 0.0
	var pl: Node3D = main.player
	var pos: Vector3 = pl.global_position
	_refresh(pos)
	collect_near(pos)

## Collects a mark within PICK_R of pos; returns its index or -1 (also used by the smoke test).
func collect_near(pos: Vector3) -> int:
	for i in points.size():
		if Progress.flags.get("mark_%d" % i, false):
			continue
		var p: Vector3 = points[i]
		if Vector2(p.x - pos.x, p.z - pos.z).length() < PICK_R:
			Progress.flags["mark_%d" % i] = true
			var n := found()
			var pay := REWARD + (ALL_BONUS if n == points.size() else 0)
			Progress.add_money(pay)
			Progress.save()
			Sfx.play(main, "mission-success", -10.0)
			main.say("نشانهٔ پنهان %s از %s پیدا شد. +%s هزار تومان." % [Progress.fa_num(n), Progress.fa_num(points.size()), Progress.fa_num(pay)], 3.0)
			return i
	return -1

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _process(delta: float) -> void:
	if not Profiler.on:
		_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_timed(delta)
	Profiler.add("other", Time.get_ticks_usec() - t0)
