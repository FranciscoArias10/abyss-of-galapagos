class_name TigerShark
extends Requiem
## The tiger shark, always alone and never in a hurry. By day it goes along the foot of the slope; when
## it gets dark it comes up to the shallows off the beaches where the turtles nest, and the smaller
## animals keep well out of its way (SeaCreature.FEARED). It does not come up to a diver as its relatives
## do. It goes round him, far off, and waits until he looks somewhere else: then it comes nearer, from
## behind. As long as he keeps his eyes on it it holds off, and in the end it goes on its way. If he does
## not, it nudges him with its snout, to find out what he is; and the second time it bites.

const NOTICE := 25.0          # metres from which it takes an interest in him
const HOLD := 8.5             # metres it keeps off while he looks at it

static var _told := false     # the diver has been told what to do about it

var _heed := 0.0              # seconds until it takes an interest in him again
var _gaze := 0.0              # 0..1: he looks at it
var _watched := 0.0           # seconds he has done so
var _nudges := 0
var _lost := 0.0              # seconds it has not had a clear way to him
var _seek_t := 0.0


func _ready() -> void:
	super()
	_rush = 5.2
	_nerve = 0.0
	_teeth = 34.0
	_who = "un tiburón tigre"
	_heed = _rng.randf_range(4.0, 12.0)


## The line through its trunk: not up to the tip of its snout, that is no thicker than an arm.
func _lines(p: Vector3) -> PackedVector3Array:
	var back := global_transform.basis.z * size
	return PackedVector3Array([p + back * (float(TRUNK[kind][0]) + 0.27), p + back * float(TRUNK[kind][1])])


## How dark it has to be for it to come up.
func _up() -> float:
	return smoothstep(0.25, 0.75, _night())


func _shoalest() -> float:
	return -4.6 if _mood in [STALK, BOLT] or _nudges > 0 else lerpf(-11.0, -5.0, _up())


func _pick_target() -> void:
	var deep := lerpf(-42.0, -15.0, _up())
	var top := lerpf(-12.4, -6.4, _up())
	var ahead := Vector2(vel.x, vel.z).normalized()
	var alt: Vector2 = _cfg[3]
	var most := -INF
	_retarget = _rng.randf_range(16.0, 30.0)
	for i in 16:
		var p := home + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf()) * radius
		var g := Terrain.height_at(p.x, p.z)
		if g > top or Camano.edge(p.x, p.z) < 3.0:
			continue
		var to := Vector2(p.x - position.x, p.z - position.z)
		var score := to.normalized().dot(ahead) + 0.7 * minf(to.length() / radius, 1.0) + 0.5 * _rng.randf() - 0.12 * maxf(deep - g, 0.0)
		if score > most:
			most = score
			target = Vector3(p.x, minf(g + _rng.randf_range(alt.x, alt.y), -2.6), p.z)
	if most == -INF:
		super()


func _choose(pl: Player, d: float, wet: bool) -> void:
	_mood_t = 2.0
	if not wet or _heed > 0.0 or d > NOTICE:
		return
	_ray.from = global_position
	_ray.to = pl.camera.global_position
	if get_world_3d().direct_space_state.intersect_ray(_ray).is_empty():
		_go(STALK, _rng.randf_range(70.0, 110.0))
		_watched = 0.0
		_lost = 0.0
		_gaze = 1.0
		_ring = 1.0 if vel.dot((global_position - pl.global_position).cross(Vector3.UP)) > 0.0 else -1.0
		if not _told and Game.instance.hud:
			_told = true
			Game.instance.hud.message("Un tiburón tigre te ronda. No le des la espalda.", HUD.WARN)


func _wary() -> bool:
	return _mood == ROAM


func _wish(delta: float, pl: Player, far: bool) -> Vector3:
	_heed -= delta
	_reach = INF
	if _mood != STALK or far or pl == null:
		return super(delta, pl, far)
	var p := global_position
	var eye := pl.camera.global_position
	var d := p.distance_to(eye)
	if _mood_t <= 0.0 or d > 36.0 or pl.dead or pl.submersion < 0.3:
		return _leave(eye, _rng.randf_range(60.0, 110.0))
	return _stalk(delta, pl, eye, d)


## Four metres of shark take their time to come round, whatever the hurry.
func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	return _arc(_wish(delta, pl, far), 0.45 if _mood == BOLT else 1.0)


