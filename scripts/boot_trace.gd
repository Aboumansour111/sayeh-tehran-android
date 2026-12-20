class_name BootTrace
extends RefCounted
## Phase 5 (phone crash at loading): each loading step writes one line to user://boot_trace.txt and
## flushes it, so a run that dies on the phone leaves the last step it reached. The next start reads it
## before writing a new one and the loading screen shows it (with the tail of Godot's own log, which this
## project now also writes on phones), for a screenshot. A run that reaches the title writes "ready".

const PATH := "user://boot_trace.txt"
const LOG := "user://logs/godot.log"

static var _f: FileAccess
## The last line the previous run wrote when it did not reach "ready" ("" otherwise).
static var prev_last := ""
static var _t0 := 0

## The previous run's trace when it did not reach "ready" (else ""), plus the end of its log.
static func previous() -> String:
	if not FileAccess.file_exists(PATH):
		return ""
	var txt := FileAccess.get_file_as_string(PATH).strip_edges()
	if txt == "" or txt.ends_with("ready"):
		return ""
	var lines := txt.split("\n")
	prev_last = lines[lines.size() - 1]
	var out := "اجرای قبلی اینجا متوقف شد:\n" + "\n".join(lines.slice(maxi(lines.size() - 4, 0)))
	var logs := _log_tail(12)
	if logs != "":
		out += "\n--- log ---\n" + logs
	return out

## The last error lines of the previous log (Godot keeps the older logs with a date in the name).
static func _log_tail(n: int) -> String:
	var d := DirAccess.open("user://logs")
	if d == null:
		return ""
	var files := Array(d.get_files())
	files.sort()
	var pick := ""
	for f in files:
		if f != "godot.log":
			pick = f   # the newest dated one is the run before this one
	if pick == "":
		return ""
	var lines := FileAccess.get_file_as_string("user://logs/" + pick).split("\n")
	var keep: Array = []
	var after := 0   # phase 5e: the driver's own words follow a "linking failed" / "compilation failed" line
	for l in lines:
		if after > 0 and l.strip_edges() != "":
			keep.append("  " + l.substr(0, 108))
			after -= 1
		elif "ERROR" in l or "SCRIPT" in l or "at:" in l or "signal" in l.to_lower() or "crash" in l.to_lower() or "OpenGL API" in l:
			keep.append(l.substr(0, 110))
		if "linking failed" in l or "compilation failed" in l:
			after = 3
	return "\n".join(keep.slice(maxi(keep.size() - n, 0)))

const SAFE := "user://safe_mode.json"

## Safe-mode flags kept from earlier starts that died (cleared when a start reaches "ready").
static func safe_flags() -> Dictionary:
	if not FileAccess.file_exists(SAFE):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAFE))
	return d if d is Dictionary else {}

static func save_safe(d: Dictionary) -> void:
	var f := FileAccess.open(SAFE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))

static func start() -> void:
	_t0 = Time.get_ticks_msec()
	_f = FileAccess.open(PATH, FileAccess.WRITE)
	mark("start " + OS.get_model_name() + " " + RenderingServer.get_video_adapter_name() + " / "
		+ RenderingServer.get_video_adapter_vendor() + " / " + RenderingServer.get_video_adapter_api_version())
	# Phase 5e: Godot 4.3 compiles every CopyShaderGLES3 variant when the renderer starts, before any game
	# script runs. If this run's log already holds the link error here, it comes from engine start (every
	# build), not from a step of ours.
	if FileAccess.file_exists(LOG):
		var early := FileAccess.get_file_as_string(LOG)
		mark("copy shader link error before boot: %s" % ("yes" if "CopyShaderGLES3" in early else "no"))
	if OS.has_feature("mobile"):
		mark("render safe: off=%s testing=%s culprits=%s" % [",".join(render_off), render_testing if render_testing != "" else "-", ",".join(render_culprits)])

static func mark(step: String) -> void:
	if _f == null:
		return
	# memory with each step: a phone that kills the game for memory leaves the climb in the trace
	var mem := OS.get_static_memory_usage() / 1048576
	var vid := int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576)
	_f.store_line("%d ms %s (%d MB, gpu %d MB)" % [Time.get_ticks_msec() - _t0, step, mem, vid])
	_f.flush()
	print("BOOT ", step)
	if step == "ready":
		# the model / warm-up / van flags end here; the render test (phase 5e) goes on across starts
		var keep := {}
		var d := safe_flags()
		for k in d:
			if str(k).begins_with("render_"):
				keep[k] = d[k]
		if keep.is_empty():
			if FileAccess.file_exists(SAFE):
				DirAccess.remove_absolute(SAFE)
		else:
			save_safe(keep)
		_f = null   # closed: later steps (streaming while playing) are not traced

## Phase 5e (phone crash at loading, phones only): render features that may kill the owner's GPU driver.
## A new build (RENDER_BUILD) starts with all of them off. Each start after one that reached "ready" turns
## one back on ("testing"); if that start dies, the feature is the culprit and stays off, else it stays on.
## So a few starts prove which feature kills the phone. Bump RENDER_BUILD to run the test again.
##   adjust: Environment adjustments (contrast / saturation / night brightness; post shader USE_BCS)
##   scale:  3D view drawn smaller and upscaled (scaling_3d_scale < 1: intermediate buffer + post copy)
##   sky:    ambient and reflections from the panorama sky (radiance cubemap update and filtering)
##   fog:    distance fog
##   tex:    the 13 landmark / van pictures imported lossless without mipmaps (models_v2/tex)
const RENDER_KEYS := ["adjust", "scale", "sky", "fog", "tex"]
const RENDER_BUILD := "r1"
static var render_off: Array = []
static var render_testing := ""
static var render_culprits: Array = []

static func render_is_off(key: String) -> bool:
	return render_off.has(key)

## Updates the render keys of the safe-mode dictionary for this start; returns the loading-screen line.
static func render_safe(safe: Dictionary, prev_died: bool) -> String:
	if not OS.has_feature("mobile"):
		return ""
	var fresh := str(safe.get("render_build", "")) != RENDER_BUILD
	if fresh:
		safe["render_build"] = RENDER_BUILD
		safe["render_off"] = RENDER_KEYS.duplicate()
		safe["render_testing"] = ""
		safe["render_culprits"] = []
	var off: Array = safe.get("render_off", [])
	var testing := str(safe.get("render_testing", ""))
	var culprits: Array = safe.get("render_culprits", [])
	if testing != "":
		if prev_died:
			if not culprits.has(testing):
				culprits.append(testing)
			if not off.has(testing):
				off.append(testing)
		testing = ""
	if not fresh and not prev_died:
		for k in RENDER_KEYS:
			if off.has(k) and not culprits.has(k):
				off.erase(k)
				testing = k
				break
	safe["render_off"] = off
	safe["render_testing"] = testing
	safe["render_culprits"] = culprits
	render_off = off
	render_testing = testing
	render_culprits = culprits
	return "رندر امن (%s): خاموش: %s | آزمایش این اجرا: %s | مقصر: %s" % [RENDER_BUILD,
		",".join(off) if not off.is_empty() else "-", testing if testing != "" else "-",
		",".join(culprits) if not culprits.is_empty() else "-"]
