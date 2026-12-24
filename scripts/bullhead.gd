class_name Bullhead
extends SeaCreature
## The Galápagos bullhead shark, small and spotted, a lover of the cold water of the west. By day it
## lies on a ledge of the rocks, always one of the same few, and does not stir however long one looks
## at it; only when it is touched, or as good as, does it get up, and swims off slowly to a quieter
## one. At night it goes about low over the bottom, never far from home, stops with its nose down to
## crack an urchin or a crab, and pushes itself along with its broad pectorals. At dawn it is back.

const PLACES := 4             # it knows no more ledges than so many
const APART := 2.5            # metres from one to the next
const NOSE := -0.30           # the part of its belly that it lies on: from z to z (m at size 1)...
const REAR := 0.24
const BELLY := 0.058          # ...and how far under its middle that is

var _beds: Array[Array] = []          # [how it lies there, the water before it, how good it is]
var _bed := -1                        # the one where it is, or where it is going
var _in := false                      # it is on the last bit of the way there
var _lies := false
var _glide := 0.0
var _way_out := Vector3.INF           # the open water that it makes for as it leaves one
var _look_t := 0.0                    # seconds until it looks for ledges again
var _rocks: Array[Vector4] = []       # those where it does,
var _tries := 0                       # and how many spots of them it still looks at, one every frame
var _press := 0.0
var _left := -1                       # the one where it was disturbed, and for how long it keeps away
var _left_t := 0.0
var _settled := false


func _ready() -> void:
	super()
	_mood_t = 0.5 + 2.0 * _own


func _awake() -> bool:
	return _night() > 0.40 + 0.25 * _own


## The rock behind its ledge does not keep it from there.
func _sight() -> float:
	return maxf(global_position.distance_to(_beds[_bed][1]) + 0.1, 0.4) if _mood == REST and _bed >= 0 else INF


func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	return _arc(_wish(delta, pl, far), 1.7)


