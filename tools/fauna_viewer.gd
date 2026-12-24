extends SceneTree
## A picture of an animal of assets/fauna from several sides, without starting the game and
## without importing it: the first two rows in plain light, the third as in the sea.
##   godot --path . -s tools/fauna_viewer.gd -- surgeonfish [--out=picture.png] [--view=side,head]
## --view=NAMES: only those, larger (side, front, top, below, tail, head, sea, seahead, seafar;
## beat0..beat3: four moments of its swimming, beat4 from above; walk0..walk3 and graze: the
## iguana on the ground; puffside, puffface: a puffer full of water; foldside, foldface, foldtop:
## a scorpionfish that shows its fins; eelhead, eelsea, gape,
## gapefront: a moray, with its mouth shut and open; face, jaw, mouth, abyss:
## the Wraith with its mouth open and in the dark).

const VIEWS := {  # yaw, pitch, how much of the length fits, where it looks (0 snout, 1 tail), in the sea
	"side": [90.0, 0.0, 1.12, 0.5, false], "front": [28.0, 6.0, 0.95, 0.42, false], "top": [90.0, 88.0, 1.12, 0.5, false],
	"below": [70.0, -40.0, 1.05, 0.45, false], "tail": [142.0, 12.0, 0.95, 0.5, false], "head": [72.0, 4.0, 0.42, 0.16, false],
	"under": [90.0, -86.0, 1.12, 0.5, false], "corner": [38.0, 26.0, 1.0, 0.42, false], "brow": [58.0, 14.0, 0.44, 0.14, false], "throat": [40.0, -34.0, 0.50, 0.16, false],
	"beat0": [40.0, 14.0, 1.1, 0.5, true], "beat1": [40.0, 14.0, 1.1, 0.5, true], "beat2": [40.0, 14.0, 1.1, 0.5, true], "beat3": [40.0, 14.0, 1.1, 0.5, true],
	"beat4": [90.0, 88.0, 1.12, 0.5, true], "graze": [58.0, 8.0, 0.75, 0.25, false],
	"walk0": [40.0, 14.0, 1.1, 0.5, false], "walk1": [40.0, 14.0, 1.1, 0.5, false], "walk2": [40.0, 14.0, 1.1, 0.5, false], "walk3": [40.0, 14.0, 1.1, 0.5, false],
	"gape": [66.0, 4.0, 0.22, 0.075, false], "gapefront": [28.0, 2.0, 0.22, 0.070, true], "eelhead": [80.0, 3.0, 0.24, 0.085, false], "eelsea": [52.0, 8.0, 0.30, 0.10, true],
	"foldside": [90.0, 0.0, 1.12, 0.5, false], "foldface": [34.0, 24.0, 0.95, 0.35, false], "foldtop": [90.0, 88.0, 1.12, 0.5, false],
	"puffside": [90.0, 0.0, 1.12, 0.5, false], "puffface": [24.0, 4.0, 1.12, 0.45, true],
	# these look at a place of the animal: metres across, where it is
	"lobside": [90.0, 6.0, 0.36, Vector3(0, 0.05, -0.03), false], "lobface": [22.0, 14.0, 0.24, Vector3(0, 0.05, -0.12), false], "lobtop": [90.0, 84.0, 0.36, Vector3(0, 0.05, -0.03), false],
	"lobsea": [48.0, 16.0, 0.46, Vector3(0, 0.05, -0.05), true], "lobback": [140.0, 28.0, 0.34, Vector3(0, 0.04, 0.03), false], "lobflip": [90.0, 6.0, 0.36, Vector3(0, 0.03, -0.03), true], "loblegs": [60.0, 10.0, 0.16, Vector3(0.07, 0.03, -0.07), false],
	"crabface": [14.0, 8.0, 0.15, Vector3(0, 0.030, -0.03), false], "crabside": [62.0, 16.0, 0.20, Vector3(0, 0.028, 0.0), false], "crabtop": [90.0, 80.0, 0.20, Vector3(0, 0.03, 0.0), false],
	"crabback": [150.0, 38.0, 0.17, Vector3(0, 0.03, 0.0), false], "crabclose": [24.0, 12.0, 0.085, Vector3(0.0, 0.034, -0.035), false], "crabstep": [35.0, 14.0, 0.22, Vector3(0, 0.028, 0.0), false],
	"octside": [90.0, 14.0, 0.44, Vector3(0, 0.03, 0.0), false], "octfront": [35.0, 28.0, 0.50, Vector3(0, 0.02, 0.0), false], "octtop": [90.0, 82.0, 0.60, Vector3(0, 0.02, 0.0), false],
	"octhead": [74.0, 12.0, 0.17, Vector3(0, 0.045, 0.02), false], "octeye": [80.0, 6.0, 0.060, Vector3(0.015, 0.046, -0.012), false], "octback": [150.0, 30.0, 0.30, Vector3(0, 0.04, 0.05), false],
	"octarm": [40.0, 24.0, 0.18, Vector3(0.10, 0.01, -0.10), false], "octsea": [48.0, 16.0, 0.52, Vector3(0, 0.03, 0.0), true],
	"mantatop": [90.0, 88.0, 4.6, Vector3(0, 0, 0.1), false], "mantaunder": [90.0, -86.0, 4.6, Vector3(0, 0, 0.1), false], "mantahead": [40.0, 12.0, 1.9, Vector3(0, 0, -0.7), false], "mantaside": [90.0, 2.0, 3.2, Vector3(0, 0, 0.3), false],
	"mantafeed": [24.0, 4.0, 1.9, Vector3(0, -0.1, -0.8), true], "mantaface": [66.0, 2.0, 1.7, Vector3(0, -0.1, -0.8), false], "mantaup": [30.0, 16.0, 4.9, Vector3(0, 0.1, 0), true], "mantadown": [30.0, -16.0, 4.9, Vector3(0, 0, 0), true], "mantalobe": [58.0, 8.0, 0.8, Vector3(0.40, 0.0, -1.0), false],
	"pgstand": [70.0, 6.0, 0.46, Vector3(0, 0.0, -0.02), false], "pgfront": [24.0, 8.0, 0.46, Vector3(0, 0.0, -0.02), false], "pgback": [146.0, 10.0, 0.46, Vector3(0, 0.0, -0.02), false],
	"pgface": [66.0, 4.0, 0.17, Vector3(0, 0.165, -0.10), false], "pgbray": [40.0, 4.0, 0.17, Vector3(0, 0.165, -0.10), false], "pgfeet": [48.0, 16.0, 0.17, Vector3(0, -0.165, -0.02), false],
	"pgswim": [48.0, 14.0, 0.62, Vector3(0, 0, 0.0), true], "pgdown": [48.0, 14.0, 0.62, Vector3(0, 0, 0.0), true], "pgglide": [66.0, 8.0, 0.62, Vector3(0, 0, 0.0), true], "pgfloat": [70.0, 6.0, 0.56, Vector3(0, 0.05, 0.0), true],
	"sunside": [90.0, 2.0, 4.3, Vector3(0, 0, 0), false], "sunhead": [66.0, 4.0, 1.7, Vector3(0, 0.05, -0.62), false], "sunface": [22.0, 6.0, 1.5, Vector3(0, 0.05, -0.8), false], "sunfront": [30.0, 8.0, 4.3, Vector3(0, 0, 0), false],
	"sunback": [146.0, 10.0, 3.0, Vector3(0, 0.1, 0.4), false], "sunsea": [54.0, 6.0, 4.6, Vector3(0, 0, 0), true], "sunbeat0": [40.0, 10.0, 4.6, Vector3(0, 0, 0), true], "sunbeat1": [40.0, 10.0, 4.6, Vector3(0, 0, 0), true], "sunbeat2": [40.0, 10.0, 4.6, Vector3(0, 0, 0), true], "sunbeat3": [40.0, 10.0, 4.6, Vector3(0, 0, 0), true],
	"huntside": [90.0, 0.0, 1.12, 0.5, true], "huntface": [34.0, 14.0, 0.95, 0.35, true],
	"face": [66.0, 5.0, 0.17, 0.115, false], "jaw": [58.0, 2.0, 0.30, 0.10, false], "mouth": [14.0, 2.0, 0.24, 0.08, false], "abyss": [38.0, 6.0, 0.62, 0.22, true],
	"sea": [62.0, 8.0, 1.25, 0.5, true], "seafar": [100.0, 2.0, 3.6, 0.5, true], "seahead": [50.0, 6.0, 0.6, 0.25, true]}

