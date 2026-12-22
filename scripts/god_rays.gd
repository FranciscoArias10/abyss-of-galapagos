class_name GodRays
extends MultiMeshInstance3D
## Underwater sunbeams: soft light shafts hanging from the surface along the
## sun's direction refracted into the water (Snell, n = 1.33).
##
## Each shaft is a ribbon that the shader (shaders/god_rays.gdshader) turns
## about the shaft's own axis to face the camera, so it reads the same from any
## angle: looking up, the shafts converge toward the sun like real light rays,
## and there is no edge-on angle where a shaft vanishes. The shaft fades
## softly where it meets the seabed or a rock (scene depth), near the camera
## and into the haze, and is brighter when you look toward the light.
##
## Shafts sit on a fixed world grid (one shaft at most per cell, chosen by a
## hash of the cell), so while you swim the shafts in view stay exactly where
## they are; cells only enter or leave the window at its rim, where the shafts
## are already faded out. Nothing pops. The window has to reach that far in
## every direction: the shafts are parallel slanted lines, and one whose top is
## HALF * CELL from yours across the slant passes only HALF * CELL * cos(slant)
## from you (cos 49 deg = 0.66 for the lowest sun the refraction allows), so
## HALF * CELL * 0.66 must exceed the fade-out distance of the layer.

const CELL := 5.0            # metres per grid cell
const HALF := 12             # 25 x 25 cells: 60 m * 0.66 = 40 m > the 38 m fade-out
const SEGMENTS := 10         # rows along each ribbon
const CHANCE := 0.4          # share of cells that hold a shaft
const MAX_LEN := 34.0        # longest shaft (m)
const FINE_CELL := 2.5       # thin close-range shafts
const FINE_HALF := 9         # 19 x 19 cells: 22.5 m * 0.66 = 14.9 m > their 13.5 m fade-out
const FINE_CHANCE := 0.35
const MAX_SKY := 12          # beams through the holes of the lava tubes and caves near

var mat: ShaderMaterial
var _cell := Vector2i(1 << 30, 1 << 30)
var _fine := Vector2i(1 << 30, 1 << 30)
var _axis := Vector3.DOWN
var _shafts := {}            # Vector3i(cell x, cell z, layer) -> shaft data (see _shaft)


func build() -> void:
	name = "GodRays"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _ribbon()
	mm.instance_count = (HALF * 2 + 1) * (HALF * 2 + 1) + (FINE_HALF * 2 + 1) * (FINE_HALF * 2 + 1) + MAX_SKY
	mm.visible_instance_count = 0
	# the shader places the vertices: cull against the whole window instead
	var box := AABB(Vector3(-CELL * (HALF + 8), -MAX_LEN - 4.0, -CELL * (HALF + 8)),
			Vector3(CELL * (HALF + 8) * 2.0, MAX_LEN + 8.0, CELL * (HALF + 8) * 2.0))
	mm.custom_aabb = box
	multimesh = mm
	custom_aabb = box
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/god_rays.gdshader")
	# drawn after the sea surface: seen from below, the surface (a transparent
	# object farther away than the shafts) would otherwise paint over them
	# wherever it shows, i.e. everywhere above a few degrees over the horizon
	mat.render_priority = 2
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	visible = false


## Flat strip, UV.x 0..1 across, UV.y 0 (surface) .. 1 (end); the shader
## turns it to face the camera and stretches it to each shaft's length.
func _ribbon() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for r in SEGMENTS + 1:
		var v := float(r) / SEGMENTS
		for c in 2:
			verts.append(Vector3(float(c) - 0.5, -v, 0.0))
			uvs.append(Vector2(float(c), v))
	for r in SEGMENTS:
		var a := r * 2
		idx.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Direction the sunlight travels under water (pointing down), refracted at
## the surface: never more than ~49 degrees from vertical.
static func ray_direction(sun_dir: Vector3) -> Vector3:
	var up := clampf(sun_dir.y, 0.02, 1.0)
	var sin_w := sqrt(1.0 - up * up) / 1.333
	var h := Vector3(sun_dir.x, 0.0, sun_dir.z)
	if h.length_squared() < 1e-6:
		return Vector3.DOWN
	return (-h.normalized() * sin_w + Vector3.DOWN * sqrt(1.0 - sin_w * sin_w)).normalized()


## strength: 0 hides them (night, above water, inside the habitat).
## light: where the light comes from (the shadows' direction, not refracted).
## The colour of the beams: the open sea's or, over the garden of Camaño, its green water's.
func tint(green: float) -> void:
	mat.set_shader_parameter("color_top", Color(0.80, 0.97, 1.0).lerp(Color(0.88, 0.96, 0.60), green))
	mat.set_shader_parameter("color_deep", Color(0.32, 0.80, 0.94).lerp(Color(0.48, 0.66, 0.30), green))


func update(cam: Vector3, sun_dir: Vector3, strength: float, fog_density: float, light: Vector3) -> void:
	Caves.shine(-light, strength if light.y > 0.3 else 0.0)
	visible = strength > 0.003 and cam.y < 4.0
	if not visible:
		return
	var axis := ray_direction(sun_dir)
	# centre the window on the shaft that passes through the camera, so the
	# shafts around you at your own depth are the ones in the middle of it
	var depth := maxf(-cam.y, 0.0)
	var top := cam - axis * (depth / maxf(-axis.y, 0.5))
	var cell := Vector2i(floori(top.x / CELL), floori(top.z / CELL))
	var fine := Vector2i(floori(top.x / FINE_CELL), floori(top.z / FINE_CELL))
	if cell != _cell or fine != _fine or axis.distance_to(_axis) > 0.05:
		if axis.distance_to(_axis) > 0.05:
			_shafts.clear()   # lengths depend on the slant
		_axis = axis
		_layout(cell, fine, axis, light)
	mat.set_shader_parameter("ray_dir", axis)
	mat.set_shader_parameter("sky_dir", -light)
	mat.set_shader_parameter("strength", strength)
	mat.set_shader_parameter("fog_density", fog_density)


