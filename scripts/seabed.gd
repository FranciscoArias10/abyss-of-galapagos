class_name Seabed
extends RefCounted
## Where things meet the seabed.
## - The exact height of the rendered terrain: the same triangles the chunk mesh
##   draws (not the smooth noise), so nothing hovers over a slope.
## - The volcanic rock set (tools/blender/make_volcanic_rocks.py): meshes with
##   their baked maps, trimesh collision, ray probes and area-weighted surface
##   samples that flora can root on.
## - The deterministic rock layout of every chunk (reef outcrops, scattered
##   boulders, lava slabs, rubble) and the Canal Bolívar landmarks (arch, lava tube...).
## - Anchoring tests: is a point inside a rock, what surface lies below it, how
##   far the ground drops under a footprint.

const STEP := Terrain.STEP
const CELL := 8.0
const BOULDERS := ["basalt_boulder_0", "basalt_boulder_1", "basalt_boulder_2", "basalt_boulder_3"]
const LEDGES := ["lava_ledge_0", "lava_ledge_1", "lava_ledge_2"]
const PINNACLES := ["lava_pinnacle_0", "lava_pinnacle_1"]
const SLABS := ["lava_slab_0", "lava_slab_1"]
const RUBBLE := ["rubble_0", "rubble_1", "rubble_2"]
## The canal's volcanic formations (make_volcanic_rocks.py): [id, site, yaw in
## degrees]. A lava tube and a fissure to swim through and a drop-off wall in
## the deep channel, pillow lava, and two rocky reefs on the shallower ground;
## each site is level enough along the formation's length (the reefs, 28 m
## long, run along the contour of their slope: at most about a metre of their
## higher side sinks into the ground).
const FORMATIONS := [
	["lava_tube_0", Vector2(-15.0, -60.0), 75.0],
	["lava_wall_0", Vector2(-34.0, -14.0), -165.0],
	["lava_fissure_0", Vector2(-52.0, -62.0), 30.0],
	["pillow_mound_0", Vector2(-62.0, -26.0), 0.0],
	["lava_reef_0", Vector2(-30.0, 8.0), 95.0],
	["lava_reef_0", Vector2(16.0, 30.0), 130.0],
]

## Mounds of lava with something hollow in them, that somebody lives in (ReefLife): a tunnel from
## one side to another, a low ledge, a chamber. Of each: in how many chunks of the canal there is
## one (half as many further off), and between which depths. Near the dive site there is one of each.
const DENS := {
	"lava_den_0": [0.50, 4.0, 40.0],     # a wide tunnel: a large moray
	"lava_den_1": [0.55, 2.5, 26.0],     # a ledge: spiny lobsters
	"lava_den_2": [0.55, 2.5, 26.0],     # a chamber: an octopus
	"lava_den_3": [0.40, 4.0, 40.0],     # the other wide tunnel
	"lava_den_4": [0.65, 2.5, 26.0],     # a narrow one: a small moray
}
const DEN_FILE := "res://assets/reef/rocks/dens.json"     # what is hollow in them, and where
const DEN_STEP := 0.05       # metres between the points of the line through a tunnel

static var _info := {}
static var _dens := {}
static var _layouts := {}
static var _landmarks: Array = []


# ------------------------------------------------------------------- rocks

## Everything the game needs about one rock of the set (cached): "mesh" (with
## LODs and material), "tm" (TriangleMesh for probes) and "fn" (the outward
## normal of each of its faces: TriangleMesh hits report a normal turned toward
## the ray, which can't tell entering the rock from leaving it), "shape"
## (trimesh collision), "foot" (footprint radius at the seabed), "reach"
## (horizontal extent), "height", "aabb", and surface samples "sp" / "sn" /
## "ss" (positions, normals, 1.0 where rock hangs overhead: the shade under lips).
static func info(id: String) -> Dictionary:
	if _info.has(id):
		return _info[id]
	var d := {}
	_info[id] = d
	var mesh := AssetFactory.volcanic_rock_mesh(id)
	if mesh == null:
		return d
	d["mesh"] = mesh
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var nrms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var foot := 0.0
	var reach := 0.0
	var top := 0.0
	for v in verts:
		var r := Vector2(v.x, v.z).length()
		reach = maxf(reach, r)
		top = maxf(top, v.y)
		if v.y < 0.3:
			foot = maxf(foot, r)
	d["foot"] = foot
	d["reach"] = reach
	d["height"] = top
	d["aabb"] = mesh.get_aabb()
	var tm := mesh.generate_triangle_mesh()
	d["tm"] = tm
	# outward face normals in TriangleMesh face order (the index order of the
	# surface), oriented by the vertex normals so the winding convention can't
	# flip them
	var fn := PackedVector3Array()
	fn.resize(idx.size() / 3)
	for t in fn.size():
		var i0 := idx[t * 3]
		var i1 := idx[t * 3 + 1]
		var i2 := idx[t * 3 + 2]
		var n := (verts[i1] - verts[i0]).cross(verts[i2] - verts[i0])
		if n.dot(nrms[i0] + nrms[i1] + nrms[i2]) < 0.0:
			n = -n
		fn[t] = n.normalized()
	d["fn"] = fn
	if not id.begins_with("rubble"):
		d["shape"] = mesh.create_trimesh_shape()
	# area-weighted samples of the visible skin
	var tri_n := idx.size() / 3
	var cum := PackedFloat32Array()
	cum.resize(tri_n)
	var total := 0.0
	for t in tri_n:
		var a := verts[idx[t * 3]]
		total += (verts[idx[t * 3 + 1]] - a).cross(verts[idx[t * 3 + 2]] - a).length() * 0.5
		cum[t] = total
	d["area"] = total
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var sp := PackedVector3Array()
	var sn := PackedVector3Array()
	var ss := PackedFloat32Array()
	var count := clampi(int(total * 7.0), 60, 2600)
	var hollow := hollows(id)
	for k in count:
		var t := mini(cum.bsearch(rng.randf() * total), tri_n - 1)
		var u := rng.randf()
		var w := rng.randf()
		if u + w > 1.0:
			u = 1.0 - u
			w = 1.0 - w
		var i0 := idx[t * 3]
		var i1 := idx[t * 3 + 1]
		var i2 := idx[t * 3 + 2]
		var p := verts[i0] * (1.0 - u - w) + verts[i1] * u + verts[i2] * w
		if p.y < 0.04:
			continue   # the buried skirt
		if hollow.any(func(h: Vector4) -> bool: return Vector3(h.x, h.y, h.z).distance_squared_to(p) < h.w * h.w):
			continue   # inside a den nothing grows
		var n := (nrms[i0] * (1.0 - u - w) + nrms[i1] * u + nrms[i2] * w).normalized()
		var over := tm.intersect_ray(p + n * 0.05, Vector3.UP)
		sp.append(p)
		sn.append(n)
		ss.append(0.0 if over.is_empty() else 1.0)
	d["sp"] = sp
	d["sn"] = sn
	d["ss"] = ss
	return d


