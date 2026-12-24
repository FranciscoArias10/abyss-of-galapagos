class_name ReefFish
extends MeshInstance3D
## A fish that lives by itself, or with a few of its kind, about a rock of its own. ReefLife
## places them and lets them live. Each has the day of the real one in Galápagos:
## - the giant damselfish keeps a lawn of algae on its rock, crops it, and drives off whoever
##   comes near: other fish, whole shoals, a diver;
## - the Mexican hogfish, a male and his females, rove over the bottom and nose for crabs and
##   brittle stars in a puff of sand; they come to look at a diver, and are there at once when
##   he opens an urchin or a clam (ReefLife.crumbs); by turns they go up to a giant sunfish that
##   hangs over their rocks, and clean it;
## - the guineafowl puffer rows about slowly, nips at the corals and, when there is no getting
##   away, fills itself with water;
## - the trumpetfish hangs head down beside a sea fan or drifts along like a stick, rides over
##   the back of a larger fish to get near its prey, and darts;
## - the coral hawkfish has nothing in it to hold it up: it sits on a coral or a rock, propped
##   on its breast fins, darts at what drifts by and hops from perch to perch;
## - the spotted boxfish, a male and his females, row along like little boxes and pick at the
##   rock; when the light goes he takes one of them up, side by side, to spawn;
## - the porcupinefish hangs under a ledge by day; at night it goes about alone, cracks shells
##   and urchins, and stands its spines up when it fills itself with water;
## - the fanged blenny keeps a nook in the shallowest rocks, where the swell breaks: it scrapes the
##   algae off the stone about it, darts at whoever comes too near and is back in its nook, its
##   head outside, when the diver comes;
## - the scorpionfish lies among the growths, one more stone, and sucks in what passes its mouth.
##   When somebody is upon it, it shows the white spots behind its breast fins and stands up the
##   spines of its back, which sting;
## - the lizardfish sits on the sand by the rocks, its head up on its belly fins, or lies in it up
##   to its eyes, and shoots up at small fish.
## At night the others lie low by the rocks. No part of them goes through rock, coral, the
## ground or the diver.

const KINDS := {
	# its pace m/s, the most it can do, how quickly it turns (1/s), metres over the rock [min,
	# max], metres it keeps from the diver, half its width (m), beat of its fins (radians/s)
	"damselfish": [0.36, 2.3, 5.0, Vector2(0.22, 0.75), 0.75, 0.024, 9.0],
	"hogfish": [0.48, 2.0, 3.0, Vector2(0.35, 1.3), 0.90, 0.022, 9.0],
	"hogfish_male": [0.48, 2.2, 2.2, Vector2(0.55, 1.6), 1.05, 0.038, 6.5],
	"puffer": [0.17, 0.75, 2.0, Vector2(0.25, 0.8), 0.95, 0.048, 10.0],
	"trumpetfish": [0.15, 1.3, 1.5, Vector2(0.5, 1.4), 1.15, 0.017, 5.0],
	"hawkfish": [0.35, 2.0, 6.0, Vector2(0.10, 0.30), 0.50, 0.012, 9.0],
	"boxfish": [0.15, 0.80, 1.9, Vector2(0.20, 0.80), 0.95, 0.030, 13.0],
	"boxfish_male": [0.17, 0.85, 1.9, Vector2(0.25, 0.90), 1.00, 0.030, 13.0],
	"porcupinefish": [0.24, 0.95, 1.5, Vector2(0.40, 1.20), 1.00, 0.070, 6.5],
	"blenny": [0.30, 1.9, 6.0, Vector2(0.08, 0.25), 0.80, 0.010, 10.0],
	"scorpionfish": [0.30, 1.5, 4.0, Vector2(0.10, 0.30), 0.46, 0.034, 6.0],
	"lizardfish": [0.35, 2.4, 6.0, Vector2(0.08, 0.25), 0.65, 0.011, 10.0],
}
## Those with nothing in them to hold them up: they sit, propped on their fins, and go from seat
## to seat in hops (_perched). Of each: how high its middle is over the stone (m), how far its head
## is raised and its back bent up (radians), how long it stays (s), how far it hops (m), how fast
## at leisure and in a fright (m/s), how it bends to one side, metres to the next of its kind
const SITS := {
	"hawkfish": [0.017, 0.22, 0.0, Vector2(4.0, 16.0), 2.2, 1.1, 1.5, 0.22, 0.22],
	"blenny": [0.018, 0.10, 0.0, Vector2(2.0, 7.0), 0.9, 0.9, 1.8, 0.45, 0.40],
	"scorpionfish": [0.042, 0.02, 0.0, Vector2(60.0, 180.0), 2.4, 0.7, 1.4, 0.16, 1.20],
	"lizardfish": [0.0190, 0.15, 0.16, Vector2(9.0, 35.0), 2.5, 1.0, 2.3, 0.14, 0.90],
}
const IN_SAND := Vector2(0.0415, 0.34)         # how deep a lizardfish sinks into it (m), and how it holds its head there (radians): out, up to its eyes
const TOUCH := 0.46          # so near to his middle line the diver touches a scorpionfish (m)
const STING := 8.0
const STONES: Array[Vector3] = [Vector3(1.0, 1.0, 1.0), Vector3(1.28, 1.08, 1.06), Vector3(0.66, 0.94, 0.54), Vector3(0.84, 1.02, 1.00)]     # wine, pink, green, grey: a scorpionfish is of the colours of its place
const SIZES := {"damselfish": Vector2(0.72, 1.10), "hogfish": Vector2(0.75, 1.10), "hogfish_male": Vector2(0.88, 1.12), "puffer": Vector2(0.80, 1.15), "trumpetfish": Vector2(0.80, 1.15),
	"hawkfish": Vector2(0.78, 1.12), "boxfish": Vector2(0.82, 1.08), "boxfish_male": Vector2(0.95, 1.15), "porcupinefish": Vector2(0.85, 1.25),
	"blenny": Vector2(0.80, 1.25), "scorpionfish": Vector2(0.80, 1.22), "lizardfish": Vector2(0.70, 1.02)}
const SEEN := 44.0           # metres from which they are there at all; the small ones, from less
const SEEN_FROM := {"hawkfish": 17.0, "boxfish": 28.0, "boxfish_male": 28.0, "blenny": 16.0, "scorpionfish": 26.0, "lizardfish": 19.0}
const STIFF := ["puffer", "boxfish", "boxfish_male", "porcupinefish"]       # their bodies do not bend
enum {ROAM, STAY, FEED, CHASE, VISIT, HANG, SHADOW, PUFF, FLEE, SLEEP, SIT, HOP, COURT}
const MOODS := ["roam", "stay", "feed", "chase", "visit", "hang", "shadow", "puff", "flee", "sleep", "sit", "hop", "court"]

static var _darks := {}      # model -> the dark under it (_dark_under)
static var driving: Array[ReefFish] = []     # whom the schools make way for just now: damselfish that clear their lawns, lizardfish

var kind := "damselfish"
var home := Vector3.ZERO     # in open water over its rock
var room := 2.0              # how far from there it goes (m)
var size := 1.0
var pack: Array[ReefFish] = []               # the family of a hogfish or a boxfish, the male first
var perches: Array[Vector4] = []             # what a trumpetfish hangs beside: its foot, and how tall it is; the corals of a hawkfish
var bed: Array[Vector3] = []                 # under the ledge of a porcupinefish: its place, the way out, the open water before it
var life: ReefLife
var vel := Vector3.ZERO

var _rng := RandomNumberGenerator.new()
var _own := 0.0              # 0..1: no two of them do a thing at the same time
var _cfg: Array
var _p := Vector3.ZERO
var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _nose := 0.15            # from its middle to its snout, its tail, the lowest of it (m)
var _tail := 0.15
var _belly := 0.05
var _mood := ROAM
var _mood_t := 0.0
var _clock := 0.0
var _idle_t := 0.0
var _phase := 0.0
var _aim := Vector3.ZERO     # where it is going
var _spot := Vector3.ZERO    # its place at the rocks, and the way it points there
var _pose := Vector3.FORWARD
var _face := Vector3.ZERO    # what it looks at, when that is not where it goes
var _quick := 2.4            # how quickly it changes its way (1/s)
var _look_t := 0.0
var _near: Array[ReefFish] = []
var _big: SeaCreature        # a large animal close by
var _cleaned: SeaCreature    # and one that it goes up to, to clean it
var _foe: ReefFish           # who is on its lawn, or whom it shadows; null: the diver, or _foe_at
var _foe_at := Vector3.INF   # (one of a shoal)
var _darts := 0              # how often it has gone at this diver
var _calm := 0.0             # seconds until it does so again
var _feel := 0
var _held := 0.0             # how long there has been no room to turn
var _round := 0.0            # it turns the long way round, to this side
var _low := -INF             # the rock or the ground under it
var _curl := Vector2.ZERO
var _puffed := 0.0
var _side := 1.0
var _bite := 0.0
var _sit: Array              # its SITS, if it is one of those
var _lean := 0.0             # how far over it sits, on a slope
var _up := Vector3.UP        # the way the stone faces there, and how it lies flat on it
var _flat := Vector3.FORWARD
var _nook: Array[Vector3] = []               # of a blenny: its place, how it points there, _up, (_lean, 0, 0)
var _peck := 0.0             # a blenny: how long it still scrapes at the stone, and how far it bends down to it (radians)
var _dip := 0.0
var _show := 0.0             # a scorpionfish: how far it has spread its fins and its spines
var _dig := false            # a lizardfish: whether it is in the sand, and how deep (0..1)
var _sunk := 0.0
var _raiding := false        # it is one of `driving` until it sits again
var _shade: Decal            # the dark under the belly of one that sits
var _dark_size := Vector2.ZERO                # and how wide and long it is (m)
var _from := Vector3.ZERO    # a hop: where it began, over what, and how long it takes (s)
var _via := Vector3.ZERO
var _span := 1.0
var _cut := false            # it has thought better of it, and turns back at once
var _wed := 0                # how often he has spawned this evening
var _seen := SEEN
var _gone := 0               # when it was last seen (ms)
var _ray := PhysicsRayQueryParameters3D.new()


