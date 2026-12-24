class_name Stingray
extends SeaCreature
## The two rays that live on the bottom. They swim with the rim of their disc: a wave runs along it
## from the front to the back.
## - The diamond stingray ("stingray") spends the day in the sand, often beside a rock, with a thin
##   layer of it on its back and only its eyes out. It trusts in not being seen; but who comes too
##   close has it burst out before him in a cloud, and it buries itself again some way off. At night
##   it goes about low over the sand, lands where it smells something and pumps with its disc until
##   it has dug it out; the small fish that live on crumbs come to see (ReefLife.offer).
## - The marbled ray ("marbled_ray") rests by day on the sand at the foot of the rocks, alone or two or
##   three together, with hardly any of it on its back. It lets a diver come near; who presses it
##   sees its tail go up over its back, the sting forward, before it leaves. At night it feeds in the
##   same way, and comes to look at him.
## Who lands on one is stung.

const RADIUS := {"stingray": 0.43, "marbled_ray": 0.68}            # of its disc (m at size 1)
const SPRINT := {"stingray": 4.8, "marbled_ray": 3.1}              # m/s, when it leaves in a hurry
const TWIST := {"stingray": 7.5, "marbled_ray": 4.0}               # and how fast it spins round then (radians a second)
const TAIL := {"stingray": Vector2(0.30, 1.30), "marbled_ray": Vector2(0.46, 1.45)}       # where it begins, and how long it is (m)
const LIFT := {"stingray": 0.020, "marbled_ray": 0.032}            # from its belly to its middle (m)
const COVER := {"stingray": Vector2(0.92, 1.0), "marbled_ray": Vector2(0.10, 0.42)}       # how much of its back the sand covers
const DEEP := {"stingray": 0.066, "marbled_ray": 0.010}            # how far it works itself down into it (m)
const BURY := {"stingray": 2.8, "marbled_ray": 1.0}                # seconds that takes it
const STING := 15.0
const NAMES := {"stingray": "Te picó una raya látigo", "marbled_ray": "Te picó una raya marmórea"}

var _landed := false         # it lies on the ground
var _settled := false        # it has found itself a place since the ground about it is there
var _sunk := 0.0             # how much of its back the sand covers just now, and will
var _cover := 1.0
var _bury := 0.0             # seconds it still shakes the sand over itself
var _press := 0.0            # seconds he has been too near
var _threat := 0.0           # how far its tail is up
var _dash := Vector3.ZERO    # the way it bursts off, how much of it is free still (m), and how fast (m/s)
var _clear := 0.0
var _rush := 0.0
var _hump := 0.0             # its middle raised off the ground (m)
var _swing := Vector2.ZERO   # its tail to the right, and up (radians)
var _lay := 0.0              # ...as the ground is where that lies
var _amount := 0.6
var _rate := 0.8
var _pump := 0.0
var _looked := 0.0           # seconds until a diver is worth a look again
var _spared := 0.0           # and until it stings again
var _aim_t := 0.0            # and until it sees again from where it comes to its place
var _clouds: Array[GPUParticles3D] = []


func _ready() -> void:
	super()
	_mood_t = 0.5 + 2.0 * _own
	_cover = lerpf((COVER[kind] as Vector2).x, (COVER[kind] as Vector2).y, _own)
	var r: float = RADIUS[kind]
	_body.custom_aabb = AABB(Vector3(-1.2 * r, -0.2, -1.2 * r), Vector3(2.4 * r, 1.9, 1.4 * r + 1.9))


## Whether this is its time to be about: the night, and for some of them an hour of the day.
func _astir() -> bool:
	return _night() > 0.30 + 0.35 * _own


func _draught() -> float:
	return 0.45


func _wary() -> bool:
	return _mood != VISIT


func _leave(mood: int, t: float) -> void:
	_landed = false
	_bury = 0.0
	_go(mood, t)
	_retarget = 0.0


# ----------------------------------------------------------------- what it is up to

