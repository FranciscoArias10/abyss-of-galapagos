class_name WorldDecor
extends RefCounted
## Populates the world. Rocks and flora are generated per terrain chunk
## (deterministic per chunk, so a chunk looks the same every time it streams
## back in; the rock layout and the anchoring tests live in Seabed, including
## the Canal Bolívar arch and formations); vents and the wildlife are placed once —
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


## Whether any footprint lies in the grid cells within r of p (a fish school
## with none round it skips push_out_of_rocks for its fish).
static func near_obstacles(p: Vector3, r: float) -> bool:
	for cz in range(floori((p.z - r) / OB_CELL), floori((p.z + r) / OB_CELL) + 1):
		for cx in range(floori((p.x - r) / OB_CELL), floori((p.x + r) / OB_CELL) + 1):
			if _obstacles.has(Vector2i(cx, cz)):
				return true
	return false


## The footprints of the rocks whose middle lies within r of p, as Vector4(x, z, radius, top).
static func rocks_near(p: Vector3, r: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for cz in range(floori((p.z - r) / OB_CELL), floori((p.z + r) / OB_CELL) + 1):
		for cx in range(floori((p.x - r) / OB_CELL), floori((p.x + r) / OB_CELL) + 1):
			for o: Vector4 in _obstacles.get(Vector2i(cx, cz), []):
				# (one is listed in every cell it reaches: only in that of its middle)
				if floori(o.x / OB_CELL) == cx and floori(o.y / OB_CELL) == cz and Vector2(o.x - p.x, o.y - p.z).length() < r:
					out.append(o)
	return out


## Whether (x, z) is in the footprint of a rock or, given y, whether one stands as high there.
static func is_blocked(x: float, z: float, margin := 0.0, y := -INF) -> bool:
	var k := Vector2i(floori(x / OB_CELL), floori(z / OB_CELL))
	if _obstacles.has(k):
		for o: Vector4 in _obstacles[k]:
			var dx := x - o.x
			var dz := z - o.y
			var rr := o.z + margin
			if dx * dx + dz * dz < rr * rr and y < o.w + margin:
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
	for n in (Engine.get_main_loop() as SceneTree).get_nodes_in_group("harvestable"):
		if n is SeaFood and box.grow(1.0).has_point((n as Node3D).global_position):
			n.queue_free()
	for body in _living:
		if is_instance_valid(body):
			for o in body.get_shape_owners():
				if box.grow(1.5).has_point(body.global_transform * body.shape_owner_get_transform(o).origin):
					body.remove_shape_owner(o)
	for mmi in flora:
		if not is_instance_valid(mmi) or not mmi.get_aabb().intersects(box):
			continue
		var mm := mmi.multimesh
		for i in mm.instance_count:
			var tr := mm.get_instance_transform(i)
			if box.grow(1.5).has_point(tr.origin):
				mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), tr.origin))


## A new game: the base is gone, and what grew where it stood is back.
static func forget() -> void:
	_cleared.clear()
	_busy = false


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

## Flora footing, per mesh family: [footprint radius at scale 1 (m), how far the
## base sinks into the substrate (m at scale 1), how much its up axis leans to
## the surface normal (0 = upright, 1 = fully along the normal), height (m at
## scale 1: an overhang lower than this rejects the spot)].
const FOOT := {
	"rock_algae_turf": [0.8, 0.06, 0.92, 0.25], "caulerpa": [0.45, 0.02, 0.85, 0.25],
	"sargassum": [0.12, 0.03, 0.3, 1.0], "eisenia": [0.18, 0.05, 0.2, 1.2],
	"porites": [0.8, 0.06, 0.8, 0.7],
	"pocillopora": [0.3, 0.05, 0.6, 0.55], "damicornis": [0.25, 0.04, 0.55, 0.45],
	"pavona_plate": [0.12, 0.04, 0.0, 0.6],
	"sponge": [0.5, 0.08, 0.5, 1.0], "sea_fan": [0.1, 0.05, 0.35, 0.8], "black_coral": [0.12, 0.04, 0.25, 1.7],
	"anemone": [0.24, 0.02, 0.95, 0.2],
	"spondylus": [0.12, 0.02, 1.0, 0.16], "urchin_cluster": [0.45, 0.02, 0.85, 0.3],
	"reef_mound": [1.1, 0.16, 0.75, 0.7], "padina": [0.12, 0.015, 0.9, 0.18], "codium": [0.07, 0.02, 0.35, 0.33],
	"tubastraea": [0.15, 0.012, 1.0, 0.12], "pencil_urchin": [0.1, 0.01, 0.9, 0.12],
	"barnacle": [0.12, 0.006, 1.0, 0.07], "encrusting_sponge": [0.22, 0.008, 1.0, 0.05],
	"coralline_crust": [0.24, 0.006, 1.0, 0.04],
	"sea_star": [0.07, 0.006, 1.0, 0.04], "sea_cucumber": [0.09, 0.008, 1.0, 0.07], "garden_eel": [0.02, 0.0, 0.3, 0.38],
	"slipper_lobster": [0.085, 0.002, 1.0, 0.06],
	# food (SeaFood)
	"ulva": [0.05, 0.02, 0.5, 0.20], "pearl_oyster": [0.034, 0.002, 1.0, 0.11], "green_urchin": [0.028, 0.002, 1.0, 0.05],
}
## How much a sea fan on a wall leans out of it (0 upright, 1 square to the rock).
const FAN_LEAN := 0.62
## Metres round the opening of a submarine cave left to what grows on its own rock (CaveLife).
const CAVE_RIM := 7.6
const ROCK_VIS := {"boulder": 115.0, "outcrop": 150.0, "slab": 110.0, "rubble": 42.0, "landmark": 260.0, "den": 100.0}
## Mesh families whose bodies bend and interleave (algae, grass, sea palms): they
## may crowd each other, never a rigid coral, sponge or shell.
const SOFT := ["rock_algae_turf", "caulerpa", "sargassum", "eisenia", "padina", "codium", "garden_eel", "ulva"]
## Families whose lowest parts hang free over the surface (an anemone's outer
## tentacles, the wide low fans of a Padina): only the foot in FOOT has to hold.
const FREE_RIM := ["anemone", "padina", "ulva", "pearl_oyster", "green_urchin", "slipper_lobster"]
## Shelf corals (laminar Pavona): upright, jutting out of steep rock faces along
## their model -Z. Their footing is measured along that outward axis: FOOT
## sink is how deep the root is set into the face, height how far they reach.
const SHELF := ["pavona_plate"]
## Where a shelf coral must have rock behind it: across the face and up it, model units.
const SHELF_HOLD: Array[Vector2] = [Vector2(-0.34, 0.12), Vector2(0.34, 0.22), Vector2(-0.24, 0.36), Vector2(0.24, 0.42), Vector2(0.0, 0.0), Vector2(0.0, 0.5)]
## Crusts (coralline algae, encrusting sponges, barnacle patches) curve down
## like a cap on a rock this round (m; make_reef.py _drape), so _plant_crust
## lays them right on the rock along its normal, not sunk.
const CRUST_BEND := 2.5
const SPOT_CELL := 4.0
static var _geo := {}   # flora mesh id -> [AABB, rim radius at scale 1, rigid]
## Diagnostics (tools/check_seabed.gd): when on, why plants were turned down,
## "reason:family" -> count.
static var count_rejects := false
static var rejects := {}


static func _reject(why: String, mid: String) -> void:
	if count_rejects:
		var k := why + ":" + mid.left(mid.length() - 2)
		rejects[k] = int(rejects.get(k, 0)) + 1
static var _obstacle_keys := {}


## Set by Terrain while it streams in chunks far from the diver: the decor of
## each such chunk is then built over the next frames, SLICE_USEC of work per
## frame and one chunk at a time, instead of stalling the frame that loads it
## (its rocks and plants appear a few frames after a chunk 64+ m away, in the
## haze). Otherwise (start-up, teleports, the chunks around the diver, tools)
## populate_chunk finishes before it returns.
static var stream := false
const SLICE_USEC := 2500
static var _busy := false
static var _busy_since := 0
static var _slice_t0 := 0
static var worst_slice_ms := 0.0   # longest stretch of streamed decor work in one frame (--tour)


## Populates one terrain chunk: the volcanic rocks of its layout (Seabed) and the
## flora rooted on them and on the seabed around them. hs holds the chunk's
## terrain samples (hs_n per side with a one-sample border, as Terrain builds
## them) so every base sits on the triangles that are drawn.
static func populate_chunk(chunk: Node3D, key: Vector2i, size: float, hs := PackedFloat32Array(), hs_n := 0) -> void:
	var job := {"sliced": stream, "chunk": chunk, "state": []}
	if job["sliced"]:
		# a later frame than the terrain mesh, and after the chunk before it
		var tree := Engine.get_main_loop() as SceneTree
		await tree.process_frame
		while _busy and is_instance_valid(chunk) and Engine.get_process_frames() - _busy_since < 900:
			await tree.process_frame
		if not is_instance_valid(chunk):
			return
		_busy = true
		_busy_since = Engine.get_process_frames()
		_slice_t0 = Time.get_ticks_usec()
	await _populate(job, key, size, hs, hs_n)
	if job["sliced"]:
		_busy = false
		worst_slice_ms = maxf(worst_slice_ms, (Time.get_ticks_usec() - _slice_t0) / 1000.0)


static func _populate(job: Dictionary, key: Vector2i, size: float, hs: PackedFloat32Array, hs_n: int) -> void:
	if hs.is_empty():
		hs_n = int(size / Terrain.STEP) + 3
		hs.resize(hs_n * hs_n)
		for j in hs_n:
			for i in hs_n:
				hs[j * hs_n + i] = Terrain.height_at(key.x * size + (i - 1) * Terrain.STEP, key.y * size + (j - 1) * Terrain.STEP)
	# the rock layouts of the chunk and its neighbours, a few milliseconds each
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			Seabed.layout(key + Vector2i(dx, dz))
			if not await _slice(job):
				return
	var rocks := Seabed.begin_chunk(key, hs, hs_n)
	job["state"] = Seabed.state()
	if not await _emit_rocks(job, key, rocks):
		return
	if not await _slice(job):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(key.x * 7919 + 13, key.y * 104729 + 7))
	var o := Vector2(key.x * size, key.y * size)
	var rp := func() -> Vector2: return o + Vector2(rng.randf() * size, rng.randf() * size)
	await _populate_reef_flora(job, _chunk_meshes(), rng, rp, rocks)
	if not await _slice(job):
		return
	var open := rocks.filter(func(e: Dictionary) -> bool: return e["kind"] != "den")
	await SeaFood.sow(job, key, open)
	if not await _slice(job):
		return
	rng.seed = hash(Vector2i(key.x * 6151 + 5, key.y * 98317 + 3))
	if not await _resident_fish(job, rng, open) or not await _shelter_fauna(job, rng, open) or not await ReefLife.settle(job, key, rocks) or not chunk_in_tree(job):
		return
	(job["chunk"] as Node).set_meta("built", true)
	# what there is to harvest here takes its place between the rocks
	for n in (job["chunk"] as Node).get_tree().get_nodes_in_group("harvestable"):
		var res := n as ResourceNode
		if res and not res.settled and floori(res.position.x / size) == key.x and floori(res.position.z / size) == key.y:
			res.settle()


## Whether all that stands within r of p, seen from above, is there.
static func is_built(p: Vector2, r: float) -> bool:
	var a := Vector2i(((p - Vector2.ONE * r) / Terrain.CHUNK).floor())
	var b := Vector2i(((p + Vector2.ONE * r) / Terrain.CHUNK).floor())
	for z in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var chunk := Game.instance.terrain.chunk(Vector2i(x, z))
			if chunk == null or not chunk.has_meta("built"):
				return false
	return true


static func chunk_in_tree(job: Dictionary) -> bool:
	return is_instance_valid(job["chunk"]) and (job["chunk"] as Node).is_inside_tree()


## In a sliced job: once this frame's share is spent, waits for the next frame
## and brings back the job's probes. False when the chunk was freed meanwhile:
## the job must stop.
static func _slice(job: Dictionary) -> bool:
	var spent := Time.get_ticks_usec() - _slice_t0
	if not job["sliced"] or spent < SLICE_USEC:
		return is_instance_valid(job["chunk"])      # it may have gone in a step that stopped half way
	worst_slice_ms = maxf(worst_slice_ms, spent / 1000.0)
	await (Engine.get_main_loop() as SceneTree).process_frame
	_slice_t0 = Time.get_ticks_usec()
	if not is_instance_valid(job["chunk"]):
		return false
	if not (job["state"] as Array).is_empty():
		Seabed.use(job["state"])
	return true


