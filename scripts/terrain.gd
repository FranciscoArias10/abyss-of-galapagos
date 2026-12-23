class_name Terrain
extends Node3D
## The Galápagos archipelago at 1:100 scale (4 × 4 km). Coastlines come from
## the real island outlines (tools/gen_world.py → assets/data/world_*.bin):
## a signed distance to the coast drives beaches, reef shelves, drop-offs into
## the deep and the volcanic islands themselves. Detailed terrain (mesh,
## collision, rocks and flora) is streamed in 64 m chunks around the diver;
## a coarse mesh of the whole archipelago fills the horizon.
## height_at() is deterministic so every system can query the ground.

const CHUNK := 64.0
const STEP := 2.0
const RADIUS := 2                 # chunks loaded on each side of the diver (5x5 = 25 chunks; FarTerrain stitches seamlessly at 118 m)
const FAR_STEP := 24.0
const OCEAN_MARGIN := 120.0       # open ocean (health drain) starts this far inside the grid edge

static var meta := {}
static var _sdf := PackedFloat32Array()
static var _ids := PackedByteArray()
static var _w := 0
static var _h := 0
static var _cell := 4.0
static var _x0 := 0.0
static var _z0 := 0.0
static var VENT_CENTER := Vector2(130.0, 70.0)
static var TRENCH := Vector2(-300.0, 200.0)
static var _n1: FastNoiseLite
static var _n2: FastNoiseLite
static var _n3: FastNoiseLite
static var _n4: FastNoiseLite

var _chunks := {}          # Vector2i -> StaticBody3D
static var _hs_cache := {}  # Vector2i -> the height samples of a loaded chunk (_build_chunk), for height_fast
var _mat: ShaderMaterial
var _far: MeshInstance3D
var _center := Vector2i(999999, 999999)
var worst_chunk_ms := 0.0


static func load_data() -> void:
	if not _sdf.is_empty():
		return
	var f := FileAccess.open("res://assets/data/world.json", FileAccess.READ)
	meta = JSON.parse_string(f.get_as_text())
	_w = int(meta["w"])
	_h = int(meta["h"])
	_cell = float(meta["cell"])
	_x0 = float(meta["x0"])
	_z0 = float(meta["z0"])
	var raw := FileAccess.get_file_as_bytes("res://assets/data/world_sdf.bin")
	_sdf = raw.decompress(_w * _h * 4, FileAccess.COMPRESSION_DEFLATE).to_float32_array()
	var rid := FileAccess.get_file_as_bytes("res://assets/data/world_ids.bin")
	_ids = rid.decompress(int(meta["id_w"]) * int(meta["id_h"]), FileAccess.COMPRESSION_DEFLATE)
	if meta.get("vent") is Array:
		VENT_CENTER = Vector2(meta["vent"][0], meta["vent"][1])
	if meta.get("trench") is Array:
		TRENCH = Vector2(meta["trench"][0], meta["trench"][1])


static func _init_noise() -> void:
	if _n1 != null:
		return
	load_data()
	_n1 = FastNoiseLite.new()
	_n1.seed = 1835
	_n1.frequency = 0.006
	_n1.fractal_octaves = 4
	_n2 = FastNoiseLite.new()
	_n2.seed = 77
	_n2.frequency = 0.035
	_n2.fractal_octaves = 3
	_n3 = FastNoiseLite.new()
	_n3.seed = 4242
	_n3.noise_type = FastNoiseLite.TYPE_CELLULAR
	_n3.frequency = 0.045
	_n3.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	_n4 = FastNoiseLite.new()
	_n4.seed = 9157
	_n4.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n4.frequency = 0.0135
	_n4.fractal_octaves = 3
	_n4.fractal_gain = 0.55


