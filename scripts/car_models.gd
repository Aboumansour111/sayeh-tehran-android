class_name CarModels
extends RefCounted
## Iranian cars as real glTF models (CC-BY, see CREDITS.md). Each model is
## normalised at load time: scaled to its real length, turned so the front
## faces -Z, centred on X/Z and set on the ground.

## 10bo (owner, 2026-12-24): top speeds in km/h per model (top_kmh); 10cj (owner): the Pride 120 -> 150. A model without it keeps
## MAX_SPEED times its speed factor. Accel scaled so the fast ones still get there.
const MODELS := {
	"pride": {"top_kmh": 150, "fa": "پراید", "speed": 0.85, "accel": 0.85, "len": 3.90, "wid": 1.60, "wheel_r": 0.27, "file": "pride", "front_pos_z": true, "paint": ["Pride_Body"],
		"door_nodes": {"L": ["Door_Left", "Glass_FL"], "R": ["Door_Right", "Glass_FR"]}, "pitch": 0.95},
	"405": {"top_kmh": 200, "fa": "پژو ۴۰۵", "speed": 1.08, "accel": 1.05, "len": 4.41, "wid": 1.70, "wheel_r": 0.30, "file": "p405", "front_pos_z": true, "paint": ["405_Body"], "pitch": 0.98},
	"pars": {"top_kmh": 200, "fa": "پژو ۴۰۵", "speed": 1.08, "accel": 1.05, "len": 4.48, "wid": 1.72, "wheel_r": 0.30, "file": "p405", "front_pos_z": true, "paint": ["405_Body"], "pitch": 0.98},
	"samand": {"top_kmh": 200, "fa": "سمند", "speed": 1.06, "accel": 1.05, "len": 4.50, "wid": 1.74, "wheel_r": 0.31, "file": "samand", "front_pos_z": false, "paint": ["wire_006134113"], "pitch": 1.0},
	"tara": {"top_kmh": 200, "fa": "تارا", "len": 4.45, "wid": 1.78, "wheel_r": 0.31, "file": "tara", "front_pos_z": true, "paint": ["paint1"], "pitch": 1.02, "door_side": 0.13,
		# No wheels in the model: body lifted by its ground clearance, borrowed wheels set in the
		# wheel arches measured from the mesh (axle z in metres from the body centre, front first).
		"clearance": 0.20, "axles": [-1.342, 1.231], "track": 0.71, "tyre_w": 0.20},
	"dena": {"top_kmh": 200, "fa": "دنا", "speed": 1.10, "accel": 1.1, "len": 4.50, "wid": 1.76, "wheel_r": 0.31, "file": "samand", "front_pos_z": false, "paint": ["wire_006134113"], "pitch": 1.0},
	# Phase 10f: five new cars (Sketchfab, CC BY 4.0, see CREDITS.md), built by sayeh-asset-tools
	# (tools/car2_glb.py: logos off, wheels split and named wheel_*, real length) into assets/cars_v2.
	# Street traffic, parked rows and rideable; speeds in the Iranian cars' range.
	"tondar": {"top_kmh": 190, "fa": "تندر ۹۰", "speed": 1.05, "accel": 1.0, "len": 4.40, "wid": 1.74, "wheel_r": 0.32, "file": "logan", "front_pos_z": true, "paint": [], "pitch": 1.0},
	"xantia": {"top_kmh": 200, "fa": "زانتیا", "speed": 1.06, "accel": 1.05, "len": 4.44, "wid": 1.76, "wheel_r": 0.23, "file": "xantia", "front_pos_z": true, "paint": ["mflanc_paint"], "pitch": 1.02},
	"zamyad": {"top_kmh": 90, "fa": "زامیاد", "speed": 0.90, "accel": 0.80, "len": 4.70, "wid": 1.70, "wheel_r": 0.35, "file": "zamyad", "front_pos_z": false, "paint": ["Mat_Zamyad_Blue"], "pitch": 0.9},
	"206": {"top_kmh": 180, "fa": "پژو ۲۰۶", "speed": 1.0, "accel": 1.0, "len": 3.83, "wid": 1.65, "wheel_r": 0.30, "file": "p206", "front_pos_z": true, "paint": [], "pitch": 1.0},
	"206sd": {"top_kmh": 180, "fa": "پژو ۲۰۶ صندوق‌دار", "speed": 1.02, "accel": 1.0, "len": 4.19, "wid": 1.65, "wheel_r": 0.30, "file": "p206sd", "front_pos_z": true, "paint": [], "pitch": 1.0},
}
## Phase 10f: files that live in assets/cars_v2 (assets/cars is kept as it is)
## Phase 10i: "samand" is the decimated copy in cars_v2 (65k -> 23k triangles, asset-tools decimate_glb.py);
## the original in assets/cars is kept as it is.
const V2_FILES := ["benz190", "porsche930", "logan", "xantia", "zamyad", "p206", "p206sd", "samand"]
const NEW_CARS := ["tondar", "xantia", "zamyad", "206", "206sd"]
## Phase 10al: the pickup the game uses for the courier's vans and the vans in traffic (owner: the white
## Nissan looked bad; the Zamyad pickup takes its place). The old van model stays in the files.
const VAN := "zamyad"
const VAN_PAINT := Color(0.16, 0.32, 0.62)
## v9.5 gate B: two-wheelers from assets/models_v2 (ModelsV2 materials); kept out of MODELS so traffic
## and the parked rows never pick one. spec() reads either table.
const BIKES := {
	"motorbike_125": {"top_kmh": 100, "fa": "موتور ۱۲۵", "len": 1.95, "wid": 0.70, "wheel_r": 0.30, "pitch": 1.15, "bike": true,
		"seat_y": 0.80, "seat_z": 0.12},
	# Phase 10 (task 4): the parked bicycles can be ridden. Pedal power: about 28 km/h top, slow to pick
	# up speed, no engine sound, no lamps. Same model pipeline as the 125 (models_v2 bicycle_LOD0/1).
	# Phase 10cj step 3: the owner's JAWA café racer (assets/models_sk/bike_jawa.glb, CC-BY), ridden like the
	# 125. One Sketchfab file (344 nodes, wheels in the frame): merged by material into one mesh at load,
	# front -X in the file. No handlebar node, so the hands rest on the bars by the pose alone.
	"bike_jawa": {"top_kmh": 130, "fa": "موتور جاوا", "len": 2.0, "wid": 0.75, "wheel_r": 0.32, "pitch": 1.05, "bike": true,
		"seat_y": 0.78, "seat_z": 0.28, "dir": "sk", "file": "bike_jawa", "yaw": -90.0, "speed": 0.9, "accel": 1.0},
	"bicycle": {"top_kmh": 30, "fa": "دوچرخه", "len": 1.75, "wid": 0.60, "wheel_r": 0.35, "pitch": 1.0, "bike": true, "pedal": true,
		"seat_y": 0.92, "seat_z": 0.18, "speed": 0.32, "accel": 0.45},
}
## Phase 5: the owner's pickup van (assets/models_v4, CC0): street traffic and parked by the courier
## office and the depot. Origin on the rear axle, front -Z; wheel_* roll about their local X.
const VANS := {
	"van_pickup": {"top_kmh": 90, "fa": "وانت", "len": 4.82, "wid": 1.66, "wheel_r": 0.32, "pitch": 0.9, "z_min": -3.56, "z_max": 1.25},
}
const VAN_DIR := "res://assets/models_v4/"
const VAN_LOD0_END := 120.0
const VAN_LOD1_END := 250.0
## The vans' lamp material, shared: DayNight turns its glow up at night (one material for every van).
static var van_lamp: StandardMaterial3D
## Safe mode: the previous start died on a van step, so this one builds no vans.
static var no_vans := false
const BIKE_LOD0_END := 35.0
const BIKE_LOD1_END := 250.0

