class_name MarineIguana
extends Node3D
## The marine iguanas of the islet of Camaño, and their day. They spend the night on its lava,
## side by side. In the morning they lie flat across the sun until they are warm; at noon they
## face it with the head up, so as not to get too warm. The large ones go to sea between the
## middle of the morning and the end of the afternoon: down over the lava to the water's edge,
## out along the surface, and down to the algae of the slopes, where they hold on with their
## claws and tear at the rock with the side of the mouth; up for air and down again, three or
## four times, and back ashore to get warm. The small ones only graze at the edge, where the
## waves break. They do not mind a diver, unless he comes within reach.
##
## Nothing of them goes through anything: they walk where the lava is free (_grid), the body
## follows the ground from the snout to the end of the tail (_lie, _sunk), they swim round the
## rocks (_ray), and whoever walks into one is stopped by its body (SeaCreature.FLESH).

enum {BASK, WALK, GRAZE, SWIM, DOWN, UP, AIR}
enum {TO_SUN, TO_BED, TO_SEA, TO_EDGE}         # what a walk is for
const SPEED := 0.62          # m/s, swimming
const STROLL := 0.27         # walking on the lava
const CRAWL := 0.13          # from bite to bite
const PACE := 0.19           # metres of a whole step
const FEET := 0.0644         # metres from its origin down to the ground (tools/blender/fauna_iguana.py, GROUND)
const NOSE := -0.31          # metres from its origin to the snout, and to the end of the tail
const TAIL := 0.84
const SEEN := 75.0
const REACH := 1.0           # metres from the diver at which it makes off
const DEEP := Vector2(-6.2, -1.7)        # where the large ones graze
const EDGE := Vector2(-0.75, -0.22)      # and the small ones
const HIGH := Vector2(0.9, 3.4)          # where they lie in the sun
const CELL := 0.32                       # of _grid (m), which covers LAND
const LAND := Rect2(1264.0, 600.0, 40.0, 32.0)
const WIDE := 0.8                        # and of _sea, which covers SEA
const SEA := Rect2(1257.0, 592.0, 49.6, 44.0)

static var all: Array[MarineIguana] = []
static var _grid: AStarGrid2D             # where one can walk
static var _stone := PackedByteArray()    # 1: something stands on the ground there
static var _sea: AStarGrid2D              # where one can swim along the surface
static var _landings := PackedVector2Array()     # where one gets into the water and out of it
static var _beds: Array[Vector3] = []     # x, z and heading of their places for the night

var state := BASK
var large := true
var vel := Vector3.ZERO
var size := 1.0
var _rng := RandomNumberGenerator.new()
var _body: MeshInstance3D
var _flesh: AnimatableBody3D
var _index := 0
var _at := Vector2.ZERO      # where it stands, or is going to come down
var _yaw := 0.0
var _claim := Vector3.INF    # x, z and heading of the place that is its own
var _t := 0.0                # seconds left of what it is doing
var _clock := 0.0
var _errand := TO_SUN
var _path := PackedVector2Array()
var _step := 0               # of the path
var _stuck := 0.0
var _back := 0.0             # seconds it still walks backwards
var _goal := Vector2.ZERO    # where it swims to
var _shore := Vector2.ZERO   # where it got into the water
var _dives := 0
var _warm := 1.0             # 0 out of the cold water .. 1 warm enough to go again
var _homeward := false
var _bite := 0.0             # seconds left of this bite, of _long
var _long := 1.0
var _side := 1.0             # the side of the mouth it bites with
var _way := 0.0              # metres it still has to crawl
var _veer := 0.0             # and how much it turns on the way (radians per metre)
var _look := 0.0             # seconds it goes on looking at the diver...
var _calm := 0.0             # ...and until it may look again
var _fold := 0.0
var _phase := 0.0
var _amount := 0.4
var _stride := 0.0
var _nod := Vector2.ZERO
var _turn := 0.0
var _dry := 1.0
var _flat := 0.0             # how flat it lies, 0 .. 1
var _drag := Vector2.INF     # where the end of its tail lies
var _tail := Vector2.ZERO    # how it is swung for that: to its right and up (m)
var _line := PackedVector2Array()        # its body seen from above (_outline)
var _lean := 1.0             # how much shorter the slope makes it, seen from above
var _from := Transform3D()   # its last pose in the water, as it comes to stand on the ground
var _ease := 1.0
var _unseen := 99.0          # seconds since it was last near the diver
var _ray := PhysicsRayQueryParameters3D.new()


## All of them: large ones, that dive, and small ones.
static func colony(root: Node3D, seed_v: int, divers: int, small: int) -> void:
	all.clear()
	_chart()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	_make_beds(rng, divers + small)
	for i in divers + small:
		var g := MarineIguana.new()
		g.large = i < divers
		g._rng.seed = rng.randi()
		g.size = rng.randf_range(0.94, 1.14) if g.large else rng.randf_range(0.66, 0.84)
		g._index = i
		if g._find_place(HIGH):
			g._at = Vector2(g._claim.x, g._claim.y)
			g._yaw = g._claim.z
			all.append(g)
			root.add_child(g)
		else:
			g.free()


func _ready() -> void:
	add_to_group("iguanas")
	_body = MeshInstance3D.new()
	_body.mesh = Fauna.mesh("iguana")
	_body.visibility_range_end = SEEN
	_body.scale = Vector3.ONE * size
	_body.set_instance_shader_parameter("dye", Vector3(1.0, 1.0, 1.0) * _rng.randf_range(0.82, 1.2) * Vector3(_rng.randf_range(0.95, 1.12), 1.0, _rng.randf_range(0.88, 1.0)))
	add_child(_body)
	_flesh = SeaCreature.flesh(self, _long_round(0.085 * size, 0.86 * size), Vector3(0.0, 0.0, 0.14 * size))
	_ray.collision_mask = 1 | WorldDecor.LIVING
	_ray.hit_back_faces = false
	_clock = _rng.randf() * 60.0
	_phase = _rng.randf() * TAU
	_t = _rng.randf_range(3.0, 30.0)
	_calm = _rng.randf_range(1.0, 6.0)
	_stand(0.0)


static func _long_round(r: float, l: float) -> Shape3D:
	var pts := PackedVector3Array()
	for z: float in [-0.5, -0.36, 0.30, 0.5]:
		var k := 1.0 if absf(z) < 0.45 else 0.35
		for i in 6:
			pts.append(Vector3(cos(i * TAU / 6.0) * r * k, sin(i * TAU / 6.0) * r * k, z * l))
	var hull := ConvexPolygonShape3D.new()
	hull.points = pts
	return hull


# ----------------------------------------------------------------- the islet

