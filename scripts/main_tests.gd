extends "res://scripts/main_bench.gd"
## Phase 10aq: split out of main.gd (no change in behaviour): the smoke test (--smoke, which must print
## SMOKE OK in CI) and every check it runs. main.tscn runs this script; the game itself is main.gd.

## Physics acceptance (v6 stage 1), simulated at 60 Hz without rendering: 3 minutes of hard
## driving round the ring and up the avenues must never put the car's centre on a kerb-guarded
## zone; a car aimed at a trunk and at a lamp pole must stop in front of it.
func _drive_test() -> String:
	var c := cars[3]
	var dt := 1.0 / 60.0
	var a0 := deg_to_rad(-60.0)
	c.global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(a0, 13.0), Vector3.UP), Geo.ring_point(a0, 13.0))
	c.speed = 0.0
	var bad := 0
	var worst := ""
	var hits := 0
	var path := 0.0
	var last := c.global_position
	# A driver that follows the road but keeps swerving into the kerbs on purpose: 150 s round
	# the ring (target lane swings from the park kerb to the sidewalk kerb), then 30 s up the
	# west avenue weaving from sidewalk to median.
	var av := deg_to_rad(180.0)
	var av_dir := Vector3(cos(av), 0, -sin(av))
	var av_side := Vector3(-av_dir.z, 0, av_dir.x)
	var av_start := Geo.ring_point(av, Geo.ROAD_W - 2.0)
	for i in 180 * 60:
		var t := i * dt
		if i == 150 * 60:
			c.global_transform = Transform3D(Basis.looking_at(av_dir, Vector3.UP), av_start + av_dir * 20.0 + av_side * 7.0)
			c.speed = 0.0
			last = c.global_position
		var p := c.global_position
		var want: Vector3
		if t < 150.0:
			var g := _grow_of(p)
			var ang := atan2(-p.z / (Geo.PARK_RZ + g), p.x / (Geo.PARK_RX + g))
			var target := Geo.ROAD_W * 0.5 + sin(t * 0.45) * (Geo.ROAD_W * 0.5 - 2.0)   # v8: no kerb walls, so swerve lane to lane
			var n := Vector3(p.x / pow(Geo.PARK_RX + g, 2), 0, p.z / pow(Geo.PARK_RZ + g, 2)).normalized()
			want = (Geo.ring_tangent(ang, g) + n * clampf((target - g) * 0.08, -0.8, 0.8)).normalized()
		else:
			var lat := (p - av_start).dot(av_side)
			var tl := 3.0 + (sin(t * 0.6) * 0.5 + 0.5) * (Geo.AVENUE_W * 0.5 - 5.0)
			want = (av_dir + av_side * clampf((tl - lat) * 0.1, -0.8, 0.8)).normalized()
		var f := -c.global_transform.basis.z
		var st := clampf(-atan2(f.cross(want).y, f.dot(want)) * 2.5, -1.0, 1.0)
		var thr := 1.0 if c.speed < 16.0 else 0.0
		c.drive(thr, st, dt)
		if c.get_slide_collision_count() > 0:
			hits += 1
		path += c.global_position.distance_to(last)
		last = c.global_position
		var z := _zone(c.global_position)
		if z != "road":
			bad += 1
			worst = "%s at %s t=%.1f" % [z, str(c.global_position), t]
		if absf(c.global_rotation.x) > 0.01 or absf(c.global_rotation.z) > 0.01 or absf(c.global_position.y) > 0.01:
			return "car tipped at t=%.1f" % t
	print("DRIVE 180s: %.0f m driven, frames touching an obstacle=%d, frames off the road (kerb/flowers/lawn, now allowed)=%d" % [path, hits, bad])
	if path < 400.0:
		return "drive test car got stuck (%.0f m)" % path
	print("DRIVE damage after 180 s: level %d, health %.0f" % [c.damage_level, c.health])
	c.repair()
	# trunk and pole: aim at them from 8 m inside the park / on the sidewalk
	var targets := {}
	for n in ["TrunkBodies", "LampPoles"]:
		var b := find_child(n, true, false) as StaticBody3D
		if b == null or b.get_child_count() == 0:
			return "no " + n
		targets[n] = (b.get_child(b.get_child_count() / 2) as CollisionShape3D).global_position
	# kerbs off for this part, so only the trunk or pole itself can stop the car
	c.collision_mask = 1 | 2
	for n in targets:
		var tp: Vector3 = targets[n]
		tp.y = 0.0
		var ang := atan2(-tp.z / Geo.PARK_RZ, tp.x / Geo.PARK_RX)
		var from := tp + Geo.ring_tangent(ang, 0.0) * 8.0  # along the row, away from walls
		c.global_transform = Transform3D(Basis.looking_at(tp - from, Vector3.UP), from)
		c.speed = 0.0
		c.repair()
		for i in 240:
			c.drive(1.0, 0.0, dt)
		var d := Vector2(c.global_position.x - tp.x, c.global_position.z - tp.z).length()
		var need: float = CarModels.spec(c.model)["len"] * 0.5
		print("DRIVE %s: stopped %.2f m from it (half length %.2f)" % [n, d, need])
		if d < need or d > need + 1.0:
			return "%s: stopped at %.2f m, expected just in front of it" % [n, d]
	c.collision_mask = 1 | 2 | City.LAYER_KERB
	# v8 acceptance 1: a medium-speed hit on the park-edge flower bed slows the car, never stops it.
	c.repair()
	var fa := deg_to_rad(-100.0)
	var fp := Geo.ring_point(fa, 3.0)
	var inward := -Vector3(fp.x / pow(Geo.PARK_RX + 3.0, 2), 0, fp.z / pow(Geo.PARK_RZ + 3.0, 2)).normalized()
	var fdir := (Geo.ring_tangent(fa, 3.0) * 0.8 + inward * 0.6).normalized()
	c.global_transform = Transform3D(Basis.looking_at(fdir, Vector3.UP), fp)
	c.speed = 12.0
	var on_flowers := 0
	var min_sp := 99.0
	var f0 := c.global_position
	for i in 90:
		c.drive(0.4, 0.0, dt)
		if c.surf == 3:
			on_flowers += 1
			min_sp = minf(min_sp, c.speed)
	var fmoved := c.global_position.distance_to(f0)
	print("FLOWERBED: 12 m/s at 37 deg: %d frames on flowers, slowest %.1f m/s there, moved %.1f m in 1.5 s, end %.1f m/s" % [on_flowers, min_sp, fmoved, c.speed])
	if on_flowers == 0:
		return "flowerbed test never reached the bed"
	if min_sp < 3.0 or fmoved < 8.0:
		return "flowerbed stopped the car"
	# v9: light hits never kill the engine: twelve 6 m/s bumps leave the car at stage 2 or less.
	c.repair()
	for k in 12:
		c.take_hit(6.0, c.global_transform * Vector3(0.6, 0.7, -c.half_l))
	print("DAMAGE: twelve light hits -> stage %d, health %.0f, %d vertices dented" % [c.damage_level, c.health, c.dents])
	if c.damage_level > 2 or c.dents == 0:
		return "light hits killed the engine or made no dent"
	c.repair()
	if c.damage_level != 0 or (c.visual.get_node("Body") as MeshInstance3D).has_meta("orig_mesh"):
		return "repair did not restore the car"
	# Hard hits in a row (lamp pole, 13 m/s, head-on) take the car through the stages to a dead engine.
	var pole := find_child("LampPoles", true, false) as StaticBody3D
	var pp := (pole.get_child(pole.get_child_count() / 3) as CollisionShape3D).global_position
	pp.y = 0.0
	var pang := atan2(-pp.z / Geo.PARK_RZ, pp.x / Geo.PARK_RX)
	var levels := []
	for k in 5:
		if c.dead:
			break
		var from := pp + Geo.ring_tangent(pang, 0.0) * 6.0
		c.global_transform = Transform3D(Basis.looking_at(pp - from, Vector3.UP), from)
		c.speed = 13.0
		for i in 60:
			c.drive(0.0, 0.0, dt)
		levels.append(c.damage_level)
	c.global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(a0, 13.0), Vector3.UP), Geo.ring_point(a0, 13.0))
	c.speed = 0.0
	for i in 60:
		c.drive(1.0, 0.0, dt)
	print("DAMAGE: levels after hits %s, health %.0f, speed after 1 s full throttle %.2f m/s" % [str(levels), c.health, c.speed])
	# v9: by energy, ~12 m/s pole hits: the engine survives two, dies within five, stage 3 comes first
	if levels.size() < 3 or levels[-1] < 4 or not levels.has(3) or absf(c.speed) > 0.01:
		return "hard hits did not go through stage 3 and then kill the engine"
	c.repair()
	c.speed = 0.0
	# v9.3: every model at stage 2+: windscreen found and cracked, one headlight broken; dent time
	var seen := {}
	for pc: Car in cars:
		if seen.has(pc.model):
			continue
		seen[pc.model] = true
		pc.repair()
		for k in 4:
			pc.take_hit(12.0, pc.global_transform * Vector3(-0.6, 0.7, -pc.half_l))
		print("DAMAGE93 %s: stage %d, windscreen triangles cracked %d, headlight triangles broken %d, slowest dent %.2f ms (CI CPU), bent wheel %s" % [
			pc.model, pc.damage_level, pc.cracked, pc.lamp_broken, pc.dent_ms, pc.visual.has_meta("bent")])
		pc.repair()
		if pc.lamp_broken != 0 or pc.cracked != 0:
			return "repair left glass or lamp broken"
	return ""

## Phase 10v2: a ring car eases in behind a stopped one in its lane and waits in the queue
## (stops 5-10 m from its centre, never touches it).
func _queue_test() -> String:
	var lead: Car = null
	var fol: Car = null
	for t in traffic:
		if t.path.size() < 2 and not street_cars.has(t) and t.mode == Car.Mode.TRAFFIC:
			if lead == null:
				lead = t
			elif t.lane_grow == lead.lane_grow:
				fol = t
				break
	if lead == null or fol == null:
		return "queue test: no two ring cars in one lane"
	var keep_cruise := lead.cruise
	var lg := lead.lane_grow
	var r := (Geo.PARK_RX + lg + Geo.PARK_RZ + lg) * 0.5
	lead.cruise = 0.0
	lead.speed = 0.0
	fol.lane_angle = lead.lane_angle - 32.0 / r
	fol.global_transform = Transform3D(Basis.looking_at(Geo.ring_tangent(fol.lane_angle, lg), Vector3.UP), Geo.ring_point(fol.lane_angle, lg))
	fol.speed = fol.cruise
	fol.rejoin = 1.0
	var others: Array[Car] = []
	for t in traffic:
		if t != lead and t != fol:
			others.append(t)
			fol.add_collision_exception_with(t)
			lead.add_collision_exception_with(t)
	var closest := 99.0
	# Phase 10am: up to 3 s more while the follower is still creeping in (with the 2 s shorter
	# get-out the ring pair picked here changed and one still rolled at 0.6 m/s at frame 360)
	for i in 540:
		await get_tree().physics_frame
		lead.speed = 0.0
		closest = minf(closest, fol.global_position.distance_to(lead.global_position))
		if i >= 359 and fol.speed <= 0.3:
			break
	var gap := fol.global_position.distance_to(lead.global_position)
	print("QUEUE: follower stopped %.1f m behind (closest %.1f), speed %.1f m/s" % [gap, closest, fol.speed])
	for t in others:
		fol.remove_collision_exception_with(t)
		lead.remove_collision_exception_with(t)
	lead.cruise = keep_cruise
	if gap < 5.0 or gap > 10.0 or closest < 5.0 or fol.speed > 0.5:
		return "queue test: follower did not line up (gap %.1f m)" % gap
	return ""

## Car-vs-car impact (v6 stage 1, owner: "when I hit cars they just stop"): the 405 rams a parked
## car at full throttle; the parked car must be shoved and turned, the 405 must lose speed and not
## pass through. Then a shoved traffic car must ease back into its lane.
## Phase 10bg: speed-dependent steering. No frame awaits (they shifted the crash test's timing):
## the car is stepped by hand on a straight, then put back where it was.
func _steer_test() -> String:
	var c: Car = cars[3]
	var keep := c.global_transform
	var keep_dmg: int = c.damage_level
	c.damage_level = 0   # a bent wheel from the crash test would pull and shake the steering
	var keep_mode := c.mode
	c.mode = Car.Mode.PLAYER   # a parked or traffic car's wheels follow its turn rate instead
	c.no_tip = true
	var dt := 1.0 / 60.0
	var out := ""
	# slow: full lock reached within about a sixth of a second
	c.speed = 3.0
	c.steer = 0.0
	c.yaw_rate = 0.0
	for i in 12:
		c.drive(0.0, 1.0, dt)
		c.speed = 3.0
		c.global_transform = keep   # stay put: no kerb or car hit (they bend the wheel) during the test
		c.damage_level = 0
	var slow := c.steer
	# fast: one frame moves the wheel at most 4/60 plus a little, and the lock stops near 80%
	c.speed = c.MAX_SPEED
	c.steer = 0.0
	c.yaw_rate = 0.0
	c.drive(0.0, 1.0, dt)
	c.speed = c.MAX_SPEED
	var first := c.steer
	for i in 90:
		c.drive(0.0, 1.0, dt)
		c.speed = c.MAX_SPEED
		c.global_transform = keep
		c.damage_level = 0
	var fast := c.steer
	# release: back to centre at 8/s
	for i in 30:
		c.drive(0.0, 0.0, dt)
		c.speed = c.MAX_SPEED
		c.global_transform = keep
		c.damage_level = 0
	var back := c.steer
	# 10bh: one second of handbrake from 20 m/s, coasting, takes off about 9 m/s (plus drag)
	c.global_transform = keep
	c.velocity = Vector3.ZERO
	c.steer = 0.0
	c.yaw_rate = 0.0
	c.speed = 20.0
	c.handbrake = true
	for i in 60:
		c.drive(0.0, 0.0, dt)
	c.handbrake = false
	var hb := 20.0 - c.speed
	print("SMOKE STEER slow=%.2f first_fast=%.3f fast_lock=%.2f released=%.2f handbrake_drop=%.1f" % [slow, first, fast, back, hb])
	if hb < 8.5:
		out = "handbrake took off %.1f m/s in 1 s" % hb
	if slow < 0.95 or first > 0.08 or fast > 0.85 or fast < 0.75 or absf(back) > 0.02:   # 10bl: lock 80% at top speed, 4/s
		out = "steering (slow %.2f, first %.3f, lock %.2f, back %.2f)" % [slow, first, fast, back]
	c.speed = 0.0
	c.steer = 0.0
	c.yaw_rate = 0.0
	c.global_transform = keep
	c.velocity = Vector3.ZERO
	c.damage_level = keep_dmg
	c.mode = keep_mode
	c.no_tip = false
	return out

func _crash_test() -> String:
	var c := cars[3]
	var tgt := cars[0]  # first in the parked row: nothing behind it
	var tb := tgt.global_transform
	var fwd := -tb.basis.z
	c.global_transform = Transform3D(tb.basis, tb.origin - fwd * 13.0 - tb.basis.x * 0.9)
	c.speed = 0.0
	# 10bg: start clean; a knock or spin left from the drive test's last kerb hit turned the 405 off its line
	c.knock = Vector3.ZERO
	c.knock_spin = 0.0
	c.steer = 0.0
	c.yaw_rate = 0.0
	c.velocity = Vector3.ZERO
	var p0 := tgt.global_position
	var yaw0 := tgt.global_rotation.y
	var hit_speed := 0.0
	var crashes := [0.0]
	var on_crash := func(strength: float): crashes[0] = maxf(crashes[0], strength)
	c.crashed.connect(on_crash)
	# ring traffic passing behind the parked row could clip the 405 first (CI runs 88/89: an early
	# 4 m/s contact turned it past the target); the ram is about the parked car only
	# Phase 10t: street cars (10p) roam near the player and could stop the 405 before the ram
	# (CI: "no impact registered" with the 405 standing short of the target); same exception
	var others: Array[Car] = []
	others.append_array(traffic)
	others.append_array(street_cars)
	others.append_array(cars)   # 10bg: the rest of the parked row too (one stood on the 405's start)
	others.erase(tgt)
	others.erase(c)
	for t0 in others:
		c.add_collision_exception_with(t0)
	c.add_collision_exception_with(player)
	var hit_ms := 0.0
	var tgt_v := 0.0
	for i in 150:
		var t0 := Time.get_ticks_usec()
		var before_hit: bool = float(crashes[0]) == 0.0
		c.drive(1.0, 0.0, 1.0 / 60.0)
		if before_hit and float(crashes[0]) > 0.0:
			hit_ms = (Time.get_ticks_usec() - t0) / 1000.0
		if crashes[0] == 0.0:
			hit_speed = c.speed
		else:
			tgt_v = maxf(tgt_v, tgt.knock.length())
		await get_tree().physics_frame
	c.crashed.disconnect(on_crash)
	for t0 in others:
		c.remove_collision_exception_with(t0)
	c.remove_collision_exception_with(player)
	var moved := tgt.global_position.distance_to(p0)
	var turned := absf(angle_difference(tgt.global_rotation.y, yaw0))
	var ahead := (c.global_position - tgt.global_position).dot(fwd)
	print("CRASH: hit at %.1f m/s (impact %.1f), parked car shoved %.2f m, turned %.0f deg; 405 now %.1f m/s, %.1f m behind its centre"
		% [hit_speed, crashes[0], moved, rad_to_deg(turned), c.speed, -ahead])
	# Phase 10cj 4b: the frame of the hit stays short (no hit-stop, no first-time build) and the parked
	# car is pushed at a believable speed
	print("SMOKE CRASH hit_frame_ms=%.1f other_v=%.1f max=%.1f time_scale=%.2f" % [hit_ms, tgt_v, Car.KNOCK_MAX, Engine.time_scale])
	if crashes[0] < 3.0:
		return "crash test: no impact registered"
	if tgt_v > Car.KNOCK_MAX + 0.01 or Engine.time_scale != 1.0 or hit_ms > 60.0:
		return "crash test: hit frame %.1f ms, other car %.1f m/s, time scale %.2f" % [hit_ms, tgt_v, Engine.time_scale]
	if moved < 1.0:
		return "crash test: parked car was not shoved"
	if ahead > 0.0:
		return "crash test: 405 passed through the parked car"
	var t := traffic[0]
	t.shove(Vector3(-t.global_position.x, 0, -t.global_position.z).normalized() * 7.0, t.global_transform * Vector3(0.5, 0, -1.8))
	await _wait(2)
	var off_max := 0.0
	for i in 420:
		await get_tree().physics_frame
		if i == 30:
			off_max = absf(_grow_of(t.global_position) - t.lane_grow)
	var off := absf(_grow_of(t.global_position) - t.lane_grow)
	print("CRASH: traffic car knocked %.1f m off its lane, %.2f m off after 7 s" % [off_max, off])
	if off_max < 1.0:
		return "crash test: traffic car was not knocked"
	if off > 0.5:
		return "crash test: traffic car did not rejoin its lane"
	return ""

## v8 stage 3: a walker dodges a fast car coming at him; a stunned one is run over, falls and the
## mission fails.
func _pedestrian_test() -> String:
	var c := cars[3]
	c.repair()
	test_car = c
	var n: Npc = null
	for k in npcs:
		if k != suspect and k.state == Npc.State.WALK and absf(k.grow - (Geo.ROAD_W + Geo.WALK_W * 0.5)) < 3.0:
			n = k
			break
	var results := []
	# Phase 10f: the parked row by the square is longer now (five new cars); the test car must not
	# stop against a parked car on its way to the walker
	for pc in cars + traffic:
		if pc != c:
			c.add_collision_exception_with(pc)
	# the walker may stand just past a lamp post on the walk: the test car must reach him
	var poles := get_node_or_null("LampPoles") as PhysicsBody3D
	if poles:
		c.add_collision_exception_with(poles)
	for pass_i in 2:
		if pass_i == 1:
			n.stun(30.0)
		player.global_position = n.global_position + Vector3(0, 0, 0.1)
		await _wait(3)
		var np := n.global_position
		var t := Geo.ring_tangent(n.ang, n.grow) * n.dir
		c.global_transform = Transform3D(Basis.looking_at(t, Vector3.UP), np - t * 16.0)
		c.speed = 12.0
		var min_gap := 99.0
		for i in 120:
			c.drive(0.3, 0.0, 1.0 / 60.0)
			await get_tree().physics_frame
			var l := c.global_transform.affine_inverse() * n.global_position
			min_gap = minf(min_gap, maxf(absf(l.x) - c.half_w, absf(l.z) - c.half_l))
		results.append([n.state, min_gap])
		if pass_i == 1 and n.state != Npc.State.DOWN:
			var col := c.get_last_slide_collision()
			var who: Object = col.get_collider() if col else null
			print("PEDESTRIAN debug: car at %s speed %.1f, walker at %s, last hit %s %s" % [c.global_position, c.speed, n.global_position,
				who, (who as Node).get_path() if who is Node else ""])
		# B2: "phase" is the job's phase, not the test's result. Pass 1 runs a stunned walker over on purpose,
		# and a run-over must fail the job, so FAILED there is the expected outcome (it was read as a test failure).
		var want := "GOTO (dodged, job goes on)" if pass_i == 0 else "FAILED (run over: the job must fail)"
		print("PEDESTRIAN pass %d: walker %s, closest gap to the car box %.2f m, job phase %s, expected %s" % [pass_i, Npc.State.keys()[n.state], min_gap, Phase.keys()[phase], want])
	test_car = null
	c.speed = 0.0
	for pc in cars + traffic:
		if pc != c:
			c.remove_collision_exception_with(pc)
	if poles:
		c.remove_collision_exception_with(poles)
	if results[0][0] == Npc.State.DOWN or results[0][1] < 0.0:
		return "walker did not dodge the car"
	if results[1][0] != Npc.State.DOWN:
		return "stunned walker was not run over"
	if phase != Phase.FAILED:
		return "run-over did not fail the job"
	print("PEDESTRIAN OK: pass 0 dodged (gap %.2f m), pass 1 run over and the job failed as it must" % results[0][1])
	return ""

