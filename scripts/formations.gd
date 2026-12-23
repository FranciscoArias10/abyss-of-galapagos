class_name Formations
extends RefCounted
## The big volcanic formations that stand on the seabed of the whole archipelago.
## - The Bolívar channel's own are placed by hand (Seabed.landmarks).
## - Anywhere else at most one stands in each SITE-metre square of the map, looked
##   for the first time anyone asks about that square and always the same.
## - shade(): the shadow under the ones that give shelter (a long ledge, a lava tube
##   to swim through); the shaders read the same from vault_light.
## The submarine caves, which go under the ground, are Caves' business.

const SITE := 96.0
const EDGE := 25.0         # none stands nearer than this to the border of its square

## How each lies: ANY way; MOUTH, its -x end looks down the slope; FACE, its +z
## side does; ALONG, its length follows the contour.
enum {ANY, MOUTH, FACE, ALONG}
## [id, how often, gentlest and steepest ground (degrees), least and greatest depth
## of its foot, how it lies]
const WILD := [
	["lava_overhang_0", 1.6, 0.0, 14.0, 7.5, 40.0, MOUTH],
	["lava_reef_0", 1.4, 0.0, 9.0, 6.0, 26.0, ALONG],
	["lava_tube_0", 1.3, 0.0, 8.0, 9.5, 40.0, ALONG],
	["lava_wall_0", 1.2, 1.0, 11.0, 12.0, 48.0, FACE],
	["rock_arch_0", 1.0, 0.0, 9.0, 14.5, 45.0, FACE],
	["lava_fissure_0", 0.9, 0.0, 7.0, 13.0, 45.0, ANY],
	["pillow_mound_0", 1.2, 0.0, 14.0, 11.0, 60.0, ANY],
]

## Where it is dark under a formation, in its own space (metres; it opens to -x, y = 0 is
## the seabed): "rooms": the vaults the daylight hardly reaches, [x, y, z, radius, how
## dark]. "sky": the holes in the roof, [x, y, z, radius]. "way": the middle of the way in
## from open water.
const SHELTERS := {
	"lava_overhang_0": {
		"rooms": [[-2.6, 0.9, 7.2, 2.6, 0.45], [-2.6, 0.9, -0.4, 2.9, 0.5], [-2.6, 0.9, -7.6, 2.6, 0.45]],
		"sky": [], "way": [[-15.0, 2.6, 0.5], [-7.5, 1.6, 0.0]],
	},
	"lava_tube_0": {
		"rooms": [[-8.0, 2.7, -0.5, 3.3, 0.55], [-2.4, 2.7, -1.2, 3.2, 0.38], [3.4, 2.7, 0.1, 3.5, 0.62], [10.8, 2.6, 1.0, 3.2, 0.5]],
		"sky": [[-2.1, 6.0, -1.4, 1.55], [8.3, 6.0, 1.1, 1.05]], "way": [[-24.0, 3.2, 2.0], [-15.5, 2.7, 1.2], [-8.0, 2.4, -0.5], [-2.4, 2.4, -1.2], [3.4, 2.4, 0.1]],
	},
}

static var _sites := {}    # square -> [] or [its formation]
static var _by := {}       # square -> the formations of it and of the eight around


static func square(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / SITE), floori(z / SITE))


## The formation of a square of the map, [] when nothing stands in it: a landmark
## like Seabed's ({id, xf, s, foot, top, kind}).
static func site(k: Vector2i) -> Array:
	var got: Variant = _sites.get(k)
	if got != null:
		return got
	var e := _find(k)
	_sites[k] = [] if e.is_empty() else [e]
	return _sites[k]


