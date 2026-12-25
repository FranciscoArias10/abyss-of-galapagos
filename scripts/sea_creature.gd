class_name SeaCreature
extends Node3D
## The large animals of the open water, each with the day it has in Galápagos:
## - scalloped hammerheads keep together by day, a slow school along the slope, all one way,
##   that bends away from a diver; now and then one of them leaves the others and circles over
##   the rock of the barberfish, which clean it; at night they scatter, each to hunt on its own;
## - eagle rays glide about in small groups and go down to the sand to dig for clams, nose
##   first, in a cloud of silt;
## - green turtles crop the algae of the lava, go up for a few breaths, sleep on the bottom;
## - the bacalao, a grouper, hangs over the reef and comes to look at a diver; at dawn and at
##   dusk it strikes at the small fish, at night it lies low;
## - sea lions dash about, go through the shoals, breathe and play with the diver; at night,
##   and for a while about noon, they are ashore (_on_land).
## The Galápagos shark (GalapagosShark) and its relatives (Requiem), the blacktip (Blacktip), the silky
## (Silky) and the tiger shark (TigerShark), the whale shark (WhaleShark), the oceanic manta (Manta), the
## dog snapper (DogSnapper), the penguin (Penguin) and those of the open sea, the wahoo (Wahoo), the
## sailfish (Sailfish) and the giant sunfish (Sunfish), have scripts of their own; and so have the
## sicklefin devil ray (SicklefinRay), the two stingrays (Stingray) and the bullhead shark (Bullhead).
## No part of them goes through rock, coral, the ground, each other or the diver.

const KINDS := {
	# cruising speed m/s, turn rate, beat of the tail or the wings, metres over the ground
	# [min, max], metres it keeps from the diver
	"shark": [1.3, 0.8, 3.4, Vector2(4.0, 16.0), 5.0],
	"ray": [1.2, 0.8, 2.6, Vector2(1.6, 7.0), 2.6],
	"turtle": [0.65, 0.7, 1.9, Vector2(0.9, 6.0), 0.8],
	"grouper": [0.5, 1.1, 3.0, Vector2(0.6, 2.4), 0.8],
	"dog_snapper": [0.75, 1.2, 3.3, Vector2(0.6, 2.2), 2.4],
	"sea_lion": [2.4, 2.6, 4.4, Vector2(0.9, 7.5), 0.8],
	"galapagos_shark": [1.35, 0.9, 3.9, Vector2(1.5, 9.0), 2.4],
	"manta": [1.25, 0.55, 1.5, Vector2(2.8, 11.0), 2.6],
	"penguin": [1.9, 2.4, 15.0, Vector2(0.6, 6.0), 1.2],
	"wahoo": [1.5, 0.8, 5.2, Vector2(2.2, 12.0), 4.4],
	"sailfish": [1.4, 0.8, 3.4, Vector2(3.0, 20.0), 3.0],
	"sunfish": [0.55, 0.5, 2.2, Vector2(2.2, 12.0), 1.3],
	"sicklefin_ray": [1.3, 0.6, 1.9, Vector2(3.0, 14.0), 2.6],
	"stingray": [0.75, 1.1, 7.6, Vector2(0.34, 0.9), 1.0],
	"marbled_ray": [0.85, 0.9, 5.6, Vector2(0.42, 1.3), 0.9],
	"bullhead": [0.40, 1.3, 4.2, Vector2(0.24, 0.8), 0.35],
	"blacktip": [1.65, 1.2, 6.6, Vector2(1.5, 7.0), 3.4],
	"blacktip_pup": [0.95, 1.7, 8.6, Vector2(0.45, 1.2), 1.9],        # the young ones, in the shallow bays
	"silky": [1.5, 0.95, 4.4, Vector2(3.0, 20.0), 1.7],
	"tiger_shark": [1.1, 0.55, 2.6, Vector2(2.2, 7.0), 1.6],
	"whale_shark": [1.0, 0.25, 0.95, Vector2(5.5, 16.0), 3.0],
}
## Those of the open sea keep so many metres under the surface [min, max], however deep it is
const DEPTHS := {"wahoo": Vector2(4.0, 17.0), "sailfish": Vector2(2.5, 11.0), "sunfish": Vector2(4.0, 16.0), "sicklefin_ray": Vector2(2.5, 12.0),
	"silky": Vector2(3.0, 18.0), "whale_shark": Vector2(7.5, 20.0)}
const MODELS := {"shark": "hammerhead", "ray": "eagle_ray", "turtle": "turtle", "grouper": "grouper", "dog_snapper": "dog_snapper", "sea_lion": "sea_lion", "galapagos_shark": "galapagos_shark", "manta": "manta", "penguin": "penguin",
	"wahoo": "wahoo", "sailfish": "sailfish", "sunfish": "sunfish", "sicklefin_ray": "sicklefin_ray", "stingray": "stingray", "marbled_ray": "marbled_ray", "bullhead": "bullhead",
	"blacktip": "blacktip", "blacktip_pup": "blacktip", "silky": "silky", "tiger_shark": "tiger_shark", "whale_shark": "whale_shark"}
const SIZES := {"shark": Vector2(0.85, 1.15), "ray": Vector2(0.8, 1.2), "turtle": Vector2(0.9, 1.25), "grouper": Vector2(0.8, 1.15), "dog_snapper": Vector2(0.78, 1.18), "sea_lion": Vector2(0.80, 1.08),
	"galapagos_shark": Vector2(0.78, 1.12), "manta": Vector2(0.86, 1.12), "penguin": Vector2(0.93, 1.07), "wahoo": Vector2(0.85, 1.25), "sailfish": Vector2(0.95, 1.20), "sunfish": Vector2(0.95, 1.35),
	"sicklefin_ray": Vector2(0.86, 1.18), "stingray": Vector2(0.74, 1.08), "marbled_ray": Vector2(0.80, 1.16), "bullhead": Vector2(0.70, 1.08),
	"blacktip": Vector2(0.90, 1.28), "blacktip_pup": Vector2(0.46, 0.62), "silky": Vector2(0.82, 1.16), "tiger_shark": Vector2(0.86, 1.16), "whale_shark": Vector2(0.88, 1.06)}
## The solid part of each at size 1: where it begins and ends (z), how thick it is, how far out to
## the sides it goes on and, of a sunfish, how far up and down (m)
const TRUNK := {
	"shark": [-1.20, 1.25, 0.22, 0.0], "ray": [-0.42, 0.55, 0.12, 0.80], "turtle": [-0.56, 0.50, 0.13, 0.28],
	"grouper": [-0.36, 0.38, 0.13, 0.0], "dog_snapper": [-0.38, 0.36, 0.13, 0.0], "sea_lion": [-0.72, 1.00, 0.17, 0.0], "galapagos_shark": [-1.02, 1.05, 0.165, 0.0], "manta": [-0.95, 1.00, 0.20, 1.60],
	"penguin": [-0.24, 0.20, 0.062, 0.0],
	"wahoo": [-0.66, 0.52, 0.085, 0.0], "sailfish": [-1.10, 0.86, 0.105, 0.0], "sunfish": [-1.02, 0.82, 0.24, 0.0, 0.52],
	"sicklefin_ray": [-0.60, 0.62, 0.12, 0.92], "stingray": [-0.38, 0.38, 0.050, 0.36], "marbled_ray": [-0.62, 0.58, 0.085, 0.58], "bullhead": [-0.37, 0.28, 0.068, 0.0],
	"blacktip": [-0.655, 0.66, 0.122, 0.0], "blacktip_pup": [-0.655, 0.66, 0.122, 0.0], "silky": [-1.04, 1.02, 0.148, 0.0], "tiger_shark": [-1.64, 1.66, 0.33, 0.0], "whale_shark": [-5.0, 4.6, 1.02, 0.0],
}
## Metres from its middle to its snout (at size 1), of those so long that it matters where along it something is
const LONG := {"tiger_shark": 1.7, "whale_shark": 5.28}
const ROOM := {"grouper": 0.6, "dog_snapper": 0.6, "sea_lion": 0.85, "turtle": 0.95, "manta": 2.7, "penguin": 0.45, "wahoo": 1.3, "sailfish": 1.8, "sunfish": 1.9, "sicklefin_ray": 1.7, "stingray": 0.62, "marbled_ray": 0.92, "bullhead": 0.32,
	"blacktip": 1.1, "blacktip_pup": 0.55, "silky": 1.5, "tiger_shark": 2.1, "whale_shark": 4.5}     # metres it keeps from the rocks; the others 1.45
