class_name CaveShark
extends Node3D
## A whitetip reef shark of a sea cave (WorldDecor._resting_sharks, CaveLife). By day it lies
## on the sand of the cave, breathing, for minutes on end; at night, when it hunts, it is out
## most of the time. Then, or as soon as the diver comes close, it lifts off, swims out along
## the middle of the cave (Formations.SHELTERS "way", Caves), goes round in the open water
## before the mouth and comes back to its place. One does not swim through it.

const WAKE := 2.7          # metres from the diver
const SPEED := 1.35
const LOOP := 4.2          # radius of its rounds outside (m)
const TRUNK := [-0.62, 0.62, 0.105]    # its solid part: from z to z, how thick (SeaCreature.trunk)

var _bed := Transform3D()
var _out := Curve3D.new()      # from its bed to the round
var _round := Curve3D.new()    # closed, before the mouth
var _home := Curve3D.new()     # from the far side of the round back to its bed
var _mesh: MeshInstance3D
var _flesh: AnimatableBody3D
var _size := 1.0
var _leg := 0                  # 0 lying, 1 on its way out, 2 going round, 3 on its way back
var _s := 0.0                  # metres along the leg
var _wait := 0.0               # seconds to lie still, or rounds left to swim
var _speed := 0.0
var _phase := 0.0
var _turn := 0.0
var _rng := RandomNumberGenerator.new()
var _left := false


## way: the middle of the cave from the open water inwards, in the world; [] when the
## shark never leaves its place. hub: the middle and the radius of the round it swims at
## the end of the way; without one, a round to one side of it.
func setup(mesh: Mesh, bed: Transform3D, way: Array, rng_seed: int, cruising := false, hub := Vector4.ZERO) -> void:
	_rng.seed = rng_seed
	_bed = bed.orthonormalized()
	_wait = _pause() * _rng.randf()
	_size = bed.basis.get_scale().x
	_mesh = MeshInstance3D.new()
	_mesh.mesh = mesh
	_mesh.scale = Vector3.ONE * _size
	_flesh = SeaCreature.flesh(self, SeaCreature.trunk(TRUNK[0] * _size, TRUNK[1] * _size, TRUNK[2] * _size))
	add_to_group("cave_sharks")
	_mesh.visibility_range_end = 55.0
	_mesh.custom_aabb = AABB(Vector3(-1.0, -0.6, -1.3), Vector3(2.0, 1.2, 2.6))
	add_child(_mesh)
	position = _bed.origin
	basis = _bed.basis
	chart(way, cruising, hub)


