class_name Missions
extends Node3D
## v9.3 gate 3 / phase 2: the jobs on the expanded map, read from data/missions (MissionDef). After the first case, or straight from the
## title with «گشت آزاد», the map shows four starts; drive into one to begin.
##   courier  book parcel from the square to the University of Tehran gate (east), against the clock
##   chase    a suspect car down the Saeedi highway toward Azadegan (south), timed
##   student  pick up a student in Punak, drop at the Science and Research campus (north)
##   taxi     a fare from Tehransar to Azadi Square (west)
## Points come from assets/map/index.json ("missions"), snapped to the road graph by tools/build_map.py.

enum State { IDLE, TO_START, PICKUP, RUN, OVER }

## Phase 2: the jobs are data (data/missions/*.tres, MissionDef), read once into DEFS as dictionaries.
## The old suspect chase stays as a file (enabled = false) for the tests; the new story does not show it.
const FILES := ["courier", "student", "taxi", "chase_legacy", "rush_azadi", "race_saeedi",
	"a1_first_order", "a2_airport_parcel", "a3_hurried_fare", "a4_rival", "a5_office", "a6_first_hire",
	"b1_club_azadi", "b2_club_ekbatan", "c1_niloufar", "c2_cargo_photo",
	"a7_univ_contract", "a8_enghelab_books", "a9_univ_rival", "b3_club_enghelab", "c3_old_bookseller", "c4_laleh_bench",
	"a10_team_shirts", "a11_late_fan", "a12_stadium_contract", "b4_club_stadium", "c5_aunt_arrives", "c6_letters_home",
	"a13_antique_glass", "a14_hot_pizza", "b5_courier_race", "c7_mehdi_stuck", "a15_five_parcels",
	"d1_moving_day", "d2_wedding_cake", "d3_book_van", "d4_fish_tank",
	"e1_fragile_china", "e2_hot_ash", "e3_three_parcels"]
## Phase 4: chapter 1 ends when these are done.
const CHAPTER1 := ["a6", "b2", "c2"]
## Phase 5: each chapter ends when the last job of its three lines is done: [jobs, save flag, closing line].
## Chapter 2 (Enghelab and the university) opens when chapter 1 is done (its first jobs require a6, b2, c2).
const CHAPTERS := [
	[["a6", "b2", "c2"], "chapter1_done", "پایان فصل ۱: میدان آزادی و فرودگاه.\nشرکت پیک آرش راه افتاد؛ فصل ۲ در میدان انقلاب و دانشگاه باز شد."],
	[["a9", "b3", "c4"], "chapter2_done", "پایان فصل ۲: انقلاب و دانشگاه.\nقرارداد دانشگاه مال شرکت توست؛ فصل ۳ در ورزشگاه آزادی و غرب تهران باز شد."],
	[["a12", "b4", "c6"], "chapter3_done", "پایان فصل ۳: ورزشگاه و غرب تهران.\n«پیک آرش» حالا یک شرکت واقعی است و نامه‌ها به خانه رسید. شهر هنوز پر از کار است."],
	# Phase 10ak: chapter 4, the courier's craft (fragile, hot food, the couriers' race, Mehdi, five parcels)
	[["a15", "b5", "c7"], "chapter4_done", "پایان فصل ۴: پیک حرفه‌ای.\nآرش حالا «پیک نمونهٔ» غرب تهران است و مهدی هم به شرکت پیوست."],
]
## Phase 5g: filled by load_defs() from setup(), on the main thread after the scene has loaded.
## It was `static var DEFS: Array = _load_defs()` (since 4c5cc6b, CI #123): load() inside a static
## initializer runs while main.tscn is still loading, and the owner's phone (Adreno, Android) closed a
## few seconds later at the first threaded GLB load. #122 (before it) opens, #123 and later close.
static var DEFS: Array = []

static func load_defs() -> void:
	if not DEFS.is_empty():
		return
	DEFS = _load_defs()

static func _load_defs() -> Array:
	var out := []
	for f in FILES:
		var r := load("res://data/missions/%s.tres" % f) as MissionDef
		if r == null:
			push_error("Missions: cannot load " + f)
			continue
		out.append(r.to_dict())
	return out

const START_R := 9.0
const GOAL_R := 10.0