# -------------------------------------------------------------------- dens

## What there is in a den, in its own space: "line": the way through its tunnel (one point every
## DEN_STEP, from outside its front door to outside the other), "wide": how much room there is
## round each point, "doors": the points of the line where it enters the rock and leaves it (-1:
## it has no other door), "beds": places under a ledge or in a chamber [the edge of the roof, or
## the middle; the slope of the floor; its height; how deep it is], "mouths": [a point in a
## door, the way out of it].
static func den(id: String) -> Dictionary:
	if _dens.is_empty():
		var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DEN_FILE))
		for k: String in all:
			var d := {"line": PackedVector3Array(), "wide": PackedFloat32Array(), "doors": Vector2i(-1, -1), "beds": [], "mouths": []}
			for t: Dictionary in all[k]["tunnels"]:
				for p: Array in t["line"]:
					d["line"].append(Vector3(p[0], p[1], p[2]))
				d["wide"] = PackedFloat32Array(t["wide"])
				var a := roundi(float(t["doors"][0]) / DEN_STEP)
				var b := roundi(float(t["doors"][1]) / DEN_STEP) if float(t["doors"][1]) > 0.0 else -1
				d["doors"] = Vector2i(a, b)
				var l: PackedVector3Array = d["line"]
				d["mouths"].append([l[a], (l[a - 4] - l[a]).normalized()])
				if b > 0:
					d["mouths"].append([l[b], (l[b + 4] - l[b]).normalized()])
			for q: Array in all[k]["beds"]:
				d["beds"].append([Vector3(q[0], q[1], q[2]), Vector3(q[3], q[4], q[5]), float(q[6]), float(q[7]) if q.size() > 7 else 0.0])
				if q.size() > 7:
					d["mouths"].append([Vector3(q[0], q[1] + 0.10, q[2]), Vector3.BACK])
			_dens[k] = d
	return _dens.get(id, {})


## The hollows of a den as balls (x, y, z, radius).
static func hollows(id: String) -> Array[Vector4]:
	var out: Array[Vector4] = []
	if not DENS.has(id):
		return out
	var d := den(id)
	for i in range(0, (d["line"] as PackedVector3Array).size(), 2):
		var p: Vector3 = d["line"][i]
		out.append(Vector4(p.x, p.y, p.z, minf(float(d["wide"][i]), 0.24) + 0.07))
	for b: Array in d["beds"]:
		if float(b[3]) > 0.0:
			for k in 4:
				var p: Vector3 = b[0] + Vector3(0.0, 0.14, 0.05 - k * 0.22)
				out.append(Vector4(p.x, p.y, p.z, 0.30))
	return out


## Points of lava on the coast: boulders half out of the water with stones round them, between one
## beach and the next. The zayapas live there (ReefLife).
static func _add_shore(out: Array, key: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(key.x * 15013 + 31, key.y * 48611 + 7))
	var o := Vector2(key.x, key.y) * Terrain.CHUNK
	var left := 2 if (o + Vector2.ONE * Terrain.CHUNK * 0.5).length() < 120.0 else rng.randi_range(0, 2)
	var points := PackedVector2Array()
	for _t in 90:
		if points.size() >= left:
			break
		var p := o + Vector2(rng.randf(), rng.randf()) * Terrain.CHUNK
		var h := Terrain.height_at(p.x, p.y)
		if h < -0.45 or h > 0.20 or Array(points).any(func(q: Vector2) -> bool: return q.distance_to(p) < 17.0):
			continue
		var n := Terrain.normal_at(p.x, p.y)
		var down := Vector2(n.x, n.z).normalized()
		if down == Vector2.ZERO:
			continue
		points.append(p)
		for i in rng.randi_range(24, 34):
			var big := i < 13
			var q := p + down.orthogonal() * rng.randfn(0.0, 2.5 if big else 3.3) + down * rng.randf_range(-1.8, 3.0)
			var y := Terrain.height_at(q.x, q.y)
			var id: String = BOULDERS[rng.randi() % 3] if big else RUBBLE[rng.randi() % RUBBLE.size()]       # (the last boulder is tall)
			var s := rng.randf_range(0.65, 1.05) if i < 4 else (rng.randf_range(0.32, 0.72) if big else rng.randf_range(0.8, 2.2))
			var yaw := rng.randf() * TAU
			if y > 0.75 or y < -1.7 or big and _crowded(out, q, float(info(id).get("foot", 1.0)) * s * 0.55):
				continue
			_place(out, id, q, s, yaw, 0.6, "boulder" if big else "rubble")


