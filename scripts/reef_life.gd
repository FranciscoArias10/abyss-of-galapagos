class_name ReefLife
extends Node3D
## The fish of a chunk that live by themselves (ReefFish), whoever lives in its dens (Dweller),
## and the small groups of sergeant majors over its shallow rocks: who lives where, by the depth,
## the lava and what grows on it. One node for all of them, that sleeps while the diver is far.

## Of each kind: in how many chunks it lives (or on how many rocks), and between which depths (m)
const DAMSEL := [0.5, 2.0, 15.0]
const HOGFISH := [0.50, 5.0, 40.0]
const PUFFER := [0.34, 3.0, 26.0]
const TRUMPET := [0.36, 3.0, 28.0]
const SERGEANT := [0.30, 2.0, 13.0]
const HAWKFISH := [0.55, 2.0, 30.0]
const BOXFISH := [0.36, 3.0, 26.0]
const PORCUPINEFISH := [0.50, 3.0, 40.0]     # (of the chunks whose rocks have a ledge)
const BLENNY := [0.60, 1.5, 7.0]             # (of the rocks, up to three in a chunk)
const SCORPIONFISH := [0.45, 2.0, 30.0]
const LIZARDFISH := [0.50, 2.0, 27.0]        # (of the chunks with sand beside a rock)
const START := Vector2i(-1, 0)               # the diver starts at the edge of it: these three are
const LUCK := 1.7                            # so much more often about it, so that he meets them
const GOLDEN := 0.14         # how many of the puffers are in their golden phase
const YELLOW := 0.25         # and of the trumpetfish in their yellow one
const GREEN := 0.25          # how many of the ledges have green spiny lobsters instead of red ones
const GREEN_AT := Vector2i(-1, 0)     # and the ledge of this chunk: so there are some of both near the start
const CRABS := 0.9           # zayapas to each large rock out of the water
const OCTOPUSES := 0.75      # how many of the round holes have an octopus in them
## Who lives in the tunnels of Seabed.DENS, and how many of each ten
const MORAYS := {"lava_den_0": {"moray_green": 5, "moray_dovii": 3, "moray_zebra": 2}, "lava_den_3": {"moray_green": 4, "moray_dovii": 4, "moray_zebra": 2}, "lava_den_4": {"moray_jewel": 10}}

static var crumbs := Vector3.INF     # where the diver has just opened something to eat (scatter)
static var _crumbs_till := 0
static var _offered := false         # it was not the diver, but a ray that digs
static var groomed: Array[Vector2] = []      # where giant sunfish come to be cleaned (WorldDecor)

var fish: Array[ReefFish] = []
var dwellers: Array[Dweller] = []
var _middle := Vector3.ZERO
var _reach := 0.0
var _awake := false
var _puffs: Array[GPUParticles3D] = []
var _ink: GPUParticles3D


static func forget() -> void:
	crumbs = Vector3.INF
	_crumbs_till = 0
	_offered = false


## Something is opened at p: for a while whoever feeds on such things comes for the rest.
static func scatter(p: Vector3) -> void:
	crumbs = p
	_crumbs_till = Time.get_ticks_msec() + 22000
	_offered = false


## The same for what an animal digs up, unless the diver has just opened something himself.
static func offer(p: Vector3) -> void:
	if Time.get_ticks_msec() > _crumbs_till or p.distance_to(crumbs) < 6.0 and _offered:
		crumbs = p
		_crumbs_till = Time.get_ticks_msec() + 6000
		_offered = true


static func fresh(p: Vector3, within: float) -> bool:
	return Time.get_ticks_msec() < _crumbs_till and p.distance_to(crumbs) < within


# ----------------------------------------------------------------- who lives here