## Rocks: one MultiMesh per rock of the set (the terrain colour and the ground
## plane under each instance go in its custom data, for the sand skirt), trimesh
## collision shared per rock, and footprints for the swimmers' obstacle grid.
static func _emit_rocks(job: Dictionary, key: Vector2i, rocks: Array) -> bool:
	var chunk: Node3D = job["chunk"]
	var lists := {}
	var new_obstacles := not _obstacle_keys.has(key)
	for ri in rocks.size():
		if (ri & 7) == 7 and not await _slice(job):
			return false
		var e: Dictionary = rocks[ri]
		var id: String = e["id"]
		var inf := Seabed.info(id)
		if not inf.has("mesh"):
			continue
		var xf: Transform3D = e["xf"]
		if inf.has("shape"):
			var body := StaticBody3D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			body.transform = xf
			var cs := CollisionShape3D.new()
			cs.shape = inf["shape"]
			body.add_child(cs)
			chunk.add_child(body)
			if new_obstacles:
				_rock_obstacles(e, inf)
		if not lists.has(id):
			lists[id] = [[], [], e["kind"]]
		lists[id][0].append(xf)
		lists[id][1].append(Seabed.skirt_data(e))
	for id: String in lists:
		var xs: Array = lists[id][0]
		var cd: Array = lists[id][1]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = Seabed.info(id)["mesh"]
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
			mm.set_instance_custom_data(i, cd[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Rocks_" + id
		mmi.multimesh = mm
		mmi.visibility_range_end = ROCK_VIS.get(lists[id][2], 120.0)
		if lists[id][2] == "rubble":
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.add_child(mmi)
	_obstacle_keys[key] = true   # only once every rock of the chunk is in
	return true


static func _rock_obstacles(e: Dictionary, inf: Dictionary) -> void:
	var xf: Transform3D = e["xf"]
	if e["kind"] != "landmark":
		add_obstacle(xf.origin.x, xf.origin.z, float(e["foot"]) * 0.85, float(e["top"]))
		return
	# a landmark blocks only where it stands on the seabed: the arch opening and
	# the lava tube stay free
	var box: AABB = xf * (inf["aabb"] as AABB)
	var x := box.position.x + 1.5
	while x < box.end.x:
		var z := box.position.z + 1.5
		while z < box.end.z:
			var g := Seabed.ground_y(x, z)
			if Seabed.inside_rock(Vector3(x, g + 0.8, z)):
				var top := Seabed.rock_below(x, z, box.end.y + 1.0, g + 0.8)
				add_obstacle(x, z, 1.9, (top["position"] as Vector3).y if not top.is_empty() else box.end.y)
			z += 3.0
		x += 3.0


static func _count(rng: RandomNumberGenerator, old_total: int) -> int:
	var c := old_total * DENSITY
	return int(c) + (1 if rng.randf() < c - int(c) else 0)


## Smooth deterministic patch field in [-1, 1] for grouping Sargassum and sea-palm beds.
static func _patch_field(x: float, z: float, scale := 0.045, off := 0.0) -> float:
	var a := sin(x * scale + off) * cos(z * scale * 0.87 - off * 0.7)
	var b := sin((x * 0.73 - z * 0.68) * scale * 2.15 + off * 1.9) * 0.55
	var c := cos((x * 0.52 + z * 0.85) * scale * 4.1 - off * 1.3) * 0.25
	return clampf(a + b + c, -1.0, 1.0)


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
	if keep_transforms:
		mmi.set_meta("xforms", list.duplicate())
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


# ------------------------------------------------------------------ what is hard

## The physics layer of the corals and sponges (rock and ground are in layer 1): neither the
## diver nor the animals go through them, while whoever looks for the ground does not see them.
const LIVING := 16
enum {SKIN, HULL, STEM}
## The families a body cannot go through, and what stands for each: its own skin (mounds one
## can lie on), the hull round a head of branches, or the stem of a bush whose branches give
## way (the shaders' give). The rest is soft, or stands less out of the rock than the diver
## keeps from it.
const HARD := {"porites": SKIN, "reef_mound": SKIN, "sponge": SKIN, "deep_crystal": SKIN, "pocillopora": HULL, "damicornis": HULL,
		"pavona_plate": HULL, "urchin_cluster": HULL, "black_coral": STEM}
static var _hard := {}                        # mesh id -> its shape, null for what is soft
static var _living: Array[StaticBody3D] = []


## The shape that stands for a flora mesh in the physics, null when a body goes through it.
static func hard_shape(mesh_id: String, mesh: Mesh) -> Shape3D:
	if _hard.has(mesh_id):
		return _hard[mesh_id]
	_hard[mesh_id] = null
	for fam: String in HARD:
		if mesh_id.begins_with(fam) and mesh != null:
			if HARD[fam] == SKIN:
				_hard[mesh_id] = mesh.create_trimesh_shape()
				break
			var pts := PackedVector3Array()
			if HARD[fam] == STEM:
				for k in 6:
					var d := Vector3(cos(k * TAU / 6.0), 0.0, sin(k * TAU / 6.0))
					pts.append_array([d * 0.11 + Vector3.DOWN * 0.05, d * 0.07 + Vector3.UP * mesh.get_aabb().end.y * 0.6])
			else:
				# the farthest points of the skin all round; the needles of the urchins give a little
				var skin := PackedVector3Array()
				for si in mesh.get_surface_count():
					skin.append_array(mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX])
				var give := 0.8 if fam == "urchin_cluster" else 1.0
				for k in 40:
					var y := 1.0 - (k + 0.5) / 20.0
					var d := Vector3(cos(k * 2.399963), 0.0, sin(k * 2.399963)) * sqrt(1.0 - y * y) + Vector3.UP * y
					var far := skin[0]
					for i in range(0, skin.size(), 2):
						if skin[i].dot(d) > far.dot(d):
							far = skin[i]
					if not pts.has(far * give):
						pts.append(far * give)
			var hull := ConvexPolygonShape3D.new()
			hull.points = pts
			_hard[mesh_id] = hull
			break
	return _hard[mesh_id]


## Gives a body to the hard ones among the flora of a chunk or a cave (bucket key ->
## transforms). wait: lets the next frame come when this one has had its share, false when
## there is no going on.
static func _embody(parent: Node3D, buckets: Dictionary, meshes: Dictionary, wait: Callable) -> bool:
	var body := StaticBody3D.new()
	body.name = "Living"
	body.collision_layer = LIVING
	body.collision_mask = 0
	var n := 0
	for bkey: String in buckets:
		var id := bkey.get_slice("|", 0)
		var shape := hard_shape(id, meshes.get(id))
		if shape == null:
			continue
		for xf: Transform3D in buckets[bkey]:
			n += 1
			if (n & 31) == 0 and not await wait.call():
				body.free()
				return false
			var o := body.create_shape_owner(body)
			body.shape_owner_set_transform(o, xf)
			body.shape_owner_add_shape(o, shape)
	if n == 0:
		body.free()
		return true
	parent.add_child(body)       # with all its shapes: the engine puts them together once
	_living.append(body)
	body.tree_exiting.connect(func(): _living.erase(body))
	return true


## Where those are: [what brings a point into the space of its mesh, its bounds there].
## The fans, black corals and sea palms of a chunk, that a trumpetfish hangs beside: the foot
## of each, and how tall it is.
static func _tall_ones(buckets: Dictionary, meshes: Dictionary) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for bkey: String in buckets:
		var id := bkey.get_slice("|", 0)
		if id.begins_with("black_coral") or id.begins_with("sea_fan") or id.begins_with("eisenia"):
			var tall := (meshes[id] as Mesh).get_aabb().end.y
			for xf: Transform3D in buckets[bkey]:
				if xf.basis.y.normalized().y > 0.7 and tall * xf.basis.y.length() > 0.45:
					out.append(Vector4(xf.origin.x, xf.origin.y, xf.origin.z, tall * xf.basis.y.length()))
	return out


static func _solid_boxes(buckets: Dictionary, meshes: Dictionary) -> Array[Array]:
	var out: Array[Array] = []
	for bkey: String in buckets:
		var id := bkey.get_slice("|", 0)
		if hard_shape(id, meshes.get(id)) == null:
			continue
		var box: AABB = (meshes[id] as Mesh).get_aabb()
		if id.begins_with("black_coral"):
			box = AABB(Vector3(-0.15, 0.0, -0.15), Vector3(0.3, box.end.y * 0.6, 0.3))
		for xf: Transform3D in buckets[bkey]:
			out.append([xf.affine_inverse(), box])
	return out


static var _meshes := {}
static var _shapes := {}
## tools/check_seabed.gd: keep each flora MultiMesh's transforms on the node
## (the headless renderer does not store MultiMesh data, so it can't read them back)
static var keep_transforms := false


static func _giving(far: float, m: ShaderMaterial) -> ShaderMaterial:
	m.set_shader_parameter("give", far)
	return m


## A sea fan: a net cut out of a sheet, that gives way to the diver.
static func _fan(tex: String, other: Color) -> ShaderMaterial:
	var m := AssetFactory.reef_material(tex, Color.WHITE, other, 0.18, 0.0, 0.62, 0.55, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.2, false, 0.45, "pacifigorgia")
	m.set_shader_parameter("lace", true)
	return _giving(0.5, m)


static func _burrowing(m: ShaderMaterial) -> ShaderMaterial:
	m.set_shader_parameter("burrow", 0.5)
	return m


static func _flora_mat(color: Color, color_alt: Color, sway: float, flutter: float, translucency: float,
		emission := Color(0, 0, 0), strength := 0.0, from_alpha := false, rough := 0.6) -> ShaderMaterial:
	var m := AssetFactory.sway_material(color, sway, emission, strength, translucency, flutter)
	m.set_shader_parameter("albedo_alt", color_alt)
	m.set_shader_parameter("emission_from_alpha", 1.0 if from_alpha else 0.0)
	m.set_shader_parameter("roughness", rough)
	return m


## Turf, Caulerpa and Sargassum cards carry the normals of the rounded clump
## they make: both faces of a card take that normal, so it shades as one mass.
static func _foliage(m: ShaderMaterial) -> ShaderMaterial:
	m.set_shader_parameter("foliage_normals", true)
	return m


static func _chunk_meshes() -> Dictionary:
	if not _meshes.is_empty():
		return _meshes
	# The growths of the seabed (tools/blender/make_plants.py and make_reef.py)
	for base_id in [
		"porites", "pavona_plate", "pocillopora", "damicornis", "tubastraea", "sea_fan",
		"black_coral", "sponge", "padina", "codium", "eisenia", "anemone",
		"spondylus", "reef_mound", "urchin_cluster", "pencil_urchin", "barnacle",
		"encrusting_sponge", "coralline_crust",
		"caulerpa", "sargassum", "rock_algae_turf",
		"sea_star", "sea_cucumber", "garden_eel"   # (the eel: tools/blender/make_bottom_life.py)
	]:
		for v in 2:
			var id := "%s_%d" % [base_id, v]
			_meshes[id] = AssetFactory.reef_mesh(id)
	_meshes["deep_crystal"] = AssetFactory.get_mesh("deep_crystal", func(): return AssetFactory.crystal_cluster(700, AssetFactory.shared("deep_crystal"), 1.6))
	(_meshes["deep_crystal"] as Mesh).resource_name = "deep_crystal"
	for id: String in SeaFood.MODELS:
		_meshes[id] = SeaFood.model(SeaFood.MODEL_OF.find_key(id))

	for id: String in _meshes:
		if _meshes[id] != null:
			_measure(id, _meshes[id])
			hard_shape(id, _meshes[id])
	# Curated Galápagos + Subnautica-inspired PBR materials
	_meshes["mats"] = {
		# Galápagos Pavona / Porites broad lumpy boulder coral mounds (Photo 5!)
		"pavona_ochre": AssetFactory.reef_material("coral_pavona", Color(0.55, 0.46, 0.34), Color(0.47, 0.43, 0.33), 0.0, 0.0, 0.68, 0.05, 1.20, 1.3),
		"pavona_olive": AssetFactory.reef_material("coral_pavona", Color(0.52, 0.49, 0.34), Color(0.42, 0.45, 0.31), 0.0, 0.0, 0.72, 0.05, 1.20, 1.3),
		# Thorny oysters (Spondylus) on the rock: hue in the vertex colours, a faint glint on
		# the rows of tiny eyes along the mantle lips
		"spondylus": AssetFactory.reef_material("spondylus", Color(0.82, 0.82, 0.82), Color(0.76, 0.78, 0.82), 0.0, 0.0, 0.62, 0.10, 1.1, 1.0, Color(0.70, 0.95, 1.0), 0.8, false, 0.3, true),
		# Galápagos stony corals in their own colours: Porites lobata boulders (tan, cream,
		# a mauve cast), Pocillopora elegans heads (brown, pink-brown), the finer
		# P. damicornis bushes (cream, pink) and laminar Pavona shelves (brown, olive)
		"porites_tan": AssetFactory.reef_material("coral_porites", Color(0.76, 0.64, 0.48), Color(0.70, 0.60, 0.44), 0.0, 0.0, 0.80, 0.05, 1.40, 1.0),
		"porites_cream": AssetFactory.reef_material("coral_porites", Color(0.86, 0.80, 0.66), Color(0.80, 0.74, 0.60), 0.0, 0.0, 0.80, 0.05, 1.40, 1.0),
		"porites_mauve": AssetFactory.reef_material("coral_porites", Color(0.74, 0.62, 0.64), Color(0.68, 0.62, 0.54), 0.0, 0.0, 0.80, 0.05, 1.40, 1.0),
		"pocillopora_tan": AssetFactory.reef_material("coral_pocillopora", Color(0.82, 0.64, 0.42), Color(0.88, 0.72, 0.50), 0.0, 0.0, 0.76, 0.06, 1.20, 1.0),
		"pocillopora_rose": AssetFactory.reef_material("coral_pocillopora", Color(0.88, 0.62, 0.56), Color(0.80, 0.64, 0.50), 0.0, 0.0, 0.76, 0.06, 1.20, 1.0),
		"damicornis_cream": AssetFactory.reef_material("coral_pocillopora", Color(0.92, 0.80, 0.68), Color(0.86, 0.74, 0.60), 0.0, 0.0, 0.74, 0.08, 1.10, 1.0),
		"damicornis_pink": AssetFactory.reef_material("coral_pocillopora", Color(0.92, 0.68, 0.70), Color(0.86, 0.72, 0.64), 0.0, 0.0, 0.74, 0.08, 1.10, 1.0),
		"pavona_plate_brown": AssetFactory.reef_material("coral_pavona_plate", Color(0.56, 0.45, 0.33), Color(0.50, 0.43, 0.32), 0.0, 0.0, 0.72, 0.10, 1.10, 1.0),
		"pavona_plate_olive": AssetFactory.reef_material("coral_pavona_plate", Color(0.48, 0.47, 0.32), Color(0.44, 0.45, 0.30), 0.0, 0.0, 0.72, 0.10, 1.10, 1.0),
		# Chunky bumpy pitted orange-amber & plum barrel sponges (lowpoly_coral_pack inspiration!)
		"sponge_ochre": AssetFactory.reef_material("sponge_tube", Color(0.70, 0.40, 0.11), Color(0.64, 0.46, 0.15), 0.0, 0.0, 0.85, 0.10, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.2),
		"sponge_plum": AssetFactory.reef_material("sponge_tube", Color(0.60, 0.27, 0.40), Color(0.74, 0.40, 0.26), 0.0, 0.0, 0.85, 0.10, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.2),
		# Pacifigorgia sea fans: an alpha-cut lace of fine branches in the reds, purples and
		# golden yellows of the Galápagos walls, swaying a little as one sheet
		"fan_red": _fan("pacifigorgia_red", Color(0.96, 0.88, 0.86)),
		"fan_purple": _fan("pacifigorgia_purple", Color(0.86, 0.88, 1.0)),
		"fan_yellow": _fan("pacifigorgia_yellow", Color(0.98, 0.84, 0.74)),
		# Galápagos black long-spined sea urchins (Diadema mexicanum)
		"urchin_black": AssetFactory.reef_material("gorgonian", Color(0.10, 0.09, 0.13), Color(0.16, 0.11, 0.18), 0.04, 0.06, 0.48, 0.0, 0.7, 2.0, Color(0, 0, 0), 0.0, false, 0.35),
		# Galápagos pencil urchins (Eucidaris galapagensis): red-brown test and thick blunt
		# spines fouled with algal film and pink coralline crust (all in the texture)
		"urchin_pencil": AssetFactory.reef_material("urchin_pencil", Color(1.0, 0.96, 0.94), Color(0.96, 0.90, 0.88), 0.0, 0.0, 0.55, 0.05, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.3),
		# Giant barnacles (Megabalanus peninsularis): pink-purple striped shells, pale lids
		"barnacle": AssetFactory.reef_material("barnacle", Color(0.84, 0.78, 0.78), Color(0.80, 0.72, 0.76), 0.0, 0.0, 0.5, 0.06, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.3),
		# Encrusting sponges on the shaded walls and ceilings: orange, red or yellow
		"sponge_crust_orange": AssetFactory.reef_material("sponge_crust", Color(0.72, 0.31, 0.11), Color(0.66, 0.24, 0.10), 0.0, 0.0, 0.85, 0.15, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.15),
		"sponge_crust_red": AssetFactory.reef_material("sponge_crust", Color(0.60, 0.15, 0.11), Color(0.70, 0.22, 0.13), 0.0, 0.0, 0.85, 0.15, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.15),
		"sponge_crust_yellow": AssetFactory.reef_material("sponge_crust", Color(0.76, 0.56, 0.18), Color(0.68, 0.47, 0.16), 0.0, 0.0, 0.85, 0.15, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.15),
		# Crustose coralline algae: chalky pink or lilac crusts with pale growing margins
		"coralline_pink": AssetFactory.reef_material("coralline", Color(0.92, 0.62, 0.70), Color(0.86, 0.58, 0.68), 0.0, 0.0, 0.85, 0.05, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.2),
		"coralline_lilac": AssetFactory.reef_material("coralline", Color(0.78, 0.62, 0.80), Color(0.72, 0.58, 0.76), 0.0, 0.0, 0.85, 0.05, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.2),
		# Galápagos algae coloured by their own textures (tools/blender/make_reef.py):
		# mixed rock turf (red and olive-brown filaments, green threads, Dictyota) and
		# Caulerpa and golden-brown Sargassum, each shading as one soft mass
		"algae_turf_green": _foliage(AssetFactory.reef_material("algae_turf", Color(0.96, 1.0, 0.92), Color(0.86, 0.96, 0.86), 0.25, 0.9, 0.55, 0.5, 0.8, 1.0, Color(0, 0, 0), 0.0, false, 0.25, false, 0.4)),
		"algae_turf_olive": _foliage(AssetFactory.reef_material("algae_turf", Color(1.0, 0.95, 0.86), Color(0.94, 0.92, 0.80), 0.25, 0.9, 0.55, 0.5, 0.8, 1.0, Color(0, 0, 0), 0.0, false, 0.25, false, 0.4)),
		"caulerpa": _foliage(AssetFactory.reef_material("caulerpa", Color(0.84, 0.92, 0.82), Color(0.78, 0.88, 0.80), 0.22, 0.6, 0.45, 0.6, 0.8, 1.0, Color(0, 0, 0), 0.0, false, 0.3, false, 0.4)),
		"sargassum": _foliage(AssetFactory.reef_material("sargassum", Color(1.0, 0.96, 0.86), Color(0.90, 0.92, 0.78), 0.75, 1.0, 0.5, 0.75, 0.8, 1.0, Color(0, 0, 0), 0.0, false, 0.3, false, 0.4)),
		# Padina's chalky banded fans and the dark green velvet fingers of Codium isabelae
		"padina": AssetFactory.reef_material("padina", Color(0.68, 0.61, 0.50), Color(0.60, 0.52, 0.38), 0.16, 0.12, 0.7, 0.45, 0.9, 1.0, Color(0, 0, 0), 0.0, false, 0.2),
		"codium": AssetFactory.reef_material("codium", Color(0.80, 0.70, 0.66), Color(0.68, 0.62, 0.58), 0.30, 0.0, 0.8, 0.2, 0.8, 1.0, Color(0, 0, 0), 0.0, false, 0.45),
		# Animals of the bottom: the chocolate-chip star, the red-tipped star and the brown sea
		# cucumber; the garden eels sway and slip into the sand as the diver comes near
		"sea_star_0": AssetFactory.reef_material("sea_star_0", Color(0.80, 0.78, 0.74), Color(0.78, 0.68, 0.56), 0.0, 0.0, 0.85, 0.08, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.15),
		"sea_star_1": AssetFactory.reef_material("sea_star_1", Color(0.80, 0.80, 0.82), Color(0.80, 0.72, 0.68), 0.0, 0.0, 0.85, 0.08, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.15),
		"sea_cucumber": AssetFactory.reef_material("sea_cucumber", Color(0.56, 0.52, 0.48), Color(0.42, 0.41, 0.40), 0.0, 0.0, 0.85, 0.08, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.2),
		"garden_eel": _burrowing(AssetFactory.reef_material("bottom_skin", Color(1.0, 1.0, 1.0), Color(0.88, 0.90, 0.92), 1.5, 0.0, 0.45, 0.10, 0.6, 1.0, Color(0, 0, 0), 0.0, false, 0.4)),
		# Eisenia galapagensis sea palms: corrugated golden-brown blades, translucent against the light
		"eisenia": AssetFactory.reef_material("eisenia", Color(0.80, 0.76, 0.66), Color(0.66, 0.70, 0.56), 0.42, 0.5, 0.5, 0.5, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.35),
		# Shallow reef anemones: olive and tan, or greyish green, with violet tips
		"anemone_sun": AssetFactory.reef_material("anemone", Color(0.98, 0.94, 0.90), Color(0.70, 0.90, 0.80), 0.24, 0.0, 0.42, 0.6, 0.85, 1.0, Color(0, 0, 0), 0.0, true, 0.35),
		# Deep and vent anemones: dark indigo flesh, a faint cyan bioluminescence
		"anemone_deep": AssetFactory.reef_material("anemone", Color(0.18, 0.26, 0.42), Color(0.34, 0.20, 0.46), 0.24, 0.0, 0.36, 0.50, 0.85, 1.0, Color(0.12, 0.98, 0.90), 2.4, true, 0.48),
		# Tubastraea sun corals on shaded walls and under overhangs: orange tissue, the
		# yellow-tipped tentacles faintly aglow (vertex alpha) so they stay vivid in blue
		# water, a little more so deep down
		"tubastraea_sun": AssetFactory.reef_material("coral_tubastraea", Color(1.0, 0.70, 0.32), Color(1.0, 0.62, 0.28), 0.0, 0.0, 0.5, 0.45, 1.0, 1.0, Color(1.0, 0.60, 0.16), 0.6, true, 0.4),
		"tubastraea_deep": AssetFactory.reef_material("coral_tubastraea", Color(1.0, 0.66, 0.30), Color(0.98, 0.58, 0.26), 0.0, 0.0, 0.5, 0.45, 1.0, 1.0, Color(1.0, 0.62, 0.18), 1.3, true, 0.4),
		# Antipathes galapagensis black coral: alpha-cut pinnate sprigs, olive-cream or golden,
		# on a black-brown trunk (all in its atlas), shading as one bushy mass
		"black_coral": _giving(0.45, _foliage(AssetFactory.reef_material("antipathes", Color(1.0, 0.98, 0.90), Color(0.92, 0.96, 0.84), 0.12, 0.0, 0.55, 0.45, 0.8, 1.0, Color(0, 0, 0), 0.0, false, 0.3, false, 0.4))),
		"black_coral_gold": _giving(0.45, _foliage(AssetFactory.reef_material("antipathes", Color(1.0, 0.90, 0.68), Color(0.98, 0.86, 0.62), 0.12, 0.0, 0.55, 0.45, 0.8, 1.0, Color(0, 0, 0), 0.0, false, 0.3, false, 0.4))),
	}
	return _meshes


## Measures a flora mesh once: its bounds, and the radius of the ring where it
## meets the surface: for flat growths (turf, mounds, grass) the spread of their
## lowest quarter, for upright ones their foot.
static func _measure(id: String, mesh: Mesh) -> void:
	var box := mesh.get_aabb()
	var flat := box.size.y < 0.45 * maxf(box.size.x, box.size.z)
	var band := box.position.y + box.size.y * (0.25 if flat else 0.12)
	var ds := PackedFloat32Array()
	for si in mesh.get_surface_count():
		for v: Vector3 in mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
			if v.y <= band:
				ds.append(Vector2(v.x, v.z).length())
	ds.sort()
	var ring := 0.0 if ds.is_empty() else ds[int((ds.size() - 1) * (0.95 if flat else 0.9))]
	var rigid := true
	for f: String in SOFT:
		if id.begins_with(f):
			rigid = false
	if id.get_slice("_", 0) + "_" + id.get_slice("_", 1) in SHELF and box.end.z > -0.03:
		# a shelf's back lies in the rock on purpose: its body is what stands out of the face
		box.size.z = -0.03 - box.position.z
	_geo[id] = [box, ring, rigid]


## [bounds, rim radius at scale 1, rigid] of a flora mesh by its id (its
## resource name), or [] for one never measured.
static func geo(id: String) -> Array:
	return _geo.get(id, [])


## How many of the 16 core points of a plant's body (72% of its mesh's spread,
## at 30% and 60% of its height) lie inside a rock, counting up to `limit`:
## 2 means the body runs into one. tools/check_seabed.gd tests with it too.
static func body_hits(xf: Transform3D, box: AABB, limit := 2) -> int:
	var rocks := Seabed.rocks_in(xf * box)
	if rocks.is_empty():
		return 0
	var c := box.get_center()
	var hits := 0
	for hf: float in [0.3, 0.6]:
		var y := box.position.y + box.size.y * hf
		for a in 8:
			var ang := a * TAU / 8.0
			if Seabed.inside_rocks(xf * Vector3(c.x + cos(ang) * box.size.x * 0.36, y, c.z + sin(ang) * box.size.z * 0.36), rocks):
				hits += 1
				if hits >= limit:
					return hits
	return hits


## Two plant bodies (centre, radius, rigid) at about the same height crowd each
## other, one seemingly grown through the other. Two rigid ones (corals,
## sponges, shells) closer than 55% of their radii; a soft one (algae, sea
## palms) rooted inside a rigid one's body, or the rigid one in the heart of the
## soft clump; two soft ones closer than 25% of their radii.
static func crowds(pa: Vector3, ra: float, rigid_a: bool, pb: Vector3, rb: float, rigid_b: bool) -> bool:
	if absf(pa.y - pb.y) >= 1.0:
		return false
	var d := Vector2(pa.x - pb.x, pa.z - pb.z).length()
	if rigid_a and rigid_b:
		return d < (ra + rb) * 0.55
	if rigid_a:
		return d < ra * 0.8 + rb * 0.2
	if rigid_b:
		return d < rb * 0.8 + ra * 0.2
	return d < (ra + rb) * 0.25


## Radius of a plant body for crowds(): half its mesh's widest spread.
static func body_radius(box: AABB, xf: Transform3D) -> float:
	return maxf(box.size.x, box.size.z) * 0.5 * xf.basis.x.length()


## Whether body_hits() applies: not to small plants (their axis test is enough)
## nor to crusts under 25 cm that hug the rock (sun corals).
static func body_tested(box: AABB, xf: Transform3D) -> bool:
	return body_radius(box, xf) > 0.3 and box.size.y * xf.basis.y.length() > 0.25


## A plant of mesh `mid` at xf would crowd one already placed in this chunk
## (spots: a SPOT_CELL grid of [centre, radius, rigid]).
static func _crowded(spots: Dictionary, mid: String, xf: Transform3D) -> bool:
	var g: Array = _geo.get(mid, [])
	if g.is_empty():
		return false
	var p := xf.origin
	var r := body_radius(g[0], xf)
	var c := Vector2i(floori(p.x / SPOT_CELL), floori(p.z / SPOT_CELL))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for b: Array in spots.get(c + Vector2i(dx, dz), []):
				if crowds(p, r, g[2], b[0], b[1], b[2]):
					_reject("crowd", mid)
					return true
	return false


## Whether a plant of mesh `mid` at xf would stand in the way of whoever lives in a den.
static func _before_door(mid: String, xf: Transform3D) -> bool:
	var g: Array = _geo.get(mid, [])
	return Seabed.at_door(xf.origin, 0.14 if g.is_empty() else body_radius(g[0], xf))


## A plant of mesh `mid` can stand at xf: clear of the plants already placed in
## this chunk and with its body out of the rocks. It is registered when it fits.
static func _fits(spots: Dictionary, mid: String, xf: Transform3D) -> bool:
	var g: Array = _geo.get(mid, [])
	if g.is_empty():
		return true
	if _crowded(spots, mid, xf):
		return false
	var box: AABB = g[0]
	if body_tested(box, xf) and body_hits(xf, box) >= 2:
		_reject("body", mid)
		return false
	var p := xf.origin
	var c := Vector2i(floori(p.x / SPOT_CELL), floori(p.z / SPOT_CELL))
	if not spots.has(c):
		spots[c] = []
	(spots[c] as Array).append([p, body_radius(box, xf), g[2]])
	return true


## Radius (at scale 1) of the ring where a plant meets the surface: the measured
## one of its mesh (from bkey), never less than its family's footing.
static func _rim(bkey: String, fam: String) -> float:
	var g: Array = _geo.get(bkey.get_slice("|", 0), [])
	return maxf(float(FOOT[fam][0]), 0.0 if g.is_empty() or fam in FREE_RIM else float(g[1]))


## Places a plant rooted at p on a rock or the seabed, whose surface normal
## there is nrm: its up leans to the normal by the mesh family's share, and its
## base sinks by the largest gap between its footprint and the surface under
## the rim (the rock skin or the sand), so no edge of it floats. Rejects the
## spot when the rim overhangs open water, rock presses in, or the sinking
## would bury the plant.
static func _plant(add: Callable, bkey: String, fam: String, p: Vector3, nrm: Vector3, s: float, yaw: float,
		sy := -1.0, align := -1.0) -> bool:
	var f: Array = FOOT[fam]
	# on a steep face even what grows upright leans out of the rock, square to its foot
	var a: float = maxf(f[2], (1.0 - nrm.y) * 0.8) if align < 0.0 else align
	var up := nrm if a >= 0.999 else Vector3.UP.lerp(nrm, a).normalized()
	var t1 := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var t2 := up.cross(t1)
	if sy <= 0.0:
		sy = s
	var rim := _rim(bkey, fam)
	# a wide footprint on a curved rock is sunk until its rim touches; when that
	# would bury too much of the plant, try once more at a smaller size
	for attempt in 2:
		var k_s := 1.0 if attempt == 0 else 0.6
		var r: float = rim * s * k_s
		if not add.call(bkey, Transform3D(Basis.from_scale(Vector3.ONE * s * k_s), p), true):
			continue   # another plant stands there: a smaller one may still fit
		var gap := 0.0
		var ok := true
		var lift := r * 0.45 + (0.15 if r > 0.14 else 0.06)
		var nk := 8 if r > 0.4 else (6 if r > 0.14 else 4)
		for k in nk:
			var ang := yaw + (k + 0.5) * TAU / nk
			var q := p + (t1 * cos(ang) + t2 * sin(ang)) * r * 0.85
			var t := Seabed.first_hit(q + up * lift, q - up * (r * 0.6 + 0.1))
			var drop := t * (lift + r * 0.6 + 0.1) - lift
			if t < 0.0 or drop < -r * 0.5 - 0.02:
				ok = false   # the rim hangs in open water, or rock rises steeply into it
				break
			gap = maxf(gap, drop)
		# never sink the base more than ~half the plant's height below its root
		var hgt: float = float(f[3]) * sy * k_s
		if ok and gap <= minf(maxf(0.1, r * 0.4), hgt * 0.45):
			var pos := p - up * (float(f[1]) * s * k_s + gap)
			# add() still turns it down when its body runs into a rock or another plant
			if _rooted(pos, up) and _clear(p, up, hgt) and add.call(bkey, Transform3D(Seabed.basis_up(up, yaw, s * k_s, sy * k_s), pos), false):
				return true
		if r <= 0.14:
			break
	return false


## A shelf coral (SHELF) on the steep face at p: its shelves level, pointing straight
## out of the rock, its tiers stepped back with the lean of the face so that every one
## of them stays fused to it. Turned down where the face bends away from the colony or
## bulges into it: a shelf must never show a gap, or what it hangs from.
static func _plant_shelf(add: Callable, bkey: String, fam: String, p: Vector3, nrm: Vector3, s: float) -> bool:
	var level := Vector2(nrm.x, nrm.z).length()
	if level < 0.8:
		return false   # only a steep face holds a shelf
	var out := Vector3(nrm.x, 0.0, nrm.z) / level
	var f: Array = FOOT[fam]
	var pos := p - out * float(f[1]) * s
	if not add.call(bkey, Transform3D(Basis.from_scale(Vector3.ONE * s), pos), true):
		return false
	if not (_rooted(pos, out) and _clear(p, out, float(f[3]) * s)):
		return false
	var rise := Vector3.UP - out * (nrm.y / level)      # up along the face, 1 m of height
	var side := out.cross(Vector3.UP)
	for q: Vector2 in SHELF_HOLD:
		var c := p + (side * q.x + rise * q.y) * s
		if Seabed.solid(c + out * 0.13 * s) or Seabed.first_hit(c + out * 0.13 * s, c - out * 0.085 * s) < 0.0:
			return false
	var b := Seabed.basis_up(Vector3.UP, atan2(-out.x, -out.z), s)
	b.y = rise * s
	return add.call(bkey, Transform3D(b, pos), false)


## A crust (see CRUST_BEND) on the rock at p, whose normal there is nrm: laid along
## the normal right on the surface, sunk only by its family's FOOT sink. Turned
## down where the rock falls away under its rim faster than the crust drapes
## (an edge or a corner) or rises well into it.
static func _plant_crust(add: Callable, bkey: String, fam: String, p: Vector3, nrm: Vector3, s: float, yaw: float) -> bool:
	if not add.call(bkey, Transform3D(Basis.from_scale(Vector3.ONE * s), p), true):
		return false
	var f: Array = FOOT[fam]
	var r := _rim(bkey, fam) * s * 0.9
	var t1 := nrm.cross(Vector3.RIGHT if absf(nrm.x) < 0.9 else Vector3.FORWARD).normalized()
	var t2 := nrm.cross(t1)
	var drape := r * r / (2.0 * CRUST_BEND * s)
	var lift := 0.06 + r * 0.3
	var reach := lift + drape + 0.05
	for k in 6:
		var ang := yaw + (k + 0.5) * TAU / 6.0
		var q := p + (t1 * cos(ang) + t2 * sin(ang)) * r
		var t := Seabed.first_hit(q + nrm * lift, q + nrm * (lift - reach))
		if t < 0.0:
			return false   # the rock falls away under the rim: an edge
		var drop := t * reach - lift
		if drop > drape + 0.012 or drop < -0.05:
			return false
	var pos := p - nrm * float(f[1]) * s
	if not (_rooted(pos, nrm) and _clear(p, nrm, float(f[3]) * s)):
		return false
	return add.call(bkey, Transform3D(Seabed.basis_up(nrm, yaw, s), pos), false)


## The base holds: it sits in rock or sand, or touches a surface just under it
## (a thin lip can leave it in open water).
static func _rooted(pos: Vector3, up: Vector3) -> bool:
	return Seabed.solid(pos + up * 0.02) or Seabed.first_hit(pos + up * 0.02, pos - up * 0.07) >= 0.0


## The body of a plant `hgt` tall rooted at `root` along `up` stands in open
## water: no other rock (or this one, curling over it) and no sand in the way.
static func _clear(root: Vector3, up: Vector3, hgt: float) -> bool:
	# water right over the root too: not in the crack where two rocks overlap
	return not Seabed.solid(root + up * 0.03) and not Seabed.solid(root + up * maxf(0.12, hgt * 0.35)) 			and not Seabed.solid(root + up * hgt * 0.7)


## Plants on the open seabed at (x, z) (see Seabed.ground_anchor).
static func _plant_ground(add: Callable, bkey: String, fam: String, x: float, z: float, s: float, yaw: float,
		sy := -1.0, max_y := -1.2) -> bool:
	if is_blocked(x, z, 0.0):
		return false
	if not add.call(bkey, Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3(x, Seabed.ground_y(x, z), z)), true):
		return false
	if Formations.shade(Vector3(x, Seabed.ground_y(x, z) + 0.3, z)) > 0.25:
		return false   # under a ledge or in a lava tube the sand is bare: no daylight to grow in
	var f: Array = FOOT[fam]
	var hgt: float = float(f[3]) * (sy if sy > 0.0 else s)
	var anc := Seabed.ground_anchor(x, z, _rim(bkey, fam) * s, f[2], hgt, float(f[1]) * s)
	if anc.is_empty():
		return false
	var pos: Vector3 = anc["pos"]
	if pos.y + hgt * 0.6 > max_y:
		return false
	if Seabed.ground_y(x, z) - pos.y > float(f[1]) * s + hgt * 0.45:
		return false   # the slope under its footprint would bury half of it
	if not _clear(Vector3(x, Seabed.ground_y(x, z), z), anc["up"], hgt):
		return false
	return add.call(bkey, Transform3D(Seabed.basis_up(anc["up"], yaw, s, sy if sy > 0.0 else s), pos), false)


