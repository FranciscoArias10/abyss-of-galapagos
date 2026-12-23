class_name CaveLife
extends RefCounted
## What there is in a submarine cave besides rock: what grows on its walls and roof, the
## soldierfish of its halls, the whitetip sharks asleep in its deepest rooms, minerals
## (the best of them behind the squeezes) and the line other divers left up to the first
## hall. Caves calls fill() when the rock of a cave is in; everything hangs from the
## cave's own node, in its own space, and goes with it.
##
## Life thins out as in the real ones: coralline crusts, fans and algae at the pit, where
## the sun gets; sun corals and sponges close together in the twilight; almost bare rock
## where it never does.

const CELL := 16.0            # one MultiMesh of each kind per cell of this size (m)
const SLICE_USEC := 1500
const PALE := 0.02            # daylight under which nothing but the hardiest grows

static var _t0 := 0


static func fill(s: Dictionary, root: Node3D) -> void:
	root.set_meta("filling", true)
	var tree := Engine.get_main_loop() as SceneTree
	var d := Caves.info(s["id"])
	# the collision of the last section has to be in the physics space
	for _i in 3:
		await tree.physics_frame
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	_t0 = Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s["name"])
	var job := {"root": root, "xf": s["xf"], "space": root.get_world_3d().direct_space_state, "cells": {}, "rng": rng,
			"depth": -(s["xf"] as Transform3D).origin.y}
	_line(job, d)
	if not await _growth(job, d) or not await _shoals(job, d) or not await _sharks(job, d):
		return
	if not s.has("stocked"):
		s["stocked"] = true
		await _minerals(job, d)
	if is_instance_valid(root):
		root.remove_meta("filling")


## True while what lives in the cave is still being put in (tools/check_caves.gd).
static func busy(root: Node3D) -> bool:
	return root.has_meta("filling")


## Waits for the next frame once this one's share is spent; false when the cave went away.
static func _slice(job: Dictionary) -> bool:
	if Time.get_ticks_usec() - _t0 < SLICE_USEC:
		return true
	await (Engine.get_main_loop() as SceneTree).process_frame
	_t0 = Time.get_ticks_usec()
	if not is_instance_valid(job["root"]) or not (job["root"] as Node3D).is_inside_tree():
		return false
	return true


## Where the straight way between two points of the cave meets its rock, 0 .. 1; -1 when
## it is free.
static func _hit(job: Dictionary, a: Vector3, b: Vector3) -> float:
	var xf: Transform3D = job["xf"]
	var got := (job["space"] as PhysicsDirectSpaceState3D).intersect_ray(PhysicsRayQueryParameters3D.create(xf * a, xf * b, 1))
	return -1.0 if got.is_empty() else (got["position"] as Vector3).distance_to(xf * a) / maxf(a.distance_to(b), 0.001)


## The way (points in the cave's space) with a bend round each column or block that
## stands between two of them; [] when one of them has no way round.
static func _bent(job: Dictionary, way: Array) -> Array:
	var got: Array = [way[0]]
	for k in range(1, way.size()):
		var a: Vector3 = got[-1]
		var b: Vector3 = way[k]
		if _narrow(job, a, b):
			var ahead := (b - a).normalized()
			var side := ahead.cross(Vector3.UP if absf(ahead.y) < 0.9 else Vector3.RIGHT).normalized()
			var found := false
			for off: float in [1.2, -1.2, 2.0, -2.0, 3.0, -3.0, 4.0, -4.0]:
				for along: float in [0.5, 0.3, 0.7]:
					var q := a.lerp(b, along) + side * off
					if not _narrow(job, a, q) and not _narrow(job, q, b):
						got.append(q)
						found = true
						break
				if found:
					break
			if not found:
				return []
		got.append(b)
	return got


## True when a shark could not swim straight from a to b.
static func _narrow(job: Dictionary, a: Vector3, b: Vector3) -> bool:
	var ahead := (b - a).normalized()
	var side := ahead.cross(Vector3.UP if absf(ahead.y) < 0.9 else Vector3.RIGHT).normalized() * 0.4
	var up := side.cross(ahead).normalized() * 0.3
	for o: Vector3 in [Vector3.ZERO, side, -side, up, -up]:
		if _hit(job, a + o, b + o) >= 0.0:
			return true
	return false


