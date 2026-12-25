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
## - these sleep at night, close to the foot of the rocks;
## - white salemas keep along the rocky slopes, close together and all one way, and burritos before
##   the caves; both do as the salemas do;
## - mullets rove over the sand by the beaches and plough it for what has settled there. They leap:
##   one by itself, to breathe, slowly and down on its side, or several, from whoever rushes at them;
## - bigeye trevallies whirl by day, a wheel of them in the open water by a slope; at dusk it comes
##   apart, and they go hunting over the reef by threes and fours;
## - black jacks patrol the drop-offs, a handful, never still, and come to look at a quiet diver;
## - barracudas stand over a drop-off by day, a tower of them: they go round in it for a while, and
##   then hang there layer over layer, all with their heads up the current; at night, as others of
##   their family do, they part and hunt over the slope;
## - yellowfin tunas range the open water, one behind and beside the other, and never stop. By day
##   they come up from below at a shoal of small fish, go right through it, and some of them out
##   of the water;
## - and the salemas that sailfish and tunas have driven out over the deep close up into a ball.
## The rays that live in schools go along in another way: RaySchool.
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
	"white_salema": [0.28, 11.0, Vector2(25.0, 80.0), Vector2(1.6, 3.8), 0.72, 0.0, SCATTER],
	"burrito": [0.20, 7.0, Vector2(60.0, 150.0), Vector2(0.9, 2.0), 0.80, 0.0, SCATTER],
	"mullet": [0.60, 24.0, Vector2(16.0, 45.0), Vector2(0.5, 1.0), 1.0, 0.72, SCATTER],
	"trevally": [0.22, 13.0, Vector2(40.0, 110.0), Vector2(5.0, 8.0), 1.0, 0.0, SCATTER],
	"black_jack": [0.90, 45.0, Vector2(0.0, 1.0), Vector2(2.0, 6.5), 1.0, 0.0, SCATTER],
	"barracuda": [0.16, 9.0, Vector2(70.0, 180.0), Vector2(5.6, 8.0), 1.0, 0.0, SCATTER],
	"tuna": [1.70, 120.0, Vector2(0.0, 1.0), Vector2(6.0, 18.0), 1.0, 0.0, SCATTER],       # (metres under the surface)
	"devil_ray": [1.15, 70.0, Vector2(50.0, 130.0), Vector2(2.1, 5.6), 1.0, 0.0, SCATTER],     # (the same)
	"cownose_ray": [0.90, 42.0, Vector2(40.0, 100.0), Vector2(0.75, 1.35), 1.0, 0.5, SCATTER],
}
## Who darts about, and how: how often each of them does (1/s), and for how much of that time
const DARTS := {"creolefish": Vector2(0.15, 0.055), "sergeant": Vector2(0.15, 0.055), "rainbow_wrasse": Vector2(0.34, 0.12)}
const CLEANERS := ["angelfish", "barberfish"]
const MALES := 13                # rainbow wrasses to each blue male
## How far they keep from the large animals (m), and from the diver when he keeps still
const GIVE_WAY := {"sea_lion": 1.7, "shark": 1.7, "grouper": 0.7, "dog_snapper": 0.9, "turtle": 0.9, "ray": 1.1, "galapagos_shark": 1.7, "manta": 1.2, "penguin": 0.8, "wahoo": 1.2, "sailfish": 0.22, "sunfish": 0.9,
	"sicklefin_ray": 1.1, "stingray": 0.55, "marbled_ray": 0.7, "bullhead": 0.45, "blacktip": 1.4, "blacktip_pup": 0.9, "silky": 1.5, "tiger_shark": 2.4, "whale_shark": 1.9}
const FROM_DIVER := 1.15
const SHY := {"mullet": 1.6, "trevally": 1.35, "black_jack": 1.3, "barracuda": 1.3, "tuna": 2.1}      # times as far as the others
const SHALLOWEST := {"mullet": -2.0, "trevally": -12.0, "black_jack": -17.0, "barracuda": -14.5, "tuna": -17.0, "devil_ray": -7.5, "cownose_ray": -2.7}   # where they go there is at least so much water (m); the others 3
const WHIRL := {"trevally": 0.72, "barracuda": 0.42}         # m/s of one in the wheel, or in the tower
const RAID := 5.4                # m/s of a tuna that goes for small fish
const BAND := 4                  # so many of them follow each other round it, and hunt together
const LOOK_AGAIN := -150.0       # seconds until the black jacks take an interest in a diver again
const ASLEEP := 1.0e6

