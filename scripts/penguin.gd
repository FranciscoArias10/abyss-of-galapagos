class_name Penguin
extends SeaCreature
## The Galápagos penguin, the only one that lives on the equator. A colony (Rookery) spends the
## night on the lava of its coast. At dawn they jump into the sea and spend the day in rounds: a
## rest on the surface, all together, with now and then the face in the water to look for fish;
## then down, all within a second or two, short and shallow (some 4 m and 25 s), flying with
## their flippers; under a shoal and up through it, for they take the fish from below. In the
## evening they swim home, shoot out of the water and land on their feet. Ashore they waddle with
## the flippers held out, hop from rock to rock, preen, doze, and pant in the heat of noon. A few
## of them stay there all day, but for a bath.
## A quiet diver is worth a look; from one who comes after them they are off.
## Under water it swims as SeaCreature does; ashore it stands on its feet: _at is the ground
## between them, and the shader (BIRD) turns and moves feet, neck and tail.

const RUSH := 7.2             # m/s: the diver swims at 5.5
const HUNT := 3.4             # m/s, up through a shoal
const UPRIGHT := 1.40         # how far its body is raised to stand (radians)
const ANKLE := Vector3(0.029, -0.034, 0.177)      # of its right foot when it stands, at size 1 (limb_hind + leg_down of the shader)
const SOLE := 0.003           # metres under it
const WALK := 0.23            # m/s
const CYCLE := 0.155          # metres it gets on with two steps
const G := 9.8
## When its bill opens in a bray, from second to second (tools/gen_audio.py, sfx_bray)
const BRAY := [[0.0, 0.13], [0.30, 0.43], [0.60, 0.74], [1.02, 1.82], [2.18, 3.03], [3.38, 3.80]]
enum {STAND, PREEN, PANT, DOZE, LIE, SHAKE, CALL, GO, HOP, READY}
const ACTS := ["stand", "preen", "pant", "doze", "lie", "shake", "call", "walk", "hop", "ready"]
enum {OUT, BACK, HOMEWARD}

var rookery: Rookery
var loafer := false           # it spends the day ashore, but for a bath
# at sea
var _dived := 0               # the dive of the others it has taken part in
var _delay := 0.0             # it goes down so much later than the first
var _breath := 0.0            # seconds it can stay down
var _stage := OUT
var _passes := 0              # through the shoal, still to do
var _press := 0.0
var _curious := 20.0          # seconds until the diver is worth a look again
var _door := {}               # where it goes ashore, or into the sea
var _run := false             # on the straight way in to it
var _speed := 0.0
var _beats := 0.0
var _trail: GPUParticles3D
var _face_t := 0.0            # it has its face in the water
# in the air
var _landing := false
var _from := Vector3.ZERO
var _launch := Vector3.ZERO
var _air_t := 0.0
var _air_long := 1.0
var _was_pitch := 0.0
var _in_sea := true
# ashore
var _here := -1               # its place (Rookery.way); -1: none yet, and it is not seen
var _to := -1                 # where it is going
var _at := Vector3.ZERO
var _yaw := 0.0
var _act := STAND
var _act_t := 0.0
var _path := PackedInt64Array()
var _leg := 0
var _gait := 0.0
var _striding := 0.0
var _hurry := 1.0
var _wait := 0.0
var _stuck := 0.0             # seconds another one has been in its way
var _ground := 0.0            # the height it stands at
var _slope := 0.0
var _flat_lie := 0.0
var _bed := PackedInt64Array()               # the places it lies on
var _wetness := 0.0
var _gaze_t := 0.0
var _watch := 0.0             # seconds it keeps an eye on the diver
var _site_t := 0.0
var _call_t := 0.0
# how it holds itself, now
var _pitch := 0.0
var _neck := Vector2.ZERO     # raised, stretched
var _look := Vector2.ZERO     # where its bill points: over the horizon, to its left
var _gaze := Vector2.ZERO     # where it wants to look
var _wings := 1.0             # 1: along its flanks
var _bill := 0.0
var _knees := 0.0             # bent, 0..1
var _swimming := 1.0          # 0: its feet are under it
var _steps := Vector4.ZERO


func join(r: Rookery, i: int, seed_v: int) -> void:
	rookery = r
	loafer = i % 5 in [1, 3]
	_slot = Vector3(cos(i * 2.4), 0.0, sin(i * 2.4)) * (0.30 + 0.62 * sqrt(i))
	setup("penguin", r.raft + _slot + Vector3.DOWN * 0.4, seed_v, Rookery.RANGE)


## Whether this is an hour it spends in the water.
func _abroad() -> bool:
	var h := _hour()
	if loafer:
		return absf(h - 8.6 - 6.0 * _own) < 0.9
	return h > 5.5 + 0.9 * _own and h < 17.8 + 0.7 * _own


func at_sea() -> bool:
	return _mood != ASHORE and _mood != LEAP


## Back on the surface from the last dive, or not coming along.
func is_up() -> bool:
	return (_mood == BREATHE and _dived == rookery.dive) or _run or _stage == HOMEWARD or _mood == VISIT


func is_ashore() -> bool:
	return _mood == ASHORE and _here >= 0


## The ground between its feet.
func feet() -> Vector3:
	return _at


## The ground under it: that between its feet, and as far as its bill when it lies.
func ground() -> PackedVector3Array:
	var long := 0.46 * size if _act == LIE or _pitch < 0.8 else 0.01
	return PackedVector3Array([_at, _at + Vector3(-sin(_yaw), 0.0, -cos(_yaw)) * long])


## Whether it lies over p, or so near that nobody else has room there.
func covers(p: Vector3) -> bool:
	if not is_ashore() or _act != LIE:
		return false
	var its := ground()
	return Geometry3D.get_closest_point_to_segment(p, its[0], its[1]).distance_to(p) < 0.28


## The places it still has to walk over, or the one it stands at.
func road() -> PackedInt64Array:
	return _path.slice(maxi(_leg - 1, 0)) if _act == GO or _act == HOP else PackedInt64Array([_here])


## Whether it stands where a door lands, `at`, or is about to land there.
func is_at(door: Dictionary, at: Vector3) -> bool:
	if _run or (_mood == LEAP and _landing):
		return int(_door["id"]) == int(door["id"])
	return is_ashore() and Vector2(_at.x - at.x, _at.z - at.z).length() < 0.36