## A branching coral of the Galápagos reefs: mostly the stout heads of Pocillopora
## elegans, sometimes the finer bushes of P. damicornis. [bucket key, family, scale]
static func _branching_coral(rng: RandomNumberGenerator, v: int) -> Array:
	if rng.randf() < 0.65:
		return ["pocillopora_%d|%s" % [v, "pocillopora_tan" if rng.randf() < 0.6 else "pocillopora_rose"], "pocillopora", rng.randf_range(0.9, 1.5)]
	return ["damicornis_%d|%s" % [v, "damicornis_cream" if rng.randf() < 0.55 else "damicornis_pink"], "damicornis", rng.randf_range(0.8, 1.3)]


## How a sea fan turns: across the current, to sieve as much of it as it can; out of a steep
## face it stands like the page of a book. any: a heading at random, that makes them differ.
static func _fan_yaw(p: Vector3, nrm: Vector3, any: float) -> float:
	var off := (fposmod(any, TAU) / TAU - 0.5) * 0.9
	if nrm.y < 0.55 and Vector2(nrm.x, nrm.z).length() > 0.3:
		return atan2(-nrm.x, -nrm.z) + PI * 0.5 + off
	var flow := Water.usual_current(p)
	return atan2(flow.x, flow.z) + off


## Bucket key of a Pacifigorgia sea fan: red, purple or golden yellow.
static func _sea_fan(rng: RandomNumberGenerator, v: int) -> String:
	var r := rng.randf()
	return "sea_fan_%d|%s" % [v, "fan_red" if r < 0.45 else ("fan_purple" if r < 0.75 else "fan_yellow")]


