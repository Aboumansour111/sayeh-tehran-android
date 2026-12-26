class_name MeshKit
extends RefCounted
## Small helpers for building flat-shaded, vertex-coloured meshes in code.
## Godot treats clockwise triangles as front faces; tri() orders vertices from an outward hint.

static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	if n.dot(outward) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized()
	for v in [a, c, b]:
		st.set_normal(n)
		st.set_color(col)
		st.add_vertex(v)

static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, col: Color) -> void:
	tri(st, a, b, c, outward, col)
	tri(st, a, c, d, outward, col)

## Axis-aligned box from min corner p0 to max corner p1.
static func box(st: SurfaceTool, p0: Vector3, p1: Vector3, col: Color, skip_bottom := true) -> void:
	var x0 := p0.x; var y0 := p0.y; var z0 := p0.z
	var x1 := p1.x; var y1 := p1.y; var z1 := p1.z
	quad(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col)
	if not skip_bottom:
		quad(st, Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.DOWN, col)
	quad(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.BACK, col)
	quad(st, Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3.FORWARD, col)
	quad(st, Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3.RIGHT, col)
	quad(st, Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3.LEFT, col)

## Loft between rectangle r0 (x0,x1,z0,z1 as Vector4) at height y0 and r1 at y1. Side faces only.
## inner_col is used on faces that look toward the tower axis (x=0 or z=0), for the tiled arch soffits.
static func loft(st: SurfaceTool, r0: Vector4, y0: float, r1: Vector4, y1: float, col: Color, inner_col: Color) -> void:
	var a0 := Vector3(r0.x, y0, r0.z); var b0 := Vector3(r0.y, y0, r0.z)
	var c0 := Vector3(r0.y, y0, r0.w); var d0 := Vector3(r0.x, y0, r0.w)
	var a1 := Vector3(r1.x, y1, r1.z); var b1 := Vector3(r1.y, y1, r1.z)
	var c1 := Vector3(r1.y, y1, r1.w); var d1 := Vector3(r1.x, y1, r1.w)
	var cx := (r0.x + r0.y) * 0.5
	var cz := (r0.z + r0.w) * 0.5
	quad(st, a0, b0, b1, a1, Vector3.FORWARD, _pick(col, inner_col, Vector3.FORWARD, cx, cz))
	quad(st, d0, c0, c1, d1, Vector3.BACK, _pick(col, inner_col, Vector3.BACK, cx, cz))
	quad(st, b0, c0, c1, b1, Vector3.RIGHT, _pick(col, inner_col, Vector3.RIGHT, cx, cz))
	quad(st, a0, d0, d1, a1, Vector3.LEFT, _pick(col, inner_col, Vector3.LEFT, cx, cz))

static func _pick(col: Color, inner: Color, dir: Vector3, cx: float, cz: float) -> Color:
	# A face that points back toward the axis it sits beside is an arch soffit.
	if dir.x != 0.0 and signf(dir.x) == -signf(cx) and absf(cx) > 0.5:
		return inner
	if dir.z != 0.0 and signf(dir.z) == -signf(cz) and absf(cz) > 0.5:
		return inner
	return col

static func cap(st: SurfaceTool, r: Vector4, y: float, up: bool, col: Color) -> void:
	quad(st, Vector3(r.x, y, r.z), Vector3(r.y, y, r.z), Vector3(r.y, y, r.w), Vector3(r.x, y, r.w),
		Vector3.UP if up else Vector3.DOWN, col)