## The place it stands at or goes to; -1: none.
func place() -> int:
	return _to if _to >= 0 else _here


func _pick_target() -> void:
	target = home              # it goes where the others go
	_retarget = 1.0e6


func _process(delta: float) -> void:
	if not _began:
		_began = true
		_catch_up()
	var pl: Player = Game.instance.player if Game.instance else null
	var away := pl.global_position.distance_to(global_position) if pl else 0.0
	if at_sea() and not _run:
		if away > 160.0 and not _abroad():
			_catch_up()
		else:
			super(delta)
		return
	_idle_t += delta
	if _idle_t < _hold:
		return
	delta = minf(_idle_t, 0.25)
	_idle_t = 0.0
	_hold = _pace(away)
	_clock += delta
	_mood_t -= delta
	if away > 160.0:
		FarOff.sleep(self, _hold)
		visible = false
		if _mood != ASHORE or _abroad():
			_catch_up()
		return
	visible = _mood != ASHORE or _here >= 0
	wake(_flesh, visible and away < 16.0)
	if _mood == LEAP:
		_fly(delta)
	elif _run:
		_run_in(delta, pl)
	else:
		_ashore(delta, pl, away)


## Where it is at this hour, when nobody sees how it gets there.
func _catch_up() -> void:
	_run = false
	_leave_place()
	if _abroad():
		_mood = BREATHE
		_mood_t = 0.0
		_dived = rookery.dive
		_swimming = 1.0
		_pitch = 0.0
		_wetness = 1.0
		vel = Vector3.ZERO
		global_transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), rookery.raft + _slot + Vector3.DOWN * 0.05)
	else:
		_mood = ASHORE
		_wetness = 0.0


func _leave_place() -> void:
	rookery.hold(_here, false)
	_make_bed(false)
	_here = -1
	_to = -1


# ----------------------------------------------------------------- at sea

func _draught() -> float:
	return 0.045 if _mood == BREATHE else 0.32


func _wary() -> bool:
	return _mood != VISIT and _mood != BOLT


func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	var p := global_position
	if far or pl == null:
		_mood = BREATHE
		_dived = rookery.dive
		return (rookery.raft + _slot - p).limit_length(1.0)
	var eye := pl.camera.global_position
	var off := p - eye
	var d := maxf(off.length(), 0.01)
	_curious -= delta
	if _mood != BOLT and pl.submersion > 0.3:
		var chased := (d < 2.6 and pl.velocity.dot(off / d) > 1.6) or d < 0.72
		_press = _press + delta if chased else maxf(_press - 0.5 * delta, 0.0)
		if _press > 0.35:
			_press = 0.0
			_leave_diver()
			_mood = BOLT
			_mood_t = _rng.randf_range(2.0, 3.2)
			_breath = maxf(_breath, 12.0)
	var speed: float = _cfg[0]
	match _mood:
		BOLT:
			_breath -= delta
			if (_mood_t <= 0.0 and d > 8.0) or _mood_t < -8.0:
				_go_under(BACK)
			# away from him, now to this side, now to that
			var on := Vector3(off.x, 0.0, off.z).normalized()
			on = (on + on.cross(Vector3.UP) * 0.55 * sin(_clock * 2.6 + _own * 9.0)).normalized()
			on.y = clampf((minf(eye.y, -1.6) - p.y) * 0.4, -0.45, 0.3)
			return _arc(on.normalized() * RUSH * lerpf(1.0, 0.45, smoothstep(6.0, 12.0, d)), 1.9)
		VISIT:
			return _look_at_him(delta, pl, eye, off, d)
		STRIKE:
			_breath -= delta
			if _mood_t <= 0.0 or p.distance_to(target) < 0.5:
				_passes -= 1
				_mood = ROAM
				_stage = OUT if _passes > 0 and _breath > 7.0 and rookery.prey else BACK
			return (target - p).normalized() * HUNT
		ROAM:
			return _under_water(delta, speed)
	return _afloat(delta, pl, d)


## On the surface with the others, until one of them goes down.
func _afloat(delta: float, pl: Player, d: float) -> Vector3:
	var to := rookery.raft + _slot - global_position
	to.y = 0.0
	if not _abroad() and not rookery.doors.is_empty():
		_leave_diver()
		_door = rookery.way_in(global_position)
		_go_under(HOMEWARD)
	elif rookery.dive != _dived:
		_delay -= delta
		if _delay <= 0.0:
			_dived = rookery.dive
			_go_under(OUT)
	elif _curious <= 0.0 and rookery.visitor == null and d < 15.0 and d > 1.5 and pl.submersion > 0.3 and pl.velocity.length() < 2.5:
		rookery.visitor = self
		_mood = VISIT
		_mood_t = _rng.randf_range(9.0, 17.0)
		_breath = 28.0
		_ring = 1.0 if _rng.randf() < 0.5 else -1.0
	return to.limit_length(1.0) * (0.42 if to.length() < 5.0 else 0.9) + Vector3.UP * 0.8


func _go_under(stage: int) -> void:
	_mood = ROAM
	_stage = stage
	_breath = _rng.randf_range(20.0, 30.0) if stage == OUT else maxf(_breath, 9.0)
	_passes = _rng.randi_range(1, 3)
	_delay = _rng.randf_range(0.0, 1.7)       # (the next time)
	_face_t = 0.0
	_late = 0.0


