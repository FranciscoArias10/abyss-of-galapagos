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
	# boulders & living reef outcrops (on islands: lava blocks; submerged: multi-rock coral outcrops)
	var reef_rocks: Array = []   # [Vector3 pos, float radius, float top_h]
	for i in _count(rng, 300):
		var p: Vector2 = rp.call()
		if p.length() < 9.0:
			continue
		var v := rng.randi() % 10
		var s := rng.randf_range(1.1, 5.2)
		var sy := s * rng.randf_range(0.65, 1.35)
		var h := Terrain.height_at(p.x, p.y)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, 0)).scaled(Vector3(s, sy, s))
		var rpos := Vector3(p.x, h + s * 0.08, p.y)
		_static_mesh(chunk, m["rock_%d" % v], rpos, b)
		add_obstacle(p.x, p.y, s * 1.15)
		if h < -1.8 and h > -60.0:
			reef_rocks.append([rpos, s, sy])
			# cluster 1-2 smaller companion rocks beside large submerged boulders to form natural reef ledges
			if s > 2.2:
				for _sub in rng.randi_range(1, 2):
					var sa := rng.randf() * TAU
					var sd := s * rng.randf_range(0.75, 1.25)
					var sx := p.x + cos(sa) * sd
					var sz := p.y + sin(sa) * sd
					var sh := Terrain.height_at(sx, sz)
					if sh < -1.6:
						var ss := s * rng.randf_range(0.45, 0.72)
						var ssy := ss * rng.randf_range(0.6, 1.15)
						var sb := Basis.from_euler(Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * TAU, 0)).scaled(Vector3(ss, ssy, ss))
						var srpos := Vector3(sx, sh + ss * 0.06, sz)
						_static_mesh(chunk, m["rock_%d" % (rng.randi() % 10)], srpos, sb)
						add_obstacle(sx, sz, ss * 1.1)
						reef_rocks.append([srpos, ss, ssy])
	# columnar basalt
	for i in _count(rng, 55):
		var p: Vector2 = rp.call()
		if p.length() < 25.0:
			continue
		var v := rng.randi() % 8
		var s := rng.randf_range(0.8, 1.8)
		var h := Terrain.height_at(p.x, p.y)
		if h > -4.5 - 7.0 * s:   # submerged only (they are sea-floor formations)
			continue
		_static_mesh(chunk, m["basalt_%d" % v], Vector3(p.x, h, p.y), Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), false)
		add_obstacle(p.x, p.y, 4.4 * s)
	# living reef ecosystems: rock-colonizing corals/sponges/fans, seagrass carpets,
	# depth-clamped kelp groves (never protruding into air), and deep bioluminescent flora
	_populate_reef_flora(chunk, m, rng, rp, reef_rocks)


static func _count(rng: RandomNumberGenerator, old_total: int) -> int:
	var c := old_total * DENSITY
	return int(c) + (1 if rng.randf() < c - int(c) else 0)


## Smooth deterministic patch field in [-1, 1] for grouping seagrass, corals and kelp groves.
static func _patch_field(x: float, z: float, scale := 0.045, off := 0.0) -> float:
	var a := sin(x * scale + off) * cos(z * scale * 0.87 - off * 0.7)
	var b := sin((x * 0.73 - z * 0.68) * scale * 2.15 + off * 1.9) * 0.55
	var c := cos((x * 0.52 + z * 0.85) * scale * 4.1 - off * 1.3) * 0.25
	return clampf(a + b + c, -1.0, 1.0)


## Aligns an object's local +Y partially toward terrain normal `n` with random yaw and scale.
static func _aligned_basis(n: Vector3, yaw: float, scl: Vector3, align := 0.65) -> Basis:
	var up := Vector3.UP.lerp(n.normalized(), align).normalized()
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := fwd.cross(up)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	right = right.normalized()
	fwd = up.cross(right).normalized()
	return Basis(right, up, -fwd).scaled(scl)


static func _emit_multimesh(parent: Node3D, mesh: Mesh, mat: Material, list: Array, vis_end := 95.0, shadows := true) -> void:
	if list.is_empty() or mesh == null:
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
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	parent.add_child(mmi)
	flora.append(mmi)
	mmi.tree_exiting.connect(func(): flora.erase(mmi))


