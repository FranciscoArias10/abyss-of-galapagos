class_name Terrain
extends StaticBody3D
## Procedural Galápagos seafloor: a shallow reef shelf around the spawn,
## volcanic basalt slopes, a hydrothermal vent basin to the east and a deep
## trench to the south-west. height_at() is deterministic so every system
## (flora, creatures, base legs) can query the ground without raycasts.

const SIZE := 480.0
const STEP := 2.0
const HALF := SIZE * 0.5
const VENT_CENTER := Vector2(130.0, 70.0)

static var _n1: FastNoiseLite
static var _n2: FastNoiseLite
static var _n3: FastNoiseLite


static func _init_noise() -> void:
	if _n1 != null:
		return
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


static func sstep(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func trench_center_x(z: float) -> float:
	return -70.0 + 28.0 * sin(z * 0.018)


static func trench_factor(x: float, z: float) -> float:
	var tx := (x - trench_center_x(z)) / 34.0
	return exp(-tx * tx) * sstep(-10.0, -110.0, z)


static func vent_factor(x: float, z: float) -> float:
	var vd := Vector2(x, z).distance_to(VENT_CENTER)
	return exp(-(vd * vd) / (55.0 * 55.0))


static func height_at(x: float, z: float) -> float:
	_init_noise()
	var h := -24.0 + _n1.get_noise_2d(x, z) * 11.0 + _n2.get_noise_2d(x, z) * 2.2
	# pillow-lava lumps
	h += (1.0 - clampf(_n3.get_noise_2d(x, z) + 0.5, 0.0, 1.0)) * 1.6
	var d := Vector2(x, z).length()
	h += (1.0 - sstep(20.0, 60.0, d)) * 6.0          # spawn shelf
	h -= sstep(100.0, 230.0, d) * 48.0               # outer drop-off
	h -= trench_factor(x, z) * 165.0                 # Wolf Trench
	h -= vent_factor(x, z) * 30.0                    # Fernandina vent basin
	var edge := maxf(absf(x), absf(z))
	h -= sstep(HALF - 70.0, HALF, edge) * 110.0      # shelf edge: drops into the open ocean
	return minf(h, -4.0)


static func normal_at(x: float, z: float) -> Vector3:
	var e := 1.5
	var hl := height_at(x - e, z)
	var hr := height_at(x + e, z)
	var hd := height_at(x, z - e)
	var hu := height_at(x, z + e)
	return Vector3(hl - hr, 2.0 * e, hd - hu).normalized()


static func biome_at(p: Vector3) -> String:
	if trench_factor(p.x, p.z) > 0.35 and p.y < -60.0:
		return "Wolf Trench"
	if vent_factor(p.x, p.z) > 0.3:
		return "Fernandina Vent Field"
	if Vector2(p.x, p.z).length() < 95.0:
		return "Bolívar Reef Shelf"
	return "Basalt Slopes"


func build() -> void:
	collision_layer = 1
	collision_mask = 0
	var n := int(SIZE / STEP) + 1
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for j in n:
		var z := -HALF + j * STEP
		for i in n:
			heights[j * n + i] = height_at(-HALF + i * STEP, z)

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
			var x := -HALF + i * STEP
			var z := -HALF + j * STEP
			var h := heights[idx]
			var hl := heights[j * n + maxi(i - 1, 0)]
			var hr := heights[j * n + mini(i + 1, n - 1)]
			var hd := heights[maxi(j - 1, 0) * n + i]
			var hu := heights[mini(j + 1, n - 1) * n + i]
			var nrm := Vector3(hl - hr, 2.0 * STEP, hd - hu).normalized()
			verts[idx] = Vector3(x, h, z)
			normals[idx] = nrm
			uvs[idx] = Vector2(x, z) * 0.05
			colors[idx] = _color_for(x, z, h, nrm.y)

	var indices := PackedInt32Array()
	indices.resize((n - 1) * (n - 1) * 6)
	var k := 0
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			var b := a + 1
			var c := a + n
			var d := c + 1
			indices[k] = a
			indices[k + 1] = b
			indices[k + 2] = c
			indices[k + 3] = b
			indices[k + 4] = d
			indices[k + 5] = c
			k += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/seafloor.gdshader")
	mat.set_shader_parameter("detail_nrm", _noise_tex(0.04, 5, true, 10.0, 512))
	mat.set_shader_parameter("macro", _noise_tex(0.02, 4, false, 0.0, 256))
	mat.set_shader_parameter("grain", _noise_tex(0.35, 2, false, 0.0, 512))
	mesh.surface_set_material(0, mat)

	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	add_child(cs)


func _color_for(x: float, z: float, h: float, up: float) -> Color:
	var sand := Color(0.52, 0.43, 0.3)
	var basalt := Color(0.09, 0.085, 0.09)
	var ash := Color(0.3, 0.28, 0.27)
	var ochre := Color(0.45, 0.2, 0.07)
	var steep := 1.0 - sstep(0.65, 0.9, up)
	var depthk := sstep(-30.0, -90.0, h)
	var c := sand.lerp(ash, depthk)
	c = c.lerp(basalt, maxf(steep, trench_factor(x, z) * 0.9))
	c = c.lerp(ochre, vent_factor(x, z) * 0.7 * (1.0 - steep * 0.5))
	var nn := _n2.get_noise_2d(x * 3.0, z * 3.0) * 0.06
	var sandy := (1.0 - steep) * (1.0 - trench_factor(x, z) * 0.9) * (1.0 - vent_factor(x, z) * 0.6) * (1.0 - depthk * 0.4)
	return Color(c.r + nn, c.g + nn, c.b + nn, clampf(sandy, 0.0, 1.0))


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