class_name Caves
extends Node3D
## The submarine caves: old lava tubes under the seabed, full of water from end to end
## (tools/blender/make_caves.py). There is no air in them, and the only way in and out is
## the collapse where their roof fell in.
## - SITES says where they are. The ground is levelled round their openings (level) and
##   its mesh has a gap over them (gaps_in); the crust of the cave hides the edges.
## - The rock is loaded in the background as the diver comes near, a section a frame.
##   CaveLife fills it then.
## - daylight(): how light it is at a point inside; the shaders read the same little grid
##   (shaders/cave.gdshaderinc). where() and route(): the way out and how long it is.

const DIR := "res://assets/caves/"
## [design, x, z of its opening, turn (degrees; at 0 its first gallery runs to +x), name].
## tools/scout_caves.gd finds places where a design fits under the seabed and checks these.
const SITES := [
	["cave_canal", -58.0, 7.0, -90.0, "Cueva del Canal Bolívar"],
	["cave_gruta", -202.0, 334.0, 135.0, "Gruta de Fernandina"],
	["cave_laberinto", 326.0, -114.0, 135.0, "Laberinto de Isabela"],
	["cave_grieta", 150.0, 414.0, 315.0, "Grieta de Isabela"],
	["cave_sima", 502.0, 142.0, 0.0, "Sima de Isabela"],
	["cave_tunel", 198.0, -482.0, 293.0, "Túnel de Isabela"],
	["cave_tunel", -266.0, -498.0, 90.0, "Túnel de Roca Redonda"],
	["cave_tunel", 646.0, -82.0, 23.0, "Túnel de Santiago"],
	["cave_gruta", 998.0, 14.0, 135.0, "Gruta de Santiago"],
	["cave_canal", 854.0, 238.0, 113.0, "Cueva de Rábida"],
	["cave_sima", 902.0, 542.0, 158.0, "Sima de Pinzón"],
	["cave_grieta", 1286.0, 686.0, 45.0, "Grieta de Santa Cruz"],
	["cave_laberinto", 1478.0, 414.0, 180.0, "Laberinto de Santa Cruz"],
	["cave_gruta", 1238.0, 142.0, 247.0, "Gruta de Seymour Norte"],
	["cave_canal", 1158.0, -546.0, 113.0, "Cueva de Marchena"],
	["cave_tunel", 886.0, -882.0, 113.0, "Túnel de Pinta"],
	["cave_grieta", 1702.0, -658.0, 90.0, "Grieta de Genovesa"],
	["cave_sima", 2246.0, 494.0, 247.0, "Sima de San Cristóbal"],
	["cave_canal", 2326.0, 766.0, 180.0, "Cueva de San Cristóbal"],
	["cave_laberinto", 1846.0, 1294.0, 0.0, "Laberinto de Española"],
	["cave_gruta", 1254.0, 1150.0, 113.0, "Gruta de Floreana"],
	["cave_sima", 1254.0, 1326.0, 158.0, "Sima de Floreana"],
	["cave_grieta", 1638.0, 590.0, 180.0, "Grieta de Santa Fe"],
	["cave_laberinto", -618.0, -2194.0, 270.0, "Laberinto de Darwin"],
	["cave_sima", -474.0, -1826.0, 180.0, "Sima de Wolf"],
]
const BURY := 0.8         # behind the crust the ground goes this far under the rim, out of sight
const SPREAD := 3.6       # metres the crust runs on over the sand on some sides
const BLEND := 13.0       # metres the levelled ground takes to become the seabed it was
const GAP := 0.6          # the mesh of the ground ends this far from the edge of an opening
const ZONE := 64.0
const LOAD := 130.0       # metres from a cave at which its rock is loaded...
const DROP := 200.0       # ...and freed
const SOON := 45.0        # nearer than this it is never missing
const LAMP_UP := 8.0      # metres over a crack its lamp hangs, so that its light falls nearly straight
const LAMP_POWER := 3.4

enum {OUT, ASKED, COMING, HERE}

static var instance: Caves
static var _info := {}
static var _sites: Array[Dictionary] = []
static var _zones := {}      # square of ZONE metres -> [Vector4(x, z, radius, height of the rim), ...]
static var _surveyed := false
static var _rim := 3.8       # make_caves.py RIM and SKIRT
static var _skirt := 5.8

var _mat: ShaderMaterial
var worst_ms := 0.0          # longest frame spent bringing in a cave (--tour)
var last_ms := 0.0           # ...and what the last frame took (--hitch)