func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	var p := global_position
	var on := _hug((target - p).normalized() * speed)
	_looked -= delta
	_spared -= delta
	if far or pl == null:
		if _mood == BOLT or _mood == VISIT:
			_leave(ROAM, 3.0)
		return on
	var gap := _gap(pl)
	match _mood:
		REST, FEED:
			if not _landed:
				if gap < 0.9:
					_leave(ROAM, 4.0)          # he is in the way there
			elif not _bothered(delta, pl, gap) and _mood_t <= 0.0:
				if _mood == FEED or _astir() or _rng.randf() < 0.4:
					_leave(ROAM, _rng.randf_range(7.0, 20.0))
				else:
					_mood_t = _rng.randf_range(90.0, 200.0)
			return on
		BOLT:
			if _mood_t <= 0.0:
				_go(ROAM, _rng.randf_range(4.0, 9.0))
			return _dash * speed * lerpf(1.2, 2.6, clampf(_mood_t, 0.0, 1.0))
		VISIT:
			return _arc(_look_at_him(pl, gap), 1.3)
	if _mood_t <= 0.0:
		_what_next(pl, gap)
	return _arc(on, 1.3)


func _what_next(pl: Player, gap: float) -> void:
	_mood_t = 1.5 + _own
	var p := global_position
	if not WorldDecor.is_built(Vector2(p.x, p.z), 14.0):
		return
	var about := _astir()
	if kind == "marbled_ray" and about and _looked <= 0.0 and gap > 1.6 and gap < 13.0 and pl.submersion > 0.5 and pl.velocity.length() < 2.0 and _rng.randf() < 0.6:
		_go(VISIT, _rng.randf_range(11.0, 18.0))
		_looked = 90.0
		_ring = 1.0 if _rng.randf() < 0.5 else -1.0
		return
	var hungry := about or (_own < 0.5 and _settled and _rng.randf() < 0.35)
	if not _find_place(p, 7.0 if hungry else 13.0, FEED if hungry else REST):
		_retarget = minf(_retarget, 1.0)
		return
	_mood_t = 60.0 if hungry else _rng.randf_range(120.0, 300.0)
	if not _settled and not hungry and _unseen(pl, p) and _unseen(pl, Vector3(_place.x, p.y, _place.y)):
		# nobody has seen it come: it has been there for hours
		_landed = true
		_sunk = _cover
		global_transform = _pose()
		vel = Vector3.ZERO
		_lay_down()
	_settled = true


## Low round him, once or twice.
func _look_at_him(pl: Player, gap: float) -> Vector3:
	var speed: float = _cfg[0]
	var p := global_position
	if _mood_t <= 0.0 or gap > 15.0 or pl.submersion < 0.3 or not _astir():
		_leave(ROAM, _rng.randf_range(15.0, 35.0))
	var eye := pl.camera.global_position
	var side := Vector3(p.x - eye.x, 0.0, p.z - eye.z)
	var r := maxf(side.length(), 0.01)
	side /= r
	var want := 2.7 + 0.5 * sin(0.37 * _clock + _own * 9.0)
	var go := (side.cross(Vector3.UP) * _ring - side * clampf((r - want) * 0.6, -1.2, 1.5)).normalized() * speed * 1.1
	go.y = clampf((minf(eye.y - 0.7, Terrain.height_fast(p.x, p.z) + 2.4) - p.y) * 0.6, -0.35, 0.35) * speed
	return go


# ----------------------------------------------------------------- the diver

## Metres of water between him and its disc.
func _gap(pl: Player) -> float:
	var line := diver_line(pl)
	var p := global_position
	var off := Geometry3D.get_closest_point_to_segment(p, line[0], line[1]) - p
	return Vector2(maxf(Vector2(off.x, off.z).length() - float(RADIUS[kind]) * size, 0.0), off.y).length()


