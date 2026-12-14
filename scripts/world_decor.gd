class_name WorldDecor
extends RefCounted
## Populates the world. Rocks and flora are generated per terrain chunk
## (deterministic per chunk, so a chunk looks the same every time it streams
## back in); vents, the arch landmark and the wildlife are placed once —
## around the dive site and along the coasts of every island.

static var flora: Array[MultiMeshInstance3D] = []
## Solid geology footprints (x, z, radius) on a coarse grid, so flora never
## grows out of the inside of a rock.
static var _obstacles := {}
static var _cleared: Array[AABB] = []
const OB_CELL := 8.0
const DENSITY := 4096.0 / 207936.0   # one 64 m chunk vs. the old 456 m map


static func add_obstacle(x: float, z: float, r: float) -> void:
	var c0 := Vector2i(floori((x - r) / OB_CELL), floori((z - r) / OB_CELL))
	var c1 := Vector2i(floori((x + r) / OB_CELL), floori((z + r) / OB_CELL))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var k := Vector2i(cx, cz)
			if not _obstacles.has(k):
				_obstacles[k] = []
			_obstacles[k].append(Vector3(x, z, r))


static func is_blocked(x: float, z: float, margin := 0.0) -> bool:
	var k := Vector2i(floori(x / OB_CELL), floori(z / OB_CELL))
	if _obstacles.has(k):
		for o: Vector3 in _obstacles[k]:
			var dx := x - o.x
			var dz := z - o.y
			var rr := o.z + margin
			if dx * dx + dz * dz < rr * rr:
				return true
	return false


## Hide flora instances inside a world-space box (e.g. under a new habitat
## module); chunks that stream in later skip the box too.
static func clear_flora(box: AABB) -> void:
	_cleared.append(box.grow(1.5))
	for mmi in flora:
		if not is_instance_valid(mmi) or not mmi.get_aabb().intersects(box):
			continue
		var mm := mmi.multimesh
		for i in mm.instance_count:
			var tr := mm.get_instance_transform(i)
			if box.grow(1.5).has_point(tr.origin):
				mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), tr.origin))


static func _is_cleared(p: Vector3) -> bool:
	for b in _cleared:
		if b.has_point(p):
			return true
	return false


## Fixed landmarks and wildlife (once per game).
static func populate(game: Node3D, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "Decor"
	game.add_child(root)
	_vents(game, root, rng)
	_arch(root)
	_fish(root, rng)


static func _static_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, basis: Basis, convex := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.transform = Transform3D(basis, pos)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = 220.0
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	# collision shapes are shared per mesh (building them is the slow part)
	var key := [mesh.get_instance_id(), convex]
	if not _shapes.has(key):
		_shapes[key] = mesh.create_convex_shape() if convex else mesh.create_trimesh_shape()
	cs.shape = _shapes[key]
	body.add_child(cs)
	parent.add_child(body)
	return body


# ------------------------------------------------------------------ per chunk

static func populate_chunk(chunk: Node3D, key: Vector2i, size: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(key.x * 7919 + 13, key.y * 104729 + 7))
	var o := Vector2(key.x * size, key.y * size)
	var rp := func() -> Vector2: return o + Vector2(rng.randf() * size, rng.randf() * size)
	var m := _chunk_meshes()
	# boulders (also on the islands: lava blocks)
	for i in _count(rng, 150):
		var p: Vector2 = rp.call()
		if p.length() < 12.0:
			continue
		var v := rng.randi() % 10
		var s := rng.randf_range(0.8, 4.5)
		var h := Terrain.height_at(p.x, p.y)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, 0)).scaled(Vector3(s, s * rng.randf_range(0.6, 1.2), s))
		_static_mesh(chunk, m["rock_%d" % v], Vector3(p.x, h + s * 0.1, p.y), b)
		add_obstacle(p.x, p.y, s * 1.35)
	# columnar basalt
	for i in _count(rng, 55):
		var p: Vector2 = rp.call()
		if p.length() < 25.0:
			continue
		var v := rng.randi() % 8
		var s := rng.randf_range(0.8, 1.8)
		var h := Terrain.height_at(p.x, p.y)
		if h > -4.0 - 7.0 * s:   # submerged only (they are sea-floor formations)
			continue
		_static_mesh(chunk, m["basalt_%d" % v], Vector3(p.x, h, p.y), Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), false)
		add_obstacle(p.x, p.y, 4.4 * s)
	# flora
	for kind: Array in m["flora"]:
		_scatter(chunk, kind[0], kind[1], _count(rng, kind[2]), rng, rp, kind[3], kind[4], kind[5], kind[6])