const BERTH := {"manta": 1.7, "penguin": -0.75, "sunfish": 0.5, "sicklefin_ray": 0.9, "bullhead": -0.6, "blacktip_pup": -0.45, "tiger_shark": 0.5, "whale_shark": 1.1}      # metres more that the others leave it, for its wings; or less
const FEARED := {"tiger_shark": 3.2}      # and more yet, those it could eat
const SHOAL := {"manta": -6.4, "galapagos_shark": -4.4, "penguin": -1.2, "wahoo": -13.0, "sailfish": -14.0, "sunfish": -8.5, "sicklefin_ray": -10.0, "stingray": -2.0, "marbled_ray": -2.8, "bullhead": -2.6,
	"blacktip": -3.6, "blacktip_pup": -1.8, "silky": -15.0, "tiger_shark": -6.0, "whale_shark": -20.0}     # where the ground lies higher than this it turns back; the others -3.8
const SUPPLE := {"grouper": 0.7, "dog_snapper": 0.7, "sea_lion": 1.25, "wahoo": 0.45, "sailfish": 0.40, "bullhead": 0.95, "blacktip": 0.50, "blacktip_pup": 0.65, "silky": 0.45, "tiger_shark": 0.38}   # radians their body bends at most into a turn
const LEAN := {"ray": 0.9, "grouper": 0.08, "dog_snapper": 0.12, "manta": 1.7, "penguin": 0.25, "wahoo": 0.25, "sailfish": 0.30, "sicklefin_ray": 1.5, "bullhead": 0.12, "tiger_shark": 0.3}     # how much it leans into a turn; the others 0.4
const PATIENCE := {"dog_snapper": 50.0, "bullhead": 60.0, "stingray": 28.0, "marbled_ray": 28.0}     # seconds it takes at most to get to its place; the others 16
const STEEP := {"sea_lion": 0.85, "penguin": 0.85, "grouper": 0.2, "dog_snapper": 0.2, "sicklefin_ray": 0.75, "bullhead": 0.3}      # how far up or down it points; the others 0.45
const FORE := {"bullhead": 0.6, "stingray": 0.8, "marbled_ray": 1.1}      # metres before it where it feels the ground rise; the others 2
const OVER := 3.4             # metres over its place on the ground at which it comes (_find_place)
## Who comes to be cleaned: the room it needs round its place, how far that is over the rocks,
## the circle it swims there (m) and its pace (m/s)
const CLEANED := {"manta": [3.4, 1.9, 2.7, 0.46], "shark": [3.0, 1.6, 2.3, 0.60], "sunfish": [2.2, 2.1, 0.0, 0.0]}
## A hammerhead from its gills to behind its first fin: where, half its width, half its height, its middle (m at size 1)
const SLICES := [[-0.71, 0.162, 0.158, 0.016], [-0.30, 0.195, 0.201, 0.022], [0.19, 0.136, 0.155, 0.019]]
const FLESH := 32            # the physics layer of the bodies of the animals: the diver bumps into them
const OUT_OF_THE_GARDEN := ["shark", "galapagos_shark", "manta", "blacktip", "blacktip_pup", "silky", "tiger_shark"]      # (Camano: it is for quiet animals)
enum {ROAM, VISIT, BREATHE, FEED, REST, STRIKE, ASHORE, WARN, BOLT, SKIM, CLEAN, LEAP, STALK, DIVE, BASK}
const MOODS := ["roam", "visit", "breathe", "feed", "rest", "strike", "ashore", "warn", "bolt", "skim", "clean", "leap", "stalk", "dive", "bask"]

static var all: Array[SeaCreature] = []
static var _about: Array[SeaCreature] = []       # those of them that are not far from the diver (about)...
static var _about_f := -100                      # ...and the frame when they were looked up

var kind := "shark"
var home := Vector3.ZERO
var radius := 60.0
var size := 1.0
var vel := Vector3.ZERO
var target := Vector3.ZERO
var pack: Array[SeaCreature] = []        # those it keeps company with; the first one leads
var bed := Transform3D()                 # the ground where a sea lion lies, its head to -z; without one it is just away
var idle := false                        # it spends the day there too, but for a bath
var _began := false                      # the game goes on: from now on nobody sees it come or go
var _slot := Vector3.ZERO    # its place in the company: to the right of the leader, over it, behind it
var _rng := RandomNumberGenerator.new()
var _own := 0.0              # 0..1: no two of them do a thing at the same time
var _body: MeshInstance3D
var _flesh: AnimatableBody3D
var _phase := 0.0
var _retarget := 0.0
var _bank := 0.0
var _turn := 0.0
var _cfg: Array
var _ray := PhysicsRayQueryParameters3D.new()   # sensor against the rocks, the corals and the seabed
var _idle_t := 0.0           # time since it last moved
var _hold := 0.0             # how long until it is looked at again
var _mood := ROAM
var _mood_t := 0.0           # seconds until it may change
var _rest := 0.0             # seconds it stays where it is
var _air := 0.0              # seconds until it has to go up to breathe
var _clock := 0.0
var _place := Vector3.ZERO   # x, z and heading of its place on the ground (_find_place)
var _late := 0.0             # how long it has been on its way there
var _room := true            # foraging, it can go on straight ahead
var _room_t := 0.0
var _low := 0.0              # metres over the ground under which it does not swim, just now
var _under := 1.35           # and under the surface over which it does not
var _near: Array[SeaCreature] = []       # the others about
var _near_t := 0.0
var _nod := Vector2.ZERO
var _silt: GPUParticles3D
var _silt_t := 0.0
var _ring := 1.0             # which way round the diver
var _spin := 0.0             # how far a sea lion has rolled over, and is going to
var _spin_v := 0.0
var _spin_to := 0.0
var _spin_t := 0.0
var _bubbles: GPUParticles3D
var _bubble_t := 0.0
var _curl := Vector2.ZERO    # how the body is bent (to its right and up)
var _new_here := 3.0         # seconds left of its first ones near the diver
static var _ball := SphereShape3D.new()
static var _ball_q := PhysicsShapeQueryParameters3D.new()
var _was_fwd := Vector3.ZERO
var _station := Vector3.INF   # the middle of its circle over the fish that clean it


# ----------------------------------------------------------------- bodies

## Gives an animal a body of this shape, `at` its middle, that goes where it goes.
static func flesh(of: Node3D, shape: Shape3D, at := Vector3.ZERO) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = "Flesh"
	body.sync_to_physics = false
	body.collision_layer = FLESH
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = at
	body.add_child(cs)
	of.add_child(body)
	body.process_mode = Node.PROCESS_MODE_DISABLED
	return body


## The shape of a trunk from z0 to z1, r thick, that reaches `wide` farther to both sides, `tall` up and down.
static func trunk(z0: float, z1: float, r: float, wide := 0.0, tall := 0.0) -> Shape3D:
	var pts := PackedVector3Array()
	for e: Array in [[0.0, 0.35], [0.16, 1.0], [0.66, 1.0], [1.0, 0.35]]:
		for i in 6:
			var a := i * TAU / 6.0
			var full := (float(e[1]) - 0.35) / 0.65
			pts.append(Vector3(cos(a) * r * float(e[1]) + signf(cos(a)) * wide * full, sin(a) * r * float(e[1]) + (signf(sin(a)) * tall * full if absf(sin(a)) > 0.1 else 0.0), lerpf(z0, z1, e[0])))
	var hull := ConvexPolygonShape3D.new()
	hull.points = pts
	return hull


## Out of the diver's reach a body is no part of the physics.
static func wake(body: AnimatableBody3D, near: bool) -> void:
	var mode := Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
	if body.process_mode != mode:
		body.process_mode = mode


## p, moved so far that the lines `own` (pairs of points, for an animal at p) come no nearer
## than gap to the lines `other`; `share` of the way, when the other one moves too.
static func clear_of(p: Vector3, own: PackedVector3Array, other: PackedVector3Array, gap: float, share := 1.0) -> Vector3:
	var moved := Vector3.ZERO
	for i in range(0, own.size(), 2):
		for j in range(0, other.size(), 2):
			var q := Geometry3D.get_closest_points_between_segments(own[i] + moved, own[i + 1] + moved, other[j], other[j + 1])
			var off := q[0] - q[1]
			var d := off.length()
			if d < gap:
				moved += (off / d if d > 0.001 else Vector3.UP) * (gap - d) * share
	return p + moved


