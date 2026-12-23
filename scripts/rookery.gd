class_name Rookery
extends Node3D
## The lava of a coast where a few Galápagos penguins live: where one of them can stand, how it
## gets from one place to the next, on foot or with a hop, and where it jumps into the sea and
## out of it. The rocks are felt from above when the diver comes near, a little every frame.
## By day it leads the ones at sea: they rest on the surface together (raft), and go down together.

const CELL := 0.22            # metres between the places it tries
const SIDE := 52              # of them to a side
const STEP := 0.45            # how steep the rock may be for a step...
const UP := 0.28              # ...and for a hop
const DOWN := 0.50
const NEAR := 95.0            # metres from the diver at which the rocks are there to be felt
const DRY := 0.36             # nobody stands about lower than this: the waves (m over the sea)
const TOP := 2.3
const SLICE := 1200           # microseconds of a frame for all this
const RANGE := 62.0           # metres from it at which they fish
const PREY: Array[String] = ["salema", "creolefish"]
const FIELD := 7.5            # metres round it that are its own (furnish)
## Where they live: x and z of the water's edge, and how many there are. Nearly all of them in
## the cold water between Isabela and Fernandina, and a few pairs on Bartolomé and Floreana
const COLONIES := [
	[Vector2(47.9, 2.5), 7],            # the Bolívar Channel
	[Vector2(-8.4, 55.9), 6],
	[Vector2(303.9, 336.3), 6],         # Isabela
	[Vector2(442.6, 142.7), 5],
	[Vector2(60.5, 177.5), 6],          # Fernandina
	[Vector2(-191.3, 285.0), 5],
	[Vector2(984.0, 88.6), 4],          # Bartolomé
	[Vector2(1072.6, 1115.5), 4],       # Floreana
]


## A hop is worth a detour.
class Ways extends AStar3D:
	func _compute_cost(a: int, b: int) -> float:
		var p := get_point_position(a)
		var q := get_point_position(b)
		return p.distance_to(q) * (1.0 if Rookery.is_step(p, q) else 2.4)


static var all: Array[Rookery] = []
static var _stones := {}       # colony -> its lava: [id, place, size, yaw, how far it leans with the ground, kind, how deep it sits]

var penguins: Array[Penguin] = []
var charted := false
var way := Ways.new()         # the places where one can stand
var spots: Array[int] = []    # those where they spend their time ashore
## Where one gets in and out: "id" the place on the rock, "wet" where it goes through the
## surface, "gate" some way out, in open water, "t" when it was last used
var doors: Array[Dictionary] = []
var raft := Vector3.ZERO      # the middle of those at sea
var down := false             # they are off to `raft` under water...
var dive := 0                 # ...for the so-manieth time
var depth := -3.0
var prey: FishSchool
var visitor: Penguin          # the one that is having a look at the diver
var brayed := -99.0           # when one of them last did
var _raft_t := 8.0
var _corner := Vector2.ZERO
var _high := PackedFloat32Array()
var _flat := PackedFloat32Array()
var _next := 0
var _work: Array[Callable] = []
var _found: Array[Array] = []
var _held := {}               # place -> how many stand by it
var _rng := RandomNumberGenerator.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _bird := PhysicsShapeQueryParameters3D.new()
var _drops: Array[GPUParticles3D] = []
var _drop := 0


# ----------------------------------------------------------------- the lava

