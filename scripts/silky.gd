class_name Silky
extends Requiem
## The silky shark, smooth and slim, of the open water off the islands: by day and by night it keeps to
## the upper fifty metres. A few of them stay in sight of each other and go after the tunas, and where
## these have driven a shoal together the silkies go through it as well. Of all of them it is the boldest
## with a diver: it comes straight up to him, goes round him nearer and nearer, leaves, and is back.
## Others travel with a whale shark (host): they swim all about it, and one after another they come up
## beside it and rub themselves along its skin, that is as rough as a file, to be rid of what lives on theirs.

const COMPANY := 3            # so many of them look at a diver at the same time
enum {COME, ALONG}

var host: WhaleShark
var _looked := 0.0            # seconds it has been going round him
var _turn_at := 0.0
var _part := COME             # of a rub
var _part_t := 0.0
var _where := Vector2.ZERO    # where on the whale: along it, and how far up its flank
var _on := Transform3D()      # how it lies against it, in the space of the whale
var _rub_in := 20.0
var _cleaned: Node3D          # the whale it touches just now (FaunaTest)


func _ready() -> void:
	super()
	_rush = 8.0
	_nerve = 3.0
	_teeth = 13.0
	_who = "un tiburón sedoso"
	_break = Vector2(12.0, 32.0)
	_rub_in = _rng.randf_range(6.0, 40.0)


func _first() -> Silky:
	return pack[0] if not pack.is_empty() else self


func _pick_target() -> void:
	if host and is_instance_valid(host) and host.is_inside_tree():
		target = host.global_position
		_retarget = 5.0
		return
	var lead := _first()
	if lead != self and lead.global_position.distance_to(global_position) < 60.0:
		_retarget = _rng.randf_range(3.0, 7.0)
		target = lead.global_position + lead.vel * 5.0 + _slot.rotated(Vector3.UP, _rng.randf_range(-0.7, 0.7))
	else:
		super()
		if lead == self:
			# behind the tunas, while they are not too far from here
			for s in FishSchool.raiders:
				if s._ranges and Vector2(s.middle().x - home.x, s.middle().z - home.z).length() < radius * 1.3:
					target = s.middle() - s._aim * 11.0 + Vector3.DOWN * 1.5
					_retarget = 4.0
	target.y = clampf(target.y, Terrain.height_at(target.x, target.z) + 3.0, -2.5)


func _choose(pl: Player, d: float, wet: bool) -> void:
	_mood_t = 3.0
	if wet and d < 26.0 and about().filter(func(c: SeaCreature) -> bool: return c is Silky and c._mood == VISIT).size() < COMPANY:
		_go(VISIT, _rng.randf_range(28.0, 50.0))
		_looked = 0.0
		_ring = 1.0 if vel.dot((global_position - pl.global_position).cross(Vector3.UP)) > 0.0 else -1.0
		return
	var ball := FishSchool.nearest(global_position, 22.0, true)
	if ball and ball._open != Vector2.ZERO and _rng.randf() < 0.3 and host == null and _free_way(ball.middle()):
		_prey = ball.middle()
		_go(STRIKE, 3.0)
	elif host == null:
		_hunt()


## Nearer and nearer; now and then it turns and goes round the other way.
func _visit(delta: float, pl: Player) -> Vector3:
	_looked += delta
	_turn_at -= delta
	if _turn_at <= 0.0:
		_turn_at = _rng.randf_range(9.0, 18.0)
		_ring = -_ring
	var want := lerpf(7.5, 2.9, smoothstep(2.0, 32.0, _looked)) + 0.8 * sin(_clock * 0.37 + _own * 20.0)
	return _circle(pl.camera.global_position, want, 1.0 + 0.15 * sin(_clock * 0.6 + _own * 9.0))


func _wish(delta: float, pl: Player, far: bool) -> Vector3:
	if far or host == null or not is_instance_valid(host):
		return super(delta, pl, far)
	_rub_in -= delta
	if _mood == CLEAN:
		return _come_up(delta) if _part == COME else vel
	if _mood == ROAM and _rub_in <= 0.0:
		_rub_in = 4.0
		if host.free_for(self):
			_rub_in = _rng.randf_range(25.0, 60.0)
			# on the side of it where it is
			var side := signf((host.global_transform.affine_inverse() * global_position).x)
			_where = Vector2(_rng.randf_range(-0.4, 0.9), _rng.randf_range(0.10, 0.85))
			_where.y = _where.y if side > 0.0 else PI - _where.y
			_part = COME
			_part_t = 0.0
			_go(CLEAN, 30.0)
	return super(delta, pl, far)


