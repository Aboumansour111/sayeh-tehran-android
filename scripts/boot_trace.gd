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

## 10bw (Godot 4.8 closed at launch on the owner's phone): the earliest checkpoint. Called by the
## Progress autoload before the main scene loads: reads the previous run's trace first, then starts this
## run's trace with the engine version, the Android version and the GPU, so a death before the main
## scene (or inside the engine before any script: see _died_unscripted) is told apart on the next start.
static var _early_done := false
static var _prev_cache := ""
static var unscripted := false   # the previous run left a log but never reached a script checkpoint

## Godot 4.8 migration probes (branch godot-4.8): CI writes res://probe.txt ("P2".."P4") into probe APKs.
static var probe := ""
## Full CopyShaderGLES3 failure block from the previous process, shown in a scrollable panel.
static var driver_report := ""
const DRIVER_REPORT_PATH := "user://copy_shader_report.txt"

static func early() -> void:
	if _early_done:
		return
	_early_done = true
	if FileAccess.file_exists("res://probe.txt"):
		probe = FileAccess.get_file_as_string("res://probe.txt").strip_edges()
	_prev_cache = _previous()
	_t0 = Time.get_ticks_msec()
	_f = FileAccess.open(PATH, FileAccess.WRITE)
	var vi := Engine.get_version_info()
	if probe != "":
		mark("probe " + probe)
	mark("launch godot %s %s %s / %s / %s" % [vi.get("string", "?"), OS.get_name(), OS.get_version(),
		RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()])

## The previous run's trace when it did not reach "ready" (else ""), plus the end of its log.
static func previous() -> String:
	if _early_done:
		return _prev_cache
	return _previous()

static func _previous() -> String:
	if not FileAccess.file_exists(PATH):
		return _died_unscripted()
	var txt := FileAccess.get_file_as_string(PATH).strip_edges()
	if txt == "" or txt.ends_with("ready"):
		return _died_unscripted()
	var lines := txt.split("\n")
	prev_last = lines[lines.size() - 1]
	# phase 5f: the first lines (phone, GPU, copy-shader check, safe switches of that start) and the last ones
	var head: Array = []
	for i in mini(4, lines.size()):
		if i < lines.size() - 6:
			head.append(lines[i].substr(0, 150))
	var out := "اجرای قبلی اینجا متوقف شد:\n"
	if not head.is_empty():
		out += "\n".join(head) + "\n...\n"
	out += "\n".join(lines.slice(maxi(lines.size() - 6, 0)))
	driver_report = _extract_driver_report()
	if driver_report != "":
		var report_file := FileAccess.open(DRIVER_REPORT_PATH, FileAccess.WRITE)
		if report_file:
			report_file.store_string(driver_report)
			report_file.flush()
		out += "\nگزارش کامل خطای CopyShaderGLES3 در پنجرهٔ اسکرولی پایین نمایش داده می‌شود؛ در user://copy_shader_report.txt ذخیره شد."
	else:
		var logs := _log_tail(20 if probe != "" else 12)
		if logs != "":
			out += "\n--- log ---\n" + logs
	return out

## 10bw: the run before this one wrote a log (Godot's own, user://logs) but not one "BOOT" line: it died
## inside the engine before the first game script ran (renderer start, GPU driver). Its log tail is
## returned for the loading screen; "" otherwise.
static func _died_unscripted() -> String:
	var pick := _prev_log()
	if pick == "":
		return ""
	var txt := FileAccess.get_file_as_string("user://logs/" + pick)
	if txt.strip_edges() == "" or "BOOT " in txt:
		return ""
	unscripted = true
	prev_last = "engine"
	var out := "اجرای قبلی پیش از اولین اسکریپت بازی بسته شد (داخل موتور یا درایور گرافیک).\n"
	var ver := ""
	for l in txt.split("\n"):
		if l.begins_with("Godot Engine") or "OpenGL API" in l:
			ver += l.substr(0, 140) + "\n"
	out += ver
	var logs := _log_tail(14)
	if logs != "":
		out += "--- log ---\n" + logs
	return out

## Extract the complete CopyShaderGLES3 link-error block from the previous engine log.
## Godot's stock log does not expose the generated variant/specialization defines; do not guess them.
static func _extract_driver_report() -> String:
	var pick := _prev_log()
	if pick == "":
		return ""
	var path := "user://logs/" + pick
	if not FileAccess.file_exists(path):
		return ""
	var lines := FileAccess.get_file_as_string(path).split("\n")
	var start := -1
	for i in lines.size():
		if "CopyShaderGLES3" in lines[i] and "Program linking failed" in lines[i]:
			start = i
			break
	if start < 0:
		return ""
	var keep: Array[String] = []
	var blanks := 0
	for i in range(start, mini(lines.size(), start + 48)):
		var line := str(lines[i])
		if line.strip_edges() == "":
			blanks += 1
			if blanks >= 2:
				break
		else:
			blanks = 0
		keep.append(line)
	var report := "فایل منبع: %s\n" % path
	report += "واریانت/define: در لاگ استاندارد موتور ثبت نشده؛ نام CopyShaderGLES3 تنها شناسهٔ موجود است.\n"
	report += "\n".join(keep)
	return report

## The newest dated log in user://logs (the run before this one), or "".
static func _prev_log() -> String:
	var d := DirAccess.open("user://logs")
	if d == null:
		return ""
	var files := Array(d.get_files())
	files.sort()
	var pick := ""
	for f in files:
		if f != "godot.log":
			pick = f   # the newest dated one is the run before this one
	return pick

