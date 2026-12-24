class_name Moray
extends Dweller
## A moray eel and its tunnel through the lava (Seabed.DENS). As the real ones do, it spends the
## day with its head out of a door, opening and shutting its mouth to breathe, which looks like a
## threat and is not one. It turns to look at a diver, gapes at him if he comes close, and draws
## back into the rock before he is within reach; whoever stays leaning over the hole is bitten.
## After dark it leaves by that door to hunt along the bottom, and before dawn it is back.
## Its body lies along a line (eel.gdshader): the way its head has gone.

const KINDS := {
	# size, how much of it is out by day (m), its pace by night (m/s), breaths a minute, how wide
	# it opens its mouth for them, half its girth (m)
	"moray_green": [Vector2(0.80, 1.08), 0.50, 0.34, 21.0, 0.26, 0.060],
	"moray_dovii": [Vector2(0.80, 1.08), 0.50, 0.36, 22.0, 0.24, 0.044],
	"moray_zebra": [Vector2(0.80, 1.05), 0.36, 0.26, 18.0, 0.12, 0.036],
	"moray_jewel": [Vector2(0.88, 1.12), 0.31, 0.26, 26.0, 0.30, 0.030],
}
const GAP := 0.03            # metres between the points of its way
const KNOTS := 24            # points of its body, snout to tail (eel.gdshader)
const ROOM := 0.075          # metres of water it wants round itself out in the open
const RANGE := 7.0           # how far from its hole it hunts
const CLEAR := 0.52          # metres it keeps between its way and the diver's body
const DAYLIGHT := 0.10       # metres into the rock at which most of the light is left behind
enum {PEER, HIDE, STRIKE, HUNT, RETURN}
const MOODS := ["peer", "hide", "strike", "hunt", "return"]

var line := PackedVector3Array()             # its body now, snout to tail

var _cfg: Array
var _long := 1.2             # its length (m)
var _hole := PackedVector3Array()            # the way through the rock, from the inner door to the one it looks out of
var _hole_len := 0.0
var _doors: Array[Dictionary] = []           # of each good door: "at": the point, "way": the way out of it, "path": the hole up to it
var _door := 0
var _reach := 0.3            # how much of it there is room for before this door
var _out := 0.0              # how much of it is out
var _look := Vector3.FORWARD # which way the head points
var _tip := Vector3.ZERO     # its snout and the bends of its neck, in the door
var _mid_a := Vector3.ZERO
var _mid_b := Vector3.ZERO
var _jaw := 0.2
var _threat := 0.0           # seconds the diver has been over the hole
var _near := 99.0            # how far he is from it
var _path := PackedVector3Array()            # by night: where its head has gone and will go
var _loose := PackedFloat32Array()           # how much of its swing it has there: none in the rock
var _s := 0.0                # how far along _path its head is (m)
var _turns: Array[Vector3] = []              # the places it has gone by since it left, to find its way back
var _pause := 0.0
var _pace := 0.0
var _hurry := 0.0
var _phase := 0.0
var _stuck := 0
var _back := 0.0             # metres it still has to draw back, tail first
var _backs := 0              # how often it has had to since it last got on
var _homing := false         # the end of _path lies in its hole
var _left := 0.0             # where along _path it came out of the rock, and where it goes into it again
var _entered := INF
var _diver := PackedVector3Array([Vector3.UP * 1000.0, Vector3.UP * 1001.0])    # his body, feet and head
var _company: Array[Dweller] = []            # who else lives about there and may lie in its way
var _company_t := 0.0
var _about: Array[Array] = []                # the bodies of those now, and how far it keeps from each
var _skin: ShaderMaterial
var _ups := PackedVector3Array()
var _light := PackedFloat32Array()
var _ball := PhysicsShapeQueryParameters3D.new()
var _slim := PhysicsShapeQueryParameters3D.new()
var _ups_set := false


