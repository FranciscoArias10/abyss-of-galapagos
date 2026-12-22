class_name Builder
extends Node3D
## Habitat builder tool. B toggles build mode, 1-6 / mouse wheel select a
## piece, left click places, X deconstructs (full refund).

const PIECES := [
	{"id": "room", "name": "Habitat Room", "cost": {"titanium": 3, "quartz": 1}},
	{"id": "corridor", "name": "Corridor", "cost": {"titanium": 2}},
	{"id": "hatch", "name": "Hatch", "cost": {"titanium": 1}},
	{"id": "solar", "name": "Solar Panel", "cost": {"quartz": 2, "copper": 1}},
	{"id": "thermal", "name": "Thermal Generator", "cost": {"titanium": 3, "copper": 3}},
	{"id": "reinforce", "name": "Hull Reinforcement", "cost": {"titanium": 2}},
]
const RANGE := 16.0

var active := false
var selected := 0
var placement := {}
var player: Player
var ghost: MeshInstance3D
var _ok_mat: StandardMaterial3D
var _bad_mat: StandardMaterial3D


func _ready() -> void:
	player = get_parent() as Player
	ghost = MeshInstance3D.new()
	ghost.top_level = true
	ghost.visible = false
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ghost)
	_ok_mat = _ghost_mat(Color(0.2, 1.0, 0.6, 0.3))
	_bad_mat = _ghost_mat(Color(1.0, 0.2, 0.15, 0.3))


func _ghost_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m


static func cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for k in cost:
		parts.append("%d %s" % [cost[k], k.capitalize()])
	return ", ".join(parts)


func set_active(on: bool) -> void:
	active = on
	ghost.visible = false
	placement = {}


func open_with_piece(idx: int) -> void:
	selected = clampi(idx, 0, PIECES.size() - 1)
	set_active(true)
	if Game.instance and Game.instance.hud:
		Game.instance.hud.message("Modo construcción: %s — Clic izq. colocar · X desmantelar · B salir" % PIECES[selected]["name"], HUD.INFO)


func _unhandled_input(event: InputEvent) -> void:
	if player.dead or (InventoryUI.instance and InventoryUI.instance.is_open) or (DevMenu.instance and DevMenu.instance.is_open):
		return
	if event.is_action_pressed("build_mode"):
		set_active(not active)
		Game.instance.hud.message("Build mode ON — 1-6 select, LMB place, X deconstruct" if active else "Build mode OFF", HUD.INFO)
		return
	if not active:
		return
	for i in PIECES.size():
		if event.is_action_pressed("piece_%d" % (i + 1)):
			selected = i
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			selected = (selected + PIECES.size() - 1) % PIECES.size()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			selected = (selected + 1) % PIECES.size()
	if event.is_action_pressed("place") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		try_place()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("deconstruct"):
		_try_deconstruct()


func _physics_process(_delta: float) -> void:
	if not active or player.dead:
		ghost.visible = false
		return
	placement = compute_placement()
	_update_ghost()


func _ray(mask: int) -> Dictionary:
	var cam := player.camera
	var from := cam.global_position
	var to := from - cam.global_transform.basis.z * RANGE
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)


func compute_placement() -> Dictionary:
	var piece: Dictionary = PIECES[selected]
	var id: String = piece["id"]
	var base := Game.instance.base
	var res := {"valid": false, "reason": "", "id": id, "position": Vector3.ZERO, "basis": Basis()}
	var hit := _ray(1 | 2)
	if hit.is_empty():
		res["reason"] = "Aim at the seafloor or your habitat"
		res["position"] = player.camera.global_position - player.camera.global_transform.basis.z * 8.0
		return res
	var pos: Vector3 = hit["position"]
	if player.way_out > 0.0 or Caves.rim_distance(pos.x, pos.z) < 7.0:
		res["reason"] = "No hay sitio para un hábitat en una cueva"
		res["position"] = pos
		return res
	var normal: Vector3 = hit["normal"]
	var col = hit.get("collider")
	var module: BaseModule = col as BaseModule
	res["position"] = pos
	match id:
		"room", "corridor":
			var cell: Vector3i
			if module:
				var side := module.side_toward(pos)
				cell = module.cell + Base.SIDE_DIRS[side]
			elif col is BaseGenerator:
				res["reason"] = "Blocked by equipment"
				return res
			else:
				cell = base.cell_for_ground(pos.x, pos.z)
			res["cell"] = cell
			res["position"] = base.cell_to_world(cell)
			if base.modules.has(cell):
				res["reason"] = "Space occupied"
				return res
			var top := base.cell_to_world(cell).y + (4.0 if id == "room" else 3.0)
			if top > -1.5:
				res["reason"] = "Too close to the surface"
				return res
			var w := base.cell_to_world(cell)
			if w.y < Terrain.height_at(w.x, w.z) - 2.0:
				res["reason"] = "Blocked by terrain"
				return res
		"hatch":
			if module == null:
				res["reason"] = "Aim at a habitat wall"
				return res
			var side := module.side_toward(pos)
			res["module"] = module
			res["side"] = side
			res["position"] = module.wall_center(side)
			res["basis"] = Basis(Vector3.UP, 0.0 if side >= 2 else PI * 0.5)
			if module.connections[side]:
				res["reason"] = "That side is connected to another module"
				return res
			if module.hatches.has(side):
				res["reason"] = "There is already a hatch here"
				return res
		"reinforce":
			if module == null:
				res["reason"] = "Aim at a habitat module"
				return res
			var side := module.side_toward(pos)
			res["module"] = module
			res["side"] = side
			res["position"] = module.wall_center(side)
			res["basis"] = Basis(Vector3.UP, 0.0 if side >= 2 else PI * 0.5)
			if module.connections[side] or module.hatches.has(side) or module.reinforce_sides.has(side):
				res["reason"] = "Needs a free exterior wall"
				return res
		"solar", "thermal":
			if module != null or col is BaseGenerator:
				res["reason"] = "Place it on the seafloor"
				return res
			if normal.y < 0.6:
				res["reason"] = "Surface too steep"
				return res
			if base.modules.is_empty():
				res["reason"] = "Build a habitat module first"
				return res
			if id == "thermal":
				var near := 1e9
				for v in Game.instance.vents:
					var vv: Vector3 = v
					near = minf(near, Vector2(vv.x - pos.x, vv.z - pos.z).length())
				if near > 16.0:
					res["reason"] = "Must be placed within 16 m of a hydrothermal vent"
					return res
				if near < 4.0:
					res["reason"] = "Too close to the vent plume"
					return res
			elif base.nearest_module_distance(pos) > 45.0:
				res["reason"] = "Must be within 45 m of your habitat"
				return res
	if not player.can_afford(piece["cost"]):
		res["reason"] = "Need " + cost_text(piece["cost"])
		return res
	res["valid"] = true
	return res