# ---------------------------------------------------------------- the walls

static func _growth(job: Dictionary, d: Dictionary) -> bool:
	var rng: RandomNumberGenerator = job["rng"]
	var m := WorldDecor._chunk_meshes()
	for w: Array in d["spots"]:
		if not await _slice(job):
			return false
		_grow(job, rng, Vector3(w[0], w[1], w[2]), Vector3(w[3], w[4], w[5]).normalized(), w[6], w[7], w[8], w[9])
	var mats: Dictionary = m["mats"]
	for c: Vector2i in job["cells"]:
		_larder(job, job["cells"][c])
		if not await WorldDecor._embody(job["root"], job["cells"][c], m, _slice.bind(job)):
			return false
		for bkey: String in job["cells"][c]:
			if not await _slice(job):
				return false
			var mesh_id := bkey.get_slice("|", 0)
			WorldDecor._emit_multimesh(job["root"], m.get(mesh_id), mats.get(bkey.get_slice("|", 1)), job["cells"][c][bkey], WorldDecor.reach_of(bkey), false)
	job["cells"] = {}
	return true


## The slipper lobster of a cell of the cave can be caught and eaten: one in each at most.
static func _larder(job: Dictionary, cell: Dictionary) -> void:
	for xf: Transform3D in cell.get("slipper_lobster|food", []).slice(0, 1):
		SeaFood.plant(job["root"], {"kind": "slipper_lobster", "size": xf.basis.x.length(), "at": xf.orthonormalized()})
	cell.erase("slipper_lobster|food")