var main: Node            # Main
var points := {}          # name -> Vector3
var state := State.IDLE
var current := -1
var t_left := 0.0
var done := {}            # id -> true once finished
var starts: Array[Node3D] = []
var goal_marker: Node3D
var rider: Npc            # the student or the taxi fare
var suspect_car: Car
var _route := PackedVector3Array()
var _route_i := 0
var _close_t := 0.0
var _hits_at_pickup := 0.0
var _over_t := 0.0
var cps := PackedVector3Array()   # phase 3: race checkpoints still to pass (first = next)
var cps_total := 0
const CP_R := 14.0
const RUSH_MIN := 450.0
const RUSH_MAX := 950.0
var props_total := 0
var chapter_end := false   # set once chapter 1 ends (smoke test)
var chapter2_end := false  # phase 5
var chapter3_end := false
var chapter4_end := false  # phase 10ak
var stop_i := 0            # phase 10ak: next drop of a "multi" job
var _health0 := 100.0      # phase 10ak: car health when a fragile job started
var dmg_taken := 0.0       # H5: most car health lost since the start of this job
var stops_left: Array = [] # H5: drops still to make of a free-order "multi" job
const PAY_FLOOR := 0.3

## H5: the pay of a variable job after its hits and its waiting (never under PAY_FLOOR of the reward).
static func variable_pay(d: Dictionary, pay: int, dmg: float, elapsed: float) -> int:
	var cut := dmg * float(d.get("hit_penalty", 0.0)) + elapsed * float(d.get("decay_per_s", 0.0))
	if cut <= 0.0:
		return pay
	return maxi(pay - int(cut), int(int(d["reward"]) * PAY_FLOOR))
var result := ""          # last outcome, for the smoke test: "ok:<id>" or "fail:<id>"
## Phase 10aq: clean driving. A job done by car with no crash and no red light pays CLEAN_SHARE of its
## reward on top (at least CLEAN_MIN). Running a red light during a job costs RED_REP reputation, a line
## on screen and the bonus; nobody chases Arash.
const CLEAN_SHARE := 0.2
const CLEAN_MIN := 20
const RED_REP := 1
var clean := true
var reds := 0              # red lights run in this job (smoke test)
var clean_paid := 0        # the last clean-driving bonus (smoke test)
var _drove := false
var _clean_car: Car
var _clean_h := 100.0
var _prev_p := Vector3.INF
var _red_cool := 0.0
## Phase 10aq: "follow": a lead pickup drives from start to goal and Arash keeps up with it.
const LEAD_TOP := 11.0      # m/s on straights (about 40 km/h)
const LEAD_WAIT := 55.0     # the lead slows to a stop while Arash is further behind than this
const LEAD_LOST := 130.0    # further than this for LEAD_LOST_S seconds fails the job
const LEAD_LOST_S := 12.0
var lead_car: Car
var _lead_far_t := 0.0
var _lead_warned := false
## Phase 10aq: "smooth": a delicate load (a cake, a fish tank). Comfort starts at 100 and drops with hard
## braking, hard turns and hits; at 0 the job fails, and the reward scales with what is left.
const SMOOTH_ACC := 3.2     # m/s² of braking or speeding up the load takes without a mark
const SMOOTH_LAT := 3.6     # m/s² sideways
const SMOOTH_RATE := 4.0    # comfort lost per second for each m/s² over
const SMOOTH_HIT := 0.8     # comfort lost per point of car health lost
var comfort := 100.0
var _sm_speed := 0.0
var _sm_yaw := 0.0
var _sm_h := 100.0
var _sm_car: Car

func setup(p_main: Node, index: Dictionary) -> void:
	main = p_main
	Missions.load_defs()
	name = "Missions"
	for k in index["missions"]:
		var v = index["missions"][k]
		if v is Array:
			points[k] = Vector3(v[0], 0, v[1])
	points["courier_drop"] = Places.UNIV_DROP   # v9.5 gate B: in front of the university gate model
	# phase 4: chapter 1 places, snapped to the route graph (tools: nearest graph point to these)
	var astar: AStar3D = main.ui.map.astar
	for k in CH1_POINTS:
		var v: Vector2 = CH1_POINTS[k]
		points[k] = astar.get_point_position(astar.get_closest_point(Vector3(v.x, 0, v.y)))
	for d in DEFS:
		var m := _column(Color(0.35, 0.85, 1.0, 0.30), 3.0)
		add_child(m)
		m.global_position = points[d["start"]]
		m.visible = false
		starts.append(m)
	props_total = StoryProps.build(self, points, astar, main.get("streamer"))   # phase 4: the chapter's places
	goal_marker = _column(Color(1.0, 0.78, 0.2, 0.30), 2.4)
	add_child(goal_marker)
	goal_marker.visible = false

## v9.5 A4: the thin column, pulsing ring and floating arrow (GoalMarker) instead of a 30 m cylinder.
static func _column(col: Color, r: float) -> Node3D:
	return GoalMarker.new(col, r)