static func _count(rng: RandomNumberGenerator, old_total: int) -> int:
	var c := old_total * DENSITY
	return int(c) + (1 if rng.randf() < c - int(c) else 0)


static var _meshes := {}
static var _shapes := {}

static func _chunk_meshes() -> Dictionary:
	if not _meshes.is_empty():
		return _meshes
	for v in 10:
		_meshes["rock_%d" % v] = AssetFactory.get_mesh("rock_%d" % v, func(): return AssetFactory.rock_mesh(100 + v, 1.0, 0.7, 0.5))
	for v in 8:
		_meshes["basalt_%d" % v] = AssetFactory.get_mesh("basalt_columns_%d" % v, func(): return AssetFactory.basalt_columns(200 + v))
	var fl := []
	# Giant kelp: olive-brown, translucent blades buoyed by gas bladders
	var kelp_mat := AssetFactory.sway_material(Color(0.6, 0.52, 0.4), 0.5, Color(0, 0, 0), 0.0, 0.9, 1.0)
	for v in 3:
		var kelp := AssetFactory.get_mesh("kelp_%d" % v, func(): return AssetFactory.kelp_mesh(31 + v))
		fl.append([kelp, kelp_mat, 260, func(x, z, h): return h > -42.0 and h < -11.0 and Vector2(x, z).length() > 6.0 and _flat_enough(x, z), 0.65, 1.3, 0.2])
	# Sea fans (gorgonians) - orange, red, purple
	var fan_cols := [Color(0.85, 0.3, 0.08), Color(0.7, 0.08, 0.12), Color(0.45, 0.15, 0.55)]
	for i in 3:
		var fan := AssetFactory.get_mesh("sea_fan_%d" % i, func(): return AssetFactory.sea_fan(400 + i))
		fl.append([fan, AssetFactory.sway_material(fan_cols[i], 0.25, Color(0, 0, 0), 0.0, 0.5), 130, func(x, z, h): return h > -90.0 and h < -12.0, 0.8, 2.2, 0.1])
	# Tube sponges - yellow / orange
	var sp_cols := [Color(0.9, 0.7, 0.1), Color(0.85, 0.35, 0.1)]
	for i in 2:
		var sp := AssetFactory.get_mesh("sponge_%d" % i, func(): return AssetFactory.tube_sponge(500 + i))
		fl.append([sp, AssetFactory.sway_material(sp_cols[i], 0.05, Color(0, 0, 0), 0.0, 0.2), 220, func(x, z, h): return h > -70.0 and h < -3.0 and _flat_enough(x, z, 0.7), 0.8, 1.8, 0.1])
	# Bioluminescent anemones in the deep and near the vents
	var an := AssetFactory.get_mesh("anemone", func(): return AssetFactory.glow_anemone(600))
	fl.append([an, null, 300, func(x, z, h): return h < -60.0 or (h < -5.0 and Terrain.vent_factor(x, z) > 0.4), 0.8, 2.0, 0.0])
	# Purple abyssal crystal growths in the deep
	var cr := AssetFactory.get_mesh("deep_crystal", func(): return AssetFactory.crystal_cluster(700, AssetFactory.shared("deep_crystal"), 1.6))
	fl.append([cr, null, 180, func(x, z, h): return h < -80.0, 0.8, 2.5, 0.3])
	_meshes["flora"] = fl
	return _meshes


static func _scatter(parent: Node3D, mesh: Mesh, mat: Material, count: int, rng: RandomNumberGenerator,
		rp: Callable, filter: Callable, scale_min: float, scale_max: float, sink: float) -> void:
	var list := []
	var tries := 0
	while list.size() < count and tries < count * 6:
		tries += 1
		var p: Vector2 = rp.call()
		var h := Terrain.height_at(p.x, p.y)
		if not filter.call(p.x, p.y, h):
			continue
		var s := rng.randf_range(scale_min, scale_max)
		if is_blocked(p.x, p.y, 0.45 * s):
			continue
		var pos := Vector3(p.x, h - sink, p.y)
		if _is_cleared(pos):
			continue
		list.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), pos))
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if mat != null:
		mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mmi.visibility_range_end = 95.0
	parent.add_child(mmi)
	flora.append(mmi)
	mmi.tree_exiting.connect(func(): flora.erase(mmi))


static func _flat_enough(x: float, z: float, min_up := 0.8) -> bool:
	return Terrain.normal_at(x, z).y > min_up