## What make_caves.py wrote about a design, with its light grid and its centre lines ready
## to use; {} when there is no such cave.
static func info(id: String) -> Dictionary:
	if _info.has(id):
		return _info[id]
	var path := DIR + id + ".json"
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not got is Dictionary:
		push_warning("no cave data: " + path)
		_info[id] = {}
		return {}
	var d: Dictionary = got
	var l: Dictionary = d["light"]
	var n := Vector3i(l["size"][0], l["size"][1], l["size"][2])
	var grid := Marshalls.base64_to_raw(l["data"]).decompress(n.x * n.y * n.z, FileAccess.COMPRESSION_DEFLATE)
	d["grid"] = grid
	d["n"] = n
	d["cell"] = float(l["cell"])
	d["min"] = Vector3(l["min"][0], l["min"][1], l["min"][2])
	d["box"] = AABB(d["min"], Vector3(n) * float(l["cell"]))
	d["light"] = picture(grid, n)
	var at := PackedVector3Array()
	var room := PackedFloat32Array()
	var out := PackedFloat32Array()
	var roof := PackedFloat32Array()
	for w: Array in d["way"]:
		at.append(Vector3(w[0], w[1], w[2]))
		room.append(maxf(w[3], float(w[4]) * 0.5))
		out.append(w[6])
		roof.append(float(w[1]) + float(w[4]) * 0.65 + 1.2)
	d["way_roof"] = roof
	d["way_at"] = at
	d["way_room"] = room
	d["way_out"] = out
	_info[id] = d
	return d


## A light grid (bytes, x first, then y, then z) as the texture the shaders read.
static func picture(grid: PackedByteArray, n: Vector3i) -> ImageTexture3D:
	var slices: Array[Image] = []
	for k in n.z:
		slices.append(Image.create_from_data(n.x, n.y, false, Image.FORMAT_R8, grid.slice(k * n.x * n.y, (k + 1) * n.x * n.y)))
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_R8, n.x, n.y, n.z, false, slices)
	return tex


## Every cave of the map: {id, name, xf, inv, box (in its own space), gaps}.
static func sites() -> Array[Dictionary]:
	if not _surveyed:
		_survey()
	return _sites


static func _survey() -> void:
	_surveyed = true
	for s: Array in SITES:
		var d := info(s[0])
		if d.is_empty():
			continue
		_rim = float(d["rim"][0])
		_skirt = float(d["rim"][1])
		var turn := Basis(Vector3.UP, deg_to_rad(float(s[3])))
		# its rim lies at the mean height of the seabed round it
		var y := 0.0
		var count := 0
		for o: Array in d["openings"]:
			for i in 12:
				var a := i * TAU / 12.0
				var q := turn * Vector3(float(o[0]) + cos(a) * (float(o[2]) + 4.5), 0.0, float(o[1]) + sin(a) * (float(o[2]) + 4.5))
				y += Terrain.raw_height(float(s[1]) + q.x, float(s[2]) + q.z)
				count += 1
		var xf := Transform3D(turn, Vector3(s[1], y / count, s[2]))
		var gaps: Array[Vector4] = []
		for o: Array in d["openings"]:
			var c := xf * Vector3(o[0], 0.0, o[1])
			gaps.append(Vector4(c.x, c.z, o[2], c.y))
		for o: Array in d["sky"]:
			var c := xf * Vector3(o[0], o[3], o[1])
			gaps.append(Vector4(c.x, c.z, o[2], c.y))
		# the light that falls in: under each opening and each crack, down to the floor
		var beams: Array[Array] = []
		for i in gaps.size():
			var c := xf.affine_inverse() * Vector3(gaps[i].x, gaps[i].w, gaps[i].y)
			var deep := 7.0
			var off := INF
			for w: Array in d["way"]:
				var q := Vector2(float(w[0]) - c.x, float(w[2]) - c.z).length()
				if q < off:
					off = q
					deep = c.y - float(w[1]) + 0.45 * float(w[4])
			beams.append([Vector3(gaps[i].x, gaps[i].w, gaps[i].y), gaps[i].z, deep])
		_sites.append({"id": s[0], "name": s[4], "xf": xf, "inv": xf.affine_inverse(), "box": d["box"], "gaps": gaps, "beams": beams, "state": OUT})
		for g in gaps:
			var r := g.z + _skirt + SPREAD + BLEND + 2.0
			for k in range(floori((g.y - r) / ZONE), floori((g.y + r) / ZONE) + 1):
				for i in range(floori((g.x - r) / ZONE), floori((g.x + r) / ZONE) + 1):
					var key := Vector2i(i, k)
					if not _zones.has(key):
						_zones[key] = []
					_zones[key].append(g)


