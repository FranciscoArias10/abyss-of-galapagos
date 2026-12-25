class_name Leaper
extends SeaCreature
## One of those that, now and then, shoot right out of the water: down first, to have room to get up
## speed, then up through the surface, through the air and back into the sea, its own way (_leg). When
## it does so, and how it holds its body meanwhile (_aloft), is up to each kind.

enum {OUT, SINK, SHOOT, FLY, FALL}

var _leg := OUT               # what part of a leap it is at
var _leg_t := 0.0
var _go_up := Vector3.ZERO    # how it leaves the water (m/s)
var _leap_in := 40.0          # seconds until it thinks of the next one
var _haste := 9.0             # m/s2, on its way up
var _start := 5.4             # how deep it goes down for it (m)
var _splash := 1.0            # how much water it moves
var _drops: Array[GPUParticles3D] = []


## Whether it can leap here, the way it heads: a diver about who could see it, though not in its way,
## enough water under it, and none of its company at it already.
func _leap_room(pl: Player, on: Vector3, deep: float) -> bool:
	var p := global_position
	if p.distance_to(pl.global_position) > 90.0 or pack.any(func(c: SeaCreature) -> bool: return c._mood == LEAP):
		return false
	for d: float in [0.0, 6.0, 14.0]:
		if Terrain.height_fast(p.x + on.x * d, p.z + on.z * d) > -deep or WorldDecor.is_blocked(p.x + on.x * d, p.z + on.z * d, 3.0, 2.0 - deep):
			return false
	return Geometry3D.get_closest_point_to_segment(pl.global_position, p + Vector3.DOWN * 5.0, p + on * 14.0).distance_to(pl.global_position) > 6.0


## Off it goes, to leave the water with that speed.
func _leap(up: Vector3) -> void:
	_go(LEAP, 30.0)
	_leg = SINK
	_leg_t = 0.0
	_go_up = up


## The first part of it: down, to have room to get up speed.
func _shoot(delta: float) -> Vector3:
	_leg_t += delta
	var on := Vector3(_go_up.x, 0.0, _go_up.z).normalized()
	if _leg == SINK and (global_position.y < -_start or _leg_t > 7.0):
		_leg = SHOOT if global_position.y < -0.67 * _start else OUT
		_leg_t = 0.0
		if _leg == OUT:
			_go(ROAM, 10.0)
	return on * float(_cfg[0]) * 0.9 + Vector3.DOWN * 1.2


## Up, through the air and down again it goes its own way.
func _swim(desired: Vector3, delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	if _mood != LEAP or _leg < SHOOT:
		super(desired, delta, pl, space)
		return
	var p := global_position
	var top := Water.wave_height(p.x, p.z)
	match _leg:
		SHOOT:
			var on := _go_up.normalized()
			var speed := minf(maxf(vel.dot(on), 0.0) + _haste * delta, _go_up.length())
			vel = vel.lerp(on * speed, 1.0 - exp(-5.0 * delta))
			if vel.length() < speed:
				vel = vel.normalized() * speed
			p += vel * delta
			if p.y > top:
				_leg = FLY
				_leg_t = 0.0
				vel.y = maxf(vel.y, 0.8 * _go_up.y)
				_go_up = vel
				AssetFactory.throw_drops(self, _drops, Vector3(p.x, top, p.z), 0.7 * _splash, 1.0 + 2.0 * _splash, 110.0, 2)
		FLY:
			vel.y -= 9.8 * delta
			p += vel * delta
			if vel.y < 0.0 and p.y < top + 0.05:
				_leg = FALL
				_leg_t = 0.0
				AssetFactory.throw_drops(self, _drops, Vector3(p.x, top, p.z), _splash, 1.0 + 2.6 * _splash, 110.0, 2, "slap")
				vel = Vector3(vel.x * 0.4, -1.0, vel.z * 0.4)
		_:
			vel = vel.lerp(Vector3(_go_up.x, 0.0, _go_up.z).normalized() * 0.9 + Vector3.DOWN * 0.7, 1.0 - exp(-2.0 * delta))
			p += vel * delta
			p.y = minf(p.y, top - 0.08)
			if _leg_t > 2.2:
				_leg = OUT
				_go(ROAM, 14.0)
	global_position = p


func _turn_to(delta: float) -> void:
	if _mood != LEAP or _leg < SHOOT:
		super(delta)
		return
	_bank = 0.0
	_aloft(delta)


## How it holds its body out of the water, on its way there and as it falls back.
func _aloft(_delta: float) -> void:
	pass