# ------------------------------------------------------------------ landmarks

static func _vents(game: Node3D, root: Node3D, rng: RandomNumberGenerator) -> void:
	var c := Terrain.VENT_CENTER
	for i in 8:
		var a := i * TAU / 8.0 + rng.randf_range(-0.3, 0.3)
		var d := rng.randf_range(8.0, 40.0)
		var x := c.x + cos(a) * d
		var z := c.y + sin(a) * d
		var h := Terrain.height_at(x, z)
		var mesh: ArrayMesh = AssetFactory.get_mesh("vent_%d" % (i % 4), func(): return AssetFactory.vent_chimney(300 + i % 4))
		var body := _static_mesh(root, mesh, Vector3(x, h, z), Basis(), false)
		add_obstacle(x, z, 3.0)
		var top_h: float = mesh.get_meta("height", 6.0)
		var off: Vector3 = mesh.get_meta("top_offset", Vector3.ZERO)
		var top := Vector3(x, h + top_h, z) + off
		game.vents.append(top)
		var smoke := AssetFactory.make_particles(70, 7.0, 0.35, Color(0.55, 0.5, 0.45, 0.45),
				Vector3(0.4, 0.2, 0.4), Vector2(1.5, 3.0), Vector3(0, 0.6, 0), Vector3.UP, 12.0)
		smoke.position = top - body.position + Vector3(0, 0.3, 0)
		body.add_child(smoke)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.45, 0.12)
		light.light_energy = 2.5
		light.omni_range = 16.0
		light.position = top - body.position + Vector3(0, 0.8, 0)
		body.add_child(light)
		game.vent_lights.append(light)


static func _arch(root: Node3D) -> void:
	# A collapsed sea arch landmark near the dive site.
	var a: Variant = Terrain.meta.get("arch")
	var base_p := Vector2(a[0], a[1]) if a is Array else Vector2(-55.0, 70.0)
	var h := Terrain.height_at(base_p.x, base_p.y)
	var arch := Node3D.new()
	arch.name = "SunkenArch"
	arch.position = Vector3(base_p.x, h, base_p.y)
	root.add_child(arch)
	for side in [-1.0, 1.0]:
		add_obstacle(base_p.x + side * 9.0, base_p.y, 5.0)
	var rock := AssetFactory.get_mesh("rock_arch", func(): return AssetFactory.rock_mesh(911, 1.0, 1.0, 0.35, AssetFactory.shared("ash_rock")))
	for side in [-1.0, 1.0]:
		for k in 4:
			_static_mesh(arch, rock, Vector3(side * 9.0, 2.0 + k * 4.0, 0.0), Basis(Vector3.UP, k * 1.3).scaled(Vector3(4.5 - k * 0.4, 3.2, 4.5 - k * 0.3)))
	for k in 6:
		var t := (k + 0.5) / 6.0
		_static_mesh(arch, rock, Vector3(lerpf(-9.0, 9.0, t), 17.5 + sin(t * PI) * 2.0, 0.0), Basis(Vector3.UP, k).scaled(Vector3(3.2, 2.6, 4.0)))


## Random sea point around a centre, at least min_depth deep.
static func sea_point(rng: RandomNumberGenerator, center: Vector2, r: float, min_depth := 8.0) -> Vector2:
	var p := center
	for i in 30:
		p = center + Vector2(rng.randf_range(-r, r), rng.randf_range(-r, r))
		if Terrain.height_at(p.x, p.y) < -min_depth:
			return p
	return center