func _under_water(delta: float, speed: float) -> Vector3:
	var p := global_position
	_breath -= delta
	var up_at := rookery.raft + _slot * 1.3
	match _stage:
		HOMEWARD:
			_late += delta
			var gate: Vector3 = _door["gate"]
			var off := gate - p
			if off.length() < 1.6 or (off.length() < 4.0 and _late > 14.0 and _see(p, gate)):
				# with a wave to lift it
				var wet: Vector3 = _door["wet"]
				if rookery.taken(_door, self):
					if _late > 6.0:
						_late = 0.0
						_door = rookery.way_in(p, _door)
				elif Rookery.now() - float(_door["t"]) > 1.4 and (Water.wave_height(wet.x, wet.z, Water.time() + p.distance_to(wet) / 2.9) > -0.08 or _late > 24.0):
					_door["t"] = Rookery.now()
					_run = true
					_speed = vel.length()
				return off * 0.2
			if _late > 45.0:
				_late = 0.0
				_door = rookery.way_in(p, _door)
			if off.length() > 9.0:
				off.y = -1.0 + 0.9 * sin(_clock * 0.55 + _own * 9.0) - p.y          # up for air now and then
			return off.normalized() * speed
		OUT:
			var to := Vector3(up_at.x, rookery.depth + 0.7 * sin(_clock * 0.8 + _own * 9.0), up_at.z)
			if rookery.prey:
				# under them first, as far as the ground lets it
				var m := rookery.prey.middle()
				to = m + Vector3(_slot.x * 0.6, -2.0 - 0.6 * _own, _slot.z * 0.6)
				to.y = maxf(to.y, Terrain.height_fast(to.x, to.z) + 0.8)
				var off := p.distance_to(to)
				_late += delta if off < 5.0 else 0.0
				if off < 1.3 or (off < 3.0 and p.y < m.y - 0.6) or _late > 3.0:
					_late = 0.0
					_mood = STRIKE
					_mood_t = 2.2
					target = m + Vector3(_rng.randf_range(-0.7, 0.7), 1.4, _rng.randf_range(-0.7, 0.7))
					return (target - p).normalized() * HUNT
			elif Vector2(to.x - p.x, to.z - p.z).length() < 3.0:
				_stage = BACK
			if _breath <= 0.0:
				_stage = BACK
			var on := (to - p).normalized()
			return (on + on.cross(Vector3.UP) * 0.30 * sin(_clock * 1.1 + _own * 17.0)) * speed * 1.1
	# up to the others
	var rise := Water.wave_height(p.x, p.z) - p.y
	if rise < 0.42:
		_mood = BREATHE
		_mood_t = 0.0
	var flat := Vector3(up_at.x - p.x, 0.0, up_at.z - p.z)
	return (flat.limit_length(1.0 + rise) + Vector3.UP * maxf(rise, 0.5) * clampf(5.0 / maxf(flat.length(), 1.0), 0.25, 1.0)).normalized() * speed


## Round the diver once or twice, an eye on him, and back to the others.
func _look_at_him(delta: float, pl: Player, eye: Vector3, off: Vector3, d: float) -> Vector3:
	var speed: float = _cfg[0]
	_breath -= delta
	if _mood_t <= 0.0 or _breath <= 0.0 or d > 22.0 or pl.submersion < 0.3:
		_leave_diver()
		_go_under(BACK)
	var side := Vector3(off.x, 0.0, off.z)
	var r := maxf(side.length(), 0.01)
	side /= r
	var want := 1.9 + 0.5 * sin(_clock * 0.6)
	var go := (side.cross(Vector3.UP) * _ring - side * clampf((r - want) * 1.1, -1.2, 1.6)).normalized() * speed * (0.72 + 0.25 * sin(_clock * 0.9))
	go.y = clampf((eye.y - 0.05 + 0.45 * sin(_clock * 0.8) - global_position.y) * 1.5, -1.3, 1.3)
	return go


func _leave_diver() -> void:
	if rookery.visitor == self:
		rookery.visitor = null
		_curious = _rng.randf_range(30.0, 75.0)


func _see(a: Vector3, b: Vector3) -> bool:
	_ray.from = a
	_ray.to = b
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


## At full speed to where it jumps out.
func _run_in(delta: float, pl: Player) -> void:
	var off := (_door["wet"] as Vector3) - global_position
	var d := off.length()
	_speed = move_toward(_speed, 3.2, 3.0 * delta)
	if pl and pl.global_position.distance_to(global_position) < 1.2:
		_run = false
		_mood = BOLT                 # not with the diver in the way
		_mood_t = 2.0
		return
	if d <= _speed * delta + 0.02:
		_run = false
		if rookery.taken(_door, self):
			_go_under(HOMEWARD)          # one of them has just gone to stand there
			_door = rookery.way_in(global_position, _door)
			return
		_door["t"] = Rookery.now()
		var at := rookery.way.get_point_position(_door["id"])
		_yaw = atan2(-off.x, -off.z)
		_leap(at + _over(1.15), true)
		return
	vel = off / d * _speed
	global_position += vel * delta
	_turn_to(delta)
	_animate(delta, _speed)


func _turn_to(delta: float) -> void:
	if _mood != BREATHE or vel.length() < 0.02:
		super(delta)
		return
	# afloat it turns without haste, and rides the waves
	var flat := Vector3(vel.x, 0.0, vel.z)
	var b := global_transform.basis.orthonormalized()
	var fwd := Vector3(-b.z.x, 0.0, -b.z.z).normalized()
	if flat.length() > 0.10:
		fwd = fwd.slerp(flat.normalized(), 1.0 - exp(-1.3 * delta)).normalized() if fwd.dot(flat) > -0.99 * flat.length() else fwd.rotated(Vector3.UP, delta)
	var p := global_position
	var up := Vector3(Water.wave_height(p.x - 0.3, p.z) - Water.wave_height(p.x + 0.3, p.z), 0.6, Water.wave_height(p.x, p.z - 0.3) - Water.wave_height(p.x, p.z + 0.3)).normalized()
	up = up.lerp(Vector3.UP, 0.35).normalized()
	var on := (fwd - up * fwd.dot(up)).normalized()
	global_transform.basis = b.slerp(Basis.looking_at(on, up) * Basis(Vector3.RIGHT, 0.07), 1.0 - exp(-6.0 * delta))      # its rump lies lower than its breast
	_bank = 0.0


