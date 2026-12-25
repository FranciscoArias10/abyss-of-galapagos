class_name WhaleShark
extends SeaCreature
## The whale shark, the largest fish there is. Nearly all those that come to Galápagos are grown females,
## many of them heavy with young, and nobody has ever seen one feed there: they only pass. This one goes
## on its long round over the deep water (way), slowly, always at the same beat, now nearer the surface
## and now farther down. A diver may go along beside it. If he is in its way it bends off to pass him by;
## if he touches it, or crowds its head, it leans over and turns its back on him, where its skin is as
## thick as a hand, beats harder and goes down. It is never alone: remoras hold on to its skin, and
## silky sharks swim about it (Silky.host).

const LOOK := 17.0            # metres of its way that it looks ahead
const AXIS := 0.05            # how high the line lies about which its skin is measured (skin_at)
## Where its body is cut into the parts that the diver bumps into: they go with it as it bends
const CUTS := [-5.10, -4.60, -3.70, -2.40, -0.90, 0.70, 2.20, 3.50, 4.40]

## From the foot to the tip of its large fins, by twos: the pectorals and the lobes of its tail
const FINS := [Vector3(0.9, -0.5, -2.4), Vector3(2.75, -1.12, -1.4), Vector3(-0.9, -0.5, -2.4), Vector3(-2.75, -1.12, -1.4),
	Vector3(0.0, 0.1, 4.6), Vector3(0.0, 2.35, 6.25), Vector3(0.0, 0.0, 4.6), Vector3(0.0, -1.35, 5.15)]

static var _others: Array[WhaleShark] = []
static var _tri: TriangleMesh        # its skin, as it was modelled
static var _pieces: Array[Dictionary] = []       # and what it is made of for who bumps into it: "at" (z), "pts"

## A remora: it holds on with the disc on its head, lets go after a while and settles somewhere else
class Rider:
	var fish: MeshInstance3D
	var size := 1.0
	var at := Vector2.ZERO    # where on the whale: along it and how far round (skin_at)...
	var to := Vector2.ZERO    # ...and where it goes
	var rest := Transform3D()  # the skin there, before it bends
	var hold := 20.0          # seconds until it lets go
	var gap := 0.0
	var phase := 0.0


var way := PackedVector2Array()          # its round, a point every ten metres or so (round_about)
var from := 0.0               # how far along it, it begins (0..1)
var _next := 0
var _tops := PackedFloat32Array()        # how high the rocks come up at each point of it
var _top_i := 0
var _top_t := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _turning := 0.0           # radians a second, to its left
var _speed := 1.0
var _amount := 0.8
var _crowd := 0.0             # how much he bothers it (seconds)
var _lean := 0.0              # which side it leans over to, and how far
var _riders: Array[Rider] = []


# ----------------------------------------------------------------- setting up

## A round for it about c, at `beyond` metres outside the place where the water gets `deep`.
static func round_about(c: Vector2, deep: float, beyond: float) -> PackedVector2Array:
	const SIDES := 40
	var r := PackedFloat32Array()
	for i in SIDES:
		var on := Vector2.from_angle(i * TAU / SIDES)
		var d := 16.0
		while d < 420.0:
			if Terrain.height_at(c.x + on.x * d, c.y + on.y * d) < -deep and Terrain.height_at(c.x + on.x * (d + 12.0), c.y + on.y * (d + 12.0)) < -deep:
				break
			d += 6.0
		r.append(d + beyond)
	for k in 6:                    # no corners in it, and nowhere nearer than that
		var was := r.duplicate()
		for i in SIDES:
			r[i] = maxf(was[i], 0.5 * (was[(i + SIDES - 1) % SIDES] + was[(i + 1) % SIDES]))
	var round_ := PackedVector2Array()
	for i in SIDES:
		round_.append(c + Vector2.from_angle(i * TAU / SIDES) * r[i])
	return smooth_way(round_)


