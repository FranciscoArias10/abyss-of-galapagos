class_name Walker
extends Dweller
## A Dweller that goes on the bottom on hard legs, as a lobster or a crab does. Its way lies on
## the ground point by point, and every stretch of it has been tried before it sets out: that
## there is ground to hold on to, none of it too steep, and water enough for its shell. Over a
## step it goes as over a ramp: its shell never touches the edge.

const GAP := 0.05            # metres between the points of its way
const RAMP := 0.78           # how steep its shell goes up and down...
const FORE := 5              # ...and how many points ahead it begins to

var _legs := Crawler.new()
var _skin: ShaderMaterial
var _at := Vector3.ZERO      # where it is: on the ground, under the middle of it
var _up := Vector3.UP
var _yaw := 0.0              # where its head points (0: to -z)
var _floor := PackedVector3Array()           # the ground along its way...
var _way := PackedVector3Array()             # ...and the way of its shell over it
var _s := 0.0                # how far along its way it is (m)
var _pace := 0.0             # and how fast it goes on along it
var _turns: Array[Vector3] = []              # the places it has gone by, to find its way back
var _ball := PhysicsShapeQueryParameters3D.new()
var _high := 0.05            # of the middle of its shell over the ground
var _climb := 0.15           # how much the ground may rise or fall between two points of its way
var _dye := Vector3.ONE


func _make(species: String, model: String, seed_v: int, sizes: Vector2, round_: float, high: float) -> void:
	_setup(species, model, seed_v, sizes)
	var ball := SphereShape3D.new()
	ball.radius = round_ * size
	_ball.shape = ball
	_ball.collision_mask = _ray.collision_mask
	_high = high * size
	_skin = mesh.surface_get_material(0).duplicate() as ShaderMaterial
	set_surface_override_material(0, _skin)
	_legs.setup(model, _skin, size, _ray)
	_dye = Vector3.ONE * _rng.randf_range(0.86, 1.08)
	custom_aabb = mesh.get_aabb().grow(0.12)


func _here() -> Vector3:
	return _at if _way.size() > 0 else home


func _ahead(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


static func yaw_of(v: Vector3) -> float:
	return atan2(-v.x, -v.z)


## Its way begins with these points of the ground.
func _begin(floor_: PackedVector3Array, s: float) -> void:
	_floor = floor_.duplicate()
	_way = _over(_floor, 0)
	_s = s
	_pace = 0.0


## The way over these points of the ground, from the one numbered `from` on.
static func _over(ground: PackedVector3Array, from: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(from, ground.size()):
		var p := ground[i]
		for k in range(maxi(i - FORE, 0), mini(i + FORE + 1, ground.size())):
			p.y = maxf(p.y, ground[k].y - RAMP * GAP * absi(k - i))
		out.append(p)
	return out


func _end() -> float:
	return (_way.size() - 1) * GAP


## The point of its way at s metres.
func _point(s: float) -> Vector3:
	var at := clampf(s / GAP, 0.0, _way.size() - 1.0)
	var i := mini(int(at), _way.size() - 2)
	return _way[0] if _way.size() < 2 else _way[i].lerp(_way[i + 1], at - i)


## Goes on along its way, to the point at s metres of it; true when it is there.
func _go_along(delta: float, speed: float, s: float) -> bool:
	var left := s - _s
	_pace = move_toward(_pace, signf(left) * minf(speed, absf(left) * 4.0 + 0.01), delta * maxf(speed * 4.0, 0.3))
	_s = move_toward(_s, s, absf(_pace) * delta) if signf(_pace) == signf(left) else _s + _pace * delta
	return absf(s - _s) < 0.012


## Turns its head toward yaw, so many radians a second.
func _turn(delta: float, yaw: float, quick: float) -> float:
	var off := wrapf(yaw - _yaw, -PI, PI)
	_yaw = wrapf(_yaw + clampf(off * 4.0, -quick, quick) * delta, -PI, PI)
	return absf(off)


## Adds the way over the ground from the end of it to where `to` is, seen from above; false, and
## nothing added, when it cannot go there.
func _lay(to: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	var a := _floor[-1]
	var flat := Vector3(to.x - a.x, 0.0, to.z - a.z)
	var n := roundi(flat.length() / GAP)
	if n < 1:
		return false
	flat = flat.normalized() * GAP
	var ground := _floor.duplicate()
	var old := ground.size()
	for i in n:
		var p := ground[-1] + flat
		var h := _hit(p + Vector3.UP * _climb, p + Vector3.DOWN * _climb, space)
		if h.is_empty() or not _may_stand(h) or _taken(h["position"]):
			return false
		p = h["position"]
		if absf(p.y - ground[maxi(ground.size() - FORE, 0)].y) > RAMP * GAP * FORE:
			return false
		ground.append(p)
	# and its shell has to get through there
	var from := maxi(old - FORE, 0)
	var way := _over(ground, from)
	for i in way.size() - 1:
		_ball.transform = Transform3D(Basis.IDENTITY, way[i] + Vector3.UP * _high)
		_ball.motion = way[i + 1] - way[i]
		if space.cast_motion(_ball)[0] < 0.999:
			return false
	_floor = ground
	_way.resize(from)
	_way.append_array(way)
	return true


## Whether it goes on such ground.
func _may_stand(_hit_: Dictionary) -> bool:
	return true


## Whether another one is there already.
func _taken(p: Vector3) -> bool:
	for w in life.dwellers:
		if w != self and w is Walker and w.visible and (w as Walker)._at.distance_to(p) < 0.15 * (size + w.size):
			return true
	return false


## What lies far behind it is forgotten.
func _forget_way() -> void:
	var spare := int(_s / GAP) - 30
	if spare > 30:
		_way = _way.slice(spare)
		_floor = _floor.slice(spare)
		_s -= spare * GAP


## Stands on its way, leaning as the ground under its feet does.
func _stand(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	var p := _point(_s)
	for k: float in [-0.10, -0.05, 0.05, 0.10]:          # its belly clears what rises between them
		p.y = maxf(p.y, _point(_s + k).y - 0.014 * size)
	var was := _at
	_at = p if _at.distance_to(p) > 0.25 else _at.lerp(p, 1.0 - exp(-16.0 * delta))
	vel = (_at - was) / maxf(delta, 0.001)
	_up = _up.lerp(_legs.slope(), 1.0 - exp(-6.0 * delta)).normalized()
	_lie()
	_legs.walk(delta, global_transform, vel, space)


func _lie() -> void:
	var f := _ahead(_yaw)
	f = (f - _up * f.dot(_up)).normalized()
	global_transform = Transform3D(Basis(f.cross(_up), _up, -f) * size, _at)


## Keeps the places it has gone by, without the rounds.
func _remember(b: Vector3) -> void:
	for i in _turns.size() - 1:
		if _turns[i].distance_to(b) < 0.45:
			_turns.resize(i + 1)
			break
	_turns.append(b)