## The middle line of the diver.
static func diver_line(pl: Player) -> PackedVector3Array:
	var c := pl.global_position
	return PackedVector3Array([c + Vector3.DOWN * 0.35, c + Vector3.UP * 0.45])


## The point of it that is nearest to p: of a long one, on the line through it; of the others, its middle.
func nearest_to(p: Vector3) -> Vector3:
	if not LONG.has(kind):
		return global_position
	var on := global_transform.basis.z.normalized() * size
	return Geometry3D.get_closest_point_to_segment(p, global_position + on * float(TRUNK[kind][0]), global_position + on * float(TRUNK[kind][1]))


## Whether no other animal is on the straight way there: who dashes at something sees nothing else.
func _free_way(to: Vector3) -> bool:
	var p := global_position
	for c in about():
		if c == self or c.global_position.distance_squared_to(p) > 1600.0:
			continue
		var on := c._lines(c.global_position)
		for i in range(0, on.size(), 2):
			var q := Geometry3D.get_closest_points_between_segments(p, to, on[i], on[i + 1])
			if q[0].distance_to(q[1]) < 0.6 + float(TRUNK[c.kind][2]) * c.size:
				return false
	return true


## The lines through the solid part of it when it is at p.
func _lines(p: Vector3) -> PackedVector3Array:
	var t: Array = TRUNK[kind]
	var b := global_transform.basis
	var out := PackedVector3Array([p + b.z * float(t[0]) * size, p + b.z * float(t[1]) * size])
	if float(t[3]) > 0.0:
		var x := b.x * float(t[3]) * size
		out.append(p - x)
		out.append(p + x)
	if t.size() > 4:
		var y := b.y * float(t[4]) * size
		out.append(p - y)
		out.append(p + y)
	return out


# ----------------------------------------------------------------- setting up

func setup(k: String, home_pos: Vector3, seed_v: int, area := 60.0) -> void:
	kind = k
	home = home_pos
	radius = area
	_rng.seed = seed_v
	_cfg = KINDS[kind]
	position = home_pos
	_phase = _rng.randf() * TAU
	_ray.collision_mask = 1 | WorldDecor.LIVING
	_ray.hit_back_faces = false   # from inside a rock (spawned there) it can swim out


## n of a kind that keep together, about p.
static func company(root: Node3D, rng: RandomNumberGenerator, k: String, p: Vector3, n: int, area: float) -> void:
	var pack_: Array[SeaCreature] = []
	for i in n:
		var c := SeaCreature.new()
		# one ahead, the others behind it to both sides, row after row
		var row := (i + 1) / 2
		var gap := 2.7 if k == "shark" else 2.4
		c._slot = Vector3(gap * (0.5 * row + 0.45 * (row % 3)) * (1.0 if i % 2 == 0 else -1.0), rng.randf_range(-1.1, 1.1), gap * row * 0.72)
		c.setup(k, p + Vector3(c._slot.x, 0.0, c._slot.z), rng.randi(), area)
		c.home = p
		pack_.append(c)
	for c in pack_:
		c.pack = pack_
		root.add_child(c)


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)
	_about.erase(self)


## Those near enough to the diver to be up to something; the others sleep (FarOff). Who wants to
## know who is beside it looks here, a few times a second, and not through a thousand.
static func about() -> Array[SeaCreature]:
	if Game.instance == null or Game.instance.player == null:
		return all
	var f := Engine.get_process_frames()
	if absi(f - _about_f) > 12:
		_about_f = f
		var p := Game.instance.player.global_position
		var some: Array[SeaCreature] = []
		for c in all:
			if c.global_position.distance_squared_to(p) < 32400.0:
				some.append(c)
		_about = some
	return _about


func _ready() -> void:
	add_to_group("sea_creatures")
	_own = _rng.randf()
	size = _rng.randf_range((SIZES[kind] as Vector2).x, (SIZES[kind] as Vector2).y)
	_body = MeshInstance3D.new()
	_body.mesh = Fauna.mesh(MODELS[kind])
	_body.scale = Vector3.ONE * size
	_body.visibility_range_end = 140.0
	add_child(_body)
	var t: Array = TRUNK[kind]
	_flesh = flesh(self, trunk(float(t[0]) * size, float(t[1]) * size, float(t[2]) * size, float(t[3]) * size, float(t[4]) * size if t.size() > 4 else 0.0))
	_clock = _rng.randf() * 100.0
	_near_t = _rng.randf() * 0.4
	_mood_t = _rng.randf_range(4.0, 40.0)
	_air = _rng.randf_range(15.0, 80.0)
	_low = (_cfg[3] as Vector2).x
	if kind == "sea_lion":
		_bubbles = AssetFactory.make_bubbles(34, 3.2, 0.055, Vector3(0.05, 0.03, 0.05), 0.35)
		_bubbles.position = Vector3(0.0, 0.05, -0.98)
		_body.add_child(_bubbles)
	_pick_target()
	vel = (target - position).normalized() * float(_cfg[0])


static func _hour() -> float:
	return Game.instance.time_of_day if Game.instance else 11.0


## 0 by day .. 1 at night.
static func _night() -> float:
	return 1.0 - Game.instance.daylight if Game.instance else 0.0


func _pick_target() -> void:
	var r := radius * (1.7 if kind == "shark" and _night() > 0.5 else 1.0)
	var alt: Vector2 = _cfg[3]
	target = Vector3.INF
	_retarget = _rng.randf_range(12.0, 25.0)
	if kind == "sea_lion" and not _time_ashore() and _rng.randf() < 0.45:
		var shoal := FishSchool.nearest(position, 40.0)
		if shoal:
			# straight through a shoal: it opens before it and closes again behind
			target = shoal.middle()
			_retarget = 9.0
	var ahead := Vector2(vel.x, vel.z).normalized()
	var leaving := kind == "sea_lion" and _time_ashore() and Game.instance != null
	var most := -INF
	for i in 10 if target == Vector3.INF else 0:   # stay in the water: no targets on the islands or in the shallows
		var p := home + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf()) * r
		var g := Terrain.height_at(p.x, p.z)
		if g > _shoalest() - 1.2 or (kind in OUT_OF_THE_GARDEN and Camano.edge(p.x, p.z) < 3.0):
			continue
		# rather ahead of it than behind, and a good way off
		var to := Vector2(p.x - position.x, p.z - position.z)
		var score := to.normalized().dot(ahead) + 0.7 * minf(to.length() / r, 1.0) + _rng.randf() * 0.6
		if leaving:
			score = p.distance_to(Game.instance.player.global_position)
		if score > most:
			most = score
			target = Vector3(p.x, g, p.z)
	if target == Vector3.INF:
		target = Vector3(home.x, Terrain.height_at(home.x, home.z), home.z)
	if DEPTHS.has(kind):
		target.y = maxf(target.y + alt.x, -_rng.randf_range((DEPTHS[kind] as Vector2).x, (DEPTHS[kind] as Vector2).y))
	elif most > -INF or target.y <= Terrain.height_at(target.x, target.z) + 0.1:
		target.y = minf(target.y + _rng.randf_range(alt.x, alt.y), -3.0)


# ----------------------------------------------------------------- frame by frame

