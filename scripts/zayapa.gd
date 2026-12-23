class_name Zayapa
extends Dweller
## A zayapa (Sally Lightfoot crab) on the lava of the shore, out of the water or where the waves
## reach. It scrapes the algae off the rock with the spoons of its claws and carries them to its
## mouth, a few steps here, a few there. Nobody gets hold of it: when the diver comes near it is
## off sideways over the rock, leaps from stone to stone and hides behind one of them until he has
## gone. The young ones are nearly black, as the lava.
##
## It goes where the ground, seen from above, can be climbed (_find); its feet hold on by
## themselves (Crawler).

const STRIDE := 0.04         # metres between the places it tries, seen from above
const GAP := 0.02            # and between the points of its way
const STEEP := 0.13          # how much the rock may rise from one place to the next
const LOW := -0.10           # the lowest and the highest it goes over the sea (m)
const HIGH := 3.2
const RANGE := 3.2           # metres from its place
const LEAP := 0.75           # the longest jump
const G := 9.8
enum {FEED, RUN, AIR, HIDE}
const MOODS := ["feed", "run", "leap", "hide"]

var _legs := Crawler.new()
var _skin: ShaderMaterial
var _at := Vector3.INF       # on the rock, under the middle of it
var _up := Vector3.UP
var _yaw := 0.0              # where its face points, seen from above
var _way := PackedVector3Array()
var _ups := PackedVector3Array()             # the way up from the rock at each point of it
var _s := 0.0
var _pace := 0.0
var _speed := 0.05
var _crab := 0.0             # which side goes first: -PI / 2, PI / 2, or 0: straight on
var _pause := 0.0
var _jump := Vector3.ZERO    # its speed in the air
var _land := Vector3.ZERO
var _land_up := Vector3.UP
var _still := 0.0            # seconds it has not moved
var _claws := Vector4.ZERO
var _low := 0.0              # how far it crouches
var _scared := 0.0
var _all := PhysicsRayQueryParameters3D.new()


func setup(at: Vector3, seed_v: int) -> void:
	seen = 30.0
	_setup("zayapa", "zayapa", seed_v, Vector2(0.84, 1.12))
	var young := _rng.randf() < 0.35
	if young:
		size *= _rng.randf_range(0.40, 0.65)
	home = at
	_skin = mesh.surface_get_material(0).duplicate() as ShaderMaterial
	set_surface_override_material(0, _skin)
	_legs.setup("zayapa", _skin, size, _ray)
	_legs.stride = 0.040 * size
	_legs.lift = 0.012
	custom_aabb = mesh.get_aabb().grow(0.10)
	_all.collision_mask = _ray.collision_mask | SeaCreature.FLESH
	_all.hit_back_faces = false
	set_instance_shader_parameter("dye", Vector3(0.17, 0.24, 0.42) * _rng.randf_range(0.8, 1.5) if young else Vector3(1.0, _rng.randf_range(0.82, 1.08), 1.0) * _rng.randf_range(0.88, 1.08))


# ----------------------------------------------------------------- for the tests (FaunaTest)

func spine() -> PackedVector3Array:
	var xf := global_transform
	return PackedVector3Array([xf * Vector3(0.0, 0.040, -0.030), xf * Vector3(0.0, 0.042, 0.0), xf * Vector3(0.0, 0.040, 0.028)])


func girth() -> float:
	return 0.030 * size


func doing() -> String:
	return MOODS[_mood]


func _here() -> Vector3:
	return _at if _at != Vector3.INF else home


# ----------------------------------------------------------------- the rock

## The top of whatever is at x, z: {} where it does not go.
func _find(x: float, z: float, space: PhysicsDirectSpaceState3D) -> Dictionary:
	_all.from = Vector3(x, 6.0, z)
	_all.to = Vector3(x, LOW - 0.6, z)
	var h := space.intersect_ray(_all)
	if h.is_empty():
		return {}
	var p: Vector3 = h["position"]
	if p.y < LOW or p.y > HIGH or (h["normal"] as Vector3).y < 0.15 or (h["collider"] as CollisionObject3D).collision_layer & SeaCreature.FLESH:
		return {}
	return h