## He is near it as it lies there: true when it has had enough, and is off.
func _bothered(delta: float, pl: Player, gap: float) -> bool:
	var fast := minf(pl.velocity.length(), 5.0)
	if pl.submersion < 0.3 or pl.dead:
		fast = 0.0
		gap = maxf(gap, 5.0)
	if gap < 0.32 and _spared <= 0.0:
		# he has laid his hand on it, or his knee
		_spared = 25.0
		_threat = 1.0
		pl.take_damage(STING, NAMES[kind])
		_slip(pl)
		return true
	var shy := kind == "stingray"
	var near := (0.85 + 0.22 * fast if _bury <= 0.0 else 1.7) if shy else 1.25 + 0.15 * fast
	_press = _press + delta if gap < near else maxf(_press - 0.5 * delta, 0.0)
	_threat = move_toward(_threat, 1.0 if not shy and _press > 0.55 else 0.0, (2.0 if _press > 0.55 else 0.45) * delta)
	if _press > ((0.12 + 0.22 * _own) if shy else (3.2 if gap > 0.6 else 1.6)) or (not shy and gap < 1.6 and fast > 4.0):
		_slip(pl)
		return true
	return false


## Off, low over the ground, by whichever way is free and leads away from him.
func _slip(pl: Player) -> void:
	var p := global_position
	var eye := pl.global_position
	var nose := -global_transform.basis.z
	nose = Vector3(nose.x, 0.0, nose.z).normalized()
	var from := Vector3(p.x - eye.x, 0.0, p.z - eye.z)
	from = from.normalized() if from.length() > 0.15 else nose
	var disc := PackedVector2Array()
	for k: float in [0.0, 1.0, -1.0, 0.5, -0.5]:
		disc.append(Vector2(k * 0.98 * float(RADIUS[kind]) * size, 0.0))
	var best := -INF
	for i in 24:
		var way := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 24.0)
		var a := p + way * 0.2
		var b := p + way * 9.0
		a.y = maxf(Terrain.height_fast(a.x, a.z), p.y - 0.1) + 0.40
		b.y = Terrain.height_fast(b.x, b.z) + 0.45
		if b.y > -1.4:
			continue
		var room := 0.2 + _open_way(a, b, disc) - 0.4 * size
		var past := Geometry3D.get_closest_point_to_segment(eye, p, p + way * maxf(room, 0.0)).distance_to(eye)
		var score := room + 1.2 * minf(past, 3.0) + 2.6 * way.dot(from) + 0.9 * way.dot(nose) - (6.0 if past < 0.8 else 0.0)
		if score > best:
			best = score
			_dash = (b - a).normalized()
			_clear = maxf(room, 0.0)
	_cloud(p, 2.6 if kind == "stingray" else 2.0)
	_press = 0.0
	_leave(BOLT, 2.6 if kind == "stingray" else 3.4)
	_rush = 0.5
	var to := p + _dash * 18.0
	target = Vector3(to.x, Terrain.height_at(to.x, to.z) + 0.5, to.z)
	_retarget = 14.0