## The last error lines of the previous log (Godot keeps the older logs with a date in the name).
static func _log_tail(n: int) -> String:
	var pick := _prev_log()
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
			after = 8 if probe != "" else 3   # 4.8 probes: all of the driver's words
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
	if _f == null:   # 10bw: early() (Progress autoload) normally opened it already
		_t0 = Time.get_ticks_msec()
		_f = FileAccess.open(PATH, FileAccess.WRITE)
	mark("start " + OS.get_model_name() + " " + RenderingServer.get_video_adapter_name() + " / "
		+ RenderingServer.get_video_adapter_vendor() + " / " + RenderingServer.get_video_adapter_api_version())
	mark("renderer " + str(RenderingServer.call("get_current_rendering_method")) if RenderingServer.has_method("get_current_rendering_method") else "renderer " + str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", "?")))   # 10by: Vulkan "mobile" on phones, GL fallback
	# Phase 5e: Godot 4.3 compiles every CopyShaderGLES3 variant when the renderer starts, before any game
	# script runs. If this run's log already holds the link error here, it comes from engine start (every
	# build), not from a step of ours.
	if FileAccess.file_exists(LOG):
		var early := FileAccess.get_file_as_string(LOG)
		mark("copy shader link error before boot: %s" % ("yes" if "CopyShaderGLES3" in early else "no"))
	mark("safe %s: models=%s warm=%s vans=%s" % [SAFE_BUILD, ModelsV2.disabled, safe_warm, CarModels.no_vans])
	if OS.has_feature("mobile"):
		mark("render safe %s: off=%s testing=%s culprits=%s" % [RENDER_BUILD, ",".join(render_off) if not render_off.is_empty() else "-", render_testing if render_testing != "" else "-", ",".join(render_culprits) if not render_culprits.is_empty() else "-"])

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
			if str(k).begins_with("render_") or str(k) == "safe_build":
				keep[k] = d[k]
		if keep.is_empty():
			if FileAccess.file_exists(SAFE):
				DirAccess.remove_absolute(SAFE)
		else:
			save_safe(keep)
		_f = null   # closed: later steps (streaming while playing) are not traced

## Phase 5e/5f (phone crash at loading, phones only): render features that may kill the owner's GPU driver.
## Phase 5f: a new build (RENDER_BUILD) starts with every feature ON, as e54e022 drew (the last build that
## opened on the owner's phone). Only when a start dies are all of them turned off ("started"); from then on
## each start after one that reached "ready" turns one back on ("testing"); if that start dies, the feature
## is the culprit and stays off, else it stays on. Bump RENDER_BUILD to run the test again.
## Phase 10ad: "scale" is no longer tested (render scale ran fine on the owner's phone in build 205; phone
## builds 210/211 showed res 1.00 on every level, i.e. scale was left off by this test), and RENDER_BUILD
## r3 starts the test afresh with every feature on.
## 10bw: "msaa" (3D MSAA off) added; RENDER_BUILD r4 / SAFE_BUILD s3: the first Godot 4.8 build starts both
## tests afresh (the flags the 4.8 crash of build 271 left were made by a different engine).
## 10bz: r5 adds "skybg" (no sky in the renderer, a textured dome instead), "scale" again (3D at full
## resolution, no upscale copy) and "shadow" (no sun shadows): builds 274/276 died in the first 3D frame
## even with the r4 keys all off.
const RENDER_KEYS := ["adjust", "sky", "fog", "tex", "msaa", "skybg", "scale", "shadow"]
const RENDER_BUILD := "r6"   # 10ca: back on 4.3, start the test afresh
## Phase 5f: a new build clears every safe-mode flag of the builds before it (their traces were not this code).
const SAFE_BUILD := "s4"   # 10ca: the 4.8 crash flags were made by another engine
static var safe_warm := false
static var render_off: Array = []
static var render_testing := ""
static var render_culprits: Array = []

static func render_is_off(key: String) -> bool:
	return render_off.has(key)

## Updates the render keys of the safe-mode dictionary for this start; returns the loading-screen line.
static func render_safe(safe: Dictionary, prev_died: bool) -> String:
	if not OS.has_feature("mobile"):
		return ""
	if probe == "P2":   # probe P2: every render key off on every start (no sky, shadow, MSAA, scale, fog...)
		render_off = RENDER_KEYS.duplicate()
		return "کاوشی P2: همهٔ قابلیت‌های رندر خاموش: " + ",".join(render_off)
	var fresh := str(safe.get("render_build", "")) != RENDER_BUILD
	if fresh:
		safe["render_build"] = RENDER_BUILD
		safe["render_off"] = []
		safe["render_testing"] = ""
		safe["render_culprits"] = []
		safe["render_started"] = false
	var off: Array = safe.get("render_off", [])
	var testing := str(safe.get("render_testing", ""))
	var culprits: Array = safe.get("render_culprits", [])
	var started := bool(safe.get("render_started", false))
	if not fresh and prev_died:
		if testing != "":
			if not culprits.has(testing):
				culprits.append(testing)
			if not off.has(testing):
				off.append(testing)
			testing = ""
		elif not started:
			started = true
			off = RENDER_KEYS.duplicate()
	elif not fresh and started:
		testing = ""
		for k in RENDER_KEYS:
			if off.has(k) and not culprits.has(k):
				off.erase(k)
				testing = k
				break
	safe["render_started"] = started
	safe["render_off"] = off
	safe["render_testing"] = testing
	safe["render_culprits"] = culprits
	render_off = off
	render_testing = testing
	render_culprits = culprits
	return "رندر امن (%s): خاموش: %s | آزمایش این اجرا: %s | مقصر: %s" % [RENDER_BUILD,
		",".join(off) if not off.is_empty() else "-", testing if testing != "" else "-",
		",".join(culprits) if not culprits.is_empty() else "-"]
