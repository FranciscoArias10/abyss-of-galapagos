class_name RaySchool
extends FishSchool
## The rays that live in schools (WorldDecor._bays_and_banks):
## - Munk's devil rays, dozens of them one over the other, close under the surface and all one way.
##   Now and then they wheel, always clockwise, as when they court; and they leap: one after another,
##   or several at once, higher than a man out of the water, and come down flat on it with a slap.
##   Nobody gets near them: from a diver the whole school turns away, and is gone. At night they go
##   along the bottom, where the plankton is then;
## - golden cownose rays, a couple of dozen over the sand of a sheltered bay: from one place to another,
##   low over it, and where there is something to dig for they go round and round while some of
##   them are down, nose in the sand, in the cloud that they blow out of it. A leap is a rare thing.
## They never stop. Each has its place in a train that follows the way its head has gone: so they go
## round a bend, and after each other in a ring, and none of them through another.

enum {ON, ROUND, AWAY}
const STEP := 0.6             # metres between two points of the way the head has gone
const DOWN := 13.0            # seconds one of them digs, more or less
const BRIDLE := 9.0           # m/s2, as it shoots up to leap
## Of each kind: metres from one to the next (across, up, along), half as wide and half as high as
## the school is, how wide its rounds are (m), and how near it lets a quiet diver come
const SHAPE := {
	"devil_ray": [Vector3(1.34, 0.66, 1.50), 2.75, 0.95, 5.6, 5.0],
	"cownose_ray": [Vector3(1.38, 0.35, 1.55), 1.75, 0.28, 4.5, 2.3],
}

var _devils := false
var _wide := 2.0              # half as wide as the school is
var _long := 8.0              # from the first of them to the last
var _wing := 0.45             # ...and half as wide as each of them (m)
var _radius := 5.0
var _fear := 4.0
var _way := ON
var _head := Vector3.ZERO     # the front of the train, and the way it goes
var _on := Vector3.FORWARD
var _trail := PackedVector3Array()       # where it has been: the last point is the newest
var _rise := PackedFloat32Array()        # ...and how far it went up there, over a rock (m)
var _run := 0.0               # metres from that one to the head
var _stretch := 1.0           # how much farther apart they are, one behind the other, to close the ring
var _ring_there := false      # there is room for a ring where they are going
var _hub := Vector3.ZERO      # the middle of the ring...
var _clockwise := 1.0         # ...and which way round it
var _bend := 0.0              # how far they turn off the way they want to go, round what stands there
var _before := 12.0           # metres of free water before the head
var _see_t := 0.0
var _rocks: Array[Vector4] = []          # what stands near it: too high to go over...
var _sills: Array[Vector4] = []          # ...and what they can go over
var _closest := 100.0         # metres from the diver to the nearest of them
var _level := 1.0             # metres over the sand
var _was := PackedVector3Array()         # of each, where its place was a moment ago
var _lean := PackedFloat32Array()        # how far it leans into a bend
var _apart := PackedVector3Array()       # how it gives way to the others
var _open_n := PackedInt32Array()        # how often it has looked and seen no rock since the last one
var _turnover := PackedFloat32Array()    # how far one that leaps turns over (radians)
var _spell_t := 20.0          # seconds until they begin to leap, several of them...
var _salvo := 0               # ...so many


func setup(mesh: Mesh, anchor_pos: Vector3, n: int, seed_v: int, spread := Vector3(3, 1.2, 3), roam := -1.0, _any := Vector2.ZERO) -> void:
	var kind := mesh.resource_name
	var shape: Array = SHAPE[kind]
	_devils = kind == "devil_ray"
	_wide = shape[1]
	_radius = shape[3]
	_fear = shape[4]
	_form(n, shape, seed_v)
	super(mesh, anchor_pos, n, seed_v, Vector3(_wide, shape[2], _wide), roam, HABITS[kind][3] if _devils else Vector2.ZERO)
	_shoal = SHALLOWEST[kind]
	_swift = habit[0]
	lod_bias = 4.0                # (flat things are simplified too soon, and then they do not bend well)
	_wing = mesh.get_aabb().size.x * 0.47
	_level = _over
	_spell_t = _rng.randf_range(12.0, 60.0)
	_leap_t = _rng.randf_range(8.0, 30.0)
	_stay = 0.0
	_was.resize(n)
	_lean.resize(n)
	_apart.resize(n)
	_open_n.resize(n)
	_turnover.resize(n)
	_fly.resize(n)
	_jump.resize(n)
	# where it comes from: the way with the most water
	_head = anchor
	var keep := ceili(_long * 2.0 / STEP) + 4
	var most := -INF
	for k in 12:
		var back := Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU)
		var room := 0.0
		for d: float in [3.0, 7.0, 12.0]:
			room -= maxf(_ground(_head.x + back.x * d, _head.z + back.z * d), _shoal)
		if room > most:
			most = room
			_on = -back
	for k in keep:
		_trail.append(_head - _on * STEP * (keep - 1 - k))
		_rise.append(0.0)
	_aim = _on
	_goal = anchor
	_center = _along(_long * 0.5)


