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


static func add_obstacle(x: float, z: float, r: float, top_y := 999.0) -> void:
	var c0 := Vector2i(floori((x - r) / OB_CELL), floori((z - r) / OB_CELL))
	var c1 := Vector2i(floori((x + r) / OB_CELL), floori((z + r) / OB_CELL))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var k := Vector2i(cx, cz)
			if not _obstacles.has(k):
				_obstacles[k] = []
			_obstacles[k].append(Vector4(x, z, r, top_y))


static func is_blocked(x: float, z: float, margin := 0.0) -> bool:
	var k := Vector2i(floori(x / OB_CELL), floori(z / OB_CELL))
	if _obstacles.has(k):
		for o: Vector4 in _obstacles[k]:
			var dx := x - o.x
			var dz := z - o.y
			var rr := o.z + margin
			if dx * dx + dz * dz < rr * rr:
				return true
	return false


## Pushes a swimming entity cleanly outside any solid rock, arch pillar, or vent
## footprint whose top reaches above pos.y - radius (O(1) spatial hash lookup).
static func push_out_of_rocks(pos: Vector3, radius := 0.7) -> Vector3:
	var k := Vector2i(floori(pos.x / OB_CELL), floori(pos.z / OB_CELL))
	if not _obstacles.has(k):
		return pos
	var out := pos
	for o: Vector4 in _obstacles[k]:
		if out.y > o.w + radius:
			continue
		var dx := out.x - o.x
		var dz := out.z - o.y
		var rr := o.z + radius
		var d2 := dx * dx + dz * dz
		if d2 < rr * rr:
			# If nearly above the rock crown, lift over it; otherwise deflect radially outside
			if out.y > o.w - 0.9:
				out.y = o.w + radius
			else:
				var d := sqrt(maxf(d2, 0.0001))
				var nx := dx / d if d > 0.01 else 1.0
				var nz := dz / d if d > 0.01 else 0.0
				out.x = o.x + nx * (rr + 0.05)
				out.z = o.y + nz * (rr + 0.05)
	return out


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


