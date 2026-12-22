extends SceneTree
## Seabed anchoring check (headless):
##   godot --headless --path . -s tools/check_seabed.gd [-- --radius=1 --cx=0 --cz=0 --verbose]
## 1. Seabed.inside_rock tells the two sides of every rock's skin apart.
## 2. Populates the chunks around (cx, cz) like the game does and tests every
##    flora instance along its own axis: its base must touch the surface it
##    grows from (not hover over it), must not be buried (more than half its
##    height under that surface), its body must not start inside rock, the
##    sides of its body must not run into one (WorldDecor.body_hits), the ground
##    around it must not cover it up to its tips nor fall away under its foot
##    and show what it stands on, and it must not stand inside another plant (WorldDecor.crowds: a rigid coral,
##    sponge or shell never shares its spot; algae and grass may crowd a little).
##    Prints the time per chunk and the failures per mesh family; exits with
##    code 1 when more than 0.5% of the plants fail.
## 3. --map=out.png writes a top view of the checked chunks (0.5 m a pixel): the
##    seabed shaded by depth (pale shallows, dark deep, brown dry land), the landmarks and rocks dark, every plant a dot
##    coloured by its group (algae green, sea palms olive, corals orange,
##    sponges purple, fans and black coral red, anemones pink, urchins black,
##    crusts and shells white), to see where life gathers and the sand is bare.
## 4. --list=garden_eel (or rock_cave_1, any family or rock id) prints where its
##    groups are, chunk by chunk, for --pos in the game.

const FLOAT_TOL := 0.05     # m the base may sit above the surface

var verbose := false
var overlaps := {}         # "fam + fam" -> pairs of plants standing inside each other
var list_fam := ""         # --list: the family or rock whose places are printed
var map_on := false        # --map: collect what the top view draws
var map_plants := []       # [position, radius, rigid, family] of every plant
var map_rocks := []        # [position, radius] of every rock


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var radius := int(args.get("radius", "1"))
	var cx := int(args.get("cx", "0"))
	var cz := int(args.get("cz", "0"))
	verbose = args.has("verbose")
	map_on = args.has("map")
	list_fam = args.get("list", "")
	WorldDecor.keep_transforms = true
	WorldDecor.count_rejects = true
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
			if list_fam != "":
				_list(root, key)
			var r := _check_chunk(root, per_fam)
			total += r[0]
			fails += r[1]
			print("chunk %s: %d flora, %d bad, %d rocks, %.1f ms" % [key, r[0], r[1], r[2], ms])
			root.free()
	for fam: String in per_fam:
		var st: Array = per_fam[fam]
		if true:
			print("  %-18s %5d placed  %3d floating  %3d buried  %3d inside rock  %3d side in rock  %3d crowded  %3d only tips  %3d base shows" % [fam, st[0], st[1], st[2], st[3], st[4], st[5], st[6], st[7]])
	print("flora %d, bad %d (%.2f%%), worst chunk %.1f ms" % [total, fails, 100.0 * fails / maxi(total, 1), worst_ms])
	if map_on:
		_draw_map(args["map"], cx, cz, radius)
	var rk := WorldDecor.rejects.keys()
	rk.sort_custom(func(a, b): return WorldDecor.rejects[a] > WorldDecor.rejects[b])
	print("turned down while placing: ", ", ".join(rk.slice(0, 16).map(func(k): return "%s %d" % [k, WorldDecor.rejects[k]])))
	if not overlaps.is_empty():
		print("plants standing inside each other:")
	var pairs := overlaps.keys()
	pairs.sort_custom(func(a, b): return overlaps[a] > overlaps[b])
	for k in pairs.slice(0, 14):
		print("  %-38s %4d" % [k, overlaps[k]])
	quit(0 if ok and fails * 200 <= total else 1)


## Seabed.inside_rock must tell the two sides of every rock's skin apart:
## just under each surface sample is rock, just outside it is water.
func _check_inside() -> bool:
	var good := 0
	var n := 0
	var worst := ""
	var worst_rate := 1.0
	var formations: Array = Seabed.FORMATIONS.map(func(f: Array) -> String: return f[0])
	for id: String in Seabed.BOULDERS + Seabed.LEDGES + Seabed.PINNACLES + Seabed.SLABS + Seabed.RUBBLE + ["rock_arch_0", "rock_cave_0"] + formations:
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