static func sstep(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Signed distance to the nearest coast in metres (+ sea, - land).
static func coast_distance(x: float, z: float) -> float:
	_init_noise()
	var gx := (x - _x0) / _cell - 0.5
	var gz := (z - _z0) / _cell - 0.5
	var out := 0.0
	if gx < 0.0 or gz < 0.0 or gx > _w - 1.0 or gz > _h - 1.0:
		out = maxf(maxf(-gx, gx - (_w - 1.0)), maxf(-gz, gz - (_h - 1.0))) * _cell
		gx = clampf(gx, 0.0, _w - 1.0)
		gz = clampf(gz, 0.0, _h - 1.0)
	var i := mini(int(gx), _w - 2)
	var j := mini(int(gz), _h - 2)
	var fx := gx - i
	var fz := gz - j
	var k := j * _w + i
	var a := lerpf(_sdf[k], _sdf[k + 1], fx)
	var b := lerpf(_sdf[k + _w], _sdf[k + _w + 1], fx)
	return lerpf(a, b, fz) + out


## Name of the nearest island.
static func island_name(x: float, z: float) -> String:
	_init_noise()
	var ic := float(meta["id_cell"])
	var iw := int(meta["id_w"])
	var i := clampi(int((x - _x0) / ic), 0, iw - 1)
	var j := clampi(int((z - _z0) / ic), 0, int(meta["id_h"]) - 1)
	var id := _ids[j * iw + i]
	if id == 0:
		return ""
	return meta["islands"][id - 1]["name"]


## How far (m) a point is past the edge of the archipelago (0 = inside).
static func outside_amount(x: float, z: float) -> float:
	_init_noise()
	var ex := maxf(_x0 + OCEAN_MARGIN - x, x - (_x0 + _w * _cell - OCEAN_MARGIN))
	var ez := maxf(_z0 + OCEAN_MARGIN - z, z - (_z0 + _h * _cell - OCEAN_MARGIN))
	return maxf(maxf(ex, ez), 0.0)


static func trench_factor(x: float, z: float) -> float:
	var r := Vector2(x, z) - TRENCH
	var u := r.rotated(-0.6)
	return exp(-(u.x * u.x) / (38.0 * 38.0) - (u.y * u.y) / (170.0 * 170.0))


static func vent_factor(x: float, z: float) -> float:
	var vd := Vector2(x, z).distance_to(VENT_CENTER)
	return exp(-(vd * vd) / (55.0 * 55.0))


## Ground height without noise (used for charts).
static func base_height(d: float) -> float:
	if d >= 0.0:
		return -0.4 - 24.0 * (1.0 - exp(-d / 45.0)) - 70.0 * sstep(110.0, 260.0, d) - 90.0 * sstep(300.0, 650.0, d)
	var l := -d
	return -0.4 + 1.3 * sstep(0.0, 10.0, l) + 16.0 * (1.0 - exp(-l / 110.0)) + 8.0 * sstep(150.0, 350.0, l)


## Where an old lava flow crops out of the sand: 0 = loose sand, 1 = bare
## pahoehoe rock, over about a third of the seabed of the whole archipelago.
## The flows lie mostly where life gathers (Seabed.eco_field): they are what
## it holds on to, and the clearings between them stay sand.
static func lava_field(x: float, z: float) -> float:
	return maxf(_flows(x, z), Camano.lava(x, z))


static func _flows(x: float, z: float) -> float:
	_init_noise()
	return sstep(0.02, 0.17, _n4.get_noise_2d(x, z) * 0.62 + Seabed.eco_raw(x, z) * 0.42)


static func height_at(x: float, z: float) -> float:
	return Caves.level(x, z, raw_height(x, z))


## The ground as it was before the caves opened in it (Caves.level).
static func raw_height(x: float, z: float) -> float:
	_init_noise()
	var d := coast_distance(x, z)
	var h := base_height(d)
	var n1 := _n1.get_noise_2d(x, z)
	var n2 := _n2.get_noise_2d(x, z)
	var lumps := 1.0 - clampf(_n3.get_noise_2d(x, z) + 0.5, 0.0, 1.0)
	if d >= 0.0:
		var amp := sstep(6.0, 70.0, d)
		h += (n1 * 11.0 + n2 * 2.2 + lumps * 1.6) * amp + n2 * 0.6 * (1.0 - amp)
		var sea := sstep(25.0, 90.0, d)
		h -= trench_factor(x, z) * 165.0 * sea
		h -= vent_factor(x, z) * 30.0 * sea
		# the flows stand a little over the sand, in swells and hollows
		var lava := _flows(x, z) * sstep(8.0, 45.0, d)
		if lava > 0.0:
			h += lava * (0.35 + 1.5 * absf(_n2.get_noise_2d(x * 2.6 + 91.0, z * 2.6)))
	else:
		var inland := sstep(4.0, 40.0, -d)
		h += (n1 * 4.0 + n2 * 1.2 + lumps * 0.8) * inland
	return Camano.level(x, z, h)


## Gentle swells of the sand, about -1 .. 1.
static func ripple(x: float, z: float) -> float:
	return _n2.get_noise_2d(x * 2.4, z * 2.4) * 2.0


## The ground as it is drawn: the height on the triangles of the loaded chunk
## under (x, z), from the samples _build_chunk keeps; several times cheaper
## than height_at's noise, for the swimmers' every frame. height_at off the
## loaded chunks.
static func height_fast(x: float, z: float) -> float:
	var k := Vector2i(floori(x / CHUNK), floori(z / CHUNK))
	if not _hs_cache.has(k):
		return height_at(x, z)
	var hs: PackedFloat32Array = _hs_cache[k]
	var n := int(CHUNK / STEP) + 1
	var fx := (x - k.x * CHUNK) / STEP
	var fz := (z - k.y * CHUNK) / STEP
	var i := mini(floori(fx), n - 2)
	var j := mini(floori(fz), n - 2)
	var tx := fx - i
	var tz := fz - j
	var m := n + 2
	var b := (j + 1) * m + i + 1
	# the two triangles of the quad, split along its b-c diagonal (_grid_mesh)
	if tx + tz <= 1.0:
		return hs[b] + (hs[b + 1] - hs[b]) * tx + (hs[b + m] - hs[b]) * tz
	var h11 := hs[b + m + 1]
	return h11 + (hs[b + m] - h11) * (1.0 - tx) + (hs[b + 1] - h11) * (1.0 - tz)


## normal_at on the ground as it is drawn (height_fast).
static func normal_fast(x: float, z: float) -> Vector3:
	var e := 1.5
	return Vector3(height_fast(x - e, z) - height_fast(x + e, z), 2.0 * e, height_fast(x, z - e) - height_fast(x, z + e)).normalized()


static func normal_at(x: float, z: float) -> Vector3:
	var e := 1.5
	var hl := height_at(x - e, z)
	var hr := height_at(x + e, z)
	var hd := height_at(x, z - e)
	var hu := height_at(x, z + e)
	return Vector3(hl - hr, 2.0 * e, hd - hu).normalized()


static func biome_at(p: Vector3) -> String:
	var d := coast_distance(p.x, p.z)
	var isl := island_name(p.x, p.z)
	var cave := Caves.near(p, 0.5)
	if not cave.is_empty() and Caves.where(cave, p)["inside"]:
		return cave["name"]
	if Camano.at(p):
		return Camano.NAME
	if d < 0.0:
		return "Isla %s" % isl
	if trench_factor(p.x, p.z) > 0.35 and p.y < -60.0:
		return "Fosa de %s" % isl
	if vent_factor(p.x, p.z) > 0.3:
		return "Fumarolas de %s" % isl
	if Vector2(p.x, p.z).length() < 160.0:
		return "Canal Bolívar"
	if outside_amount(p.x, p.z) > 0.0:
		return "Mar abierto"
	if d < 80.0:
		return "Costa de %s" % isl
	if d < 320.0:
		return "Aguas de %s" % isl
	return "Océano · cerca de %s" % isl


## What the ground is drawn with.
func material() -> ShaderMaterial:
	return _mat


## The seabed in the garden of Camaño is painted with its carpet (tex: the pictures of
## assets/camano by name).
func paint_garden(tex: Dictionary) -> void:
	for t: Array in [["garden_map", "garden"], ["carpet_green_tex", "carpet_green_albedo"], ["carpet_green_nrm", "carpet_green_normal"],
			["carpet_rust_tex", "carpet_rust_albedo"], ["carpet_rust_nrm", "carpet_rust_normal"], ["silt_tex", "silt_albedo"], ["silt_nrm", "silt_normal"]]:
		_mat.set_shader_parameter(t[0], tex[t[1]])


# ------------------------------------------------------------------ streaming

func build() -> void:
	_init_noise()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/seafloor.gdshader")
	_mat.set_shader_parameter("detail_nrm", _noise_tex(0.04, 5, true, 10.0, 512))
	_mat.set_shader_parameter("macro", macro_tex())
	_mat.set_shader_parameter("garden_rect", Vector4(Camano.RECT.position.x, Camano.RECT.position.y, 1.0 / Camano.RECT.size.x, 1.0 / Camano.RECT.size.y))
	# close-up maps of the open seabed (tools/blender/make_seabed_maps.py); the
	# shell grit is a global of project.godot, the rocks' sandy foot uses it too
	for tex: String in ["ripple", "grain", "lava_albedo", "lava_normal", "moss_albedo", "moss_normal"]:
		_mat.set_shader_parameter(tex + "_tex", load("res://assets/textures/seafloor/%s.png" % tex))
	_build_far()
	update_around(Vector3.ZERO, true)


## Loads the chunks around a point (all at once when sync, else a few per call)
## and frees the ones that are far away.
func update_around(p: Vector3, sync := false) -> void:
	var c := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	var need: Array[Vector2i] = []
	for dz in range(-RADIUS, RADIUS + 1):
		for dx in range(-RADIUS, RADIUS + 1):
			var k := c + Vector2i(dx, dz)
			if not _chunks.has(k):
				need.append(k)
	if need.is_empty() and c == _center:
		return
	_center = c
	need.sort_custom(func(a, b): return (a - c).length_squared() < (b - c).length_squared())
	# the chunks right around the diver are never allowed to be missing (built
	# whole, now); farther ones stream in, one per frame, their rocks and plants
	# built over the next frames (WorldDecor.stream)
	var far_built := false
	for k in need:
		var near := (k - c).length_squared() <= 2
		if not sync and not near and far_built:
			break
		var tb := Time.get_ticks_usec()
		WorldDecor.stream = not sync and not near
		_chunks[k] = _build_chunk(k)
		WorldDecor.stream = false
		far_built = far_built or not near
		worst_chunk_ms = maxf(worst_chunk_ms, (Time.get_ticks_usec() - tb) / 1000.0)
	for k in _chunks.keys():
		if absi(k.x - c.x) > RADIUS + 1 or absi(k.y - c.y) > RADIUS + 1:
			_chunks[k].queue_free()
			_chunks.erase(k)
			_hs_cache.erase(k)


func _process(_delta: float) -> void:
	var g := Game.instance
	if g and g.player:
		var p := g.player.global_position
		Formations.scout(p)
		var far_jump := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK)) - _center
		update_around(p, far_jump.length_squared() > 8)