## Extrude a side profile (x = along the length, y = height) across width from z0 to z1.
## Profile x maps to local -Z (front of a car is -Z); length_ofs shifts so the car is centred.
static func extrude_profile(st: SurfaceTool, pts: PackedVector2Array, half_w0: float, half_w1: float, length_ofs: float, col: Color) -> void:
	var n := pts.size()
	var idx := Geometry2D.triangulate_polygon(pts)
	var top_y := -1e9
	var bot_y := 1e9
	for p in pts:
		top_y = maxf(top_y, p.y)
		bot_y = minf(bot_y, p.y)
	var hw := func(y: float) -> float:
		var t := 0.0 if top_y <= bot_y else clampf((y - bot_y) / (top_y - bot_y), 0.0, 1.0)
		return lerpf(half_w0, half_w1, t)
	var to3 := func(p: Vector2, side: float) -> Vector3:
		return Vector3(side * hw.call(p.y), p.y, length_ofs - p.x)
	for side in [-1.0, 1.0]:
		for i in range(0, idx.size(), 3):
			tri(st, to3.call(pts[idx[i]], side), to3.call(pts[idx[i + 1]], side), to3.call(pts[idx[i + 2]], side),
				Vector3(side, 0, 0), col)
	var centre := Vector2.ZERO
	for p in pts:
		centre += p
	centre /= float(n)
	for i in n:
		var p := pts[i]
		var q := pts[(i + 1) % n]
		var mid := (p + q) * 0.5
		var out2 := mid - centre
		var outward := Vector3(0, out2.y, -out2.x)
		quad(st, to3.call(p, -1.0), to3.call(q, -1.0), to3.call(q, 1.0), to3.call(p, 1.0), outward, col)

static func material(rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	m.metallic = metal
	return m

static func plain(col: Color, rough := 0.8, metal := 0.0, emission := Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 1.5
	return m

static func mesh_instance(st: SurfaceTool, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi

## Textured PBR material from assets/tex, mapped in world space (triplanar) so code-built meshes need no UVs.
## Vertex colour still tints the texture. `metres` is how many metres one texture tile covers.
static func tex_mat(name: String, metres: float, rough := 0.85, normal := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/tex/%s_diff.jpg" % name)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / metres
	m.roughness = rough
	if normal and ResourceLoader.exists("res://assets/tex/%s_nor.jpg" % name):
		m.normal_enabled = true
		m.normal_texture = load("res://assets/tex/%s_nor.jpg" % name)
		m.normal_scale = 0.8
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m

## F3 (E5 follow-up, owner delegated): mipmaps only, and only for the ground and facade textures
## (asphalt, sidewalk, grass, the square's facades). They are imported as lossy WebP without mipmaps, so far
## asphalt shimmered; ETC2 made the APK 141 MB (E5). The mip chain is made once at load from the decoded
## image (about +33% memory for these few textures, nothing in the APK). Off: MIPMAP_GROUND = false.
const MIPMAP_GROUND := true
static var _mipped := {}
static var mipped_count := 0   # smoke test
static var came_mipped := 0   # H3: textures imported VRAM-compressed (ETC2) with their own mipmaps
static func mipped(path: String) -> Texture2D:
	if _mipped.has(path):
		return _mipped[path]
	var t := load(path) as Texture2D
	var out := t
	if MIPMAP_GROUND and t:
		var img := t.get_image()
		if img and img.has_mipmaps():
			came_mipped += 1   # H3: ETC2 import with mipmaps; keep the compressed texture as it is
		elif img:
			if img.is_compressed():
				img.decompress()
			img.generate_mipmaps()
			out = ImageTexture.create_from_image(img)
			mipped_count += 1
	_mipped[path] = out
	return out

## Flat-ground version of tex_mat: world XZ mapping, one lookup (see shaders/ground.gdshader).
static func ground_mat(name: String, metres: float, rough := 0.9, normal := true) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ground.gdshader")
	m.set_shader_parameter("albedo_tex", mipped("res://assets/tex/%s_diff.jpg" % name))   # F3: mipmaps
	m.set_shader_parameter("metres", metres)
	m.set_shader_parameter("rough", rough)
	if normal and ResourceLoader.exists("res://assets/tex/%s_nor.jpg" % name):
		m.set_shader_parameter("normal_tex", mipped("res://assets/tex/%s_nor.jpg" % name))
		m.set_shader_parameter("use_normal", true)
	return m