## One place of the rock: p, its normal, the daylight there, the metres to the exit, how
## sandy it is and how open.
static func _grow(job: Dictionary, rng: RandomNumberGenerator, p: Vector3, nrm: Vector3, day: float, out: float, sand: float, open: float) -> void:
	var roll := rng.randf()
	var v := rng.randi() % 2
	var yaw := rng.randf() * TAU
	var depth: float = job["depth"] - p.y
	if open < 0.3:
		return
	if day > 0.33:
		# the pit: everything that lives on the lava outside, close together on its lip
		if sand > 0.45:
			if roll < 0.05:
				_fix(job, WorldDecor._bottom_animal(rng, 0.7), "sea_star", p, nrm, rng.randf_range(1.0, 1.5), yaw)
			return
		if nrm.y > 0.55:
			if roll < 0.22:
				var s := rng.randf_range(0.6, 1.0)
				_fix(job, "rock_algae_turf_%d|%s" % [v, "algae_turf_green" if v == 0 else "algae_turf_olive"], "rock_algae_turf", p, nrm, s, yaw)
			elif roll < 0.36:
				_fix(job, "padina_%d|padina" % v, "padina", p, nrm, rng.randf_range(0.9, 1.5), yaw)
			elif roll < 0.46:
				_fix(job, "codium_%d|codium" % v, "codium", p, nrm, rng.randf_range(0.8, 1.3), yaw)
			elif roll < 0.60:
				_fix(job, WorldDecor._coralline(rng, v), "coralline_crust", p, nrm, rng.randf_range(0.7, 1.2), yaw)
			elif roll < 0.70:
				_fix(job, "pencil_urchin_%d|urchin_pencil" % v, "pencil_urchin", p, nrm, rng.randf_range(0.85, 1.25), yaw)
			elif roll < 0.80:
				var bc := WorldDecor._branching_coral(rng, v)
				_fix(job, bc[0], bc[1], p, nrm, bc[2], yaw)
			elif roll < 0.88:
				_fix(job, WorldDecor._sea_fan(rng, v), "sea_fan", p, nrm, rng.randf_range(0.8, 1.5), WorldDecor._fan_yaw(p, nrm, yaw))
		elif roll < 0.18:
			_fix(job, WorldDecor._sea_fan(rng, v), "sea_fan", p, nrm, rng.randf_range(0.8, 1.5), WorldDecor._fan_yaw(p, nrm, rng.randf() * TAU), WorldDecor.FAN_LEAN)
		elif roll < 0.42:
			_corals(job, rng, p, nrm, depth)
		elif roll < 0.60:
			_fix(job, WorldDecor._sponge_crust(rng, v), "encrusting_sponge", p, nrm, rng.randf_range(0.8, 1.3), yaw)
		elif roll < 0.70:
			_fix(job, WorldDecor._coralline(rng, v), "coralline_crust", p, nrm, rng.randf_range(0.8, 1.3), yaw)
		elif roll < 0.77:
			_fix(job, "spondylus_%d|spondylus" % v, "spondylus", p, nrm, rng.randf_range(0.8, 1.3), yaw)
		elif roll < 0.83 and nrm.y > -0.3 and depth > 14.0:
			_fix(job, WorldDecor._black_coral(rng, v), "black_coral", p, nrm, rng.randf_range(0.5, 0.9), yaw)
		return
	# farther in: thick in the twilight, then thinner and thinner
	var dusk := smoothstep(PALE * 0.4, 0.06, day)
	var share := lerpf(0.10 + 0.30 * exp(-maxf(out - 25.0, 0.0) / 45.0), 0.88, dusk)
	if rng.randf() > share:
		return
	if nrm.y > 0.55:
		if sand > 0.45:
			if roll < 0.045:
				_fix(job, WorldDecor._bottom_animal(rng, 0.35), "sea_star", p, nrm, rng.randf_range(0.9, 1.4), yaw)
		elif roll < 0.16:
			_fix(job, "pencil_urchin_%d|urchin_pencil" % v, "pencil_urchin", p, nrm, rng.randf_range(0.8, 1.2), yaw)
		elif roll < 0.24:
			_fix(job, "urchin_cluster_%d|urchin_black" % v, "urchin_cluster", p, nrm, rng.randf_range(0.5, 0.8), yaw)
		elif roll < 0.32:
			_fix(job, "slipper_lobster|food", "slipper_lobster", p, nrm, rng.randf_range(0.85, 1.2), yaw)
		elif roll < 0.32 + 0.25 * dusk:
			_fix(job, WorldDecor._sponge_crust(rng, v), "encrusting_sponge", p, nrm, rng.randf_range(0.7, 1.1), yaw)
	elif roll < 0.42:
		_corals(job, rng, p, nrm, depth)
	elif roll < 0.72:
		_fix(job, WorldDecor._sponge_crust(rng, v), "encrusting_sponge", p, nrm, rng.randf_range(0.7, 1.35), yaw)
	elif roll < 0.82:
		_fix(job, "spondylus_%d|spondylus" % v, "spondylus", p, nrm, rng.randf_range(0.8, 1.3), yaw)
	elif roll < 0.88:
		_fix(job, "slipper_lobster|food", "slipper_lobster", p, nrm, rng.randf_range(0.85, 1.25), yaw)
	elif dusk > 0.7:
		if roll < 0.94:
			_fix(job, WorldDecor._sea_fan(rng, v), "sea_fan", p, nrm, rng.randf_range(0.7, 1.2), WorldDecor._fan_yaw(p, nrm, yaw), 1.0)
		else:
			_fix(job, "sponge_%d|%s" % [v, "sponge_ochre" if v == 0 else "sponge_plum"], "sponge", p, nrm, rng.randf_range(0.35, 0.6), yaw)


## Sun corals grow in patches: one colony at p and others close round it.
static func _corals(job: Dictionary, rng: RandomNumberGenerator, p: Vector3, nrm: Vector3, depth: float) -> void:
	var t1 := nrm.cross(Vector3.RIGHT if absf(nrm.x) < 0.9 else Vector3.FORWARD).normalized()
	var t2 := nrm.cross(t1)
	for k in rng.randi_range(2, 5):
		var q := p
		if k > 0:
			var a := rng.randf() * TAU
			q += (t1 * cos(a) + t2 * sin(a)) * rng.randf_range(0.26, 0.40) * sqrt(k)
			var t := _hit(job, q + nrm * 0.3, q - nrm * 0.3)
			if t < 0.0:
				continue
			q += nrm * (0.3 - 0.6 * t)
		_fix(job, WorldDecor._tubastraea(rng, rng.randi() % 2, depth), "tubastraea", q, nrm, rng.randf_range(0.8, 1.5), rng.randf() * TAU)


