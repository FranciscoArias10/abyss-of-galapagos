class_name SeaFood
extends ResourceNode
## What there is to eat in the sea, each thing where it lives in Galápagos: tufts of sea
## lettuce on the sunlit rock, pearl oysters fixed to its flanks, companies of green urchins
## grazing it bare and the slipper lobster, that spends the day in a hole and walks out to
## feed at night. WorldDecor sows it as it fills a chunk (sow), always in the same places;
## what the diver takes grows back there some minutes later, when he is not near (tend).
##
## It never stands in his way: its body is only there to be aimed at (layer GRAB).

## kind -> [metres it is drawn from, radius of what the hand aims at, its height over the rock, seconds it takes to grow back]
const KINDS := {
	"sea_lettuce": [66.0, 0.32, 0.14, 330.0],
	"edible_clam": [44.0, 0.20, 0.06, 480.0],
	"green_urchin": [38.0, 0.15, 0.025, 480.0],
	"slipper_lobster": [46.0, 0.30, 0.03, 600.0],
}
## The model of each one -> the family of WorldDecor.FOOT that says how it holds on.
const MODELS := {"ulva_0": "ulva", "pearl_oyster": "pearl_oyster", "green_urchin": "green_urchin", "slipper_lobster": "slipper_lobster"}
const MODEL_OF := {"sea_lettuce": "ulva_0", "edible_clam": "pearl_oyster", "green_urchin": "green_urchin", "slipper_lobster": "slipper_lobster"}
const APART := 7.0            # metres between one place with food and the next
const UNSEEN := 22.0          # nothing grows back, or changes place, nearer the diver than this

static var clock := 0.0       # seconds played (Game), what tells when things grow back
static var _eaten := {}       # place -> [when it grows back, what grows (see make), the node it hangs from]
static var _aims := {}
static var _stones := {}

var what := {}                # what it was made from
var out := false              # a lobster: away from its hole


# ---------------------------------------------------------------- one of them

## what: kind, at (Transform3D of its foot, in the space of its parent, not scaled), size;
## roam: where a lobster is at night; stone: the height of the loose stone it grows on.
static func make(from: Dictionary) -> SeaFood:
	var n := SeaFood.new()
	n.what = from
	n.kind = from["kind"]
	n.amount = 1
	n.settled = true
	n.transform = from["at"]
	return n


static func model(kind_: String) -> Mesh:
	return AssetFactory.ulva_mesh() if kind_ == "sea_lettuce" else Fauna.mesh(MODEL_OF[kind_])


func _ready() -> void:
	var k: Array = KINDS[kind]
	collision_layer = GRAB
	collision_mask = 0
	add_to_group("harvestable")
	if what.has("roam"):
		add_to_group("night_walkers")
		_by_the_hour()
	var mi := MeshInstance3D.new()
	mi.mesh = model(kind)
	mi.scale = Vector3.ONE * float(what.get("size", 1.0))
	mi.visibility_range_end = k[0]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind != "sea_lettuce":
		# no two alike
		var h := absi(hash(place()))
		mi.set_instance_shader_parameter("dye", Color(0.84 + 0.30 * (h % 97) / 97.0, 0.90 + 0.16 * (h % 89) / 89.0, 0.78 + 0.34 * (h % 83) / 83.0))
	add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = _aim(k[1])
	cs.position = Vector3(0.0, k[2], 0.0)
	add_child(cs)


static func _aim(r: float) -> SphereShape3D:
	if not _aims.has(r):
		_aims[r] = SphereShape3D.new()
		(_aims[r] as SphereShape3D).radius = r
	return _aims[r]


## Its middle, what the hand goes to.
func middle() -> Vector3:
	return global_position + global_basis.y.normalized() * float(KINDS[kind][2])


## Where it lives, to know it again: the place never changes, whatever loads and unloads.
func place() -> Vector3i:
	return _place_of(get_parent() as Node3D, what["at"])


static func _place_of(home: Node3D, at: Transform3D) -> Vector3i:
	var p := at.origin if home == null or not home.is_inside_tree() else home.global_transform * at.origin
	return Vector3i((p * 10.0).round())


func _taken() -> void:
	if kind in ["edible_clam", "green_urchin"]:
		ReefLife.scatter(middle())           # what is pried off the rock leaves crumbs
	_eaten[place()] = [clock + float(KINDS[kind][3]), what, get_parent()]


## Lobsters keep to their holes by day and walk out when it gets dark.
func _by_the_hour() -> void:
	out = Game.instance != null and (Game.instance.time_of_day > 18.4 or Game.instance.time_of_day < 5.8)
	transform = what["roam"] if out else what["at"]


