class_name DogSnapper
extends SeaCreature
## The Pacific dog snapper, the "pargo negro", the greatest of the snappers. It hunts at night. By
## day it keeps out of sight, each by itself, in the half-light under the roof of a formation or
## close behind a large rock, and hardly stirs there. It has no liking for divers: when one comes
## near it slips out, low over the ground, and goes to another of its places. As the light goes it
## leaves them to rove the reef, faster, and strikes at the fish that have scattered there.

const ENOUGH := 3.5           # metres from the diver at which it leaves
const ROUND := 0.52           # metres of free water round its middle, in a place of its own
const PLACES := 6             # it knows no more than so many
const APART := 5.0            # metres from one to the next
const SPRINT := 3.4           # m/s, as it shoots out of one

var _places: Array[Array] = []       # [where it hangs, from where it goes straight in, how well hidden it is]
var _here := -1                      # the one where it is, or where it is going
var _in := false
var _glide := 0.0                     # m/s, on its way in
var _look_t := 0.0                   # seconds until it looks for places again
var _settled := false                # it has moved to where there is somewhere to hide
var _dash := Vector3.ZERO
var _clear := 0.0                    # metres of free water still before it, as it shoots out
var _rush := 0.0                     # m/s


func _ready() -> void:
	super()
	_mood_t = 1.0 + 2.0 * _own


func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	return _arc(_wish(delta, pl, far), 2.4 if _mood == BOLT or _mood == STRIKE else 1.3)


func _wish(delta: float, pl: Player, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	var p := global_position
	var dark := _night()
	var on := (target - p).normalized() * speed * (0.75 + 0.55 * dark)
	_look_t -= delta
	if far or pl == null:
		_go(ROAM, 2.0)
		return on
	var d := p.distance_to(pl.global_position)
	match _mood:
		BOLT:
			if _mood_t <= 0.0:
				_go(ROAM, 0.0)
			return _dash * speed * lerpf(1.4, 4.2, clampf((_mood_t - 0.6) / 1.8, 0.0, 1.0))
		STRIKE:
			if _mood_t <= 0.0 or p.distance_to(target) < 0.7:
				_go(ROAM, _rng.randf_range(12.0, 30.0))
				_retarget = 0.0
			return (target - p).normalized() * speed * 6.5
		REST:
			if dark > 0.40 + 0.25 * _own:
				_leave(ROAM, _rng.randf_range(6.0, 14.0))
			elif d < ENOUGH and _in:
				_slip(pl)
			elif _mood_t <= 0.0:
				_leave(ROAM, 0.0)              # it changes places now and then
			return on
	if _mood_t > 0.0:
		return on
	_mood_t = 2.5
	if dark < 0.30 + 0.25 * _own:
		_retire(pl)
	elif dark > 0.3:
		var shoal := FishSchool.nearest(p, 14.0, true)
		if shoal:
			var best := 7.0
			for q in shoal._at:
				var far_ := q.distance_to(p)
				if far_ < best and far_ > 1.2:
					best = far_
					target = q
			if best < 7.0 and not _hit_way(p, target):
				_go(STRIKE, 1.4)
				_retarget = 5.0
	return on


func _leave(mood: int, t: float) -> void:
	_in = false
	_glide = 0.0
	_go(mood, t)
	_retarget = 0.0


func _hit_way(a: Vector3, b: Vector3) -> bool:
	_ray.from = a
	_ray.to = b
	return not get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


## Off to a place of its own, the best hidden one that the diver is not near.
func _retire(pl: Player) -> void:
	if _look_t <= 0.0 and _places.size() < 3 and WorldDecor.is_built(Vector2(home.x, home.z), radius):
		_look_t = 30.0
		_scout()
		if _places.size() < 2 and not _settled:
			_settled = true
			_look_t = 0.0
			_move()
	var best := -INF
	var pick := -1
	var eye := pl.global_position
	var berth := minf(7.0, global_position.distance_to(eye) - 0.5)
	for i in _places.size():
		var at: Vector3 = _places[i][0]
		if i == _here or at.distance_to(eye) < 8.0 or Geometry3D.get_closest_point_to_segment(eye, global_position, _places[i][1]).distance_to(eye) < berth:
			continue                  # (nor does it go past him to get there)
		if all.any(func(c: SeaCreature) -> bool: return c != self and c.global_position.distance_to(at) < 1.6):
			continue
		var score := float(_places[i][2]) - 0.05 * at.distance_to(global_position) + _rng.randf()
		if score > best:
			best = score
			pick = i
	if pick < 0:
		return
	_here = pick
	_in = false
	_glide = 0.0
	_late = 0.0
	var at: Vector3 = _places[pick][0]
	var out: Vector3 = _places[pick][1] - at
	_place = Vector3(at.x, at.z, atan2(-out.x, -out.z))
	_go(REST, _rng.randf_range(140.0, 320.0))


## Out of its place, by whichever way is free and leads away from him.
func _slip(pl: Player) -> void:
	var p := global_position
	var eye := pl.global_position
	var from := (p - eye).normalized()
	var space := get_world_3d().direct_space_state
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	(ball.shape as SphereShape3D).radius = 0.25 * size
	ball.collision_mask = 1 | WorldDecor.LIVING
	ball.transform.origin = p
	var best := -INF
	for i in 48:
		var rise := [0.05, -0.18, 0.35][i / 16] as float
		var way := (Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0) + Vector3.UP * rise).normalized()
		ball.motion = way * 7.0
		var room := 7.0 * space.cast_motion(ball)[0] - 0.35
		var past := Geometry3D.get_closest_point_to_segment(eye, p, p + way * maxf(room, 0.0)).distance_to(eye)
		var score := room + 1.5 * minf(past, 3.0) + 2.0 * way.dot(from) - 3.0 * absf(rise) - (6.0 if past < 1.1 else 0.0)
		if score > best:
			best = score
			_dash = way
			_clear = maxf(room, 0.0)
	_leave(BOLT, 3.0)
	_rush = 0.0
	var to := p + _dash * 16.0
	target = Vector3(to.x, Terrain.height_at(to.x, to.z) + 1.2, to.z)
	_retarget = 20.0