## Free roam: show the starts that are not done yet (all again once all four are done).
func open() -> void:
	var avail := 0
	var left := 0
	for d in DEFS:
		if available(d):
			avail += 1
			if not done.has(d["id"]):
				left += 1
	if left == 0 and avail > 0:
		done.clear()   # every job done once this round: all of them again
	state = State.IDLE
	current = -1
	goal_marker.visible = false
	for i in DEFS.size():
		starts[i].visible = available(DEFS[i]) and not done.has(DEFS[i]["id"])

## Phase 2: shown on the map when enabled (or forced on by a test) and its required jobs are done.
## Phase 10j: the map is at 1:3; every point off Azadi Square is 5/3 of its 1:5 place.
const CH1_POINTS := {
	"azadi_east": Vector2(144, 0), "azadi_north": Vector2(0, -140), "azadi_south": Vector2(0, 140),
	"azadi_west": Vector2(-204, 0), "ekbatan": Vector2(-915, -155.8), "ekbatan_west": Vector2(-1031.7, -150.8),
	"airport_gate": Vector2(-1038.3, 90), "airport_cargo": Vector2(-1165.8, 20), "apadana": Vector2(-303.3, -519.2),
	"sadeghieh": Vector2(177.5, -809.2), "tehransar_hub": Vector2(-2390, 10),
	# phase 5, chapter 2: Enghelab Square and the university, Laleh Park
	"enghelab": Vector2(1566.7, -50), "enghelab_west": Vector2(1433.3, -30), "laleh": Vector2(1655, -358.3),
	# phase 5, chapter 3: Azadi Stadium and the west
	"stadium_gate": Vector2(-1683.3, -783.3), "stadium_west": Vector2(-2160, -550), "eram": Vector2(-1433.3, -733.3),
	# Phase 10 (task 4): «پیک سریع» starts on Azadi Square's south avenue; it shared the taxi's drop
	# point (taxi_drop) before, so its start marker stood on the taxi job's destination
	"rush_start": Vector2(0, 230),
}
var force_enabled := {}   # id -> true (tests)
## Phase 10ak: set from the settings screen of a debug build (owner's phone tests); not saved.
static var test_unlock_ch4 := false
func available(d: Dictionary) -> bool:
	if not (bool(d["enabled"]) or force_enabled.has(d["id"])):
		return false
	if not bool(d["repeatable"]) and Progress.is_done(d["id"]):
		return false
	if Progress.money < int(d["cost"]):
		return false
	for r in d["requires"]:
		if test_unlock_ch4 and String(r) in ["a12", "b4", "c6"]:
			continue   # Phase 10ak: debug builds' test switch opens chapter 4 without chapter 3
		if not Progress.is_done(String(r)):
			return false
	return true

func active() -> bool:
	return state in [State.PICKUP, State.RUN]

func def() -> Dictionary:
	return DEFS[current] if current >= 0 else {}

## Minimap icons while roaming: [position, kind] with kind "mission".
func start_icons() -> Array:
	var out := []
	if state != State.IDLE:
		return out
	for i in DEFS.size():
		if starts[i].visible:
			out.append(starts[i].global_position)
	return out

## Where the minimap's goal is, or INF.
func goal() -> Vector3:
	if state == State.PICKUP:
		return points[def()["start"]]
	if state == State.RUN:
		if def()["kind"] == "chase" and is_instance_valid(suspect_car):
			return suspect_car.global_position
		if def()["kind"] == "follow" and is_instance_valid(lead_car):
			return lead_car.global_position
		if def()["kind"] == "race" and not cps.is_empty():
			return cps[0]
		if def()["kind"] == "rush":
			return points["rush_goal"]
		if def()["kind"] == "multi":
			return points[_next_stop()]
		return points[def()["goal"]]
	return Vector3.INF