## Finds its way over the rock to x, z: true when there is one.
func _go_to(x: float, z: float, space: PhysicsDirectSpaceState3D) -> bool:
	var flat := Vector2(x - _at.x, z - _at.z)
	var n := ceili(flat.length() / STRIDE)
	if n < 1:
		return false
	var pts := PackedVector3Array([_at])
	var nor := PackedVector3Array([_up])
	for i in range(1, n + 1):
		var q := Vector2(_at.x, _at.z) + flat * i / n
		var h := _find(q.x, q.y, space)
		if h.is_empty() or absf((h["position"] as Vector3).y - pts[-1].y) > STEEP or (i % 3 == 0 or i == n) and _taken(h["position"]):
			return false
		pts.append(h["position"])
		nor.append(h["normal"])
	# the same way in even steps
	var way := PackedVector3Array()
	var ups := PackedVector3Array()
	var at := 0.0
	for i in pts.size() - 1:
		var l := pts[i].distance_to(pts[i + 1])
		while way.size() * GAP <= at + l:
			var f := (way.size() * GAP - at) / maxf(l, 0.0001)
			way.append(pts[i].lerp(pts[i + 1], f))
			ups.append(nor[i].lerp(nor[i + 1], f))
		at += l
	if way.size() < 2:
		return false
	# rounded where the rock bends; where it bends inwards its shell keeps off it
	var out := PackedVector3Array()
	var tops := PackedVector3Array()
	for i in way.size():
		var mid := Vector3.ZERO
		var up := Vector3.ZERO
		var c := 0
		for k in range(maxi(i - 3, 0), mini(i + 4, way.size())):
			mid += way[k]
			up += ups[k]
			c += 1
		up = up.normalized()
		var off := maxf((mid / c - way[i]).dot(up), 0.0) * 1.4
		for k in range(maxi(i - 2, 0), mini(i + 3, way.size())):         # nor does its belly touch a crest
			off = maxf(off, (way[k] - way[i]).dot(up) - 0.010)
		tops.append(up)
		out.append(way[i] + up * off)
	for i in range(way.size() - 1, 1, -2):
		if not _roomy(out[i], tops[i], space):
			return false
	_way = out
	_ups = tops
	_s = 0.0
	return true


## Whether its shell has room at p, with that way up.
func _roomy(p: Vector3, up: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	var a := p + up * 0.045 * size
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.7 else Vector3.BACK).normalized() * 0.062 * size
	for k in 8:
		var b := a + side.rotated(up, k * PI / 4.0)
		if not _hit(a, b, space).is_empty() or not _hit(b, a, space).is_empty():      # (the second: it is in the rock itself)
			return false
	return true


func _taken(p: Vector3) -> bool:
	for w in life.dwellers:
		if w != self and w is Zayapa and w.visible:
			var z := w as Zayapa
			var room := 0.11 * (size + z.size) + 0.02
			if (z._land if z._mood == AIR else z._at).distance_to(p) < room or not z._way.is_empty() and z._way[-1].distance_to(p) < room:
				return true
	return _on_animal(p, 0.16)


## Whether p is nearer than r to an iguana or to a penguin.
func _on_animal(p: Vector3, r: float) -> bool:
	if Rookery.bird_at(p, r + 0.08):
		return true
	if not Camano.at(p):
		return false
	for g in MarineIguana.all:
		if is_instance_valid(g) and g.global_position.distance_to(p) < 1.1:
			for q: Vector3 in g.spine():
				if q.distance_to(p) < r:
					return true
	return false