static func _fish(root: Node3D, rng: RandomNumberGenerator) -> void:
	var fish := AssetFactory.get_mesh("fish", func(): return AssetFactory.fish_mesh())
	var salema := AssetFactory.get_mesh("sl_salema", CreatureMeshes.salema)
	var creole := AssetFactory.get_mesh("sl_creole", CreatureMeshes.creolefish)
	var angel := AssetFactory.get_mesh("sl_angel", CreatureMeshes.king_angelfish)
	var surgeon := AssetFactory.get_mesh("sl_surgeon", CreatureMeshes.yellowtail_surgeonfish)
	var idol := AssetFactory.get_mesh("sl_idol", CreatureMeshes.moorish_idol)
	var parrot := AssetFactory.get_mesh("sl_parrot", CreatureMeshes.bluechin_parrotfish)
	# real Galápagos reef fish: surgeonfish rove in big schools, the others
	# keep near the bottom in small groups
	for i in 5:
		_school(root, rng, surgeon, sea_point(rng, Vector2.ZERO, 160.0), 30, 60, Vector3(4, 1.2, 4), 0.6, -1.0)
	for i in 8:
		_school(root, rng, angel, sea_point(rng, Vector2.ZERO, 150.0), 2, 5, Vector3(2.5, 0.8, 2.5), 0.25, -1.0)
	for i in 7:
		_school(root, rng, idol, sea_point(rng, Vector2.ZERO, 150.0), 2, 6, Vector3(2, 0.7, 2), 0.25, -1.0)
	for i in 6:
		_school(root, rng, parrot, sea_point(rng, Vector2.ZERO, 160.0), 3, 8, Vector3(3, 0.8, 3), 0.3, -1.0)
	# the dive site: rich and busy
	for i in 9:
		_school(root, rng, fish, sea_point(rng, Vector2.ZERO, 150.0), 18, 40, Vector3(3, 1.2, 3), 1.0, 0.45)
	for i in 6:
		_school(root, rng, salema, sea_point(rng, Vector2.ZERO, 170.0), 60, 90, Vector3(3.5, 1.4, 3.5), 0.7, 0.5)
	for i in 6:
		_school(root, rng, creole, sea_point(rng, Vector2.ZERO, 170.0), 25, 45, Vector3(5, 1.5, 5), 0.5, -1.0)
	for i in 3:
		_sharks(root, rng, sea_point(rng, Vector2.ZERO, 160.0, 25.0))
	for i in 7:
		_creature(root, rng, "ray", sea_point(rng, Vector2.ZERO, 170.0), 45.0)
	for i in 6:
		_creature(root, rng, "turtle", sea_point(rng, Vector2.ZERO, 120.0), 35.0)
	# every island's coast has its own life
	var kinds := [salema, creole, fish]
	var reef := [surgeon, angel, idol, parrot]
	for isl: Dictionary in Terrain.meta.get("islands", []):
		var spots: Array = isl.get("spots", [])
		for si in spots.size():
			var s: Array = spots[si]
			var c := Vector2(s[0], s[1])
			if c.length() < 220.0:
				continue   # the dive site is already populated
			var k := (si + rng.randi()) % 3
			_school(root, rng, kinds[k], sea_point(rng, c, 20.0), 30 if k == 0 else 20, 70 if k == 0 else 40,
				Vector3(3.5, 1.4, 3.5) if k == 0 else Vector3(4, 1.4, 4), 0.6, 0.5 if k != 1 else -1.0)
			var rk: Mesh = reef[(si + rng.randi()) % reef.size()]
			_school(root, rng, rk, sea_point(rng, c, 18.0), 25 if rk == surgeon else 2, 50 if rk == surgeon else 6,
				Vector3(3, 1.0, 3), 0.3, -1.0)
			if si % 2 == 0:
				_creature(root, rng, ["turtle", "ray", "turtle"][rng.randi() % 3], sea_point(rng, c, 20.0), 35.0)
		if isl.get("kind", "") == "island" and spots.size() > 2:
			var c2 := Vector2(spots[1][0], spots[1][1])
			if c2.length() > 220.0:
				_sharks(root, rng, sea_point(rng, c2, 40.0, 25.0))


static func _school(root: Node3D, rng: RandomNumberGenerator, mesh: Mesh, p: Vector2, nmin: int, nmax: int,
		spread: Vector3, orbit: float, up: float) -> void:
	var h := Terrain.height_at(p.x, p.y)
	var y := lerpf(h, -3.0, up) if up >= 0.0 else h + rng.randf_range(2.5, 5.0)
	var school := FishSchool.new()
	school.setup(mesh, Vector3(p.x, minf(y, -2.5), p.y), rng.randi_range(nmin, nmax), rng.randi(), spread, orbit)
	root.add_child(school)


static func _creature(root: Node3D, rng: RandomNumberGenerator, kind: String, p: Vector2, area: float) -> void:
	var s := SeaCreature.new()
	s.setup(kind, Vector3(p.x, minf(Terrain.height_at(p.x, p.y) + 3.0, -3.0), p.y), rng.randi(), area)
	root.add_child(s)


static func _sharks(root: Node3D, rng: RandomNumberGenerator, p: Vector2) -> void:
	var c := Vector3(p.x, maxf(-20.0, Terrain.height_at(p.x, p.y) + 6.0), p.y)
	for j in rng.randi_range(3, 5):
		var s := SeaCreature.new()
		s.setup("shark", c + Vector3(rng.randf_range(-8, 8), 0, rng.randf_range(-8, 8)), rng.randi(), 70.0)
		root.add_child(s)