func _process_timed(delta: float) -> void:
	if main == null or main.phase != main.Phase.FREE:
		return
	var pp: Vector3 = main.player.global_position
	var car: Car = main.player.car
	match state:
		State.IDLE:
			for i in DEFS.size():
				if starts[i].visible and _flat(pp, starts[i].global_position) < START_R:
					begin(i)
					break
		State.PICKUP, State.RUN:
			t_left -= delta
			main.ui.timer_lbl.text = main._clock(maxf(t_left, 0.0))
			if t_left <= 0.0:
				fail("وقت تمام شد.")
				return
			_tick(pp, car, delta)
		State.OVER:
			_over_t -= delta
			if _over_t <= 0.0:
				open()

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func begin(i: int) -> void:
	current = i
	var d := def()
	for s in starts:
		s.visible = false
	t_left = d["time"]
	result = ""
	if int(d["cost"]) > 0:
		Progress.add_money(-int(d["cost"]))
	main.say(d["title"] + ": " + d["intro"], 6.0)
	var c0: Car = main.player.car
	_health0 = c0.health if c0 else 100.0
	dmg_taken = 0.0
	clean = true
	reds = 0
	clean_paid = 0
	_drove = false
	_clean_car = null
	_prev_p = Vector3.INF
	_red_cool = 0.0
	match String(d["kind"]):
		"deliver":
			state = State.RUN
			main.ui.objective.text = d["objective"]
			_show_goal(points[d["goal"]])
		"multi":
			state = State.RUN
			stop_i = 0
			stops_left = Array(d["stops"]) if bool(d.get("free_order", false)) else []
			main.ui.objective.text = _multi_line()
			_show_goal(points[_next_stop()])
		"rush":
			state = State.RUN
			points["rush_goal"] = _rush_goal(points[d["start"]])
			main.ui.objective.text = d["objective"]
			_show_goal(points["rush_goal"])
		"race":
			state = State.RUN
			_plan_race(points[d["start"]], points[d["goal"]], float(d["checkpoint_m"]))
			main.ui.objective.text = d["objective"] + " (۱ از %s)" % Progress.fa_num(cps_total)
			_show_goal(cps[0])
		"visit", "photo":
			state = State.RUN
			main.ui.objective.text = d["objective"]
			_show_goal(points[d["goal"]])
		"follow":
			state = State.RUN
			_spawn_lead()
			main.ui.objective.text = d["objective"]
			goal_marker.visible = false
		"smooth":
			state = State.RUN
			comfort = 100.0
			_sm_car = null
			main.ui.objective.text = _smooth_line()
			_show_goal(points[d["goal"]])
		"chase":
			state = State.RUN
			_spawn_suspect()
			main.ui.objective.text = d["objective"]
			goal_marker.visible = false
		_:
			state = State.PICKUP
			_spawn_rider(points[d["start"]])
			main.ui.objective.text = "کنار مسافر بایست تا سوار شود."
			_show_goal(points[d["start"]])

func _show_goal(p: Vector3) -> void:
	goal_marker.global_position = p
	goal_marker.visible = true

func _spawn_rider(p: Vector3) -> void:
	rider = Npc.new()
	main.add_child(rider)
	rider.setup({"model": "npc_teen" if def()["id"] == "student" else String(def()["rider_model"])}, 0.0, 0.0, 1.0, main.rng)
	rider.fixed = true
	rider.global_position = p + Vector3(4.0, 0, 0)

func _tick(pp: Vector3, car: Car, delta: float) -> void:
	var d := def()
	_watch_driving(car, delta)
	if state == State.OVER:
		return   # the watch can end the job (never today; kept safe)
	if state == State.PICKUP:
		if car != null and absf(car.speed) < 2.5 and _flat(car.global_position, points[d["start"]]) < GOAL_R:
			rider.visible = false
			rider.process_mode = Node.PROCESS_MODE_DISABLED
			state = State.RUN
			_hits_at_pickup = car.health
			main.say("مسافر سوار شد.", 2.5)
			main.ui.objective.text = d["objective"]
			_show_goal(points[d["goal"]])
		return
	if d["kind"] == "chase":
		_chase(car, delta)
		return
	if d["kind"] == "race":
		_race(car)
		return
	if d["kind"] == "follow":
		_follow(pp, car, delta)
		return
	if d["kind"] == "visit":
		if _flat(pp, points[d["goal"]]) < GOAL_R + 4.0:
			succeed("")
		return
	if d["kind"] == "photo":
		return   # the camera button finishes it (take_photo)
	if car == null:
		return   # the job is done by car
	# Phase 10ak: a fragile load breaks once the car has taken too much
	dmg_taken = maxf(dmg_taken, _health0 - car.health)
	if float(d.get("max_damage", 0.0)) > 0.0 and _health0 - car.health > float(d["max_damage"]):
		fail("بار شکست؛ ضربه‌ها زیاد بود.")
		return
	if d["kind"] == "multi":
		var sk := _stop_here(car.global_position, d)
		if absf(car.speed) < 3.0 and sk != "":
			stop_i += 1
			stops_left.erase(sk)
			Sfx.play(main, "mission-success", -12.0)
			if stop_i >= d["stops"].size():
				succeed("همهٔ بسته‌ها رسید. زمان باقی‌مانده: " + main._clock(t_left) + ".")
				return
			main.say("بستهٔ %s تحویل شد." % Progress.fa_num(stop_i), 2.0)
			main.ui.objective.text = _multi_line()
			_show_goal(points[_next_stop()])
		return
	if d["kind"] == "smooth":
		_smooth(car, delta)
		if state != State.RUN:
			return
	var gp: Vector3 = points["rush_goal"] if d["kind"] == "rush" else points[d["goal"]]
	if absf(car.speed) < 3.0 and _flat(car.global_position, gp) < GOAL_R:
		var extra := ""
		_fare = 0
		if d["id"] == "taxi":
			var lost := clampf(_hits_at_pickup - car.health, 0.0, 100.0)
			_fare = int(maxf(60.0 - lost * 0.6, 10.0))
			extra = " کرایه: %d هزار تومان." % int(maxf(60.0 - lost * 0.6, 10.0))
		if rider:
			rider.process_mode = Node.PROCESS_MODE_INHERIT
			rider.visible = true
			rider.global_position = car.global_position + car.global_transform.basis.x * 2.5
		succeed("رسید. زمان باقی‌مانده: " + main._clock(t_left) + "." + extra)

