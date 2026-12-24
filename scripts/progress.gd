extends Node
## Autoload "Progress" (project.godot). Was a static-only class; on the owner's Adreno phone touching its
## static state crashed at startup, so the state now lives on one node that stays alive.
## Phase 2: the player's progress (wallet, reputation, driving skill, finished missions), kept in one
## local, versioned JSON file. Fully offline. A missing or broken file starts a new game.

const PATH := "user://sayeh_save.json"
const VERSION := 1
const START_MONEY := 100   # thousand toman
const START_REP := 50

var money := START_MONEY
var rep := START_REP      # 0..100, instead of police stars
var skill := 0.0          # grows with clean driving on jobs
var done := {}            # mission id -> times finished
var flags := {}           # story flags ("office", "chapter1_done")
var changed := true       # HUD redraws its line only when this is set

## 10bw: the first game code that runs (autoloads load before the main scene): the boot trace starts here.
func _enter_tree() -> void:
	BootTrace.early()

func reset() -> void:
	money = START_MONEY
	rep = START_REP
	skill = 0.0
	done = {}
	flags = {}
	changed = true

func add_money(k: int) -> void:
	money = maxi(money + k, 0)
	changed = true

func add_rep(k: int) -> void:
	rep = clampi(rep + k, 0, 100)
	changed = true

func finish(id: String) -> void:
	done[id] = int(done.get(id, 0)) + 1
	changed = true

func is_done(id: String) -> bool:
	return int(done.get(id, 0)) > 0

func to_dict() -> Dictionary:
	return {"version": VERSION, "money": money, "rep": rep, "skill": skill, "done": done, "flags": flags}

func from_dict(d: Dictionary) -> bool:
	if int(d.get("version", 0)) < 1 or int(d.get("version", 0)) > VERSION:
		return false
	money = maxi(int(d.get("money", START_MONEY)), 0)
	rep = clampi(int(d.get("rep", START_REP)), 0, 100)
	skill = maxf(float(d.get("skill", 0.0)), 0.0)
	done = {}
	var dd = d.get("done", {})
	if dd is Dictionary:
		for k in dd:
			done[String(k)] = int(dd[k])
	flags = {}
	var ff = d.get("flags", {})
	if ff is Dictionary:
		for k in ff:
			var v = ff[k]
			flags[String(k)] = float(v) if (v is float or v is int) else bool(v)   # phase 5: the hour is a number
	changed = true
	return true

func save(path := PATH) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict()))
	f.close()
	# write then rename, so a crash mid-write never leaves a half file
	return DirAccess.rename_absolute(tmp, path) == OK

func load_game(path := PATH) -> bool:
	reset()
	if not FileAccess.file_exists(path):
		return false
	var txt := FileAccess.get_file_as_string(path)
	var j := JSON.new()
	if j.parse(txt) != OK:
		return false
	var d = j.data
	if not (d is Dictionary):
		return false
	if not from_dict(d):
		reset()
		return false
	return true

## "۱۲۰ هزار تومان" with Persian digits.
func fa_num(n: int) -> String:
	var s := str(n)
	var out := ""
	for ch in s:
		out += "۰۱۲۳۴۵۶۷۸۹"[int(ch)] if ch >= "0" and ch <= "9" else ch
	return out

## Phase 10be: the top bar's level: one more for every different job finished (a stand-in until the owner
## decides how levels should work).
func level() -> int:
	return 1 + done.size()

func hud_line() -> String:
	return "کیف پول: %s هزار تومان   اعتبار: %s" % [fa_num(money), fa_num(rep)]
