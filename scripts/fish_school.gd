class_name FishSchool
extends MultiMeshInstance3D
## A school of fish of the reef, with the day its kind has in Galápagos (HABITS):
## - salemas, snappers and grunts rest by day, close together over the rocks and facing the
##   current, and at night spread over the sand to feed, each on its own;
## - creolefish hang higher up and dart at the plankton the current brings them, and so do the
##   sergeant majors, loosely, over the shallows; they pick at the rocks too;
## - surgeonfish and parrotfish rove from rock to rock and go down to crop the algae, nose to
##   the stone; angelfish and Moorish idols pick at it now and then;
## - Cortez rainbow wrasses are never still: they dart about low over the rocks, a few blue
##   males among many striped ones, are there at once when the diver opens an urchin or a clam
##   (ReefLife.crumbs) and about noon shoot up together to spawn;
## - barberfish keep to a rock of their own, where mantas and hammerheads come to be cleaned:
##   then they go up to them, and so do the angelfish;
## - these sleep at night, close to the foot of the rocks.
## A school opens before the diver or a large animal and closes again behind. It is one
## MultiMesh whose fish this script moves: every frame near the diver, every second or fourth
## one farther off; past 120 m, the smallest ones sooner, only its middle moves on.

enum {SCATTER, SLEEP}
const HABITS := {
	# its pace m/s, how far from its anchor it goes (m), seconds it stays at a place, metres
	# over the ground there, how close together (1: as set up), how much of the time each
	# fish is down at the rocks to feed while the school stays, and what it does at night
	"salema": [0.25, 9.0, Vector2(30.0, 90.0), Vector2(1.6, 3.6), 0.85, 0.0, SCATTER],
	"snapper": [0.25, 9.0, Vector2(30.0, 90.0), Vector2(1.3, 3.0), 0.95, 0.0, SCATTER],
	"creolefish": [0.35, 10.0, Vector2(20.0, 50.0), Vector2(2.6, 5.5), 1.1, 0.0, SLEEP],
	"surgeonfish": [0.75, 22.0, Vector2(14.0, 34.0), Vector2(1.0, 1.9), 1.0, 0.8, SLEEP],
	"angelfish": [0.35, 9.0, Vector2(10.0, 26.0), Vector2(0.8, 1.6), 1.0, 0.35, SLEEP],
	"moorish_idol": [0.45, 12.0, Vector2(8.0, 20.0), Vector2(0.8, 1.6), 1.0, 0.4, SLEEP],
	"parrotfish": [0.5, 16.0, Vector2(12.0, 28.0), Vector2(0.8, 1.6), 1.0, 0.65, SLEEP],
	"sergeant": [0.3, 8.0, Vector2(20.0, 60.0), Vector2(1.3, 3.0), 1.15, 0.15, SLEEP],
	"rainbow_wrasse": [0.55, 13.0, Vector2(5.0, 15.0), Vector2(0.6, 1.4), 1.0, 0.35, SLEEP],
	"barberfish": [0.35, 6.0, Vector2(25.0, 70.0), Vector2(1.0, 2.2), 1.0, 0.25, SLEEP],
	"yellow_snapper": [0.25, 9.0, Vector2(40.0, 110.0), Vector2(1.0, 2.4), 0.95, 0.0, SCATTER],
	"grunt": [0.22, 8.0, Vector2(50.0, 130.0), Vector2(0.8, 1.7), 0.70, 0.0, SCATTER],
}
## Who darts about, and how: how often each of them does (1/s), and for how much of that time
const DARTS := {"creolefish": Vector2(0.15, 0.055), "sergeant": Vector2(0.15, 0.055), "rainbow_wrasse": Vector2(0.34, 0.12)}
const CLEANERS := ["angelfish", "barberfish"]
const MALES := 13                # rainbow wrasses to each blue male
## How far they keep from the large animals (m), and from the diver when he keeps still
const GIVE_WAY := {"sea_lion": 1.7, "shark": 1.7, "grouper": 0.7, "turtle": 0.9, "ray": 1.1, "galapagos_shark": 1.7, "manta": 1.2, "penguin": 0.8}
const FROM_DIVER := 1.15
const ASLEEP := 1.0e6

