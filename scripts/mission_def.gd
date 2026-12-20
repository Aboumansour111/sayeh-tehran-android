class_name MissionDef
extends Resource
## Phase 2: one mission as data (data/missions/*.tres). Missions.gd reads these; new jobs are new files.

## Unique id, also the key in the save file.
@export var id := ""
## Story line: "a" courier company, "b" legal street races, "c" the reporter's mystery, "free" repeatable jobs.
@export var line := "free"
## How it plays: "deliver" (drive to the goal), "ride" (pick someone up at start, drop at goal),
## "chase" (the old v9.3 suspect chase; kept for the tests, disabled in the new story).
@export var kind := "deliver"
@export var title := ""
@export_multiline var intro := ""
## The objective line shown while the job runs (for "ride": after pick-up).
@export var objective := ""
## Point names from assets/map/index.json "missions" (or the ones Missions.setup adds).
@export var start := ""
@export var goal := ""
@export var goal_fa := ""
## Seconds on the clock.
@export var time := 180.0
## Reward in thousand toman, and the reputation change on success.
@export var reward := 50
@export var rep := 2
## race: metres between checkpoints along the route. race and rush: extra pay per second left.
@export var checkpoint_m := 160.0
@export var bonus_per_s := 0.5
## "visit": reach the goal any way. "photo": reach the goal on foot and take a picture with the
## reporter's camera (the old fire button).
## Paid when the job starts (e.g. the office); the job is not offered while the wallet is short.
@export var cost := 0
## A flag set in the save when the job is done (e.g. "office").
@export var sets := ""
## The rider's model for "ride" jobs.
@export var rider_model := "npc_business"
## Said after the reward line (story beat).
@export_multiline var outro := ""
## Ids that must be done first.
@export var requires := PackedStringArray()
## Shown on the map in this version.
@export var enabled := true
## Can be played again once done.
@export var repeatable := true

func to_dict() -> Dictionary:
	return {"id": id, "line": line, "kind": kind, "title": title, "intro": intro, "objective": objective,
		"start": start, "goal": goal, "goal_fa": goal_fa, "time": time, "reward": reward, "rep": rep,
		"checkpoint_m": checkpoint_m, "bonus_per_s": bonus_per_s, "cost": cost, "sets": sets, "rider_model": rider_model, "outro": outro, "requires": requires, "enabled": enabled, "repeatable": repeatable}
