extends SceneTree
## Pictures of the plants, corals and other growths of the seabed from several sides, with the
## game's own materials, without starting it (the models have to be imported):
##   godot --path . -s tools/flora_viewer.gd -- padina_0 sea_fan_0 [--out=folder] [--sea] [--cell=640x480]
## A name without its number shows both variants, `all` every one; name:material paints it with
## another of WorldDecor's materials. One row per model: as the diver sees it from above, from
## the side, from the other side and up close.

const DEEP := Vector3(0.0, -10.0, 0.0)     # the shaders let nothing stand out of the water
const VIEWS := [[30.0, 34.0, 1.30, 0.0], [0.0, 6.0, 1.25, 0.0], [90.0, 10.0, 1.25, 0.0], [38.0, 24.0, 0.42, 0.22]]   # yaw, pitch, spread, how far up it looks

var out := "user://flora"
var sea := false
var cell := Vector2i(640, 480)


func _init() -> void:
	var names: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--sea":
			sea = true
		elif a.begins_with("--cell="):
			cell = Vector2i(int(a.substr(7).get_slice("x", 0)), int(a.substr(7).get_slice("x", 1)))
		elif not a.begins_with("--"):
			names.append(a)
	_run.call_deferred(names)


func _run(names: PackedStringArray) -> void:
	var meshes := WorldDecor._chunk_meshes()
	var mats: Dictionary = meshes["mats"]
	var table: Dictionary = load("res://scripts/main.gd").get_script_constant_map()["_GALLERY_MAT"]
	var todo: Array = []
	for n in names:
		var id := n.get_slice(":", 0)
		for k: String in meshes:
			if k != "mats" and (id == "all" or k == id or k.left(k.length() - 2) == id):
				var mat: String = n.get_slice(":", 1) if ":" in n else table.get(k, table.get(k.left(k.length() - 2), ""))
				todo.append([k, mat])
	DirAccess.make_dir_recursive_absolute(out)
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
	var water := Color(0.06, 0.38, 0.46)
	env.background_mode = Environment.BG_COLOR
	env.background_color = water if sea else Color(0.42, 0.45, 0.48)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = water.lightened(0.35) if sea else Color(0.8, 0.86, 0.92)
	env.ambient_light_energy = 0.55 if sea else 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15 if sea else 1.0
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 40, 0)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.light_color = Color(0.75, 0.95, 1.0) if sea else Color(1, 0.98, 0.95)
	vp.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	floor_mesh.mesh = plane
	var sand := StandardMaterial3D.new()
	sand.albedo_color = Color(0.46, 0.44, 0.40)
	sand.roughness = 1.0
	floor_mesh.material_override = sand
	floor_mesh.position = DEEP
	vp.add_child(floor_mesh)
	var cam := Camera3D.new()
	cam.near = 0.01
	cam.fov = 30.0
	vp.add_child(cam)
	var glow := water.srgb_to_linear() * 1.05
	RenderingServer.global_shader_parameter_set("cave_sea", Vector4(glow.r, glow.g, glow.b, 0.03))
	for t: Array in todo:
		var mesh: Mesh = meshes[t[0]]
		if mesh == null:
			print("no mesh for ", t[0])
			continue
		# several of them, as a MultiMesh: the shaders read the plant's own place from it
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis.IDENTITY, DEEP))
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		if t[1] != "":
			node.material_override = mats[t[1]]
		vp.add_child(node)
		var box := mesh.get_aabb()
		var size := maxf(maxf(box.size.x, box.size.z), box.size.y)
		print("%s %s: %d triangles, %.2f x %.2f x %.2f m" % [t[0], t[1], mesh.get_faces().size() / 3, box.size.x, box.size.y, box.size.z])
		var sheet := Image.create(cell.x * VIEWS.size(), cell.y, false, Image.FORMAT_RGB8)
		for i in VIEWS.size():
			var v: Array = VIEWS[i]
			var target := DEEP + box.get_center() + Vector3.UP * box.size.y * float(v[3])
			var b := Basis.from_euler(Vector3(deg_to_rad(-float(v[1])), deg_to_rad(float(v[0])), 0))
			var d := size * float(v[2]) * 0.5 / tan(deg_to_rad(15.0))
			cam.transform = Transform3D(b, target + b.z * d)
			RenderingServer.global_shader_parameter_set("player_pos", cam.position if sea else Vector3(0, 500, 0))
			for k in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, cell), Vector2i(i * cell.x, 0))
		sheet.save_png("%s/%s.png" % [out, t[0] if t[1] == "" or not (":" in " ".join(names)) else "%s_%s" % [t[0], t[1]]])
		node.queue_free()
	quit()