static var all: Array[FishSchool] = []

var anchor := Vector3.ZERO
var count := 25
var habit: Array
var _roam := 9.0
var _spread := Vector3(3, 1.2, 3)
var _darts := Vector2.ZERO
var _cleans := false            # they rise to clean a manta or a hammerhead
var _feasts := false            # they come for what the diver opens
var _males: MultiMeshInstance3D # the first fish of the school, when the males look different
var _blue := 0                  # so many of them
var _rush := Vector3.INF        # where some of them shoot up to spawn...
var _rush_t := 0.0              # ...for how long still; below 0: until the next time
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _center := Vector3.ZERO
var _cvel := Vector3.ZERO       # how its middle moves
var _aim := Vector3.FORWARD     # the way it faces: where it goes or, staying, up the current
var _goal := Vector3.ZERO
var _moving := false
var _stay := 0.0
var _over := 2.0
var _by_landmark := false       # it can come to a landmark (Seabed.out_of_landmarks)
var _by_cave := false
var _reach := 0.0               # the farthest fish from the middle, at rest
var _dt := 0.0                  # time since it last moved
var _frame := 0
var _hold := 0.0                # how long until it is looked at again
var _step := 0
var _seen := false              # its fish are where they belong
var _checked := false           # ...and none of them is in a rock
var _nose := 0.15               # from the middle of a fish to its snout
var _far := 120.0               # farther off it is not there to be seen (m)
# of each fish: its place in the school, where it is, how it moves, the way it faces...
var _slot := PackedVector3Array()
var _at := PackedVector3Array()
var _go := PackedVector3Array()
var _face := PackedVector3Array()
var _own := PackedFloat32Array()
# ...the place at the rocks where it feeds or sleeps, how it is turned there, for how long
var _spot := PackedVector3Array()
var _pose := PackedVector3Array()
var _left := PackedFloat32Array()
# ...and the face of rock before it, if there is one: no fish passes it
var _wall := PackedVector3Array()
var _back := PackedFloat32Array()
var _ray := PhysicsRayQueryParameters3D.new()
var _big: Array[SeaCreature] = []        # the large animals about
var _big_t := 0.0


## roam: how far from its anchor it goes, when that is not what its kind does.
func setup(mesh: Mesh, anchor_pos: Vector3, n: int, seed_v: int, spread := Vector3(3, 1.2, 3), roam := -1.0) -> void:
	habit = HABITS.get(mesh.resource_name, HABITS["snapper"])
	_darts = DARTS.get(mesh.resource_name, Vector2.ZERO)
	_cleans = mesh.resource_name in CLEANERS
	_feasts = mesh.resource_name == "rainbow_wrasse"
	_rng.seed = seed_v
	_roam = roam if roam >= 0.0 else float(habit[1])
	_spread = spread
	count = n
	_nose = -mesh.get_aabb().position.z
	var long := mesh.get_aabb().size.z
	_far = 120.0 if long > 0.2 else long * 400.0
	var wide := maxf(spread.x, spread.z)
	_by_cave = Caves.rim_distance(anchor_pos.x, anchor_pos.z) < _roam + 20.0
	_over = _between(habit[3])
	anchor = anchor_pos
	anchor.y = _height(anchor.x, anchor.z, _over)
	anchor = Seabed.out_of_landmarks(anchor, wide + 1.5)
	_by_landmark = Seabed.near_landmarks(anchor, _roam + wide + 5.0)
	anchor.y = maxf(anchor.y, _height(anchor.x, anchor.z, _over))
	_center = anchor
	_goal = anchor
	_clock = _rng.randf() * 100.0
	_stay = _rng.randf() * (habit[2] as Vector2).y
	# their places, in a ball, no two of them at the same one
	var gap := 0.8 * pow(4.2 * spread.x * spread.y * spread.z / n, 1.0 / 3.0)
	for i in n:
		var o := Vector3.ZERO
		for _try in 8:
			o = Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).normalized() * pow(_rng.randf(), 1.0 / 3.0) * spread
			var free := true
			for q in _slot:
				if q.distance_squared_to(o) < gap * gap:
					free = false
					break
			if free:
				break
		_slot.append(o)
		_own.append(_rng.randf() * TAU)
		_reach = maxf(_reach, o.length())
	for list: PackedVector3Array in [_at, _go, _face, _spot, _pose, _wall]:
		list.resize(n)
	_left.resize(n)
	_back.resize(n)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	_blue = maxi(1, n / MALES) if _feasts else 0
	mm.instance_count = n - _blue
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if long > 0.15 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _blue > 0:
		_males = MultiMeshInstance3D.new()
		_males.multimesh = MultiMesh.new()
		_males.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		_males.multimesh.mesh = Fauna.mesh(mesh.resource_name + "_male")
		_males.multimesh.instance_count = _blue
		_males.cast_shadow = cast_shadow
		add_child(_males)
	_ray.collision_mask = 1 | 2 | WorldDecor.LIVING
	_ray.hit_back_faces = false


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)