## A new game: the minerals under them are there again (WorldDecor puts them in once).
static func forget() -> void:
	for e: Dictionary in Seabed._landmarks:
		e.erase("stocked")
	for k: Vector2i in _sites:
		for e: Dictionary in _sites[k]:
			e.erase("stocked")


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
		if depth < 6.0 or depth > 60.0 or Caves.rim_distance(p.x, p.y) < 34.0 or not Camano.clear(p.x, p.y, 16.0):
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
			var e := _stand(w[0], p, yaw)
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


## A spot on the sand in the shade of a formation (world x, z), `near`..`far` of the way
## from the middle of a vault to its edge. Vector2.INF when it gives no shelter.
static func floor_spot(e: Dictionary, rng: RandomNumberGenerator, near: float, far: float) -> Vector2:
	var c: Dictionary = SHELTERS.get(e["id"], {})
	if c.is_empty():
		return Vector2.INF
	var v: Array = c["rooms"][rng.randi() % (c["rooms"] as Array).size()]
	var a := rng.randf() * TAU
	var q := Vector3(v[0], 0.0, v[2]) + Vector3(cos(a), 0.0, sin(a)) * float(v[3]) * 0.8 * lerpf(near, far, sqrt(rng.randf()))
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


## The vaults of a formation in the world: [[Vector4(centre, radius), how dark], ...].
static func rooms(e: Dictionary) -> Array:
	if not e.has("rooms"):
		var out: Array = []
		var xf: Transform3D = e["xf"]
		for r: Array in (SHELTERS.get(e["id"], {}) as Dictionary).get("rooms", []):
			var c := xf * Vector3(r[0], r[1], r[2])
			out.append([Vector4(c.x, c.y, c.z, float(r[3]) * float(e["s"])), float(r[4])])
		e["rooms"] = out
	return e["rooms"]


## The formation with a roof nearest to p, {} when none is within `reach` of it.
static func shelter_near(p: Vector3, reach: float) -> Dictionary:
	var best := {}
	var near := reach
	for e: Dictionary in by(Vector2(p.x, p.z)):
		var d := ((e["xf"] as Transform3D).origin - p).length()
		if d < near and SHELTERS.has(e["id"]):
			near = d
			best = e
	return best


## How dark it is at p under the vaults of a formation, 0 .. 1.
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
		if SHELTERS.has(e["id"]) and absf(p.x - (e["xf"] as Transform3D).origin.x) < 26.0 and absf(p.z - (e["xf"] as Transform3D).origin.z) < 26.0:
			light *= 1.0 - shade_in(e, p)
	return 1.0 - light


static var _lights := {}

## The daylight under a formation as a little grid of its own space, like the ones of the
## caves (Caves.info): {tex, min, n, cell}. {} when it has no vaults.
static func vault_light(id: String) -> Dictionary:
	if _lights.has(id):
		return _lights[id]
	var out := {}
	_lights[id] = out
	var rooms_: Array = (SHELTERS.get(id, {}) as Dictionary).get("rooms", [])
	if rooms_.is_empty():
		return out
	var low := Vector3.INF
	var high := -Vector3.INF
	for r: Array in rooms_:
		var c := Vector3(r[0], r[1], r[2])
		low = low.min(c - Vector3.ONE * (float(r[3]) + 2.6))
		high = high.max(c + Vector3.ONE * (float(r[3]) + 2.6))
	low.y = maxf(low.y, -4.0)
	var n := Vector3i(((high - low) / 0.8).ceil()) + Vector3i.ONE
	var grid := PackedByteArray()
	grid.resize(n.x * n.y * n.z)
	var here := {"rooms": rooms_.map(func(r: Array) -> Array: return [Vector4(r[0], r[1], r[2], r[3]), float(r[4])])}
	var i := 0
	for z in n.z:
		for y in n.y:
			for x in n.x:
				grid[i] = roundi(sqrt(1.0 - shade_in(here, low + Vector3(x, y, z) * 0.8)) * 255.0)
				i += 1
	out["tex"] = Caves.picture(grid, n)
	out["min"] = low
	out["n"] = n
	out["cell"] = 0.8
	return out
