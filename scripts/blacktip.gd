class_name Blacktip
extends Requiem
## The blacktip shark. The grown ones go along the coast in loose bands, quick and never still, and want
## nothing to do with a diver: he only has to come near and they turn off, all of them at once. For food
## they forget about him: what he opens on the ground they smell from far away (ReefLife.crumbs), and
## then they go round it close by him. They hunt at dawn and at dusk: they dash at the shoals, and one or
## another shoots up from below, spinning about itself, right out of the water, and falls back on its side.
## The young ones (kind "blacktip_pup") spend the day together in the shallows of a quiet bay, low over
## the sand, where the large sharks do not come; at night they part, and each hunts on its own.

const SCENT := 26.0           # metres from which they smell food
const SPIN := 14.5            # radians a second, in a leap: three to four turns

var _young := false
var _spun := 0.0              # how far it has turned about itself (radians)
var _near_by := 20.0          # how far they go by day (m)
var _smell_t := 0.0


func _ready() -> void:
	super()
	_young = kind == "blacktip_pup"
	_rush = 4.6 if _young else 7.4
	_nerve = 1.2 if _young else 2.6
	_teeth = 3.0 if _young else 9.0
	_who = "un tiburón de puntas negras"
	_splash = 0.9
	_haste = 11.0
	_start = 5.0
	_near_by = radius
	_leap_in = _rng.randf_range(5.0, 90.0)


func _first() -> Blacktip:
	return pack[0] if not pack.is_empty() else self


## Whether it goes its own way: a young one at night.
func _alone() -> bool:
	return _young and _night() > 0.4 + 0.3 * _own


func _pick_target() -> void:
	var lead := _first()
	if lead == self or _alone() or lead.global_position.distance_to(global_position) > 45.0:
		radius = _near_by * (2.2 if _alone() else 1.0)
		super()
		return
	# with the first of them, now on this side of it and now on that
	_retarget = _rng.randf_range(2.5, 6.0)
	target = lead.global_position + lead.vel * 5.0 + _slot.rotated(Vector3.UP, _rng.randf_range(-0.9, 0.9)) * _rng.randf_range(0.7, 1.3)
	var alt: Vector2 = _cfg[3]
	target.y = minf(maxf(target.y, Terrain.height_at(target.x, target.z) + alt.x), -1.2)


func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	if far or pl == null:
		_leg = OUT
	elif _mood == LEAP:
		return _shoot(delta)
	return super(delta, pl, far)


func _wish(delta: float, pl: Player, far: bool) -> Vector3:
	if not far and pl and _mood in [ROAM, VISIT] and pl.submersion > 0.3 and not pl.dead:
		var off := global_position - pl.global_position
		var d := maxf(off.length(), 0.01)
		var bold := 0.45 if _mood == VISIT else 1.0
		if d < (3.0 if _young else 4.4) * bold or (d < 8.5 * bold and pl.velocity.dot(off / d) > 2.6):
			_scatter()
		else:
			_smell_t -= delta
			_leap_in -= delta
			if _smell_t <= 0.0 and _mood == ROAM:
				_smell_t = 1.0 + 1.5 * _own
				if _shy_t <= 0.0 and ReefLife.fresh(global_position, SCENT * (0.4 if _young else 1.0)):
					_go(VISIT, _rng.randf_range(14.0, 26.0))
					_ring = 1.0 if _rng.randf() < 0.5 else -1.0
			if _leap_in <= 0.0:
				_try_leap(pl)
	return super(delta, pl, far)


## Off, and those beside it too.
func _scatter() -> void:
	for c: Blacktip in (pack if not pack.is_empty() else [self] as Array[SeaCreature]):
		if c._mood in [ROAM, VISIT] and c.global_position.distance_to(global_position) < 9.0:
			c._go(BOLT, _rng.randf_range(1.1, 2.0))
			c._fled = 0.0


func _bolt(delta: float, out: Vector3, d: float) -> Vector3:
	var go := super(delta, out, d)
	return _hug(go) if _young else go


func _choose(_pl: Player, _d: float, _wet: bool) -> void:
	if not _young:
		_hunt(18.0)


func _visits(_d: float) -> bool:
	return ReefLife.fresh(global_position, SCENT + 8.0)


func _visit(_delta: float, _pl: Player) -> Vector3:
	return _circle(ReefLife.crumbs + Vector3.UP * (0.8 if _young else 1.7), 3.4 + 1.2 * sin(_clock * 0.47 + _own * 20.0), 1.15 + 0.2 * sin(_clock * 0.7))


func _range(_delta: float, on: Vector3) -> Vector3:
	# never at the same pace for long
	on *= 1.0 + 0.2 * sin(_clock * 0.9 + _own * 20.0) + 0.6 * smoothstep(0.90, 1.0, sin(_clock * 0.53 + _own * 40.0))
	return _hug(on) if _young else on


# ----------------------------------------------------------------- the leap

func _try_leap(pl: Player) -> void:
	_leap_in = 5.0
	var h := _hour()
	var dusk := (h > 5.4 and h < 8.2) or (h > 16.8 and h < 18.9)
	var on := -global_transform.basis.z
	on = Vector3(on.x, 0.0, on.z).normalized()
	if _young or _night() > 0.8 or (not dusk and _rng.randf() > 0.12) or not _leap_room(pl, on, 8.5):
		return
	_leap_in = _rng.randf_range(50.0, 130.0) * (1.0 if dusk else 3.0)
	_leap(on * _rng.randf_range(0.9, 2.0) + Vector3.UP * _rng.randf_range(5.6, 6.7))


func _aloft(delta: float) -> void:
	var on := Vector3(_go_up.x, 0.0, _go_up.z).normalized()
	var steep := atan2(_go_up.y, Vector2(_go_up.x, _go_up.z).length())
	var a := steep
	var haste := 5.0
	if _leg == FLY:
		a = lerpf(steep, -0.35, smoothstep(0.25, 1.0, clampf((_go_up.y - vel.y) / (2.0 * _go_up.y), 0.0, 1.0)))
		haste = 9.0
	elif _leg == FALL:
		a = -0.35
		haste = 3.0
	var f := on * cos(a) + Vector3.UP * sin(a)
	var up := Vector3.UP * cos(a) - on * sin(a)
	global_transform.basis = global_transform.basis.orthonormalized().slerp(Basis(f.cross(up), up, -f), 1.0 - exp(-haste * delta))
	if _leg == FLY or (_leg == SHOOT and global_position.y > -1.6):
		_spun += SPIN * delta
	elif _leg == FALL:
		# and back on its belly, the nearest way
		_spun = lerpf(_spun, roundf(_spun / TAU) * TAU, 1.0 - exp(-2.6 * delta))


func _animate(delta: float, spd: float) -> void:
	super(delta, spd)
	if _mood == LEAP and _leg >= SHOOT:
		_phase += 1.2 * delta * float(_cfg[2])
		_body.set_instance_shader_parameter("swim_amount", 1.2 if _leg != FALL else 0.4)
	elif _spun != 0.0:
		_spun = 0.0 if absf(wrapf(_spun, -PI, PI)) < 0.02 else lerpf(_spun, roundf(_spun / TAU) * TAU, 1.0 - exp(-3.0 * delta))
	_body.rotation.z = _spun