func _wish(delta: float, pl: Player, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	var p := global_position
	var on := _hug((target - p).normalized() * speed)
	_look_t -= delta
	_left_t -= delta
	if far or pl == null:
		if _mood == FEED:
			_mood = ROAM
		return on
	if _tries > 0:
		_scout()
	var gap := _gap(pl)
	match _mood:
		REST:
			if _lies:
				_press = _press + delta if gap < 0.24 or (gap < 1.0 and pl.velocity.length() > 3.0) else maxf(_press - 0.3 * delta, 0.0)
				if _press > 0.5:
					_left = _bed
					_left_t = 150.0
					_press = 0.0
					_get_up(ROAM, _rng.randf_range(5.0, 9.0))
					_away_from(pl)
				elif _awake() and _mood_t <= 0.0:
					_get_up(ROAM, _rng.randf_range(4.0, 12.0))
			elif gap < 0.5:
				_get_up(ROAM, 5.0)
				_away_from(pl)
			return on
		FEED:
			if _mood_t <= 0.0 or gap < 0.4:
				_get_up(ROAM, _rng.randf_range(6.0, 16.0))
			return on
	if _mood_t > 0.0:
		return on * (1.25 if _left_t > 142.0 else 1.0)
	_mood_t = 2.0
	if _awake():
		if _find_place(p, 5.0, FEED):
			_mood_t = 40.0
	else:
		_to_bed(pl)
	return on


func _get_up(mood: int, t: float) -> void:
	if _in and _bed >= 0:
		_way_out = _beds[_bed][1]
		var pl: Player = Game.instance.player
		if Geometry3D.get_closest_point_to_segment(pl.global_position, global_position, _way_out).distance_to(pl.global_position) < 0.75:
			_way_out = Vector3.INF          # (he is in the way there)
	_in = false
	_lies = false
	_bed = -1
	_go(mood, t)
	_retarget = 0.0


func _away_from(pl: Player) -> void:
	for i in 6:
		_pick_target()
		if (target - global_position).dot(global_position - pl.global_position) > 0.0:
			break
	_retarget = 12.0


## Metres of water between him and its flank.
func _gap(pl: Player) -> float:
	var line := diver_line(pl)
	var b := global_transform
	var q := Geometry3D.get_closest_points_between_segments(line[0], line[1], b * Vector3(0.0, 0.0, float(TRUNK[kind][0]) * size), b * Vector3(0.0, 0.0, float(TRUNK[kind][1]) * size))
	return q[0].distance_to(q[1]) - float(TRUNK[kind][2]) * size - 0.24


# ----------------------------------------------------------------- its ledges

## To the best of its ledges, that he is not at.
func _to_bed(pl: Player) -> void:
	if _look_t <= 0.0 and _beds.size() < 2 and WorldDecor.is_built(Vector2(home.x, home.z), 14.0):
		_look_t = 20.0
		_rocks = WorldDecor.rocks_near(home, 15.0)
		_rocks.assign(_rocks.filter(func(o: Vector4) -> bool: return o.z > 0.5 and o.w < -2.2))
		_tries = 260 if not _rocks.is_empty() else 0
	if _tries > 0:
		_mood_t = 0.1
		return
	var pick := -1
	var most := -INF
	for i in _beds.size():
		var at := (_beds[i][0] as Transform3D).origin
		if (i == _left and _left_t > 0.0) or at.distance_to(pl.global_position) < 2.5 or about().any(func(c: SeaCreature) -> bool: return c != self and c.global_position.distance_to(at) < 0.9):
			continue
		var score := float(_beds[i][2]) - 0.02 * at.distance_to(global_position)
		if score > most:
			most = score
			pick = i
	if pick < 0:
		return
	_bed = pick
	_in = false
	_lies = false
	_glide = 0.0
	_late = 0.0
	var to: Transform3D = _beds[pick][0]
	_place = Vector3(to.origin.x, to.origin.z, 0.0)
	_go(REST, _rng.randf_range(200.0, 500.0))
	if not _settled and _unseen(pl, global_position) and _unseen(pl, to.origin):
		global_transform = to
		vel = Vector3.ZERO
		_in = true
		_lies = true
	_settled = true


func _drop(p: Vector3, far: float) -> Dictionary:
	_ray.from = p
	_ray.to = p + Vector3.DOWN * far
	return get_world_3d().direct_space_state.intersect_ray(_ray)


## Looks the rocks about its home over for ledges as long as itself, a spot at a time: rather some
## way up, with rock behind it or over it.
func _scout() -> void:
	_tries -= 1
	if _beds.size() >= PLACES:
		_tries = 0
		return
	var o: Vector4 = _rocks[_rng.randi() % _rocks.size()]
	var q := Vector2(o.x, o.y) + Vector2.from_angle(_rng.randf() * TAU) * o.z * sqrt(_rng.randf_range(0.02, 1.35))
	var g := Seabed.ground_y(q.x, q.y)
	var from := Vector3(q.x, _rng.randf_range(g + 0.5, maxf(o.w, g + 0.5) + 0.4), q.y)
	if Seabed.solid(from):
		return
	var h := _drop(from, 4.0)
	if h.is_empty() or (h["normal"] as Vector3).y < 0.80 or (h["position"] as Vector3).y > -2.6 or Caves.rim_distance(q.x, q.y) < 1.0:
		return
	_ledge(h["position"], _rng.randf() * TAU, Vector2(q.x - o.x, q.y - o.y).normalized(), g)


## Keeps the ledge at p, if it can lie there with its head that way.
func _ledge(p: Vector3, yaw: float, out: Vector2, g: float) -> void:
	if _beds.any(func(b: Array) -> bool: return (b[0] as Transform3D).origin.distance_to(p) < APART):
		return
	var on := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var side := on.cross(Vector3.UP)
	var y := PackedFloat32Array()
	for o: Vector3 in [on * -NOSE, -on * REAR, side * 0.07, -side * 0.07, Vector3.ZERO]:
		var h := _drop(p + o * size + Vector3.UP * 0.30, 0.60)
		if h.is_empty() or (h["collider"] as CollisionObject3D).collision_layer & WorldDecor.LIVING:
			return
		y.append((h["position"] as Vector3).y)
	var tilt := (y[0] - y[1]) / ((REAR - NOSE) * size)
	var roll := (y[2] - y[3]) / (0.14 * size)
	var mid := lerpf(y[1], y[0], REAR / (REAR - NOSE))         # the line from its chest to its rear, at its middle
	if absf(tilt) > 0.36 or absf(roll) > 0.34 or absf(y[4] - mid) > 0.035:
		return
	var f := (on + Vector3.UP * tilt).normalized()
	var s := (side + Vector3.UP * roll).normalized()
	var up := s.cross(f).normalized()
	s = f.cross(up)
	var lies := Transform3D(Basis(s, up, -f), Vector3(p.x, maxf(mid, y[4]), p.z) + up * BELLY * size)
	if not _free(lies.translated(Vector3.DOWN * 0.10)):
		return
	var door := _door(lies.origin, out)
	if door == Vector3.INF:
		return
	var good := _rng.randf() * 0.5 + 1.3 * smoothstep(0.3, 0.9, p.y - g)
	for k in 6:
		_ray.from = lies.origin + Vector3.UP * 0.12
		_ray.to = _ray.from + (Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 5.0) * 0.8 if k < 5 else Vector3.UP * 1.4)
		good += 0.3 if not get_world_3d().direct_space_state.intersect_ray(_ray).is_empty() else 0.0
	_beds.append([lies, door, good])