## The burst itself, along the way that it has seen to be free; after that as always.
func _swim(desired: Vector3, delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	if _mood != BOLT or _clear <= 0.0:
		if _mood == REST or _mood == FEED:
			desired = _arc(desired, _bend(delta))
		super(desired, delta, pl, space)
		return
	var turned := smoothstep(-0.3, 0.7, -global_transform.basis.z.normalized().dot(_dash))
	_rush = move_toward(_rush, float(SPRINT[kind]) * lerpf(0.25, 1.0, turned) * lerpf(0.5, 1.0, clampf(_mood_t - 0.6, 0.0, 1.0)), 13.0 * delta)
	var step := minf(_rush * delta, _clear)
	_clear = _clear - step if _clear - step > 0.02 else 0.0
	var p := global_position + Vector3(_dash.x, 0.0, _dash.z) * step
	var g := Terrain.height_fast(p.x, p.z)
	p.y = maxf(move_toward(p.y, g + 0.48, (0.9 + 0.2 * _rush) * delta), g + 0.03)
	vel = _dash * _rush
	global_position = p


# ----------------------------------------------------------------- how it swims

## Level with the ground right under it, a little on one side in a turn; it spins round quickly.
func _turn_to(delta: float) -> void:
	if vel.length() < 0.05 or has_meta("freeze_speed"):
		return
	var old := -global_transform.basis.z
	var p := global_position
	var over := p.y - Terrain.height_fast(p.x, p.z)
	var n := Vector3.UP.lerp(Terrain.normal_fast(p.x, p.z), smoothstep(1.8, 0.5, over)).normalized()
	var on := Vector3(vel.x, 0.0, vel.z)
	on = on.normalized() if on.length() > 0.05 else Vector3(old.x, 0.0, old.z).normalized()
	var rate := Vector3(old.x, 0.0, old.z).signed_angle_to(on, Vector3.UP) / maxf(delta, 0.001)
	_bank = lerpf(_bank, clampf(-0.3 * rate, -0.42, 0.42), 1.0 - exp(-2.4 * delta))
	_turn = lerpf(_turn, clampf(0.5 * rate, -0.8, 0.8), 1.0 - exp(-3.0 * delta))
	on = (on.slide(n).normalized() + Vector3.UP * clampf(0.5 * vel.y / float(_cfg[0]), -0.25, 0.4) * smoothstep(0.7, 1.6, over)).normalized()
	n = (n - on * n.dot(on)).normalized()
	_come_round(Basis(on.cross(n), n, -on).rotated(on, _bank), 9.0 if _mood == BOLT else 2.6, float(TWIST[kind]) if _mood == BOLT else 2.2, delta)


func _animate(delta: float, spd: float) -> void:
	var k := spd / float(_cfg[0])
	var amount := clampf(0.42 + 0.50 * k, 0.4, 1.25)
	var rate := clampf(0.55 + 0.50 * k, 0.5, 3.0)
	var swing := Vector2(-0.45 * _turn, 0.03)
	var hump := 0.0
	var sand := 0.0
	if _mood == BOLT:
		amount = 1.35
	elif _landed:
		_bury -= delta
		amount = 0.0
		rate = 0.5
		sand = _cover if _mood == REST else 0.12
		swing = Vector2(0.20 * sin(_own * 31.0), _lay)
		if _bury > 0.0:
			# it beats up the sand, and lets it fall on its back
			amount = 0.95 if kind == "stingray" else 0.4
			rate = 2.1
			hump = 0.012 + 0.012 * sin(13.0 * _clock)
		elif _mood == FEED:
			# up with its middle, and down: the water that it sucks and spits lays bare what is there
			var pull := smoothstep(0.0, 0.4, _pump) * smoothstep(2.0, 1.2, _pump)
			hump = 0.020 + 0.055 * pull * (0.5 + 0.5 * sin(5.2 * _clock))
			amount = 0.16 + 0.34 * pull
			rate = 0.9
		else:
			hump = 0.004 * (1.0 + sin(1.5 * _clock + _own * 6.0))          # it breathes
	elif _mood == REST or _mood == FEED:
		amount = maxf(amount, 0.5)
	if _threat > 0.01:
		swing = swing.lerp(Vector2(0.34 * sin(2.6 * _clock) + 0.10 * sin(4.3 * _clock), 2.35 + 0.12 * sin(1.9 * _clock)), smoothstep(0.0, 1.0, _threat))
		hump = maxf(hump, 0.05 * _threat)
	if not _landed:
		_threat = move_toward(_threat, 0.0, 0.8 * delta)
	_sunk = move_toward(_sunk, sand, (1.0 / float(BURY[kind]) if sand > _sunk else 1.9) * delta)
	_amount = lerpf(_amount, amount, 1.0 - exp(-(9.0 if _mood == BOLT else 4.0) * delta))
	_rate = lerpf(_rate, rate, 1.0 - exp(-6.0 * delta))
	_hump = lerpf(_hump, hump, 1.0 - exp(-9.0 * delta))
	_swing = _swing.lerp(swing, 1.0 - exp(-(3.2 if _threat < 0.5 else 5.0) * delta))
	_phase += delta * float(_cfg[2]) * _rate
	_body.set_instance_shader_parameter("swim_phase", _phase)
	_body.set_instance_shader_parameter("swim_amount", _amount)
	_body.set_instance_shader_parameter("turn", _turn if not _landed else 0.0)
	_body.set_instance_shader_parameter("tail", _swing)
	_body.set_instance_shader_parameter("hump", _hump)
	_body.set_instance_shader_parameter("sunk", _sunk)


# ----------------------------------------------------------------- on the ground

## Sand with room for its disc, and for its tail behind it: by day rather at the foot of a rock.
func _find_place(p: Vector3, r: float, mood: int) -> bool:
	var disc := float(RADIUS[kind]) * size
	var pl: Player = Game.instance.player if Game.instance else null
	var some: Array[Vector3] = []             # x, z, and how good it is
	var others := about().filter(func(c: SeaCreature) -> bool: return c != self and c._mood in [FEED, REST] and Vector2(c._place.x - p.x, c._place.y - p.z).length() < r + disc + 1.3)
	for i in 26:
		var q := Vector2(p.x, p.z) + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * r
		var y := Seabed.ground_y(q.x, q.y)
		if y > _shoalest() - 0.3 or y < -46.0 or Terrain.lava_field(q.x, q.y) > 0.12 or Terrain.normal_fast(q.x, q.y).y < 0.95:
			continue
		if WorldDecor.is_blocked(q.x, q.y, disc + 0.22) or Caves.rim_distance(q.x, q.y) < disc + 1.5:
			continue
		if pl and Vector2(q.x - pl.global_position.x, q.y - pl.global_position.z).length() < (6.0 if mood == REST else 3.5):
			continue
		if others.any(func(c: SeaCreature) -> bool: return Vector2(c._place.x, c._place.y).distance_to(q) < disc + 1.3):
			continue
		var by_rock := WorldDecor.near_obstacles(Vector3(q.x, y, q.y), disc + (0.9 if kind == "marbled_ray" else 1.4))
		some.append(Vector3(q.x, q.y, _rng.randf() + (1.6 if kind == "marbled_ray" else 0.5) * float(by_rock and mood == REST)))
	some.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z > b.z)
	var was := _place
	var mood_was := _mood
	_mood = mood
	for q in some.slice(0, 7):
		var yaw := atan2(p.x - q.x, p.z - q.y)            # as it comes, if there is room for its tail
		for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.4, -2.4]:
			_place = Vector3(q.x, q.y, yaw + a)
			if _tail_free():
				if _even() and _fits():
					_late = 0.0
					return true
				break
	_place = was
	_mood = mood_was
	return false


