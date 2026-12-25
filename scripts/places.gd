class_name Places
extends RefCounted
## v9.3 gate 3: the key places of the expanded map, each where tehran-landmarks.geojson puts it
## (game_x_1_5, game_z_1_5; read through assets/map/index.json). Simple code-built shapes, no logos.
## Places that are districts (Ekbatan, Punak, Sadeghieh, Apadana, Yaftabad, Tehransar) are names on the
## map and the HUD; Ekbatan's tall blocks come from tools/build_map.py.

const GRASS := Color(0.55, 0.68, 0.45)
## v9.5 gate B, the owner's positions (x east, z south)
## Phase 10j: the map is at 1:3 now (real places K = 5/3 further from Azadi Square than at 1:5).
const UNIV_GATE := Vector3(1710, 0, -180)
const TERMINAL := Vector3(-1080, 0, 289.3)   # Phase 9i: north of the runway (it stood on it)
const STADIUM := Vector3(-1881.7, 0, -913.3)
## the courier's drop, in front of the gate on the Enghelab Street side
const UNIV_DROP := Vector3(1710, 0, -153.3)

static func build(root: Node3D, index: Dictionary) -> Node3D:
	var all := Node3D.new()
	all.name = "Places"
	root.add_child(all)
	var streamer: Node = root.get("streamer")
	for l in index["landmarks"]:
		var p := Vector3(l["x"], 0, l["z"])
		var n: Node3D = null
		match String(l["id"]):
			"laleh_park":
				n = _park(80.0, 40, ParkModels.keep("laleh_park") + ParkModels.keep_trees("laleh_park"))
				ParkModels.add_park(n, "laleh_park")   # 10cg: the owner's park pack on the lawn
				ParkModels.add_park_trees(n, "laleh_park")   # 10cj: the owner's park trees
			"eram_park":   # Phase 10ap: the Ferris wheel and the lake of the owner's pack images
				n = _park(105.0, 60, [[ERAM_WHEEL, 26.0], [ERAM_LAKE, ERAM_LAKE_R + 10.0], [ERAM_SIGN, 10.0]] + ParkModels.keep("eram_park") + ParkModels.keep_trees("eram_park"))
				ParkModels.add_park(n, "eram_park")
				ParkModels.add_park_trees(n, "eram_park")
				var fw: Node3D = FerrisWheel.new()
				n.add_child(fw)
				fw.position = ERAM_WHEEL
				fw.rotation.y = 0.5
				n.add_child(_lake(ERAM_LAKE_R))
				(n.get_child(n.get_child_count() - 1) as Node3D).position = ERAM_LAKE
				n.add_child(_eram_front())   # Phase 10au: name sign and food kiosks by the lake
			# v9.5 gate B: the owner's models replace the code-built gate, stadium and terminal
			"univ_tehran":   # Phase 10h (owner: "like the real one"): Farzami's two concrete wings, built in code
				n = _ut_gate()
				Streamer.clear_zones.append([Vector2(UNIV_GATE.x, UNIV_GATE.z), Vector2(40, 24.5), PI])
			"science_research":   # Phase 10ar: campus after the owner's pack image 13
				n = _gate("دانشگاه علوم و تحقیقات", 30.0)
				_campus(n)
				Streamer.clear_zones.append([Vector2(p.x, p.z - 38.0), Vector2(34.0, 34.0), 0.0])
			"enghelab_sq": n = _square()
			"azadi_stadium": ModelsV2.place(all, streamer, "azadi_stadium", STADIUM, 0.0, true)
			"mehrabad_airport":
				n = _airport(index["airport"])
				ModelsV2.place(all, streamer, "mehrabad_terminal", TERMINAL, 0.0)
				var tw := _control_tower()   # Phase 10aq: the owner's pack image 05
				tw.position = ATC_TOWER
				n.add_child(tw)
			_: pass
		if n:
			n.name = "Place_" + String(l["id"])
			all.add_child(n)
			n.global_position = p if String(l["id"]) != "mehrabad_airport" else Vector3.ZERO
			if String(l["id"]) == "univ_tehran":
				n.global_position = UNIV_GATE
			if String(l["id"]) == "enghelab_sq":
				n.global_position = ENGHELAB   # Phase 10h: the real junction (the index point was 23 m east)
			_range(n, 700.0)
	# Phase 10as: the green overhead sign over Azadi Street (owner's pack image 03)
	var g := _azadi_gantry()
	g.name = "AzadiGantry"
	all.add_child(g)
	g.global_position = AZADI_GANTRY
	_range(g, 600.0)
	var ng := _navvab_gantry()   # Phase 10bc: owner's pack image 15
	ng.name = "NavvabGantry"
	all.add_child(ng)
	ng.global_position = NAVVAB_GANTRY
	_range(ng, 600.0)
	var mg := _mehrabad_gantry()   # Phase 10ax: owner's pack image 05
	mg.name = "MehrabadGantry"
	all.add_child(mg)
	mg.global_position = MEHRABAD_GANTRY
	_range(mg, 600.0)
	# Phase 10bm (owner's pack v7 images 23 and 25): green gantries over the Sattari and Hemmat expressways
	for eg in EXPWY_GANTRIES:
		var xg := _gantry(float(eg[3]), eg[4])
		xg.name = eg[0]
		all.add_child(xg)
		var u: Vector2 = eg[1]
		var bx := Vector3(u.x, 0, u.y)
		xg.global_transform = Transform3D(Basis(bx, Vector3.UP, bx.cross(Vector3.UP)), eg[2])
		_range(xg, 600.0)
	var bs := _book_stalls()   # Phase 10at: owner's pack images 02 and 17
	bs.name = "BookStalls"
	all.add_child(bs)
	_range(bs, 350.0)
	var yf := _yaftabad_furniture()   # Phase 10aw: owner's pack image 11
	yf.name = "YaftabadFurniture"
	all.add_child(yf)
	_range(yf, 300.0)
	var ek := _ekbatan_shops()   # Phase 10az: owner's pack image 04
	ek.name = "EkbatanShops"
	all.add_child(ek)
	_range(ek, 300.0)
	var pk := Node3D.new()   # Phase 10ba: owner's pack image 10
	pk.name = "PunakMall"
	all.add_child(pk)
	pk.add_child(_punak_mall())
	pk.add_child(_punak_totem())
	_range(pk, 700.0)
	Streamer.clear_zones.append(punak_clear_zone())
	var ap := _apadana()   # Phase 10bb: owner's pack image 12
	ap.name = "Apadana"
	all.add_child(ap)
	_range(ap, 300.0)
	for row in SHOP_ROWS:   # Phase 10bu: owner's pack v9 shop strips
		var sr := _shop_strip(row)
		all.add_child(sr)
		_range(sr, 300.0)
	var ep := _ekbatan_playground()   # Phase 10bq: owner's pack image 04
	ep.name = "EkbatanPlayground"
	all.add_child(ep)
	_range(ep, 300.0)
	all.add_child(MetroViaduct.new())   # Phase 10av: owner's pack image 16 (ranges set inside)
	Streamer.clear_zones.append(MetroViaduct.clear_zone())
	ParkModels.add_blocks(all)   # 10cg: the owner's neighbourhood blocks, after every clear zone is known
	ParkModels.add_boulevard_trees(all)   # 10cj: the owner's trees along some boulevards
	return all

## Phase 10at: book stalls on the north sidewalk of Enghelab Street by the University (owner's pack
## images 02 and 17): six tables piled with books under coloured canvas awnings, a line of warm bulbs
## along each awning and two "کتاب" signs. The sidewalk here runs from the asphalt's edge at z -58.3
## (read from the map tiles) to the buildings at z -63; the stalls stand at z -59.9 .. -61.5.
## All six in one mesh plus one bulb mesh and two signs: four draws in view, ~1.5k tris.
const STALL_XS := [1652.0, 1666.0, 1680.0, 1694.0, 1708.0, 1722.0]
const STALL_Z := -60.7
const AWNINGS := [Color(0.80, 0.22, 0.18), Color(0.16, 0.42, 0.62), Color(0.85, 0.62, 0.18), Color(0.22, 0.50, 0.30)]

static func _book_stalls() -> Node3D:
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bl := SurfaceTool.new()
	bl.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	n.add_child(body)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1357
	var wood := Color(0.42, 0.28, 0.17)
	for i in STALL_XS.size():
		var c := Vector3(STALL_XS[i], 0, STALL_Z)
		# table, front (towards the street, +z) slightly lower so the books show
		MeshKit.box(st, c + Vector3(-1.0, 0.0, -0.45), c + Vector3(1.0, 0.8, 0.45), wood)
		for row in 3:
			var z0 := -0.4 + row * 0.27
			var x := -0.95
			while x < 0.9:
				var w := rng.randf_range(0.12, 0.26)
				var h := rng.randf_range(0.04, 0.16) if row < 2 else rng.randf_range(0.18, 0.30)
				var col := Color.from_hsv(rng.randf(), rng.randf_range(0.35, 0.75), rng.randf_range(0.45, 0.9))
				MeshKit.box(st, c + Vector3(x, 0.8, z0), c + Vector3(x + w - 0.02, 0.8 + h, z0 + 0.22), col)
				x += w
		# posts and the awning, sloping down towards the street
		for px in [-1.05, 1.05]:
			for pz in [-0.55, 0.55]:
				MeshKit.box(st, c + Vector3(px - 0.03, 0, pz - 0.03), c + Vector3(px + 0.03, 2.3 if pz < 0.0 else 2.05, pz + 0.03), Color(0.3, 0.3, 0.32))
		var aw: Color = AWNINGS[i % AWNINGS.size()]
		var a0 := c + Vector3(-1.2, 2.35, -0.75)
		var a1 := c + Vector3(1.2, 2.35, -0.75)
		var a2 := c + Vector3(1.2, 2.05, 0.85)
		var a3 := c + Vector3(-1.2, 2.05, 0.85)
		MeshKit.quad(st, a0, a1, a2, a3, Vector3(0, 0.98, 0.19).normalized(), aw)
		MeshKit.quad(st, a3, a2, a1, a0, Vector3(0, -0.98, -0.19).normalized(), aw.darkened(0.3))
		MeshKit.quad(st, a3, a2, a2 + Vector3(0, -0.25, 0), a3 + Vector3(0, -0.25, 0), Vector3.BACK, aw)   # the valance
		# warm bulbs under the front edge
		for k in 6:
			var bp := c + Vector3(-1.0 + k * 0.4, 1.9, 0.8)
			MeshKit.box(bl, bp - Vector3(0.05, 0.05, 0.05), bp + Vector3(0.05, 0.05, 0.05), Color(1.0, 0.85, 0.55), false)
		_wall(body, Vector3(2.0, 0.8, 0.9), c + Vector3(0, 0.4, 0))
	n.add_child(MeshKit.mesh_instance(st, MeshKit.material(0.85)))
	var lamp := StandardMaterial3D.new()
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.vertex_color_use_as_albedo = true
	lamp.vertex_color_is_srgb = true
	var bulbs := MeshKit.mesh_instance(bl, lamp)
	bulbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(bulbs)
	var font: Font = load("res://fonts/Vazirmatn-Bold.ttf")
	for i in [1, 4]:
		var l := Label3D.new()
		l.name = "BookSign%d" % i
		l.text = "کتاب"
		l.font = font
		l.font_size = 64
		l.pixel_size = 0.008
		l.modulate = Color(1.0, 0.93, 0.75)
		l.outline_size = 10
		l.outline_modulate = Color(0.25, 0.08, 0.05)
		l.double_sided = false
		l.position = Vector3(STALL_XS[i], 2.15, STALL_Z + 1.0)
		n.add_child(l)
	return n

## Phase 10as: a green overhead direction sign over Azadi Street after the owner's pack image 03: two
## steel posts outside the asphalt (both carriageways and the service roads span z -27.3 .. -5 here, read
## from the map tiles), a lattice beam, a green panel with a white edge over each direction, the names in
## white Persian (east: Enghelab Square and the University; west: Azadi Square and Mehrabad).
## ~0.6k tris, four draws in view (steel, panels, two names).
const AZADI_GANTRY := Vector3(560.0, 0, -16.2)
const GANTRY_HALF := 13.8   # posts at z -2.4 and -30 (world)

static func _azadi_gantry() -> Node3D:
	return _gantry(GANTRY_HALF, [[-1.0, 5.6, 5.2, "میدان انقلاب\nدانشگاه تهران", "SignEast", 72, 0.014],
		[1.0, -5.6, 5.2, "میدان آزادی\nفرودگاه مهرآباد", "SignWest", 72, 0.014]])

## Phase 10ax: the green airport sign over the Lashgari expressway (owner's pack image 05). The two
## carriageways run from z 13.6 to 38.5 at x -870 (map tiles); the posts stand 2.5 m off the asphalt
## at z 11.1 and 41.0. Westbound traffic (heading for the airport) reads three panels, eastbound one.
const MEHRABAD_GANTRY := Vector3(-870.0, 0, 26.05)
const MEHRABAD_HALF := 14.95