## Their places: over and behind each other as the stones of a wall are, and the whole of it an egg.
func _form(n: int, shape: Array, seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v + 7
	var gap: Vector3 = shape[0]
	var w: float = shape[1]
	var h: float = shape[2]
	var l := n * gap.x * gap.y * gap.z / (4.19 * w * h) if h > gap.y else n * gap.x * gap.z / (PI * w)
	var layers := roundi(h / gap.y)
	var free: Array[Vector4] = []            # the place, and how far out it is
	for j in range(-layers, layers + 1):
		for k in range(-ceili(l / gap.z) - 2, ceili(l / gap.z) + 3):
			for i in range(-3, 4):
				var q := Vector3((i + 0.5 * absi((k + j) % 2)) * gap.x, j * gap.y, (k + 0.5 * absi(j % 2)) * gap.z)
				var far := Vector3(q.x / w, q.y / (h * 1.35), q.z / l).length()
				if absf(q.x) <= w:
					free.append(Vector4(q.x, q.y, q.z, far + rng.randf() * 0.12))
	free.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.w < b.w)
	var first := INF
	for i in n:
		first = minf(first, free[i].z)
	_long = 0.0
	for i in n:
		var q := free[i]
		_slot.append(Vector3(q.x + rng.randf_range(-0.16, 0.16), q.y + rng.randf_range(-0.10, 0.10), maxf(q.z - first + rng.randf_range(-0.25, 0.25), 0.0)))
		_own.append(rng.randf() * TAU)
		_long = maxf(_long, _slot[i].z)
	_reach = Vector2(_long * 0.5, w).length()


func _enter_tree() -> void:
	super()
	raiders.append(self)          # (the small fish make way for them)


# ----------------------------------------------------------------- the way they go

## Where the head was when it was b metres farther back.
func _along(b: float) -> Vector3:
	var n := _trail.size() - 1
	if b <= _run:
		return _head.lerp(_trail[n], b / maxf(_run, 0.001))
	var u := (b - _run) / STEP
	var k := mini(int(u), n - 1)
	return _trail[n - k].lerp(_trail[n - k - 1], minf(u - k, 1.0))


## ...and how far over its usual height it was there.
func _raised(b: float) -> float:
	var u := maxf(b - _run, 0.0) / STEP
	var n := _rise.size() - 1
	var k := mini(int(u), n - 1)
	return lerpf(_rise[n - k], _rise[n - k - 1], minf(u - k, 1.0))


## The place of ray i in the train, just now.
func _place(i: int, loose: float) -> Vector3:
	var s := _slot[i]
	var own := _own[i]
	var b := s.z * _stretch
	var at := _along(b)
	var on := _along(maxf(b - 0.9, 0.0)) - _along(b + 0.9)
	on.y = 0.0
	on = on.normalized()
	at += Vector3(-on.z, 0.0, on.x) * (s.x * loose + 0.15 * sin(0.37 * _clock + own))
	at.y += s.y * loose + 0.12 * sin(0.31 * _clock + own * 1.7)
	if not _devils:
		at.y = _ground(at.x, at.z) + _level + s.y + 0.16 * sin(0.23 * _clock + own * 2.3) + _raised(b)
	return at


func _rest_of(i: int) -> Vector3:
	return WorldDecor.push_out_of_rocks(_place(i, 1.0), 0.6) - _center


