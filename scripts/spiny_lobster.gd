class_name SpinyLobster
extends Walker
## A spiny lobster and its ledge in the lava (Seabed.DENS, lava_den_1), which it shares with
## others. By day it sits under the roof with its head to the open and its long antennae out,
## feeling the water; it points them at whoever comes near and backs into the rock from him.
## After dark it walks out over the bottom to look for something to eat, picking at it with its
## front legs, and before dawn it is under its roof again. If it is surprised out there it shoots
## off backwards, clapping its tail under it.

const SIZES := {"spiny_lobster_red": Vector2(1.00, 1.34), "spiny_lobster_green": Vector2(0.95, 1.22)}
const RANGE := 6.5           # metres from its ledge it goes
const PACE := 0.085          # m/s, looking for something to eat
const DAY := -0.09           # metres from the edge of the roof (out: more) at which it sits by day...
const DEEP := -0.42          # ...and out of reach of the diver
const CLAP := 0.36           # seconds from one stroke of its tail to the next
const NATURAL := Vector2(0.30, 0.48)         # up and outwards, how its antennae point by themselves
enum {REST, HIDE, WALK, HOME, IN, FLEE}
const MOODS := ["rest", "hide", "walk", "home", "in", "flee"]

var _out := Vector3.FORWARD                  # the way out from under the roof
var _hall := PackedVector3Array()            # the floor under the roof, from the back of it to the open
var _sit := 0.0                              # along it: where it sits...
var _deep := 0.0                             # ...and where it hides
var _pause := 0.0                            # it stops and eats
var _hurry := 0.0
var _stuck := 0
var _claps := 0
var _beat := 0.0
var _speed := Vector3.ZERO                   # while it swims
var _flex := 0.0
var _horns := Vector4.ZERO
var _light := 1.0
var _near := 99.0


## edge: the floor under the edge of the roof; out: the way out.
func setup(species: String, edge: Vector3, out: Vector3, seed_v: int) -> void:
	seen = 24.0
	_make(species, species, seed_v, SIZES[species], 0.036, 0.058)
	home = edge
	_at = edge
	_out = out
	_legs.stride = 0.042 * size


# ----------------------------------------------------------------- for the tests (FaunaTest)

func spine() -> PackedVector3Array:
	var xf := global_transform
	return PackedVector3Array([xf * Vector3(0.0, 0.045, -0.118), xf * Vector3(0.0, 0.050, -0.03), xf * Vector3(0.0, 0.042, 0.05)])


func girth() -> float:
	return 0.030 * size


func doing() -> String:
	return MOODS[_mood]


func front() -> Vector3:
	return _out


# ----------------------------------------------------------------- frame by frame

func _wake(space: PhysicsDirectSpaceState3D) -> bool:
	if _hall.is_empty():
		_chart(space)
		if _hall.is_empty():
			seen = 0.0           # no room for it here
			return false
	_begin(_hall, _sit)
	_yaw = yaw_of(_out)
	_hurry = 0.0
	_claps = 0
	_flex = 0.0
	_turns = [_hall[-1]]
	_pause = _rng.randf_range(0.0, 25.0)
	_go(REST, 0.0)
	# after dark most of them are out already
	if SeaCreature._night() > 0.6 and _rng.randf() < 0.75:
		_go(WALK, _rng.randf_range(60.0, 200.0))
		for i in _rng.randi_range(2, 8):
			_on(space, Vector3.INF)
		_s = _end()
		if _way.size() > 2:
			_yaw = yaw_of(_way[-1] - _way[-2])
		_pause = 0.0
	_at = _point(_s)
	_up = Vector3.UP
	_lie()
	_legs.plant(global_transform, space)
	reset_physics_interpolation()
	return true