## Charts the islet once: where stones lie, and where an iguana can walk between them.
static func _chart() -> void:
	if _grid:
		return
	var w := int(LAND.size.x / CELL)
	var h := int(LAND.size.y / CELL)
	_stone.resize(w * h)
	for e: Array in Camano.stones():
		var r := float(Seabed.info(e[0]).get("foot", 1.0)) * float(e[2]) + 0.17
		var c: Vector2 = (e[1] as Vector2) - LAND.position
		for j in range(maxi(floori((c.y - r) / CELL), 0), mini(floori((c.y + r) / CELL) + 1, h)):
			for i in range(maxi(floori((c.x - r) / CELL), 0), mini(floori((c.x + r) / CELL) + 1, w)):
				if c.distance_to(Vector2(i + 0.5, j + 0.5) * CELL) < r:
					_stone[j * w + i] = 1
	for bed in Camano.hauls():      # the sea lions' places are theirs
		for j in h:
			for i in w:
				var p := bed.affine_inverse() * Vector3(LAND.position.x + (i + 0.5) * CELL, bed.origin.y, LAND.position.y + (j + 0.5) * CELL)
				if absf(p.x) < (0.62 if p.z < 0.5 else 0.35) and p.z > -0.95 and p.z < 1.4:
					_stone[j * w + i] = 1
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, w, h)
	_grid.cell_size = Vector2.ONE * CELL
	_grid.offset = LAND.position + Vector2.ONE * CELL * 0.5
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for j in h:
		for i in w:
			var p := _grid.offset + Vector2(i, j) * CELL
			var y := Seabed.ground_y(p.x, p.y)
			var steep := maxf(absf(Seabed.ground_y(p.x + 0.3, p.y) - y), absf(Seabed.ground_y(p.x, p.y + 0.3) - y)) / 0.3
			if _stone[j * w + i] == 1 or y < -1.0 or steep > 1.5:
				_grid.set_point_solid(Vector2i(i, j))
			else:
				_grid.set_point_weight_scale(Vector2i(i, j), 1.0 + steep)


## The water round the islet, charted when the first of them wants to swim: by then the rocks
## are there.
static func _chart_sea() -> void:
	_sea = AStarGrid2D.new()
	_sea.region = Rect2i(0, 0, int(SEA.size.x / WIDE), int(SEA.size.y / WIDE))
	_sea.cell_size = Vector2.ONE * WIDE
	_sea.offset = SEA.position + Vector2.ONE * WIDE * 0.5
	_sea.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_sea.update()
	for j in _sea.region.size.y:
		for i in _sea.region.size.x:
			var p := _sea.get_point_position(Vector2i(i, j))
			if Seabed.ground_y(p.x, p.y) > -0.75 or WorldDecor.is_blocked(p.x, p.y, 0.5, -0.4) or _on_stone(p):
				_sea.set_point_solid(Vector2i(i, j))
	_landings.clear()
	for j in _grid.region.size.y:
		for i in _grid.region.size.x:
			var p := _grid.get_point_position(Vector2i(i, j))
			var y := Seabed.ground_y(p.x, p.y)
			if y < -0.36 or y > -0.14 or _grid.is_point_solid(Vector2i(i, j)) \
					or (not _landings.is_empty() and Array(_landings).any(func(q: Vector2) -> bool: return q.distance_to(p) < 0.6)):
				continue
			# straight out of there, down the slope, there has to be open water
			var down := Vector2(Seabed.ground_y(p.x - 0.4, p.y) - Seabed.ground_y(p.x + 0.4, p.y), Seabed.ground_y(p.x, p.y - 0.4) - Seabed.ground_y(p.x, p.y + 0.4)).normalized()
			if _bare(p + down * 0.4) and _bare(p + down * 0.8) and not _sea.is_point_solid(_sea_cell(p + down * 1.3)):
				_landings.append(p)


static func _sea_cell(p: Vector2) -> Vector2i:
	var q := (p - SEA.position) / WIDE
	return Vector2i(clampi(int(q.x), 0, _sea.region.size.x - 1), clampi(int(q.y), 0, _sea.region.size.y - 1))


static func _on_stone(p: Vector2) -> bool:
	if not LAND.has_point(p):
		return false
	var c := _cell(p)
	return _stone[c.y * _grid.region.size.x + c.x] == 1


## How deep a point is in one of the stones, seen from above (m); 0: in none.
static func _depth(p: Vector2) -> float:
	var deep := 0.0
	if _on_stone(p):
		for e: Array in Camano.stones():
			deep = maxf(deep, float(Seabed.info(e[0]).get("foot", 1.0)) * float(e[2]) * 0.85 - p.distance_to(e[1]))
	return deep


## The way along the surface from a to b, either of them open water or a landing; empty: none.
static func _course(a: Vector2, b: Vector2) -> PackedVector2Array:
	var ends: Array[Vector2i] = []
	for p: Vector2 in [a, b]:
		var c := _sea_cell(p)
		if _sea.is_point_solid(c):
			# from a landing, or beside a rock: the nearest open water
			var best := Vector2i(-1, -1)
			var least := INF
			for j in range(-3, 4):
				for i in range(-3, 4):
					var q := c + Vector2i(i, j)
					if _sea.region.has_point(q) and not _sea.is_point_solid(q) and _sea.get_point_position(q).distance_to(p) < least:
						least = _sea.get_point_position(q).distance_to(p)
						best = q
			if best.x < 0:
				return PackedVector2Array()
			c = best
		ends.append(c)
	var way := _sea.get_point_path(ends[0], ends[1])
	if not way.is_empty():
		way.append(b)
	return way


static func _length(way: PackedVector2Array) -> float:
	var l := 0.0
	for i in way.size() - 1:
		l += way[i].distance_to(way[i + 1])
	return l


static func _cell(p: Vector2) -> Vector2i:
	var q := (p - LAND.position) / CELL
	return Vector2i(clampi(int(q.x), 0, _grid.region.size.x - 1), clampi(int(q.y), 0, _grid.region.size.y - 1))


## Whether nothing stands on the ground at p.
static func _bare(p: Vector2) -> bool:
	if not LAND.has_point(p):
		return not WorldDecor.is_blocked(p.x, p.y, 0.25)
	var c := _cell(p)
	return _stone[c.y * _grid.region.size.x + c.x] == 0 and not WorldDecor.is_blocked(p.x, p.y, 0.12, Seabed.ground_y(p.x, p.y) + 0.1)