## The school whose middle is nearest to p, within r; null if there is none.
static func nearest(p: Vector3, r: float) -> FishSchool:
	var best: FishSchool = null
	for s in all:
		var d := s._center.distance_to(p)
		if d < r:
			r = d
			best = s
	return best


func middle() -> Vector3:
	return _center


## For the tests: what its fish are at, and where the nearest one to p is.
func doing(p: Vector3) -> String:
	var asleep := 0
	var down := 0
	var high := 0.0
	var next := _at[0]
	for i in count:
		if _left[i] > 1000.0:
			asleep += 1
		elif _left[i] > 0.0:
			down += 1
		high += (_at[i].y - _ground(_at[i].x, _at[i].z)) / count
		if _at[i].distance_squared_to(p) < next.distance_squared_to(p):
			next = _at[i]
	return "%d fish: %d asleep, %d down at the rocks; %.1f m over the ground; middle %s, nearest %s" % [count, asleep, down, high, _center.snappedf(0.1), next.snappedf(0.1)]


func _between(v: Vector2) -> float:
	return _rng.randf_range(v.x, v.y)


## The height of the seabed under a point, with the lava crust round the opening of a cave.
func _ground(x: float, z: float) -> float:
	return Terrain.height_fast(x, z) + (Caves.crust(x, z) if _by_cave else 0.0)


## So high its middle is, `over` the ground, under the waves.
func _height(x: float, z: float, over: float) -> float:
	var g := _ground(x, z)
	return clampf(g + over, g + 0.8, maxf(g + 0.8, Water.lowest_surface() - 0.8 - _spread.y * float(habit[4])))


func _process(delta: float) -> void:
	_dt += delta
	if _dt < _hold:
		return
	var pl: Player = Game.instance.player if Game.instance else null
	var d := pl.global_position.distance_to(_center) if pl else 0.0
	_hold = 0.0
	if d > _far:
		# out of sight, only where it is, now and then
		visible = false
		_seen = false
		_hold = minf(0.6 + 0.01 * (d - _far), 1.5)
		_lead(minf(_dt, 0.6), null)
		_dt = 0.0
		FarOff.sleep(self, _hold)
		return
	visible = true
	_frame += 1
	var e := d * 120.0 / _far           # (as far off as it looks)
	if _seen and _frame % (1 if e < 24.0 else (2 if e < 45.0 else (4 if e < 80.0 else 7))) != 0:
		return
	var dt := minf(_dt, 0.2)
	_dt = 0.0
	var space := get_world_3d().direct_space_state if d < 60.0 else null
	_lead(dt, space)
	if not _seen:
		_seen = true
		_checked = false
		for i in count:
			var p := _center + _slot[i] * float(habit[4])
			p.y = maxf(p.y, _ground(p.x, p.z) + 0.4)
			_at[i] = p
			_go[i] = Vector3.ZERO
			_face[i] = _aim
			_left[i] = 0.0
			_wall[i] = Vector3.ZERO
	if space == null:
		_checked = false
	elif not _checked:
		# the rocks are there now: nobody starts behind the face of one
		_checked = true
		for i in count:
			_ray.from = _center
			_ray.to = _at[i]
			var h := space.intersect_ray(_ray)
			if not h.is_empty():
				_at[i] = _center.lerp(h["position"], 0.8)
	_swim(dt, pl, space)


