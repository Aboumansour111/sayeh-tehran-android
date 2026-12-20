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
	var logs := _log_tail(8)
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
	for l in lines:
		if "ERROR" in l or "SCRIPT" in l or "at:" in l or "signal" in l.to_lower() or "crash" in l.to_lower():
			keep.append(l.substr(0, 110))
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
	mark("start " + OS.get_model_name() + " " + RenderingServer.get_video_adapter_name())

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
		if FileAccess.file_exists(SAFE):
			DirAccess.remove_absolute(SAFE)
		_f = null   # closed: later steps (streaming while playing) are not traced