## Places for n of them to sleep, in groups of three to five that lie side by side.
static func _make_beds(rng: RandomNumberGenerator, n: int) -> void:
	_beds.clear()
	for _i in 700:
		if _beds.size() >= n:
			return
		var c := Camano.ISLET + Vector2(rng.randf_range(-8.0, 9.0), rng.randf_range(-5.0, 5.0))
		var yaw := rng.randf() * TAU
		var side := Vector2(cos(yaw), -sin(yaw))
		var many := mini(rng.randi_range(3, 5), n - _beds.size())
		var got: Array[Vector3] = []
		for k in many:
			var p := c + side * 0.42 * k + Vector2(-sin(yaw), -cos(yaw)) * rng.randf_range(-0.16, 0.16)
			var bed := Vector3(p.x, p.y, yaw + rng.randf_range(-0.13, 0.13))
			var y := Seabed.ground_y(p.x, p.y)
			# with room behind it to get in between its neighbours
			var behind := Vector3(p.x + sin(yaw) * 1.3, p.y + cos(yaw) * 1.3, yaw)
			if y < HIGH.x or y > HIGH.y + 0.3 or not _room(bed, 1.12, 0.06) or not _room(behind, 0.8, 0.14):
				break
			got.append(bed)
		if got.size() >= mini(3, many) and not _beds.any(func(b: Vector3) -> bool: return Vector2(b.x, b.y).distance_to(c) < 2.6):
			_beds.append_array(got)


## Whether the ground is free, and flat to within `rough`, all along a body of size s at a
## place (x, z and heading).
static func _room(place: Vector3, s: float, rough: float) -> bool:
	var f := Vector2(-sin(place.z), -cos(place.z))
	var c := Vector2(place.x, place.y)
	var a := Seabed.ground_y(c.x + f.x * 0.3 * s, c.y + f.y * 0.3 * s)
	var b := Seabed.ground_y(c.x - f.x * 0.8 * s, c.y - f.y * 0.8 * s)
	for k in 7:
		var z := lerpf(NOSE, TAIL, k / 6.0)
		var p := c - f * z * s
		if not _bare(p) or absf(Seabed.ground_y(p.x, p.y) - lerpf(a, b, clampf((z + 0.3) / 1.1, 0.0, 1.0))) > rough:
			return false
	var r := Vector2(-f.y, f.x) * 0.2 * s
	return _bare(c + r) and _bare(c - r) and absf(Seabed.ground_y(c.x + r.x, c.y + r.y) + Seabed.ground_y(c.x - r.x, c.y - r.y) - 2.0 * Seabed.ground_y(c.x, c.y)) < rough * 2.0


## Whether a body at this place would come nearer than `gap` to another of them, where it is
## or where it is going to lie.
func _crowded(place: Vector3, gap: float) -> bool:
	var a := _ends(place, size)
	for g in all:
		if g == self:
			continue
		for q: Vector3 in [Vector3(g._at.x, g._at.y, g._yaw), g._claim]:
			if q.is_finite() and Vector2(q.x - place.x, q.y - place.y).length() < 2.6:
				var b := _ends(q, g.size)
				var near := Geometry2D.get_closest_points_between_segments(a[0], a[1], b[0], b[1])
				if near[0].distance_to(near[1]) < gap:
					return true
	return false


## The snout and the end of the tail of a body at a place.
static func _ends(place: Vector3, s: float) -> PackedVector2Array:
	var f := Vector2(-sin(place.z), -cos(place.z))
	var c := Vector2(place.x, place.y)
	return PackedVector2Array([c - f * NOSE * s, c - f * TAIL * s])


## Finds itself a free place between two heights and takes it (_claim): on the islet, at its
## edge or, below that, on one of its pastures (Camano.PASTURES); no farther than `far` from
## `by`, if that is given. False if there is none.
func _find_place(band: Vector2, by := Vector2.INF, far := 99.0) -> bool:
	for i in 220:
		var p := Camano.ISLET + Vector2(_rng.randf_range(-12.0, 13.0), _rng.randf_range(-8.0, 9.0))
		if band == DEEP:
			var c: Vector3 = Camano.PASTURES[_rng.randi() % Camano.PASTURES.size()]
			p = Vector2(c.x, c.y) + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * (c.z - 0.9)
		elif by != Vector2.INF and far < 6.0:
			p = by + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * far
		if by != Vector2.INF and by.distance_to(p) > far:
			continue
		var y := Seabed.ground_y(p.x, p.y)
		if y < band.x or y > band.y or (band == HIGH and Camano.lava(p.x, p.y) < 0.6):
			continue
		var up := Vector2(Seabed.ground_y(p.x + 0.4, p.y) - Seabed.ground_y(p.x - 0.4, p.y), Seabed.ground_y(p.x, p.y + 0.4) - Seabed.ground_y(p.x, p.y - 0.4))
		if up.length() > (0.95 if band == HIGH else 1.3):
			continue
		# head up the slope, more or less; those in the sun as the hour wants it
		var place := Vector3(p.x, p.y, _to_the_sun() if band == HIGH else atan2(-up.x, -up.y) + _rng.randf_range(-1.1, 1.1))
		if not _room(place, size, 0.045) or _crowded(place, 0.42):
			continue
		_claim = place
		return true
	return false


## The heading the hour asks for: across the sun until it is warm, facing it at noon.
func _to_the_sun() -> float:
	var g := Game.instance
	if g == null:
		return _rng.randf() * TAU
	var noon := smoothstep(0.45, 0.8, g.sun_dir.y)
	return atan2(-g.sun_dir.x, -g.sun_dir.z) + (1.0 - noon) * PI * 0.5 * (1.0 if _index % 2 == 0 else -1.0) + _rng.randf_range(-0.45, 0.45)


## For FaunaTest: where its body is, how thick, and what it is doing.
func spine() -> PackedVector3Array:
	var pts := PackedVector3Array()
	for z: float in [NOSE, 0.0, 0.16, 0.5, TAIL]:
		var k := clampf((z - 0.16) / (TAIL - 0.16), 0.0, 1.0) ** 2
		pts.append(position + basis * Vector3(_tail.x * k, _tail.y * k, z) * size)
	return pts


func girth() -> float:
	return 0.07 * size


func kind_name() -> String:
	return "iguana" if large else "small iguana"


func doing() -> String:
	return ["bask", "walk", "graze", "swim", "down", "up", "air"][state]


# ----------------------------------------------------------------- its day

static func _hour() -> float:
	return Game.instance.time_of_day if Game.instance else 11.0


## Whether it is time for this one to be at sea or on its way: one after the other from the
## middle of the morning, the last of them home before dusk.
func _sea_time() -> bool:
	var h := _hour()
	return h > 8.8 + 0.22 * _index and h < 16.6


static func _bed_time() -> bool:
	var h := _hour()
	return h > 17.6 or h < 6.2


