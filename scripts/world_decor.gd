class_name WorldDecor
extends RefCounted
## Populates the seafloor: basalt geology, hydrothermal vents, flora,
## fish schools and the Darwin-style arch landmark.

const CHUNK := 120.0

static var flora: Array[MultiMeshInstance3D] = []
## Solid geology footprints (x, z, radius) on a coarse grid, so flora never
## grows out of the inside of a rock.
static var _obstacles := {}
const OB_CELL := 8.0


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
	if not _obstacles.has(k):
		return false
	for o: Vector3 in _obstacles[k]:
		var dx := x - o.x
		var dz := z - o.y
		var rr := o.z + margin
		if dx * dx + dz * dz < rr * rr:
			return true
	return false


## Hide flora instances inside a world-space box (e.g. under a new habitat module).
static func clear_flora(box: AABB) -> void:
	for mmi in flora:
		if not is_instance_valid(mmi) or not mmi.get_aabb().intersects(box):
			continue
		var mm := mmi.multimesh
		for i in mm.instance_count:
			var tr := mm.get_instance_transform(i)
			if box.has_point(tr.origin) or box.grow(1.5).has_point(tr.origin):
				mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), tr.origin))


static func populate(game: Node3D, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "Decor"
	_obstacles.clear()
	game.add_child(root)
	_geology(root, rng)
	_vents(game, root, rng)
	_arch(root)
	_flora(root, rng)
	_fish(root, rng)


static func _rand_xz(rng: RandomNumberGenerator, r := 222.0) -> Vector2:
	return Vector2(rng.randf_range(-r, r), rng.randf_range(-r, r))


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
	cs.shape = mesh.create_convex_shape() if convex else mesh.create_trimesh_shape()
	body.add_child(cs)
	parent.add_child(body)
	return body


static func _geology(root: Node3D, rng: RandomNumberGenerator) -> void:
	# boulders
	for i in 150:
		var p := _rand_xz(rng)
		if p.length() < 12.0:
			continue
		var v := i % 10
		var mesh := AssetFactory.get_mesh("rock_%d" % v, func(): return AssetFactory.rock_mesh(100 + v, 1.0, 0.7, 0.5))
		var s := rng.randf_range(0.8, 4.5)
		var h := Terrain.height_at(p.x, p.y)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, 0)).scaled(Vector3(s, s * rng.randf_range(0.6, 1.2), s))
		_static_mesh(root, mesh, Vector3(p.x, h + s * 0.1, p.y), b)
		add_obstacle(p.x, p.y, s * 1.35)
	# columnar basalt clusters
	for i in 55:
		var p := _rand_xz(rng)
		if p.length() < 25.0:
			continue
		var v := i % 8
		var mesh := AssetFactory.get_mesh("basalt_columns_%d" % v, func(): return AssetFactory.basalt_columns(200 + v))
		var s := rng.randf_range(0.8, 1.8)
		var h := Terrain.height_at(p.x, p.y)
		_static_mesh(root, mesh, Vector3(p.x, h, p.y), Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), false)
		add_obstacle(p.x, p.y, 4.4 * s)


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
	# A collapsed sea arch landmark on the reef edge.
	var base_p := Vector2(-55.0, 70.0)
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


static func _scatter(root: Node3D, mesh: Mesh, mat: Material, count: int, rng: RandomNumberGenerator,
		filter: Callable, scale_min: float, scale_max: float, sink := 0.2) -> void:
	var chunks := {}
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 25:
		tries += 1
		var p := _rand_xz(rng, 228.0)
		var h := Terrain.height_at(p.x, p.y)
		if not filter.call(p.x, p.y, h):
			continue
		var s := rng.randf_range(scale_min, scale_max)
		if is_blocked(p.x, p.y, 0.45 * s):
			continue
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		var key := Vector2i(floori((p.x + 240.0) / CHUNK), floori((p.y + 240.0) / CHUNK))
		if not chunks.has(key):
			chunks[key] = []
		chunks[key].append(Transform3D(b, Vector3(p.x, h - sink, p.y)))
		placed += 1
	for key in chunks:
		var list: Array = chunks[key]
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
		root.add_child(mmi)
		flora.append(mmi)


static func _flat_enough(x: float, z: float, min_up := 0.8) -> bool:
	return Terrain.normal_at(x, z).y > min_up


