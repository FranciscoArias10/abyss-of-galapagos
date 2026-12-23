class_name Octopus
extends Dweller
## A Galápagos octopus (Octopus oculifer) and its hole in the lava (Seabed.DENS, lava_den_2),
## with the shells of what it has eaten before the door. It watches from there with its eyes over
## the sill, and sinks into the rock when the diver comes too close; if he waits, an arm comes out
## to see what he is. At dusk and at dawn, and some of them by day, it goes out to hunt: a stretch
## over the rocks with its arms feeling ahead, a stop to put the tips of them into every hole, its
## web spread like a tent over a stone. Seen from close it stops dead and takes the colour and the
## roughness of what it lies on; if that does not help it goes white, leaves a cloud of ink behind
## and is off, its mantle ahead and its arms trailing.
## Its body and its arms are an OctopusBody.

const GAP := 0.04            # metres between the points of its way
const RANGE := 5.5           # metres from its hole it hunts
const CLIMB := 0.17          # how much the ground may rise, and fall, from one point to the next
const DROP := 0.32
const PACE := 0.10           # m/s, hunting
const REACHES := 3           # arms that let go at the same time
## Its skins: the net, the patches in it, how far the net grows over them, how rough it is
const SKINS := {
	"mottle": [Color(0.26, 0.11, 0.08), Color(0.84, 0.76, 0.61), 0.24, 0.35],
	"den": [Color(0.23, 0.12, 0.09), Color(0.78, 0.69, 0.54), 0.27, 0.45],
	"dark": [Color(0.13, 0.05, 0.045), Color(0.42, 0.26, 0.21), 0.66, 0.55],
	"wine": [Color(0.29, 0.05, 0.045), Color(0.82, 0.60, 0.50), 0.46, 0.15],
	"fright": [Color(0.66, 0.63, 0.60), Color(0.90, 0.89, 0.86), 0.10, 0.0],
	"lava": [Color(0.15, 0.11, 0.09), Color(0.47, 0.42, 0.33), 0.34, 1.0],
	"turf": [Color(0.21, 0.17, 0.10), Color(0.54, 0.50, 0.33), 0.34, 1.0],
	"lilac": [Color(0.36, 0.26, 0.30), Color(0.72, 0.62, 0.65), 0.32, 0.85],
	"sand": [Color(0.42, 0.37, 0.30), Color(0.68, 0.63, 0.53), 0.26, 0.30],
}
enum {WATCH, HIDE, LEAVE, HUNT, PROBE, COVER, FREEZE, JET, HOME, ENTER}
const MOODS := ["watch", "hide", "leave", "hunt", "probe", "cover", "freeze", "jet", "home", "enter"]

var body: OctopusBody

var _skin: ShaderMaterial
var _cups: MeshInstance3D
var _hole := PackedVector3Array()            # the middle of its tunnel, from outside to the end of it
var _out := Vector3.BACK                     # the way out
var _hall := PackedVector3Array()            # the floor of its hole, from the end of it to the open
var _hall_ups := PackedVector3Array()
var _sit := 0.0                              # along it: where it watches from...
var _deep := 0.0                             # ...and where it hides
var _way := PackedVector3Array()             # the ground along its way, and which way that looks
var _ups := PackedVector3Array()
var _s := 0.0
var _pace := 0.0
var _at := Vector3.ZERO                      # on the ground, under its mouth
var _up := Vector3.UP
var _yaw := 0.0                              # where its front is
var _on := Vector3.FORWARD                   # the way it goes now
var _speed := 0.0
var _turns: Array[Vector3] = []              # the places it has gone by, to find its way back
var _next := 0.0                             # metres to its next stop
var _stuck := 0
var _aim := 0.0                              # where it feels about (radians, from its front to the right)
var _near := 99.0
var _calm := 0.0                             # seconds the diver has kept still near it
var _bold := 0.0
var _lift := 0.02                            # its mouth over the ground (m)
var _lean := 0.3                             # how far its head leans to the front
var _hang := Vector2(-1.0, 0.1)              # its mantle: to the front, up
var _pose := Quaternion.IDENTITY
var _breaths := 0.35                         # a second
var _breath := 0.0
var _tones: Array = ["den", 0.6]
var _now: Array = []
var _cloud := 0.0
var _way_of := PackedFloat32Array()          # how its arms lie when it is at rest
var _reaching := PackedFloat32Array()        # seconds each arm still reaches out; 0: it holds on
var _long := PackedFloat32Array()            # and how many in all
var _path := PackedVector3Array()            # through the water
var _gone := 0.0
var _path_len := 0.0
var _push := 0.0                             # seconds since it last blew
var _land := Vector3.ZERO
var _land_up := Vector3.UP
var _lazy := 0.0
var _ball := PhysicsShapeQueryParameters3D.new()