## Where it would be by now, when nobody has been near for a while.
func _catch_up() -> void:
	_drag = Vector2.INF
	_ease = 1.0
	_fold = 0.0
	_homeward = false
	_path.clear()
	state = BASK
	_warm = 1.0
	_dry = 1.0
	_t = _rng.randf_range(2.0, 25.0)
	if _bed_time() and _index < _beds.size():
		_claim = _beds[_index]
	elif _sea_time() and _rng.randf() < 0.62 and _find_place(DEEP if large else EDGE):
		state = GRAZE
		_dry = 0.0
		_warm = 0.0
		_dives = _rng.randi_range(0, 3)
		_t = _rng.randf_range(10.0, 45.0)
		_shore = Vector2(_claim.x, _claim.y)
	elif not _find_place(HIGH):
		_claim = Vector3(_at.x, _at.y, _yaw)
	_at = Vector2(_claim.x, _claim.y)
	_yaw = _claim.z


func _process(delta: float) -> void:
	var g := Game.instance
	if g == null or g.player == null:
		return
	var eye := g.player.camera.global_position
	var to := eye - global_position
	var far := to.length()
	var here := far < SEEN + 5.0
	SeaCreature.wake(_flesh, far < 14.0)
	if not here:
		_unseen += delta
		return
	if _unseen > 12.0:
		_catch_up()
	_unseen = 0.0
	delta = minf(delta, 0.1)
	_clock += delta
	_t -= delta
	_calm -= delta
	var nod := Vector2.ZERO
	var quick := 4.0
	match state:
		BASK:
			nod = _in_the_sun(delta, to, far)
		WALK:
			nod = _walk(delta, g.player.global_position)
		GRAZE:
			nod = _graze(delta, to, far)
			quick = 11.0
		_:
			nod = _swim(delta, to, far)
	if state <= GRAZE:
		_fold = move_toward(_fold, 0.0, 1.8 * delta)
		_stand(delta)
	var wet := Water.wave_height(position.x, position.z) > position.y + 0.02
	_dry = move_toward(_dry, 0.0, delta) if wet else move_toward(_dry, 1.0, delta / 50.0)
	_nod = _nod.lerp(nod, 1.0 - exp(-quick * delta))
	_body.set_instance_shader_parameter("nod", _nod)
	_body.set_instance_shader_parameter("swim_phase", _phase)
	_body.set_instance_shader_parameter("swim_amount", _amount)
	_body.set_instance_shader_parameter("stride", _stride / maxf(_amount, 0.05))
	_body.set_instance_shader_parameter("fold", smoothstep(0.0, 1.0, _fold))
	_body.set_instance_shader_parameter("turn", _turn)
	_body.set_instance_shader_parameter("tail", _tail)
	_body.set_instance_shader_parameter("dry", smoothstep(0.0, 1.0, _dry))


# ----------------------------------------------------------------- on the ground

## How it lies on the ground at _at: its feet on it, its back along it, nothing of its trunk in
## it; _tail makes the end of the tail trail behind over whatever the ground does there.
func _lie(delta: float) -> Transform3D:
	var s := size
	var f := Vector2(-sin(_yaw), -cos(_yaw))
	var r := Vector2(-f.y, f.x)
	var hind := _below(0.13)
	var slope := maxf((_below(-0.13) - hind) / (0.26 * s), (_below(NOSE) - hind) / ((0.13 - NOSE) * s))
	var fwd := Vector3(f.x, slope, f.y).normalized()
	var up := Vector3(r.x, (_below(0.0, 0.14) - _below(0.0, -0.14)) / (0.28 * s), r.y).cross(fwd).normalized()
	var b := Basis(fwd.cross(up), up, -fwd)
	var p := Vector3(_at.x, hind + slope * 0.13 * s, _at.y) + up * (FEET - 0.018 * _flat) * s
	var rise := 0.0
	for z: float in [NOSE, -0.13, 0.0, 0.32]:
		var q := p + b.z * z * s
		rise = maxf(rise, Seabed.ground_y(q.x, q.z) + (FEET - 0.018) * s - q.y)
	p.y += rise
	_lean = sqrt(maxf(1.0 - b.z.y * b.z.y, 0.2))
	if _drag == Vector2.INF:
		_drag = _at - f * TAIL * _lean * s + r * _rng.randf_range(-0.2, 0.2) * s
	var want := Vector2(_trail(_at, _yaw), -0.22)
	_line = _outline(_at, _yaw, want.x)
	_drag = _line[4]
	for z: float in [0.42, 0.54, 0.69, TAIL, TAIL]:
		var k := ((z - 0.16) / (TAIL - 0.16)) ** 2
		var q := p + (b.z * z + b.x * want.x * k + b.y * want.y * k) * s
		want.y = maxf(want.y, want.y + (Seabed.ground_y(q.x, q.z) + 0.045 * s - q.y) / (k * s * b.y.y))
	want.y = minf(want.y, 0.62)
	_tail = want if delta <= 0.0 else _tail.lerp(want, 1.0 - exp(-14.0 * delta))
	if _ease >= 1.0:
		_tail.y = maxf(_tail.y, want.y)       # it sinks slowly, but it never lags behind a rise
	return Transform3D(b, p)


## How far to its right the end of its tail lies when it stands at `at` (at size 1): pulled
## along like a trailer, round the stones and not through them.
func _trail(at: Vector2, yaw: float) -> float:
	var back := Vector2(sin(yaw), cos(yaw))
	var off := (_drag - at) / size - back * 0.16 * _lean
	var swing := clampf(atan2(off.dot(Vector2(back.y, -back.x)), maxf(off.dot(back) / _lean, 0.05)), -0.56, 0.56)
	var best := tan(swing)
	var least := INF
	for k in 13:
		var a := swing + 0.11 * ((k + 1) / 2) * (1.0 if k % 2 == 0 else -1.0)
		if absf(a) > 0.66:
			continue
		var line := _outline(at, yaw, tan(a) * (TAIL - 0.16))
		var deep := _in_stone(line)
		if deep < least:
			least = deep
			best = tan(a)
			if deep <= 0.0:
				break
	return best * (TAIL - 0.16)


## Its body seen from above at that place, its tail swung that far: snout, hips, tail.
func _outline(at: Vector2, yaw: float, tail: float) -> PackedVector2Array:
	var back := Vector2(sin(yaw), cos(yaw)) * size
	var right := Vector2(back.y, -back.x) * tail
	back *= _lean
	return PackedVector2Array([at + back * NOSE, at + back * 0.16, at + back * 0.44 + right * 0.17, at + back * 0.66 + right * 0.54, at + back * TAIL + right])


## How deep its tail is in a stone.
static func _in_stone(line: PackedVector2Array) -> float:
	return maxf(_depth(line[2]), maxf(_depth(line[3]), _depth(line[4])))


