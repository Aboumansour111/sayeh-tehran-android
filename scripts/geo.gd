class_name Geo
extends RefCounted
## Layout of Azadi Square (1 unit = 1 m). North is -Z, east is +X.
## The square is an ellipse: park inside, a one-way ring road around it, then the sidewalk.

const PARK_RX := 100.0
const PARK_RZ := 76.0
const ROAD_W := 26.0
const WALK_W := 9.0
const AVENUE_W := 30.0
const AVENUE_LEN := 700.0
## Avenues leave the ring at these angles (degrees, 0 = east, 90 = north).
const AVENUES := [0.0, 90.0, 180.0, 270.0]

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