## Two layers on fixed world grids: broad shafts every few metres out to the
## haze, and thin ones close around you (the beams that, looking up, run all
## the way to the sun). The thin layer has its own short fade-out radius.
func _layout(cell: Vector2i, fine: Vector2i, axis: Vector3, light: Vector3) -> void:
	_cell = cell
	_fine = fine
	var origin := Vector3(cell.x * CELL, 0.0, cell.y * CELL)
	global_position = origin
	var mm := multimesh
	var n := 0
	for layer in 2:
		var c := cell if layer == 0 else fine
		var half := HALF if layer == 0 else FINE_HALF
		for j in range(-half, half + 1):
			for i in range(-half, half + 1):
				var d := _shaft(layer, c.x + i, c.y + j, axis)
				if d.is_empty():
					continue
				mm.set_instance_transform(n, Transform3D(Basis(), Vector3(d[0], -0.25, d[1]) - origin))
				mm.set_instance_custom_data(n, Color(d[2], d[3], d[4], d[5]))
				n += 1
	n = _sky_beams(mm, n, origin, light)
	mm.visible_instance_count = n
	if _shafts.size() > 6000:
		_shafts.clear()


## The beams that fall through the holes in the roofs near (lava tubes on the seabed, cracks
## over the caves), along the light that draws their bright patch on the floor.
func _sky_beams(mm: MultiMesh, n: int, origin: Vector3, light: Vector3) -> int:
	var last := mini(mm.instance_count, n + MAX_SKY)
	if light.y < 0.3:
		return n
	for e: Dictionary in Formations.by(Vector2(origin.x, origin.z)):
		for s: Array in (Formations.SHELTERS.get(e["id"], {}) as Dictionary).get("sky", []):
			if n >= last:
				return n
			var top := (e["xf"] as Transform3D) * Vector3(s[0], s[1], s[2])
			var under := top - light * 6.0 / light.y
			var length := clampf((top.y - Terrain.height_at(under.x, under.z) + 0.8) / light.y, 3.0, 13.0)
			mm.set_instance_transform(n, Transform3D(Basis(), top - origin))
			# seed + 4 tells the shader it is one of these
			mm.set_instance_custom_data(n, Color(4.0 + fposmod(top.x * 0.37, 1.0), float(s[3]) * float(e["s"]) * 1.7, length,
					1.7 * exp(top.y / 26.0) * smoothstep(0.35, 0.7, light.y)))
			n += 1
	for s in Caves.sites():
		if Vector2(s["beams"][0][0].x - origin.x, s["beams"][0][0].z - origin.z).length() > 190.0:
			continue
		for b: Array in s["beams"]:
			var at: Vector3 = b[0]
			if Vector2(at.x - origin.x, at.z - origin.z).length() > 55.0:
				continue
			# a wide opening lets in several, side by side
			var wide: float = b[1]
			var many := 1 if wide < 2.0 else 3
			for k in many:
				if n >= last:
					return n
				var a := k * TAU / 3.0 + at.x
				var top := at + (Vector3(cos(a), 0.0, sin(a)) * wide * 0.5 if many > 1 else Vector3.ZERO)
				mm.set_instance_transform(n, Transform3D(Basis(), top + Vector3.UP * 0.5 - origin))
				mm.set_instance_custom_data(n, Color(4.0 + fposmod(top.x * 0.37 + k * 0.29, 1.0), wide * (2.3 if many == 1 else 0.75), clampf((float(b[2]) + 1.0) / light.y, 3.0, 32.0),
						(1.15 if many == 1 else 1.0) * exp(top.y / 26.0) * smoothstep(0.35, 0.7, light.y)))
				n += 1
	return n


## The shaft of one grid cell (empty if it has none): [x, z, seed, width,
## length, power]. Fixed by a hash of the cell, so it is the same every time.
func _shaft(layer: int, cx: int, cz: int, axis: Vector3) -> Array:
	var key := Vector3i(cx, cz, layer)
	if _shafts.has(key):
		return _shafts[key]
	var size := CELL if layer == 0 else FINE_CELL
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + 7919
	var d := []
	if rng.randf() < (CHANCE if layer == 0 else FINE_CHANCE):
		var wx := (float(cx) + rng.randf()) * size
		var wz := (float(cz) + rng.randf()) * size
		# no shafts on land or in water too shallow to show one
		var floor_y := Terrain.height_at(wx, wz)
		if floor_y < -1.5:
			# light comes in clusters where the waves focus it
			var crng := RandomNumberGenerator.new()
			crng.seed = hash(Vector2i(floori(wx / 15.0), floori(wz / 15.0))) + 104729
			var cluster := lerpf(0.55, 1.0, crng.randf())
			var length := clampf((-floor_y + 1.0) / maxf(-axis.y, 0.5), 4.0, MAX_LEN)
			if layer == 0:
				d = [wx, wz, rng.randf(), lerpf(0.7, 4.2, pow(rng.randf(), 1.4)), length,
						lerpf(0.5, 1.0, rng.randf()) * cluster]
			else:
				# seed + 2 tells the shader this is a thin, close-range shaft
				d = [wx, wz, 2.0 + rng.randf(), lerpf(0.25, 1.1, rng.randf()), length,
						lerpf(0.35, 0.8, rng.randf()) * cluster]
	_shafts[key] = d
	return d