## Minimap route: A* finds a route from the start to the marker, and walking along it recomputes it
## at most once a second.
func _map_test() -> String:
	_feed_map()
	var m := ui.map
	m.update_route(0.0, true)
	if m.route.size() < 3:
		return "map: no route to the marker"
	var d0 := m.distance_left()
	var n0 := m.recomputes
	var p0 := player.global_position
	for i in 120:   # two seconds, the player moving 20 m/s toward the marker
		player.global_position = p0.move_toward(marker.global_position, 20.0 * (i + 1) / 60.0)
		_feed_map()
		m.update_route(1.0 / 60.0)
		await get_tree().process_frame
	var n := m.recomputes - n0
	player.global_position = p0
	print("MAP route %d points, %.0f m to the marker; %d recomputes in 2 s of movement" % [m.route.size(), d0, n])
	if n > 3 or n < 1:
		return "map: %d route recomputes in 2 s (want 1 to 3)" % n
	return ""

## v9.3: a car parked tight against the driver's side: Arash must use the passenger door, slide across,
## and nothing of him may pass through either car.
func _passenger_door_test() -> String:
	var c := cars[0]
	var o := cars[2]
	var keep := o.global_transform
	o.global_transform = Transform3D(c.global_transform.basis, c.global_transform * Vector3(-(c.half_w + o.half_w + 0.35), 0.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var side := player.door_side(c)
	player.global_position = c.global_transform * Vector3(c.half_w + 1.6, 0.0, 1.0)
	player.enter(c)
	var through := 0
	var n := 0
	while player.busy > 0.0 and n < 900:
		await get_tree().physics_frame
		through += player.through_body(c) + player.through_body(o)
		n += 1
	print("PASSENGER DOOR: side %s, %d frames, joints through a shell %d, in the car %s" % [side, n, through, player.car == c])
	player.leave(true)
	o.global_transform = keep
	if side != "R" or through > 0 or player.car != null:
		return "passenger door: side %s, %d joints through" % [side, through]
	return ""

## v9.3 engine sound: full throttle from rest to top speed, then off the throttle. The rev counter must
## climb through the gears without jumps, and each layer's pitch must stay in its band.
func _engine_test() -> String:
	var c := cars[0]
	var keep := c.global_transform
	c.mode = Car.Mode.PLAYER
	c.speed = 0.0
	c._start_t = 0.0
	var dt := 1.0 / 60.0
	var last := -1.0
	var max_jump := 0.0
	var gears := {}
	var pmin := [9.0, 9.0, 9.0]
	var pmax := [0.0, 0.0, 0.0]
	for i in 900:
		var thr := 1.0 if i < 720 else 0.0
		c.drive(thr, 0.0, dt)
		c.global_position = keep.origin   # stays put: only the speed matters here
		c._engine_sound(dt)
		if last >= 0.0:
			max_jump = maxf(max_jump, absf(c.rpm - last))
		last = c.rpm
		gears[c.gear] = true
		for k in 3:
			pmin[k] = minf(pmin[k], c._eng[k].pitch_scale)
			pmax[k] = maxf(pmax[k], c._eng[k].pitch_scale)
	var bp := c.base_pitch()
	print("ENGINE %s: base pitch %.2f, top %.1f m/s, gears %s, rpm now %.0f, biggest step %.0f rpm/frame, pitch idle %.2f-%.2f mid %.2f-%.2f high %.2f-%.2f" % [
		c.model, bp, c.speed, str(gears.keys()), c.rpm, max_jump, pmin[0], pmax[0], pmin[1], pmax[1], pmin[2], pmax[2]])
	c._engine_stop()
	c.mode = Car.Mode.PARKED
	c.speed = 0.0
	c.global_transform = keep
	if max_jump > 160.0 or gears.size() < 4:
		return "engine rpm jumps (%.0f) or too few gears" % max_jump
	if pmin[0] < 0.899 * bp or pmax[0] > 1.151 * bp or pmin[1] < 0.949 * bp or pmax[1] > 1.201 * bp or absf(pmax[2] - bp) > 0.001:
		return "engine pitch out of its band"
	return ""

## v9.3 gate 3: tiles load and free with the focus, the route graph reaches every mission, the edge wall
## stops a car, and each of the four jobs can be won (the chase suspect really drives its route).
## v9.5 gate B: the three landmark models load (no build step over the budget is checked by BENCH),
## the city is cleared round them, the motorbike is got on with the animation, rolls its wheels, turns
## its handlebar and leans in a turn, the rider sits on the seat, and gets off again.
func _gate_b_test() -> String:
	for i in 900:
		if streamer.extra_steps.is_empty():
			break
		await get_tree().process_frame
	if find_child("Place_univ_tehran", true, false) == null:   # Phase 10h: the gate is code-built now
		return "university gate missing"
	for id in ["mehrabad_terminal", "azadi_stadium"]:
		var m := find_child("Model_" + id, true, false) as ModelsV2
		if m == null or not m.loaded:
			return "model %s not loaded" % id
		if m.get_node_or_null("LOD0") == null or m.get_node_or_null("LOD1") == null:
			return "model %s has no LOD0/LOD1" % id
		if not is_equal_approx(m.scale.x, 1.0):
			return "model %s scale %.2f" % [id, m.scale.x]
	if Streamer.clear_zones.size() != 7 + StoryProps.zones:   # the owner's three models, Enghelab Square (10h), the Science and Research campus (10ar), the Saeidi metro viaduct (10av), the Punak mall (10ba) + the story props
		return "clear zones %d" % Streamer.clear_zones.size()
	if bicycles.size() < 8:
		return "bicycles %d" % bicycles.size()
	var bk := bike
	player.global_position = bk.global_transform * Vector3(-2.5, 0.1, 0.0)
	await _wait(2)
	player.enter(bk)
	for i in 600:
		if player.car == bk:
			break
		await get_tree().physics_frame
	if player.car != bk:
		return "did not get on the motorbike"
	if not player.body.visible:
		return "rider hidden on the motorbike"
	var wf := bk.visual.find_child("wheel_front", true, false) as Node3D
	var hb := bk.visual.find_child("handlebar", true, false) as Node3D
	var w0 := wf.transform
	var h0 := hb.transform
	var maxlean := 0.0
	# Phase 10u: busier streets by the square (density by place) can put a car in the bike's circle
	# (local smoke: a parked 206sd stopped it at 0.4 m/s); the lean check is about the bike alone
	var near: Array[Car] = []
	near.append_array(traffic)
	near.append_array(cars)
	near.erase(bk)
	for t0 in near:
		bk.add_collision_exception_with(t0)
	# 10bg: the rider's own drive call (steer 0) would pull the rate-limited steering back to centre
	# every frame, so the bike ran straight into the kerb; only the test steers here
	player.set_physics_process(false)
	for i in 180:
		bk.drive(0.8 if bk.speed < 9.0 else 0.0, 0.6, 1.0 / 60.0)
		await get_tree().physics_frame
		maxlean = maxf(maxlean, absf(bk.lean))
	player.set_physics_process(true)
	for t0 in near:
		bk.remove_collision_exception_with(t0)
	if wf.transform.is_equal_approx(w0):
		return "motorbike wheel did not roll"
	if hb.transform.is_equal_approx(h0):
		return "handlebar did not turn"
	if maxlean < deg_to_rad(5.0) or maxlean > deg_to_rad(21.0):
		return "motorbike lean %.1f deg" % rad_to_deg(maxlean)
	var hips := player.body.bone_world("Hips")
	var seat := bk.global_transform * Vector3(0, float(CarModels.spec(bk.model)["seat_y"]), 0)
	print("BIKE lean max %.1f deg, hips %.2f m over the ground (seat %.2f), speed %.1f" % [rad_to_deg(maxlean), hips.y - bk.global_position.y, seat.y - bk.global_position.y, bk.speed])
	if hips.y < seat.y:
		return "rider sinks into the motorbike (hips %.2f, seat %.2f)" % [hips.y, seat.y]
	for i in 120:
		bk.drive(-1.0, 0.0, 1.0 / 60.0)
		await get_tree().physics_frame
	player.leave()
	for i in 600:
		if player.busy <= 0.0:
			break
		await get_tree().physics_frame
	if player.car != null or not player.body.visible:
		return "did not get off the motorbike"
	return ""

func _gate3_test() -> String:
	var near0 := streamer.ready_count()
	var blocks := 0
	for t in streamer.tiles:
		blocks += streamer.block_count(t)
	if near0 < 4 or blocks < 300:
		return "streaming: %d tiles, %d blocks around the start" % [near0, blocks]
	var far := missions.points["student_pickup"] as Vector3
	streamer.stream_now(far)
	var left_near := 0
	for t in streamer.tiles:
		if Streamer._rect_dist(_tile_rect(t), far) > Streamer.FREE_M:
			left_near += 1
	print("STREAM %d tiles round the start (%d blocks); at Punak %d tiles; slowest build step %.1f ms (stage %d); tiles built %d" % [
		near0, blocks, streamer.ready_count(), streamer.slowest_step_ms, streamer.slowest_stage, streamer.built_total])
	if left_near > 0:
		return "streaming: %d tiles beyond the free distance stayed loaded" % left_near
	var an := streamer.area_at(START_POS)
	var rn := streamer.road_at(Vector3(missions.points["chase_start"].x, 0, missions.points["chase_start"].z))
	street_walkers.focus = far
	for i in 60:
		street_walkers._process(0.3)
	print("FURNITURE trees, lamps, benches and bus stops on streamed streets: %d; parked cars %d; street walkers placed %d" % [streamer.furniture_total, streamer.parked_total, street_walkers.placed_total])
	if streamer.parked_total == 0 or street_walkers.placed_total == 0:
		return "street props: no parked cars or no street walkers"
	# Phase 10v: a sidewalk walker steps aside from the player's car coming at it
	var dw: Dictionary = {}
	for w0 in street_walkers.walkers:
		var ln: PackedVector3Array = w0["line"]
		var j0: int = int(w0["i"]) + int(w0["dir"])
		if ln.size() >= 2 and (w0["body"] as Person).visible and j0 >= 0 and j0 < ln.size() and ln[w0["i"]].distance_to(ln[j0]) > 4.0:
			dw = w0
			break
	if not dw.is_empty():
		dw["s"] = 0.0   # from the start of a segment over 4 m, so the walker stays on it for the test
		var dcar: Car = cars[3]
		var keep := dcar.global_transform
		var wp: Vector3 = (dw["line"] as PackedVector3Array)[dw["i"]]
		dcar.global_transform = Transform3D(Basis.looking_at(Vector3(1, 0, 0), Vector3.UP), wp - Vector3(8, 0, 0))
		var keep_speed := dcar.speed
		dcar.speed = 10.0
		StreetWalkers.player_car = dcar
		for i in 30:
			street_walkers._walk(dw, 1.0 / 30.0, false)
		var off_len := (dw["off"] as Vector3).length()
		print("WALKER DODGE: stepped %.2f m aside, dodges %d" % [off_len, street_walkers.dodges])
		dcar.speed = keep_speed
		dcar.global_transform = keep
		StreetWalkers.player_car = null
		if off_len < 0.5:
			return "street walker did not step out of the car's way"
	var err10aj := _test_walker_life()
	if err10aj != "":
		return err10aj
	for i in 4:
		_street_t = 0.0
		_update_street_traffic(0.1)
	var placed := 0
	for c in street_cars:
		if c.path.size() >= 2:
			placed += 1
	var c0: Car = street_cars[0]
	var p0 := c0.global_position
	for i in 60:
		c0._traffic(1.0 / 30.0)
	print("STREET traffic: %d of %d cars on routes; first moved %.1f m in 2 s" % [placed, street_cars.size(), p0.distance_to(c0.global_position)])
	# Phase 10cj task 13: no sudden hops along a route (corners, route changes). 40 s of driving,
	# once the old way and once with the corner blend: the worst step beyond speed x dt and the worst
	# heading change in one 1/30 s step.
	var jr := []
	for blend in [false, true]:
		Car.corner_blend = blend
		seed(77)
		c0.global_position = p0
		c0._prev_d = Vector3.ZERO
		next_route(c0)
		c0.path_s = 0.0
		c0._side = -1.0
		var keep_cruise := c0.cruise
		c0.cruise = 11.0
		c0.speed = 11.0
		c0._follow_path(0.0, false)
		# task 11: start on the new route's heading (a car held at a red light may face another way at
		# p0; the first steps then measured that turn-in, not a hop along the route)
		var d0 := c0._seg_dir(c0.path_i)
		if d0 != Vector3.ZERO:
			c0.global_transform = Transform3D(Basis.looking_at(d0, Vector3.UP), c0.global_position)
		var worst := 0.0
		var worst_yaw := 0.0
		var worst_at := -1
		var corners := 0
		var last_i := c0.path_i
		for i in 1200:
			var q0 := c0.global_position
			var f0 := -c0.global_transform.basis.z
			c0.speed = 11.0
			c0._follow_path(1.0 / 30.0, false)
			var step := Vector2(c0.global_position.x - q0.x, c0.global_position.z - q0.z).length()
			worst = maxf(worst, step - 11.0 / 30.0)
			var f1 := -c0.global_transform.basis.z
			var yw := absf(Vector2(f0.x, f0.z).angle_to(Vector2(f1.x, f1.z)))
			if yw > worst_yaw:
				worst_yaw = yw
				worst_at = i
			if c0.path_i != last_i:
				corners += 1
				last_i = c0.path_i
		c0.cruise = keep_cruise
		jr.append([worst, worst_yaw, corners, worst_at])
	Car.corner_blend = true
	print("SMOKE TRAFFICJUMP old_hop=%.2f old_yaw=%.2f new_hop=%.2f new_yaw=%.2f nodes=%d worst_yaw_step=%d" % [jr[0][0], jr[0][1], jr[1][0], jr[1][1], jr[1][2], jr[1][3]])
	if jr[1][0] > 0.35 or jr[1][1] > 0.30:
		return "traffic jump: hop %.2f m, yaw step %.2f rad" % [jr[1][0], jr[1][1]]
	# Phase 10z: on a divided avenue's wrong carriageway the car keeps to the right of the other one
	var lk: Array = ui.map._lanes.keys()
	if lk.size() < 500:
		return "lanes: only %d right-hand shifts loaded" % lk.size()
	var la := int(lk[0]) / 65536
	var lb := int(lk[0]) % 65536
	var pa: Vector3 = ui.map.astar.get_point_position(la)
	var pb: Vector3 = ui.map.astar.get_point_position(lb)
	var keep_path := c0.path
	var keep_side := c0.path_side
	c0.path = PackedVector3Array([pa, pb])
	c0.path_side = PackedFloat32Array([ui.map.lane_shift(la, lb)])
	c0.path_i = 0
	c0.path_s = 0.5
	c0._side = -1.0
	c0._prev_d = Vector3.ZERO
	c0._follow_path(0.0, false)
	var ld := (pb - pa).normalized()
	var lat := (c0.global_position - pa).dot(Vector3(-ld.z, 0, ld.x))
	print("LANES: %d shifts; car %.1f m right of its line (shift %.1f)" % [lk.size(), lat, ui.map.lane_shift(la, lb)])
	c0.path = keep_path
	c0.path_side = keep_side
	if absf(lat - Car.LANE_OFF - ui.map.lane_shift(la, lb)) > 0.3:
		return "lanes: car not on the right-hand carriageway"
	if placed < 4:
		return "street traffic: only %d cars on routes" % placed
	print("AREA at the start: %s; street at the chase start: %s" % [an, rn])
	if an != "میدان آزادی":
		return "area name at the start is '%s'" % an
	# route graph: from the square to every mission point
	var m := ui.map
	for k in missions.points:
		var p: Vector3 = missions.points[k]
		var path := m.astar.get_point_path(m.astar.get_closest_point(START_POS), m.astar.get_closest_point(p))
		if path.size() < 2 or path[path.size() - 1].distance_to(p) > 30.0:
			return "graph: no route to " + k
	# the four jobs
	var c := cars[1]
	missions.force_enabled["chase"] = true   # phase 2: the old chase is off in the story, still tested
	var money0 := Progress.money
	_start_free()
	player.global_position = c.global_position + Vector3(2, 0, 0)
	player.enter(c, true)
	for i in Missions.DEFS.size():
		var d: Dictionary = Missions.DEFS[i]
		var sp: Vector3 = missions.points[d["start"]]
		streamer.stream_now(sp)
		c.global_transform = Transform3D(Basis.IDENTITY, sp + Vector3(0, 0, 1.5))
		c.speed = 0.0
		await _wait(2)   # phase 2: the player is at the new start before the markers open (two share spots)
		missions.open()
		await _wait(3)
		if missions.current != i:   # A3 (run 316): a14 once missed by timing on CI; one more open after 3 s, logged
			print("SMOKE MISSION RETRY %s cur=%d vis=%s avail=%s state=%d dist=%.1f" % [d["id"], missions.current, missions.starts[i].visible, missions.available(d), missions.state, c.global_position.distance_to(sp)])
			await _wait(3)
			missions.open()
			await _wait(3)
		if missions.current != i:
			print("DBG14 cur=%d vis=%s avail=%s state=%d carpos=%s sp=%s player_car=%s done=%s" % [missions.current, missions.starts[i].visible, missions.available(d), missions.state, c.global_position, sp, player.car == c, str(missions.done)])
			return "mission %s did not start at its marker" % d["id"]
		if d["id"] == "chase":
			var s0: Vector3 = missions.suspect_car.global_position
			for k in 240:
				await get_tree().physics_frame
			var moved := missions.suspect_car.global_position.distance_to(s0)
			print("MISSION chase: suspect drove %.0f m in 4 s, route %d points" % [moved, missions._route.size()])
			if moved < 10.0:   # v9.5: what held the suspect (one local run in six stopped at 4 m)
				var sc: Node3D = missions.suspect_car
				print("CHASE-HELD suspect at ", sc.global_position, " player car at ", c.global_position, " speed ", sc.get("speed"))
				for o in cars + traffic:
					if o != sc and o.global_position.distance_to(sc.global_position) < 10.0:
						print("CHASE-HELD near car ", o.name, " ", o.global_position.distance_to(sc.global_position))

			if moved < 25.0:
				return "chase suspect did not drive (%.0f m)" % moved
			for k in 260:
				var sc := missions.suspect_car
				if sc == null:
					break
				c.global_transform = Transform3D(sc.global_transform.basis, sc.global_position + sc.global_transform.basis.z * 8.0)
				c.speed = 0.0
				await get_tree().physics_frame
		elif d["kind"] == "photo":
			var gp: Vector3 = missions.points[d["goal"]]
			streamer.stream_now(gp)
			player.leave(true)
			player.global_position = gp + Vector3(3, 0, 0)
			await _wait(3)
			missions.take_photo()
			await _wait(2)
			c.global_transform = Transform3D(Basis.IDENTITY, gp + Vector3(0, 0, 4))
			player.global_position = c.global_position + Vector3(2, 0, 0)
			player.enter(c, true)
			await _wait(2)
		elif d["kind"] == "follow":
			# Phase 10aq: the lead pickup drives, waits while Arash is far behind, and the job ends behind it
			var lc: Car = missions.lead_car
			if lc == null:
				return "follow %s: no lead car" % d["id"]
			var l0 := lc.global_position
			for k in 240:
				c.global_transform = Transform3D(lc.global_transform.basis, lc.global_position + lc.global_transform.basis.z * 9.0)
				c.speed = 0.0
				await get_tree().physics_frame
			var lmoved := lc.global_position.distance_to(l0)
			c.global_transform = Transform3D(Basis.IDENTITY, lc.global_position + Vector3(0, 0, 90.0))
			c.speed = 0.0
			for k in 150:
				await get_tree().physics_frame
			var lspeed := absf(lc.speed)
			print("MISSION follow %s: lead drove %.0f m in 4 s, speed %.1f m/s while Arash was 90 m behind, route %d points" % [d["id"], lmoved, lspeed, missions._route.size()])
			if lmoved < 15.0 or lspeed > 1.5:
				return "follow %s: lead moved %.0f m, did not wait (%.1f m/s)" % [d["id"], lmoved, lspeed]
			var endp: Vector3 = missions._route[missions._route.size() - 1]
			streamer.stream_now(endp)
			missions._route_i = missions._route.size() - 1
			lc.global_transform = Transform3D(Basis.IDENTITY, endp + Vector3(0, 0.3, 0))
			lc.speed = 0.0
			c.global_transform = Transform3D(Basis.IDENTITY, endp + Vector3(0, 0, 14.0))
			c.speed = 0.0
			await _wait(4)
		elif d["kind"] == "smooth":
			# Phase 10aq: a sudden jolt costs comfort, the load still arrives
			await _wait(2)
			c.speed = 0.0
			await _wait(2)
			var cf0 := missions.comfort
			c.speed = 9.0
			await get_tree().process_frame
			await get_tree().process_frame
			c.speed = 0.0
			await _wait(2)
			var cf1 := missions.comfort
			var gp2: Vector3 = missions.points[d["goal"]]
			streamer.stream_now(gp2)
			c.global_transform = Transform3D(Basis.IDENTITY, gp2 + Vector3(0, 0, 1.5))
			c.speed = 0.0
			await _wait(4)
			print("MISSION smooth %s: comfort %.0f -> %.0f after a jolt" % [d["id"], cf0, cf1])
			if cf1 >= cf0 or cf1 <= 0.0:
				return "smooth %s: comfort %.0f -> %.0f" % [d["id"], cf0, cf1]
		elif d["kind"] == "multi":
			# Phase 10ak: each drop in turn
			for k in d["stops"].size():
				var sp2: Vector3 = missions.points[String(d["stops"][k])]
				streamer.stream_now(sp2)
				c.global_transform = Transform3D(Basis.IDENTITY, sp2 + Vector3(0, 0, 1.5))
				c.speed = 0.0
				await _wait(3)
			print("MISSION multi: %d drops" % missions.stop_i)
		elif d["kind"] == "race":
			print("MISSION race: %d checkpoints" % missions.cps_total)
			if missions.cps_total < 3:
				return "race: only %d checkpoints" % missions.cps_total
			var guard := 0
			while missions.state == Missions.State.RUN and not missions.cps.is_empty() and guard < 60:
				guard += 1
				var cp: Vector3 = missions.cps[0]
				streamer.stream_now(cp)
				c.global_transform = Transform3D(Basis.IDENTITY, cp + Vector3(0, 0, 1.5))
				c.speed = 0.0
				await _wait(2)
		else:
			await _wait(3)
			if missions.state == Missions.State.PICKUP:
				await _wait(3)
			var gp: Vector3 = missions.points["rush_goal"] if d["kind"] == "rush" else missions.points[d["goal"]]
			if d["kind"] == "rush":
				print("MISSION rush: drop %.0f m away" % missions._flat(missions.points[d["start"]], gp))
			streamer.stream_now(gp)
			c.global_transform = Transform3D(Basis.IDENTITY, gp + Vector3(0, 0, 1.5))
			c.speed = 0.0
			await _wait(4)
		print("MISSION %s: %s" % [d["id"], missions.result])
		if missions.result != "ok:" + String(d["id"]):
			return "mission %s not won (%s, state %d)" % [d["id"], missions.result, missions.state]
	missions.force_enabled.clear()
	var cd := await _smoke_clean_driving(c)
	if cd != "":
		return cd
	day_night.set_hour(23.0)
	var night_sun := day_night._sun.light_energy
	var night_shadow := day_night._sun.shadow_enabled
	day_night.set_hour(12.0)
	print("DAYNIGHT 23:00 sun %.2f shadow %s, 12:00 sun %.2f shadow %s, clock %s" % [night_sun, night_shadow, day_night._sun.light_energy, day_night._sun.shadow_enabled, day_night.clock_fa()])
	if night_sun > 0.4 or night_shadow or day_night._sun.light_energy < 1.0 or not day_night._sun.shadow_enabled:
		return "day/night does not change the light"
	# Phase 10ao: golden hour. At 18:00 the sun is lower and more orange than at noon, and the windows glow a little.
	var noon_up := -day_night._sun.rotation_degrees.x
	var noon_g := day_night._sun.light_color.g
	day_night.set_hour(18.0)
	var dusk_up := -day_night._sun.rotation_degrees.x
	var dusk_g := day_night._sun.light_color.g
	var win: float = City.facade_mat().get_shader_parameter("night")
	print("GOLDEN noon sun %.1f deg green %.2f, 18:00 sun %.1f deg green %.2f windows %.2f" % [noon_up, noon_g, dusk_up, dusk_g, win])
	if not (dusk_up < noon_up and dusk_g < noon_g and win > 0.2 and win < 0.6):
		return "golden hour light"
	day_night.set_hour(DayNight.START_HOUR)
	var m0 := Progress.money
	var got := collectibles.collect_near(collectibles.points[0])
	print("MARKS %d placed, picked %d, +%d, found %d" % [collectibles.points.size(), got, Progress.money - m0, collectibles.found()])
	if collectibles.points.size() < 20 or got != 0 or Progress.money - m0 != Collectibles.REWARD:
		return "hidden marks: %d placed, picked %d" % [collectibles.points.size(), got]
	var nvan := 0
	for sc in street_cars:
		if sc.model == CarModels.VAN:
			nvan += 1
	var v0: Car = vans[0] if vans.size() > 0 else null
	var wheel_moved := false
	if v0:
		var spin: Array = v0.visual.get_meta("spin")
		var wn := (spin[0] as Dictionary)["node"] as Node3D
		var b0 := wn.transform
		CarModels.roll_wheels(v0.visual, 1.0, 0.3)
		wheel_moved = not wn.transform.is_equal_approx(b0)
		CarModels.roll_wheels(v0.visual, 0.0, 0.0)
	day_night.set_hour(23.0)
	var lamp_night := CarModels.van_lamp.emission_energy_multiplier if CarModels.van_lamp else 0.0
	day_night.set_hour(DayNight.START_HOUR)
	print("VANS street %d, parked %d, wheels turn %s, lamps at 23:00 %.1f" % [nvan, vans.size(), wheel_moved, lamp_night])
	if nvan < 1 or vans.size() < 2 or not wheel_moved or (CarModels.VAN == "van_pickup" and lamp_night < 1.0):
		return "vans: street %d parked %d wheels %s lamps %.1f" % [nvan, vans.size(), wheel_moved, lamp_night]
	print("CHAPTER 2 end: %s, univ contract %s; CHAPTER 3 end: %s, stadium %s, letters %s" % [missions.chapter2_end, Progress.flags.get("univ_contract", false), missions.chapter3_end, Progress.flags.get("stadium_contract", false), Progress.flags.get("letters_home", false)])
	if not missions.chapter2_end or not Progress.flags.get("chapter2_done", false):
		return "chapter 2 did not end"
	if not missions.chapter3_end or not Progress.flags.get("chapter3_done", false):
		return "chapter 3 did not end"
	# Phase 10ak: the debug test switch opens chapter 4's first jobs without chapter 3
	var keep_done: Dictionary = Progress.get("done") if Progress.get("done") is Dictionary else {}
	var a13d: Dictionary = {}
	for dd in Missions.DEFS:
		if dd["id"] == "b5":
			a13d = dd
	var saved := keep_done.duplicate()
	for k in ["a12", "b4", "c6"]:
		keep_done.erase(k)
	var locked := not missions.available(a13d)
	Missions.test_unlock_ch4 = true
	var opened := missions.available(a13d)
	Missions.test_unlock_ch4 = false
	for k in saved:
		keep_done[k] = saved[k]
	print("CH4 TEST SWITCH: locked without chapter 3 %s, open with the switch %s" % [locked, opened])
	if not opened:
		return "chapter 4 test switch did not open b5"
	print("CHAPTER 4 end: %s, mehdi %s" % [missions.chapter4_end, Progress.flags.get("mehdi_joined", false)])
	if not missions.chapter4_end or not Progress.flags.get("chapter4_done", false):
		return "chapter 4 did not end"
	print("CHAPTER 1 end: %s, office %s; story props %d, office sign '%s'" % [missions.chapter_end, Progress.flags.get("office", false), missions.props_total, StoryProps.office_sign.text])
	for i in 900:
		if streamer.extra_steps.is_empty():
			break
		await get_tree().process_frame
	var story_models := 0   # pack v3 models loaded with both LODs
	for sm in find_children("Model_*", "ModelsV2", true, false):
		if (sm as ModelsV2).model in ["office_shop", "post_depot", "cargo_board", "race_arch"] and (sm as ModelsV2).loaded and sm.get_node_or_null("LOD1") != null:
			story_models += 1
	print("STORY MODELS loaded %d" % story_models)
	if story_models < 7:
		return "story models loaded %d" % story_models
	if missions.props_total < 5 or StoryProps.office_sign.text != "پیک آرش":
		return "story props: %d placed, sign '%s'" % [missions.props_total, StoryProps.office_sign.text]
	if not missions.chapter_end or not Progress.flags.get("office", false):
		return "chapter 1 did not end (or no office)"
	print("PROGRESS after the jobs: money %d (was %d), rep %d, done %s" % [Progress.money, money0, Progress.rep, str(Progress.done)])
	if Progress.money <= money0:
		return "progress: the jobs paid nothing"
	var perr := _progress_test()
	if perr != "":
		return perr
	missions.open()
	for i in Missions.DEFS.size():
		if Missions.DEFS[i]["id"] == "chase" and missions.starts[i].visible:
			return "phase 2: the old chase is still on the map"
	# edge of the world: drive at the west wall
	var b := streamer.box()
	var wp := Vector3(b.position.x + 30.0, 0, missions.points["taxi_pickup"].z)
	streamer.stream_now(wp)
	c.global_transform = Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), wp)
	c.speed = 0.0
	for i in 240:
		c.drive(1.0, 0.0, 1.0 / 60.0)
		await get_tree().physics_frame
	print("EDGE: car stopped at x=%.1f (wall at %.1f)" % [c.global_position.x, b.position.x])
	if c.global_position.x < b.position.x:
		return "edge wall: car got out at x=%.1f" % c.global_position.x
	player.leave(true)
	streamer.stream_now(START_POS)
	return ""

