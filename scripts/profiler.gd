class_name Profiler
extends RefCounted
## Stage 2 profiling. `report()` measures the current view: draw calls of the colour pass and the
## shadow pass apart, CPU time of scripts (process) and physics, the render thread's CPU and GPU
## time, and how many draw calls each group of the scene costs (found by hiding that group for a
## few frames). The lines start with "PROFILE" so CI logs can be grepped.
## In CI the renderer is software (llvmpipe), so times there are only relative; draw calls are exact.
## The Compatibility renderer counts shadow-pass draws in the colour pass (shadow= stays 0); the
## sun_shadow figure (sun shadows switched off for two frames) is the shadow pass's real cost.

## Phase 10aa: script time by part. Each timed _process/_physics_process adds its microseconds here
## while `on` (the stats line is shown); the HUD reads ms per frame twice a second.
const PARTS := ["cars", "traffic", "npc", "walkers", "player", "stream", "map", "miss", "sound", "day", "main", "ui", "other"]
static var on := false
static var force := false   # BENCH turns the timing on without the stats line
static var _acc := {}
static var _part_frames := 0

static var _cur := {}
static var _worst_us := 0
static var _worst_part := ""

static func add(part: String, usec: int) -> void:
	_acc[part] = _acc.get(part, 0) + usec
	_cur[part] = _cur.get(part, 0) + usec

## Phase 10af (roadmap 2-3): also keeps the slowest frame's script time and its biggest part since the
## last part_line, so a hitch shows which part caused it.
static func frame() -> void:
	_part_frames += 1
	var sum := 0
	var top := ""
	var top_us := -1
	for k in _cur:
		sum += _cur[k]
		if _cur[k] > top_us:
			top_us = _cur[k]
			top = k
	if sum > _worst_us:
		_worst_us = sum
		_worst_part = "%s %.1f" % [top, top_us / 1000.0]
	_cur.clear()

## "cars 3.1  npc 1.2 ..." in ms per frame since the last call (ASCII digits), then the sums reset.
## 10bw: with `process_ms` (Performance.TIME_PROCESS, which also holds the engine's own frame work and the
## whole draw submission, RenderingServer.draw) the rest after the game's parts is shown as "engine+draw".
static func part_line(process_ms := -1.0) -> String:
	var n := maxi(_part_frames, 1)
	var out := PackedStringArray()
	var game := 0.0
	for k in PARTS:
		var ms: float = _acc.get(k, 0) / 1000.0 / n
		game += ms
		out.append("%s %.1f" % [k, ms])
	if process_ms >= 0.0:
		out.append("| game %.1f  engine+draw %.1f" % [game, maxf(process_ms - game, 0.0)])
	var worst := "  | worst %.1f (%s)" % [_worst_us / 1000.0, _worst_part] if _worst_us > 0 else ""
	_acc.clear()
	_part_frames = 0
	_worst_us = 0
	_worst_part = ""
	return "  ".join(out) + worst

const GROUPS := ["cars", "people", "player", "trees", "blocks", "ground", "lamps", "flowers", "landmarks", "sky_far", "streamed", "places"]

static func _vp_info(vp: RID, kind: int, what: int) -> int:
	return RenderingServer.viewport_get_render_info(vp, kind, what)