## One of each kind of den beside the rocks of a chunk, with room before its door.
static func _add_dens(out: Array, key: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(key.x * 33391 + 17, key.y * 71993 + 5))
	var o := Vector2(key.x, key.y) * Terrain.CHUNK
	var far := (o + Vector2.ONE * Terrain.CHUNK * 0.5).length()
	var hosts := out.filter(func(e: Dictionary) -> bool: return e["kind"] in ["outcrop", "boulder", "slab"] and float(e["foot"]) > 0.9)
	for id: String in DENS:
		var k: Array = DENS[id]
		var chance: float = float(k[0]) * (1.0 if far < 230.0 else 0.5)
		if far < 70.0:
			chance = 1.0
		var there := rng.randf() < chance
		for t in 16:
			var roll := [rng.randi(), rng.randf(), rng.randf(), rng.randf()]
			if not there or hosts.is_empty():
				continue
			var host: Dictionary = hosts[int(roll[0]) % hosts.size()]
			var hp: Vector3 = (host["xf"] as Transform3D).origin
			var a: float = roll[1] * TAU
			var dir := Vector2(cos(a), sin(a))
			var foot := float(info(id).get("foot", 1.8))
			var p := Vector2(hp.x, hp.z) + dir * (float(host["foot"]) * 0.85 + foot * 0.95 + float(roll[2]) * 1.2)
			if not Rect2(o, Vector2.ONE * Terrain.CHUNK).grow(-2.0).has_point(p) or p.length() < 9.0 or not Camano.clear(p.x, p.y, foot + 1.0):
				continue
			var h := Terrain.height_at(p.x, p.y)
			if -h < float(k[1]) or -h > float(k[2]) or Terrain.normal_at(p.x, p.y).y < 0.94 or _crowded(out, p, foot * 0.8) \
					or _uneven(p, foot) > 0.10:
				continue
			# its front away from the rock it lies against
			_place(out, id, p, 1.0, atan2(dir.x, dir.y) + (float(roll[3]) - 0.5) * 1.3, 0.9, "den", -0.03)     # the ground is level with its sill
			var e: Dictionary = out.pop_back()
			e["open"] = _open_doors(out, e)
			if e["open"][0]:
				# no stone lies before a door
				var gone := out.filter(func(r: Dictionary) -> bool: return r["kind"] == "rubble" and _at_mouth(e, (r["xf"] as Transform3D).origin, 0.35 + float(r["foot"])))
				for r: Dictionary in gone:
					out.erase(r)
				out.append(e)
				break


## How far the ground within r of p goes up and down from a plane (m): where it does much, it
## would come up through the lower steps of a rock.
static func _uneven(p: Vector2, r: float) -> float:
	var n := Terrain.normal_at(p.x, p.y)
	var low := INF
	var high := -INF
	for k in 17:
		var q := Vector2.ZERO if k == 0 else Vector2.from_angle(k * TAU / 8.0 + (0.4 if k > 8 else 0.0)) * r * (0.5 if k > 8 else 1.0)
		var h := ground_y(p.x + q.x, p.y + q.y) + (n.x * q.x + n.z * q.y) / n.y
		low = minf(low, h)
		high = maxf(high, h)
	return high - low


## For each door of a den, whether there is water before it.
static func _open_doors(list: Array, e: Dictionary) -> Array[bool]:
	var out: Array[bool] = []
	var xf: Transform3D = e["xf"]
	for m: Array in den(e["id"])["mouths"]:
		var p := xf * (m[0] as Vector3)
		var way := (xf.basis * (m[1] as Vector3)).normalized()
		var free := true
		for d: float in [0.0, 0.35, 0.8]:
			var q := p + way * d
			free = free and ground_y(q.x, q.z) < q.y - (0.12 if e["id"] != "lava_den_1" else 0.04)
		var q := p + way * 0.9
		for r: Dictionary in list + Formations.by(Vector2(q.x, q.z)):
			var c := (r["xf"] as Transform3D).origin
			if r["kind"] != "rubble" and Vector2(c.x - q.x, c.z - q.z).length() < float(r["foot"]) * 0.95 + 0.3:
				free = false
		out.append(free)
	return out


## Whether p lies before a door of the den e.
static func _at_mouth(e: Dictionary, p: Vector3, r: float) -> bool:
	var xf: Transform3D = e["xf"]
	for m: Array in den(e["id"])["mouths"]:
		var a := xf * (m[0] as Vector3)
		var way := (xf.basis * (m[1] as Vector3)).normalized()
		if Geometry3D.get_closest_point_to_segment(p, a, a + way * 0.55).distance_to(p) < r:
			return true
	return false


## Whether something r wide that stood at p would be before the door of a den of this chunk or of
## one beside it: nothing grows there.
static func at_door(p: Vector3, r := 0.0) -> bool:
	for e in _pr_dens:
		if (e["xf"] as Transform3D).origin.distance_squared_to(p) < 16.0 and _at_mouth(e, p, 0.28 + r):
			return true
	return false


## Basis whose +Y is `up`, turned by `yaw` about it, scaled by s (sy along up).
static func basis_up(up: Vector3, yaw: float, s: float, sy := -1.0) -> Basis:
	var u := up.normalized()
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := fwd.cross(u)
	if right.length_squared() < 0.0001:
		right = Vector3(cos(yaw), 0.0, -sin(yaw)).cross(u)
		if right.length_squared() < 0.0001:
			right = Vector3.RIGHT
	right = right.normalized()
	var back := right.cross(u).normalized()
	return Basis(right * s, u * (sy if sy > 0.0 else s), back * s)


# ------------------------------------------------------------------ layout

## Smooth field in [-1, 1]: where the reef outcrops gather.
static func reefiness(x: float, z: float) -> float:
	var a := sin(x * 0.021 + 1.3) * cos(z * 0.018 - 0.4)
	var b := sin((x * 0.71 - z * 0.7) * 0.043 + 2.1) * 0.5
	var c := cos((x * 0.5 + z * 0.86) * 0.09 - 0.7) * 0.25
	return clampf(a + b + c, -1.0, 1.0)


static var _eco: FastNoiseLite