## hole: the points of the way through the rock from the outside of one door to that of the
## other, in the world; doors: where it enters the rock and leaves it; open: which are free.
func setup(species: String, hole: PackedVector3Array, doors: Vector2i, open: Array[bool], seed_v: int) -> void:
	_cfg = KINDS[species]
	seen = 20.0 if species == "moray_jewel" else 28.0
	_setup(species, species, seed_v, _cfg[0])
	_long = mesh.get_aabb().size.z * size
	var inside := hole.slice(doors.x, doors.y + 1)
	var back := inside.duplicate()
	back.reverse()
	if open[0]:
		_doors.append({"at": hole[doors.x], "way": (hole[doors.x - 4] - hole[doors.x]).normalized(), "path": back})
	if open[1]:
		_doors.append({"at": hole[doors.y], "way": (hole[doors.y + 4] - hole[doors.y]).normalized(), "path": inside})
	_door = _rng.randi() % _doors.size()
	var ball := SphereShape3D.new()
	ball.radius = float(_cfg[5]) * size + ROOM
	_ball.shape = ball
	_ball.collision_mask = _ray.collision_mask
	var slim := SphereShape3D.new()
	slim.radius = float(_cfg[5]) * size
	_slim.shape = slim
	_slim.collision_mask = _ray.collision_mask
	_skin = mesh.surface_get_material(0).duplicate() as ShaderMaterial
	_skin.set_shader_parameter("lying", 1.0)
	_skin.set_shader_parameter("grown", size)
	set_surface_override_material(0, _skin)
	custom_aabb = AABB(Vector3.ONE * -_long, Vector3.ONE * _long * 2.0)
	line.resize(KNOTS)
	_ups.resize(KNOTS)
	_light.resize(KNOTS)
	_face(_door)


## It looks out of this door from now on.
func _face(door: int) -> void:
	_door = door
	home = _doors[door]["at"]
	_look = _doors[door]["way"]
	_hole = _doors[door]["path"]
	_hole_len = 0.0
	for i in _hole.size() - 1:
		_hole_len += _hole[i].distance_to(_hole[i + 1])


# ----------------------------------------------------------------- for the tests (FaunaTest)

func spine() -> PackedVector3Array:
	return line


func girth() -> float:
	return float(_cfg[5]) * size


func doing() -> String:
	return MOODS[_mood]


func front() -> Vector3:
	return _doors[_door]["way"]


func _here() -> Vector3:
	return line[0] if _mood >= HUNT else home


# ----------------------------------------------------------------- frame by frame

func _wake(space: PhysicsDirectSpaceState3D) -> bool:
	# room before the door for its neck, straight on and to both sides
	var way: Vector3 = _doors[_door]["way"]
	_reach = float(_cfg[1]) * size
	for a: float in [0.0, -0.6, 0.6]:
		var to := way.rotated(Vector3.UP, a)
		var h := _hit(home + way * 0.04, home + to * (_reach + 0.16), space)
		if not h.is_empty():
			_reach = clampf((h["position"] as Vector3).distance_to(home) - 0.16, 0.08, _reach)
	_go(PEER, 0.0)
	_out = _reach * 0.7
	_look = way
	_hurry = 0.0
	_pause = _rng.randf_range(0.0, 14.0)
	_lie_in_door()
	_show()
	reset_physics_interpolation()
	return true