# ---------------------------------------------------------------- phase 4: the reporter's camera

## True while a photo job waits for its picture (the HUD shows the camera button then).
func wants_photo() -> bool:
	return state == State.RUN and current >= 0 and def()["kind"] == "photo"

## The camera button: a picture counts within 25 m of the goal, on foot.
func take_photo() -> bool:
	if not wants_photo():
		return false
	if main.player.car != null:
		main.say("از ماشین پیاده شو تا عکس بگیری.", 2.5)
		return false
	if _flat(main.player.global_position, points[def()["goal"]]) > 25.0:
		main.say("خیلی دوری؛ نزدیک نشانهٔ زرد عکس بگیر.", 2.5)
		return false
	succeed("عکس گرفته شد.")
	return true

# ---------------------------------------------------------------- phase 3: rush and race

## A road-graph point RUSH_MIN..RUSH_MAX m (straight line) from p, picked at random.
func _rush_goal(p: Vector3) -> Vector3:
	var astar: AStar3D = main.ui.map.astar
	var ids := astar.get_point_ids()
	for k in 200:
		var q := astar.get_point_position(ids[main.rng.randi() % ids.size()])
		var dd := _flat(p, q)
		if dd > RUSH_MIN and dd < RUSH_MAX and main.streamer.box().grow(-60.0).has_point(Vector2(q.x, q.z)):
			return q
	return points["courier_drop"]

## Checkpoints every `step` metres along the road route from a to b; the last one is b.
func _plan_race(a: Vector3, b: Vector3, step: float) -> void:
	var astar: AStar3D = main.ui.map.astar
	var path := astar.get_point_path(astar.get_closest_point(a), astar.get_closest_point(b))
	cps = PackedVector3Array()
	var acc := 0.0
	for k in range(1, path.size()):
		acc += path[k - 1].distance_to(path[k])
		if acc >= step and k < path.size() - 1:
			cps.append(path[k])
			acc = 0.0
	cps.append(b)
	cps_total = cps.size()

func _race(car: Car) -> void:
	if car == null or cps.is_empty():
		return
	if _flat(car.global_position, cps[0]) < CP_R:
		cps.remove_at(0)
		if cps.is_empty():
			succeed("رسیدی! زمان باقی‌مانده: " + main._clock(t_left) + ".")
			return
		Sfx.play(main, "ui-click", -4.0)
		main.ui.objective.text = def()["objective"] + " (%s از %s)" % [Progress.fa_num(cps_total - cps.size() + 1), Progress.fa_num(cps_total)]
		_show_goal(cps[0])

# ---------------------------------------------------------------- chase

func _spawn_suspect() -> void:
	suspect_car = Car.new()
	main.add_child(suspect_car)
	suspect_car.setup("405", Color(0.75, 0.08, 0.06), false)
	suspect_car.world = main
	var a: Vector3 = points["chase_start"]
	var b: Vector3 = points["chase_end"]
	var astar: AStar3D = main.ui.map.astar
	_route = astar.get_point_path(astar.get_closest_point(a), astar.get_closest_point(b))
	# start 45 m down the route, ahead of the player who triggered the job
	var k := 0
	var acc := 0.0
	while k < _route.size() - 2 and acc < 45.0:
		acc += _route[k].distance_to(_route[k + 1])
		k += 1
	_route_i = k + 1
	var f := (_route[k + 1] - _route[k]).normalized() if _route.size() > k + 1 else Vector3.FORWARD
	suspect_car.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), _route[k])
	_close_t = 0.0