## The lava of a colony: a shelf with deep water before it and its top out of the reach of most
## waves, a smaller one beside it, the flow they are the end of, half under the sand of the beach,
## and blocks and rubble all about.
static func stones(i: int) -> Array:
	if _stones.has(i):
		return _stones[i]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1970 + i * 7
	var edge: Vector2 = COLONIES[i][0]
	var n := Terrain.normal_at(edge.x, edge.y)
	var out := Vector2(n.x, n.z).normalized()
	var along := out.orthogonal() * (1.0 if rng.randf() < 0.5 else -1.0)
	var list: Array = []
	for e: Array in [["lava_ledge_0", 0.74, 0.0, 0.78], ["lava_ledge_2", 0.47, 4.15, 0.66]]:
		# as far out as leaves its top at that height
		var best: Array = []
		var least := INF
		var yaw := atan2(-out.y, out.x) + rng.randf_range(-0.2, 0.2)
		for k in 40:
			var q: Vector2 = edge + along * float(e[2]) + out * (-1.5 + 0.12 * k)
			var top: float = Seabed.put([], e[0], q, e[1], yaw, 0.06, "boulder")["top"]
			if absf(top - float(e[3])) < least:
				least = absf(top - float(e[3]))
				best = [e[0], q, e[1], yaw, 0.06, "boulder", 0.12]
		list.append(best)
	for a: float in [-2.7, 0.6, 3.6]:
		var id: String = Seabed.SLABS[rng.randi() % 2]
		var s := rng.randf_range(0.52, 0.78)
		var q := edge + along * (a + rng.randf_range(-0.5, 0.5)) + out * rng.randf_range(-5.6, -4.0)
		list.append([id, q, s, rng.randf() * TAU, 0.85, "boulder", float(Seabed.info(id)["height"]) - rng.randf_range(0.24, 0.36) / s])
	for k in 140:
		var big := list.size() < 16
		if list.size() >= 34:
			break
		# (none in the water before the shelves, where they jump in and out)
		var a := rng.randf_range(-6.0, 9.0)
		var beside := a < -3.2 or a > 6.4
		var q := edge + along * a + out * rng.randf_range(-5.6, 1.4 if beside else (-0.8 if big else 1.2))
		var s := rng.randf_range(0.24, 0.66) if big else rng.randf_range(0.7, 2.1)
		var id: String = Seabed.BOULDERS[rng.randi() % 3] if big else Seabed.RUBBLE[rng.randi() % 3]
		if list.any(func(e: Array) -> bool: return not e[0] in Seabed.SLABS and (e[1] as Vector2).distance_to(q) < float(Seabed.info(e[0])["foot"]) * float(e[2]) * 0.72 + float(Seabed.info(id)["foot"]) * s * 0.7):
			continue
		list.append([id, q, s, rng.randf() * TAU, 0.6 if big else 0.9, "boulder" if big else "rubble", 0.12])
	_stones[i] = list
	return list


## Puts the lava of the colonies into the layout of a chunk (Seabed), where nothing else lies then.
static func furnish(rocks: Array, key: Vector2i) -> Array:
	var area := Rect2(Vector2(key) * Terrain.CHUNK, Vector2.ONE * Terrain.CHUNK)
	for i in COLONIES.size():
		var c: Vector2 = COLONIES[i][0]
		if not area.grow(FIELD + 6.0).has_point(c):
			continue
		rocks = rocks.filter(func(e: Dictionary) -> bool:
			var o: Vector3 = (e["xf"] as Transform3D).origin
			return e["kind"] == "landmark" or Vector2(o.x, o.z).distance_to(c) > FIELD + float(e["foot"]) * 0.8)
		for e in stones(i):
			if area.has_point(e[1]):
				Seabed.put(rocks, e[0], e[1], e[2], e[3], e[4], e[5], e[6])
	return rocks


## All the colonies, each about its shelf.
static func people(root: Node3D) -> void:
	for i in COLONIES.size():
		settle(root, stones(i)[0][1], COLONIES[i][1], 1835 + i)


## A colony of n about p, seen from above.
static func settle(root: Node3D, p: Vector2, n: int, seed_v: int) -> Rookery:
	var r := Rookery.new()
	r.name = "Rookery"
	r.position = Vector3(p.x, 0.0, p.y)
	r._rng.seed = seed_v
	r.raft = r._off_shore()
	root.add_child(r)
	# the shoal they live on
	WorldDecor._school(root, r._rng, "salema", r._fishing_ground(), 60, 7.0)
	for i in n:
		var g := Penguin.new()
		g.join(r, i, r._rng.randi())
		r.penguins.append(g)
		root.add_child(g)
	return r


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)


func _ready() -> void:
	_corner = Vector2(position.x, position.z) - Vector2.ONE * SIDE * CELL * 0.5
	_high.resize(SIDE * SIDE)
	_flat.resize(SIDE * SIDE)
	_ray.collision_mask = 1 | WorldDecor.LIVING
	_ray.hit_back_faces = false
	var body := CapsuleShape3D.new()
	body.radius = 0.095
	body.height = 0.36
	_bird.shape = body
	_bird.collision_mask = 1 | 2 | WorldDecor.LIVING