static var _ghosts := {}


func _ghost_cyl(r: float, h: float) -> Mesh:
	var key := "c%s_%s" % [r, h]
	if not _ghosts.has(key):
		var c := CylinderMesh.new()
		c.top_radius = r
		c.bottom_radius = r
		c.height = h
		c.radial_segments = 40
		_ghosts[key] = c
	return _ghosts[key]


func _ghost_hatch() -> Mesh:
	if not _ghosts.has("hatch"):
		var c := CylinderMesh.new()
		c.top_radius = 1.05
		c.bottom_radius = 1.05
		c.height = 0.4
		c.radial_segments = 32
		var am := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.append_from(c, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
		st.commit(am)
		_ghosts["hatch"] = am
	return _ghosts["hatch"]


func _update_ghost() -> void:
	var id: String = placement.get("id", "")
	var mesh: Mesh
	var offset := Vector3.ZERO
	match id:
		"room":
			mesh = _ghost_cyl(3.0, 4.0)
			offset = Vector3(0, 2, 0)
		"corridor":
			mesh = _ghost_cyl(1.6, 3.2)
			offset = Vector3(0, 1.6, 0)
		"hatch":
			mesh = _ghost_hatch()
			offset = Vector3(0, 1.1, 0)
		"reinforce":
			mesh = AssetFactory.box(Vector3(3.0, 2.8, 0.4))
			offset = Vector3(0, 1.6, 0)
		"solar":
			mesh = AssetFactory.get_mesh("solar_panel", func(): return AssetFactory.solar_panel_mesh())
		"thermal":
			mesh = AssetFactory.get_mesh("thermal_gen", func(): return AssetFactory.thermal_gen_mesh())
	if mesh == null or player.way_out > 0.0:     # in a cave there is no room even to show it
		ghost.visible = false
		return
	ghost.mesh = mesh
	ghost.material_override = _ok_mat if placement.get("valid", false) else _bad_mat
	var b: Basis = placement.get("basis", Basis())
	var p: Vector3 = placement.get("position", Vector3.ZERO)
	ghost.global_transform = Transform3D(b, p + offset)
	ghost.visible = true


func try_place() -> bool:
	placement = compute_placement()
	var hud := Game.instance.hud
	if not placement.get("valid", false):
		hud.message(placement.get("reason", "Cannot build here"), HUD.WARN)
		return false
	var piece: Dictionary = PIECES[selected]
	var base := Game.instance.base
	player.pay(piece["cost"])
	match piece["id"]:
		"room", "corridor":
			var m := base.add_module(piece["id"], placement["cell"])
			if base.modules.size() == 1:
				# first module: give it a hatch facing the diver, free of charge
				m.hatches.append(m.side_toward(player.global_position))
				m.rebuild()
				hud.message("Entry hatch installed facing you.", HUD.INFO)
		"hatch":
			base.add_hatch(placement["module"], placement["side"])
		"reinforce":
			base.add_reinforcement(placement["module"], placement["side"])
		"solar", "thermal":
			base.add_generator(piece["id"], placement["position"])
	hud.message("Built: %s" % piece["name"], HUD.GOOD)
	Audio.play("build", -4.0, 0.08)
	return true


func _try_deconstruct() -> void:
	var hit := _ray(2)
	var hud := Game.instance.hud
	if hit.is_empty():
		hud.message("Aim at a habitat piece to deconstruct", HUD.WARN)
		return
	var col = hit.get("collider")
	var base := Game.instance.base
	if col is BaseGenerator:
		player.refund(_cost_of(col.kind))
		base.remove_generator(col)
		hud.message("Deconstructed generator (refunded)", HUD.INFO)
		Audio.play("build", -6.0, 0.0)
	elif col is BaseModule:
		var m: BaseModule = col
		if m.contains(player.global_position):
			hud.message("Can't deconstruct the module you're standing in", HUD.WARN)
			return
		player.refund(_cost_of(m.kind))
		for h in m.hatches:
			player.refund(_cost_of("hatch"))
		for r in m.reinforce_sides:
			player.refund(_cost_of("reinforce"))
		base.remove_module(m)
		hud.message("Deconstructed module (refunded)", HUD.INFO)
		Audio.play("build", -6.0, 0.0)


func _cost_of(id: String) -> Dictionary:
	for p in PIECES:
		if p["id"] == id:
			return p["cost"]
	return {}