## Lays out its way from the bed to its round and back. Before a ledge in the open there are
## several to try (`other` 0 .. 7: to one side or the other, wider or closer, higher up).
func chart(way: Array, cruising := false, hub := Vector4.ZERO, other := 0) -> void:
	for curve: Curve3D in [_out, _round, _home]:
		curve.clear_points()
	_leg = 0
	position = _bed.origin
	basis = _bed.basis
	if way.size() < 2:
		return
	var nose := -_bed.basis.z
	var pts: Array[Vector3] = [_bed.origin, _bed.origin + nose * 0.9 + Vector3.UP * 0.45]
	var back: Array[Vector3] = [_bed.origin, _bed.origin - nose * 0.9 + Vector3.UP * 0.45]
	for i in range(way.size() - 1, -1, -1):
		var q: Vector3 = way[i]
		# the inner rooms it has already left behind are not on its way
		if i > 0 and pts[1].distance_to(way[i - 1]) < q.distance_to(way[i - 1]) + 0.8:
			continue
		var stray := 0.4 if hub.w <= 0.0 else 0.15
		pts.append(q + Vector3(_rng.randf_range(-stray, stray), _rng.randf_range(-0.2, 0.3), _rng.randf_range(-stray, stray)))
		if i > 0:
			back.append(q)
	var gate: Vector3 = pts[pts.size() - 1]
	var ahead := gate - (way[1] as Vector3)
	ahead.y = 0.0
	ahead = ahead.normalized()
	if other % 2 == 0:
		_left = _rng.randf() < 0.5
	var side := ahead.cross(Vector3.UP) * (1.0 if _left == (other % 2 == 0) else -1.0)
	var loop: float = [LOOP, LOOP, 3.0, 2.6][other / 2]
	var c := gate + ahead * 2.5 + side * loop + Vector3.UP * float([0.0, 2.0, 0.6, 3.0][other / 2])
	if hub.w > 0.0:
		# round the middle of the hall: it joins where the round goes on the way it comes
		c = Vector3(hub.x, hub.y, hub.z)
		loop = hub.w
		var u := gate - c
		u.y = 0.0
		var far := u.length()
		u = u.normalized() if far > 0.1 else -ahead
		if far > loop + 0.2:
			u = u.rotated(Vector3.UP, acos(loop / far) * (1.0 if _rng.randf() < 0.5 else -1.0))
		side = -u
		var on := (c + u * loop - gate)
		ahead = side.cross(Vector3.UP)
		if ahead.dot(on) < 0.0:
			ahead = -ahead
	# the round starts tangent to the way out
	pts.append(c - side * loop)
	_smooth(_out, pts, ahead)
	back.append(gate if hub.w > 0.0 else gate.lerp(way[1], 0.6))
	back.append(c + side * loop)
	back.reverse()
	_smooth(_home, back, nose, -ahead)
	var ring: Array[Vector3] = []
	for k in 13:
		var a := k * TAU / 12.0
		ring.append(c - side * cos(a) * loop + ahead * sin(a) * loop * (1.25 if hub.w <= 0.0 else 1.0) + Vector3.UP * (0.7 * sin(a) + 0.35 * sin(a * 2.0)) * (loop / LOOP))
	_smooth(_round, ring, ahead, ahead)
	if cruising:
		_leg = 2
		_s = _rng.randf() * _round.get_baked_length()
		_wait = _rng.randi_range(3, 7)
		position = _round.sample_baked(_s, true)
		basis = Basis.looking_at((_round.sample_baked(fposmod(_s + 0.7, _round.get_baked_length()), true) - position).normalized(), Vector3.UP)


## Points about a metre apart along each part of its way, but for the first ones over its bed.
func legs() -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	for leg: Array in [[_out, 1.1, 0.0], [_round, 0.0, 0.0], [_home, 0.0, 1.1]]:
		var pts := PackedVector3Array()
		var l := (leg[0] as Curve3D).get_baked_length() - float(leg[1]) - float(leg[2])
		var n := maxi(ceili(l), 1)
		for i in n + 1:
			pts.append((leg[0] as Curve3D).sample_baked(float(leg[1]) + l * i / n))
		out.append(pts)
	return out


## Seconds it lies still between two outings: long by day, short at night.
func _pause() -> float:
	return _rng.randf_range(12.0, 40.0) if SeaCreature._night() > 0.5 else _rng.randf_range(120.0, 360.0)


## Where its way comes nearer than r to rock (layer 1); INF when it keeps clear of it.
func scrape(space: PhysicsDirectSpaceState3D, r := 0.24) -> Vector3:
	var ball := SphereShape3D.new()
	ball.radius = r
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = 1
	for leg: Array in [[_out, 1.1, 0.0], [_round, 0.0, 0.0], [_home, 0.0, 1.1]]:
		var l := (leg[0] as Curve3D).get_baked_length()
		var s: float = leg[1]
		while s < l - float(leg[2]):
			q.transform = Transform3D(Basis(), (leg[0] as Curve3D).sample_baked(s))
			if not space.intersect_shape(q, 1).is_empty():
				return q.transform.origin
			s += 0.3
	return Vector3.INF