var out := "user://fauna.png"
var views: PackedStringArray = ["side", "head", "front", "tail", "top", "below", "sea", "seahead", "seafar"]


func _init() -> void:
	var names: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--view="):
			views = a.substr(7).split(",")
		else:
			names.append(a)
	_run.call_deferred(names)


func _run(names: PackedStringArray) -> void:
	for n in names:
		await _picture(n, out if names.size() == 1 else out.replace(".png", "_%s.png" % n))
	quit()


static func texture(path: String) -> ImageTexture:
	var img := Image.load_from_file(path)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func mesh_of(path: String) -> Mesh:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		return null
	var found: Array[Node] = [doc.generate_scene(state)]
	while not found.is_empty():
		var n: Node = found.pop_back()
		var m: Variant = n.get("mesh")
		if m is ImporterMesh:
			return m.get_mesh()
		if m is Mesh:
			return m
		found.append_array(n.get_children())
	return null


func _picture(id: String, path: String) -> void:
	var dir := ProjectSettings.globalize_path("res://assets/fauna/" + id)
	var mesh := mesh_of(dir + ".glb")
	if mesh == null:
		print("no mesh for ", id)
		return
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % Fauna.shader_of(id))
	m.set_shader_parameter("albedo_tex", texture(dir + "_albedo.png"))
	m.set_shader_parameter("normal_tex", texture(dir + "_normal.png"))
	m.set_shader_parameter("look_tex", texture(dir + "_look.png"))
	if Fauna.shader_of(id) == "shell":
		Fauna.rig_up(m, id)
	elif id == "octopus":
		OctopusBody.still(m)
	var box := mesh.get_aabb()
	var tall := box.size.y > box.size.z                     # a seahorse: its head is at the top
	var size := maxf(maxf(box.size.z, box.size.x), box.size.y * 1.35)
	m.set_shader_parameter("z_head", box.position.z)
	m.set_shader_parameter("body_length", box.size.z)
	print("%s: %d triangles, %.2f x %.2f x %.2f m" % [id, mesh.get_faces().size() / 3, box.size.x, box.size.y, box.size.z])

	var cols := 3 if views.size() > 4 else (2 if views.size() > 1 else 1)
	var rows := ceili(views.size() / float(cols))
	var cell := Vector2i(1920 / cols, 1440 / rows) if cols > 1 else Vector2i(1600, 1000)
	var sheet := Image.create(cell.x * cols, cell.y * rows, false, Image.FORMAT_RGB8)
	var vp := SubViewport.new()
	vp.size = cell
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	vp.add_child(sun)
	var fill := DirectionalLight3D.new()
	vp.add_child(fill)
	var fish := MeshInstance3D.new()
	fish.mesh = mesh
	fish.material_override = m
	fish.custom_aabb = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE) if id == "octopus" else AABB()
	vp.add_child(fish)
	if id == "octopus":
		var cups := MeshInstance3D.new()
		cups.mesh = mesh_of(dir + "_cups.glb")
		cups.material_override = m
		cups.custom_aabb = fish.custom_aabb
		fish.add_child(cups)
	var cam := Camera3D.new()
	cam.near = 0.01
	cam.fov = 28.0
	vp.add_child(cam)
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	for i in views.size():
		var v: Array = VIEWS[views[i]]
		var sea: bool = v[4]
		# at rest, unless the view is a moment of its swimming
		var walk := views[i].begins_with("walk")
		var beat := views[i].begins_with("beat") or views[i].begins_with("sunbeat") or walk
		for k: String in Fauna.SWIM.get(id, {}):
			m.set_shader_parameter(k, Fauna.SWIM[id][k])
		m.set_shader_parameter("time_freq", 0.0)
		m.set_shader_parameter("brightness", 1.0)
		if not beat:
			m.set_shader_parameter("amp", 0.0)
			m.set_shader_parameter("flutter", 0.0)
		fish.set_instance_shader_parameter("swim_phase", PI * 0.5 * float(views[i].right(1)) if beat else 0.0)
		fish.set_instance_shader_parameter("swim_amount", 0.30 if walk else (1.0 if beat else 0.0))
		fish.set_instance_shader_parameter("stride", 3.3 if walk else 1.0)
		fish.set_instance_shader_parameter("fold", 1.0 if (beat and not walk and id == "iguana") or views[i].begins_with("fold") else 0.0)
		fish.set_instance_shader_parameter("puffed", 1.0 if views[i].begins_with("puff") else 0.0)
		fish.set_instance_shader_parameter("nod", Vector2(-0.5, 0.25) if views[i] == "graze" else Vector2.ZERO)
		if id == "sailfish":
			fish.set_instance_shader_parameter("ablaze", 1.0 if views[i].begins_with("hunt") else 0.0)
		if id == "wraith":
			fish.set_instance_shader_parameter("jaw_open", 1.0 if views[i] in ["jaw", "mouth", "abyss"] else 0.0)
			fish.set_instance_shader_parameter("glow", 3.0 if views[i] == "abyss" else 1.0)
		if views[i] in ["lobflip", "crabstep", "lobback"]:
			var feet := (Fauna.rig(id)["foot"] as PackedVector3Array).duplicate()
			for k in feet.size():
				feet[k] += Vector3(0.0, 0.014 * (k % 3), 0.022 * sin(k * 2.4))
			m.set_shader_parameter("foot_at", feet)
			fish.set_instance_shader_parameter("flex", {"lobflip": 2.3, "lobback": 0.5}.get(views[i], 0.0))
			fish.set_instance_shader_parameter("horns", Vector4(0.25, 0.35, 0.1, -0.1))
			fish.set_instance_shader_parameter("claws", Vector4(0.45, 0.0, -0.2, 0.1))
		if id == "manta":
			var fed := 1.0 if views[i] in ["mantafeed", "mantaface"] else 0.0
			fish.set_instance_shader_parameter("jaw_open", fed)
			fish.set_instance_shader_parameter("unroll", fed)
			if views[i] in ["mantaup", "mantadown"]:
				fish.set_instance_shader_parameter("swim_amount", 1.0)
				fish.set_instance_shader_parameter("swim_phase", 2.2 if views[i] == "mantaup" else 5.2)
		if id == "penguin":
			var up := views[i] in ["pgstand", "pgfront", "pgback", "pgface", "pgbray", "pgfeet"]
			fish.transform = Transform3D(Basis(Vector3.RIGHT, 1.40), Vector3.ZERO) if up else Transform3D.IDENTITY
			fish.set_instance_shader_parameter("stand", PI - 1.40 if up else 0.0)
			fish.set_instance_shader_parameter("crane", Vector2(0.30, 0.9 if views[i] in ["pgface", "pgbray"] else 0.2) if up else (Vector2(1.25, 1.0) if views[i] == "pgfloat" else Vector2.ZERO))
			fish.set_instance_shader_parameter("nod", Vector2(-1.70, 0.0) if up else (Vector2(-1.20, 0.0) if views[i] == "pgfloat" else Vector2.ZERO))
			fish.set_instance_shader_parameter("fold", 1.0 if up or views[i] == "pgglide" else 0.0)
			fish.set_instance_shader_parameter("jaw_open", 0.8 if views[i] == "pgbray" else 0.0)
			fish.set_instance_shader_parameter("swim_amount", 1.0 if views[i] in ["pgswim", "pgdown"] else 0.0)
			fish.set_instance_shader_parameter("swim_phase", 1.6 if views[i] == "pgswim" else 4.7)
		if id.begins_with("moray"):
			fish.set_instance_shader_parameter("jaw_open", 1.0 if views[i].begins_with("gape") else 0.0)
		var water := Color(0.06, 0.38, 0.46) if views[i] != "abyss" else Color(0.004, 0.02, 0.035)
		env.background_color = water if sea else Color(0.42, 0.45, 0.48)
		env.ambient_light_color = water.lightened(0.35) if sea else Color(0.8, 0.86, 0.92)
		env.ambient_light_energy = 0.55 if sea else 0.35
		env.tonemap_exposure = 1.15 if sea else 1.0
		env.adjustment_enabled = sea
		env.adjustment_contrast = 1.10
		env.adjustment_saturation = 1.18
		sun.light_energy = 1.05 if sea else 0.95
		sun.rotation_degrees = Vector3(-62, 40, 0) if sea else Vector3(-48, 60, 0)
		sun.light_color = Color(0.75, 0.95, 1.0) if sea else Color(1, 0.98, 0.95)
		fill.visible = not sea
		fill.light_energy = 0.22
		fill.rotation_degrees = Vector3(20, 120, 0)
		var place: bool = v[3] is Vector3
		var target: Vector3 = v[3] if place else Vector3(0, box.get_center().y, box.position.z + box.size.z * float(v[3]))
		if place:
			pass
		elif views[i] in ["side", "top", "below", "sea", "seafar"]:
			target = box.get_center()
		elif tall:
			target = Vector3(box.get_center().x, box.end.y - box.size.y * float(v[3]), box.get_center().z)
		var aspect := cell.x / float(cell.y)
		var d := (1.0 if place else size) * float(v[2]) * 0.5 / tan(deg_to_rad(14.0)) / aspect
		var b := Basis.from_euler(Vector3(deg_to_rad(-float(v[1])), deg_to_rad(180.0 - float(v[0])), 0))
		cam.transform = Transform3D(b, target + b.z * d)
		RenderingServer.global_shader_parameter_set("player_pos", cam.position if sea else Vector3(0, 500, 0))
		var glow := water.srgb_to_linear() * 1.05
		RenderingServer.global_shader_parameter_set("cave_sea", Vector4(glow.r, glow.g, glow.b, 0.03))
		for k in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, cell), Vector2i((i % cols) * cell.x, (i / cols) * cell.y))
	vp.queue_free()
	sheet.save_png(path)
	print("saved ", path)