static func _static_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, basis: Basis, convex := true, visual := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.transform = Transform3D(basis, pos)
	if visual:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.visibility_range_end = 220.0
		body.add_child(mi)
	var cs := CollisionShape3D.new()
	# collision shapes are shared per mesh (building them is the slow part)
	var key := [mesh.get_instance_id(), convex]
	if not _shapes.has(key):
		_shapes[key] = mesh.create_convex_shape(true, true) if convex else mesh.create_trimesh_shape()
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
	# 1. Massive mossy volcanic boulders & multi-boulder reef clusters (GPU-instanced per chunk!)
	var reef_rocks: Array = []   # [Vector3 pos, float radius, float top_h, bool is_pinnacle, String mesh_id, Transform3D xform]
	var rock_buckets := {}       # mesh_id -> Array[Transform3D]
	var add_rock := func(mid: String, pos: Vector3, basis: Basis, convex := true) -> void:
		var mesh: Mesh = m[mid]
		_static_mesh(chunk, mesh, pos, basis, convex, false)
		if not rock_buckets.has(mid):
			rock_buckets[mid] = []
		rock_buckets[mid].append(Transform3D(basis, pos))

	for i in _count(rng, 240):
		var p: Vector2 = rp.call()
		if p.length() < 11.0:
			continue
		var v := rng.randi() % 4
		var h := Terrain.height_at(p.x, p.y)
		# Larger sculpted scale underwater for authentic Galápagos reef scale (Photos 3, 5, 7, 8!)
		var s := rng.randf_range(0.75, 1.95) if h < -1.5 else rng.randf_range(0.65, 1.55)
		var sy := s * rng.randf_range(0.75, 1.25)
		# Keep shallow boulders safely beneath the surface when submerged
		if h < -1.5 and h > -8.0:
			sy = minf(sy, maxf(0.45, (-h - 1.1) / 3.2))
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.18, 0.18), rng.randf() * TAU, rng.randf_range(-0.18, 0.18))).scaled(Vector3(s, sy, s))
		var rpos := Vector3(p.x, h - 0.15, p.y)
		var rad := 2.85 * s
		var top_h := 2.6 * sy
		var mid := "boulder_%d" % v
		add_rock.call(mid, rpos, b, true)
		add_obstacle(p.x, p.y, rad * 0.92, rpos.y + top_h)
		if h < -1.8 and h > -68.0:
			reef_rocks.append([rpos, rad, top_h, false, mid, Transform3D(b, rpos)])
			# Cluster 1-2 companion mossy rocks beside big boulders to form cohesive reef walls & crevices
			if s > 1.15:
				for _sub in rng.randi_range(1, 2):
					var sa := rng.randf() * TAU
					var sd := rad * rng.randf_range(0.72, 1.15)
					var sx := p.x + cos(sa) * sd
					var sz := p.y + sin(sa) * sd
					var sh := Terrain.height_at(sx, sz)
					if sh < -1.6:
						var ss := s * rng.randf_range(0.48, 0.78)
						var ssy := ss * rng.randf_range(0.7, 1.15)
						if sh > -7.0:
							ssy = minf(ssy, maxf(0.4, (-sh - 1.0) / 3.0))
						var sb := Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))).scaled(Vector3(ss, ssy, ss))
						var srpos := Vector3(sx, sh - 0.15, sz)
						var smid := "boulder_%d" % (rng.randi() % 4)
						add_rock.call(smid, srpos, sb, true)
						add_obstacle(sx, sz, 2.6 * ss * 0.85, srpos.y + 2.3 * ssy)
						reef_rocks.append([srpos, 2.6 * ss, 2.3 * ssy, false, smid, Transform3D(sb, srpos)])

	# 2. Broad low-profile mossy reef pavement slabs (breaks up bare sand into living reef terrain!)
	for i in _count(rng, 125):
		var p: Vector2 = rp.call()
		if p.length() < 12.0:
			continue
		var h := Terrain.height_at(p.x, p.y)
		if h > -2.4 or h < -42.0 or not _flat_enough(p.x, p.y, 0.72):
			continue
		var v := rng.randi() % 2
		var s := rng.randf_range(0.85, 1.65)
		var sy := s * rng.randf_range(0.75, 1.15)
		var nrm := Terrain.normal_at(p.x, p.y)
		var b := _aligned_basis(nrm, rng.randf() * TAU, Vector3(s, sy, s), 0.75)
		var spos := Vector3(p.x, h - 0.25, p.y)
		var mid := "slab_%d" % v
		add_rock.call(mid, spos, b, true)
		add_obstacle(p.x, p.y, 3.8 * s)
		reef_rocks.append([spos, 4.4 * s, 1.45 * sy, false, mid, Transform3D(b, spos)])

	# 3. Massive rounded volcanic reef outcrops & towering coral pinnacles / bommies
	#    (REPLACES the old broken hollow hexagonal basalt_columns completely!)
	for i in _count(rng, 70):
		var p: Vector2 = rp.call()
		if p.length() < 18.0:
			continue
		var h := Terrain.height_at(p.x, p.y)
		if h > -6.5 or h < -90.0:
			continue
		var is_pinnacle := h < -10.5 and rng.randf() < 0.42
		if is_pinnacle:
			var v := rng.randi() % 2
			var max_s := clampf((-h - 2.4) / 7.8, 0.65, 1.45)
			var s := minf(rng.randf_range(0.85, 1.45), max_s)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
			var ppos := Vector3(p.x, h - 0.2, p.y)
			var mid := "pinnacle_%d" % v
			add_rock.call(mid, ppos, b, true)
			add_obstacle(p.x, p.y, 3.8 * s, ppos.y + 7.4 * s)
			reef_rocks.append([ppos, 4.0 * s, 7.2 * s, true, mid, Transform3D(b, ppos)])
		else:
			var v := rng.randi() % 3
			var max_sy := clampf((-h - 1.8) / 4.8, 0.55, 1.45)
			var s := rng.randf_range(0.85, 1.55)
			var sy := minf(s * rng.randf_range(0.82, 1.15), max_sy)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, sy, s))
			var lpos := Vector3(p.x, h - 0.25, p.y)
			var mid := "ledge_%d" % v
			add_rock.call(mid, lpos, b, true)
			add_obstacle(p.x, p.y, 4.6 * s, lpos.y + 4.0 * sy)
			reef_rocks.append([lpos, 4.8 * s, 3.8 * sy, false, mid, Transform3D(b, lpos)])

	# Emit GPU-instanced MultiMeshes for all geology in this chunk (huge draw-call savings!)
	for mid: String in rock_buckets:
		var list: Array = rock_buckets[mid]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m[mid]
		mm.instance_count = list.size()
		for ri in list.size():
			mm.set_instance_transform(ri, list[ri])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.visibility_range_end = 145.0 if (mid.begins_with("ledge") or mid.begins_with("pinnacle")) else 110.0
		chunk.add_child(mmi)

	# 4. Living reef ecosystems: Pavona mounds, honeycomb & branching corals, giant clams,
	#    sponges, bush corals, sea fans, urchins, mossy seagrass carpets & depth-clamped kelp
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
	var allow_sh := shadows and Settings.quality >= 2
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if allow_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not shadows:
		mmi.set_meta("small_flora", true)
	mmi.set_meta("base_vis", vis_end)
	var vis_mult: float = [0.60, 0.80, 1.0, 1.25][Settings.quality]
	mmi.visibility_range_end = vis_end * vis_mult
	parent.add_child(mmi)
	flora.append(mmi)
	mmi.tree_exiting.connect(func(): flora.erase(mmi))


static var _meshes := {}
static var _shapes := {}
static var _rock_anchors := {}   # mesh_id -> {"top": Array[[pos, nrm]], "side": Array[[pos, nrm]]}


## Extracts exact local-space surface vertex anchors (top crowns + side flanks)
## from a rock mesh so 3D swaying algae always root flush on the rock skin!
static func _extract_rock_anchors(mesh: Mesh) -> Dictionary:
	var tops: Array = []
	var sides: Array = []
	if mesh == null or mesh.get_surface_count() == 0:
		return {"top": tops, "side": sides}
	var arr := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	if verts.is_empty() or nrms.size() != verts.size():
		return {"top": tops, "side": sides}
	var stride := maxi(1, verts.size() / 220)
	for i in range(0, verts.size(), stride):
		var v := verts[i]
		var n := nrms[i].normalized()
		if v.y < 0.15:
			continue   # skip buried rock foot
		if n.y >= 0.48:
			tops.append([v, n])
		elif n.y >= 0.04 and n.y < 0.58:
			sides.append([v, n])
	return {"top": tops, "side": sides}


