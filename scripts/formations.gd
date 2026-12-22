class_name Formations
extends RefCounted
## The big volcanic formations of the whole archipelago, its sea caves above all.
## - The Bolívar channel's own are placed by hand (Seabed.landmarks).
## - Anywhere else at most one stands in each SITE-metre square of the map, looked
##   for the first time anyone asks about that square and always the same.
## - The caves of the islands' slopes (tools/blender/make_volcanic_rocks.py,
##   design_grotto) stand over a pit dug into the seabed: dug() lowers the ground
##   for Terrain.height_at, so sand is their floor and everything finds it there.
## - shade(): the dark under their vaults; shaders/cave.gdshaderinc does the same sum.

const SITE := 96.0
const EDGE := 25.0         # none stands nearer than this to the border of its square
const PIT_WIDE := 1.3      # the pit goes on this far under the walls...
const PIT_SLOPE := 2.2     # ...and climbs back to the seabed inside them

## How each lies: ANY way; MOUTH, its -x end looks down the slope; FACE, its +z
## side does; ALONG, its length follows the contour.
enum {ANY, MOUTH, FACE, ALONG}
## [id, how often, gentlest and steepest ground (degrees), least and greatest depth
## of its foot, how it lies]
const WILD := [
	["lava_grotto_0", 3.2, 4.0, 16.0, 9.5, 33.0, MOUTH],
	["lava_cavern_0", 3.0, 3.0, 11.0, 10.0, 33.0, MOUTH],
	["lava_jameo_0", 2.6, 2.0, 12.5, 9.0, 30.0, MOUTH],
	["lava_overhang_0", 1.6, 0.0, 14.0, 7.5, 40.0, MOUTH],
	["lava_reef_0", 1.4, 0.0, 9.0, 6.0, 26.0, ALONG],
	["lava_tube_0", 1.3, 0.0, 8.0, 9.5, 40.0, ALONG],
	["lava_wall_0", 1.2, 1.0, 11.0, 12.0, 48.0, FACE],
	["rock_arch_0", 1.0, 0.0, 9.0, 14.5, 45.0, FACE],
	["rock_cave_0", 0.9, 0.0, 7.0, 10.0, 36.0, ANY],
	["lava_fissure_0", 0.9, 0.0, 7.0, 13.0, 45.0, ANY],
	["pillow_mound_0", 1.2, 0.0, 14.0, 11.0, 60.0, ANY],
]

