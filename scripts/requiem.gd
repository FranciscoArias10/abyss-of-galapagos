class_name Requiem
extends Leaper
## The requiem sharks - the Galápagos shark, the blacktip, the silky and the tiger shark - and what they
## have in common. Who swims right at one of them gets its warning first: its back arched, its snout up
## and its pectorals down, it swings stiffly across in front of him; then it is off as fast as it can.
## Only he who does not let it alone after that is bitten, once. When the light goes they wake up: they
## go farther, faster, and dash at the shoals. What each of them thinks of a diver who minds his own
## business is its own affair (_choose, _visit).

var _rush := 8.6              # m/s: the diver swims at 5.5
var _nerve := 3.4             # metres from it at which he presses it, if he comes at it
var _teeth := 16.0            # what its bite costs him
var _who := "un tiburón de Galápagos"
var _break := Vector2(40.0, 90.0)        # seconds until it comes to look at him again

var _press := 0.0             # seconds he has been upon it
var _warned := 0              # how often it has told him
var _prey := Vector3.INF      # where it dashes to
var _bite := false            # ...and it is the diver
var _hunch := 0.0
var _tuck := 0.0              # its pectorals held down, 0..1, whatever for
var _snap := 0.0              # its head thrown round to its right (1) or its left (-1)...
var _whip := 0.0              # ...and how far it has got
var _fled := 0.0              # seconds it has been fleeing
var _shy_t := 0.0             # seconds it still hurries away from him
var _reach := INF             # metres to the diver it goes for: a rock behind him does not stop it


func _sight() -> float:
	return _reach


func _wary() -> bool:
	return _mood not in [VISIT, WARN, BOLT] and not _bite


func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	return _arc(_wish(delta, pl, far), 2.0 if _mood == BOLT or _mood == STRIKE else 1.25)