## Where life gathers on the open seabed, in [0, 1]: rocky patches of loose
## boulders and rubble (layout), whole algae meadows, sea-palm forests, sea-fan
## thickets and anemone beds (WorldDecor) where it is high, bare sand clearings
## where it is 0 (44% of the seabed; it is 1 over 11%), soft edges between (a
## smooth noise with patches some 40 m across). The big outcrops follow
## reefiness instead, and every rock brings its own life wherever it lies. Its
## square averages a quarter over the seabed, which is why WorldDecor tries four
## times as many clumps as the old even spread.
static func eco_field(x: float, z: float) -> float:
	return smoothstep(-0.05, 0.4, eco_raw(x, z))


## The noise under eco_field, about -0.6 .. 0.6 (Terrain.lava_field follows it too).
static func eco_raw(x: float, z: float) -> float:
	if _eco == null:
		_eco = FastNoiseLite.new()
		_eco.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_eco.seed = 7331
		_eco.frequency = 0.022
		_eco.fractal_octaves = 2
	return _eco.get_noise_2d(x, z)


## Rocks of a chunk (deterministic per key, cached): an Array of dictionaries
## {id, xf, s, foot, top, kind} where kind is "outcrop", "boulder", "slab",
## "rubble" or "landmark".
static func layout(key: Vector2i) -> Array:
	if _layouts.has(key):
		return _layouts[key]
	if _layouts.size() > 200:
		_layouts.clear()
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(key.x * 92821 + 7, key.y * 68917 + 3))
	var size := Terrain.CHUNK
	var o := Vector2(key.x, key.y) * size
	var rp := func() -> Vector2: return o + Vector2(rng.randf() * size, rng.randf() * size)
	for lm: Dictionary in Formations.by(o + Vector2.ONE * size * 0.5):
		var c: Vector3 = (lm["xf"] as Transform3D).origin
		if floori(c.x / size) == key.x and floori(c.z / size) == key.y:
			out.append(lm)
			# stones fallen from the roof lie along the walls of what one can swim into
			if Formations.SHELTERS.has(lm["id"]):
				for _r in rng.randi_range(12, 20):
					var q := Formations.floor_spot(lm, rng, 0.7, 1.25)
					_place(out, RUBBLE[rng.randi() % RUBBLE.size()], q, rng.randf_range(0.45, 1.15), rng.randf() * TAU, 0.9, "rubble")
	var canal := o.distance_to(Vector2.ZERO) < 200.0

	# 1. reef outcrops: a lava ledge or pinnacle with boulders leaning on it and
	#    rubble around; in the canal they gather into reefs, shallow ones included
	var tries := 10 if canal else 5
	for _i in tries:
		var p: Vector2 = rp.call()
		if p.length() < 14.0 or reefiness(p.x, p.y) < (-0.4 if canal else 0.05):
			rng.randf()
			continue
		var h := Terrain.height_at(p.x, p.y)
		if h > -3.4 or h < -95.0 or _crowded(out, p, 6.0):
			continue
		var depth := -h
		var id: String
		if depth > 13.0 and rng.randf() < 0.38:
			id = PINNACLES[rng.randi() % PINNACLES.size()]
		else:
			id = LEDGES[rng.randi() % LEDGES.size()]
		var inf := info(id)
		if inf.is_empty() or not inf.has("mesh"):
			continue
		# the top stays at least 1.6 m under the surface
		var s := minf(rng.randf_range(0.85, 1.4), (depth - 1.6) / float(inf["height"]))
		if s < 0.5:
			continue
		var main := _place(out, id, p, s, rng.randf() * TAU, 0.15, "outcrop")
		var mf: float = main["foot"]
		for _b in rng.randi_range(3, 6):
			var a := rng.randf() * TAU
			var q := p + Vector2(cos(a), sin(a)) * mf * rng.randf_range(0.8, 1.3)
			var bid: String = BOULDERS[rng.randi() % BOULDERS.size()]
			var bh := Terrain.height_at(q.x, q.y)
			var bs := minf(rng.randf_range(0.7, 1.5), (-bh - 1.4) / float(info(bid).get("height", 2.0)))
			if bs >= 0.4:
				_place(out, bid, q, bs, rng.randf() * TAU, 0.55, "boulder")
		for _r in rng.randi_range(6, 14):
			var a := rng.randf() * TAU
			var q := p + Vector2(cos(a), sin(a)) * mf * rng.randf_range(0.95, 2.1)
			if Terrain.height_at(q.x, q.y) < -1.5:
				_place(out, RUBBLE[rng.randi() % RUBBLE.size()], q, rng.randf_range(0.7, 1.7), rng.randf() * TAU, 0.9, "rubble")

	# 2. scattered boulders: alone, in pairs, or piled three to five together,
	#    gathered with the life (eco_field): each stays with 0.15 + 0.85 * eco
	#    (0.42 on average, hence 2.4 times the old count to try), so the sand
	#    clearings keep a few and the dense zones get rocky
	for _i in rng.randi_range(7, 14) + (7 if canal else 0):
		var p: Vector2 = rp.call()
		if p.length() < 11.0 or rng.randf() >= 0.15 + 0.85 * eco_field(p.x, p.y):
			continue
		var h := Terrain.height_at(p.x, p.y)
		if h > -2.0 or _crowded(out, p, 2.5):
			continue
		var bid: String = BOULDERS[rng.randi() % BOULDERS.size()]
		var s := minf(rng.randf_range(0.8, 1.9), (-h - 1.4) / float(info(bid).get("height", 2.0)))
		if s < 0.4:
			continue
		var e := _place(out, bid, p, s, rng.randf() * TAU, 0.6, "boulder")
		var roll := rng.randf()
		var mates := 0 if roll < 0.4 else (1 if roll < 0.7 else rng.randi_range(2, 4))
		for _m in mates:
			var a := rng.randf() * TAU
			var q := p + Vector2(cos(a), sin(a)) * float(e["foot"]) * rng.randf_range(0.9, 1.5)
			var b2: String = BOULDERS[rng.randi() % BOULDERS.size()]
			var s2 := minf(s * rng.randf_range(0.45, 0.85), (-Terrain.height_at(q.x, q.y) - 1.4) / float(info(b2).get("height", 2.0)))
			if s2 >= 0.35:
				_place(out, b2, q, s2, rng.randf() * TAU, 0.6, "boulder")

	# 3. lava pavement slabs on the flatter ground
	for _i in rng.randi_range(1, 3) + (1 if canal else 0):
		var p: Vector2 = rp.call()
		var h := Terrain.height_at(p.x, p.y)
		if p.length() < 14.0 or h > -2.4 or h < -60.0 or Terrain.normal_at(p.x, p.y).y < 0.85 or _crowded(out, p, 4.0):
			continue
		_place(out, SLABS[rng.randi() % SLABS.size()], p, rng.randf_range(0.8, 1.4), rng.randf() * TAU, 0.85, "slab")

	# 4. loose rubble on the sand, gathered like the boulders
	for _i in rng.randi_range(24, 43):
		var p: Vector2 = rp.call()
		if p.length() < 6.0 or rng.randf() >= 0.15 + 0.85 * eco_field(p.x, p.y) or Terrain.height_at(p.x, p.y) > -1.2:
			continue
		_place(out, RUBBLE[rng.randi() % RUBBLE.size()], p, rng.randf_range(0.6, 1.5), rng.randf() * TAU, 0.9, "rubble")
	# 5. dens
	_add_dens(out, key)
	# 6. points of lava along the coast
	_add_shore(out, key)
	# none of them lies in the garden of Camaño
	out = out.filter(func(e: Dictionary) -> bool:
		var at: Vector3 = (e["xf"] as Transform3D).origin
		return Camano.clear(at.x, at.z, float(e["foot"]) + 0.6))
	# and its islet has stones of its own, out of the water
	if o.distance_to(Camano.ISLET) < size * 1.7:
		for st in Camano.stones():
			var at: Vector2 = st[1]
			if floori(at.x / size) == key.x and floori(at.y / size) == key.y:
				_place(out, st[0], at, st[2], st[3], 0.5, st[4])
	_layouts[key] = out
	return out