# ----------------------------------------------------------------- the ground

## How far (x, z) is from the edge of the nearest opening, negative over it; 1e9 far from all.
static func rim_distance(x: float, z: float) -> float:
	if not _surveyed:
		_survey()
	var zone: Variant = _zones.get(Vector2i(floori(x / ZONE), floori(z / ZONE)))
	var d := 1e9
	if zone != null:
		for g: Vector4 in zone:
			d = minf(d, sqrt((x - g.x) * (x - g.x) + (z - g.y) * (z - g.y)) - g.z)
	return d


## How much higher than the ground (level) the crust round an opening stands at (x, z).
static func crust(x: float, z: float) -> float:
	return (BURY + 0.65) * (1.0 - smoothstep(_skirt + 0.8, _skirt + SPREAD + 0.8, rim_distance(x, z)))


## The height of the seabed at (x, z), h without the caves: level round an opening and
## out of sight behind its crust.
static func level(x: float, z: float, h: float) -> float:
	if not _surveyed:
		_survey()
	var zone: Variant = _zones.get(Vector2i(floori(x / ZONE), floori(z / ZONE)))
	if zone == null:
		return h
	var d := 1e9
	var y := 0.0
	for g: Vector4 in zone:
		var q := sqrt((x - g.x) * (x - g.x) + (z - g.y) * (z - g.y)) - g.z
		if q < d:
			d = q
			y = g.w
	if d >= _skirt + SPREAD + BLEND:
		return h
	var out := lerpf(y + Terrain.ripple(x, z) * 0.12, h, Terrain.sstep(_skirt + 1.0, _skirt + SPREAD + BLEND, d))
	return out - BURY * (1.0 - Terrain.sstep(_rim - 1.0, _skirt - 0.8, d))


## How bare the old flow lies round an opening, 0 .. 1 (Terrain.color_for).
static func bare(x: float, z: float) -> float:
	var d := rim_distance(x, z)
	return 0.0 if d > 40.0 else 1.0 - Terrain.sstep(_skirt + 1.0, _skirt + 9.0, d)


## The openings over a rectangle of the map: Vector4(x, z, radius to leave out, 0).
static func gaps_in(r: Rect2) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for s in sites():
		for g: Vector4 in s["gaps"]:
			if r.grow(g.z + GAP).has_point(Vector2(g.x, g.y)):
				out.append(Vector4(g.x, g.y, g.z + GAP, 0.0))
	return out


# ----------------------------------------------------------------- what is near

## The cave whose box p is in or nearest to, {} when none is within `reach` of it.
static func near(p: Vector3, reach: float) -> Dictionary:
	var best := {}
	var far := reach
	for s in sites():
		var d := distance_to(s, p)
		if d < far:
			far = d
			best = s
	return best


static func distance_to(s: Dictionary, p: Vector3) -> float:
	var o: Vector3 = (s["xf"] as Transform3D).origin
	if absf(p.x - o.x) + absf(p.z - o.z) > 900.0:
		return 1e9
	var q := (s["inv"] as Transform3D) * p
	var b: AABB = s["box"]
	return q.distance_to(q.clamp(b.position, b.end))


## How much of the light of the open sea reaches p inside cave s, 0 .. 1.
static func daylight(s: Dictionary, p: Vector3) -> float:
	var d := info(s["id"])
	return grid_light(d["grid"], d["n"], ((s["inv"] as Transform3D) * p - (d["min"] as Vector3)) / float(d["cell"]))


static func grid_light(grid: PackedByteArray, n: Vector3i, q: Vector3) -> float:
	if q.x < 0.0 or q.y < 0.0 or q.z < 0.0 or q.x >= n.x - 1 or q.y >= n.y - 1 or q.z >= n.z - 1:
		return 1.0
	var i := Vector3i(q)
	var f := q - Vector3(i)
	var b := (i.z * n.y + i.y) * n.x + i.x
	var c := b + n.x * n.y
	var v := lerpf(lerpf(lerpf(grid[b], grid[b + 1], f.x), lerpf(grid[b + n.x], grid[b + n.x + 1], f.x), f.y),
			lerpf(lerpf(grid[c], grid[c + 1], f.x), lerpf(grid[c + n.x], grid[c + n.x + 1], f.x), f.y), f.z) / 255.0
	return v * sqrt(v)      # as cave_day in the shaders