func _live(delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	var night := SeaCreature._night()
	var body := SeaCreature.diver_line(pl)
	_diver = body
	if _mood >= HUNT:
		_hunt(delta, pl, body, space, night)
	else:
		_peer(delta, pl, body, night)
		if night > 0.6 + 0.25 * _own and _mood == PEER:
			_pause -= delta
			if _pause <= 0.0 and Geometry3D.get_closest_point_to_segment(home, body[0], body[1]).distance_to(home) > 2.6:
				_leave()
	_breathe(delta)
	_show()


## By day: a head in a doorway.
func _peer(delta: float, pl: Player, body: PackedVector3Array, _night_: float) -> void:
	var way: Vector3 = _doors[_door]["way"]
	var eye := pl.camera.global_position
	var near := Geometry3D.get_closest_point_to_segment(home, body[0], body[1]).distance_to(home)
	near = minf(near, eye.distance_to(home))
	_near = near
	var want := _reach * (0.82 + 0.18 * sin(_clock * 0.21 + _own * 30.0))
	var quick := 0.10
	var look := way
	match _mood:
		PEER:
			if near < 5.0:
				# it looks at him, and the closer he comes the less there is of it
				look = eye - line[0]
				want = minf(want, _reach * clampf((near + 0.25) / 1.5, 0.55, 1.0))
				quick = 0.22
				# it lets him come quite near if he comes slowly
				if near < 0.55 + 0.45 * minf(pl.velocity.length(), 2.0):
					_go(HIDE, _rng.randf_range(6.0, 13.0))
			else:
				# at rest it watches whatever goes by
				look = way.rotated(Vector3.UP, 0.42 * sin(_clock * 0.17 + _own * 20.0) + 0.14 * sin(_clock * 0.53)) + Vector3.UP * (0.16 * sin(_clock * 0.23 + _own * 11.0))
		HIDE:
			want = -(0.22 + 0.10 * _own)
			quick = 0.85
			if near < 1.5:
				_mood_t = maxf(_mood_t, 4.0)
			_threat = _threat + delta if near < 0.62 else maxf(_threat - delta, 0.0)
			if _threat > 1.6:
				_threat = -7.0
				_go(STRIKE, 0.42)
			elif _mood_t <= 0.0:
				_go(PEER, 0.0)
				_out = maxf(_out, -0.20)
		STRIKE:
			# out like a spring, and back
			look = eye - home
			want = minf(_reach, 0.20) if _mood_t > 0.24 else -0.25
			quick = 2.6
			if _mood_t <= 0.0:
				if near < 0.75:
					pl.take_damage(7.0, "Te mordió una morena")
				_go(HIDE, _rng.randf_range(7.0, 14.0))
	var gap := want - _out
	_out += clampf(gap * (3.0 if _mood != STRIKE else 14.0), -quick * (3.0 if gap < 0.0 and near < 1.2 else 1.0), quick) * delta
	# its neck bends so far and no farther
	look = look.normalized() if look.length() > 0.01 else way
	var off := look - way * look.dot(way)
	var turn := minf(acos(clampf(look.dot(way), -1.0, 1.0)), 0.85) * clampf(_out / 0.22, 0.0, 1.0)
	if off.length() > 0.01:
		look = way * cos(turn) + off.normalized() * sin(turn)
	_look = _look.slerp(look, 1.0 - exp(-(2.2 if _mood == PEER else 7.0) * delta)).normalized()
	_lie_in_door()


## Its body: out of the door in a bend toward where it looks, the rest along the hole.
func _lie_in_door() -> void:
	var pts := PackedVector3Array()
	var from := 0.0
	if _out > 0.01:
		_bend()
		for i in 13:
			pts.append(_neck(1.0 - i / 12.0))
	else:
		from = -_out
	var n := _hole.size()
	var i := n - 1 if _out > 0.01 else maxi(n - 1 - int(from / Seabed.DEN_STEP), 0)
	if from > 0.0 and i > 0:
		pts.append(_hole[i].lerp(_hole[i - 1], fposmod(from, Seabed.DEN_STEP) / Seabed.DEN_STEP))
	for k in range(i - 1, -1, -1):
		pts.append(_hole[k])
	_lay(pts)


## The knots of the body at even distances along these points; past their end it goes straight on.
func _lay(pts: PackedVector3Array) -> void:
	var step := _long / (KNOTS - 1)
	for i in KNOTS:
		_light[i] = _day_in(i * step - _out)
	var k := 0
	var at := 0.0
	var last := pts.size() - 1
	for i in last:
		var l := pts[i].distance_to(pts[i + 1])
		while k < KNOTS and k * step <= at + l:
			line[k] = pts[i].lerp(pts[i + 1], (k * step - at) / maxf(l, 0.0001))
			k += 1
		at += l
	while k < KNOTS:
		line[k] = pts[last] + (pts[last] - pts[last - 1]).normalized() * (k * step - at)
		k += 1


# ----------------------------------------------------------------- the night

## Out it goes: its way begins in the hole.
func _leave() -> void:
	_path.clear()
	_loose.clear()
	_turns.clear()
	var at := 0.0
	var pts := _hole.duplicate()
	if _out > 0.02:
		for i in range(7, -1, -1):
			pts.append(_neck(1.0 - i / 8.0))
	_left = _hole_len
	_entered = INF
	# the same points, one every GAP
	for i in pts.size() - 1:
		var l := pts[i].distance_to(pts[i + 1])
		while _path.size() * GAP <= at + l:
			_path.append(pts[i].lerp(pts[i + 1], (_path.size() * GAP - at) / maxf(l, 0.0001)))
			_loose.append(0.0)
		at += l
	_s = (_path.size() - 1) * GAP
	_turns.append(home + (_doors[_door]["way"] as Vector3) * 0.45)
	_homing = false
	_stuck = 0
	_back = 0.0
	_backs = 0
	_go(HUNT, _rng.randf_range(80.0, 200.0))


## Its neck: it lies on the sill of the door, swings to one side and rises, and the head at the
## end of it is level again and points where it looks.
func _bend() -> void:
	var way: Vector3 = _doors[_door]["way"]
	var side := way.cross(Vector3.UP).normalized()
	var swing := sin(_clock * 0.43 + _own * 9.0) * 0.6 + sin(_clock * 0.19 + _own * 40.0) * 0.5
	_tip = home + (way * 0.70 + _look * 0.24 + Vector3.UP * (0.17 + 0.05 * sin(_clock * 0.31 + _own * 5.0)) + side * 0.10 * swing) * _out
	_mid_a = home + (way * 0.46 - Vector3.UP * 0.09 - side * 0.16 * swing) * _out
	_mid_b = _tip - _look * minf(_out * 0.48, 0.24 * size) - Vector3.UP * 0.04 * _out


func _neck(t: float) -> Vector3:
	return home.bezier_interpolate(_mid_a, _mid_b, _tip, t)


func _hunt(delta: float, pl: Player, body: PackedVector3Array, space: PhysicsDirectSpaceState3D, night: float) -> void:
	var end := (_path.size() - 1) * GAP
	var near := 9.0
	for k in range(0, KNOTS, 3):
		near = minf(near, Geometry3D.get_closest_point_to_segment(line[k], body[0], body[1]).distance_to(line[k]))
	_hurry = move_toward(_hurry, 1.0 if near < 1.3 else 0.0, delta * (4.0 if near < 1.3 else 0.5))
	if _mood == HUNT and (night < 0.45 or _mood_t <= 0.0):
		_go(RETURN, 0.0)
	_look_round(delta)
	if near < 3.0 or not _about.is_empty():
		_give_way()
		end = (_path.size() - 1) * GAP
	# the way on is laid while there is still some left
	if end - _s < 0.35 and not _homing and _back <= 0.0:
		if _go_on(pl, space):
			_stuck = 0
			_backs = 0
		else:
			_stuck += 1
			if _stuck > 10 and _pace < 0.05:
				# no room to turn here: any eel swims backwards as well
				_stuck = 0
				_backs += 1
				_back = minf(0.25 + 0.15 * _backs, _s - _long - 0.05)
				if _backs > 3:
					_backs = 0
					_go(RETURN, 0.0)
		end = (_path.size() - 1) * GAP
	_pause -= delta
	var pace: float = float(_cfg[2]) * (1.0 + 2.2 * _hurry)
	if _pause > 0.0 and _hurry < 0.2 and not _homing:
		pace *= 0.10
	elif _pause < -5.0 and _rng.randf() < 0.25 * delta:
		_pause = _rng.randf_range(1.0, 3.5)          # it has smelt something under a stone
	pace = minf(pace, maxf(end - _s, 0.0) * 2.5)
	if _back > 0.0:
		pace = -0.24
	_pace = move_toward(_pace, pace, delta * 0.8)
	var was := _s
	_s = clampf(_s + _pace * delta, minf(_long, _s), end)
	_phase += delta * (9.0 * _pace + (2.2 if _pace >= 0.0 else -2.2))
	if _back > 0.0:
		_back -= maxf(was - _s, 0.05 * delta)
		if _back <= 0.0:
			var n := int(_s / GAP) + 2
			_path.resize(n)
			_loose.resize(n)
			end = (n - 1) * GAP
	if _homing and end - _s < 0.02:
		# home: its head is in the doorway at the other end of its hole
		_face(1 - _door if _doors.size() > 1 else _door)
		_out = 0.0
		_look = _doors[_door]["way"]
		_go(PEER, 0.0)
		_pause = _rng.randf_range(20.0, 60.0) if night > 0.5 else 0.0
		_lie_in_door()
		return
	# what lies behind its tail is forgotten
	var spare := int((_s - _long) / GAP) - 60
	if spare > 60:
		_path = _path.slice(spare)
		_loose = _loose.slice(spare)
		_s -= spare * GAP
		_left -= spare * GAP
		_entered -= spare * GAP
	_lie_on_way(space)


func _look_round(delta: float) -> void:
	_company_t -= delta
	if _company_t <= 0.0:
		_company_t = 0.4
		_company.clear()
		for w: Dweller in get_tree().get_nodes_in_group("dwellers"):
			if w != self and w.visible and w.global_position.distance_to(line[0]) < _long + 3.0:
				_company.append(w)
	_about.clear()
	for w in _company:
		if is_instance_valid(w) and w.visible:
			var keep := float(w.call("girth")) + girth() + 0.06
			_about.append([w.call("spine"), keep])
			if w is Moray and w._mood >= HUNT:
				_about.append([(w as Moray).ahead(), keep])


## Where it is about to go: some points of the way it has laid before it.
func ahead() -> PackedVector3Array:
	var at := PackedVector3Array([line[0]])
	for i in range(int(_s / GAP) + 4, _path.size() + 3, 4):
		at.append(_path[mini(i, _path.size() - 1)])
		if at.size() == 12:
			break
	return at


## Its way does not lead through the diver, nor through another animal: what was laid of it past
## where they are now is forgotten, and from there it finds another.
func _give_way() -> void:
	var head := int(_s / GAP)
	for i in range(head + 2, mini(_path.size(), int(_entered / GAP)) if _homing else _path.size(), 2):
		if _room_at(_path[i]) < -0.04:
			var n := maxi(i - 5, head + 3)
			if n < _path.size():
				_path.resize(n)
				_loose.resize(n)
				_homing = false
				_entered = INF
			return


## How much more water than it wants there is between it at p and whoever is nearest (m).
func _room_at(p: Vector3) -> float:
	var room := Geometry3D.get_closest_point_to_segment(p, _diver[0], _diver[1]).distance_to(p) - CLEAR
	for other in _about:
		var body: PackedVector3Array = other[0]
		var step := 3 if body.size() > 12 else 1
		for k in range(0, body.size() - 1, step):
			room = minf(room, Geometry3D.get_closest_point_to_segment(p, body[k], body[mini(k + step, body.size() - 1)]).distance_to(p) - float(other[1]))
	return room


## How much of the daylight gets that far into the rock (m; below 0: it is out of it).
func _day_in(deep: float) -> float:
	return clampf(exp(-(deep + 0.02) / DAYLIGHT), 0.03, 1.0)


## Its body: along the way of its head, swung from side to side.
func _lie_on_way(space: PhysicsDirectSpaceState3D) -> void:
	var step := _long / (KNOTS - 1)
	var effort := clampf(absf(_pace) / 0.34, 0.12, 1.7)
	var last := _path.size() - 1
	for k in KNOTS:
		var at := (_s - k * step) / GAP
		var i := clampi(int(floorf(at)), 0, last - 1)
		var f := clampf(at - i, 0.0, 1.0)
		var p := _path[i].lerp(_path[i + 1], f)
		if at < 0.0:
			p = _path[0] + (_path[0] - _path[1]).normalized() * -at * GAP
		var loose := lerpf(_loose[i], _loose[i + 1], f)
		_light[k] = 1.0
		if loose < 0.05:
			_light[k] = _day_in(minf(absf(at * GAP - _left), absf(_entered - at * GAP)) if at * GAP < _left or at * GAP > _entered else 0.0)
		if loose > 0.0:
			var q := k / float(KNOTS - 1)
			var way := _path[mini(i + 2, last)] - _path[maxi(i - 2, 0)]
			var side := way.cross(Vector3.UP).normalized()
			p += side * sin(_phase - q * 9.5) * loose * effort * _long * (0.008 + 0.034 * q)
			# round the diver, not through him, as far as the rock leaves it room
			var c := Geometry3D.get_closest_point_to_segment(p, _diver[0], _diver[1])
			var off := p - c
			var d := off.length()
			if d < 0.44:
				var by := (0.44 - d) * loose
				off /= maxf(d, 0.01)
				var h := _hit(p, p + off * (by + girth()), space)
				if not h.is_empty():
					by = clampf((h["position"] as Vector3).distance_to(p) - girth(), 0.0, by)
				p += off * by
		line[k] = p


## Lays the next stretch of its way: from the end of it, on to a place over the rock or the sand
## not far off, with room for its body. False when it finds none just now.
func _go_on(pl: Player, space: PhysicsDirectSpaceState3D) -> bool:
	var n := _path.size()
	var a := _path[n - 1]
	var way := (a - _path[n - 5]).normalized()
	var door: Vector3 = _doors[_door]["at"]
	var goal := Vector3.INF
	if _mood == RETURN:
		# back along the places it came by
		while _turns.size() > 1 and _turns[-1].distance_to(a) < 0.75:
			_turns.pop_back()
		goal = _turns[-1]
		if _turns.size() == 1 and goal.distance_to(a) < 1.5 and _enter(a, way, space):
			return true
	elif a.distance_to(door) > RANGE:
		goal = door
	var flat := Vector3(way.x, 0.0, way.z).normalized()
	if goal != Vector3.INF:
		var to := goal - a
		to.y = 0.0
		if to.length() > 0.05:
			flat = to.normalized()
	else:
		flat = flat.rotated(Vector3.UP, _rng.randfn(0.0, 0.45))
	var eye := pl.global_position
	# (with something in the way for a while it turns right round)
	for t in (9 if _stuck > 4 else 5):
		var turn: float = [0.0, 0.5, -0.5, 1.15, -1.15, 1.8, -1.8, 2.5, -2.5][t] * (1.0 if _rng.randf() < 0.5 else -1.0)
		var to := flat.rotated(Vector3.UP, turn)
		var hop := _rng.randf_range(0.55, 0.95)
		if goal != Vector3.INF:
			hop = minf(hop, maxf(Vector2(goal.x - a.x, goal.z - a.z).length(), 0.3))
		var b := a + to * hop
		var h := _hit(b + Vector3.UP * 0.8, b + Vector3.DOWN * 2.2, space)
		if h.is_empty():
			continue
		b.y = (h["position"] as Vector3).y + _rng.randf_range(0.03, 0.14) + float(_cfg[5]) * size + ROOM
		if b.y > Water.lowest_surface() - 1.0 or b.distance_to(eye) < minf(1.4, a.distance_to(eye) + 0.05) or (b.y > a.y + 0.75):
			continue
		if _stretch(a, a + way * hop * 0.42, b, b, 1.0, space):
			if _mood == HUNT:
				_remember(b, space)
			return true
	return false


## The way in: straight for the door it left by, and on through the rock to the other one.
func _enter(a: Vector3, way: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	var door: Vector3 = _doors[_door]["at"]
	var out: Vector3 = _doors[_door]["way"]
	var b := door + out * 0.10
	var l := a.distance_to(b)
	if not _stretch(a, a + way * l * 0.35, b + out * l * 0.45, b, 0.0, space, 0.10):
		return false
	var hole := _hole.duplicate()
	hole.reverse()
	if _doors.size() < 2:
		hole.reverse()
		return false
	var at := 0.0
	var pts := PackedVector3Array([b])
	pts.append_array(hole)
	var k := 1
	_entered = (_path.size() - 1) * GAP + out.length() * 0.10
	for i in pts.size() - 1:
		var d := pts[i].distance_to(pts[i + 1])
		while k * GAP <= at + d:
			_path.append(pts[i].lerp(pts[i + 1], (k * GAP - at) / maxf(d, 0.0001)))
			_loose.append(0.0)
			k += 1
		at += d
	_homing = true
	return true


## Adds a bend of the way, if its body has room all along it (but for its last metres, `door`).
func _stretch(a: Vector3, c1: Vector3, c2: Vector3, b: Vector3, loose: float, space: PhysicsDirectSpaceState3D, door := 0.0) -> bool:
	var was := a
	var l := 0.0
	var far := _room_at(a)
	for i in 4:
		var p := a.bezier_interpolate(c1, c2, b, (i + 1) / 4.0)
		var d := minf(_room_at(p), _room_at((was + p) * 0.5))
		if d < 0.0 and d < far + 0.02:
			return false
		far = d
		var to := p
		if door > 0.0 and i == 3:
			to = p + (was - p).limit_length(door)
		if not _free(was, to, space):
			return false
		l += was.distance_to(p)
		was = p
	var n := maxi(int(l / GAP), 4)
	var last := a
	var from := _loose[-1]
	for i in range(1, n * 4):
		var p := a.bezier_interpolate(c1, c2, b, i / (n * 4.0))
		if p.distance_to(last) >= GAP:
			p = last + (p - last).normalized() * GAP
			_path.append(p)
			_loose.append(lerpf(from, loose, minf(i / (n * 2.0), 1.0)))
			last = p
	return true


## Whether there is room for it from a to b. (A ball does not feel the rock it touches where it
## sets out, as before the door: so there go a thinner one and a ray as well.)
func _free(a: Vector3, b: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	if not _hit(a, b, space).is_empty():
		return false
	for q: PhysicsShapeQueryParameters3D in [_slim, _ball]:
		q.transform = Transform3D(Basis.IDENTITY, a)
		q.motion = b - a
		if space.cast_motion(q)[0] < 0.999:
			return false
	return true


## Keeps the places it has gone by, without the rounds: when it comes near one it has been to
## and the way there is free, what lies between is forgotten.
func _remember(b: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	for i in _turns.size() - 2:
		if _turns[i].distance_to(b) < 1.1:
			if _free(b, _turns[i], space):
				_turns.resize(i + 1)
				break
	_turns.append(b)


# ----------------------------------------------------------------- mouth and skin

## How one lies on its card (SpeciesData.preview): in bends, its head up and its mouth half open.
static func still(mesh: Mesh) -> Dictionary:
	var skin := mesh.surface_get_material(0).duplicate() as ShaderMaterial
	var long := mesh.get_aabb().size.z
	var at := PackedVector3Array()
	var ups := PackedVector3Array()
	var p := Vector3.ZERO
	var box := AABB()
	for k in KNOTS:
		var s := float(k) / (KNOTS - 1)
		at.append(p)
		ups.append(Vector3.UP)
		box = box.expand(p)
		var turn := 1.30 * sin(TAU * 1.12 * s + 0.5) * smoothstep(0.0, 0.2, s)
		p += (Vector3(sin(turn), -0.45 * (1.0 - smoothstep(0.05, 0.24, s)), cos(turn))).normalized() * long / (KNOTS - 1)
	skin.set_shader_parameter("lying", 1.0)
	skin.set_shader_parameter("spine_at", at)
	skin.set_shader_parameter("spine_up", ups)
	return {"show": {"jaw_open": 0.35}, "skin": skin, "box": box.grow(0.05)}


func _breathe(delta: float) -> void:
	var f := float(_cfg[3]) / 60.0
	var wide: float = _cfg[4]
	var breath := 0.5 - 0.5 * cos(_clock * TAU * f + 0.6 * sin(_clock * TAU * f))
	var want := 0.03 + wide * breath * (1.0 + 0.25 * sin(_clock * 0.31))
	match _mood:
		PEER:
			# too close: look at these
			want = lerpf(want, 0.50 + 0.22 * breath, smoothstep(1.25, 0.75, _near))
		STRIKE:
			want = 0.95 if _mood_t > 0.27 else 0.0
	_jaw = lerpf(_jaw, want, 1.0 - exp(-(26.0 if _mood == STRIKE else 6.0) * delta))
	set_instance_shader_parameter("jaw_open", _jaw)


func _show() -> void:
	var o := line[0]
	vel = (o - global_position) / maxf(get_process_delta_time(), 0.001)
	global_transform = Transform3D(Basis.IDENTITY, o)
	var at := PackedVector3Array()
	at.resize(KNOTS)
	for k in KNOTS:
		at[k] = line[k] - o
		var back := line[mini(k + 1, KNOTS - 1)] - line[maxi(k - 1, 0)]
		var up := Vector3.UP - back * (back.y / maxf(back.length_squared(), 0.00001))
		if up.length() < 0.25 and k > 0:
			up = up + _ups[k - 1] * 0.3              # straight up or down: as the part before it
		up = up.normalized()
		_ups[k] = up if not _ups_set else _ups[k].lerp(up, 0.35).normalized()
	_ups_set = true
	# and how much of the day gets to each part: the length of its `up` (eel.gdshader)
	var ups := _ups.duplicate()
	for k in KNOTS:
		ups[k] *= _light[k]
	_skin.set_shader_parameter("spine_at", at)
	_skin.set_shader_parameter("spine_up", ups)