## Phase 2: save file round trip, a broken file and a newer version both start a new game.
func _progress_test() -> String:
	var path := "user://sayeh_save_test.json"
	var m := Progress.money
	var r := Progress.rep
	var d := Progress.done.duplicate()
	for e in ["", ".bak", ".bad"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + e))
	if not Progress.save(path):
		return "progress: cannot save"
	Progress.reset()
	if not Progress.load_game(path) or Progress.money != m or Progress.rep != r or Progress.done.size() != d.size():
		return "progress: load did not give back the saved game"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	if Progress.load_game(path) or Progress.money != Progress.START_MONEY:
		return "progress: a broken file was not a new game"
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": Progress.VERSION + 1, "money": 5}))
	f.close()
	if Progress.load_game(path):
		return "progress: a newer save version was accepted"
	for e in ["", ".bak", ".bad"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + e))
	var safe_err := _savesafe_test()
	if safe_err != "":
		return safe_err
	var back_err := _backbtn_test()
	if back_err != "":
		return back_err
	var log_err := _filelog_test()
	if log_err != "":
		return log_err
	var icon_err := _icon_test()
	if icon_err != "":
		return icon_err
	var piece_err := _road_piece_test()
	if piece_err != "":
		return piece_err
	# put the played game back for the rest of the test
	Progress.money = m
	Progress.rep = r
	Progress.done = d
	print("PROGRESS save/load ok (v%d)" % Progress.VERSION)
	return ""

## C1: the repair bay charges by stage and health and gives a whole car back; running a walker over
## outside a job costs 20 thousand toman and 3 reputation (no chase).
func _repair_test(c: Car) -> String:
	var m0 := Progress.money
	Progress.money = 1000
	var keep := c.global_transform
	c.global_position = GARAGE_POS
	c.speed = 0.0
	c.health = 40.0
	c.damage_level = 2
	var cost := repair_cost(c)
	var cost_ok := cost == 15 * 2 + 18
	_repair_t = 0.0
	var r0 := repairs_done
	for i in 20:
		_garage(0.1)
	var fixed := c.health >= 100.0 and c.damage_level == 0 and repairs_done == r0 + 1
	var paid := Progress.money == 1000 - cost
	# a car that only lost health is taken in too
	c.health = 80.0
	var light := repair_cost(c)
	_repair_t = 0.0
	for i in 20:
		_garage(0.1)
	var light_ok := light == 15 + 6 and c.health >= 100.0
	# the fine
	var mon := Progress.money
	var rep := Progress.rep
	missions.on_run_over()
	var fine_ok := Progress.money == mon - 20 and Progress.rep == maxi(rep - 3, 0)
	print("SMOKE REPAIR cost=%d (stage 2, 40%% health) light=%d fixed=%s paid=%s light_ok=%s fine_ok=%s" % [cost, light, fixed, paid, light_ok, fine_ok])
	Progress.money = m0
	Progress.rep = maxi(rep, 0)
	c.global_transform = keep
	if not (cost_ok and fixed and paid and light_ok and fine_ok):
		return "repair/fine economy"
	return ""

## C2: the garage. Buying needs the money and the reputation in Progress.GARAGE_CARS; an owned car is a
## save flag (old saves load with none); releasing hands a car over by the repair bay, one at a time.
func _garage_test() -> String:
	var m0 := Progress.money
	var r0 := Progress.rep
	var f0 := Progress.flags.duplicate()
	Progress.money = 5000
	Progress.rep = 30
	var rows := garage_rows()
	var rows_ok: bool = rows.size() == Progress.GARAGE_CARS.size() and rows[0][2] == true and rows[1][2] == false
	var rep_block := Progress.buy_car("405") == "rep" and not Progress.owns("405")
	var bought := Progress.buy_car("pride") == "" and Progress.owns("pride") and Progress.money == 5000 - int(Progress.garage_row("pride")["price"])
	var twice := Progress.buy_car("pride") == "owned"
	Progress.money = 10
	Progress.rep = 100
	var money_block := Progress.buy_car("tara") == "money"
	# the save keeps it; an old save (no own_ flags) loads with no cars
	var d := Progress.to_dict()
	var kept := Progress.from_dict(JSON.parse_string(JSON.stringify(d))) and Progress.owns("pride")
	var old_ok := Progress.from_dict({"version": 1, "money": 50, "rep": 40, "done": {}, "flags": {"office": true}}) and not Progress.owns("pride") and Progress.money == 50
	Progress.flags["own_pride"] = true
	var n0 := cars.size()
	var a := release_car("pride")
	var first_ok := a != null and a.model == "pride" and cars.size() == n0 + 1 and a.global_position.distance_to(OWNED_POS) < 1.5
	var b := release_car("pride")
	var one_ok := b != null and b != a and cars.size() == n0 + 1 and not cars.has(a)
	var none := release_car("tara") == null
	# F3: Iranian cars only, market ratios (Pride cheapest ... Tara top), first buy in 1-2 hours of play
	var prices: Array = []
	var iranian := true
	for r in Progress.GARAGE_CARS:
		prices.append(int(r["price"]))
		if not Progress.GARAGE_IRANIAN.has(r["model"]):
			iranian = false
	var sorted_ok := true
	for i in range(1, prices.size()):
		if prices[i] <= prices[i - 1]:
			sorted_ok = false
	var ratio_top := float(prices[-1]) / float(prices[0])
	var early := 0.0
	var early_n := 0
	for dd in Missions.DEFS:
		if ["a1", "a2", "a3", "a4", "a6", "b1", "b2"].has(String(dd["id"]).split("_")[0]):
			early += float(dd["reward"])
			early_n += 1
	# a job takes about 7 minutes with the drive to its start
	var per_min := early / maxf(early_n, 1) / 7.0
	var first_min := float(prices[0] - Progress.START_MONEY) / maxf(per_min, 0.01)
	print("SMOKE GARAGEPRICE prices=%s iranian=%s ascending=%s top_ratio=%.2f early_jobs=%d first_buy=%.0f min" % [prices, iranian, sorted_ok, ratio_top, early_n, first_min])
	if not iranian or not sorted_ok or ratio_top < 2.5 or ratio_top > 3.5 or early_n < 5 \
			or first_min < Progress.GARAGE_FIRST_MINUTES[0] or first_min > Progress.GARAGE_FIRST_MINUTES[1]:
		return "garage prices"
	print("SMOKE GARAGE rows=%s rep_block=%s bought=%s twice=%s money_block=%s kept=%s old_ok=%s first=%s one_at_a_time=%s not_owned=%s" % [rows_ok, rep_block, bought, twice, money_block, kept, old_ok, first_ok, one_ok, none])
	if is_instance_valid(b):
		cars.erase(b)
		b.queue_free()
	owned_car = null
	Progress.money = m0
	Progress.rep = r0
	Progress.flags = f0
	if not (rows_ok and rep_block and bought and twice and money_block and kept and old_ok and first_ok and one_ok and none):
		return "garage"
	return ""

## C3: the guided first job follows what Arash does, and a mission's end keeps where it ended; an old
## save with no place loads and leaves him where the game starts.
func _tutor_test() -> String:
	var steps_ok := tutor_step_for(false, false, false) == 1 and tutor_step_for(true, false, false) == 2 \
		and tutor_step_for(true, true, false) == 3 and tutor_step_for(false, true, false) == 3 and tutor_step_for(true, false, true) == 0
	var s0 := tutor_step
	tutor_step = 99
	_tutor_t = 0.0
	_tutor_tick(0.1)
	var live_ok := tutor_step == (2 if player.car else 1)
	tutor_step = s0
	var f0 := Progress.flags.duplicate()
	Progress.flags.erase("px")
	Progress.flags.erase("pz")
	var old_ok := saved_pos() == Vector3.INF
	remember_pos_now()
	var here := player.car.global_position if player.car else player.global_position
	var kept := saved_pos() != Vector3.INF and saved_pos().distance_to(here) < 0.2
	var d: Variant = JSON.parse_string(JSON.stringify(Progress.to_dict()))
	var round_ok := Progress.from_dict(d) and saved_pos().distance_to(here) < 0.2
	Progress.flags = f0
	print("SMOKE TUTOR steps=%s live=%s (step %s) old_save_no_pos=%s pos_kept=%s save_roundtrip=%s" % [steps_ok, live_ok, (2 if player.car else 1), old_ok, kept, round_ok])
	if not (steps_ok and live_ok and old_ok and kept and round_ok):
		return "tutorial/continue"
	return ""

## D1: tilt steering is off by default, follows the phone turned like a wheel when on, and is saved.
func _tilt_test() -> String:
	var fresh := TouchUI.new()
	var off_default := fresh.tilt_steer == false
	fresh.free()
	var t0 := ui.tilt_steer
	var o0 := ui.tilt_override
	ui.tilt_override = Vector3(4.9, -8.49, 0.0)   # 30 degrees, right side down
	ui.tilt_steer = false
	var off_zero := ui.tilt_input() == 0.0
	ui.tilt_steer = true
	var s0 := ui.steer_sens
	ui.steer_sens = 1.0
	var right := ui.tilt_input()
	ui.tilt_override = Vector3(-1.7, -9.65, 0.0)   # 10 degrees left
	var left := ui.tilt_input()
	ui.tilt_override = Vector3(0.3, -9.8, 0.0)   # inside the dead zone
	var dead := ui.tilt_input()
	var none := TouchUI.tilt_from_gravity(Vector3.ZERO)
	var cf := ConfigFile.new()
	cf.set_value("controls", "tilt_steer", true)
	var saved_ok := bool(cf.get_value("controls", "tilt_steer", false)) and not bool(ConfigFile.new().get_value("controls", "tilt_steer", false))
	ui.steer_sens = s0
	ui.tilt_steer = t0
	ui.tilt_override = o0
	print("SMOKE TILT default_off=%s off_gives_0=%s right30=%.2f left10=%.2f dead=%.2f no_sensor=%.2f saved=%s" % [off_default, off_zero, right, left, dead, none, saved_ok])
	if not (off_default and off_zero and is_equal_approx(right, 1.0) and left < -0.2 and left > -0.5 and dead == 0.0 and none == 0.0 and saved_ok):
		return "tilt steering"
	return ""