## Phase 10ch (owner: handling too unnatural; cheap cars should roll over on a hard turn at speed,
## dear cars handle best). Per model: grip = the most sideways pull in m/s2 the tyres hold above town
## speed (more = turns tighter at speed); roll = body roll per m/s2 of sideways pull (rad); lift = the
## pull at which the inside wheels come up; flip = the pull that tips the car over; flip_kmh = it can
## only tip over above this speed (0 = never). Grip above flip means the car tips before it slides.
const HANDLING := {
	"pride":      {"grip": 8.2, "roll": 0.0105, "lift": 5.0, "flip": 7.0, "flip_kmh": 60},
	"zamyad":     {"grip": 7.8, "roll": 0.0120, "lift": 4.5, "flip": 6.5, "flip_kmh": 55},
	"van_pickup": {"grip": 7.8, "roll": 0.0120, "lift": 4.5, "flip": 6.5, "flip_kmh": 55},
	"tondar":     {"grip": 8.6, "roll": 0.0090, "lift": 5.6, "flip": 7.8, "flip_kmh": 70},
	"206":        {"grip": 8.8, "roll": 0.0085, "lift": 5.8, "flip": 8.0, "flip_kmh": 75},
	"206sd":      {"grip": 8.8, "roll": 0.0085, "lift": 5.8, "flip": 8.0, "flip_kmh": 75},
	"405":        {"grip": 9.0, "roll": 0.0080, "lift": 6.2, "flip": 8.4, "flip_kmh": 85},
	"pars":       {"grip": 9.0, "roll": 0.0080, "lift": 6.2, "flip": 8.4, "flip_kmh": 85},
	"samand":     {"grip": 9.0, "roll": 0.0080, "lift": 6.2, "flip": 8.4, "flip_kmh": 85},
	"dena":       {"grip": 9.2, "roll": 0.0075, "lift": 6.4, "flip": 8.6, "flip_kmh": 90},
	"tara":       {"grip": 9.3, "roll": 0.0072, "lift": 6.5, "flip": 8.8, "flip_kmh": 90},
	"xantia":     {"grip": 9.3, "roll": 0.0070, "lift": 6.5, "flip": 8.8, "flip_kmh": 90},
	"benz190":    {"grip": 11.5, "roll": 0.0045, "lift": 9.5, "flip": 99.0, "flip_kmh": 0},
	"porsche930": {"grip": 12.5, "roll": 0.0040, "lift": 10.5, "flip": 99.0, "flip_kmh": 0},
	# Phase 10cj step 2: the new models. Tall heavy vehicles tip early; the fast cars hold the road best.
	"paykan":        {"grip": 8.0, "roll": 0.0110, "lift": 4.8, "flip": 6.8, "flip_kmh": 55},
	"paykan_pickup": {"grip": 7.8, "roll": 0.0120, "lift": 4.5, "flip": 6.5, "flip_kmh": 55},
	"citybus":       {"grip": 6.0, "roll": 0.0140, "lift": 3.6, "flip": 5.0, "flip_kmh": 40},
	"citybus_muse":  {"grip": 6.0, "roll": 0.0140, "lift": 3.6, "flip": 5.0, "flip_kmh": 40},
	"schoolbus":     {"grip": 6.0, "roll": 0.0140, "lift": 3.6, "flip": 5.0, "flip_kmh": 40},
	"garbage":       {"grip": 5.8, "roll": 0.0150, "lift": 3.4, "flip": 4.8, "flip_kmh": 40},
	"firetruck":     {"grip": 6.2, "roll": 0.0135, "lift": 3.8, "flip": 5.2, "flip_kmh": 45},
	"towtruck":      {"grip": 6.5, "roll": 0.0130, "lift": 4.0, "flip": 5.6, "flip_kmh": 45},
	"ambulance":     {"grip": 7.0, "roll": 0.0125, "lift": 4.2, "flip": 6.0, "flip_kmh": 50},
	"rdserv":        {"grip": 7.2, "roll": 0.0120, "lift": 4.4, "flip": 6.2, "flip_kmh": 50},
	"postvan":       {"grip": 7.2, "roll": 0.0120, "lift": 4.4, "flip": 6.2, "flip_kmh": 50},
	"taxi_sk":       {"grip": 9.0, "roll": 0.0080, "lift": 6.2, "flip": 8.4, "flip_kmh": 85},
	"p3008":         {"grip": 10.0, "roll": 0.0065, "lift": 7.0, "flip": 9.4, "flip_kmh": 110},
	"fairlady":      {"grip": 11.0, "roll": 0.0050, "lift": 9.0, "flip": 99.0, "flip_kmh": 0},
	"dodge":         {"grip": 12.0, "roll": 0.0042, "lift": 10.0, "flip": 99.0, "flip_kmh": 0},
	"vgt":           {"grip": 13.5, "roll": 0.0030, "lift": 12.0, "flip": 99.0, "flip_kmh": 0},
}
const HANDLING_DEFAULT := {"grip": 9.0, "roll": 0.0080, "lift": 6.2, "flip": 8.4, "flip_kmh": 85}
static func handling(model: String) -> Dictionary:
	return HANDLING.get(model, HANDLING_DEFAULT)

static func spec(model: String) -> Dictionary:
	if VANS.has(model):
		return VANS[model]
	if EXTRA.has(model):
		return EXTRA[model]
	return BIKES[model] if BIKES.has(model) else (PREMIUM[model] if PREMIUM.has(model) else MODELS[model])

## Lamp glow 0 (day) .. 1 (night).
static func set_van_lamps(night: float) -> void:
	if van_lamp:
		van_lamp.emission_energy_multiplier = 2.2 * night

## The van: LOD0 to VAN_LOD0_END, LOD1 to VAN_LOD1_END, both in a "Model" pivot that centres the body
## on the car's origin; ModelsV2's shared materials (tex/van_*_base.png), the lamps on van_lamp.
static func _build_van(model: String) -> Node3D:
	var m: Dictionary = VANS[model]
	var root := Node3D.new()
	var pivot := Node3D.new()
	pivot.name = "Model"
	pivot.position.z = -(float(m["z_min"]) + float(m["z_max"])) * 0.5
	root.add_child(pivot)
	var spin: Array = []
	for lod in 2:
		var inst: Node3D = load("%s%s_LOD%d.glb" % [VAN_DIR, model, lod]).instantiate()
		inst.name = "LOD%d" % lod
		pivot.add_child(inst)
		ModelsV2.apply_materials(inst, model)
		var lamps := inst.get_node_or_null("van_lights") as MeshInstance3D
		if lamps:
			if van_lamp == null:
				van_lamp = (lamps.get_surface_override_material(0) as StandardMaterial3D).duplicate()
				van_lamp.emission_enabled = true
				van_lamp.emission = Color(1.0, 0.92, 0.75)
				van_lamp.emission_energy_multiplier = 0.0
			lamps.set_surface_override_material(0, van_lamp)
		ModelsV2._ranges(inst, 0.0 if lod == 0 else VAN_LOD0_END, VAN_LOD0_END if lod == 0 else VAN_LOD1_END, lod == 0)
		for w in ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]:
			var n := inst.get_node_or_null(w) as Node3D
			if n:
				spin.append({"node": n, "base": n.transform, "centre": Vector3.ZERO, "axis": Vector3.RIGHT,
					"front": w.begins_with("wheel_f"), "up": Vector3.UP})
	root.set_meta("spin", spin)
	root.set_meta("box", AABB(Vector3(-m["wid"] * 0.5, 0, -m["len"] * 0.5), Vector3(m["wid"], 1.8, m["len"])))
	return root

## Motorbike: LOD0 near, LOD1 far, both in a "Lean" pivot at the ground (the body leans in turns);
## wheel_front and wheel_rear roll about their own axle (local Y of the GLB node), handlebar turns about
## its own (raked) local Y with the steering. Both LODs share ModelsV2's materials and textures.
static func _build_bike(model: String) -> Node3D:
	if (BIKES[model] as Dictionary).has("file"):
		return _build_sk_bike(model)
	var root := Node3D.new()
	var lean := Node3D.new()
	lean.name = "Lean"
	root.add_child(lean)
	var spin: Array = []
	var bars: Array = []
	var stands: Array = []
	for lod in 2:
		var inst: Node3D = load("%s%s_LOD%d.glb" % [ModelsV2.DIR, model, lod]).instantiate()
		inst.name = "LOD%d" % lod
		lean.add_child(inst)
		ModelsV2.apply_materials(inst, model)
		ModelsV2._ranges(inst, 0.0 if lod == 0 else BIKE_LOD0_END, BIKE_LOD0_END if lod == 0 else BIKE_LOD1_END, lod == 0)
		for w in ["wheel_front", "wheel_rear"]:
			var n := inst.get_node_or_null(w) as Node3D
			if n:
				spin.append({"node": n, "base": n.transform, "centre": Vector3.ZERO, "axis": Vector3.UP,
					"front": w == "wheel_front", "up": Vector3.UP})
		var h := inst.get_node_or_null("handlebar") as Node3D
		if h:
			bars.append({"node": h, "base": h.transform})
		var stand := _split_stand(inst)
		if stand:
			stands.append(stand)
	root.set_meta("spin", spin)
	root.set_meta("bars", bars)
	root.set_meta("stands", stands)   # Phase 10d: the kickstand, down only while parked (Car._update_stand)
	var m: Dictionary = BIKES[model]
	root.set_meta("box", AABB(Vector3(-m["wid"] * 0.5, 0, -m["len"] * 0.5), Vector3(m["wid"], 1.2, m["len"])))
	return root

## Phase 10cj step 3: a one-file bike from models_sk (the JAWA): turned front to -Z, scaled to its real
## length, wheels on the ground, all its meshes merged by material once per model (shared by every copy)
## under a "Lean" pivot like the 125. Nothing spins: the wheels are part of the frame mesh.
static var _sk_bikes := {}
static func _build_sk_bike(model: String) -> Node3D:
	var m: Dictionary = BIKES[model]
	var root := Node3D.new()
	var lean := Node3D.new()
	lean.name = "Lean"
	root.add_child(lean)
	if not _sk_bikes.has(model):
		var inst: Node3D = _scene(m["file"], m["dir"]).instantiate()
		var holder := Node3D.new()
		holder.add_child(inst)
		inst.rotation.y = deg_to_rad(float(m.get("yaw", 0.0)))
		_strip_custom(inst)
		var ms: Array = []
		_meshes(inst, ms)
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in ms:
			if mi.mesh == null or not mi.visible:
				continue
			var b := _rel_xform(mi, holder) * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var k: float = float(m["len"]) / maxf(box.size.z, 0.001)
		var c := box.get_center()
		var fit := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), Vector3(-c.x * k, -box.position.y * k, -c.z * k))
		var tools := {}
		var mats := {}
		for mi: MeshInstance3D in ms:
			if mi.mesh == null or not mi.visible:
				continue
			var xf := fit * _rel_xform(mi, holder)
			for si in mi.mesh.get_surface_count():
				if mi.mesh.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES:
					continue
				var mat := mi.get_active_material(si)
				var fmt: int = mi.mesh.surface_get_format(si) & (Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2)
				var key := "%d_%d" % [mat.get_instance_id() if mat else 0, fmt]
				if not tools.has(key):
					var st := SurfaceTool.new()
					tools[key] = st
					mats[key] = mat
				(tools[key] as SurfaceTool).append_from(mi.mesh, si, xf)
		var merged := ArrayMesh.new()
		for key in tools:
			merged = (tools[key] as SurfaceTool).commit(merged)
			merged.surface_set_material(merged.get_surface_count() - 1, mats[key])
		holder.free()
		_sk_bikes[model] = merged
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _sk_bikes[model]
	body.visibility_range_end = BIKE_LOD1_END
	lean.add_child(body)
	root.set_meta("spin", [])
	root.set_meta("bars", [])
	root.set_meta("stands", [])
	root.set_meta("box", AABB(Vector3(-m["wid"] * 0.5, 0, -m["len"] * 0.5), Vector3(m["wid"], 1.2, m["len"])))
	return root

