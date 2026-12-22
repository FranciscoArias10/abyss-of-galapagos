class_name AssetFactory
extends RefCounted
## Procedural 3D modeling pipeline. Every game asset (rocks, basalt columns,
## vents, flora, ores, the Vent Wraith, fish, base equipment) is modeled here
## from primitives + noise. Meshes are cached by id.
##
## Artist override: drop a model named <id>.obj into res://assets/custom/
## (e.g. made in Blender/Nomad/any sculpting tool) and it replaces the
## procedural version automatically. Run tools/export_models.gd to export the
## current procedural meshes as .obj starting points.


static var _cache := {}
static var _shared := {}
static var _sway_shader: Shader
static var _algae_cutout_shader: Shader
static var _vrock_shader: Shader
static var _dot_tex: Texture2D
static var _bubble_tex: Texture2D


static func get_mesh(id: String, builder: Callable) -> Mesh:
	if _cache.has(id):
		return _cache[id]
	var custom := "res://assets/custom/%s.obj" % id
	var custom_glb := "res://assets/custom/%s.glb" % id
	var mesh: Mesh
	if ResourceLoader.exists(custom_glb):
		mesh = mesh_from_scene(load(custom_glb), id)
	elif ResourceLoader.exists(custom):
		mesh = load(custom)
	if mesh == null:
		mesh = builder.call()
	_cache[id] = mesh
	return mesh


## Flattens an imported glTF scene (e.g. exported by Sculta) into one
## ArrayMesh: every MeshInstance3D surface is baked with its node transform
## and grouped by material, so the game can use it like a procedural mesh.
static func mesh_from_scene(scene: PackedScene, id := "") -> ArrayMesh:
	if scene == null:
		return null
	var root := scene.instantiate()
	var groups := {}
	var order: Array = []
	var stack: Array = [[root, Transform3D()]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xform: Transform3D = item[1]
		if node is Node3D and node != root:
			xform = xform * (node as Node3D).transform
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					var m: Material = mi.get_surface_override_material(s)
					if m == null:
						m = mi.mesh.surface_get_material(s)
					if m == null:
						m = shared("metal")
					m = resolve_material(m, id)
					if not groups.has(m):
						groups[m] = []
						order.append(m)
					groups[m].append([mi.mesh, s, xform])
		for c in node.get_children():
			stack.append([c, xform])
	var out := ArrayMesh.new()
	for m in order:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for e in groups[m]:
			st.append_from(e[0], e[1], e[2])
		st.set_material(m)
		st.commit(out)
	root.free()
	return out if out.get_surface_count() > 0 else null


## Swaps imported glTF materials (matched by name) for the game's realistic
## materials: creature swim shader, weathered habitat hull, state-driven
## lights and glass.
static func resolve_material(m: Material, id: String) -> Material:
	var n := m.resource_name
	var key := id.get_slice("_", 0) + "/" + n
	if _shared.has("res:" + key):
		return _shared["res:" + key]
	var out: Material = m
	if id.begins_with("wraith") or id.begins_with("fish"):
		out = creature_material(m as StandardMaterial3D, id.begins_with("fish"))
	else:
		match n:
			"hull": out = hull_material()
			"hull_dark": out = hull_material(Color(0.32, 0.35, 0.38))
			"strip": out = BaseModule.m("strip")
			"screen": out = BaseModule.m("screen")
			"glass": out = BaseModule.m("glass")
			"suit_Wetsuit", "suit_Gloves", "suit_Boots": out = _worn_material(n.trim_prefix("suit_"))
	_shared["res:" + key] = out
	return out


## The baked maps of a piece of the diver's clothing (DiverCharacter), for its item.
static func _worn_material(piece: String) -> StandardMaterial3D:
	var base := DiverCharacter.TEX_DIR + piece.to_lower()
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(base + "_albedo.png")
	m.albedo_color = Color.WHITE * float(DiverCharacter.BRIGHTNESS.get(piece, 1.0)) * 1.5   # a card is darker than the sea
	m.normal_enabled = true
	m.normal_texture = load(base + "_normal.png")
	m.roughness_texture = load(base + "_rough.png")
	return m


static var _creature_shader: Shader
static var _scale_tex: Texture2D


static func creature_material(src: StandardMaterial3D, fish: bool) -> ShaderMaterial:
	if _creature_shader == null:
		_creature_shader = load("res://shaders/creature.gdshader")
		var nt := NoiseTexture2D.new()
		var nn := FastNoiseLite.new()
		nn.noise_type = FastNoiseLite.TYPE_CELLULAR
		nn.frequency = 0.08
		nn.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
		nt.noise = nn
		nt.seamless = true
		nt.as_normal_map = true
		nt.bump_strength = 6.0
		nt.width = 256
		nt.height = 256
		_scale_tex = nt
	var m := ShaderMaterial.new()
	m.shader = _creature_shader
	var name := src.resource_name if src else ""
	var glow := name in ["eye", "photophore", "lure"]
	var skin := name in ["wraith_skin", "fish_body"]
	if src:
		m.set_shader_parameter("albedo", src.albedo_color)
		m.set_shader_parameter("metallic", src.metallic)
		m.set_shader_parameter("roughness", src.roughness)
		if src.emission_enabled:
			m.set_shader_parameter("emission", src.emission)
			m.set_shader_parameter("emission_energy", src.emission_energy_multiplier)
	m.set_shader_parameter("glow_mask", 1.0 if glow else 0.0)
	m.set_shader_parameter("countershade", 0.65 if skin else 0.0)
	m.set_shader_parameter("scale_strength", 0.45 if skin else 0.12)
	m.set_shader_parameter("scale_tex", _scale_tex)
	if fish:
		m.set_shader_parameter("z_head", -0.3)
		m.set_shader_parameter("body_length", 0.62)
		m.set_shader_parameter("wave_len", 0.75)
		m.set_shader_parameter("amp", 0.06)
		m.set_shader_parameter("time_freq", 11.0)
		m.set_shader_parameter("scale_density", 40.0)
		m.set_shader_parameter("belly_color", Color(0.85, 0.88, 0.9))
		m.set_shader_parameter("rim", 0.5)
	else:
		# Vent Wraith: blue-black leathery hide with bronze-olive blotches,
		# pale scarred belly, fine pores; the jaw hinges open to bite
		m.set_shader_parameter("belly_color", Color(0.3, 0.25, 0.24))
		m.set_shader_parameter("belly_line", -0.15)
		m.set_shader_parameter("belly_soft", 0.45)
		m.set_shader_parameter("jaw_hinge", Vector3(0.0, -0.6, 0.2))
		match name:
			"wraith_skin":
				m.set_shader_parameter("albedo", Color(0.075, 0.095, 0.115))
				m.set_shader_parameter("metallic", 0.05)
				m.set_shader_parameter("roughness", 0.55)
				m.set_shader_parameter("mottle_color", Color(0.24, 0.22, 0.13, 0.75))
				m.set_shader_parameter("mottle_scale", 0.7)
				m.set_shader_parameter("stripe_color", Color(0.12, 0.2, 0.22, 0.35))
				m.set_shader_parameter("stripe_freq", 1.6)
				m.set_shader_parameter("stripe_axis", 1.0)
				m.set_shader_parameter("stripe_sharp", 0.18)
				m.set_shader_parameter("scale_strength", 0.08)
				m.set_shader_parameter("pore_strength", 0.12)
				m.set_shader_parameter("mouth_mask", -1.0)
			"wraith_belly":
				m.set_shader_parameter("jaw_part", 1.0)
				m.set_shader_parameter("mouth_mask", 1.0)
				m.set_shader_parameter("albedo", Color(0.07, 0.07, 0.08))
				m.set_shader_parameter("countershade", 0.8)
				m.set_shader_parameter("belly_line", -0.6)
				m.set_shader_parameter("belly_soft", 0.25)
				m.set_shader_parameter("mottle_color", Color(0.17, 0.16, 0.09, 0.4))
				m.set_shader_parameter("pore_strength", 0.1)
				m.set_shader_parameter("roughness", 0.6)
			"bone_jaw":
				m.set_shader_parameter("jaw_part", 1.0)
			"fin":
				m.set_shader_parameter("mottle_color", Color(0.02, 0.04, 0.05, 0.6))
				m.set_shader_parameter("mottle_scale", 2.5)
	return m


static var _hull_mats := {}


## Weathered painted metal: noise-driven roughness, subtle dents and grime.
static func hull_material(base := Color(0.68, 0.7, 0.7)) -> StandardMaterial3D:
	var k := base.to_html()
	if _hull_mats.has(k):
		return _hull_mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = base
	m.metallic = 0.3
	m.roughness = 0.55
	var rough := NoiseTexture2D.new()
	var rn := FastNoiseLite.new()
	rn.frequency = 0.03
	rn.fractal_octaves = 5
	rough.noise = rn
	rough.seamless = true
	var nrm := NoiseTexture2D.new()
	var nn := FastNoiseLite.new()
	nn.frequency = 0.02
	nn.fractal_octaves = 4
	nrm.noise = nn
	nrm.seamless = true
	nrm.as_normal_map = true
	nrm.bump_strength = 2.0
	m.normal_enabled = true
	m.normal_texture = nrm
	m.normal_scale = 0.35
	var grime := NoiseTexture2D.new()
	var gn := FastNoiseLite.new()
	gn.frequency = 0.06
	gn.fractal_octaves = 3
	grime.noise = gn
	grime.seamless = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.86, 0.87, 0.84))
	ramp.set_color(1, Color(1, 1, 1))
	grime.color_ramp = ramp
	m.albedo_texture = grime if base.v < 0.5 else null
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.25, 0.25, 0.25)
	_hull_mats[k] = m
	return m


