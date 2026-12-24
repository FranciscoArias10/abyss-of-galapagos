class_name Sailfish
extends SeaCreature
## The sailfish. It cruises just under the surface with its sail folded into the groove of its back,
## mostly alone; but several gather about a shoal of small fish in the open water. Then their sails
## go up and their bars light up pale blue: they circle the shoal, keep it together, and go in one
## at a time, from behind and without haste, until the bill is among the last fish. A slash of it to
## the side, and it turns off and makes way for the next one. They hunt by day; at night they
## stay near the surface.

const REACH := 34.0           # metres from which they see a shoal
const TIP := 1.18             # metres from its middle to the tip of its bill, at size 1
const SLASH := 0.62           # seconds
const RUSH := 5.5             # m/s, as it slashes and as it turns off
enum {ROUND, IN, CUT, OFF}

static var _flecks: Array[GPUParticles3D] = []       # the scales that come off the fish it hits

var prey: FishSchool          # of the first one: what they hunt
var _whose := 0               # and whose turn it is
var _next_t := 0.0            # seconds until that one goes in
var _part := ROUND
var _part_t := 0.0
var _mark := 0                # the fish it is after
var _way := 1.0               # which way round the shoal, and to which side it turns off
var _sail := 1.0              # 1: folded
var _blaze := 0.0
var _slash := 0.0             # its head to the side (radians)
var _flee := Vector3.ZERO


func _exit_tree() -> void:
	super()
	_flecks = _flecks.filter(func(q: GPUParticles3D) -> bool: return is_instance_valid(q) and q.get_parent() != self)


func _lead() -> Sailfish:
	return pack[0] if not pack.is_empty() else self


func _pick_target() -> void:
	super()
	var lead := _lead()
	if lead != self and lead.global_position.distance_to(global_position) < 60.0 and _own < 0.6:
		# some keep in sight of the first, the others go their own way
		target = lead.target + _slot
		target.y = clampf(target.y, Terrain.height_at(target.x, target.z) + 3.0, -2.5)


func _draught() -> float:
	return 0.55


func _wary() -> bool:
	return _part != CUT


func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	return _arc(_wish(delta, pl, far), 1.6 if _part == CUT or _mood == BOLT else 1.0)


