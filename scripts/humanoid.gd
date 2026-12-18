class_name Humanoid
extends Node3D
## A simple low-poly person with swinging arms and legs. Faces -Z.

var phase := 0.0
var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var torso: Node3D
var gun: Node3D
static var _mats := {}

static func mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if not _mats.has(key):
		_mats[key] = MeshKit.plain(c, 0.85)
	return _mats[key]

static func _part(mesh: Mesh, c: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat(c)
	mi.position = pos
	return mi

## look: {skin, top, pants, shoes, hair, scarf (Color or null), cap (Color or null), coat (bool)}
func build(look: Dictionary) -> void:
	var skin: Color = look.get("skin", Color(0.85, 0.68, 0.55))
	var top: Color = look.get("top", Color(0.2, 0.2, 0.25))
	var pants: Color = look.get("pants", Color(0.18, 0.22, 0.35))
	var shoes: Color = look.get("shoes", Color(0.1, 0.1, 0.1))
	var hair: Color = look.get("hair", Color(0.08, 0.06, 0.05))
	var coat: bool = look.get("coat", false)
	torso = Node3D.new()
	add_child(torso)
	var tb := BoxMesh.new()
	tb.size = Vector3(0.42, 0.56, 0.24)
	torso.add_child(_part(tb, top, Vector3(0, 1.20, 0)))
	if coat:
		var cb := BoxMesh.new()
		cb.size = Vector3(0.44, 0.48, 0.26)
		torso.add_child(_part(cb, top, Vector3(0, 0.78, 0)))
	var neck := CylinderMesh.new()
	neck.top_radius = 0.05; neck.bottom_radius = 0.06; neck.height = 0.1; neck.radial_segments = 8; neck.rings = 1
	torso.add_child(_part(neck, skin, Vector3(0, 1.52, 0)))
	var head := SphereMesh.new()
	head.radius = 0.12; head.height = 0.26; head.radial_segments = 10; head.rings = 6
	torso.add_child(_part(head, skin, Vector3(0, 1.66, 0)))
	var scarf = look.get("scarf", null)
	if scarf != null:
		var sm := SphereMesh.new()
		sm.radius = 0.145; sm.height = 0.33; sm.radial_segments = 10; sm.rings = 6
		var s := _part(sm, scarf, Vector3(0, 1.68, 0.03))
		torso.add_child(s)
		var drape := BoxMesh.new()
		drape.size = Vector3(0.30, 0.16, 0.22)
		torso.add_child(_part(drape, scarf, Vector3(0, 1.52, 0.02)))
	else:
		var hm := SphereMesh.new()
		hm.radius = 0.125; hm.height = 0.14; hm.radial_segments = 10; hm.rings = 4
		torso.add_child(_part(hm, hair, Vector3(0, 1.74, 0.01)))
	var cap = look.get("cap", null)
	if cap != null:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.12; cm.bottom_radius = 0.13; cm.height = 0.09; cm.radial_segments = 10; cm.rings = 1
		torso.add_child(_part(cm, cap, Vector3(0, 1.79, 0)))
		var brim := BoxMesh.new()
		brim.size = Vector3(0.18, 0.02, 0.12)
		torso.add_child(_part(brim, cap, Vector3(0, 1.75, -0.15)))
	for s in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(s * 0.11, 0.93, 0)
		var lm := CapsuleMesh.new()
		lm.radius = 0.085; lm.height = 0.86; lm.radial_segments = 8; lm.rings = 2
		leg.add_child(_part(lm, pants if not coat else top.darkened(0.2), Vector3(0, -0.43, 0)))
		var fm := BoxMesh.new()
		fm.size = Vector3(0.12, 0.08, 0.26)
		leg.add_child(_part(fm, shoes, Vector3(0, -0.89, -0.05)))
		add_child(leg)
		legs.append(leg)
		var arm := Node3D.new()
		arm.position = Vector3(s * 0.27, 1.44, 0)
		var am := CapsuleMesh.new()
		am.radius = 0.06; am.height = 0.66; am.radial_segments = 8; am.rings = 2
		arm.add_child(_part(am, top, Vector3(0, -0.31, 0)))
		var hand := SphereMesh.new()
		hand.radius = 0.055; hand.height = 0.11; hand.radial_segments = 8; hand.rings = 4
		arm.add_child(_part(hand, skin, Vector3(0, -0.66, 0)))
		torso.add_child(arm)
		arms.append(arm)

func add_gun() -> void:
	gun = Node3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.05, 0.12, 0.22)
	gun.add_child(_part(b, Color(0.08, 0.08, 0.09), Vector3(0, 0, -0.08)))
	gun.position = Vector3(0, -0.68, -0.06)
	gun.visible = false
	arms[1].add_child(gun)

## amount: 0 idle .. 1 walk .. 2 run. aiming raises the right arm.
func animate(delta: float, amount: float, aiming := false) -> void:
	phase += delta * (5.0 + amount * 3.0) * signf(amount)
	var swing := sin(phase) * clampf(amount, 0.0, 1.6) * 0.55
	legs[0].rotation.x = swing
	legs[1].rotation.x = -swing
	arms[0].rotation.x = -swing * 0.8
	if aiming:
		arms[1].rotation.x = lerpf(arms[1].rotation.x, PI * 0.5, clampf(delta * 12.0, 0.0, 1.0))
	else:
		arms[1].rotation.x = swing * 0.8
	torso.position.y = absf(sin(phase)) * 0.03 * clampf(amount, 0.0, 1.5)
	if gun:
		gun.visible = aiming