## The nearest open water.
func _off_shore() -> Vector3:
	for r: float in [14.0, 18.0, 23.0, 30.0, 40.0]:
		for k in 16:
			var q := position + Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 16.0) * r
			if Terrain.height_at(q.x, q.z) < -3.6:
				return q
	return position


## Some way off, over the first slope, with open water between.
func _fishing_ground() -> Vector2:
	for i in 80:
		var q := raft + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(12.0, 30.0)
		var deep := -Terrain.height_at(q.x, q.z)
		if deep > 5.5 and deep < 11.0 and range(1, 4).all(func(k: int) -> bool: return Terrain.height_at(lerpf(raft.x, q.x, k * 0.25), lerpf(raft.z, q.z, k * 0.25)) < -3.0):
			return Vector2(q.x, q.z)
	return Vector2(raft.x, raft.z)


func _process(delta: float) -> void:
	var pl: Player = Game.instance.player if Game.instance else null
	if pl == null:
		return
	var d := pl.global_position.distance_to(position)
	if d < 160.0:
		_lead(delta, pl)
	if charted or d > NEAR:
		return
	if _next == 0 and _work.is_empty():
		if not WorldDecor.is_built(Vector2(position.x, position.z), SIDE * CELL * 0.5):
			return
		_work = [_feel, _find_places, _join_places, _find_doors, _find_spots]
	chart(SLICE)


## Goes on with the chart for so many microseconds.
func chart(share: int) -> void:
	var t := Time.get_ticks_usec()
	var space := get_world_3d().direct_space_state
	while not _work.is_empty() and Time.get_ticks_usec() - t < share:
		if _work[0].call(space):
			_work.pop_front()
			_next = 0
	charted = _work.is_empty()


func _at(i: int) -> Vector3:
	return Vector3(_corner.x + (i % SIDE + 0.5) * CELL, _high[i], _corner.y + (i / SIDE + 0.5) * CELL)


## The height of the rock, or of the ground, at x, z: the nearest place it has tried; -9 outside.
func height(x: float, z: float) -> float:
	var i := floori((x - _corner.x) / CELL)
	var j := floori((z - _corner.y) / CELL)
	return _high[j * SIDE + i] if i >= 0 and j >= 0 and i < SIDE and j < SIDE else -9.0


func _feel(space: PhysicsDirectSpaceState3D) -> bool:
	for _k in 40:
		if _next >= SIDE * SIDE:
			return true
		var p := _at(_next)
		_ray.from = Vector3(p.x, 6.0, p.z)
		_ray.to = Vector3(p.x, -4.0, p.z)
		var h := space.intersect_ray(_ray)
		_high[_next] = (h["position"] as Vector3).y if not h.is_empty() else -4.0
		_flat[_next] = (h["normal"] as Vector3).y if not h.is_empty() else 0.0
		_next += 1
	return false


## Dry, level enough, not a point, and with room for all of the bird.
func _find_places(space: PhysicsDirectSpaceState3D) -> bool:
	for _k in 40:
		if _next >= SIDE * SIDE:
			return true
		var i := _next
		_next += 1
		var p := _at(i)
		var u := i % SIDE
		var v := i / SIDE
		if p.y < 0.10 or p.y > TOP or _flat[i] < 0.80 or u < 2 or v < 2 or u > SIDE - 3 or v > SIDE - 3:
			continue
		var off := 0
		for q: int in [i - 1, i + 1, i - SIDE, i + SIDE]:
			if absf(_high[q] - p.y) > 0.15:
				off += 1
		if off > 1:
			continue
		_bird.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.24)
		if space.intersect_shape(_bird, 1).is_empty():
			way.add_point(i, p)
	return false


## From each place to those within a step or a hop.
func _join_places(_space: PhysicsDirectSpaceState3D) -> bool:
	var ids := way.get_point_ids()
	for _k in 8:
		if _next >= ids.size():
			return true
		var a := ids[_next]
		_next += 1
		var p := _at(a)
		for dv in range(-2, 3):
			for du in range(-2, 3):
				var b := a + dv * SIDE + du
				if b == a or not way.has_point(b):
					continue
				var q := _at(b)
				var rise := q.y - p.y
				if is_step(p, q):
					way.connect_points(a, b, false)
				elif rise < UP and rise > -DOWN:
					var clear := true
					for f: float in [0.34, 0.66]:
						var m := p.lerp(q, f)
						clear = clear and height(m.x, m.z) < maxf(p.y, q.y) + 0.06
					if clear:
						way.connect_points(a, b, false)
	return false