## The closed line through those points, one every eleven metres.
static func smooth_way(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var left := 0.0
	var n := pts.size()
	for i in n:
		var was := pts[i]
		for k in range(1, 25):
			var q := pts[i].cubic_interpolate(pts[(i + 1) % n], pts[(i + n - 1) % n], pts[(i + 2) % n], k / 24.0)
			left -= was.distance_to(q)
			was = q
			if left <= 0.0:
				out.append(q)
				left += 11.0
	return out


func _enter_tree() -> void:
	super()
	_others.append(self)


func _exit_tree() -> void:
	super()
	_others.erase(self)


func _ready() -> void:
	super()
	_learn(_body.mesh)
	for cs in _flesh.get_children():
		cs.free()
	for piece in _pieces:
		var hull := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for q: Vector3 in piece["pts"]:
			pts.append(q * size)
		hull.points = pts
		var cs := CollisionShape3D.new()
		cs.shape = hull
		cs.position.z = float(piece["at"]) * size
		_flesh.add_child(cs)
	for i in _rng.randi_range(5, 8):
		_take_on(i)
	_tops.resize(way.size())
	_tops.fill(-INF)
	if not way.is_empty():
		_next = int(from * way.size()) % way.size()
		var p := way[_next]
		_next = (_next + 2) % way.size()
		position = Vector3(p.x, maxf(-12.0, Terrain.height_at(p.x, p.y) + float((_cfg[3] as Vector2).x)), p.y)
		_yaw = atan2(p.x - way[_next].x, p.y - way[_next].y)
	basis = Basis(Vector3.UP, _yaw)
	vel = -basis.z * _speed


## The skin and the parts of its body, once for all of them.
static func _learn(mesh: Mesh) -> void:
	if _tri:
		return
	_tri = mesh.generate_triangle_mesh()
	for i in CUTS.size() - 1:
		var z: float = 0.5 * (float(CUTS[i]) + float(CUTS[i + 1]))
		var pts := PackedVector3Array()
		for e: float in [CUTS[i], CUTS[i + 1]]:
			for k in 14:
				var a := (k + 0.5) * TAU / 14.0
				var h := _tri.intersect_ray(Vector3(0.0, AXIS, e), Vector3(cos(a), sin(a), 0.0))
				if not h.is_empty():
					var q: Vector3 = h["position"]
					# (not out into a fin)
					q = Vector3(0.0, AXIS, e) + (q - Vector3(0.0, AXIS, e)).limit_length(1.22)
					pts.append(q - Vector3(0.0, 0.0, z))
		_pieces.append({"at": z, "pts": pts})
	# its fins: the pectorals, the first of its back, and both lobes of its tail. Of each, the outermost
	# points in so many directions
	const AT := [-1.6, -1.6, 0.6, 5.2, 5.0]
	var most := PackedVector3Array()
	var far := PackedFloat32Array()
	var ways := PackedVector3Array()
	for x in [-1.0, 0.0, 1.0]:
		for y in [-1.0, 0.0, 1.0]:
			for z in [-1.0, 0.0, 1.0]:
				if x != 0.0 or y != 0.0 or z != 0.0:
					ways.append(Vector3(x, y, z).normalized())
	most.resize(ways.size() * AT.size())
	far.resize(most.size())
	far.fill(-INF)
	for q in mesh.get_faces():
		var i := -1
		if q.z > 4.55:
			i = 3 if q.y > 0.0 else 4
		elif q.z < 0.6 and absf(q.x) > 1.12 and q.y < 0.1:
			i = 0 if q.x > 0.0 else 1
		elif q.y > 1.26 and q.z < 2.0:
			i = 2
		if i >= 0:
			for k in ways.size():
				var d := q.dot(ways[k])
				if d > far[i * ways.size() + k]:
					far[i * ways.size() + k] = d
					most[i * ways.size() + k] = q
	for i in AT.size():
		var pts := PackedVector3Array()
		for k in ways.size():
			var q := most[i * ways.size() + k] - Vector3(0.0, 0.0, float(AT[i]))
			if far[i * ways.size() + k] > -INF and not pts.has(q):
				pts.append(q)
		if pts.size() > 5:
			_pieces.append({"at": AT[i], "pts": pts})


# ----------------------------------------------------------------- its body

## Where a point of the model is now that it swims: the wave and the bow of fauna.gdshaderinc.
func _bent(v: Vector3) -> Vector3:
	var s: Dictionary = Fauna.SWIM["whale_shark"]
	var box := _body.mesh.get_aabb()
	var long := box.size.z
	var t := clampf((v.z - box.position.z) / long, 0.0, 1.0)
	v.x += sin(_phase - v.z * TAU / float(s["wave_len"])) * float(s["amp"]) * _amount * (float(s["still"]) + pow(t, float(s["stiff"])))
	if absf(_curl.x) > 0.001:
		var a := (0.5 - (v.z - box.position.z) / long) * _curl.x
		var r := long / _curl.x
		v = Vector3(r - (r - v.x) * cos(a), v.y, box.position.z + 0.5 * long - (r - v.x) * sin(a))
	return v


## How far round it is turned there (radians).
func _slant(z: float) -> float:
	var on := _bent(Vector3(0.0, 0.0, z + 0.2)) - _bent(Vector3(0.0, 0.0, z - 0.2))
	return atan2(on.x, on.z)


## Its skin as it was modelled, z along it (m at size 1) and so far round it (radians; 0: its right
## flank, PI / 2 its back): y points out of it, z to its tail.
static func _at_rest(z: float, a: float) -> Transform3D:
	var on := Vector3(cos(a), sin(a), 0.0)
	var h := _tri.intersect_ray(Vector3(0.0, AXIS, z), on)
	var at: Vector3 = h.get("position", Vector3(0.0, AXIS, z) + on)
	var out: Vector3 = h.get("normal", on)
	out = out if out.dot(on) > 0.0 else -out
	var back := (Vector3(0.0, 0.0, 1.0) - out * out.z).normalized()
	return Transform3D(Basis(out.cross(back), out, back), at)


## The same just now, in the world.
func skin_at(z: float, a: float) -> Transform3D:
	return global_transform * _moved(_at_rest(z, a))


## The way out of its flesh from there, if it is in it.
func way_out(p: Vector3) -> Vector3:
	var v := global_transform.affine_inverse() * p / size
	var z := v.z
	var off := v - _bent(Vector3(0.0, AXIS, z))
	off.z = 0.0
	if z < CUTS[0] or z > CUTS[-1] or off.length() > 1.4 or off.length() < 0.001:
		return Vector3.ZERO
	var skin := _at_rest(z, atan2(off.y, off.x)).origin
	var deep := Vector2(skin.x, skin.y - AXIS).length() - off.length()
	return global_transform.basis * off.normalized() * maxf(deep, 0.0) * size


func _moved(rest: Transform3D) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _slant(rest.origin.z)) * rest.basis, _bent(rest.origin) * size)