func _process(delta: float) -> void:
	# out of sight it goes on with its day, once a second and without haste; far off, every few frames
	_idle_t += delta
	if _idle_t < _hold:
		return
	delta = minf(_idle_t, 0.25)
	_idle_t = 0.0
	var pl: Player = Game.instance.player if Game.instance else null
	var away := pl.global_position.distance_to(global_position) if pl else 0.0
	var far := away > 160.0
	_hold = _pace(away)
	if far:
		FarOff.sleep(self, _hold)
	visible = not far and (_mood != ASHORE or bed.origin != Vector3.ZERO)
	wake(_flesh, visible and away < 15.0 + float(TRUNK[kind][1]) * size)
	_clock += delta
	_mood_t -= delta
	_air -= delta
	_retarget -= delta
	if _new_here > 0.0 and not far and _mood == ROAM:
		_new_here -= delta
		if float(ROOM.get(kind, 1.45)) >= 1.0:
			_come_free()
	if kind == "sea_lion":
		var ashore := _on_land(delta, pl, away)
		_began = true
		if ashore:
			return
	if _retarget <= 0.0 or global_position.distance_to(target) < (1.0 if kind == "grouper" else 4.0):
		_pick_target()
		if kind == "grouper":
			_rest = _rng.randf_range(4.0, 16.0)
	var want := _mind(delta, pl, far)
	if _mood == FEED or _mood == REST:
		if _settle(delta):
			_animate(delta, 0.0)
			return
		var to := _approach()
		want = to.normalized() * float(_cfg[0]) * clampf(to.length(), 0.4, 1.0)
		_late += delta
		if _late > float(PATIENCE.get(kind, 16.0)):
			_mood = ROAM           # there is no getting there
			_mood_t = 5.0
	# (one that lives in vaults and tunnels needs to see their walls wherever the diver is)
	_swim(want, delta, pl, null if away > 90.0 and kind != "dog_snapper" else get_world_3d().direct_space_state)
	if not far:
		_turn_to(delta)
		_animate(delta, vel.length())


## It was put here before the rocks were, and may find itself among them: up, until nothing touches it.
func _come_free() -> void:
	_ball.radius = maxf(1.0, float(TRUNK[kind][1])) * size + 0.15
	_ball_q.shape = _ball
	_ball_q.collision_mask = _ray.collision_mask
	var space := get_world_3d().direct_space_state
	for i in 12:
		_ball_q.transform.origin = global_position
		if global_position.y > -2.5 or space.intersect_shape(_ball_q, 1).is_empty():
			return
		global_position.y += 0.7


## The way to its place on the ground: over whatever lies between, and down when it is there.
func _approach() -> Vector3:
	var to := _pose().origin - global_position
	to.y += 0.8 + clampf(1.2 * Vector2(to.x, to.z).length() - 1.6, 0.0, OVER)
	return to


## Seconds from one look at it to the next, that far from the diver.
func _pace(away: float) -> float:
	return 0.9 + 0.2 * _own if away > 160.0 else (0.0 if away < 26.0 else (0.03 if away < 50.0 else (0.055 if away < 85.0 else 0.12)))


## Back from FarOff after so many seconds.
func slept(seconds: float) -> void:
	_idle_t += seconds


## What it does next: how it wants to swim, m/s.
func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	match kind:
		"shark", "ray":
			return _keep_company(delta, far)
		"turtle":
			return _browse(delta, pl, far)
		"grouper":
			return _hang_about(delta, pl, far)
	return _play(delta, pl, far)


## `want`, but no more than `most` radians to the side of the way it goes already: a big animal
## turns round in an arc, never on the spot.
func _arc(want: Vector3, most: float) -> Vector3:
	var on := Vector3(vel.x, 0.0, vel.z)
	if on.length() < 0.1:
		on = -global_transform.basis.z
		on.y = 0.0
	var flat := Vector3(want.x, 0.0, want.z)
	var a := on.signed_angle_to(flat, Vector3.UP)
	if absf(a) <= most:
		return want
	flat = on.normalized().rotated(Vector3.UP, most * signf(a)) * flat.length()
	return Vector3(flat.x, want.y, flat.z)


## Whether it keeps its distance from the diver, just now.
func _wary() -> bool:
	return _mood != VISIT


## How far ahead of it (m) what stands in its way is of any concern to it. 0: it goes nowhere.
func _sight() -> float:
	return INF


## The same way, but low over the ground, up and down with it: so go those that live on the bottom.
func _hug(on: Vector3) -> Vector3:
	var p := global_position
	var alt: Vector2 = _cfg[3]
	var flat := Vector3(on.x, 0.0, on.z).normalized() * 1.4
	var h := maxf(Terrain.height_fast(p.x, p.z), Terrain.height_fast(p.x + flat.x, p.z + flat.z)) + lerpf(alt.x, alt.y, 0.45 + 0.35 * sin(0.21 * _clock + _own * 9.0))
	on.y = clampf(0.9 * (h - p.y), -0.5, 0.5) * float(_cfg[0])
	return on


## Where the ground lies higher than this it turns back.
func _shoalest() -> float:
	return SHOAL.get(kind, -3.8)


## How many metres under the surface it stays; to breathe it puts its nose out.
func _draught() -> float:
	if _mood == BREATHE:
		return 0.02 if kind == "sea_lion" else 0.09
	return 0.6 if kind == "sea_lion" else 1.1