## Peoples a chunk, with random numbers of its own: whatever else lives there stays as it is.
static func settle(job: Dictionary, key: Vector2i, rocks: Array) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(key.x * 4517 + 11, key.y * 52361 + 29))
	var tops: Array[Vector3] = []                # open water half a metre over the rocks of the chunk
	var homes := rocks.filter(func(e: Dictionary) -> bool: return not e["kind"] in ["rubble", "den"] and float(e["foot"]) > 0.8)
	for i in mini(homes.size(), 26):
		if not await WorldDecor._slice(job):
			return false
		var e: Dictionary = homes[rng.randi() % homes.size()]
		var at: Vector3 = (e["xf"] as Transform3D).origin + Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5)) * float(e["foot"])
		var c := _over(at.x, at.z)
		if c != Vector3.INF and Formations.shade(c) < 0.3 and not tops.any(func(q: Vector3) -> bool: return Vector2(q.x - c.x, q.z - c.z).length() < 4.0):
			tops.append(c)
	var life := ReefLife.new()
	life.name = "ReefLife"
	life._fill_dens(rocks, key)
	life._people_shore(rocks, key)
	# a damselfish to each good rock, up to five
	for c in tops:
		if life.fish.size() < 5 and _deep(c, DAMSEL) and rng.randf() < float(DAMSEL[0]):
			life._add("damselfish", "damselfish", c, rng.randf_range(1.5, 2.2), rng)
	var one := func(k: Array) -> Vector3: return _one(tops, k, rng)
	var at: Vector3 = one.call(HOGFISH)
	for q in groomed:
		if Vector2i((q / Terrain.CHUNK).floor()) == key:
			# by a station of the giant sunfish there is a family of them for certain
			at = _over(q.x + 3.5, q.y + 2.0)
			for c in tops:
				if Vector2(c.x - q.x, c.z - q.y).length() < 12.0:
					at = c
	if at != Vector3.INF:
		var family: Array[ReefFish] = [life._add("hogfish_male", "hogfish_male", at, 13.0, rng)]
		for i in rng.randi_range(1, 3):
			family.append(life._add("hogfish", "hogfish", at, 5.0, rng))
		for f in family:
			f.pack = family
	at = one.call(PUFFER)
	if at != Vector3.INF:
		life._add("puffer", "puffer_golden" if rng.randf() < GOLDEN else "puffer", at, 6.0, rng)
	at = one.call(TRUMPET)
	if at != Vector3.INF:
		var f := life._add("trumpetfish", "trumpetfish_yellow" if rng.randf() < YELLOW else "trumpetfish", at, 9.0, rng)
		for q: Vector4 in job.get("tall", []):
			if Vector2(q.x - at.x, q.z - at.z).length() < 10.0:
				f.perches.append(q)
	# sergeant majors pick at the plankton over the shallowest rocks
	var shoal := [[], []]
	var groups := 2
	for c in tops:
		if groups > 0 and _deep(c, SERGEANT) and rng.randf() < float(SERGEANT[0]):
			var r := rng.randf_range(1.5, 2.8)
			var p := c + Vector3.UP * rng.randf_range(0.3, 1.2)
			if p.y < -1.7 and WorldDecor._round_free(p, r, job.get("corals", [])):
				WorldDecor._ring_of_fish(shoal, rng, p, r, rng.randi_range(6, 14), 0.38)
				groups -= 1
	if not (shoal[0] as Array).is_empty():
		WorldDecor._emit_residents(job, "sergeant", shoal)
	if not await life._later(job, key, tops, homes) or not await life._sitters(job, key, tops, homes):
		life.free()
		return false
	var count := life.fish.size() + life.dwellers.size()
	if count == 0:
		life.free()
		return true
	for f in life.fish:
		life._middle += f.home / count
	for w in life.dwellers:
		life._middle += w.home / count
	for f in life.fish:
		life._reach = maxf(life._reach, f.home.distance_to(life._middle) + f.room)
		life.add_child(f)
	for w in life.dwellers:
		life._reach = maxf(life._reach, w.home.distance_to(life._middle))
		life.add_child(w)
	(job["chunk"] as Node3D).add_child(life)
	return true