## How near two such lines come to each other.
static func _gap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var least := INF
	for i in a.size() - 1:
		for j in b.size() - 1:
			var q := Geometry2D.get_closest_points_between_segments(a[i], a[i + 1], b[j], b[j + 1])
			least = minf(least, q[0].distance_squared_to(q[1]))
	return sqrt(least)


## Whether a step to there would bring any part of it too near another iguana, or nearer
## still, or its tail into a stone or over to its other side.
func _brushes(at: Vector2, yaw: float) -> bool:
	var line := _outline(at, yaw, _trail(at, yaw))
	var deep := _in_stone(line)
	if line[4].distance_to(_line[4]) > 0.16 or (deep > 0.0 and deep > _in_stone(_line) + 0.0005):
		return true
	for g in all:
		if g == self or g.state > GRAZE or g._line.is_empty() or g._at.distance_to(at) > 2.2:
			continue
		var gap := _gap(line, g._line)
		if gap < 0.13 * (size + g.size) and gap < _gap(_line, g._line):
			return true
	return false


## The ground under the point of its body z behind and x to the right of its middle.
func _below(z: float, x := 0.0) -> float:
	var f := Vector2(-sin(_yaw), -cos(_yaw)) * size
	return Seabed.ground_y(_at.x - f.x * z - f.y * x, _at.y - f.y * z + f.x * x)


func _stand(delta: float) -> void:
	var xf := _lie(delta)
	if _ease < 1.0:
		_ease = move_toward(_ease, 1.0, 1.5 * delta)
		var k := smoothstep(0.0, 1.0, _ease)
		xf = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(xf.basis.get_rotation_quaternion(), k)), _from.origin.lerp(xf.origin, k))
		xf.origin.y += _sunk(xf.origin, xf.basis, 0.02)
	position = xf.origin
	basis = xf.basis
	if state == GRAZE:
		# the swell pulls at it
		var swell := sin(_clock * 1.15 - _at.x * 0.21 - _at.y * 0.13)
		basis = basis * Basis(Vector3.BACK, 0.035 * swell) * Basis(Vector3.UP, 0.022 * swell)
	vel = Vector3.ZERO


## In the sun it hardly moves: a slow look round, now and then the sneeze that rids it of the
## salt; as the sun climbs it turns to it and lifts its head. It sleeps with its chin down.
func _in_the_sun(delta: float, to: Vector3, far: float) -> Vector2:
	var night := _bed_time()
	_warm = minf(_warm + delta / 45.0, 1.0)
	_stride = move_toward(_stride, 0.0, 4.0 * delta)
	_amount = lerpf(_amount, 0.42, 1.0 - exp(-1.0 * delta))
	_turn = lerpf(_turn, 0.0, 1.0 - exp(-1.0 * delta))
	var noon := 0.0 if night or Game.instance == null else smoothstep(0.35, 0.85, Game.instance.sun_dir.y)
	_flat = lerpf(_flat, 1.0 - noon, 1.0 - exp(-0.8 * delta))
	if _t <= 0.0:
		_t = _rng.randf_range(4.0, 14.0)
		_veer = _rng.randf_range(-0.55, 0.55) * (0.15 if night else 1.0)
		_way = _rng.randf_range(0.05, 0.20) + 0.20 * noon
		_bite = 0.45 if not night and _rng.randf() < 0.25 else 0.0
		_errands(night)
		if state != BASK:
			return Vector2.ZERO
	if not night and _calm <= 0.0 and Vector2(to.x, to.z).length() < REACH + 0.1 and absf(to.y) < 2.4:
		# too near: it gets up and goes and lies down somewhere else
		_calm = 6.0
		var off := _at - Vector2(to.x, to.z).normalized() * 2.6
		if _find_place(HIGH, off, 1.9) or _find_place(HIGH, _at, 5.0):
			_set_out(Vector2(_claim.x, _claim.y), TO_SUN)
	_bite = maxf(_bite - delta, 0.0)
	if night:
		return Vector2(-0.10 + 0.012 * sin(_clock * 1.4), _veer)
	if far < 3.6:
		var o := basis.inverse() * to
		return Vector2(clampf(atan2(o.y, Vector2(o.x, o.z).length()), 0.0, 0.42), clampf(atan2(-o.x, -o.z), -0.62, 0.62))
	return Vector2(_way - 0.5 * sin(_bite / 0.45 * PI), _veer)


## What it gets up for.
func _errands(night: bool) -> void:
	var c := Vector2(_claim.x, _claim.y)
	if night:
		if _index < _beds.size() and c.distance_to(Vector2(_beds[_index].x, _beds[_index].y)) > 0.1:
			_claim = _beds[_index]
			_set_out(Vector2(_claim.x, _claim.y), TO_BED)
		return
	if _sea_time() and _warm >= 1.0 and _rng.randf() < 0.6:
		if not large:
			if _find_place(EDGE, c, 13.0):
				_set_out(Vector2(_claim.x, _claim.y), TO_EDGE)
		elif _way_to_sea():
			_dives = _rng.randi_range(2, 3)
		return
	# off its bed in the morning, and round with the sun
	if absf(angle_difference(_yaw, _to_the_sun())) > 1.15 and _rng.randf() < 0.5 and _find_place(HIGH, _at, 4.0):
		_set_out(Vector2(_claim.x, _claim.y), TO_SUN)


## Picks a pasture, and the place on the shore from which to swim there.
func _way_to_sea() -> bool:
	if _sea == null:
		_chart_sea()
	var c: Vector3 = Camano.PASTURES[_rng.randi() % Camano.PASTURES.size()]
	_goal = Vector2(c.x, c.y) + Vector2.from_angle(_rng.randf() * TAU) * c.z * 0.5
	var near := Array(_landings)
	near.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(_goal) + 0.6 * a.distance_to(_at) < b.distance_to(_goal) + 0.6 * b.distance_to(_at))
	for i in mini(near.size(), 24):
		if i % 4 == 0 and not _course(near[i], _goal).is_empty() and _set_out(near[i], TO_SEA):
			_shore = near[i]
			return true
	return false