## The head goes on from place to place, round in a ring for a while, or away from the diver; and
## it turns off in time before whatever stands in the way of all the width of them.
func _lead(dt: float, space: PhysicsDirectSpaceState3D) -> void:
	_clock += dt
	_stay -= dt
	var out := smoothstep(0.35, 0.9, SeaCreature._night())
	var pl: Player = Game.instance.player if Game.instance else null
	var pace: float = habit[0]
	var tight := _radius - 1.0           # the closest bend they go round
	var to := Vector3(_goal.x - _head.x, 0.0, _goal.z - _head.z)
	var ring := 1.0
	if space and pl and pl.submersion > 0.3 and _way != AWAY:
		var rushes := smoothstep(1.2, 4.0, pl.velocity.length())
		if _closest < _fear * lerpf(1.0, 1.9, rushes):
			_way = AWAY
			_stay = _rng.randf_range(6.0, 9.0)
			_over = _between(habit[3])
	match _way:
		ON:
			var far := to.length()
			if far < (_radius + 1.2 if _ring_there else 4.0) or _stay < -60.0:
				if _ring_there and _stay > -60.0 and _ring_free(_goal):
					_hub = _goal
					_way = ROUND
					_stay = _between(habit[2])
				else:
					_set_out()
			elif _ring_there:
				# past the middle of it, not over it
				to -= to.cross(Vector3.UP) / far * _radius * _clockwise
		ROUND:
			var o := _head - _hub
			o.y = 0.0
			var r := maxf(o.length(), 0.1)
			to = o.cross(Vector3.UP) / r * _clockwise - o / r * clampf((r - _radius) * 0.45, -1.0, 1.2)
			tight = 2.5
			ring = clampf(TAU * _radius / (_long + 1.5), 1.0, 1.9)
			if _stay <= 0.0 or (_devils and out > 0.5):
				_set_out()
		AWAY:
			var off := _center - pl.global_position if pl else _on
			off.y = 0.0
			to = off.normalized() + 0.5 * _on
			pace *= 2.7 if _devils else 2.3
			if _stay <= 0.0 and (off.length() > 16.0 or _stay < -8.0):
				_set_out()
	_stretch = move_toward(_stretch, ring, 0.045 * dt)
	_steer(to, pl)
	_swift = move_toward(_swift, pace, (3.2 if pace > _swift else 0.8) * dt)
	var brisk := _swift / clampf(0.6 * _before, 2.3, tight) * dt
	_on = _on.rotated(Vector3.UP, clampf(_on.signed_angle_to(to.rotated(Vector3.UP, _bend), Vector3.UP), -brisk, brisk)).normalized()
	_see_t -= dt
	var next := _head + _on * _swift * dt
	var push := Vector3.ZERO
	for o in _rocks:
		var off := Vector3(next.x - o.x, 0.0, next.z - o.y)
		var d := off.length()
		if d < o.z + _wide + 0.4 and d > 0.01:
			push += off / d * (o.z + _wide + 0.4 - d)
	next += push.limit_length((0.6 + 0.5 * _swift) * dt)
	if _by_landmark:
		next += (Seabed.out_of_landmarks(next, _wide + 0.8) - next).limit_length((0.6 + 0.5 * _swift) * dt)
	var g := _ground(next.x, next.z)
	if g > _shoal + 0.5 and g > _ground(_head.x, _head.z):
		next = _head                          # the shore: it turns on the spot rather than go on
		_goal = anchor
	next.y = _head.y + clampf(_depth_at(next, out) - _head.y, -(0.25 + 0.3 * _swift) * dt, (0.25 + 0.3 * _swift) * dt)
	next.y = maxf(next.y, g + 0.7 + (_spread.y if _devils else 0.0))
	_level = move_toward(_level, _over, 0.2 * dt)
	var up := maxf(next.y - g - _level, 0.0) if not _devils else 0.0
	# the way behind it
	var d := next.distance_to(_head)
	var s := STEP - _run
	while s <= d:
		_trail.append(_head.lerp(next, s / d))
		_trail.remove_at(0)
		_rise.append(up)
		_rise.remove_at(0)
		s += STEP
	_run = d - (s - STEP)
	_head = next
	_cvel = _on * _swift
	_aim = _on
	_center = _along(_long * _stretch * 0.5)


## How high the head goes along there: devil rays so far under the surface by day, and low over the
## bottom at night, where that is not too deep for them; the others over the rocks in their way.
func _depth_at(p: Vector3, out: float) -> float:
	var y := _height(p.x, p.z, _level)
	if not _devils:
		for o in _sills:
			var to := Vector2(o.x - p.x, o.y - p.z)
			var along := to.x * _on.x + to.y * _on.z
			if along > -o.z - 0.4 and along < o.z + 4.0 and absf(to.x * _on.z - to.y * _on.x) < o.z + 0.8 * _wide:
				y = maxf(y, o.w + 0.55)
		return y
	var g := _ground(p.x, p.z)
	return lerpf(y, minf(maxf(g + 1.2 + _spread.y, -14.0), Water.lowest_surface() - 1.2 - _spread.y), out)