func chunk(key: Vector2i) -> Node3D:
	return _chunks.get(key)


func loaded_chunk_count() -> int:
	return _chunks.size()


static var _macro: NoiseTexture2D

## The large soft variation of the ground, the caves' rock shares it.
static func macro_tex() -> NoiseTexture2D:
	if _macro == null:
		_macro = _noise_tex(0.02, 4, false, 0.0, 256)
	return _macro


func _build_chunk(key: Vector2i) -> StaticBody3D:
	var n := int(CHUNK / STEP) + 1
	var ox := key.x * CHUNK
	var oz := key.y * CHUNK
	# heights with a 1-sample border for normals
	var m := n + 2
	var hs := PackedFloat32Array()
	hs.resize(m * m)
	for j in m:
		for i in m:
			hs[j * m + i] = height_at(ox + (i - 1) * STEP, oz + (j - 1) * STEP)
	_hs_cache[key] = hs
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(n * n)
	normals.resize(n * n)
	colors.resize(n * n)
	uvs.resize(n * n)
	for j in n:
		for i in n:
			var idx := j * n + i
			var b := (j + 1) * m + i + 1
			var x := ox + i * STEP
			var z := oz + j * STEP
			var h := hs[b]
			var nrm := Vector3(hs[b - 1] - hs[b + 1], 2.0 * STEP, hs[b - m] - hs[b + m]).normalized()
			verts[idx] = Vector3(x, h, z)
			normals[idx] = nrm
			uvs[idx] = Vector2(x, z) * 0.05
			colors[idx] = color_for(x, z, h, nrm.y)
	var mesh := _grid_mesh(verts, normals, colors, uvs, n, n, Caves.gaps_in(Rect2(ox, oz, CHUNK, CHUNK)))
	var body := StaticBody3D.new()
	body.name = "Chunk_%d_%d" % [key.x, key.y]
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	WorldDecor.populate_chunk(body, key, CHUNK, hs, m)
	return body