## Back from FarOff after so many seconds.
func slept(seconds: float) -> void:
	_dt += seconds


## The middle of the school goes from place to place about its anchor, over water deep enough,
## and stays a while at each.
func _lead(dt: float, space: PhysicsDirectSpaceState3D) -> void:
	_clock += dt
	_stay -= dt
	var out := smoothstep(0.35, 0.9, SeaCreature._night())
	if _moving:
		if Vector2(_goal.x - _center.x, _goal.z - _center.z).length() < 0.7 or _stay < -40.0:
			_moving = false
			_stay = _between(habit[2])
	elif _stay <= 0.0 and (out < 0.5 or int(habit[6]) == SCATTER):
		_goal = _next_place()
		_over = _between(habit[3])
		_moving = true
		_stay = 0.0
	var to := Vector3(_goal.x - _center.x, 0.0, _goal.z - _center.z)
	_cvel = _cvel.lerp(to.limit_length(1.0) * float(habit[0]) if _moving else Vector3.ZERO, 1.0 - exp(-0.8 * dt))
	var next := _center + _cvel * dt
	if _ground(next.x, next.z) > -2.4:
		next = _center
		_cvel = Vector3.ZERO
		_moving = false
		_stay = 2.0
	next.y = move_toward(_center.y, _height(next.x, next.z, lerpf(_over, 1.0, out)), (0.3 + float(habit[0])) * dt)
	next.y = maxf(next.y, _ground(next.x, next.z) + 0.6)
	next = WorldDecor.push_out_of_rocks(next, 0.7)
	if _by_landmark:
		# round the formations and over them, never into their tunnels and crevices
		next = Seabed.out_of_landmarks(next, maxf(_spread.x, _spread.z) + 1.0)
	if space and next.distance_squared_to(_center) > 0.000001:
		_ray.from = _center
		_ray.to = next + (next - _center).normalized() * 0.6
		var h := space.intersect_ray(_ray)
		if not h.is_empty():
			next = (h["position"] as Vector3) + (h["normal"] as Vector3) * 0.6
			_cvel = _cvel.slide(h["normal"])
	_center = next
	# the sea current (Water.current_at), without the waves
	var a := 0.7 + sin(Water.time() * 0.021 + _center.x * 0.004) * 0.6 + cos(_center.z * 0.006) * 0.3
	var aim := _cvel.normalized() if _cvel.length() > 0.12 else Vector3(-cos(a), 0.0, -sin(a))
	_aim = (_aim + aim * minf(1.0, 1.2 * dt)).normalized()


## Another place about its anchor: rather one with rocks, whose algae they feed on.
func _next_place() -> Vector3:
	var best := anchor
	var most := -INF
	for i in 8:
		var q := anchor + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf()) * _roam
		if _ground(q.x, q.z) > -3.0:
			continue
		var score := _rng.randf() + 0.5 * minf(q.distance_to(_center) / maxf(_roam, 1.0), 1.0)
		if WorldDecor.near_obstacles(q, 1.5):
			score += 1.0
		score += 0.8 * Terrain.lava_field(q.x, q.z)
		if score > most:
			most = score
			best = q
	return best


