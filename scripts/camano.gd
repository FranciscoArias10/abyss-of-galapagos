class_name Camano
extends Node3D
## The islet of Camaño, off the south coast of Santa Cruz, and the garden at its foot: a
## terrace 10 - 13 m deep under a carpet of low algae, sea grapes, green plumes and rusty
## bushes, with bare silt between them and mangroves the sea tore off the shore lying about,
## where seahorses hold on (tools/blender/make_camano.py makes all of it and says where
## every piece stands).
## - level(): the ground, the islet that breaks the surface and the terrace; edge() and
##   clear(): keep the rocks and the flora of the open seabed out of the garden.
## - The seabed is painted by shaders/seafloor.gdshader with the same carpet; the clumps
##   themselves are planted in the background as the diver comes near, in squares of a few
##   metres, and stand only as far as the eye can tell them from the painting.
## - water(): the sea is greener and thicker there.
## - GardenLife: its seahorses and batfish; animals(): the larger ones, that come and go.

const NAME := "Islote Camaño"
const DIR := "res://assets/camano/"
const MIDDLE := Vector2(1238.0, 637.0)     # of the garden
const HALF := Vector2(26.5, 17.5)
const RECT := Rect2(1206.0, 613.0, 64.0, 48.0)       # the ground garden.png covers, round the middle
const ISLET := Vector2(1288.0, 612.0)
const PASTURES: Array[Vector3] = [Vector3(1271.5, 615.5, 4.6), Vector3(1279.5, 622.0, 4.6), Vector3(1271.5, 607.0, 4.2), Vector3(1289.0, 624.5, 4.2)]   # x, z, radius: rock the iguanas keep cropped (scripts/marine_iguana.gd)
const FLOOR := -11.6         # the terrace in its middle
const DOOR := Vector3(1231.6, -10.6, 630.6)          # before the forked tree of the photo, looking at it
const DOOR_YAW := -2.72
const COME := 88.0           # metres from the middle at which the garden is planted...
const IN := 36.0             # ...at once, if one is already in it (a saved game)...
const LEAVE := 150.0         # ...and cleared
const NEAR_END := 8.0        # metres to which the clumps are whole; beyond, a few cards each
const FAR_END := 17.0
const SLICE_USEC := 2000
const SEA := Color(0.175, 0.225, 0.165)    # the water over the garden: green with fine algae
const HAZE := 0.14
const SUN := 0.62            # what is left of the sun under it

static var instance: Camano
static var _stones: Array[Array] = []
static var _hauls: Array[Transform3D] = []
static var _known := false           # the fish know of its trunks (WorldDecor.add_obstacle)

var holds: Array[Array] = []         # of each tree, the twigs a seahorse can sit on: [where, which way it runs]
var life: GardenLife
var here := false
var _root: Node3D
var _asked := false
var _planting := false
var _facts := {}
var _models := {}                    # id -> its mesh, while the garden is there
var _t := 0.0
var _slice_t0 := 0
var last_ms := 0.0
var worst_ms := 0.0
var _dust: GPUParticles3D
var _low := PackedFloat32Array()     # the ground of RECT every Terrain.STEP metres
var _swell := PackedByteArray()      # how high the carpet stands over it (garden_swell.bin)
var _fine := 0.2                     # metres between its points


# ----------------------------------------------------------------- the place

## How far (x, z) is from the middle of the garden: 0, 1 at its edge, 2 twice as far.
static func edge(x: float, z: float) -> float:
	if absf(x - MIDDLE.x) > 120.0 or absf(z - MIDDLE.y) > 120.0:
		return 9.0
	return Vector2((x - MIDDLE.x) / HALF.x, (z - MIDDLE.y) / HALF.y).length()


## Whether something r wide that does not belong to the garden may stand at (x, z).
static func clear(x: float, z: float, r: float) -> bool:
	return edge(x, z) > 1.0 + r / HALF.y and not cropped(x, z, r)