## Phase 10bm: expressway gantries placed offline from the map tiles: a long straight piece of each road,
## a cut across it, every road the cut crosses within 45 m, posts 2.5 m outside the outermost asphalt
## and no building within 10 m along the road. [name, road direction (local +x), centre, half span, panels].
## Local z runs across the road (z = x cross up). Plain names on the panels, no titles.
const EXPWY_GANTRIES := [
	["SattariGantry", Vector2(0.21794, -0.97596), Vector3(-591.49, 0, -2259.66), 13.85,
		[[1.0, -6.0, 4.6, "بزرگراه همت\nHemmat Expwy", "SignA", 56, 0.012, ["up"]],
		[-1.0, 4.5, 4.6, "جنت‌آباد\nJannat Abad", "SignB", 56, 0.012, ["up"]]]],
	["HemmatGantry", Vector2(0.99989, 0.01509), Vector3(-1115.60, 0, -1973.50), 14.5,
		[[1.0, -6.5, 4.6, "بزرگراه ستاری\nSattari Expwy", "SignA", 56, 0.012, ["up"]],
		[-1.0, 4.5, 4.6, "بزرگراه چمران\nChamran Expwy", "SignB", 56, 0.012, ["up"]]]],
	# 10bq: pack v7 images 24 (Chamran) and 22 (Azadegan, the wide one: 46 m between the posts)
	["ChamranGantry", Vector2(0.03107, -0.99952), Vector3(1368.01, 0, -1297.24), 14.49,
		[[1.0, -6.0, 4.6, "بزرگراه همت\nHemmat Expwy", "SignA", 56, 0.012, ["up"]],
		[-1.0, 4.5, 4.6, "پارک ملت\nMellat Park", "SignB", 56, 0.012, ["up"]]]],
	["AzadeganGantry", Vector2(-0.89046, -0.45507), Vector3(-1813.5, 0, 1885.93), 23.06,
		[[1.0, -11.0, 5.2, "بزرگراه نواب\nNavvab Expwy", "SignA", 60, 0.013, ["up"]],
		[-1.0, 9.0, 5.2, "فرودگاه مهرآباد\nMehrabad Airport", "SignB", 60, 0.013, ["plane", "up"]]]],
	# 10bu: pack v9 image 43, over «بلوار خلیج فارس» (two roadways, 19 m between the posts)
	["KhalijFarsGantry", Vector2(0.17844, -0.98395), Vector3(-2201.88, 0, 1123.93), 9.57,
		[[1.0, 0.0, 4.6, "بزرگراه آزادگان\nAzadegan Expwy", "SignA", 56, 0.012, ["up"]]]],
]

static func _mehrabad_gantry() -> Node3D:
	# 10bi: plane and arrow symbols on the panels (pack image 05)
	return _gantry(MEHRABAD_HALF, [[1.0, -12.2, 2.35, "فرودگاه مهرآباد\nMehrabad Airport", "SignAirport", 48, 0.010, ["plane", "up"]],
		[1.0, -7.3, 2.35, "ترمینال ۱ و ۲\nTerminal 1 & 2", "SignTerminal", 48, 0.010, ["plane"]],
		[1.0, -2.4, 2.35, "پارک ارم\nEram Park", "SignEram", 48, 0.010, ["up"]],
		[-1.0, 7.5, 5.2, "میدان آزادی\nAzadi Square", "SignEast", 64, 0.013, ["up"]]])

## Phase 10bc: the green sign over the Navvab expressway (owner's pack image 15). The road runs north-
## south here; at z 560 its carriageways cover x 1244.7 .. 1272.0 (map tiles), so the gantry turns 90°
## (local z along world x) with posts at x 1242.2 and 1274.5, 2.5 m off the asphalt. Northbound traffic
## (east half) reads two panels, southbound one.
const NAVVAB_GANTRY := Vector3(1258.35, 0, 560.0)
const NAVVAB_HALF := 16.15

static func _navvab_gantry() -> Node3D:
	var g := _gantry(NAVVAB_HALF, [[-1.0, 11.0, 4.4, "خیابان آزادی\nAzadi St.", "SignNorthA", 56, 0.012],
		[-1.0, 2.0, 4.4, "میدان انقلاب\nEnghelab Sq.", "SignEast", 56, 0.012],
		[1.0, -7.5, 5.6, "بزرگراه نواب\nNavvab Expwy", "SignSouth", 64, 0.013]])
	g.rotation.y = PI * 0.5   # local z along world +x, local -x faces world +z (northbound drivers)
	return g

## An overhead steel gantry across a whole road: two posts at local z ±half, a lattice beam, and green
## panels with white borders. Each panel: [face x direction, centre z, half width, text, name, font size, pixel size].
## Eastbound traffic (driving +x) reads the faces looking -x, westbound the ones looking +x.
static func _gantry(half: float, panels: Array) -> Node3D:
	var n := Node3D.new()
	var steel := Color(0.62, 0.64, 0.66)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	n.add_child(body)
	for sz in [-1.0, 1.0]:
		var z: float = sz * half
		MeshKit.box(st, Vector3(-0.8, 0, z - 0.8), Vector3(0.8, 0.5, z + 0.8), Color(0.7, 0.68, 0.64))
		MeshKit.box(st, Vector3(-0.25, 0.5, z - 0.25), Vector3(0.25, 8.2, z + 0.25), steel)
		_wall(body, Vector3(1.6, 8.2, 1.6), Vector3(0, 4.1, z))
	for y in [6.4, 7.8]:
		MeshKit.box(st, Vector3(-0.15, y - 0.15, -half), Vector3(0.15, y + 0.15, half), steel)
	var z0 := -half
	while z0 < half - 0.1:   # the lattice between the two chords
		FerrisWheel._beam(st, Vector3(0, 6.4, z0), Vector3(0, 7.8, z0 + 1.4), 0.12, steel)
		z0 += 1.4
	n.add_child(MeshKit.mesh_instance(st, MeshKit.material(0.5, 0.6)))
	var ps := SurfaceTool.new()
	ps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green := Color(0.05, 0.42, 0.24)
	var white := Color(0.95, 0.95, 0.95)
	for side in panels:
		var fx: float = side[0]
		var cz: float = side[1]
		var hw: float = side[2]
		var x0 := fx * 0.25
		MeshKit.box(ps, Vector3(minf(x0, x0 + fx * 0.15), 5.6, cz - hw), Vector3(maxf(x0, x0 + fx * 0.15), 8.8, cz + hw), white)
		MeshKit.box(ps, Vector3(minf(x0, x0 + fx * 0.2), 5.75, cz - hw + 0.15), Vector3(maxf(x0, x0 + fx * 0.2), 8.65, cz + hw - 0.15), green)
		if side.size() > 7:
			_sign_icons(ps, fx, x0 + fx * 0.2, cz, hw, side[7], white)
	n.add_child(MeshKit.mesh_instance(ps, MeshKit.material(0.6)))
	var font: Font = load("res://fonts/Vazirmatn-Bold.ttf")
	for side in panels:
		var l := Label3D.new()
		l.name = side[4]
		l.text = side[3]
		l.font = font
		l.font_size = side[5]
		l.pixel_size = side[6]
		l.outline_size = 0
		l.modulate = Color(0.97, 0.97, 0.97)
		l.double_sided = false
		l.line_spacing = -6.0
		l.position = Vector3(float(side[0]) * 0.5, 7.45 if side.size() > 7 else 7.2, float(side[1]))   # 10bi: room for icons
		l.rotation.y = -PI * 0.5 if float(side[0]) < 0.0 else PI * 0.5   # face -x or +x
		n.add_child(l)
	return n

## Phase 10bi (owner's pack image 05): white symbols in the bottom strip of a green panel, drawn in the
## panel mesh (no new draw): "plane" (seen from above, nose up) and "up" (a straight-ahead arrow).
## face_x: the x of the green face; the symbols stand 3 cm proud of it.
static func _sign_icons(ps: SurfaceTool, fx: float, face_x: float, cz: float, hw: float, icons: Array, col: Color) -> void:
	var xa := minf(face_x, face_x + fx * 0.03)
	var xb := maxf(face_x, face_x + fx * 0.03)
	var n := icons.size()
	for i in n:
		var z := cz + (float(i) - (n - 1) * 0.5) * minf(1.3, hw * 0.8)
		var y := 6.25
		match String(icons[i]):
			"plane":
				MeshKit.box(ps, Vector3(xa, y - 0.30, z - 0.05), Vector3(xb, y + 0.32, z + 0.05), col)      # fuselage
				MeshKit.box(ps, Vector3(xa, y + 0.02, z - 0.34), Vector3(xb, y + 0.12, z + 0.34), col)      # wings
				MeshKit.box(ps, Vector3(xa, y + 0.07, z - 0.24), Vector3(xb, y + 0.16, z + 0.24), col)      # swept roots
				MeshKit.box(ps, Vector3(xa, y - 0.30, z - 0.15), Vector3(xb, y - 0.23, z + 0.15), col)      # tail
				MeshKit.box(ps, Vector3(xa, y + 0.32, z - 0.03), Vector3(xb, y + 0.36, z + 0.03), col)      # nose
			"up":
				MeshKit.box(ps, Vector3(xa, y - 0.32, z - 0.06), Vector3(xb, y + 0.12, z + 0.06), col)      # shaft
				for k in 4:   # stepped head, narrowing to the tip
					var w := 0.28 - k * 0.075
					MeshKit.box(ps, Vector3(xa, y + 0.10 + k * 0.06, z - w), Vector3(xb, y + 0.16 + k * 0.06, z + w), col)

static func _range(n: Node, end: float) -> void:
	if n is GeometryInstance3D and (n as GeometryInstance3D).visibility_range_end == 0.0:
		(n as GeometryInstance3D).visibility_range_end = end
	for c in n.get_children():
		_range(c, end)

static func _wall(body: StaticBody3D, size: Vector3, at: Vector3, yaw := 0.0) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	body.add_child(cs)

## Lawn disc, a footpath ring and round crowns of trees (one MultiMesh, no shadows from far).
const FerrisWheel := preload("res://scripts/ferris_wheel.gd")
const MetroViaduct := preload("res://scripts/metro_viaduct.gd")
const ERAM_WHEEL := Vector3(40.0, 0, -30.0)   # park-local, north-east part of the lawn
const ERAM_LAKE := Vector3(-30.0, 0, 25.0)
const ERAM_LAKE_R := 28.0

## Phase 10aw: Yaftabad's furniture shops after the owner's pack image 11: sofas and armchairs on rugs
## set out on the sidewalk of Abolfazl Babaei St. (the street through Yaftabad in the map tiles), each
## with a standing board, and two «مبلمان» signs. Spots picked from the tiles: 6 to 8.4 m from the
## street's middle (its asphalt ends at 5 m), each clear of every road and building box.
## One mesh for all, two labels: three draws in view, ~0.5k tris.
const YAFT_A := Vector2(-1108.0, 2254.3)
const YAFT_B := Vector2(-1029.7, 2134.7)
const YAFT_SPOTS := [[25.0, -1.0], [45.0, 1.0], [65.0, -1.0], [85.0, -1.0], [125.0, -1.0]]   # [metres from A, side]
const FABRICS := [Color(0.55, 0.20, 0.18), Color(0.30, 0.36, 0.48), Color(0.72, 0.62, 0.45), Color(0.28, 0.40, 0.30), Color(0.50, 0.45, 0.42)]

const YAFT_BOARDS := [[0, "مبلمان یافت‌آباد", Color(0.12, 0.12, 0.13)], [1, "مبلمان آزادی", Color(0.62, 0.10, 0.10)],
	[2, "مبلمان پارس", Color(0.10, 0.22, 0.50)], [4, "گالری مبلمان آنتیک", Color(0.30, 0.10, 0.10)]]
const YAFT_VAN := [107.0, 1.0, 6.8]   # [metres from A, side, metres from the centreline]

static func yaft_van() -> Transform3D:
	return street_xf(YAFT_A, YAFT_B, YAFT_VAN[0], YAFT_VAN[1], YAFT_VAN[2])

static func yaft_spot(i: int) -> Transform3D:
	var d := (YAFT_B - YAFT_A).normalized()
	var sp: Array = YAFT_SPOTS[i]
	var n := Vector2(float(sp[1]) * d.y, -float(sp[1]) * d.x)
	var p := YAFT_A + d * float(sp[0]) + n * 7.2
	var face := Vector3(-n.x, 0, -n.y)   # towards the street
	return Transform3D(Basis.looking_at(-face, Vector3.UP), Vector3(p.x, 0, p.y))

