extends SceneTree
## Checks the submarine caves with all that lives in them (headless):
##   godot --headless --path . -s tools/check_caves.gd [-- --only=cave_gruta] [--every]
## Brings a cave of each design in as the game does (--every: all of Caves.SITES), lets
## CaveLife fill it and tests that
## - a diver (a ball of 0.42 m) gets along the middle of every gallery;
## - from every point the way out (Caves.route) ends in the open sea, with at most a bend
##   round a column (CaveLife._bent);
## - the sharks' way from their beds to their rounds and back keeps off the rock;
## - what grows is held by the rock: its foot not in the water, its body not in the rock;
## - the game knows that a diver beside any stretch of its rock is in the cave (Caves.where),
##   but for the pits, open to the sea above; and that one over the seabed above it is not.
## Prints what there is of each kind, the time it took to fill and the longest frame.
## Exits with code 1 when something fails.

const BODY := 0.42           # half a diver's width
const SHARK := 0.20

var _bad := 0
var _n := 0
var _name_of := {}           # mesh -> its id in WorldDecor


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	var every := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.get_slice("=", 1)
		every = every or a == "--every"
	WorldDecor.keep_transforms = true
	var meshes := WorldDecor._chunk_meshes()
	for id: String in meshes:
		if meshes[id] is Mesh:
			_name_of[meshes[id]] = id
	var caves := Caves.new()
	root.add_child(caves)
	caves.set_process(false)
	var seen := {}
	for s in Caves.sites():
		if (only != "" and s["id"] != only) or (seen.has(s["id"]) and not every):
			continue
		seen[s["id"]] = true
		await _check(caves, s)
		_n += 1
	print("caves: %d checked, %d faults" % [_n, _bad])
	quit(1 if _bad > 0 else 0)


func _check(caves: Caves, s: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	caves.bring(s, true)
	var brought := (Time.get_ticks_usec() - t0) / 1000.0
	var node: Node3D = s["root"]
	# CaveLife works in slices; it is done when nothing has been added for a while
	var worst := 0.0
	var quiet := 0
	var count := -1
	var frames := 0
	while quiet < 12 and frames < 4000:
		var f0 := Time.get_ticks_usec()
		await process_frame
		worst = maxf(worst, (Time.get_ticks_usec() - f0) / 1000.0)
		frames += 1
		if node.get_child_count() == count and not CaveLife.busy(node):
			quiet += 1
		else:
			quiet = 0
		count = node.get_child_count()
	var d := Caves.info(s["id"])
	var xf: Transform3D = s["xf"]
	var space := node.get_world_3d().direct_space_state
	var kinds := {}
	var plants := 0
	var loose := 0
	var sharks := 0
	var astray := 0
	for c in node.get_children():
		if c is CaveShark:
			sharks += 1
			var hit := (c as CaveShark).scrape(space, SHARK)
			if hit != Vector3.INF:
				astray += 1
				print("    shark at %s: its way meets rock at %s" % [_v(xf.affine_inverse() * (c as Node3D).position), _v(xf.affine_inverse() * hit)])
		elif c is MultiMeshInstance3D:
			var mm := (c as MultiMeshInstance3D).multimesh
			var id: String = _name_of.get(mm.mesh, "soldierfish")
			var what := id.rstrip("0123456789").trim_suffix("_")
			kinds[what] = kinds.get(what, 0) + mm.instance_count
			plants += mm.instance_count
			for t: Transform3D in c.get_meta("xforms", []):
				var up := t.basis.y.normalized()
				var top: float = mm.mesh.get_aabb().end.y * t.basis.y.length()
				var foot := xf * t.origin
				var over := xf.basis * up
				# its foot in the water, or its tip in the rock
				if _free(space, foot + over * maxf(0.24, 0.3 * t.basis.y.length()), foot - over * 0.22):
					loose += 1
					if loose < 6:
						var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(foot + over * 0.6, foot - over * 0.8, 1))
						print("    %s at %s: its foot is %s from the rock" % [id, _v(t.origin), "far" if r.is_empty() else "%.2f m" % (0.6 - (r["position"] as Vector3).distance_to(foot + over * 0.6))])
				elif top > 0.2 and not _free(space, foot + over * 0.16, foot + over * top * 0.9):
					loose += 1
					if loose < 6:
						print("    %s runs into rock at %s" % [id, _v(t.origin)])
	# the galleries themselves
	var tight := 0
	var ball := SphereShape3D.new()
	ball.radius = BODY
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = 1 | WorldDecor.LIVING
	for w: Array in d["way"]:
		q.transform = Transform3D(Basis(), xf * Vector3(w[0], w[1], w[2]))
		if not space.intersect_shape(q, 1).is_empty():
			tight += 1
			if tight < 4:
				print("    tight at %s, %.1f x %.1f m" % [_v(Vector3(w[0], w[1], w[2])), float(w[3]) * 2.0, w[4]])
	var lost := 0
	var at: PackedVector3Array = d["way_at"]
	var job := {"xf": xf, "space": space}
	for i in at.size():
		if CaveLife._bent(job, Caves.route(d, at[i])["way"]).is_empty():
			lost += 1
			if lost < 4:
				print("    no way out of %s" % _v(at[i]))
	var missed := 0
	for w: Array in d["spots"]:
		var p := Vector3(w[0], w[1], w[2]) + Vector3(w[3], w[4], w[5]).normalized() * 0.7
		if d["sky"].any(func(o: Array) -> bool: return Vector2(p.x - float(o[0]), p.z - float(o[1])).length() < float(o[2]) + 0.8):
			continue             # a crack, too narrow for a diver
		if float(w[7]) > 7.0 and p.y < -3.0 and float(w[6]) < 0.12 and not Caves.where(s, xf * p)["inside"]:
			missed += 1
			if missed < 5:
				print("    does not count as inside: %s, %.0f m from the exit" % [_v(p), w[7]])
	# and nobody over the seabed above it does
	var box: AABB = s["box"]
	var above := 0
	for i in int(box.size.x / 2.0) + 1:
		for k in int(box.size.z / 2.0) + 1:
			var p := xf * Vector3(box.position.x + i * 2.0, 0.0, box.position.z + k * 2.0)
			p.y = Terrain.height_at(p.x, p.z) + 0.7
			if Caves.rim_distance(p.x, p.z) > 0.5 and Caves.where(s, p)["inside"]:
				above += 1
				if above < 4:
					print("    counts as inside from the seabed over it: %s" % _v(xf.affine_inverse() * p))
	_bad += tight + lost + astray + loose + missed + above
	print("%-26s in %.0f ms, filled in %d frames (longest %.1f ms): %d things, %d sharks | badly set %d, tight %d, ways out through rock %d, sharks through rock %d, not counted as inside %d, outside but counted %d" % [s["name"], brought, frames, worst, plants, sharks, loose, tight, lost, astray, missed, above])
	var keys := kinds.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return kinds[a] > kinds[b])
	print("    " + ", ".join(keys.map(func(k: String) -> String: return "%s %d" % [k, kinds[k]])))
	caves._drop(s)


func _free(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()


func _v(p: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]