## Whether one walks from p to q, and does not hop.
static func is_step(p: Vector3, q: Vector3) -> bool:
	var d := Vector2(q.x - p.x, q.z - p.z).length()
	return absf(q.y - p.y) < STEP * d and d < CELL * 1.6


## Low rocks with deep water before them, and a free way from there out to the open sea.
func _find_doors(space: PhysicsDirectSpaceState3D) -> bool:
	var ids := way.get_point_ids()
	if _next < ids.size():
		var door := _door_at(ids[_next], space)
		if not door.is_empty():
			_found.append([door["good"], door])
		_next += 1
		return false
	_found.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for e in _found:
		var at := _at(e[1]["id"])
		if doors.size() < 6 and doors.all(func(d: Dictionary) -> bool: return _at(d["id"]).distance_to(at) > 0.8):
			doors.append(e[1])
	_found.clear()
	return true


## The best way into the sea from place a; empty: there is none.
func _door_at(a: int, space: PhysicsDirectSpaceState3D) -> Dictionary:
	var p := _at(a)
	var door := {}
	if p.y > 0.80 or p.y < 0.14:
		return door
	var best := -INF
	for k in 12:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 12.0)
		var r := 0.45
		while r < 1.15 and height(p.x + dir.x * r, p.z + dir.z * r) > -0.75:
			r += 0.11
		if r >= 1.15:
			continue
		r += 0.12
		# nothing stands up into its leap
		var clear := true
		var s := 0.2
		while s < r:
			clear = clear and height(p.x + dir.x * s, p.z + dir.z * s) < lerpf(p.y + 0.10, -0.42, s / r)
			s += 0.11
		if not clear:
			continue
		var wet := Vector3(p.x + dir.x * r, -0.40, p.z + dir.z * r)
		var side := dir.cross(Vector3.UP) * 0.16
		for long: float in [9.0, 6.5, 4.5]:
			var gate := wet + dir * long + Vector3.DOWN * 0.45
			if Terrain.height_fast(gate.x, gate.z) > -1.9:
				continue
			clear = true
			for o: Vector3 in [Vector3.ZERO, side, -side, Vector3.DOWN * 0.16]:
				_ray.from = wet + o
				_ray.to = gate + o
				clear = clear and space.intersect_ray(_ray).is_empty()
			if not clear:
				continue
			var good := long * 0.12 - r - 0.8 * absf(p.y - 0.38)
			if good > best:
				best = good
				door = {"id": a, "wet": wet, "gate": gate, "good": good, "t": -99.0}
			break
	return door


## The best places to stand about: high and dry, level, not far from the water, one well away
## from the next; from where one gets into the sea, and back.
func _find_spots(_space: PhysicsDirectSpaceState3D) -> bool:
	if _next == 0:
		for a in way.get_point_ids():
			var p := _at(a)
			if p.y < DRY or doors.any(func(d: Dictionary) -> bool: return _at(d["id"]).distance_to(p) < 0.45):
				continue
			var rough := 0.0
			for q: int in [a - 1, a + 1, a - SIDE, a + SIDE]:
				rough += absf(_high[q] - p.y)
			var near := INF
			for d in doors:
				near = minf(near, _at(d["id"]).distance_to(p))
			_found.append([-4.0 * rough - 0.22 * near + 0.5 * minf(p.y, 1.1), a])
		_found.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	if _next < _found.size() and _next < 400 and spots.size() < maxi(penguins.size() * 2, 8):
		var a: int = _found[_next][1]
		_next += 1
		if spots.all(func(s: int) -> bool: return _at(s).distance_to(_at(a)) > 0.50) and doors.any(func(d: Dictionary) -> bool: return _there_and_back(d["id"], a)):
			spots.append(a)
		return false
	_found.clear()
	# and no door that leads nowhere
	doors = doors.filter(func(d: Dictionary) -> bool: return spots.any(func(s: int) -> bool: return _there_and_back(d["id"], s)))
	return true


