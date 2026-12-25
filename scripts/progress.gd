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
	xp = 0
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

## C2: Arash's own cars, bought in the garage with money (thousand toman) and a minimum reputation.
## Iranian cars only, modest prices; the list and prices wait for the owner's decision (one table, easy to
## change). An owned car is kept as a flag "own_<model>" = true, so the save format is unchanged and an old
## save loads with no cars owned.
## F3 (owner delegated, 2026-12-26): Iranian cars only, priced in the ratios of the Iranian market in
## late 2025 / 2026 (Pride 1x, 405 1.6x, Samand 1.7x, Pars 2x, Dena 2.6x, Tara 3x). Early jobs pay about
## 60-150 thousand for 5-8 minutes of play (drive to the start included), so the Pride, the first buy,
## takes about 1-2 hours of play (GARAGE_FIRST_MINUTES checks the estimate in the smoke test).
const GARAGE_UNIT := 1000   # thousand toman for the 1x car
const GARAGE_CARS := [
	{"model": "pride", "fa": "پراید", "price": 1000, "rep": 0},
	{"model": "405", "fa": "پژو ۴۰۵", "price": 1600, "rep": 40},
	{"model": "samand", "fa": "سمند", "price": 1700, "rep": 50},
	{"model": "pars", "fa": "پژو پارس", "price": 2000, "rep": 60},
	{"model": "dena", "fa": "دنا", "price": 2600, "rep": 70},
	{"model": "tara", "fa": "تارا", "price": 3000, "rep": 80},
]
const GARAGE_IRANIAN := ["pride", "405", "samand", "pars", "dena", "tara"]
const GARAGE_FIRST_MINUTES := [60.0, 120.0]

func garage_row(model: String) -> Dictionary:
	for r in GARAGE_CARS:
		if r["model"] == model:
			return r
	return {}

func owns(model: String) -> bool:
	return bool(flags.get("own_" + model, false))

## "" when bought; otherwise why not: "unknown", "owned", "rep" (reputation too low) or "money".
func buy_car(model: String) -> String:
	var r := garage_row(model)
	if r.is_empty():
		return "unknown"
	if owns(model):
		return "owned"
	if rep < int(r["rep"]):
		return "rep"
	if money < int(r["price"]):
		return "money"
	add_money(-int(r["price"]))
	flags["own_" + model] = true
	changed = true
	return ""

func to_dict() -> Dictionary:
	return {"version": VERSION, "money": money, "rep": rep, "skill": skill, "done": done, "flags": flags, "xp": xp}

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
	# F3: XP; a save from before XP gets it from the jobs it finished
	if d.has("xp"):
		xp = maxi(int(d.get("xp", 0)), 0)
	else:
		var n := 0
		for k in done:
			n += int(done[k])
		xp = n * OLD_XP_PER_JOB
	changed = true
	return true

func save(path := PATH) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict()))
	f.close()
	# A1: keep the last good save as .bak before it is replaced (only when it still parses, so a broken
	# file never overwrites a good backup)
	if FileAccess.file_exists(path) and _read_dict(path).size() > 0:
		DirAccess.copy_absolute(path, path + ".bak")
	# write then rename, so a crash mid-write never leaves a half file
	return DirAccess.rename_absolute(tmp, path) == OK

## The save at path as a Dictionary, or {} when it is missing, broken or not an object.
func _read_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return j.data if j.data is Dictionary else {}

var last_load := ""   # A1: "ok", "new", "restored" (from .bak) or "reset"; the smoke reads it

## A1: a broken save is renamed to .bad (kept for a bug report, never written over) and the game comes
## back from the .bak copy of the previous good save. Only when both fail does a new game start. A save
## from a newer version is left alone (not renamed): an older build must not destroy it.
func load_game(path := PATH) -> bool:
	reset()
	last_load = "new"
	if not FileAccess.file_exists(path):
		if _load_from(path + ".bak"):
			last_load = "restored"
			return true
		return false
	var d := _read_dict(path)
	if d.size() > 0 and int(d.get("version", 0)) > VERSION:
		last_load = "reset"
		return false
	if d.size() > 0 and from_dict(d):
		last_load = "ok"
		return true
	reset()
	DirAccess.rename_absolute(path, path + ".bad")
	if _load_from(path + ".bak"):
		last_load = "restored"
		push_warning("save was broken: moved to .bad, restored from .bak")
		return true
	last_load = "reset"
	return false

func _load_from(path: String) -> bool:
	var d := _read_dict(path)
	if d.size() > 0 and int(d.get("version", 0)) <= VERSION and from_dict(d):
		return true
	reset()
	return false

## "۱۲۰ هزار تومان" with Persian digits.
func fa_num(n: int) -> String:
	var s := str(n)
	var out := ""
	for ch in s:
		out += "۰۱۲۳۴۵۶۷۸۹"[int(ch)] if ch >= "0" and ch <= "9" else ch
	return out

## F3 (owner delegated, 2026-12-26): the courier level comes from experience points. Every finished
## delivery, mission or race gives job_xp; going from level L to L+1 takes 100 * L^1.5 XP. The XP is saved
## ("xp"); a save from before has none, so it is worked out from the jobs it has finished (OLD_XP_PER_JOB
## for every completion).
const XP_BASE := 40
const XP_RACE := 20          # extra for a race or a rush job
const OLD_XP_PER_JOB := 60
var xp := 0

static func job_xp(reward: int, kind: String) -> int:
	return XP_BASE + maxi(reward, 0) / 4 + (XP_RACE if kind in ["race", "rush"] else 0)

static func xp_for_next(lvl: int) -> int:
	return int(round(100.0 * pow(float(lvl), 1.5)))

static func level_for_xp(x: int) -> int:
	var lvl := 1
	var need := xp_for_next(1)
	while x >= need and lvl < 99:
		x -= need
		lvl += 1
		need = xp_for_next(lvl)
	return lvl

func add_xp(k: int) -> void:
	xp = maxi(xp + k, 0)
	changed = true

func level() -> int:
	return level_for_xp(xp)

func hud_line() -> String:
	return "کیف پول: %s هزار تومان   اعتبار: %s" % [fa_num(money), fa_num(rep)]
