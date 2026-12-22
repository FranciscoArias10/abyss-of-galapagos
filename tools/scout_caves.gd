extends SceneTree
## Looks for places where a cave of make_caves.py fits under the seabed:
##   godot --headless --path . -s tools/scout_caves.gd -- cave_id [--turns=16] [--top=2]
## For every island it prints the best spots: the ground round the openings (and over the
## cracks) is level enough, and every gallery has rock over it. Copy the ones that suit
## into Caves.SITES: [design, x, z, turn].
##   cover: metres of rock over the thinnest roof; tilt: how uneven the ground is.
##   godot --headless --path . -s tools/scout_caves.gd -- --check
## measures the places of Caves.SITES instead, and tells which reach into one another.

const STEP := 16.0           # between the spots tried
const COVER := 2.8
const CELL := 4.0

var _h := PackedFloat32Array()
var _w := 0
var _exact := false


func _init() -> void:
	var id := ""
	var turns := 16
	var top := 2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--turns="):
			turns = int(a.get_slice("=", 1))
		elif a.begins_with("--top="):
			top = int(a.get_slice("=", 1))
		elif not a.begins_with("--"):
			id = a
	Terrain._init_noise()
	_w = Terrain._w
	_h.resize(Terrain._w * Terrain._h)
	_h.fill(INF)
	if OS.get_cmdline_user_args().has("--check"):
		_check()
		quit()
		return
	var d := Caves.info(id)
	if d.is_empty():
		quit(1)
		return
	var got := _shape(d)
	var roofs: PackedVector3Array = got[0]
	var rims: Array[Vector3] = got[1]
	var first: int = got[2]
	var found := {}
	var x := Terrain._x0 + 40.0
	while x < Terrain._x0 + Terrain._w * Terrain._cell - 40.0:
		var z := Terrain._z0 + 40.0
		while z < Terrain._z0 + Terrain._h * Terrain._cell - 40.0:
			var y := _at(x, z)
			if y < -9.0 and y > -27.0 and Vector2(x, z).length() > 330.0 and Terrain.vent_factor(x, z) < 0.002 and Vector2(x, z).distance_to(Terrain.TRENCH) > 420.0:
				var best := {}
				for t in turns:
					var e := _try(x, z, t * TAU / turns, rims, first, roofs)
					if not e.is_empty() and (best.is_empty() or e["score"] > best["score"]):
						best = e
				if not best.is_empty():
					var isl := Terrain.island_name(x, z)
					if not found.has(isl):
						found[isl] = []
					found[isl].append(best)
			z += STEP
		x += STEP
	for isl: String in found:
		var list: Array = found[isl]
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
		var shown: Array[Vector2] = []
		for e: Dictionary in list:
			var p := Vector2(e["x"], e["z"])
			if shown.any(func(q: Vector2) -> bool: return q.distance_to(p) < 220.0):
				continue
			shown.append(p)
			print("[Scout] %-14s %-14s x %7.0f z %7.0f turn %4.0f  rim %6.1f  cover %5.1f  tilt %4.1f  shore %4.0f  (%d spots)" % [
					id, isl, p.x, p.y, e["turn"], e["y"], e["cover"], e["tilt"], Terrain.coast_distance(p.x, p.y), list.size()])
			if shown.size() >= top:
				break
	quit()


## What the ground has to do with: the roofs of the galleries away from the openings, the
## points round the openings (and, after the first `n`, over the cracks) with the height
## the seabed should have there. [roofs, points, n]
func _shape(d: Dictionary) -> Array:
	# the roofs of the galleries, away from the openings
	var roofs := PackedVector3Array()
	var last := -INF
	for w: Array in d["way"]:
		if w[6] > last + 5.0 or w[6] < last or w[5] < 0:
			last = w[6]
			var away := INF
			for o: Array in d["openings"]:
				away = minf(away, Vector2(float(w[0]) - float(o[0]), float(w[2]) - float(o[1])).length() - float(o[2]))
			if away > 7.0:
				for side in [-0.8, 0.8] if w[5] >= 0 else [-0.8, 0.0, 0.8]:
					roofs.append(Vector3(float(w[0]) + side * float(w[3]), float(w[1]) + 0.62 * float(w[4]), float(w[2]) + side * float(w[3])))
	var rims: Array[Vector3] = []        # x, height the seabed should have, z
	var first := 0
	for o: Array in d["openings"]:
		for i in 8:
			var a := i * TAU / 8.0
			rims.append(Vector3(float(o[0]) + cos(a) * (float(o[2]) + 5.0), 0.0, float(o[1]) + sin(a) * (float(o[2]) + 5.0)))
	first = rims.size()
	for o: Array in d["sky"]:
		rims.append(Vector3(o[0], o[3], o[1]))
	return [roofs, rims, first]


func _check() -> void:
	_exact = true
	var sites := Caves.sites()
	for i in sites.size():
		var s: Dictionary = sites[i]
		var got := _shape(Caves.info(s["id"]))
		var spec: Array = Caves.SITES[i]
		var e := _try(spec[1], spec[2], deg_to_rad(spec[3]), got[1], got[2], got[0])
		var into: Array[String] = []
		for o in sites:
			if o != s:
				for w: Array in Caves.info(o["id"])["way"]:
					var q: Vector3 = (s["inv"] as Transform3D) * ((o["xf"] as Transform3D) * Vector3(w[0], w[1], w[2]))
					if (s["box"] as AABB).grow(4.0).has_point(q):
						into.append(o["name"])
						break
		print("[Scout] %-26s rim %6.1f  %s%s" % [s["name"], (s["xf"] as Transform3D).origin.y,
				"cover %5.1f  tilt %4.1f%s" % [e["cover"], e["tilt"], "" if e["cover"] > COVER and e["tilt"] < 3.2 else "   DOES NOT FIT"],
				"" if into.is_empty() else "   OVERLAPS " + ", ".join(into)])


func _at(x: float, z: float) -> float:
	if _exact:
		return Terrain.raw_height(x, z)
	var i := int((x - Terrain._x0) / CELL)
	var k := int((z - Terrain._z0) / CELL)
	if i < 0 or k < 0 or i >= _w or k * _w + i >= _h.size():
		return -200.0
	var h := _h[k * _w + i]
	if h == INF:
		h = Terrain.raw_height(Terrain._x0 + (i + 0.5) * CELL, Terrain._z0 + (k + 0.5) * CELL)
		_h[k * _w + i] = h
	return h


func _try(x: float, z: float, turn: float, rims: Array[Vector3], first: int, roofs: PackedVector3Array) -> Dictionary:
	var c := cos(turn)
	var s := sin(turn)
	var y := 0.0
	for i in first:
		y += _at(x + rims[i].x * c + rims[i].z * s, z - rims[i].x * s + rims[i].z * c)
	y /= first
	if not _exact and (y > -10.0 or y < -26.0):
		return {}
	var tilt := 0.0
	for i in rims.size():
		tilt = maxf(tilt, absf(_at(x + rims[i].x * c + rims[i].z * s, z - rims[i].x * s + rims[i].z * c) - y - rims[i].y))
		if tilt > (1.9 if i < first else 2.2) and not _exact:
			return {}
	var cover := INF
	for r in roofs:
		cover = minf(cover, _at(x + r.x * c + r.z * s, z - r.x * s + r.z * c) - y - r.y)
		if cover < COVER and not _exact:
			return {}
	return {"x": x, "z": z, "turn": rad_to_deg(turn), "y": y, "cover": cover, "tilt": tilt, "score": minf(cover, 6.0) - tilt * 2.0}