static func mat(color: Color, rough := 0.85, metal := 0.0, emission := Color(0, 0, 0), e_energy := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if e_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = e_energy
	return m


static func shared(id: String) -> Material:
	if _shared.has(id):
		return _shared[id]
	var m: Material
	match id:
		"basalt": m = rock_material(Color(0.055, 0.056, 0.062), 0.22, 1.55, 0.32)
		"basalt_col":
			var bc := rock_material(Color(0.055, 0.058, 0.065), 0.25, 1.15, 0.28)
			bc.set_shader_parameter("coralline", 0.32)
			m = bc
		"ash_rock": m = rock_material(Color(0.22, 0.20, 0.19), 0.45, 1.25, 0.0)
		"vent_rock": m = rock_material(Color(0.14, 0.08, 0.05), 0.10, 1.35, 0.0)
		"vent_glow": m = mat(Color(0.35, 0.09, 0.0), 0.5, 0.0, Color(1.0, 0.38, 0.06), 6.2)
		"titanium": m = mat(Color(0.78, 0.82, 0.88), 0.22, 0.95, Color(0.65, 0.82, 0.95), 0.65)
		"copper": m = mat(Color(0.84, 0.48, 0.20), 0.28, 0.9, Color(0.85, 0.42, 0.14), 0.55)
		"malachite": m = mat(Color(0.12, 0.62, 0.48), 0.35, 0.1, Color(0.14, 0.88, 0.68), 1.35)
		"quartz": m = mat(Color(0.78, 0.94, 1.0), 0.05, 0.2, Color(0.38, 0.88, 1.0), 3.4)
		"deep_crystal": m = mat(Color(0.55, 0.32, 0.98), 0.08, 0.1, Color(0.58, 0.28, 1.0), 5.2)
		"sulfide": m = rock_material(Color(0.3, 0.2, 0.1), 0.1, 1.2, 0.0)
		"wraith_skin": m = mat(Color(0.04, 0.05, 0.07), 0.3, 0.25)
		"wraith_belly": m = mat(Color(0.12, 0.1, 0.12), 0.4, 0.1)
		"bone": m = mat(Color(0.85, 0.82, 0.7), 0.5, 0.0, Color(0.6, 0.9, 0.8), 0.25)
		"fish": m = mat(Color(0.55, 0.65, 0.75), 0.3, 0.6)
		"metal": m = mat(Color(0.6, 0.63, 0.66), 0.4, 0.7)
		"dark_metal": m = mat(Color(0.18, 0.2, 0.22), 0.5, 0.7)
		"orange": m = mat(Color(0.95, 0.45, 0.05), 0.5, 0.2)
		"solar": m = mat(Color(0.05, 0.08, 0.25), 0.15, 0.6, Color(0.05, 0.1, 0.4), 0.5)
		"beacon_light": m = mat(Color(1, 0.1, 0.05), 0.4, 0.0, Color(1, 0.1, 0.05), 6.0)
		_: m = mat(Color.MAGENTA)
	_shared[id] = m
	return m


static func sway_material(color: Color, sway := 0.4, emission := Color(0, 0, 0), strength := 0.0, translucency := 0.35, flutter := 0.0) -> ShaderMaterial:
	if _sway_shader == null:
		_sway_shader = load("res://shaders/flora.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _sway_shader
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("albedo_alt", color)
	m.set_shader_parameter("use_textures", 0.0)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("emission_color", emission)
	m.set_shader_parameter("emission_strength", strength)
	m.set_shader_parameter("translucency", translucency)
	m.set_shader_parameter("flutter", flutter)
	return m


## Loads a sculpted reef GLB from res://assets/reef/<id>.glb with automatic LODs.
static func reef_mesh(id: String) -> Mesh:
	var key := "reef:" + id
	if _cache.has(key):
		return _cache[key]
	var path := "res://assets/reef/%s.glb" % id
	var mesh: Mesh = null
	if ResourceLoader.exists(path):
		var am := mesh_from_scene(load(path), id)
		if am != null:
			# a crust is all outline: simplified it turns into a flat polygon on the rock
			mesh = am if id.begins_with("encrusting_") or id.begins_with("coralline_") else with_lods(am)
			mesh.resource_name = id
	_cache[key] = mesh
	return mesh


## A rock of the volcanic set (tools/blender/make_volcanic_rocks.py):
## res://assets/reef/rocks/<id>.glb with its own baked albedo, tangent-space
## normal and ORM maps on the volcanic_rock shader, and automatic LODs so the
## many rocks around the reef cost little far off.
static func volcanic_rock_mesh(id: String) -> Mesh:
	var key := "vrock:" + id
	if _cache.has(key):
		return _cache[key]
	var path := "res://assets/reef/rocks/%s.glb" % id
	var mesh: ArrayMesh = null
	if ResourceLoader.exists(path):
		var am := mesh_from_scene(load(path), id)
		if am != null:
			mesh = with_lods(am)
			mesh.resource_name = id
			mesh.surface_set_material(0, volcanic_rock_material(id))
	_cache[key] = mesh
	return mesh


static func volcanic_rock_material(id: String) -> ShaderMaterial:
	if _vrock_shader == null:
		_vrock_shader = load("res://shaders/volcanic_rock.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _vrock_shader
	var base := "res://assets/reef/rocks/" + id
	m.set_shader_parameter("albedo_tex", load(base + "_albedo.png"))
	m.set_shader_parameter("normal_tex", load(base + "_normal.png"))
	m.set_shader_parameter("orm_tex", load(base + "_orm.png"))
	m.set_shader_parameter("turf_albedo_tex", load("res://assets/textures/seafloor/moss_albedo.png"))
	m.set_shader_parameter("turf_normal_tex", load("res://assets/textures/seafloor/moss_normal.png"))
	for tex: String in ["lava_albedo", "lava_normal", "grain"]:
		m.set_shader_parameter(tex + "_tex", load("res://assets/textures/seafloor/%s.png" % tex))
	if id.begins_with("rubble"):
		m.set_shader_parameter("detail_strength", 0.25)
		m.set_shader_parameter("turf", 0.5)
	return m


## PBR reef flora / coral / sponge material backed by Blender-baked maps in
## res://assets/textures/reef/<tex_id>_{albedo,normal,rough_ao}.png.
static func reef_material(tex_id: String, color: Color, color_alt: Color, sway := 0.12, flutter := 0.0,
		rough := 0.65, translucency := 0.15, normal_scale := 1.0, uv_scale := 1.0,
		emission := Color(0, 0, 0), emission_strength := 0.0, emission_from_alpha := false,
		sheen := 0.25, emission_from_tex := false, alpha_scissor := 0.0) -> ShaderMaterial:
	var use_cutout := alpha_scissor > 0.01
	var m := ShaderMaterial.new()
	if use_cutout:
		if _algae_cutout_shader == null:
			_algae_cutout_shader = load("res://shaders/algae_cutout.gdshader")
		m.shader = _algae_cutout_shader
	else:
		if _sway_shader == null:
			_sway_shader = load("res://shaders/flora.gdshader")
		m.shader = _sway_shader
	var base := "res://assets/textures/reef/" + tex_id
	m.set_shader_parameter("albedo_tex", load(base + "_albedo.png"))
	m.set_shader_parameter("normal_tex", load(base + "_normal.png"))
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("albedo_alt", color_alt)
	m.set_shader_parameter("uv_scale", uv_scale)
	m.set_shader_parameter("normal_scale", normal_scale)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("flutter", flutter)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("translucency", translucency)
	m.set_shader_parameter("sheen", sheen)
	if use_cutout:
		m.set_shader_parameter("alpha_scissor", alpha_scissor)
	else:
		m.set_shader_parameter("rough_ao_tex", load(base + "_rough_ao.png"))
		m.set_shader_parameter("use_textures", 1.0)
		m.set_shader_parameter("emission_color", emission)
		m.set_shader_parameter("emission_strength", emission_strength)
		m.set_shader_parameter("emission_from_alpha", 1.0 if emission_from_alpha else 0.0)
		m.set_shader_parameter("emission_from_tex", 1.0 if emission_from_tex else 0.0)
	return m

static func soft_dot_texture() -> Texture2D:
	if _dot_tex != null:
		return _dot_tex
	var g := Gradient.new()
	g.set_offset(0, 0.0)
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_offset(1, 1.0)
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.7))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_dot_tex = t
	return t


## An air bubble as seen under water: a bright thin rim, all but clear inside, with the
## glint of the light overhead and its echo at the bottom.
static func bubble_texture() -> Texture2D:
	if _bubble_tex != null:
		return _bubble_tex
	const N := 96
	var img := Image.create(N, N, true, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var p := Vector2(x + 0.5, y + 0.5) / N * 2.0 - Vector2.ONE
			var r := p.length()
			var a := 0.07 + 0.16 * smoothstep(0.35, 0.95, r)
			a += 0.75 * exp(-pow((r - 0.86) / 0.055, 2.0)) * (0.55 + 0.45 * absf(p.y))
			a = maxf(a, smoothstep(0.24, 0.05, p.distance_to(Vector2(-0.26, -0.44))))
			a = maxf(a, 0.55 * smoothstep(0.2, 0.0, absf(p.distance_to(Vector2(0.0, -0.1)) - 0.72)) * smoothstep(0.45, 0.75, p.y))
			a *= 1.0 - smoothstep(0.92, 0.98, r)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	img.generate_mipmaps()
	_bubble_tex = ImageTexture.create_from_image(img)
	return _bubble_tex


## A puff of air let go under water: wobbling bubbles of all sizes on their way up,
## which fade before they can touch the camera.
static func make_bubbles(amount: int, lifetime: float, size: float, box: Vector3, burst: float) -> GPUParticles3D:
	var p := make_particles(amount, lifetime, size, Color(0.6, 0.72, 0.78, 0.62), box, Vector2(0.15, 0.9),
			Vector3(0, 1.7, 0), Vector3.UP, 52.0)
	p.one_shot = true
	p.emitting = false
	p.explosiveness = burst
	p.randomness = 0.6
	var pm := p.process_material as ParticleProcessMaterial
	pm.damping_min = 0.9
	pm.damping_max = 1.5
	pm.scale_min = 0.12
	pm.scale_max = 1.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.8
	pm.turbulence_noise_scale = 2.4
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.07
	var m := (p.draw_pass_1 as QuadMesh).material as StandardMaterial3D
	m.albedo_texture = bubble_texture()
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 0.16
	m.distance_fade_max_distance = 0.42
	return p


static func particle_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = color
	m.albedo_texture = soft_dot_texture()
	m.vertex_color_use_as_albedo = true
	return m


## Bubble / marine-snow style particle emitter.
static func make_particles(amount: int, lifetime: float, size: float, color: Color, box: Vector3,
		velocity: Vector2, gravity: Vector3, direction := Vector3.UP, spread := 15.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.direction = direction
	pm.spread = spread
	pm.initial_velocity_min = velocity.x
	pm.initial_velocity_max = velocity.y
	pm.gravity = gravity
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = particle_material(color)
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(-box - Vector3(4, 4, 4), box * 2.0 + Vector3(8, 40, 8))
	return p


# ---------------------------------------------------------------- helpers

## parts: Array of [Mesh, Transform3D, Material]. One surface per material.
static func merge(parts: Array) -> ArrayMesh:
	var groups := {}
	var order: Array = []
	for p in parts:
		var m: Material = p[2]
		if not groups.has(m):
			groups[m] = []
			order.append(m)
		groups[m].append(p)
	var out := ArrayMesh.new()
	for m in order:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p in groups[m]:
			var mesh: Mesh = p[0]
			for s in mesh.get_surface_count():
				st.append_from(mesh, s, p[1])
		st.set_material(m)
		st.commit(out)
	return out


## Flat-shaded low-poly mesh from an indexed triangle soup. Normals are
## oriented away from `center` so faceted rocks always light correctly.
static func flat_mesh(verts: PackedVector3Array, idx: PackedInt32Array, m: Material, center := Vector3.ZERO) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in idx.size() / 3:
		var a := verts[idx[t * 3]]
		var b := verts[idx[t * 3 + 1]]
		var c := verts[idx[t * 3 + 2]]
		var nrm := (c - a).cross(b - a)
		if nrm.length_squared() < 1e-10:
			continue
		nrm = nrm.normalized()
		if nrm.dot((a + b + c) / 3.0 - center) < 0.0:
			var tmp := b
			b = c
			c = tmp
			nrm = -nrm
		st.set_normal(nrm)
		st.set_uv(Vector2(a.x + a.y, a.z) * 0.3)
		st.add_vertex(a)
		st.set_normal(nrm)
		st.set_uv(Vector2(b.x + b.y, b.z) * 0.3)
		st.add_vertex(b)
		st.set_normal(nrm)
		st.set_uv(Vector2(c.x + c.y, c.z) * 0.3)
		st.add_vertex(c)
	st.set_material(m)
	return st.commit()


static func xf(pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> Transform3D:
	var b := Basis.from_euler(rot).scaled(scl)
	return Transform3D(b, pos)


static func sphere(r: float, segs := 12, rings := 8) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = rings
	return s


static func cyl(top: float, bottom: float, h: float, segs := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func prism(size: Vector3) -> PrismMesh:
	var p := PrismMesh.new()
	p.size = size
	return p


# ---------------------------------------------------------------- geology

static func rock_mesh(seed: int, radius := 1.0, squash := 0.75, bumpiness := 0.45, m: Material = null) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 30
	sm.rings = 18
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = 0.7 / radius
	n.fractal_octaves = 4
	var r := FastNoiseLite.new()
	r.seed = seed + 17
	r.frequency = 1.9 / radius
	r.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	r.fractal_octaves = 3
	var floor_y := -0.32 * radius * squash
	for i in verts.size():
		var dir := verts[i].normalized()
		var d := 1.0 + n.get_noise_3dv(dir * radius) * bumpiness + r.get_noise_3dv(dir * radius) * 0.07
		var v := dir * radius * d
		v.y *= squash
		if v.y < floor_y:
			v.y = lerpf(v.y, floor_y, 0.85)
		verts[i] = v
	# smooth normals, welding the UV seam so it does not show
	var acc := {}
	for t in idx.size() / 3:
		var a := verts[idx[t * 3]]
		var b := verts[idx[t * 3 + 1]]
		var c := verts[idx[t * 3 + 2]]
		var fn := (b - a).cross(c - a)
		if fn.dot(a + b + c) < 0.0:
			fn = -fn
		for k in 3:
			var key := (verts[idx[t * 3 + k]] * 1000.0).round()
			acc[key] = acc.get(key, Vector3.ZERO) + fn
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for i in verts.size():
		normals[i] = (acc[(verts[i] * 1000.0).round()] as Vector3).normalized()
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	mesh.surface_set_material(0, m if m != null else shared("basalt"))
	mesh.resource_name = "rock"
	return mesh


static var _rock_shader: Shader
static var _rock_tex := []
static var _moss_tex := []


static func rock_material(color: Color, dust := 0.7, relief := 0.9, algae := 0.85, use_vcol := false) -> ShaderMaterial:
	if _rock_shader == null:
		_rock_shader = load("res://shaders/rock.gdshader")
		_rock_tex = [Terrain._noise_tex(0.05, 5, true, 12.0, 512), Terrain._noise_tex(0.03, 4, false, 0.0, 256),
				Terrain._noise_tex(0.3, 2, false, 0.0, 512)]
		if ResourceLoader.exists("res://assets/textures/seafloor/moss_albedo.png"):
			_moss_tex = [
				load("res://assets/textures/seafloor/moss_albedo.png"),
				load("res://assets/textures/seafloor/moss_normal.png"),
				load("res://assets/textures/seafloor/moss_rough_ao.png"),
			]
	var m := ShaderMaterial.new()
	m.shader = _rock_shader
	m.set_shader_parameter("rock_color", color)
	m.set_shader_parameter("dust", dust)
	m.set_shader_parameter("relief", relief)
	m.set_shader_parameter("algae", algae)
	m.set_shader_parameter("use_vcol", 1.0 if use_vcol else 0.0)
	m.set_shader_parameter("detail_nrm", _rock_tex[0])
	m.set_shader_parameter("macro", _rock_tex[1])
	m.set_shader_parameter("grain", _rock_tex[2])
	if not _moss_tex.is_empty():
		m.set_shader_parameter("moss_albedo_tex", _moss_tex[0])
		m.set_shader_parameter("moss_normal_tex", _moss_tex[1])
		m.set_shader_parameter("moss_rough_ao_tex", _moss_tex[2])
		m.set_shader_parameter("use_moss_tex", 1.0)
	return m

## Columnar basalt: tightly packed 5-7 sided prisms on a honeycomb lattice,
## stepped tops, chamfered edges and horizontal cooling joints.
static func basalt_columns(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var R := rng.randf_range(2.4, 4.2)
	var peak := rng.randf_range(4.0, 14.0)
	var sp := 0.98
	var tilt := Vector3(rng.randf_range(-0.06, 0.06), 0, rng.randf_range(-0.06, 0.06))
	var hn := FastNoiseLite.new()
	hn.seed = seed
	hn.frequency = 0.35
	for j in range(-6, 7):
		for i in range(-6, 7):
			var c := Vector2((i + j * 0.5) * sp, j * sp * 0.866)
			var dist := c.length() + rng.randf_range(-0.3, 0.3)
			if dist > R:
				continue
			var h := peak * (1.0 - 0.55 * dist / R) * (0.75 + 0.5 * (hn.get_noise_2d(c.x, c.y) * 0.5 + 0.5))
			h = maxf(h * rng.randf_range(0.8, 1.05), 0.6)
			if rng.randf() < 0.12:
				h *= rng.randf_range(0.3, 0.6)   # broken-off column
			_basalt_prism(st, c, h, sp * 0.5 * rng.randf_range(0.95, 1.06), rng.randi_range(5, 7), rng, tilt)
	st.index()
	var mesh := with_lods(st.commit())
	mesh.surface_set_material(0, shared("basalt_col"))
	mesh.resource_name = "basalt_columns"
	return mesh


static func _basalt_prism(st: SurfaceTool, c: Vector2, h: float, r: float, sides: int, rng: RandomNumberGenerator, tilt: Vector3) -> void:
	var rot := rng.randf() * TAU
	var corners: Array[Vector2] = []
	for s in sides:
		var a := rot + TAU * s / sides + rng.randf_range(-0.12, 0.12)
		corners.append(Vector2(cos(a), sin(a)) * r * rng.randf_range(0.9, 1.08))
	# vertical profile: (y, inset) with chamfered joints every ~0.6-1.3 m
	var prof: Array = [[-1.5, 1.0]]
	var y := rng.randf_range(0.4, 1.2)
	while y < h - 0.5:
		prof.append([y - 0.05, 1.0])
		prof.append([y, 0.93])
		prof.append([y + 0.05, 1.0])
		y += rng.randf_range(0.6, 1.3)
	prof.append([h - 0.07, 1.0])
	prof.append([h, 0.88])
	var lean := Basis.from_euler(tilt)
	var P := func(k: int, s: int) -> Vector3:
		var cc: Vector2 = corners[s % sides] * float(prof[k][1])
		return lean * Vector3(c.x + cc.x, float(prof[k][0]), c.y + cc.y)
	for k in prof.size() - 1:
		for s in sides:
			var a: Vector3 = P.call(k, s)
			var b: Vector3 = P.call(k, s + 1)
			var c2: Vector3 = P.call(k + 1, s + 1)
			var d: Vector3 = P.call(k + 1, s)
			var n := (b - a).cross(d - a).normalized()
			if n.dot(a - lean * Vector3(c.x, a.y, c.y)) < 0.0:
				n = -n
			for v in [a, b, c2, a, c2, d]:
				st.set_normal(n)
				st.add_vertex(v)
	# top cap, slightly uneven
	var top := prof.size() - 1
	var centre := lean * Vector3(c.x, h + rng.randf_range(-0.03, 0.05), c.y)
	for s in sides:
		var a: Vector3 = P.call(top, s)
		var b: Vector3 = P.call(top, s + 1)
		var n := (b - centre).cross(a - centre).normalized()
		if n.y < 0.0:
			n = -n
		for v in [centre, a, b]:
			st.set_normal(n)
			st.add_vertex(v)

## Black-smoker chimney. Returns the mesh; its height is stored as meta.
static func vent_chimney(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var parts := []
	var y := -1.0
	var r := rng.randf_range(1.6, 2.4)
	var stacks := rng.randi_range(4, 7)
	var off := Vector3.ZERO
	for i in stacks:
		var h := rng.randf_range(1.2, 2.4)
		var r2 := r * rng.randf_range(0.7, 0.9)
		off += Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
		parts.append([cyl(r2, r, h, 9), xf(off + Vector3(0, y + h * 0.5, 0), Vector3(0, rng.randf() * 3.0, 0)), shared("vent_rock")])
		# mineral knobs
		for k in 3:
			var a := rng.randf() * TAU
			parts.append([sphere(r * 0.35, 8, 5), xf(off + Vector3(cos(a) * r * 0.85, y + h * 0.4, sin(a) * r * 0.85)), shared("sulfide")])
		y += h
		r = r2
	parts.append([cyl(r * 0.75, r * 0.9, 0.35, 9), xf(off + Vector3(0, y + 0.1, 0)), shared("vent_glow")])
	var mesh := merge(parts)
	mesh.set_meta("height", y)
	mesh.set_meta("top_offset", off)
	return mesh


# ---------------------------------------------------------------- flora

## Adds automatic LODs (distance-based simplification) to a procedural mesh.
static func with_lods(m: ArrayMesh) -> ArrayMesh:
	var im := ImporterMesh.new()
	for s in m.get_surface_count():
		im.add_surface(m.surface_get_primitive_type(s), m.surface_get_arrays(s), [], {}, m.surface_get_material(s))
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


static func _frame(axis: Vector3) -> Array:
	var ref := Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT
	var u := axis.cross(ref).normalized()
	return [u, axis.cross(u).normalized()]


## Tapered tube segment a->b (vertex coloured), for stems and branches.
static func _tube(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, sides: int, col: Color) -> void:
	var axis := (b - a).normalized()
	var fr := _frame(axis)
	var u: Vector3 = fr[0]
	var v: Vector3 = fr[1]
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var n0 := u * cos(a0) + v * sin(a0)
		var n1 := u * cos(a1) + v * sin(a1)
		var q := [[a + n0 * ra, n0], [b + n0 * rb, n0], [b + n1 * rb, n1], [a + n1 * ra, n1]]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_uv(Vector2.ZERO)
			st.set_normal(q[k][1])
			st.add_vertex(q[k][0])


## Kelp blade: lanceolate, ruffled edges, raised midrib; rises then droops.
static func _blade(st: SurfaceTool, base: Vector3, dir_h: Vector3, L: float, W: float, lift: float, droop: float, col: Color, ph: float) -> void:
	var side := dir_h.cross(Vector3.UP).normalized()
	var N := 7
	var rows := []
	var p := base
	for k in N + 1:
		var t := float(k) / N
		var ang := lerpf(lift, -droop, t)
		var d := dir_h * cos(ang) + Vector3.UP * sin(ang)
		if k > 0:
			p += d * (L / N)
		var nrm := d.cross(side).normalized()
		var w := W * pow(sin(PI * minf(t * 1.1 + 0.05, 1.0)), 0.6) + 0.004
		var ruf := sin(t * 26.0 + ph) * 0.018 * t
		rows.append([p - side * w + nrm * ruf, p + nrm * 0.008, p + side * w - nrm * ruf, nrm, t])
	var tip := col.lightened(0.12)
	for k in N:
		var r0: Array = rows[k]
		var r1: Array = rows[k + 1]
		for half in 2:
			var q := [[r0[half], r0], [r0[half + 1], r0], [r1[half + 1], r1], [r1[half], r1]]
			for i in [0, 1, 2, 0, 2, 3]:
				var row: Array = q[i][1]
				st.set_color(col.lerp(tip, row[4]))
				st.set_uv(Vector2(row[4], 0.0))
				st.set_normal(row[3])
				st.add_vertex(q[i][0])


## Giant kelp (Macrocystis): thin stipe, holdfast, alternate blades each
## buoyed by a gas bladder (pneumatocyst), canopy trailing at the top.
static func kelp_mesh(seed := 1) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var H := rng.randf_range(8.0, 12.0)
	var ph := rng.randf() * TAU
	var stem_col := Color(0.3, 0.21, 0.08)
	var at := func(y: float) -> Vector3:
		return Vector3(sin(y * 0.33 + ph) * 0.3 * y / H, y, cos(y * 0.26 + ph) * 0.25 * y / H)
	var segs := int(H / 0.55)
	var prev: Vector3 = at.call(0.0)
	for k in range(1, segs + 1):
		var y := k * H / segs
		var p: Vector3 = at.call(y)
		_tube(st, prev, p, lerpf(0.04, 0.018, float(k - 1) / segs), lerpf(0.04, 0.018, float(k) / segs), 5, stem_col)
		prev = p
	for i in 6:
		var a := TAU * i / 6.0 + rng.randf() * 0.5
		_tube(st, Vector3(0, 0.15, 0), Vector3(cos(a) * 0.38, -0.12, sin(a) * 0.38), 0.035, 0.012, 4, stem_col.darkened(0.2))
	var y := 0.6
	var ang := rng.randf() * TAU
	while y < H:
		var p: Vector3 = at.call(y)
		ang += 2.4 + rng.randf_range(-0.35, 0.35)
		var dir := Vector3(cos(ang), 0, sin(ang))
		var tf := y / H
		var col := Color(0.34, 0.24, 0.07).darkened(rng.randf_range(0.0, 0.3)).lerp(Color(0.3, 0.28, 0.08), rng.randf() * 0.4)
		_tube(st, p, p + dir * 0.09 + Vector3(0, 0.02, 0), 0.022, 0.034, 5, Color(0.55, 0.43, 0.16))
		var canopy := tf > 0.88
		_blade(st, p + dir * 0.09 + Vector3(0, 0.02, 0), dir, lerpf(1.25, 0.85, tf) * rng.randf_range(0.85, 1.15) * (1.5 if canopy else 1.0),
				0.12, 0.15 if canopy else rng.randf_range(0.55, 0.95), rng.randf_range(0.15, 0.5), col, rng.randf() * 10.0)
		y += rng.randf_range(0.24, 0.34)
	st.index()
	return with_lods(st.commit())


## Gorgonian sea fan: planar branching network of tapering branches.
static func sea_fan(seed: int, _m: Material = null) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(st, Vector3.ZERO, Vector3(0, 0.25, 0), 0.06, 0.045, 6, Color(0.8, 0.8, 0.8))
	for i in 2 + rng.randi() % 2:
		_fan_branch(st, Vector3(0, 0.25, 0), rng.randf_range(-0.7, 0.7), 0.45, 5, 0.04, rng)
	st.index()
	return with_lods(st.commit())


static func _fan_branch(st: SurfaceTool, start: Vector3, angle: float, length: float, depth: int, r: float, rng: RandomNumberGenerator) -> void:
	var dir := Vector3(sin(angle), cos(angle), 0)
	var mid := start + dir * length * 0.5 + Vector3(rng.randf_range(-0.03, 0.03) * length, 0, rng.randf_range(-0.04, 0.04))
	var end := start + dir * length + Vector3(0, 0, rng.randf_range(-0.05, 0.05))
	var r2 := r * 0.72
	var sides := 5 if depth >= 3 else (4 if depth >= 1 else 3)
	var col := Color(1, 1, 1).darkened(0.25 * depth / 5.0)
	_tube(st, start, mid, r, (r + r2) * 0.5, sides, col)
	_tube(st, mid, end, (r + r2) * 0.5, r2, sides, col)
	if depth <= 0:
		return
	var n := 2 if rng.randf() < 0.8 else 3
	for i in n:
		var a := angle + rng.randf_range(-0.55, 0.55) * (1.0 if i == 0 else -1.0)
		_fan_branch(st, end, clampf(a, -1.4, 1.4), length * rng.randf_range(0.7, 0.88), depth - 1, r2, rng)

## Tube sponge cluster: tubes rise from a shared base, flare toward a rolled
## rim (osculum) and open onto a dark inner cavity; lumpy, slightly bent.
static func tube_sponge(seed: int, _m: Material = null) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var SIDES := 12
	for tube in rng.randi_range(3, 7):
		var ang := rng.randf() * TAU
		var base := Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(0.0, 0.35) + Vector3(0, -0.15, 0)
		var h := rng.randf_range(0.5, 1.9)
		var r0 := rng.randf_range(0.1, 0.2)
		var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * 0.2
		var ph := rng.randf() * 10.0
		var shade := rng.randf_range(0.85, 1.0)
		var rings := []   # [centre, radius, colour, along]
		var N := 9
		for k in N + 1:
			var t := float(k) / N
			var cpos := base + Vector3(lean.x * t * t * h, t * h, lean.z * t * t * h)
			var rr := r0 * (0.8 + 0.4 * t) * (1.0 + 0.07 * sin(t * 13.0 + ph))
			rings.append([cpos, rr, Color(shade, shade, shade) * lerpf(0.75, 1.0, t), t])
		var topc: Vector3 = rings[N][0]
		var topr: float = rings[N][1]
		rings.append([topc + Vector3(0, 0.03, 0), topr * 1.12, Color(1, 1, 1) * shade, 1.0])   # rolled lip
		rings.append([topc + Vector3(0, 0.02, 0), topr * 0.84, Color(0.8, 0.8, 0.8) * shade, 1.0])
		rings.append([topc - Vector3(0, h * 0.45, 0), topr * 0.7, Color(0.18, 0.15, 0.14), 1.0])   # cavity
		for k in rings.size() - 1:
			var A: Array = rings[k]
			var B: Array = rings[k + 1]
			var inner := k >= N + 1
			for s in SIDES:
				var a0 := TAU * s / SIDES
				var a1 := TAU * (s + 1) / SIDES
				var lump0 := 1.0 + 0.05 * sin(a0 * 3.0 + ph + k)
				var lump1 := 1.0 + 0.05 * sin(a1 * 3.0 + ph + k)
				var d0 := Vector3(cos(a0), 0, sin(a0))
				var d1 := Vector3(cos(a1), 0, sin(a1))
				var q := [[A[0] + d0 * A[1] * lump0, d0, A[2], A[3]], [A[0] + d1 * A[1] * lump1, d1, A[2], A[3]],
						[B[0] + d1 * B[1] * lump1, d1, B[2], B[3]], [B[0] + d0 * B[1] * lump0, d0, B[2], B[3]]]
				for i in [0, 1, 2, 0, 2, 3]:
					st.set_color(q[i][2])
					st.set_uv(Vector2(q[i][3] * 0.3, 0))
					st.set_normal(-q[i][1] if inner else q[i][1])
					st.add_vertex(q[i][0])
		# cap the cavity bottom
		var bot: Array = rings[rings.size() - 1]
		for s in SIDES:
			var a0 := TAU * s / SIDES
			var a1 := TAU * (s + 1) / SIDES
			for v in [bot[0], bot[0] + Vector3(cos(a0), 0, sin(a0)) * bot[1], bot[0] + Vector3(cos(a1), 0, sin(a1)) * bot[1]]:
				st.set_color(Color(0.12, 0.1, 0.1))
				st.set_uv(Vector2.ZERO)
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
	st.index()
	var sm := with_lods(st.commit())
	sm.resource_name = "tube_sponge"
	return sm


static func crystal_cluster(seed: int, m: Material, scale := 1.0) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var parts := []
	for i in rng.randi_range(4, 8):
		var h := rng.randf_range(0.7, 2.0) * scale
		var c := cyl(0.0, rng.randf_range(0.12, 0.26) * scale, h, 6)
		var tilt := Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6))
		var b := Basis.from_euler(tilt)
		parts.append([c, Transform3D(b, b.y * h * 0.4), m])
	return merge(parts)


## Bioluminescent abyssal anemone (decorative, deep zones).
static func glow_anemone(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var parts := []
	var body := shared("wraith_belly")
	var tip := mat(Color(0.2, 0.9, 0.8), 0.4, 0.0, Color(0.1, 1.0, 0.8), 3.0)
	parts.append([cyl(0.35, 0.45, 0.5, 10), xf(Vector3(0, 0.25, 0)), body])
	for i in 14:
		var a := i * TAU / 14.0
		var l := rng.randf_range(0.6, 1.1)
		var b := Basis.from_euler(Vector3(cos(a) * 0.7, 0, -sin(a) * 0.7))
		var base := Vector3(cos(a) * 0.25, 0.5, sin(a) * 0.25)
		parts.append([cyl(0.02, 0.05, l, 5), Transform3D(b, base + b.y * l * 0.5), body])
		parts.append([sphere(0.07, 6, 4), Transform3D(Basis(), base + b.y * l), tip])
	return merge(parts)


# ---------------------------------------------------------------- resources

## What the harvestable outcrops grow on: rubble_<v>, a loose stone of the volcanic
## set, at this scale, its height cut to ORE_FLAT and sunk ORE_SINK metres in the
## sand (tools/blender/make_ores.py, HOST_*: keep both alike).
const ORE_HOST := {"quartz": 2.1, "copper": 2.3, "titanium": 2.4, "sea_lettuce": 1.7}
const ORE_FLAT := 0.52
const ORE_SINK := 0.12


## A harvestable outcrop standing on y = 0. The minerals are modelled in
## tools/blender/make_ores.py, the foods in make_reef.py.
static func ore_mesh(kind: String, seed: int) -> ArrayMesh:
	var v := seed % 3
	var parts := []
	if ORE_HOST.has(kind):
		var stone := volcanic_rock_mesh("rubble_%d" % v)
		if stone:
			var hs: float = ORE_HOST[kind]
			var key := "orehost:%d" % v
			if not _cache.has(key):
				_cache[key] = stone.surface_get_material(0).duplicate()
				(_cache[key] as ShaderMaterial).set_shader_parameter("dust", 0.0)
				(_cache[key] as ShaderMaterial).set_shader_parameter("skirt_height", 0.05)
			parts.append([stone, Transform3D(Basis.from_scale(Vector3(hs, hs * ORE_FLAT, hs)), Vector3(0, -ORE_SINK, 0)), _cache[key]])
	match kind:
		"titanium", "copper", "quartz":
			var path := "res://assets/ores/%s_%d.glb" % [kind, v]
			var crystals: ArrayMesh = mesh_from_scene(load(path), kind) if ResourceLoader.exists(path) else null
			if crystals:
				parts.append([crystals, Transform3D(), ore_material(kind)])
		"sea_lettuce":
			var ulva := reef_mesh("ulva_0")
			if ulva and not parts.is_empty():
				# its holdfast on the top of the stone
				var top := Vector3.ZERO
				for q: Vector3 in (parts[0][0] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					if q.y > top.y:
						top = q
				parts.append([ulva, xf((parts[0][1] as Transform3D) * top - Vector3(0, 0.02, 0), Vector3(0, seed * 1.7, 0), Vector3.ONE * 1.2), food_material("ulva")])
		"edible_clam":
			# pearl oyster, a little open
			var oyster := reef_mesh("pearl_oyster_0")
			if oyster:
				parts.append([oyster, xf(Vector3.ZERO, Vector3(0, seed * 1.7, 0), Vector3.ONE * 1.2), food_material("pearl_oyster")])
	var out := merge(parts)
	if kind == "sea_lettuce":
		out = with_lods(out)
	out.resource_name = "ore_" + kind   # --near=ore_<kind> finds it
	return out


## The crystals of the minerals (shaders/ore.gdshader).
static func ore_material(kind: String) -> ShaderMaterial:
	var key := "oremat:" + kind
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ore.gdshader")
	match kind:
		"quartz":
			m.set_shader_parameter("clarity", 0.8)
			m.set_shader_parameter("roughness", 0.12)
			m.set_shader_parameter("matte", 0.0)
			m.set_shader_parameter("brightness", 0.50)
			m.set_shader_parameter("glint", Color(0.78, 0.94, 1.0))
			m.set_shader_parameter("glint_strength", 0.7)
		"copper":
			m.set_shader_parameter("roughness", 0.34)
			m.set_shader_parameter("glint", Color(1.0, 0.86, 0.60))
			m.set_shader_parameter("glint_strength", 0.7)
		_:
			m.set_shader_parameter("roughness", 0.28)
			m.set_shader_parameter("brightness", 0.85)
			m.set_shader_parameter("glint", Color(0.92, 0.96, 1.0))
			m.set_shader_parameter("glint_strength", 0.7)
	_cache[key] = m
	return m


## Materials of the food resources modelled in make_reef.py: the flora shader
## (sway, caustics, the nacre's faint glint) without its surface ceiling, so
## the inventory and encyclopedia previews, which sit above y = 0, keep their
## shape.
static func food_material(id: String) -> Material:
	var key := "foodmat:" + id
	if _cache.has(key):
		return _cache[key]
	var m: ShaderMaterial
	if id == "pearl_oyster":
		m = reef_material("pearl_oyster", Color(1, 1, 1), Color(0.96, 0.98, 1.0), 0.0, 0.0, 0.5, 0.02, 1.0, 1.0, Color(0.80, 0.92, 1.0), 0.45, false, 0.45, true)
	else:
		m = reef_material("ulva", Color(0.24, 0.34, 0.12), Color(0.29, 0.37, 0.13), 0.45, 0.8, 0.45, 0.22, 0.6, 1.0)
	m.set_shader_parameter("water_ceiling", 1.0e6)
	_cache[key] = m
	return m


## The same foods in the diver's hand (DiverArms), a few centimetres from the eyes: one
## tint (the flora shader takes it from the place, and the hand moves) and no sway but
## the sheets' flutter.
static func held_food_material(id: String) -> Material:
	var key := "heldfood:" + id
	if _cache.has(key):
		return _cache[key]
	var m: Material
	if id.begins_with("oyster_meat"):
		var wet := StandardMaterial3D.new()
		wet.vertex_color_use_as_albedo = true
		wet.albedo_color = Color(0.58, 0.58, 0.58)
		wet.roughness = 0.2
		m = wet
	else:
		var oyster := id.begins_with("oyster")
		m = (reef_material("pearl_oyster", Color(1, 1, 1), Color(1, 1, 1), 0.0, 0.0, 0.5, 0.0, 1.0, 1.0, Color(0, 0, 0), 0.0, false, 0.3) if oyster
				else reef_material("ulva", Color(0.37, 0.60, 0.23), Color(0.37, 0.60, 0.23), 0.0, 0.12, 0.3, 0.4, 0.5, 2.0))
		(m as ShaderMaterial).set_shader_parameter("water_ceiling", 1.0e6)
		# the reef's own light is meant for metres of water in between
		(m as ShaderMaterial).set_shader_parameter("brightness", 0.22 if oyster else 0.42)
		(m as ShaderMaterial).set_shader_parameter("caustic_strength", 0.6)
	_cache[key] = m
	return m


## Diver gear modelled in Blender (tools/blender/make_gear.py ->
## res://assets/gear/<id>.glb), flattened to one ArrayMesh; null when missing.
static func gear_mesh(id: String) -> ArrayMesh:
	var key := "gear:" + id
	if _cache.has(key):
		return _cache[key]
	var path := "res://assets/gear/%s.glb" % id
	var mesh: ArrayMesh = null
	if ResourceLoader.exists(path):
		mesh = mesh_from_scene(load(path), id)
		if mesh:
			mesh.resource_name = id
	_cache[key] = mesh
	return mesh


## 3D rotating inventory item models: the Blender gear when exported, else
## the procedural stand-ins below.
static func flashlight_item_mesh(tier := 0) -> ArrayMesh:
	var glb := gear_mesh("dive_light_%d" % tier)
	if glb:
		return glb
	var parts := []
	var body_m := shared("dark_metal") if tier == 0 else (shared("metal") if tier == 1 else mat(Color(0.16, 0.22, 0.28), 0.32, 0.85))
	var accent_m := shared("orange") if tier < 2 else mat(Color(0.22, 0.86, 1.0), 0.3, 0.4, Color(0.15, 0.85, 1.0), 1.4)
	var lens_e := 1.8 + float(tier) * 1.4
	var lens_m := mat(Color(0.88, 0.97, 1.0), 0.12, 0.0, Color(0.75, 0.94, 1.0), lens_e)
	var r_body := 0.13 + float(tier) * 0.025
	var len_b := 0.72 + float(tier) * 0.14
	parts.append([cyl(r_body, r_body * 0.92, len_b, 16), xf(Vector3(0, 0, 0), Vector3(PI * 0.5, 0, 0)), body_m])
	# Flared reflector head
	var r_head := r_body * (1.45 + float(tier) * 0.25)
	parts.append([cyl(r_head, r_body, 0.24 + float(tier) * 0.06, 18), xf(Vector3(0, 0, -len_b * 0.5 - 0.10), Vector3(PI * 0.5, 0, 0)), body_m])
	parts.append([cyl(r_head * 0.90, r_head * 0.90, 0.04, 18), xf(Vector3(0, 0, -len_b * 0.5 - 0.22 - float(tier) * 0.03), Vector3(PI * 0.5, 0, 0)), lens_m])
	# Accent rings & top handle on Mk2/Mk3
	parts.append([cyl(r_body * 1.08, r_body * 1.08, 0.07, 16), xf(Vector3(0, 0, -len_b * 0.22), Vector3(PI * 0.5, 0, 0)), accent_m])
	if tier >= 1:
		parts.append([cyl(r_head * 1.04, r_head * 1.04, 0.05, 18), xf(Vector3(0, 0, -len_b * 0.5 - 0.18), Vector3(PI * 0.5, 0, 0)), accent_m])
	if tier >= 2:
		parts.append([box(Vector3(0.06, 0.06, len_b * 0.72)), xf(Vector3(0, r_body + 0.15, 0.02)), body_m])
		parts.append([box(Vector3(0.06, 0.16, 0.06)), xf(Vector3(0, r_body + 0.08, -len_b * 0.28)), body_m])
		parts.append([box(Vector3(0.06, 0.16, 0.06)), xf(Vector3(0, r_body + 0.08, len_b * 0.30)), body_m])
	return merge(parts)


static func mask_item_mesh(tier := 0) -> ArrayMesh:
	var glb := gear_mesh("dive_mask_%d" % tier)
	if glb:
		return glb
	var parts := []
	var frame_m := mat(Color(0.08, 0.10, 0.12), 0.52, 0.15) if tier == 0 else (mat(Color(0.14, 0.22, 0.28), 0.36, 0.55) if tier == 1 else mat(Color(0.12, 0.18, 0.24), 0.28, 0.78))
	var glass_m := mat(Color(0.35, 0.85, 1.0), 0.08, 0.1, Color(0.15, 0.65, 0.85), 0.65 + float(tier) * 0.35)
	var accent_m := shared("orange") if tier == 1 else mat(Color(0.28, 0.92, 0.85), 0.3, 0.4, Color(0.15, 0.85, 0.8), 1.0)
	# Sculpted mask body + panoramic viewport
	parts.append([box(Vector3(0.68, 0.34, 0.22)), xf(Vector3(0, 0.04, 0)), frame_m])
	parts.append([box(Vector3(0.58, 0.24, 0.05)), xf(Vector3(0, 0.05, -0.10)), glass_m])
	parts.append([prism(Vector3(0.16, 0.16, 0.18)), xf(Vector3(0, -0.12, -0.05), Vector3(0, 0, PI)), frame_m])
	# Silicone head strap loop
	parts.append([cyl(0.28, 0.28, 0.10, 18), xf(Vector3(0, 0.04, 0.24), Vector3(0, 0, 0), Vector3(1.18, 0.85, 1.1)), frame_m])
	if tier >= 1:
		# Twin high-flow side valves
		for sx in [-1.0, 1.0]:
			parts.append([cyl(0.075, 0.075, 0.22, 12), xf(Vector3(sx * 0.39, -0.02, 0.04), Vector3(0, 0, PI * 0.5)), accent_m])
	if tier >= 2:
		# Closed-circuit rebreather dual O2 canisters & hoses
		for sx in [-1.0, 1.0]:
			parts.append([cyl(0.11, 0.11, 0.44, 14), xf(Vector3(sx * 0.36, -0.26, 0.10), Vector3(0.25, 0, sx * 0.18)), shared("metal")])
			parts.append([cyl(0.045, 0.045, 0.26, 10), xf(Vector3(sx * 0.20, -0.24, -0.06), Vector3(0.4, 0, -sx * 0.5)), accent_m])
	return merge(parts)


## The diver's own suit, empty (make_gear.py takes it from diver.glb).
static func suit_item_mesh() -> ArrayMesh:
	return gear_mesh("dive_suit")


# ---------------------------------------------------------------- fauna

## Vent Wraith head: a long armored skull with split jaw, needle teeth and
## a lure stalk. Faces -Z.
static func wraith_head() -> ArrayMesh:
	var parts := []
	var skin := shared("wraith_skin")
	var bone := shared("bone")
	parts.append([sphere(1.0, 16, 10), xf(Vector3(0, 0.1, -0.2), Vector3.ZERO, Vector3(0.85, 0.65, 1.9)), skin])
	parts.append([sphere(1.0, 14, 8), xf(Vector3(0, -0.42, -0.6), Vector3(0.22, 0, 0), Vector3(0.72, 0.3, 1.55)), shared("wraith_belly")])
	# teeth
	for side in [-1.0, 1.0]:
		for i in 7:
			var z := -1.9 + i * 0.32
			var x: float = side * (0.42 - i * 0.015 + absf(z + 1.0) * -0.05)
			parts.append([prism(Vector3(0.07, 0.38, 0.07)), xf(Vector3(x, -0.18, z), Vector3(PI, 0, 0)), bone])
			parts.append([prism(Vector3(0.06, 0.3, 0.06)), xf(Vector3(x * 0.95, -0.36, z + 0.12)), bone])
	# crest spikes
	for i in 5:
		parts.append([prism(Vector3(0.08, 0.6 - i * 0.07, 0.35)), xf(Vector3(0, 0.75 - i * 0.04, -0.6 + i * 0.4), Vector3(-0.4, 0, 0)), bone])
	# cheek plates
	for side in [-1.0, 1.0]:
		parts.append([sphere(0.5, 10, 6), xf(Vector3(side * 0.62, 0.0, 0.3), Vector3.ZERO, Vector3(0.45, 0.7, 1.2)), skin])
	# lure stalk
	parts.append([cyl(0.03, 0.06, 1.6, 6), xf(Vector3(0, 1.05, -0.9), Vector3(-0.9, 0, 0)), skin])
	return merge(parts)


static func wraith_segment() -> ArrayMesh:
	var parts := []
	var skin := shared("wraith_skin")
	parts.append([sphere(1.0, 14, 8), xf(Vector3.ZERO, Vector3.ZERO, Vector3(0.95, 0.8, 1.25)), skin])
	parts.append([prism(Vector3(0.12, 0.7, 0.9)), xf(Vector3(0, 0.95, 0.1), Vector3(-0.3, 0, 0)), shared("bone")])
	for side in [-1.0, 1.0]:
		parts.append([prism(Vector3(0.05, 0.9, 0.7)), xf(Vector3(side * 0.95, -0.15, 0.2), Vector3(0, 0, side * 1.9)), skin])
	return merge(parts)


static func wraith_tail() -> ArrayMesh:
	var parts := []
	var skin := shared("wraith_skin")
	parts.append([sphere(1.0, 10, 6), xf(Vector3.ZERO, Vector3.ZERO, Vector3(0.5, 0.5, 1.0)), skin])
	parts.append([prism(Vector3(0.06, 2.4, 1.6)), xf(Vector3(0, 0, 1.0), Vector3(PI * 0.5, 0, 0)), shared("wraith_belly")])
	return merge(parts)


static func fish_mesh() -> ArrayMesh:
	var parts := []
	var m := shared("fish")
	parts.append([sphere(1.0, 8, 5), xf(Vector3.ZERO, Vector3.ZERO, Vector3(0.1, 0.18, 0.45)), m])
	parts.append([prism(Vector3(0.02, 0.35, 0.25)), xf(Vector3(0, 0, 0.5), Vector3(PI * 0.5, 0, 0)), m])
	return merge(parts)


# ---------------------------------------------------------------- base equipment

static func solar_panel_mesh() -> ArrayMesh:
	var parts := []
	parts.append([cyl(0.12, 0.18, 2.0, 8), xf(Vector3(0, 1.0, 0)), shared("metal")])
	parts.append([box(Vector3(2.6, 0.08, 1.8)), xf(Vector3(0, 2.1, 0), Vector3(-0.35, 0, 0)), shared("solar")])
	parts.append([box(Vector3(2.8, 0.06, 0.1)), xf(Vector3(0, 2.1 + 0.3, -0.85), Vector3(-0.35, 0, 0)), shared("orange")])
	parts.append([cyl(0.4, 0.5, 0.25, 8), xf(Vector3(0, 0.12, 0)), shared("dark_metal")])
	return merge(parts)


static func thermal_gen_mesh() -> ArrayMesh:
	var parts := []
	parts.append([cyl(0.9, 1.1, 1.6, 12), xf(Vector3(0, 0.8, 0)), shared("dark_metal")])
	for i in 8:
		var a := i * TAU / 8.0
		parts.append([box(Vector3(0.08, 1.4, 0.5)), xf(Vector3(cos(a) * 1.05, 0.8, sin(a) * 1.05), Vector3(0, -a, 0)), shared("metal")])
	parts.append([cyl(0.45, 0.45, 0.3, 12), xf(Vector3(0, 1.7, 0)), shared("vent_glow")])
	parts.append([box(Vector3(2.4, 0.1, 0.25)), xf(Vector3(0, 1.0, 0)), shared("orange")])
	return merge(parts)


static func beacon_mesh() -> ArrayMesh:
	var parts := []
	parts.append([cyl(0.6, 0.8, 1.6, 12), xf(Vector3(0, -0.3, 0)), shared("orange")])
	parts.append([cyl(0.1, 0.1, 2.2, 6), xf(Vector3(0, 1.4, 0)), shared("metal")])
	parts.append([sphere(0.18, 8, 6), xf(Vector3(0, 2.55, 0)), shared("beacon_light")])
	parts.append([cyl(0.05, 0.05, 6.0, 6), xf(Vector3(0, -4.0, 0)), shared("dark_metal")])
	return merge(parts)
