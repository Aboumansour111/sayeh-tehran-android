class_name CarFx
extends RefCounted
## Phase 9f: a hit throws a short spray of sparks from the contact point and, on a hard hit, glass
## crumbs that bounce on the road. CPU particles, one shot, freed after a second (Compatibility renderer).

static var _spark_mesh: QuadMesh
static var _glass_mesh: BoxMesh

static func _init_meshes() -> void:
	if _spark_mesh:
		return
	_spark_mesh = QuadMesh.new()
	_spark_mesh.size = Vector2(0.05, 0.05)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.albedo_color = Color(1.0, 0.72, 0.30)
	sm.vertex_color_use_as_albedo = true
	_spark_mesh.material = sm
	_glass_mesh = BoxMesh.new()
	_glass_mesh.size = Vector3(0.035, 0.012, 0.03)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.72, 0.86, 0.92)
	gm.roughness = 0.1
	gm.metallic = 0.3
	_glass_mesh.material = gm

## `at` the contact point, `centre` the car's centre (sparks fly away from it), `strength` m/s.
static func burst(parent: Node, at: Vector3, centre: Vector3, strength: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	_init_meshes()
	var out := at - centre
	out.y = 0.0
	out = out.normalized() if out.length() > 0.01 else Vector3.UP
	var sp := CPUParticles3D.new()
	sp.mesh = _spark_mesh
	sp.amount = int(clampf(strength * 2.0, 12.0, 32.0))
	sp.one_shot = true
	sp.explosiveness = 0.95
	sp.lifetime = 0.45
	sp.direction = (out + Vector3(0, 0.6, 0)).normalized()
	sp.spread = 55.0
	sp.initial_velocity_min = 3.0
	sp.initial_velocity_max = 3.0 + strength * 0.5
	sp.gravity = Vector3(0, -9.8, 0)
	sp.scale_amount_min = 0.6
	sp.scale_amount_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.7, 1.0))
	ramp.set_color(1, Color(1.0, 0.35, 0.05, 0.0))
	sp.color_ramp = ramp
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sp)
	sp.global_position = at
	sp.emitting = true
	_free_later(sp, 1.0)
	if strength >= 9.0:
		var gl := CPUParticles3D.new()
		gl.mesh = _glass_mesh
		gl.amount = int(clampf(strength * 2.5, 20.0, 40.0))
		gl.one_shot = true
		gl.explosiveness = 0.9
		gl.lifetime = 0.6
		gl.direction = (out + Vector3(0, 0.8, 0)).normalized()
		gl.spread = 70.0
		gl.initial_velocity_min = 1.5
		gl.initial_velocity_max = 2.5 + strength * 0.25
		gl.gravity = Vector3(0, -12.0, 0)
		gl.angular_velocity_min = -360.0
		gl.angular_velocity_max = 360.0
		gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(gl)
		gl.global_position = at + Vector3(0, 0.3, 0)
		gl.emitting = true
		_free_later(gl, 1.6)

static func _free_later(n: Node, t: float) -> void:
	n.get_tree().create_timer(t).timeout.connect(func():
		if is_instance_valid(n):
			n.queue_free())