## How it moves in the water. Down there it beats its flippers a few times and glides; on the
## surface it paddles with its feet and looks about, or puts its face in to look for fish.
func _animate(delta: float, spd: float) -> void:
	var p := global_position
	var up := _mood == BREATHE and not _run
	var top := Water.wave_height(p.x, p.z) if p.y > -1.5 else 0.0
	var amount := 0.0
	var rate := 0.0
	var neck := Vector2.ZERO
	var look := Vector2.ZERO
	var wings := 0.0
	var steps := Vector4.ZERO
	if up:
		if p.y > top - 0.42 and not has_meta("freeze_speed"):
			global_position.y = move_toward(p.y, top - _draught(), 1.6 * delta)           # it rides on the waves
		_gaze_about(delta, 1.1)
		_face_t -= delta
		if _face_t < -6.0 - 9.0 * _own:
			_face_t = _rng.randf_range(1.5, 3.8)
		neck = Vector2(1.18, 0.75)
		look = _gaze
		var pl: Player = Game.instance.player if Game.instance else null
		if pl and pl.submersion < 0.95 and pl.camera.global_position.distance_to(p) < 6.0:
			look = _towards(pl.camera.global_position)
		if _face_t > 0.0:
			neck = Vector2(0.30, 0.35)
			look = Vector2(-0.62, 0.25 * sin(_clock * 1.7))
		wings = 1.0
		_phase += delta * (3.0 + 9.0 * spd)
		var k := 0.35 + minf(spd * 1.4, 1.0)
		steps = Vector4(0.020 * sin(_phase), 0.012 * cos(_phase), -0.020 * sin(_phase), -0.012 * cos(_phase)) * k
	else:
		_beats += delta * (0.75 if _mood == ROAM or _mood == VISIT else 0.0)
		var glide := smoothstep(0.62, 0.70, fposmod(_beats * 0.42 + _own, 1.0)) * smoothstep(1.0, 0.94, fposmod(_beats * 0.42 + _own, 1.0)) if _mood != STRIKE and _mood != BOLT and not _run else 0.0
		amount = 1.0 - glide
		wings = 0.78 * glide
		rate = 11.0 + 3.2 * minf(spd, 5.0)
		_phase += delta * rate * (1.0 - 0.7 * glide)
		if _mood == VISIT and Game.instance:
			look = _towards(Game.instance.player.camera.global_position)
			look = Vector2(clampf(look.x, -0.5, 0.5), clampf(look.y, -0.9, 0.9))
	var q := 1.0 - exp(-6.0 * delta)
	_swimming = 1.0
	_pitch = asin(clampf(-global_transform.basis.z.normalized().y, -1.0, 1.0))
	_neck = _neck.lerp(neck, 1.0 - exp(-3.5 * delta))
	_look = _look.lerp(look, q)
	_wings = lerpf(_wings, wings, q)
	_bill = lerpf(_bill, 0.5 if _mood == STRIKE and _mood_t < 1.2 and _mood_t > 0.9 else 0.0, 1.0 - exp(-14.0 * delta))
	_steps = steps
	_wetness = 1.0
	_show(amount)
	_body.set_instance_shader_parameter("tail", Vector2(clampf(-_turn * 0.9, -0.5, 0.5), 0.0))
	if not up and p.distance_to(Game.instance.player.global_position if Game.instance else p) < 32.0:
		if _trail == null:
			_trail = AssetFactory.make_bubbles(46, 1.7, 0.016, Vector3(0.045, 0.03, 0.12), 0.0)
			_trail.one_shot = false
			add_child(_trail)
		_trail.emitting = spd > 2.1 or _mood == ROAM and _stage == OUT and _breath > 17.0
	elif _trail:
		_trail.emitting = false


## Where a point is for its head, as _look counts it.
func _towards(q: Vector3) -> Vector2:
	var b := global_transform.basis.orthonormalized()
	var to := q - (global_position - b.z * 0.16)
	if at_sea():
		to = b.inverse() * to
		return Vector2(clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.9, 0.7), clampf(atan2(-to.x, -to.z), -1.5, 1.5))
	to = to.rotated(Vector3.UP, -_yaw)
	return Vector2(clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.7, 0.8), clampf(atan2(-to.x, -to.z), -1.5, 1.5))


## It turns its head at once from one thing to the next, as birds do.
func _gaze_about(delta: float, wide: float) -> void:
	_gaze_t -= delta
	if _gaze_t <= 0.0:
		_gaze_t = _rng.randf_range(0.5, 3.4)
		_gaze = Vector2(_rng.randf_range(-0.16, 0.22), _rng.randf_range(-wide, wide)) if _rng.randf() < 0.75 else Vector2.ZERO


# ----------------------------------------------------------------- into the air, and down again

## From where it is to `to`, as a ball flies.
func _leap(to: Vector3, landing: bool) -> void:
	_mood = LEAP
	_landing = landing
	_in_sea = landing
	if _trail:
		_trail.emitting = false
	_from = global_position
	var top := maxf(to.y, _from.y) + (0.13 if landing else 0.11)
	var vy := sqrt(2.0 * G * (top - _from.y))
	_air_long = vy / G + sqrt(2.0 * (top - to.y) / G)
	_launch = Vector3((to.x - _from.x) / _air_long, vy, (to.z - _from.z) / _air_long)
	_air_t = 0.0
	_was_pitch = _pitch


func _fly(delta: float) -> void:
	_air_t += delta
	var t := minf(_air_t, _air_long)
	var k := t / _air_long
	var p := _from + Vector3(_launch.x, _launch.y - 0.5 * G * t, _launch.z) * t
	vel = Vector3(_launch.x, _launch.y - G * t, _launch.z)
	var course := atan2(vel.y, Vector2(vel.x, vel.z).length())
	if _landing:
		_pitch = lerpf(lerpf(_was_pitch, course, smoothstep(0.0, 0.2, k)), 1.15, smoothstep(0.35, 0.92, k))
		_swimming = 1.0 - smoothstep(0.35, 0.80, k)
		_wings = lerpf(_wings, 0.30, 1.0 - exp(-9.0 * delta))
		_steps = Vector4(0.02, 0.0, 0.02, 0.0) * smoothstep(0.4, 0.9, k)
	else:
		_pitch = lerpf(_was_pitch, course, smoothstep(0.12, 0.85, k))
		_swimming = smoothstep(0.15, 0.60, k)
		_wings = lerpf(_wings, 0.55 if k < 0.5 else 1.0, 1.0 - exp(-9.0 * delta))
		_steps = Vector4.ZERO
	_neck = _neck.lerp(Vector2(0.25, 0.2) if _landing and k > 0.4 else Vector2.ZERO, 1.0 - exp(-7.0 * delta))
	_look = _look.lerp(Vector2(-0.3 - _pitch if _landing and k > 0.4 else 0.0, 0.0), 1.0 - exp(-8.0 * delta))
	_bill = 0.0
	global_transform = Transform3D(_posture(0.0), p)
	var sea := Water.wave_height(p.x, p.z)
	if (p.y < sea) != _in_sea:
		_in_sea = not _in_sea
		rookery.splash(Vector3(p.x, sea, p.z), 0.55 if _landing else 0.8)
	_show(0.0, _landing and k > 0.35)
	if _landing and k >= 1.0:
		_mood = ASHORE
		_act = STAND
		_act_t = _rng.randf_range(1.2, 3.0)
		_here = _door["id"]
		_to = -1
		_at = rookery.way.get_point_position(_here)
		_ground = _at.y
		_knees = 1.0
		_striding = 0.0
		_hurry = 1.0
	elif not _landing and (p.y < sea - 0.22 or k >= 1.0):
		_dived = rookery.dive
		_under = 0.2
		vel *= 0.75
		_go_under(OUT)