## The caves in their own space (metres; the mouth looks to -x, y = 0 is the
## seabed at it), alike with the designs of make_volcanic_rocks.py:
## "mouth": [x, z] of the threshold; "half": half its length and width.
## "pits": what is dug under the rooms, chains of [x, z, radius, height of the floor].
## "rooms": the vaults the daylight hardly reaches, [x, y, z, radius, how dark].
## "sky": the holes in the roof, [x, y, z, radius].
## "way": the middle of the way in, from open water to the innermost room.
const CAVES := {
	"lava_grotto_0": {
		"mouth": [-11.5, 0.0], "half": [13.0, 11.0],
		"pits": [
			[[-10.5, 0.0, 2.6, 0.0], [-4.0, -0.5, 3.9, -0.8], [2.5, -0.6, 5.2, -1.6], [6.0, 0.6, 3.7, -1.6]],
			[[2.5, -0.6, 3.4, -1.6], [3.2, -5.2, 2.1, -1.5]]],
		"rooms": [[-6.8, 1.5, -0.3, 3.7, 0.42], [-2.2, 1.5, -0.5, 4.4, 0.60], [2.9, 1.5, -0.3, 5.5, 0.86], [3.2, 0.9, -5.0, 2.7, 0.5]],
		"sky": [[5.1, 6.4, -2.1, 1.0]],
		"way": [[-20.0, 2.6, 0.0], [-11.0, 1.7, -0.1], [-4.0, 1.4, -0.5], [2.5, 1.2, -0.6]],
	},
	"lava_cavern_0": {
		"mouth": [-17.0, 3.0], "half": [19.5, 11.5],
		"pits": [
			[[-16.0, 3.0, 2.4, 0.0], [-8.5, 1.6, 4.6, -1.4], [-1.8, -1.4, 2.1, -2.2], [3.0, -1.6, 2.6, -2.6], [9.0, -0.6, 5.4, -3.2]],
			[[-8.5, 1.6, 2.6, -1.4], [-7.5, 7.0, 1.7, 0.2], [-7.0, 12.5, 2.0, 1.7]]],
		"rooms": [[-12.6, 1.3, 2.5, 3.1, 0.40], [-7.8, 1.3, 1.5, 4.9, 0.62], [0.8, 0.5, -1.5, 3.4, 0.90], [9.2, 0.7, -0.6, 5.7, 0.82]],
		"sky": [[10.7, 6.4, -2.1, 1.45]],
		"way": [[-26.0, 2.4, 3.6], [-16.5, 1.4, 3.0], [-8.5, 1.2, 1.6], [-1.8, 0.1, -1.4], [3.0, -0.4, -1.6], [8.6, -0.4, -0.6]],
	},
	"lava_jameo_0": {
		"mouth": [-11.0, -1.2], "half": [12.5, 12.0],
		"pits": [
			[[-10.5, -1.2, 2.5, 0.0], [-5.0, -0.6, 3.2, -0.8], [0.0, 0.0, 5.2, -1.5], [0.6, 0.4, 5.2, -1.5]],
			[[0.0, 0.0, 4.0, -1.5], [-2.6, -7.2, 2.3, -0.7], [-4.0, -12.0, 2.4, 0.7]]],
		"rooms": [[-7.0, 1.3, -0.9, 3.3, 0.5], [0.3, 1.2, 0.2, 5.7, 0.42], [-2.9, 1.5, -7.4, 3.0, 0.5]],
		"sky": [[0.9, 6.0, 0.7, 3.3]],
		"way": [[-19.0, 2.4, -1.6], [-10.0, 1.4, -1.1], [-5.0, 1.2, -0.6], [-0.4, 1.3, 2.4]],
	},
	"lava_overhang_0": {
		"mouth": [-6.0, 0.0], "half": [5.0, 12.0], "pits": [],
		"rooms": [[-2.6, 0.9, 7.2, 2.6, 0.45], [-2.6, 0.9, -0.4, 2.9, 0.5], [-2.6, 0.9, -7.6, 2.6, 0.45]],
		"sky": [], "way": [[-15.0, 2.6, 0.5], [-7.5, 1.6, 0.0]],
	},
	"rock_cave_0": {
		"mouth": [-9.5, 1.4], "half": [8.5, 6.0], "pits": [],
		"rooms": [[-3.8, 1.8, -0.4, 3.1, 0.55], [0.8, 1.8, -0.6, 3.0, 0.42], [5.0, 1.8, 0.0, 3.1, 0.55]],
		"sky": [[1.1, 6.0, -1.2, 1.05]], "way": [[-18.0, 2.8, 2.6], [-9.5, 1.9, 1.4], [-3.8, 1.8, -0.4], [0.8, 1.8, -0.6]],
	},
	"lava_tube_0": {
		"mouth": [-16.0, 1.2], "half": [16.0, 6.6], "pits": [],
		"rooms": [[-8.0, 2.7, -0.5, 3.3, 0.55], [-2.4, 2.7, -1.2, 3.2, 0.38], [3.4, 2.7, 0.1, 3.5, 0.62], [10.8, 2.6, 1.0, 3.2, 0.5]],
		"sky": [[-2.1, 6.0, -1.4, 1.55], [8.3, 6.0, 1.1, 1.05]], "way": [[-24.0, 3.2, 2.0], [-15.5, 2.7, 1.2], [-8.0, 2.4, -0.5], [-2.4, 2.4, -1.2], [3.4, 2.4, 0.1]],
	},
}

static var _sites := {}    # square -> [] or [its formation]
static var _pits := {}     # square -> the pit dug in it (dug), empty when none
static var _by := {}       # square -> the formations of it and of the eight around


static func square(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / SITE), floori(z / SITE))