## Which way round what is before them: the least bend that has room for them all.
func _steer(to: Vector3, pl: Player) -> void:
	if _see_t > 0.0:
		return
	_see_t = 0.25
	_survey()
	var far := minf(to.length() + 1.0, 12.0) if _way == ON else (5.0 if _way == ROUND else 12.0)
	to = to.normalized()
	var most := -INF
	for a: float in [0.0, 0.3, -0.3, 0.6, -0.6, 1.0, -1.0, 1.4, -1.4, 1.9, -1.9, 2.5, -2.5, 3.1]:
		var w := to.rotated(Vector3.UP, a)
		var free := _free_way(w, pl)
		var score := minf(free, far) - 1.5 * absf(a) + 0.7 * w.dot(_on)
		if score > most:
			most = score
			_bend = a
		if a == 0.0 and free >= far:
			break
	_before = _free_way(_on, pl)


## What stands about the head.
func _survey() -> void:
	_rocks.clear()
	_sills.clear()
	for o in WorldDecor.rocks_near(_head, 19.0):
		if _devils:
			if o.w > _head.y - _spread.y - 0.5:
				_rocks.append(o)
			continue
		var g := _ground(o.x, o.y)
		if o.w > minf(g + _level + 1.6, -1.6):
			_rocks.append(o)
		elif o.w > g + 0.3:
			_sills.append(o)


## Metres that all the width of them can go that way: 12 at most.
func _free_way(w: Vector3, pl: Player) -> float:
	var free := 12.0
	for o in _rocks:
		free = minf(free, _till(w, o.x, o.y, o.z + _wide + 0.6))
	if pl and _way != AWAY and absf(_head.y - pl.global_position.y) < _fear + 2.0:
		free = minf(free, _till(w, pl.global_position.x, pl.global_position.z, _fear + _wide + 0.6))
	var d := 2.0
	while d < free:
		if not _deep_there(_head + w * d):
			return d - 1.5
		d += 2.5
	return free


## ...until they come into that circle. One that they are in already is in the way only farther in.
func _till(w: Vector3, x: float, z: float, r: float) -> float:
	var to := Vector2(x - _head.x, z - _head.z)
	var along := to.x * w.x + to.y * w.z
	var half := r * r - to.length_squared() + along * along
	return maxf(along - sqrt(half), 0.0) if along > 0.0 and half > 0.0 else INF


## Water enough for them there, and no arch or tower of the seabed.
func _deep_there(q: Vector3) -> bool:
	var g := _ground(q.x, q.z)
	if g > (minf(_shoal, _head.y - 1.0) if _devils else _shoal):
		return false
	var at := Vector3(q.x, _head.y if _devils else g + _level, q.z)
	return not _by_landmark or Seabed.out_of_landmarks(at, _wide + 0.6) == at


func _set_out() -> void:
	_way = ON
	_goal = _next_place()
	_over = _between(habit[3])
	_stay = 0.0


## Another place in the bay, rather on than back: for devil rays where the water is deep, for the
## others bare sand with nothing on it; best of all where there is room to go round.
func _next_place() -> Vector3:
	var best := anchor
	var most := -INF
	var pl: Player = Game.instance.player if Game.instance else null
	_ring_there = false
	for i in 14:
		var q := anchor + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf()) * _roam
		var g := _ground(q.x, q.z)
		if g > _shoal - 0.5:
			continue
		var to := Vector3(q.x - _head.x, 0.0, q.z - _head.z)
		var half := _head + to * 0.5
		var score := _rng.randf() * 0.7 + minf(to.length() / maxf(_roam, 1.0), 1.0) + 0.5 * _on.dot(to.normalized())
		score -= 3.0 if _ground(half.x, half.z) > _shoal else 0.0
		if pl:
			score -= 1.5 * maxf(0.0, 1.0 - Vector2(q.x - pl.global_position.x, q.z - pl.global_position.z).length() / 18.0)
		var ring := false
		if not _devils:
			score -= 0.10 * maxf(0.0, -g - 8.0) + 6.0 * (1.0 - Terrain.normal_fast(q.x, q.z).y)
			ring = _ring_free(Vector3(q.x, g, q.z))
			score += 1.4 if ring else 0.0
			score -= 0.8 * Terrain.lava_field(q.x, q.z)
		if score > most:
			most = score
			best = Vector3(q.x, g, q.z)
			_ring_there = ring
	if _devils:
		_ring_there = _rng.randf() < 0.6 and SeaCreature._night() < 0.4 and _ring_free(best)
	_clockwise = 1.0 if _devils or _rng.randf() < 0.5 else -1.0
	return best


