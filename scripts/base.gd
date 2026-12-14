class_name Base
extends Node3D
## The player's underwater habitat: grid of modules, power network,
## structural integrity and hull damage.

const CELL := 6.0
const LEVEL_H := 4.5
const SIDE_DIRS: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]

enum { OK, UNPOWERED, BREACH }

var modules := {}            # Vector3i -> BaseModule
var generators: Array[BaseGenerator] = []
var power := 25.0
var hull := 100.0
var integrity := 10.0
var generation := 0.0
var consumption := 0.0
var state := OK
var _t := 0.0
var _last_state := -1


func cell_to_world(c: Vector3i) -> Vector3:
	return Vector3(c.x * CELL, c.y * LEVEL_H, c.z * CELL)


func cell_for_ground(x: float, z: float) -> Vector3i:
	var cx := roundi(x / CELL)
	var cz := roundi(z / CELL)
	var wx := cx * CELL
	var wz := cz * CELL
	var g := Terrain.height_at(wx, wz)
	for o in [Vector2(2.5, 2.5), Vector2(-2.5, 2.5), Vector2(2.5, -2.5), Vector2(-2.5, -2.5)]:
		g = maxf(g, Terrain.height_at(wx + o.x, wz + o.y) - 1.0)
	return Vector3i(cx, ceili((g - 0.5) / LEVEL_H), cz)


func capacity() -> float:
	var rooms := 0
	for m: BaseModule in modules.values():
		if m.kind == "room":
			rooms += 1
	return 50.0 + 75.0 * rooms


func add_module(kind: String, cell: Vector3i) -> BaseModule:
	var m := BaseModule.new()
	m.kind = kind
	m.cell = cell
	m.position = cell_to_world(cell)
	m.name = "%s_%d_%d_%d" % [kind, cell.x, cell.y, cell.z]
	add_child(m)
	modules[cell] = m
	var w := cell_to_world(cell)
	WorldDecor.clear_flora(AABB(w - Vector3(3.2, 30.0, 3.2), Vector3(6.4, 35.0, 6.4)))
	_refresh_around(cell)
	recalc()
	return m


func remove_module(m: BaseModule) -> void:
	modules.erase(m.cell)
	m.queue_free()
	_refresh_around(m.cell)
	recalc()


func add_hatch(m: BaseModule, side: int) -> void:
	m.hatches.append(side)
	m.rebuild()
	recalc()


func add_reinforcement(m: BaseModule, side: int) -> void:
	m.reinforce_sides.append(side)
	m.rebuild()
	recalc()


func add_generator(kind: String, pos: Vector3) -> BaseGenerator:
	var g := BaseGenerator.new()
	g.kind = kind
	g.position = pos
	add_child(g)
	generators.append(g)
	return g


func remove_generator(g: BaseGenerator) -> void:
	generators.erase(g)
	g.queue_free()


func _refresh_around(cell: Vector3i) -> void:
	var cells: Array[Vector3i] = [cell]
	for d in SIDE_DIRS:
		cells.append(cell + d)
	for c in cells:
		if modules.has(c):
			var mod: BaseModule = modules[c]
			for s in 4:
				mod.connections[s] = modules.has(c + SIDE_DIRS[s])
			mod.rebuild()


func recalc() -> void:
	var cost := 0.0
	var reinf := 0
	var depth_sum := 0.0
	for m: BaseModule in modules.values():
		cost += (2.0 if m.kind == "room" else 1.0) + 0.5 * m.hatches.size()
		reinf += m.reinforce_sides.size()
		depth_sum += -m.position.y
	var depth := depth_sum / maxf(1.0, modules.size())
	integrity = 12.0 + 6.0 * reinf - cost * (1.0 + depth / 60.0)
	power = minf(power, capacity())


func is_point_inside(p: Vector3) -> bool:
	for m: BaseModule in modules.values():
		if m.contains(p):
			return true
	return false


func nearest_module(p: Vector3) -> BaseModule:
	var best: BaseModule = null
	var bd := 1e9
	for m: BaseModule in modules.values():
		var d := (m.position + Vector3(0, 2, 0)).distance_to(p)
		if d < bd:
			bd = d
			best = m
	return best


func nearest_module_distance(p: Vector3) -> float:
	var m := nearest_module(p)
	return 1e9 if m == null else (m.position + Vector3(0, 2, 0)).distance_to(p)


func has_air() -> bool:
	return state == OK


func respawn_point() -> Variant:
	for m: BaseModule in modules.values():
		if m.kind == "room" and not m.hatches.is_empty():
			return m.position + Vector3(0, 1.2, 0)
	return null


func repair(player: Player) -> void:
	var hud := Game.instance.hud
	if hull >= 99.9:
		hud.message("Hull is already at full strength.", HUD.INFO)
		return
	if int(player.inventory.get("titanium", 0)) < 1:
		hud.message("Repair needs 1 Titanium.", HUD.WARN)
		return
	player.inventory["titanium"] -= 1
	hull = minf(100.0, hull + 25.0)
	hud.message("Hull patched: %d%%" % int(hull), HUD.GOOD)


func damage_hull(amount: float) -> void:
	hull = maxf(0.0, hull - amount)
	var pl := Game.instance.player
	if pl.in_base:
		pl.shake = 1.4
	Game.instance.hud.message("HULL IMPACT! Hull at %d%%" % int(hull), HUD.DANGER)


func _process(delta: float) -> void:
	if modules.is_empty():
		return
	_t += delta
	generation = 0.0
	for g in generators:
		generation += g.output()
	var inside := Game.instance.player.in_base
	consumption = 0.05 * modules.size() + (0.5 if inside else 0.0)
	power = clampf(power + (generation - consumption) * delta, 0.0, capacity())
	if integrity < 0.0:
		hull = maxf(0.0, hull + integrity * 0.35 * delta)
	if hull <= 25.0:
		state = BREACH
	elif power <= 0.01:
		state = UNPOWERED
	else:
		state = OK
	if state != _last_state:
		_apply_state_materials()
		if _last_state != -1:
			match state:
				BREACH: Game.instance.hud.message("WARNING: HULL BREACH — habitat flooding!", HUD.DANGER)
				UNPOWERED: Game.instance.hud.message("Habitat power depleted. Life support offline.", HUD.WARN)
				OK: Game.instance.hud.message("Life support online.", HUD.GOOD)
		_last_state = state
	for m: BaseModule in modules.values():
		m.set_state(state, _t)


func _apply_state_materials() -> void:
	var strip := BaseModule.m("strip") as StandardMaterial3D
	var screen := BaseModule.m("screen") as StandardMaterial3D
	match state:
		OK:
			strip.emission = Color(0.3, 0.8, 1.0)
			strip.emission_energy_multiplier = 3.0
			screen.emission = Color(0.2, 1.0, 0.8)
			screen.emission_energy_multiplier = 2.0
		UNPOWERED:
			strip.emission_energy_multiplier = 0.0
			screen.emission_energy_multiplier = 0.0
		BREACH:
			strip.emission = Color(1.0, 0.1, 0.05)
			strip.emission_energy_multiplier = 3.0
			screen.emission = Color(1.0, 0.2, 0.1)
			screen.emission_energy_multiplier = 2.0
