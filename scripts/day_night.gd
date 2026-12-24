class_name DayNight
extends Node
## Phase 5: day and night. A game day lasts DAY_S real seconds (48 minutes since 10h). The owner's golden-hour sky
## panorama stays (its sun is fixed in the west), so daytime looks as before and the night is the same sky
## dimmed and cooled, with a weak blue moonlight. The sun's shadow pass is switched off at night, which
## also saves the phone a pass. Values move every UPDATE_S, not every frame; the hour is kept in the save.

const DAY_S := 2880.0   # Phase 10h (owner): one game hour = 2 real minutes, a day 48 minutes
const UPDATE_S := 0.25
const START_HOUR := 17.0

var hour := START_HOUR
var night := 0.0              # 0 day .. 1 night
var paused := false           # tests and shots
var shadows_allowed := true   # Phase 10o: the low graphics level turns the sun's shadow pass off
var _env: Environment
var _sky: PanoramaSkyMaterial
static var dome_mat: StandardMaterial3D   # 10bz: the sky dome of render safe "skybg" (phones)
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _acc := 0.0
var _day := {}
## Phase 10bt (owner's pack v7 images 26 to 29, rain): now and then a shower. Every game hour there is
## a one-in-six chance the weather turns (rain lasts about one to three game hours); the sky greys, the
## sun weakens and loses its shadows, and about 700 streaks fall around the camera (one CPU particle
## draw, follows the camera, no collisions).
var rain := 0.0            # 0 dry .. 1 full rain, eased toward rain_target
var rain_target := 0.0
var _wet := 0.0            # 10bx: street wetness, follows rain
var _rain_left := 0.0      # game hours of rain left
var _last_h := -1
var _rain_fx: CPUParticles3D
## Phase 7: the unshaded Alborz backdrop card (main sets it); it follows the night, it stayed sunlit before.
var backdrop: StandardMaterial3D
const BACKDROP_DAY := Color(0.97, 0.93, 0.90)
const BACKDROP_NIGHT := Color(0.11, 0.12, 0.19)

func _init(env: Environment, sky: PanoramaSkyMaterial, sun: DirectionalLight3D, fill: DirectionalLight3D) -> void:
	name = "DayNight"
	_env = env
	_sky = sky
	_sun = sun
	_fill = fill
	_day = {"sky": sky.energy_multiplier, "amb": env.ambient_light_energy, "sun": sun.light_energy,
		"sun_col": sun.light_color, "fill": fill.light_energy, "fog": env.fog_light_color, "bright": env.adjustment_brightness}
	var h = Progress.flags.get("hour", START_HOUR)
	hour = fposmod(float(h), 24.0)

## 0 in the day (6:30 to 17:30), 1 at night (20:00 to 5:00), smooth between.
static func night_at(h: float) -> float:
	if h >= 17.5 and h < 20.0:
		return smoothstep(17.5, 20.0, h)
	if h >= 5.0 and h < 6.5:
		return 1.0 - smoothstep(5.0, 6.5, h)
	return 1.0 if (h >= 20.0 or h < 5.0) else 0.0

const SUNSET_COL := Color(1.0, 0.62, 0.36)
const WINDOWS_AT_DUSK := 0.3   # share of the night's window and shop glow at the golden hour

## 0 by day, 1 in the golden hour (about 16:30 to 19:00), smooth between.
static func golden_at(h: float) -> float:
	return smoothstep(15.5, 17.0, h) * (1.0 - smoothstep(18.8, 19.8, h))

func set_hour(h: float) -> void:
	hour = fposmod(h, 24.0)
	_apply()

func _ready() -> void:
	_apply()

func _process_timed(delta: float) -> void:
	if paused:
		return
	_acc += delta
	if rain > 0.01:
		_rain_follow()   # 10bt: the shower keeps up with the camera every frame
	if _acc < UPDATE_S:
		return
	hour = fposmod(hour + _acc * 24.0 / DAY_S, 24.0)
	_weather(_acc)
	_acc = 0.0
	_apply()