## Whether something r wide at (x, z) would stand on a pasture of the iguanas.
static func cropped(x: float, z: float, r := 0.0) -> bool:
	if x < 1264.0 or x > 1296.0 or z < 600.0 or z > 632.0:
		return false
	for p in PASTURES:
		if Vector2(x - p.x, z - p.y).length() < p.z + minf(r, 1.0):
			return true
	return false


## The height of the ground at (x, z), h without the islet and its terrace.
static func level(x: float, z: float, h: float) -> float:
	if x < 1190.0 or x > 1312.0 or z < 588.0 or z > 682.0:
		return h
	var e := edge(x, z)
	if e < 1.7:
		var y := FLOOR - (z - MIDDLE.y) * 0.07 + Terrain.ripple(x * 0.8, z * 0.8) * 0.2
		h = lerpf(y, h, Terrain.sstep(0.85, 1.7, e))
	# the islet: a low hump of lava, just high enough for the sea lions
	var q := Vector2((x - ISLET.x) / 13.0, (z - ISLET.y) / 8.0).length()
	if q < 1.25:
		h += (2.6 + 1.5 * Terrain.ripple(x * 2.0 + 31.0, z * 2.0)) * (1.0 - Terrain.sstep(0.15, 1.25, q))
	return h


## How much of the ground at (x, z) is the bare lava of the islet, 0 .. 1.
static func lava(x: float, z: float) -> float:
	if absf(x - ISLET.x) > 27.0 or absf(z - ISLET.y) > 18.0:
		return 0.0
	var q := Vector2((x - ISLET.x) / 13.0, (z - ISLET.y) / 8.0).length()
	return 1.0 - Terrain.sstep(1.2, 1.7, q + 0.35 * Terrain.ripple(x * 1.7 + 9.0, z * 1.7))


## The stones that lie on the islet, out of the water and along its edge: [id, x and z, size,
## yaw, kind] (Seabed.layout sets them down).
static func stones() -> Array[Array]:
	if not _stones.is_empty():
		return _stones
	var rng := RandomNumberGenerator.new()
	rng.seed = 1288
	for i in 900:
		var big := _stones.size() < 26
		if _stones.size() >= 80:
			break
		var a := rng.randf() * TAU
		var q := sqrt(rng.randf()) * 1.08
		var p := ISLET + Vector2(cos(a) * 13.0, sin(a) * 8.0) * q
		var s := rng.randf_range(0.75, 1.1) if _stones.size() < 9 else (rng.randf_range(0.35, 0.8) if big else rng.randf_range(0.7, 1.7))
		var yaw := rng.randf() * TAU
		if Terrain.height_at(p.x, p.y) < -0.9 or cropped(p.x, p.y, 1.0) or on_stone(p.x, p.y, 0.7 * s if big else -0.1):
			continue
		var ids: Array = Seabed.BOULDERS if big else Seabed.RUBBLE
		_stones.append([ids[rng.randi() % ids.size()], p, s, yaw, "boulder" if big else "rubble"])
	return _stones