## Phase 10d (owner, build 170: the bicycle's kickstand stays down while riding): the stand is part of
## the frame mesh (bicycle_frame / motorbike_body, LOD0 and LOD1), so it is split off once per mesh into
## its own "kickstand" MeshInstance3D beside the frame: the one connected piece of the frame that
## reaches the ground (lowest point under 5 cm, under 35 cm tall). The car shows it only while parked.
const STAND_NODES := ["bicycle_frame", "motorbike_body"]
static var _stands := {}   # source mesh instance id -> [frame without stand, stand] or [] (none found)

static func _split_stand(inst: Node3D) -> MeshInstance3D:
	for c in inst.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null or not STAND_NODES.has(String(mi.name).trim_suffix("_lod1")):
			continue
		var key := mi.mesh.get_instance_id()
		if not _stands.has(key):
			_stands[key] = _stand_meshes(mi.mesh, mi.transform)
		var pair: Array = _stands[key]
		if pair.is_empty():
			return null
		var mat := mi.get_active_material(0)
		mi.mesh = pair[0]
		mi.set_surface_override_material(0, mat)
		var st := MeshInstance3D.new()
		st.name = "kickstand"
		st.mesh = pair[1]
		st.transform = mi.transform
		st.set_surface_override_material(0, mat)
		st.visibility_range_begin = mi.visibility_range_begin
		st.visibility_range_begin_margin = mi.visibility_range_begin_margin
		st.visibility_range_end = mi.visibility_range_end
		st.visibility_range_end_margin = mi.visibility_range_end_margin
		st.cast_shadow = mi.cast_shadow
		inst.add_child(st)
		return st
	return null

static func _uf_root(par: Array, x: int) -> int:
	while int(par[x]) != x:
		par[x] = par[int(par[x])]
		x = int(par[x])
	return x

static func _stand_meshes(mesh: Mesh, xf: Transform3D) -> Array:
	if mesh.get_surface_count() != 1:
		return []
	var a := mesh.surface_get_arrays(0)
	if a.is_empty() or a[Mesh.ARRAY_VERTEX] == null:
		return []   # headless: no mesh data
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if v.is_empty() or idx.is_empty():
		return []
	# connected pieces by shared position (the export splits vertices along UV seams)
	var key_of := {}
	var vid := PackedInt32Array()
	vid.resize(v.size())
	for i in v.size():
		var k := Vector3i((v[i] * 10000.0).round())
		if not key_of.has(k):
			key_of[k] = key_of.size()
		vid[i] = key_of[k]
	var par: Array = []   # union-find parents (an Array: shared by reference with _uf_root)
	par.resize(key_of.size())
	for i in par.size():
		par[i] = i
	for t in range(0, idx.size() - 2, 3):
		var r0 := _uf_root(par, vid[idx[t]])
		for j in [1, 2]:
			var rj := _uf_root(par, vid[idx[t + j]])
			if rj != r0:
				par[rj] = r0
	var lo := {}
	var hi := {}
	for i in v.size():
		var r := _uf_root(par, vid[i])
		var y := (xf * v[i]).y
		lo[r] = minf(lo.get(r, INF), y)
		hi[r] = maxf(hi.get(r, -INF), y)
	var stand := {}
	for r in lo:
		if float(lo[r]) < 0.05 and float(hi[r]) - float(lo[r]) < 0.35:
			stand[r] = true
	if stand.is_empty() or stand.size() == lo.size():
		return []
	var keep_i := PackedInt32Array()
	var stand_i := PackedInt32Array()
	for t in range(0, idx.size() - 2, 3):
		if stand.has(_uf_root(par, vid[idx[t]])):
			stand_i.append_array([idx[t], idx[t + 1], idx[t + 2]])
		else:
			keep_i.append_array([idx[t], idx[t + 1], idx[t + 2]])
	var out: Array = []
	for part: PackedInt32Array in [keep_i, stand_i]:
		var b := a.duplicate()
		for ch in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			b[ch] = null
		b[Mesh.ARRAY_INDEX] = part
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
		am.surface_set_material(0, mesh.surface_get_material(0))
		out.append(am)
	return out

## Helper meshes some models ship with that must not be drawn.
const HIDDEN := ["Collision", "ShadowCaster"]
## Interior parts never seen (opaque windows, the in-car view is a bonnet camera): not drawn.
const DROP := ["Dash"]

## 10cb (owner: more varied car colours): white still the most common, as on Tehran streets, then
## silver, grey and black, then a spread of the colours Iranian cars come in. Index 1 stays white (main.gd).
const PAINTS := [
	Color(0.94, 0.94, 0.93), Color(0.94, 0.94, 0.93), Color(0.94, 0.94, 0.93), Color(0.92, 0.92, 0.90),
	Color(0.70, 0.72, 0.74), Color(0.62, 0.64, 0.66), Color(0.45, 0.47, 0.50), Color(0.30, 0.31, 0.33),
	Color(0.10, 0.10, 0.11), Color(0.08, 0.08, 0.10),
	Color(0.55, 0.12, 0.12), Color(0.38, 0.08, 0.10), Color(0.16, 0.24, 0.40), Color(0.10, 0.14, 0.28),
	Color(0.42, 0.58, 0.72), Color(0.14, 0.30, 0.22), Color(0.36, 0.40, 0.26), Color(0.76, 0.70, 0.58),
	Color(0.62, 0.52, 0.40), Color(0.40, 0.28, 0.20), Color(0.80, 0.44, 0.14), Color(0.56, 0.66, 0.42),
	Color(0.48, 0.20, 0.36), Color(0.22, 0.46, 0.48),
]
const TAXI_YELLOW := Color(0.96, 0.77, 0.12)

static var _scenes := {}
static var _paints := {}     # "source material id|colour" -> painted copy, shared by every car
static var _flats := {}      # "metallic|roughness|cull" -> vertex-coloured material, shared
static var _bodies := {}
static var _blob: QuadMesh
static var _far_paints := {}
static var _far_rest: StandardMaterial3D
static var _tex_avg := {}
const FAR_FROM := 45.0

static func _far_paint(col: Color) -> StandardMaterial3D:
	var k := col.to_html()
	if not _far_paints.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.metallic = 0.35
		m.roughness = 0.35
		_far_paints[k] = m
	return _far_paints[k]

## Average colour of a texture (for the far LOD), mid grey if it cannot be read.
static func _avg(tex: Texture2D) -> Color:
	if tex == null:
		return Color(0.5, 0.5, 0.5)
	var id := tex.get_instance_id()
	if not _tex_avg.has(id):
		var c := Color(0.5, 0.5, 0.5)
		var img := tex.get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			if not img.is_compressed():
				img.resize(1, 1, Image.INTERPOLATE_BILINEAR)
				c = img.get_pixel(0, 0)
				c.a = 1.0
		_tex_avg[id] = c
	return _tex_avg[id]

## Far LOD: every body surface and the wheels at rest in two surfaces (paint, the rest by vertex colour).
static func _far_mesh(root: Node3D, body: Array, spin: Array) -> ArrayMesh:
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var painted := false
	var rest := SurfaceTool.new()
	rest.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts: Array = body.duplicate()
	for w: Dictionary in spin:
		_meshes(w["node"], parts)
	for mi: MeshInstance3D in parts:
		if mi.mesh == null:
			continue
		var xf := _rel_xform(mi, root)
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var mat := mi.get_active_material(s)
			if mat != null and DROP.any(func(d): return mat.resource_name.contains(d)):
				continue
			if mat != null and mat.resource_name.contains("Shadow"):
				continue   # the 405's baked ground shadow (a transparent quad)
			if mat != null and mat.has_meta("paint"):
				paint.append_from(_coloured(mi.mesh, s, Color.WHITE), 0, xf)
				painted = true
				continue
			var col := Color(0.5, 0.5, 0.5)
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).vertex_color_use_as_albedo \
					and mi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR:
				rest.append_from(_vc_surface(mi.mesh, s), 0, xf)   # Phase 10cj: Muse cars keep their vertex colours
				continue
			if mat is BaseMaterial3D:
				var b := mat as BaseMaterial3D
				if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					col = Color(0.08, 0.09, 0.10)   # glass reads dark from afar
				elif mat is StandardMaterial3D and _is_flat(mat):
					col = _flat_colour(mat as StandardMaterial3D)
				else:
					col = b.albedo_color * _avg(b.albedo_texture)
			rest.append_from(_coloured(mi.mesh, s, col), 0, xf)
	if _far_rest == null:
		_far_rest = StandardMaterial3D.new()
		_far_rest.vertex_color_use_as_albedo = true
		_far_rest.vertex_color_is_srgb = true
		_far_rest.roughness = 0.6
	var out := ArrayMesh.new()
	# Phase 9j: a model with no paint surface (the classy cars keep their own colours) leaves the
	# paint tool empty, and its arrays then hold null instead of a vertex array
	var paint_arr: Array = paint.commit_to_arrays() if painted else []
	if paint_arr.is_empty() or not (paint_arr[Mesh.ARRAY_VERTEX] is PackedVector3Array) or (paint_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		# no paint surface in this model: keep surface 0 as a tiny empty-looking triangle so indices hold
		paint.clear()
		paint.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 3:
			paint.add_vertex(Vector3.ZERO)
	out = paint.commit(out)
	out = rest.commit(out)
	out.surface_set_material(1, _far_rest)
	return out

## A 1x1 m ground quad with a soft dark ellipse, shared by every car.
static func _blob_mesh() -> QuadMesh:
	if _blob == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.62))
		g.set_color(1, Color(0, 0, 0, 0.0))
		g.add_point(0.55, Color(0, 0, 0, 0.45))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
		gt.width = 64
		gt.height = 64
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = gt
		mat.render_priority = -1
		_blob = QuadMesh.new()
		_blob.size = Vector2(1, 1)
		_blob.orientation = PlaneMesh.FACE_Y
		_blob.material = mat
	return _blob     # model -> {"mesh": ArrayMesh, "shadow": ArrayMesh, "paint": [surface ids]}