static func _chunk_meshes() -> Dictionary:
	if not _meshes.is_empty():
		return _meshes
	# Sculpted watertight mossy volcanic geology built by tools/blender/make_reef_rocks.py
	for v in 4:
		var bm := AssetFactory.reef_rock_mesh("volcanic_boulder_%d" % v, "mossy_rock")
		_meshes["boulder_%d" % v] = bm
		if bm != null:
			_shapes[[bm.get_instance_id(), true]] = bm.create_convex_shape(true, true)
			_rock_anchors["boulder_%d" % v] = _extract_rock_anchors(bm)
	for v in 3:
		var lm := AssetFactory.reef_rock_mesh("reef_ledge_%d" % v, "mossy_ledge")
		_meshes["ledge_%d" % v] = lm
		if lm != null:
			_shapes[[lm.get_instance_id(), true]] = lm.create_convex_shape(true, true)
			_rock_anchors["ledge_%d" % v] = _extract_rock_anchors(lm)
	for v in 2:
		var pm := AssetFactory.reef_rock_mesh("reef_pinnacle_%d" % v, "mossy_ledge")
		_meshes["pinnacle_%d" % v] = pm
		if pm != null:
			_shapes[[pm.get_instance_id(), true]] = pm.create_convex_shape(true, true)
			_rock_anchors["pinnacle_%d" % v] = _extract_rock_anchors(pm)
		var sm := AssetFactory.reef_rock_mesh("reef_slab_%d" % v, "mossy_rock")
		_meshes["slab_%d" % v] = sm
		if sm != null:
			_shapes[[sm.get_instance_id(), true]] = sm.create_convex_shape(true, true)
			_rock_anchors["slab_%d" % v] = _extract_rock_anchors(sm)

	# Sculpted PBR reef coral, sponge, clam, urchin & swaying algae assets (tools/blender/make_reef.py)
	for base_id in [
		"brain_coral", "table_coral", "branch_coral", "sponge", "sea_fan",
		"sea_grass", "kelp", "anemone", "honeycomb_coral", "giant_clam",
		"reef_mound", "bush_coral", "urchin_cluster",
		"feathery_algae", "rock_algae_turf"
	]:
		for v in 2:
			var id := "%s_%d" % [base_id, v]
			_meshes[id] = AssetFactory.reef_mesh(id)
	_meshes["deep_crystal"] = AssetFactory.get_mesh("deep_crystal", func(): return AssetFactory.crystal_cluster(700, AssetFactory.shared("deep_crystal"), 1.6))

	# Curated Galápagos + Subnautica-inspired PBR materials
	_meshes["mats"] = {
		# Galápagos Pavona / Porites broad lumpy boulder coral mounds (Photo 5!)
		"pavona_ochre": AssetFactory.reef_material("coral_pavona", Color(0.84, 0.56, 0.28), Color(0.72, 0.58, 0.32), 0.0, 0.0, 0.68, 0.05, 1.20, 1.3),
		"pavona_olive": AssetFactory.reef_material("coral_pavona", Color(0.66, 0.56, 0.34), Color(0.54, 0.52, 0.30), 0.0, 0.0, 0.72, 0.05, 1.20, 1.3),
		# Crimson / terracotta cratered honeycomb star coral dome (lowpoly_coral_pack inspiration!)
		"honeycomb_red": AssetFactory.reef_material("coral_honeycomb", Color(0.88, 0.24, 0.20), Color(0.80, 0.36, 0.22), 0.0, 0.0, 0.36, 0.12, 1.35, 1.2, Color(0, 0, 0), 0.0, false, 0.40),
		"honeycomb_plum": AssetFactory.reef_material("coral_honeycomb", Color(0.68, 0.26, 0.44), Color(0.82, 0.40, 0.26), 0.0, 0.0, 0.38, 0.12, 1.35, 1.2, Color(0, 0, 0), 0.0, false, 0.40),
		# Giant fluted reef clam: chalky cream shell + velvety glowing electric cobalt-blue mantle!
		"giant_clam": AssetFactory.reef_material("clam", Color(1.0, 1.0, 1.0), Color(0.95, 0.98, 1.0), 0.0, 0.0, 0.52, 0.08, 1.15, 1.0, Color(0.14, 0.68, 1.0), 1.35, true, 0.35, true),
		# Brain / boulder corals (Porites): warm ochre-terracotta & mauve-olive
		"brain_warm": AssetFactory.reef_material("coral_brain", Color(0.90, 0.56, 0.30), Color(0.80, 0.66, 0.34), 0.0, 0.0, 0.74, 0.06, 1.20, 1.2),
		"brain_mauve": AssetFactory.reef_material("coral_brain", Color(0.68, 0.42, 0.56), Color(0.56, 0.58, 0.38), 0.0, 0.0, 0.76, 0.06, 1.20, 1.2),
		# Tiered table / plate corals (Montipora / Pavona): terracotta-coral & plum-teal with pale living rims
		"table_coral": AssetFactory.reef_material("coral_plate", Color(0.86, 0.40, 0.32), Color(0.90, 0.60, 0.28), 0.02, 0.0, 0.70, 0.14, 1.10, 1.0),
		"table_plum": AssetFactory.reef_material("coral_plate", Color(0.58, 0.34, 0.56), Color(0.38, 0.56, 0.54), 0.02, 0.0, 0.70, 0.14, 1.10, 1.0),
		# Pitted porous staghorn / cauliflower branching corals (lowpoly_coral_pack + Photo 4 golden crown!)
		"branch_sand": AssetFactory.reef_material("coral_porous", Color(0.88, 0.78, 0.60), Color(0.92, 0.68, 0.42), 0.02, 0.0, 0.76, 0.10, 1.25, 1.6),
		"branch_gold": AssetFactory.reef_material("coral_porous", Color(0.96, 0.72, 0.24), Color(0.94, 0.54, 0.22), 0.02, 0.0, 0.72, 0.14, 1.20, 1.6),
		"branch_rose": AssetFactory.reef_material("coral_porous", Color(0.86, 0.38, 0.46), Color(0.68, 0.42, 0.64), 0.02, 0.0, 0.74, 0.12, 1.20, 1.6),
		# Chunky bumpy pitted orange-amber & plum barrel sponges (lowpoly_coral_pack inspiration!)
		"sponge_ochre": AssetFactory.reef_material("sponge", Color(0.92, 0.52, 0.16), Color(0.84, 0.38, 0.16), 0.05, 0.0, 0.78, 0.08, 1.35, 1.2),
		"sponge_plum": AssetFactory.reef_material("sponge", Color(0.62, 0.24, 0.42), Color(0.80, 0.44, 0.26), 0.05, 0.0, 0.78, 0.08, 1.35, 1.2),
		# Lush 3D bushy mauve / coral gorgonian trees (deep_sea_coral_outcropping inspiration!)
		"bush_mauve": AssetFactory.reef_material("gorgonian", Color(0.76, 0.54, 0.68), Color(0.64, 0.44, 0.62), 0.16, 0.22, 0.66, 0.32, 1.05, 1.6),
		"bush_coral": AssetFactory.reef_material("gorgonian", Color(0.88, 0.38, 0.34), Color(0.92, 0.56, 0.30), 0.16, 0.22, 0.66, 0.32, 1.05, 1.6),
		# Reticulated gorgonian sea fans (Pacifigorgia): fiery red-orange & deep royal purple
		"fan_red": AssetFactory.reef_material("gorgonian", Color(0.86, 0.20, 0.14), Color(0.94, 0.42, 0.14), 0.26, 0.35, 0.68, 0.45, 0.95, 1.5),
		"fan_purple": AssetFactory.reef_material("gorgonian", Color(0.58, 0.20, 0.62), Color(0.76, 0.24, 0.42), 0.26, 0.35, 0.68, 0.45, 0.95, 1.5),
		# Galápagos black long-spined sea urchins (Diadema mexicanum)
		"urchin_black": AssetFactory.reef_material("gorgonian", Color(0.10, 0.09, 0.13), Color(0.16, 0.11, 0.18), 0.04, 0.06, 0.48, 0.0, 0.7, 2.0, Color(0, 0, 0), 0.0, false, 0.35),
		# Seagrass & lush 3D swaying feathery Galápagos marine algae (Photos 2, 3 & 4!)
		# Grounded deep olive-emerald & sea-green palette (natural under sunlit blue-teal water, never neon!)
		"algae_feathery": AssetFactory.reef_material("algae_frond", Color(0.46, 0.72, 0.36), Color(0.34, 0.62, 0.42), 0.65, 1.35, 0.46, 0.62, 0.75, 1.0, Color(0, 0, 0), 0.0, false, 0.30, false, 0.36),
		"algae_turf_green": AssetFactory.reef_material("algae_turf", Color(0.44, 0.68, 0.34), Color(0.32, 0.58, 0.36), 0.50, 1.15, 0.50, 0.54, 0.70, 1.0, Color(0, 0, 0), 0.0, false, 0.28, false, 0.36),
		"algae_turf_olive": AssetFactory.reef_material("algae_turf", Color(0.64, 0.64, 0.30), Color(0.44, 0.58, 0.30), 0.52, 1.18, 0.50, 0.54, 0.70, 1.0, Color(0, 0, 0), 0.0, false, 0.28, false, 0.36),
		"grass_emerald": AssetFactory.reef_material("kelp", Color(0.28, 0.68, 0.24), Color(0.44, 0.72, 0.28), 0.45, 0.95, 0.42, 0.95, 0.75, 1.0, Color(0, 0, 0), 0.0, false, 0.38),
		"grass_gold": AssetFactory.reef_material("kelp", Color(0.88, 0.72, 0.24), Color(0.46, 0.68, 0.26), 0.45, 0.95, 0.40, 0.98, 0.75, 1.0, Color(0, 0, 0), 0.0, false, 0.38),
		# Multi-stipe underwater kelp forest clumps: warm olive-amber translucent blades + glowing golden bladders
		"kelp": AssetFactory.reef_material("kelp", Color(0.62, 0.60, 0.24), Color(0.36, 0.58, 0.24), 0.55, 1.05, 0.36, 1.15, 0.85, 1.0, Color(1.0, 0.78, 0.18), 3.2, true, 0.38),
		# Shallow reef anemones / cup corals (Tubastraea): teal-coral flesh + vivid glowing golden heart
		"anemone_sun": AssetFactory.reef_material("anemone", Color(0.28, 0.68, 0.66), Color(0.82, 0.38, 0.34), 0.24, 0.65, 0.38, 0.55, 0.85, 1.0, Color(1.0, 0.74, 0.12), 4.4, true, 0.42),
		# Deep / vent bioluminescent anemones: dark indigo flesh + intense cyan-teal bioluminescence
		"anemone_deep": AssetFactory.reef_material("anemone", Color(0.18, 0.26, 0.42), Color(0.34, 0.20, 0.46), 0.24, 0.65, 0.36, 0.50, 0.85, 1.0, Color(0.12, 0.98, 0.90), 5.8, true, 0.48),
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

	# --- 1. COLONIZE SUBMERGED MOSSY ROCKS, LEDGES, SLABS & PINNACLES
	for entry: Array in reef_rocks:
		var rpos: Vector3 = entry[0]
		var rrad: float = entry[1]
		var rsy: float = entry[2]
		var is_pinnacle: bool = entry[3]
		var rock_mid: String = entry[4]
		var rock_xf: Transform3D = entry[5]
		var depth := -rpos.y
		var shallow := depth < 30.0

		# Towering pinnacles get a lush sunlit golden crown of branching/table corals (Photo 4!)
		if is_pinnacle and rpos.y + rsy < -1.6:
			var crown_y := rpos.y + rsy * 0.86
			for _cr in rng.randi_range(4, 7):
				var ca := rng.randf() * TAU
				var cd := rng.randf_range(0.2, rrad * 0.42)
				var cs := rng.randf_range(1.15, 2.0)
				var ck := "branch_coral_%d|branch_gold" % (rng.randi() % 2)
				add_inst.call(ck, Transform3D(_aligned_basis(Vector3(cos(ca) * 0.25, 1.0, sin(ca) * 0.25), rng.randf() * TAU, Vector3.ONE * cs, 0.5), Vector3(rpos.x + cos(ca) * cd, crown_y, rpos.z + sin(ca) * cd)))

		# Tiered table corals jutting horizontally from rock flanks & stepped shelves
		var n_tables := rng.randi_range(3, 6) if is_pinnacle else (rng.randi_range(2, 4) if rrad > 3.0 else rng.randi_range(1, 2))
		for _t in n_tables:
			var a := rng.randf() * TAU
			var dist := rrad * rng.randf_range(0.55, 0.92)
			var px := rpos.x + cos(a) * dist
			var pz := rpos.z + sin(a) * dist
			var gh := Terrain.height_at(px, pz)
			var py := maxf(gh + 0.08, rpos.y + rng.randf_range(0.25, rsy * 0.62))
			if py > -1.4:
				continue
			var s := rng.randf_range(0.95, 1.70) * clampf(rrad * 0.28, 0.8, 1.3)
			var out_n := Vector3(cos(a) * 0.35, 1.0, sin(a) * 0.35).normalized()
			var tv := rng.randi() % 2
			var k := "table_coral_%d|%s" % [tv, "table_coral" if tv == 0 else "table_plum"]
			add_inst.call(k, Transform3D(_aligned_basis(out_n, a + rng.randf_range(-0.5, 0.5), Vector3.ONE * s, 0.55), Vector3(px, py, pz)))

		# Broad Galápagos Pavona lumpy coral mounds (Photo 5!) hugging rock skirts & slabs
		var n_mounds := rng.randi_range(2, 4) if rrad > 3.0 else rng.randi_range(1, 2)
		for _md in n_mounds:
			var a := rng.randf() * TAU
			var dist := rrad * rng.randf_range(0.75, 1.25)
			var px := rpos.x + cos(a) * dist
			var pz := rpos.z + sin(a) * dist
			var gh := Terrain.height_at(px, pz)
			if gh > -1.6 or gh < -40.0:
				continue
			var s := rng.randf_range(0.75, 1.45)
			var mv := rng.randi() % 2
			var mk := "reef_mound_%d|%s" % [mv, "pavona_ochre" if mv == 0 else "pavona_olive"]
			add_inst.call(mk, Transform3D(_aligned_basis(Terrain.normal_at(px, pz), rng.randf() * TAU, Vector3(s, s * rng.randf_range(0.85, 1.2), s), 0.72), Vector3(px, gh - 0.10, pz)))

		# Honeycomb crimson domes, brain corals & pitted branching corals clustering around boulders
		var n_corals := rng.randi_range(3, 5) if shallow else rng.randi_range(2, 3)
		for _c in n_corals:
			var a := rng.randf() * TAU
			var dist := rrad * rng.randf_range(0.68, 1.32)
			var px := rpos.x + cos(a) * dist
			var pz := rpos.z + sin(a) * dist
			var gh := Terrain.height_at(px, pz)
			if gh > -1.5:
				continue
			var nrm := Terrain.normal_at(px, pz)
			var s := rng.randf_range(0.80, 1.45)
			var roll := rng.randf()
			if roll < 0.34:
				var hv := rng.randi() % 2
				var k := "honeycomb_coral_%d|%s" % [hv, "honeycomb_red" if hv == 0 else "honeycomb_plum"]
				add_inst.call(k, Transform3D(_aligned_basis(nrm, rng.randf() * TAU, Vector3.ONE * s, 0.75), Vector3(px, gh - 0.06, pz)))
			elif roll < 0.66:
				var bv := rng.randi() % 2
				var k := "branch_coral_%d|%s" % [bv, "branch_sand" if bv == 0 else "branch_rose"]
				add_inst.call(k, Transform3D(_aligned_basis(nrm, rng.randf() * TAU, Vector3.ONE * s, 0.70), Vector3(px, gh - 0.05, pz)))
			else:
				var brv := rng.randi() % 2
				var k := "brain_coral_%d|%s" % [brv, "brain_warm" if brv == 0 else "brain_mauve"]
				add_inst.call(k, Transform3D(_aligned_basis(nrm, rng.randf() * TAU, Vector3(s, s * rng.randf_range(0.85, 1.2), s), 0.75), Vector3(px, gh - 0.08, pz)))

		# Chunky bumpy porous barrel sponges tucked into rock crevices
		for _sp in rng.randi_range(1, 2):
			if rng.randf() > 0.74:
				continue
			var a := rng.randf() * TAU
			var dist := rrad * rng.randf_range(0.78, 1.28)
			var px := rpos.x + cos(a) * dist
			var pz := rpos.z + sin(a) * dist
			var gh := Terrain.height_at(px, pz)
			if gh < -2.0:
				var s := rng.randf_range(0.80, 1.35)
				var spv := rng.randi() % 2
				var k := "sponge_%d|%s" % [spv, "sponge_ochre" if spv == 0 else "sponge_plum"]
				add_inst.call(k, Transform3D(_aligned_basis(Terrain.normal_at(px, pz), rng.randf() * TAU, Vector3.ONE * s, 0.45), Vector3(px, gh - 0.04, pz)))

		# Lush 3D bushy mauve/coral gorgonian trees & sea fans perched on rocky flanks (deep_sea_coral_outcropping!)
		if depth > 3.0:
			for _fn in rng.randi_range(1, 2):
				if rng.randf() > 0.78:
					continue
				var a := rng.randf() * TAU
				var dist := rrad * rng.randf_range(0.65, 1.15)
				var px := rpos.x + cos(a) * dist
				var pz := rpos.z + sin(a) * dist
				var gh := Terrain.height_at(px, pz)
				if gh < -2.8:
					var s := rng.randf_range(0.95, 1.85)
					if rng.randf() < 0.55:
						var bsv := rng.randi() % 2
						var bk := "bush_coral_%d|%s" % [bsv, "bush_mauve" if bsv == 0 else "bush_coral"]
						add_inst.call(bk, Transform3D(_aligned_basis(Terrain.normal_at(px, pz), rng.randf() * TAU, Vector3.ONE * s, 0.42), Vector3(px, gh - 0.04, pz)))
					else:
						var fv := rng.randi() % 2
						var fk := "sea_fan_%d|%s" % [fv, "fan_red" if fv == 0 else "fan_purple"]
						add_inst.call(fk, Transform3D(_aligned_basis(Terrain.normal_at(px, pz), rng.randf() * TAU, Vector3.ONE * s, 0.35), Vector3(px, gh - 0.05, pz)))

		# Giant fluted reef clams nestled in sheltered pockets around shallow mossy rocks!
		if shallow and rng.randf() < 0.48:
			var a := rng.randf() * TAU
			var dist := rrad * rng.randf_range(0.92, 1.48)
			var px := rpos.x + cos(a) * dist
			var pz := rpos.z + sin(a) * dist
			var gh := Terrain.height_at(px, pz)
			if gh < -2.0 and gh > -28.0:
				var s := rng.randf_range(0.75, 1.25)
				add_inst.call("giant_clam_%d|giant_clam" % (rng.randi() % 2), Transform3D(_aligned_basis(Terrain.normal_at(px, pz), rng.randf() * TAU, Vector3.ONE * s, 0.65), Vector3(px, gh - 0.04, pz)))

		# Galápagos black long-spined sea urchin clusters tucked right along rocky bases
		if shallow and rng.randf() < 0.62:
			var a := rng.randf() * TAU
			var dist := rrad * rng.randf_range(0.72, 1.12)
			var px := rpos.x + cos(a) * dist
			var pz := rpos.z + sin(a) * dist
			var gh := Terrain.height_at(px, pz)
			if gh < -1.8:
				var s := rng.randf_range(0.85, 1.35)
				add_inst.call("urchin_cluster_%d|urchin_black" % (rng.randi() % 2), Transform3D(_aligned_basis(Terrain.normal_at(px, pz), rng.randf() * TAU, Vector3.ONE * s, 0.72), Vector3(px, gh - 0.03, pz)))

		# REAL 3D SWAYING MARINE ALGAE MOUNTED DIRECTLY ON EXACT ROCK SKIN VERTICES (Photos 2, 3 & 4!)
		# Uses pre-extracted local surface vertices so every tuft & plume sits flush on the stone!
		if shallow and _rock_anchors.has(rock_mid):
			var anc: Dictionary = _rock_anchors[rock_mid]
			var top_pts: Array = anc["top"]
			var side_pts: Array = anc["side"]
			var nrm_basis := rock_xf.basis.inverse().transposed()
			# Fuzzy Ulva & olive filamentous algae turf carpeting the exact rounded boulder tops (Photos 2 & 4!)
			if not top_pts.is_empty():
				var n_turf := rng.randi_range(5, 8) if rrad > 3.2 else rng.randi_range(3, 5)
				for _tf in n_turf:
					var pick: Array = top_pts[rng.randi() % top_pts.size()]
					var wpos: Vector3 = rock_xf * (pick[0] as Vector3)
					var wnrm: Vector3 = (nrm_basis * (pick[1] as Vector3)).normalized()
					if wpos.y > -0.9 or wnrm.y < 0.25:
						continue
					var s := rng.randf_range(0.95, 1.55) * clampf(rrad * 0.28, 0.75, 1.38)
					var tv := rng.randi() % 2
					var tmat := "algae_turf_green" if tv == 0 else "algae_turf_olive"
					add_inst.call("rock_algae_turf_%d|%s" % [tv, tmat], Transform3D(_aligned_basis(wnrm, rng.randf() * TAU, Vector3(s, s * rng.randf_range(0.9, 1.35), s), 0.90), wpos - wnrm * 0.04))

			# Feathery branching emerald seaweed plumes billowing out from rock sides & crevices (Photo 3!)
			if not side_pts.is_empty():
				var n_feath := rng.randi_range(4, 6) if rrad > 3.0 else rng.randi_range(2, 4)
				for _fe in n_feath:
					var pick: Array = side_pts[rng.randi() % side_pts.size()]
					var wpos: Vector3 = rock_xf * (pick[0] as Vector3)
					var wnrm: Vector3 = (nrm_basis * (pick[1] as Vector3)).normalized()
					if wpos.y > -1.0 or wpos.y < Terrain.height_at(wpos.x, wpos.z) - 0.1:
						continue
					var s := rng.randf_range(0.95, 1.60)
					var fv := rng.randi() % 2
					add_inst.call("feathery_algae_%d|algae_feathery" % fv, Transform3D(_aligned_basis(wnrm, rng.randf() * TAU, Vector3.ONE * s, 0.72), wpos - wnrm * 0.05))

		# Lush emerald-green & golden seagrass skirt hugging shallow mossy rocks + sun-anemone accents
		if shallow:
			var n_grass := rng.randi_range(3, 6)
			for _g in n_grass:
				var a := rng.randf() * TAU
				var dist := rrad * rng.randf_range(0.88, 1.75)
				var px := rpos.x + cos(a) * dist
				var pz := rpos.z + sin(a) * dist
				var gh := Terrain.height_at(px, pz)
				if gh > -1.4 or gh < -28.0:
					continue
				var s := rng.randf_range(1.10, 1.85)
				var k := "sea_grass_%d|%s" % [rng.randi() % 2, "grass_emerald" if rng.randf() < 0.58 else "grass_gold"]
				add_inst.call(k, Transform3D(_aligned_basis(Terrain.normal_at(px, pz), rng.randf() * TAU, Vector3(s, s * rng.randf_range(0.8, 1.25), s), 0.65), Vector3(px, gh - 0.05, pz)))
			for _an in rng.randi_range(1, 2):
				if rng.randf() > 0.65:
					continue
				var a := rng.randf() * TAU
				var dist := rrad * rng.randf_range(0.95, 1.65)
				var px := rpos.x + cos(a) * dist
				var pz := rpos.z + sin(a) * dist
				var gh := Terrain.height_at(px, pz)
				if gh < -1.8 and gh > -26.0:
					var s := rng.randf_range(0.65, 1.10)
					var k := "anemone_%d|anemone_sun" % (rng.randi() % 2)
					add_inst.call(k, Transform3D(_aligned_basis(Terrain.normal_at(px, pz), rng.randf() * TAU, Vector3.ONE * s, 0.7), Vector3(px, gh - 0.03, pz)))

	# --- 2. SUNLIT SHALLOW EMERALD-MOSSY SEAGRASS CARPETS & PAVONA CORAL GARDENS
	var meadow_centers := _count(rng, 480)
	var tries := 0
	var placed := 0
	while placed < meadow_centers and tries < meadow_centers * 4:
		tries += 1
		var p: Vector2 = rp.call()
		var h := Terrain.height_at(p.x, p.y)
		if h > -1.5 or h < -28.0:
			continue
		var pf := _patch_field(p.x, p.y, 0.058, 1.7)
		if pf < 0.08 or is_blocked(p.x, p.y, 0.4):
			continue
		if Terrain.normal_at(p.x, p.y).y < 0.72:
			continue
		placed += 1
		var mat_id := "grass_emerald" if _patch_field(p.x, p.y, 0.082, 4.3) > -0.18 else "grass_gold"
		for _cl in rng.randi_range(3, 5):
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.0, 2.7)
			var gx := p.x + cos(a) * d
			var gz := p.y + sin(a) * d
			var gh := Terrain.height_at(gx, gz)
			if gh > -1.4 or gh < -29.0 or is_blocked(gx, gz, 0.25):
				continue
			var nrm := Terrain.normal_at(gx, gz)
			var s := rng.randf_range(1.10, 1.92) * (1.1 - d * 0.11)
			var k: String
			if rng.randf() < 0.32:
				k = "feathery_algae_%d|algae_feathery" % (rng.randi() % 2)
			elif rng.randf() < 0.45:
				var tv := rng.randi() % 2
				k = "rock_algae_turf_%d|%s" % [tv, "algae_turf_green" if tv == 0 else "algae_turf_olive"]
			else:
				k = "sea_grass_%d|%s" % [rng.randi() % 2, mat_id]
			add_inst.call(k, Transform3D(_aligned_basis(nrm, rng.randf() * TAU, Vector3(s, s * rng.randf_range(0.8, 1.25), s), 0.72), Vector3(gx, gh - 0.06, gz)))
		# Sun-anemones, honeycomb domes, Pavona mounds & giant clams nestled in the seagrass gardens
		for _an in rng.randi_range(1, 2):
			if rng.randf() > 0.62:
				continue
			var ax := p.x + rng.randf_range(-1.9, 1.9)
			var az := p.y + rng.randf_range(-1.9, 1.9)
			var ah := Terrain.height_at(ax, az)
			if ah < -1.8:
				var sa := rng.randf_range(0.65, 1.10)
				add_inst.call("anemone_%d|anemone_sun" % (rng.randi() % 2), Transform3D(_aligned_basis(Terrain.normal_at(ax, az), rng.randf() * TAU, Vector3.ONE * sa, 0.75), Vector3(ax, ah - 0.03, az)))
		if rng.randf() < 0.68:
			var cx := p.x + rng.randf_range(-1.8, 1.8)
			var cz := p.y + rng.randf_range(-1.8, 1.8)
			var ch := Terrain.height_at(cx, cz)
			if ch < -1.8:
				var sc := rng.randf_range(0.75, 1.35)
				var roll := rng.randf()
				var ck: String
				if roll < 0.36:
					var mv := rng.randi() % 2
					ck = "reef_mound_%d|%s" % [mv, "pavona_ochre" if mv == 0 else "pavona_olive"]
				elif roll < 0.64:
					var bv := rng.randi() % 2
					ck = "branch_coral_%d|%s" % [bv, "branch_sand" if bv == 0 else "branch_rose"]
				elif roll < 0.85:
					var hv := rng.randi() % 2
					ck = "honeycomb_coral_%d|%s" % [hv, "honeycomb_red" if hv == 0 else "honeycomb_plum"]
				else:
					ck = "giant_clam_%d|giant_clam" % (rng.randi() % 2)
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
	_emit_multimesh(chunk, m["deep_crystal"], null, crystals, 85.0, false)

	# --- Emit all grouped MultiMeshes (optimized visibility ranges & shadow casters for 60+ FPS!)
	for bkey: String in buckets:
		var parts := bkey.split("|")
		var mesh_id := parts[0]
		var mat_id := parts[1]
		var is_micro := mesh_id.begins_with("urchin_") or mesh_id.begins_with("giant_clam") or mesh_id.begins_with("anemone_")
		var is_algae_cutout := mesh_id.begins_with("rock_algae_turf") or mesh_id.begins_with("feathery_algae")
		var is_grass := mesh_id.begins_with("sea_grass") or is_algae_cutout
		var is_low_coral := mesh_id.begins_with("honeycomb_") or mesh_id.begins_with("brain_") or mesh_id.begins_with("branch_")
		var is_tall_kelp := mesh_id.begins_with("kelp")
		# Only tall kelp casts directional shadows; all small/mid ground corals, mounds,
		# sponges, anemones, pebbles & grass disable shadow casting for major GPU savings!
		var cast_sh := is_tall_kelp
		var vis := 32.0 if is_algae_cutout else (36.0 if is_micro else (38.0 if is_grass else (48.0 if is_low_coral else (84.0 if is_tall_kelp else 60.0))))
		_emit_multimesh(chunk, m.get(mesh_id), mats.get(mat_id), buckets[bkey], vis, cast_sh)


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
	# Monumental sculpted natural volcanic sea arch landmark (inspired by Darwin's Arch).
	# Replaces the old stacked-sphere tower arch with a single watertight Blender mesh
	# anchored cleanly into the seafloor and encrusted with reef corals & kelp.
	var a: Variant = Terrain.meta.get("arch")
	var base_p := Vector2(a[0], a[1]) if a is Array else Vector2(-55.0, 70.0)
	var h := Terrain.height_at(base_p.x, base_p.y)
	var arch := Node3D.new()
	arch.name = "SunkenArch"
	arch.position = Vector3(base_p.x, h - 0.5, base_p.y)
	root.add_child(arch)
	for side in [-1.0, 1.0]:
		add_obstacle(base_p.x + side * 13.5, base_p.y, 6.2)
	var arch_mesh := AssetFactory.reef_rock_mesh("sea_arch", "arch_rock")
	var arch_sy := clampf((-h - 1.2) / 16.5, 0.65, 1.15) if h < -6.0 else 1.0
	var arch_basis := Basis().scaled(Vector3(1.0, arch_sy, 1.0))
	if arch_mesh != null:
		_static_mesh(arch, arch_mesh, Vector3.ZERO, arch_basis, false)
	# Encrust the arch's massive volcanic buttresses & curved crown with corals + 3D swaying algae!
	var m := _chunk_meshes()
	var mats: Dictionary = m["mats"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 911835
	var arch_buckets := {}
	var add_a := func(bkey: String, xf: Transform3D) -> void:
		if not arch_buckets.has(bkey):
			arch_buckets[bkey] = []
		arch_buckets[bkey].append(xf)
	if arch_mesh != null:
		var arch_anc := _extract_rock_anchors(arch_mesh)
		var arch_nb := arch_basis.inverse().transposed()
		var atop: Array = arch_anc["top"]
		var aside: Array = arch_anc["side"]
		for _i in 28:
			if atop.is_empty(): break
			var pk: Array = atop[rng.randi() % atop.size()]
			var lpos: Vector3 = arch_basis * (pk[0] as Vector3)
			var lnrm: Vector3 = (arch_nb * (pk[1] as Vector3)).normalized()
			if h - 0.5 + lpos.y > -1.0: continue
			var tv := rng.randi() % 2
			var s := rng.randf_range(1.2, 2.1)
			add_a.call("rock_algae_turf_%d|%s" % [tv, "algae_turf_green" if tv == 0 else "algae_turf_olive"], Transform3D(_aligned_basis(lnrm, rng.randf() * TAU, Vector3.ONE * s, 0.85), lpos - lnrm * 0.05))
		for _i in 22:
			if aside.is_empty(): break
			var pk: Array = aside[rng.randi() % aside.size()]
			var lpos: Vector3 = arch_basis * (pk[0] as Vector3)
			var lnrm: Vector3 = (arch_nb * (pk[1] as Vector3)).normalized()
			# Focus feathery seaweed plumes on sunlit upper crown & shoulders (avoid isolated vertical dots)
			if h - 0.5 + lpos.y > -1.2 or lnrm.y < 0.16: continue
			var s := rng.randf_range(1.0, 1.8)
			add_a.call("feathery_algae_%d|algae_feathery" % (rng.randi() % 2), Transform3D(_aligned_basis(lnrm, rng.randf() * TAU, Vector3.ONE * s, 0.72), lpos - lnrm * 0.06))
	for side: float in [-1.0, 1.0]:
		var cx: float = base_p.x + side * 13.5
		var cz: float = base_p.y
		for _i in 10:
			var ang := rng.randf() * TAU
			var dist := rng.randf_range(4.2, 7.6)
			var px: float = cx + cos(ang) * dist
			var pz: float = cz + sin(ang) * dist
			var gh := Terrain.height_at(px, pz)
			if gh > -2.0:
				continue
			var nrm := Terrain.normal_at(px, pz)
			var s := rng.randf_range(1.0, 1.8)
			var roll := rng.randf()
			var bkey: String
			if roll < 0.30:
				bkey = "reef_mound_%d|pavona_ochre" % (rng.randi() % 2)
			elif roll < 0.55:
				bkey = "table_coral_%d|table_coral" % (rng.randi() % 2)
			elif roll < 0.72:
				bkey = "bush_coral_%d|bush_mauve" % (rng.randi() % 2)
			elif roll < 0.88:
				bkey = "feathery_algae_%d|algae_feathery" % (rng.randi() % 2)
			else:
				bkey = "honeycomb_coral_%d|honeycomb_red" % (rng.randi() % 2)
			add_a.call(bkey, Transform3D(_aligned_basis(nrm, rng.randf() * TAU, Vector3.ONE * s, 0.6), Vector3(px - base_p.x, gh - (h - 0.5) - 0.08, pz - base_p.y)))
	for bkey: String in arch_buckets:
		var parts := bkey.split("|")
		var is_alg := parts[0].begins_with("rock_algae_turf") or parts[0].begins_with("feathery_algae")
		_emit_multimesh(arch, m.get(parts[0]), mats.get(parts[1]), arch_buckets[bkey], 55.0 if is_alg else 95.0, false)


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