## Whether they can go round and round there, with nothing in the way of any of them.
func _ring_free(hub: Vector3) -> bool:
	for o in WorldDecor.rocks_near(hub, _radius + _wide + 7.0):
		if absf(Vector2(o.x - hub.x, o.y - hub.z).length() - _radius) < o.z + _wide * 0.9 and o.w > (_head.y - _spread.y - 0.5 if _devils else -INF):
			return false
	for k in 10:
		var q := hub + Vector3(cos(k * TAU / 10.0), 0.0, sin(k * TAU / 10.0)) * _radius
		if not _deep_there(q) or (not _devils and Terrain.lava_field(q.x, q.z) > 0.4):
			return false
	return true


# ----------------------------------------------------------------- each of them

## Every ray: along in its place, down to dig, or out of the way of whoever comes; round or over its
## neighbours when it is not where it belongs, and with both wings clear of the rocks.
func _swim(dt: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	_step += 1
	var out := smoothstep(0.35, 0.9, SeaCreature._night())
	var loose := lerpf(1.0, 1.35 if _devils else 1.12, out)
	var hurry := _way == AWAY
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var r := PackedFloat32Array()
	if space:
		_whom(dt, pl, a, b, r)
	if out < 0.4:
		_leap_now(dt, space)
	var digging := space != null and not _devils and _way == ROUND
	var hungry := dt * float(habit[5]) / (DOWN * (1.0 - float(habit[5]))) if digging else 0.0
	if not _devils and space:
		_stir(dt, pl)
	var ease := 1.0 - exp(-(2.2 if not hurry else 3.4) * dt)
	var limit := maxf(1.9 * _swift, 1.5)
	var low := Water.lowest_surface() - 0.5
	var every := clampi(roundi(0.12 / maxf(dt, 0.001)), 1, 6)
	var stir := 0.0
	var near := 100.0
	for i in count:
		if _fly[i] > 0.0:
			_aloft(i, dt)
			_was[i] = Vector3.INF
			continue
		var p := _at[i]
		var v := _go[i]
		var at := _place(i, loose)
		var flow := (at - _was[i]).limit_length(5.0 * dt) / maxf(dt, 0.001) if _was[i].is_finite() and _was[i] != Vector3.ZERO else _cvel
		_was[i] = at
		var to := at - p
		var stray := to.length()
		var want := flow + to * 0.9
		var top := limit + 0.22 * minf(stray, 7.0)
		var quick := ease
		var down := _left[i] > 0.0
		var face := v
		if down:
			var off := _spot[i] - p
			var d := off.length()
			want = off * minf(1.7, 1.1 / maxf(d, 0.01))
			top = 1.2
			_left[i] -= dt
			if d < 0.45:
				# nose down, it shakes the sand off what it has found there
				face = _pose[i] + Vector3.UP * (0.10 * sin(4.6 * _clock + _own[i]) + 0.04 * sin(11.0 * _clock + _own[i]))
				_plough(i, dt)
			if _way != ROUND or out > 0.9:
				_left[i] = 0.0
		elif hungry > 0.0 and stray < 1.2 and _rng.randf() < hungry:
			_dig(i, p, space)
		if pl:
			near = minf(near, p.distance_to(pl.global_position) - 0.4)
		for k in r.size():
			var off := p - Geometry3D.get_closest_point_to_segment(p, a[k], b[k])
			var d := off.length()
			if d < r[k]:
				var f := 1.0 - d / r[k]
				want += off / maxf(d, 0.05) * (0.4 + 5.0 * f) * f
				quick = maxf(quick, 1.0 - exp(-6.0 * minf(1.0, 3.0 * f) * dt))
				top = maxf(top, 3.4)
				if f > 0.2:
					_left[i] = 0.0
					down = false
		if not down:
			# over the others, or under them, when they come too close: in a bend, or out of its place
			if (i + _step) % every == 0 or stray > 0.75:
				_apart[i] = _from_others(i, p, 1.5 if stray > 0.75 else 1.15)
			want += _apart[i]
		v = v.lerp(want.limit_length(top), quick)
		var ahead := _face[i]
		var side := Vector3(-ahead.z, 0.0, ahead.x).normalized() * _wing
		if space and not down and (i + _step) % every == 0 and v.length() > 0.05:
			_look_ahead(i, p, v, side, space)
		var was := p
		p += v * dt
		var wall := _wall[i]
		if wall != Vector3.ZERO and not down:
			var over := wall.dot(p) - _back[i]
			if over < 0.0:
				p -= wall * maxf(over, -1.6 * dt)
				v -= wall * minf(wall.dot(v), 0.0)
		if space and (wall != Vector3.ZERO or down):
			_ray.from = was
			_ray.to = p + (p - was).normalized() * 0.05
			var h := space.intersect_ray(_ray)
			if not h.is_empty():
				p = (h["position"] as Vector3) + (h["normal"] as Vector3) * 0.06
				v = v.slide(h["normal"])
		var g := _ground(p.x, p.z)
		if p.y - g < 2.4:
			if down:
				g += 0.10
			else:
				# neither do its wings touch the slope
				g = maxf(g, maxf(_ground(p.x + side.x, p.z + side.z), _ground(p.x - side.x, p.z - side.z))) + 0.42
			if p.y < g:
				p.y = minf(g, p.y + 1.6 * dt) if g - p.y < 0.5 else g
				v.y = maxf(v.y, 0.0)
		if p.y > low:
			p.y = minf(p.y, maxf(Water.wave_height(p.x, p.z) - 0.4, was.y - 1.0 * dt))
		if space == null:
			p = WorldDecor.push_out_of_rocks(p, 0.5)
		_at[i] = p
		_go[i] = v
		stir += v.length_squared()
		_show(i, face, dt, down)
	_closest = near
	set_instance_shader_parameter("swim_amount", clampf(0.55 + 0.32 * sqrt(stir / count), 0.6, 1.35))


func _from_others(i: int, p: Vector3, wide: float) -> Vector3:
	var push := Vector3.ZERO
	for k in count:
		var off := p - _at[k]
		if absf(off.y) < 0.5 and absf(off.x) < wide and absf(off.z) < wide and k != i:
			var flat := maxf(Vector2(off.x, off.z).length(), 0.05)
			if flat < wide:
				var up := off.y > 0.0 if absf(off.y) > 0.05 else i > k
				push += Vector3(off.x / flat * 1.1, 1.3 if up else -1.3, off.z / flat * 1.1) * (1.0 - flat / wide)
	return push


## Whom they give way to: the diver and the large animals; from where to where he is, and how far.
func _whom(dt: float, pl: Player, a: PackedVector3Array, b: PackedVector3Array, r: PackedFloat32Array) -> void:
	var reach := _reach * _stretch + 3.0
	if pl and pl.global_position.distance_to(_center) < reach + 5.0:
		a.append(pl.global_position + Vector3.DOWN * 0.4)
		b.append(pl.global_position + Vector3.UP * 0.5)
		r.append(1.6 + 0.30 * minf(pl.velocity.length(), 4.0))
	_big_t -= dt
	if _big_t <= 0.0:
		_big_t = 0.5
		_big.clear()
		for c in SeaCreature.about():
			if c._mood != SeaCreature.ASHORE and c.nearest_to(_center).distance_to(_center) < reach + 6.0 and not c.unheeded():
				_big.append(c)
	for c in _big:
		var line := c._lines(c.global_position)
		a.append(line[0])
		b.append(line[1])
		r.append((float(GIVE_WAY[c.kind]) + 0.7 + 0.25 * minf(c.vel.length(), 4.0)) * c.size)


## What is before its nose, the tips of its wings and what lies between, one after another.
func _look_ahead(i: int, p: Vector3, v: Vector3, side: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	_open_n[i] += 1
	_ray.from = p + side * [0.0, 0.95, -0.48, -0.95, 0.48][_open_n[i] % 5]
	_ray.to = _ray.from + v * 0.5 + v.normalized() * 0.9
	var h := space.intersect_ray(_ray)
	if h.is_empty():
		if _open_n[i] > 5:
			_wall[i] = Vector3.ZERO
		return
	var n: Vector3 = h["normal"]
	_wall[i] = n
	_back[i] = n.dot(h["position"]) + 0.16 + absf(n.dot(side)) + 0.5 * _nose * absf(n.dot(_face[i]))
	_open_n[i] = 0


## Its head where it goes, and one wing down round a bend.
func _show(i: int, face: Vector3, dt: float, down: bool) -> void:
	var l := face.length()
	var was := _face[i]
	if l > 0.05:
		face /= l
		face.y = clampf(face.y, -0.55, 0.55)
		was = was.lerp(face, 1.0 - exp(-(3.4 if not down else 2.2) * dt))
		was = was.normalized() if was.length_squared() > 0.001 else face
	var yaw := Vector3(_face[i].x, 0.0, _face[i].z).signed_angle_to(Vector3(was.x, 0.0, was.z), Vector3.UP) / maxf(dt, 0.001)
	_lean[i] = lerpf(_lean[i], clampf(1.5 * yaw, -0.9, 0.9) if not down else 0.0, 1.0 - exp(-2.6 * dt))
	_face[i] = was
	multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(was, Vector3.UP.rotated(was, -_lean[i])), _at[i]))