func _wish(delta: float, pl: Player, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	var p := global_position
	_shy_t -= delta
	_reach = INF
	var on := (target - p).normalized() * speed * (0.85 + 0.4 * _night())
	if far or pl == null:
		_mood = ROAM
		return on
	var off := p - pl.camera.global_position
	var d := maxf(off.length(), 0.01)
	var out := off / d
	if _shy_t > 0.0:
		on *= lerpf(3.2, 1.5, smoothstep(6.0, 24.0, d))         # he is still too near
	var wet := pl.submersion > 0.3 and not pl.dead
	if wet and _mood in [ROAM, VISIT]:
		# he comes at it, or has it at arm's length
		var pressed := (d < _nerve and pl.velocity.dot(out) > 0.9) or d < 1.3
		_press = _press + delta if pressed else maxf(_press - 0.5 * delta, 0.0)
		if _press > 0.45:
			_go(WARN, _rng.randf_range(3.0, 4.2))
			_warned += 1
			_press = 0.0
			_ring = 1.0 if -global_transform.basis.z.dot(out.cross(Vector3.UP)) > 0.0 else -1.0
	match _mood:
		WARN:
			return _warn(delta, pl, out, d, wet)
		BOLT:
			return _bolt(delta, out, d)
		STRIKE:
			return _strike(pl)
		VISIT:
			if _mood_t <= 0.0 or not wet or not _visits(d):
				_go(ROAM, _rng.randf_range(_break.x, _break.y))
				_pick_target()
				return on
			return _visit(delta, pl)
	if _mood_t <= 0.0:
		_mood_t = 5.0
		_choose(pl, d, wet)
	return _range(delta, on)


## Its display: across in front of him, never still, and no nearer.
func _warn(delta: float, pl: Player, out: Vector3, d: float, wet: bool) -> Vector3:
	if d < 2.4 and (pl.velocity.dot(out) > 0.3 or d < 1.2):
		_press += delta
	if _mood_t <= 0.0 or d > 7.0 or _press > 1.2:
		_bite = wet and _press > 1.2 and _warned > 2
		_go(STRIKE if _bite else BOLT, 1.4 if _bite else 3.4)
		_press = 0.0
	var fwd := -global_transform.basis.z
	var across := Vector3(out.x, 0.0, out.z).normalized().cross(Vector3.UP) * _ring
	var go := (fwd * 0.9 + across + out * clampf((3.0 - d) * 0.8, -0.3, 1.3)).normalized() * float(_cfg[0]) * (0.85 + 0.5 * clampf(2.0 - d, 0.0, 1.0))
	go.y = 0.22 * sin(_clock * 2.1)
	return go


func _bolt(delta: float, out: Vector3, d: float) -> Vector3:
	_fled += delta
	if (_mood_t <= 0.0 and d > 11.0) or d > 17.0 or _fled > 9.0:
		_fled = 0.0
		# and on, to the far side of its range
		_go(ROAM, _rng.randf_range(60.0, 120.0))
		_shy_t = 20.0
		for i in 6:
			_pick_target()
			if (target - global_position).dot(out) > 6.0:
				break
	return Vector3(out.x, clampf(out.y, -0.12, 0.30), out.z).normalized() * _rush * lerpf(1.0, 0.45, smoothstep(8.0, 15.0, d))


## At him, if he has asked for it, or through a shoal.
func _strike(pl: Player) -> Vector3:
	var p := global_position
	if _bite:
		var nose := global_transform * Vector3(0.0, 0.0, float(TRUNK[kind][0]) * size)
		var line := diver_line(pl)
		var at := Geometry3D.get_closest_point_to_segment(nose, line[0], line[1])
		var near := nose.distance_to(at)
		_reach = near + 1.0
		var by := Geometry3D.get_closest_point_to_segment(p, line[0], line[1]) - p
		if near >= 0.85 and by.length() < 1.0:
			# he is right against its flank: it whips round to that side
			_snap = signf(global_transform.basis.x.dot(by))
			near = 0.0
		if near < 0.85 or _mood_t <= 0.0:
			if near < 0.85:
				pl.take_damage(_teeth, "Te mordió " + _who)
			_bite = false
			_warned = 0
			_go(BOLT, 3.6)
		return (at - p).normalized() * _rush * 0.75
	if _mood_t <= 0.0 or p.distance_to(_prey) < 1.2:
		_go(ROAM, _rng.randf_range(20.0, 50.0))
		_pick_target()
	return (_prey - p).normalized() * _rush * 0.62


## Something to do, of an idle moment.
func _choose(_pl: Player, _d: float, _wet: bool) -> void:
	_hunt()


## When it is dark enough, at a shoal that is near.
func _hunt(within := 14.0) -> void:
	if _night() > 0.12:
		var shoal := FishSchool.nearest(global_position, within)
		if shoal and shoal.middle().y > -45.0 and _free_way(shoal.middle()):
			_prey = shoal.middle()
			_go(STRIKE, 1.7)


## Whether a diver that far off is still worth a look...
func _visits(d: float) -> bool:
	return d < 27.0


## ...and how it goes about it.
func _visit(_delta: float, _pl: Player) -> Vector3:
	return vel


## Round that place at so many metres, a little under it, with so much haste.
func _circle(at: Vector3, want: float, haste: float) -> Vector3:
	var speed: float = _cfg[0]
	var side := Vector3(global_position.x - at.x, 0.0, global_position.z - at.z)
	var r := maxf(side.length(), 0.01)
	side /= r
	var go := (side.cross(Vector3.UP) * _ring - side * clampf((r - want) * 0.45, -1.2, 1.5)).normalized() * speed * haste
	go.y = clampf((at.y - 0.3 + 1.1 * sin(_clock * 0.23 + _own * 9.0) - global_position.y) * 0.6, -0.26 * speed, 0.26 * speed)
	return go


## How it goes along when it is up to nothing.
func _range(_delta: float, on: Vector3) -> Vector3:
	return on


func _animate(delta: float, spd: float) -> void:
	super(delta, spd)
	_hunch = lerpf(_hunch, 1.0 if _mood == WARN else 0.0, 1.0 - exp(-3.2 * delta))
	_body.set_instance_shader_parameter("fold", maxf(_hunch, _tuck))
	_snap = move_toward(_snap, 0.0, 2.4 * delta)
	_whip = lerpf(_whip, _snap, 1.0 - exp(-18.0 * delta))
	_body.set_instance_shader_parameter("curl", _curl + Vector2(1.3 * _whip, -0.42 * _hunch))
	_body.set_instance_shader_parameter("nod", _nod + Vector2(0.36, 0.0) * _hunch)
	if _hunch > 0.02:
		_body.set_instance_shader_parameter("swim_amount", lerpf(clampf(0.35 + 0.55 * spd / float(_cfg[0]), 0.4, 1.2), 1.7, _hunch))