func setup(species: String, model: String, at: Vector3, reach: float, seed_v: int) -> void:
	kind = species
	home = at
	room = reach
	_cfg = KINDS[kind]
	_sit = SITS.get(kind, [])
	_rng.seed = seed_v
	_own = _rng.randf()
	size = _rng.randf_range((SIZES[kind] as Vector2).x, (SIZES[kind] as Vector2).y)
	mesh = Fauna.mesh(model)
	var box := mesh.get_aabb()
	_nose = -box.position.z * size
	_tail = box.end.z * size
	_belly = -box.position.y * size
	top_level = true
	visible = false
	_seen = SEEN_FROM.get(kind, SEEN)
	visibility_range_end = _seen + 2.0
	_clock = _own * 100.0
	_yaw = _rng.randf() * TAU
	_side = 1.0 if _rng.randf() < 0.5 else -1.0
	_ray.collision_mask = 1 | 2 | WorldDecor.LIVING
	_ray.hit_back_faces = false
	var tint := Vector3.ONE * _rng.randf_range(0.90, 1.08)
	set_instance_shader_parameter("dye", tint * STONES[_rng.randi() % STONES.size()] if kind == "scorpionfish" else tint)
	if not _sit.is_empty():
		_lay_shade(model)


## So small a fish casts next to no shadow, and would seem to hang over what it sits on: the dark
## between the two of them, that goes as it rises.
func _lay_shade(model: String) -> void:
	layers = 4                       # (not on itself; layer 2 is the diver's body)
	var box := mesh.get_aabb()
	_dark_size = Vector2(box.size.x * 1.35 + 0.02, box.size.z * 1.14)
	if not _darks.has(model):
		_darks[model] = _dark_under(mesh, _sit, _dark_size)
	_shade = Decal.new()
	_shade.texture_albedo = _darks[model]
	_shade.cull_mask = 1
	_shade.size = Vector3(_dark_size.x, 0.10, _dark_size.y)
	_shade.position = Vector3(0.0, -float(_sit[0]), box.get_center().z)
	_shade.modulate = Color(1, 1, 1, 0.92)
	_shade.upper_fade = 0.6
	_shade.lower_fade = 0.9
	_shade.normal_fade = 0.2
	_shade.distance_fade_enabled = true
	_shade.distance_fade_begin = 9.0
	_shade.distance_fade_length = 3.0
	add_child(_shade)


## Its own shape seen from above as it sits: black where it touches the ground, the paler the
## higher it is over it, and soft round about.
static func _dark_under(m: Mesh, sit: Array, over: Vector2) -> Texture2D:
	const W := 19
	const H := 32
	var box := m.get_aabb()
	var bow := maxf(float(sit[2]), 0.001) / box.size.z
	var mid := box.get_center().z
	var dark := PackedFloat32Array()
	dark.resize(W * H)
	for p: Vector3 in m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var y := p.y + (1.0 / bow - p.y) * (1.0 - cos((p.z - mid) * bow))          # (its back bent up, its head raised)
		var deep := exp(-maxf(y + float(sit[0]) - p.z * float(sit[1]), 0.0) / 0.016)
		var i := clampi(int(((p.z - mid) / over.y + 0.5) * H - 0.5), 0, H - 2) * W + clampi(int((p.x / over.x + 0.5) * W), 0, W - 1)
		dark[i] = maxf(dark[i], deep)
		dark[i + W] = maxf(dark[i + W], deep)          # (its rings of points are wider apart than the rows)
	var soft := PackedByteArray()
	soft.resize(W * H * 2)                             # grey, alpha
	for i in W * H:
		var x := i % W
		var sum := 0.0
		for u in range(maxi(-2, -x), mini(2, W - 1 - x) + 1):
			for j: int in [i + u - W, i + u, i + u + W]:
				if j >= 0 and j < W * H:
					sum += dark[j] * (3.0 - absi(u)) / 27.0
		soft[i * 2 + 1] = int(255.0 * lerpf(sum, dark[i], 0.45))
	var img := Image.create_from_data(W, H, false, Image.FORMAT_LA8, soft)
	img.resize(W * 4, H * 4, Image.INTERPOLATE_CUBIC)
	img.convert(Image.FORMAT_RGBA8)
	return ImageTexture.create_from_image(img)


func _ready() -> void:
	add_to_group("reef_fish")


func _exit_tree() -> void:
	driving.erase(self)


# ----------------------------------------------------------------- for the tests (FaunaTest)

func spine() -> PackedVector3Array:
	var f := -global_transform.basis.z.normalized()
	return PackedVector3Array([_p + f * _nose, _p, _p - f * _tail])


func girth() -> float:
	return float(_cfg[5]) * size * (1.0 + _puffed)


func kind_name() -> String:
	return kind


func doing() -> String:
	return "buried" if _dig else ("show" if _show > 0.5 else MOODS[_mood])


# ----------------------------------------------------------------- feeling its way

func _hit(a: Vector3, b: Vector3, space: PhysicsDirectSpaceState3D) -> Dictionary:
	_ray.from = a
	_ray.to = b
	return space.intersect_ray(_ray)


## Whether it can go straight from a to b, all of it.
func _open(a: Vector3, b: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	var way := b - a
	var l := way.length()
	return l < 0.01 or _hit(a, b + way / l * (_nose + 0.05), space).is_empty()


func _between(v: Vector2) -> float:
	return _rng.randf_range(v.x, v.y)


## Another place to go to, within r of `about`: over the rock or the ground, with open water
## on the way. False when it finds none.
func _next(about: Vector3, r: float, space: PhysicsDirectSpaceState3D) -> bool:
	for i in 4:
		var q := about + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf()) * r
		var h := _hit(Vector3(q.x, about.y + 2.2, q.z), Vector3(q.x, about.y - 5.0, q.z), space)
		if h.is_empty():
			continue
		var at: Vector3 = h["position"]
		at.y += maxf(_between(_cfg[3]), _belly + 0.08)
		if at.y < Water.lowest_surface() - 0.8 and _open(_p, at, space):
			_aim = at
			return true
	return false


## A place on what is under it (or before it) to put its snout to, in a straight line through
## open water. what: 0 anything, 1 rock, 2 rather a coral.
func _find_spot(space: PhysicsDirectSpaceState3D, what: int) -> bool:
	for i in 3:
		var h := _hit(_p, _p + Vector3(_rng.randf_range(-0.9, 0.9), -1.0, _rng.randf_range(-0.9, 0.9)).normalized() * 2.6, space)
		if h.is_empty():
			continue
		var at: Vector3 = h["position"]
		var n: Vector3 = h["normal"]
		var coral := ((h["collider"] as CollisionObject3D).collision_layer & WorldDecor.LIVING) != 0
		if (what == 2 and not coral and i < 2) or (what == 1 and Terrain.lava_field(at.x, at.z) < 0.15 and at.y < Terrain.height_fast(at.x, at.z) + 0.1):
			continue
		var along := (at - _p).slide(n)
		along = along.normalized() if along.length() > 0.02 else Vector3.RIGHT.rotated(Vector3.UP, _own * TAU).slide(n).normalized()
		_pose = (along * 0.72 - n * 0.69).normalized()
		_spot = at + n * 0.03 - _pose * _nose
		if _hit(_p, _spot, space).is_empty() and _hit(_spot, _spot - _pose * (_tail + 0.04), space).is_empty():
			return true
	return false


## Where it sleeps: on the ground or a ledge, with as much rock round it as it can find; who
## has a ledge of its own goes there, round the corner if need be.
func _find_bed(space: PhysicsDirectSpaceState3D) -> bool:
	if not bed.is_empty():
		if _hit(_p, bed[0], space).is_empty():
			_spot = bed[0]
			_pose = bed[1]
			return true
		if _p.distance_to(bed[2]) > 0.3 and _open(_p, bed[2], space):
			_go(ROAM, 14.0)
			_aim = bed[2]
		return false
	var most := 0
	for i in 7:
		var q := home + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf()) * minf(room, 4.0)
		var from := home if i % 2 == 0 else _p
		var h := _hit(from, Vector3(q.x, from.y - 4.0, q.z), space)
		if h.is_empty() or (h["normal"] as Vector3).y < 0.55:
			continue
		var n: Vector3 = h["normal"]
		var at := (h["position"] as Vector3) + n * (_belly + 0.03)
		if life.fish.any(func(f: ReefFish) -> bool: return f != self and f._mood == SLEEP and f._spot.distance_to(at) < 0.75):
			continue
		var walls := 0
		var free := Vector3.ZERO
		for k in 6:
			var out := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 6.0 + _own).slide(n).normalized()
			if _hit(at, at + out * 0.7, space).is_empty():
				# it lies along the way that is open both to its snout and to its tail
				if free == Vector3.ZERO and _hit(at, at - out * 0.7, space).is_empty():
					free = out
			else:
				walls += 1
		if free != Vector3.ZERO and 1 + walls > most and _hit(_p, at, space).is_empty():
			most = 1 + walls
			_spot = at
			_pose = free
			if walls >= 2:
				break
	return most > 0