## Sets out over the free lava to p; false when there is no way there. To the place it is
## going to lie at it comes from behind, and from among others it leaves straight ahead.
func _set_out(p: Vector2, errand: int) -> bool:
	var f := Vector2(-sin(_yaw), -cos(_yaw))
	var from := _at
	if state == BASK and _crowded(Vector3(_at.x, _at.y, _yaw), 0.6):
		for d: float in [1.1, 0.8, 0.5]:
			if _bare(_at + f * d) and _bare(_at + f * (d + 0.3)) and not _grid.is_point_solid(_cell(_at + f * d)) \
					and not all.any(func(g: MarineIguana) -> bool: return g != self and g.state <= GRAZE and not g._line.is_empty() and _gap(PackedVector2Array([_at + f * 0.3, _at + f * (d + 0.3)]), g._line) < 0.3):
				from = _at + f * d
				break
	var to := p
	if errand != TO_SEA and p.distance_to(Vector2(_claim.x, _claim.y)) < 0.01:
		var g := Vector2(-sin(_claim.z), -cos(_claim.z))
		for d: float in [1.35, 0.9, 0.6]:
			if (errand == TO_BED or d < 1.0) and _bare(p - g * d) and _bare(p - g * (d - 0.3)) and not _grid.is_point_solid(_cell(p - g * d)):
				to = p - g * d
				break
	# round the others, as they lie: not over them, and close by them only if there is no other way
	var lying := {}
	for g in all:
		if g == self or g.state > GRAZE or g._line.is_empty() or g._at.distance_to(_at) > 14.0:
			continue
		var c := _cell(g._line[1])
		for j in range(-4, 5):
			for i in range(-4, 5):
				var q := c + Vector2i(i, j)
				if not _grid.region.has_point(q) or _grid.is_point_solid(q):
					continue
				var o := _grid.get_point_position(q)
				var gap := _gap(PackedVector2Array([o, o]), g._line)
				if gap < 0.52:
					if not lying.has(q):
						lying[q] = _grid.get_point_weight_scale(q)
					_grid.set_point_weight_scale(q, maxf(_grid.get_point_weight_scale(q), 60.0 if gap < 0.27 else 7.0))
	var a := _cell(from)
	var b := _cell(to)
	for q: Vector2i in [a, b]:
		_grid.set_point_solid(q, false)
	_path = _grid.get_point_path(a, b)
	for q: Vector2i in lying:
		_grid.set_point_weight_scale(q, lying[q])
	for q: Vector2i in [a, b]:
		if _stone[q.y * _grid.region.size.x + q.x] == 1:
			_grid.set_point_solid(q)
	if _path.is_empty():
		_claim = Vector3(_at.x, _at.y, _yaw)
		return false
	if from != _at:
		_path.insert(0, _at)
	if to != p:
		_path.append(p)
	elif _path.size() < 2:
		_path = PackedVector2Array([_at, p])
	else:
		_path[_path.size() - 1] = p
	_errand = errand
	_step = 1
	_stuck = 0.0
	if state != WALK:
		_t = 90.0
	state = WALK
	return true


## Over the lava, step by step along its path; at its end it turns to lie as it wants to.
func _walk(delta: float, diver: Vector3) -> Vector2:
	_flat = lerpf(_flat, 0.0, 1.0 - exp(-5.0 * delta))
	_turn = lerpf(_turn, 0.0, 1.0 - exp(-2.0 * delta))
	_amount = lerpf(_amount, 0.55, 1.0 - exp(-3.0 * delta))
	if _errand == TO_SEA and _afloat(0.20):
		_enter_water()
		return Vector2.ZERO
	while _step < _path.size() - 1 and _at.distance_to(_path[_step]) < 0.34:
		_step += 1
	var end := _path[_path.size() - 1]
	var left := _at.distance_to(end)
	var last := _step >= _path.size() - 1
	var want := _yaw
	var go := 0.0
	if not last or left > 0.05:
		var aim := _path[_step] - _at
		want = atan2(-aim.x, -aim.y)
		go = STROLL * lerpf(0.75, 1.0, size) * maxf(cos(angle_difference(_yaw, want)), 0.0) ** 2
		if last:
			go = minf(go, left * 2.5 + 0.02)
	elif _errand == TO_SEA:
		# at the brink: the next wave takes it
		_stride = move_toward(_stride, 0.0, 4.0 * delta)
		if _t < 60.0 and _afloat(0.05):
			_enter_water()
		return Vector2(0.1, 0.0)
	else:
		want = _claim.z
		if absf(angle_difference(_yaw, want)) < 0.05:
			_arrive()
			return Vector2.ZERO
	# not through the diver, nor through another that has come this way
	var f := Vector2(-sin(_yaw), -cos(_yaw))
	var barred := _barred(f, diver)
	if barred and not last:
		# farther on its way may lead past: straight there
		for s in range(_step, mini(_step + 6, _path.size())):
			var o := _path[s] - _at
			if o.length() > 0.2 and not _barred(o.normalized(), diver) and _bare(_at + o * 0.33) and _bare(_at + o * 0.66):
				_step = s
				want = atan2(-o.x, -o.y)
				break
	if barred and absf(angle_difference(_yaw, want)) < 0.2 and _back <= 0.0:
		_stuck += delta
		if _stuck > 1.2 + 0.2 * _index:       # it backs off a little and looks for another way
			_stuck = 0.0
			_back = 1.6
	var lean := sqrt(maxf(1.0 - basis.z.y * basis.z.y, 0.3))       # up and down a slope it gets on more slowly
	go *= lean
	if barred:
		go = 0.0
	if _back > 0.0:
		_back -= delta
		want = _yaw
		go = -STROLL * 0.4
		if _back <= 0.0 and not _set_out(end, _errand):
			_give_up()
			return Vector2.ZERO
	var yaw := rotate_toward(_yaw, want, 1.5 * delta)
	var at := _at + Vector2(-sin(yaw), -cos(yaw)) * go * delta
	if go < 0.0 and (_brushes(at, yaw) or not _bare(at - f * 0.3 * size)):
		at = _at
	elif _brushes(at, yaw):
		# no room to turn: straight on until there is, or a little back
		yaw = _yaw
		at = _at + f * STROLL * 0.6 * delta
		if _brushes(at, yaw) or not _bare(at + f * 0.45 * size):
			at = _at - f * STROLL * 0.35 * delta
			if _brushes(at, yaw) or not _bare(at - f * 0.3 * size):
				at = _at
		_stuck += delta
		if _stuck > 9.0:
			_give_up()
	elif not barred:
		_stuck = maxf(_stuck - delta, 0.0)
	var moved := at.distance_to(_at) / lean + absf(angle_difference(yaw, _yaw)) * 0.16 * size
	_yaw = yaw
	_at = at
	_phase += TAU * moved / (PACE * size)
	_stride = move_toward(_stride, 1.0 if moved > 0.02 * delta else 0.0, 5.0 * delta)
	if _t <= 0.0:
		_give_up()
	return Vector2(0.18 if barred else 0.14 + 0.03 * sin(_phase), 0.10 * sin(_phase * 0.5) * _stride)


