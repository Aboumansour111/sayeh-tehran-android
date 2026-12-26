class_name MissionDef
extends Resource
## Phase 2: one mission as data (data/missions/*.tres). Missions.gd reads these; new jobs are new files.

## Unique id, also the key in the save file.
@export var id := ""
## Story line: "a" courier company, "b" legal street races, "c" the reporter's mystery, "free" repeatable jobs.
@export var line := "free"
## How it plays: "deliver" (drive to the goal), "ride" (pick someone up at start, drop at goal),
## "chase" (the old v9.3 suspect chase; kept for the tests, disabled in the new story),
## Phase 10aq: "follow" (keep up with a lead pickup from start to goal; it waits and keeps to the lights),
## "smooth" (a delicate load to the goal; hard braking, hard turns and hits wear its comfort down).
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
## Phase 10ak: a fragile load. The job fails once the car has lost more than this much health since
## the start (0: off). A hit at 10 m/s costs about 17, at 8 m/s about 9.
@export var max_damage := 0.0
## Phase 10ak: "multi" jobs: the drop points in order (names like start and goal).
@export var stops := PackedStringArray()
## Phase 10ak: a "deliver" job that pays bonus_per_s for every second left (hot food).
@export var time_bonus := false
## H5 variable courier jobs: thousand toman off the pay per point of car health lost (fragile; 0: off),
## thousand toman off per second since the start (hot food; 0: off), and a "multi" job whose drops the
## player takes in any order. The pay never falls under PAY_FLOOR of the reward.
@export var hit_penalty := 0.0
@export var decay_per_s := 0.0
@export var free_order := false

func to_dict() -> Dictionary:
	return {"id": id, "line": line, "kind": kind, "title": title, "intro": intro, "objective": objective,
		"start": start, "goal": goal, "goal_fa": goal_fa, "time": time, "reward": reward, "rep": rep,
		"checkpoint_m": checkpoint_m, "bonus_per_s": bonus_per_s, "cost": cost, "sets": sets, "rider_model": rider_model, "outro": outro, "requires": requires, "enabled": enabled, "repeatable": repeatable,
		"max_damage": max_damage, "stops": stops, "time_bonus": time_bonus,
		"hit_penalty": hit_penalty, "decay_per_s": decay_per_s, "free_order": free_order}