func _physics_process_timed(delta: float) -> void:
	if state != State.RUN or current < 0:
		return
	if def()["kind"] == "follow" and is_instance_valid(lead_car):
		_drive_lead(delta)
		return
	if def()["kind"] != "chase" or not is_instance_valid(suspect_car):
		return
	drive_suspect(delta)

## The suspect follows the route: steer at a point 14 m ahead, slow down for bends.
func drive_suspect(delta: float) -> void:
	var c := suspect_car
	if _route.size() < 2 or c.dead:
		c.drive(-1.0, 0.0, delta)
		return
	var p := c.global_position
	while _route_i < _route.size() - 1 and _flat(p, _route[_route_i]) < 14.0:
		_route_i += 1
	var tgt := _route[_route_i]
	var f := -c.global_transform.basis.z
	var want := Vector3(tgt.x - p.x, 0, tgt.z - p.z).normalized()
	var ang := -atan2(f.cross(want).y, f.dot(want))
	var st := clampf(ang * 2.2, -1.0, 1.0)
	var top := 17.0 if absf(ang) < 0.25 else 9.0
	c.drive(1.0 if c.speed < top else -0.3, st, delta)

func _chase(car: Car, delta: float) -> void:
	var c := suspect_car
	var pp: Vector3 = main.player.global_position
	if c.damage_level >= 3 or c.dead:
		succeed("خودروی دزد از کار افتاد و بسته‌ها را پس گرفتی.")
		return
	if _flat(pp, c.global_position) < 12.0 and car != null:
		_close_t += delta
		if _close_t >= 3.0:
			succeed("راهش را بستی؛ راننده ایستاد و بسته‌ها را پس داد.")
			return
	else:
		_close_t = maxf(_close_t - delta * 0.5, 0.0)
	if _flat(c.global_position, points["chase_end"]) < 18.0 or _route_i >= _route.size() - 1:
		fail("دزد بسته‌ها به آزادگان رسید و گم شد.")
	elif _flat(pp, c.global_position) > 450.0:
		fail("دزد بسته‌ها از دید خارج شد.")

# ---------------------------------------------------------------- outcome

var _fare := 0

## Phase 2: a finished job pays its reward (or the fare), raises reputation and is saved.
func succeed(text: String) -> void:
	var d := def()
	done[d["id"]] = true
	result = "ok:" + d["id"]
	var pay := int(d["reward"]) + _fare
	if d["kind"] in ["race", "rush", "multi"] or bool(d.get("time_bonus", false)):
		pay += int(maxf(t_left, 0.0) * float(d["bonus_per_s"]))
	if d["kind"] == "smooth":
		pay = int(pay * (0.5 + 0.5 * comfort / 100.0))
	pay = variable_pay(d, pay, dmg_taken, float(d["time"]) - t_left)   # H5
	_fare = 0
	var clean_line := ""
	if clean and _drove and not (d["kind"] in ["visit", "photo"]):
		clean_paid = maxi(CLEAN_MIN, int(int(d["reward"]) * CLEAN_SHARE))
		pay += clean_paid
		clean_line = " پاداش رانندگی تمیز (بدون تصادف و چراغ قرمز): +%s هزار تومان." % Progress.fa_num(clean_paid)
	Progress.add_money(pay)
	Progress.add_rep(int(d["rep"]))
	Progress.finish(d["id"])
	Progress.add_xp(Progress.job_xp(int(d["reward"]), String(d["kind"])))   # F3: courier level
	if String(d["sets"]) != "":
		Progress.flags[String(d["sets"])] = true
		if String(d["sets"]) == "office":
			StoryProps.set_office(true)
	var ch_line := ""
	for ch in CHAPTERS:
		if Progress.flags.get(ch[1], false):
			continue
		var all_done := true
		for k in ch[0]:
			if not Progress.is_done(k):
				all_done = false
		if all_done:
			Progress.flags[ch[1]] = true
			ch_line = ch[2]
			if ch[1] == "chapter1_done":
				chapter_end = true
			elif ch[1] == "chapter2_done":
				chapter2_end = true
			elif ch[1] == "chapter3_done":
				chapter3_end = true
			else:
				chapter4_end = true
	main.remember_pos_now()   # C3: the game goes on where the job ended
	Progress.save()
	Sfx.play(main, "mission-success", -3.0)
	var paid := (" +%s هزار تومان." % Progress.fa_num(pay)) if pay > 0 and d["id"] != "taxi" else ""
	var outro := String(d["outro"])
	main.say("مأموریت «" + d["title"] + "» انجام شد. " + text + paid + clean_line + ("\n" + outro if outro != "" else ""), 7.0 if outro != "" else 5.0)
	_end()
	if ch_line != "":
		get_tree().create_timer(7.5).timeout.connect(func(): main.say(ch_line, 9.0))