## D2: the graphics level table. Low and medium are capped at the audit's render scales (0.6 / 0.75), no
## level renders more than its old multiplier did, and the high level is the old one.
func _quality_table_test() -> String:
	var caps_ok := is_equal_approx(tier_render_scale(1.0, 1), 0.6) and is_equal_approx(tier_render_scale(1.0, 2), 0.75) \
		and is_equal_approx(tier_render_scale(1.0, 3), 1.0) and is_equal_approx(tier_render_scale(0.667, 3), 0.667)
	var never_more := true
	for i in 9:
		var b := 0.6 + i * 0.05
		for t in [1, 2, 3]:
			var old := maxf(b * [1.0, 0.8, 0.9, 1.0][t], MIN_SCALE)
			if tier_render_scale(b, t) > old + 0.0001:
				never_more = false
	var h: Dictionary = QUALITY_LEVELS[3]
	var high_same: bool = h["mult"] == 1.0 and h["shadows"] and h["shadow_px"] == 2048 and h["shadow_m"] == ShadowPolicy.SUN_SHADOW_M_HIGH and h["msaa"] and h["lod"] == 1.0 and h["range"] == 1.0 and h["fps"] == 60 and not h["low_density"]
	# D2 fix: no lower level caps the frame rate below high, and each is strictly cheaper than high
	var lo: Dictionary = QUALITY_LEVELS[1]
	var md: Dictionary = QUALITY_LEVELS[2]
	var no_cap: bool = lo["fps"] >= h["fps"] and md["fps"] >= h["fps"]
	var cheaper: bool = true
	for q in [lo, md]:
		if not (q["cap"] < h["cap"] and q["mult"] < h["mult"] and q["shadow_px"] < h["shadow_px"] and q["shadow_m"] <= h["shadow_m"] \
				and not q["msaa"] and q["lod"] > h["lod"] and q["range"] < h["range"]):
			cheaper = false
	if not (lo["cap"] <= md["cap"] and not lo["shadows"] and lo["lod"] >= md["lod"] and lo["range"] <= md["range"] and lo["low_density"]):
		cheaper = false
	print("SMOKE QUALITYCAP low_fps=%d mid_fps=%d high_fps=%d no_cap_below_high=%s low<=mid<high_cost=%s" % [lo["fps"], md["fps"], h["fps"], no_cap, cheaper])
	if not (no_cap and cheaper):
		return "quality levels: a lower level is capped or not cheaper than high"
	var t0 := _tier
	apply_quality(2)
	var mid_ok := _tier == 2 and get_viewport().mesh_lod_threshold == 2.0
	apply_quality(1)
	var low_ok := _tier == 1 and _low_density
	apply_quality(_quality)
	apply_quality(0)
	print("SMOKE QUALITY caps=%s never_more_pixels=%s high_unchanged=%s mid=%s low=%s (tier back to %d, was %d)" % [caps_ok, never_more, high_same, mid_ok, low_ok, _tier, t0])
	if not (caps_ok and never_more and high_same and mid_ok and low_ok):
		return "quality levels"
	# H4: the resolution setting; 0 keeps every level's own scale, the others are the player's choice
	var r_def := res_choice == 0 and is_equal_approx(_scale_now(), tier_render_scale(_base_scale * _dyn, _tier))
	var r_pick := is_equal_approx(user_render_scale(0.70, 1.0), 0.70) and is_equal_approx(user_render_scale(0.60, 0.8), MIN_SCALE) and RES_CHOICES.size() == 4
	print("SMOKE RESOLUTION default_unchanged=%s choices=%s" % [r_def, r_pick])
	if not (r_def and r_pick):
		return "resolution setting"
	# H5: the three variable courier jobs (fragile: hits cost pay; hot food: waiting costs pay; free order)
	var e := {}
	for dd in Missions.DEFS:
		e[dd["id"]] = dd
	var fr_ok: bool = e.has("e1") and Missions.variable_pay(e["e1"], 220, 10.0, 0.0) == 180 and Missions.variable_pay(e["e1"], 220, 0.0, 99.0) == 220 and Missions.variable_pay(e["e1"], 220, 500.0, 0.0) == 66
	var hot_ok: bool = e.has("e2") and Missions.variable_pay(e["e2"], 240, 0.0, 100.0) == 180 and Missions.variable_pay(e["e2"], 240, 50.0, 0.0) == 240 and Missions.variable_pay(e["e2"], 240, 0.0, 1000.0) == 72
	var mu_ok: bool = e.has("e3") and bool(e["e3"]["free_order"]) and e["e3"]["stops"].size() in [2, 3] and e["e3"]["kind"] == "multi"
	print("SMOKE COURIER fragile=%s hot=%s multi_free_order=%s" % [fr_ok, hot_ok, mu_ok])
	if not (fr_ok and hot_ok and mu_ok):
		return "courier variable jobs"
	return ""

## E1: the haze and grade values are the GRADE table's, on passes that were already on; no glow.
func _grade_test() -> String:
	var e := env_ref
	var ok := e != null and not e.glow_enabled and e.tonemap_mode == Environment.TONE_MAPPER_ACES and e.fog_enabled \
		and is_equal_approx(e.fog_density, GRADE["fog_density"]) and is_equal_approx(e.fog_sun_scatter, GRADE["fog_sun_scatter"]) \
		and is_equal_approx(e.adjustment_saturation, GRADE["saturation"]) and e.adjustment_saturation < 1.12 \
		and e.volumetric_fog_enabled == false and e.ssao_enabled == false and e.sdfgi_enabled == false
	print("SMOKE GRADE fog=%.5f scatter=%.2f sat=%.2f contrast=%.2f glow=%s ok=%s" % [e.fog_density, e.fog_sun_scatter, e.adjustment_saturation, e.adjustment_contrast, e.glow_enabled, ok])
	return "" if ok else "grade/fog values"

## E3: buildings carry the baked base darkening (vertex colour, same material count).
func _ao_test() -> String:
	var f_ok := is_equal_approx(Buildings.ao_factor(0.0, 0.0), Buildings.AO_MIN) and is_equal_approx(Buildings.ao_factor(Buildings.AO_H, 0.0), 1.0) \
		and is_equal_approx(Buildings.ao_factor(30.0, 0.0), 1.0)
	var checked := 0
	var shaded := 0
	for name: String in Buildings.CATALOG:
		var ms := Buildings.meshes(name)
		if ms.is_empty() or not (ms["near"] is ArrayMesh):
			continue
		checked += 1
		var am: ArrayMesh = ms["near"]
		for si in am.get_surface_count():
			var m := am.surface_get_material(si) as BaseMaterial3D
			var cols = am.surface_get_arrays(si)[Mesh.ARRAY_COLOR]
			if m != null and m.vertex_color_use_as_albedo and cols is PackedColorArray and (cols as PackedColorArray).size() > 0:
				var lo := 1.0
				for c in cols:
					lo = minf(lo, c.r)
				if lo < 0.8:
					shaded += 1
					break
	print("SMOKE AO factor_ok=%s buildings_checked=%d with_base_shade=%d" % [f_ok, checked, shaded])
	if not f_ok or (checked > 0 and shaded < checked):
		return "building base shade"
	return ""

## E4: worn lane marks and road patches/manholes come from a position hash (stable), stay in range, and
## the streamed tiles built so far carry some of them in their paint meshes.
func _road_detail_test() -> String:
	var p := Vector3(123.4, 0, -56.7)
	var stable := Streamer.hash01(p, 2) == Streamer.hash01(p, 2) and Streamer.decal_plan(p) == Streamer.decal_plan(p)
	var w := Streamer.worn(Streamer.PAINT_WHITE, p)
	var wear_ok := w.r <= Streamer.PAINT_WHITE.r + 0.001 and w.r >= Streamer.PAINT_WHITE.lerp(Streamer.ASPHALT_TONE, Streamer.WEAR_MAX).r - 0.001
	var patches := 0
	var holes := 0
	for i in 2000:
		var pl := Streamer.decal_plan(Vector3(i * 7.3, 0, i * -3.1))
		if not pl.is_empty():
			if pl[0] == "patch":
				patches += 1
			else:
				holes += 1
	var share_ok := patches > 200 and patches < 550 and holes > 60 and holes < 350
	print("SMOKE ROADDETAIL stable=%s wear_ok=%s patches=%d manholes=%d of 2000 pieces, built in tiles=%d" % [stable, wear_ok, patches, holes, Streamer.decals_built])
	if not (stable and wear_ok and share_ok and Streamer.decals_built > 0):
		return "road detail"
	return ""

## E5 -> H3: selective ETC2 (owner, stage H). Asphalt and sidewalk are ETC2 with mipmaps at their full
## 1024 px; the facade and structure textures of the square (facades, brick, travertine, plaster) are ETC2
## with mipmaps capped at H3_FACADE_PX; every other texture keeps the project default (lossy WebP), which
## is what kept the APK small after E5 (ETC2 everywhere: 141.3 MB, run 336). Normal maps stay RGB.
const H3_GROUND := ["res://assets/tex/muse_asphalt_diff.jpg", "res://assets/tex/muse_asphalt_nor.jpg", "res://assets/tex/muse_sidewalk_diff.jpg", "res://assets/tex/muse_sidewalk_nor.jpg"]
const H3_FACADE := ["res://assets/tex/facade_0.jpg", "res://assets/tex/facade_1.jpg", "res://assets/tex/facade_2.jpg", "res://assets/tex/facade_3.jpg",
	"res://assets/tex/muse_brick_diff.jpg", "res://assets/tex/muse_brick_nor.jpg", "res://assets/tex/muse_travertine_diff.jpg", "res://assets/tex/muse_travertine_nor.jpg",
	"res://assets/tex/grey_plaster_diff.jpg", "res://assets/tex/grey_plaster_nor.jpg"]
const H3_FACADE_PX := 512
const H3_DEFAULT_KEPT := ["res://assets/tex/muse_grass_diff.jpg", "res://assets/tex/chenar_bark.jpg"]
func _tex_import_test() -> String:
	var bad: Array = []
	var etc2 := 0
	for f in H3_GROUND + H3_FACADE:
		var cf := ConfigFile.new()
		if cf.load(f + ".import") != OK:
			bad.append(f.get_file() + ":no import")
			continue
		var want_px := 0 if H3_GROUND.has(f) else H3_FACADE_PX
		if int(cf.get_value("params", "compress/mode", -1)) != 2 or not bool(cf.get_value("params", "mipmaps/generate", false)) \
				or int(cf.get_value("params", "process/size_limit", -1)) != want_px:
			bad.append(f.get_file())
		if str(cf.get_value("deps", "dest_files", [])).contains(".etc2.ctex"):
			etc2 += 1
	var kept := 0
	for f in H3_DEFAULT_KEPT:
		var cf := ConfigFile.new()
		if cf.load(f + ".import") == OK and int(cf.get_value("params", "compress/mode", -1)) == 1:
			kept += 1
	print("SMOKE TEXIMPORT etc2_selected=%d of %d (ground 1024, facade cap %d) imported_etc2=%d default_webp_kept=%d of %d bad=%s mem=%s" % [
		H3_GROUND.size() + H3_FACADE.size() - bad.size(), H3_GROUND.size() + H3_FACADE.size(), H3_FACADE_PX, etc2, kept, H3_DEFAULT_KEPT.size(), bad, TouchUI.mem_text()])
	if not bad.is_empty() or etc2 < H3_GROUND.size() + H3_FACADE.size() or kept < H3_DEFAULT_KEPT.size():
		return "H3 selective ETC2 import"
	if not TouchUI.mem_text().begins_with("RAM ") or not TouchUI.mem_text().contains("VRAM"):
		return "H3 memory on the stats line"
	return ""

## B3: a long road segment is cut into pieces of at most Streamer.ROAD_PIECE_M; the original points are
## kept, in order, and only they get a round cap (flag 0).
func _road_piece_test() -> String:
	var j := {}
	streamer._road_pieces(j, [0.0, 0.0, 100.0, 0.0, 100.0, 10.0])
	var pp: PackedFloat32Array = j["piece_pts"]
	var ins: PackedByteArray = j["piece_ins"]
	var longest := 0.0
	for i in range(1, pp.size() / 2):
		longest = maxf(longest, Vector2(pp[i * 2 - 2], pp[i * 2 - 1]).distance_to(Vector2(pp[i * 2], pp[i * 2 + 1])))
	var originals := 0
	for f in ins:
		if f == 0:
			originals += 1
	print("SMOKE ROADPIECE points=%d originals=%d longest=%.1f m (max %.0f)" % [pp.size() / 2, originals, longest, Streamer.ROAD_PIECE_M])
	if originals != 3 or longest > Streamer.ROAD_PIECE_M + 0.01 or ins[0] != 0 or ins[ins.size() - 1] != 0 or pp.size() / 2 != 9:
		return "roadpiece: long segments not cut"
	return ""

## A5: the launcher icon is a 192 px PNG made from icon.svg and the Android preset points at it.
func _icon_test() -> String:
	var cf := ConfigFile.new()
	var path := ""
	if cf.load("res://export_presets.cfg") == OK:
		path = String(cf.get_value("preset.0.options", "launcher_icons/main_192x192", ""))
	var img := Image.load_from_file(path) if path != "" and FileAccess.file_exists(path) else null
	var sz := img.get_size() if img else Vector2i.ZERO
	print("SMOKE ICON path=%s size=%s" % [path, sz])
	if sz != Vector2i(192, 192):
		return "icon: launcher icon missing or not 192x192"
	return ""

## A3: Godot's file log stays on in debug builds (the boot trace reads it after a crash) and is off in
## release exports (the ".release" feature-tag override in project.godot).
func _filelog_test() -> String:
	var key := "debug/file_logging/enable_file_logging"
	var dbg: bool = ProjectSettings.get_setting(key, false)
	var has_rel := ProjectSettings.has_setting(key + ".release")
	var rel: bool = ProjectSettings.get_setting(key + ".release", true)
	print("SMOKE FILELOG debug=%s release_override=%s release=%s" % [dbg, has_rel, rel])
	if not dbg or not has_rel or rel:
		return "filelog: file logging must be on in debug and off in release"
	return ""

## A2: back opens the pause menu (time stopped), again shows the exit hint, a third press soon after
## asks to quit; closing the menu resumes. The quit itself is not run here.
func _backbtn_test() -> String:
	var setting: bool = ProjectSettings.get_setting("application/config/quit_on_go_back", true)
	var a1 := ui.back_pressed()
	var paused := Engine.time_scale == 0.0 and ui.pause_box.visible and not ui.settings_box.visible
	var a2 := ui.back_pressed()
	var hint := ui.back_hint.visible and ui.back_hint.is_visible_in_tree()
	var a3 := ui.back_pressed()
	# F3: the separate pause menu: settings and garage come back to it, still paused; «ادامه» resumes
	ui._pause_open("settings")
	var in_settings := ui.settings_box.visible and not ui.pause_box.visible and Engine.time_scale == 0.0
	var a4 := ui.back_pressed()
	var back_to_pause := a4 == "settings" and ui.pause_box.visible and not ui.settings_box.visible and Engine.time_scale == 0.0
	ui._pause_open("garage")
	var garage_open := ui.settings_box.visible and ui.garage_box.get_child_count() > 0
	ui.show_settings(false)
	var q0 := quit_presses
	ui._pause_open("exit")
	var exit_ok := quit_presses == q0 + 1
	var buttons_ok := ui.pause_box.find_child("Pause_resume", true, false) != null and ui.pause_box.find_child("Pause_garage", true, false) != null \
		and ui.pause_box.find_child("Pause_settings", true, false) != null and ui.pause_box.find_child("Pause_exit", true, false) != null
	ui._pause_open("resume")
	var resumed := Engine.time_scale == 1.0 and not ui.settings_box.visible and not ui.pause_box.visible
	print("SMOKE BACKBTN quit_on_go_back=%s first=%s paused=%s second=%s hint=%s third=%s resumed=%s" % [setting, a1, paused, a2, hint, a3, resumed])
	print("SMOKE PAUSEMENU buttons=%s settings_paused=%s back_returns=%s garage=%s exit=%s" % [buttons_ok, in_settings, back_to_pause, garage_open, exit_ok])
	if setting or a1 != "pause" or not paused or a2 != "exit_prompt" or not hint or a3 != "quit" or not resumed:
		return "backbtn: back button flow"
	if not (buttons_ok and in_settings and back_to_pause and garage_open and exit_ok):
		return "pause menu"
	return ""

## A1: a good save leaves a .bak; a broken save goes to .bad and the game comes back from the .bak.
func _savesafe_test() -> String:
	var path := "user://sayeh_savesafe_test.json"
	for e in ["", ".bak", ".bad", ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + e))
	Progress.reset()
	Progress.money = 1234
	Progress.save(path)
	Progress.money = 4321
	Progress.save(path)       # the 1234 game is now the .bak
	var bak := FileAccess.file_exists(path + ".bak")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{\"version\": 1, \"mon")   # a cut-off write
	f.close()
	var ok := Progress.load_game(path)
	var bad := FileAccess.file_exists(path + ".bad")
	var restored := Progress.last_load == "restored" and Progress.money == 1234
	# the next save after the restore writes a good file again, and an old save without new fields loads
	Progress.save(path)
	var again := Progress.load_game(path) and Progress.last_load == "ok"
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "money": 77, "rep": 40}))
	f.close()
	var old_ok := Progress.load_game(path) and Progress.money == 77 and Progress.rep == 40
	print("SMOKE SAVESAFE bak=%s bad=%s restored=%s ok=%s again=%s old_save=%s" % [bak, bad, restored, ok, again, old_ok])
	for e in ["", ".bak", ".bad", ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + e))
	if not (bak and bad and restored and ok and again and old_ok):
		return "savesafe: backup/restore failed"
	return ""

## Phase 10aq: the stop-line test (red crosses, green does not), a red light during a job (reputation,
## bonus gone) and the clean-driving bonus. Returns "" when it passes.
func _smoke_clean_driving(c: Car) -> String:
	var astar: AStar3D = ui.map.astar
	var line_ok := false
	var red_hit := false
	var green_hit := true
	for ji in TrafficLights.centers.size():
		var lines: Array = TrafficLights._stop_lines(ji, astar)
		if lines.is_empty():
			continue
		var sp: Vector2 = lines[0][0]
		var dir: Vector2 = lines[0][1]
		var phase: int = lines[0][2]
		var a := Vector3(sp.x - dir.x * 2.0, 0, sp.y - dir.y * 2.0)
		var b := Vector3(sp.x + dir.x * 2.0, 0, sp.y + dir.y * 2.0)
		var keep := TrafficLights.clock
		TrafficLights.clock = fposmod(16.5 - TrafficLights.offsets[ji] + phase * TrafficLights.HALF, TrafficLights.CYCLE)
		red_hit = TrafficLights.crossed_red(a, b, astar)
		TrafficLights.clock = fposmod(0.5 - TrafficLights.offsets[ji] + phase * TrafficLights.HALF, TrafficLights.CYCLE)
		green_hit = TrafficLights.crossed_red(a, b, astar)
		TrafficLights.clock = keep
		line_ok = true
		break
	var idx := -1
	for i in Missions.DEFS.size():
		if Missions.DEFS[i]["id"] == "courier":
			idx = i
	if idx < 0 or player.car == null:
		return "clean driving: no courier job or no car"
	missions.begin(idx)
	var rep0: int = Progress.rep
	missions.red_light()
	var reds := missions.reds
	var rep_lost := rep0 - int(Progress.rep)
	var red_clean := missions.clean
	missions.fail("smoke")
	missions.begin(idx)
	missions._drove = true
	missions.clean = true
	var m0 := Progress.money
	missions.succeed("")
	var want := maxi(Missions.CLEAN_MIN, int(int(Missions.DEFS[idx]["reward"]) * Missions.CLEAN_SHARE))
	print("CLEANDRIVE stop line red %s green %s; red light during a job: reps %d, reputation -%d, clean %s; clean bonus +%d (want %d), paid %d" % [
		red_hit, green_hit, reds, rep_lost, red_clean, missions.clean_paid, want, Progress.money - m0])
	missions.open()
	if not line_ok or not red_hit or green_hit:
		return "clean driving: stop line red %s green %s" % [red_hit, green_hit]
	if red_clean or (rep_lost != Missions.RED_REP and rep0 > 0):
		return "clean driving: red light kept the bonus or reputation (-%d)" % rep_lost
	if missions.clean_paid != want:
		return "clean driving: bonus %d, want %d" % [missions.clean_paid, want]
	return ""

