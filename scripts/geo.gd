class_name Geo
extends RefCounted
## Layout of Azadi Square (1 unit = 1 m). North is -Z, east is +X.
## The square is an ellipse: park inside, a one-way ring road around it, then the sidewalk.

const PARK_RX := 100.0
const PARK_RZ := 76.0
const ROAD_W := 26.0
const WALK_W := 9.0
const AVENUE_W := 30.0
## v9.3 gate 3: the avenues end where the real streets (assets/map, tools/build_map.py) take over.
const AVENUE_LEN := 260.0
## Avenues leave the ring at these angles (degrees, 0 = east, 90 = north).
const AVENUES := [0.0, 90.0, 180.0, 270.0]
## Milad from tools/data/tehran-landmarks.geojson (game_x_1_5, game_z_1_5): the real place at scale 1:5.
const MILAD := Vector3(1123.3, 0, -1658.3)   # Phase 10j: map at 1:3 (was 674, -995 at 1:5)
## Chosen so the line of sight to Milad passes clear of Azadi Tower.
const START := Vector3(-72, 0.1, 6)
## Owner: the ring is one-way, every car the same way round (Geo.ring_tangent: right-hand traffic, park
## on the driver's left, counter-clockwise seen from above). Street cars and the GPS route obey it too.
const RING_ONE_WAY := true

## Distance from p to the sight line from START toward Milad (used to keep that view clear).
static func off_sightline(p: Vector3) -> float:
	var d := Vector3(MILAD.x - START.x, 0, MILAD.z - START.z).normalized()
	var v := Vector3(p.x - START.x, 0, p.z - START.z)
	var t := v.dot(d)
	if t < 0.0:
		return v.length()
	return (v - d * t).length()

## Point on an ellipse grown by `grow` metres beyond the park edge, angle in radians (0 = east, counter-clockwise seen from above).
static func ring_point(angle: float, grow: float) -> Vector3:
	return Vector3((PARK_RX + grow) * cos(angle), 0.0, -(PARK_RZ + grow) * sin(angle))

## Direction of travel for right-hand traffic around the square (park on the driver's left).
static func ring_tangent(angle: float, grow: float) -> Vector3:
	return Vector3(-(PARK_RX + grow) * sin(angle), 0.0, -(PARK_RZ + grow) * cos(angle)).normalized()

static func near_avenue(angle: float, half_width_m: float, radius_m: float) -> bool:
	var deg := fposmod(rad_to_deg(angle), 360.0)
	var half := rad_to_deg(atan2(half_width_m, radius_m))
	for a in AVENUES:
		var d := absf(fposmod(deg - a + 180.0, 360.0) - 180.0)
		if d < half:
			return true
	return false