## The body with its feet under it: turned to where it looks, leaning over to its right by `roll`.
func _posture(roll: float) -> Basis:
	return Basis(Vector3.UP, _yaw) * Basis(Vector3.BACK, -roll) * Basis(Vector3.RIGHT, _pitch)


## Its middle over the ground between its feet, raised by `pitch`.
func _over(pitch: float) -> Vector3:
	return Vector3.UP * SOLE * size - Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, pitch) * Vector3(0.0, ANKLE.y, ANKLE.z) * size


# ----------------------------------------------------------------- ashore

func _ashore(delta: float, pl: Player, away: float) -> void:
	if _here < 0:
		# its rocks have just been charted, or it came home unseen
		if rookery.charted and not rookery.spots.is_empty():
			_here = rookery.free_spot(self)
			if _here >= 0:
				rookery.hold(_here, true)
				_at = rookery.way.get_point_position(_here)
				_ground = _at.y
				_yaw = _rng.randf() * TAU
				_pitch = UPRIGHT
				_swimming = 0.0
				_act = STAND
				_act_t = _rng.randf_range(0.0, 4.0)
		return
	_act_t -= delta
	_wetness = move_toward(_wetness, 0.0, delta / 80.0)
	var pitch := UPRIGHT + 0.05 * sin(_own * 40.0)
	var neck := Vector2(0.30, 0.25)
	var look := _gaze
	var wings := 1.0
	var bill := 0.0
	var quick := 9.0
	var roll := 0.0
	_gaze_about(delta, 1.2)
	if pl and _act != HOP and _act != READY:
		_mind_him(delta, pl, away)
	if _act_t <= 0.0 and _act < GO:
		_next_act()
	match _act:
		PREEN:
			_site_t -= delta
			if _site_t <= 0.0:
				_site_t = _rng.randf_range(1.6, 4.5)
				var left := 1.0 if _rng.randf() < 0.5 else -1.0
				_gaze = [Vector2(-1.15, 0.35 * left), Vector2(-0.85, 1.05 * left), Vector2(-0.45, 1.75 * left)][_rng.randi() % 3]
			_gaze_t = 1.0
			pitch = 1.36
			neck = Vector2(0.16, 0.35)
			look = _gaze + Vector2(0.06, 0.05) * sin(_clock * 23.0) * maxf(sin(_clock * 2.3), 0.0) + Vector2(0.10 * sin(_clock * 1.9), 0.0)
			bill = 0.07 + 0.07 * sin(_clock * 31.0)
			quick = 6.0
			wings = 0.86 if absf(_gaze.y) > 0.7 else 1.0
		PANT:
			neck = Vector2(0.30, 0.55)
			look = Vector2(0.10, _gaze.y * 0.6)
			bill = 0.30 + 0.07 * sin(_clock * 15.0)
			wings = 0.56 + 0.05 * sin(_clock * 0.4 + _own * 9.0)
		DOZE:
			pitch = 1.24 + 0.012 * sin(_clock * 1.4)
			neck = Vector2(0.08, 0.0)
			look = Vector2(-0.42, (0.55 if _own > 0.5 else -0.45))
			quick = 1.6
		LIE:
			pitch = 0.10 + _flat_lie
			neck = Vector2(0.55, 0.25) if _own > 0.4 or away < 5.0 else Vector2(0.16, 0.0)
			look = Vector2(0.02, _gaze.y * 0.7) if _own > 0.4 or away < 5.0 else Vector2(-0.10, 0.25)
			quick = 3.0
			if _bed.is_empty():
				_make_bed(true)
		SHAKE:
			var w := sin(PI * clampf(_act_t / 1.1, 0.0, 1.0))
			look = Vector2(0.05, 0.42 * w * sin(_clock * 46.0))
			roll = 0.05 * w * sin(_clock * 46.0 + 0.8)
			wings = 1.0 - 0.35 * w * (0.6 + 0.4 * sin(_clock * 40.0))
			quick = 40.0
		CALL:
			if _call_t < 0.0 and _call_t + delta >= 0.0 and pl and away < 60.0:
				# (from the air little of it gets into the water)
				Audio.play_at("penguin_bray", global_position + Vector3.UP * 0.2, -14.0 if pl.submersion < 0.95 else -34.0, 60.0, 0.07)
			_call_t += delta
			var puff := 0.0
			for s: Array in BRAY:
				puff = maxf(puff, smoothstep(float(s[0]) - 0.05, float(s[0]) + 0.05, _call_t) * (1.0 - smoothstep(float(s[1]) - 0.09, float(s[1]) + 0.05, _call_t)))
			pitch = 1.46
			neck = Vector2(0.22, 0.95)
			look = Vector2(0.92 + 0.12 * puff, 0.0)
			bill = 0.08 + 0.62 * puff
			wings = 0.52 - 0.12 * puff
		GO:
			pitch = 1.28
			neck = Vector2(0.28, 0.15)
			look = Vector2(-0.28, 0.0)
			wings = 0.60
			_walk(delta)
		HOP:
			pitch = 1.16
			neck = Vector2(0.26, 0.35)
			look = Vector2(-0.35, 0.0)
			wings = 0.44
			_hop(delta)
		READY:
			pitch = lerpf(0.86, 1.25, clampf(_act_t / 1.4, 0.0, 1.0))
			neck = Vector2(0.18, 0.5)
			look = Vector2(-0.55, 0.0)
			wings = 0.62
			if _get_ready(delta):
				return
	if _mood != ASHORE:
		return
	if _act != LIE and not _bed.is_empty():
		_make_bed(false)
	if _watch > 0.0 and pl and _act in [STAND, PANT, LIE]:
		look = _towards(pl.camera.global_position)
	_pitch = lerpf(_pitch, pitch, 1.0 - exp(-(1.7 if _act == LIE or _pitch < 0.8 else 5.0) * delta))
	_neck = _neck.lerp(neck, 1.0 - exp(-3.5 * delta))
	_look = _look.lerp(look, 1.0 - exp(-quick * delta))
	_wings = lerpf(_wings, wings, 1.0 - exp(-(quick if _act == SHAKE else 5.0) * delta))
	_bill = lerpf(_bill, bill, 1.0 - exp(-18.0 * delta))
	_swimming = clampf((0.75 - _pitch) / 0.5, 0.0, 0.94)
	if _act != GO:
		_striding = move_toward(_striding, 0.0, 5.0 * delta)
	_knees = move_toward(_knees, 0.0, 3.2 * delta)
	_stand_there(delta, roll, away < 15.0)