func _there_and_back(a: int, b: int) -> bool:
	return not way.get_id_path(a, b).is_empty() and not way.get_id_path(b, a).is_empty()


# ----------------------------------------------------------------- those ashore

## The penguin that stands or walks within r of p; null: there is none.
static func bird_at(p: Vector3, r: float) -> Penguin:
	for c in all:
		if absf(c.position.x - p.x) < 9.0 and absf(c.position.z - p.z) < 9.0:
			for g in c.penguins:
				if g.is_ashore() and g.feet().distance_to(p) < r:
					return g
	return null


## A place where nobody stands or goes to, by chance, not far from where it is if it is ashore
## already; -1: none is left.
func free_spot(g: Penguin) -> int:
	var open := spots.filter(func(s: int) -> bool: return penguins.all(func(o: Penguin) -> bool: return o == g or (o.place() != s and not o.covers(_at(s)))))
	if open.is_empty():
		return -1
	if g.is_ashore():
		var at := g.feet()
		open.sort_custom(func(a: int, b: int) -> bool: return _at(a).distance_to(at) < _at(b).distance_to(at))
		open = open.slice(0, 3 if g._rng.randf() < 0.85 else 8)
	return open[g._rng.randi() % open.size()]


## A place near `from` out of the way that `o` still has to go; -1: there is none.
func aside(from: int, o: Penguin) -> int:
	var road := o.road()
	var best := -1
	var least := INF
	for dv in range(-4, 5):
		for du in range(-4, 5):
			var b := from + dv * SIDE + du
			if not way.has_point(b) or b in road:
				continue
			var p := _at(b)
			var d := p.distance_to(_at(from))
			if d > least or penguins.any(func(g: Penguin) -> bool: return g != o and g.is_ashore() and g.place() != from and g.feet().distance_to(p) < 0.42):
				continue
			var off := INF
			for a in road:
				off = minf(off, _at(a).distance_to(p))
			if off > 0.40 and not way.get_id_path(from, b).is_empty() and way.get_id_path(from, b).size() < 8:
				best = b
				least = d
	return best


## The way round one who stands at place a (on), or not any longer.
func hold(a: int, on: bool) -> void:
	if a < 0:
		return
	weigh(_round(a, 1, _at(a), _at(a), 0.30), 1 if on else -1)


## The same round one that lies from p to q, its feet at place a: the places it takes. When it
## gets up they are given back (weigh).
func lie(a: int, p: Vector3, q: Vector3) -> PackedInt64Array:
	var under := _round(a, 4, p, q, 0.26)
	weigh(under, 1)
	under.append(-1)         # (so that it is never empty)
	return under


func _round(a: int, wide: int, p: Vector3, q: Vector3, r: float) -> PackedInt64Array:
	var near := PackedInt64Array()
	for dv in range(-wide, wide + 1):
		for du in range(-wide, wide + 1):
			var b := a + dv * SIDE + du
			if way.has_point(b) and Geometry3D.get_closest_point_to_segment(_at(b), p, q).distance_to(_at(b)) < r:
				near.append(b)
	return near


func weigh(places: PackedInt64Array, by: int) -> void:
	for b in places:
		if b >= 0:
			_held[b] = int(_held.get(b, 0)) + by
			way.set_point_weight_scale(b, 9.0 if int(_held[b]) > 0 else 1.0)


## The way out to the sea nearest to place a.
func way_out(a: int) -> Dictionary:
	var best := {}
	var least := INF
	for d in doors:
		var path := way.get_point_path(a, d["id"])
		if path.is_empty():
			continue
		var long := 0.8 if now() - float(d["t"]) < 4.0 else 0.0
		for i in path.size() - 1:
			long += path[i].distance_to(path[i + 1])
		if long < least:
			least = long
			best = d
	return best


## Where one that comes home from p goes ashore.
func way_in(p: Vector3, but := {}) -> Dictionary:
	var best := {}
	var least := INF
	for d in doors:
		var long := p.distance_to(d["gate"]) + (12.0 if d == but else 0.0) + (5.0 if now() - float(d["t"]) < 6.0 else 0.0)
		if long < least:
			least = long
			best = d
	return best