static var all: Array[FishSchool] = []
static var raiders: Array[FishSchool] = []       # the tunas, that the small fish flee from, and the rays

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
var _shoal := -3.0              # no place of theirs has the ground higher than this
var _shy := FROM_DIVER
var _whirls := false            # trevallies, barracudas; their _slot is the radius, the height and the angle in the wheel
var _whirl := 0.72
var _tower := false             # barracudas...
var _rounds := true             # ...that go round in it just now, or since _since do so no more
var _since := -100.0
var _spell := 60.0
var _beat := PackedVector3Array()       # at night: where the first of each band should be, and which way it goes
var _course := PackedVector3Array()
var _prowls := false            # black jacks
var _look := LOOK_AGAIN         # above 0: seconds they go on looking at the diver
var _round := 1.0               # which way round him
var _ranges := false            # tunas; their _slot is to the right of the first, over it and behind it
var _swift := 1.7               # m/s, just now
var _prey: FishSchool           # what they are after
var _runs := 0                  # how often they still go through it
var _past := false              # they have just done so
var _raid_t := 30.0
var _open := Vector2.ZERO       # one of the open water: so many metres under the surface, whatever the ground is like
var _alarm := 0.0               # it is being hunted
var _grazes := false            # mullets
var _fly := PackedFloat32Array()        # of each, 0: in the water, 1..: on its way up, 2..: in the air, 3..4: back in it
var _jump := PackedVector3Array()       # how it leaves the water (m/s)
var _leap_t := 5.0              # seconds until one of them leaps...
var _again := -1                # ...and this is the one
var _drops: Array[GPUParticles3D] = []
var _puffs: Array[GPUParticles3D] = []
var _puff_t := 0.0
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


## roam: how far from its anchor it goes, when that is not what its kind does; open: it lives in the
## open water, so many metres under the surface (min, max).
func setup(mesh: Mesh, anchor_pos: Vector3, n: int, seed_v: int, spread := Vector3(3, 1.2, 3), roam := -1.0, open := Vector2.ZERO) -> void:
	var kind := mesh.resource_name
	habit = HABITS.get(kind, HABITS["snapper"])
	_darts = DARTS.get(kind, Vector2.ZERO)
	_cleans = kind in CLEANERS
	_feasts = kind == "rainbow_wrasse"
	_whirls = WHIRL.has(kind)
	_whirl = WHIRL.get(kind, 0.0)
	_tower = kind == "barracuda"
	_ranges = kind == "tuna"
	_open = habit[3] if _ranges else open
	_prowls = kind == "black_jack"
	_grazes = kind == "mullet"
	_shoal = SHALLOWEST.get(kind, -3.0) if open == Vector2.ZERO else -18.0
	_shy = FROM_DIVER * float(SHY.get(kind, 1.0))
	_rng.seed = seed_v
	_look = LOOK_AGAIN + _rng.randf() * 40.0
	_roam = roam if roam >= 0.0 else float(habit[1])
	_spread = spread
	count = n
	_nose = -mesh.get_aabb().position.z
	var long := mesh.get_aabb().size.z
	_far = 120.0 if long > 0.2 else long * 400.0
	var wide := maxf(spread.x, spread.z)
	_by_cave = Caves.rim_distance(anchor_pos.x, anchor_pos.z) < _roam + 20.0
	_over = _between(habit[3] if _open == Vector2.ZERO else _open)
	_spell = _rng.randf_range(20.0, 100.0)
	_raid_t = _rng.randf_range(10.0, 50.0)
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
	if _whirls:
		_rings(n, BAND if not _tower else 5)
	elif _ranges:
		_ranks(n)
	for i in n - _slot.size():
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
	if _grazes or _ranges:
		_fly.resize(n)
		_jump.resize(n)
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


## The wheel of the trevallies, or the tower of the barracudas: rings as far from each other as there
## is room for them, wider at half its height, and so many fish one behind the other on each.
func _rings(n: int, each: int) -> void:
	var rings := PackedVector2Array()
	for i in n:
		if i % each == 0:
			var best := Vector2.ZERO
			var most := -1.0
			for _try in 14:
				var y := _rng.randf_range(-1.0, 1.0)
				var q := Vector2(lerpf(0.50, 1.0, sqrt(_rng.randf())) * (1.0 - 0.22 * y * y) * _spread.x, y * _spread.y)
				var near := INF
				for o in rings:
					near = minf(near, q.distance_squared_to(o))
				if near > most:
					most = near
					best = q
			rings.append(best)
		var ring := rings[rings.size() - 1]
		_slot.append(Vector3(ring.x, ring.y, rings.size() * 2.4 + (i % each) * TAU / each + _rng.randf_range(-0.28, 0.28)))
		_own.append(_rng.randf() * TAU)
	_reach = Vector2(_spread.x, _spread.y).length()


## The tunas: each behind the one before it and to one side, two ranks of them, and not all as deep.
func _ranks(n: int) -> void:
	for i in n:
		var row := (i + 1) / 2
		var side := 1.0 if i % 2 == 0 else -1.0
		_slot.append(Vector3(side * (0.75 * row + _rng.randf_range(-0.25, 0.25)), 0.9 * sin(i * 2.4) + _rng.randf_range(-0.2, 0.2), 0.95 * row + _rng.randf_range(-0.3, 0.3) - 0.24 * n))
		_own.append(_rng.randf() * TAU)
		_reach = maxf(_reach, _slot[i].length())


func _enter_tree() -> void:
	all.append(self)
	if _ranges:
		raiders.append(self)