## Its feet on the rock, each at its own height, and its body over them; walking it leans over
## the foot it stands on.
func _stand_there(delta: float, roll: float, near: bool) -> void:
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	roll += 0.13 * _striding * cos(TAU * (_gait - 0.29))
	var high := [_at.y, _at.y]
	var ahead := [0.0, 0.0]
	var lift := [0.0, 0.0]
	var slope := 0.0
	var space := get_world_3d().direct_space_state if near else null
	for i in 2:
		var u := fposmod(_gait + 0.5 * i, 1.0)
		if u < 0.58:
			ahead[i] = lerpf(0.29, -0.29, u / 0.58)
		else:
			var w := (u - 0.58) / 0.42
			ahead[i] = lerpf(-0.29, 0.29, smoothstep(0.0, 1.0, w))
			lift[i] = 0.017 * sin(PI * w) * _striding
		ahead[i] = float(ahead[i]) * CYCLE * _striding
		if space and _act != HOP:
			var foot := _at + right * (0.029 if i == 0 else -0.029) * size + fwd * (float(ahead[i]) + 0.018)
			_ray.from = foot + Vector3.UP * 0.22
			_ray.to = foot + Vector3.DOWN * 0.22
			var h := space.intersect_ray(_ray)
			if not h.is_empty():
				high[i] = (h["position"] as Vector3).y
				var n: Vector3 = h["normal"]
				slope += 0.5 * clampf(atan2(-n.dot(fwd), n.y), -0.5, 0.5)
	if _act == HOP:
		_ground = _at.y
		slope = 0.0
	else:
		_ground = lerpf(_ground, maxf(high[0], high[1]), 1.0 - exp(-14.0 * delta))
	_slope = lerpf(_slope, slope, 1.0 - exp(-9.0 * delta))
	var b := _posture(roll)
	var low := smoothstep(0.95, 0.15, _pitch)          # lying, on its belly and not on its feet
	var at := Vector3(_at.x, _ground, _at.z) + right * 0.006 * sin(TAU * (_gait - 0.04)) * _striding
	global_transform = Transform3D(b, at + Vector3.UP * (SOLE - 0.014 * _knees + 0.021 * low) * size - b * Vector3(0.0, ANKLE.y, ANKLE.z) * size)
	for i in 2:
		var hang := (b.x * ANKLE.x * (1.0 if i == 0 else -1.0)).y * size
		var up: float = clampf((float(high[i]) - _ground - hang) / size + 0.014 * _knees, -0.045, 0.02) + float(lift[i])
		if _act == HOP:
			up = -0.006
		if i == 0:
			_steps = Vector4(float(ahead[0]) / size, up, 0.0, 0.0)
		else:
			_steps.z = float(ahead[1]) / size
			_steps.w = up
	_steps *= 1.0 - low
	vel = Vector3.ZERO
	_show(0.0, true)


## Hands it all to the shader.
func _show(amount: float, on_feet := false) -> void:
	_body.set_instance_shader_parameter("swim_phase", _phase)
	_body.set_instance_shader_parameter("swim_amount", amount)
	_body.set_instance_shader_parameter("fold", _wings)
	_body.set_instance_shader_parameter("jaw_open", _bill)
	_body.set_instance_shader_parameter("steps", _steps)
	_body.set_instance_shader_parameter("crane", _neck)
	_body.set_instance_shader_parameter("nod", Vector2(_look.x - (_pitch if on_feet else 0.0) - _neck.x, _look.y) if on_feet or _mood == BREATHE else _look)
	_body.set_instance_shader_parameter("stand", (PI - _pitch + _slope) * (1.0 - _swimming) if on_feet else 0.0)
	_body.set_instance_shader_parameter("dry", 0.75 * (1.0 - _wetness))


## What it does next.
func _next_act() -> void:
	if _abroad():
		var out := rookery.way_out(_here)
		if not out.is_empty():
			_door = out
			_go_to(out["id"])
			if _act == GO:
				return
	var h := _hour()
	var r := _rng.randf()
	if _here in rookery.doors.map(func(d: Dictionary) -> int: return d["id"]) or rookery._at(_here).y < Rookery.DRY:
		_go_to(rookery.free_spot(self))           # up from the water's edge
		return
	if _night() > 0.55:
		_act = DOZE if r < 0.80 else (LIE if r < 0.90 and _find_bed() else STAND)
		_act_t = _rng.randf_range(4.0, 12.0) if _act == STAND else _rng.randf_range(50.0, 150.0)
		return
	if Rookery.now() - rookery.brayed < 12.0 and Rookery.now() - rookery.brayed > 2.5 and r < 0.4:
		_bray()              # one bray calls for another
	elif _rng.randf() < 0.75 * clampf(1.6 - absf(h - 13.0) / 1.9, 0.0, 1.0) and _act != PANT:
		_act = PANT
		_act_t = _rng.randf_range(14.0, 40.0)
	elif r < 0.30:
		_act = PREEN
		_act_t = _rng.randf_range(8.0, 26.0)
	elif r < 0.52:
		_act = STAND
		_act_t = _rng.randf_range(5.0, 16.0)
	elif r < 0.70:
		_go_to(rookery.free_spot(self))
	elif r < 0.79:
		_act = SHAKE
		_act_t = 1.1
	elif r < 0.87:
		_act = DOZE
		_act_t = _rng.randf_range(16.0, 45.0)
	elif r < 0.94 and _find_bed():
		_act = LIE
		_act_t = _rng.randf_range(25.0, 70.0)
	elif h < 10.0 or h > 15.5:
		_bray()
	else:
		_act = STAND
		_act_t = _rng.randf_range(4.0, 9.0)