## Swims the way it wants to, round everything that stands or swims there.
func _swim(desired: Vector3, delta: float, pl: Player, space: PhysicsDirectSpaceState3D) -> void:
	var here := global_position
	var speed: float = _cfg[0]
	var landing := _mood == FEED or _mood == REST
	# out of the diver's way, and out of each other's
	var shy: float = _cfg[4] * (0.45 if _mood == CLEAN and kind == "shark" else 1.0)
	if pl and _wary():
		var away := here - pl.global_position
		var d := away.length()
		if d < shy * 2.0:
			desired += away / maxf(d, 0.1) * speed * 1.6 * (1.0 - d / (shy * 2.0))
	if space:
		_look_round(delta)
	for c in _near:
		var off := here - c.nearest_to(here)
		var d := off.length()
		var room := 1.1 * (size + c.size) + float(BERTH.get(kind, 0.0)) + float(BERTH.get(c.kind, 0.0)) + (float(FEARED.get(c.kind, 0.0)) if not LONG.has(kind) else 0.0)
		if d < room and c._mood != LEAP:
			desired += off / maxf(d, 0.1) * speed * 0.9 * (1.0 - d / room)
	# round islands and rocks, well before it gets there
	var dir_n := desired.normalized() if desired.length_squared() > 0.001 else Vector3.FORWARD
	var room: float = ROOM.get(kind, 1.45)
	var nimble := 0.5 if room < 0.5 else 1.0                     # a small one turns in time
	var sight := _sight()
	var long: float = size * float(LONG.get(kind, 0.0))
	var ahead := here + dir_n * minf(1.6 if landing else 4.8 * nimble + 0.6 * long, sight)
	var g_ahead := Terrain.height_fast(ahead.x, ahead.z)
	var shoal := _shoalest()
	if sight > 0.0 and (g_ahead > shoal or WorldDecor.is_blocked(ahead.x, ahead.z, room + 0.15, ahead.y)):
		var tn := Terrain.normal_fast(ahead.x, ahead.z)
		var away_slope := Vector3(tn.x, 0.0, tn.z)
		if away_slope.length_squared() < 0.01 or g_ahead <= shoal:
			away_slope = dir_n.cross(Vector3.UP)
		desired = (away_slope.normalized() * 0.85 + Vector3(0.0, 0.28, 0.0)).normalized() * speed
		_retarget = minf(_retarget, 0.5)
	# ray sensors against the real collision: a rock face ahead turns the swim
	# along it (cave and tunnel walls, roofs and overhangs, which the footprint
	# columns can't tell), and below no step ever crosses a face
	var wide := float(TRUNK[kind][3]) * size if float(TRUNK[kind][3]) > 1.0 else 0.0
	var body_r := maxf(0.6 + 0.25 * speed, maxf(wide, long)) if room > 1.0 else room * 0.75
	if space and sight > 0.0:
		_ray.from = here
		_ray.to = here + dir_n * minf((3.0 + speed * 1.2) * nimble + long if not landing else 1.2, sight)
		var hit := space.intersect_ray(_ray)
		if not hit.is_empty():
			var hn: Vector3 = hit["normal"]
			desired = (desired.slide(hn) + hn * speed * 0.6).normalized() * speed
			_retarget = minf(_retarget, 1.0)
	vel = vel.lerp(desired, 1.0 - exp(-float(_cfg[1]) * (3.0 if _mood == STRIKE or _mood == BOLT else 1.0) * delta))
	var p := here + vel * delta
	var alt: Vector2 = _cfg[3]
	# off the rocks, by their footprints (the rays see their real faces)
	var pushed := WorldDecor.push_out_of_rocks(p, room)
	if pushed.distance_squared_to(p) > 0.0001:
		var defl := (pushed - p).normalized()
		p += (pushed - p).limit_length(1.5 * speed * delta)
		vel = (vel - defl * minf(0.0, vel.dot(defl)) * 1.4).normalized() * speed
	var base: Base = Game.instance.base if Game.instance else null
	if base and base.is_point_inside(p):
		var away_b := Vector3(here.x - p.x, 0.25, here.z - p.z).normalized()
		p = here + away_b * speed * delta
		vel = away_b * speed
	# a body is no way through: neither the diver's nor another animal's
	if pl and p.distance_to(pl.global_position) < 4.0 + maxf(wide, long):
		p = clear_of(p, _lines(p), diver_line(pl), 0.42 + float(TRUNK[kind][2]) * size + 0.35 * wide)
	for c in _near:
		if c.nearest_to(p).distance_to(p) < 1.6 * (size + c.size) + float(BERTH.get(kind, 0.0)) + float(BERTH.get(c.kind, 0.0)):
			var q := clear_of(p, _lines(p), c._lines(c.global_position), float(TRUNK[kind][2]) * size + float(TRUNK[c.kind][2]) * c.size + 0.1, 0.6)
			p += (q - p).limit_length(maxf(2.5, 0.7 * vel.length()) * delta)          # (sooner when it dashes)
	var g := Terrain.height_fast(p.x, p.z)
	if g > shoal + 0.6:   # hard water-only barrier: never beach or clip into sand slopes
		var tn := Terrain.normal_fast(p.x, p.z)
		var push_dir := Vector3(tn.x, 0.0, tn.z)
		if push_dir.length_squared() < 0.01:
			push_dir = Vector3(home.x - p.x, 0.0, home.z - p.z)
		push_dir = push_dir.normalized()
		p.x = here.x + push_dir.x * speed * delta
		p.z = here.z + push_dir.z * speed * delta
		vel = push_dir * speed
		g = Terrain.height_fast(p.x, p.z)
		_retarget = 0.0
	var fwd_h := Vector3(vel.x, 0.0, vel.z)
	fwd_h = fwd_h.normalized() if fwd_h.length_squared() > 0.001 else Vector3.FORWARD
	var fore: float = FORE.get(kind, 2.0)
	var shove := 2.5 if fore >= 2.0 else 0.9            # m/s, off what it has come too close to
	var g_nose := Terrain.height_fast(p.x + fwd_h.x * fore, p.z + fwd_h.z * fore)
	_low = move_toward(_low, 0.45 if landing and _place_near(p, 5.0) else (1.5 if _mood == CLEAN and kind == "shark" else alt.x), 0.5 * delta)
	if wide > 0.0:
		# neither do the tips of its wings touch the slope
		var tip := global_transform.basis.x * wide * 1.3
		g_nose = maxf(g_nose, maxf(Terrain.height_fast(p.x + tip.x, p.z + tip.z) - tip.y, Terrain.height_fast(p.x - tip.x, p.z - tip.z) + tip.y) - 1.1)
	var min_y := maxf(g, g_nose) + _low
	# the waves only matter within reach of the lowest the surface gets
	_under = move_toward(_under, _draught(), 0.7 * delta)
	var max_y := 999.0 if p.y < Water.lowest_surface() - maxf(1.4, _under + 0.3) else Water.wave_height(p.x, p.z) - _under
	min_y = minf(min_y, maxf(max_y, g + float(TRUNK[kind][2]) * size))      # (in the shallows it stays under water rather than off the ground)
	if p.y < min_y:
		# up to it without haste; at once only off the ground that is right under it
		p.y = maxf(maxf(minf(min_y, p.y + (0.4 + speed) * delta), g + float(TRUNK[kind][2]) * size), minf(maxf(g, g_nose) + minf(0.3, 0.6 * alt.x), p.y + shove * delta))
		vel.y = maxf(vel.y, 0.0)
	if p.y > max_y:
		p.y = maxf(min_y, max_y)
		vel.y = minf(vel.y, 0.0)
	if space:
		var step := p - here
		var sl := step.length()
		if sl > 0.0001:
			var sd := step / sl
			_ray.from = here
			_ray.to = p + sd * body_r
			var sh := space.intersect_ray(_ray)
			if not sh.is_empty():
				var hn: Vector3 = sh["normal"]
				p = here + sd * maxf(0.0, ((sh["position"] as Vector3) - here).dot(sd) - body_r)
				vel = vel.slide(hn)
				# the body's width off that face too, not only its nose: sliding
				# along a wall at a glancing angle would creep up to it
				_ray.from = p
				_ray.to = p - hn * body_r
				var bh := space.intersect_ray(_ray)
				if not bh.is_empty():
					var gap := p.distance_to(bh["position"])
					var off := body_r - gap
					_ray.to = p + hn * (off + 0.3)
					var oh := space.intersect_ray(_ray)
					if not oh.is_empty():          # (in a narrow place, no further than to the middle of it)
						off = minf(off, 0.5 * (p.distance_to(oh["position"]) - gap))
					p += hn * clampf(off, 0.0, shove * delta)      # (not at one bound, off the ground)
	if not has_meta("freeze_speed"):   # test screenshots hold the pose
		global_position = p


## The others within reach, looked up a few times a second.
func _look_round(delta: float) -> void:
	_near_t -= delta
	if _near_t > 0.0:
		return
	_near_t = 0.4
	_near.clear()
	for c in about():
		if c != self and c._mood != ASHORE and c.nearest_to(global_position).distance_squared_to(global_position) < 64.0:
			_near.append(c)


## Turns towards b, with so much haste and no faster than so many radians a second.
func _come_round(b: Basis, haste: float, most: float, delta: float) -> void:
	var now := global_transform.basis.orthonormalized()
	var angle := now.get_rotation_quaternion().angle_to(b.get_rotation_quaternion())
	global_transform.basis = now.slerp(b, minf(1.0 - exp(-haste * delta), most * delta / maxf(angle, 0.001)))


## Heads the way it swims, and leans into its turns.
func _turn_to(delta: float) -> void:
	if vel.length() < 0.05 or has_meta("freeze_speed"):
		return
	var old_fwd := -global_transform.basis.z
	var p := global_position
	var fwd := vel.normalized()
	var steep: float = STEEP.get(kind, 0.45)
	var low := Terrain.height_fast(p.x + fwd.x * 1.5, p.z + fwd.z * 1.5)
	var min_fy := -0.05 if p.y < low + (2.0 if (size > 1.0 or kind == "shark") and kind != "penguin" else 0.9) else -steep
	fwd.y = clampf(fwd.y, min_fy, steep)
	var yaw_rate := old_fwd.signed_angle_to(fwd, Vector3.UP) / maxf(delta, 0.001)
	var most := 0.95 if kind == "manta" else 0.6
	var lean := clampf(-yaw_rate * float(LEAN.get(kind, 0.4)), -most, most)
	if _mood == CLEAN and kind == "shark":
		lean += 0.42 * sin(_clock * 0.38)       # it shows them one side and then the other
	_bank = lerpf(_bank, lean, 1.0 - exp(-2.0 * delta))
	_turn = lerpf(_turn, clampf(yaw_rate * 0.6, -0.5, 0.5), 1.0 - exp(-3.0 * delta))
	var b := Basis.looking_at(fwd.normalized(), Vector3.UP)
	b = b.rotated(fwd.normalized(), _bank)
	var nimble := kind in ["sea_lion", "penguin"] or _mood == STRIKE
	_come_round(b, 5.0 if nimble else 2.5, 12.0 if nimble else (5.0 if _mood == BOLT and not LONG.has(kind) else 2.4), delta)