## Where the sea lions lie on the lava, near one another: the most level places clear of the
## stones, a step above the waves. +y is up from the ground, their heads are to -z.
static func hauls() -> Array[Transform3D]:
	if not _hauls.is_empty():
		return _hauls
	stones()
	var rng := RandomNumberGenerator.new()
	rng.seed = 616
	var found: Array[Array] = []        # [how good, bed]
	for _i in 1600:
		var a := rng.randf() * TAU
		var c := ISLET + Vector2(cos(a) * 13.0, sin(a) * 8.0) * rng.randf_range(0.0, 1.0)
		var d := Vector2.from_angle(rng.randf() * TAU)        # to its tail
		var s := Vector2(d.y, -d.x)
		var y := Seabed.ground_y(c.x, c.y)
		if y < 0.45 or y > 2.7 or cropped(c.x, c.y, 0.7):
			continue
		var fits := true
		for k: float in [0.2, -0.3, 0.7, -0.75, 1.2]:
			fits = fits and not on_stone(c.x + d.x * k, c.y + d.y * k, 0.42 if k < 0.5 else 0.2, true)
		if not fits:
			continue
		# the plane of the ground under it, and how far the ground is from it
		var lie := (Seabed.ground_y(c.x + d.x * 1.0, c.y + d.y * 1.0) - Seabed.ground_y(c.x - d.x * 0.6, c.y - d.y * 0.6)) / 1.6
		var roll := (Seabed.ground_y(c.x + s.x * 0.4, c.y + s.y * 0.4) - Seabed.ground_y(c.x - s.x * 0.4, c.y - s.y * 0.4)) / 0.8
		var off := 0.0
		for k: float in [-0.7, -0.35, 0.35, 0.7, 1.1]:
			off = maxf(off, absf(Seabed.ground_y(c.x + d.x * k, c.y + d.y * k) - y - lie * k))
		if absf(lie) > 0.42 or absf(roll) > 0.32 or off > 0.13:
			continue
		var tail := Vector3(d.x, lie, d.y).normalized()
		var up := tail.cross(Vector3(s.x, roll, s.y)).normalized()
		found.append([-1.5 * absf(lie) - 2.5 * absf(roll) - 6.0 * off, Transform3D(Basis(up.cross(tail), up, tail), Vector3(c.x, y, c.y))])
	while _hauls.size() < 5:
		var most := -INF
		var best := Transform3D()
		for f in found:
			var bed: Transform3D = f[1]
			var score: float = f[0]
			for b in _hauls:
				var gap := b.origin.distance_to(bed.origin)
				score -= 0.09 * gap if gap > 1.75 else INF
			if score > most:
				most = score
				best = bed
		if most == -INF:
			break
		_hauls.append(best)
	return _hauls


## Whether something r wide at (x, z) would touch one of the larger of them, or any with `small`.
static func on_stone(x: float, z: float, r: float, small := false) -> bool:
	for e in _stones:
		if (small or e[4] == "boulder") and Vector2(x, z).distance_to(e[1]) < float(Seabed.info(e[0]).get("foot", 1.0)) * float(e[2]) + r:
			return true
	return false


## Whether p is at the islet, for the name of the place.
static func at(p: Vector3) -> bool:
	return edge(p.x, p.z) < 1.5 or Vector2(p.x, p.z).distance_to(ISLET) < 26.0


## How much of the green water of the garden there is at p, 0 .. 1.
static func water(p: Vector3) -> float:
	return (1.0 - Terrain.sstep(1.15, 3.2, edge(p.x, p.z))) * (1.0 - Terrain.sstep(20.0, 34.0, -p.y))


## The animals that swim about the garden, there from the start like all the larger ones.
static func animals(root: Node3D, rng: RandomNumberGenerator) -> void:
	for p: Vector2 in [Vector2(1229.0, 640.0), Vector2(1247.0, 637.0)]:
		WorldDecor._creature(root, rng, "grouper", p, 9.0)
	# of the colony two swim about the garden by day, the others doze on the lava
	var own := RandomNumberGenerator.new()
	own.seed = 23
	for i in hauls().size():
		var lion := WorldDecor._creature(root, rng if i < 2 else own, "sea_lion", MIDDLE + Vector2(14.0 - 16.0 * (i % 2), -6.0 - 2.0 * (i / 2)), 22.0)
		lion.bed = hauls()[i]
		lion.idle = i > 1
	WorldDecor._creature(root, rng, "turtle", MIDDLE + Vector2(-12.0, 4.0), 24.0)
	MarineIguana.colony(root, 1959, 7, 5)
	WorldDecor._school(root, rng, "salema", MIDDLE + Vector2(6.0, -2.0), 70, 8.0)
	WorldDecor._school(root, rng, "angelfish", MIDDLE + Vector2(-6.0, 1.0), 4, 7.0)
	WorldDecor._school(root, rng, "snapper", MIDDLE + Vector2(10.0, 6.0), 18, 6.0)


static func facts() -> Dictionary:
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "garden.json"))
	return got if got is Dictionary else {}