# ----------------------------------------------------------------- frame by frame

## The diver is within reach again: it is somewhere about its home, at what the hour asks for.
func _wake(space: PhysicsDirectSpaceState3D) -> bool:
	if _gone > 0 and Time.get_ticks_msec() - _gone < 15000:
		visible = true               # it was only a moment
		return true
	_p = home
	if not _next(home, room * 0.8, space):
		return false
	_p = _aim
	_go(ROAM, _rng.randf_range(1.0, 6.0))
	vel = Vector3.ZERO
	_puffed = 0.0
	_calm = 0.0
	if not _sit.is_empty():
		if _find_seat(home, room, Vector3.INF, 1.1, space):
			_go(SIT, _rng.randf_range(1.0, 20.0))
			if kind == "blenny" and _nook.is_empty():
				_nook = [_spot, _pose, _up, Vector3(_lean, 0.0, 0.0)]
			elif kind == "lizardfish" and SeaCreature._night() < 0.5 and _rng.randf() < 0.45:
				_dig = true
				_sunk = 1.0
				_mood_t = _rng.randf_range(20.0, 90.0)
			_p = _spot - _up * _sunk * IN_SAND.x * size
			var line := _line()
			_yaw = atan2(-line.x, -line.z)
			_pitch = asin(line.y)
			_roll = _lean
		elif kind != "hawkfish":
			return false                 # (it does not swim about; it is there once it has a place)
	elif _tired() > 0.7 and (not bed.is_empty() or _find_bed(space)):
		if not bed.is_empty():
			_spot = bed[0]
			_pose = bed[1]
		_p = _spot
		_go(SLEEP, 1.0e6)
		_yaw = atan2(-_pose.x, -_pose.z)
	visible = true
	_place()
	reset_physics_interpolation()
	return true


func _go(mood: int, seconds: float) -> void:
	if (_mood == CHASE and mood != CHASE) or _raiding:
		driving.erase(self)
		_raiding = false
	_mood = mood
	_mood_t = seconds
	if mood == CHASE:
		driving.append(self)


## How late it is for it, 0..1: a porcupinefish is out at night and rests by day.
func _tired() -> float:
	return 1.0 - SeaCreature._night() if kind == "porcupinefish" else SeaCreature._night()


## Somebody bigger, or in a worse temper, wants it gone.
func scare(from: Vector3) -> void:
	if kind == "blenny" and _mood in [SIT, HOP]:
		if _mood == SIT and _spot.distance_to(_nook[0]) > 0.02 and _way_to(_nook[0], _nook[1], float(_sit[6]), get_world_3d().direct_space_state):
			_into_nook()                 # there nobody can do anything to it
	elif _mood != PUFF and _mood != CHASE and kind != "scorpionfish":
		_leave(from)


func _leave(from: Vector3) -> void:
	var off := _p - from
	_aim = _p + Vector3(off.x, 0.15, off.z).normalized() * 2.0
	_go(FLEE, _rng.randf_range(0.7, 1.3))