## It has seen enough of him.
func _leave(eye: Vector3, for_: float) -> Vector3:
	_go(ROAM, 4.0)
	_heed = for_
	_nudges = 0
	for i in 6:
		_pick_target()
		if (target - global_position).dot(global_position - eye) > 0.0:
			break
	return (target - global_position).normalized() * float(_cfg[0])


func _stalk(delta: float, pl: Player, eye: Vector3, d: float) -> Vector3:
	var p := global_position
	var speed: float = _cfg[0]
	var fwd := -global_transform.basis.z.normalized()
	var snout := p + fwd * float(LONG[kind]) * size
	var seen := pl.camera.is_position_in_frustum(p) or pl.camera.is_position_in_frustum(snout)
	_gaze = move_toward(_gaze, 1.0 if seen else 0.0, (2.2 if seen else 0.45) * delta)
	if seen:
		_watched += delta
		if _watched > 24.0 + 16.0 * _own + 14.0 * _night():
			return _leave(eye, _rng.randf_range(90.0, 170.0))
	_seek_t -= delta
	if _seek_t <= 0.0:
		_seek_t = 0.5
		_ray.from = p
		_ray.to = eye
		_lost = _lost + 0.5 if not get_world_3d().direct_space_state.intersect_ray(_ray).is_empty() else 0.0
		if _lost > 6.0:
			# he keeps among the rocks
			return _leave(eye, _rng.randf_range(25.0, 50.0))
	var line := diver_line(pl)
	var at := Geometry3D.get_closest_point_to_segment(snout, line[0], line[1])
	var near := snout.distance_to(at)
	if near < 0.62 and fwd.dot((at - p).normalized()) > 0.5:
		return _touch(pl, fwd)
	if _gaze > 0.35:
		# he has seen it: off to the side, whichever it is on already, and round him
		if d < HOLD * 0.75:
			var out := Vector3(p.x - eye.x, 0.0, p.z - eye.z).normalized()
			var side := out.cross(Vector3.UP) * _ring
			return (side + out * 0.9).normalized() * speed * lerpf(1.9, 1.1, smoothstep(2.0, 6.0, d)) + Vector3.UP * 0.1
		return _circle(eye, HOLD + 1.5 * sin(_clock * 0.21 + _own * 20.0), 1.0)
	# straight at him, without haste
	_reach = near + 1.0
	var to := at - p
	_ring = 1.0 if fwd.dot((-to).cross(Vector3.UP)) > 0.0 else -1.0
	return to.normalized() * speed * lerpf(1.55, 1.05, smoothstep(9.0, 3.0, d))


## Its snout is against him.
func _touch(pl: Player, fwd: Vector3) -> Vector3:
	pl.velocity += fwd * 2.6 + Vector3.UP * 0.4
	_nudges += 1
	if _nudges > 1:
		pl.take_damage(_teeth, "Te mordió " + _who)
		Audio.play("bite", -4.0, 0.05)
		_nudges = 0
		_heed = _rng.randf_range(200.0, 320.0)
	else:
		pl.shake = 0.8
		Audio.play("slap", -10.0, 0.1)
		if Game.instance.hud:
			Game.instance.hud.message("Un tiburón tigre te ha empujado con el morro.", HUD.WARN)
		_heed = _rng.randf_range(9.0, 18.0)
	_fled = 0.0
	_go(BOLT, 2.4)
	return fwd * float(_cfg[0])


## After its nudge it does not go far: it keeps going round him, until it comes to try again.
func _range(delta: float, on: Vector3) -> Vector3:
	if _nudges == 0:
		return super(delta, on)
	var pl := Game.instance.player
	var eye := pl.camera.global_position
	if pl.dead or pl.submersion < 0.3 or global_position.distance_to(eye) > 42.0:
		_nudges = 0
		return super(delta, on)
	return _circle(eye, 15.0, 1.2)


## No display: who comes at it sees it turn off, no more.
func _warn(delta: float, _pl: Player, out: Vector3, d: float, _wet: bool) -> Vector3:
	_fled = 0.0
	_go(BOLT, 2.6)
	return _bolt(delta, out, d)


func _bolt(delta: float, out: Vector3, d: float) -> Vector3:
	var heed := _heed
	var go := super(delta, out, d) * lerpf(0.36, 1.0, smoothstep(0.2, 2.4, _fled))
	if _mood == ROAM:
		_shy_t = 6.0
		_heed = maxf(heed, 8.0)
		_mood_t = 2.0
	return go