## Prints where --list's family or rock is in one chunk: each rock, or the middle of the plants.
func _list(root: Node3D, key: Vector2i) -> void:
	for e: Dictionary in Seabed.layout(key):
		if String(e["id"]).begins_with(list_fam):
			var xf: Transform3D = e["xf"]
			print("  %s at %.1f,%.1f,%.1f  yaw %.0f  foot %.1f  top %.1f" % [e["id"], xf.origin.x, xf.origin.y, xf.origin.z,
				rad_to_deg(atan2(-xf.basis.x.z, xf.basis.x.x)), e["foot"], e["top"]])
	var mid := Vector3.ZERO
	var n := 0
	for c in root.get_children():
		if c is MultiMeshInstance3D and c.has_meta("xforms") and _family((c as MultiMeshInstance3D).multimesh.mesh) == list_fam:
			for t: Transform3D in c.get_meta("xforms"):
				mid += t.origin
				n += 1
	if n > 0:
		print("  %d %s round %.1f,%.1f,%.1f" % [n, list_fam, mid.x / n, mid.y / n, mid.z / n])


## [instances, failures, rocks] for one populated chunk (its probes are still live).
func _check_chunk(root: Node3D, per_fam: Dictionary) -> Array:
	var n := 0
	var bad := 0
	var rocks := 0
	var bodies := []
	for c in root.get_children():
		if not c is MultiMeshInstance3D:
			continue
		var mm := (c as MultiMeshInstance3D).multimesh
		if c.name.begins_with("Rocks_"):
			rocks += mm.instance_count
			if map_on:
				var ab := mm.mesh.get_aabb()
				for i in mm.instance_count:
					var xf := mm.get_instance_transform(i)
					map_rocks.append([xf.origin, maxf(ab.size.x, ab.size.z) * 0.42 * xf.basis.x.length()])
			continue
		var fam := _family(mm.mesh)
		if not per_fam.has(fam):
			per_fam[fam] = [0, 0, 0, 0, 0, 0, 0, 0]
		var g := WorldDecor.geo(mm.mesh.resource_name)
		var mb: AABB = g[0] if not g.is_empty() else mm.mesh.get_aabb()
		var rigid: bool = g[2] if not g.is_empty() else true
		var st: Array = per_fam[fam]
		var foot: Array = WorldDecor.FOOT.get(fam, [0.3, 0.05, 0.5, 0.5])
		var shelf := fam in WorldDecor.SHELF
		for xf: Transform3D in c.get_meta("xforms", []):
			# a shelf coral's axis runs out of the rock face it juts from
			var up := (-xf.basis.z if shelf else xf.basis.y).normalized()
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
			# the sides of its body: the core points WorldDecor tests before placing it
			var r := WorldDecor.body_radius(mb, xf)
			if why == "" and WorldDecor.body_tested(mb, xf) and WorldDecor.body_hits(xf, mb) >= 2:
				why = "side in rock"
			if why == "" and not shelf:
				why = _around(rt, up, float(foot[0]) * s, maxf((rt - p).dot(up), 0.0), r, hgt)
			bodies.append([p, r, rigid, fam])
			n += 1
			st[0] += 1
			if why == "":
				continue
			st[{"floating": 1, "buried": 2, "inside rock": 3, "side in rock": 4, "only tips": 6, "base shows": 7}[why]] += 1
			bad += 1
			if verbose:
				var rb := Seabed.rock_below(p.x, p.z, p.y + 3.0, p.y - 3.0)
				print("    %s %s at %s up %s scale %.2f: ground %.2f, rock %s" % [
					why, fam, p, up, s, Seabed.ground_y(p.x, p.z) - p.y,
					"none" if rb.is_empty() else "%.2f" % ((rb["position"] as Vector3).y - p.y)])
	# plants standing inside each other (a 4 m grid: crowds() never reaches further)
	var grid := {}
	for i in bodies.size():
		var a: Array = bodies[i]
		var c := Vector2i(floori((a[0] as Vector3).x / 4.0), floori((a[0] as Vector3).z / 4.0))
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				for j: int in grid.get(c + Vector2i(dx, dz), []):
					var b: Array = bodies[j]
					if WorldDecor.crowds(a[0], a[1], a[2], b[0], b[1], b[2]):
						var k := "%s + %s" % ([a[3], b[3]] if String(a[3]) < String(b[3]) else [b[3], a[3]])
						overlaps[k] = int(overlaps.get(k, 0)) + 1
						(per_fam[a[3]] as Array)[5] += 1
						bad += 1
		if not grid.has(c):
			grid[c] = []
		(grid[c] as Array).append(i)
	if map_on:
		map_plants.append_array(bodies)
	return [n, bad, rocks]


## What the surface does around a plant rooted at rt: "only tips" when it stands
## higher than 45% of the plant's height on most sides of its body (radius r),
## "base shows" when under the edge of its foot it lies deeper than the plant
## is sunk (plus 3 cm), so its underside hangs in the open; "" when all is well.
func _around(rt: Vector3, up: Vector3, foot_r: float, sink: float, r: float, hgt: float) -> String:
	var t1 := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var t2 := up.cross(t1)
	var covered := 0
	for k in 8:
		var dir := t1 * cos(k * TAU / 8.0) + t2 * sin(k * TAU / 8.0)
		var q := rt + dir * minf(r * 0.6, 0.6)
		if Seabed.solid(q + up * hgt * 0.45):
			covered += 1
		q = rt + dir * foot_r * 0.8
		var lift := maxf(0.1, hgt * 0.4)
		if not Seabed.solid(q + up * lift) and Seabed.first_hit(q + up * lift, q - up * (sink + 0.03)) < 0.0:
			return "base shows"
	return "only tips" if covered >= 5 else ""