func _exit_tree() -> void:
	all.erase(self)
	raiders.erase(self)


## Somebody is after them: they close up and, in the open water, are driven on and up.
func hunted() -> void:
	_alarm = 1.0
	if _open != Vector2.ZERO:
		_over = minf(_over, _open.x + 0.8)
		if not _moving:
			_stay = minf(_stay, 0.0)


## The school whose middle is nearest to p, within r; null if there is none. prey: of small fish.
static func nearest(p: Vector3, r: float, prey := false) -> FishSchool:
	var best: FishSchool = null
	for s in all:
		var d := s._center.distance_to(p)
		if d < r and not (prey and s._nose > 0.22):
			r = d
			best = s
	return best


func middle() -> Vector3:
	return _center


## For the tests: what its fish are at, and where the nearest one to p is.
func doing(p: Vector3) -> String:
	var asleep := 0
	var down := 0
	var up := 0
	var high := 0.0
	var next := _at[0]
	for i in count:
		if _left[i] > 1000.0:
			asleep += 1
		elif _left[i] > 0.0:
			down += 1
		up += int(not _fly.is_empty() and _fly[i] > 0.0)
		high += (_at[i].y - _ground(_at[i].x, _at[i].z)) / count
		if _at[i].distance_squared_to(p) < next.distance_squared_to(p):
			next = _at[i]
	return "%d fish: %d asleep, %d down at the rocks, %d leaping; %.1f m over the ground; middle %s, nearest %s" % [count, asleep, down, up, high, _center.snappedf(0.1), next.snappedf(0.1)]


func _between(v: Vector2) -> float:
	return _rng.randf_range(v.x, v.y)


## The height of the seabed under a point, with the lava crust round the opening of a cave.
func _ground(x: float, z: float) -> float:
	return Terrain.height_fast(x, z) + (Caves.crust(x, z) if _by_cave else 0.0)


## So high its middle is, `over` the ground, under the waves.
func _height(x: float, z: float, over: float) -> float:
	var g := _ground(x, z)
	if _open != Vector2.ZERO:
		return clampf(-over, g + 1.5 + _spread.y, Water.lowest_surface() - 0.7 - _spread.y * 0.6)
	if _whirls:
		for k in 6:            # the wheel does not touch the slope either
			g = maxf(g, _ground(x + _spread.x * cos(k * TAU / 6.0), z + _spread.x * sin(k * TAU / 6.0)))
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
		var out := smoothstep(0.35, 0.9, SeaCreature._night())
		if _whirls and out > 0.12:
			_patrol()
		for i in count:
			var p := _in_band(i) if _whirls and _off(i, out) else _center + _rest_of(i)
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


## Where fish i belongs, from the middle of the school.
func _rest_of(i: int) -> Vector3:
	var s := _slot[i]
	if _ranges:
		return _heading() * s
	if not _whirls:
		return s * float(habit[4])
	var a := s.z + _clock * _whirl / s.x
	var bow := _bow(s.y)
	return Vector3(cos(a) * s.x + bow.x, s.y, sin(a) * s.x + bow.y)


## How far the middle of the tower lies to the side at this height: it sways and bends in the current.
func _bow(y: float) -> Vector2:
	if not _tower:
		return Vector2.ZERO
	return Vector2(0.55 * sin(0.42 * y + 0.045 * _clock) - 0.030 * y * absf(y) * _aim.x, 0.55 * cos(0.36 * y - 0.038 * _clock) - 0.030 * y * absf(y) * _aim.z)


## Whether fish i of the tower goes round just now: the change runs down through it from the top.
func _goes_round(i: int) -> bool:
	return not _tower or (_rounds if _clock - _since > 5.0 * (1.0 - _slot[i].y / _spread.y) + 0.5 * _own[i] else not _rounds)


## To the right of the way the tunas go, up, and back along it.
func _heading() -> Basis:
	var f := Vector3(_aim.x, 0.0, _aim.z).normalized()
	return Basis(f.cross(Vector3.UP), Vector3.UP, -f)


## Whether a trevally has left the wheel to hunt, as dark as it is; they do one after the other.
func _off(i: int, out: float) -> bool:
	return out > 0.12 + 0.1 * _own[i]


## ...and where the bands of them should be by now: each goes round on a beat of its own over the reef.
func _patrol() -> void:
	var n := (count + BAND - 1) / BAND
	_beat.resize(n)
	_course.resize(n)
	for g in n:
		# (those of the same round go the same way, and the rounds do not cross)
		var way := 1.0 if g % 5 % 2 == 0 else -1.0
		var r := 7.0 + 3.2 * (g % 5)
		var a := g * 2.4 + _clock * 0.95 / r * way
		r *= 1.0 + 0.10 * sin(3.0 * a + g % 5)
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r * 0.8)
		if _ground(_center.x + p.x, _center.z + p.z) > -4.0:
			p *= 0.4                  # not into the shallows
		p += _center
		p.y = _ground(p.x, p.z) + 1.2 + 1.1 * (g % 4)
		p = WorldDecor.push_out_of_rocks(p, 0.7)
		if _by_landmark:
			p = Seabed.out_of_landmarks(p, 0.8)
		p.y = minf(p.y, Water.lowest_surface() - 0.8)
		_beat[g] = p
		_course[g] = Vector3(-sin(a), 0.0, cos(a) * 0.8) * way