func _smoke() -> void:
	await _wait(5)
	_start()
	assert(phase == Phase.GOTO)
	var map_err := await _map_test()
	if map_err != "":
		push_error("SMOKE FAIL: " + map_err)
		get_tree().quit(1)
		return
	player.global_position = marker.global_position
	await _wait(3)
	if phase != Phase.FIND:
		push_error("SMOKE FAIL: marker")
		get_tree().quit(1)
		return
	player.global_position = suspect.global_position + Vector3(0, 0, 3)
	focus_npc = suspect
	_on_button("action")
	if phase != Phase.CHASE:
		push_error("SMOKE FAIL: identify")
		get_tree().quit(1)
		return
	suspect.stun(5.0)
	player.global_position = suspect.global_position + Vector3(0.5, 0, 0.5)
	await _wait(2)
	_on_button("action")
	if phase != Phase.DONE:
		push_error("SMOKE FAIL: recover (was arrest)")
		get_tree().quit(1)
		return
	# run the pedestrian test while the mission is still on, so a run-over must fail it
	phase = Phase.GOTO
	var ped_err: String = await _pedestrian_test()
	if ped_err != "" or phase != Phase.FAILED:
		push_error("SMOKE FAIL: " + (ped_err if ped_err != "" else "run-over did not fail the mission"))
		get_tree().quit(1)
		return
	player.global_position = cars[0].global_position + Vector3(2, 0, 0)
	await _wait(2)
	_on_button("car")
	# v9: getting in is animated (walk to the door, sit down): no car yet, no jump
	var p_in := player.global_position
	var max_step := 0.0
	var steps := 0
	var through := 0
	while player.busy > 0.0 and steps < 600:
		await get_tree().physics_frame
		max_step = maxf(max_step, player.global_position.distance_to(p_in))
		p_in = player.global_position
		through += player.through_body(cars[0])
		steps += 1
	print("ENTER: %d frames to get in, largest jump between frames %.2f m, joints through the shell %d" % [steps, max_step, through])
	# Phase 10bf: getting in about 0.7 s (owner: as fast as getting out, no long sit-down), at most 0.9 s here
	print("ENTER TIME: %.2f s (%d frames)" % [steps / float(Engine.physics_ticks_per_second), steps])
	if steps > int(0.9 * Engine.physics_ticks_per_second):
		push_error("SMOKE FAIL: getting in took %d frames (about 0.7 s wanted)" % steps)
		get_tree().quit(1)
		return
	if player.car == null or steps < 24 or max_step > 0.3 or through > 0:
		push_error("SMOKE FAIL: car")
		get_tree().quit(1)
		return
	_on_button("horn")
	_on_button("cam")
	if not player.cam_inside:
		push_error("SMOKE FAIL: in-car camera")
		get_tree().quit(1)
		return
	for i in 60:
		cars[0].drive(1.0, 0.6, 1.0 / 60.0)
		await get_tree().physics_frame
	var sp := cars[0].speed
	if player.car == cars[0] and not missions.active():   # C1: repair bay and the run-over fine
		var eco_err := _repair_test(cars[0])
		if eco_err == "":
			eco_err = _garage_test()   # C2
		if eco_err == "":
			eco_err = _tutor_test()   # C3
		if eco_err == "":
			eco_err = _tilt_test()   # D1
		if eco_err == "":
			eco_err = _quality_table_test()   # D2
		if eco_err == "":
			eco_err = _grade_test()   # E1
		if eco_err == "":
			eco_err = _ao_test()   # E3
		if eco_err == "":
			eco_err = _road_detail_test()   # E4
		if eco_err == "":
			eco_err = _tex_import_test()   # E5 (reverted: now checks the APK-size-safe lossy import)
		if eco_err != "":
			push_error("SMOKE FAIL: " + eco_err)
			get_tree().quit(1)
			return
	else:
		push_error("SMOKE FAIL: repair test needs Arash driving with no job (car=%s job=%s)" % [player.car, missions.active()])
		get_tree().quit(1)
		return
	_on_button("cam")
	_on_button("car")
	var steps_out := 0
	var through_out := 0
	while player.busy > 0.0 and steps_out < 600:
		await get_tree().physics_frame
		through_out += player.through_body(cars[0])
		steps_out += 1
	print("EXIT: %d frames to get out, on foot at %.1f m from the car, joints through the shell %d" % [steps_out, player.global_position.distance_to(cars[0].global_position), through_out])
	if player.car != null or steps_out < 30 or not player.body.visible or through_out > 0:
		push_error("SMOKE FAIL: getting out")
		get_tree().quit(1)
		return
	# Phase 10am: standing on the ground once out: the seated pose is gone (weights zero, thighs hang
	# below the hips) and the feet are within 5 cm of the ground, right away and a few frames later
	var fr0 := player.feet_report()
	for i in 6:
		await get_tree().physics_frame
	var fr1 := player.feet_report()
	print("EXIT FEET: %.2f s, at once root %.3f m toe %.3f m sit %.2f hip-knee %.2f; after 6 frames root %.3f m toe %.3f m sit %.2f air %.2f hip-knee %.2f floor %s" % [
		steps_out / float(Engine.physics_ticks_per_second), fr0["root_gap"], fr0["toe_gap"], fr0["sit_w"], fr0["hip_over_knee"],
		fr1["root_gap"], fr1["toe_gap"], fr1["sit_w"], fr1["air_w"], fr1["hip_over_knee"], fr1["on_floor"]])
	for fr: Dictionary in [fr0, fr1]:
		if fr["sit_w"] > 0.0 or fr["lean_w"] > 0.0 or fr["air_w"] > 0.01 or fr["hip_over_knee"] < 0.3 \
				or absf(fr["root_gap"]) > 0.05 or (fr == fr1 and absf(fr["toe_gap"]) > 0.05):
			push_error("SMOKE FAIL: getting out left Arash seated or off the ground %s" % [fr])
			get_tree().quit(1)
			return
	# B4: once out, the seated pose and any sit clip are off, the feet are on the ground and both doors are shut
	var doors_shut := true
	for dn in ["DoorL", "DoorR"]:
		var dh := cars[0].visual.get_node_or_null(dn) as Node3D
		if dh and absf(dh.rotation.y) > 0.02:
			doors_shut = false
	var anim: String = String(player.body.player.current_animation) if player.body.ok else ""
	var sit_off: bool = fr1["sit_w"] == 0.0 and fr1["lean_w"] == 0.0 and not ("sit" in anim.to_lower())
	print("SMOKE EXITCAR sit_off=%s anim=%s toe_gap=%.3f m doors_shut=%s busy=%.1f" % [sit_off, anim, fr1["toe_gap"], doors_shut, player.busy])
	if not sit_off or absf(fr1["toe_gap"]) >= 0.05 or not doors_shut or player.busy > 0.0:
		push_error("SMOKE FAIL: EXITCAR")
		get_tree().quit(1)
		return
	if steps_out > int(1.0 * Engine.physics_ticks_per_second):
		push_error("SMOKE FAIL: getting out took %d frames (about 0.6 s wanted)" % steps_out)
		get_tree().quit(1)
		return
	var side_err: String = await _passenger_door_test()
	if side_err != "":
		push_error("SMOKE FAIL: " + side_err)
		get_tree().quit(1)
		return
	var eng_err := _engine_test()
	if eng_err != "":
		push_error("SMOKE FAIL: " + eng_err)
		get_tree().quit(1)
		return
	var drive_err := _drive_test()
	if drive_err != "":
		push_error("SMOKE FAIL: " + drive_err)
		get_tree().quit(1)
		return
	var crash_err: String = await _crash_test()
	if crash_err == "":
		crash_err = await _queue_test()
	if crash_err != "":
		push_error("SMOKE FAIL: " + crash_err)
		get_tree().quit(1)
		return
	var roll_err := _rollover_test()
	if roll_err != "":
		push_error("SMOKE FAIL: " + roll_err)
		get_tree().quit(1)
		return
	var steer_err := _steer_test()
	if steer_err != "":
		push_error("SMOKE FAIL: " + steer_err)
		get_tree().quit(1)
		return
	var g3_err: String = await _gate3_test()
	if g3_err != "":
		push_error("SMOKE FAIL: " + g3_err)
		get_tree().quit(1)
		return
	var gb_err: String = await _gate_b_test()
	if gb_err != "":
		push_error("SMOKE FAIL: " + gb_err)
		get_tree().quit(1)
		return
	var jw_err: String = await _jawa_test()
	if jw_err != "":
		push_error("SMOKE FAIL: " + jw_err)
		get_tree().quit(1)
		return
	var people_ok := player.body.ok
	for n in npcs:
		people_ok = people_ok and n.body.ok
	if not people_ok or suspect.body.cap == null:
		push_error("SMOKE FAIL: rigged people did not load")
		get_tree().quit(1)
		return
	var nc_err := _new_cars_test()
	if nc_err == "":
		nc_err = _parked_lamps_test()
	if nc_err == "":
		nc_err = _street_swap_test()
	if nc_err == "":
		nc_err = await _extra_cars_test()
	if nc_err == "":
		nc_err = await _borrow_test()   # task 12
	if nc_err == "":
		nc_err = await _lights_test()   # task 11
	if nc_err != "":
		push_error("SMOKE FAIL: " + nc_err)
		get_tree().quit(1)
		return
	# Phase 10o: graphics levels (low -> no sun shadow, no MSAA; back to automatic = high)
	var dn_paused := day_night.paused
	day_night.hour = 12.0
	apply_quality(1)
	var low_ok := not _sun_ref.shadow_enabled and get_viewport().msaa_3d == Viewport.MSAA_DISABLED and get_viewport().mesh_lod_threshold == 4.0 and street_active <= STREET_CARS_LOW and is_equal_approx(streamer.range_scale, 0.7)
	print("SMOKE RANGE low scale %.2f, far pieces re-ranged %d, slowest tile walk %.2f ms" % [streamer.range_scale, streamer.scaled_nodes, streamer.range_walk_ms])
	if streamer.scaled_nodes == 0:
		low_ok = false
	apply_quality(2)
	var mid_ok := _sun_ref.shadow_enabled and _sun_ref.directional_shadow_max_distance == 50.0
	apply_quality(0)
	var high_ok := _sun_ref.shadow_enabled and _sun_ref.directional_shadow_max_distance == ShadowPolicy.SUN_SHADOW_M_HIGH and get_viewport().msaa_3d == Viewport.MSAA_2X
	print("SMOKE DENSITY rush=%.2f day=%.2f night=%.2f" % [density_at(8.0), density_at(13.0), density_at(3.0)])
	var a_rush := ambience_targets(8.0, 1.0)
	var a_quiet := ambience_targets(13.0, Streamer.QUIET)
	var a_night := ambience_targets(3.0, 1.0)
	print("SMOKE AMBIENCE street rush %.1f / quiet %.1f / night %.1f dB, bed rush %.1f / night %.1f dB, far horns so far %d" % [
		a_rush.x, a_quiet.x, a_night.x, a_rush.y, a_night.y, amb_horns])
	if not (a_rush.x > a_quiet.x and a_quiet.x > a_night.x - 4.0 and a_rush.y > a_night.y) or amb_bed == null or amb_bed.stream == null:
		print("SMOKE FAIL: ambience layers")
		get_tree().quit(1)
		return
	if streamer:   # Phase 10u: density by place
		var quiet := 0
		for k in 200:
			if streamer.busy_at(Vector3(_srng.randf_range(-1500, 1500), 0, _srng.randf_range(-1500, 1500))) < 1.0:
				quiet += 1
		print("SMOKE PLACE shop_cells=%d square=%.2f quiet_share=%d/200" % [streamer.shop_cells.size(), streamer.busy_at(Vector3(0, 0, 150)), quiet])
		if streamer.busy_at(Vector3(0, 0, 150)) < 1.0 or streamer.shop_cells.is_empty():
			print("SMOKE FAIL: place density")
			get_tree().quit(1)
			return
	var det := [detect_tier("Adreno (TM) 740"), detect_tier("Adreno (TM) 618"), detect_tier("Adreno (TM) 506"),
		detect_tier("Mali-G610 MC6"), detect_tier("Mali-G57 MC2"), detect_tier("Maleoon 910"), detect_tier("PowerVR Rogue GE8320")]
	print("SMOKE GPUTIER %s" % [det])
	var east := Music.stream("east") as AudioStreamPlaylist
	var east_ok := east != null and east.stream_count == Music.RADIO_TRACKS
	if east_ok:
		for i in Music.RADIO_TRACKS:
			east_ok = east_ok and east.get_list_stream(i) != null
	print("SMOKE RADIO east=%s" % east_ok)
	if not east_ok:
		push_error("SMOKE FAIL: radio east")
		get_tree().quit(1)
		return
	if det != [3, 2, 1, 2, 1, 2, 1]:
		push_error("SMOKE FAIL: gpu tier %s" % [det])
		get_tree().quit(1)
		return
	print("SMOKE QUALITY low=%s medium=%s auto_high=%s" % [low_ok, mid_ok, high_ok])
	day_night.paused = dn_paused
	if not (low_ok and mid_ok and high_ok):
		print("SMOKE FAIL: graphics levels")
		get_tree().quit(1)
		return
	# Phase 10be: top bar (avatar, level, coins, reputation) in the shared button mesh, map and pause buttons
	var tv := PackedVector2Array()
	var tc := PackedColorArray()
	ui._top_bar(tv, tc)
	Progress.changed = true
	ui._process_timed(0.0)
	var tb_ok: bool = tv.size() > 0 and tv.size() == tc.size() and ui.buttons.has("map") and ui.buttons.has("pause") and ui.level_lbl.text != ""
	print("SMOKE TOPBAR verts=%d level=%s coins=%s rep=%s ok=%s" % [tv.size(), ui.level_lbl.text, ui.wallet_lbl.text, ui.rep_lbl.text, tb_ok])
	if not tb_ok:
		print("SMOKE FAIL: top bar")
		get_tree().quit(1)
		return
	# B1: the five small HUD numbers are drawn by HudText (outlines then fills: 2 canvas draws) and the
	# Labels themselves are culled by the viewport's canvas_cull_mask. Headless draws nothing, so the draw
	# counts below are estimates from the structure (a Label with an outline = 2 texture switches).
	await _wait(3)
	var ht: HudText = ui.hud_text
	var culled := 0
	var shown := 0
	for l: Label in ht.labels:
		if l.visibility_layer == HudText.HIDDEN_LAYER:
			culled += 1
		if l.is_visible_in_tree() and l.text != "":
			shown += 1
	var masked := (get_viewport().canvas_cull_mask & HudText.HIDDEN_LAYER) == 0
	print("SMOKE HUDDRAW texts=%d drawn=%d culled_labels=%d mask_ok=%s est_text_draws_before=%d est_after=2" % [shown, ht.drawn, culled, masked, shown * 2])
	if culled != 5 or not masked or ht.drawn != shown or shown < 4:
		print("SMOKE FAIL: hud text")
		get_tree().quit(1)
		return
	# Phase 10an: compass and speedometer. West (heading +90 degrees) at 20 m/s must read W / 72 km/h,
	# and the whole of it is one mesh (one HUD draw call).
	var gg = ui.gauges
	gg.feed(PI * 0.5, 20.0, true, 0.5, true)   # 10bk: half energy, handbrake held (P)
	var g_ok: bool = roundi(gg.bearing) == 270 and roundi(gg.kmh) == 72 and gg.in_car and gg.parked and absf(gg.hp - 0.5) < 0.01
	var g_t0 := Time.get_ticks_usec()
	gg.build()
	var g_us := Time.get_ticks_usec() - g_t0
	var g_verts: int = gg._v.size()
	# F4: the gear box shows the manual gear for the speed, P with the handbrake, R in reverse
	var gears_ok: bool = gg.gear_for(0.0, false, false) == "1" and gg.gear_for(30.0, false, false) == "2" \
		and gg.gear_for(70.0, false, false) == "4" and gg.gear_for(150.0, false, false) == "5" \
		and gg.gear_for(50.0, false, true) == "P" and gg.gear_for(10.0, true, false) == "R"
	print("SMOKE GEARBOX ok=%s" % gears_ok)
	if not gears_ok:
		print("SMOKE FAIL: gear box")
		get_tree().quit(1)
		return
	print("SMOKE HUDGAUGES bearing=%d kmh=%d verts=%d build=%.2f ms ok=%s" % [roundi(gg.bearing), roundi(gg.kmh), g_verts, g_us / 1000.0, g_ok and g_verts > 0])
	# 10bf: the compass sits top centre, clear of the top bar, the minimap, the objective and the top-right buttons
	var vw: float = ui.root.get_viewport_rect().size.x
	var cr: Rect2 = gg.compass_rect()
	var right_btns := Rect2(vw - 248.0, 20.0, 228.0, 68.0)
	var obj_top: float = ui.objective.get_global_rect().position.y if ui.objective.size.y > 0.0 else 96.0
	var c_ok: bool = absf(cr.get_center().x - vw * 0.5) < 1.0 and not cr.intersects(ui.TOP_BAR) and not cr.intersects(right_btns) \
		and cr.end.y < obj_top and cr.position.x > ui.TOP_BAR.end.x + 8.0
	print("SMOKE COMPASS rect=%s vw=%d gauges_w=%d ok=%s" % [cr, vw, gg.size.x, c_ok])
	if not c_ok:
		print("SMOKE FAIL: compass placement")
		get_tree().quit(1)
		return
	if not (g_ok and g_verts > 0):
		print("SMOKE FAIL: hud gauges")
		get_tree().quit(1)
		return
	# Phase 10ap: Eram Park's Ferris wheel and lake (owner's pack images 05 and 14)
	var eram := get_node_or_null("Places/Place_eram_park")
	var fw: Node3D = eram.get_node_or_null("FerrisWheel") if eram else null
	var fw_tris := 0
	if fw:
		for part in ["Frame", "Wheel"]:
			fw_tris += (fw.get_node(part) as MeshInstance3D).mesh.get_faces().size() / 3
		fw_tris += (fw.get_node("Cabins") as MultiMeshInstance3D).multimesh.mesh.get_faces().size() / 3 * Places.FerrisWheel.CABINS
	var lake_ok: bool = eram != null and eram.get_node_or_null("Lake") != null and eram.get_node_or_null("EramFront/EramSign/EramName") != null   # 10au: and the name sign (F3: on its EramSign holder)
	print("SMOKE ERAM wheel=%s tris=%d lake=%s" % [fw != null, fw_tris, lake_ok])
	# Phase 10aq: Mehrabad's control tower (owner's pack image 05)
	var tower := get_node_or_null("Places/Place_mehrabad_airport/ControlTower") as Node3D
	var tw_tris := 0
	if tower:
		for c in tower.get_children():
			if c is MeshInstance3D:
				tw_tris += (c as MeshInstance3D).mesh.get_faces().size() / 3
	print("SMOKE ATC tower=%s at=%s tris=%d" % [tower != null, tower.global_position if tower else Vector3.ZERO, tw_tris])
	if tower == null or tw_tris > 5000:
		print("SMOKE FAIL: control tower")
		get_tree().quit(1)
		return
	# Phase 10ar: the Science and Research campus (owner's pack image 13)
	var campus := get_node_or_null("Places/Place_science_research")
	var cp_tris := 0
	if campus:
		for c in campus.get_children():
			if c is MeshInstance3D:
				cp_tris += (c as MeshInstance3D).mesh.get_faces().size() / 3
	var cp_name: bool = campus != null and campus.get_node_or_null("CampusName") != null
	print("SMOKE CAMPUS name=%s tris=%d" % [cp_name, cp_tris])
	# Phase 10as/10ax: the green overhead signs over Azadi Street (pack image 03) and the Lashgari
	# expressway (pack image 05); their posts must stand off the asphalt
	for gi in [["AzadiGantry", Places.GANTRY_HALF], ["MehrabadGantry", Places.MEHRABAD_HALF], ["NavvabGantry", Places.NAVVAB_HALF]]:
		var gantry := get_node_or_null("Places/" + String(gi[0])) as Node3D
		var posts_clear := gantry != null
		var near_segs := 0
		if gantry:
			for rn in streamer.road_names:
				if (rn[1] as Vector2).distance_to(Vector2(gantry.global_position.x, gantry.global_position.z)) < 120.0:
					near_segs += 1
			for sz in [-1.0, 1.0]:
				var q: Vector3 = gantry.global_transform * Vector3(0, 0, sz * float(gi[1]))   # 10bc: the Navvab one is turned
				for rn in streamer.road_names:   # on the asphalt itself (road_at adds a 4 m margin for the sidewalk)
					var a2: Vector2 = rn[1]
					var ab: Vector2 = rn[2] - a2
					var t2 := 0.0 if ab.length_squared() < 0.01 else clampf((Vector2(q.x, q.z) - a2).dot(ab) / ab.length_squared(), 0.0, 1.0)
					var dist := Vector2(q.x, q.z).distance_to(a2 + ab * t2)
					if dist < float(rn[3]) + 0.8:
						posts_clear = false
						print("GANTRY post on road %s at %s (%.1f m from its middle)" % [rn[0], q, dist])
		print("SMOKE GANTRY %s sign=%s posts_off_road=%s road_segments_near=%d" % [gi[0], gantry != null and gantry.get_node_or_null("SignEast") != null, posts_clear, near_segs])
		if gantry == null or not posts_clear or gantry.get_node_or_null("SignEast") == null:
			print("SMOKE FAIL: gantry " + String(gi[0]))
			get_tree().quit(1)
			return
	# Phase 10ay: Enghelab Square fountain and plane trees (pack image 02); no tree in the junction itself
	var sq := get_node_or_null("Places/Place_enghelab_sq") as Node3D
	var sq_trees := 0
	var trees_out := true
	if sq and sq.get_node_or_null("SquareCrowns"):
		sq_trees = (sq.get_node("SquareCrowns") as MultiMeshInstance3D).multimesh.instance_count
		for o: Vector3 in Places.square_trees:
			if absf(o.x) < Places.ENG_ROAD.x + 1.0 or absf(o.z) < Places.ENG_ROAD.y + 1.0:
				trees_out = false
				print("SQUARE tree in junction at ", o)
	var fountain_ok: bool = sq != null and sq.get_node_or_null("FountainWater") != null and sq.get_node_or_null("FountainSpray") != null
	print("SMOKE ENGHELAB fountain=%s trees=%d outside_junction=%s" % [fountain_ok, sq_trees, trees_out])
	if not fountain_ok or sq_trees == 0 or not trees_out:
		print("SMOKE FAIL: enghelab fountain/trees")
		get_tree().quit(1)
		return
	# Phase 10az: Ekbatan shop strip (pack image 04): on the sidewalk, off the asphalt
	var ek := get_node_or_null("Places/EkbatanShops") as Node3D
	var ek_clear := ek != null
	for i in Places.EKB_SPOTS.size():
		var xo := Places.ekb_spot(i)
		for lp in [Vector3(-1.2, 0, 0.6), Vector3(1.2, 0, 0.6)]:   # the street-side corners
			var w3: Vector3 = xo * lp
			var q4 := Vector2(w3.x, w3.z)
			for rn in streamer.road_names:
				var a4: Vector2 = rn[1]
				var ab4: Vector2 = rn[2] - a4
				var t4 := 0.0 if ab4.length_squared() < 0.01 else clampf((q4 - a4).dot(ab4) / ab4.length_squared(), 0.0, 1.0)
				if q4.distance_to(a4 + ab4 * t4) < float(rn[3]):
					ek_clear = false
					print("EKBATAN stand on road %s at %s" % [rn[0], q4])
	print("SMOKE EKBATAN spots=%d signs=%s off_road=%s first_at=%s" % [Places.EKB_SPOTS.size(), ek != null and ek.get_node_or_null("EkbatanSign3") != null, ek_clear, Places.ekb_spot(0).origin])
	if ek == null or not ek_clear or ek.get_node_or_null("EkbatanSign3") == null:
		print("SMOKE FAIL: ekbatan shops")
		get_tree().quit(1)
		return
	# Phase 10ba: Punak Shopping Center (pack image 10)
	var pk := get_node_or_null("Places/PunakMall") as Node3D
	var pk_ok: bool = pk != null and pk.get_child_count() == 2 and pk.get_child(0).get_node_or_null("MallName") != null and pk.get_child(1).get_node_or_null("TotemName") != null
	print("SMOKE PUNAK mall=%s at=%s" % [pk_ok, (pk.get_child(0) as Node3D).global_position if pk_ok else Vector3.ZERO])
	if not pk_ok:
		print("SMOKE FAIL: punak mall")
		get_tree().quit(1)
		return
	# Phase 10bb: Apadana playground and café (pack image 12): sidewalk pieces off the asphalt
	var ap := get_node_or_null("Places/Apadana") as Node3D
	var ap_clear := ap != null
	for i in Places.APA_SPOTS.size():
		for lp in [Vector3(-1.3, 0, 0.6), Vector3(1.3, 0, 0.6)]:
			var w5: Vector3 = Places.apa_spot(i) * lp
			var q5 := Vector2(w5.x, w5.z)
			for rn in streamer.road_names:
				var a5: Vector2 = rn[1]
				var ab5: Vector2 = rn[2] - a5
				var t5 := 0.0 if ab5.length_squared() < 0.01 else clampf((q5 - a5).dot(ab5) / ab5.length_squared(), 0.0, 1.0)
				if q5.distance_to(a5 + ab5 * t5) < float(rn[3]):
					ap_clear = false
					print("APADANA piece on road %s at %s" % [rn[0], q5])
	var ap_ok: bool = ap != null and ap.get_node_or_null("ApadanaSign2") != null and ap.get_node_or_null("ApadanaMesh") != null
	print("SMOKE APADANA ok=%s off_road=%s first_at=%s" % [ap_ok, ap_clear, Places.apa_spot(0).origin])
	if not ap_ok or not ap_clear:
		print("SMOKE FAIL: apadana")
		get_tree().quit(1)
		return
	# Phase 10at: Enghelab Street book stalls (owner's pack images 02, 17): on the sidewalk, off the asphalt
	var stalls := get_node_or_null("Places/BookStalls") as Node3D
	var stalls_clear := stalls != null
	for sx in Places.STALL_XS:
		for dz in [-0.9, 1.0]:   # back and front edges (the awning reaches z +0.85)
			var q2 := Vector2(sx, Places.STALL_Z + dz)
			for rn in streamer.road_names:
				var a3: Vector2 = rn[1]
				var ab3: Vector2 = rn[2] - a3
				var t3 := 0.0 if ab3.length_squared() < 0.01 else clampf((q2 - a3).dot(ab3) / ab3.length_squared(), 0.0, 1.0)
				if q2.distance_to(a3 + ab3 * t3) < float(rn[3]):
					stalls_clear = false
					print("STALL on road %s at %s" % [rn[0], q2])
	# Phase 10aw: Yaftabad furniture on the sidewalk (owner's pack image 11)
	var yf := get_node_or_null("Places/YaftabadFurniture") as Node3D
	var van_clear := true   # 10bd: the loading van's street-side corners stay off the asphalt
	for lp in [Vector3(-3.6, 0, 0.9), Vector3(2.2, 0, 0.9)]:
		var w6: Vector3 = Places.yaft_van() * lp
		var q6 := Vector2(w6.x, w6.z)
		for rn in streamer.road_names:
			var a6: Vector2 = rn[1]
			var ab6: Vector2 = rn[2] - a6
			var t6 := 0.0 if ab6.length_squared() < 0.01 else clampf((q6 - a6).dot(ab6) / ab6.length_squared(), 0.0, 1.0)
			if q6.distance_to(a6 + ab6 * t6) < float(rn[3]):
				van_clear = false
				print("YAFTABAD van on road %s at %s" % [rn[0], q6])
	var yf_more: bool = yf != null and yf.get_node_or_null("LoadingVan") != null and yf.get_node_or_null("ShopBoard4") != null
	print("SMOKE YAFTABAD displays=%d sign=%s boards_van=%s van_off_road=%s first_at=%s" % [Places.YAFT_SPOTS.size(), yf != null and yf.get_node_or_null("FurnitureSign0") != null, yf_more, van_clear, Places.yaft_spot(0).origin])
	if yf == null or not yf_more or not van_clear:
		print("SMOKE FAIL: yaftabad furniture")
		get_tree().quit(1)
		return
	# Phase 10av: the elevated metro by the Saeidi expressway (owner's pack image 16)
	var mv := get_node_or_null("Places/MetroViaduct") as Node3D
	var mv_tris := 0
	if mv:
		mv_tris = (mv.get_node("Deck") as MeshInstance3D).mesh.get_faces().size() / 3 + (mv.get_node("Train") as MeshInstance3D).mesh.get_faces().size() / 3
	var tangara := mv != null and (mv.get_node("Train") as MeshInstance3D).mesh.get_surface_count() > 1
	# 10cj step 7: the median barriers and the owner's Pars
	var pars_ok: bool = CarModels.spec("pars").get("file", "") == "car_pars" and ResourceLoader.exists("res://assets/models_sk/car_pars.glb")
	print("SMOKE STEP7 barriers=%d pars=%s" % [barrier_count, pars_ok])
	# F1: the railing now stands on the BRT avenue only (was four avenues, >= 100 panels); the count on
	# that avenue, zero elsewhere, a solid body and clear traffic lanes are checked in _railing_test
	if barrier_count < 80 or not pars_ok:
		print("SMOKE FAIL: step 7 barriers or pars")
		get_tree().quit(1)
		return
	var f3_err := _f3_rules_test()
	if f3_err != "":
		print("SMOKE FAIL: " + f3_err)
		get_tree().quit(1)
		return
	var eram_err := _eram_sign_trees_test()
	if eram_err != "":
		print("SMOKE FAIL: " + eram_err)
		get_tree().quit(1)
		return
	var rel_err := _release_cfg_test()
	if rel_err != "":
		print("SMOKE FAIL: " + rel_err)
		get_tree().quit(1)
		return
	var fs_err := _foreign_steer_test()
	if fs_err != "":
		print("SMOKE FAIL: " + fs_err)
		get_tree().quit(1)
		return
	var tb_err := _turbo_test()
	if tb_err != "":
		print("SMOKE FAIL: " + tb_err)
		get_tree().quit(1)
		return
	var tv_err := _traffic_view_test()   # H2
	if tv_err != "":
		print("SMOKE FAIL: " + tv_err)
		get_tree().quit(1)
		return
	var sh_err := _shadow_policy_test()   # H1
	if sh_err != "":
		print("SMOKE FAIL: " + sh_err)
		get_tree().quit(1)
		return
	var lamp_err := _roof_light_test()
	if lamp_err != "":
		print("SMOKE FAIL: " + lamp_err)
		get_tree().quit(1)
		return
	var rail_err := await _railing_test()
	if rail_err != "":
		print("SMOKE FAIL: " + rail_err)
		get_tree().quit(1)
		return
	print("SMOKE METRO viaduct=%s tris=%d train_at=%s tangara=%s" % [mv != null, mv_tris, (mv.get_node("Train") as Node3D).global_position if mv else Vector3.ZERO, tangara])
	# 10cj step 5: the owner's Tangara train (about 11k tris, drawn only within 450 m)
	if mv == null or mv_tris > 16000 or not tangara:
		print("SMOKE FAIL: metro viaduct")
		get_tree().quit(1)
		return
	print("SMOKE BOOKSTALLS stalls=%d signs=%s off_road=%s" % [Places.STALL_XS.size(), stalls != null and stalls.get_node_or_null("BookSign1") != null, stalls_clear])
	if stalls == null or not stalls_clear:
		print("SMOKE FAIL: book stalls")
		get_tree().quit(1)
		return
	if not cp_name or cp_tris > 8000:
		print("SMOKE FAIL: campus")
		get_tree().quit(1)
		return
	if fw == null or not lake_ok or fw_tris > 25000:
		print("SMOKE FAIL: eram wheel")
		get_tree().quit(1)
		return
	print("SMOKE OK: cars=%d traffic=%d npcs=%d speed=%.1f" % [cars.size(), traffic.size(), npcs.size(), sp])
	get_tree().quit(0)