## gaps: circles (x, z, radius) no square of the grid may touch: the caves open there.
func _grid_mesh(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, uvs: PackedVector2Array, nx: int, nz: int,
		gaps: Array[Vector4] = []) -> ArrayMesh:
	var indices := PackedInt32Array()
	indices.resize((nx - 1) * (nz - 1) * 6)
	var k := 0
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			var gone := false
			for g in gaps:
				var v := verts[a]
				var w := verts[d]
				var q := Vector2(clampf(g.x, v.x, w.x) - g.x, clampf(g.y, v.z, w.z) - g.y)
				gone = gone or q.length_squared() < g.z * g.z
			if gone:
				continue
			indices[k] = a
			indices[k + 1] = b
			indices[k + 2] = c
			indices[k + 3] = b
			indices[k + 4] = d
			indices[k + 5] = c
			k += 6
	indices.resize(k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _mat)
	return mesh


## Coarse mesh of the whole archipelago (no collision). The shader cuts a hole
## around the diver where the detailed chunks are.
func _build_far() -> void:
	var x0 := _x0 - 200.0
	var z0 := _z0 - 200.0
	var nx := int((_w * _cell + 400.0) / FAR_STEP) + 1
	var nz := int((_h * _cell + 400.0) / FAR_STEP) + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(nx * nz)
	normals.resize(nx * nz)
	colors.resize(nx * nz)
	uvs.resize(nx * nz)
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for j in nz:
		for i in nx:
			hs[j * nx + i] = raw_height(x0 + i * FAR_STEP, z0 + j * FAR_STEP) - 0.4
	for j in nz:
		for i in nx:
			var idx := j * nx + i
			var x := x0 + i * FAR_STEP
			var z := z0 + j * FAR_STEP
			var hl := hs[j * nx + maxi(i - 1, 0)]
			var hr := hs[j * nx + mini(i + 1, nx - 1)]
			var hd := hs[maxi(j - 1, 0) * nx + i]
			var hu := hs[mini(j + 1, nz - 1) * nx + i]
			var nrm := Vector3(hl - hr, 2.0 * FAR_STEP, hd - hu).normalized()
			verts[idx] = Vector3(x, hs[idx], z)
			normals[idx] = nrm
			uvs[idx] = Vector2(x, z) * 0.05
			colors[idx] = color_for(x, z, hs[idx], nrm.y)
	var mesh := _grid_mesh(verts, normals, colors, uvs, nx, nz)
	var fm := _mat.duplicate() as ShaderMaterial
	fm.set_shader_parameter("hole_radius", RADIUS * CHUNK - 10.0)
	mesh.surface_set_material(0, fm)
	_far = MeshInstance3D.new()
	_far.name = "FarTerrain"
	_far.mesh = mesh
	_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_far)