static var _meshes := {}
static var _shapes := {}

static func _chunk_meshes() -> Dictionary:
	if not _meshes.is_empty():
		return _meshes
	for v in 10:
		_meshes["rock_%d" % v] = AssetFactory.get_mesh("rock_%d" % v, func(): return AssetFactory.rock_mesh(100 + v, 1.0, 0.7, 0.5))
	for v in 8:
		_meshes["basalt_%d" % v] = AssetFactory.get_mesh("basalt_columns_%d" % v, func(): return AssetFactory.basalt_columns(200 + v))

	# Sculpted PBR reef assets built by tools/blender/make_reef.py
	for base_id in ["brain_coral", "table_coral", "branch_coral", "sponge", "sea_fan", "sea_grass", "kelp", "anemone"]:
		for v in 2:
			var id := "%s_%d" % [base_id, v]
			_meshes[id] = AssetFactory.reef_mesh(id)
	_meshes["deep_crystal"] = AssetFactory.get_mesh("deep_crystal", func(): return AssetFactory.crystal_cluster(700, AssetFactory.shared("deep_crystal"), 1.6))

	# Curated Galápagos + Subnautica-inspired PBR materials (each blends between two natural colony hues)
	_meshes["mats"] = {
		# Brain / boulder corals (Pavona / Porites): warm ochre-terracotta & reef olive-gold
		"brain_warm": AssetFactory.reef_material("coral_brain", Color(0.92, 0.56, 0.30), Color(0.82, 0.68, 0.34), 0.0, 0.0, 0.76, 0.06, 1.15, 1.2),
		"brain_mauve": AssetFactory.reef_material("coral_brain", Color(0.68, 0.42, 0.56), Color(0.54, 0.58, 0.38), 0.0, 0.0, 0.78, 0.06, 1.15, 1.2),
		# Tiered table / plate corals (Montipora / Pavona): coral-rose & terracotta-amber with pale living rims
		"table_coral": AssetFactory.reef_material("coral_plate", Color(0.86, 0.38, 0.34), Color(0.90, 0.58, 0.28), 0.02, 0.0, 0.72, 0.14, 1.05, 1.0),
		"table_plum": AssetFactory.reef_material("coral_plate", Color(0.60, 0.32, 0.58), Color(0.36, 0.56, 0.58), 0.02, 0.0, 0.72, 0.14, 1.05, 1.0),
		# Branching cauliflower coral (Pocillopora): sunlit cream-peach & coral-pink clusters
		"branch_warm": AssetFactory.reef_material("coral_plate", Color(0.94, 0.66, 0.48), Color(0.88, 0.78, 0.52), 0.03, 0.0, 0.74, 0.12, 0.95, 1.6),
		"branch_rose": AssetFactory.reef_material("coral_plate", Color(0.84, 0.36, 0.44), Color(0.64, 0.42, 0.68), 0.03, 0.0, 0.74, 0.12, 0.95, 1.6),
		# Organic porous sea sponges (replaces flat cylinders): ochre-rust & deep plum-burgundy
		"sponge_ochre": AssetFactory.reef_material("sponge", Color(0.86, 0.54, 0.22), Color(0.76, 0.36, 0.20), 0.06, 0.0, 0.85, 0.08, 1.25, 1.1),
		"sponge_plum": AssetFactory.reef_material("sponge", Color(0.56, 0.24, 0.42), Color(0.74, 0.44, 0.30), 0.06, 0.0, 0.85, 0.08, 1.25, 1.1),
		# Reticulated gorgonian sea fans (Pacifigorgia): crimson-red, fiery orange, royal purple
		"fan_red": AssetFactory.reef_material("gorgonian", Color(0.86, 0.20, 0.14), Color(0.94, 0.42, 0.14), 0.28, 0.35, 0.68, 0.45, 0.9, 1.5),
		"fan_purple": AssetFactory.reef_material("gorgonian", Color(0.58, 0.20, 0.62), Color(0.76, 0.24, 0.42), 0.28, 0.35, 0.68, 0.45, 0.9, 1.5),
		# Seagrass / Sargassum reef carpets: sunlit golden-amber & lush olive-emerald (Subnautica look!)
		"grass_gold": AssetFactory.reef_material("kelp", Color(0.94, 0.74, 0.26), Color(0.58, 0.70, 0.24), 0.45, 0.95, 0.42, 0.85, 0.75, 1.0, Color(0, 0, 0), 0.0, false, 0.35),
		"grass_olive": AssetFactory.reef_material("kelp", Color(0.42, 0.62, 0.26), Color(0.74, 0.66, 0.24), 0.45, 0.95, 0.44, 0.80, 0.75, 1.0, Color(0, 0, 0), 0.0, false, 0.35),
		# Multi-stipe underwater kelp forest clumps: warm olive-amber translucent blades + subtle golden bladders
		"kelp": AssetFactory.reef_material("kelp", Color(0.68, 0.60, 0.28), Color(0.46, 0.56, 0.24), 0.55, 1.05, 0.38, 0.95, 0.85, 1.0, Color(1.0, 0.76, 0.20), 1.4, true, 0.35),
		# Shallow reef anemones / cup corals (Tubastraea): teal-coral flesh + warm glowing golden heart
		"anemone_sun": AssetFactory.reef_material("anemone", Color(0.28, 0.64, 0.62), Color(0.76, 0.38, 0.34), 0.24, 0.65, 0.40, 0.45, 0.85, 1.0, Color(1.0, 0.74, 0.14), 2.4, true, 0.4),
		# Deep / vent bioluminescent anemones: dark indigo flesh + bright cyan-teal bioluminescence
		"anemone_deep": AssetFactory.reef_material("anemone", Color(0.20, 0.26, 0.40), Color(0.32, 0.20, 0.42), 0.24, 0.65, 0.38, 0.40, 0.85, 1.0, Color(0.14, 0.96, 0.86), 3.4, true, 0.45),
	}
	return _meshes