static func _flora(root: Node3D, rng: RandomNumberGenerator) -> void:
	# Kelp forests on the shallow shelf
	# Giant kelp: olive-brown, translucent blades buoyed by gas bladders
	var kelp_mat := AssetFactory.sway_material(Color(0.6, 0.52, 0.4), 0.5, Color(0, 0, 0), 0.0, 0.9, 1.0)
	for v in 3:
		var kelp := AssetFactory.get_mesh("kelp_%d" % v, func(): return AssetFactory.kelp_mesh(31 + v))
		_scatter(root, kelp, kelp_mat, 260, rng,
			func(x, z, h): return h > -42.0 and Vector2(x, z).length() > 6.0 and _flat_enough(x, z), 0.65, 1.3)
	# Sea fans (gorgonians) - orange, red, purple
	var fan_cols := [Color(0.85, 0.3, 0.08), Color(0.7, 0.08, 0.12), Color(0.45, 0.15, 0.55)]
	for i in 3:
		var fan := AssetFactory.get_mesh("sea_fan_%d" % i, func(): return AssetFactory.sea_fan(400 + i))
		_scatter(root, fan, AssetFactory.sway_material(fan_cols[i], 0.25, Color(0, 0, 0), 0.0, 0.5), 130, rng,
			func(x, z, h): return h > -90.0 and h < -12.0, 0.8, 2.2, 0.1)
	# Tube sponges - yellow / orange
	var sp_cols := [Color(0.9, 0.7, 0.1), Color(0.85, 0.35, 0.1)]
	for i in 2:
		var sp := AssetFactory.get_mesh("sponge_%d" % i, func(): return AssetFactory.tube_sponge(500 + i))
		_scatter(root, sp, AssetFactory.sway_material(sp_cols[i], 0.05, Color(0, 0, 0), 0.0, 0.2), 220, rng,
			func(x, z, h): return h > -70.0 and _flat_enough(x, z, 0.7), 0.8, 1.8, 0.1)
	# Bioluminescent anemones in the deep and near the vents
	var an := AssetFactory.get_mesh("anemone", func(): return AssetFactory.glow_anemone(600))
	_scatter(root, an, null, 300, rng,
		func(x, z, h): return h < -60.0 or Terrain.vent_factor(x, z) > 0.4, 0.8, 2.0, 0.0)
	# Purple abyssal crystal growths on the trench walls (decorative light sources)
	var cr := AssetFactory.get_mesh("deep_crystal", func(): return AssetFactory.crystal_cluster(700, AssetFactory.shared("deep_crystal"), 1.6))
	_scatter(root, cr, null, 180, rng,
		func(x, z, h): return h < -80.0, 0.8, 2.5, 0.3)


static func _fish(root: Node3D, rng: RandomNumberGenerator) -> void:
	var fish := AssetFactory.get_mesh("fish", func(): return AssetFactory.fish_mesh())
	for i in 9:
		var p := _rand_xz(rng, 150.0)
		var h := Terrain.height_at(p.x, p.y)
		var school := FishSchool.new()
		school.setup(fish, Vector3(p.x, lerpf(h, -3.0, 0.45), p.y), rng.randi_range(18, 40), rng.randi())
		root.add_child(school)
	# black-striped salema: big dense silver schools
	var salema := AssetFactory.get_mesh("sl_salema", CreatureMeshes.salema)
	for i in 6:
		var p := _rand_xz(rng, 170.0)
		var h := Terrain.height_at(p.x, p.y)
		var school := FishSchool.new()
		school.setup(salema, Vector3(p.x, lerpf(h, -3.0, 0.5), p.y), rng.randi_range(60, 90), rng.randi(), Vector3(3.5, 1.4, 3.5), 0.7)
		root.add_child(school)
	# pacific creolefish: loose reddish schools near the bottom
	var creole := AssetFactory.get_mesh("sl_creole", CreatureMeshes.creolefish)
	for i in 6:
		var p := _rand_xz(rng, 170.0)
		var h := Terrain.height_at(p.x, p.y)
		var school := FishSchool.new()
		school.setup(creole, Vector3(p.x, h + rng.randf_range(2.5, 5.0), p.y), rng.randi_range(25, 45), rng.randi(), Vector3(5, 1.5, 5), 0.5)
		root.add_child(school)
	# large animals
	for i in 3:
		var p := _rand_xz(rng, 160.0)
		var c := Vector3(p.x, -20.0, p.y)
		for j in rng.randi_range(3, 5):
			var s := SeaCreature.new()
			s.setup("shark", c + Vector3(rng.randf_range(-8, 8), 0, rng.randf_range(-8, 8)), rng.randi(), 70.0)
			root.add_child(s)
	for i in 7:
		var p := _rand_xz(rng, 170.0)
		var s := SeaCreature.new()
		s.setup("ray", Vector3(p.x, Terrain.height_at(p.x, p.y) + 3.0, p.y), rng.randi(), 45.0)
		root.add_child(s)
	for i in 6:
		var p := _rand_xz(rng, 120.0)
		var s := SeaCreature.new()
		s.setup("turtle", Vector3(p.x, Terrain.height_at(p.x, p.y) + 3.0, p.y), rng.randi(), 35.0)
		root.add_child(s)