## Bucket key of a Tubastraea sun coral clump, aglow a little more deep down.
static func _tubastraea(rng: RandomNumberGenerator, v: int, depth: float) -> String:
	return "tubastraea_%d|%s" % [v, "tubastraea_deep" if depth > 26.0 and rng.randf() < 0.5 else "tubastraea_sun"]


## Bucket key of an Antipathes black coral, olive-cream or golden.
static func _black_coral(rng: RandomNumberGenerator, v: int) -> String:
	return "black_coral_%d|%s" % [v, "black_coral" if rng.randf() < 0.6 else "black_coral_gold"]


## Bucket key of an encrusting sponge: orange, red or yellow.
static func _sponge_crust(rng: RandomNumberGenerator, v: int) -> String:
	var r := rng.randf()
	return "encrusting_sponge_%d|%s" % [v, "sponge_crust_orange" if r < 0.45 else ("sponge_crust_red" if r < 0.75 else "sponge_crust_yellow")]


## Bucket key of a crust of coralline algae, pink or lilac.
static func _coralline(rng: RandomNumberGenerator, v: int) -> String:
	return "coralline_crust_%d|%s" % [v, "coralline_pink" if rng.randf() < 0.6 else "coralline_lilac"]


## Bucket key of a Porites lobata boulder in one of its colours.
static func _porites(rng: RandomNumberGenerator, v: int) -> String:
	return "porites_%d|%s" % [v, ["porites_tan", "porites_cream", "porites_mauve"][rng.randi() % 3]]


## Life on a rock: plants rooted on its baked skin, chosen by where they sit
## (lit tops, flanks, the shade under lips and overhangs) and by depth.
static func _colonize_rock(job: Dictionary, e: Dictionary, rng: RandomNumberGenerator, add: Callable) -> bool:
	var inf := Seabed.info(e["id"])
	var sp: PackedVector3Array = inf.get("sp", PackedVector3Array())
	if sp.is_empty():
		return true
	var sn: PackedVector3Array = inf["sn"]
	var ss: PackedFloat32Array = inf["ss"]
	var xf: Transform3D = e["xf"]
	var s: float = e["s"]
	var pi: int = e["probe"]
	var area := float(inf["area"]) * s * s
	var big: bool = e["kind"] == "landmark"   # the arch and the long formations
	var roofed := Formations.SHELTERS.has(e["id"])
	var n := clampi(int(area * (0.5 if big else 0.42)), 3, 560 if big else 220)
	# where a plant would not fit (its body in the rock, or another plant there)
	# another spot is tried, up to two per plant wanted, until sixteen tries in a
	# row fail (the rock is full)
	var goal: int = job["placed"] + n
	var last: int = job["placed"]
	var misses := 0
	for si in n * 2:
		if job["placed"] >= goal or misses >= 16:
			break
		misses = 0 if job["placed"] > last else misses + 1
		last = job["placed"]
		if (si & 3) == 3 and not await _slice(job):
			return false
		var i := rng.randi() % sp.size()
		var p: Vector3 = xf * sp[i]
		var nrm: Vector3 = (xf.basis * sn[i]).normalized()
		var depth := -p.y
		if depth < 1.3 or p.y < Seabed.ground_y(p.x, p.z) + 0.12:
			continue
		if Seabed.inside_rock(p + nrm * 0.15, pi):
			continue
		var shade := ss[i] > 0.5
		var yaw := rng.randf() * TAU
		var roll := rng.randf()
		var v := rng.randi() % 2
		if roofed:
			var gloom := Formations.shade_in(e, p + nrm * 0.25)
			if gloom > 0.3:
				_dark_growth(add, rng, p, nrm, depth, gloom)
				continue
		if nrm.y > 0.55:
			# lit tops: algal turf, Sargassum, Caulerpa, giant barnacles in the shallows, pink
			# coralline crusts and the pencil urchins that graze the rock down to them, corals;
			# sea palms (Eisenia) on broad tops
			if depth > 6.0 and depth < 32.0 and nrm.y > 0.82 and roll < 0.12:
				var sy := rng.randf_range(0.9, 1.2)
				if Seabed.rock_below(p.x, p.z, p.y + 1.5 * sy, p.y + 0.3).is_empty():
					_plant(add, "eisenia_%d|eisenia" % v, "eisenia", p, nrm, rng.randf_range(0.9, 1.25), yaw, sy)
			elif depth < 18.0 and roll < 0.17:
				_plant(add, "padina_%d|padina" % v, "padina", p, nrm, rng.randf_range(0.9, 1.5), yaw)
			elif depth < 26.0 and roll < 0.21:
				_plant(add, "codium_%d|codium" % v, "codium", p, nrm, rng.randf_range(0.8, 1.3), yaw)
			elif roll < 0.235:
				_plant(add, _bottom_animal(rng, 0.8), "sea_star", p, nrm, rng.randf_range(1.0, 1.5), yaw)
			elif depth < 30.0 and roll < 0.33:
				var s2 := rng.randf_range(0.7, 1.15)
				_plant(add, "rock_algae_turf_%d|%s" % [v, "algae_turf_green" if v == 0 else "algae_turf_olive"], "rock_algae_turf", p, nrm, s2, yaw, s2 * rng.randf_range(0.9, 1.3))
			elif depth < 14.0 and roll < 0.37:
				_plant_crust(add, "barnacle_%d|barnacle" % v, "barnacle", p, nrm, rng.randf_range(0.8, 1.3), yaw)
			elif depth < 22.0 and roll < 0.46:
				_plant(add, "sargassum_%d|sargassum" % v, "sargassum", p, nrm, rng.randf_range(0.8, 1.2), yaw)
			elif roll < 0.54:
				_plant(add, "caulerpa_%d|caulerpa" % v, "caulerpa", p, nrm, rng.randf_range(0.9, 1.4), yaw)
			elif depth > 4.0 and roll < 0.62:
				_plant_crust(add, _coralline(rng, v), "coralline_crust", p, nrm, rng.randf_range(0.7, 1.2), yaw)
			elif depth > 3.0 and roll < 0.69:
				_plant(add, "pencil_urchin_%d|urchin_pencil" % v, "pencil_urchin", p, nrm, rng.randf_range(0.85, 1.25), yaw)
			elif roll < 0.78:
				var bc := _branching_coral(rng, v)
				_plant(add, bc[0], bc[1], p, nrm, bc[2], yaw)
			elif roll < 0.85:
				_plant(add, _porites(rng, v), "porites", p, nrm, rng.randf_range(0.6, 1.1), yaw)
			elif roll < 0.92:
				if depth > 26.0:
					_plant(add, "anemone_%d|anemone_deep" % v, "anemone", p, nrm, rng.randf_range(0.7, 1.3), yaw)
				else:
					_plant(add, "anemone_%d|anemone_sun" % v, "anemone", p, nrm, rng.randf_range(0.6, 1.0), yaw)
			elif depth > 6.0:
				_plant(add, _sea_fan(rng, v), "sea_fan", p, nrm, rng.randf_range(0.8, 1.5), _fan_yaw(p, nrm, yaw))
		elif nrm.y > -0.3:
			# flanks: plate corals jutting out, fans, sponges, coralline crusts, barnacles in the
			# shallows, Caulerpa, pencil urchins; sun corals and encrusting sponges in the shade
			if shade:
				if roll < 0.68:
					_plant(add, _tubastraea(rng, v, depth), "tubastraea", p, nrm, rng.randf_range(0.8, 1.4), yaw)
				else:
					_plant_crust(add, _sponge_crust(rng, v), "encrusting_sponge", p, nrm, rng.randf_range(0.7, 1.15), yaw)
			elif depth > 12.0 and roll < 0.3:
				_plant(add, _tubastraea(rng, v, depth), "tubastraea", p, nrm, rng.randf_range(0.8, 1.4), yaw)
			elif roll < 0.25:
				_plant_shelf(add, "pavona_plate_%d|%s" % [v, "pavona_plate_brown" if rng.randf() < 0.6 else "pavona_plate_olive"], "pavona_plate", p, nrm, rng.randf_range(0.9, 1.6))
			elif roll < 0.4 and depth > 4.0:
				var wall_yaw := _fan_yaw(p, nrm, rng.randf() * TAU)
				_plant(add, _sea_fan(rng, v), "sea_fan", p, nrm, rng.randf_range(0.8, 1.6), wall_yaw, -1.0, FAN_LEAN)
			elif roll < 0.5:
				_plant(add, "sponge_%d|%s" % [v, "sponge_ochre" if v == 0 else "sponge_plum"], "sponge", p, nrm, rng.randf_range(0.55, 1.0), yaw)
			elif roll < 0.58:
				_plant_crust(add, _sponge_crust(rng, v), "encrusting_sponge", p, nrm, rng.randf_range(0.7, 1.15), yaw)
			elif roll < 0.66 and depth > 3.0:
				_plant_crust(add, _coralline(rng, v), "coralline_crust", p, nrm, rng.randf_range(0.7, 1.2), yaw)
			elif roll < 0.73 and depth < 14.0:
				_plant_crust(add, "barnacle_%d|barnacle" % v, "barnacle", p, nrm, rng.randf_range(0.8, 1.3), yaw)
			elif roll < 0.8 and depth < 30.0:
				_plant(add, "caulerpa_%d|caulerpa" % v, "caulerpa", p, nrm, rng.randf_range(0.8, 1.3), yaw)
			elif roll < 0.86 and depth < 35.0:
				_plant(add, "damicornis_%d|%s" % [v, "damicornis_cream" if rng.randf() < 0.55 else "damicornis_pink"], "damicornis", p, nrm, rng.randf_range(0.8, 1.2), yaw)
			elif roll < 0.9:
				_plant(add, "pencil_urchin_%d|urchin_pencil" % v, "pencil_urchin", p, nrm, rng.randf_range(0.85, 1.25), yaw)
			elif roll < 0.95 and depth < 45.0:
				_plant(add, "spondylus_%d|spondylus" % v, "spondylus", p, nrm, rng.randf_range(0.8, 1.3), yaw)
			else:
				_plant(add, _tubastraea(rng, v, depth), "tubastraea", p, nrm, rng.randf_range(0.8, 1.3), yaw)
		elif shade or nrm.y < -0.55:
			# under lips and overhangs: sun corals, encrusting sponges and fans hanging from the ceiling
			if roll < 0.52:
				_plant(add, _tubastraea(rng, v, depth), "tubastraea", p, nrm, rng.randf_range(0.9, 1.5), yaw)
			elif roll < 0.68:
				_plant_crust(add, _sponge_crust(rng, v), "encrusting_sponge", p, nrm, rng.randf_range(0.7, 1.15), yaw)
			elif roll < 0.82 and depth < 45.0:
				_plant(add, "spondylus_%d|spondylus" % v, "spondylus", p, nrm, rng.randf_range(0.8, 1.25), yaw)
			elif depth > 5.0:
				_plant(add, _sea_fan(rng, v), "sea_fan", p, nrm, rng.randf_range(0.7, 1.2), _fan_yaw(p, Vector3.UP, yaw), -1.0, 1.0)
	return true


## What lives on the rock where daylight hardly gets and no alga grows: sun corals in close
## groups on the walls and all over the roof, crusts of sponge, thorny oysters, black
## coral and fans where the daylight still reaches, urchins spending the day on the
## ledges, slipper lobsters holding on under the roof. The darker, the barer.
static func _dark_growth(add: Callable, rng: RandomNumberGenerator, p: Vector3, nrm: Vector3, depth: float, gloom: float) -> void:
	var yaw := rng.randf() * TAU
	var roll := rng.randf()
	var v := rng.randi() % 2
	if nrm.y > 0.55:
		if roll < 0.30:
			_plant(add, "pencil_urchin_%d|urchin_pencil" % v, "pencil_urchin", p, nrm, rng.randf_range(0.85, 1.25), yaw)
		elif roll < 0.46:
			_plant(add, "urchin_cluster_%d|urchin_black" % v, "urchin_cluster", p, nrm, rng.randf_range(0.6, 0.9), yaw)
		elif roll < 0.60:
			_plant(add, _bottom_animal(rng, 0.7), "sea_star", p, nrm, rng.randf_range(1.0, 1.4), yaw)
		elif roll < 0.72:
			_plant(add, "slipper_lobster|food", "slipper_lobster", p, nrm, rng.randf_range(0.85, 1.2), yaw)
		elif roll < 0.88:
			_plant_crust(add, _sponge_crust(rng, v), "encrusting_sponge", p, nrm, rng.randf_range(0.7, 1.15), yaw)
		return
	if rng.randf() < (gloom - 0.3) * 0.45:
		return
	if roll < 0.44:
		# a patch of sun corals: the first one and others close round it
		var t1 := nrm.cross(Vector3.RIGHT if absf(nrm.x) < 0.9 else Vector3.FORWARD).normalized()
		var t2 := nrm.cross(t1)
		for k in rng.randi_range(2, 5):
			var a := rng.randf() * TAU
			var q := p + (t1 * cos(a) + t2 * sin(a)) * rng.randf_range(0.26, 0.42) * sqrt(k)
			if k > 0:
				var t := Seabed.first_hit(q + nrm * 0.3, q - nrm * 0.3)
				if t < 0.0:
					continue
				q += nrm * (0.3 - 0.6 * t)
			_plant(add, _tubastraea(rng, rng.randi() % 2, depth), "tubastraea", q, nrm, rng.randf_range(0.8, 1.5), rng.randf() * TAU)
	elif roll < 0.68:
		_plant_crust(add, _sponge_crust(rng, v), "encrusting_sponge", p, nrm, rng.randf_range(0.8, 1.35), yaw)
	elif roll < 0.80 and depth < 45.0:
		_plant(add, "spondylus_%d|spondylus" % v, "spondylus", p, nrm, rng.randf_range(0.8, 1.3), yaw)
	elif roll < 0.88:
		_plant(add, "slipper_lobster|food", "slipper_lobster", p, nrm, rng.randf_range(0.85, 1.25), yaw)
	elif roll < 0.92:
		_plant(add, "sponge_%d|%s" % [v, "sponge_ochre" if v == 0 else "sponge_plum"], "sponge", p, nrm, rng.randf_range(0.4, 0.7), yaw)
	elif gloom < 0.7:
		if nrm.y > -0.3 and depth > 12.0 and rng.randf() < 0.5:
			_plant(add, _black_coral(rng, v), "black_coral", p, nrm, rng.randf_range(0.5, 0.8), yaw)
		else:
			_plant(add, _sea_fan(rng, v), "sea_fan", p, nrm, rng.randf_range(0.7, 1.2), _fan_yaw(p, nrm, yaw), -1.0, 1.0)