## Whether somebody stands where one lands through this door, or is just about to.
func taken(door: Dictionary, by: Penguin) -> bool:
	var at := _at(door["id"])
	return penguins.any(func(o: Penguin) -> bool: return o != by and o.is_at(door, at))


static func now() -> float:
	return Time.get_ticks_msec() * 0.001


# ----------------------------------------------------------------- those at sea

## A rest on the surface, then down, all of them, and up again somewhere else.
func _lead(delta: float, pl: Player) -> void:
	if visitor and not is_instance_valid(visitor):
		visitor = null
	_raft_t -= delta
	var out := penguins.filter(func(g: Penguin) -> bool: return g.at_sea())
	if out.is_empty():
		return
	if down:
		if _raft_t <= 0.0 or (_raft_t < 34.0 and out.all(func(g: Penguin) -> bool: return g.is_up())):
			down = false
			prey = null
			_raft_t = _rng.randf_range(14.0, 32.0)
	elif _raft_t <= 0.0:
		_choose_ground(pl)
		down = true
		dive += 1
		_raft_t = 42.0
	else:
		# they do not let a diver come up in the middle of them
		var off := Vector3(raft.x - pl.global_position.x, 0.0, raft.z - pl.global_position.z)
		if off.length() < 3.2 and pl.global_position.y > -3.0 and _fair(raft + off.normalized()):
			raft += off.normalized() * 0.5 * delta


## Where they go next: to a shoal, now and then past the diver, or on along the coast.
func _choose_ground(pl: Player) -> void:
	prey = null
	depth = _rng.randf_range(-4.8, -2.2)
	var to := Vector3.INF
	var eye := pl.global_position
	var off := Vector3(eye.x - raft.x, 0.0, eye.z - raft.z)
	if pl.submersion > 0.3 and off.length() > 5.0 and off.length() < 40.0 and eye.y > -11.0 and _rng.randf() < 0.45:
		var on := off.normalized()
		to = raft + off + on * _rng.randf_range(6.0, 12.0) + on.cross(Vector3.UP) * _rng.randf_range(-3.0, 3.0)
		depth = clampf(eye.y + _rng.randf_range(-0.6, 0.8), -8.0, -1.0)
	else:
		var best := 36.0
		for s in FishSchool.all:
			if s.multimesh and s.multimesh.mesh.resource_name in PREY:
				var m := s.middle()
				var d := m.distance_to(raft)
				if d < best and m.y > -13.0:
					best = d
					prey = s
					to = Vector3(m.x, 0.0, m.z) + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(3.0, 7.0)
	for i in 16:
		if to != Vector3.INF and _fair(to):
			raft = to
			return
		prey = null
		to = raft + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(9.0, 27.0)


## Whether there is water enough at p and on the way there, not too far from home.
func _fair(p: Vector3) -> bool:
	if Vector2(p.x - position.x, p.z - position.z).length() > RANGE or Camano.edge(p.x, p.z) < 4.0:
		return false
	for f: float in [0.33, 0.66, 1.0]:
		var q := raft.lerp(p, f)
		if Terrain.height_fast(q.x, q.z) > (-3.4 if f == 1.0 else -2.4):
			return false
	return true


## Drops thrown up where one goes through the surface.
func splash(at: Vector3, hard: float) -> void:
	var pl: Player = Game.instance.player if Game.instance else null
	if pl == null or pl.global_position.distance_to(at) > 50.0:
		return
	if _drops.size() < 3:
		_drops.append(AssetFactory.splash())
		add_child(_drops.back())
		_drop = _drops.size() - 1
	else:
		_drop = (_drop + 1) % 3
	var s := _drops[_drop]
	s.global_position = at
	for q: GPUParticles3D in [s, s.get_child(0)]:
		q.amount_ratio = clampf(hard, 0.3, 1.0)
		var m := (q.draw_pass_1 as QuadMesh).material as StandardMaterial3D
		m.albedo_color = Color(Color(0.86, 0.92, 0.95) * lerpf(0.10, 1.0, Game.instance.daylight), m.albedo_color.a)
		q.restart()
	Audio.play_at("splash", at, lerpf(-26.0, -15.0, hard), 32.0, 0.15)