func fail(text: String) -> void:
	result = "fail:" + def()["id"]
	Progress.add_rep(-1)
	main.remember_pos_now()   # C3
	Progress.save()
	Sfx.play(main, "mission-fail", -3.0)
	main.say("مأموریت «" + def()["title"] + "» ناموفق بود. " + text, 5.0)
	_end()

func _end() -> void:
	state = State.OVER
	_over_t = 5.0
	goal_marker.visible = false
	main.ui.objective.text = "گشت آزاد: به یکی از نشانه‌های آبی روی نقشه برو."
	if is_instance_valid(suspect_car):
		suspect_car.queue_free()
	suspect_car = null
	if is_instance_valid(lead_car):
		lead_car.queue_free()
	lead_car = null
	if is_instance_valid(rider):
		var r := rider
		get_tree().create_timer(4.0).timeout.connect(func(): if is_instance_valid(r): r.queue_free())
	rider = null

## Running over someone during a job fails it (Arash's name as a courier is at stake).
func on_run_over() -> void:
	# phase 2: a fine and a hit to reputation, no chase
	Progress.add_money(-20)
	Progress.add_rep(-3)
	if active():
		fail("یک عابر را زیر گرفتی. ۲۰ هزار تومان جریمه شدی.")
	else:
		main.say("یک عابر را زیر گرفتی. ۲۰ هزار تومان جریمه و اعتبارت کم شد.", 3.5)

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _process(delta: float) -> void:
	if not Profiler.on:
		_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_timed(delta)
	Profiler.add("miss", Time.get_ticks_usec() - t0)

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _physics_process(delta: float) -> void:
	if not Profiler.on:
		_physics_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_physics_process_timed(delta)
	Profiler.add("miss", Time.get_ticks_usec() - t0)

## H5: the drop shown next: in order, or for a free-order job the nearest one still to make.
func _next_stop() -> String:
	var d := def()
	if not bool(d.get("free_order", false)) or stops_left.is_empty():
		return String(d["stops"][mini(stop_i, d["stops"].size() - 1)])
	var from: Vector3 = main.player.global_position if main and main.get("player") else points[d["start"]]
	var best := String(stops_left[0])
	for s in stops_left:
		if _flat(from, points[String(s)]) < _flat(from, points[best]):
			best = String(s)
	return best

## H5: the drop the car is at ("" when none): the next one, or any left of a free-order job.
func _stop_here(p: Vector3, d: Dictionary) -> String:
	if bool(d.get("free_order", false)):
		for s in stops_left:
			if _flat(p, points[String(s)]) < GOAL_R:
				return String(s)
		return ""
	var k := String(d["stops"][stop_i])
	return k if _flat(p, points[k]) < GOAL_R else ""

## Phase 10ak: the objective line of a "multi" job: which drop is next.
func _multi_line() -> String:
	var d := def()
	return "%s (%s از %s)" % [d["objective"], Progress.fa_num(stop_i + 1), Progress.fa_num(d["stops"].size())]

# ---------------------------------------------------------------- phase 10aq: clean driving, follow, smooth

## Every frame of a job: a crash (the car lost health) or a red light ends the clean-driving bonus; a red
## light also costs RED_REP reputation. Teleports (over 15 m in a frame, the tests) are not counted.
func _watch_driving(car: Car, delta: float) -> void:
	_red_cool = maxf(_red_cool - delta, 0.0)
	if car == null:
		_prev_p = Vector3.INF
		return
	_drove = true
	var p := car.global_position
	if car != _clean_car:
		_clean_car = car
		_clean_h = car.health
		_prev_p = p
		return
	if car.health < _clean_h - 0.5:
		if clean:
			main.say("تصادف کردی؛ پاداش رانندگی تمیز این مأموریت از دست رفت.", 2.5)
		clean = false
	_clean_h = car.health
	if _prev_p != Vector3.INF and _red_cool <= 0.0 and _flat(_prev_p, p) < 15.0 \
			and TrafficLights.crossed_red(_prev_p, p, main.ui.map.astar):
		red_light()
	_prev_p = p

## A red light run during a job (also called by the smoke test).
func red_light() -> void:
	reds += 1
	_red_cool = 3.0
	clean = false
	Progress.add_rep(-RED_REP)
	Sfx.play(main, "mission-fail", -14.0)
	main.say("از چراغ قرمز رد شدی؛ یک امتیاز از اعتبارت کم شد و پاداش رانندگی تمیز رفت.", 3.0)