## Fixes something on the rock at p when it holds all round its foot and has water over
## it: sunk until its rim touches, as WorldDecor._plant does outside.
static func _fix(job: Dictionary, bkey: String, fam: String, p: Vector3, nrm: Vector3, s: float, yaw: float, align := -1.0) -> bool:
	var f: Array = WorldDecor.FOOT[fam]
	var a: float = maxf(f[2], (1.0 - nrm.y) * 0.8) if align < 0.0 else align
	var up := nrm if a >= 0.999 else Vector3.UP.lerp(nrm, a).normalized()
	var t1 := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var t2 := up.cross(t1)
	var r: float = WorldDecor._rim(bkey, fam) * s
	var crust := fam == "encrusting_sponge" or fam == "coralline_crust"
	var gap := 0.0
	var lift := r * 0.5 + 0.08
	var n := 4 if r < 0.3 else 6
	for k in n:
		var ang := yaw + (k + 0.5) * TAU / n
		var q := p + (t1 * cos(ang) + t2 * sin(ang)) * r * 0.85
		var t := _hit(job, q + up * lift, q - up * (r * 0.6 + 0.1))
		var drop := t * (lift + r * 0.6 + 0.1) - lift
		if t < 0.0 or drop < -r * 0.4 - 0.02 or (crust and drop > 0.10 + r * 0.12):
			return false
		gap = maxf(gap, drop)
	var hgt: float = float(f[3]) * s
	if gap > minf(maxf(0.1, r * 0.4), hgt * 0.45) and not crust:
		return false
	if _hit(job, p + up * 0.06, p + up * maxf(hgt, 0.15)) >= 0.0:
		return false
	if fam == "slipper_lobster":
		gap *= 0.25              # its legs reach down into the dips
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var cells: Dictionary = job["cells"]
	if not cells.has(c):
		cells[c] = {}
	if not cells[c].has(bkey):
		cells[c][bkey] = []
	cells[c][bkey].append(Transform3D(Seabed.basis_up(up, yaw, s), p - up * (float(f[1]) * s + (minf(gap, 0.03) if crust else gap))))
	return true


# ---------------------------------------------------------------- who hides here

## Soldierfish hanging in the wider places, more of them where a little daylight gets.
static func _shoals(job: Dictionary, d: Dictionary) -> bool:
	var rng: RandomNumberGenerator = job["rng"]
	var at: PackedVector3Array = d["way_at"]
	var room: PackedFloat32Array = d["way_room"]
	var out: PackedFloat32Array = d["way_out"]
	var left := clampi(int(at.size() / 28.0), 4, 12)
	var used: Array[Vector3] = []
	for _i in 90:
		if left <= 0:
			break
		if not await _slice(job):
			return false
		var i := rng.randi() % at.size()
		if room[i] < 2.2 or out[i] < 9.0 or rng.randf() > 0.35 + 0.65 * exp(-out[i] / 60.0):
			continue
		var r := rng.randf_range(0.5, clampf(room[i] - 1.3, 0.6, 1.7))
		var c := at[i] + Vector3(rng.randf_range(-1, 1), 0.0, rng.randf_range(-1, 1)) * maxf(room[i] - r - 1.2, 0.0) * 0.7 + Vector3.UP * rng.randf_range(-0.3, 0.8)
		if used.any(func(q: Vector3) -> bool: return q.distance_to(c) < 5.0) or not _round_free(job, c, r):
			continue
		used.append(c)
		var shoal := [[], []]
		WorldDecor._ring_of_fish(shoal, rng, c, r, rng.randi_range(5, 12), 0.22)
		WorldDecor._emit_residents({"chunk": job["root"]}, "soldierfish", shoal)
		left -= 1
	return true


static func _round_free(job: Dictionary, c: Vector3, r: float) -> bool:
	for k in 8:
		var a := k * TAU / 8.0
		if _hit(job, c, c + Vector3(cos(a), 0.0, sin(a)) * (r * 1.35 + 0.35)) >= 0.0:
			return false
	return _hit(job, c, c + Vector3.DOWN * 0.8) < 0.0


