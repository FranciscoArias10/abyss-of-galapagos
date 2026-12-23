class_name GalapagosShark
extends SeaCreature
## The Galápagos shark: a few of them share a stretch of the slope, each on its own way. It is
## curious: it comes to look at a diver, goes round him for a while, now and then nearer, and
## loses interest. Who swims right at it gets its warning first: its back arched, its snout up
## and its pectorals down, it swings stiffly across in front of him; then it is off as fast as it
## can. Only he who does not let it alone after that is bitten, once. When the light goes it
## wakes up: it goes farther, faster, and dashes at the shoals.

const RUSH := 8.6             # m/s: the diver swims at 5.5
const COMPANY := 3            # so many of them look at a diver at the same time

var _press := 0.0             # seconds he has been upon it
var _warned := 0              # how often it has told him
var _prey := Vector3.INF      # where it dashes to
var _bite := false            # ...and it is the diver
var _hunch := 0.0
var _fled := 0.0              # seconds it has been fleeing
var _shy_t := 0.0              # seconds it still hurries away from him


func _wary() -> bool:
	return _mood not in [VISIT, WARN, BOLT] and not _bite


func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	return _arc(_wish(delta, pl, far), 2.0 if _mood == BOLT or _mood == STRIKE else 1.25)


func _wish(delta: float, pl: Player, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	var p := global_position
	var dark := _night()
	_shy_t -= delta
	var on := (target - p).normalized() * speed * (0.85 + 0.4 * dark)
	if far or pl == null:
		_mood = ROAM
		return on
	var eye := pl.camera.global_position
	var off := p - eye
	var d := maxf(off.length(), 0.01)
	var out := off / d
	if _shy_t > 0.0:
		on *= lerpf(3.2, 1.5, smoothstep(6.0, 24.0, d))         # he is still too near
	var wet := pl.submersion > 0.3 and not pl.dead
	if wet and _mood in [ROAM, VISIT]:
		# he comes at it, or has it at arm's length
		var pressed := (d < 3.4 and pl.velocity.dot(out) > 0.9) or d < 1.3
		_press = _press + delta if pressed else maxf(_press - 0.5 * delta, 0.0)
		if _press > 0.45:
			_go(WARN, _rng.randf_range(3.0, 4.2))
			_warned += 1
			_press = 0.0
			_ring = 1.0 if -global_transform.basis.z.dot(out.cross(Vector3.UP)) > 0.0 else -1.0
	match _mood:
		WARN:
			if d < 2.4 and (pl.velocity.dot(out) > 0.3 or d < 1.2):
				_press += delta
			if _mood_t <= 0.0 or d > 7.0 or _press > 1.2:
				_bite = wet and _press > 1.2 and _warned > 2
				_go(STRIKE if _bite else BOLT, 1.1 if _bite else 3.4)
				_press = 0.0
			# across in front of him, never still, and no nearer
			var fwd := -global_transform.basis.z
			var across := Vector3(out.x, 0.0, out.z).normalized().cross(Vector3.UP) * _ring
			var go := (fwd * 0.9 + across + out * clampf((3.0 - d) * 0.8, -0.3, 1.3)).normalized() * speed * (0.85 + 0.5 * clampf(2.0 - d, 0.0, 1.0))
			go.y = 0.22 * sin(_clock * 2.1)
			return go
		BOLT:
			_fled += delta
			if (_mood_t <= 0.0 and d > 11.0) or d > 17.0 or _fled > 9.0:
				_fled = 0.0
				# and on, to the far side of its range
				_go(ROAM, _rng.randf_range(60.0, 120.0))
				_shy_t = 20.0
				for i in 6:
					_pick_target()
					if (target - p).dot(out) > 6.0:
						break
			return Vector3(out.x, clampf(out.y, -0.12, 0.30), out.z).normalized() * RUSH * lerpf(1.0, 0.45, smoothstep(8.0, 15.0, d))
		STRIKE:
			if _bite:
				var nose := global_transform * Vector3(0.0, 0.0, float(TRUNK[kind][0]) * size)
				var line := diver_line(pl)
				var at := Geometry3D.get_closest_point_to_segment(nose, line[0], line[1])
				var near := nose.distance_to(at)
				if near < 0.85 or _mood_t <= 0.0:
					if near < 0.85:
						pl.take_damage(16.0, "Te mordió un tiburón de Galápagos")
					_bite = false
					_warned = 0
					_go(BOLT, 3.6)
				return (at - p).normalized() * RUSH * 0.75
			if _mood_t <= 0.0 or p.distance_to(_prey) < 1.2:
				_go(ROAM, _rng.randf_range(20.0, 50.0))
				_pick_target()
			return (_prey - p).normalized() * RUSH * 0.62
		VISIT:
			if _mood_t <= 0.0 or d > 27.0 or not wet:
				_go(ROAM, _rng.randf_range(40.0, 90.0))
				_pick_target()
				return on
			var side := Vector3(off.x, 0.0, off.z)
			var r := maxf(side.length(), 0.01)
			side /= r
			var want := 4.8 + 1.4 * sin(_clock * 0.29 + _own * 20.0) - 1.8 * smoothstep(0.6, 1.0, sin(_clock * 0.19 + _own * 7.0))
			var go := (side.cross(Vector3.UP) * _ring - side * clampf((r - want) * 0.45, -1.2, 1.5)).normalized() * speed * (0.92 + 0.14 * sin(_clock * 0.41))
			go.y = clampf((eye.y - 0.3 + 1.1 * sin(_clock * 0.23 + _own * 9.0) - p.y) * 0.6, -0.26 * speed, 0.26 * speed)
			return go
	if _mood_t <= 0.0:
		_mood_t = 5.0
		if wet and d < 22.0 and all.filter(func(c: SeaCreature) -> bool: return c is GalapagosShark and c._mood == VISIT).size() < COMPANY:
			_go(VISIT, _rng.randf_range(18.0, 35.0))
			_ring = 1.0 if _rng.randf() < 0.5 else -1.0
		elif dark > 0.12:
			var shoal := FishSchool.nearest(p, 14.0)
			if shoal and shoal.middle().y > -45.0:
				_prey = shoal.middle()
				_go(STRIKE, 1.7)
	return on


func _go(mood: int, t: float) -> void:
	_mood = mood
	_mood_t = t


func _animate(delta: float, spd: float) -> void:
	super(delta, spd)
	_hunch = lerpf(_hunch, 1.0 if _mood == WARN else 0.0, 1.0 - exp(-3.2 * delta))
	_body.set_instance_shader_parameter("fold", _hunch)
	_body.set_instance_shader_parameter("curl", Vector2(0.0, -0.42 * _hunch))
	_body.set_instance_shader_parameter("nod", _nod + Vector2(0.36, 0.0) * _hunch)
	if _hunch > 0.02:
		_body.set_instance_shader_parameter("swim_amount", lerpf(clampf(0.35 + 0.55 * spd / float(_cfg[0]), 0.4, 1.2), 1.7, _hunch))