## The formation of a square of the map, [] when nothing stands in it: a landmark
## like Seabed's ({id, xf, s, foot, top, kind}).
static func site(k: Vector2i) -> Array:
	var got: Variant = _sites.get(k)
	if got != null:
		return got
	# the ground is asked for on the way: nothing stands here meanwhile
	_sites[k] = []
	_pits[k] = PackedFloat32Array()
	var e := _find(k)
	if not e.is_empty():
		_sites[k] = [e]
		_pits[k] = _pit_of(e)
	return _sites[k]


## Finds the squares round p that nobody has asked about yet, one a call: so that
## they are never all looked for in the frame the diver comes near.
static func scout(p: Vector3) -> void:
	var c := square(p.x, p.z)
	for r in 4:
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) == r and not _sites.has(c + Vector2i(dx, dz)):
					site(c + Vector2i(dx, dz))
					return


static func _find(k: Vector2i) -> Dictionary:
	var o := Vector2(k) * SITE
	var mid := o + Vector2.ONE * SITE * 0.5
	# the channel keeps the formations placed by hand, the vents their bare ground
	if mid.length() < 245.0 or mid.distance_to(Terrain.VENT_CENTER) < 125.0 or Terrain.outside_amount(mid.x, mid.y) > 0.0:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(k.x * 40503 + 11, k.y * 65599 + 5))
	if rng.randf() < 0.14:
		return {}
	for _i in 18:
		var p := o + Vector2(rng.randf_range(EDGE, SITE - EDGE), rng.randf_range(EDGE, SITE - EDGE))
		var roll := rng.randf()
		var spin := rng.randf() * TAU
		var depth := -Terrain.raw_height(p.x, p.y)
		if depth < 6.0 or depth > 60.0:
			continue
		var g := Vector2(Terrain.raw_height(p.x + 9.0, p.y) - Terrain.raw_height(p.x - 9.0, p.y),
				Terrain.raw_height(p.x, p.y + 9.0) - Terrain.raw_height(p.x, p.y - 9.0)) / 18.0
		var slope := rad_to_deg(atan(g.length()))
		var total := 0.0
		for w: Array in WILD:
			if slope >= w[2] and slope <= w[3] and depth >= w[4] and depth <= w[5]:
				total += w[1]
		roll *= total
		for w: Array in WILD:
			if slope < w[2] or slope > w[3] or depth < w[4] or depth > w[5]:
				continue
			roll -= w[1]
			if roll > 0.0:
				continue
			var down := -g.normalized() if slope > 1.0 else Vector2.from_angle(spin)
			var yaw := spin
			match int(w[6]):
				MOUTH: yaw = atan2(down.y, -down.x)
				FACE: yaw = atan2(down.x, down.y)
				ALONG: yaw = atan2(down.x, down.y) + (PI if spin < PI else 0.0)
			var e := _stand_cave(w[0], p, yaw) if not (CAVES.get(w[0], {"pits": []})["pits"] as Array).is_empty() else _stand(w[0], p, yaw)
			if not e.is_empty():
				return e
			break
	return {}


## A formation seated on uneven ground (Seabed.seat), unless that would bury much of
## it or bring its top near the surface.
static func _stand(id: String, p: Vector2, yaw: float) -> Dictionary:
	var e := Seabed.seat(id, p, yaw)
	if e.is_empty() or float(e["top"]) > -1.9 or float(e["sunk"]) > float(Seabed.info(id)["height"]) * 0.34:
		return {}
	return e