## For who swims round it: the line through its trunk as it is bent, and through its large fins.
func _lines(p: Vector3) -> PackedVector3Array:
	var on := Transform3D(global_transform.basis, p)
	var out := PackedVector3Array()
	for z: float in [-4.6, -1.8, -1.8, 1.2, 1.2, 4.4]:
		out.append(on * (_bent(Vector3(0.0, 0.1, z)) * size))
	for q in FINS:
		out.append(on * (_bent(q) * size))
	return out


func _animate(delta: float, spd: float) -> void:
	var k := spd / float(_cfg[0])
	_amount = lerpf(_amount, clampf(0.55 + 0.32 * k, 0.5, 1.2), 1.0 - exp(-0.6 * delta))
	_phase += delta * float(_cfg[2]) * (0.35 + 0.65 * k)
	_curl.x = lerpf(_curl.x, clampf(-2.8 * _turning, -0.34, 0.34), 1.0 - exp(-0.8 * delta))
	_body.set_instance_shader_parameter("swim_phase", _phase)
	_body.set_instance_shader_parameter("swim_amount", _amount)
	_body.set_instance_shader_parameter("curl", _curl)
	if _flesh.process_mode != Node.PROCESS_MODE_DISABLED:
		for i in _pieces.size():
			var z: float = _pieces[i]["at"]
			(_flesh.get_child(i) as CollisionShape3D).transform = Transform3D(Basis(Vector3.UP, _slant(z)), _bent(Vector3(0.0, 0.0, z)) * size)
	var pl: Player = Game.instance.player if Game.instance else null
	if pl and pl.global_position.distance_to(global_position) < 55.0:
		for r in _riders:
			_ride(r, delta)


# ----------------------------------------------------------------- the remoras

## Where a remora holds on: under its throat and its belly most of them, some behind the fin of its back.
func _a_place(i: int) -> Vector2:
	if i % 4 == 3:
		return Vector2(_rng.randf_range(-2.6, 0.2), PI * 0.5 + _rng.randf_range(0.22, 0.6) * (1.0 if _rng.randf() < 0.5 else -1.0))
	return Vector2(_rng.randf_range(-3.9, 2.4), -PI * 0.5 + _rng.randf_range(-0.85, 0.85))