static func _yaftabad_furniture() -> Node3D:
	var n := Node3D.new()
	var all_st := SurfaceTool.new()
	all_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	n.add_child(body)
	for i in YAFT_SPOTS.size():
		var f: Color = FABRICS[i % FABRICS.size()]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# local frame: +z looks at the street
		MeshKit.box(st, Vector3(-1.7, 0.0, -0.9), Vector3(2.7, 0.02, 1.0), Color(0.60, 0.16, 0.14))   # rug
		MeshKit.box(st, Vector3(-1.1, 0.02, -0.45), Vector3(1.1, 0.45, 0.45), f)                    # sofa seat
		MeshKit.box(st, Vector3(-1.1, 0.45, -0.45), Vector3(1.1, 0.95, -0.2), f)                    # back
		for ax in [-1.1, 0.9]:
			MeshKit.box(st, Vector3(ax, 0.45, -0.45), Vector3(ax + 0.2, 0.65, 0.45), f.darkened(0.15))
		MeshKit.box(st, Vector3(1.5, 0.02, -0.4), Vector3(2.4, 0.45, 0.45), f.lightened(0.15))       # armchair
		MeshKit.box(st, Vector3(1.5, 0.45, -0.4), Vector3(2.4, 0.9, -0.18), f.lightened(0.15))
		MeshKit.box(st, Vector3(-1.75, 0.0, -0.5), Vector3(-1.65, 1.5, -0.4), Color(0.3, 0.3, 0.3))  # board post
		MeshKit.box(st, Vector3(-2.2, 1.0, -0.5), Vector3(-1.2, 1.6, -0.42), Color(0.95, 0.85, 0.30))
		var xf := yaft_spot(i)
		all_st.append_from(st.commit(), 0, xf)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(3.6, 0.9, 0.9)
		cs.shape = bs
		cs.transform = xf * Transform3D(Basis(), Vector3(0.6, 0.45, 0))
		body.add_child(cs)
	# Phase 10bd (rest of pack image 11): lit shop boards on two posts at the building side of four
	# displays (offline: 1.7 m or more off the building boxes), and a white pickup being loaded with a
	# sofa on the sidewalk by the kerb across the street (YAFT_VAN, its corners off the asphalt).
	var lit := SurfaceTool.new()
	lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var font: Font = load("res://fonts/Vazirmatn-Bold.ttf")
	var dark := Color(0.20, 0.21, 0.23)
	for b in YAFT_BOARDS:
		var bxf := yaft_spot(b[0])
		var bst := SurfaceTool.new()
		bst.begin(Mesh.PRIMITIVE_TRIANGLES)
		for px in [-1.45, 1.45]:
			MeshKit.box(bst, Vector3(px - 0.05, 0.0, -1.15), Vector3(px + 0.05, 2.5, -1.05), dark)
		MeshKit.box(bst, Vector3(-1.6, 2.5, -1.17), Vector3(1.6, 3.3, -1.03), b[2])
		all_st.append_from(bst.commit(), 0, bxf)
		var lst := SurfaceTool.new()
		lst.begin(Mesh.PRIMITIVE_TRIANGLES)
		MeshKit.box(lst, Vector3(-1.6, 3.3, -1.13), Vector3(1.6, 3.36, -1.0), Color(1.0, 0.86, 0.55))
		lit.append_from(lst.commit(), 0, bxf)
		var bl := Label3D.new()
		bl.name = "ShopBoard%d" % int(b[0])
		bl.text = b[1]
		bl.font = font
		bl.font_size = 48
		bl.pixel_size = 0.0075
		bl.modulate = Color(1.0, 0.92, 0.70)
		bl.outline_size = 0
		bl.double_sided = false
		bl.transform = bxf * Transform3D(Basis(), Vector3(0, 2.9, -1.02))
		n.add_child(bl)
	var vxf := yaft_van()
	var vs := SurfaceTool.new()
	vs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(0.92, 0.92, 0.90)
	MeshKit.box(vs, Vector3(-2.2, 0.45, -0.85), Vector3(2.2, 0.75, 0.85), white)                 # chassis
	MeshKit.box(vs, Vector3(1.1, 0.75, -0.85), Vector3(2.2, 1.85, 0.85), white)                  # cab
	MeshKit.box(vs, Vector3(1.75, 1.2, -0.82), Vector3(2.22, 1.75, 0.82), Color(0.15, 0.18, 0.22))   # windscreen
	for sz in [-0.85, 0.75]:
		MeshKit.box(vs, Vector3(-2.2, 0.75, sz), Vector3(1.1, 1.15, sz + 0.1), white)            # bed sides
	MeshKit.box(vs, Vector3(1.0, 0.75, -0.85), Vector3(1.1, 1.3, 0.85), white)
	for wx in [-1.4, 1.5]:
		for wz in [-0.9, 0.7]:
			MeshKit.box(vs, Vector3(wx - 0.33, 0.0, wz), Vector3(wx + 0.33, 0.66, wz + 0.2), Color(0.08, 0.08, 0.08))
	MeshKit.box(vs, Vector3(-2.25, 0.5, -0.8), Vector3(-2.2, 0.62, -0.55), Color(0.85, 0.15, 0.12))   # tail lights
	MeshKit.box(vs, Vector3(-2.25, 0.5, 0.55), Vector3(-2.2, 0.62, 0.8), Color(0.85, 0.15, 0.12))
	var beige := Color(0.80, 0.72, 0.58)
	MeshKit.box(vs, Vector3(-1.9, 0.75, -0.75), Vector3(0.0, 1.2, 0.7), beige)                   # sofa already on the bed
	MeshKit.box(vs, Vector3(-1.9, 1.2, -0.75), Vector3(0.0, 1.7, -0.5), beige)
	MeshKit.box(vs, Vector3(-3.6, 0.0, -0.6), Vector3(-2.4, 0.42, 0.6), beige.darkened(0.1))     # armchair waiting behind the tailgate
	MeshKit.box(vs, Vector3(-3.6, 0.42, -0.6), Vector3(-3.35, 0.85, 0.6), beige.darkened(0.1))
	all_st.append_from(vs.commit(), 0, vxf)
	var vcs := CollisionShape3D.new()
	var vbs := BoxShape3D.new()
	vbs.size = Vector3(4.4, 1.8, 1.8)
	vcs.shape = vbs
	vcs.transform = vxf * Transform3D(Basis(), Vector3(0, 0.9, 0))
	body.add_child(vcs)
	var van_mark := Node3D.new()
	van_mark.name = "LoadingVan"
	van_mark.transform = vxf
	n.add_child(van_mark)
	# Phase 10bj (rest of pack image 11): two workers standing at the armchair behind the tailgate,
	# about to lift it onto the bed, and a third standing on the bed by the cab, facing them.
	# Rigged passers-by models, frozen in their idle pose (no per-frame cost but the skin), on the
	# sidewalk side of the van (local -x is behind it, so off the asphalt like the armchair).
	for w in [[Vector3(-4.15, 0, -0.35), -PI * 0.5, "npc_worker"], [Vector3(-4.15, 0, 0.40), -PI * 0.5, "npc_teen"],
			[Vector3(0.55, 0.75, 0.0), PI * 0.5, "npc_business"]]:
		var wp := Person.new()
		wp.name = "YaftWorker"
		n.add_child(wp)
		wp.build({"model": w[2]})
		wp.transform = vxf * Transform3D(Basis(Vector3.UP, float(w[1])), w[0])
	n.add_child(MeshKit.mesh_instance(all_st, MeshKit.material(0.9)))
	var lm := MeshKit.mesh_instance(lit, MeshKit.plain(Color(1.0, 0.86, 0.55), 0.6, 0.0, Color(1.0, 0.80, 0.45)))
	lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(lm)
	for i in [0, 3]:
		var l := Label3D.new()
		l.name = "FurnitureSign%d" % i
		l.text = "مبلمان"
		l.font = font
		l.font_size = 48
		l.pixel_size = 0.009
		l.modulate = Color(0.15, 0.10, 0.05)
		l.outline_size = 0
		l.double_sided = false
		l.transform = yaft_spot(i) * Transform3D(Basis(), Vector3(-1.7, 1.3, -0.41))
		n.add_child(l)
	return n

## A spot on a straight street from a to b: d metres from a, off metres to one side (side ±1 as in
## yaft_spot), its local +z turned to face the street.
static func street_xf(a: Vector2, b: Vector2, d: float, side: float, off: float) -> Transform3D:
	var u := (b - a).normalized()
	var nv := Vector2(side * u.y, -side * u.x)
	var p := a + u * d + nv * off
	var face := Vector3(-nv.x, 0, -nv.y)
	return Transform3D(Basis.looking_at(-face, Vector3.UP), Vector3(p.x, 0, p.y))

## Phase 10az: Ekbatan's shop strip after the owner's pack image 04, on the east sidewalk of «صنایع
## هواپیمایی» along the west edge of Ekbatan: fruit stands with crates of oranges, apples, pomegranates
## and greens, and lit shop boards on two posts at the building side (supermarket, bakery with a bread
## rack, pharmacy). Spots picked offline from the map tiles: 6.1 .. 7.7 m from the centreline (asphalt
## ends at 5 m, the first building at about 9 m), every corner at least 0.6 m off any road and 0.3 m off
## any building box. One mesh, one lit mesh and three labels: five draws in view, to 300 m.
const EKB_A := Vector2(-1028.7, -147.3)
const EKB_B := Vector2(-1041.7, -617.3)
const EKB_SPOTS := [[30.0, 1], [43.0, 0], [56.0, 2], [82.0, 3], [95.0, 0], [121.0, 1]]   # [metres from A, 0 fruit / 1 market / 2 bakery / 3 pharmacy]
const EKB_SIGNS := {1: ["سوپرمارکت گلستان", Color(0.55, 0.10, 0.10)], 2: ["نانوایی بربری", Color(0.45, 0.25, 0.08)], 3: ["داروخانه اکباتان", Color(0.06, 0.40, 0.22)]}

static func ekb_spot(i: int) -> Transform3D:
	return street_xf(EKB_A, EKB_B, float(EKB_SPOTS[i][0]), -1.0, 6.85)

static func _fruit_stand(st: SurfaceTool, x: float) -> void:
	var wood := Color(0.50, 0.34, 0.20)
	MeshKit.box(st, Vector3(x - 1.2, 0.0, -0.6), Vector3(x + 1.2, 0.7, 0.6), wood)
	var fruit := [Color(0.95, 0.55, 0.10), Color(0.80, 0.12, 0.12), Color(0.60, 0.08, 0.15), Color(0.35, 0.62, 0.20), Color(0.95, 0.80, 0.25)]
	for row in 2:   # two stepped rows of crates, the back one higher
		var z0 := 0.0 if row == 0 else -0.55
		var y0 := 0.7 if row == 0 else 0.95
		for k in 4:
			var cx := x - 1.1 + 0.55 * k
			MeshKit.box(st, Vector3(cx, y0, z0), Vector3(cx + 0.5, y0 + 0.18, z0 + 0.5), Color(0.72, 0.58, 0.38))
			MeshKit.box(st, Vector3(cx + 0.04, y0 + 0.18, z0 + 0.04), Vector3(cx + 0.46, y0 + 0.27, z0 + 0.46), fruit[(k + row * 2) % fruit.size()])
	MeshKit.box(st, Vector3(x - 1.2, 0.7, -0.6), Vector3(x + 1.2, 0.95, -0.05), wood)   # the raised back step

## Phase 10bq-c: a striped canvas awning (shop awnings from the plan): 3 m wide, from y0 at the shop
## front (z -0.85) sloping down and out to 1.95 m over the sidewalk, with a short scalloped valance.
static func _awning(st: SurfaceTool, y0: float, a: Color, b: Color) -> void:
	var n := Vector3(0, 0.85 / 1.45, 1.0).normalized()
	for k in 10:
		var x0 := -1.5 + 0.3 * k
		var c: Color = a if k % 2 == 0 else b
		var p := [Vector3(x0, y0, -0.85), Vector3(x0 + 0.3, y0, -0.85), Vector3(x0 + 0.3, 1.95, 0.6), Vector3(x0, 1.95, 0.6)]
		MeshKit.quad(st, p[0], p[1], p[2], p[3], n, c)
		MeshKit.quad(st, p[1], p[0], p[3], p[2], -n, c.darkened(0.35))
		MeshKit.box(st, Vector3(x0, 1.72, 0.58), Vector3(x0 + 0.3, 1.95, 0.62), c)   # valance
	for px in [-1.48, 1.48]:   # thin side arms
		FerrisWheel._beam(st, Vector3(px, y0, -0.85), Vector3(px, 1.95, 0.6), 0.02, Color(0.25, 0.25, 0.27))

static func _ekbatan_shops() -> Node3D:
	var n := Node3D.new()
	var all_st := SurfaceTool.new()
	all_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lit := SurfaceTool.new()
	lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	n.add_child(body)
	var font: Font = load("res://fonts/Vazirmatn-Bold.ttf")
	var dark := Color(0.20, 0.21, 0.23)
	for i in EKB_SPOTS.size():
		var kind: int = EKB_SPOTS[i][1]
		var xf := ekb_spot(i)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# local frame: +z looks at the street, the building side is -z (0.85 m back is the board line)
		if kind == 0 or kind == 1:
			_fruit_stand(st, 0.0)
		# 10bq-c: an awning over each shop front; a stand with no board gets it a little higher
		var aw: Array = [[Color(0.85, 0.20, 0.15), Color(0.95, 0.93, 0.88)], [Color(0.10, 0.45, 0.25), Color(0.95, 0.93, 0.88)], [Color(0.90, 0.60, 0.10), Color(0.95, 0.93, 0.88)], [Color(0.12, 0.35, 0.65), Color(0.95, 0.93, 0.88)]][kind]
		_awning(st, 2.6 if kind == 0 else 2.3, aw[0], aw[1])
		if kind == 2:   # bread rack: a slanted wire rack with flat barbari loaves
			MeshKit.box(st, Vector3(-0.9, 0.0, -0.4), Vector3(0.9, 0.8, 0.3), Color(0.60, 0.62, 0.64))
			for k in 3:
				MeshKit.box(st, Vector3(-0.85, 0.8 + 0.12 * k, -0.35 + 0.2 * k), Vector3(0.85, 0.84 + 0.12 * k, -0.1 + 0.2 * k), Color(0.82, 0.60, 0.30))
		if kind >= 1:
			var col: Color = EKB_SIGNS[kind][1]
			for px in [-1.35, 1.35]:
				MeshKit.box(st, Vector3(px - 0.05, 0.0, -0.9), Vector3(px + 0.05, 2.4, -0.8), dark)
			MeshKit.box(st, Vector3(-1.5, 2.4, -0.92), Vector3(1.5, 3.2, -0.78), col)
			var lst := SurfaceTool.new()
			lst.begin(Mesh.PRIMITIVE_TRIANGLES)
			MeshKit.box(lst, Vector3(-1.5, 2.33, -0.88), Vector3(1.5, 2.4, -0.74), Color(1.0, 0.86, 0.55))   # warm light strip under the board
			lit.append_from(lst.commit(), 0, xf)
			var l := Label3D.new()
			l.name = "EkbatanSign%d" % kind
			l.text = EKB_SIGNS[kind][0]
			l.font = font
			l.font_size = 48
			l.pixel_size = 0.0085
			l.modulate = Color(1.0, 0.97, 0.90)
			l.outline_size = 0
			l.double_sided = false
			l.transform = xf * Transform3D(Basis(), Vector3(0, 2.8, -0.77))
			n.add_child(l)
		all_st.append_from(st.commit(), 0, xf)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.4, 1.0, 1.3)
		cs.shape = bs
		cs.transform = xf * Transform3D(Basis(), Vector3(0, 0.5, -0.15))
		body.add_child(cs)
	n.add_child(MeshKit.mesh_instance(all_st, MeshKit.material(0.85)))
	var lm := MeshKit.mesh_instance(lit, MeshKit.plain(Color(1.0, 0.86, 0.55), 0.6, 0.0, Color(1.0, 0.80, 0.45)))
	lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(lm)
	return n