func _apply() -> void:
	night = night_at(hour)
	Progress.flags["hour"] = snappedf(hour, 0.01)
	var n := night
	_sky.energy_multiplier = lerpf(_day["sky"], 0.09, n)
	_env.ambient_light_energy = lerpf(_day["amb"], 0.30, n)
	_env.fog_light_color = (_day["fog"] as Color).lerp(Color(0.09, 0.11, 0.18), n)
	_sun.light_energy = lerpf(_day["sun"], 0.16, n)
	# Phase 10ao (owner's pack images): the golden hour. From about 16:00 the sun sinks toward the
	# Alborz-side haze (14 degrees up at 16:00, 10 at 17:00, 4 at 19:00, so the shadows grow long) and
	# its light turns deeper orange; the lit windows and shop fronts come on a little before dark.
	var g := golden_at(hour)
	var sun_col := (_day["sun_col"] as Color).lerp(SUNSET_COL, g * 0.55)
	_sun.light_color = sun_col.lerp(Color(0.55, 0.66, 1.0), n)
	if hour >= 12.0 and hour < 20.0:
		_sun.rotation_degrees.x = -clampf(lerpf(14.0, 4.0, (hour - 16.0) / 3.0), 4.0, 14.0)
	else:
		_sun.rotation_degrees.x = -14.0
	_sun.shadow_enabled = shadows_allowed and n < 0.6 and rain < 0.5 and not BootTrace.render_is_off("shadow")
	if rain > 0.0:   # 10bt: a grey, dimmer sky in the rain
		_sky.energy_multiplier *= lerpf(1.0, 0.55, rain)
		_sun.light_energy *= lerpf(1.0, 0.35, rain)
		_env.fog_light_color = _env.fog_light_color.lerp(Color(0.55, 0.57, 0.60) * lerpf(1.0, 0.25, n), rain * 0.6)
	if dome_mat:   # 10bz: after the rain dimming, so the dome greys with the sky
		var e := minf(_sky.energy_multiplier, 1.0)
		dome_mat.albedo_color = Color(e, e, e)
	_fill.light_energy = lerpf(_day["fill"], 0.10, n)
	# the city's baked and unshaded surfaces do not follow the lights: the night is also a darker grade
	if _env.adjustment_enabled:
		_env.adjustment_brightness = lerpf(_day["bright"], 0.42, n)
	if backdrop:
		backdrop.albedo_color = BACKDROP_DAY.lerp(BACKDROP_NIGHT, n)
	CarModels.set_van_lamps(n)   # the vans' head and tail lamps
	Streamer.set_night(get_tree() if is_inside_tree() else null, n, maxf(n, WINDOWS_AT_DUSK * g))   # Phase 9g: lamp light pools

func _weather(dt: float) -> void:
	var h := int(hour)
	if h != _last_h:
		if _last_h >= 0:
			if _rain_left > 0.0:
				_rain_left -= 1.0
			elif randf() < 1.0 / 6.0:
				_rain_left = float(randi_range(1, 3))
		_last_h = h
	rain_target = 1.0 if _rain_left > 0.0 else 0.0
	rain = move_toward(rain, rain_target, dt / 20.0)
	# 10bx: the streets get wet with the rain and dry more slowly after it
	_wet = move_toward(_wet, rain, dt / (20.0 if rain > _wet else 90.0))
	Streamer.set_wet(_wet)
	_rain_follow()

func _rain_follow() -> void:
	if rain <= 0.01:
		if _rain_fx:
			_rain_fx.emitting = false
		return
	if _rain_fx == null:
		_rain_fx = CPUParticles3D.new()
		_rain_fx.name = "Rain"
		_rain_fx.amount = 400   # 10bw: 700 CPU drops cost ~3x as much per frame (headless probe); 400 is enough
		_rain_fx.lifetime = 0.9
		_rain_fx.preprocess = 0.9
		_rain_fx.local_coords = false
		_rain_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_rain_fx.emission_box_extents = Vector3(16, 1, 16)
		_rain_fx.direction = Vector3(0.08, -1, 0)
		_rain_fx.spread = 3.0
		_rain_fx.initial_velocity_min = 16.0
		_rain_fx.initial_velocity_max = 20.0
		_rain_fx.gravity = Vector3(0, -9.8, 0)
		var q := QuadMesh.new()
		q.size = Vector2(0.015, 0.55)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.80, 0.84, 0.90, 0.35)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		m.billboard_keep_scale = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		q.material = m
		_rain_fx.mesh = q
		_rain_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_rain_fx)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		_rain_fx.global_position = cam.global_position + Vector3(0, 9, 0)
	_rain_fx.emitting = rain > 0.3

## "۱۷:۳۰" style clock text for the map or the pause screen.
func clock_fa() -> String:
	var hh := int(hour)
	var mm := int((hour - hh) * 60.0)
	return Progress.fa_num(hh) + ":" + ("۰" if mm < 10 else "") + Progress.fa_num(mm)

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _process(delta: float) -> void:
	if not Profiler.on:
		_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_timed(delta)
	Profiler.add("day", Time.get_ticks_usec() - t0)