## No rock of the layouts within r of p, going by their footprints (for what
## appears after its chunk was filled: the precise probes are gone by then).
static func clear_of_rocks(p: Vector2, r: float) -> bool:
	var key := Vector2i((p / Terrain.CHUNK).floor())
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for e: Dictionary in layout(key + Vector2i(dx, dz)):
				var o: Vector3 = (e["xf"] as Transform3D).origin
				if Vector2(o.x, o.z).distance_to(p) < float(e["foot"]) + r:
					return false
	return true


static func _crowded(list: Array, p: Vector2, r: float) -> bool:
	if Caves.rim_distance(p.x, p.y) < r + 6.5:
		return true
	# the landmarks reach across chunk borders: keep every chunk's rocks off them
	for e: Dictionary in list + Formations.by(p):
		if e["kind"] == "rubble":
			continue
		var xf: Transform3D = e["xf"]
		var c := xf.origin
		var rr: float = r + float(e["foot"]) * 0.8
		if Vector2(c.x, c.z).distance_squared_to(p) < rr * rr:
			return true
		if e["kind"] == "landmark":
			# the long formations: their whole footprint box, not just a circle
			var lp := xf.affine_inverse() * Vector3(p.x, c.y, p.y)
			var box: AABB = info(e["id"])["aabb"]
			var g := r / float(e["s"])
			if lp.x > box.position.x - g and lp.x < box.end.x + g and lp.z > box.position.z - g and lp.z < box.end.z + g:
				return true
	return false


## Seats a rock: its base plane (tilted part-way to the slope) goes under the
## lowest ground below the footprint, so no edge of the base hangs in the water.
static func _place(list: Array, id: String, p: Vector2, s: float, yaw: float, align: float, kind: String, sink := 0.12) -> Dictionary:
	var inf := info(id)
	var foot: float = float(inf.get("foot", 1.0)) * s
	var up := Vector3.UP.lerp(Terrain.normal_at(p.x, p.y), align).normalized()
	var base := INF
	for k in 9:
		var q := p
		if k > 0:
			var a := yaw + k * TAU / 8.0
			q = p + Vector2(cos(a), sin(a)) * foot * 0.85
		var off := (up.x * (q.x - p.x) + up.z * (q.y - p.y)) / up.y
		base = minf(base, ground_y(q.x, q.y) + off)
	var y := base - sink * s - 0.06
	var xf := Transform3D(basis_up(up, yaw, s), Vector3(p.x, y, p.y))
	var e := {"id": id, "xf": xf, "s": s, "foot": foot, "top": y + float(inf.get("height", 1.0)) * s, "kind": kind}
	list.append(e)
	return e


## Canal Bolívar landmarks: the sea arch (opening turned to the dive site) and
## the volcanic formations (FORMATIONS).
static func landmarks() -> Array:
	if not _landmarks.is_empty():
		return _landmarks
	Terrain.load_data()
	var a: Variant = Terrain.meta.get("arch")
	var ap := Vector2(a[0], a[1]) if a is Array else Vector2(-22.0, -94.0)
	var arch := info("rock_arch_0")
	if arch.has("mesh"):
		var s := clampf((-Terrain.height_at(ap.x, ap.y) - 2.5) / float(arch["height"]), 0.55, 1.0)
		_place(_landmarks, "rock_arch_0", ap, s, atan2(-ap.x, -ap.y), 0.0, "landmark")
	for f: Array in FORMATIONS:
		var e := seat(f[0], f[1], deg_to_rad(f[2]))
		if not e.is_empty():
			_landmarks.append(e)
	return _landmarks