# ----------------------------------------------------------------- it comes and goes

func _ready() -> void:
	instance = self
	_dust = AssetFactory.make_particles(420, 11.0, 0.020, Color(0.80, 0.80, 0.52, 0.70), Vector3(5.5, 3.0, 5.5),
			Vector2(0.01, 0.07), Vector3(0.0, -0.006, 0.0), Vector3.UP, 180.0)
	AssetFactory.fade_near(_dust, 0.3, 1.3)
	_dust.name = "Dust"
	_dust.emitting = false
	add_child(_dust)


func _process(delta: float) -> void:
	var g := Game.instance
	if g == null or g.player == null:
		return
	var eye := g.player.camera.global_position
	_dust.global_position = eye
	if life and edge(eye.x, eye.z) < 2.0:
		life.live(delta, eye)
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	var in_garden := water(eye) > 0.35 and eye.y < -0.5 and Settings.quality > 0
	if _dust.emitting != in_garden:
		_dust.emitting = in_garden
	var d := Vector2(eye.x, eye.z).distance_to(MIDDLE)
	if not _asked and d < COME + 60.0:
		_asked = true
		_facts = facts()
		for path in _files() + _scenes():
			ResourceLoader.load_threaded_request(path)
	if _root == null and d < COME and not _planting:
		_plant(d < IN)
	elif _root != null and d > LEAVE and not _planting:
		_root.queue_free()
		_root = null
		_models.clear()
		_asked = false
		life = null
		holds.clear()
		here = false


static func _files() -> PackedStringArray:
	var out := PackedStringArray()
	for t in ["algae_albedo", "algae_normal", "wood_albedo", "wood_normal", "carpet_green_albedo", "carpet_green_normal",
			"carpet_rust_albedo", "carpet_rust_normal", "silt_albedo", "silt_normal", "garden"]:
		out.append(DIR + t + ".png")
	return out


## The models of everything that grows or lies in the garden.
func _scenes() -> PackedStringArray:
	var out := PackedStringArray()
	for t: Dictionary in _facts["trees"]:
		for part in ["", "_fur"]:
			if not out.has(DIR + t["id"] + part + ".glb"):
				out.append(DIR + t["id"] + part + ".glb")
	for id: String in _facts["kinds"]:
		out.append_array([DIR + id + ".glb", DIR + id + "_far.glb"])
	return out


func _fetch(path: String) -> Resource:
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return load(path)
	return ResourceLoader.load_threaded_get(path)


## Waits for the next frame when this one has had its share.
func _breath(now: bool) -> void:
	var spent := Time.get_ticks_usec() - _slice_t0
	if now or spent < SLICE_USEC:
		return
	last_ms = spent / 1000.0
	worst_ms = maxf(worst_ms, last_ms)
	await get_tree().process_frame
	_slice_t0 = Time.get_ticks_usec()


## Plants the garden, a little every frame or all of it `now`.
func _plant(now: bool) -> void:
	_planting = true
	_slice_t0 = Time.get_ticks_usec()
	_root = Node3D.new()
	_root.name = "Garden"
	add_child(_root)
	var tex := {}
	for path in _files():
		tex[path.get_file().get_basename()] = _fetch(path)
		await _breath(now)
	Game.instance.terrain.paint_garden(tex)
	await _survey(now)
	await _pad(now)
	var carpet := _algae_material(tex, FAR_END)
	await _breath(now)
	var soft := _algae_material(tex, 0.0)
	var wood := ShaderMaterial.new()
	wood.shader = load("res://shaders/wood.gdshader")
	wood.set_shader_parameter("albedo_tex", tex["wood_albedo"])
	wood.set_shader_parameter("normal_tex", tex["wood_normal"])
	wood.set_shader_parameter("silt_tex", tex["silt_albedo"])
	await _breath(now)
	# the trees first: they are what one sees from afar
	var about: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "wood.json"))
	await _breath(now)
	for t: Dictionary in _facts["trees"]:
		for part in ["", "_fur"]:
			_mesh(t["id"] + part)
			await _breath(now)
		if _root == null:
			break
		_stand(t, about[t["id"]], wood, soft)
		await _breath(now)
	_known = true
	if _root:
		life = GardenLife.new()
		_root.add_child(life)
		life.setup(self, _facts["horses"], holds, _facts["bare"])
	await _breath(now)
	await _sow(carpet, now)
	here = _root != null
	_planting = false