static var _opaques := {}
## Phase 10cj: a solid body material the export marked alpha blend (the ambulance), drawn opaque.
static func _opaque_mat(src: BaseMaterial3D) -> BaseMaterial3D:
	var key := src.get_instance_id()
	if not _opaques.has(key):
		var nm: BaseMaterial3D = src.duplicate()
		nm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		_opaques[key] = nm
	return _opaques[key]

static func _paint_mat(src: BaseMaterial3D, col: Color, two_sided: bool) -> BaseMaterial3D:
	var key := "%d|%s|%s" % [src.get_instance_id(), col.to_html(), two_sided]
	if not _paints.has(key):
		var nm: BaseMaterial3D = src.duplicate()
		if two_sided:
			nm.cull_mode = BaseMaterial3D.CULL_DISABLED
		nm.albedo_color = col
		nm.metallic = 0.35
		nm.roughness = 0.28
		nm.set_meta("paint", true)
		nm.set_meta("src", src)
		_paints[key] = nm
	return _paints[key]

## A plain untextured opaque material (most of the Samand's 40 and the Pride's trims) can be drawn
## by one shared material if its colour moves into the vertices.
static func _is_flat(mat: Material) -> bool:
	if not (mat is StandardMaterial3D) or mat.has_meta("paint"):
		return false
	var b := mat as StandardMaterial3D
	return b.albedo_texture == null and b.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
		and b.emission_texture == null and b.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL \
		and b.normal_texture == null and b.metallic_texture == null and b.roughness_texture == null \
		and not b.vertex_color_use_as_albedo

## Four finishes are enough at game distance: lamp (glowing, unshaded), chrome, gloss and matte.
static func _flat_key(b: StandardMaterial3D) -> String:
	var kind := "matte"
	if b.resource_name.to_lower().contains("headl"):
		kind = "headl"   # v9.3: kept apart so a headlight can break (Tara's lamps are plain materials)
	elif b.emission_enabled and b.emission_energy_multiplier > 0.0 and b.emission != Color.BLACK:
		kind = "lamp"
	elif b.metallic >= 0.5:
		kind = "chrome"
	elif b.roughness < 0.45:
		kind = "gloss"
	return "%s|%d" % [kind, b.cull_mode]

static func _flat_colour(b: StandardMaterial3D) -> Color:
	if _flat_key(b).begins_with("lamp"):
		var e := b.emission * b.emission_energy_multiplier
		return Color(clampf(maxf(e.r, b.albedo_color.r), 0, 1), clampf(maxf(e.g, b.albedo_color.g), 0, 1), clampf(maxf(e.b, b.albedo_color.b), 0, 1))
	return b.albedo_color

static func _flat_mat(b: StandardMaterial3D) -> StandardMaterial3D:
	var key := _flat_key(b)
	if not _flats.has(key):
		var f := StandardMaterial3D.new()
		f.resource_name = "car_flat_" + key
		f.vertex_color_use_as_albedo = true
		f.vertex_color_is_srgb = true
		f.cull_mode = b.cull_mode
		match key.get_slice("|", 0):
			"lamp":
				f.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			"chrome":
				f.metallic = 0.9
				f.roughness = 0.2
			"gloss":
				f.roughness = 0.3
			"headl":
				# Phase 10d: the model's own headlamp glass glows at night (energy set by set_flat_lamps;
				# emission stays enabled so switching day/night never recompiles the shader)
				f.roughness = 0.3
				f.emission_enabled = true
				f.emission = Color(1.0, 0.95, 0.80)
				f.emission_energy_multiplier = _headl_glow
			_:
				f.roughness = 0.8
		_flats[key] = f
	return _flats[key]

static var _headl_glow := 0.0
## Phase 10d: night glow 0 (day) .. 1 (night) on the cars' own headlamp surfaces (shared flat finish).
static func set_flat_lamps(night: float) -> void:
	var g := 1.6 * clampf(night, 0.0, 1.0)
	if is_equal_approx(g, _headl_glow):
		return
	_headl_glow = g
	for key in _flats:
		if String(key).begins_with("headl"):
			(_flats[key] as StandardMaterial3D).emission_energy_multiplier = g