## The seabed at the foot of a rock: corals, sponges, urchins and grass
## in shallow water, sea fans, black coral and glowing anemones deeper.
static func _rock_skirt(job: Dictionary, e: Dictionary, rng: RandomNumberGenerator, add: Callable) -> bool:
	var c: Vector3 = (e["xf"] as Transform3D).origin
	var foot: float = e["foot"]
	var depth := -Seabed.ground_y(c.x, c.z)
	if depth < 1.6:
		return true
	var n := clampi(int(foot * TAU * 0.6), 2, 22)
	if e["kind"] == "landmark":
		n = 46
	var goal: int = job["placed"] + n
	var last: int = job["placed"]
	var misses := 0
	for si in n * 2:
		if job["placed"] >= goal or misses >= 10:
			break
		misses = 0 if job["placed"] > last else misses + 1
		last = job["placed"]
		if (si & 3) == 3 and not await _slice(job):
			return false
		var a := rng.randf() * TAU
		var d := foot * rng.randf_range(0.92, 1.5)
		var x := c.x + cos(a) * d
		var z := c.z + sin(a) * d
		var yaw := rng.randf() * TAU
		var v := rng.randi() % 2
		var roll := rng.randf()
		if depth < 28.0:
			if roll < 0.06:
				if rng.randf() < 0.6:
					_plant_ground(add, "codium_%d|codium" % v, "codium", x, z, rng.randf_range(0.9, 1.5), yaw)
				else:
					_plant_ground(add, "padina_%d|padina" % v, "padina", x, z, rng.randf_range(1.0, 1.6), yaw)
			elif roll < 0.12:
				_plant_ground(add, "caulerpa_%d|caulerpa" % v, "caulerpa", x, z, rng.randf_range(0.9, 1.4), yaw)
			elif roll < 0.15:
				_plant_ground(add, _bottom_animal(rng, 0.6), "sea_star", x, z, rng.randf_range(1.0, 1.5), yaw)
			elif roll < 0.27:
				var s := rng.randf_range(0.7, 1.3)
				_plant_ground(add, "reef_mound_%d|%s" % [v, "pavona_ochre" if v == 0 else "pavona_olive"], "reef_mound", x, z, s, yaw, s * rng.randf_range(0.85, 1.2))
			elif roll < 0.38:
				_plant_ground(add, _porites(rng, v), "porites", x, z, rng.randf_range(0.7, 1.3), yaw)
			elif roll < 0.47:
				# pencil urchins wander off the rock onto the sand at its foot
				var ux := c.x + cos(a) * foot * rng.randf_range(0.92, 1.1)
				var uz := c.z + sin(a) * foot * rng.randf_range(0.92, 1.1)
				_plant_ground(add, "pencil_urchin_%d|urchin_pencil" % v, "pencil_urchin", ux, uz, rng.randf_range(0.85, 1.25), yaw)
			elif roll < 0.57:
				var bc := _branching_coral(rng, v)
				_plant_ground(add, bc[0], bc[1], x, z, bc[2], yaw)
			elif roll < 0.65:
				_plant_ground(add, "sponge_%d|%s" % [v, "sponge_ochre" if v == 0 else "sponge_plum"], "sponge", x, z, rng.randf_range(0.7, 1.2), yaw)
			elif roll < 0.79:
				var dx := c.x + cos(a) * foot * rng.randf_range(0.92, 1.12)
				var dz := c.z + sin(a) * foot * rng.randf_range(0.92, 1.12)
				_plant_ground(add, "urchin_cluster_%d|urchin_black" % v, "urchin_cluster", dx, dz, rng.randf_range(0.8, 1.3), yaw)
			elif roll < 0.92:
				_plant_ground(add, "sargassum_%d|sargassum" % v, "sargassum", x, z, rng.randf_range(0.8, 1.2), yaw)
			else:
				_plant_ground(add, "anemone_%d|anemone_sun" % v, "anemone", x, z, rng.randf_range(0.65, 1.1), yaw)
		else:
			if roll < 0.4:
				_plant_ground(add, _sea_fan(rng, v), "sea_fan", x, z, rng.randf_range(0.9, 1.8), _fan_yaw(Vector3(x, 0.0, z), Vector3.UP, yaw))
			elif roll < 0.62:
				_plant_ground(add, _black_coral(rng, v), "black_coral", x, z, rng.randf_range(0.7, 1.2), yaw)
			elif roll < 0.8:
				_plant_ground(add, "sponge_%d|%s" % [v, "sponge_ochre" if v == 0 else "sponge_plum"], "sponge", x, z, rng.randf_range(0.8, 1.3), yaw)
			else:
				_plant_ground(add, "anemone_%d|anemone_deep" % v, "anemone", x, z, rng.randf_range(0.8, 1.6), yaw)
	return true


## Populates the chunk's flora, every plant anchored on the exact surface it
## grows from (Seabed): life on and around the rocks, sunlit algae meadows,
## sea-palm forests whose canopy stays under the surface, and deep sea fans,
## black coral, glowing anemones and crystals.
static func _populate_reef_flora(job: Dictionary, m: Dictionary, rng: RandomNumberGenerator, rp: Callable, rocks: Array) -> void:
	var mats: Dictionary = m["mats"]
	var buckets := {}
	var spots := {}
	job["placed"] = 0
	# add(bkey, xf, probe): places a plant when it fits; with probe, only asks
	# (cheaply, before the surface tests) whether another plant stands there
	var add := func(bkey: String, xf: Transform3D, probe: bool) -> bool:
		if probe:
			return not _crowded(spots, bkey.get_slice("|", 0), xf)
		if xf.origin.y > -0.8 or _is_cleared(xf.origin) or Caves.rim_distance(xf.origin.x, xf.origin.z) < CAVE_RIM or not Camano.clear(xf.origin.x, xf.origin.z, 0.0) \
				or _before_door(bkey.get_slice("|", 0), xf) or not _fits(spots, bkey.get_slice("|", 0), xf):
			return false
		if not buckets.has(bkey):
			buckets[bkey] = []
		buckets[bkey].append(xf)
		job["placed"] += 1
		return true

	# --- 1. life on the rocks and at their feet
	var of_dens := RandomNumberGenerator.new()
	of_dens.seed = rng.seed + 1
	for dens: bool in [false, true]:
		for e: Dictionary in rocks:
			if e["kind"] == "rubble" or (e["kind"] == "den") != dens:
				continue
			var own := of_dens if dens else rng
			if int(e.get("probe", -1)) >= 0 and not await _colonize_rock(job, e, own, add):
				return
			if not await _rock_skirt(job, e, own, add):
				return
			if not await _slice(job):
				return

	# --- 2. sunlit algae meadows on sand and rubble (Caulerpa, turf, Sargassum beds,
	#     Codium and Padina): clumps that gather where Seabed.eco_field is high,
	#     wider and fuller there, into whole meadows thinning out at their edges;
	#     none in the sand clearings. Each candidate stays with the square of the
	#     field (a quarter of them over the whole seabed), so the seabed holds about
	#     as many clumps as before, four times denser in the heart of the meadows.
	for _m in _count(rng, 2200):
		if not await _slice(job):
			return
		var p: Vector2 = rp.call()
		var eco := Seabed.eco_field(p.x, p.y)
		if rng.randf() >= eco * eco:
			continue
		var h := Terrain.height_at(p.x, p.y)
		if h > -1.5 or h < -30.0 or Terrain.normal_at(p.x, p.y).y < 0.7:
			continue
		var sargassum_bed := _patch_field(p.x, p.y, 0.11, 9.1) > 0.25
		var spread := 2.2 + 2.0 * eco
		var want := rng.randi_range(4, 6) + int(eco * 4.0)
		var goal: int = job["placed"] + want
		if Terrain.lava_field(p.x, p.y) < 0.35:
			# loose sand: only Caulerpa creeps over it, in close carpets
			if rng.randf() < 0.5:
				for _cl in want * 2:
					if job["placed"] >= goal:
						break
					var a := rng.randf() * TAU
					var d := sqrt(rng.randf()) * 1.7
					_plant_ground(add, "caulerpa_%d|caulerpa" % (rng.randi() % 2), "caulerpa", p.x + cos(a) * d, p.y + sin(a) * d,
							rng.randf_range(0.9, 1.5), rng.randf() * TAU)
			continue
		for _cl in want * 2:
			if job["placed"] >= goal:
				break
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.0, spread)
			var gx := p.x + cos(a) * d
			var gz := p.y + sin(a) * d
			var s := rng.randf_range(1.0, 1.8) * (1.1 - d / spread * 0.3)
			var v := rng.randi() % 2
			var r := rng.randf()
			if sargassum_bed and r < 0.5:
				_plant_ground(add, "sargassum_%d|sargassum" % v, "sargassum", gx, gz, rng.randf_range(0.85, 1.3), rng.randf() * TAU)
			elif r < 0.18:
				_plant_ground(add, "caulerpa_%d|caulerpa" % v, "caulerpa", gx, gz, s * 0.9, rng.randf() * TAU)
			elif r < 0.52:
				_plant_ground(add, "rock_algae_turf_%d|%s" % [v, "algae_turf_green" if v == 0 else "algae_turf_olive"], "rock_algae_turf", gx, gz, s * 0.8, rng.randf() * TAU, s * 0.8 * rng.randf_range(0.8, 1.2))
			elif r < 0.70:
				_plant_ground(add, "sargassum_%d|sargassum" % v, "sargassum", gx, gz, rng.randf_range(0.8, 1.2), rng.randf() * TAU)
			elif r < 0.83:
				_plant_ground(add, "codium_%d|codium" % v, "codium", gx, gz, rng.randf_range(0.9, 1.5), rng.randf() * TAU)
			else:
				_plant_ground(add, "padina_%d|padina" % v, "padina", gx, gz, rng.randf_range(1.0, 1.7), rng.randf() * TAU)
		# now and then a sun anemone or a coral head in the meadow (the corals
		# keep mostly to the rocks)
		want = rng.randi_range(0, 2)
		goal = job["placed"] + want
		for _an in want * 2:
			if job["placed"] >= goal:
				break
			var ax := p.x + rng.randf_range(-2.2, 2.2)
			var az := p.y + rng.randf_range(-2.2, 2.2)
			var v := rng.randi() % 2
			var roll := rng.randf()
			var yaw := rng.randf() * TAU
			if roll < 0.3:
				_plant_ground(add, "anemone_%d|anemone_sun" % v, "anemone", ax, az, rng.randf_range(0.65, 1.1), yaw)
			elif roll < 0.5:
				_plant_ground(add, "reef_mound_%d|%s" % [v, "pavona_ochre" if v == 0 else "pavona_olive"], "reef_mound", ax, az, rng.randf_range(0.7, 1.3), yaw)
			elif roll < 0.7:
				var bc := _branching_coral(rng, v)
				_plant_ground(add, bc[0], bc[1], ax, az, bc[2], yaw)
			else:
				_plant_ground(add, _porites(rng, v), "porites", ax, az, rng.randf_range(0.6, 1.0), yaw)

	# --- 2b. gardens on the old lava flows (Terrain.lava_field), all over the archipelago:
	#     small groups of whatever holds on to rock at that depth
	for _g in _count(rng, 3400):
		if not await _slice(job):
			return
		var p: Vector2 = rp.call()
		if rng.randf() >= Terrain.lava_field(p.x, p.y):
			continue
		var h := Terrain.height_at(p.x, p.y)
		if h > -1.6 or h < -95.0:
			continue
		var want := rng.randi_range(3, 6)
		var goal: int = job["placed"] + want
		for _cl in want * 2:
			if job["placed"] >= goal:
				break
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.0, 2.6)
			_lava_growth(add, rng, p.x + cos(a) * d, p.y + sin(a) * d, -h)

	# --- 3. sea-palm forests (Eisenia galapagensis): dense stands, Sargassum and
	#     Caulerpa between them, in the dense zones (Seabed.eco_field, kept like the
	#     meadows) where a broad patch field makes forests of them
	for _b in _count(rng, 2300):
		if not await _slice(job):
			return
		var p: Vector2 = rp.call()
		var eco := Seabed.eco_field(p.x, p.y)
		if p.length() < 9.0 or rng.randf() >= eco * eco or _patch_field(p.x, p.y, 0.042, 7.2) < 0.0:
			continue
		var h := Terrain.height_at(p.x, p.y)
		if h > -6.0 or h < -36.0 or Terrain.normal_at(p.x, p.y).y < 0.76 or Terrain.lava_field(p.x, p.y) < 0.3:
			continue   # their holdfasts need rock
		var want := rng.randi_range(7, 12)
		var goal: int = job["placed"] + want
		for _st in want * 2:
			if job["placed"] >= goal:
				break
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.0, 2.6)
			var kx := p.x + cos(a) * d
			var kz := p.y + sin(a) * d
			_plant_ground(add, "eisenia_%d|eisenia" % (rng.randi() % 2), "eisenia", kx, kz, rng.randf_range(0.9, 1.3), rng.randf() * TAU, rng.randf_range(0.85, 1.25))
		# Sargassum and Caulerpa in the understorey
		for _u in rng.randi_range(2, 4):
			var ux := p.x + rng.randf_range(-3.0, 3.0)
			var uz := p.y + rng.randf_range(-3.0, 3.0)
			var uv := rng.randi() % 2
			if rng.randf() < 0.6:
				_plant_ground(add, "sargassum_%d|sargassum" % uv, "sargassum", ux, uz, rng.randf_range(0.8, 1.2), rng.randf() * TAU)
			else:
				_plant_ground(add, "caulerpa_%d|caulerpa" % uv, "caulerpa", ux, uz, rng.randf_range(1.0, 1.5), rng.randf() * TAU)

	# --- 4. deep thickets of sea fans and black coral and beds of glowing anemones,
	#     gathered like the meadows (Seabed.eco_field: as many as before, in groups of
	#     three to five), and abyssal crystals
	for _t in _count(rng, 420):
		if not await _slice(job):
			return
		var p: Vector2 = rp.call()
		var eco := Seabed.eco_field(p.x, p.y)
		if rng.randf() >= eco * eco:
			continue
		var h := Terrain.height_at(p.x, p.y)
		if h > -16.0 or h < -95.0 or (Terrain.lava_field(p.x, p.y) < 0.3 and rng.randf() < 0.75):
			continue
		for _f in rng.randi_range(3, 5):
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.0, 4.0)
			var v := rng.randi() % 2
			if rng.randf() < 0.62:
				_plant_ground(add, _sea_fan(rng, v), "sea_fan", p.x + cos(a) * d, p.y + sin(a) * d, rng.randf_range(0.9, 2.0), _fan_yaw(Vector3(p.x, 0.0, p.y), Vector3.UP, rng.randf() * TAU))
			else:
				_plant_ground(add, _black_coral(rng, v), "black_coral", p.x + cos(a) * d, p.y + sin(a) * d, rng.randf_range(0.7, 1.3), rng.randf() * TAU)
	for _ab in _count(rng, 320):
		if not await _slice(job):
			return
		var p: Vector2 = rp.call()
		var h := Terrain.height_at(p.x, p.y)
		var vent := h < -5.0 and Terrain.vent_factor(p.x, p.y) > 0.35
		var eco := Seabed.eco_field(p.x, p.y)
		# the vents keep their glow whatever the field says (as many as before there)
		if not (h < -45.0 or vent) or rng.randf() >= maxf(eco * eco, 0.25 if vent else 0.0):
			continue
		for _an in rng.randi_range(3, 5):
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.0, 3.0)
			_plant_ground(add, "anemone_%d|anemone_deep" % (rng.randi() % 2), "anemone", p.x + cos(a) * d, p.y + sin(a) * d, rng.randf_range(0.8, 1.75), rng.randf() * TAU)

	# --- 5. the open sand: gardens of eels in the clearings, a sea star or a sea cucumber
	#     crossing it now and then
	if not await _eel_garden(job, rng, rp, add):
		return
	for _i in _count(rng, 330):
		var p: Vector2 = rp.call()
		var h := Terrain.height_at(p.x, p.y)
		if h < -2.5 and h > -70.0:
			_plant_ground(add, _bottom_animal(rng, 0.62, 1), "sea_star", p.x, p.y, rng.randf_range(1.0, 1.7), rng.randf() * TAU)

	var crystals := []
	for _i in _count(rng, 180):
		if not await _slice(job):
			return
		var p: Vector2 = rp.call()
		if Terrain.height_at(p.x, p.y) >= -80.0 or is_blocked(p.x, p.y, 0.7):
			continue
		var anc := Seabed.ground_anchor(p.x, p.y, 0.6, 0.3, 2.0, 0.3)
		if anc.is_empty() or _is_cleared(anc["pos"]):
			continue
		crystals.append(Transform3D(Seabed.basis_up(anc["up"], rng.randf() * TAU, rng.randf_range(0.8, 2.5)), anc["pos"]))
	var chunk: Node3D = job["chunk"]
	_emit_multimesh(chunk, m["deep_crystal"], null, crystals, 85.0, false)
	if not crystals.is_empty():
		buckets["deep_crystal|"] = crystals
	# what can be eaten is not decor (SeaFood)
	job["lobsters"] = buckets.get("slipper_lobster|food", [])
	job["spots"] = spots
	buckets.erase("slipper_lobster|food")
	if not await _embody(chunk, buckets, m, _slice.bind(job)):
		return
	job["corals"] = _solid_boxes(buckets, m)
	job["tall"] = _tall_ones(buckets, m)
	buckets.erase("deep_crystal|")

	# --- one MultiMesh per mesh and material (visibility ranges by size; only the sea palms cast shadows)
	for bkey: String in buckets:
		if not await _slice(job):
			return
		var mesh_id := bkey.get_slice("|", 0)
		_emit_multimesh(chunk, m.get(mesh_id), mats.get(bkey.get_slice("|", 1)), buckets[bkey], reach_of(bkey), mesh_id.begins_with("eisenia"))