## Every fish: to its place in the school, or to the rocks to feed or to sleep; out of the way
## of whoever comes; never through a face of rock.
func _swim(dt: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	_step += 1
	var out := smoothstep(0.35, 0.9, SeaCreature._night())
	var sleeper := int(habit[6]) == SLEEP
	var loose := lerpf(habit[4], 1.0 if sleeper else 2.7, out)
	var flat := lerpf(habit[4], 0.6 if sleeper else 0.4, out)
	var top := 0.5 + 1.3 * float(habit[0])
	var share: float = habit[5]
	var feeding := space != null and share > 0.0 and not _moving and out < 0.3
	var hungry := dt * share / (7.5 * (1.0 - share)) if feeding else 0.0
	var to_bed := sleeper and space != null and out > 0.4
	var darts := _darts.x > 0.0 and out < 0.4
	var low := Water.lowest_surface() - 0.45
	var asks := 3                     # rays for places at the rocks, this time
	# whom they give way to: from where to where it is, and how far they keep from it
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var r := PackedFloat32Array()
	var host: SeaCreature = null
	var feast := _feasts and out < 0.5 and space != null and ReefLife.fresh(_center, 16.0)
	if space:
		if _feasts:
			_spawn(dt, out)
		var reach := _reach * loose + 3.0
		if pl and pl.global_position.distance_to(_center) < reach + 4.0:
			a.append(pl.global_position + Vector3.DOWN * 0.4)
			b.append(pl.global_position + Vector3.UP * 0.5)
			r.append((FROM_DIVER + 0.45 * minf(pl.velocity.length(), 4.0)) * lerpf(1.0, 0.7, out) * (0.5 if feast else 1.0))
		_big_t -= dt
		if _big_t <= 0.0:
			_big_t = 0.5
			_big.clear()
			for c in SeaCreature.all:
				if c._mood != SeaCreature.ASHORE and c.global_position.distance_to(_center) < reach + 6.0:
					_big.append(c)
		for c in _big:
			if _cleans and c._mood == SeaCreature.CLEAN and c.vel.length() < 0.9 and c.global_position.distance_to(_center) < 8.0:
				host = c                     # it has come to be cleaned
				continue
			var line := c._lines(c.global_position)
			a.append(line[0])
			b.append(line[1])
			r.append((float(GIVE_WAY[c.kind]) + 0.3 * minf(c.vel.length(), 4.0)) * c.size)
		for f in ReefFish.driving:            # a damselfish that clears its lawn
			if f._p.distance_to(_center) < reach:
				a.append(f._p)
				b.append(f._p)
				r.append(0.8)
	var ease := 1.0 - exp(-2.4 * dt)
	var hurry := 1.0 - exp(-8.0 * dt)
	var turn := minf(1.0, 4.5 * dt)
	var stir := 0.0
	for i in count:
		var p := _at[i]
		var v := _go[i]
		var own := _own[i]
		var want := Vector3.ZERO
		var face := _aim
		var ahead := false            # it looks where it goes
		var quick := ease
		var limit := top
		var down := _left[i] > 0.0
		if down:
			var off := _spot[i] - p
			var d := off.length()
			want = off * minf(1.8, top / maxf(d, 0.01))
			_left[i] -= dt
			if d < 0.35:
				face = _pose[i]
				if _left[i] < 1000.0:
					want += face * 0.16 * sin(_clock * 6.0 + own)      # it bites, and bites again
			elif d > 0.6:
				ahead = true
			if (_moving if _left[i] < 1000.0 else out < 0.25):
				_left[i] = 0.0
		elif host and out < 0.4:
			# up to it, each to its own place on it, to peck at the skin there
			var skin := host.spot(own, _clock)
			face = (-skin.basis.y * 0.8 - host.global_transform.basis.z * 0.6).normalized()
			var off := skin.origin + skin.basis.y * 0.04 - face * _nose - p
			want = host.vel + off * 1.5 + (face * 0.14 * sin(_clock * 5.0 + own) if off.length() < 0.3 else Vector3.ZERO)
			ahead = off.length() > 0.5
			quick = maxf(ease, 0.6 * hurry)
			limit = 1.5
		elif _rush_t > 0.0 and _wall[i] == Vector3.ZERO and Vector2(p.x - _rush.x, p.z - _rush.z).length() < 1.3 and absf(p.y - _rush.y) < 2.4:
			# close together, straight up as fast as they can; at the top they part and are back
			var off := Vector3(_rush.x - p.x, 0.0, _rush.z - p.z)
			want = off * 3.0 + Vector3.UP * 2.3 if _rush_t > 0.55 else Vector3(cos(own * 7.0), -1.4, sin(own * 7.0)) * 1.2
			ahead = true
			quick = hurry
			limit = 2.6
		elif feast and i % 5 != 0:
			# a crowd about what the diver has opened, each after a bite
			var a_ := own * 3.0 + 0.5 * _clock * (1.0 if i % 2 == 0 else -1.0)
			var to := ReefLife.crumbs - p
			face = to
			want = (to + Vector3(cos(a_), 0.35 * sin(own * 5.0), sin(a_)) * (0.20 + 0.10 * (i % 4) + 0.12 * sin(_clock * 3.1 + own * 2.0))) * 1.6
			ahead = to.length() > 0.8
			quick = maxf(ease, 0.5 * hurry)
			limit = 1.9
		else:
			var o := _slot[i]
			var to := _center - p
			to.x += o.x * loose + 0.22 * sin(_clock * 0.61 + own)
			to.y += o.y * flat + 0.13 * sin(_clock * 0.47 + own * 1.7)
			to.z += o.z * loose + 0.22 * sin(_clock * 0.53 + own * 1.3)
			want = _cvel + to * 0.9
			if out > 0.5 and not sleeper:
				face = Vector3(sin(own * 5.0 + _clock * 0.11), 0.0, cos(own * 5.0 + _clock * 0.11))
			else:
				ahead = v.length_squared() > 0.035
			if darts:
				var k := _clock * _darts.x + own * 1.9
				if k - floorf(k) < _darts.y:
					var g := floorf(k) * 2.4 + own
					want += Vector3(cos(g), 0.5 * sin(g * 3.1), sin(g)) * 1.5
					quick = hurry
					limit = 2.0
			if asks > 0 and ((feeding and _rng.randf() < hungry) or (to_bed and out > 0.4 + 0.08 * own)):
				asks -= 1
				_go_down(i, p, to_bed, space)
				down = _left[i] > 0.0          # (from now on it keeps to the face it goes to)
		for k in r.size():
			var off := p - Geometry3D.get_closest_point_to_segment(p, a[k], b[k])
			var d := off.length()
			if d < r[k]:
				var f := 1.0 - d / r[k]
				want += off / maxf(d, 0.05) * (0.3 + 6.0 * f) * f
				quick = maxf(quick, hurry * minf(1.0, 3.0 * f))
				limit = 3.6
				if f > 0.25:
					_left[i] = 0.0
					down = false
					ahead = true
		var l := want.length()
		if l > limit:
			want *= limit / l
		v = v.lerp(want, quick)
		if space and not down and (i + _step) % (4 if _feasts else 6) == 0 and l > 0.02:
			_ray.from = p
			_ray.to = p + want.normalized() * (v.length() * dt * 9.0 + 0.45)
			var h := space.intersect_ray(_ray)
			var on := v.length()
			if h.is_empty() and on > 0.15 and v.dot(want) < 0.92 * on * want.length():
				# it still goes another way than the one it wants to
				_ray.to = p + v * (dt * 9.0 + 0.45 / on)
				h = space.intersect_ray(_ray)
			if h.is_empty():
				_wall[i] = Vector3.ZERO
			else:
				var n: Vector3 = h["normal"]
				_wall[i] = n
				_back[i] = n.dot(h["position"]) + 0.16
		var was := p
		p += v * dt
		var wall := _wall[i]
		if wall != Vector3.ZERO:
			var over := wall.dot(p) - _back[i]
			if over < 0.0:
				p -= wall * maxf(over, -2.0 * dt)
				v -= wall * minf(wall.dot(v), 0.0)
			if space:
				# this close to rock, no step through another face of it
				_ray.from = was
				_ray.to = p + (p - was).normalized() * 0.04
				var h := space.intersect_ray(_ray)
				if not h.is_empty():
					wall = h["normal"]
					p = (h["position"] as Vector3) + wall * 0.05
					v = v.slide(wall)
					if not down:
						_wall[i] = wall
						_back[i] = wall.dot(h["position"]) + 0.16
		var g := _ground(p.x, p.z) + (0.05 if down else 0.3)
		if p.y < g:
			p.y = minf(g, p.y + 2.0 * dt) if g - p.y < 0.25 else g
			v.y = maxf(v.y, 0.0)
		elif p.y > low:
			p.y = maxf(g, minf(p.y, Water.wave_height(p.x, p.z) - 0.3))
		if space == null and not down:
			# (whoever is at the rocks has found its way there with rays)
			p = WorldDecor.push_out_of_rocks(p, 0.3)
		_at[i] = p
		_go[i] = v
		stir += v.length_squared()
		if ahead:
			face = v
			face.y *= 0.55
		var fl := face.length()
		if fl > 0.01:
			_face[i] = (_face[i] + face * (turn * (1.0 if quick == ease else 2.5) / fl)).normalized()
		if i < _blue:
			_males.multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(_face[i], Vector3.UP), p))
		else:
			multimesh.set_instance_transform(i - _blue, Transform3D(Basis.looking_at(_face[i], Vector3.UP), p))
	# at rest they hardly stir their tails; asleep not at all
	var beat := clampf(lerpf(0.55, 0.12, out if sleeper else 0.0) + 0.9 * sqrt(stir / count), 0.1, 1.5)
	set_instance_shader_parameter("swim_amount", beat)
	if _males:
		_males.set_instance_shader_parameter("swim_amount", beat)