# ----------------------------------------------------------------- golden rays, that dig

## Ray i goes down there, when it is sand and nobody else is at it.
func _dig(i: int, p: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	var on := Vector3(_face[i].x, 0.0, _face[i].z).normalized()
	var at := p + on.rotated(Vector3.UP, _rng.randf_range(-0.8, 0.8)) * _rng.randf_range(0.9, 2.4)
	at.y = _ground(at.x, at.z)
	var n := Terrain.normal_fast(at.x, at.z)
	if n.y < 0.94 or Terrain.lava_field(at.x, at.z) > 0.12 or WorldDecor.is_blocked(at.x, at.z, 0.8, at.y):
		return
	for k in count:
		if k != i and _left[k] > 0.0 and Vector2(_spot[k].x - at.x, _spot[k].z - at.z).length() < 1.5:
			return
	var along := on.rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5)).slide(n).normalized()
	var side := along.cross(n) * _wing
	var over := at + n * 0.20
	for way: Array in [[p, over], [over + side, over - side], [over - along * 0.6, over + along * 0.6], [over + side * 1.2 - n * 0.09, over - side * 1.2 - n * 0.09]]:
		if not _clear(way[0], way[1], space):
			return
	_pose[i] = (along * 0.965 - n * 0.262).normalized()
	_spot[i] = at + n * 0.17
	_left[i] = _rng.randf_range(0.6, 1.4) * DOWN
	_wall[i] = Vector3.ZERO