## How far off (m) the plants and animals of a bucket are drawn, by their size.
static func reach_of(bkey: String) -> float:
	var mesh_id := bkey.get_slice("|", 0)
	var is_micro := mesh_id.begins_with("sea_star_") or mesh_id.begins_with("sea_cucumber_") or mesh_id.begins_with("garden_eel") or mesh_id.begins_with("urchin_") or mesh_id.begins_with("pencil_urchin") or mesh_id.begins_with("barnacle") or mesh_id.begins_with("spondylus") or mesh_id.begins_with("anemone_") or mesh_id.begins_with("tubastraea_")
	var is_algae_cutout := mesh_id.begins_with("rock_algae_turf") or mesh_id.begins_with("caulerpa") or mesh_id.begins_with("padina")
	var is_grass := mesh_id.begins_with("codium") or is_algae_cutout
	var is_low_coral := mesh_id.begins_with("coralline_") or mesh_id.begins_with("encrusting_") or mesh_id.begins_with("porites_") or mesh_id.begins_with("pocillopora_") or mesh_id.begins_with("damicornis_")
	var is_palm := mesh_id.begins_with("eisenia")
	return 32.0 if is_algae_cutout else (36.0 if is_micro else (38.0 if is_grass else (48.0 if is_low_coral else (70.0 if is_palm else (46.0 if mesh_id.begins_with("sargassum") else 60.0)))))


## Bucket key of a sea star (share of them `stars`) or a sea cucumber; only_star
## picks the kind of star: 0 Nidorellia, 1 Pentaceraster, -1 either.
static func _bottom_animal(rng: RandomNumberGenerator, stars: float, only_star := -1) -> String:
	if rng.randf() < stars:
		var kind := only_star if only_star >= 0 else rng.randi() % 2
		return "sea_star_%d|sea_star_%d" % [kind, kind]
	return "sea_cucumber_%d|sea_cucumber" % (rng.randi() % 2)


## One plant or animal of the lava flows at (x, z), as its depth has them.
static func _lava_growth(add: Callable, rng: RandomNumberGenerator, x: float, z: float, depth: float) -> void:
	var v := rng.randi() % 2
	var yaw := rng.randf() * TAU
	var roll := rng.randf()
	if depth < 14.0:
		# sunlit: algae above all, grazed by pencil urchins, coral heads between them
		if roll < 0.20:
			var s := rng.randf_range(0.7, 1.3)
			_plant_ground(add, "rock_algae_turf_%d|%s" % [v, "algae_turf_green" if v == 0 else "algae_turf_olive"], "rock_algae_turf", x, z, s, yaw, s * rng.randf_range(0.8, 1.2))
		elif roll < 0.36:
			_plant_ground(add, "padina_%d|padina" % v, "padina", x, z, rng.randf_range(1.0, 1.8), yaw)
		elif roll < 0.46:
			_plant_ground(add, "codium_%d|codium" % v, "codium", x, z, rng.randf_range(0.9, 1.6), yaw)
		elif roll < 0.58:
			_plant_ground(add, "sargassum_%d|sargassum" % v, "sargassum", x, z, rng.randf_range(0.7, 1.2), yaw)
		elif roll < 0.74:
			_plant_ground(add, "pencil_urchin_%d|urchin_pencil" % v, "pencil_urchin", x, z, rng.randf_range(0.85, 1.3), yaw)
		elif roll < 0.84:
			var bc := _branching_coral(rng, v)
			_plant_ground(add, bc[0], bc[1], x, z, bc[2], yaw)
		elif roll < 0.91:
			_plant_ground(add, _porites(rng, v), "porites", x, z, rng.randf_range(0.5, 1.1), yaw)
		elif roll < 0.96:
			_plant_ground(add, "anemone_%d|anemone_sun" % v, "anemone", x, z, rng.randf_range(0.6, 1.0), yaw)
		else:
			_plant_ground(add, _bottom_animal(rng, 0.75), "sea_star", x, z, rng.randf_range(1.0, 1.6), yaw)
	elif depth < 34.0:
		if roll < 0.12:
			var s := rng.randf_range(0.6, 1.1)
			_plant_ground(add, "rock_algae_turf_%d|algae_turf_olive" % v, "rock_algae_turf", x, z, s, yaw)
		elif roll < 0.20:
			_plant_ground(add, "codium_%d|codium" % v, "codium", x, z, rng.randf_range(0.9, 1.5), yaw)
		elif roll < 0.38:
			_plant_ground(add, _sea_fan(rng, v), "sea_fan", x, z, rng.randf_range(0.7, 1.5), _fan_yaw(Vector3(x, 0.0, z), Vector3.UP, yaw))
		elif roll < 0.50:
			_plant_ground(add, "sponge_%d|%s" % [v, "sponge_ochre" if v == 0 else "sponge_plum"], "sponge", x, z, rng.randf_range(0.5, 1.0), yaw)
		elif roll < 0.62:
			var bc := _branching_coral(rng, v)
			_plant_ground(add, bc[0], bc[1], x, z, bc[2], yaw)
		elif roll < 0.70:
			_plant_ground(add, _porites(rng, v), "porites", x, z, rng.randf_range(0.6, 1.2), yaw)
		elif roll < 0.76:
			_plant_ground(add, "reef_mound_%d|%s" % [v, "pavona_ochre" if v == 0 else "pavona_olive"], "reef_mound", x, z, rng.randf_range(0.6, 1.1), yaw)
		elif roll < 0.88:
			_plant_ground(add, "pencil_urchin_%d|urchin_pencil" % v, "pencil_urchin", x, z, rng.randf_range(0.85, 1.3), yaw)
		elif roll < 0.93:
			_plant_ground(add, "anemone_%d|anemone_sun" % v, "anemone", x, z, rng.randf_range(0.6, 1.1), yaw)
		else:
			_plant_ground(add, _bottom_animal(rng, 0.75), "sea_star", x, z, rng.randf_range(1.0, 1.7), yaw)
	else:
		if roll < 0.42:
			_plant_ground(add, _sea_fan(rng, v), "sea_fan", x, z, rng.randf_range(0.8, 1.8), _fan_yaw(Vector3(x, 0.0, z), Vector3.UP, yaw))
		elif roll < 0.64:
			_plant_ground(add, _black_coral(rng, v), "black_coral", x, z, rng.randf_range(0.6, 1.2), yaw)
		elif roll < 0.86:
			_plant_ground(add, "sponge_%d|%s" % [v, "sponge_ochre" if v == 0 else "sponge_plum"], "sponge", x, z, rng.randf_range(0.5, 1.1), yaw)
		else:
			_plant_ground(add, _bottom_animal(rng, 0.8, 1), "sea_star", x, z, rng.randf_range(1.0, 1.8), yaw)


## A garden of eels on the open sand of about half the chunks: a few dozen, each
## in its own burrow, all facing the current that brings their food.
static func _eel_garden(job: Dictionary, rng: RandomNumberGenerator, rp: Callable, add: Callable) -> bool:
	if rng.randf() < 0.45:
		return true
	for _try in 14:
		if not await _slice(job):
			return false
		var c: Vector2 = rp.call()
		var h := Terrain.height_at(c.x, c.y)
		if h > -8.0 or h < -36.0 or c.length() < 20.0 or Terrain.lava_field(c.x, c.y) > 0.02 or Seabed.eco_field(c.x, c.y) > 0.35:
			continue
		if Terrain.normal_at(c.x, c.y).y < 0.88:
			continue
		var r := rng.randf_range(3.5, 6.5)
		var burrows: Array[Vector2] = []
		for k in int(r * r * 1.9):
			if (k & 7) == 7 and not await _slice(job):
				return false
			var a := rng.randf() * TAU
			var q := c + Vector2(cos(a), sin(a) * 0.75) * r * sqrt(rng.randf())
			var free := true
			for b: Vector2 in burrows:
				if b.distance_squared_to(q) < 0.12:
					free = false
					break
			if free and Terrain.lava_field(q.x, q.y) < 0.1:
				burrows.append(q)
				_plant_ground(add, "garden_eel_%d|garden_eel" % (rng.randi() % 2), "garden_eel", q.x, q.y,
						rng.randf_range(0.85, 1.35), PI + rng.randf_range(-0.35, 0.35))
		return true
	return true


# ------------------------------------------------------------------ resident fish

## The fish that live round the rocks of a chunk, in small groups that circle over
## and beside them (fauna.gdshader, roam: no script runs for them):
## [Fauna id, how many (min, max), radius of their round, metres over the rock,
## speed m/s, how often, deepest water]
const RESIDENTS := [
	["angelfish", 1, 3, 1.2, 2.6, 0.5, 1.6, 0.45, 0.30, 45.0],
	["moorish_idol", 2, 4, 1.2, 2.4, 0.5, 1.8, 0.45, 0.18, 40.0],
	["parrotfish", 2, 4, 1.6, 3.2, 0.5, 1.5, 0.55, 0.16, 30.0],
	["surgeonfish", 5, 12, 1.8, 3.4, 0.6, 2.0, 0.60, 0.16, 26.0],
	["creolefish", 8, 18, 1.4, 3.0, 1.4, 3.4, 0.60, 0.20, 70.0],
]


static func _resident_fish(job: Dictionary, rng: RandomNumberGenerator, rocks: Array) -> bool:
	var groups := {}      # RESIDENTS index -> [transforms, custom data]
	var homes := rocks.filter(func(e: Dictionary) -> bool: return e["kind"] != "rubble" and float(e["foot"]) > 0.9)
	for _i in mini(homes.size(), 9):
		if not await _slice(job):
			return false
		var e: Dictionary = homes[rng.randi() % homes.size()]
		var at: Vector3 = (e["xf"] as Transform3D).origin
		var roll := rng.randf()
		var ki := 0
		while ki < RESIDENTS.size() - 1 and roll >= float(RESIDENTS[ki][8]):
			roll -= float(RESIDENTS[ki][8])
			ki += 1
		var k: Array = RESIDENTS[ki]
		var r := rng.randf_range(k[3], k[4])
		var a := rng.randf() * TAU
		var c := Vector3(at.x + cos(a) * float(e["foot"]) * rng.randf_range(0.2, 1.1), 0.0, at.z + sin(a) * float(e["foot"]) * rng.randf_range(0.2, 1.1))
		var under := Seabed.ground_y(c.x, c.z)
		if -under > float(k[9]) or under > -3.0:
			continue
		var top := Seabed.rock_below(c.x, c.z, under + 14.0, under)
		var y := maxf(under, (top["position"] as Vector3).y if not top.is_empty() else under)
		c.y = y + rng.randf_range(k[5], k[6])
		if c.y > -1.6 or not _round_free(c, r, job.get("corals", [])) or Formations.shade(c) > 0.3:
			continue
		if not groups.has(ki):
			groups[ki] = [[], []]
		_ring_of_fish(groups[ki], rng, c, r, rng.randi_range(k[1], k[2]), k[7])
	for ki: int in groups:
		_emit_residents(job, RESIDENTS[ki][0], groups[ki])
	return true


## Adds n fish to group [transforms, custom data], on a round of radius r about c.
static func _ring_of_fish(group: Array, rng: RandomNumberGenerator, c: Vector3, r: float, n: int, speed: float) -> void:
	var way := 1.0 if rng.randf() < 0.5 else -1.0
	var first := rng.randf()
	for j in n:
		# strung out along the round, a little inside or outside of each other's track
		var place := fposmod(first + (j + rng.randf() * 0.7) * minf(0.11, 0.7 / n), 1.0)
		var t := Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(0.8, 1.2)), c + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.35, 0.35), rng.randf_range(-0.3, 0.3)))
		group[0].append(t)
		group[1].append(Color(r * rng.randf_range(0.82, 1.1), way * speed * rng.randf_range(0.92, 1.08), place, rng.randf_range(0.1, 0.35)))