## Populates a terrain chunk with realistic, clustered reef ecosystems:
## 1. Living rock colonies (table corals on flanks, brain & branching corals,
##    organic sponges, sea fans, anemones and seagrass collars hugging rocks).
## 2. Sunlit shallow seagrass & coral garden patches separated by open rippled sand.
## 3. Dense underwater kelp groves whose height is strictly clamped below sea level.
## 4. Deep-water bioluminescent anemones, wall gorgonians and abyssal crystals.
static func _populate_reef_flora(chunk: Node3D, m: Dictionary, rng: RandomNumberGenerator, rp: Callable, reef_rocks: Array) -> void:
	var mats: Dictionary = m["mats"]
	# buckets: key -> Array[Transform3D]
	var buckets := {}
	var add_inst := func(bkey: String, xf: Transform3D) -> void:
		if _is_cleared(xf.origin):
			return
		if not buckets.has(bkey):
			buckets[bkey] = []
		buckets[bkey].append(xf)

	# --- 1. COLONIZE SUBMERGED ROCKS (the Subnautica / Galápagos living-reef look)
	for entry: Array in reef_rocks:
		var rpos: Vector3 = entry[0]
		var rrad: float = entry[1]
		var rsy: float = entry[2]
		var depth := -rpos.y
		var shallow := depth < 28.0
		# tiered table corals jutting horizontally from rock flanks & ledges
		var n_tables := rng.randi_range(2, 4) if rrad > 1.8 else rng.randi_range(1, 2)
		for _t in n_tables:
			var a := rng.randf() * TAU
			var dist := rrad * rng.randf_range(0.70, 1.05)
			var px := rpos.x + cos(a) * dist
			var pz := rpos.z + sin(a) * dist
			var gh := Terrain.height_at(px, pz)
			var py := maxf(gh + 0.08, rpos.y + rng.randf_range(0.05, rsy * 0.48))
			if py > -1.3:
				continue
			var s := rng.randf_range(0.85, 1.55) * clampf(rrad * 0.42, 0.7, 1.25)
			var out_n := Vector3(cos(a) * 0.35, 1.0, sin(a) * 0.35).normalized()
			var k := "table_coral_%d|%s" % [rng.randi() % 2, "table_coral" if rng.randf() < 0.65 else "table_plum"]
			add_inst.call(k, Transform3D(_aligned_basis(out_n, a + rng.randf_range(-0.5, 0.5), Vector3.ONE * s, 0.55), Vector3(px, py, pz)))

		# massive brain & branching corals densely clustering around rock shoulders and bases
		var n_corals := rng.randi_range(3, 6) if shallow else rng.randi_range(2, 3)
		for _c in n_corals:
			var a := rng.randf() * TAU
			var dist := rrad * rng.randf_range(0.75, 1.45)
			var px := rpos.x + cos(a) * dist
			var pz := rpos.z + sin(a) * dist
			var gh := Terrain.height_at(px, pz)
			if gh > -1.4:
				continue
			var nrm := Terrain.normal_at(px, pz)
			var s := rng.randf_range(0.80, 1.55)
			if rng.randf() < 0.52:
				var k := "brain_coral_%d|%s" % [rng.randi() % 2, "brain_warm" if rng.randf() < 0.68 else "brain_mauve"]
				add_inst.call(k, Transform3D(_aligned_basis(nrm, rng.randf() * TAU, Vector3(s, s * rng.randf_range(0.85, 1.2), s), 0.75), Vector3(px, gh - 0.08, pz)))
			else:
				var k := "branch_coral_%d|%s" % [rng.randi() % 2, "branch_warm" if rng.randf() < 0.58 else "branch_rose"]
				add_inst.call(k, Transform3D(_aligned_basis(nrm, rng.randf() * TAU, Vector3.ONE * s * 0.95, 0.7), Vector3(px, gh - 0.06, pz)))

		# organic sea sponges tucked against rock crevices (never isolated on bare sand!)
		for _sp in rng.randi_range(1, 2):
			if rng.randf() > 0.72:
				continue
			var a := rng.randf() * TAU
			var dist := rrad * rng.randf_range(0.85, 1.38)
			var px := rpos.x + cos(a) * dist
			var pz := rpos.z + sin(a) * dist
			var gh := Terrain.height_at(px, pz)
			if gh < -2.0:
				var s := rng.randf_range(0.75, 1.35)
				var k := "sponge_%d|%s" % [rng.randi() % 2, "sponge_ochre" if rng.randf() < 0.55 else "sponge_plum"]
				add_inst.call(k, Transform3D(_aligned_basis(Terrain.normal_at(px, pz), rng.randf() * TAU, Vector3.ONE * s, 0.5), Vector3(px, gh - 0.05, pz)))

		# gorgonian sea fans perched on rocky rims & edges
		if depth > 3.2:
			for _fn in rng.randi_range(1, 2):
				if rng.randf() > 0.70:
					continue
				var a := rng.randf() * TAU
				var dist := rrad * rng.randf_range(0.72, 1.25)
				var px := rpos.x + cos(a) * dist
				var pz := rpos.z + sin(a) * dist
				var gh := Terrain.height_at(px, pz)
				if gh < -2.8:
					var s := rng.randf_range(0.95, 1.85)
					var k := "sea_fan_%d|%s" % [rng.randi() % 2, "fan_red" if rng.randf() < 0.65 else "fan_purple"]
					add_inst.call(k, Transform3D(_aligned_basis(Terrain.normal_at(px, pz), rng.randf() * TAU, Vector3.ONE * s, 0.35), Vector3(px, gh - 0.05, pz)))

		# lush golden-olive seagrass skirt hugging shallow rocks + glowing sun-anemone accents
		if shallow:
			var n_grass := rng.randi_range(6, 11)
			for _g in n_grass:
				var a := rng.randf() * TAU
				var dist := rrad * rng.randf_range(0.95, 2.05)
				var px := rpos.x + cos(a) * dist
				var pz := rpos.z + sin(a) * dist
				var gh := Terrain.height_at(px, pz)
				if gh > -1.3 or gh < -28.0:
					continue
				var s := rng.randf_range(0.95, 1.65)
				var k := "sea_grass_%d|%s" % [rng.randi() % 2, "grass_gold" if rng.randf() < 0.62 else "grass_olive"]
				add_inst.call(k, Transform3D(_aligned_basis(Terrain.normal_at(px, pz), rng.randf() * TAU, Vector3(s, s * rng.randf_range(0.8, 1.25), s), 0.65), Vector3(px, gh - 0.05, pz)))
			for _an in rng.randi_range(1, 2):
				if rng.randf() > 0.70:
					continue
				var a := rng.randf() * TAU
				var dist := rrad * rng.randf_range(1.0, 1.85)
				var px := rpos.x + cos(a) * dist
				var pz := rpos.z + sin(a) * dist
				var gh := Terrain.height_at(px, pz)
				if gh < -1.7 and gh > -26.0:
					var s := rng.randf_range(0.65, 1.15)
					var k := "anemone_%d|anemone_sun" % (rng.randi() % 2)
					add_inst.call(k, Transform3D(_aligned_basis(Terrain.normal_at(px, pz), rng.randf() * TAU, Vector3.ONE * s, 0.7), Vector3(px, gh - 0.03, pz)))

	# --- 2. SUNLIT SHALLOW SEAGRASS CARPETS & CORAL GARDENS (lush overlapping patches!)
	var meadow_centers := _count(rng, 720)
	var tries := 0
	var placed := 0
	while placed < meadow_centers and tries < meadow_centers * 4:
		tries += 1
		var p: Vector2 = rp.call()
		var h := Terrain.height_at(p.x, p.y)
		if h > -1.5 or h < -26.0:
			continue
		var pf := _patch_field(p.x, p.y, 0.062, 1.7)
		if pf < 0.14 or is_blocked(p.x, p.y, 0.4):
			continue
		if Terrain.normal_at(p.x, p.y).y < 0.72:
			continue
		placed += 1
		var mat_id := "grass_gold" if _patch_field(p.x, p.y, 0.085, 4.3) > -0.10 else "grass_olive"
		# tight overlapping carpet of 5-8 seagrass clumps
		for _cl in rng.randi_range(5, 8):
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.0, 2.6)
			var gx := p.x + cos(a) * d
			var gz := p.y + sin(a) * d
			var gh := Terrain.height_at(gx, gz)
			if gh > -1.4 or gh < -27.0 or is_blocked(gx, gz, 0.25):
				continue
			var nrm := Terrain.normal_at(gx, gz)
			var s := rng.randf_range(0.95, 1.70) * (1.1 - d * 0.12)
			var k := "sea_grass_%d|%s" % [rng.randi() % 2, mat_id]
			add_inst.call(k, Transform3D(_aligned_basis(nrm, rng.randf() * TAU, Vector3(s, s * rng.randf_range(0.8, 1.25), s), 0.72), Vector3(gx, gh - 0.06, gz)))
		# glowing golden sun-anemones & coral accents nestled inside the seagrass carpet (Subnautica photo 1!)
		for _an in rng.randi_range(1, 2):
			if rng.randf() > 0.65:
				continue
			var ax := p.x + rng.randf_range(-1.8, 1.8)
			var az := p.y + rng.randf_range(-1.8, 1.8)
			var ah := Terrain.height_at(ax, az)
			if ah < -1.8:
				var sa := rng.randf_range(0.65, 1.10)
				add_inst.call("anemone_%d|anemone_sun" % (rng.randi() % 2), Transform3D(_aligned_basis(Terrain.normal_at(ax, az), rng.randf() * TAU, Vector3.ONE * sa, 0.75), Vector3(ax, ah - 0.03, az)))
		if rng.randf() < 0.55:
			var cx := p.x + rng.randf_range(-1.6, 1.6)
			var cz := p.y + rng.randf_range(-1.6, 1.6)
			var ch := Terrain.height_at(cx, cz)
			if ch < -1.8:
				var sc := rng.randf_range(0.75, 1.35)
				var ck := "branch_coral_%d|%s" % [rng.randi() % 2, "branch_warm" if rng.randf() < 0.55 else "branch_rose"]
				add_inst.call(ck, Transform3D(_aligned_basis(Terrain.normal_at(cx, cz), rng.randf() * TAU, Vector3.ONE * sc, 0.7), Vector3(cx, ch - 0.05, cz)))

	# --- 3. CLUSTERED UNDERWATER KELP FOREST GROVES (dense stands, STRICTLY below water surface!)
	var kelp_groves := _count(rng, 210)
	tries = 0
	placed = 0
	while placed < kelp_groves and tries < kelp_groves * 6:
		tries += 1
		var p: Vector2 = rp.call()
		if p.length() < 9.0:
			continue
		var h := Terrain.height_at(p.x, p.y)
		if h > -7.5 or h < -44.0:
			continue
		if _patch_field(p.x, p.y, 0.042, 7.2) < 0.14:
			continue
		if not _flat_enough(p.x, p.y, 0.76) or is_blocked(p.x, p.y, 0.5):
			continue
		placed += 1
		# dense grove cluster of 3-5 kelp clumps standing together (Subnautica Kelp Forest feel!)
		for _st in rng.randi_range(3, 5):
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.0, 2.8)
			var kx := p.x + cos(a) * d
			var kz := p.y + sin(a) * d
			var kh := Terrain.height_at(kx, kz)
			if kh > -7.2 or kh < -45.0 or is_blocked(kx, kz, 0.4):
				continue
			var kv := rng.randi() % 2
			var base_h := 6.2 if kv == 0 else 7.4
			var depth := -kh
			# STRICT depth clamp: tallest canopy stays at least 1.8 m below y = 0 (never pokes into air!)
			var max_sy := clampf((depth - 1.8) / base_h, 0.42, 1.50)
			var sx := rng.randf_range(0.90, 1.35)
			var sy := minf(rng.randf_range(0.85, 1.45), max_sy)
			add_inst.call("kelp_%d|kelp" % kv, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sx, sy, sx)), Vector3(kx, kh - 0.15, kz)))

	# --- 4. DEEP WALL GORGONIANS, BIOLUMINESCENT ANEMONES & ABYSSAL CRYSTALS
	for _i in _count(rng, 220):
		var p: Vector2 = rp.call()
		var h := Terrain.height_at(p.x, p.y)
		if h > -16.0 or h < -95.0 or is_blocked(p.x, p.y, 0.4):
			continue
		var s := rng.randf_range(0.9, 2.0)
		var k := "sea_fan_%d|%s" % [rng.randi() % 2, "fan_red" if rng.randf() < 0.55 else "fan_purple"]
		add_inst.call(k, Transform3D(_aligned_basis(Terrain.normal_at(p.x, p.y), rng.randf() * TAU, Vector3.ONE * s, 0.45), Vector3(p.x, h - 0.06, p.y)))

	for _i in _count(rng, 320):
		var p: Vector2 = rp.call()
		var h := Terrain.height_at(p.x, p.y)
		if not (h < -45.0 or (h < -5.0 and Terrain.vent_factor(p.x, p.y) > 0.35)):
			continue
		if is_blocked(p.x, p.y, 0.45):
			continue
		var s := rng.randf_range(0.8, 1.75)
		var k := "anemone_%d|anemone_deep" % (rng.randi() % 2)
		add_inst.call(k, Transform3D(_aligned_basis(Terrain.normal_at(p.x, p.y), rng.randf() * TAU, Vector3.ONE * s, 0.65), Vector3(p.x, h - 0.05, p.y)))

	var crystals := []
	for _i in _count(rng, 180):
		var p: Vector2 = rp.call()
		var h := Terrain.height_at(p.x, p.y)
		if h >= -80.0 or is_blocked(p.x, p.y, 0.7):
			continue
		var pos := Vector3(p.x, h - 0.3, p.y)
		if _is_cleared(pos):
			continue
		var s := rng.randf_range(0.8, 2.5)
		crystals.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), pos))
	_emit_multimesh(chunk, m["deep_crystal"], null, crystals, 105.0, true)

	# --- Emit all grouped MultiMeshes (one draw call per mesh+material pair per chunk)
	for bkey: String in buckets:
		var parts := bkey.split("|")
		var mesh_id := parts[0]
		var mat_id := parts[1]
		var is_grass := mesh_id.begins_with("sea_grass")
		var vis := 68.0 if is_grass else (115.0 if mesh_id.begins_with("kelp") else 92.0)
		_emit_multimesh(chunk, m.get(mesh_id), mats.get(mat_id), buckets[bkey], vis, not is_grass)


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