## Task 12 smoke: the car button by a moving traffic car asks to borrow it: the car stops, Arash asks,
## the driver agrees, gets out and walks off (more than 2 m from the car), and Arash ends up driving it.
## F5: Cafe Bazaar release readiness: a separate "Android Release" preset (same package, Persian name
## «سایه‌های تهران», arm64), no keystore path or password in the repo (CI takes them from secrets), no file
## log in release, and the debug preset untouched.
## G1 (owner: the foreign cars steer far too little pulling away): yaw rate after 0.6 s of full lock
## at a held speed, model swapped on one car stepped by hand (as in _steer_test).
func _yaw_at(c: Car, m: String, v: float) -> float:
	var keep := c.global_transform
	var keep_m := c.model
	c.model = m
	c.steer = 0.0
	c.yaw_rate = 0.0
	for i in 36:
		c.speed = v
		c.drive(0.0, 1.0, 1.0 / 60.0)
		c.global_transform = keep
		c.damage_level = 0
	var y := absf(c.yaw_rate)
	c.model = keep_m
	c.speed = 0.0
	c.steer = 0.0
	c.yaw_rate = 0.0
	c.velocity = Vector3.ZERO
	return y

func _foreign_steer_test() -> String:
	var c: Car = cars[3]
	var keep_dmg: int = c.damage_level
	var keep_mode := c.mode
	c.mode = Car.Mode.PLAYER
	c.no_tip = true
	var pride5 := _yaw_at(c, "pride", 5.0)
	var pride2 := _yaw_at(c, "pride", 2.0)
	var pride24 := _yaw_at(c, "pride", 24.0)
	var worst5 := 99.0
	var worst2 := 99.0
	var max24 := 0.0
	for m in ["benz190", "porsche930", "p3008", "fairlady", "dodge", "vgt"]:
		worst5 = minf(worst5, _yaw_at(c, m, 5.0))
		worst2 = minf(worst2, _yaw_at(c, m, 2.0))
		max24 = maxf(max24, _yaw_at(c, m, 24.0))
	var p405 := _yaw_at(c, "405", 5.0)
	c.damage_level = keep_dmg
	c.mode = keep_mode
	c.no_tip = false
	print("SMOKE FOREIGNSTEER pride5=%.2f foreign5_min=%.2f pride2=%.2f foreign2_min=%.2f pride24=%.2f foreign24_max=%.2f p405_5=%.2f" % [pride5, worst5, pride2, worst2, pride24, max24, p405])
	if worst5 < pride5 * 1.3 or worst2 < pride2 * 1.4:
		return "foreign cars do not out-steer the Pride at low speed (%.2f vs %.2f)" % [worst5, pride5]
	if max24 > 1.5:
		return "foreign cars too twitchy at top speed (%.2f rad/s)" % max24
	if absf(p405 - pride5) > 0.05:
		return "Iranian cars' low-speed steering changed"
	return ""

## G2: turbo. Gas pressed twice within 0.35 s on a turbo model (player) boosts ~5x pull for 2 s with
## exhaust flames, then a 6 s cooldown; one press or a non-turbo car does nothing new.
func _tb_step(c: Car, thr: float, n: int, keep: Transform3D, hold_v := -1.0) -> float:
	var dv := 0.0
	for i in n:
		if hold_v >= 0.0:
			c.speed = hold_v
		c.drive(thr, 0.0, 1.0 / 60.0)
		if hold_v >= 0.0:
			dv = c.speed - hold_v
		c.global_transform = keep
		c.damage_level = 0
	return dv

func _turbo_test() -> String:
	var c: Car = cars[3]
	var keep := c.global_transform
	var keep_m := c.model
	var keep_dmg: int = c.damage_level
	var keep_mode := c.mode
	c.mode = Car.Mode.PLAYER
	c.no_tip = true
	c.damage_level = 0
	c.model = "porsche930"
	c.boost_t = 0.0
	c.boost_cool = 0.0
	var n0 := c.boost_count
	var base_dv := _tb_step(c, 1.0, 1, keep, 5.0)   # one press, held: the stock pull
	_tb_step(c, 1.0, 20, keep, 5.0)
	var single_ok := c.boost_count == n0 and c.boost_t == 0.0
	_tb_step(c, 0.0, 30, keep, 5.0)   # released 0.5 s: too long ago for a double tap
	_tb_step(c, 1.0, 4, keep, 5.0)
	_tb_step(c, 0.0, 8, keep, 5.0)    # 0.13 s gap
	var boost_dv := _tb_step(c, 1.0, 1, keep, 5.0)
	var boosted := c.boost_count == n0 + 1 and c.boost_t > 1.9
	var flames_on: bool = c._flames != null and c._flames.visible
	var ratio := boost_dv / maxf(base_dv, 0.0001)
	_tb_step(c, 1.0, 125, keep, 5.0)  # ~2.1 s: the boost is over
	var ended := c.boost_t == 0.0 and c.boost_cool > 5.5
	var flames_off: bool = not c._flames.visible
	_tb_step(c, 0.0, 6, keep, 5.0)
	_tb_step(c, 1.0, 3, keep, 5.0)
	_tb_step(c, 0.0, 6, keep, 5.0)
	_tb_step(c, 1.0, 3, keep, 5.0)    # double tap during the cooldown
	var cool_ok := c.boost_count == n0 + 1
	_tb_step(c, 0.0, 6 * 60, keep, 5.0)
	_tb_step(c, 1.0, 3, keep, 5.0)
	_tb_step(c, 0.0, 6, keep, 5.0)
	_tb_step(c, 1.0, 3, keep, 5.0)    # after the cooldown it works again
	var again := c.boost_count == n0 + 2
	c.boost_t = 0.0
	c.boost_cool = 0.0
	_tb_step(c, 0.0, 1, keep, 0.0)
	c.model = "pride"
	_tb_step(c, 1.0, 3, keep, 5.0)
	_tb_step(c, 0.0, 6, keep, 5.0)
	_tb_step(c, 1.0, 3, keep, 5.0)
	var pride_no := c.boost_count == n0 + 2 and c.boost_t == 0.0
	var tcars := 0
	for m in ["benz190", "porsche930", "p3008", "fairlady", "dodge", "vgt", "pride", "405", "samand", "pars", "dena", "tara"]:
		if bool(CarModels.spec(m).get("turbo", false)):
			tcars += 1
	c.model = keep_m
	c.speed = 0.0
	c.velocity = Vector3.ZERO
	c.global_transform = keep
	c.damage_level = keep_dmg
	c.mode = keep_mode
	c.no_tip = false
	print("SMOKE TURBO single_ok=%s boosted=%s ratio=%.2f flames_on=%s ended=%s flames_off=%s cooldown_ok=%s again=%s pride_no_boost=%s turbo_models=%d" % [single_ok, boosted, ratio, flames_on, ended, flames_off, cool_ok, again, pride_no, tcars])
	if not (single_ok and boosted and flames_on and ended and flames_off and cool_ok and again and pride_no) or ratio < 4.5 or ratio > 6.0 or tcars != 3:
		return "turbo boost"
	return ""

func _release_cfg_test() -> String:
	var cf := ConfigFile.new()
	if cf.load("res://export_presets.cfg") != OK:
		return "release: export_presets.cfg not readable"
	var rel := ""
	var dbg := ""
	for sec in cf.get_sections():
		if sec.ends_with(".options") or not sec.begins_with("preset."):
			continue
		if cf.get_value(sec, "name", "") == "Android Release":
			rel = sec
		elif cf.get_value(sec, "name", "") == "Android":
			dbg = sec
	if rel == "" or dbg == "":
		return "release: presets missing (release=%s debug=%s)" % [rel, dbg]
	var ro := rel + ".options"
	var name_ok: bool = cf.get_value(ro, "package/name", "") == "سایه‌های تهران" and cf.get_value(ro, "package/unique_name", "") == cf.get_value(dbg + ".options", "package/unique_name", "x")
	var secret_free := true
	for sec in cf.get_sections():
		for k in cf.get_section_keys(sec):
			if String(k).contains("keystore") and String(cf.get_value(sec, k, "")) != "":
				secret_free = false
	var log_off: bool = ProjectSettings.get_setting("debug/file_logging/enable_file_logging.release", true) == false
	var dbg_path: bool = cf.get_value(dbg, "export_path", "") == "build/sayeh-debug.apk"
	print("SMOKE RELEASECFG preset=%s persian_name=%s no_keystore_in_repo=%s release_log_off=%s debug_preset=%s" % [rel, name_ok, secret_free, log_off, dbg_path])
	if not (name_ok and secret_free and log_off and dbg_path):
		return "release config"
	return ""

## F3: the «پارک ارم» sign stands at the park's entrance by «بلوار پرویز دهداری», off its asphalt and
## facing it; and no kit plane trees on the expressways (the tile data still has them, the reader drops them).
func _eram_sign_trees_test() -> String:
	var sign := get_node_or_null("Places")
	var holder: Node3D = null
	if sign:
		holder = sign.find_child("EramSign", true, false) as Node3D
	var at := holder.global_position if holder else Vector3.ZERO
	var face := holder.global_transform.basis.z if holder else Vector3.ZERO
	var asphalt := 1e9
	var face_ok := false
	for rd: Array in _roads_near(at, 60.0):
		var pts: Array = rd[2]
		var hw: float = float(rd[1]) * 0.5
		for i in range(0, pts.size() - 3, 2):
			var a2 := Vector2(pts[i], pts[i + 1])
			var b2 := Vector2(pts[i + 2], pts[i + 3])
			var cp := Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), a2, b2)
			var dd := cp.distance_to(Vector2(at.x, at.z)) - hw
			if dd < asphalt:
				asphalt = dd
				var to := Vector2(cp.x - at.x, cp.y - at.z).normalized()
				face_ok = to.dot(Vector2(face.x, face.z)) > 0.5
	var named := holder != null and holder.get_node_or_null("EramName") != null
	var raw := StreetKit.read_tile("res://assets/map/t_-1_0.json")
	var no_ptree := not raw.has("ptree") and raw.has("rail")
	# F3: mipmaps on the ground and facade textures only, made at load (nothing added to the APK)
	var road_tex := (Streamer._road_mat as ShaderMaterial).get_shader_parameter("albedo_tex") as Texture2D
	var road_mips: bool = road_tex != null and road_tex.get_image() != null and road_tex.get_image().has_mipmaps()
	var fac_tex := City.facade_mat().get_shader_parameter("fac0") as Texture2D
	var fac_mips: bool = fac_tex != null and fac_tex.get_image() != null and fac_tex.get_image().has_mipmaps()
	print("SMOKE GROUNDMIPS made=%d imported_with_mips=%d asphalt=%s facade=%s" % [MeshKit.mipped_count, MeshKit.came_mipped, road_mips, fac_mips])
	if MeshKit.mipped_count + MeshKit.came_mipped < 5 or not road_mips or not fac_mips:   # H3: ETC2 ones come with mipmaps
		return "ground/facade mipmaps"
	print("SMOKE ERAMSIGN at=%s off_asphalt=%.1f m faces_road=%s name=%s kit_ptree_dropped=%s" % [at, asphalt, face_ok, named, no_ptree])
	if holder == null or not named or asphalt < 1.0 or asphalt > 15.0 or not face_ok or not no_ptree:
		return "eram sign / expressway trees"
	return ""

## Roads of the map tiles within r of p, as [class, width, flat points, name].
func _roads_near(p: Vector3, r: float) -> Array:
	var out: Array = []
	var tx := int(floor(p.x / 640.0))
	var tz := int(floor(p.z / 640.0))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var path := "res://assets/map/t_%d_%d.json" % [tx + dx, tz + dz]
			if not FileAccess.file_exists(path):
				continue
			var d = JSON.parse_string(FileAccess.get_file_as_string(path))
			if not (d is Dictionary):
				continue
			for rd: Array in d.get("roads", []):
				var pts: Array = rd[2]
				for i in range(0, pts.size() - 1, 2):
					if Vector2(pts[i], pts[i + 1]).distance_to(Vector2(p.x, p.z)) < r + 300.0:
						out.append(rd)
						break
	return out

## F3 (owner delegated): the «شلیک» button is off the HUD (only the photo camera may show), the courier
## level comes from saved XP (curve 100 * L^1.5, an old save derives it from its finished jobs) and
## arrest is recover in code, with the old names still working.
func _f3_rules_test() -> String:
	_update_prompts()
	var photo := phase == Phase.FREE and missions.wants_photo()
	var fire_vis: bool = ui.buttons["fire"].visible
	var shoot_ok: bool = not SHOOT_BUTTON and ui.fire_allowed == photo and (photo or not fire_vis)
	var curve_ok := Progress.xp_for_next(1) == 100 and Progress.xp_for_next(4) == 800 \
		and Progress.level_for_xp(0) == 1 and Progress.level_for_xp(99) == 1 and Progress.level_for_xp(100) == 2 \
		and Progress.level_for_xp(383) == 3 and Progress.level_for_xp(382) == 2
	var x0 := Progress.xp
	var d0 := Progress.to_dict()
	var old_ok := Progress.from_dict({"version": 1, "money": 50, "rep": 40, "done": {"a1": 1, "a2": 2, "b1": 1}, "flags": {}}) \
		and Progress.xp == 4 * Progress.OLD_XP_PER_JOB and Progress.level() == Progress.level_for_xp(240)
	Progress.xp = 517
	var rt := Progress.from_dict(JSON.parse_string(JSON.stringify(Progress.to_dict()))) and Progress.xp == 517
	var gain := Progress.job_xp(100, "race") == Progress.XP_BASE + 25 + Progress.XP_RACE and Progress.job_xp(60, "courier") == Progress.XP_BASE + 15
	Progress.from_dict(JSON.parse_string(JSON.stringify(d0)))
	var back := Progress.xp == x0
	var nn := Npc.new()
	var alias_ok: bool = Npc.ARRESTED == Npc.State.RECOVERED and nn.has_method("arrest") and nn.has_method("recover")
	nn.free()
	print("SMOKE F3RULES shoot_hidden=%s photo=%s curve=%s old_save_xp=%s round_trip=%s gain=%s restored=%s recover_alias=%s level_now=%d xp_now=%d" % [shoot_ok, photo, curve_ok, old_ok, rt, gain, back, alias_ok, Progress.level(), Progress.xp])
	if not (shoot_ok and curve_ok and old_ok and rt and gain and back and alias_ok):
		return "f3 rules (shoot button, xp level, recover alias)"
	return ""

