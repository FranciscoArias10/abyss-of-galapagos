class_name Manta
extends SeaCreature
## The oceanic manta: it goes along with slow beats and long glides, its lobes rolled up and
## its mouth shut. In the morning, in the late afternoon and at night it feeds near the surface:
## its lobes come down, its mouth opens and it swims through the plankton in straight passes,
## turning round at the end of each. By day it visits the king angelfish of a reef, which come
## up to clean it (FishSchool), and hangs over them in slow circles. It is not afraid of a quiet
## diver: it passes over him, comes round and passes again. From one who chases it, it is off.

const RUSH := 8.0             # m/s: the diver swims at 5.5
const WIDE := 2.18            # from its middle to the tip of a wing, at size 1

var _way := Vector3.FORWARD   # the way it goes on this pass
var _done := 0.0              # metres of it behind it
var _long := 26.0             # how long it is
var _passes := 0              # still to do
var _station := Vector3.INF   # the middle of its circle over the angelfish
var _walls := Vector3.ZERO    # away from what its wings would touch
var _feel_t := 0.0
var _press := 0.0
var _chased := 0.0
var _fed := false             # it has its mouth open
var _jaw := 0.0
var _lobes := 0.0             # 0 rolled up, 1 let down
var _amount := 0.5
var _rate := 0.8


func _draught() -> float:
	return 0.75 if _mood == SKIM else 1.7


func _wary() -> bool:
	return _mood != VISIT and _mood != BOLT


func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	var p := global_position
	var on := (target - p).normalized() * speed
	_fed = false
	if far or pl == null:
		_mood = ROAM
		return on
	_feel(delta)
	var eye := pl.camera.global_position
	var off := p - eye
	var d := maxf(off.length(), 0.01)
	var wet := pl.submersion > 0.3
	if _mood != BOLT and wet:
		var chased := (d < 4.4 and pl.velocity.dot(off / d) > 1.2) or d < 1.0
		_press = _press + delta if chased else maxf(_press - 0.5 * delta, 0.0)
		if _press > 0.5:
			_press = 0.0
			_go(BOLT, _rng.randf_range(3.0, 4.2))
	var go := on
	match _mood:
		BOLT:
			_chased += delta
			if (_mood_t <= 0.0 and d > 13.0) or _chased > 14.0:
				_chased = 0.0
				_go(ROAM, _rng.randf_range(50.0, 100.0))
				_pick_target()
			go = Vector3(off.x, clampf(off.y, 0.0, 0.3 * d), off.z).normalized() * RUSH * lerpf(1.0, 0.35, smoothstep(8.0, 16.0, d))
		SKIM:
			go = _feed(delta, speed)
		CLEAN:
			go = _hang(delta, speed)
		VISIT:
			if _mood_t <= 0.0 or d > 42.0 or not wet:
				_go(ROAM, _rng.randf_range(45.0, 90.0))
				_pick_target()
			else:
				go = _pass_over(delta, eye, speed)
		_:
			if _mood_t <= 0.0:
				_choose(pl, eye, d)
	return _arc(go, 1.9 if _mood == BOLT else 1.1) + _walls * speed


func _go(mood: int, t: float) -> void:
	_mood = mood
	_mood_t = t


func _choose(pl: Player, eye: Vector3, d: float) -> void:
	var h := _hour()
	_mood_t = 8.0
	if d < 28.0 and pl.submersion > 0.5 and pl.velocity.length() < 2.2 and _rng.randf() < 0.6:
		_go(VISIT, 90.0)
		_passes = _rng.randi_range(2, 4)
		_aim_at(eye)
	elif ((h > 5.8 and h < 9.5) or (h > 15.5 and h < 18.7) or _night() > 0.5) and _rng.randf() < 0.8:
		_go(SKIM, 200.0)
		_passes = _rng.randi_range(4, 8)
		_way = -global_transform.basis.z
		_next_pass(false)
	elif _find_station():
		_go(CLEAN, _rng.randf_range(80.0, 140.0))


# ----------------------------------------------------------------- feeding