static func _algae_material(tex: Dictionary, range_end: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/carpet.gdshader")
	m.set_shader_parameter("albedo_tex", tex["algae_albedo"])
	m.set_shader_parameter("normal_tex", tex["algae_normal"])
	m.set_shader_parameter("range_end", range_end)
	var cut := PackedVector4Array()
	for c: Array in JSON.parse_string(FileAccess.get_file_as_string(DIR + "algae.json"))["cut"]:
		cut.append(Vector4(c[0], c[1], c[2], c[3]))
	m.set_shader_parameter("cut", cut)
	return m


## The mesh of a model just as it was imported: nothing is read back from the graphics card.
## (tools/texture_imports.py keeps the importer from thinning the cards out with distance.)
func _mesh(id: String) -> Mesh:
	if not _models.has(id):
		var scene := (_fetch(DIR + id + ".glb") as PackedScene).instantiate()
		_models[id] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
	return _models[id]


# ----------------------------------------------------------------- the ground

## Takes the height of the ground at the corners of the squares it is drawn with.
func _survey(now: bool) -> void:
	_swell = FileAccess.get_file_as_bytes(DIR + "garden_swell.bin")
	_fine = _facts["swell"][0]
	var nx := int(RECT.size.x / Terrain.STEP) + 2
	var nz := int(RECT.size.y / Terrain.STEP) + 2
	_low.resize(nx * nz)
	for j in nz:
		for i in nx:
			_low[j * nx + i] = Terrain.height_at(RECT.position.x + i * Terrain.STEP, _z0() + j * Terrain.STEP)
		await _breath(now)


## The squares of the ground start at even metres, RECT at an odd one.
static func _z0() -> float:
	return floorf(RECT.position.y / Terrain.STEP) * Terrain.STEP


## The ground as it is drawn (Terrain.height_fast, without its chunks) at (x, z).
func _ground(x: float, z: float) -> float:
	var nx := int(RECT.size.x / Terrain.STEP) + 2
	var fx := (x - RECT.position.x) / Terrain.STEP
	var fz := (z - _z0()) / Terrain.STEP
	var i := clampi(int(fx), 0, nx - 2)
	var j := clampi(int(fz), 0, int(RECT.size.y / Terrain.STEP))
	var tx := fx - i
	var tz := fz - j
	var a := j * nx + i
	if tx + tz <= 1.0:
		return _low[a] + (_low[a + 1] - _low[a]) * tx + (_low[a + nx] - _low[a]) * tz
	var d := _low[a + nx + 1]
	return d + (_low[a + nx] - d) * (1.0 - tx) + (_low[a + 1] - d) * (1.0 - tz)


## The top of the carpet at (x, z).
func _carpet(x: float, z: float) -> float:
	var nx := roundi(RECT.size.x / _fine) + 1
	var fx := (x - RECT.position.x) / _fine
	var fz := (z - RECT.position.y) / _fine
	var i := clampi(int(fx), 0, nx - 2)
	var j := clampi(int(fz), 0, roundi(RECT.size.y / _fine) - 1)
	var a := j * nx + i
	var tx := clampf(fx - i, 0.0, 1.0)
	var up := lerpf(lerpf(_swell[a], _swell[a + 1], tx), lerpf(_swell[a + nx], _swell[a + nx + 1], tx), clampf(fz - j, 0.0, 1.0))
	return _ground(x, z) + up / 255.0 * float(_facts["swell"][1]) - float(_facts["swell"][2])


## What one can rest on at (x, z): the ground, or the carpet where it stands over it.
func top(x: float, z: float) -> float:
	return maxf(_ground(x, z), _carpet(x, z))


## The carpet lies on the ground in swells that the ground, drawn every two metres, has not:
## a mesh of its own over it, painted alike, which dips under it where the silt is bare.
func _pad(now: bool) -> void:
	const SIDE := 40             # squares along a piece: 8 m
	var nx := roundi(RECT.size.x / _fine)
	var nz := roundi(RECT.size.y / _fine)
	var m := SIDE + 1
	var order := PackedInt32Array()
	for j in SIDE:
		for i in SIDE:
			var a := j * m + i
			order.append_array([a, a + 1, a + m, a + 1, a + m + 1, a + m])
	for cz in nz / SIDE:
		for cx in nx / SIDE:
			var high := false
			for j in range(0, m, 4):
				for i in range(0, m, 4):
					high = high or _swell[(cz * SIDE + j) * (nx + 1) + cx * SIDE + i] > 18
			if not high:
				continue
			# a row more on each side, for the normals
			var hs := PackedFloat32Array()
			hs.resize((m + 2) * (m + 2))
			for j in m + 2:
				for i in m + 2:
					hs[j * (m + 2) + i] = _carpet(RECT.position.x + (cx * SIDE + i - 1) * _fine, RECT.position.y + (cz * SIDE + j - 1) * _fine)
				await _breath(now)
			var at := PackedVector3Array()
			var up := PackedVector3Array()
			var tint := PackedColorArray()
			at.resize(m * m)
			up.resize(m * m)
			tint.resize(m * m)
			tint.fill(Color(0.42, 0.36, 0.25, 1.0))
			for j in m:
				for i in m:
					var b := (j + 1) * (m + 2) + i + 1
					at[j * m + i] = Vector3(RECT.position.x + (cx * SIDE + i) * _fine, hs[b], RECT.position.y + (cz * SIDE + j) * _fine)
					up[j * m + i] = Vector3(hs[b - 1] - hs[b + 1], 2.0 * _fine, hs[b - m - 2] - hs[b + m + 2]).normalized()
				await _breath(now)
			if _root == null:
				return
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = at
			arrays[Mesh.ARRAY_NORMAL] = up
			arrays[Mesh.ARRAY_COLOR] = tint
			arrays[Mesh.ARRAY_INDEX] = order
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, Game.instance.terrain.material())
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.visibility_range_end = 38.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if Settings.quality >= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_root.add_child(mi)
			# one lies on it as on a mattress: a little into the clumps, never through to the
			# ground underneath
			var bed := StaticBody3D.new()
			bed.name = "Bed"
			bed.collision_layer = WorldDecor.LIVING
			bed.collision_mask = 0
			var shape := HeightMapShape3D.new()
			shape.map_width = m
			shape.map_depth = m
			var soft := PackedFloat32Array()
			soft.resize(m * m)
			for k in m * m:
				soft[k] = at[k].y - 0.08
			shape.map_data = soft
			var cs := CollisionShape3D.new()
			cs.shape = shape
			bed.add_child(cs)
			bed.transform = Transform3D(Basis.from_scale(Vector3(_fine, 1.0, _fine)),
					Vector3(RECT.position.x + (cx + 0.5) * SIDE * _fine, 0.0, RECT.position.y + (cz + 0.5) * SIDE * _fine))
			_root.add_child(bed)
			await _breath(now)