## F2: no car shows a light on its roof (it read as a police beacon): every built car model's head, tail
## and brake lamps sit in the lower 60% of its body, and no car node is a beacon, siren or light bar.
func _roof_light_test() -> String:
	var worst := ""
	var worst_r := 0.0
	var n := 0
	for mdl in Car._lamp_meshes:
		var lm: Array = Car._lamp_meshes[mdl]
		if lm.size() < 7 or bool(lm[6]):
			continue   # a motorbike's lamp is on its handlebars, high on a low body
		var h: float = float(lm[5]) - float(lm[4])
		if h <= 0.1:
			continue
		for k in [0, 3]:
			var mesh := lm[k] as ArrayMesh
			if mesh == null or mesh.get_surface_count() == 0:
				continue
			var top := mesh.get_aabb().end.y
			var r := (top - float(lm[4])) / h
			n += 1
			if r > worst_r:
				worst_r = r
				worst = str(mdl)
	var named := 0
	var all: Array[Car] = []
	all.append_array(cars)
	all.append_array(traffic)
	for c in all:
		if c.visual == null:
			continue
		for nd in c.visual.find_children("*", "Node3D", true, false):
			var nm := String(nd.name).to_lower()
			if nm.contains("siren") or nm.contains("beacon") or nm.contains("lightbar") or nm.contains("police") or nm.contains("strobe"):
				named += 1
	print("SMOKE ROOFLIGHT lamp_meshes=%d highest=%.2f of body (%s) beacon_nodes=%d pride=%s" % [n, worst_r, worst, named, Car._lamp_meshes.has("pride")])
	if n == 0 or worst_r > Car.LAMP_MAX_UP + 0.12 or named > 0:
		return "roof light: lamp at %.2f of the body height on %s, %d beacon nodes" % [worst_r, worst, named]
	return ""

## F1: the green-and-yellow median railing only on qualifying avenues (Azadi Street BRT, wide roads),
## none elsewhere; it is solid (a car driven at it full throttle stops short), and no street-traffic lane
## (graph.json edges, Car.LANE_OFF to the right) passes within a car's half width of it.
func _railing_test() -> String:
	var bad := 0
	var good := 0
	var root := get_node_or_null("MedianBarriers")
	if root == null:
		return "railing: no MedianBarriers node"
	for o in railing_panels:
		var ok := false
		for deg in RAILING_AVENUES:
			var a := deg_to_rad(deg)
			var dir := Vector3(cos(a), 0, -sin(a))
			var side := Vector3(-dir.z, 0, dir.x)
			var rel := o - Geo.ring_point(a, Geo.ROAD_W - 2.0)
			if absf(rel.dot(side)) < Geo.AVENUE_W * 0.5 and rel.dot(dir) > 0.0 and rel.dot(dir) < Geo.AVENUE_LEN:
				ok = true
		if ok:
			good += 1
		else:
			bad += 1
	var body := root.get_node_or_null("RailingBody") as StaticBody3D
	var shapes := body.get_child_count() if body else 0
	# street-traffic lanes against every solid piece
	var g: Dictionary = JSON.parse_string(FileAccess.open("res://assets/map/graph.json", FileAccess.READ).get_as_text())
	var pts: Array = g["points"]
	var crossing := 0
	for e: Array in g["edges"]:
		for pair in [[int(e[0]), int(e[1])], [int(e[1]), int(e[0])]]:
			var a2 := Vector2(pts[pair[0]][0], pts[pair[0]][1])
			var b2 := Vector2(pts[pair[1]][0], pts[pair[1]][1])
			var dv := b2 - a2
			if dv.length() < 0.01:
				continue
			var r := Vector2(-dv.y, dv.x).normalized() * Car.LANE_OFF
			for k in 21:
				var q := a2 + dv * (k / 20.0) + r
				for sg: Array in railing_segs:
					var pa := Vector2((sg[0] as Vector3).x, (sg[0] as Vector3).z)
					var pb := Vector2((sg[1] as Vector3).x, (sg[1] as Vector3).z)
					var cp := Geometry2D.get_closest_point_to_segment(q, pa, pb)
					if cp.distance_to(q) < 0.85 + RAILING_THICK * 0.5 + 0.1:
						crossing += 1
	# a car at full throttle straight at the railing from 6 m
	var c := cars[3]
	var sg0: Array = railing_segs[0] if railing_segs.size() > 0 else [Vector3.ZERO, Vector3.ZERO]
	var mid: Vector3 = ((sg0[0] as Vector3) + (sg0[1] as Vector3)) * 0.5
	var along := ((sg0[1] as Vector3) - (sg0[0] as Vector3)).normalized()
	var across := Vector3(-along.z, 0, along.x)   # from the railing toward the eastbound lane
	c.global_transform = Transform3D(Basis.looking_at(-across, Vector3.UP), mid + across * 6.0 + Vector3(0, 0.1, 0))
	c.speed = 0.0
	c.knock = Vector3.ZERO
	c.knock_spin = 0.0
	c.steer = 0.0
	c.yaw_rate = 0.0
	c.velocity = Vector3.ZERO
	var others: Array[Car] = []
	others.append_array(traffic)
	others.append_array(street_cars)
	others.append_array(cars)
	others.erase(c)
	for t0 in others:
		c.add_collision_exception_with(t0)
	c.add_collision_exception_with(player)
	var max_v := 0.0
	for i in 150:
		c.drive(1.0, 0.0, 1.0 / 60.0)
		max_v = maxf(max_v, absf(c.speed))
		await get_tree().physics_frame
	for t0 in others:
		c.remove_collision_exception_with(t0)
	c.remove_collision_exception_with(player)
	var side_now := (c.global_position - mid).dot(across)
	print("SMOKE RAILING on_qualifying=%d elsewhere=%d shapes=%d lane_hits=%d car_side=%.2f m (max %.1f m/s)" % [good, bad, shapes, crossing, side_now, max_v])
	if bad != 0 or good < 80:
		return "railing: %d panels off the qualifying avenues (%d on)" % [bad, good]
	if shapes < 1 or shapes > 8:
		return "railing: %d collision shapes" % shapes
	if crossing != 0:
		return "railing: %d traffic lane points within a car of the railing" % crossing
	if side_now < RAILING_THICK * 0.5 + 0.8 or max_v < 3.0:
		return "railing: the car went through it (%.2f m on its side, max %.1f m/s)" % [side_now, max_v]
	return ""

func _borrow_test() -> String:
	if player.car:
		player.leave(true)
	var c: Car = null
	for t in traffic:
		if t.mode == Car.Mode.TRAFFIC and not t.is_bike and t.path.size() < 2 and not street_cars.has(t) and t.knock == Vector3.ZERO:
			c = t   # a ring car round the square (always on the road)
			break
	if c == null:
		return "borrow: no traffic car"
	c.speed = c.cruise
	player.global_position = c.global_transform * Vector3(-(c.half_w + 1.4), 0.3, -0.5)
	player.velocity = Vector3.ZERO
	_drivers_t = 0.0
	await get_tree().physics_frame
	await get_tree().process_frame
	var nc := _nearest_car()
	if _can_borrow(nc):
		c = nc   # a car in the next lane may be nearer: the button takes the nearest
	var had_driver := false
	for d: Dictionary in _drivers:
		had_driver = had_driver or d["car"] == c
	var v0 := c.speed
	_on_button("car")
	if _borrow.is_empty() or _borrow["car"] != c:
		return "borrow: the car button did not ask the traffic car (nearest %s)" % [_nearest_car()]
	var n := 0
	while not _borrow.is_empty() and n < 3000:
		await get_tree().physics_frame
		n += 1
		if player.car == c and player.busy <= 0.0:   # B5: Arash drives off, as a player would
			c.drive(0.5, 0.0, 1.0 / 60.0)
	while player.busy > 0.0 and n < 3200:
		await get_tree().physics_frame
		n += 1
	var said: Array = borrow_log.get("said", [])
	var in_car := player.car == c
	var out_d: float = borrow_log.get("driver_d", 0.0)
	print("SMOKE BORROW seated_driver=%s v0=%.1f stopped=%s said=%s driver_out=%.1f m in_car=%s left_traffic=%s traffic=%d frames=%d" % [
		had_driver, v0, borrow_log.get("stopped", false), said, out_d, in_car, not traffic.has(c) and cars.has(c), traffic.size(), n])
	var ok: bool = borrow_log.get("stopped", false) and said == ["ask", "yes"] and out_d > 2.0 and in_car and not traffic.has(c) and had_driver
	# B5: the driver's hands reached for the wheel while seated, he joined the walkers on the sidewalk,
	# his feet were kept on the ground while getting out, and the ring car that replaced him came in unseen
	var joined: bool = borrow_log.get("joined", false)
	var in_walkers := false
	for w: Dictionary in street_walkers.walkers:
		if (w["body"] as Person).reach_w == 0.0 and w["body"] == borrow_log.get("drv_body"):
			in_walkers = true
	# on Azadi Square there is no street-walker sidewalk line: there he walks on along the pavement and
	# fades only out of the camera's view or 45 m away
	var strolled: float = borrow_log.get("strolled", 0.0)
	var fade_seen: bool = borrow_log.get("fade_seen", false)
	print("SMOKE LENDER reach=%s joined=%s in_walkers=%s strolled=%.0f m fade_seen=%s sink_fixed=%.2f m ring_unseen=%s walkers=%d note=%s" % [borrow_log.get("reach", false), joined, in_walkers,
		strolled, fade_seen, float(borrow_log.get("sink_fixed", 0.0)), borrow_log.get("ring_unseen", "n/a"), street_walkers.walkers.size(), street_walkers.adopt_note])
	var gone_ok := (joined and in_walkers) or (not joined and not fade_seen and borrow_log.has("fade_seen"))
	ok = ok and borrow_log.get("reach", false) and gone_ok and street_walkers.walkers.size() == street_walkers.COUNT \
		and borrow_log.get("ring_unseen", true) != false
	if player.car:
		player.leave(true)
	if not ok:
		return "borrow: stopped=%s said=%s driver_out=%.1f in_car=%s driver_seated=%s" % [borrow_log.get("stopped", false), said, out_d, in_car, had_driver]
	return ""

## Task 11 smoke: the lit junctions (main / side), the lamps built round one, and two street cars sent
## along an approach on red: the first stops within 10 m before the stop line, the second queues behind
## it; on green the first drives on.
func _lights_test() -> String:
	var nj := TrafficLights.centers.size()
	if nj == 0 or lights == null:
		return "lights: no junction data"
	if player.car:
		player.leave(true)
	var astar: AStar3D = ui.map.astar
	# the lit approach nearest the player with 90 m of plain road behind it (not Enghelab's own)
	var pick: Array = []
	var best := INF
	for ji in nj:
		if TrafficLights.kinds[ji] == 2:
			continue
		var d := TrafficLights.centers[ji].distance_to(Vector2(player.global_position.x, player.global_position.z))
		if d > best:
			continue
		for r: Array in TrafficLights.rows[ji]:
			if int(r[7]) == 0:
				continue
			var back := PackedInt64Array([int(r[1]), int(r[0])])
			var run := astar.get_point_position(int(r[0])).distance_to(astar.get_point_position(int(r[1])))
			while run < 90.0 and back.size() < 40:
				var cur := back[back.size() - 1]
				var prev := back[back.size() - 2]
				var nb := astar.get_point_connections(cur)
				if nb.size() != 2:
					break
				var nx: int = nb[0] if nb[1] == prev else nb[1]
				run += astar.get_point_position(cur).distance_to(astar.get_point_position(nx))
				back.append(nx)
			if run < 90.0:
				continue
			var exit := -1
			for nb in astar.get_point_connections(int(r[1])):
				if nb != int(r[0]) and not TrafficLights.approaches.has(int(r[1]) * 65536 + nb):
					exit = nb
			if exit < 0:
				for nb in astar.get_point_connections(int(r[1])):
					if nb != int(r[0]):
						exit = nb
			if exit < 0:
				continue
			back.reverse()
			back.append(exit)
			pick = [ji, r, back]
			best = d
			break
	if pick.is_empty():
		return "lights: no approach with 90 m of road behind it"
	var ji: int = pick[0]
	var row: Array = pick[1]
	var ids: PackedInt64Array = pick[2]
	var phase := int(row[2])
	var cars2: Array[Car] = []
	for k in street_cars.size():
		var c: Car = street_cars[k]
		if k < street_active and c.mode == Car.Mode.TRAFFIC and c.knock == Vector3.ZERO and not c.is_bike and cars2.size() < 2:
			cars2.append(c)
	if cars2.size() < 2:
		return "lights: no two street cars"
	var keep_pos := player.global_position
	var jc := Vector3(TrafficLights.centers[ji].x, 0, TrafficLights.centers[ji].y)
	var pole := Vector3(float(row[4]), 0, float(row[5]))
	player.global_position = pole + (pole - jc).normalized() * 3.0 + Vector3(0, 0.3, 0)
	player.velocity = Vector3.ZERO
	streamer.stream_now(jc)
	lights.rebuild(jc)
	var lamps := lights.lamps_shown
	# red for this direction for the next 15.5 s
	TrafficLights.clock = fposmod(16.5 - TrafficLights.offsets[ji] + phase * TrafficLights.HALF, TrafficLights.CYCLE)
	var route := PackedVector3Array()
	var side := PackedFloat32Array()
	for k in ids.size():
		route.append(astar.get_point_position(ids[k]))
		if k > 0:
			side.append(ui.map.lane_shift(ids[k - 1], ids[k]))
	var start_s := [0.0, 16.0]
	for q in 2:
		var c := cars2[q]
		c.path = route
		c.path_side = side
		TrafficLights.plan(c, ids)
		c.path_i = 0
		c.path_s = 0.0
		# start (stop line - 60 m) for the first car, 16 m behind it for the second
		var want: float = c.light_stops[0] - 60.0 - start_s[q] if c.light_stops.size() > 0 else 0.0
		while c.path_i < route.size() - 2 and c.light_cum[c.path_i + 1] < want:
			c.path_i += 1
		c.path_s = maxf(want - c.light_cum[c.path_i], 0.0)
		c._side = -1.0
		c._prev_d = Vector3.ZERO
		c.rejoin = 1.0
		c.speed = c.cruise
		c._follow_path(0.0, false)
	if cars2[0].light_stops.is_empty():
		return "lights: no stop line on the test route"
	var a := cars2[0]
	var b := cars2[1]
	var n := 0
	while n < 900:
		await get_tree().physics_frame
		n += 1
		if n > 120 and a.speed < 0.2 and b.speed < 0.2:
			break
	var line := a.light_stops[0]
	var a_gap := line - (a.light_cum[a.path_i] + a.path_s + a.half_l)
	var q_gap := a.global_position.distance_to(b.global_position)
	var red_state := TrafficLights.state(ji, phase)
	var stopped := a.speed < 0.3 and a_gap >= -0.5 and a_gap <= 10.0
	var queued := b.speed < 0.3 and q_gap < 12.0
	var p_red := a.global_position
	var a_v := a.speed
	var b_v := b.speed
	TrafficLights.clock = fposmod(0.5 - TrafficLights.offsets[ji] + phase * TrafficLights.HALF, TrafficLights.CYCLE)
	for i in 240:
		await get_tree().physics_frame
	var moved := a.global_position.distance_to(p_red)
	var green_state := TrafficLights.state(ji, phase)
	print("SMOKE LIGHTS junctions=%d main=%d side=%d approaches=%d lamps_here=%d rebuild=%.2f ms junction=%d kind=%d red=%d: car stopped %.1f m before the line (v %.2f, %d frames), queue of 2 gap %.1f m (v %.2f); green=%d: moved %.1f m in 4 s" % [
		nj, TrafficLights.n_main, TrafficLights.n_side, TrafficLights.approaches.size(), lamps, lights.rebuild_us / 1000.0, ji, TrafficLights.kinds[ji],
		red_state, a_gap, a_v, n, q_gap, b_v, green_state, moved])
	for c in cars2:
		c.path = PackedVector3Array()   # back to the street traffic's own routes
	player.global_position = keep_pos
	if TrafficLights.n_main < 30 or TrafficLights.n_side < 10 or lamps < 3:
		return "lights: %d main, %d side junctions, %d lamps" % [TrafficLights.n_main, TrafficLights.n_side, lamps]
	if not stopped or not queued or moved < 5.0:
		return "lights: stopped=%s (%.1f m) queued=%s (%.1f m) moved on green %.1f m" % [stopped, a_gap, queued, q_gap, moved]
	return ""

## Phase 10h smoke: walking up to a car parked along a street swaps in a real Car the button finds.
func _street_swap_test() -> String:
	var live: Array = streamer.parked_slots.filter(func(sl): return is_instance_valid(sl["mi"]))
	if live.is_empty():
		print("SMOKE STREETSWAP no street-parked slot loaded, skipped")
		return ""
	var slot: Dictionary = live[0]
	var keep := player.global_position
	var o: Vector3 = (slot["xf"] as Transform3D).origin
	player.global_position = o + Vector3(3.0, 0.0, 0.0)
	_swap_t = 0.0
	_swap_street_parked(1.0)
	var c: Car = slot.get("car")
	var found := _nearest_car()
	var ok: bool = c != null and found == c and c.model == String(slot["mdl"])
	if c:
		_unswap(c)
	player.global_position = keep
	print("SMOKE STREETSWAP model=%s swapped=%s nearest=%s" % [slot["mdl"], c != null, ok])
	# Phase 10k: catalog building models placed in the loaded cells (0 while the catalog is empty)
	var bld_nodes := 0
	for n in streamer.find_children("Bld_*", "MultiMeshInstance3D", true, false):
		bld_nodes += (n as MultiMeshInstance3D).multimesh.instance_count
	print("SMOKE BUILDINGS catalog=%d instances=%d" % [Buildings.CATALOG.size(), bld_nodes])
	# Phase 10m: the pack's street pieces (joub_chenar, kiosks, phone booths) in the loaded cells
	var prop := {"joub_chenar": 0, "news_kiosk": 0, "phone_booth": 0}
	var prop_mmi := 0
	for part in ["near", "far"]:
		for n in get_tree().get_nodes_in_group("street_props_" + part):
			prop_mmi += 1
			if part == "near":
				prop[String(n.get_meta("prop"))] += (n as MultiMeshInstance3D).multimesh.instance_count
	print("SMOKE STREETPROPS joub=%d kiosk=%d booth=%d multimeshes=%d planned joub=%d kiosk=%d booth=%d" % [prop["joub_chenar"], prop["news_kiosk"], prop["phone_booth"], prop_mmi, streamer.joub_total, streamer.kiosk_total, streamer.booth_total])
	# 10bw: the owner's street kit (StreetKit, placed offline into assets/map/k_*.json): every kind's
	# merged one-surface mesh, the props planned in the loaded tiles and their MultiMeshes (no frames awaited)
	var kit_mm := 0
	var kit_inst := 0
	for n in get_tree().get_nodes_in_group("street_kit"):
		kit_mm += 1
		kit_inst += int(n.get_meta("kit_count", 0))
	var kit_meshes := 0
	for k in StreetKit.ORDER:
		var km := StreetKit.mesh(k)
		if km != null and km.get_surface_count() == 1:
			kit_meshes += 1
	var kt := StreetKit.read_tile("res://assets/map/t_0_-1.json")
	print("SMOKE STREETKIT meshes=%d/%d planned=%d %s cell_meshes=%d props_in_them=%d tile_0_-1=%s" % [kit_meshes,
		StreetKit.ORDER.size(), Streamer.kit_total, str(Streamer.kit_kinds), kit_mm, kit_inst,
		str(kt.keys())])
	print("SMOKE PARKMODELS placed=%d in_tree=%d parks=%s blocks=%d" % [ParkModels.placed, get_tree().get_nodes_in_group("park_models").size(), str(ParkModels.data().get("parks", {}).keys()), (ParkModels.data().get("blocks", []) as Array).size()])
	var tree_mm := get_tree().get_nodes_in_group("park_trees").size()
	var td := ParkModels.tree_data()
	var t_planned: int = (td.get("boulevards", []) as Array).size()
	for pid in td.get("parks", {}):
		t_planned += (td["parks"][pid] as Array).size()
	print("SMOKE TREES placed=%d planned=%d multimeshes=%d" % [ParkModels.trees_placed, t_planned, tree_mm])
	if ParkModels.trees_placed < 30 or tree_mm < 2:
		return "park trees placed %d multimeshes %d" % [ParkModels.trees_placed, tree_mm]
	print("SMOKE MARKET signs_loaded=%d rows_planned=%d" % [get_tree().get_nodes_in_group("market_signs").size(), int(Streamer.kit_kinds.get("mkt", 0))])
	if kit_meshes != StreetKit.ORDER.size() or kt.get("rail", []).is_empty() or Streamer.kit_total == 0 or kit_mm == 0:
		return "street kit: meshes %d, planned %d" % [kit_meshes, Streamer.kit_total]
	return "" if ok else "street parked car not swapped in"

