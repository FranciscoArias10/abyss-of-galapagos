extends SceneTree
## Asset pipeline tool. Bakes every procedural model to:
##   res://assets/models/<id>.tres  (Godot ArrayMesh resource)
##   res://assets/models/<id>.obj   (open/edit in Blender, Nomad, any sculptor)
## To replace a model with a hand-sculpted one, save it as
##   res://assets/custom/<id>.obj  — AssetFactory picks it up automatically.
## Run:  godot --headless --path <project> --script res://tools/export_models.gd

func _init() -> void:
	var models := {
		"wraith_head": AssetFactory.wraith_head(),
		"wraith_segment": AssetFactory.wraith_segment(),
		"wraith_tail": AssetFactory.wraith_tail(),
		"fish": AssetFactory.fish_mesh(),
		"rock_0": AssetFactory.rock_mesh(100, 1.0, 0.7, 0.5),
		"basalt_columns_0": AssetFactory.basalt_columns(200),
		"vent_0": AssetFactory.vent_chimney(300),
		"kelp": AssetFactory.kelp_mesh(),
		"sea_fan_0": AssetFactory.sea_fan(400, AssetFactory.mat(Color.WHITE)),
		"sponge_0": AssetFactory.tube_sponge(500, AssetFactory.mat(Color.WHITE)),
		"anemone": AssetFactory.glow_anemone(600),
		"deep_crystal": AssetFactory.crystal_cluster(700, AssetFactory.shared("deep_crystal"), 1.6),
		"ore_titanium_0": AssetFactory.ore_mesh("titanium", 800),
		"ore_copper_0": AssetFactory.ore_mesh("copper", 800),
		"ore_quartz_0": AssetFactory.ore_mesh("quartz", 800),
		"solar_panel": AssetFactory.solar_panel_mesh(),
		"thermal_gen": AssetFactory.thermal_gen_mesh(),
		"beacon": AssetFactory.beacon_mesh(),
	}
	var dir := ProjectSettings.globalize_path("res://assets/models")
	DirAccess.make_dir_recursive_absolute(dir)
	var total := 0
	for id in models:
		var mesh: ArrayMesh = models[id]
		var err := ResourceSaver.save(mesh, "res://assets/models/%s.tres" % id)
		var tris := _write_obj(mesh, dir.path_join("%s.obj" % id))
		total += tris
		print("exported %-18s surfaces=%d tris=%d save_err=%d" % [id, mesh.get_surface_count(), tris, err])
	print("TOTAL models=%d tris=%d" % [models.size(), total])
	quit()


func _write_obj(mesh: ArrayMesh, path: String) -> int:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_line("# Abyss of Galapagos procedural model")
	var offset := 1
	var tris := 0
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx = arr[Mesh.ARRAY_INDEX]
		f.store_line("o surface_%d" % s)
		for p in v:
			f.store_line("v %f %f %f" % [p.x, p.y, p.z])
		for q in n:
			f.store_line("vn %f %f %f" % [q.x, q.y, q.z])
		var count: int = idx.size() if idx != null else v.size()
		for t in count / 3:
			var a: int = (idx[t * 3] if idx != null else t * 3) + offset
			var b: int = (idx[t * 3 + 1] if idx != null else t * 3 + 1) + offset
			var c: int = (idx[t * 3 + 2] if idx != null else t * 3 + 2) + offset
			# Godot is clockwise-front, OBJ is counter-clockwise: swap b/c
			f.store_line("f %d//%d %d//%d %d//%d" % [a, a, c, c, b, b])
			tris += 1
		offset += v.size()
	f.close()
	return tris