## A curve through pts with soft bends, leaving the last one along `to`.
static func _smooth(curve: Curve3D, pts: Array[Vector3], to: Vector3, from := Vector3.ZERO) -> void:
	for i in pts.size():
		var t := Vector3.ZERO
		if i == 0:
			t = from if from != Vector3.ZERO else (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			t = to
		else:
			t = (pts[i + 1] - pts[i - 1]).normalized()
		var before := 0.36 * pts[i].distance_to(pts[maxi(i - 1, 0)])
		var after := 0.36 * pts[i].distance_to(pts[mini(i + 1, pts.size() - 1)])
		curve.add_point(pts[i], -t * before, t * after)


func _process(delta: float) -> void:
	var pl: Player = Game.instance.player if Game.instance else null
	if pl == null:
		return
	var d := pl.global_position.distance_to(global_position)
	SeaCreature.wake(_flesh, d < 14.0)
	if d > 70.0:
		return
	var from_bed := pl.global_position.distance_to(_bed.origin)
	match _leg:
		0:
			_wait -= delta
			_speed = 0.0
			if _out.point_count > 0 and (_wait <= 0.0 or from_bed < WAKE):
				_leg = 1
				_s = 0.0
				_speed = 0.5
		1:
			if _along(_out, delta, SPEED * (1.5 if from_bed < 5.0 else 1.0)):
				_leg = 2
				_s = 0.0
				_wait = _rng.randi_range(1, 3) + (4 if SeaCreature._night() > 0.5 else 0)
		2:
			_along(_round, delta, SPEED, true)
			if _s > _round.get_baked_length() * (_wait + 0.5):
				if from_bed > 7.0:
					_leg = 3
					_s = 0.0
				else:
					_wait += 1.0   # not while the diver is in there
		3:
			if _along(_home, delta, SPEED if _home.get_baked_length() - _s > 1.6 else 0.45):
				_leg = 0
				_wait = _pause()
	var target := _bed.basis
	if _leg == 0:
		position = position.lerp(_bed.origin, 1.0 - exp(-2.0 * delta))
		basis = Basis(basis.get_rotation_quaternion().slerp(target.get_rotation_quaternion(), 1.0 - exp(-1.5 * delta)))
		_turn = lerpf(_turn, 0.0, 1.0 - exp(-2.0 * delta))
	_phase += delta * (1.1 + 4.6 * _speed / SPEED)
	_mesh.set_instance_shader_parameter("swim_phase", _phase)
	# lying down only its flanks and tail stir
	_mesh.set_instance_shader_parameter("swim_amount", 0.05 + 0.95 * clampf(_speed / 0.8, 0.0, 1.0))
	_mesh.set_instance_shader_parameter("turn", _turn)


## Swims on along the curve, round and round when it is closed; true at its end.
func _along(curve: Curve3D, delta: float, want: float, closed := false) -> bool:
	_speed = lerpf(_speed, want, 1.0 - exp(-1.4 * delta))
	_s += _speed * delta
	var full := curve.get_baked_length()
	var p := curve.sample_baked(fposmod(_s, full) if closed else minf(_s, full), true)
	var q := curve.sample_baked(fposmod(_s + 0.7, full) if closed else minf(_s + 0.7, full), true)
	position = position.lerp(p, 1.0 - exp(-6.0 * delta))
	var dir := q - p
	if dir.length() > 0.1:
		dir = dir.normalized()
		dir.y = clampf(dir.y, -0.5, 0.5)
		var now := basis.get_rotation_quaternion()
		var to := Basis.looking_at(dir, Vector3.UP).get_rotation_quaternion()
		if not closed:
			# it lifts off and comes down level with its bed, or its tail would go into the sand
			to = _bed.basis.get_rotation_quaternion().slerp(to, smoothstep(0.25, 1.1, position.distance_to(_bed.origin)))
		var yaw := wrapf(to.get_euler().y - now.get_euler().y, -PI, PI)
		_turn = lerpf(_turn, clampf(yaw * -1.6, -1.0, 1.0), 1.0 - exp(-3.0 * delta))
		basis = Basis(now.slerp(to, 1.0 - exp(-2.6 * delta)))
	return not closed and _s >= full


# ----------------------------------------------------------------- for FaunaTest

func spine() -> PackedVector3Array:
	var pts := PackedVector3Array()
	for k in 4:
		pts.append(global_transform * Vector3(0.0, 0.0, lerpf(TRUNK[0], TRUNK[1], k / 3.0) * _size))
	return pts


func girth() -> float:
	return float(TRUNK[2]) * _size


func kind_name() -> String:
	return "whitetip"


func doing() -> String:
	return ["lies", "out", "rounds", "home"][_leg]