## Phase 10h smoke: at night a parked car shows no lamps and its headlamp glass is the dark twin;
## the same car lights up once driven and goes dark again when left; a traffic car is lit.
func _parked_lamps_test() -> String:
	day_night.set_hour(23.0)
	var c: Car = cars[0]
	var t: Car = traffic[0] if traffic.size() > 0 else null
	var parked_on := c._night_nodes.any(func(n): return n.visible)
	c.mode = Car.Mode.PLAYER
	var driven_on := c._night_nodes.is_empty() or c._night_nodes.any(func(n): return n.visible)
	c.mode = Car.Mode.PARKED
	var left_on := c._night_nodes.any(func(n): return n.visible)
	var traffic_on := t == null or t._night_nodes.is_empty() or t._night_nodes.any(func(n): return n.visible)
	var dark_glass := 0
	for mi in c._glass:
		for s in mi.mesh.get_surface_count():
			if Car._lit.has(mi.get_active_material(s)):
				dark_glass += 1
	day_night.set_hour(DayNight.START_HOUR)
	# 10bt: the rain starts, follows the camera and stops (no frames awaited)
	day_night.rain = 1.0
	day_night._rain_follow()
	var rain_ok: bool = day_night._rain_fx != null and day_night._rain_fx.emitting
	day_night.rain = 0.0
	day_night._rain_follow()
	print("SMOKE RAIN ok=%s stopped=%s" % [rain_ok, not day_night._rain_fx.emitting if day_night._rain_fx else false])
	if not rain_ok:
		push_error("SMOKE FAIL: rain")
	# 10bx: wet streets in the rain and the owner's kit sign for the street names
	Streamer.set_wet(1.0)
	var wet_ok := is_equal_approx(float((Streamer._road_mat as ShaderMaterial).get_shader_parameter("wet")), 1.0)
	Streamer.set_wet(0.0)
	var dry_ok := is_equal_approx(float((Streamer._road_mat as ShaderMaterial).get_shader_parameter("wet")), 0.0)
	print("SMOKE KIT10BX wet=%s dry=%s kit_sign=%s" % [wet_ok, dry_ok, Streamer.kit_sign_on])
	if not (wet_ok and dry_ok and Streamer.kit_sign_on):
		push_error("SMOKE FAIL: wet streets or kit sign")
	print("SMOKE PARKEDLAMPS parked=%s driven=%s left=%s traffic=%s dark_glass=%d" % [parked_on, driven_on, left_on, traffic_on, dark_glass])
	if parked_on or not driven_on or left_on or not traffic_on:
		return "parked lamps: parked=%s driven=%s left=%s traffic=%s" % [parked_on, driven_on, left_on, traffic_on]
	return ""

## Phase 10f smoke: each new car's GLB is in the build, has its four wheel_* nodes, stands in the parked
## row, can be driven, and is in the traffic pool.
## Phase 10ch: a Pride at 100 km/h with the wheel hard over rolls over; a Classic 190 does not.
## Traffic never rolls over.
func _rollover_test() -> String:
	var got := {}
	for m in ["pride", "benz190", "traffic"]:
		var c := Car.new()
		add_child(c)
		c.setup("pride" if m == "traffic" else m, Color(0.8, 0.8, 0.8), false)
		c.world = self
		c.global_transform = Transform3D(Basis(), Vector3(9000, 0, 9000))
		if m != "traffic":
			c.mode = Car.Mode.PLAYER
		c.speed = 100.0 / 3.6
		var was := false
		for i in 90:
			c.drive(0.3, 1.0, 1.0 / 60.0)
			was = was or c.flipped
		got[m] = was
		var hd: Dictionary = CarModels.handling(c.model)
		print("SMOKE ROLLOVER %s flipped=%s speed_after=%.1f grip=%.1f flip=%.1f" % [m, was, c.speed, hd["grip"], hd["flip"]])
		c.queue_free()
	if not got["pride"] or got["benz190"] or got["traffic"]:
		return "rollover: pride=%s benz190=%s traffic=%s" % [got["pride"], got["benz190"], got["traffic"]]
	# Phase 10cj step 4b: how often the cheap Iranian cars tip over, over a sweep of speeds (60..140
	# km/h) and wheel inputs (0.3..1.0) held for 1.5 s. Before 4b this was ROLL_RATE_OLD of the tries.
	var tries := 0
	var flips := 0
	for m in ROLL_SWEEP_MODELS:
		for kmh in range(60, 150, 10):
			for st10 in range(3, 11):
				var c := Car.new()
				add_child(c)
				c.setup(m, Color(0.8, 0.8, 0.8), false)
				c.world = self
				c.global_transform = Transform3D(Basis(), Vector3(9000, 0, 9000))
				c.mode = Car.Mode.PLAYER
				c.speed = float(kmh) / 3.6
				var f := false
				for i in 90:
					c.drive(0.3, float(st10) / 10.0, 1.0 / 60.0)
					f = f or c.flipped
				tries += 1
				flips += 1 if f else 0
				c.queue_free()
	var rate := float(flips) / float(tries)
	print("SMOKE ROLLOVER sweep flips=%d tries=%d rate=%.3f old=%.3f ratio=%.2f" % [flips, tries, rate, ROLL_RATE_OLD, rate / ROLL_RATE_OLD])
	if rate / ROLL_RATE_OLD > 0.3 or flips == 0:
		return "rollover sweep: rate %.3f (old %.3f)" % [rate, ROLL_RATE_OLD]
	return ""

func _new_cars_test() -> String:
	var pool := CarModels.model_names()
	for m: String in CarModels.NEW_CARS:
		var file: String = CarModels.spec(m)["file"]
		var path := "res://assets/cars_v2/%s.glb" % file
		if not ResourceLoader.exists(path):
			return "new car %s: %s missing" % [m, path]
		var inst := (load(path) as PackedScene).instantiate()
		var wheels := inst.find_children("wheel_*", "", true, false).size()
		inst.free()
		var parked: Car = null
		for c in cars:
			if c.model == m:
				parked = c
		if parked == null:
			return "new car %s not in the parked row" % m
		var before := parked.global_position
		parked.mode = Car.Mode.PLAYER
		for i in 30:
			parked.drive(1.0, 0.0, 1.0 / 60.0)
		var moved := absf(parked.speed) > 0.5
		parked.speed = 0.0
		parked.mode = Car.Mode.PARKED
		parked.global_position = before
		print("SMOKE NEWCAR %s file=%s wheels=%d parked=yes drives=%s traffic_pool=%s" % [m, file, wheels, moved, pool.has(m)])
		if wheels != 4 or not moved or not pool.has(m):
			return "new car %s: wheels=%d drives=%s pool=%s" % [m, wheels, moved, pool.has(m)]
	return ""

## Phase 10cj step 3 smoke: Arash gets on the JAWA like on the 125, rides it, wears the helmet on his
## head while riding (its centre 0 to 35 cm above the head bone) and not after getting off.
func _jawa_test() -> String:
	var jw := jawa
	if jw == null:
		return "jawa not parked"
	var keep := player.global_position
	jw.global_position = jw.global_position   # parked by the row
	player.global_position = jw.global_transform * Vector3(-2.5, 0.1, 0.0)
	await _wait(2)
	player.enter(jw)
	for i in 600:
		if player.car == jw:
			break
		await get_tree().physics_frame
	if player.car != jw:
		return "did not get on the jawa"
	await _wait(3)
	var hv := player.body.helmet != null and player.body.helmet.visible
	var head_top := player.body.global_position.y
	var hc := Vector3.ZERO
	if player.body.helmet:
		var hb := AABB()
		var first := true
		for mi in player.body.helmet.find_children("*", "MeshInstance3D", true, false):
			var b := (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			hb = b if first else hb.merge(b)
			first = false
		hc = hb.get_center()
		var sk := player.body.skel
		var hbone := sk.find_bone("Head")
		head_top = (sk.global_transform * sk.get_bone_global_pose(hbone)).origin.y   # the head bone (neck end of the skull)
	var on_head := hv and hc.y - head_top > -0.05 and hc.y - head_top < 0.35 and Vector2(hc.x - jw.global_position.x, hc.z - jw.global_position.z).length() < 1.2
	var p0 := jw.global_position
	for i in 60:
		jw.drive(1.0, 0.0, 1.0 / 60.0)
	var rides := jw.speed > 1.0
	jw.speed = 0.0
	player.leave(true)
	var off := player.body.helmet == null or not player.body.helmet.visible
	jw.global_position = p0
	player.global_position = keep
	print("SMOKE JAWA rider=%s helmet=%s helmet_y=%.2f head_bone_y=%.2f rides=%s helmet_off=%s" % [player.body.visible, hv, hc.y, head_top, rides, off])
	if not (on_head and rides and off):
		return "jawa: helmet=%s on_head=%s rides=%s off=%s" % [hv, on_head, rides, off]
	return ""

func _extra_cars_test() -> String:
	var pride_top := float(CarModels.spec("pride")["top_kmh"])
	var spot := player.global_position + Vector3(0, 0, 0)
	for m: String in CarModels.extra_names():
		var sp: Dictionary = CarModels.spec(m)
		var path := "res://assets/%s/%s.glb" % [CarModels.EXTRA_DIRS[sp["dir"]], sp["file"]]
		if not ResourceLoader.exists(path):
			return "extra car %s: %s missing" % [m, path]
		var c := Car.new()
		add_child(c)
		c.setup(m, CarModels.PAINTS[1])
		c.global_position = spot + Vector3(0, 0, -400.0)
		var box: AABB = c.visual.get_meta("box") if c.visual.has_meta("box") else AABB()
		var L: float = sp["len"]
		var len_ok := absf(box.size.z - L) < L * 0.12 and box.size.x < box.size.z and box.size.y > 0.5
		var spin: Array = c.visual.get_meta("spin") if c.visual.has_meta("spin") else []
		var fronts := 0
		for w: Dictionary in spin:
			if w.get("front", false):
				fronts += 1
		var wheels_ok := spin.is_empty() or (spin.size() == 4 and fronts == 2)
		c.mode = Car.Mode.PLAYER
		c.no_tip = true
		for i in 30:
			c.drive(1.0, 0.0, 1.0 / 60.0)
		var drives := c.speed > 0.5
		var top := float(sp["top_kmh"])
		var top_ok: bool = not EXTRA_TOP.has(m) or is_equal_approx(top, float(EXTRA_TOP[m]))
		if not sp.get("heavy", false) and not sp.get("work", false) and m != "paykan" and top < pride_top:
			top_ok = false   # the Pride stays the slowest new car (10cj, owner: Pride 150, the old Paykan 120 under it)
		print("SMOKE EXTRACAR %s dir=%s len=%.2f/%.2f wid=%.2f h=%.2f wheels=%d front=%d drives=%s top=%d ok=%s" % [
			m, sp["dir"], box.size.z, L, box.size.x, box.size.y, spin.size(), fronts, drives, int(top), len_ok and wheels_ok and drives and top_ok])
		c.queue_free()
		if not (len_ok and wheels_ok and drives and top_ok):
			return "extra car %s: len %.2f/%.2f wid %.2f wheels %d front %d drives %s top %d" % [m, box.size.z, L, box.size.x, spin.size(), fronts, drives, int(top)]
	await get_tree().process_frame
	# traffic rules
	var sb_night := CarModels.traffic_chance("schoolbus", 3.0)
	var sb_morning := CarModels.traffic_chance("schoolbus", 7.5)
	var sb_noon := CarModels.traffic_chance("schoolbus", 13.0)
	var gb_early := CarModels.traffic_chance("garbage", 6.0)
	var gb_day := CarModels.traffic_chance("garbage", 14.0)
	var rare := maxf(CarModels.traffic_chance("dodge", 12.0), CarModels.traffic_chance("vgt", 12.0))
	var g := _main_graph()
	var bus: Car = null
	for c: Car in special_cars:
		if c.model == "citybus":
			bus = c
			break
	var on_main := false
	if bus != null and g != null:
		var got := false
		for t in 20:   # some carriageway ends are dead ends: try other starts as the game does later
			var id := _main_point_near(player.global_position, 0.0, 1.0e6)
			if id >= 0 and _give_main_route(bus, id):
				got = true
				break
		if got:
			on_main = true
			for k in range(1, bus.path.size()):
				var a := ui.map.astar.get_closest_point(bus.path[k - 1])
				var b := ui.map.astar.get_closest_point(bus.path[k])
				if ui.map.lane_shift(a, b) == 0.0 and not ui.map._lanes.has(a * 65536 + b):
					on_main = false
			bus.path = PackedVector3Array()
	var no_police := not CarModels.EXTRA.has("police") and not CarModels.MODELS.has("police")
	var tip_ok := true
	for c: Car in special_cars:
		tip_ok = tip_ok and c.mode == Car.Mode.TRAFFIC   # traffic never tips (Car tips in PLAYER mode only)
	var rules_ok := sb_night == 0.0 and sb_morning > 0.5 and sb_noon > 0.5 and gb_early > 3.0 * gb_day and rare < 0.05 \
		and on_main and no_police and tip_ok and special_cars.size() == CarModels.traffic_specials().size()
	print("SMOKE TRAFFICRULES specials=%d main_nodes=%d bus_on_main=%s school 3h=%.2f 7h30=%.2f 13h=%.2f garbage 6h=%.2f 14h=%.2f rare=%.3f no_police=%s ok=%s" % [
		special_cars.size(), g.get_point_count() if g else 0, on_main, sb_night, sb_morning, sb_noon, gb_early, gb_day, rare, no_police, rules_ok])
	if not rules_ok:
		return "traffic rules"
	return ""

## Phase 10aj smoke test: a walker stops at a shop front and walks on, two walkers talk and walk on,
## and a walker at a zebra crosses to the other kerb (waiting while a moving car is near).
func _test_walker_life() -> String:
	var sw := street_walkers
	var vis: Array = []
	for w in sw.walkers:
		if (w["body"] as Person).visible and (w["line"] as PackedVector3Array).size() >= 2 and int(w["st"]) == StreetWalkers.WALK:
			vis.append(w)
	if vis.size() < 3:
		return "walker life: fewer than 3 walkers placed"
	var w0: Dictionary = vis[0]
	sw.start_shop(w0)
	var shop_ok := int(w0["st"]) == StreetWalkers.SHOP
	for i in 40:
		sw._act(w0, 0.25, false)
	shop_ok = shop_ok and int(w0["st"]) == StreetWalkers.WALK
	var w1: Dictionary = vis[1]
	var w2: Dictionary = vis[2]
	sw.start_talk(w1, w2)
	var talk_ok := int(w1["st"]) == StreetWalkers.TALK and (w1["face"] as Vector3).dot(w2["face"]) < -0.9
	for i in 60:
		sw._act(w1, 0.25, false)
		sw._act(w2, 0.25, false)
	talk_ok = talk_ok and int(w1["st"]) == StreetWalkers.WALK and int(w2["st"]) == StreetWalkers.WALK
	sw._gather()
	var cross_ok := true
	var waited := false
	if not sw._zebras.is_empty():
		var z: PackedVector3Array = sw._zebras[0]
		var wc: Dictionary = vis[0]
		(wc["body"] as Person).global_position = z[0] + Vector3(3, 0, 0)
		cross_ok = sw._to_zebra(wc)
		# a moving car on the zebra: the walker waits
		var dcar: Car = cars[3]
		var keep := dcar.global_transform
		var keep_speed := dcar.speed
		dcar.global_position = (z[0] + z[1]) * 0.5
		dcar.speed = 8.0
		StreetWalkers.player_car = dcar
		for i in 40:
			sw._act(wc, 0.1, false)
		waited = int(wc["st"]) == StreetWalkers.WAIT
		dcar.speed = keep_speed
		dcar.global_transform = keep
		StreetWalkers.player_car = null
		var before := sw.crossed
		for i in 600:
			if int(wc["st"]) == StreetWalkers.WALK:
				break
			sw._act(wc, 0.1, false)
		cross_ok = cross_ok and waited and sw.crossed == before + 1
	print("WALKER LIFE: shop stop %s, talk %s, zebras %d, waited for car %s, crossed %s; pool %d walkers, %d street cars (fixed); counts %s; recycled behind: walkers %d, cars %d" % [
		shop_ok, talk_ok, sw._zebras.size(), waited, cross_ok, sw.walkers.size(), street_cars.size(), sw.state_counts(), sw.recycled_behind, recycled_behind])
	if not shop_ok:
		return "walker did not stop at a shop front and walk on"
	if not talk_ok:
		return "two walkers did not talk and walk on"
	if not cross_ok:
		return "walker did not wait and cross at the zebra"
	return ""

## H1: the sun's shadow reaches 60 m on high in one orthogonal split, small structures cast no shadow,
## ring trees cast only within 30 m of the camera, and cars' shadow-only meshes end near the shadow range.
func _shadow_policy_test() -> String:
	var q: Dictionary = QUALITY_LEVELS[3]
	var t0 := _tier
	_apply_tier(3)
	var dist := _sun_ref.directional_shadow_max_distance
	var one_split := _sun_ref.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL
	_apply_tier(t0)
	ShadowPolicy.flush()   # models placed since the last game frame
	var now := ShadowPolicy.count_casters(self)
	# small structures left casting (outside the kept models, cars and people): none after a flush
	var left: Array = ShadowPolicy.left_small(self)
	var left_small := left.size()
	for k in mini(left.size(), 4):
		print("SMOKE SHADOWS left: " + str((left[k] as Node).get_path()))
	# trees: from a point far from every cell none casts; at the start the near cells only
	var far_on := ShadowPolicy.update_trees(Vector3(5000, 0, 5000))
	var cam := get_viewport().get_camera_3d()
	var near_on := ShadowPolicy.update_trees(cam.global_position if cam else START_POS)
	var cells := ShadowPolicy.tree_cells()
	var car_caster_ok := false
	for c in cars:
		var bs := (c as Node).find_child("BodyShadow", true, false) as GeometryInstance3D
		if bs:
			car_caster_ok = bs.visibility_range_end > 0.0 and bs.visibility_range_end <= ShadowPolicy.SUN_SHADOW_M_HIGH + 10.0
			break
	print("SMOKE SHADOWS sun_m=%.0f one_split=%s casters_at_load=%d after_policy=%d casters_now_with_cars_people=%d trimmed=%d small_left=%d tree_cells=%d near_on=%d far_on=%d car_caster_ok=%s car_view=%.0f people_view=%.0f" % [
		dist, one_split, shadow_casters_before, shadow_casters_after, now, ShadowPolicy.trimmed, left_small, cells, near_on, far_on, car_caster_ok, CAR_VIEW_M, Person.VIEW_M])
	if not (is_equal_approx(dist, 60.0) and float(q["shadow_m"]) == 60.0 and one_split):
		return "H1 sun shadow distance/split"
	if ShadowPolicy.trimmed <= 0 or shadow_casters_after >= shadow_casters_before or left_small > 0 or far_on != 0 or near_on >= cells:
		return "H1 shadow casters"
	if not car_caster_ok:
		return "H1 car shadow mesh range"
	return ""


## H2: street traffic past NEAR_M steps every 6th frame when out of the camera's view; near cars and cars in
## view keep their tiers; the physics rate stays 60 (no 3D physics interpolation in Godot 4.3).
func _traffic_view_test() -> String:
	var f0 := Car.focus
	var w0 := Car.focus_fwd
	Car.focus = Vector3(100, 0, 100)
	Car.focus_fwd = Vector3(0, 0, -1)
	var ahead := Car.tier_every(Car.focus + Vector3(0, 0, -100))
	var behind := Car.tier_every(Car.focus + Vector3(0, 0, 100))
	var side := Car.tier_every(Car.focus + Vector3(100, 0, 5))
	var near_behind := Car.tier_every(Car.focus + Vector3(0, 0, 30))
	var mid_ahead := Car.tier_every(Car.focus + Vector3(0, 0, -200))
	var far := Car.tier_every(Car.focus + Vector3(0, 0, 400))
	Car.focus_fwd = Vector3.ZERO
	var unknown := Car.tier_every(Car.focus + Vector3(0, 0, 100))
	Car.focus = f0
	Car.focus_fwd = w0
	var ticks := Engine.physics_ticks_per_second
	print("SMOKE TRAFFICVIEW ahead=%d behind=%d side=%d near_behind=%d mid_ahead=%d far=%d no_heading=%d physics_ticks=%d (30 needs 3D interpolation: Godot 4.4+)" % [
		ahead, behind, side, near_behind, mid_ahead, far, unknown, ticks])
	if not (ahead == 2 and behind == Car.BEHIND_EVERY and side == Car.BEHIND_EVERY and near_behind == 1 and mid_ahead == 6 \
			and far == Car.FAR_EVERY and unknown == 2 and ticks == 60):
		return "H2 traffic view tiers"
	return ""