## Phase 10bu (owner's pack v9, south Tehran, images 41, 42 and 45): shop strips on «ابوذر», «بریانک»
## and the street by «امامزاده حسن» (only the street and its shops; no religious building or name, by
## the project rule), in the Ekbatan style: four stalls 13 m apart on the sidewalk, each with a striped
## awning, a lit board where it has a name, and fruit crates or a goods table. Spots found offline from
## the map tiles (every corner at least 0.6 m off any road and 0.3 m off any building). Per strip one
## mesh, one lit mesh and up to three labels, to 300 m.
## [A, B, side, metres off the centreline, metres from A to the first stall, [[kind, board, colour], ..],
##  10bv: metres from A to a bus stop (the owner's street kit), its metres off the centreline]
## kind 0 fruit stand without a board, 1 fruit stand with a board, 4 goods table with a board
const SHOP_ROWS := [
	["AbuzarShops", Vector2(1185.3, 1512.0), Vector2(989.3, 1580.7), 1.0, 7.0, 71.0, [
		[1, "میوه و تره‌بار", Color(0.10, 0.45, 0.20)], [4, "آجیل و خشکبار", Color(0.55, 0.30, 0.08)],
		[0, "", Color()], [4, "لوازم خانگی", Color(0.12, 0.30, 0.60)]], 120.0, 6.8],
	["BeryanakShops", Vector2(1278.0, 959.3), Vector2(1066.3, 943.7), -1.0, 7.0, 161.0, [
		[4, "نانوایی سنگکی", Color(0.45, 0.25, 0.08)], [0, "", Color()],
		[4, "خرازی", Color(0.50, 0.12, 0.35)], [1, "سبزی‌فروشی", Color(0.10, 0.40, 0.18)]], 206.0, 6.8],
	["SouthShops", Vector2(825.3, 1214.7), Vector2(927.3, 1206.7), -1.0, 7.0, 44.0, [
		[4, "لبنیات", Color(0.15, 0.35, 0.60)], [1, "میوه‌فروشی", Color(0.10, 0.45, 0.20)],
		[4, "کبابی", Color(0.60, 0.12, 0.10)], [0, "", Color()]], 89.0, 7.1],
]

static func _goods_table(st: SurfaceTool) -> void:
	var wood := Color(0.45, 0.30, 0.18)
	MeshKit.box(st, Vector3(-1.1, 0.0, -0.5), Vector3(1.1, 0.75, 0.45), wood)
	var goods := [Color(0.85, 0.70, 0.40), Color(0.60, 0.35, 0.15), Color(0.90, 0.88, 0.80), Color(0.30, 0.45, 0.70)]
	for k in 4:
		var cx := -1.0 + 0.52 * k
		MeshKit.box(st, Vector3(cx, 0.75, -0.35), Vector3(cx + 0.44, 0.95, 0.3), goods[k])

static func _shop_strip(row: Array) -> Node3D:
	var n := Node3D.new()
	n.name = row[0]
	var a: Vector2 = row[1]
	var b: Vector2 = row[2]
	var all_st := SurfaceTool.new()
	all_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lit := SurfaceTool.new()
	lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	n.add_child(body)
	var font: Font = load("res://fonts/Vazirmatn-Bold.ttf")
	var dark := Color(0.20, 0.21, 0.23)
	var stalls: Array = row[6]
	var awn := [Color(0.85, 0.20, 0.15), Color(0.10, 0.45, 0.25), Color(0.90, 0.60, 0.10), Color(0.12, 0.35, 0.65)]
	for i in stalls.size():
		var kind: int = stalls[i][0]
		var xf := street_xf(a, b, float(row[5]) + 13.0 * i, float(row[3]), float(row[4]))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if kind == 4:
			_goods_table(st)
		else:
			_fruit_stand(st, 0.0)
		_awning(st, 2.6 if kind == 0 else 2.3, awn[i % awn.size()], Color(0.95, 0.93, 0.88))
		if kind != 0:
			for px in [-1.35, 1.35]:
				MeshKit.box(st, Vector3(px - 0.05, 0.0, -0.9), Vector3(px + 0.05, 2.4, -0.8), dark)
			MeshKit.box(st, Vector3(-1.5, 2.4, -0.92), Vector3(1.5, 3.2, -0.78), stalls[i][2])
			var lst := SurfaceTool.new()
			lst.begin(Mesh.PRIMITIVE_TRIANGLES)
			MeshKit.box(lst, Vector3(-1.5, 2.33, -0.88), Vector3(1.5, 2.4, -0.74), Color(1.0, 0.86, 0.55))
			lit.append_from(lst.commit(), 0, xf)
			var l := Label3D.new()
			l.name = "%sSign%d" % [row[0], i]
			l.text = stalls[i][1]
			l.font = font
			l.font_size = 48
			l.pixel_size = 0.0085
			l.modulate = Color(1.0, 0.97, 0.90)
			l.outline_size = 0
			l.double_sided = false
			l.transform = xf * Transform3D(Basis(), Vector3(0, 2.8, -0.77))
			n.add_child(l)
		all_st.append_from(st.commit(), 0, xf)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.4, 1.0, 1.3)
		cs.shape = bs
		cs.transform = xf * Transform3D(Basis(), Vector3(0, 0.5, -0.15))
		body.add_child(cs)
	if row.size() > 8:
		_bus_stop(n, body, street_xf(a, b, float(row[7]), float(row[3]), float(row[8])), font)
	n.add_child(MeshKit.mesh_instance(all_st, MeshKit.material(0.85)))
	var lm := MeshKit.mesh_instance(lit, MeshKit.plain(Color(1.0, 0.86, 0.55), 0.6, 0.0, Color(1.0, 0.80, 0.45)))
	lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(lm)
	return n

## 10bv: the owner's street kit bus stop (tehran-streets-models 09_prop_bus_stop: glass back on its -x,
## open on +x, 6.3 m long on z), turned so its open side looks at the street, with a «ایستگاه اتوبوس»
## label on its blue sign. Spot found offline (0.5 m off the asphalt, 0.3 m off the buildings).
static var _bus_scene: PackedScene
static func _bus_stop(n: Node3D, body: StaticBody3D, xf: Transform3D, font: Font) -> void:
	if _bus_scene == null:
		_bus_scene = load("res://assets/models_v2/props/bus_stop.glb")
	if _bus_scene == null:
		return
	var turn := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO)
	var bs := _bus_scene.instantiate() as Node3D
	bs.transform = xf * turn
	n.add_child(bs)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 2.6, 6.3)
	cs.shape = box
	cs.transform = xf * turn * Transform3D(Basis(), Vector3(-0.9, 1.3, 0))   # the glass back only
	body.add_child(cs)
	var l := Label3D.new()
	l.text = "ایستگاه اتوبوس"
	l.font = font
	l.font_size = 40
	l.pixel_size = 0.006
	l.outline_size = 0
	l.modulate = Color(1, 1, 1)
	l.transform = xf * turn * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.12, 2.2, -3.2))
	n.add_child(l)

## Phase 10ba: Punak Shopping Center after the owner's pack image 10: a three-storey mall on the west
## side of «بلوار عدل شمالی» near Punak's centre (40 m along the street, 24 m deep, front 10 m from the
## centreline), glass shop fronts glowing warm on every floor, an entrance canopy, a dark name band
## «مجتمع تجاری پونک / PUNAK SHOPPING CENTER» with a mountain mark, and a tall blue «پونک» totem on the
## sidewalk. A rotated clear zone takes the two map blocks off the lot; no road crosses it (offline
## check: the nearest asphalt is 4 m away). ~300 tris, four draws in view, to 700 m.
const PUNAK_A := Vector2(-174.7, -2543.3)
const PUNAK_B := Vector2(-178.7, -2395.3)
const PUNAK_D := 122.0   # metres from A to the middle of the front
const PUNAK_TOTEM_D := 96.0

static func punak_clear_zone() -> Array:
	var u := (PUNAK_B - PUNAK_A).normalized()
	var c := street_xf(PUNAK_A, PUNAK_B, PUNAK_D, -1.0, 22.0).origin
	return [Vector2(c.x, c.z), Vector2(21.0, 13.0), -atan2(u.y, u.x)]