## The sand that one of them blows out, those near the diver oftener.
func _stir(dt: float, pl: Player) -> void:
	_puff_t -= dt
	if _puff_t > 0.0 or pl == null:
		return
	_puff_t = _rng.randf_range(0.10, 0.42)
	var i := _rng.randi() % count
	if _left[i] <= 0.0 or _at[i].distance_to(_spot[i]) > 0.25 or _at[i].distance_to(pl.global_position) > 26.0:
		return
	if _puffs.size() < 6:
		_puffs.append(AssetFactory.silt_puff(1.1, Color(0.86, 0.82, 0.70, 0.42)))
		add_child(_puffs.back())
	else:
		_puffs.append(_puffs.pop_front())
	_puffs.back().global_position = _at[i] + _pose[i] * (_nose * 0.95)
	_puffs.back().restart()
	ReefLife.offer(_puffs.back().global_position)


# ----------------------------------------------------------------- their leaps

## By day one leaps now and then; and the devil rays have their spells, when many of them do, one after
## another or several at once.
func _leap_now(dt: float, space: PhysicsDirectSpaceState3D) -> void:
	_leap_t -= dt
	if _devils and _salvo <= 0:
		_spell_t -= dt
		if _spell_t <= 0.0:
			_spell_t = _rng.randf_range(45.0, 110.0)
			_salvo = _rng.randi_range(6, 16)
			_leap_t = 0.0
	if _leap_t > 0.0 or _way == AWAY:
		return
	var together := _rng.randi_range(2, 4) if _salvo > 3 and _rng.randf() < 0.35 else 1
	var some := 0
	for k in 7:
		if some < together and _up_from(_rng.randi() % count, space):
			some += 1
	_salvo -= some
	if some == 0:
		_leap_t = 0.3
	elif _salvo > 0:
		_leap_t = _rng.randf_range(0.25, 1.5)
	else:
		_leap_t = _rng.randf_range(9.0, 26.0) if _devils else _rng.randf_range(40.0, 100.0)


## Ray i shoots up to leap, when there is water enough under it to get up speed, and nothing over it.
func _up_from(i: int, space: PhysicsDirectSpaceState3D) -> bool:
	var p := _at[i]
	var deep := Water.wave_height(p.x, p.z) - p.y
	if _fly[i] > 0.0 or _left[i] > 0.0 or deep < 1.7 or deep > 8.0:
		return false
	var up := minf(_rng.randf_range(4.4, 6.6), 0.92 * sqrt(2.0 * BRIDLE * deep))
	var way := Vector3(_face[i].x, 0.0, _face[i].z).normalized()
	var go := way * _rng.randf_range(0.9, 1.9) + Vector3.UP * up
	var out := p + go * (deep / up)
	var air := 2.0 * up / 9.8
	var back := out + Vector3(go.x, 0.0, go.z) * air
	if _ground(out.x, out.z) > -2.4 or _ground(back.x, back.z) > -2.4:
		return false
	for k in count:
		if k != i and _at[k].y > p.y - 0.2 and Geometry3D.get_closest_point_to_segment(_at[k], p, out).distance_to(_at[k]) < 1.05:
			return false
	if space:
		if not _clear(p, out + Vector3(go.x, 0.5 * go.y, go.z) * air * 0.5, space):
			return false
		var pl: Player = Game.instance.player if Game.instance else null
		if pl and Geometry3D.get_closest_point_to_segment(pl.global_position, p, back).distance_to(pl.global_position) < 2.6:
			return false
	elif WorldDecor.near_obstacles(out, 3.0):
		return false
	_fly[i] = 1.0
	_jump[i] = go
	# flat on its belly; now and then right over, onto its back
	_turnover[i] = _rng.randf_range(-0.12, 0.10) if _rng.randf() < 0.72 else _rng.randf_range(2.75, 3.2)
	return true