func live(delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	var eye := pl.camera.global_position
	var d := (_p if visible else home).distance_to(eye)
	if d > (_seen + 3.0 if visible else _seen):
		if visible:
			visible = false
			_go(ROAM, 0.0)
			_gone = Time.get_ticks_msec()
		return
	if not visible:
		_look_t -= delta
		if _look_t > 0.0:
			return
		_look_t = 1.0
		if not _wake(space):
			return
	_idle_t += delta
	if _idle_t < (0.0 if d < 14.0 else (0.03 if d < 26.0 else 0.06)):
		return
	delta = minf(_idle_t, 0.12)
	_idle_t = 0.0
	_clock += delta
	_mood_t -= delta
	_calm -= delta
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.35 + 0.1 * _own
		_look_round()
	if not _sit.is_empty() and _perched(delta, pl, space):
		_animate(delta)
		return
	_face = Vector3.ZERO
	_quick = 2.4
	var want := Vector3.ZERO
	var night := _tired()
	if _mood == SLEEP:
		if not bed.is_empty() and d < 0.8:
			_go(PUFF, _rng.randf_range(9.0, 16.0))         # there is no other way out for it
		elif night < 0.25 + 0.2 * _own or (d < 0.55 and bed.is_empty()):
			_go(ROAM, 2.0 if bed.is_empty() else 14.0)
			_aim = _p + Vector3.UP * 0.4 if bed.is_empty() else bed[2]
		else:
			want = _rest_at(delta)
	elif night > 0.55 + 0.2 * _own and _mood in [ROAM, STAY, HANG] and _calm <= 0.0 and _sit.is_empty():
		_calm = 6.0
		if _find_bed(space):
			_go(SLEEP, 1.0e6)
	if _mood == COURT:
		want = _court(delta, eye)
	elif _mood == FLEE:
		_quick = 7.0
		want = (_aim - _p).normalized() * float(_cfg[1]) * 0.55
		if _mood_t <= 0.0:
			_go(ROAM, 0.0)
	elif _mood == FEED:
		want = _rest_at(delta)
		if _mood_t <= 0.0:
			_go(STAY, _rng.randf_range(0.5, 1.5))
			_aim = _p + Vector3(0.0, 0.25, 0.0) - _pose * 0.15
	elif _mood != SLEEP:
		match kind:
			"damselfish":
				want = _guard(pl, eye, space)
			"puffer":
				want = _row_about(delta, eye, space)
			"trumpetfish":
				want = _stalk(eye, space)
			"hawkfish", "blenny", "scorpionfish", "lizardfish":
				want = _look_for_seat(space)
			"boxfish", "boxfish_male":
				want = _pick(space)
			"porcupinefish":
				want = _prowl(delta, eye, space)
			_:
				want = _forage(eye, space)
	_swim(want, delta, pl, space)
	_animate(delta)


## Who is close by.
func _look_round() -> void:
	_near.clear()
	for f in life.fish:
		if f != self and f.visible and f._p.distance_squared_to(_p) < 2.6:
			_near.append(f)
	_big = null
	for c in SeaCreature.about():
		if c._mood != SeaCreature.ASHORE and c.global_position.distance_squared_to(_p) < 12.0 and not c.unheeded():
			_big = c
			break


## At its place by the rocks: it comes down to it and keeps it; feeding it bites, again and again.
func _rest_at(_delta: float) -> Vector3:
	var off := _spot - _p
	var d := off.length()
	if d < 0.5:
		_face = _pose
	if d < 0.06:
		if _mood == SLEEP:
			return off if kind != "porcupinefish" else off + Vector3.UP * 0.012 * sin(_clock * 0.9)
		_bite = sin(_clock * 7.0 + _own * 9.0)
		return off * 3.0 - _pose * 0.10 * maxf(_bite, 0.0)
	_quick = 4.0
	return off / d * minf(float(_cfg[0]) * 1.5, 0.05 + d * 1.6)


## On to where it is going; there it stays a while and picks its next way.
func _ramble(about: Vector3, r: float, rest: Vector2, space: PhysicsDirectSpaceState3D) -> Vector3:
	if _mood == STAY:
		if _mood_t <= 0.0:
			_go(ROAM, 14.0)
			if not _next(about, r, space):
				_go(STAY, 1.0)
		# it hangs there on its fins, and looks this way and that
		var a := _own * 40.0 + 0.55 * sin(_clock * 0.45 + _own * 9.0) + _yaw
		_face = Vector3(-sin(_yaw), 0.0, -cos(_yaw)).rotated(Vector3.UP, 0.35 * sin(a))
		return (_aim - _p).limit_length(0.10)
	var off := _aim - _p
	var d := off.length()
	if d < 0.12 or _mood_t <= 0.0:
		_go(STAY, _between(rest))
	return off / maxf(d, 0.01) * float(_cfg[0]) * clampf(d * 2.2, 0.25, 1.0)


# ----------------------------------------------------------------- each kind's day

## A damselfish and its lawn.
func _guard(pl: Player, eye: Vector3, space: PhysicsDirectSpaceState3D) -> Vector3:
	var body := _foe_place(pl)
	if _mood == CHASE:
		var to := body - _p
		var d := to.length()
		var diver := _foe == null and _foe_at == Vector3.INF
		_quick = 7.0
		if _mood_t <= 0.0 or d < (0.58 if diver else _nose + 0.13 + 0.08 * vel.length()) or _p.distance_to(home) > room + 1.2:
			if _foe:
				_foe.scare(_p)
			_aim = home + (_p - home) * 0.35
			_go(ROAM, 2.0)
			_calm = _rng.randf_range(1.4, 3.6) if diver else _rng.randf_range(2.5, 6.0)
		return to / maxf(d, 0.01) * float(_cfg[1]) * 0.85
	if vel.length() > 0.8:
		_quick = 8.0                             # it pulls up short
	if _calm <= 0.0:
		_calm = 0.25
		var foe := false
		_foe = null
		_foe_at = Vector3.INF
		var near := home.distance_to(_diver_point(pl, home))
		if near > 7.0:
			_darts = 0
		elif near < room + 0.6 and _darts < 5:
			foe = true
			_darts += 1
		for f in _near:
			# (who sits there without a stir, it hardly notices)
			if not foe and f.kind != "damselfish" and not f._mood in [PUFF, SLEEP] and (f._mood != SIT or _rng.randf() < 0.01) and f._p.distance_to(home) < room:
				_foe = f
				foe = true
		if not foe:
			foe = _raided()
		if foe and _open(_p, _p + (_foe_place(pl) - _p) * 0.6, space):
			_go(CHASE, 1.5)
			return Vector3.ZERO
	if _darts > 0 and _p.distance_to(eye) < 3.2 and _mood == STAY:
		_face = eye - _p                         # it keeps an eye on him
		return (_aim - _p).limit_length(0.15)
	if _mood == ROAM and _mood_t < 13.0 and _rng.randf() < 0.010 and _find_spot(space, 1):
		_go(FEED, _rng.randf_range(2.0, 6.0))
	return _ramble(home, room, Vector2(0.4, 2.5), space)


func _foe_place(pl: Player) -> Vector3:
	if _foe:
		var s := _foe.spine()
		return Geometry3D.get_closest_point_to_segment(_p, s[0], s[2])
	return _foe_at if _foe_at != Vector3.INF else _diver_point(pl, _p)


static func _diver_point(pl: Player, p: Vector3) -> Vector3:
	var line := SeaCreature.diver_line(pl)
	return Geometry3D.get_closest_point_to_segment(p, line[0], line[1])


## Whether a fish of a shoal has come to its lawn.
func _raided() -> bool:
	for s in FishSchool.all:
		if s.visible and s._center.distance_squared_to(home) < 40.0:
			for i in range(int(_rng.randi() % 3), s.count, 3):
				if s._at[i].distance_squared_to(home) < room * room:
					_foe_at = s._at[i]
					return true
	return false


## Hogfish: the male roves about their ground, the others keep about him, each at its own.
func _forage(eye: Vector3, space: PhysicsDirectSpaceState3D) -> Vector3:
	var pace: float = _cfg[0]
	var lead: ReefFish = pack[0] if not pack.is_empty() else self
	var about := home if lead == self or not lead.visible else lead._p
	var r := room if lead == self else 3.6
	var to := eye - _p
	var d := to.length()
	if _mood != VISIT:
		var left := _crumbs(space)
		if left == Vector3.INF:
			left = _groom(space)
		if left != Vector3.INF:
			return left
	if _mood == VISIT:
		if _mood_t <= 0.0 or d > 8.0:
			_go(ROAM, 0.0)
			_calm = _rng.randf_range(25.0, 60.0)
		_face = to
		# before him and a little to the side, looking at him with one eye and then the other
		_face = _face.rotated(Vector3.UP, 0.75 * _side * signf(sin(_clock * 0.6 + _own * 5.0)))
		return to / d * clampf((d - 1.45) * 0.7, -0.4, 1.0) * pace * 1.6 + to.cross(Vector3.UP).normalized() * _side * 0.10
	if _calm <= 0.0 and d < 6.5 and SeaCreature._night() < 0.4:
		_calm = 4.0
		if _rng.randf() < 0.5 and _open(_p, _p + to * 0.6, space):
			_go(VISIT, _rng.randf_range(6.0, 13.0))
	if _mood == STAY and _mood_t < 0.4 and _rng.randf() < 0.05 and _find_spot(space, 0):
		_go(FEED, _rng.randf_range(2.5, 6.0))
		if Terrain.lava_field(_spot.x, _spot.z) < 0.35 and _spot.y < Terrain.height_fast(_spot.x, _spot.z) + 0.4:
			life.stir(_spot + _pose * _nose)
	return _ramble(about, r, Vector2(0.6, 2.6), space)


## A giant sunfish hangs over their rocks: by turns they go up to it and pick at its skin. INF when
## there is none, or it is not its turn.
func _groom(space: PhysicsDirectSpaceState3D) -> Vector3:
	_cleaned = null
	if Sunfish.at_rest.is_empty() or SeaCreature._night() > 0.4 or sin(0.11 * _clock + _own * TAU) < -0.25:
		return Vector3.INF
	var host: Sunfish = null
	for s in Sunfish.at_rest:
		if s._still > 3.0 + 8.0 * _own and s.global_position.distance_to(home) < 14.0:
			host = s
	if host == null:
		return Vector3.INF
	var skin := host.spot(_own * TAU, _clock, _p)
	var way := (-skin.basis.y * 0.85 - host.global_transform.basis.z * 0.5).normalized()
	var off := skin.origin + skin.basis.y * 0.03 - way * _nose - _p
	var d := off.length()
	if d > 0.9 and not _open(_p, _p + off, space):
		return Vector3.INF
	_cleaned = host
	off += skin.basis.y * minf(0.45 * maxf(d - 0.3, 0.0), 0.5)          # (round it, not through it)
	if d > 0.5:
		return off.normalized() * minf(float(_cfg[0]) * 2.0, 0.1 + d) + host.way_out(_p) * 8.0
	_face = way
	_quick = 4.0
	return host.vel + off * 2.0 + way * 0.10 * sin(_clock * 6.0 + _own * 9.0) + host.way_out(_p + way * _nose) * 8.0


## Somebody has opened something: it comes for what is left. INF when there is nothing, or no way.
func _crumbs(space: PhysicsDirectSpaceState3D) -> Vector3:
	if not ReefLife.fresh(_p, 18.0):
		return Vector3.INF
	var off := ReefLife.crumbs + Vector3(cos(_own * TAU), 0.55, sin(_own * TAU)) * 0.42 - _p
	if off.length() < 0.9:
		if _mood != FEED and _find_spot(space, 0):
			_go(FEED, _rng.randf_range(1.5, 4.0))
		_face = ReefLife.crumbs - _p
		return off * 0.8
	return off.normalized() * float(_cfg[0]) * 2.4 if _open(_p, _p + off * 0.8, space) else Vector3.INF


## A puffer: slow, sure of itself, and round as a ball when it comes to it.
func _row_about(delta: float, eye: Vector3, space: PhysicsDirectSpaceState3D) -> Vector3:
	if _swollen(delta, eye):
		return _bob(eye)
	if _mood == ROAM and _mood_t < 13.0 and _rng.randf() < 0.006 and _find_spot(space, 2):
		_go(FEED, _rng.randf_range(3.0, 8.0))
	return _ramble(home, room, Vector2(1.5, 6.0), space)


## Whether it is full of water; it fills itself when he is upon it, and lets it out again when
## he has gone.
func _swollen(delta: float, eye: Vector3) -> bool:
	var d := _p.distance_to(eye)
	if _mood != PUFF:
		if d > 0.72 or _calm >= 6.0 or (kind == "puffer" and SeaCreature._night() > 0.9):
			return false
		_go(PUFF, _rng.randf_range(9.0, 16.0))
	if d < 1.5:
		_mood_t = maxf(_mood_t, 6.0)
	_puffed = move_toward(_puffed, 1.0 if _mood_t > 0.0 else 0.0, delta * (1.6 if _mood_t > 0.0 else 0.35))
	if _mood_t <= 0.0 and _puffed <= 0.0:
		_go(ROAM, 0.0)
		_calm = 8.0
	return true


## Hardly able to swim, it bobs and drifts away, and up a little; under its ledge it is stuck.
func _bob(eye: Vector3) -> Vector3:
	if not bed.is_empty() and _p.distance_to(bed[0]) < 0.6:
		return (bed[0] - _p).limit_length(0.1)
	return Vector3(_p.x - eye.x, 0.0, _p.z - eye.z).normalized() * 0.07 + Vector3.UP * (0.05 + 0.04 * sin(_clock * 1.3))


## A porcupinefish at night: slowly along, by itself, from one shell to the next.
func _prowl(delta: float, eye: Vector3, space: PhysicsDirectSpaceState3D) -> Vector3:
	if _swollen(delta, eye):
		return _bob(eye)
	if _tired() < 0.6:
		var left := _crumbs(space)
		if left != Vector3.INF:
			return left
		if _mood == STAY and _mood_t < 0.4 and _rng.randf() < 0.05 and _find_spot(space, 0):
			_go(FEED, _rng.randf_range(4.0, 9.0))
			if Terrain.lava_field(_spot.x, _spot.z) < 0.35 and _spot.y < Terrain.height_fast(_spot.x, _spot.z) + 0.4:
				life.stir(_spot + _pose * _nose)
	return _ramble(home, room, Vector2(0.8, 3.5), space)


## A boxfish: a mouthful here and one there. He goes from one of his females to the next; when
## the sun is about to set he takes one of them up.
func _pick(space: PhysicsDirectSpaceState3D) -> Vector3:
	var about := home
	var r := room
	if pack.size() > 1 and pack[0] == self:
		var h := SeaCreature._hour()
		if h < 16.0:
			_wed = 0
		elif h > 16.9 and h < 18.2 and _wed < 2 and _calm <= 0.0 and _mood in [ROAM, STAY]:
			_calm = 5.0
			var she := pack[1 + _rng.randi() % (pack.size() - 1)]
			if she.visible and she._mood in [ROAM, STAY, FEED] and _open(_p, she._p, space):
				_wed += 1
				_foe = she
				she._foe = self
				_aim = Vector3.INF
				_go(COURT, 40.0)
				she._go(COURT, 40.0)
				return Vector3.ZERO
		var with_ := pack[1 + int(_clock / 24.0) % (pack.size() - 1)]
		if with_.visible:
			about = with_._p
			r = 1.6
	if _mood == ROAM and _mood_t < 13.0 and _rng.randf() < 0.012 and _find_spot(space, 1):
		_go(FEED, _rng.randf_range(2.0, 6.0))
	return _ramble(about, r, Vector2(0.8, 3.0), space)


## The pair: he comes to her side, up they go together, tremble there for a moment, and each
## goes its way again.
func _court(delta: float, eye: Vector3) -> Vector3:
	if _foe == null or not _foe.visible or _foe._mood != COURT or _mood_t <= 0.0 or _p.distance_to(eye) < 1.3:
		_go(ROAM, 0.0)
		_aim = _p
		_calm = 4.0
		return Vector3.ZERO
	_quick = 4.0
	var he := pack[0] == self
	var lead := self if he else _foe
	var f := Vector3(-sin(lead._yaw), 0.0, -cos(lead._yaw))
	var by := f.cross(Vector3.UP) * (0.075 + girth() + _foe.girth()) * lead._side
	if lead._aim == Vector3.INF:
		if not he:
			return Vector3.UP * 0.02                 # she waits for him
		var to := _foe._p - by + Vector3.UP * 0.05 - _p
		if to.length() < 0.12:
			_aim = _p + Vector3.UP * minf(2.2, Water.lowest_surface() - 1.0 - _p.y)
			_mood_t = 15.0
			_foe._mood_t = 16.0
		return to.limit_length(1.0) * 0.5
	if not he:
		_face = f
		return _foe.vel + (_foe._p + by - _p).limit_length(0.5) * 2.5
	var up := _aim - _p
	_face = f + Vector3.UP * 0.35
	if up.y < 0.12:
		_mood_t = minf(_mood_t, 2.2)               # there
		return Vector3.UP * up.y + by.normalized() * 0.05 * sin(_clock * 42.0)
	return Vector3.UP * minf(0.26, 0.06 + up.y) + f * 0.05


## A trumpetfish: a stick among the others, until it darts.
func _stalk(eye: Vector3, space: PhysicsDirectSpaceState3D) -> Vector3:
	var pace: float = _cfg[0]
	if _mood == HANG or _mood == SHADOW:
		if _mood_t <= 0.0 or _p.distance_to(eye) < 1.2:
			if _mood == HANG and _p.distance_to(eye) >= 1.2 and _rng.randf() < 0.6:
				# a dart at something small, and the snout has it
				_quick = 14.0
				_go(FLEE, 0.22)
				_aim = _p + Vector3(-sin(_yaw), 0.0, -cos(_yaw)) * 0.5 + Vector3.DOWN * 0.7
				return Vector3.ZERO
			_go(ROAM, 12.0)
			_next(home, room, space)
	if _mood == HANG:
		# head down, it rocks with the swell like the fan beside it
		var ph := Water.time() * 1.15 - _spot.x * 0.21 - _spot.z * 0.13
		var off := _spot + Vector3(0.86, 0.0, 0.5) * 0.05 * sin(ph) - _p
		if off.length() < 0.5:
			_face = _pose + Vector3(0.86, 0.0, 0.5) * 0.12 * sin(ph - 0.7)
		return off.limit_length(1.0) * pace * 2.4
	if _mood == SHADOW:
		if _foe == null or not _foe.visible or _foe._mood in [SLEEP, FLEE, PUFF]:
			_go(ROAM, 0.0)
			return Vector3.ZERO
		# close over the back of the other, and along with it
		var f := -_foe.global_transform.basis.z.normalized()
		var at := _foe._p + Vector3.UP * (_foe._belly + 0.13) - f * 0.10
		_face = f
		return _foe.vel + (at - _p).limit_length(1.0) * 1.8
	if _calm <= 0.0:
		_calm = _rng.randf_range(5.0, 12.0)
		var roll := _rng.randf()
		if roll < 0.35:
			for f in life.fish:
				if f.kind == "hogfish_male" and f.visible and f._p.distance_to(_p) < 7.0 and _open(_p, f._p + Vector3.UP * 0.4, space):
					_foe = f
					_go(SHADOW, _rng.randf_range(12.0, 28.0))
					return Vector3.ZERO
		if roll < 0.85 and _find_perch(space):
			_go(HANG, _rng.randf_range(14.0, 34.0))
	return _ramble(home, room, Vector2(2.0, 6.0), space)


## Beside a sea fan, a black coral or a sea palm, or else along the side of its rock.
func _find_perch(space: PhysicsDirectSpaceState3D) -> bool:
	for i in 4:
		var at := Vector3.INF
		var side := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU)
		if i < 3 and not perches.is_empty():
			var q: Vector4 = perches[_rng.randi() % perches.size()]
			at = Vector3(q.x, q.y + maxf(q.w * 0.7, _nose + 0.18), q.z) + side * _rng.randf_range(0.22, 0.34)
		else:
			var h := _hit(_p, _p + (side + Vector3.DOWN * 0.3) * 4.0, space)
			if h.is_empty() or absf((h["normal"] as Vector3).y) > 0.5:
				continue
			at = (h["position"] as Vector3) + (h["normal"] as Vector3) * 0.24
			side = (h["normal"] as Vector3)
		if at.y > Water.lowest_surface() - 1.0 or not _hit(_p, at, space).is_empty():
			continue
		# room for all of it from its snout below to its tail above
		if not _hit(at + Vector3.UP * (_tail + 0.05), at + Vector3.DOWN * (_nose + 0.12), space).is_empty() or not _hit(at, at + Vector3.UP * (_tail + 0.05), space).is_empty():
			continue
		_spot = at
		_pose = (Vector3.DOWN + side.cross(Vector3.UP).normalized() * 0.16).normalized()
		return true
	return false