## p moved out of the bounds of every landmark (the arch and the other
## formations), grown by margin, through the nearest side (over the top is out
## too): where fish schools may go, which keep out of tunnels and crevices too
## narrow for them while the big swimmers find their way in.
static func out_of_landmarks(p: Vector3, margin: float) -> Vector3:
	for e: Dictionary in Formations.by(Vector2(p.x, p.z)):
		var xf: Transform3D = e["xf"]
		var box: AABB = info(e["id"]).get("aabb", AABB())
		if (xf * box.get_center()).distance_to(p) > box.size.length() * 0.5 * float(e["s"]) + margin:
			continue
		var g := box.grow(margin / float(e["s"]))
		var lp := xf.affine_inverse() * p
		if not g.has_point(lp):
			continue
		var outs := [lp.x - g.position.x, g.end.x - lp.x, g.end.y - lp.y, lp.z - g.position.z, g.end.z - lp.z]
		var k := 0
		for i in range(1, 5):
			if outs[i] < outs[k]:
				k = i
		match k:
			0: lp.x = g.position.x
			1: lp.x = g.end.x
			2: lp.y = g.end.y
			3: lp.z = g.position.z
			4: lp.z = g.end.z
		p = xf * lp
	return p


## Whether the bounds of any landmark come within reach of p across the
## ground: a fish school whose orbit reaches none skips out_of_landmarks.
static func near_landmarks(p: Vector3, reach: float) -> bool:
	for e: Dictionary in Formations.by(Vector2(p.x, p.z)):
		var xf: Transform3D = e["xf"]
		var box: AABB = info(e["id"]).get("aabb", AABB())
		var c := xf * box.get_center()
		if Vector2(c.x - p.x, c.z - p.z).length() < box.size.length() * 0.5 * float(e["s"]) + reach:
			return true
	return false


## Seats a formation full size on the ground under its whole footprint (a long
## formation spans more ground than _place's ring round the centre): tilted
## along most of the slope of the plane that best fits that ground (8 degrees
## at most), so it stands about as tall at both ends, its base plane under the
## lowest of that ground ("sunk": how deep the highest of it buries that plane).
static func seat(id: String, p: Vector2, yaw: float) -> Dictionary:
	var inf := info(id)
	if not inf.has("mesh"):
		return {}
	var box: AABB = inf["aabb"]
	var flat := basis_up(Vector3.UP, yaw, 1.0)
	var offs: Array[Vector2] = []
	var gys := PackedFloat32Array()
	var m := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)   # least squares: y = a + b dx + c dz
	var r := Vector3.ZERO
	for i in 7:
		for j in 5:
			var lp := Vector3(lerpf(box.position.x, box.end.x, i / 6.0), 0.0, lerpf(box.position.z, box.end.z, j / 4.0)) * 0.85
			var wp := flat * lp
			var g := ground_y(p.x + wp.x, p.y + wp.z)
			offs.append(Vector2(wp.x, wp.z))
			gys.append(g)
			var row := Vector3(1.0, wp.x, wp.z)
			m.x += row * row.x
			m.y += row * row.y
			m.z += row * row.z
			r += row * g
	var fit := m.inverse() * r
	var n := Vector3(-fit.y, 1.0, -fit.z).normalized()
	var up := Vector3.UP.slerp(n, minf(0.8, deg_to_rad(8.0) / maxf(n.angle_to(Vector3.UP), 0.001)))
	var base := INF
	var high := -INF
	for k in offs.size():
		var g := gys[k] + (up.x * offs[k].x + up.z * offs[k].y) / up.y
		base = minf(base, g)
		high = maxf(high, g)
	var xf := Transform3D(basis_up(up, yaw, 1.0), Vector3(p.x, base - 0.15, p.y))
	return {"id": id, "xf": xf, "s": 1.0, "foot": float(inf["foot"]), "top": xf.origin.y + float(inf["height"]), "kind": "landmark", "sunk": high - base}


# ------------------------------------------------------------- the ground

static var _hs := PackedFloat32Array()
static var _hs_n := 0
static var _hs_i0 := 0
static var _hs_j0 := 0


static var _vh := {}     # grid heights met outside the current chunk (height_at is costly)


static func _gh(i: int, j: int) -> float:
	var gi := i - _hs_i0
	var gj := j - _hs_j0
	if gi >= 0 and gj >= 0 and gi < _hs_n and gj < _hs_n:
		return _hs[gj * _hs_n + gi]
	var k := Vector2i(i, j)
	var h: Variant = _vh.get(k)
	if h == null:
		if _vh.size() > 60000:
			_vh.clear()
		h = Terrain.height_at(i * STEP, j * STEP)
		_vh[k] = h
	return h


## Height of the rendered terrain surface at (x, z): the chunk mesh's own
## triangles (a = (i, j), b = (i+1, j), c = (i, j+1), d = (i+1, j+1); faces abc
## and bdc), so a base set here touches exactly what is drawn.
static func ground_y(x: float, z: float) -> float:
	var fx := x / STEP
	var fz := z / STEP
	var i := floori(fx)
	var j := floori(fz)
	fx -= i
	fz -= j
	var hb := _gh(i + 1, j)
	var hc := _gh(i, j + 1)
	if fx + fz <= 1.0:
		var ha := _gh(i, j)
		return ha + (hb - ha) * fx + (hc - ha) * fz
	var hd := _gh(i + 1, j + 1)
	return hd + (hc - hd) * (1.0 - fx) + (hb - hd) * (1.0 - fz)


## How far the ground falls below the plane through (x, ground, z) with normal
## `up` within `r` of the centre (0 on flat ground): sink a footprint by this
## much and none of its edge floats.
static func ground_drop(x: float, z: float, up: Vector3, r: float) -> float:
	var y := ground_y(x, z)
	var drop := 0.0
	for k in 6:
		var a := k * TAU / 6.0 + 0.3
		var qx := x + cos(a) * r
		var qz := z + sin(a) * r
		var plane := y - (up.x * (qx - x) + up.z * (qz - z)) / up.y
		drop = maxf(drop, plane - ground_y(qx, qz))
	return drop


# ------------------------------------------------------------------ probes

static var _pr_xf: Array[Transform3D] = []
static var _pr_inv: Array[Transform3D] = []
static var _pr_nrm: Array[Basis] = []           # model -> world for normals
static var _pr_tm: Array[TriangleMesh] = []
static var _pr_fn: Array[PackedVector3Array] = []
static var _pr_box: Array[AABB] = []
static var _pr_cells := {}
static var _pr_dens: Array[Dictionary] = []