static func _punak_mall() -> Node3D:
	var n := Node3D.new()
	n.transform = street_xf(PUNAK_A, PUNAK_B, PUNAK_D, -1.0, 10.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lit := SurfaceTool.new()
	lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := Color(0.86, 0.82, 0.74)
	var dark := Color(0.16, 0.17, 0.19)
	# local frame: +z looks at the street, the front is at z 0, the back at z -24
	MeshKit.box(st, Vector3(-20, 0, -24), Vector3(20, 15, -0.6), stone)
	for f in 3:
		var y0 := 0.4 + 5.0 * f
		MeshKit.box(lit, Vector3(-18.5, y0, -0.62), Vector3(18.5, y0 + 3.8, -0.5), Color(1.0, 1.0, 1.0))   # shop glass
		MeshKit.box(st, Vector3(-20, y0 + 3.8, -0.6), Vector3(20, y0 + 4.4, 0.2), stone.darkened(0.1))       # floor slab
		for k in 7:   # mullions
			var mx := -18.5 + 37.0 * k / 6.0
			MeshKit.box(st, Vector3(mx - 0.12, y0, -0.6), Vector3(mx + 0.12, y0 + 3.8, -0.35), dark)
	var shop_cols := [Color(0.75, 0.15, 0.15), Color(0.10, 0.30, 0.60), Color(0.85, 0.60, 0.10), Color(0.15, 0.50, 0.30), Color(0.55, 0.20, 0.50), Color(0.10, 0.45, 0.55)]
	for k in 6:   # ground-floor shop boards above the glass
		var sx := -18.0 + 6.1 * k
		MeshKit.box(st, Vector3(sx, 3.35, -0.5), Vector3(sx + 5.4, 4.1, -0.3), shop_cols[k])
	MeshKit.box(st, Vector3(-4.5, 4.2, -0.6), Vector3(4.5, 4.6, 3.0), dark)                               # entrance canopy
	for cx in [-4.2, 4.2]:
		MeshKit.box(st, Vector3(cx - 0.1, 0, 2.7), Vector3(cx + 0.1, 4.2, 2.9), dark)
	MeshKit.box(st, Vector3(-16, 15, -1.2), Vector3(16, 18.5, -0.4), dark)                                 # name band on the roof edge
	var gold := Color(0.95, 0.72, 0.30)
	MeshKit.tri(lit, Vector3(10.8, 15.5, -0.38), Vector3(14.8, 15.5, -0.38), Vector3(12.8, 18.0, -0.38), Vector3(0, 0, 1), gold)   # mountain mark
	MeshKit.tri(lit, Vector3(13.2, 15.5, -0.37), Vector3(15.6, 15.5, -0.37), Vector3(14.4, 17.0, -0.37), Vector3(0, 0, 1), gold)
	MeshKit.box(lit, Vector3(-16, 14.9, -0.42), Vector3(16, 15.05, -0.3), gold)                           # light line under the band
	n.add_child(MeshKit.mesh_instance(st, MeshKit.material(0.8)))
	var glow := MeshKit.mesh_instance(lit, MeshKit.plain(Color(1.0, 0.85, 0.60), 0.3, 0.0, Color(0.95, 0.70, 0.40)))
	glow.name = "MallGlass"
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(glow)
	var body := StaticBody3D.new()
	n.add_child(body)
	_wall(body, Vector3(40, 15, 23.4), Vector3(0, 7.5, -12.3))
	var font: Font = load("res://fonts/Vazirmatn-Bold.ttf")
	var l := Label3D.new()
	l.name = "MallName"
	l.text = "مجتمع تجاری پونک\nPUNAK SHOPPING CENTER"
	l.font = font
	l.font_size = 96
	l.pixel_size = 0.018
	l.line_spacing = -10.0
	l.modulate = Color(1.0, 0.95, 0.85)
	l.outline_size = 0
	l.double_sided = false
	l.position = Vector3(-2.0, 16.75, -0.36)
	n.add_child(l)
	return n

static func _punak_totem() -> Node3D:
	var n := Node3D.new()
	n.transform = street_xf(PUNAK_A, PUNAK_B, PUNAK_TOTEM_D, -1.0, 7.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshKit.box(st, Vector3(-0.15, 0, -0.15), Vector3(0.15, 1.2, 0.15), Color(0.2, 0.2, 0.22))
	MeshKit.box(st, Vector3(-0.8, 1.2, -0.2), Vector3(0.8, 6.4, 0.2), Color(0.10, 0.18, 0.40))
	MeshKit.tri(st, Vector3(-0.6, 2.0, 0.21), Vector3(0.6, 2.0, 0.21), Vector3(0.0, 3.0, 0.21), Vector3(0, 0, 1), Color(0.92, 0.94, 0.98))   # mountain
	n.add_child(MeshKit.mesh_instance(st, MeshKit.material(0.6)))
	var body := StaticBody3D.new()
	n.add_child(body)
	_wall(body, Vector3(1.6, 6.4, 0.4), Vector3(0, 3.2, 0))
	var l := Label3D.new()
	l.name = "TotemName"
	l.text = "پونک"
	l.font = load("res://fonts/Vazirmatn-Bold.ttf")
	l.font_size = 96
	l.pixel_size = 0.010
	l.modulate = Color(1, 1, 1)
	l.outline_size = 0
	l.double_sided = false
	l.position = Vector3(0, 5.3, 0.22)
	n.add_child(l)
	return n

## Phase 10bb: Apadana after the owner's pack image 12, on the west side of «برادران رحمانی» inside
## Apadana: a children's playground on the open lot 9 .. 23 m from the centreline (swings, a red slide,
## a seesaw, two benches on a rubber mat) and, on the sidewalk in front of the shops, café tables with
## chairs, a chalkboard and lit boards «کافه» and «سوپرمارکت آپادانا» over a fruit stand. All spots
## checked offline against the map tiles (sidewalk corners 0.6 m off the asphalt and 0.3 m off the
## buildings; the lot at least 2.4 m clear of both). One mesh, one lit mesh, two labels: four draws, to 300 m.
const APA_A := Vector2(-212.7, -347.7)
const APA_B := Vector2(-210.9, -295.3)
const APA_SPOTS := [[7.0, 0], [12.0, 1], [18.5, 2]]   # [metres from A, 0 café table / 1 café board+table / 2 market]
const APA_PLAY := [39.0, 16.0]   # [metres from A, metres from the centreline]

static func apa_spot(i: int) -> Transform3D:
	return street_xf(APA_A, APA_B, float(APA_SPOTS[i][0]), -1.0, 6.85)

static func _cafe_table(st: SurfaceTool, x: float) -> void:
	var metal := Color(0.22, 0.22, 0.24)
	MeshKit.box(st, Vector3(x - 0.05, 0, -0.05), Vector3(x + 0.05, 0.72, 0.05), metal)
	MeshKit.box(st, Vector3(x - 0.4, 0.72, -0.4), Vector3(x + 0.4, 0.76, 0.4), Color(0.55, 0.38, 0.22))
	for cx in [-0.75, 0.75]:   # a chair each side
		MeshKit.box(st, Vector3(x + cx - 0.22, 0.44, -0.22), Vector3(x + cx + 0.22, 0.48, 0.22), Color(0.30, 0.22, 0.16))
		MeshKit.box(st, Vector3(x + cx - 0.03, 0, -0.03), Vector3(x + cx + 0.03, 0.44, 0.03), metal)
		var bx: float = x + cx + (0.2 if cx > 0 else -0.24)
		MeshKit.box(st, Vector3(bx, 0.48, -0.22), Vector3(bx + 0.04, 0.95, 0.22), Color(0.30, 0.22, 0.16))

static func _apadana() -> Node3D:
	var n := Node3D.new()
	var all_st := SurfaceTool.new()
	all_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lit := SurfaceTool.new()
	lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	n.add_child(body)
	var font: Font = load("res://fonts/Vazirmatn-Bold.ttf")
	var dark := Color(0.20, 0.21, 0.23)
	for i in APA_SPOTS.size():
		var kind: int = APA_SPOTS[i][1]
		var xf := apa_spot(i)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if kind <= 1:
			_cafe_table(st, -0.5)
		if kind == 1:   # chalkboard A-frame by the kerb
			MeshKit.box(st, Vector3(1.0, 0.0, 0.3), Vector3(1.6, 1.1, 0.36), Color(0.10, 0.12, 0.11))
			MeshKit.box(st, Vector3(0.96, 0.0, 0.26), Vector3(1.64, 1.14, 0.3), Color(0.45, 0.30, 0.18))
		if kind == 2:
			_fruit_stand(st, 0.0)
		if kind >= 1:
			var col := Color(0.30, 0.18, 0.10) if kind == 1 else Color(0.12, 0.12, 0.13)
			for px in [-1.35, 1.35]:
				MeshKit.box(st, Vector3(px - 0.05, 0.0, -0.9), Vector3(px + 0.05, 2.4, -0.8), dark)
			MeshKit.box(st, Vector3(-1.5, 2.4, -0.92), Vector3(1.5, 3.2, -0.78), col)
			var lst := SurfaceTool.new()
			lst.begin(Mesh.PRIMITIVE_TRIANGLES)
			MeshKit.box(lst, Vector3(-1.5, 2.33, -0.88), Vector3(1.5, 2.4, -0.74), Color(1.0, 0.86, 0.55))
			lit.append_from(lst.commit(), 0, xf)
			var l := Label3D.new()
			l.name = "ApadanaSign%d" % kind
			l.text = "کافه" if kind == 1 else "سوپرمارکت آپادانا"
			l.font = font
			l.font_size = 48
			l.pixel_size = 0.0085
			l.modulate = Color(1.0, 0.85, 0.45)
			l.outline_size = 0
			l.double_sided = false
			l.transform = xf * Transform3D(Basis(), Vector3(0, 2.8, -0.77))
			n.add_child(l)
		all_st.append_from(st.commit(), 0, xf)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.4, 1.0, 1.2)
		cs.shape = bs
		cs.transform = xf * Transform3D(Basis(), Vector3(0, 0.5, -0.1))
		body.add_child(cs)
	# the playground; local +z looks at the street, the lot spans x ±8, z ±6
	var pxf := street_xf(APA_A, APA_B, float(APA_PLAY[0]), -1.0, float(APA_PLAY[1]))
	var ps := _playground_mesh(dark)
	all_st.append_from(ps.commit(), 0, pxf)
	for c in [[Vector3(-4.0, 1.3, -2.0), Vector3(4.6, 2.6, 2.0)], [Vector3(0.0, 0.95, -3.4), Vector3(1.2, 1.9, 1.0)]]:
		var pcs := CollisionShape3D.new()
		var pbs := BoxShape3D.new()
		pbs.size = c[1]
		pcs.shape = pbs
		pcs.transform = pxf * Transform3D(Basis(), c[0])
		body.add_child(pcs)
	var mi := MeshKit.mesh_instance(all_st, MeshKit.material(0.85))
	mi.name = "ApadanaMesh"
	n.add_child(mi)
	var lm := MeshKit.mesh_instance(lit, MeshKit.plain(Color(1.0, 0.86, 0.55), 0.6, 0.0, Color(1.0, 0.80, 0.45)))
	lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(lm)
	return n

## Phase 10bq: the playground of pack image 12 as its own mesh (lawn 16 x 12 m, local +z to the street),
## shared by Apadana and Ekbatan.
static func _playground_mesh(dark: Color) -> SurfaceTool:
	var ps := SurfaceTool.new()
	ps.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshKit.box(ps, Vector3(-8, 0.0, -6), Vector3(8, 0.05, 6), Color(0.45, 0.62, 0.35))      # lawn
	MeshKit.box(ps, Vector3(-6.5, 0.05, -4.5), Vector3(1.5, 0.08, 3.0), Color(0.62, 0.22, 0.18))   # rubber mat
	var steel := Color(0.85, 0.65, 0.15)
	for sx in [-6.0, -2.0]:   # swing A-frames
		for dz in [-0.9, 0.9]:
			FerrisWheel._beam(ps, Vector3(sx, 0.08, -2.0 + dz), Vector3(sx, 2.6, -2.0), 0.07, steel)
	FerrisWheel._beam(ps, Vector3(-6.0, 2.6, -2.0), Vector3(-2.0, 2.6, -2.0), 0.07, steel)
	for cx in [-5.0, -3.0]:   # two seats on chains
		FerrisWheel._beam(ps, Vector3(cx - 0.2, 2.6, -2.0), Vector3(cx - 0.2, 0.55, -2.0), 0.02, dark)
		FerrisWheel._beam(ps, Vector3(cx + 0.2, 2.6, -2.0), Vector3(cx + 0.2, 0.55, -2.0), 0.02, dark)
		MeshKit.box(ps, Vector3(cx - 0.25, 0.5, -2.12), Vector3(cx + 0.25, 0.55, -1.88), Color(0.15, 0.35, 0.70))
	# slide: ladder to a platform and a red chute down toward the street
	MeshKit.box(ps, Vector3(-0.5, 0.08, -3.8), Vector3(0.5, 1.8, -3.0), Color(0.20, 0.45, 0.75))
	MeshKit.box(ps, Vector3(-0.55, 1.8, -3.85), Vector3(0.55, 1.9, -2.95), Color(0.95, 0.75, 0.15))
	var chute := [Vector3(-0.35, 1.85, -2.95), Vector3(0.35, 1.85, -2.95), Vector3(0.35, 0.3, 0.6), Vector3(-0.35, 0.3, 0.6)]
	MeshKit.quad(ps, chute[0], chute[1], chute[2], chute[3], Vector3(0, 0.9, 0.4).normalized(), Color(0.85, 0.15, 0.12))
	MeshKit.quad(ps, chute[1], chute[0], chute[3], chute[2], Vector3(0, -0.9, -0.4).normalized(), Color(0.70, 0.12, 0.10))
	# seesaw
	MeshKit.box(ps, Vector3(3.8, 0.05, 1.0), Vector3(4.2, 0.45, 1.4), dark)
	MeshKit.box(ps, Vector3(2.2, 0.45, 1.1), Vector3(5.8, 0.52, 1.3), Color(0.15, 0.55, 0.30))
	for bx in [-6.0, 4.0]:   # benches facing the play area
		MeshKit.box(ps, Vector3(bx, 0.42, 4.6), Vector3(bx + 1.8, 0.47, 5.1), Color(0.50, 0.34, 0.20))
		MeshKit.box(ps, Vector3(bx, 0.47, 5.05), Vector3(bx + 1.8, 0.9, 5.12), Color(0.50, 0.34, 0.20))
		MeshKit.box(ps, Vector3(bx + 0.1, 0.05, 4.7), Vector3(bx + 1.7, 0.42, 5.0), dark)
	return ps

static func _playground_shapes(body: StaticBody3D, pxf: Transform3D) -> void:
	for c in [[Vector3(-4.0, 1.3, -2.0), Vector3(4.6, 2.6, 2.0)], [Vector3(0.0, 0.95, -3.4), Vector3(1.2, 1.9, 1.0)]]:
		var pcs := CollisionShape3D.new()
		var pbs := BoxShape3D.new()
		pbs.size = c[1]
		pcs.shape = pbs
		pcs.transform = pxf * Transform3D(Basis(), c[0])
		body.add_child(pcs)

## Phase 10bq (owner's pack image 04): the same playground in an open lot inside Ekbatan by Hegmataneh 2,
## found offline: 10.8 m off the nearest asphalt and clear of the tower blocks. One mesh, to 300 m.
const EKB_PLAY := Vector3(-942.0, 0, -157.0)

static func _ekbatan_playground() -> Node3D:
	var n := Node3D.new()
	var body := StaticBody3D.new()
	n.add_child(body)
	var pxf := Transform3D(Basis(), EKB_PLAY)
	var all_st := SurfaceTool.new()
	all_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	all_st.append_from(_playground_mesh(Color(0.20, 0.21, 0.23)).commit(), 0, pxf)
	_playground_shapes(body, pxf)
	var mi := MeshKit.mesh_instance(all_st, MeshKit.material(0.85))
	mi.name = "EkbatanPlaygroundMesh"
	n.add_child(mi)
	return n

## Phase 10au: Eram Park's front after the owner's pack images 05 and 14: a lit name sign «پارک ارم»
## on two stone piers at the south edge of the lawn, and four food kiosks on the lake's south shore,
## each with a lit sign strip and a name (آش، بستنی، چای، ذرت). Park-local; ~0.4k tris, about eight
## draws in view (stone, kiosks, lit strips, five labels), to 350 m.
## F3 (owner delegated): the sign moved from the south lawn edge (no road there) to the park's entrance on
## the main road beside it. Read offline from assets/map/t_*.json: the only street along the park's edge
## is «بلوار پرویز دهداری» on the west-south-west side; at 200 degrees, 110 m from the park centre the spot
## is 6.3 m off its asphalt and 33 m from the nearest building. The sign faces the boulevard (ERAM_SIGN_YAW
## turns its front, +z, outward).
const ERAM_SIGN := Vector3(-103.37, 0, 37.62)   # park-local: 110 m at 200 degrees
const ERAM_SIGN_YAW := -1.2217                   # its +z toward (cos 200, 0, -sin 200) = (-0.94, 0, 0.34)
const KIOSK_NAMES := ["آش", "بستنی", "چای", "ذرت"]

static func _eram_front() -> Node3D:
	var n := Node3D.new()
	n.name = "EramFront"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lit := SurfaceTool.new()
	lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	n.add_child(body)
	var stone := Color(0.80, 0.76, 0.68)
	# the name sign: two piers and a dark panel between them, a warm lit edge under the letters
	# F3: the sign is built round the origin and placed by the "EramSign" holder (place and turn)
	var sign_st := SurfaceTool.new()
	sign_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sign_lit := SurfaceTool.new()
	sign_lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var holder := Node3D.new()
	holder.name = "EramSign"
	holder.position = ERAM_SIGN
	holder.rotation.y = ERAM_SIGN_YAW
	n.add_child(holder)
	var sbody := StaticBody3D.new()
	holder.add_child(sbody)
	var s0 := Vector3.ZERO
	for sx in [-5.5, 5.5]:
		MeshKit.box(sign_st, s0 + Vector3(sx - 0.7, 0, -0.7), s0 + Vector3(sx + 0.7, 4.2, 0.7), stone)
		_wall(sbody, Vector3(1.4, 4.2, 1.4), s0 + Vector3(sx, 2.1, 0))
	MeshKit.box(sign_st, s0 + Vector3(-4.8, 2.0, -0.25), s0 + Vector3(4.8, 3.9, 0.25), Color(0.12, 0.16, 0.14))
	MeshKit.box(sign_lit, s0 + Vector3(-4.6, 2.05, 0.26), s0 + Vector3(4.6, 2.15, 0.3), Color(1.0, 0.80, 0.45), false)
	# kiosks on the lake's south shore, facing away from the water (+z)
	for i in KIOSK_NAMES.size():
		var c := ERAM_LAKE + Vector3(-18.0 + i * 12.0, 0, ERAM_LAKE_R + 6.0)
		MeshKit.box(st, c + Vector3(-1.6, 0, -1.3), c + Vector3(1.6, 2.6, 1.3), Color(0.93, 0.91, 0.86))
		MeshKit.box(st, c + Vector3(-1.8, 2.6, -1.5), c + Vector3(1.8, 2.85, 1.7), Color(0.55, 0.32, 0.20))
		MeshKit.box(lit, c + Vector3(-1.4, 1.0, 1.3), c + Vector3(1.4, 2.0, 1.34), Color(1.0, 0.86, 0.6), false)   # lit window
		MeshKit.box(lit, c + Vector3(-1.75, 2.85, 1.55), c + Vector3(1.75, 3.45, 1.7), Color(0.95, 0.42, 0.20) if i % 2 == 0 else Color(0.25, 0.60, 0.85), false)
		_wall(body, Vector3(3.2, 2.6, 2.6), c + Vector3(0, 1.3, 0))
	var stone_mi := MeshKit.mesh_instance(st, MeshKit.material(0.85))
	n.add_child(stone_mi)
	var lamp := StandardMaterial3D.new()
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.vertex_color_use_as_albedo = true
	lamp.vertex_color_is_srgb = true
	var lit_mi := MeshKit.mesh_instance(lit, lamp)
	lit_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(lit_mi)
	holder.add_child(MeshKit.mesh_instance(sign_st, MeshKit.material(0.85)))
	var sign_lit_mi := MeshKit.mesh_instance(sign_lit, lamp)
	sign_lit_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(sign_lit_mi)
	var font: Font = load("res://fonts/Vazirmatn-Bold.ttf")
	var name_l := Label3D.new()
	name_l.name = "EramName"
	name_l.text = "پارک ارم"
	name_l.font = font
	name_l.font_size = 96
	name_l.pixel_size = 0.014
	name_l.modulate = Color(1.0, 0.86, 0.55)
	name_l.outline_size = 0
	name_l.double_sided = false
	name_l.position = s0 + Vector3(0, 2.95, 0.3)
	holder.add_child(name_l)
	for i in KIOSK_NAMES.size():
		var l := Label3D.new()
		l.text = KIOSK_NAMES[i]
		l.font = font
		l.font_size = 64
		l.pixel_size = 0.009
		l.modulate = Color(1, 1, 1)
		l.outline_size = 0
		l.double_sided = false
		l.position = ERAM_LAKE + Vector3(-18.0 + i * 12.0, 3.15, ERAM_LAKE_R + 7.75)
		n.add_child(l)
	for c in n.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).visibility_range_end = 350.0
	return n