## The kinds that came later, with random numbers of their own: nobody has moved for them.
func _later(job: Dictionary, key: Vector2i, tops: Array[Vector3], homes: Array) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(key.x * 8087 + 17, key.y * 27901 + 53))
	var luck := LUCK if (key - START).length_squared() < 3 else 1.0
	# hawkfish, a few together, where there is most coral to sit on
	var corals := (job.get("corals", []) as Array).map(func(q: Array) -> Vector3: return (q[0] as Transform3D).affine_inverse().origin)
	if rng.randf() < float(HAWKFISH[0]) * luck:
		var at := Vector3.INF
		var most := -1.0
		for c in tops:
			var here := rng.randf() * 2.0
			for q: Vector3 in corals:
				here += 1.0 if q.distance_squared_to(c) < 5.0 else 0.0
			if _deep(c, HAWKFISH) and here > most:
				most = here
				at = c
		if at != Vector3.INF:
			var some: Array[ReefFish] = []
			for i in rng.randi_range(2, 4):
				some.append(_add("hawkfish", "hawkfish", at, 2.4, rng))
			for f in some:
				f.pack = some
				for q: Vector3 in corals:
					if Vector2(q.x - at.x, q.z - at.z).length() < 3.2:
						f.perches.append(Vector4(q.x, q.y, q.z, 0.0))
	if not await WorldDecor._slice(job):
		return false
	# a boxfish and his females, each of them with a ground of her own
	var by := _one(tops, BOXFISH, rng, luck)
	if by != Vector3.INF:
		var near := tops.filter(func(c: Vector3) -> bool: return c.distance_to(by) < 13.0 and _deep(c, BOXFISH))
		var family: Array[ReefFish] = [_add("boxfish_male", "boxfish_male", by, 5.0, rng)]
		for i in rng.randi_range(1, 3):
			family.append(_add("boxfish", "boxfish", near[rng.randi() % near.size()], 2.6, rng))
		for f in family:
			f.pack = family
	if rng.randf() < float(PORCUPINEFISH[0]) * luck:
		var den: Array[Vector3] = await _ledge(job, homes, rng)
		if not is_instance_valid(job["chunk"]):
			return false
		if not den.is_empty():
			_add("porcupinefish", "porcupinefish", den[2] + Vector3.UP * 0.8, 8.0, rng).bed = den
	return true


## Those that sit on the bottom, with random numbers of their own as well: blennies on the
## shallowest rocks, each with a ground of its own, a scorpionfish among the growths, one or two
## lizardfish on the sand beside the rocks.
func _sitters(job: Dictionary, key: Vector2i, tops: Array[Vector3], homes: Array) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(key.x * 9341 + 31, key.y * 33413 + 71))
	var luck := LUCK if (key - START).length_squared() < 3 else 1.0
	var some := 0
	for c in tops:
		if some < 3 and _deep(c, BLENNY) and rng.randf() < float(BLENNY[0]) * luck:
			some += 1
			_add("blenny", "blenny", c, 1.5, rng)
	var at := _one(tops, SCORPIONFISH, rng, luck)
	if at != Vector3.INF:
		_add("scorpionfish", "scorpionfish", at, 2.2, rng)
	some = rng.randi_range(1, 2) if rng.randf() < float(LIZARDFISH[0]) * luck and not homes.is_empty() else 0
	for i in 40:
		if some == 0:
			break
		if (i & 7) == 0 and not await WorldDecor._slice(job):
			return false
		var e: Dictionary = homes[rng.randi() % homes.size()]
		var q := (e["xf"] as Transform3D).origin + Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * (float(e["foot"]) + rng.randf_range(0.4, 2.4))
		q.y = Seabed.ground_y(q.x, q.z) + 0.4
		if _deep(q, LIZARDFISH) and Terrain.lava_field(q.x, q.z) < 0.15 and Terrain.normal_at(q.x, q.z).y > 0.94 and not Seabed.solid(q) and Caves.near(q, 3.0).is_empty():
			some -= 1
			_add("lizardfish", "lizardfish", q, 2.4, rng)
	return true


