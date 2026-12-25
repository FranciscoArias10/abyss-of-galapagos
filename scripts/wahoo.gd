class_name Wahoo
extends SeaCreature
## The wahoo, long and quick, alone or two or three of them within sight of each other. It keeps to
## the drop-offs and the open water beside them, in the upper twenty metres by day and by night. It
## comes by to look at a diver, side on and never nearer than some metres, and is on its way again;
## when he makes for it, it is gone in a burst. By day it rushes at the small fish.

const RUSH := 10.0            # m/s (a real one has been timed at twice that)
const LOOK := 6.8             # metres from the diver at which it goes by

var _dash := Vector3.ZERO
var _round := 1.0             # which way round the diver
var _seen := 0.0              # seconds until it takes an interest in him again


func _pick_target() -> void:
	var lead: Wahoo = pack[0] if not pack.is_empty() else self
	if lead == self or lead.global_position.distance_to(global_position) > 40.0:
		super()
		if lead == self:
			return
	_retarget = _rng.randf_range(4.0, 7.0)
	target = lead.target + _slot
	target.y = clampf(target.y, Terrain.height_at(target.x, target.z) + 2.5, -3.0)


func _wary() -> bool:
	return _mood != VISIT


## After a fish it follows the slope farther up.
func _shoalest() -> float:
	return -7.5 if _mood == STRIKE else super()


func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	return _arc(_wish(delta, pl, far), 2.2 if _mood == BOLT or _mood == STRIKE else 1.1)


func _wish(delta: float, pl: Player, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	var p := global_position
	var on := (target - p).normalized() * speed
	_seen -= delta
	if far or pl == null:
		_go(ROAM, 3.0)
		return on
	var off := p - pl.global_position
	var d := maxf(off.length(), 0.01)
	var wet := pl.submersion > 0.4
	if _mood != BOLT and wet and (d < 3.2 or (d < 7.5 and pl.velocity.dot(off / d) > 2.6)):
		# away from him, whichever side it has its head on
		_dash = (Vector3(off.x, 0.0, off.z).normalized() * 0.8 + 0.6 * vel.normalized()).normalized()
		_dash.y = clampf(off.y / d, -0.25, 0.1)
		_go(BOLT, 2.4)
		_seen = _rng.randf_range(60.0, 120.0)
	match _mood:
		BOLT:
			if _mood_t <= 0.0:
				_go(ROAM, _rng.randf_range(10.0, 25.0))
				_pick_target()
			return _dash * lerpf(speed, RUSH, smoothstep(0.0, 1.5, _mood_t))
		STRIKE:
			if _mood_t <= 0.0 or p.distance_to(target) < 0.9:
				_go(ROAM, _rng.randf_range(25.0, 60.0))
				_retarget = 0.0
			return (target - p).normalized() * RUSH * 0.9
		VISIT:
			if _mood_t <= 0.0 or d > 24.0 or not wet:
				_go(ROAM, _rng.randf_range(10.0, 25.0))
				_seen = _rng.randf_range(50.0, 110.0)
				target = p + Vector3(off.x, 0.0, off.z).normalized() * 40.0
				target.y = clampf(p.y, Terrain.height_at(target.x, target.z) + 2.5, -3.0)
				_retarget = 14.0
				return on
			var out := Vector3(off.x, 0.0, off.z).normalized()
			var by := out.cross(Vector3.UP) * _round - out * clampf((d - LOOK) * 0.35, -1.0, 1.0)
			return (by.normalized() + Vector3.UP * clampf((pl.global_position.y + 0.4 - p.y) * 0.12, -0.3, 0.3)) * speed * 1.15
	if wet and _seen <= 0.0 and d < 21.0 and pl.velocity.length() < 3.0:
		_go(VISIT, _rng.randf_range(9.0, 15.0))
		_round = 1.0 if vel.dot(off.cross(Vector3.UP)) > 0.0 else -1.0
	elif _mood_t <= 0.0:
		_mood_t = 5.0
		if _night() < 0.4 and _choose_prey():
			_go(STRIKE, 3.0)
			_retarget = 6.0
	return on


## One of the small fish within reach, with nothing between it and them.
func _choose_prey() -> bool:
	var p := global_position
	var shoal := FishSchool.nearest(p, 24.0, true)
	if shoal == null:
		return false
	var best := 18.0
	var ahead := -global_transform.basis.z
	for q in shoal._at:
		var to := q - p
		var d := to.length() * (1.3 - 0.4 * ahead.dot(to.normalized()))
		if d < best and d > 4.0 and Terrain.height_fast(q.x, q.z) < -8.5 and q.y < -1.5:
			best = d
			target = q
	if best >= 18.0:
		return false
	_ray.from = p
	_ray.to = target
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty() and _free_way(target)