## Phase 10ap: a still lake (a dark, glossy blue disc a little over the lawn) with a stone edge.
static func _lake(r: float) -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge := SurfaceTool.new()
	edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Vector3(0, 0.06, 0)
	const SEG := 40
	for k in SEG:
		var a0 := TAU * k / SEG
		var a1 := TAU * (k + 1) / SEG
		var d0 := Vector3(cos(a0), 0, -sin(a0))
		var d1 := Vector3(cos(a1), 0, -sin(a1))
		MeshKit.tri(st, c, c + d0 * r, c + d1 * r, Vector3.UP, Color(1, 1, 1))
		MeshKit.quad(edge, c + d0 * r + Vector3(0, 0.12, 0), c + d1 * r + Vector3(0, 0.12, 0), c + d1 * (r + 1.2) + Vector3(0, 0.12, 0),
			c + d0 * (r + 1.2) + Vector3(0, 0.12, 0), Vector3.UP, Color(0.72, 0.68, 0.62))
	var water := MeshKit.mesh_instance(st, MeshKit.plain(Color(0.10, 0.22, 0.32), 0.08, 0.6))
	water.name = "Lake"
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rim := MeshKit.mesh_instance(edge, MeshKit.material(0.85))
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.add_child(rim)
	return water

static func _park(r: float, trees: int, keep_clear: Array = []) -> Node3D:
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Vector3(0, 0.035, 0)
	for k in 48:
		var a0 := TAU * k / 48.0
		var a1 := TAU * (k + 1) / 48.0
		MeshKit.tri(st, c, c + Vector3(cos(a0), 0, -sin(a0)) * r, c + Vector3(cos(a1), 0, -sin(a1)) * r, Vector3.UP, GRASS)
	var lgm := MeshKit.ground_mat("muse_grass", 6.0, 0.95, false)
	lgm.set_shader_parameter("patchy", true)   # v9.5 A5
	lgm.set_shader_parameter("lift", 1.18)
	var lawn := MeshKit.mesh_instance(st, lgm)
	n.add_child(lawn)
	Streamer.map_twin(lawn, Streamer.MAP_GRASS)
	# Phase 10c: the park's trees are the city's chenar (crossed crown cards on a bark trunk), as on the
	# streets; they were green spheres hanging 2.5 m over the lawn with no trunk (owner: balloons).
	var rng := RandomNumberGenerator.new()
	rng.seed = int(r * 7.0)
	var body := StaticBody3D.new()
	n.add_child(body)
	var list: Array = []
	for i in trees:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * (r - 8.0)
		var p := Vector3(cos(a) * d, 0, sin(a) * d)
		var blocked := false
		for kc: Array in keep_clear:   # 10ap: no tree in the wheel or the lake
			if p.distance_to(kc[0]) < float(kc[1]):
				blocked = true
		if blocked:
			continue
		list.append(City.tree_variant(rng, p, 0.55, 0.85))
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.4
		cy.height = 4.0
		cs.shape = cy
		cs.position = p + Vector3(0, 2.0, 0)
		body.add_child(cs)
	for part in [["Crowns", Streamer._fx.get("near", null), 0.0, 260.0], ["Trunks", Streamer._fx.get("trunk", null), 0.0, 110.0]]:
		var mesh: Mesh = part[1] if part[1] != null else (City._tree_mesh() if part[0] == "Crowns" else City._trunk_mesh())
		var mmi := MultiMeshInstance3D.new()
		mmi.name = part[0]
		mmi.multimesh = City.tree_multimesh(mesh, list)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = part[3]
		n.add_child(mmi)
	return n

## A campus gate: two tall concrete leaves and a slab over them, the name in Persian above.
static func _gate(title: String, width: float) -> Node3D:
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.93, 0.90, 0.84)
	var body := StaticBody3D.new()
	n.add_child(body)
	for s in [-1.0, 1.0]:
		var x: float = s * width * 0.5
		MeshKit.box(st, Vector3(x - 2.0, 0, -2.5), Vector3(x + 2.0, 16.0, 2.5), col)
		_wall(body, Vector3(4.0, 16.0, 5.0), Vector3(x, 8.0, 0))
	MeshKit.box(st, Vector3(-width * 0.5 - 2.0, 16.0, -3.0), Vector3(width * 0.5 + 2.0, 18.5, 3.0), col)
	# campus lawn behind the gate
	MeshKit.quad(st, Vector3(-width, 0.03, -6), Vector3(width, 0.03, -6), Vector3(width, 0.03, -70), Vector3(-width, 0.03, -70), Vector3.UP, GRASS)
	n.add_child(MeshKit.mesh_instance(st, MeshKit.tex_mat("muse_travertine", 3.0, 0.7)))
	var l := Label3D.new()
	l.text = title
	l.font = load("res://fonts/Vazirmatn-Bold.ttf")
	l.font_size = 96
	l.pixel_size = 0.03
	l.outline_size = 16
	l.position = Vector3(0, 21.0, 0)
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.visibility_range_end = 400.0
	n.add_child(l)
	return n

## Phase 10h: the University of Tehran main gate (Kourosh Farzami, 1965-69): two exposed-concrete
## wings, the halves of a pointed arch pulled apart (or an open book), each of three thin layered
## plates of falling height; the wing's inner edge rises from the passage and leans in towards the
## centre, the outer edge sweeps up from the ground. Real height about 7.8 m, each wing about 9.7 m
## wide; here at the owner's model's size (14.3 m high, 13 m middle passage), like the other landmarks.
const UT_H := 14.3
static func _ut_gate() -> Node3D:
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var conc := Color(0.82, 0.80, 0.76)
	var body := StaticBody3D.new()
	n.add_child(body)
	for side: float in [-1.0, 1.0]:
		for layer in 3:
			var h := UT_H * (1.0 - 0.13 * layer)
			var foot_in := 6.5 + 0.9 * layer      # inner foot, at the passage
			var foot_out := 17.5 - 1.6 * layer    # outer foot
			var tip := 2.2 + 1.2 * layer          # the tip leans in over the passage
			var z0 := -2.6 + 2.0 * layer
			var z1 := z0 + 0.55
			var prev_i := Vector2.ZERO
			var prev_o := Vector2.ZERO
			const K := 14
			for k in K + 1:
				var t := float(k) / K
				var xi := foot_in + (tip - foot_in) * pow(t, 2.2)          # inner edge: up, then in
				var xo := foot_out + (tip - foot_out) * pow(t, 0.55)       # outer edge: sweeps up fast
				var y := h * t
				var pi := Vector2(side * xi, y)
				var po := Vector2(side * xo, y)
				if k > 0:
					for zz: float in [z0, z1]:
						var nrm := Vector3(0, 0, -1 if zz == z0 else 1)
						MeshKit.quad(st, Vector3(prev_i.x, prev_i.y, zz), Vector3(prev_o.x, prev_o.y, zz), Vector3(po.x, po.y, zz), Vector3(pi.x, pi.y, zz), nrm, conc)
					# the two edges as thin walls so the plate reads solid from the side
					MeshKit.quad(st, Vector3(prev_i.x, prev_i.y, z0), Vector3(pi.x, pi.y, z0), Vector3(pi.x, pi.y, z1), Vector3(prev_i.x, prev_i.y, z1), Vector3(-side, 0, 0), Color(0.74, 0.72, 0.68))
					MeshKit.quad(st, Vector3(prev_o.x, prev_o.y, z0), Vector3(po.x, po.y, z0), Vector3(po.x, po.y, z1), Vector3(prev_o.x, prev_o.y, z1), Vector3(side, 0.3, 0), Color(0.78, 0.76, 0.72))
				prev_i = pi
				prev_o = po
		# low base under each wing and its collision
		MeshKit.box(st, Vector3(minf(side * 6.0, side * 18.0), 0, -3.0), Vector3(maxf(side * 6.0, side * 18.0), 0.35, 2.6), Color(0.70, 0.68, 0.64))
		_wall(body, Vector3(11.0, UT_H, 6.0), Vector3(side * 12.0, UT_H * 0.5, 0))
	n.add_child(MeshKit.mesh_instance(st, MeshKit.tex_mat("muse_travertine", 3.0, 0.7)))
	return n