## A place under a roof of rock where a porcupinefish can spend the day: its bed, the way out
## of there and the open water before it. Empty when these rocks have none.
static func _ledge(job: Dictionary, homes: Array, rng: RandomNumberGenerator) -> Array[Vector3]:
	var best: Array[Vector3] = []
	var most := 0.0
	var found := 0
	for i in 420 if not homes.is_empty() else 0:
		if (i & 15) == 0 and not await WorldDecor._slice(job):
			return []
		if found > 2:
			break
		var e: Dictionary = homes[rng.randi() % homes.size()]
		var o: Vector3 = (e["xf"] as Transform3D).origin
		var out := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
		var p := o + out * (float(e["foot"]) + 1.0) + out.cross(Vector3.UP) * float(e["foot"]) * rng.randf_range(-0.6, 0.6)
		p.y = Seabed.ground_y(p.x, p.z) + 0.30
		if not _deep(p, PORCUPINEFISH) or Seabed.solid(p):
			continue
		# in from the open sand to the foot of the rock, and a little back
		var in_ := -out * (float(e["foot"]) + 1.0)
		var t := Seabed.first_hit(p, p + in_)
		if t < 0.0:
			continue
		var at := p + in_ * t + out * 0.44
		at.y = Seabed.ground_y(at.x, at.z) + 0.24
		var roof := Seabed.first_hit(at, at + Vector3.UP * 1.5) * 1.5
		if roof < 0.22 or Seabed.solid(at):
			continue
		var gate := Vector3.INF
		for k in 8:
			var q := at + out * (0.5 + 0.35 * k)
			q.y = maxf(Seabed.ground_y(q.x, q.z) + 0.35, at.y)
			if Seabed.solid(q):
				break
			if Seabed.first_hit(q, q + Vector3.UP * 3.0) < 0.0:
				gate = q
				break
		if gate == Vector3.INF or Seabed.first_hit(at, gate + out * 0.35) >= 0.0:
			continue
		var worth := at.distance_to(gate) + 1.5 - roof
		var side := out.cross(Vector3.UP)
		if worth > most and Seabed.first_hit(at, at + side * 0.26) < 0.0 and Seabed.first_hit(at, at - side * 0.26) < 0.0 and Seabed.first_hit(at, at - out * 0.36) < 0.0:
			most = worth
			best = [at, out, gate]
			found += 1
	return best


## One of the places at the right depth, if the kind lives in this chunk; INF if it does not.
static func _one(tops: Array[Vector3], k: Array, rng: RandomNumberGenerator, luck := 1.0) -> Vector3:
	var fit := tops.filter(func(c: Vector3) -> bool: return _deep(c, k))
	return fit[rng.randi() % fit.size()] if not fit.is_empty() and rng.randf() < float(k[0]) * luck else Vector3.INF


static func _deep(c: Vector3, k: Array) -> bool:
	return -c.y > float(k[1]) and -c.y < float(k[2])


## Half a metre over the highest rock at x, z; INF where the water is too shallow for it.
static func _over(x: float, z: float) -> Vector3:
	var under := Seabed.ground_y(x, z)
	var top := Seabed.rock_below(x, z, under + 14.0, under)
	var y := maxf(under, (top["position"] as Vector3).y if not top.is_empty() else under) + 0.5
	return Vector3(x, y, z) if y < -1.6 and not Seabed.solid(Vector3(x, y, z)) else Vector3.INF


## Somebody for each den of the chunk.
func _fill_dens(rocks: Array, key: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(key.x * 7103 + 3, key.y * 40961 + 19))
	for e: Dictionary in rocks:
		if e["kind"] != "den":
			continue
		var xf: Transform3D = e["xf"]
		var d := Seabed.den(e["id"])
		if MORAYS.has(e["id"]):
			var roll := rng.randi() % 10
			var who := ""
			for k: String in MORAYS[e["id"]]:
				if roll >= 0:
					who = k
				roll -= int(MORAYS[e["id"]][k])
			var m := Moray.new()
			m.setup(who, xf * (d["line"] as PackedVector3Array), d["doors"], e["open"], rng.randi())
			_house(m)
		elif e["id"] == "lava_den_1":
			# spiny lobsters side by side under the ledge, nearly always the red ones
			var kind := "spiny_lobster_green" if rng.randf() < GREEN or key == GREEN_AT else "spiny_lobster_red"
			var beds: Array = d["beds"]
			var none := rng.randi() % beds.size()
			for i in beds.size():
				var roll := [rng.randi(), rng.randf()]
				if i != none and e["open"][i] and roll[1] < 0.85:
					var l := SpinyLobster.new()
					l.setup(kind, xf * (beds[i][0] as Vector3), xf.basis.z.normalized(), roll[0])
					_house(l)
		elif e["id"] == "lava_den_2" and rng.randf() < OCTOPUSES:
			var o := Octopus.new()
			o.setup(xf * (d["line"] as PackedVector3Array), (d["doors"] as Vector2i).x, rng.randi())
			_house(o)
			_leftovers(o, rng)