## Whether the ground there is as flat as it is itself.
func _even() -> bool:
	var was := _sunk
	_sunk = 0.0
	var to := _pose()
	_sunk = was
	var r := float(RADIUS[kind]) * size
	for k in 8:
		var q := to * (Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0) * r * 0.85)
		var over := q.y - float(LIFT[kind]) * size - Seabed.ground_y(q.x, q.z)
		if over > 0.05 or over < -0.045:
			return false
	return true


## Whether nothing stands where its tail would lie.
func _tail_free() -> bool:
	var back := Vector3(sin(_place.z), 0.0, cos(_place.z))
	var t: Vector2 = TAIL[kind]
	var a := Vector3(_place.x, 0.0, _place.y) + back * t.x * size
	var b := a + back * t.y * size
	a.y = Seabed.ground_y(a.x, a.z) + 0.10
	b.y = Seabed.ground_y(b.x, b.z) + 0.10
	_ray.from = b
	_ray.to = a
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


## How it lies there: along the ground under all of its disc, or down in it.
func _pose() -> Transform3D:
	var e := 0.6 * float(RADIUS[kind]) * size
	var on := Vector2(-sin(_place.z), -cos(_place.z))
	var right := Vector2(-on.y, on.x)
	var at := Vector2(_place.x, _place.y)
	var h := PackedFloat32Array()
	for o: Vector2 in [on, -on, right, -right, Vector2.ZERO]:
		h.append(Seabed.ground_y(at.x + o.x * e, at.y + o.y * e))
	var f := Vector3(on.x * 2.0 * e, h[0] - h[1], on.y * 2.0 * e).normalized()
	var s := Vector3(right.x * 2.0 * e, h[2] - h[3], right.y * 2.0 * e).normalized()
	var up := s.cross(f).normalized()
	s = f.cross(up)
	var down := float(DEEP[kind]) * (_sunk / _cover if _mood == REST else 0.0)
	var y := maxf(0.25 * (h[0] + h[1] + h[2] + h[3]), 0.5 * (h[4] + 0.25 * (h[0] + h[1] + h[2] + h[3])))
	return Transform3D(Basis(s, up, -f), Vector3(at.x, y, at.y) + up * (float(LIFT[kind]) - down) * size)