## hole: the points of its tunnel from the outside in, in the world; door: which of them is the door.
func setup(hole: PackedVector3Array, door: int, seed_v: int) -> void:
	seen = 24.0
	_setup("octopus", "octopus", seed_v, Vector2(0.92, 1.16))
	_hole = hole
	home = hole[door]
	_out = (hole[maxi(door - 5, 0)] - home).normalized()
	_skin = mesh.surface_get_material(0).duplicate() as ShaderMaterial
	_skin.set_shader_parameter("grown", size)
	set_surface_override_material(0, _skin)
	custom_aabb = AABB(Vector3.ONE * -1.5, Vector3.ONE * 3.0)
	_cups = MeshInstance3D.new()
	_cups.mesh = Fauna.bare("octopus_cups")
	_cups.material_override = _skin
	_cups.custom_aabb = custom_aabb
	_cups.visibility_range_end = 6.0
	_cups.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cups)
	body = OctopusBody.new(size, _ray)
	var ball := SphereShape3D.new()
	ball.radius = 0.052 * size
	_ball.shape = ball
	_ball.collision_mask = _ray.collision_mask | SeaCreature.FLESH
	_way_of.resize(8)
	_reaching.resize(8)
	_long.resize(8)


# ----------------------------------------------------------------- for the tests (FaunaTest)

func spine() -> PackedVector3Array:
	return body.at.slice(OctopusBody.TRUNK + 1, OctopusBody.TRUNK + OctopusBody.BODY - 1)


func girth() -> float:
	return 0.024 * size


func doing() -> String:
	return MOODS[_mood]


func front() -> Vector3:
	return _out


func _here() -> Vector3:
	return _at if not _way.is_empty() else home


# ----------------------------------------------------------------- its way over the ground

## The floor of its hole, from the end of it out over the sill to the bottom before the door.
func _chart(space: PhysicsDirectSpaceState3D) -> void:
	var pts := PackedVector3Array()
	var nor := PackedVector3Array()
	for i in range(_hole.size() - 1, -1, -1):
		var h := _hit(_hole[i], _hole[i] + Vector3.DOWN * 0.8, space)
		if h.is_empty():
			if pts.size() > 12:
				break
			continue
		if pts.is_empty() or (h["position"] as Vector3).distance_to(pts[-1]) > 0.02:
			pts.append(h["position"])
			nor.append(h["normal"])
		if i < 8 and pts.size() > 12:
			break
	if pts.size() < 8:
		return
	var even := _smooth(pts, nor)
	_hall = even[0]
	_hall_ups = even[1]
	# it watches from just inside the door
	var best := INF
	for i in _hall.size():
		var d := Vector2(_hall[i].x - home.x, _hall[i].z - home.z).length()
		if d < best:
			best = d
			_sit = i * GAP
	_sit = maxf(_sit - 0.05, 0.10)
	_deep = minf(0.13 * size, _sit)


## The same way in even steps, rounded where the ground bends.
func _smooth(pts: PackedVector3Array, nor: PackedVector3Array) -> Array[PackedVector3Array]:
	var way := PackedVector3Array()
	var ups := PackedVector3Array()
	var at := 0.0
	for i in pts.size() - 1:
		var l := pts[i].distance_to(pts[i + 1])
		while way.size() * GAP <= at + l:
			var f := (way.size() * GAP - at) / maxf(l, 0.0001)
			way.append(pts[i].lerp(pts[i + 1], f))
			ups.append(nor[i].lerp(nor[i + 1], f))
		at += l
	var out := PackedVector3Array()
	var tops := PackedVector3Array()
	for i in way.size():
		var mid := Vector3.ZERO
		var up := Vector3.ZERO
		var c := 0
		for k in range(maxi(i - 3, 0), mini(i + 4, way.size())):
			mid += way[k]
			up += ups[k]
			c += 1
		up = up.normalized() if up.length_squared() > 0.01 else Vector3.UP
		var off := maxf((mid / c - way[i]).dot(up), 0.0) * 1.3
		for k in range(maxi(i - 2, 0), mini(i + 3, way.size())):
			off = maxf(off, (way[k] - way[i]).dot(up) - 0.012)
		tops.append(up)
		out.append(way[i] + up * off)
	return [out, tops]