func _animate(delta: float, spd: float) -> void:
	var speed: float = _cfg[0]
	var k := spd / speed
	var rate := 0.55 + 0.45 * k
	var amount := clampf(0.6 + k * 0.4, 0.5, 1.2)
	var nod := Vector2.ZERO
	match kind:
		"shark", "galapagos_shark", "blacktip", "blacktip_pup", "silky", "tiger_shark":
			amount = clampf(0.35 + 0.55 * k, 0.4, 1.2)
		"grouper", "dog_snapper":
			amount = clampf(0.22 + 0.85 * k, 0.2, 1.6)
		"turtle":
			# a stroke or two, then it glides
			amount = lerpf(0.15, 1.0, smoothstep(-0.5, 0.3, sin(_phase * 0.31))) * clampf(0.3 + k, 0.3, 1.2)
			if _mood == BREATHE and _under < 0.4:
				nod.x = 0.42
		"sea_lion":
			# a few strokes of its fore flippers, then it glides
			amount *= lerpf(0.30, 1.15, smoothstep(-0.35, 0.35, sin(_phase * 0.23)))
			_roll_over(delta)
	if (_mood == FEED or _mood == REST) and spd < 0.01:
		amount = 0.04 if _mood == REST else (0.30 if kind == "ray" else 0.16)
		rate = 0.45 if _mood == REST else 0.8
		if kind == "turtle" and _mood == FEED:
			# down to the algae, a tug sideways, and it chews
			var bite := fposmod(_clock / 2.6 + _own, 1.0)
			nod = Vector2(-0.34 + 0.10 * sin(_clock * 9.0), 0.30 * sin((bite - 0.25) * TAU * 2.0) * signf(sin(_clock * 0.8))) if bite < 0.5 else Vector2(-0.06 + 0.03 * sin(_clock * 7.0), 0.0)
	_nod = _nod.lerp(nod, 1.0 - exp(-7.0 * delta))
	_phase += delta * float(_cfg[2]) * rate
	if SUPPLE.has(kind):
		# as it turns, so it bends, whichever side it has uppermost
		var fwd_now := -global_transform.basis.z.normalized()
		var swing := (fwd_now - _was_fwd) / maxf(delta, 0.001) if _was_fwd != Vector3.ZERO else Vector3.ZERO
		_was_fwd = fwd_now
		var own := _body.global_transform.basis.orthonormalized().inverse() * swing
		var bend := Vector2(own.x, own.y) * _body.mesh.get_aabb().size.z * size / maxf(spd, 0.6)
		_curl = _curl.lerp(bend.limit_length(SUPPLE[kind]), 1.0 - exp(-6.0 * delta))
		_body.set_instance_shader_parameter("curl", _curl)
	_body.set_instance_shader_parameter("swim_phase", _phase)
	_body.set_instance_shader_parameter("swim_amount", amount)
	_body.set_instance_shader_parameter("nod", _nod)
	_body.set_instance_shader_parameter("turn", _turn if kind == "shark" or kind == "galapagos_shark" else 0.0)


# ----------------------------------------------------------------- on the ground

## Finds it a place on the ground about p, with room for all of it: sand for a ray that digs,
## lava with its algae for a turtle that crops them. False when there is none.
func _find_place(p: Vector3, r: float, mood: int) -> bool:
	for i in 9:
		var q := Vector2(p.x, p.z) + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * r
		var y := Seabed.ground_y(q.x, q.y)
		if y > -4.4 or y < -36.0 or Terrain.normal_fast(q.x, q.y).y < 0.88:
			continue
		var lava := Terrain.lava_field(q.x, q.y)
		if (kind == "ray" and lava > 0.04) or (kind == "turtle" and mood == FEED and lava < 0.25):
			continue
		if WorldDecor.is_blocked(q.x, q.y, 1.25 * size) or about().any(func(c: SeaCreature) -> bool: return c != self and c._mood in [FEED, REST] and Vector2(c._place.x, c._place.y).distance_to(q) < 1.9):
			continue
		var was := _place
		var mood_was := _mood
		_place = Vector3(q.x, q.y, _rng.randf() * TAU)
		_mood = mood
		if _fits():
			_late = 0.0
			return true
		_place = was
		_mood = mood_was
	return false


func _place_near(p: Vector3, r: float) -> bool:
	return Vector2(p.x - _place.x, p.z - _place.y).length() < r


## Whether nothing stands where it would lie (rock, coral), nor on its way there.
func _fits() -> bool:
	var space := get_world_3d().direct_space_state
	var to := _pose()
	var over := to.origin + Vector3.UP * minf(OVER, -to.origin.y - 1.4)
	for way: Array in [[global_position, over], [over, to.origin + Vector3.UP * 0.4]]:
		_ray.from = way[0]
		_ray.to = way[1]
		if not space.intersect_ray(_ray).is_empty():
			return false
	return _free(to)


## Metres of open water from a towards b, for as many lines beside that one (right, up; m) as it
## takes to cover the breadth of a body. (Rays: to cast a shape takes the engine up to 8 ms by
## these rocks, and who bolts tries dozens of ways at once.)
func _open_way(a: Vector3, b: Vector3, beside: PackedVector2Array) -> float:
	var space := get_world_3d().direct_space_state
	var side := (b - a).cross(Vector3.UP).normalized()
	var up := side.cross(b - a).normalized()
	var room := a.distance_to(b)
	for o in beside:
		_ray.from = a + side * o.x + up * o.y
		_ray.to = b + side * o.x + up * o.y
		var h := space.intersect_ray(_ray)
		if not h.is_empty():
			room = minf(room, _ray.from.distance_to(h["position"]))
	return room


## Whether there is room for all of its body, lying there.
func _free(to: Transform3D) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = (_flesh.get_child(0) as CollisionShape3D).shape
	q.collision_mask = 1 | WorldDecor.LIVING
	q.transform = to.translated(Vector3.UP * 0.22)
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## How it lies, or hovers, at its place: along the ground; the digging ray has its nose in the
## sand and its tail up, the turtle bends down to the algae.
func _pose() -> Transform3D:
	var up := Terrain.normal_fast(_place.x, _place.y)
	var tilt := 0.0
	var lift := 0.09
	if _mood == FEED:
		tilt = -0.36 if kind == "ray" else -0.13
		lift = 0.27 if kind == "ray" else 0.18
	elif kind == "grouper":
		lift = 0.22
	var yaw := _place.z + (0.22 * sin(_clock * 0.5 + _own * 9.0) if _mood == FEED else 0.0)
	var lies := Transform3D(Seabed.basis_up(up, yaw, 1.0) * Basis(Vector3.RIGHT, tilt), Vector3(_place.x, Seabed.ground_y(_place.x, _place.y), _place.y) + up * lift * size)
	if kind == "turtle":
		# where the ground rises before it, it holds its head clear of it
		var neck := -float(TRUNK[kind][0]) * size
		var nose := lies * Vector3(0.0, 0.0, -neck)
		lies.basis *= Basis(Vector3.RIGHT, clampf((Seabed.ground_y(nose.x, nose.z) + 0.05 * size - nose.y) / neck, 0.0, 0.4))
	return lies


## Comes down onto its place and stays there; false while it still has to swim there.
func _settle(delta: float) -> bool:
	if _mood == FEED and _late > 0.0 and _place_near(global_position, 0.6):
		# foraging it moves on, a hand's breadth at a time
		var on := Vector2(_place.x - sin(_place.z) * 0.6 * size, _place.y - cos(_place.z) * 0.6 * size)
		_room_t -= delta
		if _room_t <= 0.0:
			_room_t = 0.6
			var next := _pose()
			_room = _free(next.translated(-next.basis.z * 0.22))      # nothing grows in its way
		if _room and not WorldDecor.is_blocked(on.x, on.y, 1.1 * size) and Terrain.normal_fast(on.x, on.y).y > 0.88 and Seabed.ground_y(on.x, on.y) < -4.2:
			var step := (0.07 if kind == "ray" else 0.035) * delta
			_place.x -= sin(_place.z) * step
			_place.y -= cos(_place.z) * step
		else:
			_place.z += 0.5 * delta
	var to := _pose()
	var off := to.origin - global_position
	var d := off.length()
	if d > 1.8:
		return false
	_late = 0.01
	global_position += off * minf(1.0, (0.22 / maxf(d, 0.2) + 0.35) * delta)
	global_transform.basis = global_transform.basis.orthonormalized().slerp(to.basis, 1.0 - exp(-(2.2 if d < 0.7 else 0.9) * delta))
	vel = -global_transform.basis.z * 0.15
	_bank = 0.0
	_low = 0.2
	if kind == "ray" and _mood == FEED and d < 0.25:
		_silt_t -= delta
		if _silt_t <= 0.0:
			_silt_t = _rng.randf_range(2.6, 5.2)       # one cloud has almost gone when the next one comes
			if _silt == null:
				_silt = AssetFactory.silt_puff(2.2, Color(0.86, 0.82, 0.70, 0.55))
				add_child(_silt)
			_silt.global_position = global_transform * Vector3(0.0, 0.0, -0.52 * size)
			_silt.restart()
	return true


# ----------------------------------------------------------------- what they are up to