## Another straight pass: back the way it came or, the first time, on; where the water is deep.
func _next_pass(back := true) -> void:
	var flat := Vector3(_way.x, 0.0, _way.z).normalized() * (-1.0 if back else 1.0)
	_done = 0.0
	_long = _rng.randf_range(18.0, 32.0)
	for i in 12:
		var w := flat.rotated(Vector3.UP, _rng.randf_range(-0.3, 0.3) * (1.0 + 0.8 * i))
		var fair := true
		for k: float in [0.35, 0.7, 1.0]:
			var q := global_position + w * _long * k
			fair = fair and Terrain.height_fast(q.x, q.z) < -8.5 and Vector2(q.x - home.x, q.z - home.z).length() < radius * 1.4
		if fair:
			_way = w
			return
	_way = Vector3(home.x - global_position.x, 0.0, home.z - global_position.z).normalized()


func _feed(delta: float, speed: float) -> Vector3:
	var fwd := -global_transform.basis.z
	var deep := Water.lowest_surface() - 1.5 - 0.6 * sin(_clock * 0.11 + _own * 8.0) - global_position.y
	var along := fwd.dot(_way)
	_done += maxf(vel.dot(_way), 0.0) * delta
	_fed = along > 0.80 and absf(deep) < 2.6
	if _done > _long or _retarget < -6.0:
		_passes -= 1
		if _passes <= 0 or _mood_t <= 0.0:
			_go(ROAM, _rng.randf_range(40.0, 80.0))
			_pick_target()
		else:
			_next_pass()
	return _way * speed * 1.12 + Vector3.UP * clampf(deep * 0.35, -0.4, 0.4) * speed


# ----------------------------------------------------------------- being cleaned

## A place over the nearest king angelfish, with water enough all round it.
func _find_station() -> bool:
	var fish: FishSchool = null
	var best := radius * 1.2
	for s in FishSchool.all:
		if s.multimesh.mesh.resource_name == "angelfish" and s.middle().y < -7.0:
			var d := s.middle().distance_to(global_position)
			if d < best and not all.any(func(c: SeaCreature) -> bool: return c is Manta and c != self and c._mood == CLEAN and (c as Manta)._station.distance_to(s.middle()) < 9.0):
				best = d
				fish = s
	if fish == null:
		return false
	var space := get_world_3d().direct_space_state
	for i in 8:
		var q := fish.middle() + Vector3(_rng.randf_range(-3.0, 3.0), 0.0, _rng.randf_range(-3.0, 3.0))
		var top := Terrain.height_fast(q.x, q.z)
		for k in 9:
			_ray.from = q + (Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 8.0) * 3.4 if k < 8 else Vector3.ZERO)
			_ray.from.y = Water.lowest_surface() - 1.0
			_ray.to = _ray.from + Vector3.DOWN * 50.0
			var h := space.intersect_ray(_ray)
			if not h.is_empty():
				top = maxf(top, (h["position"] as Vector3).y)
		q.y = maxf(top, fish.middle().y) + 1.9
		if q.y < Water.lowest_surface() - 2.6 and q.y - top < 7.0:
			_station = q
			return true
	return false


## Round and round over them, as slowly as it can swim.
func _hang(delta: float, speed: float) -> Vector3:
	if _mood_t <= 0.0:
		_go(ROAM, _rng.randf_range(40.0, 90.0))
		_pick_target()
	var o := global_position - _station
	var up := clampf(-o.y * 0.5, -0.35, 0.35) * speed
	o.y = 0.0
	var r := maxf(o.length(), 0.01)
	if r > 6.0:
		_mood_t += delta            # it is not there yet
		_late += delta
		if _late > 60.0:
			_late = 0.0
			_mood_t = 0.0
		return -o / r * speed + Vector3.UP * (up + 0.1)
	_late = 0.0
	var round_ := o.cross(Vector3.UP) / r
	if round_.dot(-global_transform.basis.z) < 0.0:
		round_ = -round_
	return (round_ - o / r * clampf((r - 2.7) * 0.6, -0.8, 0.8)).normalized() * 0.46 + Vector3.UP * up


# ----------------------------------------------------------------- the diver

func _aim_at(eye: Vector3) -> void:
	_way = Vector3(eye.x - global_position.x, 0.0, eye.z - global_position.z).normalized()


