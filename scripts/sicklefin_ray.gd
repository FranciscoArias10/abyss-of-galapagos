class_name SicklefinRay
extends Manta
## The sicklefin or Chilean devil ray, half as wide as a manta, a few of them together over the deep
## water off the islands. They bask: for minutes on end they hang close under the surface, hardly
## moving a wing, to get warm; then the first of them tips over and they go down after it, steeply,
## out of sight, deeper than almost any other fish, and when they come up again they lie in the sun
## once more. When the light is low they feed as the mantas do. A rare thing to see is one that
## shoots up from below, right out of the water, and falls back on it with all its width.

enum {OUT, SINK, SHOOT, FLY, FALL}
const HASTE := 9.0            # m/s2, on its way up to leap

var _leg := OUT               # what part of a leap it is at
var _leg_t := 0.0
var _go_up := Vector3.ZERO
var _over := 0.0              # how far it turns over in the air (radians)
var _deep := Vector3.ZERO     # of the first one: where they go down
var _leap_in := 40.0
var _drops: Array[GPUParticles3D] = []


func _init() -> void:
	_span = 1.30


func _ready() -> void:
	super()
	_mood_t = _rng.randf_range(1.0, 10.0)
	_leap_in = _rng.randf_range(20.0, 160.0)


func _first() -> SicklefinRay:
	return pack[0] if not pack.is_empty() else self


func _draught() -> float:
	return 0.55 if _mood == BASK or _mood == SKIM else 1.3


func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	var was := _mood
	var go := super(delta, pl, far)
	if far or pl == null:
		_leg = OUT
		return go
	var speed: float = _cfg[0]
	var lead := _first()
	if _mood == BOLT and was != BOLT:
		_leg = OUT
		for c: SicklefinRay in pack:
			# one that is frightened takes the others with it
			if c != self and c._mood != BOLT and c.global_position.distance_to(global_position) < 14.0:
				c._go(BOLT, _rng.randf_range(2.4, 3.8))
	_leap_in -= delta
	match _mood:
		ROAM:
			if lead != self and lead._mood == ROAM:
				go = _with(lead, speed)
			if _leap_in <= 0.0:
				_try_leap(pl)
		BASK:
			go = _bask(lead, speed)
			if _leap_in <= 0.0:
				_try_leap(pl)
		DIVE:
			go = _go_down(delta, lead, speed)
		LEAP:
			return _shoot(delta)
		_:
			return go
	return _arc(go, 1.0) + _walls * speed


## The first one decides, the others do as it does; but for a leap, that is everyone's own affair.
func _choose(pl: Player, eye: Vector3, d: float) -> void:
	var lead := _first()
	if lead != self:
		_mood_t = 2.0
		if lead._mood in [ROAM, BASK, DIVE] and _mood in [ROAM, BASK, DIVE]:
			_go(lead._mood, 2.0 + _own)
		return
	var h := _hour()
	var low := (h > 5.6 and h < 8.5) or (h > 16.5 and h < 19.0)
	var roll := _rng.randf()
	if _mood == DIVE:
		_go(BASK, _rng.randf_range(90.0, 170.0))
	elif _mood == BASK and _own + roll > 0.7 and _find_deep():
		_go(DIVE, _rng.randf_range(80.0, 120.0))
	elif low and roll < 0.55:
		_go(SKIM, 160.0)
		_passes = _rng.randi_range(3, 6)
		_way = -global_transform.basis.z
		_next_pass(false)
	elif _night() < 0.5 and roll < 0.85:
		_go(BASK, _rng.randf_range(80.0, 170.0))
	elif d < 22.0 and pl.submersion > 0.5 and pl.velocity.length() < 1.6 and roll > 0.7:
		_go(VISIT, 60.0)
		_passes = 1
		_aim_at(eye)
	elif _night() > 0.5 and roll < 0.6 and _find_deep():
		_go(DIVE, _rng.randf_range(90.0, 150.0))
	else:
		_go(ROAM, _rng.randf_range(35.0, 80.0))
		_pick_target()


## In its place beside the first one, and behind it.
func _with(lead: SeaCreature, speed: float) -> Vector3:
	var f := Vector3(lead.vel.x, 0.0, lead.vel.z).normalized()
	var at := lead.global_position + f.cross(Vector3.UP) * _slot.x + Vector3.UP * _slot.y - f * _slot.z
	at += 0.7 * Vector3(sin(0.17 * _clock + _own * 9.0), 0.6 * sin(0.23 * _clock + _own * 17.0), sin(0.13 * _clock + _own * 31.0))
	return (lead.vel + (at - global_position).limit_length(6.0) * 0.30).limit_length(speed * 1.6)


## Under the surface, round and round in the sun, as slow as it can go.
func _bask(lead: SicklefinRay, speed: float) -> Vector3:
	var p := global_position
	var o := Vector3(p.x - lead.home.x, 0.0, p.z - lead.home.z)
	var r := maxf(o.length(), 0.1)
	var wide := 11.0 + 5.0 * _own
	var go := (o.cross(Vector3.UP) / r - o / r * clampf((r - wide) * 0.12, -1.0, 1.4)).normalized() * speed * (0.42 if r < wide + 12.0 else 0.9)
	var high := Water.lowest_surface() - 0.75 - 0.25 * _own - p.y
	return go + Vector3.UP * clampf(0.4 * high, -0.5, 0.5) * speed