func _bray() -> void:
	_act = CALL
	_act_t = 4.9
	_call_t = -0.7               # its head goes up first
	rookery.brayed = Rookery.now()


## It looks at a diver who comes near, and goes on with its own things when he keeps still; it
## walks off from one who comes nearer, or into the sea.
func _mind_him(delta: float, pl: Player, away: float) -> void:
	_watch -= delta
	var stirs := pl.velocity.length() > 0.5
	if away < 7.0 and (stirs and _watch < 1.5 or _watch < -9.0 - 12.0 * _own):
		_watch = _rng.randf_range(2.0, 4.5)
	elif away >= 7.0:
		_watch = -5.0
	if away > 3.0 or _act == GO:
		return
	if stirs and _act != STAND and _act_t > 0.4:
		_act = STAND
		_act_t = _rng.randf_range(2.0, 4.0)
	if away > (1.7 if stirs else 1.0):
		return
	# as far from him as it gets
	var best := -1
	var most := pl.global_position.distance_to(_at) + 0.8
	for s in rookery.spots:
		var d := pl.global_position.distance_to(rookery._at(s))
		if d > most and rookery.penguins.all(func(o: Penguin) -> bool: return o == self or o.place() != s):
			most = d
			best = s
	if best >= 0 and _rng.randf() < 0.7:
		_go_to(best)
	else:
		var out := rookery.way_out(_here)
		if not out.is_empty():
			_door = out
			_go_to(out["id"])
	_hurry = 1.7


## Whether the rock is level enough before it to lie down.
func _find_bed() -> bool:
	var space := get_world_3d().direct_space_state
	for i in 8:
		var yaw := _rng.randf() * TAU
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var h := PackedFloat32Array()
		for d: float in [0.0, 0.12, 0.24, 0.36]:
			_ray.from = _at + fwd * d + Vector3.UP * 0.3
			_ray.to = _at + fwd * d + Vector3.DOWN * 0.3
			var hit := space.intersect_ray(_ray)
			h.append((hit["position"] as Vector3).y if not hit.is_empty() else -9.0)
		var rise := (h[3] - h[0]) / 0.36
		if absf(rise) < 0.22 and absf(h[1] - lerpf(h[0], h[3], 0.33)) < 0.025 and absf(h[2] - lerpf(h[0], h[3], 0.67)) < 0.025:
			var room := PhysicsShapeQueryParameters3D.new()
			var body := CapsuleShape3D.new()
			body.radius = 0.075
			body.height = 0.46
			room.shape = body
			room.collision_mask = 1 | WorldDecor.LIVING
			room.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, atan(rise) - PI * 0.5), _at + fwd * 0.20 + Vector3.UP * (0.115 + rise * 0.20))
			if not space.intersect_shape(room, 1).is_empty() or _bird_on(_at, _at + fwd * 0.46 * size):
				continue
			_yaw = _yaw if absf(wrapf(yaw - _yaw, -PI, PI)) < 0.3 else yaw
			_flat_lie = atan(rise)
			return true
	return false


## Whether another one stands there, lies there or is on its way to it.
func _bird_on(a: Vector3, b: Vector3) -> bool:
	for o in rookery.penguins:
		if o != self and o.is_ashore():
			var its := o.ground()
			var near := Geometry3D.get_closest_points_between_segments(a, b, its[0], its[1])
			var to := rookery._at(o.place())
			if near[0].distance_to(near[1]) < 0.28 or Geometry3D.get_closest_point_to_segment(to, a, b).distance_to(to) < 0.28:
				return true
	return false


## The others walk round it while it lies.
func _make_bed(on: bool) -> void:
	if on:
		var under := ground()
		_bed = rookery.lie(_here, under[0], under[1])
	else:
		rookery.weigh(_bed, -1)
		_bed.clear()


# ----------------------------------------------------------------- on foot

func _go_to(id: int) -> void:
	_act = STAND
	_act_t = _rng.randf_range(2.0, 6.0)
	if id < 0 or id == _here:
		return
	rookery.hold(_here, false)
	_path = rookery.way.get_id_path(_here, id)
	if _path.size() < 2:
		rookery.hold(_here, true)
		return
	_to = id
	_act = GO
	# (from in between two places it goes back to the last one first)
	var from := rookery.way.get_point_position(_here)
	_leg = 1 if Vector2(from.x - _at.x, from.z - _at.z).length() < 0.05 else 0
	_wait = 0.0
	_hurry = 1.0