## Adds the way over the ground from the end of it to where `to` is, seen from above; false, and
## nothing added, when it cannot go there.
func _lay(to: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	var a := _way[-1]
	var flat := Vector3(to.x - a.x, 0.0, to.z - a.z)
	var n := roundi(flat.length() / GAP)
	if n < 1:
		return false
	flat = flat.normalized() * GAP
	var pts := PackedVector3Array([a])
	var nor := PackedVector3Array([_ups[-1]])
	for i in n:
		var p := pts[-1] + flat
		var h := _hit(p + Vector3.UP * CLIMB, p + Vector3.DOWN * DROP, space)
		if h.is_empty() or (h["normal"] as Vector3).y < 0.05 or (h["position"] as Vector3).y > -0.7:
			return false
		pts.append(h["position"])
		nor.append(h["normal"])
	var even := _smooth(pts, nor)
	var way := even[0]
	if way.size() < 2:
		return false
	# and there has to be water enough for its head
	for i in range(1, way.size() - 1):
		_ball.transform = Transform3D(Basis.IDENTITY, way[i] + even[1][i] * 0.075 * size)
		_ball.motion = way[i + 1] + even[1][i + 1] * 0.075 * size - _ball.transform.origin
		if space.cast_motion(_ball)[0] < 0.999:
			return false
	_way.append_array(way.slice(1))
	_ups.append_array(even[1].slice(1))
	return true


## The next stretch: toward goal, or wherever it likes.
func _go_on(space: PhysicsDirectSpaceState3D, goal: Vector3) -> bool:
	var a := _way[-1]
	var way := _on
	var hop := _rng.randf_range(0.25, 0.70)
	if goal != Vector3.INF:
		var to := Vector3(goal.x - a.x, 0.0, goal.z - a.z)
		if to.length() > 0.02:
			way = to.normalized()
		hop = minf(hop, to.length())
	else:
		way = way.rotated(Vector3.UP, _rng.randfn(0.0, 0.55))
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.7, -1.7, 2.6]:
		if _lay(a + way.rotated(Vector3.UP, turn * side) * (hop if absf(turn) < 0.6 else minf(hop, 0.35)), space):
			_remember(_way[-1])
			return true
	return false


func _remember(b: Vector3) -> void:
	if _mood == HOME:
		return
	for i in _turns.size() - 1:
		if _turns[i].distance_to(b) < 0.40:
			_turns.resize(i + 1)
			break
	_turns.append(b)


func _begin(way: PackedVector3Array, ups: PackedVector3Array, s: float) -> void:
	_way = way.duplicate()
	_ups = ups.duplicate()
	_s = s
	_pace = 0.0


func _end() -> float:
	return (_way.size() - 1) * GAP


func _point(s: float, of: PackedVector3Array) -> Vector3:
	var at := clampf(s / GAP, 0.0, of.size() - 1.0)
	var i := mini(int(at), of.size() - 2)
	return of[0] if of.size() < 2 else of[i].lerp(of[i + 1], at - i)


## Goes on along its way, to the point at s metres of it; true when it is there.
func _go_along(delta: float, speed: float, s: float) -> bool:
	var left := s - _s
	_pace = move_toward(_pace, signf(left) * minf(speed, absf(left) * 3.0 + 0.01), delta * maxf(speed * 3.0, 0.2))
	_s = move_toward(_s, s, absf(_pace) * delta) if signf(_pace) == signf(left) else _s + _pace * delta
	var was := _at
	_at = _point(_s, _way)
	_up = _up.lerp(_point(_s, _ups), 1.0 - exp(-(2.5 + 18.0 * absf(_pace)) * delta)).normalized()
	vel = (_at - was) / maxf(delta, 0.001)
	var on := (_point(_s + 0.10, _way) - _point(_s - 0.04, _way)) * signf(_pace)
	on.y = 0.0
	if on.length() > 0.02:
		_on = _on.slerp(on.normalized(), 1.0 - exp(-6.0 * delta)).normalized() if _on.dot(on) > -0.9 * on.length() else on.normalized()
	return absf(s - _s) < 0.012