## The nearest open water from where nothing is in its way to that ledge. (A ball is put here and
## there along the way: to cast it takes the engine a hundred times as long, beside these rocks.)
func _door(p: Vector3, out: Vector2) -> Vector3:
	var space := get_world_3d().direct_space_state
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	(ball.shape as SphereShape3D).radius = 0.13 * size
	ball.collision_mask = 1 | WorldDecor.LIVING
	for d: float in [0.8, 1.3, 1.9, 2.6, 3.4]:
		for a: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
			var w := out.rotated(a)
			for up: float in [0.40, 0.75]:
				var q := p + Vector3(w.x * d, up, w.y * d)
				if q.y > -2.0 or q.y < Seabed.ground_y(q.x, q.z) + 0.35 or WorldDecor.is_blocked(q.x, q.z, float(ROOM[kind]) + 0.12, q.y) or Seabed.solid(q):
					continue
				_ray.from = q
				_ray.to = p + Vector3.UP * 0.12
				if not space.intersect_ray(_ray).is_empty():
					continue
				var n := ceili(_ray.from.distance_to(_ray.to) / 0.14)
				var free := true
				for i in n + 1:
					ball.transform.origin = _ray.from.lerp(_ray.to, float(i) / n)
					if not space.intersect_shape(ball, 1).is_empty():
						free = false
						break
				if free:
					return q
	return Vector3.INF


func _pose() -> Transform3D:
	if _mood == REST and _bed >= 0:
		return _beds[_bed][0]
	# its nose down on the sand, shifting it a little from side to side
	var yaw := _place.z + 0.16 * sin(_clock * 0.7 + _own * 9.0)
	var up := Terrain.normal_fast(_place.x, _place.y)
	return Transform3D(Seabed.basis_up(up, yaw, 1.0) * Basis(Vector3.RIGHT, -0.10), Vector3(_place.x, Seabed.ground_y(_place.x, _place.y), _place.y) + up * 0.092 * size)


## From its ledge straight out into the open; and then as always.
func _swim(desired: Vector3, delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	if _way_out == Vector3.INF:
		super(desired, delta, pl, space)
		return
	var to := _way_out - global_position
	_glide = move_toward(_glide, 0.42, 0.35 * delta)
	global_position += to.limit_length(_glide * delta)
	vel = to.normalized() * _glide
	_low = 0.2
	if to.length() < 0.12 or _mood != ROAM:
		_way_out = Vector3.INF


func _approach() -> Vector3:
	return (_beds[_bed][1] as Vector3) - global_position if _mood == REST and _bed >= 0 else super()


## From the water before its ledge straight onto it.
func _settle(delta: float) -> bool:
	if _mood != REST:
		var here := global_position.distance_to(_pose().origin) < 0.12
		if here and not _in:
			_in = true
			_mood_t = _rng.randf_range(6.0, 14.0)
		return super(delta)
	if _bed < 0:
		return false
	if not _in:
		if global_position.distance_to(_beds[_bed][1]) > 0.55:
			return false
		_in = true
		_way_out = Vector3.INF
		_glide = minf(vel.length(), 0.3)
	var to := _pose()
	var off := to.origin - global_position
	var d := off.length()
	_late = 0.0
	_low = 0.2
	_bank = 0.0
	_glide = move_toward(_glide, clampf(0.7 * d, 0.02, 0.32) if d > 0.004 else 0.0, 0.4 * delta)
	global_position += off.limit_length(_glide * delta)
	_lies = d < 0.02
	var b := to.basis
	if d > 0.45:
		b = Basis.looking_at(Vector3(off.x, clampf(off.y, -0.25, 0.25) * d, off.z).normalized(), Vector3.UP)
	_come_round(b, 2.0 if d > 0.45 else 1.5, 1.8, delta)
	vel = -global_transform.basis.z * _glide
	return true


## It does not spin round.
func _turn_to(delta: float) -> void:
	var was := global_transform.basis.orthonormalized()
	super(delta)
	var to := global_transform.basis.orthonormalized()
	global_transform.basis = was
	_come_round(to, 100.0, 2.0, delta)


func _animate(delta: float, spd: float) -> void:
	var on := _glide if _mood == REST and _in else spd
	super(delta, maxf(on, 0.02) if _mood == REST and not _lies else on)
	# in open water its pectorals are held out; on the bottom they carry it along
	_body.set_instance_shader_parameter("stride", 0.0 if _lies else (4.5 if _mood == FEED and spd < 0.01 else 0.45))


func doing() -> String:
	return "lies" if _lies else super()