## Lower and lower towards it, and from behind, so that it comes in head first.
func _approach() -> Vector3:
	var to := _pose().origin - global_position
	var far := Vector2(to.x, to.z).length()
	to += Vector3(sin(_place.z), 0.0, cos(_place.z)) * minf(0.5 * far, 1.5)
	to.y += 0.12 + minf(0.20 * far, 1.0)
	return to


## How far round it may want to turn at once on its way there (radians): the nearer the more, or it
## would go round and round its place. Where it comes from by now is where its tail will lie, if
## there is room for it.
func _bend(delta: float) -> float:
	var back := Vector2(global_position.x - _place.x, global_position.z - _place.y)
	_aim_t -= delta
	if _aim_t <= 0.0 and back.length() < 3.0 and back.length() > 0.5:
		_aim_t = 0.4
		var was := _place.z
		_place.z = atan2(back.x, back.y)
		if absf(angle_difference(was, _place.z)) < 0.25 or not (_tail_free() and _even()):
			_place.z = was
	return lerpf(2.6, 1.2, smoothstep(0.6, 2.6, back.length()))


## The sand that it lies in, and how its tail lies on it.
func _lay_down() -> void:
	var p := global_position
	var g := Terrain.height_at(p.x, p.z)
	var c := Terrain.color_for(p.x, p.z, g, Terrain.normal_at(p.x, p.z).y)
	_body.set_instance_shader_parameter("dust", Vector3(c.r, c.g, c.b) * 0.43)
	var t: Vector2 = TAIL[kind]
	var end := global_transform * Vector3(0.0, 0.0, (t.x + t.y * 0.8) * size)
	_lay = clampf((Seabed.ground_y(end.x, end.z) + 0.012 - end.y) / (t.y * 0.8 * size) * 1.35, -0.3, 0.4)
	_bury = 0.0


## It glides on over its place, slower and slower, lets itself down on it like a sheet and, to rest,
## shakes the sand over its back.
func _settle(delta: float) -> bool:
	var to := _pose()
	var off := to.origin - global_position
	var flat := Vector2(off.x, off.z).length()
	if _landed:
		if _mood == FEED:
			_dig(delta)
		global_position = global_position.lerp(to.origin, 1.0 - exp(-5.0 * delta))
		global_transform.basis = global_transform.basis.orthonormalized().slerp(to.basis, 1.0 - exp(-4.0 * delta))
		vel = Vector3.ZERO
		_late = 0.0
		if _bury > 0.0:
			_pump -= delta
			if _pump <= 0.0 and _bury > 0.5:
				_pump = 0.45
				var a := _rng.randf() * TAU
				_cloud(global_transform * (Vector3(cos(a), 0.0, sin(a)) * float(RADIUS[kind]) * size * 0.8), 1.3)
		return true
	if flat > 0.4 + 0.6 * vel.length() or absf(off.y) > 1.3 or (flat > 0.35 and global_transform.basis.z.dot(to.basis.z) < 0.4):
		return false
	_late = 0.0
	# (no faster than it came)
	var on := minf(1.7 * flat, maxf(Vector2(vel.x, vel.z).length(), 0.16))
	var fall := lerpf(0.34, 0.16, smoothstep(0.1, 0.7, flat))
	vel = Vector3(off.x, 0.0, off.z) / maxf(flat, 0.001) * on
	global_position += vel * delta + Vector3.UP * clampf(off.y, -fall * delta, 0.6 * delta)
	_come_round(to.basis, 2.2, 1.6, delta)
	_bank = 0.0
	_turn = lerpf(_turn, 0.0, 1.0 - exp(-3.0 * delta))
	if flat < 0.05 and absf(off.y) < 0.025:
		_landed = true
		_lay_down()
		_bury = float(BURY[kind]) if _mood == REST else 0.0
		if _mood == FEED:
			_mood_t = _rng.randf_range(10.0, 24.0)
		_pump = 0.0
	return true