func _take_on(i: int) -> void:
	var r := Rider.new()
	r.size = _rng.randf_range(0.85, 1.5)
	r.at = _a_place(i)
	r.to = r.at
	r.rest = _at_rest(r.at.x, r.at.y)
	r.hold = _rng.randf_range(5.0, 60.0)
	r.phase = _rng.randf() * TAU
	r.fish = MeshInstance3D.new()
	r.fish.mesh = Fauna.mesh("remora")
	r.fish.scale = Vector3.ONE * r.size
	r.fish.visibility_range_end = 55.0
	add_child(r.fish)
	_riders.append(r)


func _ride(r: Rider, delta: float) -> void:
	var off := r.to - r.at
	var left := off.length()
	if left > 0.02:
		# along the skin, a hand's breadth off it
		r.at += off / left * minf(left, 0.32 * delta)
		r.rest = _at_rest(r.at.x, r.at.y)
	r.gap = lerpf(r.gap, 0.07 if left > 0.25 else 0.0, 1.0 - exp(-3.0 * delta))
	r.hold -= delta
	if r.hold <= 0.0:
		r.hold = _rng.randf_range(25.0, 80.0)
		r.to = _a_place(_riders.find(r))
		r.to = r.at + (r.to - r.at).limit_length(1.8)
	var skin := _moved(r.rest)
	var out := skin.basis.y
	# its head to the head of the whale, the disc on top of it against the skin
	var head := -skin.basis.z
	if left > 0.25:
		var aside := skin.basis.x * off.y * 1.0
		head = (head * maxf(-off.x, 0.35) + aside).normalized()
	var b := Basis(head.cross(-out).normalized(), -out, -head).orthonormalized()
	r.fish.transform = r.fish.transform.interpolate_with(Transform3D(b.scaled(Vector3.ONE * r.size), skin.origin + out * (0.026 * r.size + r.gap)), 1.0 - exp(-9.0 * delta)) if r.fish.has_meta("on") else Transform3D(b.scaled(Vector3.ONE * r.size), skin.origin + out * 0.026 * r.size)
	r.fish.set_meta("on", true)
	r.phase += delta * (9.0 if left > 0.25 else 3.5)
	r.fish.set_instance_shader_parameter("swim_phase", r.phase)
	r.fish.set_instance_shader_parameter("swim_amount", 1.1 if left > 0.25 else 0.4)


# ----------------------------------------------------------------- its way

## Whether a shark that wants to rub itself against it may come up now: one after another.
func free_for(s: SeaCreature) -> bool:
	return _mood == ROAM and not about().any(func(c: SeaCreature) -> bool: return c != s and c is Silky and (c as Silky).host == self and c._mood == CLEAN)


func _pace(away: float) -> float:
	return 0.0 if away < 75.0 else super(away)


func _pick_target() -> void:
	_retarget = 100.0


func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	var p := global_position
	var pace: float = _cfg[0]
	var on := -global_transform.basis.z
	if not way.is_empty():
		for i in 4:
			if Vector2(p.x, p.z).distance_to(way[_next]) < LOOK:
				_next = (_next + 1) % way.size()
		on = Vector3(way[_next].x - p.x, 0.0, way[_next].y - p.z).normalized()
	var alt: Vector2 = _cfg[3]
	var usual: Vector2 = DEPTHS[kind]
	var high := -lerpf(usual.x, usual.y, 0.5 + 0.5 * sin(0.035 * _clock + _own * 30.0))
	if _mood == BOLT:
		pace *= lerpf(1.0, 1.9, smoothstep(0.0, 5.0, _mood_t))
		high = minf(high, p.y) - 6.0
		on = on.rotated(Vector3.UP, 0.5 * signf(_lean) * smoothstep(6.0, 12.0, _mood_t))
		if _mood_t <= 0.0:
			_go(ROAM, 20.0)
	for w in _others:
		# not up to the tail of the one before it
		if w != self and (w.global_position - p).dot(on) > 0.0 and w.global_position.distance_to(p) < 34.0:
			pace *= 0.6
	if pl and not far and pl.submersion > 0.3:
		on = _mind_him(delta, pl, on)
	var g := maxf(Terrain.height_fast(p.x, p.z), maxf(Terrain.height_fast(p.x + on.x * 12.0, p.z + on.z * 12.0), Terrain.height_fast(p.x + on.x * 24.0, p.z + on.z * 24.0)))
	high = minf(maxf(high, maxf(g + alt.x, _over_rocks(delta))), -4.5)
	return (on + Vector3.UP * clampf(0.06 * (high - p.y), -0.26, 0.22)) * pace


