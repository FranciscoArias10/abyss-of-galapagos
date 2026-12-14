extends SceneTree
## Prints each surface's material and bounds of a custom glb (default wraith).
func _init() -> void:
	var sc: PackedScene = load("res://assets/custom/wraith.glb")
	var root := sc.instantiate()
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mesh: Mesh = n.mesh
			for s in mesh.get_surface_count():
				var m: Material = mesh.surface_get_material(s)
				var verts: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				var bb := AABB(verts[0], Vector3.ZERO)
				for v in verts:
					bb = bb.expand(n.transform * v)
				print(n.name, " surf", s, " mat=", m.resource_name if m else "null", " aabb=", bb)
		stack.append_array(n.get_children())
	quit()
