class_name Missions
extends Node3D
## v9.3 gate 3: the four jobs on the expanded map (v9 brief). After the first case, or straight from the
## title with «گشت آزاد», the map shows four starts; drive into one to begin.
##   courier  book parcel from the square to the University of Tehran gate (east), against the clock
##   chase    a suspect car down the Saeedi highway toward Azadegan (south), timed
##   student  pick up a student in Punak, drop at the Science and Research campus (north)
##   taxi     a fare from Tehransar to Azadi Square (west)
## Points come from assets/map/index.json ("missions"), snapped to the road graph by tools/build_map.py.

enum State { IDLE, TO_START, PICKUP, RUN, OVER }

const DEFS := [
	{"id": "courier", "title": "پیک کتاب", "start": "courier_pickup", "goal": "courier_drop", "time": 170.0,
		"intro": "بستهٔ کتاب برای کتابخانهٔ دانشگاه تهران. پیش از تمام شدن وقت به سردر دانشگاه در خیابان انقلاب برسان.",
		"goal_fa": "سردر دانشگاه تهران"},
	{"id": "chase", "title": "تعقیب در سعیدی", "start": "chase_start", "goal": "chase_end", "time": 150.0,
		"intro": "یک خودروی مظنون در بزرگراه سعیدی به سمت آزادگان می‌رود. پیش از رسیدنش به ته بزرگراه متوقفش کن: کنارش بمان یا آن‌قدر بزن که از کار بیفتد.",
		"goal_fa": "مظنون"},
	{"id": "student", "title": "رساندن دانشجو", "start": "student_pickup", "goal": "student_drop", "time": 160.0,
		"intro": "یک دانشجو در پونک دیرش شده. سوارش کن و به دانشگاه علوم و تحقیقات برسان.",
		"goal_fa": "دانشگاه علوم و تحقیقات"},
	{"id": "taxi", "title": "مسافر تهرانسر", "start": "taxi_pickup", "goal": "taxi_drop", "time": 220.0,
		"intro": "مسافری در تهرانسر به میدان آزادی می‌رود. سوارش کن و سالم برسان؛ هر ضربه از کرایه کم می‌کند.",
		"goal_fa": "میدان آزادی"},
]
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
var result := ""          # last outcome, for the smoke test: "ok:<id>" or "fail:<id>"

func setup(p_main: Node, index: Dictionary) -> void:
	main = p_main
	name = "Missions"
	for k in index["missions"]:
		var v = index["missions"][k]
		if v is Array:
			points[k] = Vector3(v[0], 0, v[1])
	for d in DEFS:
		var m := _column(Color(0.35, 0.85, 1.0, 0.30), 3.0)
		add_child(m)
		m.global_position = points[d["start"]]
		m.visible = false
		starts.append(m)
	goal_marker = _column(Color(1.0, 0.78, 0.2, 0.30), 2.4)
	add_child(goal_marker)
	goal_marker.visible = false

static func _column(col: Color, r: float) -> Node3D:
	var n := Node3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 30.0
	cm.radial_segments = 20
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.position.y = 15.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	return n

## Free roam: show the starts that are not done yet (all again once all four are done).
func open() -> void:
	if done.size() >= DEFS.size():
		done.clear()
	state = State.IDLE
	current = -1
	goal_marker.visible = false
	for i in DEFS.size():
		starts[i].visible = not done.has(DEFS[i]["id"])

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
		if def()["id"] == "chase" and is_instance_valid(suspect_car):
			return suspect_car.global_position
		return points[def()["goal"]]
	return Vector3.INF

func _process(delta: float) -> void:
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
	main.say(d["title"] + ": " + d["intro"], 6.0)
	match String(d["id"]):
		"courier":
			state = State.RUN
			main.ui.objective.text = "بستهٔ کتاب را به سردر دانشگاه تهران برسان (با ماشین)."
			_show_goal(points[d["goal"]])
		"chase":
			state = State.RUN
			_spawn_suspect()
			main.ui.objective.text = "خودروی مظنون (قرمز) را پیش از ته بزرگراه سعیدی متوقف کن."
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
	rider.setup({"model": "npc_teen" if def()["id"] == "student" else "npc_business"}, 0.0, 0.0, 1.0, main.rng)
	rider.fixed = true
	rider.global_position = p + Vector3(4.0, 0, 0)

func _tick(pp: Vector3, car: Car, delta: float) -> void:
	var d := def()
	if state == State.PICKUP:
		if car != null and absf(car.speed) < 2.5 and _flat(car.global_position, points[d["start"]]) < GOAL_R:
			rider.visible = false
			rider.process_mode = Node.PROCESS_MODE_DISABLED
			state = State.RUN
			_hits_at_pickup = car.health
			main.say("مسافر سوار شد.", 2.5)
			main.ui.objective.text = "مسافر را به " + d["goal_fa"] + " برسان."
			_show_goal(points[d["goal"]])
		return
	if d["id"] == "chase":
		_chase(car, delta)
		return
	if car == null:
		return   # the job is done by car
	if absf(car.speed) < 3.0 and _flat(car.global_position, points[d["goal"]]) < GOAL_R:
		var extra := ""
		if d["id"] == "taxi":
			var lost := clampf(_hits_at_pickup - car.health, 0.0, 100.0)
			extra = " کرایه: %d هزار تومان." % int(maxf(60.0 - lost * 0.6, 10.0))
		if rider:
			rider.process_mode = Node.PROCESS_MODE_INHERIT
			rider.visible = true
			rider.global_position = car.global_position + car.global_transform.basis.x * 2.5
		succeed("رسید. زمان باقی‌مانده: " + main._clock(t_left) + "." + extra)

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

func _physics_process(delta: float) -> void:
	if state != State.RUN or current < 0 or def()["id"] != "chase" or not is_instance_valid(suspect_car):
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
		succeed("خودروی مظنون از کار افتاد. راننده دستگیر شد.")
		return
	if _flat(pp, c.global_position) < 12.0 and car != null:
		_close_t += delta
		if _close_t >= 3.0:
			succeed("راهش را بستی و مظنون تسلیم شد.")
			return
	else:
		_close_t = maxf(_close_t - delta * 0.5, 0.0)
	if _flat(c.global_position, points["chase_end"]) < 18.0 or _route_i >= _route.size() - 1:
		fail("مظنون به آزادگان رسید و گم شد.")
	elif _flat(pp, c.global_position) > 450.0:
		fail("مظنون از دید خارج شد.")

# ---------------------------------------------------------------- outcome

func succeed(text: String) -> void:
	done[def()["id"]] = true
	result = "ok:" + def()["id"]
	Sfx.play(main, "mission-success", -3.0)
	main.say("مأموریت «" + def()["title"] + "» انجام شد. " + text, 5.0)
	_end()

func fail(text: String) -> void:
	result = "fail:" + def()["id"]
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
	if is_instance_valid(rider):
		var r := rider
		get_tree().create_timer(4.0).timeout.connect(func(): if is_instance_valid(r): r.queue_free())
	rider = null

## Running over someone during a job fails it (Arash is police).
func on_run_over() -> void:
	if active():
		fail("یک شهروند را زیر گرفتی.")