## The depth it has to rise to for the rocks on the next fifty metres of its way, all in good time.
func _over_rocks(delta: float) -> float:
	var n := way.size()
	if n == 0:
		return -INF
	_top_t -= delta
	if _top_t <= 0.0:
		# (one point after another: they are only there when the ground about them is)
		_top_t = 0.25
		_top_i = (_top_i + 1) % 6
		var i := (_next + _top_i + n - 1) % n
		_tops[i] = -INF
		for o in WorldDecor.rocks_near(Vector3(way[i].x, 0.0, way[i].y), 22.0):
			if Vector2(o.x, o.y).distance_to(way[i]) < o.z + 6.5:
				_tops[i] = maxf(_tops[i], o.w)
	var need := -INF
	for k in range(-1, 5):
		var i := (_next + k + n) % n
		need = maxf(need, _tops[i] + 3.3 - 0.17 * maxf(Vector2(global_position.x, global_position.z).distance_to(way[i]) - 12.0, 0.0))
	return need


## He is in its way, or on top of it.
func _mind_him(delta: float, pl: Player, on: Vector3) -> Vector3:
	var him := pl.global_position
	var o := global_transform.affine_inverse() * him / size
	if o.z < 0.0 and o.z > -28.0 and absf(o.x) < 4.8 and absf(o.y) < 3.6 and _mood != BOLT:
		var side := signf(o.x) if absf(o.x) > 0.4 else (1.0 if _own < 0.5 else -1.0)
		on = on.rotated(Vector3.UP, side * 0.95 * (1.0 - absf(o.x) / 5.6) * smoothstep(-28.0, -12.0, o.z))
	var near := him.distance_to(nearest_to(him)) - float(TRUNK[kind][2]) * size
	var at_face := o.z < -4.4 and o.z > -8.0 and absf(o.x) < 1.7 and absf(o.y) < 1.5
	_crowd = clampf(_crowd + (2.5 if near < 0.42 else (1.0 if near < 0.8 or at_face else -0.4)) * delta, 0.0, 3.0)
	if _crowd > 1.3 and _mood != BOLT:
		_crowd = 0.0
		_go(BOLT, _rng.randf_range(15.0, 22.0))
		_lean = signf(o.x) if absf(o.x) > 0.2 else 1.0
	return on


## In wide arcs. Nothing stands in its way: that was seen to when it was laid out.
func _swim(desired: Vector3, delta: float, _pl: Player, _space: PhysicsDirectSpaceState3D) -> void:
	var most := 0.20 if _mood == BOLT else 0.12
	var off := wrapf(atan2(-desired.x, -desired.z) - _yaw, -PI, PI)
	_turning = lerpf(_turning, clampf(0.45 * off, -most, most), 1.0 - exp(-0.9 * delta))
	_yaw = wrapf(_yaw + _turning * delta, -PI, PI)
	_speed = move_toward(_speed, desired.length(), 0.22 * delta)
	_pitch = lerpf(_pitch, clampf(asin(clampf(desired.normalized().y, -0.4, 0.4)), -0.30, 0.24), 1.0 - exp(-0.35 * delta))
	vel = Basis.from_euler(Vector3(_pitch, _yaw, 0.0)) * Vector3.FORWARD * _speed
	if has_meta("freeze_speed"):
		return
	var p := global_position + vel * delta
	p.y = minf(p.y, Water.lowest_surface() - 2.9 * size)
	var g := maxf(Terrain.height_fast(p.x, p.z), Terrain.height_fast(p.x + vel.x * 5.0, p.z + vel.z * 5.0)) + 2.6
	if p.y < g:
		p.y = minf(g, p.y + 0.6 * delta)
	global_position = p


func _turn_to(delta: float) -> void:
	var lean := 0.95 * _lean if _mood == BOLT and _mood_t > 6.0 else clampf(-1.6 * _turning, -0.2, 0.2)
	_bank = lerpf(_bank, lean, 1.0 - exp(-0.9 * delta))
	var b := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	global_transform.basis = b.rotated(-b.z, _bank)


# ----------------------------------------------------------------- for FaunaTest

## The lines through its fins, by twos: nobody swims through them either.
func fins() -> PackedVector3Array:
	return _lines(global_position).slice(6)


func spine() -> PackedVector3Array:
	var pts := PackedVector3Array()
	for z: float in [-5.1, -2.6, 0.0, 2.4, 4.6]:
		pts.append(global_transform * (_bent(Vector3(0.0, 0.0, z)) * size))
	return pts
