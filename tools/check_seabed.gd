extends SceneTree
## Seabed anchoring check (headless):
##   godot --headless --path . -s tools/check_seabed.gd [-- --radius=1 --cx=0 --cz=0 --verbose]
## 1. Seabed.inside_rock tells the two sides of every rock's skin apart.
## 2. Populates the chunks around (cx, cz) like the game does and tests every
##    flora instance along its own axis: its base must touch the surface it
##    grows from (not hover over it), must not be buried (more than half its
##    height under that surface) and its body must not start inside rock.
##    Prints the time per chunk and the failures per mesh family; exits with
##    code 1 on failures.

const FLOAT_TOL := 0.05     # m the base may sit above the surface

var verbose := false


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var radius := int(args.get("radius", "1"))
	var cx := int(args.get("cx", "0"))
	var cz := int(args.get("cz", "0"))
	verbose = args.has("verbose")
	WorldDecor.keep_transforms = true
	var ok := _check_inside()
	var fails := 0
	var total := 0
	var per_fam := {}
	var worst_ms := 0.0
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var key := Vector2i(cx + dx, cz + dz)
			var root := Node3D.new()
			var t0 := Time.get_ticks_usec()
			WorldDecor.populate_chunk(root, key, Terrain.CHUNK)
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			worst_ms = maxf(worst_ms, ms)
			var r := _check_chunk(root, per_fam)
			total += r[0]
			fails += r[1]
			print("chunk %s: %d flora, %d bad, %d rocks, %.1f ms" % [key, r[0], r[1], r[2], ms])
			root.free()
	for fam: String in per_fam:
		var st: Array = per_fam[fam]
		if st[1] + st[2] + st[3] > 0:
			print("  %-18s %5d placed  %3d floating  %3d buried  %3d inside rock" % [fam, st[0], st[1], st[2], st[3]])
	print("flora %d, bad %d (%.2f%%), worst chunk %.1f ms" % [total, fails, 100.0 * fails / maxi(total, 1), worst_ms])
	quit(0 if ok and fails * 200 <= total else 1)


## Seabed.inside_rock must tell the two sides of every rock's skin apart:
## just under each surface sample is rock, just outside it is water.
func _check_inside() -> bool:
	var good := 0
	var n := 0
	var worst := ""
	var worst_rate := 1.0
	for id: String in Seabed.BOULDERS + Seabed.LEDGES + Seabed.PINNACLES + Seabed.SLABS + Seabed.RUBBLE + ["rock_arch_0", "rock_cave_0"]:
		var inf := Seabed.info(id)
		if inf.is_empty() or not inf.has("tm"):
			print("inside test: %s missing" % id)
			return false
		var sp: PackedVector3Array = inf["sp"]
		var sn: PackedVector3Array = inf["sn"]
		var g := 0
		for k in sp.size():
			var below := Seabed.inside_model(inf["tm"], inf["fn"], sp[k] - sn[k] * 0.03, Vector3.UP)
			var above := Seabed.inside_model(inf["tm"], inf["fn"], sp[k] + sn[k] * 0.03, Vector3.UP)
			if below and not above:
				g += 1
		var rate := float(g) / maxf(sp.size(), 1.0)
		if rate < worst_rate:
			worst_rate = rate
			worst = id
		good += g
		n += sp.size()
	var ok := n > 0 and float(good) / n > 0.97 and worst_rate > 0.9
	print("inside test: %d of %d skin samples have rock under them and water over them (worst %s %.1f%%) -> %s" % [
		good, n, worst, worst_rate * 100.0, "ok" if ok else "BROKEN"])
	return ok


## [instances, failures, rocks] for one populated chunk (its probes are still live).
func _check_chunk(root: Node3D, per_fam: Dictionary) -> Array:
	var n := 0
	var bad := 0
	var rocks := 0
	for c in root.get_children():
		if not c is MultiMeshInstance3D:
			continue
		var mm := (c as MultiMeshInstance3D).multimesh
		if c.name.begins_with("Rocks_"):
			rocks += mm.instance_count
			continue
		var fam := _family(mm.mesh)
		if not per_fam.has(fam):
			per_fam[fam] = [0, 0, 0, 0]
		var st: Array = per_fam[fam]
		var foot: Array = WorldDecor.FOOT.get(fam, [0.3, 0.05, 0.5, 0.5])
		for xf: Transform3D in c.get_meta("xforms", []):
			var up := xf.basis.y.normalized()
			var p := xf.origin
			var s := xf.basis.x.length()
			var sy := xf.basis.y.length()
			var hgt := float(foot[3]) * sy
			# where the plant's axis leaves the surface it grows from (its root):
			# march out from the base until the water (at most sink + half its
			# height), then bisect; or, from a base in the water, the surface under it
			var allowed := float(foot[1]) * s + hgt * 0.5 + 0.05
			var rt := Vector3.INF
			var why := ""
			if Seabed.solid(p + up * 0.02):
				var d0 := 0.02
				var d := 0.06
				while d <= allowed + 0.001:
					if not Seabed.solid(p + up * d):
						for _b in 7:
							var dm := (d0 + d) * 0.5
							if Seabed.solid(p + up * dm):
								d0 = dm
							else:
								d = dm
						rt = p + up * d
						break
					d0 = d
					d += 0.04
				if rt == Vector3.INF:
					why = "buried"
			else:
				var t := Seabed.first_hit(p + up * 0.02, p - up * (FLOAT_TOL + 0.02))
				if t < 0.0:
					why = "floating"
				else:
					rt = p + up * (0.02 - t * (FLOAT_TOL + 0.04))
			# its body must stand in open water (the points WorldDecor._clear tests)
			if why == "" and (Seabed.solid(rt + up * maxf(0.12, hgt * 0.35)) or Seabed.solid(rt + up * hgt * 0.7)):
				why = "inside rock"   # it runs into rock (or sand) beyond its root
			n += 1
			st[0] += 1
			if why == "":
				continue
			st[{"floating": 1, "buried": 2, "inside rock": 3}[why]] += 1
			bad += 1
			if verbose:
				var rb := Seabed.rock_below(p.x, p.z, p.y + 3.0, p.y - 3.0)
				print("    %s %s at %s up %s scale %.2f: ground %.2f, rock %s" % [
					why, fam, p, up, s, Seabed.ground_y(p.x, p.z) - p.y,
					"none" if rb.is_empty() else "%.2f" % ((rb["position"] as Vector3).y - p.y)])
	return [n, bad, rocks]


func _family(mesh: Mesh) -> String:
	if mesh == null:
		return "?"
	for fam: String in WorldDecor.FOOT:
		if mesh.resource_name.begins_with(fam):
			return fam
	return mesh.resource_name if mesh.resource_name != "" else "procedural"