func _wish(delta: float, pl: Player, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	var p := global_position
	var on := (target - p).normalized() * speed
	if far or pl == null:
		_go(ROAM, _rng.randf_range(2.0, 8.0))
		_part = ROUND
		return on
	var off := p - pl.global_position
	var d := maxf(off.length(), 0.01)
	if _mood != BOLT and pl.submersion > 0.4 and (d < 2.2 or (d < 5.5 and pl.velocity.dot(off / d) > 3.2)):
		_flee = (Vector3(off.x, 0.0, off.z).normalized() * 0.8 + 0.6 * vel.normalized()).normalized()
		_go(BOLT, 1.8)
		_part = ROUND
	if _mood == BOLT:
		if _mood_t <= 0.0:
			_go(ROAM, _rng.randf_range(3.0, 8.0))
			_pick_target()
		return _flee * lerpf(speed, 7.0, smoothstep(0.0, 1.0, _mood_t))
	var lead := _lead()
	if _mood == STALK:
		return _hunt(delta, lead, on)
	if _mood_t <= 0.0:
		_mood_t = 3.0
		if lead.prey == null and _night() < 0.3:
			var shoal := FishSchool.nearest(p, REACH, true)
			if shoal and _open_water(shoal):
				lead.prey = shoal
				lead._whose = 0
				lead._next_t = 5.0
				for c: Sailfish in (pack if not pack.is_empty() else [self] as Array[SeaCreature]):
					if c.global_position.distance_to(shoal.middle()) < 90.0:
						c._go(STALK, _rng.randf_range(80.0, 130.0))
						c._part = ROUND
	return on


## Whether there is room about it for them.
func _open_water(s: FishSchool) -> bool:
	var m := s.middle()
	for k in 6:
		if Terrain.height_fast(m.x + 9.0 * cos(k * TAU / 6.0), m.z + 9.0 * sin(k * TAU / 6.0)) > minf(_shoalest() - 1.0, m.y - 3.0):
			return false
	return m.y > -18.0


## Round the shoal at the length of a fish from it, until it is its turn.
func _hunt(delta: float, lead: Sailfish, on: Vector3) -> Vector3:
	var speed: float = _cfg[0]
	var p := global_position
	var shoal := lead.prey
	if not is_instance_valid(shoal) or _night() > 0.45 or _mood_t <= 0.0 or p.distance_to(shoal.middle()) > 95.0 or not _open_water(shoal):
		_go(ROAM, _rng.randf_range(50.0, 110.0))
		_part = ROUND
		_pick_target()
		if not pack.any(func(c: SeaCreature) -> bool: return c._mood == STALK):
			lead.prey = null
		return on
	shoal.hunted()
	var mid := shoal.middle()
	var o := p - mid
	var flat := Vector3(o.x, 0.0, o.z)
	var r := maxf(flat.length(), 0.01)
	var hunters := pack.filter(func(c: SeaCreature) -> bool: return c._mood == STALK) if not pack.is_empty() else [self]
	if lead == self or hunters[0] == self:
		lead._next_t -= delta
	_part_t += delta
	match _part:
		ROUND:
			var ring := shoal._reach * 0.8 + 2.3
			if hunters[lead._whose % hunters.size()] == self and lead._next_t <= 0.0:
				if r < ring + 5.0:
					_part = IN
					_part_t = 0.0
					_mark = _last_of(shoal)
					_way = 1.0 if _rng.randf() < 0.5 else -1.0
				elif lead._next_t < -8.0:
					_pass_on(lead)
			var out := flat / r
			var go := out.cross(Vector3.UP) * (1.0 if lead._way > 0.0 else -1.0) - out * clampf((r - ring) * 0.45, -1.0, 1.6)
			var high := mid.y + 0.7 * sin(0.4 * _clock + _own * 6.0)
			return go.normalized() * speed * (1.05 if r < ring + 4.0 else 1.9) + Vector3.UP * clampf((high - p.y) * 0.5, -0.6, 0.6)
		IN:
			var to := shoal._at[_mark] - p
			var tip := p - global_transform.basis.z * TIP * size
			if tip.distance_to(shoal._at[_mark]) < 0.45 or (to.length() < 2.2 and -global_transform.basis.z.dot(to.normalized()) > 0.9 and tip.distance_to(shoal._at[_mark]) < 0.8):
				_part = CUT
				_part_t = 0.0
				_scales(shoal._at[_mark])
			elif _part_t > 11.0:
				_part = OFF
				_part_t = 0.0
			elif fmod(_part_t, 1.5) < delta:
				_mark = _last_of(shoal)
			return to.normalized() * speed * lerpf(1.7, 1.15, smoothstep(4.0, 1.6, to.length())) + shoal._cvel
		CUT:
			if _part_t > SLASH:
				_part = OFF
				_part_t = 0.0
			return -global_transform.basis.z * RUSH * 0.7
		_:
			if _part_t > 1.7:
				_part = ROUND
				_pass_on(lead)
			var side := global_transform.basis.x * _way
			return (Vector3(side.x, 0.0, side.z).normalized() + 0.6 * flat / r).normalized() * RUSH * lerpf(1.0, 0.4, _part_t / 1.7)
	return on


func _pass_on(lead: Sailfish) -> void:
	lead._whose += 1
	lead._next_t = _rng.randf_range(0.6, 3.0)


## The fish of the shoal that is nearest to it: one at the rear of it.
func _last_of(shoal: FishSchool) -> int:
	var tip := global_position - global_transform.basis.z * TIP * size
	var best := 0
	var near := INF
	for i in shoal.count:
		var d := shoal._at[i].distance_squared_to(tip)
		if d < near:
			near = d
			best = i
	return best


## Silver scales where the bill has struck, that sink and turn in the light.
func _scales(at: Vector3) -> void:
	var pl: Player = Game.instance.player if Game.instance else null
	if pl == null or pl.global_position.distance_to(at) > 26.0:
		return
	var q: GPUParticles3D
	if _flecks.size() < 3:
		q = AssetFactory.make_particles(18, 6.0, 0.011, Color(0.86, 0.93, 0.97, 0.95), Vector3(0.10, 0.10, 0.10), Vector2(0.10, 0.55), Vector3(0.0, -0.035, 0.0), Vector3.UP, 180.0)
		q.one_shot = true
		q.emitting = false
		q.explosiveness = 0.95
		q.top_level = true
		var pm := q.process_material as ParticleProcessMaterial
		pm.damping_min = 0.5
		pm.damping_max = 0.9
		add_child(q)
	else:
		q = _flecks.pop_front()
	_flecks.append(q)
	q.global_position = at
	q.restart()


func _animate(delta: float, spd: float) -> void:
	super(delta, spd)
	var sail := 1.0
	var blaze := 0.0
	if _mood == STALK:
		sail = 0.0 if _part == IN or _part == CUT else (0.55 if _part == ROUND else 0.8)
		blaze = 1.0 if _part == IN or _part == CUT else 0.6
	_sail = move_toward(_sail, sail, (2.2 if sail < _sail else 1.1) * delta)
	_blaze = move_toward(_blaze, blaze, (1.6 if blaze > _blaze else 0.35) * delta)
	var cut := 0.0
	if _part == CUT:
		# back a little, across, and home
		var u := _part_t / SLASH
		cut = _way * (-0.20 * smoothstep(0.0, 0.18, u) + 0.72 * smoothstep(0.18, 0.42, u) - 0.52 * smoothstep(0.55, 1.0, u))
	_slash = lerpf(_slash, cut, 1.0 - exp(-26.0 * delta))
	_body.set_instance_shader_parameter("fold", _sail)
	_body.set_instance_shader_parameter("ablaze", _blaze)
	_body.set_instance_shader_parameter("nod", Vector2(0.0, _slash))