## A cave stands level, the seabed at its mouth at the height of its threshold: the
## slope has to reach its walls all round and stay under its roof, and to fall away
## from the mouth.
static func _stand_cave(id: String, p: Vector2, yaw: float) -> Dictionary:
	var inf := Seabed.info(id)
	if not inf.has("mesh"):
		return {}
	var c: Dictionary = CAVES[id]
	var turn := Basis(Vector3.UP, yaw)
	var at := func(x: float, z: float) -> float:
		var q := turn * Vector3(x, 0.0, z)
		return Terrain.raw_height(p.x + q.x, p.y + q.z)
	var mx := float(c["mouth"][0])
	var mz := float(c["mouth"][1])
	var y: float = (at.call(mx, mz) + at.call(mx - 1.5, mz - 1.8) + at.call(mx - 1.5, mz + 1.8)) / 3.0
	if y + float(inf["height"]) > -1.9:
		return {}
	for d: float in [2.5, 5.0, 8.0]:
		for side: float in [-2.0, 2.0]:
			var fall: float = at.call(mx - d, mz + side) - y
			if fall > 0.45 or fall < -0.5 * d - 0.6:
				return {}
	for i in 20:
		var a := i * TAU / 20.0
		var rel: float = at.call(cos(a) * float(c["half"][0]), sin(a) * float(c["half"][1])) - y
		if rel < -3.4 or rel > 5.4:
			return {}
	return {"id": id, "xf": Transform3D(turn, Vector3(p.x, y, p.y)), "s": 1.0, "foot": float(inf["foot"]), "top": y + float(inf["height"]), "kind": "landmark"}


# ------------------------------------------------------------------- the pits