## Whether somebody stands or lies where the direction f would take it. Who walks gives way to
## who lies, and of two that walk the one that is behind the other.
func _barred(f: Vector2, diver: Vector3) -> bool:
	var ahead := _at + f * 0.62 * size
	if ahead.distance_to(Vector2(diver.x, diver.z)) < 0.62 and absf(diver.y - position.y) < 1.6:
		return true
	for g in all:
		if g == self or g.state > GRAZE or g._line.is_empty() or g._at.distance_to(_at) > 2.4:
			continue
		if _gap(PackedVector2Array([_at + f * 0.1 * size, ahead]), g._line) < 0.27 \
				and (g.state != WALK or g._stuck > 0.0 or (g._at - _at).dot(f) > (_at - g._at).dot(Vector2(-sin(g._yaw), -cos(g._yaw)))):
			return true
	return false


## There is no getting there: it lies down where it is.
func _give_up() -> void:
	_claim = Vector3(_at.x, _at.y, _yaw)
	state = BASK
	_t = _rng.randf_range(3.0, 8.0)


func _arrive() -> void:
	_path.clear()
	_at = Vector2(_claim.x, _claim.y)
	if _errand == TO_EDGE:
		state = GRAZE
		_t = _rng.randf_range(40.0, 80.0)
		_bite = 0.0
		_way = 0.0
	else:
		state = BASK
		_t = _rng.randf_range(6.0, 16.0)


## Whether the water lifts it, `deep` metres over the ground at least.
func _afloat(deep: float) -> bool:
	return Water.wave_height(_at.x, _at.y) - Seabed.ground_y(_at.x, _at.y) > deep + 0.10 * size


## The bites, the steps between them and the looks at whoever comes near.
func _graze(delta: float, to: Vector3, far: float) -> Vector2:
	var edge := Seabed.ground_y(_at.x, _at.y) > -1.0
	var swell := sin(_clock * 1.15 - _at.x * 0.21 - _at.y * 0.13)
	_flat = lerpf(_flat, 0.0, 1.0 - exp(-3.0 * delta))
	_turn = lerpf(_turn, 0.75 * swell, 1.0 - exp(-2.0 * delta))
	if far < REACH or _t <= 0.0:
		_done_here(to, edge)
		return Vector2.ZERO
	var nod := Vector2(-0.12, 0.0)
	if _way > 0.0:
		var step := minf(CRAWL * delta, _way)
		_way -= step
		var yaw := _yaw + _veer * step
		var p := _at + Vector2(-sin(yaw), -cos(yaw)) * step
		var y := Seabed.ground_y(p.x, p.y)
		var band := EDGE if edge else DEEP
		var place := Vector3(p.x, p.y, yaw)
		if y < band.x - 0.2 or y > band.y + 0.1 or (not edge and not Camano.cropped(p.x, p.y, -0.6)) or not _room(place, size, 0.12) or _crowded(place, 0.36):
			_way = 0.0
			_veer = -_veer
		else:
			_at = p
			_yaw = yaw
			_claim = place
		_phase += TAU * step / (PACE * size)
		_stride = move_toward(_stride, 1.0, 5.0 * delta)
	else:
		_stride = move_toward(_stride, 0.0, 5.0 * delta)
		_phase += 0.5 * delta
		_bite -= delta
		if _bite <= 0.0:
			_long = _rng.randf_range(1.5, 2.7)
			_bite = _long
			_side = 1.0 if _rng.randf() < 0.5 else -1.0
			if _rng.randf() < 0.30:
				_way = _rng.randf_range(0.10, 0.45)
				_veer = _rng.randf_range(-3.0, 3.0)
		var k := 1.0 - _bite / _long
		if k < 0.24:                       # down to the rock, cheek first
			nod = Vector2(-0.50, 0.26 * _side)
		elif k < 0.44:                     # it tears
			nod = Vector2(-0.44 + 0.06 * sin(_clock * 31.0), 0.26 * _side * cos((k - 0.24) / 0.20 * PI))
		else:                              # and chews
			nod = Vector2(-0.20 + 0.035 * sin(_clock * 10.0), 0.05 * _side)
			if _calm <= 0.0 and far < 4.5:
				_look = _rng.randf_range(1.4, 3.0)
				_calm = _look + _rng.randf_range(3.0, 8.0)
			if _look > 0.0:
				_look -= delta
				_bite += delta                # it stops chewing
				var o := basis.inverse() * to
				nod = Vector2(clampf(atan2(o.y, Vector2(o.x, o.z).length()), -0.2, 0.42), clampf(atan2(-o.x, -o.z), -0.62, 0.62))
	_amount = lerpf(_amount, 0.42, 1.0 - exp(-3.0 * delta))
	return nod


## Enough of this place: those at the edge go back up the lava, the others let go of the rock
## and swim up to the air, away from the islet and the diver.
func _done_here(to: Vector3, edge: bool) -> void:
	_warm = 0.0
	if edge:
		if _find_place(HIGH, _at, 15.0) and _set_out(Vector2(_claim.x, _claim.y), TO_SUN):
			return
		_t = 6.0
		return
	state = UP
	var out := Vector2(_at.x - Camano.ISLET.x, _at.y - Camano.ISLET.y).normalized()
	if to.length() < 4.0:
		out = (out - Vector2(to.x, to.z).normalized() * 1.2).normalized()
	_goal = _at + out.rotated(_rng.randf_range(-0.5, 0.5)) * (-position.y * 0.9 + 2.0)
	vel = basis.y * 0.5
	_claim = Vector3.INF
	_t = 30.0


# ----------------------------------------------------------------- in the water

func _enter_water() -> void:
	state = SWIM
	_homeward = false
	_claim = Vector3.INF
	_path = _course(_at, _goal)
	_step = 0
	vel = -basis.z * STROLL
	_t = 90.0


## Homeward along the surface: to the landing that is nearest by water.
func _head_home() -> void:
	if _sea == null:
		_chart_sea()
	state = SWIM
	_homeward = true
	_at = Vector2(position.x, position.z)
	_t = 60.0
	var near := Array(_landings)
	near.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(_at) < b.distance_squared_to(_at))
	_path.clear()
	var least := INF
	for i in range(0, mini(near.size(), 40), 5):
		var way := _course(_at, near[i])
		if not way.is_empty() and _length(way) < least:
			least = _length(way)
			_path = way
			_shore = near[i]
	_step = 0


## Back on its feet: the pose it had in the water goes over into the one on the ground.
func _touch_down(as_state: int) -> void:
	_from = Transform3D(basis.orthonormalized(), position)
	_ease = 0.0
	_drag = Vector2.INF
	_tail = Vector2.ZERO
	state = as_state