func _walk(delta: float) -> void:
	if _leg >= _path.size():
		_arrive()
		return
	var q := rookery.way.get_point_position(_path[_leg])
	var to := Vector2(q.x - _at.x, q.z - _at.z)
	var d := to.length()
	var turn := wrapf(atan2(-to.x, -to.y) - _yaw, -PI, PI) if d > 0.03 else 0.0
	if d > 0.001 and _blocked(delta, to / d):
		return
	var before := rookery.way.get_point_position(_path[maxi(_leg - 1, 0)])
	var step := clampf(turn, -2.6 * delta * _hurry, 2.6 * delta * _hurry)
	_yaw += step
	var speed := WALK * _hurry * (1.0 - 0.9 * smoothstep(0.25, 0.9, absf(turn)))
	if _leg > 0 and not Rookery.is_step(before, q):
		# a hop: it turns to it and looks down first
		speed = 0.0
		if absf(turn) < 0.15:
			_wait += delta
			_knees = minf(_knees + 6.0 * delta, 1.0)
			if _wait > 0.28 / _hurry + 0.35 * _own:
				_wait = 0.0
				_from = _at
				var top := maxf(q.y, _at.y) + 0.07
				var vy := sqrt(2.0 * G * (top - _at.y))
				_air_long = vy / G + sqrt(2.0 * (top - q.y) / G)
				_launch = Vector3((q.x - _at.x) / _air_long, vy, (q.z - _at.z) / _air_long)
				_air_t = 0.0
				_act = HOP
				return
	_striding = move_toward(_striding, 1.0 if speed > 0.02 or absf(turn) > 0.2 else 0.0, 5.0 * delta)
	_gait += (speed * delta + 0.045 * absf(step)) / CYCLE
	if d <= speed * delta + 0.004:
		_at = q
		_leg += 1
		return
	if speed > 0.0:
		_at.x += to.x / d * speed * delta
		_at.z += to.y / d * speed * delta
		_at.y = lerpf(q.y, before.y, clampf(d / maxf(Vector2(q.x - before.x, q.z - before.z).length(), 0.01), 0.0, 1.0))


## Whether another one is in its way. Of two that meet, one waits and then steps aside; round
## one that stands there it looks for another way.
func _blocked(delta: float, on: Vector2) -> bool:
	var who: Penguin = null
	for o in rookery.penguins:
		if o == self or not o.is_ashore():
			continue
		# (one that lies is as long as it is: its feet, its breast and its bill)
		var its := o.ground()
		for t: float in ([0.0, 0.5, 1.0] if its[0].distance_to(its[1]) > 0.1 else [0.0]):
			var p := its[0].lerp(its[1], t)
			var off := Vector2(p.x - _at.x, p.z - _at.z)
			var gap := off.length()
			if gap > 0.62 or off.dot(on) < 0.0 or absf(off.cross(on)) > (0.25 if t == 0.0 else 0.19):
				continue
			if o._act == GO and get_instance_id() < o.get_instance_id() and gap > 0.36:
				continue
			who = o
			break
		if who:
			break
	if who == null:
		_stuck = 0.0
		return false
	_striding = move_toward(_striding, 0.0, 5.0 * delta)
	_stuck += delta
	var meets := who._act == GO or who._act == HOP
	if _stuck > (0.4 if meets and get_instance_id() > who.get_instance_id() else 1.8 + 2.0 * _own):
		_stuck = 0.0
		_here = _path[maxi(_leg - 1, 0)]
		_to = -1
		var there := rookery.aside(_here, who) if meets else -1
		_go_to(there if there >= 0 else rookery.free_spot(self))
	return true


func _hop(delta: float) -> void:
	_air_t += delta
	var t := minf(_air_t, _air_long)
	_at = _from + Vector3(_launch.x, _launch.y - 0.5 * G * t, _launch.z) * t
	_knees = 0.0
	if _air_t >= _air_long:
		_at = rookery.way.get_point_position(_path[_leg])
		_knees = 1.0
		_leg += 1
		_act = GO
		_wait = -0.12


func _arrive() -> void:
	_here = _to
	_to = -1
	if not _door.is_empty() and _here == int(_door["id"]) and (_abroad() or _hurry > 1.0):
		_act = READY
		_act_t = _rng.randf_range(0.9, 2.2)
		return
	rookery.hold(_here, true)
	_act = STAND
	_act_t = _rng.randf_range(3.0, 9.0)


## On the edge it turns to the sea, leans over and waits for a wave; then it jumps, head first.
## True: it is off.
func _get_ready(delta: float) -> bool:
	var wet: Vector3 = _door["wet"]
	var turn := wrapf(atan2(-(wet.x - _at.x), -(wet.z - _at.z)) - _yaw, -PI, PI)
	var step := clampf(turn, -2.4 * delta, 2.4 * delta)
	_yaw += step
	_gait += 0.045 * absf(step) / CYCLE
	_striding = move_toward(_striding, 1.0 if absf(turn) > 0.1 else 0.0, 5.0 * delta)
	_knees = clampf(1.0 - _act_t * 3.0, 0.0, 1.0)
	if _act_t > 0.0 or absf(turn) > 0.15 or Rookery.now() - float(_door["t"]) < 0.9:
		return false
	if _act_t > -9.0 and Water.wave_height(wet.x, wet.z, Water.time() + 0.45) < -0.10:
		return false
	_door["t"] = Rookery.now()
	_here = -1
	_leap(Vector3(wet.x, -0.55, wet.z), false)
	return true


# ----------------------------------------------------------------- for the tests

## Keeps it at one of the ACTS (--mood), or sends it ashore (home), into the sea (ready) or to the
## diver (visit).
func keep_at(what: String) -> void:
	if what == "visit":
		_curious = minf(_curious, 0.0)
	if what == "home" and _mood == BREATHE and not _run and not rookery.doors.is_empty():
		_door = rookery.way_in(global_position)
		_go_under(HOMEWARD)
	var i := ACTS.find(what)
	if _mood != ASHORE or _here < 0 or i < 0 or _act >= GO:
		return
	if i == READY:
		_door = rookery.way_out(_here)
		_go_to(_door.get("id", -1))
		_hurry = 1.01
	elif i == GO:
		_go_to(rookery.free_spot(self))
	elif _act != i and (i != LIE or _find_bed()):
		_act = i
		_act_t = 60.0 if i != CALL else 4.9
		_call_t = -0.7


func spine() -> PackedVector3Array:
	var flat := super()
	if at_sea():
		return flat
	var b := global_transform.basis.orthonormalized()
	var root := global_position - b.z * 0.064 * size
	var skull := root + (Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch + _neck.x)) * Vector3(0.0, 0.0, -0.066 * size)
	var on := Basis(Vector3.UP, _yaw + _look.y) * Basis(Vector3.RIGHT, _look.x) * Vector3.FORWARD
	var pts := PackedVector3Array([skull + on * 0.125 * size, skull, root, global_position + b.z * 0.10 * size])
	for k in 4 if _mood == LEAP else 0:
		pts[k] = pts[k].lerp(flat[k], _swimming)
	return pts


func doing() -> String:
	return ACTS[_act] if _mood == ASHORE else ("run" if _run else super())