## What it does where it has smelt something: it pumps, moves on a hand's breadth, and pumps again.
func _dig(delta: float) -> void:
	_pump -= delta
	if _pump <= 0.0:
		_pump = _rng.randf_range(2.4, 4.4)
		var nose := global_transform * Vector3(_rng.randf_range(-0.4, 0.4) * float(RADIUS[kind]), 0.0, -0.9 * float(RADIUS[kind]))
		_cloud(nose, 1.6 * size)
		if _night() < 0.4:
			ReefLife.offer(nose + Vector3.UP * 0.12)
	_room_t -= delta
	if _room_t <= 0.0:
		_room_t = 0.6
		var next := _pose()
		_room = _free(next.translated(-next.basis.z * 0.25))
		var on := Vector2(_place.x - sin(_place.z) * 0.5, _place.y - cos(_place.z) * 0.5)
		_room = _room and not WorldDecor.is_blocked(on.x, on.y, float(RADIUS[kind]) * size + 0.2) and Terrain.lava_field(on.x, on.y) < 0.15 and Terrain.normal_fast(on.x, on.y).y > 0.94
	if _room:
		var step := 0.055 * smoothstep(1.8, 2.4, _pump) * delta * 2.0
		_place.x -= sin(_place.z) * step
		_place.y -= cos(_place.z) * step
	else:
		_place.z += 0.3 * delta


## Sand in the water at p, when he is near enough to see it.
func _cloud(p: Vector3, much: float) -> void:
	var pl: Player = Game.instance.player if Game.instance else null
	if pl == null or pl.global_position.distance_to(p) > 34.0:
		return
	var c: GPUParticles3D
	if _clouds.size() < 3:
		c = AssetFactory.silt_puff(2.2)
		c.top_level = true
		add_child(c)
	else:
		c = _clouds.pop_front()
	_clouds.append(c)
	var sand := (Terrain.color_for(p.x, p.z, Terrain.height_at(p.x, p.z), Terrain.normal_at(p.x, p.z).y) * 0.60).linear_to_srgb()
	((c.draw_pass_1 as QuadMesh).material as StandardMaterial3D).albedo_color = Color(sand.r, sand.g, sand.b, 0.44)
	c.amount_ratio = clampf(much / 2.6, 0.35, 1.0)
	c.global_position = p + Vector3.UP * 0.03
	c.restart()


# ----------------------------------------------------------------- for the others, and for FaunaTest

## Lying in the sand it is no concern of anybody.
func unheeded() -> bool:
	return _landed and _mood == REST


func spine() -> PackedVector3Array:
	var r: float = RADIUS[kind]
	var pts := PackedVector3Array()
	for q: Vector3 in [Vector3(0, 0, -0.85 * r), Vector3.ZERO, Vector3(0.85 * r, 0, 0), Vector3.ZERO, Vector3(-0.85 * r, 0, 0), Vector3.ZERO, Vector3(0, 0, 0.8 * r)]:
		pts.append(global_transform * (q * size))
	return pts


func doing() -> String:
	return "buried" if _landed and _sunk > 0.5 else ("threat" if _threat > 0.5 else super())