## The rows that take a point of the world to its place in the light grid of something
## standing at `inv`: what the shaders call cave_a, cave_b and cave_c.
static func rows(inv: Transform3D, low: Vector3, n: Vector3i, cell: float) -> Array[Vector4]:
	var b := inv.basis
	var o := inv.origin - low + Vector3.ONE * cell * 0.5
	return [Vector4(b.x.x, b.y.x, b.z.x, o.x) / (n.x * cell), Vector4(b.x.y, b.y.y, b.z.y, o.y) / (n.y * cell),
			Vector4(b.x.z, b.y.z, b.z.z, o.z) / (n.z * cell)]


## Where p is in cave s: {inside, out: metres left to the open sea by the shortest way,
## sealed: no daylight can be seen from there}.
static func where(s: Dictionary, p: Vector3) -> Dictionary:
	var d := info(s["id"])
	var q := (s["inv"] as Transform3D) * p
	var at: PackedVector3Array = d["way_at"]
	var room: PackedFloat32Array = d["way_room"]
	var roof: PackedFloat32Array = d["way_roof"]
	var best := 0
	var deep := 1e9
	var next := 0
	var beside := 1e9
	for i in at.size():
		var w := q.distance_to(at[i]) - room[i]
		if w < deep and q.y < roof[i]:
			deep = w
			best = i
		if w < beside:
			beside = w
			next = i
	var inside := q.y < -2.0 and deep < 2.2
	if not inside and q.y < -2.0 and beside < 7.0 and daylight(s, p) < 0.3:
		# a far corner of a hall, or right under its roof
		inside = true
		deep = beside
		best = next
	var w: Array = d["way"][best]
	return {"inside": inside, "out": (d["way_out"] as PackedFloat32Array)[best] + maxf(deep + room[best], 0.0) * 0.6,
			"sealed": inside and w.size() > 7 and int(w[7]) == 0}


## The point of the centre lines of a design nearest to q, which is in its own space.
static func nearest(d: Dictionary, q: Vector3) -> int:
	var at: PackedVector3Array = d["way_at"]
	var best := 0
	var near2 := 1e12
	for i in at.size():
		var w := q.distance_squared_to(at[i])
		if w < near2:
			near2 = w
			best = i
	return best


## The shortest way from q (in the design's space) to the open sea: {"way": the middle of
## the galleries, from q on, "hub": where it ends, and the radius there is to go round in}.
## With `hall`, it already ends in the first place that wide (half its width, m) at least
## `least` metres on.
static func route(d: Dictionary, q: Vector3, hall := 0.0, least := 0.0) -> Dictionary:
	var at: PackedVector3Array = d["way_at"]
	var out: PackedFloat32Array = d["way_out"]
	var room: PackedFloat32Array = d["way_room"]
	var i := nearest(d, q)
	var way: Array[Vector3] = [at[i]]
	var from := out[i]
	while way.size() < 400:
		if hall > 0.0 and room[i] >= hall and from - out[i] >= least:
			way.pop_back()
			return {"way": way, "hub": Vector4(at[i].x, at[i].y, at[i].z, minf(room[i] * 0.6, 5.0))}
		var best := -1
		var cost := 1e9
		for j in at.size():
			if out[j] >= out[i] - 0.2:
				continue
			var l := at[i].distance_to(at[j])
			if l > maxf(room[i], room[j]) + 3.8:
				continue
			# along the shortest way what is left grows less by just the metres swum
			var c := absf(out[i] - out[j] - l) * 4.0 + l
			if c < cost:
				cost = c
				best = j
		if best < 0:
			break
		i = best
		way.append(at[i])
	var top := Vector3.INF
	for o: Array in d["openings"]:
		var c := Vector3(o[0], 2.6, o[1])
		if c.distance_to(way[-1]) < top.distance_to(way[-1]) or not top.is_finite():
			top = c
	# under the opening first, then straight up
	if Vector2(way[-1].x - top.x, way[-1].z - top.z).length() > 1.5:
		way.append(Vector3(top.x, way[-1].y, top.z))
	way.append(Vector3(top.x, 0.8, top.z))
	return {"way": way, "hub": Vector4(top.x, top.y, top.z, 4.6)}


# ---------------------------------------------------------------- the cracks

## A crack in the roof is too narrow for the sun's own shadows to let it through: this
## lamp makes the bright patch at the foot of its beam (GodRays._sky_beams).
static func _lamp(beam: Array) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.name = "Crack"
	l.add_to_group("cave_cracks")
	l.set_meta("beam", beam)
	l.light_color = Color(0.70, 0.93, 1.0)
	l.light_specular = 0.15
	l.spot_attenuation = 0.0
	l.spot_angle_attenuation = 1.4
	l.spot_range = LAMP_UP + float(beam[2]) * 1.35 + 3.0
	l.spot_angle = rad_to_deg(atan(float(beam[1]) * 1.15 / LAMP_UP))
	l.distance_fade_enabled = true
	l.distance_fade_begin = 48.0
	l.distance_fade_length = 10.0
	l.visible = false
	return l