## A loose stone on the sand for sea lettuce to grow on; gives back where on it.
static func lay_stone(home: Node3D, foot: Transform3D, v: int) -> Transform3D:
	if not _stones.has(v):
		var host := AssetFactory.ore_host("sea_lettuce", v)
		var xf: Transform3D = host[1]
		var pts: PackedVector3Array = xf * (host[0] as Mesh).create_convex_shape(true, true).points
		var hull := ConvexPolygonShape3D.new()
		hull.points = pts
		var top := Vector3.ZERO
		for q in xf * ((host[0] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			if q.y > top.y:
				top = q
		_stones[v] = [host, hull, top]
	var s: Array = _stones[v]
	var body := StaticBody3D.new()
	body.collision_layer = WorldDecor.LIVING
	body.collision_mask = 0
	body.transform = foot
	var mi := MeshInstance3D.new()
	mi.mesh = s[0][0]
	mi.transform = s[0][1]
	mi.material_override = s[0][2]
	mi.visibility_range_end = 80.0
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = s[1]
	body.add_child(cs)
	home.add_child(body)
	return foot.translated_local((s[2] as Vector3) - Vector3(0.0, 0.02, 0.0))


## A new game: all of it is there again.
static func forget() -> void:
	_eaten.clear()
	clock = 0.0


## Hangs from `home` what lives there, unless it was eaten not long ago.
static func plant(home: Node3D, from: Dictionary) -> void:
	var at := _place_of(home, from["at"])
	if _eaten.has(at):
		if clock < float(_eaten[at][0]):
			_eaten[at] = [_eaten[at][0], from, home]     # it will grow back in this same chunk, loaded again
			return
		_eaten.erase(at)
	home.add_child(make(from))


## Once a second (Game): what was eaten long enough ago is back, and the lobsters come and
## go with the night; never under the diver's eyes.
static func tend(tree: SceneTree, diver: Vector3) -> void:
	for at: Vector3i in _eaten.keys():
		var e: Array = _eaten[at]
		if clock < float(e[0]) or diver.distance_to(Vector3(at) * 0.1) < UNSEEN:
			continue
		_eaten.erase(at)
		if is_instance_valid(e[2]) and (e[2] as Node3D).is_inside_tree() and not WorldDecor._is_cleared(Vector3(at) * 0.1):
			(e[2] as Node3D).add_child(make(e[1]))
	for n: SeaFood in tree.get_nodes_in_group("night_walkers"):
		if diver.distance_to(n.global_position) > UNSEEN and diver.distance_to((n.get_parent() as Node3D).global_transform * (n.what["at"] as Transform3D).origin) > UNSEEN:
			n._by_the_hour()


# ---------------------------------------------------------------- where they live

## What there is to eat in a chunk: places some metres apart, more of them in the shallows,
## as many as its share of the seabed that a diver can reach. rocks: those of the chunk
## (Seabed.begin_chunk), whose probes must be the current ones; job["spots"]: what already
## grows there; job["lobsters"]: the holes under the ledges with a lobster in.
static func sow(job: Dictionary, key: Vector2i, rocks: Array) -> void:
	var bed := Bed.new(job["chunk"], job.get("spots", {}), hash(Vector2i(key.x * 15013 + 11, key.y * 86243 + 29)))
	var size := Terrain.CHUNK
	var o := Vector2(key) * size
	# how much of the chunk is within reach, and how deep it lies
	var share := 0.0
	for j in 5:
		for i in 5:
			share += _wealth(-Seabed.ground_y(o.x + (i + 0.5) * size / 5.0, o.y + (j + 0.5) * size / 5.0)) / 25.0
	var want := int(share + bed.rng.randf())
	for xf: Transform3D in job.get("lobsters", []):
		if bed.far(xf.origin):
			bed.settle("slipper_lobster", xf)
			bed.count["slipper_lobster"] = int(bed.count.get("slipper_lobster", 0)) + 1
			want -= 1
	var big := rocks.filter(func(e: Dictionary) -> bool: return e["kind"] != "rubble" and int(e.get("probe", -1)) >= 0)
	var tries := maxi(want, 0) * 24
	for t in tries:
		if want <= 0 or not await WorldDecor._slice(job):
			return
		bed.haste = float(t) / tries
		if bed.on_rock(big[bed.rng.randi() % big.size()]) if not big.is_empty() and bed.rng.randf() < 0.8 \
				else bed.on_ground(o + Vector2(bed.rng.randf(), bed.rng.randf()) * size):
			want -= 1


## Places with food in a whole chunk of that depth.
static func _wealth(depth: float) -> float:
	if depth < 1.5 or depth > 105.0:
		return 0.0
	return 6.5 if depth < 22.0 else (4.5 if depth < 45.0 else 3.4)


## True when a hand can get to what stands at xf: some way to it through open water.
static func within_reach(xf: Transform3D) -> bool:
	var up := xf.basis.y.normalized()
	var p := xf.origin + up * 0.10
	if Seabed.solid(p):
		return false
	if Seabed.first_hit(p, p + up * 1.3) < 0.0:
		return true
	var t1 := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var t2 := up.cross(t1)
	for k in 6:
		var side := t1 * cos(k * TAU / 6.0) + t2 * sin(k * TAU / 6.0)
		if Seabed.first_hit(p, p + (side + up * 0.45).normalized() * 1.5) < 0.0:
			return true
	return false


static func _size(rng: RandomNumberGenerator, mid: String) -> float:
	match mid:
		"ulva_0":
			return rng.randf_range(1.15, 1.7)
		"pearl_oyster":
			return rng.randf_range(0.95, 1.30)
		"green_urchin":
			return rng.randf_range(0.95, 1.40)
	return rng.randf_range(0.85, 1.15)


## The sowing of one chunk.
class Bed:
	var home: Node3D
	var spots: Dictionary                  # what grows in the chunk already (WorldDecor._fits)
	var rng := RandomNumberGenerator.new()
	var taken: Array[Vector3] = []         # the places with food so far
	var got: Array[Transform3D] = []       # what the last try has placed
	var count := {}                        # model -> places with it
	var haste := 0.0                       # 0 .. 1: how little it minds having more of the same

	func _init(home_: Node3D, spots_: Dictionary, seed_: int) -> void:
		home = home_
		spots = spots_
		rng.seed = seed_

	## What WorldDecor._plant asks: is there room (probe), and here it goes.
	func add(bkey: String, xf: Transform3D, probe: bool) -> bool:
		var mid := bkey.get_slice("|", 0)
		if probe:
			return not WorldDecor._crowded(spots, mid, xf)
		if xf.origin.y > -0.9 or WorldDecor._is_cleared(xf.origin) or Seabed.at_door(xf.origin, 0.2) or Caves.rim_distance(xf.origin.x, xf.origin.z) < WorldDecor.CAVE_RIM \
				or not Camano.clear(xf.origin.x, xf.origin.z, 0.0) or not SeaFood.within_reach(xf) or not WorldDecor._fits(spots, mid, xf):
			return false
		got.append(xf)
		return true

	func far(p: Vector3) -> bool:
		return taken.all(func(q: Vector3) -> bool: return q.distance_to(p) > APART)

	## One of the kinds that could live there, "" for none: rather those there are fewer of in
	## the chunk so far.
	func pick(could: Dictionary) -> String:
		var all := 0.0
		for mid: String in could:
			could[mid] = float(could[mid]) / pow(1.0 + int(count.get(mid, 0)), 1.6)
			all += could[mid]
		if rng.randf() > all + haste:
			return ""
		var roll := rng.randf() * all
		for mid: String in could:
			roll -= could[mid]
			if roll <= 0.0:
				return mid
		return ""

	## What lives on a rock, by its depth and which way it looks there: the sea lettuce on its
	## sunlit top, urchins grazing there and on its sides, oysters fixed to its flanks, and the
	## lobster by day only where there is shade.
	## (low: at the very foot of the rock, where deep down it is as dark as in a hole).
	func _kind_for(depth: float, up: float, shaded: bool, low: bool) -> String:
		var could := {}
		if shaded or up < -0.1 or (low and depth > 30.0):
			if depth > 4.0:
				could["slipper_lobster"] = 1.0
		elif depth < 15.0 and up > 0.55:
			could["ulva_0"] = 1.4
		if depth > 3.0 and depth < 38.0 and up < 0.85:
			could["pearl_oyster"] = 0.9
		if depth > 1.8 and depth < 24.0 and up > 0.15 and not shaded:
			could["green_urchin"] = 0.8
		return pick(could)

	func _one(mid: String, p: Vector3, nrm: Vector3) -> bool:
		return WorldDecor._plant(add, mid + "|food", MODELS[mid], p, nrm, SeaFood._size(rng, mid), rng.randf() * TAU)

	## A company of one kind on the skin of a rock, round one of the points it was measured at.
	func on_rock(e: Dictionary) -> bool:
		var inf := Seabed.info(e["id"])
		var sp: PackedVector3Array = inf.get("sp", PackedVector3Array())
		if sp.is_empty():
			return false
		var sn: PackedVector3Array = inf["sn"]
		var xf: Transform3D = e["xf"]
		var i := rng.randi() % sp.size()
		var p := xf * sp[i]
		if p.y > -1.4 or p.y < -100.0 or p.y < Seabed.ground_y(p.x, p.z) + 0.10 or not far(p):
			return false
		var nrm := (xf.basis * sn[i]).normalized()
		var mid := _kind_for(-p.y, nrm.y, (inf["ss"] as PackedFloat32Array)[i] > 0.5, p.y < Seabed.ground_y(p.x, p.z) + 0.7)
		got.clear()
		if mid == "" or not _one(mid, p, nrm):
			return false
		# the others of its kind, each on its own bit of rock
		var more: int = {"ulva_0": rng.randi_range(0, 2), "green_urchin": rng.randi_range(2, 5), "pearl_oyster": rng.randi_range(0, 1)}.get(mid, 0)
		var reach := 0.8 / float(e["s"])
		for k in sp.size():
			if more <= 0:
				break
			var j := (i + k * 7 + 1) % sp.size()
			if j != i and sp[j].distance_to(sp[i]) < reach:
				var n2 := (xf.basis * sn[j]).normalized()
				if n2.dot(nrm) > 0.35 and _one(mid, xf * sp[j], n2):
					more -= 1
		return settle_all(mid)

	## On the lava flows and the sand between the rocks: urchins and tufts of sea lettuce; on
	## loose sand the sea lettuce brings its stone.
	func on_ground(at: Vector2) -> bool:
		var y := Seabed.ground_y(at.x, at.y)
		if y > -1.8 or y < -24.0 or not far(Vector3(at.x, y, at.y)):
			return false
		got.clear()
		var lava := Terrain.lava_field(at.x, at.y) > 0.45
		var could := {}
		if lava or not Seabed._near(at.x, at.y).is_empty():      # never out on the bare sand
			could["green_urchin"] = 0.8 if lava else 0.4
		if y > -15.0:
			could["ulva_0"] = 1.4 if lava else 0.8
		var mid := pick(could)
		if mid == "":
			return false
		if lava or mid == "green_urchin":
			for _k in rng.randi_range(2, 3) if mid == "ulva_0" else rng.randi_range(3, 6):
				var q := at + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 0.8
				WorldDecor._plant_ground(add, mid + "|food", MODELS[mid], q.x, q.y, SeaFood._size(rng, mid), rng.randf() * TAU)
			return not got.is_empty() and settle_all(mid)
		if Terrain.normal_at(at.x, at.y).y < 0.75:
			return false
		var spot := Seabed.ground_anchor(at.x, at.y, 0.42, 0.6, 1.2, 0.0)
		if spot.is_empty():
			return false
		# its stone takes the room of a coral
		var foot := Transform3D(Seabed.basis_up(spot["up"], rng.randf() * TAU, 1.0), spot["pos"])
		if WorldDecor._is_cleared(foot.origin) or Formations.shade(foot.origin + Vector3.UP * 0.3) > 0.25 \
				or WorldDecor._crowded(spots, "porites_0", Transform3D(Basis.from_scale(Vector3.ONE * 0.7), foot.origin)):
			return false
		got.append(SeaFood.lay_stone(home, foot, rng.randi() % 3).scaled_local(Vector3.ONE * SeaFood._size(rng, mid)))
		return settle_all(mid, got[0].origin.distance_to(foot.origin))

	func settle_all(mid: String, stone := 0.0) -> bool:
		count[mid] = int(count.get(mid, 0)) + 1
		for xf: Transform3D in got.duplicate():
			settle(mid, xf, stone)
		return true

	## Hangs one from the chunk. A lobster gets a place to walk out to at night too, a few
	## metres from its hole.
	func settle(mid: String, xf: Transform3D, stone := 0.0) -> void:
		var from := {"kind": MODEL_OF.find_key(mid), "size": xf.basis.x.length(), "at": xf.orthonormalized()}
		if stone > 0.0:
			from["stone"] = stone
		if mid == "slipper_lobster":
			for _k in 8:
				var q := Vector2(xf.origin.x, xf.origin.z) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.2, 4.0)
				got.clear()
				if WorldDecor._plant_ground(add, "slipper_lobster|food", "slipper_lobster", q.x, q.y, from["size"], rng.randf() * TAU):
					from["roam"] = got[0].orthonormalized()
					break
		if far(xf.origin):
			taken.append(xf.origin)
		SeaFood.plant(home, from)