## Phase 10cj: surface s of mesh with only position, normal, index and its own vertex colours.
static func _vc_surface(mesh: Mesh, s: int) -> ArrayMesh:
	var a := mesh.surface_get_arrays(s)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = a[Mesh.ARRAY_VERTEX]
	out[Mesh.ARRAY_NORMAL] = a[Mesh.ARRAY_NORMAL]
	out[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
	out[Mesh.ARRAY_COLOR] = a[Mesh.ARRAY_COLOR]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return am

## Surface s of mesh with only position, normal and index, every vertex coloured col.
static func _coloured(mesh: Mesh, s: int, col: Color) -> ArrayMesh:
	var a := mesh.surface_get_arrays(s)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = a[Mesh.ARRAY_VERTEX]
	out[Mesh.ARRAY_NORMAL] = a[Mesh.ARRAY_NORMAL]
	out[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
	var cols := PackedColorArray()
	cols.resize((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	cols.fill(col)
	out[Mesh.ARRAY_COLOR] = cols
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return am

## Phase 10 fix: some Sketchfab exports (the Benz 190) carry a float CUSTOM0 channel. Rebuilding a
## surface from its arrays (body merge, doors, dents) then fails in add_surface_from_arrays (custom
## channels default to a byte format), so the whole body was dropped and only the wheels showed.
## Each such mesh is rebuilt once without the CUSTOM0..3 channels; the cars never use them.
static var _clean := {}
static func _strip_custom(n: Node) -> void:
	var ms: Array = []
	_meshes(n, ms)
	for mi: MeshInstance3D in ms:
		var src := mi.mesh as ArrayMesh
		if src == null:
			continue
		if not _clean.has(src):
			var need := false
			for s in src.get_surface_count():
				var f := src.surface_get_format(s)
				if f & (Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_CUSTOM1 | Mesh.ARRAY_FORMAT_CUSTOM2 | Mesh.ARRAY_FORMAT_CUSTOM3):
					need = true
			if not need:
				_clean[src] = src
			else:
				var out := ArrayMesh.new()
				out.resource_name = src.resource_name
				for s in src.get_surface_count():
					var a := src.surface_get_arrays(s)
					for c in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
						a[c] = null
					out.add_surface_from_arrays(src.surface_get_primitive_type(s), a)
					out.surface_set_material(s, src.surface_get_material(s))
					out.surface_set_name(s, src.surface_get_name(s))
				_clean[src] = out
		if _clean[src] != src:
			var overrides := []
			for s in src.get_surface_count():
				overrides.append(mi.get_surface_override_material(s))
			mi.mesh = _clean[src]
			for s in overrides.size():
				if overrides[s]:
					mi.set_surface_override_material(s, overrides[s])

## Phase 9j: the classy cars (Sketchfab, CC BY 4.0) are not street traffic or parked filler: only
## the showroom row by the square has them. They are much faster than the Iranian cars.
const PREMIUM := {
	"benz190": {"steer_low": 1.45, "steer_rate": 1.5, "steer_ramp": 2.5, "top_kmh": 300, "fa": "کلاسیک ۱۹۰", "len": 4.45, "wid": 1.68, "wheel_r": 0.31, "file": "benz190", "front_pos_z": true, "paint": [], "pitch": 1.0, "speed": 1.45, "accel": 1.5},
	"porsche930": {"turbo": true, "exhaust_x": [0.35], "steer_low": 1.55, "steer_rate": 1.6, "steer_ramp": 2.5, "top_kmh": 300, "fa": "توربو ۷۵", "len": 4.29, "wid": 1.78, "wheel_r": 0.32, "file": "porsche930", "front_pos_z": true, "paint": [], "pitch": 1.05, "speed": 1.8, "accel": 2.0},
}

## Phase 10cj step 2: the owner's Sketchfab picks (assets/models_sk, CC-BY / CC-BY-NC, see CREDITS.md)
## and the Muse pack (assets/models_muse). Kept out of MODELS so the everyday traffic and the parked rows
## never pick them at random: TRAFFIC_RULES says when and where each one drives (main.gd special cars).
## dir: "sk" or "muse". yaw: degrees the source model is turned on the ground before it is measured (some
## of the civil pack lie diagonally); the 3008's wheels are 20 loose parts, so they stay in the body too. heavy / work: buses, trucks and work vans (slower than the Pride is fine). no_wheels: the wheels are part of the body mesh (none borrowed, none
## spin). no_doors: no front door split off the shell (buses, trucks). opaque: materials exported as alpha
## blend that are really solid paint (drawn opaque, so they sort and cast shadows). Muse files carry LOD0
## and LOD1 in one file; only LOD0 is kept (the far body is CarModels' own far mesh).
const EXTRA := {
	# Phase 10cj step 7: the owner's Pars («Pars free», mahdi0098.2o2, CC-BY-4.0), cut from 597k to 20k
	# tris (no cabin, engine or lettering; 512 px textures) with tools in docs; it takes the place of the
	# borrowed p405 file under "pars" (spec() reads EXTRA first). "405" keeps its own model.
	"pars": {"top_kmh": 200, "fa": "پژو پارس", "dir": "sk", "file": "car_pars", "len": 4.49, "wid": 1.75, "wheel_r": 0.31, "front_pos_z": true, "paint": ["Pars_body"], "pitch": 0.98, "speed": 1.08, "accel": 1.05, "no_wheels": true},
	# civil pack (models_sk)
	"citybus": {"top_kmh": 85, "fa": "اتوبوس شهری", "dir": "sk", "file": "civil_citybus", "len": 12.0, "wid": 2.55, "wheel_r": 0.50, "front_pos_z": true, "paint": [], "pitch": 0.62, "speed": 0.7, "accel": 0.45, "no_wheels": true, "no_doors": true, "heavy": true},
	"garbage": {"top_kmh": 80, "fa": "کامیون زباله", "dir": "sk", "file": "civil_garbage_truck", "yaw": -35.0, "len": 8.0, "wid": 2.50, "wheel_r": 0.50, "front_pos_z": true, "paint": [], "pitch": 0.6, "speed": 0.65, "accel": 0.4, "no_wheels": true, "no_doors": true, "heavy": true},
	"ambulance": {"top_kmh": 140, "fa": "آمبولانس", "dir": "sk", "file": "civil_ambulance", "yaw": -71.0, "len": 6.0, "wid": 2.30, "wheel_r": 0.40, "front_pos_z": true, "paint": [], "pitch": 0.85, "speed": 0.95, "accel": 0.8, "no_wheels": true, "no_doors": true, "opaque": ["ambulance"], "work": true},
	"firetruck": {"top_kmh": 140, "fa": "آتش‌نشانی", "dir": "sk", "file": "civil_fire_truck", "yaw": 34.0, "len": 9.0, "wid": 2.50, "wheel_r": 0.50, "front_pos_z": true, "paint": [], "pitch": 0.6, "speed": 0.9, "accel": 0.6, "no_wheels": true, "no_doors": true, "heavy": true},
	"towtruck": {"top_kmh": 90, "fa": "یدک‌کش", "dir": "sk", "file": "civil_towtruck", "yaw": -71.0, "len": 7.0, "wid": 2.40, "wheel_r": 0.45, "front_pos_z": false, "paint": [], "pitch": 0.65, "speed": 0.75, "accel": 0.5, "no_wheels": true, "no_doors": true, "heavy": true},
	"rdserv": {"top_kmh": 90, "fa": "خودروی امداد جاده", "dir": "sk", "file": "civil_rdservtruck", "len": 5.3, "wid": 2.00, "wheel_r": 0.42, "front_pos_z": false, "paint": [], "pitch": 0.75, "speed": 0.8, "accel": 0.6, "no_wheels": true, "no_doors": true, "work": true},
	"postvan": {"top_kmh": 90, "fa": "ون پست", "dir": "sk", "file": "civil_postvan", "yaw": 72.5, "len": 5.0, "wid": 2.00, "wheel_r": 0.38, "front_pos_z": false, "paint": [], "pitch": 0.8, "speed": 0.8, "accel": 0.6, "no_wheels": true, "no_doors": true, "work": true},
	"schoolbus": {"top_kmh": 85, "fa": "اتوبوس مدرسه", "dir": "sk", "file": "civil_school_bus", "yaw": 71.5, "len": 9.0, "wid": 2.40, "wheel_r": 0.48, "front_pos_z": true, "paint": [], "pitch": 0.62, "speed": 0.7, "accel": 0.45, "no_wheels": true, "no_doors": true, "heavy": true},
	"taxi_sk": {"top_kmh": 160, "fa": "تاکسی", "dir": "sk", "file": "civil_taxi", "yaw": 41.0, "len": 4.8, "wid": 1.95, "wheel_r": 0.33, "front_pos_z": false, "paint": [], "pitch": 0.95, "speed": 0.95, "accel": 0.9, "no_wheels": true},
	# fast cars (models_sk), drivable; very rare in traffic
	"p3008": {"turbo": true, "exhaust_x": [-0.45, 0.45], "steer_low": 1.4, "steer_rate": 1.5, "steer_ramp": 2.5, "top_kmh": 200, "fa": "پژو ۳۰۰۸", "dir": "sk", "file": "car_peugeot3008", "len": 4.45, "wid": 1.84, "wheel_r": 0.35, "front_pos_z": true, "paint": ["CarPaint_Flip1"], "pitch": 1.05, "speed": 1.12, "accel": 1.15, "no_wheels": true},
	"fairlady": {"steer_low": 1.5, "steer_rate": 1.6, "steer_ramp": 2.5, "top_kmh": 210, "fa": "فرلیدی ۲۴۰زد", "dir": "sk", "file": "car_fairlady_z", "len": 4.1, "wid": 1.63, "wheel_r": 0.30, "front_pos_z": true, "paint": [], "pitch": 1.1, "speed": 1.15, "accel": 1.2, "no_wheels": true},
	"dodge": {"steer_low": 1.45, "steer_rate": 1.5, "steer_ramp": 2.5, "top_kmh": 320, "fa": "دوج دیمن", "dir": "sk", "file": "car_dodge_demon", "len": 5.0, "wid": 1.92, "wheel_r": 0.36, "front_pos_z": true, "paint": [], "pitch": 0.9, "speed": 1.7, "accel": 1.9, "no_wheels": true},
	"vgt": {"turbo": true, "exhaust_x": [-0.5, 0.5], "steer_low": 1.6, "steer_rate": 1.7, "steer_ramp": 2.5, "top_kmh": 330, "fa": "پژو ویژن جی‌تی", "dir": "sk", "file": "car_peugeot_vgt", "len": 4.8, "wid": 2.00, "wheel_r": 0.36, "front_pos_z": true, "paint": [], "pitch": 1.2, "speed": 1.8, "accel": 2.0, "no_wheels": true},
	# Muse pack (models_muse): front -Z, origin on the floor, own wheels (Wheel_FL..RR) and doors
	"paykan": {"top_kmh": 120, "fa": "پیکان", "dir": "muse", "file": "paykan_sedan", "len": 4.28, "wid": 1.62, "wheel_r": 0.30, "front_pos_z": false, "paint": [], "pitch": 0.92, "speed": 0.85, "accel": 0.8,
		"door_nodes": {"L": ["Door_Left"], "R": ["Door_Right"]}},
	"paykan_pickup": {"top_kmh": 110, "fa": "پیکان وانت", "dir": "muse", "file": "paykan_pickup", "len": 4.32, "wid": 1.62, "wheel_r": 0.30, "front_pos_z": false, "paint": [], "pitch": 0.9, "speed": 0.82, "accel": 0.78, "work": true,
		"door_nodes": {"L": ["Door_Left"], "R": ["Door_Right"]}},
	"citybus_muse": {"top_kmh": 85, "fa": "اتوبوس شهری", "dir": "muse", "file": "city_bus", "len": 12.0, "wid": 2.55, "wheel_r": 0.50, "front_pos_z": false, "paint": [], "pitch": 0.62, "speed": 0.7, "accel": 0.45, "no_doors": true, "heavy": true},
}
const EXTRA_DIRS := {"sk": "models_sk", "muse": "models_muse"}

## Phase 10cj step 2 (owner's traffic rules): chance per try (a free street car slot asks about every
## 20 s) that the special car drives now, by the hour. Buses only on the main roads (the divided avenues;
## the map has no BRT lane), the garbage truck mostly early morning, ambulance, fire truck and tow truck
## rare, the school bus mornings and midday, the Dodge and the Vision GT very rare. Muse cars join the
## traffic in step 6. Traffic never tips over (Car only tips in PLAYER mode).
const TRAFFIC_RULES := {
	"citybus":   {"main_only": true, "count": 2},
	"garbage":   {},
	"ambulance": {},
	"firetruck": {},
	"towtruck":  {},
	"schoolbus": {},
	"postvan":   {},
	"taxi_sk":   {},
	"p3008":     {},
	"fairlady":  {},
	"dodge":     {},
	"vgt":       {},
	# Phase 10cj step 6: the Muse Paykan saloon (two of them), pickup and city bus (main roads only)
	"paykan":        {"count": 2},
	"paykan_pickup": {},
	"citybus_muse":  {"main_only": true},
}

static func extra_names() -> Array:
	return EXTRA.keys()

## The special cars main.gd keeps for the street traffic, one entry per car (a model with count 2 twice).
static func traffic_specials() -> Array:
	var out: Array = []
	for m: String in TRAFFIC_RULES:
		for i in int((TRAFFIC_RULES[m] as Dictionary).get("count", 1)):
			out.append(m)
	return out

static func traffic_rule(model: String) -> Dictionary:
	return TRAFFIC_RULES.get(model, {})

## Chance 0..1 that the special car `model` is on the streets at hour h (0..24).
static func traffic_chance(model: String, h: float) -> float:
	h = fposmod(h, 24.0)
	match model:
		"citybus":
			return 0.75 if h >= 5.5 and h < 23.0 else 0.1
		"garbage":
			if h >= 4.5 and h < 8.5:
				return 0.85   # early morning rounds
			return 0.25 if h >= 22.0 or h < 4.5 else 0.06
		"schoolbus":
			return 0.8 if (h >= 6.5 and h < 8.5) or (h >= 12.0 and h < 14.5) else 0.0
		"ambulance":
			return 0.06
		"firetruck":
			return 0.04
		"towtruck":
			return 0.06
		"postvan":
			return 0.4 if h >= 8.0 and h < 18.0 else 0.05
		"taxi_sk":
			return 0.35
		"p3008":
			return 0.3
		"fairlady":
			return 0.08
		"dodge":
			return 0.02
		"vgt":
			return 0.015
		"paykan":
			return 0.5
		"paykan_pickup":
			return 0.4 if h >= 6.0 and h < 20.0 else 0.1
		"citybus_muse":
			return 0.75 if h >= 5.5 and h < 23.0 else 0.1
	return 0.0

static func model_names() -> Array:
	return MODELS.keys()

static func premium_names() -> Array:
	return PREMIUM.keys()

static func _scene(file: String, extra_dir := "") -> PackedScene:
	if not _scenes.has(file):
		# Phase 9j: the classy cars live in assets/cars_v2 (assets/cars is kept as it is)
		var dir := "cars_v2" if V2_FILES.has(file) else "cars"
		if extra_dir != "":
			dir = EXTRA_DIRS[extra_dir]   # Phase 10cj: models_sk / models_muse
		_scenes[file] = load("res://assets/%s/%s.glb" % [dir, file])
	return _scenes[file]

## Phase 10cj: a Muse file holds LOD0 and LOD1 side by side; LOD1 roots (and anything named *_LOD1) go.
static func _drop_lod1(n: Node) -> void:
	for c in n.get_children():
		if String(c.name).ends_with("_LOD1"):
			n.remove_child(c)
			c.free()
		else:
			_drop_lod1(c)

static func _meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)

static func _rel_xform(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t

## Returns a Node3D holding the car model. Front is -Z, wheels on y = 0.
## The models carry their own wheels, so no Wheel nodes are returned.
static func build(model: String, paint: Color, taxi := false) -> Node3D:
	if BIKES.has(model):
		return _build_bike(model)
	if VANS.has(model):
		return _build_van(model)
	var m: Dictionary = spec(model)
	var root := Node3D.new()
	var pivot := Node3D.new()
	pivot.name = "Model"
	root.add_child(pivot)
	var inst: Node3D = _scene(m["file"], m.get("dir", "")).instantiate()
	pivot.add_child(inst)
	if m.get("dir", "") == "muse":
		_drop_lod1(inst)
	if m.has("yaw"):
		inst.rotation.y = deg_to_rad(float(m["yaw"]))   # Phase 10cj: lay a diagonal source model straight
	_strip_custom(inst)
	var meshes: Array = []
	_meshes(inst, meshes)
	var spin: Array = []
	var aabb := AABB()
	var first := true
	var body_col := TAXI_YELLOW if taxi else paint
	for mi: MeshInstance3D in meshes:
		var hide := false
		for h in HIDDEN:
			if String(mi.name).contains(h):
				hide = true
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(s)
				if mat == null:
					continue
				for h in HIDDEN:
					if mat.resource_name.contains(h):
						hide = true
				if m.get("two_sided", false) and mat is BaseMaterial3D and mi.get_surface_override_material(s) == null:
					var ds: BaseMaterial3D = mat.duplicate()
					ds.cull_mode = BaseMaterial3D.CULL_DISABLED
					mi.set_surface_override_material(s, ds)
				for key in m.get("opaque", []):
					if mat.resource_name == key and mat is BaseMaterial3D and mi.get_surface_override_material(s) == null:
						mi.set_surface_override_material(s, _opaque_mat(mat as BaseMaterial3D))
				for key in m["paint"]:
					if mat.resource_name.contains(key) and mat is BaseMaterial3D:
						mi.set_surface_override_material(s, _paint_mat(mat, body_col, m.get("two_sided", false)))
		if hide:
			mi.visible = false
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var box := _rel_xform(mi, pivot) * mi.get_aabb()
		if first:
			aabb = box
			first = false
		else:
			aabb = aabb.merge(box)
	# Long horizontal axis becomes Z.
	var turn := 0.0
	if aabb.size.x > aabb.size.z:
		turn = PI * 0.5
	if m["front_pos_z"]:
		turn += PI
	var long_len := maxf(aabb.size.x, aabb.size.z)
	var k: float = m["len"] / maxf(long_len, 0.001)
	pivot.scale = Vector3.ONE * k
	pivot.rotation.y = turn
	var c := aabb.get_center()
	var off := Basis(Vector3.UP, turn) * Vector3(-c.x, 0.0, -c.z) * k
	var lift: float = m.get("clearance", 0.0)
	pivot.position = Vector3(off.x, -aabb.position.y * k + lift, off.z)
	var height := aabb.size.y * k + lift
	if not m.get("no_wheels", false):
		_find_wheels(inst, spin)   # Phase 10cj: no_wheels models keep wheels (or wheel parts) in the body
	# Front wheels (root-space z < 0) also steer, about the car's up axis expressed in the wheel's frame.
	for w: Dictionary in spin:
		var g: Node3D = w["node"]
		var to_root := pivot.transform * _rel_xform(g, pivot)
		var centre_root: Vector3 = to_root * (w["centre"] as Vector3)
		w["front"] = centre_root.z < 0.0
		var parent_to_root := pivot.transform * _rel_xform(g, pivot) * g.transform.affine_inverse()
		w["up"] = (parent_to_root.basis.inverse() * Vector3.UP).normalized()
	if spin.is_empty() and not m.get("no_wheels", false):
		_borrow_wheels(root, m, spin)
	root.set_meta("spin", spin)
	_merge_body(root, pivot, spin, model, body_col, m.get("two_sided", false))
	# Soft contact shadow on the ground (light addendum): the 405's model brings its own baked one.
	if m["file"] != "p405":
		var blob := MeshInstance3D.new()
		blob.name = "ContactShadow"
		blob.mesh = _blob_mesh()
		blob.scale = Vector3(float(m["wid"]) * 1.18, 1.0, float(m["len"]) * 1.08)
		blob.position.y = 0.03
		blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		blob.visibility_range_end = 60.0
		root.add_child(blob)
	# Performance (owner's phone: 650 draw calls near the parked row): each wheel is several
	# meshes and surfaces, drawn again in the shadow pass. Wheels cast no shadow (the body's
	# shadow covers them) and are not drawn beyond 45 m, where they are a few pixels.
	for w: Dictionary in spin:
		var wm: Array = []
		_meshes(w["node"], wm)
		for mi: MeshInstance3D in wm:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 45.0
			mi.visibility_range_end_margin = 5.0
	if taxi:
		var sign := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.55, 0.18, 0.22)
		sign.mesh = sb
		sign.material_override = MeshKit.plain(Color(0.15, 0.55, 0.25), 0.5, 0.0, Color(0.05, 0.25, 0.1))
		sign.position = Vector3(0, height + 0.08, 0.2)
		sign.visibility_range_end = 60.0
		sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(sign)
		for s in [-1.0, 1.0]:
			var lbl := Label3D.new()
			lbl.text = "تاکسی"
			lbl.font = load("res://fonts/Vazirmatn-Bold.ttf")
			lbl.font_size = 48
			lbl.pixel_size = 0.0022
			lbl.modulate = Color(1, 1, 1)
			lbl.outline_size = 0
			lbl.position = Vector3(0, height + 0.08, 0.2 + s * 0.115)
			lbl.rotation.y = 0.0 if s > 0 else PI
			lbl.visibility_range_end = 35.0
			root.add_child(lbl)
	return root

## Performance: the Sketchfab cars are split into dozens of meshes (Samand 121, Pride 67), each a
## draw call per pass. Merge every visible non-wheel mesh into one mesh with one surface per material;
## plain untextured materials become one vertex-coloured material per finish. The merged mesh is built
## once per model and shared by every car of that model (paint is a per-car surface override).
## The shadow pass draws a separate one-surface copy (position only), not every surface again.
static func _merge_body(root: Node3D, pivot: Node3D, spin: Array, model: String, col: Color, two_sided: bool) -> void:
	var wheel_nodes: Array = []
	for w: Dictionary in spin:
		wheel_nodes.append(w["node"])
	var meshes: Array = []
	_meshes(pivot, meshes)
	var done: Array = []
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null or not mi.visible:
			continue
		var in_wheel := false
		var cur: Node = mi
		while cur != null and cur != pivot:
			if wheel_nodes.has(cur):
				in_wheel = true
				break
			cur = cur.get_parent()
		if not in_wheel:
			done.append(mi)
	if done.is_empty():
		return
	if not _bodies.has(model):
		# v9.3 doors: the driver's and passenger's front doors leave the merged body as their own meshes
		# on a hinge. The Pride ships separate door nodes (Door_Left/Door_Right and their glass); the
		# other models are one shell, so the triangles inside a side box at the front door are split off.
		var cfg: Dictionary = spec(model)
		var bb := AABB()
		var bfirst := true
		for mi: MeshInstance3D in done:
			var b := (pivot.transform * _rel_xform(mi, pivot)) * mi.get_aabb()
			bb = b if bfirst else bb.merge(b)
			bfirst = false
		var dz: Array = cfg.get("door", [-0.22, 0.04])
		var zone := {"z0": dz[0] * bb.size.z, "z1": dz[1] * bb.size.z,
			"y0": bb.position.y + bb.size.y * float(cfg.get("door_y0", 0.18)), "y1": bb.position.y + bb.size.y * float(cfg.get("door_y1", 0.93)),
			"xl": bb.position.x + bb.size.x * float(cfg.get("door_side", DOOR_SIDE)), "xr": bb.end.x - bb.size.x * float(cfg.get("door_side", DOOR_SIDE))}
		var names: Dictionary = cfg.get("door_nodes", {})
		zone["names_only"] = not names.is_empty() or cfg.get("no_doors", false)
		var groups := {"": [{}, {}, {}], "L": [{}, {}, {}], "R": [{}, {}, {}]}   # tools, mats, paint keys
		var dbox := {"L": [], "R": []}
		var shadow := SurfaceTool.new()
		shadow.begin(Mesh.PRIMITIVE_TRIANGLES)
		for mi: MeshInstance3D in done:
			var xf := pivot.transform * _rel_xform(mi, pivot)
			var whole := ""
			for side in names:
				for n: String in names[side]:
					if String(mi.name).begins_with(n):
						whole = side
			for s in mi.mesh.get_surface_count():
				if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
					continue
				var mat := mi.get_active_material(s)
				if mat != null and DROP.any(func(d): return mat.resource_name.contains(d)):
					continue
				var key := ""
				var src: Mesh = mi.mesh
				var ss := s
				var is_paint := false
				if _is_flat(mat):
					key = "flat_" + _flat_key(mat as StandardMaterial3D)
					src = _coloured(mi.mesh, s, _flat_colour(mat as StandardMaterial3D))
					ss = 0
					mat = _flat_mat(mat as StandardMaterial3D)
				else:
					var fmt: int = mi.mesh.surface_get_format(s) & (Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2)
					key = "%d_%d" % [mat.get_instance_id() if mat else 0, fmt]
					is_paint = mat != null and mat.has_meta("paint")
				var parts := _split_doors(src, ss, xf, zone, whole, dbox)
				for side in parts:
					var g: Array = groups[side]
					if not g[0].has(key):
						g[0][key] = SurfaceTool.new()
						g[1][key] = mat
					if is_paint:
						g[2][key] = true
					(g[0][key] as SurfaceTool).append_from(parts[side], 0, xf)
				var opaque: bool = not (mat is BaseMaterial3D) or (mat as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
				if opaque:
					var pa := mi.mesh.surface_get_arrays(s)
					var po := []
					po.resize(Mesh.ARRAY_MAX)
					po[Mesh.ARRAY_VERTEX] = pa[Mesh.ARRAY_VERTEX]
					po[Mesh.ARRAY_INDEX] = pa[Mesh.ARRAY_INDEX]
					var pm := ArrayMesh.new()
					pm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, po)
					shadow.append_from(pm, 0, xf)
		var body_g: Array = _commit_group(groups[""])
		var entry0 := {"mesh": body_g[0], "shadow": shadow.commit(), "paint": body_g[1],
			"far": _far_mesh(root, done, spin), "box": bb, "zone": zone}
		for side in ["L", "R"]:
			var pts: Array = dbox[side]
			if pts.is_empty():
				continue
			var db := AABB(pts[0], Vector3.ZERO)
			for p: Vector3 in pts:
				db = db.expand(p)
			var g2: Array = _commit_group(groups[side])
			# hinge on the door's front edge, at its outer face
			var hinge := Vector3(db.position.x if side == "L" else db.end.x, 0.0, db.position.z)
			entry0["door_" + side] = {"mesh": g2[0], "paint": g2[1], "hinge": hinge, "box": db}
		_bodies[model] = entry0
	var entry: Dictionary = _bodies[model]
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = entry["mesh"]
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for p: Array in entry["paint"]:
		body.set_surface_override_material(p[0], _paint_mat(p[1], col, two_sided))
	root.add_child(body)
	root.set_meta("box", entry["box"])
	for side in ["L", "R"]:
		if not entry.has("door_" + side):
			continue
		var d: Dictionary = entry["door_" + side]
		var hinge := Node3D.new()
		hinge.name = "Door" + side
		hinge.position = d["hinge"]
		var dm := MeshInstance3D.new()
		dm.name = "Mesh"
		dm.mesh = d["mesh"]
		dm.position = -(d["hinge"] as Vector3)
		dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dm.visibility_range_end = FAR_FROM
		dm.visibility_range_end_margin = 10.0
		for p: Array in d["paint"]:
			dm.set_surface_override_material(p[0], _paint_mat(p[1], col, two_sided))
		hinge.add_child(dm)
		hinge.set_meta("box", d["box"])
		root.add_child(hinge)
	# Beyond FAR_FROM metres the car is one painted surface and one vertex-coloured surface, wheels included.
	body.visibility_range_end = FAR_FROM
	body.visibility_range_end_margin = 10.0
	var far := MeshInstance3D.new()
	far.name = "BodyFar"
	far.mesh = entry["far"]
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.visibility_range_begin = FAR_FROM
	far.visibility_range_begin_margin = 10.0
	far.set_surface_override_material(0, _far_paint(col))
	root.add_child(far)
	var caster := MeshInstance3D.new()
	caster.name = "BodyShadow"
	caster.mesh = entry["shadow"]
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	caster.visibility_range_end = ShadowPolicy.SUN_SHADOW_M_HIGH + 10.0   # H1: no shadow-only draw past the sun's shadow
	caster.visibility_range_end_margin = 5.0
	root.add_child(caster)
	for mi: MeshInstance3D in done:
		mi.get_parent().remove_child(mi)
		mi.free()
	# The glTF hierarchy left behind (Samand: ~140 empty nodes, Pride ~90) made every move of a car
	# walk all of them (phone profile: CPU bound). Keep only the wheels and nodes that still draw.
	var keep := {}
	for w: Dictionary in spin:
		keep[w["node"]] = true
	_prune(pivot, keep)

## Frees every branch under `n` that has no visible mesh and no wheel; returns whether `n` stays.
static func _prune(n: Node, keep: Dictionary) -> bool:
	if keep.has(n):
		return true
	var need := n is VisualInstance3D and (n as Node3D).visible
	for c in n.get_children():
		if _prune(c, keep):
			need = true
		else:
			n.remove_child(c)
			c.free()
	return need

## Fraction of the car's width, from each side, that counts as the door skin when splitting a shell.
const DOOR_SIDE := 0.24

## Splits surface `ss` of `src` into body and door parts by each triangle's centre (in root space through
## `xf`): returns {"": mesh, "L": mesh, "R": mesh} (only the parts that got triangles). `whole` sends
## every triangle to one side (the Pride's own door nodes). Door vertices (root space) go to `dbox`.
static func _split_doors(src: Mesh, ss: int, xf: Transform3D, zone: Dictionary, whole: String, dbox: Dictionary) -> Dictionary:
	var a := src.surface_get_arrays(ss)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx.resize(v.size())
		for i in v.size():
			idx[i] = i
	var lists := {"": PackedInt32Array(), "L": PackedInt32Array(), "R": PackedInt32Array()}
	var z0: float = zone["z0"]
	var z1: float = zone["z1"]
	var y0: float = zone["y0"]
	var y1: float = zone["y1"]
	var xl: float = zone["xl"]
	var xr: float = zone["xr"]
	for t in range(0, idx.size() - 2, 3):
		var side := whole
		if side == "" and not zone.get("names_only", false):
			var c := xf * ((v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0)
			if c.z > z0 and c.z < z1 and c.y > y0 and c.y < y1:
				if c.x < xl:
					side = "L"
				elif c.x > xr:
					side = "R"
		var l: PackedInt32Array = lists[side]
		l.append(idx[t]); l.append(idx[t + 1]); l.append(idx[t + 2])
		lists[side] = l
		if side != "":
			for k in 3:
				(dbox[side] as Array).append(xf * v[idx[t + k]])
	var out := {}
	for side in lists:
		var l: PackedInt32Array = lists[side]
		if l.is_empty():
			continue
		if side == "" and lists["L"].is_empty() and lists["R"].is_empty():
			var am0 := ArrayMesh.new()
			am0.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			out[""] = am0
			continue
		var b := a.duplicate()
		b[Mesh.ARRAY_INDEX] = l
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b)
		out[side] = am
	return out

## [ArrayMesh, paint ids] from a group of [SurfaceTools by key, materials by key, paint keys].
static func _commit_group(g: Array) -> Array:
	var merged := ArrayMesh.new()
	var paint_ids: Array = []
	for k in (g[0] as Dictionary).keys():
		var st: SurfaceTool = g[0][k]
		merged = st.commit(merged)
		merged.surface_set_material(merged.get_surface_count() - 1, g[1][k])
		if (g[2] as Dictionary).has(k):
			paint_ids.append([merged.get_surface_count() - 1, (g[1][k] as Material).get_meta("src")])
	return [merged, paint_ids]

## Opens the car's front door on `side` ("L" driver, "R" passenger) by `amount` 0..1 (about 65 degrees).
static func set_door(visual: Node3D, side: String, amount: float) -> void:
	var h := visual.get_node_or_null("Door" + side) as Node3D
	if h:
		h.rotation.y = (-1.0 if side == "L" else 1.0) * DOOR_OPEN * clampf(amount, 0.0, 1.0)

const DOOR_OPEN := 1.13

static var _wheel_src: Node3D

## Tara's model has no wheels at all: borrow the 405's front-left wheel, scaled to Tara's tyre,
## one per corner (mirrored on the right), so it rolls and steers like the others.
static func _borrow_wheels(root: Node3D, m: Dictionary, spin: Array) -> void:
	if _wheel_src == null:
		var inst: Node3D = _scene("p405").instantiate()
		var found: Array = []
		_find_wheels(inst, found)
		if found.is_empty():
			return
		var g: Node3D = found[0]["node"]
		var ms: Array = []
		_meshes(g, ms)
		var src := Node3D.new()
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in ms:
			var xf := _rel_xform(mi, g)
			var c := mi.duplicate() as MeshInstance3D
			c.transform = xf
			src.add_child(c)
			var b := xf * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		inst.free()
		# Centre it, 1 m diameter, axle along X. The axle is the thinnest side of the wheel's box,
		# the diameter the largest (the old code divided by the box height, which in the 405's
		# frame is the tyre width: huge flat discs lying on their side).
		var sz := box.size
		var turn := Basis.IDENTITY
		if sz.y < sz.x and sz.y < sz.z:
			turn = Basis(Vector3.BACK, PI * 0.5)   # axle Y -> X
		elif sz.z < sz.x and sz.z < sz.y:
			turn = Basis(Vector3.UP, PI * 0.5)     # axle Z -> X
		var k := 1.0 / maxf(maxf(sz.x, sz.y), maxf(sz.z, 0.001))
		var fit := Transform3D(turn.scaled(Vector3.ONE * k), turn * (-box.get_center() * k))
		src.set_meta("width", minf(minf(sz.x, sz.y), sz.z) * k)
		for c in src.get_children():
			(c as Node3D).transform = fit * (c as Node3D).transform
		_wheel_src = src
	var r: float = m["wheel_r"]
	var L: float = m["len"]
	var W: float = m["wid"]
	var axles: Array = m.get("axles", [-L * 0.31, L * 0.31])
	var track: float = m.get("track", W * 0.5 - 0.17)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var holder := Node3D.new()
		holder.name = "Wheel%d" % spin.size()
		holder.position = Vector3(corner.x * track, r, axles[0] if corner.y < 0.0 else axles[1])
		var w := _wheel_src.duplicate() as Node3D
		w.scale = Vector3.ONE * (2.0 * r)
		if m.has("tyre_w"):  # the 405 rim is wider than Tara's tyre: narrow it so it stays inside the arch
			w.scale.x = float(m["tyre_w"]) / maxf(float(_wheel_src.get_meta("width")), 0.01)
		if corner.x > 0.0:
			w.rotation.y += PI
		holder.add_child(w)
		root.add_child(holder)
		spin.append({"node": holder, "base": holder.transform, "axis": Vector3.RIGHT, "centre": Vector3.ZERO,
			"front": corner.y < 0.0, "up": Vector3.UP})

## Turns the model's own wheels by `angle` radians (accumulated roll).
## `steer_angle` (radians about the car's up axis) turns the front wheels.
## v9.3: a car at damage stage 4 has meta "bent" {side, camber}: that front wheel leans (camber, about
## the car's forward axis) and wobbles about its up axis once per turn.
static func roll_wheels(visual: Node3D, angle: float, steer_angle := 0.0) -> void:
	if visual == null or not visual.has_meta("spin"):
		return
	var bent: Dictionary = visual.get_meta("bent") if visual.has_meta("bent") else {}
	for w: Dictionary in visual.get_meta("spin"):
		var base: Transform3D = w["base"]
		var c: Vector3 = w["centre"]
		var b := Basis(w["axis"], angle)
		var t := base * Transform3D(b, c - b * c)
		var pc := base * c
		if w.get("front", false) and absf(steer_angle) > 0.0001:
			# steer about the up axis in the parent frame, through the wheel centre
			var s := Basis(w["up"], steer_angle)
			t = Transform3D(s, pc - s * pc) * t
		if not bent.is_empty() and w.get("front", false):
			var node := w["node"] as Node3D
			var to_root := _rel_xform(node.get_parent() as Node3D, visual) if node.get_parent() is Node3D else Transform3D.IDENTITY
			var side_x := (to_root * pc).x
			if signf(side_x) == signf(float(bent["side"])):
				var up: Vector3 = w["up"]
				var axle := (base.basis * (w["axis"] as Vector3)).normalized()
				var fwd := axle.cross(up).normalized()
				var lean := Basis(fwd, float(bent["camber"]) * signf(side_x)) * Basis(up, 0.07 * sin(angle))
				t = Transform3D(lean, pc - lean * pc) * t
		(w["node"] as Node3D).transform = t
	if visual.has_meta("bars"):
		for b: Dictionary in visual.get_meta("bars"):
			(b["node"] as Node3D).transform = (b["base"] as Transform3D) * Transform3D(Basis(Vector3.UP, steer_angle), Vector3.ZERO)

## Phase 9a: world positions [left, right] of the handlebar grips of a motorbike visual (the LOD0 bar),
## or [] when the model has no handlebar node. The grip points are found once from the bar's meshes:
## the two ends along the bike's sideways axis, 4 cm in, kept in the bar's own frame so they turn with it.
static func grips(visual: Node3D) -> Array:
	if not visual.has_meta("bars"):
		return []
	var bars: Array = visual.get_meta("bars")
	if bars.is_empty():
		return []
	var h := (bars[0] as Dictionary)["node"] as Node3D
	if not h.is_inside_tree():
		return []
	if not h.has_meta("grips"):
		# Phase 9b: from the bar's vertices (9a used its bounding-box corners, which sit down at the
		# fork's foot, so the hands were pulled down and hung). The grip is the average of the
		# vertices within 4 cm of each end along the bike's sideways axis, moved 5 cm inwards.
		var inv := h.global_transform.affine_inverse()
		var side := (inv.basis * visual.global_transform.basis.x).normalized()
		var pts := PackedVector3Array()
		var stack: Array = [h]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			stack.append_array(n.get_children())
			if n is MeshInstance3D and (n as MeshInstance3D).mesh:
				var mi := n as MeshInstance3D
				var t := inv * mi.global_transform
				for si in mi.mesh.get_surface_count():
					var arr := mi.mesh.surface_get_arrays(si)
					var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					for v in vs:
						pts.append(t * v)
		var lo := INF
		var hi := -INF
		for v in pts:
			var k := v.dot(side)
			lo = minf(lo, k)
			hi = maxf(hi, k)
		var s_lo := Vector3.ZERO
		var s_hi := Vector3.ZERO
		var n_lo := 0
		var n_hi := 0
		for v in pts:
			var k := v.dot(side)
			if k < lo + 0.04:
				s_lo += v
				n_lo += 1
			elif k > hi - 0.04:
				s_hi += v
				n_hi += 1
		if hi - lo < 0.2 or n_lo == 0 or n_hi == 0:
			h.set_meta("grips", [])
		else:
			h.set_meta("grips", [s_lo / n_lo + side * 0.05, s_hi / n_hi - side * 0.05])
	var g: Array = h.get_meta("grips")
	if g.is_empty():
		return []
	return [h.global_transform * (g[0] as Vector3), h.global_transform * (g[1] as Vector3)]

static func _is_wheel(n: Node) -> bool:
	var low := String(n.name).to_lower()
	return low.contains("wheel") or low.begins_with("tire")

## Collects the model's wheels (a mesh or a group named Wheel*/Tire*), outermost match only.
## A match that holds all four wheels (Pride's "_WheelMesh": its box is long, not round) is split
## into its children, one wheel each; rolling it as one spun all four round the car's centre.
static func _find_wheels(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Node3D and _is_wheel(c):
			_add_wheel(c as Node3D, out, true)
		else:
			_find_wheels(c, out)

static func _add_wheel(group: Node3D, out: Array, may_split: bool) -> void:
	var ms: Array = []
	_meshes(group, ms)
	var wb := AABB()
	var first := true
	for mi: MeshInstance3D in ms:
		var box: AABB = (mi.get_aabb() if mi == group else _rel_xform(mi, group) * mi.get_aabb())
		wb = box if first else wb.merge(box)
		first = false
	if first:
		return
	var dims := [wb.size.x, wb.size.y, wb.size.z]
	dims.sort()
	if dims[2] > 1.6 * dims[1]:
		# not one round wheel: several wheels in one node, or a strip of details
		if may_split:
			for c in group.get_children():
				if c is Node3D:
					_add_wheel(c as Node3D, out, false)
		return
	# Axle = thinnest axis of the wheel's box, through its centre.
	var axis := Vector3.RIGHT
	if wb.size.y < wb.size.x and wb.size.y < wb.size.z:
		axis = Vector3.UP
	elif wb.size.z < wb.size.x and wb.size.z < wb.size.y:
		axis = Vector3.BACK
	out.append({"node": group, "base": group.transform, "axis": axis, "centre": wb.get_center()})