## way: where the sunlight goes under the water; strength: 0 by night .. 1.
static func shine(way: Vector3, strength: float) -> void:
	if instance == null:
		return
	for l: SpotLight3D in instance.get_tree().get_nodes_in_group("cave_cracks"):
		var top: Vector3 = l.get_meta("beam")[0]
		l.visible = strength > 0.02
		if l.visible:
			l.global_transform = Transform3D(Basis.looking_at(way, Vector3.RIGHT), top - way * LAMP_UP)
			l.light_energy = LAMP_POWER * strength * exp(top.y / 26.0)


# ----------------------------------------------------------------- loading

## A new game: the rock of every cave, and what was in it, went with the old one.
static func forget() -> void:
	for s in _sites:
		for n: Node in s.get("wait", []):
			n.free()
		for k: String in ["wait", "root", "stocked"]:
			s.erase(k)
		if s["state"] != ASKED:
			s["state"] = OUT


func _ready() -> void:
	instance = self
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/cave_rock.gdshader")
	var dir := "res://assets/textures/seafloor/"
	for t: Array in [["wall_albedo_tex", "cave_wall_albedo"], ["wall_normal_tex", "cave_wall_normal"], ["floor_albedo_tex", "cave_floor_albedo"],
			["floor_normal_tex", "cave_floor_normal"], ["lava_albedo_tex", "lava_albedo"], ["lava_normal_tex", "lava_normal"], ["grain_tex", "grain"]]:
		_mat.set_shader_parameter(t[0], load(dir + t[1] + ".png"))
	_mat.set_shader_parameter("macro", Terrain.macro_tex())


func _process(_delta: float) -> void:
	var g := Game.instance
	if g == null or g.player == null:
		return
	var t0 := Time.get_ticks_usec()
	var p := g.player.global_position
	for s in sites():
		var d := distance_to(s, p)
		if s["state"] == OUT:
			if d < LOAD:
				ResourceLoader.load_threaded_request(DIR + s["id"] + ".glb")
				s["state"] = ASKED
		if d > DROP:
			if s["state"] != OUT:
				_drop(s)
			continue
		if s["state"] == ASKED or s["state"] == COMING:
			bring(s, d < SOON)
	last_ms = (Time.get_ticks_usec() - t0) / 1000.0
	worst_ms = maxf(worst_ms, last_ms)


## Goes on bringing in the rock of a cave: a section a call, or all of it `now`.
func bring(s: Dictionary, now: bool) -> void:
	var path: String = DIR + s["id"] + ".glb"
	if s["state"] == OUT:
		ResourceLoader.load_threaded_request(path)
		s["state"] = ASKED
	if s["state"] == ASKED:
		if not now and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		var scene := ResourceLoader.load_threaded_get(path) as PackedScene
		if scene == null:
			push_warning("no cave: " + path)
			s["state"] = HERE
			return
		var root := Node3D.new()
		root.name = String(s["id"]).to_pascal_case()
		root.transform = s["xf"]
		add_child(root)
		s["root"] = root
		for b: Array in s["beams"]:
			if float(b[1]) < 2.0:
				root.add_child(_lamp(b))
		var parts := scene.instantiate()
		var wait: Array[Node] = []
		for c in parts.get_children():
			parts.remove_child(c)
			c.owner = null
			wait.append(c)
		parts.free()
		s["wait"] = wait
		s["state"] = COMING
	var left: Array[Node] = s["wait"]
	while not left.is_empty():
		_add_section(s["root"], left.pop_front())
		if not now:
			break
	if left.is_empty():
		s["state"] = HERE
		CaveLife.fill(s, s["root"])


func _add_section(root: Node3D, part: Node) -> void:
	var mi := part as MeshInstance3D
	if mi:
		mi.material_override = _mat
	for b in part.find_children("*", "StaticBody3D", true, false):
		(b as StaticBody3D).collision_layer = 1
		(b as StaticBody3D).collision_mask = 0
	root.add_child(part)


func _drop(s: Dictionary) -> void:
	if s["state"] == ASKED:
		return              # let it finish; it goes next time
	for n: Node in s.get("wait", []):
		n.free()
	s["wait"] = [] as Array[Node]
	if s.has("root"):
		(s["root"] as Node).queue_free()
		s.erase("root")
	s["state"] = OUT