func _spawn_lead() -> void:
	lead_car = Car.new()
	main.add_child(lead_car)
	lead_car.setup(CarModels.VAN, CarModels.VAN_PAINT, false)
	lead_car.world = main
	var a: Vector3 = points[def()["start"]]
	var b: Vector3 = points[def()["goal"]]
	var astar: AStar3D = main.ui.map.astar
	_route = astar.get_point_path(astar.get_closest_point(a), astar.get_closest_point(b))
	var k := 0
	var acc := 0.0
	while k < _route.size() - 2 and acc < 25.0:
		acc += _route[k].distance_to(_route[k + 1])
		k += 1
	_route_i = mini(k + 1, _route.size() - 1)
	var f := (_route[k + 1] - _route[k]).normalized() if _route.size() > k + 1 else Vector3.FORWARD
	lead_car.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), _route[k] if _route.size() > 0 else a)
	_lead_far_t = 0.0
	_lead_warned = false

## The lead keeps to LEAD_TOP, slows for bends, stops for red and amber lights, waits for Arash and
## parks at the end of its route.
func _drive_lead(delta: float) -> void:
	var c := lead_car
	var p := c.global_position
	if _route.size() < 2 or c.dead:
		c.drive(-1.0 if c.speed > 0.5 else 0.0, 0.0, delta)
		return
	while _route_i < _route.size() - 1 and _flat(p, _route[_route_i]) < 12.0:
		_route_i += 1
	var tgt := _route[_route_i]
	var f := -c.global_transform.basis.z
	var want := Vector3(tgt.x - p.x, 0, tgt.z - p.z).normalized()
	var ang := -atan2(f.cross(want).y, f.dot(want))
	var st := clampf(ang * 2.2, -1.0, 1.0)
	var top := LEAD_TOP if absf(ang) < 0.25 else 7.0
	var at_end := _route_i >= _route.size() - 1 and _flat(p, _route[_route.size() - 1]) < 14.0
	var hold: bool = at_end or _flat(main.player.global_position, p) > LEAD_WAIT \
		or TrafficLights.stop_ahead(p, f, 6.0 + c.speed * 1.4, main.ui.map.astar)
	if hold:
		c.drive(-1.0 if c.speed > 0.5 else 0.0, st, delta)
	else:
		c.drive(1.0 if c.speed < top else -0.3, st, delta)

func lead_done() -> bool:
	return is_instance_valid(lead_car) and _route.size() > 1 and _route_i >= _route.size() - 1 \
		and _flat(lead_car.global_position, _route[_route.size() - 1]) < 16.0

func _follow(pp: Vector3, _car: Car, delta: float) -> void:
	if not is_instance_valid(lead_car):
		fail("وانت از دست رفت.")
		return
	var d := _flat(pp, lead_car.global_position)
	if lead_done() and d < 40.0:
		succeed("پشت سر وانت رسیدی؛ بار سالم به مقصد رسید.")
		return
	if d > LEAD_LOST:
		_lead_far_t += delta
		if not _lead_warned:
			_lead_warned = true
			main.say("عقب افتادی؛ وانت منتظرت می‌ماند، زود به آن برس.", 3.0)
		if _lead_far_t > LEAD_LOST_S:
			fail("وانت را گم کردی.")
	else:
		_lead_far_t = maxf(_lead_far_t - delta * 0.5, 0.0)
		if d < LEAD_WAIT:
			_lead_warned = false

func _smooth_line() -> String:
	return "%s (سلامت بار: %s٪)" % [def()["objective"], Progress.fa_num(int(round(comfort)))]

## Comfort of the load: hard braking or speeding up, hard turns and hits wear it down.
func _smooth(car: Car, delta: float) -> void:
	if delta <= 0.0:
		return
	var yaw := car.global_rotation.y
	if car != _sm_car:
		_sm_car = car
		_sm_speed = car.speed
		_sm_yaw = yaw
		_sm_h = car.health
		return
	var acc := absf(car.speed - _sm_speed) / delta
	var lat := absf(car.speed * wrapf(yaw - _sm_yaw, -PI, PI) / delta)
	var lost := (maxf(acc - SMOOTH_ACC, 0.0) + maxf(lat - SMOOTH_LAT, 0.0)) * SMOOTH_RATE * delta
	lost += maxf(_sm_h - car.health, 0.0) * SMOOTH_HIT
	_sm_speed = car.speed
	_sm_yaw = yaw
	_sm_h = car.health
	if lost > 0.0:
		var before := int(comfort)
		comfort = maxf(comfort - minf(lost, 40.0), 0.0)
		if int(comfort) != before:
			main.ui.objective.text = _smooth_line()
	if comfort <= 0.0:
		fail("بار آسیب دید؛ رانندگی خیلی تند بود.")