## Whitetips lying on the sand of the rooms, side by side now and then. The way out they
## take when they wake up ends in the first hall wide enough to go round in, or over the
## opening of the cave.
static func _sharks(job: Dictionary, d: Dictionary) -> bool:
	var rng: RandomNumberGenerator = job["rng"]
	var xf: Transform3D = job["xf"]
	var beds_of := {}           # room -> how many lie there
	var beds: Array[Vector3] = []
	var spots: Array = d["spots"]
	var left := rng.randi_range(2, 4)
	for _i in 260:
		if left <= 0:
			break
		if not await _slice(job):
			return false
		var w: Array = spots[rng.randi() % spots.size()]
		if w[4] < 0.95 or w[8] < 0.5 or w[9] < 0.6 or w[6] > 0.2 or w[7] < 28.0:
			continue
		var p := Vector3(w[0], w[1], w[2])
		var i := Caves.nearest(d, p)
		if (d["way_room"] as PackedFloat32Array)[i] < 3.4 or beds.any(func(b: Vector3) -> bool: return b.distance_to(p) < 0.95):
			continue
		var near := beds.filter(func(b: Vector3) -> bool: return b.distance_to(p) < 12.0).size()
		if near >= 2 or (near == 0 and beds_of.size() >= 2):
			continue
		var up := Vector3(w[3], w[4], w[5]).normalized()
		var bed := Transform3D(Seabed.basis_up(up, rng.randf() * TAU, rng.randf_range(0.85, 1.12)), p + up * 0.10)
		var free := true
		for z: float in [-1.0, -0.5, 0.5, 1.0]:
			var q := bed * Vector3(0.0, 0.6, z)
			var t := _hit(job, q, q - bed.basis.y.normalized() * 1.0)
			if t < 0.45 or t > 0.85 or _hit(job, bed * Vector3(0.0, 0.5, 0.0), q) >= 0.0:
				free = false
				break
		if not free:
			continue
		var path := Caves.route(d, p, 6.2, 18.0)
		var bent := _bent(job, path["way"])
		if bent.is_empty():
			continue
		var hub: Vector4 = path["hub"]
		var way: Array = bent.map(func(q: Vector3) -> Vector3: return xf * q)
		way.reverse()
		var c := xf * Vector3(hub.x, hub.y, hub.z)
		var shark := CaveShark.new()
		shark.top_level = true
		shark.setup(Fauna.mesh("whitetip"), xf * bed, way, rng.randi(), rng.randf() < 0.25, Vector4(c.x, c.y, c.z, hub.w))
		if shark.scrape(job["space"]) != Vector3.INF:
			shark.free()
			continue
		(job["root"] as Node3D).add_child(shark)
		beds.append(p)
		beds_of[i] = true
		left -= 1
	return true


# ---------------------------------------------------------------- what one comes in for

## A few outcrops along the galleries and more in the rooms farthest from the exit.
static func _minerals(job: Dictionary, d: Dictionary) -> void:
	var rng: RandomNumberGenerator = job["rng"]
	var xf: Transform3D = job["xf"]
	var out: PackedFloat32Array = d["way_out"]
	var far := 0.0
	for o in out:
		far = maxf(far, o)
	var spots: Array = d["spots"]
	var taken: Array[Vector3] = []
	var left := 9 + int(far / 14.0)
	for _i in 900:
		if left <= 0 or not await _slice(job):
			return
		var w: Array = spots[rng.randi() % spots.size()]
		var deep: float = w[7] / far
		if w[4] < 0.8 or w[9] < 0.45 or w[7] < 22.0 or rng.randf() > 0.12 + 0.88 * deep * deep:
			continue
		var p := Vector3(w[0], w[1], w[2])
		if taken.any(func(q: Vector3) -> bool: return q.distance_to(p) < 2.4):
			continue
		var up := Vector3(w[3], w[4], w[5]).normalized()
		if _hit(job, p + up * 0.1, p + up * 1.3) >= 0.0:
			continue
		taken.append(p)
		left -= 1
		var roll := rng.randf() - 0.25 * deep
		var kind := "titanium" if roll < 0.30 else ("copper" if roll < 0.62 else "quartz")
		if Game.instance:
			Game.instance.place_ore(kind, xf * Transform3D(Seabed.basis_up(up, rng.randf() * TAU, 1.0), p - up * 0.03), 1 + int(deep > 0.45) + int(deep > 0.8))


# ---------------------------------------------------------------- the line