## All about the whale, each on its own round of it.
func _range(delta: float, on: Vector3) -> Vector3:
	if host == null or not is_instance_valid(host):
		return super(delta, on)
	var a := 0.16 * _clock * (1.0 if _own < 0.5 else -1.0) + _own * 40.0
	var wide := 3.3 + 1.5 * _own + 0.5 * sin(0.31 * _clock)
	var at := host.global_transform * Vector3(wide * cos(a), 0.6 + 2.2 * sin(a), 5.5 * sin(0.11 * _clock + _own * 23.0))
	at.y = clampf(at.y, Terrain.height_fast(at.x, at.z) + 2.0, -1.6)
	return host.vel + (at - global_position).limit_length(4.0) * 0.42


## To the place on its flank where it will begin, from behind and a little off it.
func _come_up(delta: float) -> Vector3:
	_part_t += delta
	var skin := host.skin_at(_where.x + 1.1, _where.y)
	var to := skin.origin + skin.basis.y * 1.1 - global_position
	if to.length() < 0.7:
		_part = ALONG
		_part_t = 0.0
		_on = host.global_transform.affine_inverse() * global_transform
	elif _part_t > 14.0 or host._mood == BOLT:
		_go(ROAM, 10.0)
	return host.vel + to.limit_length(3.0) * 0.8


## Not out of the way of the whale that it goes to.
func _look_round(delta: float) -> void:
	super(delta)
	if _mood == CLEAN:
		_near.erase(host)


func _swim(desired: Vector3, delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	_cleaned = host if _mood == CLEAN and _part == ALONG and is_instance_valid(host) else null
	if _cleaned:
		_rub(delta)
		return
	super(desired, delta, pl, space)
	if _mood == CLEAN and is_instance_valid(host):
		# on its way there it goes round the body of it, not through it
		var p := global_position
		var q := clear_of(p, _lines(p), host._lines(host.global_position).slice(0, 6), float(TRUNK[kind][2]) * size + 0.98 * host.size)
		global_position += (q - p).limit_length(2.5 * delta)


func _turn_to(delta: float) -> void:
	if _mood != CLEAN or _part != ALONG:
		super(delta)


## Along its skin from behind, its own flank pressed against it, wriggling; and off again.
func _rub(delta: float) -> void:
	_part_t += delta
	var t := _part_t
	var press := smoothstep(0.0, 1.0, t) * smoothstep(5.2, 4.2, t)
	var skin := host.skin_at(_where.x + 1.1 - 0.62 * minf(t, 5.2), _where.y)
	var out := skin.basis.y
	_tuck = press
	var f := (-skin.basis.z + out * (0.10 * sin(8.0 * t) * press + 0.35 * smoothstep(4.2, 5.0, t) - 0.22 * (1.0 - smoothstep(0.0, 0.9, t)))).normalized()
	var up := f.cross(out)
	up = (up if up.y > 0.0 else -up).normalized()
	var goal := Transform3D(Basis(f.cross(up), up, -f), skin.origin + out * (float(TRUNK[kind][2]) * size * 0.98 + lerpf(1.1, 0.06 + 0.03 * absf(sin(8.0 * t)), press)))
	var to := host.global_transform.affine_inverse() * goal
	var k := 1.0 - exp(-(2.0 + 5.0 * press) * delta)
	_on.origin = _on.origin.lerp(to.origin, k)
	_on.basis = _on.basis.orthonormalized().slerp(to.basis.orthonormalized(), k)
	var was := global_position
	global_transform = host.global_transform * _on
	vel = (global_position - was) / maxf(delta, 0.001)
	_bank = 0.0
	if t > 5.4 or host._mood == BOLT:
		vel = host.vel + out * 1.1 - global_transform.basis.z * 0.5
		_go(ROAM, _rng.randf_range(4.0, 10.0))