## Draw calls of the last frame: [colour pass, shadow pass, canvas].
static func draws(vp: Viewport) -> Array:
	var r := vp.get_viewport_rid()
	return [
		# [3]: triangles of the frame (colour + shadow in Compatibility), for the per-group tris (v9.5)

		_vp_info(r, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		_vp_info(r, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		_vp_info(r, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		_vp_info(r, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
	]

static func _group_of(n: Node) -> String:
	var nm := String(n.name)
	if n is Car:
		return "cars"
	if n is Npc:
		return "people"
	if n is Player:
		return "player"
	if nm == "Trees" or nm == "Trunks":
		return "trees"
	if nm.begins_with("CityBlocks_"):
		return "blocks"
	if nm in ["Ground", "Road", "Walk", "Grass", "Paint"]:
		return "ground"
	if nm.begins_with("Lamps") or nm.begins_with("@MultiMeshInstance3D"):
		return "lamps"
	if nm == "Flowers":
		return "flowers"
	if nm in ["AzadiTower", "MiladTower"]:
		return "landmarks"
	if nm == "Alborz":
		return "sky_far"
	if nm == "Streamer":
		return "streamed"
	if nm == "Places":
		return "places"
	return ""

static func _sun(main: Node) -> DirectionalLight3D:
	for c in main.get_children():
		if c is DirectionalLight3D and (c as DirectionalLight3D).shadow_enabled:
			return c
	return null

static func _frames(main: Node, n: int) -> void:
	for i in n:
		await main.get_tree().process_frame
	await RenderingServer.frame_post_draw

## Draw calls once the (paused) scene has settled for two frames.
static func _stable(main: Node) -> Array:
	await _frames(main, 2)
	return draws(main.get_viewport())

## Measures the current view and prints PROFILE lines. Restores everything it hides.
static func report(main: Node, label: String, log_path := "", per_group := true) -> String:
	var vp := main.get_viewport()
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	await _frames(main, 4)
	var proc := 0.0
	var phys := 0.0
	var rcpu := 0.0
	var rgpu := 0.0
	var n := 4
	for i in n:
		await _frames(main, 1)
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		rcpu += RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid())
		rgpu += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
	# Freeze traffic and walkers so every measurement sees the same scene.
	var was_paused := main.get_tree().paused
	main.get_tree().paused = true
	await _frames(main, 2)
	var d: Array = await _stable(main)
	var objs := _vp_info(vp.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
	var prims := _vp_info(vp.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var sprims := _vp_info(vp.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var out := "PROFILE %s draws colour=%d shadow=%d canvas=%d total=%d objects=%d tris=%dk shadow_tris=%dk" % [
		label, d[0], d[1], d[2], d[0] + d[1] + d[2], objs, prims / 1000, sprims / 1000]
	out += "\nPROFILE %s ms(relative in CI) process=%.2f physics=%.2f render_cpu=%.2f render_gpu=%.2f nodes=%d physics_active=%d pairs=%d" % [
		label, proc / n, phys / n, rcpu / n, rgpu / n, Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)]
	# Cost of each group: hide it, measure, show it again.
	var by_group := {}
	for c in main.get_children():
		var g := _group_of(c)
		if g != "" and c is Node3D and (c as Node3D).visible:
			if not by_group.has(g):
				by_group[g] = []
			by_group[g].append(c)
	var parts: Array = []
	for g in GROUPS:
		if not per_group or not by_group.has(g):
			continue
		var base: Array = await _stable(main)
		for c: Node3D in by_group[g]:
			c.visible = false
		var dg: Array = await _stable(main)
		for c: Node3D in by_group[g]:
			c.visible = true
		parts.append("%s=%d+%d/%dk" % [g, base[0] - dg[0], base[1] - dg[1], (base[3] - dg[3]) / 1000])
	var sun := _sun(main)
	if sun != null and per_group:
		var base: Array = await _stable(main)
		sun.shadow_enabled = false
		var ds: Array = await _stable(main)
		sun.shadow_enabled = true
		parts.append("sun_shadow=%d/%dk" % [base[0] + base[1] - ds[0] - ds[1], (base[3] - ds[3]) / 1000])
	var ui := main.get("ui") as TouchUI
	if ui != null and ui.root.visible:
		var base: Array = await _stable(main)
		ui.root.visible = false
		var du: Array = await _stable(main)
		ui.root.visible = true
		parts.append("hud_canvas=%d" % (base[2] - du[2]))
		# v9.5 A: what each visible HUD child costs (hide it alone, measure, show it again)
		var hud: Array = []
		for c in ui.root.get_children():
			if c is CanvasItem and (c as CanvasItem).visible:
				var b0: Array = await _stable(main)
				(c as CanvasItem).visible = false
				var b1: Array = await _stable(main)
				(c as CanvasItem).visible = true
				if b0[2] != b1[2]:
					hud.append("%s=%d" % [c.name, b0[2] - b1[2]])
		out += "\nPROFILE %s hud children: %s" % [label, " ".join(hud)]
	main.get_tree().paused = was_paused
	await _frames(main, 2)
	out += "\nPROFILE %s group draws (colour+shadow/tris): %s" % [label, " ".join(parts)]
	print(out)
	if log_path != "":
		var f := FileAccess.open(log_path, FileAccess.READ_WRITE if FileAccess.file_exists(log_path) else FileAccess.WRITE)
		if f != null:
			f.seek_end()
			f.store_string(out + "\n")
	return out