## About noon, now and then: some of them, close to one of the males, shoot up together.
func _spawn(dt: float, out: float) -> void:
	_rush_t -= dt
	if _rush_t > 0.0 or out > 0.05 or absf(SeaCreature._hour() - 13.0) > 2.5:
		return
	if _rush == Vector3.INF:
		_rush_t = -_rng.randf_range(0.0, 12.0)          # (each school has a time of its own)
		_rush = Vector3.ZERO
	elif _rush_t < -18.0 and not _moving:
		var he := _at[_rng.randi() % _blue]
		if he.y < Water.lowest_surface() - 2.6:
			_rush = he
			_rush_t = 1.25
		else:
			_rush_t = -8.0


func _clear(a: Vector3, b: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	_ray.from = a
	_ray.to = b
	return space.intersect_ray(_ray).is_empty()


## Finds the fish a place under it, in a straight line through open water: on rock with its
## algae to feed on, nose to the stone, or on the ground by a rock to sleep.
func _go_down(i: int, p: Vector3, to_sleep: bool, space: PhysicsDirectSpaceState3D) -> void:
	var wide := 1.4 if to_sleep else 0.9
	_ray.from = p
	_ray.to = p + Vector3(_rng.randf_range(-wide, wide), -1.0, _rng.randf_range(-wide, wide)).normalized() * (9.0 if to_sleep else 5.0)
	var h := space.intersect_ray(_ray)
	if h.is_empty():
		return
	var at: Vector3 = h["position"]
	var n: Vector3 = h["normal"]
	for k in count:
		if _left[k] > 0.0 and k != i and _spot[k].distance_squared_to(at) < 6.0 * _nose * _nose:
			return      # there is one already
	var ground := _ground(at.x, at.z)
	if at.y < ground - 0.2:
		return           # down the mouth of a cave: the school stays out of it
	var along := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU).slide(n).normalized()
	if to_sleep:
		if n.y < 0.6 or at.y > ground + 0.9 or (not WorldDecor.near_obstacles(at, 0.5) and _rng.randf() < 0.85):
			return
		var spot := at + n * maxf(_nose * 0.6, 0.07)
		if not _clear(p, spot, space) or not _clear(spot, spot + along * _nose * 1.2, space) or not _clear(spot, spot - along * _nose * 1.6, space):
			return       # wedged between two stones there
		_pose[i] = along
		_spot[i] = spot
		_left[i] = ASLEEP
		_wall[i] = n
		_back[i] = n.dot(at) + 0.055
		return
	if n.y < 0.12 or (at.y < ground + 0.1 and Terrain.lava_field(at.x, at.z) < 0.15):
		return       # bare sand has nothing for them
	var nose_down := (along * 0.75 - n * 0.65).normalized()
	if nose_down.y < -0.97:
		return       # not on its head: it would not know which way to turn its back
	_pose[i] = nose_down
	_spot[i] = at + n * 0.035 - nose_down * _nose
	_left[i] = _rng.randf_range(4.0, 11.0)
	_wall[i] = n
	_back[i] = n.dot(at) + 0.03