func _ahead(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _turn(delta: float, yaw: float, quick: float) -> float:
	var off := wrapf(yaw - _yaw, -PI, PI)
	_yaw = wrapf(_yaw + clampf(off * 3.0, -quick, quick) * delta, -PI, PI)
	return absf(off)


# ----------------------------------------------------------------- frame by frame

func _wake(space: PhysicsDirectSpaceState3D) -> bool:
	if _hall.is_empty():
		_chart(space)
		if _hall.is_empty():
			seen = 0.0           # no room for it here
			return false
	_begin(_hall, _hall_ups, _sit)
	_turns = [_hall[-1]]
	_yaw = Walker.yaw_of(_out)
	_on = Vector3(_out.x, 0.0, _out.z).normalized()
	_go(WATCH, _rng.randf_range(5.0, 40.0))
	_wear("den", 0.6)
	if _time_out() and _rng.randf() < 0.75:
		_go(HUNT, _rng.randf_range(60.0, 200.0))
		_s = _end()
		for i in _rng.randi_range(2, 7):
			_go_on(space, Vector3.INF)
		_s = _end()
		_next = _rng.randf_range(0.2, 1.0)
		_yaw = _rng.randf() * TAU
		_wear("mottle", 1.0)
	_at = _point(_s, _way)
	_up = _point(_s, _ups)
	_calm = 0.0
	_bold = 0.0
	_now = []
	_rest_arms()
	_stand(1.0)
	_colour(1.0)
	_arms(0.0)
	body.lay(space)
	_reaching.fill(0.0)
	_show()
	reset_physics_interpolation()
	return true


## Whether it is out hunting at this time of the day: at dusk and dawn all of them, some by day.
func _time_out() -> bool:
	var h := SeaCreature._hour()
	var own := _own * 0.8 - 0.4
	if h > 17.3 + own and h < 21.5 + own or h > 4.4 + own and h < 6.8 + own:
		return true
	var from := 7.5 + _own * 8.0
	return _own < 0.65 and h > from and h < from + 3.6


func _live(delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	# at rest it needs less care
	_lazy += delta
	if _mood <= HIDE and _near > 5.0 and _lazy < 0.045:
		return
	delta = minf(_lazy, 0.10)
	_lazy = 0.0
	var eye := pl.camera.global_position
	var line := SeaCreature.diver_line(pl)
	var me := body.at[OctopusBody.TRUNK + 2]
	_near = minf(eye.distance_to(me), Geometry3D.get_closest_point_to_segment(me, line[0], line[1]).distance_to(me))
	var quick := pl.velocity.length()
	_calm = _calm + delta if quick < 0.40 and _near < 4.5 else maxf(_calm - delta * 4.0, 0.0)
	match _mood:
		WATCH, HIDE:
			_stay(delta, eye, quick)
		LEAVE:
			if _near < 1.2 or _near < 2.0 and quick > 1.0:
				_go(HIDE, _rng.randf_range(5.0, 9.0))
				_wear("dark", 3.0)
			elif _go_along(delta, PACE * 0.8, _end()):
				_go(HUNT, _rng.randf_range(80.0, 220.0))
				_next = _rng.randf_range(0.4, 1.0)
				_wear("mottle", 0.7)
			_turn(delta, Walker.yaw_of(_on) + 0.3 * sin(_clock * 0.5), 0.9)
		HUNT, HOME:
			_roam(delta, space)
			_beware(eye, quick, space)
		PROBE, COVER:
			_go_along(delta, 0.0, _s)
			if _mood_t <= 0.0:
				_go(HUNT, _next)
				_next = _rng.randf_range(0.3, 1.3)
				_wear("mottle", 0.8)
			_beware(eye, quick, space)
		FREEZE:
			_go_along(delta, 0.0, _s)
			if _near < 0.85 or _near < 1.8 and quick > 1.6:
				_startle(eye, space)
			elif _mood_t <= 0.0 and (_near > 3.0 or _calm > 5.0):
				_go(HUNT if _time_out() and _rng.randf() < 0.7 else HOME, _rng.randf_range(40.0, 120.0))
				_wear("mottle", 0.5)
		ENTER:
			# mantle first
			var off := _turn(delta, Walker.yaw_of(_out), 1.5)
			if _go_along(delta, PACE * 1.2, _sit if off < 0.7 else _s) and off < 0.2:
				_go(WATCH, _rng.randf_range(25.0, 70.0))
				_wear("den", 0.4)
				_rest_arms()
		JET:
			_swim(delta, space)
	if _mood != JET:
		_stand(delta)
	_arms(delta)
	body.live(delta, space)
	_colour(delta)
	_show()


## At the door of its hole, or deep in it.
func _stay(delta: float, eye: Vector3, quick: float) -> void:
	var out := Walker.yaw_of(_out)
	var want := out + 0.35 * sin(_clock * 0.11 + _own * 20.0)
	if _near < 6.0:
		# it looks at him with one eye: that side of its head turns to him
		var to := Walker.yaw_of(eye - _at)
		var a := wrapf(to + 0.95 - out, -PI, PI)
		var b := wrapf(to - 0.95 - out, -PI, PI)
		want = out + clampf(a if absf(a) < absf(b) else b, -0.85, 0.85)
	_turn(delta, want, 0.7)
	if _mood == HIDE:
		_go_along(delta, 0.32, _deep)
		if _near < 1.6:
			_mood_t = maxf(_mood_t, 3.0)
		elif _mood_t <= 0.0:
			_go(WATCH, _rng.randf_range(20.0, 50.0))
			_wear("den", 0.5)
			_rest_arms()
		return
	_go_along(delta, 0.045, _sit + 0.015 * sin(_clock * 0.3 + _own * 40.0))
	_bold = move_toward(_bold, 1.0 if _calm > 7.0 + 6.0 * _own and _near < 3.0 else 0.0, delta * (0.35 if _calm > 1.0 else 2.5))
	if _near < 1.05 + 0.35 * _own - 0.35 * _bold or _near < 2.0 and quick > 1.3:
		_go(HIDE, _rng.randf_range(5.0, 11.0))
		_wear("dark", 4.0)
		_bold = 0.0
		_breaths = 0.8
	elif _mood_t <= 0.0 and _time_out() and _near > 1.7:
		_turns = [_hall[-1]]
		_go(LEAVE, 0.0)
	elif _rng.randf() < delta * 0.10:
		_rest_arm(_rng.randi() % 8)          # one arm finds itself another place


## Over the bottom: a stretch, and a stop to feel about.
func _roam(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	if _mood == HUNT and (_mood_t <= 0.0 or not _time_out() and _mood_t < 30.0):
		_go(HOME, 0.0)
		_wear("wine", 0.4)
	var goal := Vector3.INF
	if _mood == HOME:
		while _turns.size() > 1 and _turns[-1].distance_to(_way[-1]) < 0.30:
			_turns.pop_back()
		goal = _turns[-1]
		if _turns.size() == 1 and goal.distance_to(_at) < 0.16:
			_begin(_hall, _hall_ups, _end_of_hall())
			_go(ENTER, 0.0)
			return
	elif _way[-1].distance_to(home) > RANGE:
		goal = home
	if _end() - _s < 0.10 and (goal == Vector3.INF or goal.distance_to(_way[-1]) > 0.05):
		if _go_on(space, goal):
			_stuck = 0
		else:
			_stuck += 1
			if _stuck > 12:
				_stuck = 0
				if not _swim_to(_hall[-1] if _mood == HOME else home + _random_flat() * _rng.randf_range(1.0, 3.0), space):
					if _turns.size() > 1:
						_turns.pop_back()
				return
	# it goes in surges, as its arms take hold and pull
	var surge := 0.72 + 0.45 * sin(_clock * 3.1 + _own * 9.0)
	var was := _s
	_go_along(delta, PACE * (1.7 if _mood == HOME else 1.0) * surge, _end())
	_next -= _s - was
	_turn(delta, Walker.yaw_of(_on) + 0.55 * sin(_clock * 0.17 + _own * 12.0), 1.0)
	if _mood == HUNT and _next <= 0.0:
		_next = _mood_t
		if _rng.randf() < 0.36:
			_go(COVER, _rng.randf_range(5.0, 8.0))
			_wear("fright" if _rng.randf() < 0.4 else "wine", 2.2)
		else:
			_go(PROBE, _rng.randf_range(5.0, 11.0))
			_aim = _rng.randf_range(-0.9, 0.9)
	var spare := int(_s / GAP) - 30
	if spare > 30:
		_way = _way.slice(spare)
		_ups = _ups.slice(spare)
		_s -= spare * GAP


func _random_flat() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU)


func _end_of_hall() -> float:
	return (_hall.size() - 1) * GAP


## Out in the open: what it does about the diver.
func _beware(eye: Vector3, quick: float, space: PhysicsDirectSpaceState3D) -> void:
	if _near < 0.85 or _near < 1.8 and quick > 1.6:
		_startle(eye, space)
	elif _near < 2.7 and _calm < 1.0 and _mood != HOME or _near < 1.3 and _calm < 6.0:
		_go(FREEZE, _rng.randf_range(5.0, 9.0))
		_wear(_ground_skin(space), 1.6)
		_rest_arms()


## What it lies on: the skin that looks most like it.
func _ground_skin(space: PhysicsDirectSpaceState3D) -> String:
	var h := _hit(_at + _up * 0.05, _at - _up * 0.10, space)
	if h.is_empty() or (h["collider"] as Node).get_parent() is Terrain:
		return "sand"
	return ["lava", "turf", "turf", "lilac"][absi(hash(Vector3i(_at * 0.7))) % 4]


# ----------------------------------------------------------------- off through the water

func _startle(eye: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	_wear("fright", 9.0)
	_breaths = 1.1
	var away := _at - eye
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else _random_flat()
	# home, if that is not past the diver
	var to := _hall[-1] - _at
	if to.length() > 0.8 and to.length() < 5.0 and to.normalized().dot(away) > 0.1 and _swim_to(_hall[-1], space):
		life.ink(_at + _up * 0.10)
		return
	var best := -INF
	var where := Vector3.INF
	for i in 8:
		var p := _at + away.rotated(Vector3.UP, _rng.randfn(0.0, 0.6)) * _rng.randf_range(1.6, 3.6)
		var good := p.distance_to(eye) - 0.5 * maxf(p.distance_to(home) - RANGE, 0.0)
		if good > best and _swim_to(p, space):
			best = good
			where = p
	if where != Vector3.INF:
		life.ink(_at + _up * 0.10)
	elif _mood != HOME:
		# nowhere to go: flat on the rock, and dark
		_go(FREEZE, 6.0)
		_wear("dark", 5.0)


## Sets out through the water to the ground at p: false when the way is not free.
func _swim_to(p: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	var h := _hit(Vector3(p.x, minf(_at.y + 1.7, -0.6), p.z), Vector3(p.x, _at.y - 3.0, p.z), space)
	if h.is_empty() or (h["normal"] as Vector3).y < 0.4:
		return false
	var b: Vector3 = (h["position"] as Vector3) + (h["normal"] as Vector3) * 0.035 * size
	var a := _at + _up * 0.10
	var far := Vector2(b.x - a.x, b.z - a.z).length()
	if far < 0.5 or b.y > -0.8:
		return false
	var top := minf(maxf(a.y, b.y) + 0.22 + 0.15 * far, -0.55)
	var c := Vector3(lerpf(a.x, b.x, 0.22), top, lerpf(a.z, b.z, 0.22))
	var d := Vector3(lerpf(a.x, b.x, 0.80), top, lerpf(a.z, b.z, 0.80))
	var path := PackedVector3Array()
	var n := 14
	for i in n + 1:
		path.append(a.bezier_interpolate(c, d, b, i / float(n)))
	for i in n - 1:
		_ball.transform = Transform3D(Basis.IDENTITY, path[i] + Vector3.UP * (0.05 if i == 0 else 0.0))
		_ball.motion = path[i + 1] - _ball.transform.origin
		if space.cast_motion(_ball)[0] < 0.999:
			return false
	_path = path
	_path_len = 0.0
	for i in n:
		_path_len += path[i].distance_to(path[i + 1])
	_gone = 0.0
	_push = 0.0
	_speed = 0.3
	_land = h["position"]
	_land_up = h["normal"]
	_go(JET, 0.0)
	return true


## At s metres of its path through the water.
func _in_water(s: float) -> Vector3:
	for i in _path.size() - 1:
		var l := _path[i].distance_to(_path[i + 1])
		if s <= l:
			return _path[i].lerp(_path[i + 1], s / maxf(l, 0.0001))
		s -= l
	return _path[-1]


## It blows itself along, mantle first, and comes down with its arms spread.
func _swim(delta: float, _space: PhysicsDirectSpaceState3D) -> void:
	var left := _path_len - _gone
	_push += delta
	if _push > 0.62 and left > 0.7:
		_push = 0.0
	var drive := 2.6 * exp(-_push * 9.0) if left > 0.5 else 0.0
	_speed = move_toward(_speed, 0.0, delta * (0.5 + 1.1 * _speed)) + drive * 8.0 * delta
	_speed = clampf(_speed, 0.30, 1.9 if left > 0.6 else maxf(1.9 * left / 0.6, 0.30))
	_gone += _speed * delta
	var p := _in_water(_gone)
	vel = (p - _at) / maxf(delta, 0.001)
	_at = p
	var on := (_in_water(_gone + 0.12) - _in_water(_gone - 0.05)).normalized()
	# mantle first with its back up; near the ground the arms come round under it
	var down := smoothstep(0.55, 0.10, left)
	var axis := on.slerp((_land_up * 0.9 - on * 0.35).normalized(), down) if on.dot(_land_up) > -0.98 else _land_up
	axis = axis.normalized()
	var back := Vector3.UP if absf(axis.y) < 0.85 else -Vector3(on.x, 0.0, on.z).normalized()
	back = (back - axis * back.dot(axis)).normalized()
	var want := Basis(back.cross(axis), axis, -back).orthonormalized().get_rotation_quaternion()
	_pose = _pose.slerp(want, 1.0 - exp(-9.0 * delta))
	var b := Basis(_pose)
	body.root = Transform3D(b, p - b.y * 0.03 * size * (1.0 - down))
	body.floor_up = Vector3.UP.slerp(_land_up, down).normalized()
	body.mantle = b.y.slerp((b.y * 0.5 + on * 0.8).normalized(), down)
	body.limp = 9.0
	body.trail = -on if down < 0.35 else Vector3.ZERO
	_yaw = Walker.yaw_of(-b.z) if absf(b.z.y) < 0.9 else Walker.yaw_of(on)
	if left < 0.012:
		_at = _land
		_up = _land_up
		_begin(PackedVector3Array([_land]), PackedVector3Array([_land_up]), 0.0)
		_on = Vector3(on.x, 0.0, on.z).normalized()
		_lift = 0.035
		if _hall[-1].distance_to(_land) < 0.25:
			_turns = [_hall[-1]]
			_go(HOME, 0.0)
			_wear("wine", 1.2)
		else:
			# what it remembers of the way home no longer begins here
			while _turns.size() > 1 and _turns[-1].distance_to(_land) > _turns[0].distance_to(_land):
				_turns.pop_back()
			_go(FREEZE, _rng.randf_range(6.0, 11.0))
			_wear(_ground_skin(_space), 1.3)
		_rest_arms()


# ----------------------------------------------------------------- how it holds itself

func _stand(delta: float) -> void:
	var lift := 0.030           # of its mouth over the ground, how far its head leans, its mantle
	var lean := 0.10
	var hang := Vector2(-1.0, 0.30)
	match _mood:
		WATCH:
			# the further off he is the more of it shows
			lift = 0.030 + 0.028 * smoothstep(1.2, 4.0, _near)
			lean = 0.34
			hang = Vector2(-0.85, 0.42)
		HIDE:
			lift = 0.016
			lean = 0.15
			hang = Vector2(-0.6, 0.35)
		HUNT, HOME, LEAVE, ENTER:
			lift = 0.036 + 0.007 * sin(_clock * 3.1 + _own * 9.0)
			lean = 0.12
			hang = Vector2(-1.0, 0.34 + 0.12 * sin(_clock * 1.7))
		PROBE:
			lift = 0.034
			lean = 0.30
			hang = Vector2(-0.75, 0.55)
		COVER:
			lift = 0.050
			lean = 0.0
			hang = Vector2(-0.45, 0.85)
		FREEZE:
			lift = 0.013
			lean = -0.30
			hang = Vector2(-1.0, -0.12)
	var k := 1.0 - exp(-(3.2 if _mood != FREEZE else 5.0) * delta)
	_lift = lerpf(_lift, lift * size, k)
	_lean = lerpf(_lean, lean, k)
	_hang = _hang.lerp(hang, k)
	var f := _ahead(_yaw)
	f = (f - _up * f.dot(_up)).normalized()
	var axis := (_up + f * _lean).normalized()
	var face := (f - axis * f.dot(axis)).normalized()
	_pose = _pose.slerp(Basis(face.cross(axis), axis, -face).orthonormalized().get_rotation_quaternion(), 1.0 - exp(-10.0 * delta))
	body.root = Transform3D(Basis(_pose), _at + _up * _lift)
	body.floor_up = _up
	body.mantle = (f * _hang.x + _up * _hang.y).normalized()
	body.trail = Vector3.ZERO
	body.limp = 4.5
	if _mood in [WATCH, HIDE, LEAVE, ENTER]:
		body.door = home
		body.door_out = _out
	else:
		body.door_out = Vector3.ZERO


## Every arm takes a place of its own to lie in.
func _rest_arms() -> void:
	for i in 8:
		_rest_arm(i)


func _rest_arm(i: int) -> void:
	var seat := wrapf(OctopusBody.seat(i), -PI, PI)
	var side := signf(seat)
	_way_of[i] = seat * _rng.randf_range(0.75, 1.05)
	body.bend[i] = side * _rng.randf_range(-0.5, 0.9)
	body.coil[i] = side * _rng.randf_range(0.85, 1.35) * (1.0 if _rng.randf() < 0.75 else -1.0)
	body.reach[i] = _rng.randf_range(0.18, 0.42)
	body.dip[i] = _rng.randf_range(0.35, 0.8)
	if _mood <= HIDE:
		# in its hole: those behind go along the walls, the ones in front lie over the sill
		_way_of[i] = side * (absf(seat) * 0.8 if absf(seat) < 1.6 else _rng.randf_range(1.0, 1.5))


func _arms(delta: float) -> void:
	match _mood:
		HUNT, HOME, LEAVE, ENTER:
			_crawl(delta)
			return
		JET:
			for i in 8:
				var seat := wrapf(OctopusBody.seat(i), -PI, PI)
				body.way[i] = seat
				body.bend[i] = 0.0
				body.coil[i] = 0.0
				body.dip[i] = 0.7
				body.pace[i] = 11.0
				body.tips[i] = 11.0
			return
		COVER:
			var close := smoothstep(0.0, 1.4, _mood_t)
			for i in 8:
				body.way[i] = wrapf(OctopusBody.seat(i), -PI, PI)
				body.bend[i] = 0.35 * sin(i * 2.4)
				body.coil[i] = 0.12 * sin(_clock * 0.8 + i * 1.9)
				body.reach[i] = 0.5
				body.dip[i] = 1.1
				body.pace[i] = 3.6 * close + 0.4
				body.tips[i] = 3.0
			return
		PROBE:
			for i in 8:
				var seat := wrapf(OctopusBody.seat(i), -PI, PI)
				var off := wrapf(seat - _aim, -PI, PI)
				if absf(off) < 1.25:
					# these feel about, in and out of the holes
					var t := _clock * (0.8 + 0.13 * i) + i * 2.1
					body.way[i] = _aim + off * 0.75 + 0.42 * sin(t)
					body.bend[i] = 0.9 * sin(t * 0.63 + 1.0)
					body.coil[i] = 0.30 * sin(t * 0.47 + 2.0)
					body.reach[i] = 0.45
					body.dip[i] = 0.30 + 0.45 * sin(t * 0.9 + 0.5)
					body.pace[i] = 2.6
					body.tips[i] = 4.0
				else:
					body.pace[i] = 0.0
					body.tips[i] = 0.8
			return
	# at rest
	var pull := 1.0 if _mood != HIDE else 0.65
	for i in 8:
		body.way[i] = _way_of[i] * pull
		body.pace[i] = 1.6 if _mood == WATCH else 4.0
		body.tips[i] = body.pace[i]
	if _bold > 0.0:
		# one arm comes out to him, feeling its way over the sill
		var eye := Game.instance.player.camera.global_position if Game.instance else _at
		var a := -wrapf(Walker.yaw_of(eye - _at) - _yaw, -PI, PI)
		var best := 0
		for i in 8:
			if absf(wrapf(OctopusBody.seat(i) - a, -PI, PI)) < absf(wrapf(OctopusBody.seat(best) - a, -PI, PI)):
				best = i
		body.way[best] = lerp_angle(body.way[best], a + 0.30 * sin(_clock * 0.9), _bold)
		body.bend[best] = 0.5 * sin(_clock * 0.55)
		body.coil[best] = lerpf(body.coil[best], 0.35 * sin(_clock * 0.7), minf(delta * 1.5, 1.0) * _bold)
		body.reach[best] = 0.5
		body.dip[best] = 0.10 + 0.25 * sin(_clock * 0.8)
		body.tips[best] = 3.0


## Its arms take it over the ground: each holds on where it lies while the body goes by, then
## lets go and reaches out again; a few at a time, and no two side by side.
func _crawl(delta: float) -> void:
	var ahead := -wrapf(Walker.yaw_of(_on) - _yaw, -PI, PI)
	var speed := maxf(absf(_pace), 0.04)
	var out := 0
	for i in 8:
		if _reaching[i] > 0.0:
			out += 1
	for i in 8:
		var rel := wrapf(OctopusBody.seat(i) - ahead, -PI, PI)
		if _reaching[i] > 0.0:
			_reaching[i] -= delta
			var k := 1.0 - maxf(_reaching[i], 0.0) / _long[i]
			body.way[i] = ahead + rel * 0.74
			body.dip[i] = lerpf(-0.30, 0.95, smoothstep(0.25, 0.75, k))
			body.pace[i] = 6.5
			body.tips[i] = 7.0
			if _reaching[i] <= 0.0:
				_reaching[i] = 0.0
			continue
		body.pace[i] = 0.0
		body.tips[i] = 1.3
		if out >= REACHES or _reaching[(i + 1) % 8] > 0.0 or _reaching[(i + 7) % 8] > 0.0:
			continue
		# where it holds on, along the way it goes
		var grip := (body.at[i * OctopusBody.JOINTS + 8] - body.root.origin).dot(_on)
		if grip < lerpf(0.05, -0.17, smoothstep(0.6, 2.6, absf(rel))) * size:
			_long[i] = clampf(0.075 / speed, 0.40, 0.95)
			_reaching[i] = _long[i]
			var side := 1.0 if rel > 0.0 else -1.0
			body.bend[i] = -side * _rng.randf_range(0.0, 0.7)
			body.coil[i] = side * _rng.randf_range(-0.55, 0.75)
			body.reach[i] = _rng.randf_range(0.45, 0.65)
			out += 1


# ----------------------------------------------------------------- its skin

func _wear(tones: String, quick: float) -> void:
	_tones = [tones, quick]


func _colour(delta: float) -> void:
	var to: Array = SKINS[_tones[0]]
	var net := (to[0] as Color).srgb_to_linear()
	var patch := (to[1] as Color).srgb_to_linear()
	if _now.is_empty():
		_now = [net, patch, to[2], to[3]]
	else:
		var k := 1.0 - exp(-float(_tones[1]) * delta)
		_now = [(_now[0] as Color).lerp(net, k), (_now[1] as Color).lerp(patch, k), lerpf(_now[2], to[2], k), lerpf(_now[3], to[3], k)]
	# dark clouds pass over it while it hunts
	_cloud = move_toward(_cloud, 0.38 if _mood in [HUNT, COVER] and sin(_clock * 0.31 + _own * 30.0) > 0.72 else 0.0, delta * 0.4)
	_breaths = lerpf(_breaths, 0.33, 1.0 - exp(-0.08 * delta))
	_breath += delta * _breaths * TAU
	var full := 0.055 * sin(_breath) + 0.02
	if _mood == JET:
		full = lerpf(-0.20, 0.10, smoothstep(0.05, 0.50, _push))
	_skin.set_shader_parameter("net_tone", Vector3(_now[0].r, _now[0].g, _now[0].b))
	_skin.set_shader_parameter("patch_tone", Vector3(_now[1].r, _now[1].g, _now[1].b))
	_skin.set_shader_parameter("spread", _now[2])
	_skin.set_shader_parameter("rough_skin", _now[3])
	_skin.set_shader_parameter("cloud", _cloud)
	_skin.set_shader_parameter("breath", full)


func _show() -> void:
	global_transform = Transform3D(Basis.IDENTITY, _at)
	body.wear(_skin, _at)