static func _emit_residents(job: Dictionary, id: String, group: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = Fauna.mesh(id)
	mm.instance_count = (group[0] as Array).size()
	for i in mm.instance_count:
		mm.set_instance_transform(i, group[0][i])
		mm.set_instance_custom_data(i, group[1][i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Residents_" + id
	mmi.multimesh = mm
	mmi.material_override = Fauna.roaming(id)
	mmi.extra_cull_margin = 5.0
	mmi.visibility_range_end = 48.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(job["chunk"] as Node3D).add_child(mmi)


## Who spends the day in the shade of a ledge or a lava tube: soldierfish hanging in
## groups, whitetip reef sharks asleep on the sand (CaveShark), and some minerals in the
## hollows along the walls.
static func _shelter_fauna(job: Dictionary, rng: RandomNumberGenerator, rocks: Array) -> bool:
	for e: Dictionary in rocks:
		var c: Dictionary = Formations.SHELTERS.get(e["id"], {})
		if c.is_empty() or int(e.get("probe", -1)) < 0:
			continue
		var vaults: Array = Formations.rooms(e)
		# soldierfish, in every other room or so
		var shoal := [[], []]
		var groups := rng.randi_range(2, 4)
		for _i in 14:
			if groups <= 0:
				break
			if not await _slice(job):
				return false
			var v: Vector4 = vaults[rng.randi() % vaults.size()][0]
			var r := rng.randf_range(0.5, 1.3)
			var at := Vector3(v.x, 0.0, v.z) + Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * maxf(v.w - r - 1.0, 0.3)
			var under := Seabed.ground_y(at.x, at.z)
			var roof := Seabed.first_hit(Vector3(at.x, under + 0.3, at.z), Vector3(at.x, under + 8.3, at.z))
			if roof < 0.0:
				continue
			at.y = under + lerpf(0.9, maxf(roof * 8.0 - 0.6, 0.9), rng.randf_range(0.2, 0.75))
			if Formations.shade_in(e, at) > 0.35 and _round_free(at, r, job.get("corals", [])):
				_ring_of_fish(shoal, rng, at, r, rng.randi_range(5, 11), 0.22)
				groups -= 1
		if not (shoal[0] as Array).is_empty():
			_emit_residents(job, "soldierfish", shoal)
		if not await _resting_sharks(job, rng, e, c):
			return false
		if Game.instance and not e.has("stocked"):
			e["stocked"] = true
			var left := rng.randi_range(3, 5)
			for _i in 40:
				if left <= 0:
					break
				if not await _slice(job):
					return false
				var q := Formations.floor_spot(e, rng, 0.62, 1.12)
				if not q.is_finite() or Formations.shade(Vector3(q.x, Seabed.ground_y(q.x, q.y) + 0.5, q.y)) < 0.35:
					continue
				var spot := Seabed.ground_anchor(q.x, q.y, 0.42, 0.6, 1.2, 0.0)
				if spot.is_empty() or not Game.instance.free_of_ore(spot["pos"], 1.6):
					continue
				var roll := rng.randf()
				Game.instance.place_ore("quartz" if roll < 0.45 else ("copper" if roll < 0.75 else "titanium"),
						Transform3D(Seabed.basis_up(spot["up"], rng.randf() * TAU, 1.0), spot["pos"]))
				left -= 1
	return true


## The whitetips under a formation: up to three lying on its sand, side by side now and then,
## one of them out on its rounds already.
static func _resting_sharks(job: Dictionary, rng: RandomNumberGenerator, e: Dictionary, c: Dictionary) -> bool:
	var want: int = [0, 1, 1, 2, 2, 3][rng.randi() % 6]
	var way: Array = (c["way"] as Array).map(func(w: Array) -> Vector3: return (e["xf"] as Transform3D) * Vector3(w[0], w[1], w[2]))
	var beds: Array[Vector3] = []
	for _i in 60:
		if beds.size() >= want:
			break
		if not await _slice(job):
			return false
		var q := Formations.floor_spot(e, rng, 0.0, 0.85)
		if not q.is_finite():
			break
		var at := Vector3(q.x, Seabed.ground_y(q.x, q.y), q.y)
		if Formations.shade(at + Vector3.UP * 0.5) < 0.25 or Terrain.normal_at(q.x, q.y).y < 0.95:
			continue
		if beds.any(func(b: Vector3) -> bool: return b.distance_to(at) < 0.95):
			continue
		var up := Terrain.normal_at(q.x, q.y)
		var yaw := rng.randf() * TAU
		var bed := Transform3D(Seabed.basis_up(up, yaw, rng.randf_range(0.85, 1.12)), at + up * 0.10)
		# its whole length on the sand, water over it and round it
		var free := true
		for z: float in [-0.95, -0.5, 0.0, 0.5, 0.95]:
			for x: float in [-0.35, 0.35]:
				if Seabed.solid(bed * Vector3(x, 0.10, z)) or Seabed.solid(bed * Vector3(x, 0.8, z)):
					free = false
		if not free:
			continue
		beds.append(at)
		var shark := CaveShark.new()
		(job["chunk"] as Node3D).add_child(shark)
		var cruising := beds.size() == 3 or (beds.size() == 1 and rng.randf() < 0.3)
		shark.setup(Fauna.mesh("whitetip"), bed, [], rng.randi())
		for other in 9:
			if not await _slice(job):
				return false
			# without a way out clear of the boulders and corals before the ledge it stays where it is
			shark.chart(way if other < 8 else [], cruising, Vector4.ZERO, other)
			if other == 8 or _way_clear(shark, job.get("corals", [])):
				break
	return true


## Whether a whitetip gets along its whole way without touching rock or coral.
static func _way_clear(shark: CaveShark, corals: Array) -> bool:
	for leg in shark.legs():
		var near := corals.filter(func(e: Array) -> bool:
			var own: Transform3D = e[0]
			var reach := (e[1] as AABB).get_longest_axis_size() + 0.8 * own.basis.get_scale().x
			for i in range(0, leg.size(), 2):
				if (own * leg[i]).length() < reach + 1.1 * own.basis.get_scale().x:
					return true
			return false)
		for i in range(1, leg.size()):
			var a := leg[i - 1]
			var b := leg[i]
			var side := (b - a).cross(Vector3.UP).normalized() * 0.32
			for o: Vector3 in [Vector3.ZERO, side, -side, Vector3.DOWN * 0.3, Vector3.UP * 0.25]:
				if Seabed.first_hit(a + o, b + o) >= 0.0:
					return false
			for e: Array in near:
				var own: Transform3D = e[0]
				if (e[1] as AABB).grow(0.25 * own.basis.get_scale().x).intersects_segment(own * a, own * b):
					return false
	return true


## Water all along a fish's round of radius r about c (its oval, 24% wider at most), with
## none of the corals (_solid_boxes) in the way.
static func _round_free(c: Vector3, r: float, corals: Array) -> bool:
	var pts := PackedVector3Array()
	for i in 10:
		var a := i * TAU / 10.0
		var d := Vector3(cos(a), 0.0, sin(a) * 0.8)
		pts.append_array([c + d * r * 1.35, c + d * r * 0.8 + Vector3.DOWN * 0.45])
	for q in pts:
		if q.y > -1.0 or Seabed.solid(q):
			return false
	for e: Array in corals:
		var own: Transform3D = e[0]
		var box: AABB = e[1]
		var k := own.basis.get_scale().x         # 1 / its size
		if box.get_center().distance_to(own * c) > 0.5 * box.size.length() + (r * 1.35 + 0.5) * k:
			continue
		box = box.grow(0.12 * k)
		for q in pts:
			if box.has_point(own * q):
				return false
	return true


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


## Random sea point around a centre, at least min_depth deep.
static func sea_point(rng: RandomNumberGenerator, center: Vector2, r: float, min_depth := 8.0) -> Vector2:
	var p := center
	for i in 30:
		p = center + Vector2(rng.randf_range(-r, r), rng.randf_range(-r, r))
		if Terrain.height_at(p.x, p.y) < -min_depth:
			return p
	return center


## A place for a school of the reef: of a dozen round center, the one with most life and lava
## about it, in water no deeper than `deepest`, and not where another school is at home.
static func reef_point(rng: RandomNumberGenerator, center: Vector2, r: float, deepest: float) -> Vector2:
	var best := center
	var most := -INF
	for i in 12:
		var p := sea_point(rng, center, r, 5.0)
		var h := Terrain.height_at(p.x, p.y)
		var score := Seabed.eco_field(p.x, p.y) + 0.6 * Terrain.lava_field(p.x, p.y) + 0.4 * rng.randf() - maxf(0.0, -h - deepest) * 0.15
		for s in FishSchool.all:
			score -= 0.6 * maxf(0.0, 1.0 - Vector2(s.anchor.x - p.x, s.anchor.z - p.y).length() / 24.0)
		if score > most:
			most = score
			best = p
	return best


## The schools of the reef: [kind, how many fish (min, max), how far it reaches from its
## middle (m), how many there are at the dive site, the deepest water it lives in (m)]
const SCHOOLS := {
	"surgeonfish": [30, 60, Vector3(3.4, 0.8, 3.4), 5, 22.0],
	"angelfish": [2, 5, Vector3(1.8, 0.5, 1.8), 8, 30.0],
	"moorish_idol": [2, 6, Vector3(1.6, 0.5, 1.6), 7, 30.0],
	"parrotfish": [3, 8, Vector3(2.4, 0.6, 2.4), 6, 22.0],
	"snapper": [22, 45, Vector3(2.4, 0.9, 2.4), 9, 28.0],
	"salema": [80, 130, Vector3(2.6, 1.0, 2.6), 6, 20.0],
	"creolefish": [25, 45, Vector3(3.8, 1.3, 3.8), 6, 40.0],
	"sergeant": [14, 34, Vector3(2.8, 1.3, 2.8), 0, 11.0],       # (these are placed after all the others, see _fish)
	"rainbow_wrasse": [24, 46, Vector3(1.7, 0.45, 1.7), 0, 14.0],
	"barberfish": [7, 20, Vector3(1.7, 0.7, 1.7), 0, 32.0],
	"yellow_snapper": [10, 26, Vector3(2.3, 0.7, 2.3), 0, 30.0],
	"grunt": [35, 70, Vector3(2.6, 0.7, 2.6), 0, 12.0],
	"white_salema": [60, 100, Vector3(2.5, 1.1, 2.5), 0, 14.0],
	"burrito": [18, 36, Vector3(2.5, 0.8, 2.5), 0, 15.0],
	"mullet": [26, 46, Vector3(2.8, 0.45, 2.8), 0, 6.0],
	"trevally": [180, 230, Vector3(3.6, 2.1, 3.6), 0, 30.0],
	"black_jack": [3, 6, Vector3(2.4, 0.8, 2.4), 0, 80.0],
	"barracuda": [190, 235, Vector3(2.2, 3.4, 2.2), 0, 40.0],
	"tuna": [9, 17, Vector3(3.0, 1.2, 3.0), 0, 255.0],
	"devil_ray": [38, 54, Vector3(2.75, 0.95, 2.75), 0, 60.0],          # (their shape: RaySchool)
	"cownose_ray": [13, 24, Vector3(1.75, 0.3, 1.75), 0, 13.0],
}
## The islands with towers of barracudas, and those of the cold west where the giant sunfish are
const TOWERS := ["Roca Redonda", "Bartolomé", "Darwin", "Wolf", "Santa Cruz", "Floreana", "Española", "Marchena"]
const SUNFISH := {"Isabela": [2, 3], "Fernandina": [2, 3], "Floreana": [3], "Pinta": [2]}        # at which of their spots


static func _fish(root: Node3D, rng: RandomNumberGenerator) -> void:
	# the dive site: rich and busy
	for kind: String in SCHOOLS:
		for i in int(SCHOOLS[kind][3]):
			_school(root, rng, kind, reef_point(rng, Vector2.ZERO, 160.0, SCHOOLS[kind][4]))
	var schools: Array[Vector2] = []
	for n: int in [9, 6]:
		# the hammerheads by the deep water, one school well away from the other
		var at := sea_point(rng, Vector2.ZERO, 170.0, 25.0)
		for i in 20:
			if not schools.any(func(q: Vector2) -> bool: return q.distance_to(at) < 130.0):
				break
			at = sea_point(rng, Vector2.ZERO, 170.0, 25.0)
		schools.append(at)
		_company(root, rng, "shark", at, n, 70.0)
	for n: int in [3, 2, 1, 1]:
		_company(root, rng, "ray", sea_point(rng, Vector2.ZERO, 150.0), n, 45.0)
	for i in 6:
		_creature(root, rng, "turtle", sea_point(rng, Vector2.ZERO, 120.0), 35.0)
	# every island's coast has its own life
	var open_water: Array[String] = ["salema", "creolefish", "snapper"]
	var reef: Array[String] = ["surgeonfish", "angelfish", "moorish_idol", "parrotfish"]
	for isl: Dictionary in Terrain.meta.get("islands", []):
		var spots: Array = isl.get("spots", [])
		for si in spots.size():
			var c := Vector2(spots[si][0], spots[si][1])
			if c.length() < 220.0:
				continue   # the dive site is already populated
			for kind: String in [open_water[(si + rng.randi()) % 3], reef[(si + rng.randi()) % 4]]:
				_school(root, rng, kind, reef_point(rng, c, 20.0, SCHOOLS[kind][4]))
			if si % 2 == 0:
				if rng.randf() < 0.6:
					_creature(root, rng, "turtle", sea_point(rng, c, 20.0), 35.0)
				else:
					_company(root, rng, "ray", sea_point(rng, c, 20.0), rng.randi_range(1, 3), 35.0)
		if isl.get("kind", "") == "island" and spots.size() > 2:
			var c2 := Vector2(spots[1][0], spots[1][1])
			if c2.length() > 220.0:
				_company(root, rng, "shark", sea_point(rng, c2, 40.0, 25.0), rng.randi_range(5, 9), 70.0)
	# groupers and sea lions all along the coasts, and the garden of Camaño has its own
	rng = RandomNumberGenerator.new()
	rng.seed = 1535
	for i in 3:
		_creature(root, rng, "grouper", sea_point(rng, Vector2.ZERO, 90.0), 14.0)
	_creature(root, rng, "sea_lion", sea_point(rng, Vector2.ZERO, 60.0), 45.0)
	for isl: Dictionary in Terrain.meta.get("islands", []):
		var spots: Array = isl.get("spots", [])
		for si in spots.size():
			var c := Vector2(spots[si][0], spots[si][1])
			if c.length() < 220.0:
				continue
			if si % 2 == 1:
				_creature(root, rng, "grouper", sea_point(rng, c, 18.0), 14.0)
			if si % 3 == 0:
				_creature(root, rng, "sea_lion", sea_point(rng, c, 20.0), 40.0)
	Camano.animals(root, rng)
	# sergeant majors over the shallows of every coast, with numbers of their own: nothing else moves for them
	rng = RandomNumberGenerator.new()
	rng.seed = 1862
	for i in 6:
		_school(root, rng, "sergeant", reef_point(rng, Vector2.ZERO, 160.0, SCHOOLS["sergeant"][4]))
	for isl: Dictionary in Terrain.meta.get("islands", []):
		var spots: Array = isl.get("spots", [])
		for si in range(0, spots.size(), 2):
			var c := Vector2(spots[si][0], spots[si][1])
			if c.length() > 220.0:
				_school(root, rng, "sergeant", reef_point(rng, c, 24.0, SCHOOLS["sergeant"][4]))
	# Galápagos sharks along the slopes, a few to a place, and mantas over the deep water beside them
	rng = RandomNumberGenerator.new()
	rng.seed = 1905
	for n: int in [3, 2]:
		_scattered(root, rng, "galapagos_shark", sea_point(rng, Vector2.ZERO, 150.0, 15.0), n, 55.0)
	for i in 2:
		_creature(root, rng, "manta", sea_point(rng, Vector2.ZERO, 130.0, 17.0), 60.0)
	for isl: Dictionary in Terrain.meta.get("islands", []):
		var spots: Array = isl.get("spots", [])
		for si in spots.size():
			var c := Vector2(spots[si][0], spots[si][1])
			if c.length() < 220.0:
				continue
			if si % 3 == 1:
				_scattered(root, rng, "galapagos_shark", sea_point(rng, c, 35.0, 14.0), rng.randi_range(2, 4), 50.0)
			elif si % 6 == 2 and isl.get("kind", "") == "island":
				_creature(root, rng, "manta", sea_point(rng, c, 45.0, 17.0), 60.0)
	_wrasses_and_barbers(root)
	_snappers_and_grunts(root)
	_slopes_and_beaches(root)
	_open_sea(root)
	_bays_and_banks(root)
	_sharks(root)
	Rookery.people(root)


## Rainbow wrasses over the shallow rocks of every coast, and groups of barberfish at theirs: one
## near each school of hammerheads, so that these have somebody to clean them.
static func _wrasses_and_barbers(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1845
	for i in 9:
		# the first two not far from where the diver starts
		_school(root, rng, "rainbow_wrasse", reef_point(rng, Vector2.ZERO, 150.0 if i > 1 else 42.0, SCHOOLS["rainbow_wrasse"][4]))
	for i in 4:
		_school(root, rng, "barberfish", reef_point(rng, Vector2.ZERO, 130.0, SCHOOLS["barberfish"][4]))
	for c in SeaCreature.all.duplicate():
		if c.kind == "shark" and not c.pack.is_empty() and c.pack[0] == c and not FishSchool.all.any(func(s: FishSchool) -> bool: return s.multimesh.mesh.resource_name == "barberfish" and Vector2(s.anchor.x - c.home.x, s.anchor.z - c.home.z).length() < 40.0):
			_school(root, rng, "barberfish", reef_point(rng, Vector2(c.home.x, c.home.z), 48.0, 30.0))
	for isl: Dictionary in Terrain.meta.get("islands", []):
		var spots: Array = isl.get("spots", [])
		for si in spots.size():
			var c := Vector2(spots[si][0], spots[si][1])
			if c.length() < 220.0:
				continue
			if si % 2 == 0:
				_school(root, rng, "rainbow_wrasse", reef_point(rng, c, 24.0, SCHOOLS["rainbow_wrasse"][4]))
			elif si % 4 == 1:
				_school(root, rng, "barberfish", reef_point(rng, c, 26.0, SCHOOLS["barberfish"][4]))


## Yellow snappers about the rocky reefs, and dense schools of Galápagos grunts low over the
## boulders of the shallows: the first of each not far from where the diver starts.
static func _snappers_and_grunts(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1899
	for i in 4:
		_school(root, rng, "grunt", reef_point(rng, Vector2.ZERO, 140.0 if i > 0 else 46.0, SCHOOLS["grunt"][4]))
		_school(root, rng, "yellow_snapper", reef_point(rng, Vector2.ZERO, 150.0 if i > 0 else 58.0, SCHOOLS["yellow_snapper"][4]))
	for isl: Dictionary in Terrain.meta.get("islands", []):
		var spots: Array = isl.get("spots", [])
		for si in spots.size():
			var c := Vector2(spots[si][0], spots[si][1])
			if c.length() > 220.0 and si % 2 == 1:
				var kind := "grunt" if si % 4 == 1 else "yellow_snapper"
				_school(root, rng, kind, reef_point(rng, c, 26.0, SCHOOLS[kind][4]))


## The fish of fauna_reef4.py: white salemas along the slopes and burritos before the caves, mullets
## off the beaches, trevallies and black jacks where it goes down deeper, and dog snappers, each
## by itself, where there is somewhere to hide. The first of each is not far from the start.
static func _slopes_and_beaches(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1869
	var places: Array[Array] = []          # [middle, how far about it, which one of its island, how many it has, on an island]
	for i in 3:
		places.append([Vector2.ZERO, [58.0, 120.0, 170.0][i], i, 0, true])
	for isl: Dictionary in Terrain.meta.get("islands", []):
		var spots: Array = isl.get("spots", [])
		for si in spots.size():
			var c := Vector2(spots[si][0], spots[si][1])
			if c.length() > 220.0:
				places.append([c, 40.0, si, spots.size(), isl.get("kind", "") == "island"])
	for q in places:
		var c: Vector2 = q[0]
		var r: float = q[1]
		var i: int = q[2]
		var start := int(q[3]) == 0
		if start or i % 4 == 0:
			_school_at(root, rng, "white_salema", lie_point(rng, c, r, -5.0, -14.0, 6.0))
		if start or i % 3 == 2:
			var mouth := _before_a_cave(rng, c, r + 25.0) if not start or i == 0 else Vector2.INF
			_school_at(root, rng, "burrito", mouth if mouth.is_finite() else lie_point(rng, c, r, -5.0, -15.0))
		if start or i % 3 == 0:
			_school_at(root, rng, "mullet", lie_point(rng, c, r + 25.0, -2.4, -6.0, -2.0))
		if (start and i < 2) or (q[4] and i == 3) or (not q[4] and i == 0 and rng.randf() < 0.35):
			_school_at(root, rng, "trevally", lie_point(rng, c, r + 35.0, -15.0, -34.0))
		if (start and i > 0) or (not start and i == 1):
			_school_at(root, rng, "black_jack", lie_point(rng, c, r + 60.0, -20.0, -70.0))
		if start or i % 3 == 1:
			var p := _before_a_cave(rng, c, r + 45.0, false)
			if not p.is_finite() or (start and i > 0):
				p = lie_point(rng, c, r, -7.0, -26.0)
			if p.is_finite():
				_creature(root, rng, "dog_snapper", p, 22.0)


## The fish of fauna_ocean.py, that live where it goes down: towers of barracudas over the edge of the
## shelf; farther out tunas, wahoos, and sailfish about a shoal of salemas; and in the cold west the
## giant sunfish, by the rocks where they are cleaned. The first of each is off to the west of the start,
## to the south of where the two Vent Wraiths go their rounds.
static func _open_sea(root: Node3D) -> void:
	ReefLife.groomed.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1788
	_school_at(root, rng, "barracuda", lie_point(rng, Vector2(-88.0, -92.0), 42.0, -19.0, -34.0))
	_hunting_ground(root, rng, Vector2(-203.0, -12.0), 18.0, 3, true, -22.5)
	_band(root, rng, "wahoo", lie_point(rng, Vector2(-196.0, 0.0), 22.0, -19.0, -40.0, 0.0), 2, 60.0)
	_sunfish_at(root, rng, Vector2(-157.0, 0.0), 22.0)
	var n := 0
	for isl: Dictionary in Terrain.meta.get("islands", []):
		var spots: Array = isl.get("spots", [])
		var name_: String = isl.get("name", "")
		var island: bool = isl.get("kind", "") == "island"
		n += 1
		for si in spots.size():
			var c := Vector2(spots[si][0], spots[si][1])
			if si in SUNFISH.get(name_, []):
				_sunfish_at(root, rng, c, 60.0)
			if c.length() < 220.0:
				continue
			if name_ in TOWERS and si == 0:
				_school_at(root, rng, "barracuda", lie_point(rng, c, 85.0, -18.0, -36.0))
			if island and si == 1:
				_hunting_ground(root, rng, c, 170.0, rng.randi_range(2, 4) if n % 2 == 1 else 0, rng.randf() < 0.7 or n % 2 == 0)
			if (island and si == 4) or (not island and si == 1 and n % 3 == 0):
				_band(root, rng, "wahoo", lie_point(rng, c, 130.0, -20.0, -80.0, 0.0), rng.randi_range(1, 3), 75.0)


## The rays of fauna_rays.py and the bullhead shark: golden cownose rays over the sand of the bays, devil
## rays off the coast, sicklefins farther out over the deep, stingrays in the sand and marbled rays at
## the foot of the rocks; and bullheads on the ledges, nearly all of them in the cold west, where the
## diver starts: the first of each is not far from there.
static func _bays_and_banks(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1841
	_school_at(root, rng, "cownose_ray", lie_point(rng, Vector2(38.0, 58.0), 14.0, -5.0, -10.5, -2.0))
	_school_at(root, rng, "devil_ray", lie_point(rng, Vector2(-66.0, -60.0), 24.0, -16.0, -32.0, 0.0))
	_sicklefins(root, rng, Vector2(-240.0, 14.0), 12.0, 4)
	for i in 5:
		_on_the_sand(root, rng, "stingray", Vector2.ZERO, [42.0, 75.0, 110.0, 150.0, 170.0][i], 1)
	for i in 3:
		_on_the_sand(root, rng, "marbled_ray", Vector2.ZERO, [70.0, 120.0, 165.0][i], [1, 2, 1][i])
	for i in 4:
		_bullhead_at(root, rng, Vector2.ZERO, [60.0, 100.0, 140.0, 170.0][i])
	var n := 0
	for isl: Dictionary in Terrain.meta.get("islands", []):
		var spots: Array = isl.get("spots", [])
		var cold: bool = isl.get("name", "") in COLD
		var island: bool = isl.get("kind", "") == "island"
		n += 1
		for si in spots.size():
			var c := Vector2(spots[si][0], spots[si][1])
			if c.length() < 220.0:
				continue
			if si % 2 == 0:
				_on_the_sand(root, rng, "stingray", c, 45.0, rng.randi_range(1, 2))
			if si % 3 == 1:
				_on_the_sand(root, rng, "marbled_ray", c, 45.0, rng.randi_range(1, 3))
			if si % 3 == 2:
				_school_at(root, rng, "cownose_ray", lie_point(rng, c, 85.0, -3.8, -11.0, -2.0))
			if cold or (island and si == 0 and rng.randf() < 0.35):
				_bullhead_at(root, rng, c, 40.0)
			if island and si == 4:
				_school_at(root, rng, "devil_ray", lie_point(rng, c, 130.0, -15.0, -70.0, 0.0))
			if island and si == 3 and n % 2 == 0:
				_sicklefins(root, rng, c, 190.0, rng.randi_range(3, 5))


## The islands that the cold water of the depths washes
const COLD := ["Isabela", "Fernandina", "Roca Redonda"]


## n rays of a kind that lie on the bottom, where there is sand within r of c.
static func _on_the_sand(root: Node3D, rng: RandomNumberGenerator, kind: String, c: Vector2, r: float, n: int) -> void:
	var p := lie_point(rng, c, r, -3.2 if kind == "stingray" else -6.0, -26.0, -2.0 if kind == "stingray" else -0.6)
	for i in n if p.is_finite() else 0:
		_creature(root, rng, kind, p + Vector2.from_angle(rng.randf() * TAU) * 4.5 * minf(i, 1.0), 24.0)


## A bullhead where the rocks stand closest within r of c.
static func _bullhead_at(root: Node3D, rng: RandomNumberGenerator, c: Vector2, r: float) -> void:
	var p := lie_point(rng, c, r, -5.0, -24.0, 5.0)
	if p.is_finite():
		_creature(root, rng, "bullhead", p, 14.0)


## A few sicklefin devil rays, where it goes down deep within r of c.
static func _sicklefins(root: Node3D, rng: RandomNumberGenerator, c: Vector2, r: float, n: int) -> void:
	var p := lie_point(rng, c, r, -18.0, -160.0, 0.0)
	if not p.is_finite():
		return
	var them: Array[SeaCreature] = []
	for i in n:
		var at := Vector3(4.6 * ceilf(i * 0.5) * (1.0 if i % 2 == 0 else -1.0) + rng.randf_range(-0.8, 0.8), rng.randf_range(-1.4, 1.4), 3.6 * ceilf(i * 0.5) + rng.randf_range(-1.0, 1.0))
		var s := _creature(root, rng, "sicklefin_ray", p + Vector2(at.x, at.z), 80.0)
		s.home = Vector3(p.x, s.home.y, p.y)
		s._slot = at
		them.append(s)
	for s in them:
		s.pack = them


## Where young blacktips grow up: bays of these islands, as those of Santa Cruz and San Cristóbal where
## they have been counted
const NURSERIES := ["Santa Cruz", "San Cristóbal", "Isabela", "Santiago", "Floreana", "Santa Fe"]
## The beaches that green turtles nest on, and tiger sharks come to at night
const TURTLE_BEACHES := {"Isabela": 1, "Santa Cruz": 2, "Santiago": 0, "Floreana": 3, "San Cristóbal": 4, "Fernandina": 2, "Española": 1, "Darwin": 3, "Wolf": 1}
## The round of the first whale shark: where it goes down to the west of the start, south of the wraiths
const WHALE_ROUND := [Vector2(-212, -4), Vector2(-232, -16), Vector2(-262, -12), Vector2(-296, -2), Vector2(-330, -4), Vector2(-362, -6), Vector2(-392, -2), Vector2(-414, 12), Vector2(-420, 34), Vector2(-406, 52),
	Vector2(-384, 47), Vector2(-356, 34), Vector2(-326, 30), Vector2(-294, 27), Vector2(-262, 27), Vector2(-234, 17)]


## The sharks of fauna_sharks.py. Blacktips along the coasts, and their young in the shallowest bays;
## silkies off the drop-offs; a tiger shark for each stretch of coast with a turtle beach; and whale
## sharks round Darwin and Wolf, each with silkies about it. One more whale shark passes to the west of
## the start, where there are also the first of all the others.
static func _sharks(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1828
	_band(root, rng, "blacktip", lie_point(rng, Vector2(-34.0, -14.0), 34.0, -9.0, -20.0), 4, 60.0)
	_band(root, rng, "blacktip_pup", lie_point(rng, Vector2(34.0, 52.0), 20.0, -3.2, -6.5, -2.0), 5, 17.0)
	_band(root, rng, "silky", lie_point(rng, Vector2(-188.0, -30.0), 26.0, -20.0, -60.0, 0.0), 4, 90.0)
	_creature(root, rng, "tiger_shark", lie_point(rng, Vector2(-128.0, -34.0), 30.0, -14.0, -30.0), 115.0)
	_whale(root, rng, WhaleShark.smooth_way(PackedVector2Array(WHALE_ROUND)), 0.0, 4)
	var n := 0
	for isl: Dictionary in Terrain.meta.get("islands", []):
		var spots: Array = isl.get("spots", [])
		var name_: String = isl.get("name", "")
		var island: bool = isl.get("kind", "") == "island"
		n += 1
		for si in spots.size():
			var c := Vector2(spots[si][0], spots[si][1])
			if c.length() < 220.0:
				continue
			if (island and si == 3) or (not island and si == 0 and n % 3 == 1):
				_band(root, rng, "blacktip", lie_point(rng, c, 45.0, -9.0, -24.0), rng.randi_range(3, 6), 60.0)
			if name_ in NURSERIES and si % 3 == 0:
				_band(root, rng, "blacktip_pup", lie_point(rng, c, 95.0, -2.8, -6.0, -2.0), rng.randi_range(4, 7), 17.0)
			if island and si == 5 and n % 2 == 0:
				_band(root, rng, "silky", lie_point(rng, c, 170.0, -24.0, -160.0, 0.0), rng.randi_range(3, 5), 90.0)
			if si == TURTLE_BEACHES.get(name_, -1):
				_creature(root, rng, "tiger_shark", lie_point(rng, c, 60.0, -14.0, -34.0), 110.0)
		if name_ in ["Darwin", "Wolf"]:
			var way := WhaleShark.round_about(Vector2(isl["center"][0], isl["center"][1]), 19.0, 9.0)
			for i in 2:
				_whale(root, rng, way, 0.5 * i + 0.1, rng.randi_range(3, 4))


## A whale shark on that round, so far along it (0..1), with so many silkies about it.
static func _whale(root: Node3D, rng: RandomNumberGenerator, way: PackedVector2Array, from: float, silkies: int) -> void:
	var w := WhaleShark.new()
	w.way = way
	w.from = from
	var p := way[int(from * way.size())]
	w.setup("whale_shark", Vector3(p.x, -12.0, p.y), rng.randi(), 100.0)
	root.add_child(w)
	for i in silkies:
		var s := _creature(root, rng, "silky", p + Vector2.from_angle(rng.randf() * TAU) * 7.0, 60.0) as Silky
		s.host = w


## Open water off a coast: a shoal of salemas close under the surface, so many sailfish, and tunas.
static func _hunting_ground(root: Node3D, rng: RandomNumberGenerator, c: Vector2, r: float, sailfish: int, tunas: bool, top := -25.0) -> void:
	var p := lie_point(rng, c, r, top, -95.0, 0.0)
	if not p.is_finite() or FishSchool.all.any(func(s: FishSchool) -> bool: return s._open != Vector2.ZERO and Vector2(s.anchor.x - p.x, s.anchor.z - p.y).length() < 160.0):
		return
	var bait := FishSchool.new()
	var many := rng.randi_range(200, 260)
	bait.setup(Fauna.mesh("salema"), Vector3(p.x, 0.0, p.y), many, rng.randi(), Vector3(2.5, 1.25, 2.5), 26.0, Vector2(4.5, 8.5))
	root.add_child(bait)
	if sailfish > 0:
		_band(root, rng, "sailfish", p, sailfish, 60.0)
	if tunas:
		_school(root, rng, "tuna", p)


## A few of a kind that know each other, about p.
static func _band(root: Node3D, rng: RandomNumberGenerator, kind: String, p: Vector2, n: int, area: float) -> void:
	if not p.is_finite():
		return
	var them: Array[SeaCreature] = []
	for i in n:
		var c := _creature(root, rng, kind, p + Vector2(rng.randf_range(-7.0, 7.0), rng.randf_range(-7.0, 7.0)), area)
		c.home = Vector3(p.x, c.home.y, p.y)
		c._slot = Vector3(rng.randf_range(-7.0, 7.0), rng.randf_range(-2.0, 2.0), rng.randf_range(-7.0, 7.0))
		them.append(c)
	for c in them:
		c.pack = them


## A giant sunfish, and barberfish to clean it, by a rock that has deep water near it.
static func _sunfish_at(root: Node3D, rng: RandomNumberGenerator, c: Vector2, r: float) -> void:
	var best := Vector2.INF
	var most := -INF
	for i in 12:
		var p := lie_point(rng, c, r, -12.5, -25.0, 4.0)
		if not p.is_finite():
			continue
		var low := 0.0
		for k in 12:
			low = minf(low, Terrain.height_at(p.x + 60.0 * cos(k * TAU / 12.0), p.y + 60.0 * sin(k * TAU / 12.0)))
		var score := 0.05 * -low + 0.5 * Terrain.lava_field(p.x, p.y)
		if score > most:
			most = score
			best = p
	if best.is_finite():
		ReefLife.groomed.append(best)
		_school(root, rng, "barberfish", best, rng.randi_range(12, 20), 5.0)
		_creature(root, rng, "sunfish", best, 60.0)


static func _school_at(root: Node3D, rng: RandomNumberGenerator, kind: String, p: Vector2) -> void:
	if p.is_finite():
		_school(root, rng, kind, p)


## Of the places round center where the ground lies between `top` and `foot`: the steepest and
## rockiest or, for sand, the barest and flattest, not where another school is at home. INF: none.
static func lie_point(rng: RandomNumberGenerator, center: Vector2, r: float, top: float, foot: float, rock := 1.5) -> Vector2:
	var best := Vector2.INF
	var most := -INF
	for i in 30:
		var p := center + Vector2(rng.randf_range(-r, r), rng.randf_range(-r, r))
		var h := Terrain.height_at(p.x, p.y)
		if h > top or h < foot or Camano.edge(p.x, p.y) < 6.0:
			continue
		var lava := Terrain.lava_field(p.x, p.y)
		var steep := 1.0 - Terrain.normal_at(p.x, p.y).y
		var score := 0.4 * rng.randf() + rock * lava + (3.5 if rock > 0.0 else -6.0) * steep
		for s in FishSchool.all:
			score -= 0.8 * maxf(0.0, 1.0 - Vector2(s.anchor.x - p.x, s.anchor.z - p.y).length() / 24.0)
		if score > most:
			most = score
			best = p
	return best


## Before the mouth of the nearest formation with a roof or, `caves`, of the nearest cave, within r
## of center. INF: there is none.
static func _before_a_cave(rng: RandomNumberGenerator, center: Vector2, r: float, caves := true) -> Vector2:
	var best := Vector2.INF
	var near := r
	for s in Caves.sites() if caves else [] as Array[Dictionary]:
		for g: Vector4 in (s["gaps"] as Array).slice(0, 1):
			var d := Vector2(g.x, g.y).distance_to(center)
			if d < near and g.w > -17.0:
				near = d
				best = Vector2(g.x, g.y) + Vector2.from_angle(rng.randf() * TAU) * (g.z + 4.0)
	for e: Dictionary in Formations.by(center):
		if Formations.SHELTERS.has(e["id"]):
			var w: Array = Formations.SHELTERS[e["id"]]["way"][0]
			var p := (e["xf"] as Transform3D) * Vector3(w[0], w[1], w[2])
			var d := Vector2(p.x, p.z).distance_to(center)
			if d < near and p.y > (-17.0 if caves else -30.0):
				near = d
				best = Vector2(p.x, p.z)
	return best


## n of a kind that share a place, each on its own way.
static func _scattered(root: Node3D, rng: RandomNumberGenerator, kind: String, p: Vector2, n: int, area: float) -> void:
	for i in n:
		var c := _creature(root, rng, kind, sea_point(rng, p, 14.0), area)
		c.home = Vector3(p.x, c.home.y, p.y)


## A school of one of the SCHOOLS at p; n: how many fish, roam: how far it goes, if not as usual.
static func _school(root: Node3D, rng: RandomNumberGenerator, kind: String, p: Vector2, n := 0, roam := -1.0) -> void:
	var k: Array = SCHOOLS[kind]
	var school := FishSchool.new() if not RaySchool.SHAPE.has(kind) else RaySchool.new()
	school.setup(Fauna.mesh(kind), Vector3(p.x, 0.0, p.y), n if n > 0 else rng.randi_range(k[0], k[1]), rng.randi(), k[2], roam)
	root.add_child(school)


static func _creature(root: Node3D, rng: RandomNumberGenerator, kind: String, p: Vector2, area: float) -> SeaCreature:
	var s: SeaCreature
	match kind:
		"galapagos_shark": s = GalapagosShark.new()
		"manta": s = Manta.new()
		"dog_snapper": s = DogSnapper.new()
		"wahoo": s = Wahoo.new()
		"sailfish": s = Sailfish.new()
		"sunfish": s = Sunfish.new()
		"sicklefin_ray": s = SicklefinRay.new()
		"stingray", "marbled_ray": s = Stingray.new()
		"bullhead": s = Bullhead.new()
		"blacktip", "blacktip_pup": s = Blacktip.new()
		"silky": s = Silky.new()
		"tiger_shark": s = TigerShark.new()
		"whale_shark": s = WhaleShark.new()
		_: s = SeaCreature.new()
	var y := minf(Terrain.height_at(p.x, p.y) + (3.0 if kind != "manta" else 7.0), -3.0)
	if SeaCreature.DEPTHS.has(kind):
		y = maxf(y, -(SeaCreature.DEPTHS[kind] as Vector2).y)
	s.setup(kind, Vector3(p.x, y, p.y), rng.randi(), area)
	root.add_child(s)
	return s


static func _company(root: Node3D, rng: RandomNumberGenerator, kind: String, p: Vector2, n: int, area: float) -> void:
	SeaCreature.company(root, rng, kind, Vector3(p.x, minf(maxf(-20.0, Terrain.height_at(p.x, p.y) + 5.0), -3.0), p.y), n, area)
