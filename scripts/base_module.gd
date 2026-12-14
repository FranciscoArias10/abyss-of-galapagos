class_name BaseModule
extends StaticBody3D
## One habitat cell: a cylindrical room (R 3, H 4) or a corridor hub (R 1.6)
## with arm tubes, assembled from the Sculta kit pieces. Geometry is rebuilt
## whenever neighbours, hatches or reinforcements change: connected sides
## become doorways, free sides get windows, hatches cut an entry door.
## Origin = centre of the floor.


var kind := "room"
var cell := Vector3i.ZERO
var hatches: Array[int] = []
var reinforce_sides: Array[int] = []
var connections: Array[bool] = [false, false, false, false]
var light: OmniLight3D
var ext_light: OmniLight3D
var leak: GPUParticles3D

static var _mats := {}


static func m(id: String) -> Material:
	if _mats.is_empty():
		_mats["hull"] = AssetFactory.hull_material()
		_mats["trim"] = AssetFactory.mat(Color(0.95, 0.55, 0.08), 0.5, 0.3)
		_mats["floor"] = AssetFactory.mat(Color(0.18, 0.2, 0.23), 0.8, 0.4)
		_mats["leg"] = AssetFactory.hull_material(Color(0.32, 0.35, 0.38))
		var g := StandardMaterial3D.new()
		g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		g.albedo_color = Color(0.55, 0.85, 1.0, 0.16)
		g.roughness = 0.12
		g.metallic = 0.0
		g.metallic_specular = 0.25
		g.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["glass"] = g
		_mats["screen"] = AssetFactory.mat(Color(0.05, 0.1, 0.1), 0.3, 0.0, Color(0.2, 1.0, 0.8), 2.0)
		_mats["strip"] = AssetFactory.mat(Color(0.1, 0.1, 0.1), 0.5, 0.0, Color(0.3, 0.8, 1.0), 3.0)
	return _mats[id]


func height() -> float:
	return 4.0 if kind == "room" else 3.2


func half() -> float:
	return 3.0 if kind == "room" else 1.6


static func side_n(s: int) -> Vector3:
	return Vector3(Base.SIDE_DIRS[s])


static func side_t(s: int) -> Vector3:
	return Vector3(0, 0, 1) if s < 2 else Vector3(1, 0, 0)


## Rotation about Y that turns a kit piece modeled facing +X toward side s.
static func side_basis(s: int) -> Basis:
	var n := side_n(s)
	return Basis(Vector3.UP, atan2(-n.z, n.x))


func side_toward(p: Vector3) -> int:
	var l := p - (global_position + Vector3(0, height() * 0.5, 0))
	if absf(l.x) > absf(l.z):
		return 0 if l.x > 0.0 else 1
	return 2 if l.z > 0.0 else 3


func wall_center(s: int) -> Vector3:
	return global_position + side_n(s) * half()


func contains(p: Vector3) -> bool:
	var l := p - global_position
	if l.y < -0.3 or l.y > height():
		return false
	var r := half() - 0.08
	if Vector2(l.x, l.z).length() < r:
		return true
	if kind == "corridor":
		for s in 4:
			if connections[s]:
				var along := l.dot(side_n(s))
				var across := absf(l.dot(side_t(s)))
				if along > 0.0 and along < 3.0 and across < 1.35:
					return true
	return false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	if get_child_count() == 0:
		rebuild()


static var _shapes := {}


## Adds one Sculta kit piece (assets/sculta/base_*.sculta), rotated to side s,
## with matching trimesh collision.
func _piece(id: String, s := 0, collide := true) -> void:
	var mesh := AssetFactory.get_mesh(id, func(): return null)
	if mesh == null:
		push_warning("missing habitat piece " + id)
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = Transform3D(side_basis(s), Vector3.ZERO)
	add_child(mi)
	if collide:
		if not _shapes.has(id):
			_shapes[id] = mesh.create_trimesh_shape()
		var cs := CollisionShape3D.new()
		cs.shape = _shapes[id]
		cs.transform = mi.transform
		add_child(cs)


func rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var H := height()
	var k := "room" if kind == "room" else "corr"
	_piece("base_%s_floor" % k)
	_piece("base_%s_roof" % k)
	_piece("base_%s_frame" % k, 0, false)
	for s in 4:
		var mode := _mode(s)
		_piece("base_%s_%s" % [k, "door" if mode == "open" else mode], s)
		if kind == "corridor" and connections[s]:
			_piece("base_corr_arm", s)
		if mode == "hatch":
			var n := side_n(s)
			var l := _light(n * (half() + 0.7) + Vector3(0, 2.4 if kind == "room" else 2.2, 0), 7.0, 1.0)
			l.light_color = Color(1.0, 0.75, 0.3)
	for s in reinforce_sides:
		_piece("base_%s_reinforce" % k, s, false)
	if kind == "room":
		_piece("base_room_props", _free_side())
		light = _light(Vector3(0, H - 0.6, 0), 9.0, 0.9)
		light.shadow_enabled = true
		ext_light = _light(Vector3(0, H + 1.2, 0), 16.0, 0.9)
		ext_light.light_color = Color(0.5, 0.85, 1.0)
	else:
		light = _light(Vector3(0, H - 0.5, 0), 6.0, 1.0)
		ext_light = null
	_legs()
	leak = AssetFactory.make_particles(40, 2.0, 0.12, Color(0.9, 0.95, 1.0, 0.6),
			Vector3(half() * 0.6, 0.1, half() * 0.6), Vector2(0.5, 1.5), Vector3(0, -2.0, 0), Vector3.DOWN, 20.0)
	leak.position = Vector3(0, H - 0.2, 0)
	leak.emitting = false
	add_child(leak)


func _free_side() -> int:
	for s in [3, 2, 1, 0]:
		if not connections[s] and not hatches.has(s):
			return s
	return 3


func _mode(s: int) -> String:
	if connections[s]:
		return "open"
	if hatches.has(s):
		return "hatch"
	return "window"


func _light(pos: Vector3, rng: float, energy: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.omni_range = rng
	l.light_energy = energy
	l.light_color = Color(1.0, 0.93, 0.82)
	add_child(l)
	return l


func _legs() -> void:
	var corners: Array[Vector2] = []
	if kind == "room":
		corners = [Vector2(1.9, 1.9), Vector2(-1.9, 1.9), Vector2(1.9, -1.9), Vector2(-1.9, -1.9)]
	else:
		corners = [Vector2(0, 0)]
	for c in corners:
		var wx := position.x + c.x
		var wz := position.z + c.y
		var ground := Terrain.height_at(wx, wz)
		var L := position.y - ground + 0.5
		if L < 0.3:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = AssetFactory.cyl(0.14, 0.24, L, 12)
		mi.material_override = m("leg")
		mi.position = Vector3(c.x, -L * 0.5 - 0.2, c.y)
		add_child(mi)
		var foot := MeshInstance3D.new()
		foot.mesh = AssetFactory.cyl(0.45, 0.5, 0.15, 12)
		foot.material_override = m("leg")
		foot.position = Vector3(c.x, -L - 0.15, c.y)
		add_child(foot)

func set_state(st: int, t: float) -> void:
	if light == null:
		return
	match st:
		Base.OK:
			light.light_color = Color(1.0, 0.93, 0.82)
			light.light_energy = 0.9
			if ext_light:
				ext_light.light_energy = 0.9
			leak.emitting = false
		Base.UNPOWERED:
			light.light_color = Color(0.4, 0.55, 1.0)
			light.light_energy = 0.12
			if ext_light:
				ext_light.light_energy = 0.0
			leak.emitting = false
		Base.BREACH:
			light.light_color = Color(1.0, 0.1, 0.05)
			light.light_energy = 0.3 + 1.0 * absf(sin(t * 4.0))
			if ext_light:
				ext_light.light_energy = 0.4 * absf(sin(t * 4.0))
			leak.emitting = true