## Prepares the probes for populating one chunk: the chunk's terrain samples
## (hs: n * n heights with a one-sample border, as Terrain builds them) and
## every rock of this chunk and its neighbours that reaches into it. Returns
## the chunk's own layout, each rock tagged with its probe index ("probe").
static func begin_chunk(key: Vector2i, hs: PackedFloat32Array, n: int) -> Array:
	_hs = hs
	_hs_n = n
	_hs_i0 = roundi(key.x * Terrain.CHUNK / STEP) - 1
	_hs_j0 = roundi(key.y * Terrain.CHUNK / STEP) - 1
	# fresh arrays, not cleared ones: a chunk whose decor is still being built
	# over several frames keeps its own (see state / use)
	var xfs: Array[Transform3D] = []
	var invs: Array[Transform3D] = []
	var nrms: Array[Basis] = []
	var tms: Array[TriangleMesh] = []
	var fns: Array[PackedVector3Array] = []
	var boxes: Array[AABB] = []
	_pr_xf = xfs
	_pr_inv = invs
	_pr_nrm = nrms
	_pr_tm = tms
	_pr_fn = fns
	_pr_box = boxes
	_pr_cells = {}
	var dens: Array[Dictionary] = []
	_pr_dens = dens
	if _layouts.size() > 300:
		_layouts.clear()
	var lists := {}
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			lists[Vector2i(dx, dz)] = layout(key + Vector2i(dx, dz))
	var area := AABB(Vector3(key.x * Terrain.CHUNK - 4.0, -500.0, key.y * Terrain.CHUNK - 4.0),
			Vector3(Terrain.CHUNK + 8.0, 1000.0, Terrain.CHUNK + 8.0))
	for off: Vector2i in lists:
		var own := off == Vector2i.ZERO
		for e: Dictionary in lists[off]:
			if own:
				e["probe"] = -1
			if e["kind"] == "den":
				_pr_dens.append(e)
			var inf := info(e["id"])
			if not inf.has("tm"):
				continue
			var xf: Transform3D = e["xf"]
			var box: AABB = xf * (inf["aabb"] as AABB)
			if not box.intersects(area):
				continue
			var pi := _pr_xf.size()
			if own:
				e["probe"] = pi
			_pr_xf.append(xf)
			_pr_inv.append(xf.affine_inverse())
			_pr_nrm.append(xf.basis.inverse().transposed())
			_pr_tm.append(inf["tm"])
			_pr_fn.append(inf["fn"])
			_pr_box.append(box)
			for cz in range(floori(box.position.z / CELL), floori(box.end.z / CELL) + 1):
				for cx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
					var ck := Vector2i(cx, cz)
					var cell: PackedInt32Array = _pr_cells.get(ck, PackedInt32Array())
					cell.append(pi)
					_pr_cells[ck] = cell
	return lists[Vector2i.ZERO]


## The probes and terrain samples begin_chunk set up, to bring back with use()
## when the decor of a chunk resumes on a later frame.
static func state() -> Array:
	return [_hs, _hs_n, _hs_i0, _hs_j0, _pr_xf, _pr_inv, _pr_nrm, _pr_tm, _pr_fn, _pr_box, _pr_cells, _pr_dens]


static func use(st: Array) -> void:
	_hs = st[0]
	_hs_n = st[1]
	_hs_i0 = st[2]
	_hs_j0 = st[3]
	_pr_xf = st[4]
	_pr_inv = st[5]
	_pr_nrm = st[6]
	_pr_tm = st[7]
	_pr_fn = st[8]
	_pr_box = st[9]
	_pr_cells = st[10]
	_pr_dens = st[11]


static func _near(x: float, z: float) -> PackedInt32Array:
	return _pr_cells.get(Vector2i(floori(x / CELL), floori(z / CELL)), PackedInt32Array())


## The rocks probed for this chunk whose bounds reach into the box.
static func rocks_in(box: AABB) -> PackedInt32Array:
	var out := PackedInt32Array()
	for cz in range(floori(box.position.z / CELL), floori(box.end.z / CELL) + 1):
		for cx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for i in _pr_cells.get(Vector2i(cx, cz), PackedInt32Array()):
				if _pr_box[i].intersects(box) and not out.has(i):
					out.append(i)
	return out


## inside_rock() against those rocks only (from rocks_in).
static func inside_rocks(p: Vector3, rocks: PackedInt32Array) -> bool:
	for i in rocks:
		if _pr_box[i].has_point(p):
			var inv := _pr_inv[i]
			if inside_model(_pr_tm[i], _pr_fn[i], inv * p, inv.basis * Vector3.UP):
				return true
	return false


## True when p is inside solid rock: a ray straight up first meets the skin
## from behind (leaving the rock through a face whose outward normal points
## along the ray). The rocks are open at their buried base, so the sand under
## them counts as inside too. `skip` ignores one probe index (the rock a
## sample belongs to).
static func inside_rock(p: Vector3, skip := -1) -> bool:
	for i in _near(p.x, p.z):
		if i == skip or not _pr_box[i].has_point(p):
			continue
		var inv := _pr_inv[i]
		if inside_model(_pr_tm[i], _pr_fn[i], inv * p, inv.basis * Vector3.UP):
			return true
	return false


## True when q is in rock or under the sand.
static func solid(q: Vector3) -> bool:
	return q.y < ground_y(q.x, q.z) or inside_rock(q)


## The same test in one rock's own space (tm and fn from info()).
static func inside_model(tm: TriangleMesh, fn: PackedVector3Array, lp: Vector3, ldir: Vector3) -> bool:
	var hit := tm.intersect_ray(lp, ldir)
	return not hit.is_empty() and fn[int(hit["face_index"])].dot(ldir) > 0.0