## The guide line cave divers lay: from a stone at the pit along the first gallery up to
## the first hall, tied to the rock every few metres, with arrows that point to the exit.
static func _line(job: Dictionary, d: Dictionary) -> void:
	var at: PackedVector3Array = d["way_at"]
	var room: PackedFloat32Array = d["way_room"]
	var out: PackedFloat32Array = d["way_out"]
	var hall := -1
	for i in at.size():
		if int(d["way"][i][5]) < 0 and out[i] > 25.0 and (hall < 0 or out[i] < out[hall]):
			hall = i
	if hall < 0:
		return
	var way: Array = Caves.route(d, at[hall], 0.0, 0.0)["way"]
	way.reverse()               # from the pit inwards
	var ties: Array[Vector3] = []
	var norms: Array[Vector3] = []
	var last := Vector3.INF
	for k in range(1, way.size()):
		var p: Vector3 = way[k]
		if last.is_finite() and p.distance_to(last) < 4.4:
			continue
		var ahead: Vector3 = (p - (way[k - 1] as Vector3))
		ahead.y = 0.0
		if ahead.length() < 0.1:
			continue
		# to the wall on the left, a little under the middle of the gallery
		var left := Vector3.UP.cross(ahead.normalized())
		var from := p + Vector3.DOWN * 0.35
		var xf: Transform3D = job["xf"]
		var got := (job["space"] as PhysicsDirectSpaceState3D).intersect_ray(PhysicsRayQueryParameters3D.create(xf * from, xf * (from + left * (room[Caves.nearest(d, p)] + 3.0)), 1))
		if got.is_empty():
			continue
		var n: Vector3 = xf.basis.inverse() * (got["normal"] as Vector3)
		var q: Vector3 = xf.affine_inverse() * (got["position"] as Vector3) + n * 0.05
		# straight from the last tie to this one, off the bulges of the wall
		if not ties.is_empty():
			var bulge := _hit(job, ties[-1] + norms[-1] * 0.04, q + n * 0.04)
			if bulge >= 0.0:
				var mid := ties[-1].lerp(q, 0.5)
				var t := _hit(job, mid - left * 1.4, mid + left * 0.6)
				if t >= 0.0:
					ties.append(mid - left * (1.4 - 2.0 * t) - left * 0.06)
					norms.append(-left)
		ties.append(q)
		norms.append(n)
		last = p
	if ties.size() < 3:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(1, ties.size()):
		var a := ties[k - 1]
		var b := ties[k]
		var prev := a
		for j in range(1, 7):
			var u := j / 6.0
			var q := a.lerp(b, u) + Vector3.DOWN * 0.035 * a.distance_to(b) * 4.0 * u * (1.0 - u) * 0.5
			_rod(st, prev, q, 0.006, Color(0.93, 0.93, 0.88))
			prev = q
		_rod(st, b - norms[k] * 0.09, b + norms[k] * 0.02, 0.011, Color(0.93, 0.93, 0.88))
		if k % 2 == 1:
			_arrow(st, a.lerp(b, 0.5) + Vector3.DOWN * 0.035 * a.distance_to(b) * 0.5, (a - b).normalized(), (norms[k - 1] + norms[k]).normalized())
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Line"
	mi.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/cave_line.gdshader")
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(job["root"] as Node3D).add_child(mi)


static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var z := (b - a).normalized()
	var x := z.cross(Vector3.UP if absf(z.y) < 0.9 else Vector3.RIGHT).normalized() * r
	var y := z.cross(x.normalized()) * r
	st.set_color(col)
	for k in 3:
		var u := k * TAU / 3.0
		var w := (k + 1) * TAU / 3.0
		var p := x * cos(u) + y * sin(u)
		var q := x * cos(w) + y * sin(w)
		for t: Vector3 in [a + p, b + p, b + q, a + p, b + q, a + q]:
			st.add_vertex(t)


## A line arrow: a plastic wedge clipped on the line, its tip towards `to`.
static func _arrow(st: SurfaceTool, c: Vector3, to: Vector3, face: Vector3) -> void:
	var side := to.cross(face).normalized()
	var n := side.cross(to).normalized() * 0.006
	var tip := c + to * 0.10
	var l := c - to * 0.07 + side * 0.085
	var r := c - to * 0.07 - side * 0.085
	st.set_color(Color(0.98, 0.62, 0.05))
	for t: Vector3 in [tip + n, l + n, r + n, tip - n, r - n, l - n,
			tip + n, tip - n, l - n, tip + n, l - n, l + n, r + n, r - n, tip - n, r + n, tip - n, tip + n, l + n, l - n, r - n, l + n, r - n, r + n]:
		st.add_vertex(t)