## Phase 10h (owner, build 178: "Enghelab Square does not exist"): the old plaza stood on Enghelab
## Street 23 m east of the junction, a grass disc on the asphalt with a column in the carriageway.
## Now at the real junction (Enghelab/Azadi x Kargar, ENGHELAB): the roads stay open and the four
## corners become paved plazas with planters and lamps, a white abstract sculpture of three rising
## fins on the north-east corner (our own design, no symbols), and the square's name over it.
## The buildings on the corners are cleared (one clear zone).
const ENGHELAB := Vector3(1601.7, 0, -45)
const ENG_ROAD := Vector2(12.0, 15.0)   # half widths of the junction's road corridor (x: Kargar, z: Azadi)
static var square_trees: Array = []   # 10ay: square-local tree spots (smoke reads them)
static func _square() -> Node3D:
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := Color(0.88, 0.85, 0.80)
	var lawn := GRASS
	var body := StaticBody3D.new()
	n.add_child(body)
	const P := 26.0   # plaza size
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var x0: float = sx * ENG_ROAD.x
			var z0: float = sz * ENG_ROAD.y
			var a := Vector3(minf(x0, x0 + sx * P), 0.0, minf(z0, z0 + sz * P))
			var b := Vector3(maxf(x0, x0 + sx * P), 0.16, maxf(z0, z0 + sz * P))
			MeshKit.box(st, a, b, stone)   # a raised paved corner (16 cm kerb)
			# a round planter with a lawn top, set back from the corner
			var pc := Vector3(x0 + sx * P * 0.62, 0, z0 + sz * P * 0.62)
			if sx < 0.0 or sz < 0.0:   # 10ay: the SE corner has the fountain instead
				MeshKit.box(st, pc - Vector3(3.2, 0, 3.2), pc + Vector3(3.2, 0.55, 3.2), Color(0.80, 0.77, 0.72))
				MeshKit.box(st, pc - Vector3(2.8, -0.55, 2.8), pc + Vector3(2.8, 0.60, 2.8), lawn)
				_wall(body, Vector3(6.4, 0.6, 6.4), pc + Vector3(0, 0.3, 0))
			# two lamp posts on the kerb line
			for t in [0.25, 0.75]:
				var lp := Vector3(x0 + sx * 1.2, 0, z0 + sz * P * t)
				MeshKit.box(st, lp - Vector3(0.12, 0, 0.12), lp + Vector3(0.12, 6.0, 0.12), Color(0.25, 0.27, 0.30))
				MeshKit.box(st, lp + Vector3(-0.35, 6.0, -0.35), lp + Vector3(0.35, 6.3, 0.35), Color(0.95, 0.92, 0.80))
	# Phase 10ae (owner: "like the real one"): the real square is a big signalled junction, so the
	# invented sculpture gives way to what stands there: traffic lights on the four corners, two metro
	# entrances (NE, SW), the shared-taxi stand for Azadi (NW) and a newspaper kiosk (SE). All in the
	# one mesh above (one draw call); three short-range labels.
	var dark := Color(0.18, 0.19, 0.21)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			# traffic light on the corner, its head facing the traffic that comes along Kargar
			var tp := Vector3(sx * (ENG_ROAD.x + 1.0), 0.16, sz * (ENG_ROAD.y + 1.0))
			MeshKit.box(st, tp - Vector3(0.1, 0, 0.1), tp + Vector3(0.1, 4.2, 0.1), dark)
			var hp := tp + Vector3(0, 3.0, 0)
			MeshKit.box(st, hp - Vector3(0.22, 0, 0.22), hp + Vector3(0.22, 1.2, 0.22), dark)
			# task 11: the lamps are TrafficLights' (lit by the junction's cycle): here only their dark
			# visors, toward Kargar (z) and toward Azadi Street (x)
			var face: float = -sz * 0.23
			var face_x: float = -sx * 0.23
			for i in 3:
				var lc := Color(0.10, 0.10, 0.11)
				var c := hp + Vector3(0, 1.0 - 0.38 * i, face)
				MeshKit.box(st, c - Vector3(0.13, 0.13, 0.02), c + Vector3(0.13, 0.13, 0.02), lc)
				var cx := hp + Vector3(face_x, 1.0 - 0.38 * i, 0)
				MeshKit.box(st, cx - Vector3(0.02, 0.13, 0.13), cx + Vector3(0.02, 0.13, 0.13), lc)
			_wall(body, Vector3(0.3, 4.2, 0.3), tp + Vector3(0, 2.1, 0))
	var labels: Array = []
	for corner in [Vector2(1.0, -1.0), Vector2(-1.0, 1.0)]:
		# metro entrance: a stair well with low walls, steps going down (drawn as dark bands) and a canopy
		var m := Vector3(corner.x * (ENG_ROAD.x + P * 0.40), 0.16, corner.y * (ENG_ROAD.y + P * 0.30))
		MeshKit.box(st, m - Vector3(2.0, 0, 4.2), m + Vector3(2.0, 0.02, 4.2), Color(0.30, 0.30, 0.32))
		for k in 7:
			var zz := -3.6 + 1.1 * k
			MeshKit.box(st, m + Vector3(-1.7, 0.02, zz), m + Vector3(1.7, 0.04, zz + 0.5), Color(0.12, 0.12, 0.13))
		for side in [-1.0, 1.0]:
			MeshKit.box(st, m + Vector3(side * 2.0 - 0.15, 0, -4.2), m + Vector3(side * 2.0 + 0.15, 1.0, 4.2), Color(0.78, 0.75, 0.70))
			_wall(body, Vector3(0.3, 1.0, 8.4), m + Vector3(side * 2.0, 0.5, 0))
			for zz in [-4.0, 4.0]:
				var pp := m + Vector3(side * 2.0, 1.0, zz)
				MeshKit.box(st, pp - Vector3(0.08, 0, 0.08), pp + Vector3(0.08, 2.0, 0.08), dark)
		MeshKit.box(st, m - Vector3(2.4, -3.0, 4.6), m + Vector3(2.4, 3.15, 4.6), Color(0.55, 0.62, 0.66))
		MeshKit.box(st, m + Vector3(-2.45, 3.15, -4.65), m + Vector3(2.45, 3.45, 4.65), Color(0.10, 0.35, 0.65))
		MeshKit.box(st, m + Vector3(-2.0, 0, -4.2), m + Vector3(2.0, 1.0, -3.9), Color(0.78, 0.75, 0.70))   # closed back end
		_wall(body, Vector3(4.0, 1.0, 0.3), m + Vector3(0, 0.5, -4.05))
		labels.append(["مترو انقلاب", m + Vector3(0, 4.2, 0)])
	# shared-taxi stand for Azadi on the NW corner: a shelter, a bench and the line's sign
	var tx := Vector3(-(ENG_ROAD.x + 3.0), 0.16, -(ENG_ROAD.y + P * 0.55))
	MeshKit.box(st, tx - Vector3(1.0, 0, 3.0), tx + Vector3(-0.8, 2.6, 3.0), Color(0.80, 0.82, 0.84))
	MeshKit.box(st, tx + Vector3(-1.2, 2.6, -3.2), tx + Vector3(1.4, 2.8, 3.2), Color(0.95, 0.78, 0.15))
	MeshKit.box(st, tx + Vector3(-0.8, 0, -2.2), tx + Vector3(-0.3, 0.45, 2.2), Color(0.45, 0.32, 0.20))
	for zz in [-3.0, 3.0]:
		MeshKit.box(st, tx + Vector3(1.2, 0, zz - 0.06), tx + Vector3(1.32, 2.6, zz + 0.06), dark)
	_wall(body, Vector3(0.3, 2.6, 6.0), tx + Vector3(-0.9, 1.3, 0))
	labels.append(["تاکسی آزادی", tx + Vector3(0, 3.5, 0)])
	# newspaper kiosk on the SE corner
	var ks := Vector3(ENG_ROAD.x + P * 0.35, 0.16, ENG_ROAD.y + 5.0)
	MeshKit.box(st, ks - Vector3(1.6, 0, 1.2), ks + Vector3(1.6, 2.5, 1.2), Color(0.20, 0.45, 0.35))
	MeshKit.box(st, ks + Vector3(-1.8, 2.5, -1.6), ks + Vector3(1.8, 2.7, 1.6), Color(0.85, 0.83, 0.78))
	MeshKit.box(st, ks + Vector3(-1.4, 0.9, -1.25), ks + Vector3(1.4, 1.9, -1.2), Color(0.92, 0.90, 0.85))
	_wall(body, Vector3(3.2, 2.5, 2.4), ks + Vector3(0, 1.25, 0))
	# Phase 10ay (owner's pack image 02): a round stone fountain on the SE plaza in place of its planter,
	# and plane trees only on the plazas' outer edges along the streets, never in the junction itself
	# (owner, earlier: no trees in the middle of the square).
	var fc := Vector3(ENG_ROAD.x + P * 0.62, 0.16, ENG_ROAD.y + P * 0.62)
	_fountain(n, st, body, fc)
	var trees: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 1602
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var x0: float = sx * ENG_ROAD.x
			var z0: float = sz * ENG_ROAD.y
			for t in [0.86, 0.97]:   # along the Kargar kerb and along the Azadi/Enghelab kerb, far end only
				trees.append(Vector3(x0 + sx * 1.8, 0.16, z0 + sz * P * t))
				trees.append(Vector3(x0 + sx * P * t, 0.16, z0 + sz * 1.8))
	square_trees = trees
	var tlist: Array = []
	for tp: Vector3 in trees:
		tlist.append(City.tree_variant(rng, tp, 0.6, 0.8))
		var tcs := CollisionShape3D.new()
		var tcy := CylinderShape3D.new()
		tcy.radius = 0.4
		tcy.height = 4.0
		tcs.shape = tcy
		tcs.position = tp + Vector3(0, 2.0, 0)
		body.add_child(tcs)
	for part in [["SquareCrowns", Streamer._fx.get("near", null), 260.0], ["SquareTrunks", Streamer._fx.get("trunk", null), 110.0]]:
		var tmesh: Mesh = part[1] if part[1] != null else (City._tree_mesh() if part[0] == "SquareCrowns" else City._trunk_mesh())
		var mmi := MultiMeshInstance3D.new()
		mmi.name = part[0]
		mmi.multimesh = City.tree_multimesh(tmesh, tlist)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = part[2]
		n.add_child(mmi)
	n.add_child(MeshKit.mesh_instance(st, MeshKit.tex_mat("muse_travertine", 3.0, 0.7)))
	var fb := load("res://fonts/Vazirmatn-Bold.ttf")
	for lb in labels:
		var t := Label3D.new()
		t.text = lb[0]
		t.font = fb
		t.font_size = 64
		t.pixel_size = 0.02
		t.outline_size = 12
		t.position = lb[1]
		t.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		t.visibility_range_end = 120.0
		n.add_child(t)
	var sc := Vector3(ENG_ROAD.x + P * 0.40, 0.16, -ENG_ROAD.y - P * 0.30)
	var l := Label3D.new()
	l.text = "میدان انقلاب"
	l.font = load("res://fonts/Vazirmatn-Bold.ttf")
	l.font_size = 96
	l.pixel_size = 0.03
	l.outline_size = 16
	l.position = sc + Vector3(0, 7.0, 0)
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.visibility_range_end = 400.0
	n.add_child(l)
	Streamer.clear_zones.append([Vector2(ENGHELAB.x, ENGHELAB.z), ENG_ROAD + Vector2(P + 4.0, P + 4.0), 0.0])
	return n

## Phase 10ay: a round fountain (owner's pack image 02): a stone basin 5 m across the rim with water,
## a two-tier centre bowl and white jets (one translucent spray mesh). Stone goes into the square's
## mesh; water and spray add two draws while the square is in view (~600 tris).
static func _fountain(n: Node3D, st: SurfaceTool, body: StaticBody3D, c: Vector3) -> void:
	var rimc := Color(0.86, 0.83, 0.77)
	var o := Vector3(c.x, 0, c.z)
	_ring(st, 5.0, c.y, 5.0, c.y + 0.6, rimc, 24, o)
	_ring(st, 4.5, c.y + 0.6, 4.5, c.y, rimc, 24, o)
	_ring(st, 5.0, c.y + 0.6, 4.5, c.y + 0.6, rimc, 24, o)
	_ring(st, 0.7, c.y, 0.5, c.y + 1.6, rimc, 10, o)        # pedestal
	_ring(st, 0.5, c.y + 1.6, 2.0, c.y + 1.9, rimc, 16, o)   # lower bowl
	_disc_cap(st, 2.0, c.y + 1.9, true, rimc, 16, o)
	_ring(st, 0.3, c.y + 1.9, 0.25, c.y + 2.9, rimc, 8, o)
	_ring(st, 0.25, c.y + 2.9, 1.0, c.y + 3.1, rimc, 12, o)  # upper bowl
	_disc_cap(st, 1.0, c.y + 3.1, true, rimc, 12, o)
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 5.0
	cy.height = 0.6
	cs.shape = cy
	cs.position = c + Vector3(0, 0.3, 0)
	body.add_child(cs)
	var wst := SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	_disc_cap(wst, 4.5, c.y + 0.45, true, Color(1, 1, 1), 24, o)
	_disc_cap(wst, 1.9, c.y + 1.95, true, Color(1, 1, 1), 16, o)
	_disc_cap(wst, 0.95, c.y + 3.15, true, Color(1, 1, 1), 12, o)
	var water := MeshKit.mesh_instance(wst, MeshKit.plain(Color(0.20, 0.42, 0.52), 0.05, 0.4))
	water.name = "FountainWater"
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(water)
	var sst := SurfaceTool.new()
	sst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(0.92, 0.96, 1.0)
	_ring(sst, 0.18, c.y + 3.1, 0.05, c.y + 5.2, white, 8, o)   # the centre jet
	_ring(sst, 0.05, c.y + 5.2, 0.9, c.y + 3.2, white, 10, o)   # falling back over the top bowl
	_ring(sst, 1.0, c.y + 3.1, 1.9, c.y + 1.95, white, 14, o)   # the curtain from the upper into the lower bowl
	_ring(sst, 2.0, c.y + 1.9, 3.0, c.y + 0.45, white, 16, o)   # and from the lower bowl into the basin
	for k in 8:   # eight arcing jets from the rim toward the centre
		var a := TAU * k / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		var p0 := c + d * 4.3 + Vector3(0, 0.6, 0)
		var p1 := c + d * 3.0 + Vector3(0, 1.8, 0)
		var p2 := c + d * 2.1 + Vector3(0, 0.5, 0)
		FerrisWheel._beam(sst, p0, p1, 0.06, white)
		FerrisWheel._beam(sst, p1, p2, 0.06, white)
	var sm := MeshKit.plain(white, 0.3, 0.0, Color(0.25, 0.28, 0.30))
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color.a = 0.55
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var spray := MeshKit.mesh_instance(sst, sm)
	spray.name = "FountainSpray"
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(spray)

## Azadi Stadium: an oval bowl (outer wall and a sloped stand) round a green pitch.
static func _stadium() -> Node3D:
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var RX := 85.0
	var RZ := 68.0
	var N := 48
	var body := StaticBody3D.new()
	n.add_child(body)
	for k in N:
		var a0 := TAU * k / N
		var a1 := TAU * (k + 1) / N
		var o0 := Vector3(cos(a0) * RX, 0, -sin(a0) * RZ)
		var o1 := Vector3(cos(a1) * RX, 0, -sin(a1) * RZ)
		var i0 := o0 * 0.62
		var i1 := o1 * 0.62
		var h := Vector3(0, 24.0, 0)
		MeshKit.quad(st, o0, o1, o1 + h, o0 + h, o0.normalized(), Color(0.86, 0.84, 0.80))
		MeshKit.quad(st, i0 + Vector3(0, 3, 0), o0 + h, o1 + h, i1 + Vector3(0, 3, 0), -o0.normalized() + Vector3.UP, Color(0.55, 0.52, 0.50))
		MeshKit.tri(st, Vector3(0, 0.05, 0), i0 + Vector3(0, 0.05, 0), i1 + Vector3(0, 0.05, 0), Vector3.UP, Color(0.35, 0.60, 0.30))
		var mid := (o0 + o1) * 0.5
		_wall(body, Vector3(2.0, 24.0, o0.distance_to(o1) + 1.0), mid + Vector3(0, 12.0, 0), atan2(o1.x - o0.x, o1.z - o0.z))
	var bowl := MeshKit.mesh_instance(st, MeshKit.material(0.85))
	n.add_child(bowl)
	Streamer.map_twin(bowl, Streamer.MAP_WALK)
	return n