## Whether neither rock nor animal is between a and b.
func _free(a: Vector3, b: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	_all.from = a
	_all.to = b
	return space.intersect_ray(_all).is_empty()


## Off through the air to where h is, if nothing is in between.
func _leap(h: Dictionary, space: PhysicsDirectSpaceState3D) -> bool:
	var p: Vector3 = h["position"]
	var d := p - _at
	var far := Vector2(d.x, d.z).length()
	if far > LEAP or far < 0.10 or d.y > 0.24 or d.y < -0.9 or _taken(p) or not _roomy(p, h["normal"], space):
		return false
	var t := 0.13 + 0.16 * far + 0.10 * clampf(-d.y, 0.0, 1.0)
	var v := Vector3(d.x / t, d.y / t + 0.5 * G * t, d.z / t)
	var wide := Vector3(-d.z, 0.0, d.x).normalized() * 0.055 * size
	var was := _at + _up * 0.05 * size
	for i in range(1, 7):
		var k := t * i / 6.0
		var q := _at + v * k + Vector3.DOWN * 0.5 * G * k * k + (_up.lerp(h["normal"], i / 6.0)).normalized() * 0.05 * size
		if not _free(was, q, space) or not _free(q, q + wide, space) or not _free(q, q - wide, space) \
				or i < 6 and not _free(q, q + Vector3.DOWN * 0.045 * size, space) or _on_animal(q, 0.14):
			return false
		was = q
	_jump = v
	_land = p
	_land_up = h["normal"]
	_go(AIR, t)
	return true


# ----------------------------------------------------------------- frame by frame

func _wake(space: PhysicsDirectSpaceState3D) -> bool:
	if _at == Vector3.INF:
		for i in 14:
			var q := Vector2(home.x, home.z) + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, 0.25 + 0.12 * i)
			var h := _find(q.x, q.y, space)
			if not h.is_empty() and not _taken(h["position"]) and _roomy(h["position"], h["normal"], space):
				_at = h["position"]
				_up = h["normal"]
				break
		if _at == Vector3.INF:
			seen = 0.0           # no place for it here
			return false
		_yaw = _rng.randf() * TAU
	_go(FEED, 0.0)
	_way = PackedVector3Array()
	_pause = _rng.randf_range(0.5, 6.0)
	_still = 0.0
	_lie()
	_legs.plant(global_transform, space)
	reset_physics_interpolation()
	return true