## Highest rock surface met going straight down at (x, z) from y0 to y1:
## {"position", "normal", "rock"} or {} when the segment meets no rock.
static func rock_below(x: float, z: float, y0: float, y1: float, skip := -1) -> Dictionary:
	var best := {}
	for i in _near(x, z):
		if i == skip:
			continue
		var box := _pr_box[i]
		if x < box.position.x or x > box.end.x or z < box.position.z or z > box.end.z or y1 > box.end.y or y0 < box.position.y:
			continue
		var inv := _pr_inv[i]
		var hit := _pr_tm[i].intersect_segment(inv * Vector3(x, y0, z), inv * Vector3(x, y1, z))
		if hit.is_empty():
			continue
		var p: Vector3 = _pr_xf[i] * (hit["position"] as Vector3)
		if best.is_empty() or p.y > (best["position"] as Vector3).y:
			var n := (_pr_nrm[i] * _pr_fn[i][int(hit["face_index"])]).normalized()
			best = {"position": p, "normal": n, "rock": i}
	return best


## First solid surface (any rock near the chunk, or the seabed) met along the
## segment a -> b, as a fraction of its length; -1.0 when it meets none, 0.0
## when a itself is under the sand.
static func first_hit(a: Vector3, b: Vector3) -> float:
	var ga := a.y - ground_y(a.x, a.z)
	if ga <= 0.0:
		return 0.0
	var best := -1.0
	var length := a.distance_to(b)
	var seg := AABB(a, Vector3.ZERO).expand(b).grow(0.02)
	var cands := _near(a.x, a.z)
	var cb := Vector2i(floori(b.x / CELL), floori(b.z / CELL))
	if cb != Vector2i(floori(a.x / CELL), floori(a.z / CELL)):
		cands = cands + _near(b.x, b.z)
	for i in cands:
		if not _pr_box[i].intersects(seg):
			continue
		var inv := _pr_inv[i]
		var hit := _pr_tm[i].intersect_segment(inv * a, inv * b)
		if hit.is_empty():
			continue
		var t := a.distance_to(_pr_xf[i] * (hit["position"] as Vector3)) / length
		if best < 0.0 or t < best:
			best = t
	if b.y - ground_y(b.x, b.z) <= 0.0:
		var t0 := 0.0
		var t1 := 1.0
		for _i in 7:
			var tm := (t0 + t1) * 0.5
			var q := a.lerp(b, tm)
			if q.y > ground_y(q.x, q.z):
				t0 = tm
			else:
				t1 = tm
		var tg := (t0 + t1) * 0.5
		if best < 0.0 or tg < best:
			best = tg
	return best


## Per-instance custom data for a rock's sand skirt (volcanic_rock.gdshader):
## the seabed under the rock as a plane in the rock's own space
## (y = a + b * x + c * z, unscaled units) and the terrain colour packed in w.
static func skirt_data(e: Dictionary) -> Color:
	var xf: Transform3D = e["xf"]
	var s: float = e["s"]
	var foot: float = float(e["foot"]) / s
	var inv := xf.affine_inverse()
	# least squares over the centre and a ring under the footprint
	var sx := 0.0
	var sz := 0.0
	var sy := 0.0
	var sxx := 0.0
	var szz := 0.0
	var sxy := 0.0
	var szy := 0.0
	var n := 0.0
	for k in 9:
		var lx := 0.0
		var lz := 0.0
		if k > 0:
			var a := k * TAU / 8.0
			lx = cos(a) * foot * 0.9
			lz = sin(a) * foot * 0.9
		var w := xf * Vector3(lx, 0.0, lz)
		var g := inv * Vector3(w.x, ground_y(w.x, w.z), w.z)
		sx += g.x
		sz += g.z
		sy += g.y
		sxx += g.x * g.x
		szz += g.z * g.z
		sxy += g.x * g.y
		szy += g.z * g.y
		n += 1.0
	var mx := sx / n
	var mz := sz / n
	var my := sy / n
	var vx := maxf(sxx / n - mx * mx, 0.0001)
	var vz := maxf(szz / n - mz * mz, 0.0001)
	var b := (sxy / n - mx * my) / vx
	var c := (szy / n - mz * my) / vz
	var a := my - b * mx - c * mz
	var o := xf.origin
	var col := Terrain.color_for(o.x, o.z, ground_y(o.x, o.z), Terrain.normal_at(o.x, o.z).y) * 0.64
	var packed := roundi(clampf(col.r, 0.0, 1.0) * 255.0) * 65536 + roundi(clampf(col.g, 0.0, 1.0) * 255.0) * 256 			+ roundi(clampf(col.b, 0.0, 1.0) * 255.0)
	return Color(a, b, c, packed + 1.0)


## Anchors something with a footprint of radius r on the open seabed at (x, z):
## {"pos", "up"} with the base sunk by the ground's drop under the footprint,
## or {} when rock covers the spot or presses into the footprint, or an
## overhang hangs lower than `height` above it.
static func ground_anchor(x: float, z: float, r: float, align: float, height := 0.5, sink := 0.03) -> Dictionary:
	if Caves.rim_distance(x, z) < WorldDecor.CAVE_RIM or not Camano.clear(x, z, r):
		return {}                # there is no ground over the opening of a cave, no room in the garden
	var y := ground_y(x, z)
	if inside_rock(Vector3(x, y + 0.12, z)):
		return {}
	if r > 0.15:
		for k in 4:
			var a := k * TAU / 4.0 + 0.6
			var q := Vector3(x + cos(a) * r * 0.8, 0.0, z + sin(a) * r * 0.8)
			q.y = ground_y(q.x, q.z) + 0.12
			if inside_rock(q):
				return {}
	if not _near(x, z).is_empty() and not rock_below(x, z, y + height, y + 0.05).is_empty():
		return {}
	var up := Vector3.UP.lerp(Terrain.normal_at(x, z), align).normalized()
	var drop := ground_drop(x, z, up, r) if r > 0.1 else 0.0
	return {"pos": Vector3(x, y - drop - sink, z), "up": up}
