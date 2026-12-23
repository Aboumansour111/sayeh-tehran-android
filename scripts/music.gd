class_name Music
extends Node
## v9.3 music: three loops made for the game (assets/music, built offline by tools/music/make_music.py):
## calm (title), drive (free driving) and chase (chase and tense missions). Two players on the "Music"
## bus crossfade in 2 s. In a car the player picks the station like a radio (calm, drive, chase, off;
## saved in settings); on foot the music stops and the street ambience carries on. A mission message
## ducks the music by 30% and brings it back.

## Phase 10ag: "east" is a playlist of four CC0 tracks with an eastern feel (assets/music/radio_1..4.ogg,
## opengameart.org, credited in the title credits), played in turn with a 2 s crossfade.
const STATIONS := ["calm", "drive", "chase", "east", ""]
const STATION_FA := {"calm": "آرام", "drive": "رانندگی", "chase": "تعقیب", "east": "شرقی", "": "خاموش"}
const RADIO_TRACKS := 4
const FADE := 2.0

var _a: AudioStreamPlayer
var _b: AudioStreamPlayer
var _cur := ""
var _duck := 0.0
var _duck_w := 1.0
static var _streams := {}

func _ready() -> void:
	Sfx.buses()
	_a = _player()
	_b = _player()

func _player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Music"
	p.volume_db = -80.0
	add_child(p)
	return p

static func stream(name: String) -> AudioStream:
	if name == "east" and not _streams.has(name):
		var pl := AudioStreamPlaylist.new()
		pl.stream_count = RADIO_TRACKS
		for i in RADIO_TRACKS:
			pl.set_list_stream(i, load("res://assets/music/radio_%d.ogg" % (i + 1)) as AudioStream)
		pl.loop = true
		pl.shuffle = false
		pl.fade_time = 2.0
		_streams[name] = pl
	if not _streams.has(name):
		var s: AudioStreamOggVorbis = (load("res://assets/music/%s.ogg" % name) as AudioStreamOggVorbis).duplicate()
		s.loop = true
		_streams[name] = s
	return _streams[name]

var current: String:
	get:
		return _cur

var _ga := 0.0   # fade-in gain of _a
var _gb := 0.0   # fade-out gain of _b
const LEVEL_DB := -6.0

## Crossfades to `name` ("" = silence) over 2 s.
func play(name: String) -> void:
	if name == _cur:
		return
	_cur = name
	var t := _a
	_a = _b
	_b = t   # the old one (_b) fades out from where it was, the new one (_a) fades in
	var g := _ga
	_ga = _gb
	_gb = g
	if name != "":
		if _a.stream != stream(name) or not _a.playing:
			_a.stream = stream(name)
			_ga = 0.0
			_a.play()

## Lowers the music by 30% for `seconds` (a mission message), then brings it back.
func duck(seconds: float) -> void:
	_duck = maxf(_duck, seconds)

func _process_timed(delta: float) -> void:
	_duck = maxf(_duck - delta, 0.0)
	_duck_w = move_toward(_duck_w, 0.7 if _duck > 0.0 else 1.0, delta * 1.5)
	var step := delta / FADE
	_ga = move_toward(_ga, 1.0 if _cur != "" else 0.0, step)
	_gb = move_toward(_gb, 0.0, step)
	_a.volume_db = linear_to_db(maxf(_ga * _duck_w, 0.0001)) + LEVEL_DB
	_b.volume_db = linear_to_db(maxf(_gb * _duck_w, 0.0001)) + LEVEL_DB
	if _a.playing and _ga <= 0.0:
		_a.stop()
	if _b.playing and _gb <= 0.0:
		_b.stop()

## Phase 10aa: script time of this part for the HUD's cpu-by-part line (Profiler.part_line).
func _process(delta: float) -> void:
	if not Profiler.on:
		_process_timed(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_timed(delta)
	Profiler.add("sound", Time.get_ticks_usec() - t0)