## The place of fish i in its band.
func _in_band(i: int) -> Vector3:
	var g := i / BAND
	var k := i % BAND
	var on := _course[g]
	return _beat[g] - on * 1.05 * k + Vector3(on.z, 0.0, -on.x) * 0.55 * (k % 2) + Vector3.UP * 0.25 * sin(_own[i] * 3.0 + 0.3 * _clock)


## The middle of the school goes from place to place about its anchor, over water deep enough,
## and stays a while at each.
func _lead(dt: float, space: PhysicsDirectSpaceState3D) -> void:
	_clock += dt
	_stay -= dt
	_alarm = maxf(_alarm - 0.25 * dt, 0.0)
	var out := smoothstep(0.35, 0.9, SeaCreature._night())
	if _tower:
		_spell -= dt
		if _spell <= 0.0:
			_spell = _rng.randf_range(45.0, 110.0)
			_rounds = not _rounds
			_since = _clock
	if _ranges:
		_range(dt, out)
	elif _prowls:
		_prowl(dt)
	elif _moving:
		if Vector2(_goal.x - _center.x, _goal.z - _center.z).length() < 0.7 or _stay < -40.0:
			_moving = false
			_stay = _between(habit[2])
			if _grazes:
				_over = _between(habit[3])
	elif _stay <= 0.0 and (out < 0.5 or int(habit[6]) == SCATTER):
		_goal = _next_place()
		_over = _between(habit[3] if _open == Vector2.ZERO else _open) if not _grazes else _rng.randf_range(1.3, 3.0)
		_moving = true
		_stay = 0.0
	if not _prowls and not _ranges:
		var to := Vector3(_goal.x - _center.x, 0.0, _goal.z - _center.z)
		_cvel = _cvel.lerp(to.limit_length(1.0) * float(habit[0]) * (1.0 + 1.4 * _alarm) if _moving else Vector3.ZERO, 1.0 - exp(-0.8 * dt))
	var next := _center + _cvel * dt
	if _ground(next.x, next.z) > _shoal + 0.6:
		next = _center
		_cvel = Vector3.ZERO
		_moving = false
		_stay = 2.0
	var low := 1.0 if not _prowls and _open == Vector2.ZERO else _over        # (metres over the ground at night)
	next.y = move_toward(_center.y, _height(next.x, next.z, lerpf(_over, low, out)), (0.3 + float(habit[0]) * (1.0 if not _prowls else 0.2) + (1.2 if _past or _prey else 0.0)) * dt)
	next.y = maxf(next.y, _ground(next.x, next.z) + 0.6)
	next = WorldDecor.push_out_of_rocks(next, 0.7 if not _whirls else _spread.x + 0.5)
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


## Another place about its anchor: rather one with rocks, whose algae they feed on, or, for
## mullets, with sand in little water.
func _next_place() -> Vector3:
	var best := anchor
	var most := -INF
	for i in 8:
		var q := anchor + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf()) * _roam
		var g := _ground(q.x, q.z)
		if g > _shoal:
			continue
		var score := _rng.randf() + 0.5 * minf(q.distance_to(_center) / maxf(_roam, 1.0), 1.0)
		if _grazes:
			score -= 1.6 * Terrain.lava_field(q.x, q.z) + 0.25 * maxf(0.0, -g - 3.0) + (0.6 if WorldDecor.near_obstacles(q, 1.0) else 0.0)
		elif _prowls:
			score += 0.5 * _cvel.normalized().dot((q - _center).normalized())        # rather on than back
		else:
			if WorldDecor.near_obstacles(q, 1.5):
				score += 1.0
			score += 0.8 * Terrain.lava_field(q.x, q.z)
		if score > most:
			most = score
			best = q
	return best