## One that leaps: up through the water, faster and faster; over it, its wings spread, as it falls over
## forward or right round; and flat onto it with a slap.
func _aloft(i: int, dt: float) -> void:
	var p := _at[i]
	var v := _go[i]
	var go := _jump[i]
	var flat := Vector3(go.x, 0.0, go.z).normalized()
	var steep := atan2(go.y, Vector2(go.x, go.z).length())
	var top := Water.wave_height(p.x, p.z)
	var over := _turnover[i]
	var far := maxf(1.0, 0.6 * _nose)
	if _fly[i] < 2.0:
		var on := go.normalized()
		var speed := minf(maxf(v.dot(on), 0.0) + BRIDLE * dt, go.length())
		v = v.lerp(on * speed, 1.0 - exp(-7.0 * dt))
		v = v.normalized() * maxf(v.length(), speed) if v.length() > 0.1 else v
		p += v * dt
		_fly[i] += 0.25 * dt
		_turn_up(i, flat, atan2(v.y, maxf(Vector2(v.x, v.z).length(), 0.01)), dt, 5.0)
		if p.y > top - 0.1:
			_jump[i] = Vector3(go.x, maxf(v.y, 0.75 * go.y), go.z)
			v = _jump[i]
			_fly[i] = 2.0
			_slap(Vector3(p.x, top, p.z), 0.55, false)
		elif _fly[i] >= 2.0:
			_fly[i] = 0.0
	elif _fly[i] < 3.0:
		v.y -= 9.8 * dt
		p += v * dt
		var k := clampf((go.y - v.y) / (2.0 * go.y), 0.0, 1.0)          # 0: just out .. 1: back again
		_turn_up(i, flat, lerpf(steep, over, smoothstep(0.18, 0.97, k)), dt, 14.0)
		if v.y < 0.0 and p.y < top + 0.05:
			_fly[i] = 3.0
			_slap(Vector3(p.x, top, p.z), 1.0, true)
			v = Vector3(v.x * 0.35, -0.9, v.z * 0.35)
	else:
		# it hangs there a moment, stunned as it seems, and is off, head down
		_fly[i] += dt / 1.5
		var k := _fly[i] - 3.0
		var end := -0.45 if over < 1.0 else TAU - 0.45
		v = v.lerp(flat * 1.1 * smoothstep(0.3, 0.9, k) + Vector3.DOWN * lerpf(0.55, 0.9, k), 1.0 - exp(-3.0 * dt))
		p += v * dt
		p.y = minf(p.y, top - 0.06)
		_turn_up(i, flat, lerpf(over, end, smoothstep(0.1, 0.95, k)), dt, 9.0)
		if _fly[i] >= 4.0:
			_fly[i] = 0.0
			_face[i] = (flat - Vector3.UP * 0.45).normalized()
			_lean[i] = 0.0
	p.y = maxf(p.y, _ground(p.x, p.z) + 0.4 * far)
	_at[i] = p
	_go[i] = v
	_wall[i] = Vector3.ZERO
	var now := multimesh.get_instance_transform(i)
	now.origin = p
	multimesh.set_instance_transform(i, now)


## Its snout raised by the angle a from the way it goes: beyond a right angle it lies on its back.
func _turn_up(i: int, flat: Vector3, a: float, dt: float, haste: float) -> void:
	var on := flat * cos(a) + Vector3.UP * sin(a)
	var up := Vector3.UP * cos(a) - flat * sin(a)
	var to := Basis(on.cross(up), up, -on)
	var now := multimesh.get_instance_transform(i).basis.orthonormalized()
	multimesh.set_instance_transform(i, Transform3D(now.slerp(to, 1.0 - exp(-haste * dt)), _at[i]))


func _slap(at: Vector3, hard: float, flat: bool) -> void:
	AssetFactory.throw_drops(self, _drops, at, hard, 2.4 if flat else 1.6, 95.0, 6, "slap" if flat else "splash")


## For the tests.
func doing(p: Vector3) -> String:
	return "%s %s" % [["on", "round", "away"][_way], super(p)]