## The floor of its place, found from the open end inwards: as far as there is room for its back.
func _chart(space: PhysicsDirectSpaceState3D) -> void:
	var pts := PackedVector3Array()
	var last := home
	for i in range(0, -13, -1):
		var p := home + _out * i * GAP
		p.y = last.y
		var f := _hit(p + Vector3.UP * 0.075, p + Vector3.DOWN * 0.12, space)
		if f.is_empty():
			break
		p = f["position"]
		if not _hit(p + Vector3.UP * 0.02, p + Vector3.UP * 0.115 * size, space).is_empty():
			break
		pts.append(p)
		last = p
	pts.reverse()
	if pts.size() < 9:
		return
	var edge := (pts.size() - 1) * GAP
	_begin(pts, 0.0)
	# and out over the sill
	if not (_lay(home + _out * 0.50, space) or _lay(home + _out * 0.35, space) or _lay(home + _out * 0.20, space)):
		return
	_hall = _floor
	_sit = maxf(edge + DAY, 0.13 * size)
	_deep = maxf(edge + DEEP, 0.10 * size)


func _live(delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	var night := SeaCreature._night()
	var body := SeaCreature.diver_line(pl)
	var eye := pl.camera.global_position
	var me := _at + Vector3.UP * 0.05
	_near = minf(eye.distance_to(me), Geometry3D.get_closest_point_to_segment(me, body[0], body[1]).distance_to(me))
	_hurry = maxf(_hurry - delta * 0.12, 0.0)
	match _mood:
		REST, HIDE:
			_stay(delta, eye, night)
		WALK, HOME:
			_roam(delta, eye, space, night)
		IN:
			# it turns round before the ledge and goes in tail first
			_go_along(delta, 0.10 + 0.14 * _hurry, _sit if _turn(delta, yaw_of(_out), 1.6) < 0.5 else _s)
			if absf(_s - _sit) < 0.02:
				_pause = _rng.randf_range(20.0, 60.0)
				_go(REST, 0.0)
		FLEE:
			_flee(delta, eye, body, space)
			_feel(delta, eye)
			return
	_flex = move_toward(_flex, 0.10 + 0.05 * sin(_clock * 0.7 + _own * 9.0), delta * 1.2)
	_stand(delta, space)
	if _pause > 0.0 and _mood == WALK and _near > 2.2:
		_pick()
	_feel(delta, eye)


## By day, under its roof.
func _stay(delta: float, eye: Vector3, night: float) -> void:
	var to := eye - _at
	var want := yaw_of(_out)
	if _near < 3.0:
		want += clampf(wrapf(yaw_of(to) - want, -PI, PI), -0.45, 0.45)
	else:
		want += 0.12 * sin(_clock * 0.09 + _own * 20.0)
	_turn(delta, want, 0.5)
	if _mood == REST:
		_go_along(delta, 0.05, _sit + 0.012 * sin(_clock * 0.23 + _own * 40.0))
		if _near < 0.95 + 0.35 * _own:
			_go(HIDE, _rng.randf_range(6.0, 12.0))
		elif night > 0.55 + 0.3 * _own:
			_pause -= delta
			if _pause <= 0.0 and _near > 1.8:
				_turns = [_hall[-1]]
				_go(WALK, _rng.randf_range(90.0, 240.0))
	else:
		_go_along(delta, 0.30, _deep)
		if _near < 1.6:
			_mood_t = maxf(_mood_t, 4.0)
		elif _mood_t <= 0.0:
			_go(REST, 0.0)


## Out on the bottom, by night.
func _roam(delta: float, eye: Vector3, space: PhysicsDirectSpaceState3D, night: float) -> void:
	if _near < 0.80:
		_startle()
		return
	if _mood == WALK and (night < 0.45 or _mood_t <= 0.0):
		_go(HOME, 0.0)
	var goal := Vector3.INF
	if _mood == HOME:
		while _turns.size() > 1 and _turns[-1].distance_to(_way[-1]) < 0.30:
			_turns.pop_back()
		goal = _turns[-1]
		if _turns.size() == 1 and goal.distance_to(_at) < 0.13:
			_begin(_hall, (_hall.size() - 1) * GAP)
			_go(IN, 0.0)
			return
	elif _way[-1].distance_to(home) > RANGE:
		goal = home
	if _end() - _s < 0.12 and (goal == Vector3.INF or goal.distance_to(_way[-1]) > 0.04):
		if _on(space, goal):
			_stuck = 0
		else:
			_stuck += 1
			if _stuck > 25:
				_stuck = 0
				if _mood == HOME and _turns.size() > 1:
					_turns.pop_back()
				else:
					_go(HOME if _mood == WALK else WALK, _rng.randf_range(10.0, 25.0))
	_pause -= delta
	if _pause < -6.0 and _mood == WALK and _hurry < 0.2 and _rng.randf() < 0.20 * delta:
		_pause = _rng.randf_range(5.0, 15.0)
	var quiet := _near < 2.2 and _hurry < 0.3 and _mood == WALK           # it stops, and feels for him
	var speed := 0.0 if _pause > 0.0 or quiet else PACE * (1.0 + 1.6 * _hurry) * (1.25 if _mood == HOME else 1.0)
	_go_along(delta, speed, _end())
	if quiet:
		_turn(delta, yaw_of(eye - _at), 0.6)
	elif speed > 0.0:
		var on := _point(_s + 0.12) - _point(_s - 0.02)
		_turn(delta, yaw_of(on), 1.1 + 1.5 * _hurry)
	_forget_way()


## The next stretch of its way: toward goal, or wherever it likes.
func _on(space: PhysicsDirectSpaceState3D, goal: Vector3) -> bool:
	var a := _way[-1]
	var way := a - _way[maxi(_way.size() - 4, 0)]
	way = Vector3(way.x, 0.0, way.z).normalized() if Vector2(way.x, way.z).length() > 0.02 else _out
	var hop := _rng.randf_range(0.35, 0.90)
	if goal != Vector3.INF:
		var to := goal - a
		to.y = 0.0
		if to.length() > 0.02:
			way = to.normalized()
		hop = minf(hop, to.length())
	else:
		way = way.rotated(Vector3.UP, _rng.randfn(0.0, 0.40))
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	for turn: float in [0.0, 0.45, -0.45, 1.0, -1.0, 1.7, -1.7]:
		if _lay(a + way.rotated(Vector3.UP, turn * side) * (hop if absf(turn) < 0.5 else minf(hop, 0.45)), space):
			if _mood == WALK:
				_remember(_way[-1])
			return true
	return false


## It has found something: one front leg after the other goes down to it and up to its mouth.
func _pick() -> void:
	for i in 2:
		var k := 0.5 - 0.5 * cos(_clock * 2.6 + i * PI)
		var side := 1.0 if i == 0 else -1.0
		_legs.use(i, global_transform, Vector3(side * lerpf(0.045, 0.012, k), lerpf(0.004, 0.030, k), lerpf(-0.195, -0.136, k)), 0.5)


# ----------------------------------------------------------------- off, backwards

func _startle() -> void:
	_go(FLEE, 0.0)
	_claps = _rng.randi_range(3, 5)
	_beat = 0.0
	_speed = Vector3.ZERO
	life.stir(_at)


func _flee(delta: float, eye: Vector3, body: PackedVector3Array, space: PhysicsDirectSpaceState3D) -> void:
	# round to face him first, and off
	var off := _turn(delta, yaw_of(eye - _at), 10.0 if _mood_t > -0.4 else 2.2)
	_beat -= delta
	if _beat <= 0.0 and _claps > 0 and (off < 0.8 or _mood_t < -0.4):
		_claps -= 1
		_beat = CLAP
		var away := -_ahead(_yaw)
		_speed = away * 1.9 + Vector3.UP * (0.55 if _at.y < home.y + 0.8 else 0.1)
	# the tail comes down hard and opens again more slowly
	var k := 1.0 - clampf(_beat / CLAP, 0.0, 1.0)
	_flex = 2.4 * smoothstep(0.0, 0.22, k) * (1.0 - smoothstep(0.30, 0.95, k)) if _claps > 0 or _beat > 0.0 else move_toward(_flex, 0.5, delta * 2.0)
	_speed = _speed * exp(-2.6 * delta)
	_speed.y = maxf(_speed.y - 0.75 * delta, -0.32)
	if _near < 0.60:                                     # round the diver, not through him
		var c := Geometry3D.get_closest_point_to_segment(_at, body[0], body[1])
		_speed += Vector3(_at.x - c.x, 0.0, _at.z - c.z).normalized() * (0.60 - _near) * 60.0 * delta
	_ball.transform = Transform3D(Basis.IDENTITY, _at + Vector3.UP * _high)
	_ball.motion = _speed * delta
	var free: float = space.cast_motion(_ball)[0]
	vel = _speed * free
	_at += _ball.motion * free
	if free < 0.98 and _speed.y > -0.1:
		_speed = Vector3(_speed.x * -0.2, minf(_speed.y, 0.0), _speed.z * -0.2)       # against a rock
		_claps = 0
	_up = _up.lerp((Vector3.UP - _ahead(_yaw) * 0.35 * _speed.length()).normalized(), 1.0 - exp(-8.0 * delta)).normalized()
	_lie()
	_legs.trail(delta, global_transform, Vector3(0.42, 0.0, 1.0), Vector3(0.0, 0.010, -0.055))       # drawn along behind
	if _claps == 0 and _beat < 0.05:
		var h := _hit(_at + Vector3.UP * 0.06, _at + Vector3.DOWN * 0.03, space)
		if not h.is_empty() or free < 0.5:
			if not h.is_empty():
				_at = h["position"]
			life.stir(_at)
			_begin(PackedVector3Array([_at]), 0.0)
			_hurry = 1.0
			_pause = 0.0
			_remember(_at)
			_go(HOME if _near > 1.5 and _rng.randf() < 0.7 else WALK, _rng.randf_range(20.0, 60.0))
			_legs.plant(global_transform, space)


# ----------------------------------------------------------------- its antennae

## They sweep the water slowly. The one on his side turns to whoever comes near, and both when
## he is close.
func _feel(delta: float, eye: Vector3) -> void:
	var want := Vector4(
			0.16 * sin(_clock * 0.37 + _own * 7.0) + 0.05 * sin(_clock * 1.3), 0.34 * sin(_clock * 0.29 + _own * 13.0) - 0.05,
			0.16 * sin(_clock * 0.41 + _own * 29.0) + 0.05 * sin(_clock * 1.1 + 2.0), 0.34 * sin(_clock * 0.33 + _own * 31.0) - 0.05)
	var quick := 1.4
	if _mood == FLEE:
		want = Vector4(-0.10, -0.42, -0.10, -0.42)       # drawn along behind
		quick = 9.0
	elif _near < 3.2:
		var to := global_transform.affine_inverse() * eye - Vector3(0.0, 0.05, -0.15)
		var aside := atan2(to.x, -to.z)
		var over := atan2(to.y, Vector2(to.x, to.z).length())
		if absf(aside) < 2.2:
			var fence := 0.09 * sin(_clock * 3.1 + _own * 5.0)
			var up := clampf(over - NATURAL.x, -0.35, 0.65)
			var both := smoothstep(1.9, 1.1, _near)
			var right := 1.0 if aside > 0.0 else both
			var left := both if aside > 0.0 else 1.0
			want = Vector4(lerpf(want.x + 0.12, up + fence, right), lerpf(want.y + 0.25, clampf(aside - NATURAL.y + 0.14, -0.62, 0.75), right),
					lerpf(want.z + 0.12, up - fence, left), lerpf(want.w + 0.25, clampf(-aside - NATURAL.y + 0.14, -0.62, 0.75), left))
			quick = 4.0
	if _mood in [REST, HIDE, IN] and _s < _sit + 0.10:
		want.x = clampf(want.x, -0.30, 0.10)             # the roof is low
		want.z = clampf(want.z, -0.30, 0.10)
	_horns = _horns.lerp(want, 1.0 - exp(-quick * delta))
	set_instance_shader_parameter("horns", _horns)
	set_instance_shader_parameter("flex", _flex)
	# less of the day comes in under the roof
	var shade := 1.0
	if _mood in [REST, HIDE, IN]:
		shade = lerpf(0.40, 1.0, smoothstep(_deep - 0.10, _sit + 0.08, _s))
	if absf(shade - _light) > 0.004 or _clock < 1.0:
		_light = lerpf(_light, shade, 0.2)
		set_instance_shader_parameter("dye", _dye * _light)