## The black jacks never stop: on from place to place, in wide turns; and when there is a quiet
## diver near they come and go round him once or twice, until they have seen enough.
func _prowl(dt: float) -> void:
	var pl: Player = Game.instance.player if Game.instance else null
	var on := Vector3(_cvel.x, 0.0, _cvel.z).normalized() if _cvel.length() > 0.05 else Vector3(_aim.x, 0.0, _aim.z).normalized()
	var to := Vector3(_goal.x - _center.x, 0.0, _goal.z - _center.z)
	var off := _center - pl.global_position if pl else Vector3.INF
	var calm := pl != null and pl.submersion > 0.5 and pl.velocity.length() < 2.4 and pl.global_position.y < _shoal * 0.45
	_look -= dt
	if _look > 0.0:
		off.y = 0.0
		var r := maxf(off.length(), 0.1)
		if not calm or r > 24.0:
			_look = 0.0
		to = off.cross(Vector3.UP) / r * _round - off / r * clampf((r - 3.6) * 0.4, -1.0, 1.3)
		_over = maxf(pl.global_position.y + 0.3 - _ground(_center.x, _center.z), 1.2)
		if _look <= 0.0:
			_goal = _center + off / r * _roam * 0.7                # and away
			_over = _between(habit[3])
	elif _look < LOOK_AGAIN and calm and off.length() < 18.0:
		_look = _rng.randf_range(16.0, 28.0)
		_round = 1.0 if on.dot(off.cross(Vector3.UP)) > 0.0 else -1.0
	elif to.length() < 2.5 or _stay < -60.0:
		_goal = _next_place()
		_over = _between(habit[3])
		_stay = 0.0
	var brisk := 0.55
	var ahead := _center + on * 4.0
	if _ground(ahead.x, ahead.z) > _shoal:
		to = anchor - _center
		to.y = 0.0
		brisk = 1.4
	_moving = true
	_cvel = on.rotated(Vector3.UP, clampf(on.signed_angle_to(to, Vector3.UP), -brisk * dt, brisk * dt)) * float(habit[0])


## The tunas never stop either: from place to place over the deep, far apart, in wide turns; and by
## day, now and then, at a shoal of small fish, deeper than it and up through it, two or three times.
func _range(dt: float, out: float) -> void:
	var on := Vector3(_cvel.x, 0.0, _cvel.z).normalized() if _cvel.length() > 0.05 else Vector3(_aim.x, 0.0, _aim.z).normalized()
	var to := Vector3(_goal.x - _center.x, 0.0, _goal.z - _center.z)
	var pace: float = habit[0]
	var brisk := 0.32
	_raid_t -= dt
	if _prey and (not is_instance_valid(_prey) or _runs <= 0 or out > 0.4 or _raid_t < -90.0):
		_prey = null
		_past = false
		_runs = 0
		_raid_t = _rng.randf_range(50.0, 130.0)
		_goal = _next_place()
		_over = _between(_open)
	elif _prey:
		var at := _prey._center - _center
		at.y = 0.0
		var d := at.length()
		_prey.hunted()
		if _past:
			# through it, and on; then round again
			to = on
			pace = lerpf(RAID, 2.6, smoothstep(6.0, 18.0, d))
			if d > 20.0:
				_past = false
				_runs -= 1
				_over = minf(-_prey._center.y + 5.0, -_ground(_center.x, _center.z) - 3.0)
		else:
			to = at
			brisk = 0.85
			pace = lerpf(RAID, 2.4, smoothstep(12.0, 26.0, d))
			_over = minf(-_prey._center.y + 5.0 * smoothstep(4.0, 14.0, d), -_ground(_center.x, _center.z) - 3.0)
			_past = d < 2.5 or (d < 9.0 and at.dot(on) < 0.0)
	elif _raid_t <= 0.0:
		_raid_t = 12.0
		if out < 0.1:
			var near := 75.0
			for s in all:
				var d := s._center.distance_to(_center)
				if d < near and s._nose < 0.22 and s._center.y > -17.0 and _ground(s._center.x, s._center.z) < minf(_shoal, s._center.y - 6.0):
					near = d
					_prey = s
			_runs = _rng.randi_range(2, 4)
	elif to.length() < 9.0 or _stay < -120.0:
		_goal = _next_place()
		_over = _between(_open)
		_stay = 0.0
	var ahead := _center + on * 13.0
	if _ground(ahead.x, ahead.z) > _shoal:
		# over the edge of the deep they turn back
		to = anchor - _center
		to.y = 0.0
		brisk = 0.9
		_past = false
	_moving = true
	_swift = move_toward(_swift, pace, 2.6 * dt)
	_cvel = on.rotated(Vector3.UP, clampf(on.signed_angle_to(to, Vector3.UP), -brisk * dt, brisk * dt)) * _swift