# ----------------------------------------------------------------- the trees

func _stand(t: Dictionary, about: Dictionary, wood: Material, soft: Material) -> void:
	var c := Vector2(t["at"][0], t["at"][1])
	var k := float(t["scale"])
	# across the ground it lies on
	var lie := 2.2
	var up := Vector3(_ground(c.x - lie, c.y) - _ground(c.x + lie, c.y), 2.0 * lie, _ground(c.x, c.y - lie) - _ground(c.x, c.y + lie)).normalized()
	var turn := Seabed.basis_up(up, deg_to_rad(float(t["yaw"])), 1.0)
	var xf := Transform3D(turn, Vector3(c.x, _ground(c.x, c.y), c.y))
	for part in ["", "_fur"]:
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh(t["id"] + part)
		mi.material_override = wood if part == "" else soft
		mi.transform = Transform3D(turn.scaled(Vector3.ONE * k), xf.origin)
		mi.visibility_range_end = 75.0 if part == "" else 15.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part == "" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "Wood"
	body.collision_layer = 1
	body.collision_mask = 0
	for s: Array in about["solid"]:
		var a := xf * (Vector3(s[0], s[1], s[2]) * k)
		var b := xf * (Vector3(s[3], s[4], s[5]) * k)
		var shape := CapsuleShape3D.new()
		shape.radius = float(s[6]) * k
		shape.height = a.distance_to(b) + 2.0 * shape.radius
		var cs := CollisionShape3D.new()
		cs.shape = shape
		var along := (b - a).normalized()
		cs.transform = Transform3D(Basis(Quaternion(Vector3.UP, along)), (a + b) * 0.5)
		body.add_child(cs)
		# what is thick and rises from the ground: the fish swim round it
		if not _known and shape.radius > 0.07 and minf(a.y, b.y) < _ground(a.x, a.z) + 0.8:
			var m := (a + b) * 0.5
			WorldDecor.add_obstacle(m.x, m.z, shape.radius + Vector2(a.x - b.x, a.z - b.z).length() * 0.5, maxf(a.y, b.y) + shape.radius)
	_root.add_child(body, true)     # with all its shapes: the engine puts them together once
	var twigs := []
	for h: Array in about["holds"]:
		twigs.append([xf * (Vector3(h[0], h[1], h[2]) * k), (turn * Vector3(h[3], h[4], h[5])).normalized()])
	holds.append(twigs)