## Phase 10ar: the Science and Research campus after the owner's pack image 13 (our own shapes, no
## emblem): a dark granite name wall with gold letters by the gate, low hedge planters, and on the lawn
## behind it a modern block of stone floor slabs and glass bands and a round glass hall, their glass
## lit warm in the evening. ~1k tris, about five draws in view (stone, glass, hedges, the name).
static func _campus(n: Node3D) -> void:
	var stone := Color(0.84, 0.80, 0.72)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gl := SurfaceTool.new()
	gl.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	n.add_child(body)
	# the block: four floors of a stone slab and a recessed glass band
	var b0 := Vector3(-28.0, 0, -46.0)
	var b1 := Vector3(-6.0, 0, -30.0)
	for f in 4:
		var y := f * 3.6
		MeshKit.box(st, Vector3(b0.x, y, b0.z), Vector3(b1.x, y + 0.9, b1.z), stone)
		MeshKit.box(gl, Vector3(b0.x + 0.4, y + 0.9, b0.z + 0.4), Vector3(b1.x - 0.4, y + 3.6, b1.z - 0.4), Color(1, 1, 1))
	MeshKit.box(st, Vector3(b0.x - 0.3, 14.4, b0.z - 0.3), Vector3(b1.x + 0.3, 15.3, b1.z + 0.3), stone)
	for x in [b0.x, b0.x + 7.0, b1.x - 7.0, b1.x - 1.0]:   # stone fins on the front
		MeshKit.box(st, Vector3(x, 0, b1.z - 0.2), Vector3(x + 1.0, 14.4, b1.z + 0.5), stone)
	_wall(body, Vector3(b1.x - b0.x, 15.3, b1.z - b0.z), Vector3((b0.x + b1.x) * 0.5, 7.65, (b0.z + b1.z) * 0.5))
	# the round hall: a stone plinth, a glass drum, a stone ring and a flat roof
	var hc := Vector3(17.0, 0, -42.0)
	var hall := SurfaceTool.new()
	hall.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(hall, 10.5, 0.0, 10.5, 1.2, stone, 20)
	_ring(hall, 10.6, 8.2, 10.8, 9.6, stone, 20)
	_disc_cap(hall, 10.8, 9.6, true, Color(0.62, 0.60, 0.58), 20)
	var hall_mi := MeshKit.mesh_instance(hall, MeshKit.material(0.8))
	hall_mi.position = hc
	n.add_child(hall_mi)
	var hg := SurfaceTool.new()
	hg.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(hg, 10.1, 1.2, 10.3, 8.2, Color(1, 1, 1), 20)
	var glass_mat := MeshKit.plain(Color(0.12, 0.20, 0.24), 0.1, 0.4, Color(1.0, 0.78, 0.50))
	glass_mat.emission_energy_multiplier = 0.45   # warm light behind the glass
	var hg_mi := MeshKit.mesh_instance(hg, glass_mat)
	hg_mi.position = hc
	n.add_child(hg_mi)
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 10.8
	cy.height = 9.6
	cs.shape = cy
	cs.position = hc + Vector3(0, 4.8, 0)
	body.add_child(cs)
	# the granite name wall left of the gate, facing the street (+z), and hedge planters along the walk
	var wall_at := Vector3(-27.0, 0, 4.0)
	MeshKit.box(st, wall_at + Vector3(-7.0, 0, -0.8), wall_at + Vector3(7.0, 0.6, 0.8), stone)
	n.add_child(MeshKit.mesh_instance(st, MeshKit.material(0.8)))
	n.add_child(MeshKit.mesh_instance(gl, glass_mat))
	var gw := SurfaceTool.new()
	gw.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshKit.box(gw, wall_at + Vector3(-6.5, 0.6, -0.5), wall_at + Vector3(6.5, 4.6, 0.5), Color(0.16, 0.16, 0.17))
	n.add_child(MeshKit.mesh_instance(gw, MeshKit.plain(Color(0.16, 0.16, 0.17), 0.3, 0.2)))
	_wall(body, Vector3(14.0, 4.6, 1.6), wall_at + Vector3(0, 2.3, 0))
	var hedge := SurfaceTool.new()
	hedge.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		var x := -40.0 + k * 9.0 if k < 2 else 22.0 + (k - 2) * 9.0
		MeshKit.box(hedge, Vector3(x, 0, 2.6), Vector3(x + 6.5, 0.5, 4.2), stone)
		MeshKit.box(hedge, Vector3(x + 0.3, 0.5, 2.9), Vector3(x + 6.2, 1.2, 3.9), Color(0.25, 0.42, 0.22))
	n.add_child(MeshKit.mesh_instance(hedge, MeshKit.material(0.9)))
	var l := Label3D.new()
	l.name = "CampusName"
	l.text = "دانشگاه علوم و تحقیقات"
	l.font = load("res://fonts/Vazirmatn-Bold.ttf")
	l.font_size = 64
	l.pixel_size = 0.012
	l.modulate = Color(0.93, 0.80, 0.52)
	l.outline_size = 0
	l.position = wall_at + Vector3(0, 2.9, 0.52)
	l.visibility_range_end = 250.0
	n.add_child(l)

## Phase 10aq: Mehrabad's control tower after the owner's pack image 05 (our own simple shape): a pale
## concrete shaft, a cab that flares out over it with dark tinted glass and a warm lit band inside, a
## flat roof and a mast with a red light. About 47 m, inside the fence east of the terminal. ~0.5k tris,
## three draws in view.
const ATC_TOWER := Vector3(-905.0, 0, 282.0)

static func _ring(st: SurfaceTool, r0: float, y0: float, r1: float, y1: float, col: Color, seg := 8, o := Vector3.ZERO) -> void:
	for i in seg:
		var a0 := TAU * (i + 0.5) / seg
		var a1 := TAU * (i + 1.5) / seg
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var outw := ((d0 + d1) * 0.5).normalized()
		MeshKit.quad(st, o + d0 * r0 + Vector3(0, y0, 0), o + d1 * r0 + Vector3(0, y0, 0), o + d1 * r1 + Vector3(0, y1, 0), o + d0 * r1 + Vector3(0, y1, 0),
			(outw + Vector3(0, (r0 - r1) / maxf(y1 - y0, 0.01), 0)).normalized(), col)

static func _disc_cap(st: SurfaceTool, r: float, y: float, up: bool, col: Color, seg := 8, o := Vector3.ZERO) -> void:
	for i in seg:
		var a0 := TAU * (i + 0.5) / seg
		var a1 := TAU * (i + 1.5) / seg
		MeshKit.tri(st, o + Vector3(0, y, 0), o + Vector3(cos(a0) * r, y, sin(a0) * r), o + Vector3(cos(a1) * r, y, sin(a1) * r), Vector3.UP if up else Vector3.DOWN, col)

static func _control_tower() -> Node3D:
	var n := Node3D.new()
	n.name = "ControlTower"
	var conc := Color(0.86, 0.84, 0.80)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(st, 4.2, 0.0, 3.4, 4.0, conc)          # foot
	_ring(st, 2.8, 4.0, 2.5, 33.0, conc)         # shaft
	for k in 6:                                   # thin rings up the shaft
		var y := 8.0 + k * 4.5
		_ring(st, 2.75, y, 2.75, y + 0.35, Color(0.70, 0.68, 0.64))
	_ring(st, 2.5, 33.0, 6.2, 36.0, conc)        # the flare under the cab
	_disc_cap(st, 6.2, 36.0, true, conc)
	_ring(st, 6.6, 40.6, 7.0, 41.3, conc)        # roof slab
	_disc_cap(st, 7.0, 41.3, true, Color(0.55, 0.55, 0.56))
	_disc_cap(st, 6.6, 40.6, false, conc)
	_ring(st, 0.25, 41.3, 0.12, 47.0, Color(0.85, 0.30, 0.25), 4)   # mast
	var body_mi := MeshKit.mesh_instance(st, MeshKit.material(0.85))
	n.add_child(body_mi)
	# the cab: tinted glass leaning out, a lit band inside, at dusk and night it reads as lit
	var gl := SurfaceTool.new()
	gl.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(gl, 5.9, 36.0, 6.6, 40.6, Color(1, 1, 1), 12)
	var glass := MeshKit.mesh_instance(gl, MeshKit.plain(Color(0.10, 0.20, 0.24), 0.08, 0.5))
	n.add_child(glass)
	var lt := SurfaceTool.new()
	lt.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(lt, 5.5, 36.2, 5.5, 36.9, Color(1.0, 0.82, 0.55), 12)
	_disc_cap(lt, 0.45, 47.2, true, Color(1.0, 0.15, 0.1), 4)
	_ring(lt, 0.45, 46.6, 0.45, 47.2, Color(1.0, 0.15, 0.1), 4)
	var lamp := StandardMaterial3D.new()
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.vertex_color_use_as_albedo = true
	lamp.vertex_color_is_srgb = true
	var lit := MeshKit.mesh_instance(lt, lamp)
	lit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(lit)
	var body := StaticBody3D.new()
	n.add_child(body)
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 4.0
	cy.height = 8.0
	cs.shape = cy
	cs.position = Vector3(0, 4.0, 0)
	body.add_child(cs)
	for gi: GeometryInstance3D in [body_mi, glass, lit]:
		gi.visibility_range_end = 1400.0   # tall: seen from far like the reference
	return n

## Mehrabad: a fenced field with a runway and a terminal; a plane takes off and lands now and then
## (show only, the airside stays closed to the player).
static func _airport(a: Array) -> Node3D:
	var n := Node3D.new()
	var cx: float = a[0]
	var cz: float = a[1]
	var hx: float = a[2]
	var hz: float = a[3]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := 0.03
	MeshKit.quad(st, Vector3(cx - hx, y, cz - hz), Vector3(cx + hx, y, cz - hz), Vector3(cx + hx, y, cz + hz), Vector3(cx - hx, y, cz + hz), Vector3.UP, Color(0.62, 0.62, 0.50))
	var rw := 22.0
	MeshKit.quad(st, Vector3(cx - hx + 20, y + 0.01, cz - rw), Vector3(cx + hx - 20, y + 0.01, cz - rw), Vector3(cx + hx - 20, y + 0.01, cz + rw), Vector3(cx - hx + 20, y + 0.01, cz + rw), Vector3.UP, Color(0.30, 0.30, 0.32))
	var x := cx - hx + 40.0
	while x < cx + hx - 50.0:
		MeshKit.quad(st, Vector3(x, y + 0.02, cz - 0.6), Vector3(x + 18, y + 0.02, cz - 0.6), Vector3(x + 18, y + 0.02, cz + 0.6), Vector3(x, y + 0.02, cz + 0.6), Vector3.UP, Color(0.95, 0.95, 0.95))
		x += 40.0
	# (v9.5 gate B: the terminal is the owner's model, ModelsV2 "mehrabad_terminal")
	var field := MeshKit.mesh_instance(st, MeshKit.material(0.8))
	n.add_child(field)
	Streamer.map_twin(field, Color(0.26, 0.28, 0.26))
	# fence: car and player stop at it
	var body := StaticBody3D.new()
	n.add_child(body)
	_wall(body, Vector3(hx * 2.0, 3.0, 0.4), Vector3(cx, 1.5, cz - hz))
	_wall(body, Vector3(hx * 2.0, 3.0, 0.4), Vector3(cx, 1.5, cz + hz))
	_wall(body, Vector3(0.4, 3.0, hz * 2.0), Vector3(cx - hx, 1.5, cz))
	_wall(body, Vector3(0.4, 3.0, hz * 2.0), Vector3(cx + hx, 1.5, cz))
	var fst := SurfaceTool.new()
	fst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := [Vector3(cx - hx, 0, cz - hz), Vector3(cx + hx, 0, cz - hz), Vector3(cx + hx, 0, cz + hz), Vector3(cx - hx, 0, cz + hz)]
	for i in 4:
		var p0: Vector3 = c[i]
		var p1: Vector3 = c[(i + 1) % 4]
		var nn := (p1 - p0).cross(Vector3.UP).normalized()
		MeshKit.quad(fst, p0, p1, p1 + Vector3(0, 3, 0), p0 + Vector3(0, 3, 0), nn, Color(0.7, 0.72, 0.74))
		MeshKit.quad(fst, p1, p0, p0 + Vector3(0, 3, 0), p1 + Vector3(0, 3, 0), -nn, Color(0.7, 0.72, 0.74))
	var fence := MeshKit.mesh_instance(fst, MeshKit.plain(Color(0.7, 0.72, 0.74), 0.6, 0.5))
	fence.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(fence)
	var plane := Airliner.new()
	plane.runway = [Vector3(cx + hx - 60, 0, cz), Vector3(cx - hx + 60, 0, cz)]
	n.add_child(plane)
	return n

## A boxy airliner that rolls down the runway, lifts off and climbs away, then starts again.
class Airliner extends Node3D:
	var runway: Array = []
	var t := 0.0
	func _ready() -> void:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var w := Color(0.95, 0.95, 0.96)
		MeshKit.box(st, Vector3(-2.0, 2.0, -18.0), Vector3(2.0, 6.0, 18.0), w)          # fuselage (nose at -z)
		MeshKit.box(st, Vector3(-16.0, 3.0, -2.0), Vector3(16.0, 3.6, 4.0), w)          # wings
		MeshKit.box(st, Vector3(-6.0, 5.0, 14.0), Vector3(6.0, 5.5, 17.0), w)           # tailplane
		MeshKit.box(st, Vector3(-0.3, 5.5, 13.0), Vector3(0.3, 11.0, 17.5), Color(0.2, 0.45, 0.75))  # fin
		var mi := MeshKit.mesh_instance(st, MeshKit.material(0.5))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	func _process(delta: float) -> void:
		if runway.size() < 2:
			return
		t = fmod(t + delta, 70.0)
		var a: Vector3 = runway[0]
		var b: Vector3 = runway[1]
		var dir := (b - a).normalized()
		var p: Vector3
		if t < 10.0:
			p = a                                       # waiting at the threshold
		else:
			var s := t - 10.0
			var along := 0.5 * 2.2 * s * s              # 2.2 m/s² roll
			p = a + dir * along
			if along > a.distance_to(b) * 0.55:
				var past := along - a.distance_to(b) * 0.55
				p.y = past * 0.18                       # climb out
		visible = p.y < 600.0
		global_position = p
		look_at(p + dir, Vector3.UP)