## Every fish: to its place in the school, or to the rocks to feed or to sleep; out of the way
## of whoever comes; never through a face of rock.
func _swim(dt: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	_step += 1
	var out := smoothstep(0.35, 0.9, SeaCreature._night())
	var sleeper := int(habit[6]) == SLEEP
	var loose := lerpf(habit[4], 1.0 if sleeper else (2.7 if not _ranges else 1.5), out) * lerpf(1.0, 0.62, _alarm)
	var flat := lerpf(habit[4], 0.6 if sleeper or _open != Vector2.ZERO else 0.4, out) * lerpf(1.0, 1.15, _alarm)
	var top := 0.5 + 1.3 * (maxf(float(habit[0]), 0.7 * _alarm) if not _ranges else _swift)
	var ranks := _heading() if _ranges else Basis()
	var share: float = habit[5]
	var feeding := space != null and share > 0.0 and not _moving and out < 0.3
	var hungry := dt * share / (7.5 * (1.0 - share)) if feeding else 0.0
	var to_bed := sleeper and space != null and out > 0.4
	var darts := _darts.x > 0.0 and out < 0.4
	var low := Water.lowest_surface() - 0.45
	var asks := 3                     # rays for places at the rocks, this time
	var every := clampi(roundi(0.2 / maxf(dt, 0.001)), 1, 4 if _feasts else 6)         # steps from one look ahead to the next
	# whom they give way to: from where to where it is, and how far they keep from it
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var r := PackedFloat32Array()
	var host: SeaCreature = null
	var feast := _feasts and out < 0.5 and space != null and ReefLife.fresh(_center, 16.0)
	if space:
		if _feasts:
			_spawn(dt, out)
		var reach := _reach * loose + 3.0 if not (_whirls and out > 0.1) else 26.0
		if pl and pl.global_position.distance_to(_center) < reach + 4.0:
			a.append(pl.global_position + Vector3.DOWN * 0.4)
			b.append(pl.global_position + Vector3.UP * 0.5)
			r.append((_shy + 0.45 * minf(pl.velocity.length(), 4.0)) * lerpf(1.0, 0.7, out) * (0.5 if feast else 1.0))
		_big_t -= dt
		if _big_t <= 0.0:
			_big_t = 0.5
			_big.clear()
			for c in SeaCreature.about():
				if c._mood != SeaCreature.ASHORE and c.nearest_to(_center).distance_to(_center) < reach + 6.0 and not c.unheeded():
					_big.append(c)
		for c in _big:
			if _cleans and c._mood == SeaCreature.CLEAN and c.vel.length() < 0.9 and c.global_position.distance_to(_center) < 8.0:
				host = c                     # it has come to be cleaned
				continue
			var line := c._lines(c.global_position)
			a.append(line[0])
			b.append(line[1])
			r.append((float(GIVE_WAY[c.kind]) + 0.3 * minf(c.vel.length(), 4.0)) * c.size)
		for s in raiders:                     # tunas that go through it
			if s != self and s.visible and s._center.distance_to(_center) < reach + s._reach:
				for k in s.count:
					var q := s._at[k]
					if r.size() < 12 and q.distance_to(_center) < reach + 1.5:
						a.append(q)
						b.append(q + s._go[k] * 0.22)
						r.append(0.8 + 0.25 * s._go[k].length())
		for f in ReefFish.driving:            # a damselfish that clears its lawn
			if f._p.distance_to(_center) < reach:
				a.append(f._p)
				b.append(f._p)
				r.append(0.8)
	var ease := 1.0 - exp(-2.4 * dt)
	var hurry := 1.0 - exp(-8.0 * dt)
	var turn := minf(1.0, 4.5 * dt)
	var stir := 0.0
	# the wheel rises and sinks as it goes round, and leans one way and then another
	var wave := Vector2.from_angle(0.23 * _clock) * 0.32
	var lean := Vector2.from_angle(0.05 * _clock) * 0.09
	var swell := 1.0 + 0.05 * sin(0.17 * _clock)
	if _whirls and out > 0.12:
		_patrol()
	if _grazes and space:
		_stir(dt, pl)
		if out < 0.4:
			_leap_now(dt, space)
	for i in count:
		if (_grazes or _ranges) and _fly[i] > 0.0:
			_aloft(i, dt)
			continue
		var up := Vector3.UP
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
				if _grazes:
					# a mouthful of sand, and it lifts its head to sift it
					face += Vector3.UP * 0.42 * maxf(0.0, sin(1.9 * _clock + own))
					_plough(i, dt)
				elif _left[i] < 1000.0:
					want += face * 0.16 * sin(_clock * 6.0 + own)      # it bites, and bites again
			elif d > 0.6:
				ahead = true
			if (_moving if _left[i] < 1000.0 else out < 0.25):
				_left[i] = 0.0
		elif host and out < 0.4:
			# up to it, each to its own place on it, to peck at the skin there
			var skin := host.spot(own, _clock, p)
			face = (-skin.basis.y * 0.8 - host.global_transform.basis.z * 0.6).normalized()
			var off := skin.origin + skin.basis.y * 0.04 - face * _nose - p
			off += skin.basis.y * minf(0.45 * maxf(off.length() - 0.25, 0.0), 0.5)          # (round it, not through it)
			want = host.vel + off * 1.5 + (face * 0.14 * sin(_clock * 5.0 + own) if off.length() < 0.3 else Vector3.ZERO) + host.way_out(p + _face[i] * _nose) * 8.0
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
		elif _whirls and _off(i, out):
			ahead = true
			want = (_in_band(i) - p) * 0.9
			if _wall[i] != Vector3.ZERO:
				want.y += 1.4                          # over what stands in its way
			limit = 1.7
			var k := 0.05 * _clock + (i / BAND) * 0.37
			if k - floorf(k) < 0.05:
				want += v.normalized() * 2.0           # at something they have seen
				quick = hurry
				limit = 3.2
		elif _whirls:
			# round on its ring, faster when it lags behind its place there
			ahead = true
			var s := _slot[i]
			var o := p - _center
			if _tower:
				var bow := _bow(s.y)
				o.x -= bow.x
				o.z -= bow.y
			var far := maxf(sqrt(o.x * o.x + o.z * o.z), 0.05)
			o.x /= far
			o.z /= far
			var a_ := s.z + _clock * _whirl / s.x
			var at := Vector2(cos(a_), sin(a_))
			var lag := clampf(1.2 * (at.y * o.x - at.x * o.z), -1.0, 1.0)
			if at.x * o.x + at.y * o.z < 0.0:
				lag = signf(lag)
			var on := _whirl * (1.0 + 0.35 * lag)
			if not _goes_round(i):
				# it hangs where it is, its head up the current
				on = 0.10 * sin(0.37 * _clock + own)
				ahead = false
			var in_ := clampf(1.1 * (s.x * swell + 0.10 * sin(0.41 * _clock + own) - far), -0.7, 0.7)
			var y := s.y + 2.0 * o.x * o.z * wave.x - (o.x * o.x - o.z * o.z) * wave.y + far * (o.x * lean.x + o.z * lean.y)
			want = _cvel + Vector3(o.x * in_ - o.z * on, clampf(0.9 * (y - o.y), -0.45, 0.45), o.z * in_ + o.x * on)
			up = Vector3(-0.20 * o.x, 1.0, -0.20 * o.z)          # it leans into the round
		else:
			var o := _slot[i] if not _ranges else ranks * _slot[i]
			var to := _center - p
			to.x += o.x * loose + 0.22 * sin(_clock * 0.61 + own)
			to.y += o.y * flat + 0.13 * sin(_clock * 0.47 + own * 1.7)
			to.z += o.z * loose + 0.22 * sin(_clock * 0.53 + own * 1.3)
			want = _cvel + to * 0.9
			if out > 0.5 and not sleeper:
				face = Vector3(sin(own * 5.0 + _clock * 0.11), 0.0, cos(own * 5.0 + _clock * 0.11))
			ahead = v.length_squared() > 0.035
			if _past and p.y > -5.5 and _prey and _rng.randf() < 0.35 * dt and p.distance_to(_prey._center) < 8.0:
				_leap(i, v, true, space)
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
					if _grazes and r[k] > 2.6 and p.y > -2.4 and _rng.randf() < 3.0 * dt:
						_leap(i, off, true, space)
		var l := want.length()
		if l > limit:
			want *= limit / l
		v = v.lerp(want, quick)
		if space and not down and (i + _step) % every == 0 and l > 0.02:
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
		if g > low + 0.15 and _ground(p.x, p.z) > _ground(was.x, was.z):
			# no farther up a beach than where the trough of a wave still covers it
			var n := Terrain.normal_fast(p.x, p.z)
			var shore := -Vector3(n.x, 0.0, n.z).normalized()
			v -= shore * maxf(v.dot(shore), 0.0)
			p = Vector3(was.x, p.y, was.z) - shore * 0.4 * dt
			g = _ground(p.x, p.z) + (0.05 if down else 0.3)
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
			multimesh.set_instance_transform(i - _blue, Transform3D(Basis.looking_at(_face[i], up), p))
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
	if _grazes:
		if n.y < 0.85 or at.y > ground + 0.08 or Terrain.lava_field(at.x, at.z) > 0.35 or WorldDecor.is_blocked(at.x, at.z, 0.35, at.y):
			return       # it wants sand, and room on it
		along = _aim.rotated(Vector3.UP, _rng.randf_range(-0.9, 0.9)).slide(n).normalized()
		_pose[i] = (along * 0.91 - n * 0.41).normalized()
		_spot[i] = at + n * 0.02 - _pose[i] * _nose
		_left[i] = _rng.randf_range(4.0, 10.0)
		_wall[i] = n
		_back[i] = n.dot(at) + 0.02
		return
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


# ----------------------------------------------------------------- the mullets

## Fish i, its nose in the sand, goes on over it, a hand's breadth at a time.
func _plough(i: int, dt: float) -> void:
	var at := _spot[i]
	var on := at + Vector3(_pose[i].x, 0.0, _pose[i].z) * 0.10 * dt
	var nose := on + _pose[i] * (_nose + 0.12)
	if WorldDecor.is_blocked(nose.x, nose.z, 0.12, nose.y):
		_left[i] = 0.0
		return
	on.y += _ground(on.x, on.z) - _ground(at.x, at.z)
	_spot[i] = on


## The sand that one of those near the diver blows out.
func _stir(dt: float, pl: Player) -> void:
	_puff_t -= dt
	if _puff_t > 0.0 or pl == null:
		return
	_puff_t = _rng.randf_range(0.15, 0.6)
	var i := _rng.randi() % count
	if _left[i] <= 0.0 or _at[i].distance_to(_spot[i]) > 0.2 or _at[i].distance_to(pl.global_position) > 14.0:
		return
	if _puffs.size() < 4:
		_puffs.append(AssetFactory.silt_puff(0.5, Color(0.86, 0.82, 0.70, 0.34)))
		add_child(_puffs.back())
	else:
		_puffs.append(_puffs.pop_front())
	_puffs.back().global_position = _at[i] + _pose[i] * _nose
	_puffs.back().restart()


## Now and then, by day, one of them goes up to leap, and perhaps the same one again.
func _leap_now(dt: float, space: PhysicsDirectSpaceState3D) -> void:
	_leap_t -= dt
	if _leap_t > 0.0:
		return
	var i := _again if _again >= 0 else _rng.randi() % count
	_again = -1
	var off := _leap(i, _face[i], false, space)
	_leap_t = _rng.randf_range(5.0, 14.0) if off else 0.6
	if off and _rng.randf() < 0.4:
		_again = i
		_leap_t = _rng.randf_range(3.2, 4.2)


## Fish i sets out to leap that way, when there is water enough where it comes down and nothing on
## its way. hasty: from danger, upright and far, and in again head first; else it is to breathe:
## slowly, not high, and it falls on its side.
func _leap(i: int, way: Vector3, hasty: bool, space: PhysicsDirectSpaceState3D) -> bool:
	var p := _at[i]
	way.y = 0.0
	var top := Water.wave_height(p.x, p.z)
	if _fly[i] > 0.0 or space == null or way.length() < 0.05 or top - p.y > (2.4 if hasty and not _ranges else 5.5):
		return false
	var go := way.normalized() * (_rng.randf_range(2.3, 3.2) if hasty else _rng.randf_range(0.9, 1.4))
	go.y = _rng.randf_range(2.9, 3.9) if hasty else _rng.randf_range(2.2, 2.8)
	if _ranges:
		go = way.normalized() * _rng.randf_range(3.6, 5.2) + Vector3.UP * _rng.randf_range(4.0, 6.2)
	var out := p + go * ((top - p.y) / go.y)
	var t := go.y / 9.8
	var high := out + Vector3(go.x, 0.5 * go.y, go.z) * t
	var back := out + Vector3(go.x, 0.0, go.z) * 2.0 * t
	if _ground(out.x, out.z) > -1.0 or _ground(back.x, back.z) > -1.3:
		return false
	if not _clear(p, high, space) or not _clear(high, back + Vector3.DOWN * 0.5, space):
		return false
	var pl: Player = Game.instance.player if Game.instance else null
	if pl and Geometry3D.get_closest_point_to_segment(pl.global_position, out, back).distance_to(pl.global_position) < 1.4:
		return false
	_fly[i] = 1.0
	_jump[i] = go
	_left[i] = 0.0
	return true


## One that leaps: up through the water, over it in an arc, and down again.
func _aloft(i: int, dt: float) -> void:
	var p := _at[i]
	var v := _go[i]
	var go := _jump[i]
	var flat := Vector3(go.x, 0.0, go.z)
	var hasty := flat.length() > 2.0
	flat = flat.normalized()
	var side := 0.0 if hasty else (1.55 if _own[i] > PI else -1.55)       # how far it rolls over
	var top := Water.wave_height(p.x, p.z)
	var face := v
	var roll := 0.0
	if _fly[i] < 2.0:
		v = v.lerp(go, 1.0 - exp(-(7.0 if hasty else 3.0) * dt))
		p += v * dt
		face = v
		_fly[i] += 0.25 * dt
		if p.y > top:
			v = go
			_fly[i] = 2.0
			_splash(p, 0.9 if _ranges else (0.42 if hasty else 0.34))
		elif _fly[i] >= 2.0:
			_fly[i] = 0.0            # (four seconds, and it is not there yet)
	elif _fly[i] < 3.0:
		v.y -= 9.8 * dt
		p += v * dt
		var k := clampf((go.y - v.y) / (2.0 * go.y), 0.0, 1.0)          # 0: just out .. 1: back again
		face = v if hasty else flat * cos(lerpf(0.95, 0.05, k)) + Vector3.UP * sin(lerpf(0.95, 0.05, k))
		roll = side * smoothstep(0.10, 0.90, k)
		if v.y < 0.0 and p.y < top:
			_fly[i] = 3.0
			_splash(Vector3(p.x, top, p.z), 1.0 if _ranges else (0.5 if hasty else 0.85))
			v = Vector3(v.x, 0.5 * v.y, v.z) * (0.7 if hasty else 0.4)
	else:
		# it is itself again, and off
		_fly[i] += dt / 0.7
		v = v.lerp(flat * 0.8 + Vector3.DOWN * 0.5, 1.0 - exp(-3.0 * dt))
		p += v * dt
		p.y = minf(p.y, top - 0.05)
		face = v
		roll = side * (1.0 - smoothstep(3.0, 4.0, _fly[i]))
		if _fly[i] >= 4.0:
			_fly[i] = 0.0
	p.y = maxf(p.y, _ground(p.x, p.z) + 0.2)
	_at[i] = p
	_go[i] = v
	_wall[i] = Vector3.ZERO
	_face[i] = _face[i].lerp(face.normalized(), 1.0 - exp(-14.0 * dt)).normalized()
	multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(_face[i], Vector3.UP.rotated(flat, roll)), p))


func _splash(at: Vector3, hard: float) -> void:
	AssetFactory.throw_drops(self, _drops, at, hard)