# ----------------------------------------------------------------- the carpet

## Every clump stands on the swells of the carpet, leaning with them; the squares of a few
## metres are drawn whole near the diver and with a few cards beyond.
func _sow(mat: Material, now: bool) -> void:
	var rows := FileAccess.get_file_as_bytes(DIR + "garden.bin").to_float32_array()
	var kinds: Array = _facts["kinds"]
	var whole: Array[Mesh] = []
	var few: Array[Mesh] = []
	await _breath(now)
	for id: String in kinds:
		whole.append(_mesh(id))
		await _breath(now)
		few.append(_mesh(id + "_far"))
		await _breath(now)
	for run: Array in _facts["runs"]:
		var first := int(run[3])
		var n := int(run[4])
		var buf := PackedFloat32Array()
		buf.resize(n * 12)
		for i in n:
			var r := (first + i) * 4
			var x := rows[r]
			var z := rows[r + 1]
			var s := rows[r + 3]
			var y := _carpet(x, z)
			var dx := clampf((_carpet(x + 0.25, z) - y) * 3.0, -0.6, 0.6)
			var dz := clampf((_carpet(x, z + 0.25) - y) * 3.0, -0.6, 0.6)
			y -= 0.02
			var c := cos(rows[r + 2]) * s
			var d := sin(rows[r + 2]) * s
			# sheared to the slope rather than tilted: the sprigs keep upright
			var o := i * 12
			buf[o] = c
			buf[o + 1] = 0.0
			buf[o + 2] = d
			buf[o + 3] = x
			buf[o + 4] = c * dx - d * dz
			buf[o + 5] = s
			buf[o + 6] = d * dx + c * dz
			buf[o + 7] = y
			buf[o + 8] = -d
			buf[o + 9] = 0.0
			buf[o + 10] = c
			buf[o + 11] = z
			if (i & 31) == 31:
				await _breath(now)
		if _root == null:
			return
		var kind := int(run[2])
		_group(whole[kind], buf, n, mat, 0.0, NEAR_END)
		_group(few[kind], buf, n, mat, NEAR_END, FAR_END + 4.0)
		await _breath(now)


func _group(mesh: Mesh, buf: PackedFloat32Array, n: int, mat: Material, from: float, to: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if from == 0.0 and Settings.quality >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mi)