## What an octopus has left before its door: shells of pearl oysters and urchins, clean and open.
func _leftovers(o: Octopus, rng: RandomNumberGenerator) -> void:
	var out := Vector3(o._out.x, 0.0, o._out.z).normalized()
	var kinds := [[], []]
	for i in rng.randi_range(6, 10):
		var p := o.home + out * rng.randf_range(0.26, 0.95) + out.cross(Vector3.UP) * rng.randfn(0.0, 0.20)
		var y := Seabed.ground_y(p.x, p.z)
		var up := Terrain.normal_at(p.x, p.z)
		var rock := Seabed.rock_below(p.x, p.z, o.home.y + 0.1, y)
		if not rock.is_empty():
			y = (rock["position"] as Vector3).y
			up = rock["normal"]
		if o.home.y - y > 0.75 or up.y < 0.6:
			continue
		var urchin := rng.randf() < 0.35
		var s := rng.randf_range(0.42, 0.72)
		var tilt := up.rotated(Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU), rng.randf_range(0.05, 0.45))
		(kinds[1 if urchin else 0] as Array).append(Transform3D(Seabed.basis_up(tilt.normalized(), rng.randf() * TAU, s), Vector3(p.x, y, p.z) + up * (0.007 if urchin else 0.004)))
	for k in 2:
		if (kinds[k] as Array).is_empty():
			continue
		var m := MultiMeshInstance3D.new()
		m.multimesh = MultiMesh.new()
		m.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		m.multimesh.mesh = AssetFactory.reef_mesh("oyster_held_0") if k == 0 else AssetFactory.mesh_from_scene(load("res://assets/fauna/urchin_open.glb"), "urchin_open")
		m.material_override = AssetFactory.held_food_material(["oyster_held_0", "urchin_open"][k])
		m.multimesh.instance_count = kinds[k].size()
		for i in kinds[k].size():
			m.multimesh.set_instance_transform(i, kinds[k][i])
		m.top_level = true
		m.visibility_range_end = 16.0
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)


## Zayapas on the rocks that stand out of the water.
func _people_shore(rocks: Array, key: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(key.x * 6521 + 23, key.y * 30011 + 41))
	var dry := rocks.filter(func(e: Dictionary) -> bool:
		var y := (e["xf"] as Transform3D).origin.y
		return e["kind"] == "boulder" and float(e["top"]) > 0.25 and y > -1.6 and y < 1.2)
	for i in mini(ceili(dry.size() * CRABS), 10):
		var e: Dictionary = dry[rng.randi() % dry.size()]
		var a := rng.randf() * TAU
		var at := (e["xf"] as Transform3D).origin + Vector3(cos(a), 0.0, sin(a)) * float(e["foot"]) * rng.randf_range(0.0, 1.1)
		at.y = maxf(float(e["top"]), 0.0)
		var z := Zayapa.new()
		z.setup(at, rng.randi())
		_house(z)


func _house(w: Dweller) -> void:
	w.life = self
	w.position = w.home
	w.name = "%s_%d" % [w.kind.capitalize().replace(" ", ""), dwellers.size()]
	dwellers.append(w)


func _add(species: String, model: String, at: Vector3, r: float, rng: RandomNumberGenerator) -> ReefFish:
	var f := ReefFish.new()
	f.life = self
	f.setup(species, model, at, r, rng.randi())
	f.name = "%s_%d" % [species.capitalize().replace(" ", ""), fish.size()]
	fish.append(f)
	return f


# ----------------------------------------------------------------- frame by frame

func _process(delta: float) -> void:
	var pl: Player = Game.instance.player if Game.instance else null
	if pl == null or pl.global_position.distance_to(_middle) > _reach + ReefFish.SEEN + 6.0:
		if _awake:
			_awake = false
			for f in fish:
				f.visible = false
			for w in dwellers:
				w.visible = false
		return
	_awake = true
	var space := get_world_3d().direct_space_state
	for f in fish:
		f.live(delta, pl, space)
	for w in dwellers:
		w.live(delta, pl, space)


## The cloud an octopus leaves behind.
func ink(at: Vector3) -> void:
	if _ink == null:
		_ink = AssetFactory.silt_puff(1.15, Color(0.040, 0.026, 0.024, 0.78))
		_ink.top_level = true
		add_child(_ink)
	_ink.global_position = at
	_ink.restart()


## A puff of sand where one of them has put its nose in.
func stir(at: Vector3) -> void:
	if _puffs.size() < 2:
		var p := AssetFactory.silt_puff(0.8, Color(0.80, 0.75, 0.62, 0.40))
		p.top_level = true
		add_child(p)
		_puffs.append(p)
	var p: GPUParticles3D = _puffs.pop_front() if _puffs.size() > 1 else _puffs[0]
	if not _puffs.has(p):
		_puffs.append(p)
	p.global_position = at
	p.restart()