func _live(delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	var eye := pl.camera.global_position
	var near := eye.distance_to(_at)
	_scared -= delta
	if _mood == AIR:
		_fly(delta, space)
		return
	var moved := 0.0
	if _way.size() > 1:
		var end := (_way.size() - 1) * GAP
		_pace = move_toward(_pace, minf(_speed, (end - _s) * 9.0 + 0.02), delta * 9.0)
		_s = minf(_s + _pace * delta, end)
		var i := mini(int(_s / GAP), _way.size() - 2)
		var p := _way[i].lerp(_way[i + 1], _s / GAP - i)
		var on := _way[mini(i + 3, _way.size() - 1)] - _way[maxi(i - 1, 0)]
		vel = (p - _at) / maxf(delta, 0.001)
		moved = p.distance_to(_at)
		_at = p
		_up = _up.lerp(_ups[i], 1.0 - exp(-(6.0 + 14.0 * _pace) * delta)).normalized()
		if _crab != 0.0 and Vector2(on.x, on.z).length() > 0.01:
			var want := Walker.yaw_of(on) + _crab
			_yaw = wrapf(_yaw + clampf(wrapf(want - _yaw, -PI, PI) * 9.0, -9.0, 9.0) * delta, -PI, PI)
		if end - _s < 0.004:
			_way = PackedVector3Array()
			_pace = 0.0
	# nobody comes near it
	var reach := 1.7 + 0.9 * _own + 1.1 * minf(pl.velocity.length(), 2.2)
	if _mood != RUN:
		var from := eye if near < reach else _bothered()
		if from != Vector3.INF:
			_go(RUN, 0.0)
			_scared = 1.5
			_flee(from, space)
	match _mood:
		FEED:
			_graze(delta, space)
		RUN:
			if _way.is_empty():
				if near < reach + 0.8 and _scared > -4.0:
					_flee(eye, space)
				else:
					_go(HIDE, _rng.randf_range(5.0, 14.0))
		HIDE:
			if _mood_t <= 0.0:
				_go(FEED, 0.0)
				_pause = 0.0
	_low = move_toward(_low, 0.011 if _mood == HIDE or _mood == RUN and _way.is_empty() else 0.0, delta * 0.04)
	_still = 0.0 if moved > 0.0002 or absf(_low - 0.0055) < 0.0054 else _still + delta
	if _still < 0.6:
		_lie()
		_legs.walk(delta, global_transform, vel if moved > 0.0 else Vector3.ZERO, space)
	_scrape(delta)


## Where an iguana, a sea lion or a penguin is that is about to walk over it; INF: nobody is.
func _bothered() -> Vector3:
	if Engine.get_process_frames() % 11 != get_index() % 11:
		return Vector3.INF
	var bird := Rookery.bird_at(_at, 0.55)
	if bird:
		return bird.global_position
	return _at - global_transform.basis.z * 0.2 if _on_animal(_at, 0.34) else Vector3.INF


## A few steps to the next algae; now and then over to another part of its rock.
func _graze(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	if not _way.is_empty():
		return
	_pause -= delta
	if _pause > 0.0:
		return
	_pause = _rng.randf_range(2.5, 9.0)
	var far := _rng.randf() < 0.16
	var a := _rng.randf() * TAU
	var off := Vector2(home.x - _at.x, home.z - _at.z)
	if off.length() > RANGE * 0.5 and _rng.randf() < off.length() / RANGE:
		a = off.angle() + _rng.randfn(0.0, 0.5)
	var l := _rng.randf_range(0.35, 0.9) if far else _rng.randf_range(0.05, 0.16)
	_speed = _rng.randf_range(0.25, 0.5) if far else 0.06
	for i in 4:
		var q := Vector2(_at.x, _at.z) + Vector2.from_angle(a + i * 1.7) * l
		if _go_to(q.x, q.y, space):
			_sideways(far)
			return


## Which side goes first: the one that needs less of a turn.
func _sideways(yes: bool) -> void:
	_crab = 0.0
	if yes and _way.size() > 4:
		var way := Walker.yaw_of(_way[4] - _way[0])
		_crab = PI / 2.0 if absf(wrapf(way + PI / 2.0 - _yaw, -PI, PI)) < absf(wrapf(way - PI / 2.0 - _yaw, -PI, PI)) else -PI / 2.0


## Away from the eye, best of all out of its sight.
func _flee(eye: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	var away := Vector2(_at.x - eye.x, _at.z - eye.z).angle()
	var found: Array[Array] = []
	for i in 9:
		var q := Vector2(_at.x, _at.z) + Vector2.from_angle(away + _rng.randfn(0.0, 0.75)) * _rng.randf_range(0.35, 1.3)
		var h := _find(q.x, q.y, space)
		if h.is_empty():
			continue
		var p: Vector3 = h["position"]
		var good := p.distance_to(eye) - 0.35 * maxf(Vector2(p.x - home.x, p.z - home.z).length() - RANGE, 0.0) * 4.0
		if not _hit(eye, p + (h["normal"] as Vector3) * 0.06, space).is_empty():
			good += 1.4
		found.append([good, h])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	_speed = _rng.randf_range(0.85, 1.25)
	for i in mini(found.size(), 4):
		var p: Vector3 = found[i][1]["position"]
		if _go_to(p.x, p.z, space):
			_sideways(true)
			return
		if _leap(found[i][1], space):
			return


## In the air, legs spread.
func _fly(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	_jump.y -= G * delta
	_at += _jump * delta
	vel = _jump
	_up = _up.lerp(_land_up, 1.0 - exp(-10.0 * delta)).normalized()
	_still = 0.0
	if _mood_t <= 0.0:
		_at = _land
		_way = PackedVector3Array()
		_pace = 0.0
		_go(RUN, 0.0)
		_lie()
		_legs.plant(global_transform, space)
		return
	_lie()
	_legs.trail(delta, global_transform, Vector3(1.12, 0.0, 1.12), Vector3(0.0, 0.006, 0.0))


func _lie() -> void:
	var f := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	f = (f - _up * f.dot(_up)).normalized()
	global_transform = Transform3D(Basis(f.cross(_up), _up, -f) * size, _at - _up * _low * size)


## One claw scrapes the rock while the other is at its mouth.
func _scrape(delta: float) -> void:
	var want := Vector4(0.10, 0.10, 0.10, 0.10)          # held close under its face
	if _mood == FEED and _still > 0.4:
		var k := _clock * 3.4 + _own * 20.0
		var a := 0.5 - 0.5 * cos(k)
		var b := 0.5 + 0.5 * cos(k)
		want = Vector4(lerpf(-0.42, 0.42, a), lerpf(0.10, -0.32, a), lerpf(-0.42, 0.42, b), lerpf(0.10, -0.32, b))
	elif _mood == RUN and _way.is_empty():
		want = Vector4(0.45, 0.35, 0.45, 0.35)           # cornered: up and open
	elif _still > 3.0:
		return
	_claws = _claws.lerp(want, 1.0 - exp(-11.0 * delta))
	set_instance_shader_parameter("claws", _claws)