## The deepest water about, that is not a wraith's.
func _find_deep() -> bool:
	var low := -22.0
	for i in 16:
		var q := home + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf()) * radius * 1.5
		var g := Terrain.height_at(q.x, q.z)
		if g < low and not Game.instance.wraiths.any(func(w: VentWraith) -> bool: return Vector2(w.home.x - q.x, w.home.z - q.z).length() < w.territory + 12.0):
			low = g
			_deep = Vector3(q.x, maxf(g + 5.0, -140.0), q.z)
	return low < -22.0


## Down after the first one, out of sight, and up again when its time is over.
func _go_down(_delta: float, lead: SicklefinRay, speed: float) -> Vector3:
	var to := lead._deep + Vector3(_slot.x, _slot.y, _slot.z) - global_position
	return to.normalized() * speed * 1.7 * clampf(0.2 * to.length(), 0.3, 1.0)


# ----------------------------------------------------------------- the leap

func _try_leap(pl: Player) -> void:
	_leap_in = 6.0
	var p := global_position
	var on := -global_transform.basis.z
	on = Vector3(on.x, 0.0, on.z).normalized()
	if p.distance_to(pl.global_position) > 90.0 or _night() > 0.3 or pack.any(func(c: SeaCreature) -> bool: return c._mood == LEAP):
		return
	for d: float in [0.0, 6.0, 14.0]:
		if Terrain.height_fast(p.x + on.x * d, p.z + on.z * d) > -10.0 or WorldDecor.is_blocked(p.x + on.x * d, p.z + on.z * d, 3.0, -8.0):
			return
	if Geometry3D.get_closest_point_to_segment(pl.global_position, p + Vector3.DOWN * 5.0, p + on * 14.0).distance_to(pl.global_position) < 6.0:
		return
	_leap_in = _rng.randf_range(90.0, 220.0)
	_go(LEAP, 30.0)
	_leg = SINK
	_leg_t = 0.0
	_go_up = on * _rng.randf_range(1.6, 2.6) + Vector3.UP * _rng.randf_range(5.6, 7.0)
	_over = _rng.randf_range(-0.10, 0.12) if _rng.randf() < 0.6 else _rng.randf_range(2.8, 3.2)


## First down, to have room to get up speed.
func _shoot(delta: float) -> Vector3:
	_leg_t += delta
	var on := Vector3(_go_up.x, 0.0, _go_up.z).normalized()
	if _leg == SINK and (global_position.y < -5.4 or _leg_t > 7.0):
		_leg = SHOOT if global_position.y < -3.6 else OUT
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
			var speed := minf(maxf(vel.dot(on), 0.0) + HASTE * delta, _go_up.length())
			vel = vel.lerp(on * speed, 1.0 - exp(-5.0 * delta))
			if vel.length() < speed:
				vel = vel.normalized() * speed
			p += vel * delta
			if p.y > top:
				_leg = FLY
				_leg_t = 0.0
				vel.y = maxf(vel.y, 0.8 * _go_up.y)
				_go_up = vel
				AssetFactory.throw_drops(self, _drops, Vector3(p.x, top, p.z), 0.7, 3.0, 110.0, 2)
		FLY:
			vel.y -= 9.8 * delta
			p += vel * delta
			if vel.y < 0.0 and p.y < top + 0.05:
				_leg = FALL
				_leg_t = 0.0
				AssetFactory.throw_drops(self, _drops, Vector3(p.x, top, p.z), 1.0, 3.6, 110.0, 2, "slap")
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
	var on := Vector3(_go_up.x, 0.0, _go_up.z).normalized()
	var a := atan2(vel.y, maxf(Vector2(vel.x, vel.z).length(), 0.01))
	var haste := 4.0
	if _leg == FLY:
		var k := clampf((_go_up.y - vel.y) / (2.0 * _go_up.y), 0.0, 1.0)
		a = lerpf(atan2(_go_up.y, Vector2(_go_up.x, _go_up.z).length()), _over, smoothstep(0.15, 0.97, k))
		haste = 12.0
	elif _leg == FALL:
		a = lerpf(_over, -0.4 if _over < 1.0 else TAU - 0.4, smoothstep(0.1, 0.95, _leg_t / 2.2))
		haste = 7.0
	# beyond a right angle it lies on its back
	var f := on * cos(a) + Vector3.UP * sin(a)
	var up := Vector3.UP * cos(a) - on * sin(a)
	_bank = 0.0
	global_transform.basis = global_transform.basis.orthonormalized().slerp(Basis(f.cross(up), up, -f), 1.0 - exp(-haste * delta))


func _animate(delta: float, spd: float) -> void:
	super(delta, spd)
	var amount := _amount
	if _mood == BASK:
		amount *= 0.45
	elif _mood == LEAP and _leg >= SHOOT:
		amount = 1.15 if _leg != FALL else 0.3
		_phase += 0.9 * delta * float(_cfg[2])
	_body.set_instance_shader_parameter("swim_phase", _phase)
	_body.set_instance_shader_parameter("swim_amount", amount)


func spine() -> PackedVector3Array:
	var pts := PackedVector3Array()
	for q: Vector3 in [Vector3(0, 0, -0.60), Vector3.ZERO, Vector3(0.95, 0, 0.0), Vector3.ZERO, Vector3(-0.95, 0, 0.0), Vector3.ZERO, Vector3(0, 0, 0.62)]:
		pts.append(global_transform * (q * size))
	return pts