## It bends like a bow, and with a kick of its tail is off along the way that it has seen to be free.
func _swim(desired: Vector3, delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	if _mood != BOLT or _clear <= 0.0:
		super(desired, delta, pl, space)
		return
	var turned := smoothstep(-0.1, 0.8, -global_transform.basis.z.normalized().dot(_dash))
	_rush = move_toward(_rush, SPRINT * turned, 16.0 * delta)
	var step := minf(_rush * delta, _clear)
	_clear = _clear - step if _clear - step > 0.02 else 0.0
	global_position += _dash * step
	vel = _dash * maxf(_rush, 0.1)


func _turn_to(delta: float) -> void:
	if _mood != BOLT or _clear <= 0.0:
		super(delta)
		return
	global_transform.basis = global_transform.basis.orthonormalized().slerp(Basis.looking_at(_dash, Vector3.UP), 1.0 - exp(-11.0 * delta))
	_bank = 0.0


## Its place among them, and how it hangs there: its head out, never quite still.
func _pose() -> Transform3D:
	if _here < 0:
		return super()
	var at: Vector3 = _places[_here][0]
	at += Vector3(0.09 * sin(0.31 * _clock + _own * 5.0), 0.05 * sin(0.43 * _clock + _own * 11.0), 0.09 * cos(0.27 * _clock + _own * 7.0))
	return Transform3D(Basis(Vector3.UP, _place.z + 0.28 * sin(0.17 * _clock + _own * 9.0)), at)


func _approach() -> Vector3:
	return (_places[_here][1] as Vector3) - global_position if _here >= 0 else super()


## From before its place straight in, its nose first; there it turns round to look out.
func _settle(delta: float) -> bool:
	if _here < 0:
		return false
	if not _in:
		if global_position.distance_to(_places[_here][1]) > 0.9:
			return false
		_in = true
		_glide = minf(vel.length(), 0.6)
	var to := _pose()
	var off := to.origin - global_position
	var d := off.length()
	_glide = move_toward(_glide, clampf(0.8 * d, 0.03, 0.6 if d < 4.0 else 1.0), 0.5 * delta)
	global_position += off.limit_length(_glide * delta)
	var b := to.basis
	if d > 0.55:
		b = Basis.looking_at(Vector3(off.x, clampf(off.y, -0.2, 0.2) * d, off.z).normalized(), Vector3.UP)
	global_transform.basis = global_transform.basis.orthonormalized().slerp(b, 1.0 - exp(-(2.2 if d > 0.55 else 1.1) * delta))
	vel = -global_transform.basis.z * maxf(_glide, 0.06)
	_bank = lerpf(_bank, 0.0, 1.0 - exp(-2.0 * delta))
	_late = 0.0
	_low = 0.3
	return true


func _animate(delta: float, spd: float) -> void:
	super(delta, maxf(_glide, 0.05) if _mood == REST and _in else spd)


## Whether a rock of WorldDecor.rocks_near is one to hide behind.
func _great(o: Vector4) -> bool:
	return o.z >= 0.8 and o.w > Seabed.ground_y(o.x, o.y) + 1.2


## To where the great rocks stand closest together, if there are any not too far away.
func _move() -> void:
	var them: Array[Vector2] = []
	for o in WorldDecor.rocks_near(home, 60.0):
		if o.w < -5.0 and _great(o):
			them.append(Vector2(o.x, o.y))
	var most := 2
	for i in range(0, them.size(), 1 + them.size() / 40):
		var n := 0
		for q in them:
			n += int(q.distance_squared_to(them[i]) < 200.0)
		if n > most:
			most = n
			home = Vector3(them[i].x, Terrain.height_at(them[i].x, them[i].y) + 1.5, them[i].y)


## Finds it places to pass the day: in the vaults of the formations about, and beside the rocks
## that are higher than itself.
func _scout() -> void:
	for e: Dictionary in Formations.by(Vector2(home.x, home.z)):
		var s: Dictionary = Formations.SHELTERS.get(e["id"], {})
		var xf: Transform3D = e["xf"]
		if s.is_empty() or Vector2(xf.origin.x - home.x, xf.origin.z - home.z).length() > radius + 18.0:
			continue
		for r: Array in Formations.rooms(e):
			var c: Vector4 = r[0]
			for k in 4:
				var q := Vector2(c.x, c.z) + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * c.w * 0.5
				var at := Vector3(q.x, Seabed.ground_y(q.x, q.y) + _rng.randf_range(0.65, 1.0), q.y)
				for w: Array in s["way"]:
					var door := xf * Vector3(w[0], w[1], w[2])
					if door.distance_to(at) > 1.8 and _good(at, door, 3.0):
						break
	for o in WorldDecor.rocks_near(home, radius):
		if _places.size() >= PLACES:
			return
		if not _great(o):
			continue
		for k in 3:
			var out := Vector2.from_angle(_rng.randf() * TAU)
			var q := Vector2(o.x, o.y) + out * (o.z + _rng.randf_range(0.6, 0.8))
			var w := q + out * 2.6
			var at := Vector3(q.x, Seabed.ground_y(q.x, q.y) + _rng.randf_range(0.65, 0.85), q.y)
			if _good(at, Vector3(w.x, maxf(Seabed.ground_y(w.x, w.y) + 0.9, at.y), w.y), 1.0):
				break


## Keeps a place, when it is one: free water all round it, a straight way in, and rock over it or about it.
func _good(at: Vector3, door: Vector3, least: float) -> bool:
	if _places.size() >= PLACES or at.y > -4.0 or WorldDecor.is_blocked(at.x, at.z, 0.35, at.y) or WorldDecor.is_blocked(door.x, door.z, float(ROOM[kind]), door.y):
		return false
	if _places.any(func(q: Array) -> bool: return (q[0] as Vector3).distance_to(at) < APART):
		return false
	var space := get_world_3d().direct_space_state
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	(ball.shape as SphereShape3D).radius = ROUND
	ball.collision_mask = 1 | WorldDecor.LIVING
	for f: float in [0.0, 0.33, 0.66, 1.0]:
		ball.transform = Transform3D(Basis(), at.lerp(door, f))
		if not space.intersect_shape(ball, 1).is_empty():
			return false
	if _hit_way(door, at):
		return false
	var hidden := 0.0
	for k in 7:
		var up := Vector3.UP if k == 6 else (Vector3.UP + Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 6.0)).normalized()
		hidden += 1.0 if _hit_way(at, at + up * 4.5) else 0.0
	for k in 8:
		hidden += 0.4 if _hit_way(at, at + Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 8.0) * 1.7) else 0.0
	if hidden < least:
		return false
	_places.append([at, door, hidden])
	return true
