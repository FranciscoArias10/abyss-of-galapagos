extends SceneTree
func _init() -> void:
	var sc: PackedScene = load("res://assets/custom/wraith.glb")
	var root := sc.instantiate()
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			for s in n.mesh.get_surface_count():
				var m: Material = n.mesh.surface_get_material(s)
				print(n.name, " surf", s, " mat=", m.resource_name if m else "null")
		stack.append_array(n.get_children())
	quit()