## The pit of a cave ready for dug(): centre x and z, reach squared, then per stretch
## x, z, radius and floor height of both its ends, all in the world.
static func _pit_of(e: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var chains: Array = (CAVES.get(e["id"], {}) as Dictionary).get("pits", [])
	if chains.is_empty():
		return out
	var xf: Transform3D = e["xf"]
	var reach := 0.0
	for chain: Array in chains:
		for i in chain.size() - 1:
			for q: Array in [chain[i], chain[i + 1]]:
				var w := xf * Vector3(q[0], q[3], q[1])
				out.append_array([w.x, w.z, q[2], w.y])
				reach = maxf(reach, Vector2(q[0], q[1]).length() + float(q[2]) + PIT_WIDE + PIT_SLOPE)
	return PackedFloat32Array([xf.origin.x, xf.origin.z, reach * reach]) + out


## The ground at (x, z), h without the caves, with the pit of the cave there dug in it.
static func dug(x: float, z: float, h: float) -> float:
	var k := Vector2i(floori(x / SITE), floori(z / SITE))
	var got: Variant = _pits.get(k)
	if got == null:
		site(k)
		got = _pits[k]
	var pit: PackedFloat32Array = got
	if pit.is_empty():
		return h
	var ox := x - pit[0]
	var oz := z - pit[1]
	if ox * ox + oz * oz > pit[2]:
		return h
	var out := h
	for i in range(3, pit.size(), 8):
		var w := _in_stretch(pit, i, x, z)
		if w.x > 0.0 and h > w.y:
			out = minf(out, lerpf(h, w.y, w.x))
	if out < h:
		out += Terrain.ripple(x, z) * 0.12 * minf((h - out) / 0.5, 1.0)
	return out


## How far the pit takes the ground at (x, z), 0 none .. 1 down to its floor.
static func pit_share(x: float, z: float) -> float:
	var pit: PackedFloat32Array = _pits.get(square(x, z), PackedFloat32Array())
	var best := 0.0
	if not pit.is_empty() and Vector2(x - pit[0], z - pit[1]).length_squared() < pit[2]:
		for i in range(3, pit.size(), 8):
			best = maxf(best, _in_stretch(pit, i, x, z).x)
	return best


## (how much of the stretch at i is over (x, z), the height of its floor there)
static func _in_stretch(pit: PackedFloat32Array, i: int, x: float, z: float) -> Vector2:
	var ax := x - pit[i]
	var az := z - pit[i + 1]
	var ux := pit[i + 4] - pit[i]
	var uz := pit[i + 5] - pit[i + 1]
	var t := clampf((ax * ux + az * uz) / maxf(ux * ux + uz * uz, 0.01), 0.0, 1.0)
	ax -= ux * t
	az -= uz * t
	var d := sqrt(ax * ax + az * az) - lerpf(pit[i + 2], pit[i + 6], t) - PIT_WIDE
	return Vector2(1.0 - Terrain.sstep(0.0, PIT_SLOPE, d), lerpf(pit[i + 3], pit[i + 7], t))


## A spot on the sand of a cave's floor (world x, z), `near`..`far` of the way from the
## middle to the edge of what is dug there; under a ledge that has no pit, along its
## rooms. Vector2.INF when the formation has neither.
static func floor_spot(e: Dictionary, rng: RandomNumberGenerator, near: float, far: float) -> Vector2:
	var c: Dictionary = CAVES.get(e["id"], {})
	if c.is_empty():
		return Vector2.INF
	var q: Vector3
	var r: float
	if (c["pits"] as Array).is_empty():
		var v: Array = c["rooms"][rng.randi() % (c["rooms"] as Array).size()]
		q = Vector3(v[0], 0.0, v[2])
		r = float(v[3]) * 0.8
	else:
		var chain: Array = c["pits"][0 if rng.randf() < 0.75 else rng.randi() % (c["pits"] as Array).size()]
		var i := rng.randi() % (chain.size() - 1)
		var t := rng.randf()
		q = Vector3(lerpf(chain[i][0], chain[i + 1][0], t), 0.0, lerpf(chain[i][1], chain[i + 1][1], t))
		r = lerpf(chain[i][2], chain[i + 1][2], t)
	var a := rng.randf() * TAU
	q += Vector3(cos(a), 0.0, sin(a)) * r * lerpf(near, far, sqrt(rng.randf()))
	var w := (e["xf"] as Transform3D) * q
	return Vector2(w.x, w.z)


# --------------------------------------------------------------- what is near

## The formations of p's square and of the eight round it, the channel's included.
static func by(p: Vector2) -> Array:
	var k := square(p.x, p.y)
	if _by.has(k):
		return _by[k]
	var out: Array = []
	var mid := (Vector2(k) + Vector2(0.5, 0.5)) * SITE
	for e: Dictionary in Seabed.landmarks():
		var o: Vector3 = (e["xf"] as Transform3D).origin
		if maxf(absf(o.x - mid.x), absf(o.z - mid.y)) < SITE * 1.5:
			out.append(e)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			out.append_array(site(k + Vector2i(dx, dz)))
	_by[k] = out
	return out


## The vaults of a cave in the world: [[Vector4(centre, radius), how dark], ...].
static func rooms(e: Dictionary) -> Array:
	if not e.has("rooms"):
		var out: Array = []
		var xf: Transform3D = e["xf"]
		for r: Array in (CAVES.get(e["id"], {}) as Dictionary).get("rooms", []):
			var c := xf * Vector3(r[0], r[1], r[2])
			out.append([Vector4(c.x, c.y, c.z, float(r[3]) * float(e["s"])), float(r[4])])
		e["rooms"] = out
	return e["rooms"]


## The cave nearest to p, {} when none is within `reach` of it.
static func cave_near(p: Vector3, reach: float) -> Dictionary:
	var best := {}
	var near := reach
	for e: Dictionary in by(Vector2(p.x, p.z)):
		var d := ((e["xf"] as Transform3D).origin - p).length()
		if d < near and CAVES.has(e["id"]):
			near = d
			best = e
	return best


## How dark it is at p under the vaults of a cave, 0 .. 1 (cave.gdshaderinc).
static func shade_in(e: Dictionary, p: Vector3) -> float:
	var light := 1.0
	for r: Array in rooms(e):
		var v: Vector4 = r[0]
		var y := maxf(p.y - v.y, 0.0) * 1.3
		var d := sqrt((p.x - v.x) * (p.x - v.x) + y * y + (p.z - v.z) * (p.z - v.z))
		if d < v.w + 1.6:
			light *= 1.0 - float(r[1]) * (1.0 - Terrain.sstep(v.w - 1.0, v.w + 1.6, d))
	return 1.0 - light


static func shade(p: Vector3) -> float:
	var light := 1.0
	for e: Dictionary in by(Vector2(p.x, p.z)):
		if CAVES.has(e["id"]) and absf(p.x - (e["xf"] as Transform3D).origin.x) < 26.0 and absf(p.z - (e["xf"] as Transform3D).origin.z) < 26.0:
			light *= 1.0 - shade_in(e, p)
	return 1.0 - light