## The --map top view of the chunks within radius of (cx, cz).
func _draw_map(path: String, cx: int, cz: int, radius: int) -> void:
	const MPP := 0.5
	var org := Vector2((cx - radius) * Terrain.CHUNK, (cz - radius) * Terrain.CHUNK)
	var n := int((radius * 2 + 1) * Terrain.CHUNK / MPP)
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for py in n:
		for px in n:
			var h := Terrain.height_at(org.x + (px + 0.5) * MPP, org.y + (py + 0.5) * MPP)
			if h > 0.0:   # dry land
				img.set_pixel(px, py, Color(0.42, 0.38, 0.33))
			else:         # the seabed, pale in the shallows, dark in the deep
				img.set_pixel(px, py, Color(0.86, 0.88, 0.8).lerp(Color(0.1, 0.17, 0.32), clampf(-h / 60.0, 0.0, 1.0)))
	# the landmarks' footprints (their bounding boxes)
	for e: Dictionary in Formations.by((org + Vector2.ONE * n * MPP * 0.5)):
		var xf: Transform3D = e["xf"]
		var box: AABB = Seabed.info(e["id"]).get("aabb", AABB())
		var inv := xf.affine_inverse()
		var r := box.size.length() * 0.5 * xf.basis.x.length()
		var c := (xf * box.get_center())
		for py in range(floori((c.z - r - org.y) / MPP), ceili((c.z + r - org.y) / MPP)):
			for px in range(floori((c.x - r - org.x) / MPP), ceili((c.x + r - org.x) / MPP)):
				if px < 0 or py < 0 or px >= n or py >= n:
					continue
				var q := inv * Vector3(org.x + (px + 0.5) * MPP, c.y, org.y + (py + 0.5) * MPP)
				if q.x > box.position.x and q.x < box.end.x and q.z > box.position.z and q.z < box.end.z:
					img.set_pixel(px, py, Color(0.2, 0.19, 0.2))
	for rk: Array in map_rocks:
		_map_disc(img, org, MPP, rk[0], rk[1], Color(0.3, 0.28, 0.29))
	for b: Array in map_plants:
		_map_disc(img, org, MPP, b[0], maxf(b[1], MPP * 0.75), _map_color(b[3]))
	img.save_png(path)
	print("map: %s (%d px, %.1f m a pixel, %d plants, %d rocks)" % [path, n, MPP, map_plants.size(), map_rocks.size()])


func _map_disc(img: Image, org: Vector2, mpp: float, p: Vector3, r: float, col: Color) -> void:
	var cx := (p.x - org.x) / mpp
	var cy := (p.z - org.y) / mpp
	var rp := r / mpp
	for py in range(floori(cy - rp), ceili(cy + rp) + 1):
		for px in range(floori(cx - rp), ceili(cx + rp) + 1):
			if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height() and Vector2(px + 0.5 - cx, py + 0.5 - cy).length() <= maxf(rp, 0.75):
				img.set_pixel(px, py, col)


func _map_color(fam: String) -> Color:
	for group: Array in [
		[["padina", "codium", "caulerpa", "sargassum", "rock_algae_turf", "ulva"], Color(0.3, 0.82, 0.2)],
		[["eisenia"], Color(0.38, 0.42, 0.08)],
		[["porites", "pocillopora", "damicornis", "pavona_plate", "reef_mound", "tubastraea", "branching"], Color(1.0, 0.55, 0.12)],
		[["sponge", "encrusting_sponge"], Color(0.62, 0.3, 0.85)],
		[["sea_fan", "black_coral"], Color(0.92, 0.1, 0.16)],
		[["anemone"], Color(1.0, 0.5, 0.82)],
		[["pencil_urchin", "urchin_cluster"], Color(0.04, 0.04, 0.05)],
		[["barnacle", "coralline_crust", "spondylus"], Color(0.97, 0.95, 0.93)],
	]:
		for f: String in group[0]:
			if fam.begins_with(f):
				return group[1]
	return Color(0.2, 0.9, 0.95)


func _family(mesh: Mesh) -> String:
	if mesh == null:
		return "?"
	for fam: String in WorldDecor.FOOT:
		if mesh.resource_name.begins_with(fam):
			return fam
	return mesh.resource_name if mesh.resource_name != "" else "procedural"