## Sharks and rays: one leads, the others keep their places beside and behind it. At night
## each hammerhead goes its own way; the rays go down to dig together.
func _keep_company(delta: float, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	var on := (target - global_position).normalized() * speed
	var lead: SeaCreature = pack[0] if not pack.is_empty() else self
	if kind == "ray":
		if _mood == FEED:
			if _mood_t <= 0.0:
				_mood = ROAM
				_mood_t = _rng.randf_range(35.0, 80.0)
				_retarget = 0.0
			return on
		if lead == self and _mood_t <= 0.0 and not far:
			_mood_t = 12.0
			for c in (pack if not pack.is_empty() else [self] as Array[SeaCreature]):
				if c._find_place(global_position, 11.0, FEED):
					c._mood_t = _rng.randf_range(16.0, 34.0)
	elif _mood == CLEAN:
		if not far and _night() < 0.4:
			return _hang(delta, speed)
		_go(ROAM, 60.0)
	elif _night() > 0.35 + 0.5 * _own:
		return on * 1.25
	elif _mood_t <= 0.0 and lead != self and not far and _night() < 0.3:
		_mood_t = _rng.randf_range(8.0, 16.0)
		if not pack.any(func(c: SeaCreature) -> bool: return c._mood == CLEAN) and _find_station():
			_go(CLEAN, _rng.randf_range(45.0, 80.0))       # one at a time
	if lead == self or lead._mood == FEED:
		return on
	var f := Vector3(lead.vel.x, 0.0, lead.vel.z).normalized()
	var at := lead.global_position + f.cross(Vector3.UP) * _slot.x + Vector3.UP * _slot.y - f * _slot.z
	at += 0.5 * Vector3(sin(_clock * 0.23 + _own * 9.0), 0.7 * sin(_clock * 0.31 + _own * 17.0), sin(_clock * 0.19 + _own * 31.0))
	return (lead.vel + (at - global_position).limit_length(6.0) * 0.4).limit_length(speed * 1.7)


func _go(mood: int, t: float) -> void:
	_mood = mood
	_mood_t = t


## A place over the nearest fish that clean, with water enough all round it.
func _find_station() -> bool:
	var fish: FishSchool = null
	var best := minf(radius * 1.2, 72.0)
	for s in FishSchool.all:
		if s.multimesh.mesh.resource_name in FishSchool.CLEANERS and s.middle().y < -7.0:
			var d := s.middle().distance_to(global_position)
			if d < best and not about().any(func(c: SeaCreature) -> bool: return c != self and c._mood == CLEAN and c._station.distance_to(s.middle()) < 9.0):
				best = d
				fish = s
	if fish == null:
		return false
	var cfg: Array = CLEANED[kind]
	var space := get_world_3d().direct_space_state
	for i in 8:
		var q := fish.middle() + Vector3(_rng.randf_range(-3.0, 3.0), 0.0, _rng.randf_range(-3.0, 3.0))
		var top := Terrain.height_fast(q.x, q.z)
		for k in 9:
			_ray.from = q + (Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 8.0) * float(cfg[0]) if k < 8 else Vector3.ZERO)
			_ray.from.y = Water.lowest_surface() - 1.0
			_ray.to = _ray.from + Vector3.DOWN * 50.0
			var h := space.intersect_ray(_ray)
			if not h.is_empty():
				top = maxf(top, (h["position"] as Vector3).y)
		q.y = maxf(top, fish.middle().y) + float(cfg[1])
		if q.y < Water.lowest_surface() - 2.6 and q.y - top < 7.0:
			_station = q
			return true
	return false


## Whether nobody minds it as it is now: a ray in the sand.
func unheeded() -> bool:
	return false


## Round and round over them, as slowly as it can swim.
func _hang(delta: float, speed: float) -> Vector3:
	if _mood_t <= 0.0:
		_go(ROAM, _rng.randf_range(40.0, 90.0))
		_pick_target()
	var cfg: Array = CLEANED[kind]
	var o := global_position - _station
	var up := clampf(-o.y * 0.5, -0.35, 0.35) * speed
	o.y = 0.0
	var r := maxf(o.length(), 0.01)
	if r > 6.0:
		_mood_t += delta            # it is not there yet
		_late += delta
		if _late > 60.0:
			_late = 0.0
			_mood_t = 0.0
		return -o / r * speed + Vector3.UP * (up + 0.1)
	_late = 0.0
	var round_ := o.cross(Vector3.UP) / r
	if round_.dot(-global_transform.basis.z) < 0.0:
		round_ = -round_
	return (round_ - o / r * clampf((r - float(cfg[2])) * 0.6, -0.8, 0.8)).normalized() * float(cfg[3]) + Vector3.UP * up


## From p, if it is in its flesh, the way out of it; else ZERO.
func way_out(_p: Vector3) -> Vector3:
	return Vector3.ZERO


## Where the fish of number `own` (0..TAU), that is at `_from`, finds something to do on its skin just
## now; y: out of the skin.
func spot(own: float, t: float, _from := Vector3.INF) -> Transform3D:
	var k := floorf(t / 5.0 + own)
	var u := fposmod(sin(k * 12.9898 + own * 3.7) * 43758.5, 1.0) * 1.98
	var a := lerpf(-0.25, 1.05, fposmod(k * 0.618 + own, 1.0))
	var p: Array = SLICES[int(u)]
	var q: Array = SLICES[int(u) + 1]
	u -= int(u)
	var wide := lerpf(p[1], q[1], u)
	var tall := lerpf(p[2], q[2], u)
	var side := 1.0 if own < PI else -1.0
	var b := global_transform.basis.orthonormalized()
	var out := (b.x * side * cos(a) / wide + b.y * sin(a) / tall).normalized()
	return Transform3D(Basis(b.z.cross(out), out, b.z), global_transform * (Vector3(side * cos(a) * wide, lerpf(p[3], q[3], u) + sin(a) * tall, lerpf(p[0], q[0], u)) * size))


