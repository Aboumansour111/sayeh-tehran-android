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
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _acc := 0.0
var _day := {}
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

func set_hour(h: float) -> void:
	hour = fposmod(h, 24.0)
	_apply()

func _ready() -> void:
	_apply()

func _process_timed(delta: float) -> void:
	if paused:
		return
	_acc += delta
	if _acc < UPDATE_S:
		return
	hour = fposmod(hour + _acc * 24.0 / DAY_S, 24.0)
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
	_sun.light_color = (_day["sun_col"] as Color).lerp(Color(0.55, 0.66, 1.0), n)
	_sun.shadow_enabled = shadows_allowed and n < 0.6
	_fill.light_energy = lerpf(_day["fill"], 0.10, n)
	# the city's baked and unshaded surfaces do not follow the lights: the night is also a darker grade
	if _env.adjustment_enabled:
		_env.adjustment_brightness = lerpf(_day["bright"], 0.42, n)
	if backdrop:
		backdrop.albedo_color = BACKDROP_DAY.lerp(BACKDROP_NIGHT, n)
	CarModels.set_van_lamps(n)   # the vans' head and tail lamps
	Streamer.set_night(get_tree() if is_inside_tree() else null, n)   # Phase 9g: lamp light pools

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