## Over him and on; then round, and over him again. Where there is no room over him, past him.
func _pass_over(delta: float, eye: Vector3, speed: float) -> Vector3:
	var p := global_position
	var t := (p - eye).dot(_way)         # below 0: he is ahead
	var over := minf(3.1, Water.lowest_surface() - 2.0 - eye.y)
	var side := Vector3.ZERO
	if over < 2.2:
		over = -0.3
		side = _way.cross(Vector3.UP) * 4.7 * (1.0 if _own < 0.5 else -1.0)
	if t < -7.0:
		var to := Vector3(eye.x - p.x, 0.0, eye.z - p.z).normalized()
		_way = _way.slerp(to, 1.0 - exp(-0.7 * delta)).normalized()
	elif t > 12.0 + 4.0 * _own:
		_passes -= 1
		if _passes <= 0:
			_go(ROAM, _rng.randf_range(50.0, 100.0))
			_pick_target()
		_aim_at(eye)
	var line := eye + side + Vector3.UP * over + _way * (t + 6.0)
	return (line - p).normalized() * speed


# ----------------------------------------------------------------- its wings

## Which way there is room for them.
func _feel(delta: float) -> void:
	_feel_t -= delta
	if _feel_t > 0.0:
		return
	_feel_t = 0.1
	var space := get_world_3d().direct_space_state
	var b := global_transform.basis.orthonormalized()
	var away := Vector3.ZERO
	var far := WIDE * size + 0.9
	for way: Vector3 in [b.x, -b.x, (b.x - b.z).normalized(), (-b.x - b.z).normalized(), (b.x - b.y * 0.6).normalized(), (-b.x - b.y * 0.6).normalized(), -b.y]:
		_ray.from = global_position
		_ray.to = global_position + way * far
		var h := space.intersect_ray(_ray)
		if not h.is_empty():
			away += (h["normal"] as Vector3) * (1.0 - global_position.distance_to(h["position"]) / far)
	_walls = away.limit_length(1.0) * 1.2


func _animate(delta: float, spd: float) -> void:
	var k := spd / float(_cfg[0])
	# some beats, then it glides; it beats harder to climb
	var beats := smoothstep(-0.35, 0.30, sin(_clock * 0.31 + _own * 6.0))
	var amount := lerpf(0.20, 0.80, beats) * clampf(0.45 + 0.55 * k, 0.4, 1.2) + clampf(vel.y, 0.0, 0.5) * 0.5
	var rate := 0.65 + 0.35 * k
	match _mood:
		BOLT:
			amount = 1.15
			rate = 1.0 + 0.45 * k
		SKIM:
			amount = lerpf(0.45, 0.80, beats)
		CLEAN:
			amount = lerpf(0.16, 0.40, beats)
			rate = 0.55
	_amount = lerpf(_amount, amount, 1.0 - exp(-1.5 * delta))
	_rate = lerpf(_rate, rate, 1.0 - exp(-2.0 * delta))
	_phase += delta * float(_cfg[2]) * _rate
	# the lobes first, then the mouth; and the other way round
	var at_rest := _mood == CLEAN and spd < 0.7
	_lobes = move_toward(_lobes, 1.0 if _fed or _jaw > 0.35 else (0.28 if at_rest else 0.0), 0.60 * delta)
	_jaw = move_toward(_jaw, smoothstep(0.45, 0.95, _lobes) if _fed else (0.10 if at_rest else 0.0), 0.75 * delta)
	_body.set_instance_shader_parameter("swim_phase", _phase)
	_body.set_instance_shader_parameter("swim_amount", _amount)
	_body.set_instance_shader_parameter("unroll", _lobes)
	_body.set_instance_shader_parameter("jaw_open", _jaw)


## Where a fish that cleans it finds something to do, for the number `own` of the fish, and how
## fast that place moves: under its belly and along its gills.
func spot(own: float, t: float) -> Vector3:
	var k := floorf(t / 6.0 + own)
	var x := 0.62 * sin(k * 2.4 + own * 5.0)
	var z := -0.10 + 0.55 * sin(k * 1.7 + own * 3.0)
	return global_transform * (Vector3(x, -0.235 + 0.16 * x * x, z) * size)


func spine() -> PackedVector3Array:
	var pts := PackedVector3Array()
	for q: Vector3 in [Vector3(0, 0, -0.95), Vector3.ZERO, Vector3(1.6, 0, -0.1), Vector3.ZERO, Vector3(-1.6, 0, -0.1), Vector3.ZERO, Vector3(0, 0, 1.0)]:
		pts.append(global_transform * (q * size))
	return pts