## A green turtle's day: crop the algae, swim a little, go up for air, sleep on the bottom;
## the night, but for the air, it sleeps. A diver may watch it from close by.
func _browse(_delta: float, pl: Player, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	var on := (target - global_position).normalized() * speed
	if far:
		return on
	var asleep := _night() > 0.6
	if _mood == BREATHE:
		return _breathe(_delta, on)
	if _air <= 0.0:
		_mood = BREATHE
		_rest = _rng.randf_range(6.0, 13.0)
		return on
	if _mood == ROAM:
		if _mood_t <= 0.0:
			var sleep := asleep or _rng.randf() < 0.25
			if _find_place(global_position, 9.0, REST if sleep else FEED):
				_mood_t = _rng.randf_range(200.0, 400.0) if asleep else (_rng.randf_range(45.0, 100.0) if sleep else _rng.randf_range(25.0, 60.0))
			else:
				_mood_t = 5.0
				_retarget = minf(_retarget, 4.0)
	elif _mood_t <= 0.0 or (pl and pl.global_position.distance_to(global_position) < 1.35):
		_mood = ROAM
		_mood_t = _rng.randf_range(10.0, 28.0)
		_retarget = 0.0
	return on


## Up to the surface, and a few breaths there; then down again.
func _breathe(delta: float, on: Vector3) -> Vector3:
	var speed: float = _cfg[0]
	var p := global_position
	var up := Water.wave_height(p.x, p.z) - (0.06 if kind == "sea_lion" else 0.12) - p.y
	if up < 0.3:
		_rest -= delta
		if _rest <= 0.0:
			_air = _rng.randf_range(45.0, 95.0) if kind == "sea_lion" else _rng.randf_range(80.0, 170.0) * (1.0 + 1.5 * _night())
			_mood = ROAM
			_mood_t = _rng.randf_range(1.0, 6.0)
			_pick_target()
	return Vector3(on.x, 0.0, on.z).normalized() * speed * (0.22 if up < 0.3 else 0.5) + Vector3.UP * clampf(up * 1.6, -0.5, speed * 0.75)


## A grouper hangs in the water for a while, ambles on to another place and hangs there. A
## diver who comes by is worth a look: it faces him and follows him at a distance. When the
## light is low it strikes at the shoals; at night it keeps to the ground.
func _hang_about(delta: float, pl: Player, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	_rest -= delta
	var on := (target - global_position).normalized() * speed
	if far:
		return on
	if _mood == REST:
		if _night() < 0.4:
			_mood = ROAM
			_mood_t = _rng.randf_range(4.0, 12.0)
		return on
	if _mood == STRIKE:
		if _mood_t <= 0.0 or global_position.distance_to(target) < 0.8:
			_mood = ROAM
			_mood_t = _rng.randf_range(12.0, 30.0)
			_rest = _rng.randf_range(3.0, 8.0)
		return (target - global_position).normalized() * speed * 7.0
	var light := _night()
	if _mood == ROAM and _mood_t <= 0.0:
		if light > 0.75:
			_mood_t = 8.0
			if _find_place(global_position, 8.0, REST):
				return on
		elif light > 0.08:
			var shoal := FishSchool.nearest(global_position, 13.0, true)
			_mood_t = 6.0
			if shoal and shoal.middle().y > -40.0:
				target = shoal.middle()
				_mood = STRIKE
				_mood_t = 1.5
				_retarget = 5.0
				return on
	if pl:
		var to := pl.camera.global_position - global_position
		var d := to.length()
		if _mood == VISIT:
			if _mood_t <= 0.0 or d > 9.0:
				_mood = ROAM
				_mood_t = _rng.randf_range(12.0, 30.0)
				_rest = 0.0
				_pick_target()
			else:
				return to / d * (speed * clampf((d - 2.0) * 0.8, 0.0, 1.0) + 0.06)
		elif _mood_t <= 0.0 and d < 6.0 and light < 0.5:
			_mood = VISIT
			_mood_t = _rng.randf_range(8.0, 16.0)
	if _rest > 0.0:
		return -global_transform.basis.z.normalized() * 0.03
	return on


## A sea lion cruises about, goes up to breathe, and cannot leave a diver alone: it comes and
## circles him, now over and now under, rolling as it goes, blows its bubbles at him and is off.
func _play(delta: float, pl: Player, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	var p := global_position
	var on := (target - p).normalized() * speed * 0.7
	if far or pl == null:
		return on
	if _mood == BREATHE:
		return _breathe(delta, on)
	if _air <= 0.0:
		_mood = BREATHE
		_rest = _rng.randf_range(2.5, 5.0)
		return on
	var off := p - pl.camera.global_position
	var d := off.length()
	if _time_ashore():
		# it is off to the shore, away from here: nobody sees where it gets out (_on_land)
		_mood = ROAM
		return on * 1.4
	if _mood == ROAM:
		if _mood_t <= 0.0 and d < 16.0 and pl.submersion > 0.4:
			_mood = VISIT
			_mood_t = _rng.randf_range(16.0, 32.0)
			_ring = 1.0 if _rng.randf() < 0.5 else -1.0
			_spin_t = _rng.randf_range(1.5, 4.0)
			_bubble_t = _rng.randf_range(2.0, 6.0)
		return on
	if _mood_t <= 0.0 or d > 24.0:
		_mood = ROAM
		_mood_t = _rng.randf_range(8.0, 20.0)
		_pick_target()
		return on
	var side := Vector3(off.x, 0.0, off.z)
	var r := maxf(side.length(), 0.01)
	side /= r
	var want := 2.3 + 0.8 * sin(_clock * 0.47)
	var go := (side.cross(Vector3.UP) * _ring - side * clampf((r - want) * 1.4 + 0.35, -1.3, 1.6)).normalized() * speed * (0.72 + 0.28 * sin(_clock * 0.83))
	go.y = clampf((pl.camera.global_position.y + 0.1 + 1.0 * sin(_clock * 0.71) - p.y) * 1.4, -0.7 * speed, 0.7 * speed)
	_bubble_t -= delta
	if _bubble_t <= 0.0 and d < 5.0:
		_bubble_t = _rng.randf_range(5.0, 12.0)
		_bubbles.restart()
		Audio.play("bubbles", -19.0, 0.2)
	return go


## Every few seconds it rolls right round or swims on its back for a while, oftener at play.
func _roll_over(delta: float) -> void:
	_spin_t -= delta * (1.0 if _mood == VISIT else 0.35)
	if _spin_t <= 0.0 and _mood != BREATHE:
		var turned := absf(sin(_spin_to * 0.5)) > 0.5      # it is on its back
		var whole := not turned and _rng.randf() < 0.5
		_spin_to += (TAU if whole else PI) * (1.0 if _rng.randf() < 0.5 or turned else -1.0)
		_spin_t = _rng.randf_range(1.4, 2.8) if not turned and not whole else _rng.randf_range(3.0, 7.5)
	elif _mood == BREATHE and absf(sin(_spin_to * 0.5)) > 0.5:
		_spin_to += PI
	_spin_v = lerpf(_spin_v, clampf((_spin_to - _spin) * 3.5, -4.6, 4.6), 1.0 - exp(-7.0 * delta))
	_spin += _spin_v * delta
	_body.rotation.z = _spin


## Whether this is an hour a sea lion spends on land: the night, and a while about noon.
func _time_ashore() -> bool:
	var h := _hour()
	if idle:
		return absf(h - 7.0 - 9.0 * _own) > 0.8
	return h > 18.4 + 0.8 * _own or h < 5.7 + 0.8 * _own or absf(h - 11.4 - 3.0 * _own) < 0.9


## Whether nobody would see it come or go at p: far from the diver, or behind his back.
static func _unseen(pl: Player, p: Vector3) -> bool:
	if pl == null:
		return true
	var d := pl.global_position.distance_to(p)
	return d > 48.0 or (d > 20.0 and not pl.camera.is_position_in_frustum(p) and not pl.camera.is_position_in_frustum(p + Vector3.UP * 1.5))


## Ashore it is out of the sea; the ones of Camaño can be seen asleep on its lava. It comes
## and goes only when nobody is looking.
func _on_land(delta: float, pl: Player, away: float) -> bool:
	if _mood != ASHORE:
		if not _time_ashore():
			return false
		if _began and (not _unseen(pl, global_position) or (bed.origin != Vector3.ZERO and not _unseen(pl, bed.origin))):
			return false
		_mood = ASHORE
		vel = Vector3.ZERO
		_spin = 0.0
		_spin_to = 0.0
		_spin_v = 0.0
		_body.rotation.z = 0.0
		if bed.origin != Vector3.ZERO:
			# on its belly: its body thins out to the tail, so the tail lies lower than the chest
			global_transform = bed * Transform3D(Basis(Vector3.RIGHT, 0.135), Vector3(0.0, 0.176 * size, 0.0))
			_body.set_instance_shader_parameter("dry", 0.7)
	elif not _time_ashore() and (bed.origin == Vector3.ZERO or _unseen(pl, bed.origin)) and _unseen(pl, home):
		_mood = ROAM
		_mood_t = _rng.randf_range(4.0, 12.0)
		_air = _rng.randf_range(20.0, 60.0)
		global_transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), home)
		_body.set_instance_shader_parameter("dry", 0.0)
		_pick_target()
		return false
	if not visible or away > 60.0:
		return true
	# asleep, breathing, its chin on the lava; it lifts its head at whoever comes near
	var nod := Vector2(-0.42 + 0.02 * sin(_clock * 1.3), 0.35 * sin(_own * 40.0))
	if away < 5.5 and pl:
		var o := global_transform.basis.inverse() * (pl.camera.global_position - global_position)
		nod = Vector2(0.75, clampf(atan2(-o.x, -o.z), -0.8, 0.8))
	_nod = _nod.lerp(nod, 1.0 - exp(-2.5 * delta))
	_phase += delta * 1.2
	_body.set_instance_shader_parameter("nod", _nod)
	_body.set_instance_shader_parameter("curl", Vector2.ZERO)
	_body.set_instance_shader_parameter("swim_phase", _phase)
	_body.set_instance_shader_parameter("swim_amount", 0.05)
	return true


# ----------------------------------------------------------------- for FaunaTest

## Where its body is, from the snout to the tail, how thick it is and what it is up to.
func spine() -> PackedVector3Array:
	var t: Array = TRUNK[kind]
	var pts := PackedVector3Array()
	for k in 4:
		pts.append(global_transform * Vector3(0.0, 0.0, lerpf(t[0], t[1], k / 3.0) * size))
	return pts


func girth() -> float:
	return float(TRUNK[kind][2]) * size


func kind_name() -> String:
	return kind


func doing() -> String:
	return MOODS[_mood]