# ----------------------------------------------------------------- those that sit

## In its seat, or in the air to the next one, so to say. False while it swims like the others.
func _perched(delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> bool:
	if _mood != SIT and _mood != HOP:
		_show = 0.0
		_sunk = 0.0
		_dig = false
		return false
	var look := _pose
	var lean := _lean
	var rate := 9.0
	var bend := Vector2.ZERO
	if _mood == HOP:
		var u := clampf(1.0 - _mood_t / _span, 0.0, 1.0)
		var was := _p
		if u > 0.05 and u < 0.5 and _from.distance_squared_to(_spot) < 0.002 and _in_way():
			u = 1.0 - u                     # a dart that would run into somebody: back the way it came
			_mood_t = (1.0 - u) * _span
			_cut = true
		_p = _hop(_from, _via, _spot, u)
		vel = (_p - was) / maxf(delta, 0.001)
		_show = move_toward(_show, 0.0, 2.0 * delta)
		_sunk = 0.0
		if u <= 0.1:
			rate = 0.0                      # (it turns once it is off the stone)
		elif u < 0.62 and vel.length() > 0.05:
			look = vel.normalized()
			lean = 0.0
			rate = 14.0
		elif _cut:
			rate = 26.0
		if u >= 1.0:
			_cut = false
			_go(SIT, _between(_sit[3]) * (1.0 + 4.0 * SeaCreature._night() if kind in ["hawkfish", "blenny"] else 1.0))
	else:
		vel = Vector3.ZERO
		_p = _p.move_toward(_spot - _up * _sunk * IN_SAND.x * size, 0.1 * delta)
		bend = Vector2(float(_sit[7]) * _side, float(_sit[2])) * (1.0 - _sunk)
		look = _line()
		if _peck > 0.0:
			# with its teeth over the stone, once and again
			look = look.rotated(look.cross(_up).normalized(), -_dip * maxf(sin(_clock * 9.0 + _own * 9.0), 0.0))
			rate = 18.0
		var far := _p.distance_to(_diver_point(pl, _p))
		var near := far < float(_cfg[4]) + 0.28 * minf(pl.velocity.length(), 4.0)
		match kind:
			"blenny":
				_graze(delta, far, near, pl, space)
			"scorpionfish":
				_lurk(delta, far, pl, space)
			"lizardfish":
				_lie(delta, far, near, pl, space)
			_:
				_watch(near, pl, space)
	var k := 1.0 - exp(-rate * delta)
	_yaw = lerp_angle(_yaw, atan2(-look.x, -look.z), k)
	_pitch = lerpf(_pitch, asin(clampf(look.y, -1.0, 1.0)), k)
	_roll = lerpf(_roll, lean, k)
	_curl = _curl.lerp(bend, k)
	_place()
	return true


## The way it points in its seat.
func _line() -> Vector3:
	if _sunk <= 0.0:
		return _pose
	return _pose.lerp(_flat.rotated(_flat.cross(_up).normalized(), IN_SAND.y), smoothstep(0.0, 1.0, _sunk)).normalized()


## A hawkfish on its perch: now and then up at something small that drifts by, and back; or on
## to another perch, rather one beside another of them.
func _watch(near: bool, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	if not (near and _look_t > 0.3) and _mood_t > 0.0:
		return
	var night := SeaCreature._night()
	var calm := not near and (_rng.randf() < 0.5 or night > 0.6)
	var mate: ReefFish = pack[_rng.randi() % pack.size()] if pack.size() > 1 and _rng.randf() < 0.3 else null
	if calm and night < 0.5 and _dart((_pose * _rng.randf_range(0.3, 0.8) + Vector3.UP * _rng.randf_range(0.2, 0.7)).rotated(Vector3.UP, _rng.randf_range(-0.9, 0.9)) * 0.8, 0.62, space):
		return
	if calm:
		_mood_t = _rng.randf_range(5.0, 15.0)
	elif _find_seat(mate._p if mate and mate != self and mate._p.distance_to(_p) < 2.5 else _p, 0.7 if mate and not near else float(_sit[4]), pl.camera.global_position, float(_sit[6 if near else 5]), space):
		_go(HOP, _span)
	elif near:
		_leave(_diver_point(pl, _p))
	else:
		_mood_t = 3.0


## A blenny at its grazing: bites at the stone, a short hop, a dart at whoever swims too near; and
## into its nook when the diver comes, or the night.
func _graze(delta: float, far: float, near: bool, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	var eye := pl.camera.global_position
	var in_ := _spot.distance_to(_nook[0]) < 0.02
	_peck = maxf(_peck - delta, 0.0)
	if near:
		_peck = 0.0
		if in_:
			_mood_t = maxf(_mood_t, 2.5)           # there it stays, and looks out
		if _look_t <= 0.3 or (in_ and far > 0.50):
			return
		if not in_ and _way_to(_nook[0], _nook[1], float(_sit[6]), space):
			_into_nook()
		elif _find_seat(_p, 1.6, eye, float(_sit[6]), space):
			_go(HOP, _span)
		elif far < 0.50:
			_leave(_diver_point(pl, _p))
		return
	var dark := SeaCreature._night() > 0.6
	if _calm <= 0.0 and not dark:
		_calm = 0.4
		for f in _near:
			var to := f._p - _p
			if f._sit.is_empty() and not f._mood in [PUFF, SLEEP, FLEE] and to.length() < 0.80 and to.dot(_up) > 0.05 and _dart(to * 1.2, 0.55, space):
				f.scare(_p)
				_peck = 0.0
				_calm = _rng.randf_range(5.0, 12.0)
				return
	if _mood_t > 0.0:
		return
	if dark:
		if in_ or not _way_to(_nook[0], _nook[1], float(_sit[5]), space):
			_mood_t = 20.0
		else:
			_into_nook()
	elif _rng.randf() < 0.5 and _reaches(space):
		_peck = _rng.randf_range(2.0, 6.0)
		_mood_t = _peck + _rng.randf_range(0.6, 3.0)
	elif _find_seat(_p, float(_sit[4]), eye, float(_sit[5]), space):
		_go(HOP, _span)
	else:
		_mood_t = 2.0


## How far it bends down until its teeth are on the stone; false when there is none before it.
func _reaches(space: PhysicsDirectSpaceState3D) -> bool:
	_dip = 0.0
	for i in 12:
		var a := 0.05 + 0.03 * i
		if not _hit(_p, _p + _pose.rotated(_pose.cross(_up).normalized(), -a) * (_nose + 0.004), space).is_empty():
			break
		_dip = a
	return _dip > 0.1 and _dip < 0.36


## (once _way_to has found the way)
func _into_nook() -> void:
	_peck = 0.0
	_take(_nook[0], _nook[1], _nook[2], _nook[3].x)
	_go(HOP, _span)


## A scorpionfish trusts to being taken for a stone. Only when somebody is upon it does it turn
## over its breast fins, white spots on black, and stand up its spines; who touches them is stung.
func _lurk(delta: float, far: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	var eye := pl.camera.global_position
	var warn := far < (1.0 if _show < 0.5 else 1.3)
	_show = move_toward(_show, 1.0 if warn else 0.0, delta * (4.0 if warn else 0.7))
	_held = _held + delta if far < 0.62 else 0.0
	if far < TOUCH and _calm <= 0.0 and _show > 0.5:
		_calm = 8.0
		_held = 9.0
		pl.take_damage(STING, "Te picó un pez escorpión")
		if Game.instance.hud:
			Game.instance.hud.message("¡Te has pinchado con un pez escorpión! Sus espinas son venenosas.", HUD.WARN)
	if _held > 1.8 or far < TOUCH:
		if _look_t > 0.3:
			_held = 0.0
			if _find_seat(_p, float(_sit[4]), eye, float(_sit[6]), space):
				_go(HOP, _span)
			elif far < TOUCH:
				_leave(_diver_point(pl, _p))
	elif not warn and _look_t > 0.3 and _rng.randf() < 0.3:
		# whoever comes near its mouth is sucked in, sooner than the eye can follow
		var food := _prey(0.55)
		if food != Vector3.INF and (food - _p).normalized().dot(_pose) > 0.3 and _dart((food - _p).limit_length(0.30) * 1.2, 0.34, space):
			_raid()
	elif _mood_t <= 0.0:
		_mood_t = 20.0
		if far > 3.0 and _find_seat(home, room, eye, float(_sit[5]), space):
			_go(HOP, _span)


## A lizardfish on the sand, its head up on its belly fins, or in it up to its eyes. It shoots up
## at small fish; by night it does so more, and does not bury itself.
func _lie(delta: float, far: float, near: bool, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	var eye := pl.camera.global_position
	_sunk = move_toward(_sunk, 1.0 if _dig else 0.0, delta / (1.4 if _dig else 0.4))
	var deep := _p
	_p = _spot                       # (whatever it does, it is out of the sand at one stroke)
	if (near if not _dig else far < 0.55):
		if _look_t > 0.3:
			if _find_seat(_p, float(_sit[4]), eye, float(_sit[6]), space):
				_out_of_sand()
				_go(HOP, _span)
				return
			elif far < 0.55:
				_out_of_sand()
				_leave(_diver_point(pl, _p))
				return
		_p = deep
		return
	var dark := SeaCreature._night() > 0.5
	if _calm <= 0.0:
		_calm = 0.5
		var food := _prey(1.1)
		if food != Vector3.INF and _dart((food - _p) * 1.5, 0.50, space):
			_out_of_sand()
			_raid()
			_calm = _rng.randf_range(12.0, 40.0)
			return
	if _mood_t <= 0.0:
		var roll := _rng.randf()
		if not _dig and not dark and roll < 0.45:
			_dig = true
			_mood_t = _rng.randf_range(30.0, 100.0)
			life.stir(_p - _up * 0.02 * size)
		elif roll < 0.65 and _dart((_pose * _rng.randf_range(0.5, 0.9) + Vector3.UP * _rng.randf_range(0.5, 1.0)) * 0.9, 0.50, space):
			_out_of_sand()
			return
		elif _find_seat(_p, float(_sit[4]), eye, float(_sit[5]), space):
			_out_of_sand()
			_go(HOP, _span)
			return
		else:
			_mood_t = 4.0
	_p = deep


func _out_of_sand() -> void:
	if _sunk > 0.5:
		life.stir(_spot)
	_dig = false


## The schools make way for it as it shoots at one of them.
func _raid() -> void:
	driving.append(self)
	_raiding = true


## The nearest fish of a school within r of it, and not below it; INF when there is none.
func _prey(r: float) -> Vector3:
	var best := Vector3.INF
	for s in FishSchool.all:
		if s.visible and s._center.distance_to(_p) < s._reach + r + 1.5:
			for i in range(_rng.randi() % 2, s.count, 2):
				var d := s._at[i].distance_to(_p)
				if d < r and s._at[i].y > _p.y + 0.04:
					r = d
					best = s._at[i]
	return best


## Whether another fish is just before its snout, or beside it.
func _in_way() -> bool:
	var z := Basis.from_euler(Vector3(_pitch, _yaw, 0.0)).z
	for f in _near:
		var o := f.spine()
		var q := Geometry3D.get_closest_points_between_segments(_p - z * (_nose + 0.08), _p + z * _tail, o[0], o[2])
		if q[0].distance_to(q[1]) < (girth() + f.girth()) * 1.1 + 0.03:
			return true
	return false


## From its seat at something (it gets half the way `off`) and back. False when there is no room.
func _dart(off: Vector3, seconds: float, space: PhysicsDirectSpaceState3D) -> bool:
	if not _hit(_p, _p + off * 0.7, space).is_empty() or not _hop_clear(_p + off, _spot, _pose, seconds, space):
		return false
	_from = _p
	_via = _p + off
	_span = seconds
	_go(HOP, _span)
	return true


## Driven off its seat it makes for another; without one it goes down.
func _look_for_seat(space: PhysicsDirectSpaceState3D) -> Vector3:
	if _look_t > 0.3 and _find_seat(_p, 2.0, Game.instance.player.camera.global_position, 1.1, space):
		_go(HOP, _span)
		return Vector3.ZERO
	var back := home - _p
	return Vector3(back.x, 0.0, back.z).limit_length(1.0) * 0.4 + Vector3.DOWN * 0.08


## Where a hop from a over `via` to b has come to at u (0..1): off with a flick, and gently down.
static func _hop(a: Vector3, via: Vector3, b: Vector3, u: float) -> Vector3:
	var e := u if a.distance_squared_to(b) < 0.002 else 1.0 - (1.0 - u) * (1.0 - u)
	return a.lerp(via, e).lerp(via.lerp(b, e), e)


## Whether it can hop over `via` to `to`, to sit there as `pose`, without its snout or its tail
## touching anything as it turns (the turns are those of _perched).
func _hop_clear(via: Vector3, to: Vector3, pose: Vector3, span: float, space: PhysicsDirectSpaceState3D) -> bool:
	const STEPS := 18
	var yaw := _yaw
	var pitch := _pitch
	var was := _p
	var nose := _p
	var tail := _p
	var clear := true
	_ray.hit_back_faces = true          # (it may dip into what it sat on)
	for i in STEPS:
		var u := (i + 1.0) / STEPS
		var p := _hop(_p, via, to, u)
		var on := (p - was) * STEPS / span
		was = p
		var look := on.normalized() if u < 0.62 and on.length() > 0.05 else pose
		var k := 0.0 if u <= 0.1 else 1.0 - exp(-(14.0 if u < 0.62 else 9.0) * span / STEPS)
		yaw = lerp_angle(yaw, atan2(-look.x, -look.z), k)
		pitch = lerpf(pitch, asin(clampf(look.y, -1.0, 1.0)), k)
		var f := Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD
		p.y -= 0.04 * sin(u * PI)           # (under way there is a hand's breadth below it)
		var tip := p + f * (_nose + 0.03)
		var end := p - f * (_tail + 0.01)
		# the length of it, and the way its snout and its tail have come since the last look
		if not _hit(end, tip, space).is_empty() or not _hit(tip, end, space).is_empty() or (i > 0 and (not _hit(nose, tip, space).is_empty() or not _hit(tail, end, space).is_empty())):
			clear = false
			break
		nose = tip
		tail = end
	for i in 9 if clear else 0:         # down there it still comes round
		var f := Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD
		yaw = lerp_angle(yaw, atan2(-pose.x, -pose.z), 0.26)
		pitch = lerpf(pitch, asin(clampf(pose.y, -1.0, 1.0)), 0.26)
		if not _hit(to, to + f * (_nose + 0.004), space).is_empty() or not _hit(to, to - f * (_tail + 0.004), space).is_empty():
			clear = false
	_ray.hit_back_faces = false
	return clear


## The way from where it is to a seat, as a hop at `pace` m/s (_from, _via, _span). False when
## something stands in it, or the diver.
func _way_to(spot: Vector3, line: Vector3, pace: float, space: PhysicsDirectSpaceState3D) -> bool:
	var far := spot.distance_to(_p)
	var lift := 1.0 if kind == "hawkfish" else 0.65
	var via := (_p + spot) * 0.5 + Vector3.UP * (0.10 + 0.22 * far) * lift
	via.y = maxf(via.y, maxf(_p.y, spot.y) + 0.12)        # (up and out first, also to a lower one)
	var span := 0.30 + far / pace
	if not _hop_clear(via, spot, line, span, space):
		return false
	var body := SeaCreature.diver_line(Game.instance.player)
	var pass_ := Geometry3D.get_closest_points_between_segments(_p, spot, body[0], body[1])
	if pass_[0].distance_to(pass_[1]) < 0.6 and pass_[0].distance_to(_p) > 0.15:
		return false
	_from = _p
	_via = via
	_span = span
	return true


func _take(spot: Vector3, line: Vector3, up: Vector3, lean: float) -> void:
	_spot = spot
	_pose = line
	_up = up
	_lean = lean


## Somewhere to sit within r of `about`, with a way there from where it is, and not beside the
## diver (eye; INF: it is just there). A hawkfish takes the top of a coral or of a rock that
## stands out, by night rather a low one; a blenny and a scorpionfish bare rock, rather with
## something at their backs; a lizardfish the sand, rather beside a rock. The hop there (_via,
## _span) goes at `pace` m/s.
func _find_seat(about: Vector3, r: float, eye: Vector3, pace: float, space: PhysicsDirectSpaceState3D) -> bool:
	var most := -INF
	var high := -1.0 if SeaCreature._night() > 0.6 else 1.0
	var steep: float = {"hawkfish": 0.50, "blenny": 0.35, "scorpionfish": 0.74, "lizardfish": 0.90}[kind]
	for i in 7:
		var q := about + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf()) * r
		if i < 3 and not perches.is_empty():
			var c: Vector4 = perches[_rng.randi() % perches.size()]
			if Vector2(c.x - about.x, c.z - about.z).length() < r:
				q = Vector3(c.x + _rng.randf_range(-0.12, 0.12), about.y, c.z + _rng.randf_range(-0.12, 0.12))
		if Vector2(q.x - home.x, q.z - home.z).length() > room + 0.8:
			continue
		var h := _hit(Vector3(q.x, about.y + 1.5, q.z), Vector3(q.x, about.y - 3.0, q.z), space)
		if h.is_empty() or (h["normal"] as Vector3).y < steep:
			continue
		var at: Vector3 = h["position"]
		var n: Vector3 = h["normal"]
		if at.y > Water.lowest_surface() - 1.3 or (eye != Vector3.INF and (at.distance_to(eye) < 1.2 or at.distance_to(_p) < 0.3)):
			continue
		if life.fish.any(func(f: ReefFish) -> bool: return f != self and not f._sit.is_empty() and f._spot.distance_to(at) < (float(_sit[8]) if f.kind == kind else 0.3)):
			continue
		var coral := ((h["collider"] as CollisionObject3D).collision_layer & WorldDecor.LIVING) != 0
		var worth := 0.0
		var away := Vector3.ZERO
		if kind == "hawkfish":
			# how far it stands out over what is round it
			var out := 0.0
			for k in 3:
				var s := at + Vector3.RIGHT.rotated(Vector3.UP, (k + _own) * TAU / 3.0) * 0.22
				var g := _hit(s + Vector3.UP * 0.16, s + Vector3.DOWN * 0.45, space)
				out += minf(at.y - (g["position"] as Vector3).y, 0.45) if not g.is_empty() else 0.45
			worth = out / 3.0 * high + (0.20 if coral else 0.0) + 0.14 * _rng.randf() - 0.35 * (1.0 - n.y)
		else:
			var sand := at.y < Terrain.height_fast(at.x, at.z) + 0.05 and Terrain.lava_field(at.x, at.z) < 0.25
			if coral or sand != (kind == "lizardfish"):
				continue
			# what there is to have at its back
			for k in 4:
				var way := Vector3.RIGHT.rotated(Vector3.UP, (k + _own) * TAU / 4.0).slide(n).normalized()
				if not _hit(at + n * 0.05, at + n * 0.05 + way * (_tail + 0.12), space).is_empty():
					away -= way
					worth += 0.25
			worth += (0.1 if _nook.is_empty() else 0.8) * _rng.randf()
		if worth <= most:
			continue
		# along the stone, its tail on it and its head raised
		var along := (away.rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5)) if away.length() > 0.5 else Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU)).slide(n).normalized()
		if along.y < -0.25 and away.length() <= 0.5:
			along = -along
		var t := at - along * _tail * 0.8 + n * 0.06
		var foot := _hit(t, t - n * 0.12, space)
		if foot.is_empty():
			continue
		var line := (at - (foot["position"] as Vector3)).normalized()
		var flat := line
		line = line.rotated(line.cross(n).normalized(), float(_sit[1]))
		var spot := at + n * float(_sit[0]) * size
		if not _hit(spot, spot + line * (_nose + 0.03), space).is_empty() or not _hit(spot, spot - line * _tail, space).is_empty():
			continue
		if kind == "scorpionfish" and _hit(spot + line * _nose * 0.7, spot + line * _nose * 0.7 - n * 0.12, space).is_empty():
			continue                             # (its head lies on the stone too)
		if eye != Vector3.INF and not _way_to(spot, line, pace, space):
			continue
		most = worth
		_flat = flat
		_take(spot, line, n, Basis.looking_at(line, n).get_euler().z)
	return most > -INF


# ----------------------------------------------------------------- swimming

## Swims the way it wants to, round everything that stands or swims there.
func _swim(want: Vector3, delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	var most: float = _cfg[1]
	var was := _p
	var settled := (_mood == FEED or _mood == SLEEP) and _p.distance_to(_spot) < 0.5
	if not settled:
		for f in _near:
			var off := _p - f._p
			var d := off.length()
			var gap := 0.30 + f.girth() + girth()
			if d < gap and not (_mood in [SHADOW, COURT] and f == _foe):
				want += off / maxf(d, 0.02) * 0.5 * (1.0 - d / gap)
		if _big and is_instance_valid(_big) and _big != _cleaned:
			var line := _big._lines(_big.global_position)
			var off := _p - Geometry3D.get_closest_point_to_segment(_p, line[0], line[1])
			var d := off.length()
			if d < 1.1:
				want += off / maxf(d, 0.05) * most * 0.6 * (1.0 - d / 1.1)
				_quick = 6.0
	var diver := _p - _diver_point(pl, _p)
	var far := diver.length()
	if _mood != CHASE and _mood != PUFF and (_mood != SLEEP or bed.is_empty()):
		var shy := float(_cfg[4]) + 0.28 * minf(pl.velocity.length(), 4.0)
		if far < shy:
			var f := 1.0 - far / shy
			want += diver / maxf(far, 0.05) * most * minf(0.25 + 2.2 * f, 1.0) * smoothstep(0.0, 0.25, f)
			_quick = maxf(_quick, 7.0 * minf(1.0, 3.0 * f))
			if f > 0.3 and _mood in [FEED, SLEEP, HANG, STAY]:
				_go(ROAM, 0.0)
				settled = false
	want = want.limit_length(most)
	if not settled and _mood != HANG:
		# it swims where it looks: to go another way it turns first
		var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		var flat := Vector3(want.x, 0.0, want.z)
		if flat.length() > 0.12 and _face == Vector3.ZERO:
			want *= clampf(0.55 + 0.6 * fwd.dot(flat.normalized()), 0.12, 1.0)
	vel = vel.lerp(want, 1.0 - exp(-_quick * delta))
	var l := vel.length()
	if l > 0.004:
		var dir := vel / l
		var h := _hit(_p, _p + dir * (_nose + 0.10 + l * 0.4), space)
		if not h.is_empty():
			var n: Vector3 = h["normal"]
			var gap := ((h["position"] as Vector3) - _p).length() - _nose - 0.015
			if not settled:
				vel = vel.slide(n) + n * 0.10
				if gap < 0.12 and _mood != COURT:
					_mood_t = minf(_mood_t, 0.2)
			if gap < l * delta or not settled:
				var on := vel.dot(dir) * delta
				if on > gap:
					vel -= dir * (on - maxf(gap, 0.0)) / delta
	_p += vel * delta
	if not settled:
		_feel_round(delta, space)
	if _mood != SHADOW or far < 1.2:
		# the diver's body is no way through, nor is its own for him
		var line := PackedVector3Array([_p - Basis.from_euler(Vector3(_pitch, _yaw, 0.0)).z * _nose, _p + Basis.from_euler(Vector3(_pitch, _yaw, 0.0)).z * _tail])
		if far < 0.5 + _nose + 0.4:
			_p = SeaCreature.clear_of(_p, line, SeaCreature.diver_line(pl), 0.40 + girth() * (1.0 + _puffed * 1.2))
	for f in _near:
		# neither is another fish
		if f._p.distance_to(_p) < _tail + f._tail + 0.1:
			var z := Basis.from_euler(Vector3(_pitch, _yaw, 0.0)).z
			var other := f.spine()
			var q := SeaCreature.clear_of(_p, PackedVector3Array([_p - z * _nose, _p + z * _tail]), PackedVector3Array([other[0], other[2]]), (girth() + f.girth()) * 0.95, 0.7)
			_p += (q - _p).limit_length(1.5 * delta)
	_p.y = minf(_p.y, Water.wave_height(_p.x, _p.z) - 0.35 if _p.y > Water.lowest_surface() - 0.8 else _p.y)
	# whatever has pushed it: never through a face of rock
	var step := _p - was
	var far_ := step.length()
	if far_ > 0.0005:
		var h := _hit(was, _p + step / far_ * 0.03, space)
		if not h.is_empty():
			_p = was
			vel = vel.slide(h["normal"]) * 0.5
	_turn(delta, space)
	_place()


## Its belly, its flanks, its tail and its snout feel for the rock, one after the other.
func _feel_round(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	_feel = (_feel + 1) % 5
	var b := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	var wide := girth() + 0.10 + 0.30 * _tail
	match _feel:
		0:
			wide = _belly * (1.0 + _puffed) + 0.12
			var h := _hit(_p, _p + Vector3.DOWN * (wide + 0.6), space)
			_low = (h["position"] as Vector3).y if not h.is_empty() else -INF
			var g := Terrain.height_fast(_p.x, _p.z) + 0.02
			_low = maxf(_low, g) if _p.y > g - 0.3 and Caves.near(_p, 1.0).is_empty() else _low
			return
		1, 2:
			var way := b.x * (1.0 if _feel == 1 else -1.0)
			var h := _hit(_p, _p + way * wide, space)
			if not h.is_empty():
				var n: Vector3 = h["normal"]
				var deep := wide - (h["position"] as Vector3).distance_to(_p)
				vel += n * minf(deep * 3.0, 0.3)
				_p += n * minf(deep, 0.4 * delta)
		3, 4:
			var long := _tail + 0.06 if _feel == 3 else _nose + 0.03
			var h := _hit(_p, _p + b.z * (long if _feel == 3 else -long), space)
			if not h.is_empty():
				var deep := long - (h["position"] as Vector3).distance_to(_p)
				_p += (h["normal"] as Vector3) * minf(deep, 0.8 * delta)
	var under := _low + _belly * (1.0 + _puffed) + 0.05
	if _low > -INF and _p.y < under:
		_p.y = minf(_p.y + 0.6 * delta, under)
		vel.y = maxf(vel.y, 0.0)


func _turn(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	var look := _face if _face != Vector3.ZERO else (vel if vel.length() > 0.05 else Vector3.ZERO)
	var rate: float = _cfg[2]
	if _mood == CHASE or _mood == FLEE:
		rate = maxf(rate, 7.0)
	var was := _yaw
	var tilt := _pitch
	var by := 0.0
	var level := 0.0
	if look != Vector3.ZERO:
		look = look.normalized()
		if Vector2(look.x, look.z).length() > 0.05:
			by = angle_difference(_yaw, atan2(-look.x, -look.z))
			if _round != 0.0 and signf(by) != _round and absf(by) > 0.15:
				by += _round * TAU
			else:
				_round = 0.0
			_yaw = wrapf(_yaw + clampf(by, -PI, PI) * (1.0 - exp(-rate * delta)), -PI, PI)
		level = asin(clampf(look.y, -1.0, 1.0))
		if _face == Vector3.ZERO:
			level = clampf(level, -0.7, 0.7)
	_pitch = lerpf(_pitch, level, 1.0 - exp(-minf(rate, 3.5) * delta))
	if absf(angle_difference(was, _yaw)) + absf(_pitch - tilt) > 0.25 * delta:
		# not where its tail or its snout would sweep through something: it draws away from that,
		# or turns the other way round (hemmed in on all sides, it turns all the same after a while)
		var back := Basis.from_euler(Vector3(_pitch, _yaw, 0.0)).z * (_tail + 0.03)
		var h := _hit(_p, _p + back, space)
		if h.is_empty() and _mood != FEED:
			back *= -(_nose + 0.02) / (_tail + 0.03)
			h = _hit(_p, _p + back, space)
		_held = _held + delta if not h.is_empty() else maxf(_held - 2.0 * delta, 0.0)
		if _held > 0.35 and _round == 0.0 and absf(by) > 0.15:
			_round = -signf(by)
		if not h.is_empty() and fmod(_held, 4.0) < 2.5:
			_yaw = was
			_pitch = tilt
			_p += (h["normal"] as Vector3) * minf(back.length() - (h["position"] as Vector3).distance_to(_p), 0.5 * delta)
	var swing := angle_difference(was, _yaw) / maxf(delta, 0.001)
	_roll = lerpf(_roll, clampf(swing * 0.08, -0.3, 0.3) + (0.30 * _side if _mood == SLEEP and _p.distance_to(_spot) < 0.1 and (kind == "puffer" or not kind in STIFF) else 0.0), 1.0 - exp(-4.0 * delta))
	# as it turns, so it bends; a puffer cannot, nor can a box
	var bend := 0.0 if kind in STIFF else clampf(-swing * 0.16, -0.7, 0.7) * (0.35 if kind == "trumpetfish" else 1.0)
	_curl = _curl.lerp(Vector2(bend, 0.0), 1.0 - exp(-7.0 * delta))


func _place() -> void:
	transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, _roll)).scaled(Vector3.ONE * size), _p)


func _animate(delta: float) -> void:
	var pace: float = _cfg[0]
	var k := vel.length() / pace
	var still := _mood == SLEEP and _p.distance_to(_spot) < 0.1
	_phase += delta * float(_cfg[6]) * (0.18 if still else 0.62 + 0.38 * minf(k, 3.0))
	# at its pace it rows with its pectoral fins and the tail only steers; in a hurry the tail
	# does it all
	var tail := 0.05 if still else 0.20 + 0.30 * minf(k, 1.0) + 0.45 * clampf(k - 1.3, 0.0, 2.6)
	var row := 0.10 if still else lerpf(0.75, 1.0, minf(k, 1.0)) * (1.0 - 0.75 * smoothstep(2.2, 4.0, k))
	if _mood == PUFF:
		row = 1.3
		tail = 0.4
	elif _mood == SIT:
		row = 0.0
		tail = 0.04
		if _dig and _sunk < 1.0:
			tail = 0.8                   # it wriggles itself into the sand
			_phase += delta * 24.0
	elif still and not bed.is_empty():
		row = 0.4                    # it hangs there on its fins
	set_instance_shader_parameter("swim_phase", _phase)
	set_instance_shader_parameter("swim_amount", tail)
	set_instance_shader_parameter("stride", row / tail)
	set_instance_shader_parameter("curl", _curl)
	if kind == "scorpionfish":
		set_instance_shader_parameter("fold", _show * _show * (3.0 - 2.0 * _show))
	elif kind == "lizardfish":
		# in the sand there is only its head to throw it
		_shade.size = Vector3(lerpf(_dark_size.x, 0.040, _sunk), 0.10, lerpf(_dark_size.y, 0.066, _sunk))
		_shade.position = Vector3(0.0, -float(_sit[0]) + 0.012 * _sunk, lerpf(0.004, -0.069, _sunk))
	if kind == "puffer" or kind == "porcupinefish":
		var p := _puffed
		set_instance_shader_parameter("puffed", p * p * (3.0 - 2.0 * p))