## How much a body that lies along b at p has to rise for no part of it to be nearer than m
## to the ground.
func _sunk(p: Vector3, b: Basis, m: float) -> float:
	var most := 0.0
	for z: float in [NOSE, 0.0, 0.42, TAIL]:
		var q := p + b.z * z * size
		most = maxf(most, Seabed.ground_y(q.x, q.z) + m - q.y)
	return most


func _swim(delta: float, to: Vector3, far: float) -> Vector2:
	var p := position
	var nod := Vector2.ZERO
	var want := Vector3.ZERO
	var top := Water.wave_height(p.x, p.z) - 0.045 * size
	var landing := 0.0
	var spot := Vector3.INF      # where it is coming down
	_tail = _tail.lerp(Vector2.ZERO, 1.0 - exp(-4.0 * delta))
	match state:
		SWIM:
			# along the surface, with the head out: to its pasture, or home
			while _step < _path.size() - 1 and _path[_step].distance_to(Vector2(p.x, p.z)) < 0.8:
				_step += 1
			var off := (_shore if _homeward else _goal) - Vector2(p.x, p.z)
			var d := off.length()
			if _step < _path.size():
				off = _path[_step] - Vector2(p.x, p.z)
			want = Vector3(off.x, 0.0, off.y).normalized() * SPEED * 0.8 + Vector3.UP * (top - p.y) * 3.0
			nod = Vector2(0.24, 0.10 * sin(_clock * 0.6))
			if _homeward:
				_at = Vector2(p.x, p.z)
				if d < 2.0:
					spot = Vector3(_shore.x, Seabed.ground_y(_shore.x, _shore.y), _shore.y)
				if d < 2.5 and not _afloat(0.07):
					_yaw = atan2(basis.z.x, basis.z.z)
					if _find_place(HIGH, _at, 14.0) and _set_out(Vector2(_claim.x, _claim.y), TO_SUN):
						_touch_down(WALK)
					elif _t < 0.0:
						_claim = Vector3(_at.x, _at.y, _yaw)
						_touch_down(BASK)
				elif _t <= 0.0:
					_head_home()
			elif d < 1.2 or _t <= 0.0:
				state = AIR
				_t = _rng.randf_range(2.0, 5.0)
		UP:
			want = (Vector3(_goal.x, top + 0.25, _goal.y) - p).normalized() * SPEED
			if p.y > top - 0.08:
				state = AIR
				_t = _rng.randf_range(7.0, 14.0)
				_dives -= 1
		AIR:
			# it lies at the surface and breathes
			want = -basis.z * 0.10 + Vector3.UP * (top - p.y) * 3.0
			nod = Vector2(0.24, 0.12 * sin(_clock * 0.6))
			if _t <= 0.0:
				_at = Vector2(p.x, p.z)
				if _dives < 0 or _hour() > 17.0 or _hour() < 7.0:
					_head_home()
				elif _find_place(DEEP, _at, 6.5) or _find_place(DEEP, _at, 14.0):
					_at = Vector2(_claim.x, _claim.y)
					_yaw = _claim.z
					state = DOWN
					_t = 40.0
				else:
					_t = 3.0
		DOWN:
			var lie := _lie(0.0)
			_tail = Vector2.ZERO
			var d := p.distance_to(lie.origin)
			# down onto the place, a little from over it
			spot = lie.origin
			var over := spot + lie.basis.y * clampf(d * 0.3, 0.0, 0.4)
			want = (over - p).normalized() * SPEED * clampf(d * 0.9, 0.22, 1.0)
			landing = 1.0 - smoothstep(0.25, 0.95, d)
			if _t <= 0.0:                      # it cannot get there
				_done_here(to, false)
			elif d < 0.09:
				_touch_down(GRAZE)
				_t = _rng.randf_range(35.0, 75.0)
				_bite = 0.0
				_way = 0.0
				return nod
	if far < 1.9 and landing < 0.5:
		want -= to / maxf(far, 0.1) * SPEED * 1.5 * (1.0 - far / 1.9)
	# round whatever stands in its way
	var ahead := (want + vel).normalized()
	var space := get_world_3d().direct_space_state
	if landing < 0.4 and ahead != Vector3.ZERO:
		_ray.from = p
		_ray.to = p + ahead * (0.95 * size + vel.length() * 0.8)
		var hit := space.intersect_ray(_ray)
		if not hit.is_empty() and spot.distance_to(hit["position"]) > 1.2:
			var n: Vector3 = hit["normal"]
			want = (want.slide(n) + n * SPEED * 0.55).limit_length(SPEED)
	vel = vel.lerp(want, 1.0 - exp(-(2.2 + 5.0 * landing) * delta))
	var on := p + vel * delta
	if landing < 0.4:
		on = WorldDecor.push_out_of_rocks(on, 0.30)
		# the snout goes first: never into a face, nor the flank along it
		var way := on - p
		if way.length_squared() > 0.0000001:
			var d := way.normalized()
			_ray.from = p
			_ray.to = on + d * 0.36 * size
			var hit := space.intersect_ray(_ray)
			if not hit.is_empty() and spot.distance_to(hit["position"]) > 1.2:
				var n: Vector3 = hit["normal"]
				on = p + way.slide(n) + n * 0.25 * delta
				vel = vel.slide(n)
	if on.y > top:
		on.y = top
		vel.y = minf(vel.y, 0.0)
	var speed := vel.length()
	_fold = move_toward(_fold, 1.0 - smoothstep(0.15, 0.75, landing), 2.0 * delta)
	_stride = 0.0
	_phase += delta * (3.0 + 6.0 * speed / SPEED)
	_amount = lerpf(_amount, 0.45 + 0.75 * clampf(speed / SPEED, 0.0, 1.0), 1.0 - exp(-3.0 * delta))
	_turn = lerpf(_turn, 0.0, 1.0 - exp(-2.0 * delta))
	if speed > 0.03:
		var fwd := vel / speed
		if state == AIR or state == SWIM:
			fwd.y = 0.10
		fwd.y = clampf(fwd.y, -0.8, 0.85 if state == UP else 0.35)
		var b := Basis.looking_at(fwd.normalized(), Vector3.UP)
		if landing > 0.0:
			b = Basis(b.get_rotation_quaternion().slerp(_lie(0.0).basis.get_rotation_quaternion(), landing))
			_tail = Vector2.ZERO
		# hard by the rock it has just let go of it turns only slowly
		var free := smoothstep(0.10, 0.5, on.y - Seabed.ground_y(on.x, on.z)) if state == UP else 1.0
		basis = Basis(basis.orthonormalized().get_rotation_quaternion().slerp(b.get_rotation_quaternion(), 1.0 - exp(-(2.6 * free + 3.0 * landing) * delta)))
	on.y += _sunk(on, basis, lerpf(0.09, 0.02, landing) * size)
	position = on
	return nod