static func color_for(x: float, z: float, h: float, up: float) -> Color:
	var sand := Color(0.52, 0.43, 0.3)
	var basalt := Color(0.09, 0.085, 0.09)
	var ash := Color(0.3, 0.28, 0.27)
	var ochre := Color(0.45, 0.2, 0.07)
	var steep := 1.0 - sstep(0.65, 0.9, up)
	var tf := trench_factor(x, z)
	var vf := vent_factor(x, z)
	var nn := _n2.get_noise_2d(x * 3.0, z * 3.0) * 0.06
	if h > -0.2:
		# islands: pale beach, then black lava rock with dry scrub (palo santo) patches
		# young black lava near the coast, older reddish-brown flows inland, dry
		# yellowed scrub patches, and green humid highlands on the big islands
		var lava := Color(0.075, 0.07, 0.068)
		var old_lava := Color(0.24, 0.16, 0.12)
		var scrub := Color(0.42, 0.38, 0.24)
		var green := Color(0.16, 0.26, 0.09)
		var flows := sstep(-0.3, 0.3, _n2.get_noise_2d(x * 0.5, z * 0.5))
		var veg := sstep(0.0, 0.45, _n1.get_noise_2d(x * 4.0, z * 4.0)) * sstep(2.5, 6.0, h) * (1.0 - steep)
		var rock := Camano.lava(x, z)
		var c := sand.lightened(0.25).lerp(lava.lerp(old_lava, flows * 0.7 * (1.0 - rock)), maxf(sstep(0.6, 2.2, h), rock))
		c = c.lerp(scrub, veg * 0.55)
		c = c.lerp(green, sstep(11.0, 17.0, h) * (0.6 + 0.4 * veg))
		var beach := (1.0 - sstep(0.6, 2.0, h)) * (1.0 - steep) * (1.0 - rock)
		return Color(c.r + nn, c.g + nn, c.b + nn, beach)
	var depthk := sstep(-30.0, -90.0, h)
	var reef_zone := (1.0 - sstep(-22.0, -45.0, h)) * sstep(-0.3, -1.5, h)
	var moss_n := sstep(-0.1, 0.45, _n1.get_noise_2d(x * 1.8, z * 1.8) + _n2.get_noise_2d(x * 0.7, z * 0.7) * 0.5)
	var mossy_floor := Color(0.24, 0.34, 0.16)
	var c2 := sand.lerp(mossy_floor, moss_n * reef_zone * 0.48)
	c2 = c2.lerp(ash, depthk)
	c2 = c2.lerp(basalt, maxf(steep, tf * 0.9))
	c2 = c2.lerp(ochre, vf * 0.7 * (1.0 - steep * 0.5))
	var sandy := (1.0 - steep) * (1.0 - tf * 0.9) * (1.0 - vf * 0.6) * (1.0 - depthk * 0.4)
	sandy *= 1.0 - maxf(_flows(x, z) * sstep(4.0, 14.0, coast_distance(x, z)), Camano.lava(x, z))
	# round the mouth of a cave the lava that roofs it lies bare
	sandy *= 1.0 - 0.85 * Caves.bare(x, z)
	return Color(c2.r + nn, c2.g + nn, c2.b + nn, clampf(sandy, 0.0, 1.0))


static func _noise_tex(freq: float, octaves: int, normal: bool, bump: float, size: int) -> NoiseTexture2D:
	var nt := NoiseTexture2D.new()
	var nn := FastNoiseLite.new()
	nn.frequency = freq
	nn.fractal_octaves = octaves
	nt.noise = nn
	nt.seamless = true
	nt.width = size
	nt.height = size
	if normal:
		nt.as_normal_map = true
		nt.bump_strength = bump
	else:
		nt.normalize = true
	return nt
