class_name OctopusBody
extends RefCounted
## What an octopus is: nine lines of points without a bone in them. Eight arms of JOINTS points,
## closer together toward the tip, and the trunk, from the mouth through the head to the end of
## the mantle (shaders/octopus.gdshader lays its skin along them).
##
## An arm is a chain: each piece turns, at the pace of the arm, to where it is wanted, the ones by
## the body first and the tip last, and it stretches a little before it is drawn along. So an arm
## that is let be stays where it lies while the animal goes on, and follows it when there is no
## more of it. No piece goes through anything: a ray runs along each of them, and another finds
## what it can lie on. Scripts/octopus.gd tells it what to do with its arms.

const ARMS := 8
const JOINTS := 16
const TRUNK := ARMS * JOINTS # where the points of the trunk begin
const BODY := 8
const LONG := 0.32           # an arm (m), when its size is 1
const PIECE := 0.160 / 7.0   # between the points of the trunk
const CROWN := 0.012         # how far from the mouth an arm begins
const ARM_R := [Vector2(0.0, 0.0104), Vector2(0.07, 0.0114), Vector2(0.22, 0.0098), Vector2(0.45, 0.0068), Vector2(0.70, 0.0040), Vector2(0.88, 0.0021), Vector2(1.0, 0.0006)]
const BODY_R: Array[float] = [0.022, 0.0206, 0.0205, 0.0290, 0.0340, 0.0335, 0.0260, 0.006]
const SHORT := 0.62          # how short and how long a piece gets, next to what it is at ease
const STRETCHED := 1.12
const BEND := Vector2(0.408, 0.913)          # cosine and sine of the most it turns from one piece to the next

var at := PackedVector3Array()               # all its points, in the world
var ups := PackedVector3Array()              # which way the back of it looks at each
var root := Transform3D.IDENTITY             # its mouth: y goes up through the head, -z is its front
var floor_up := Vector3.UP                   # what it stands on looks this way
var mantle := Vector3.BACK                   # which way the mantle hangs
var limp := 5.0                              # how quickly it follows
var way := PackedFloat32Array()              # of each arm: where it leaves for, from the front to the right (radians)
var bend := PackedFloat32Array()             # how much it turns on the way
var coil := PackedFloat32Array()             # turns of its tip, to the right or to the left: 1.4 at most
var reach := PackedFloat32Array()            # the joint the coil begins at (0..1)
var dip := PackedFloat32Array()              # how steeply it goes down, until it touches something; below 0: up
var pace := PackedFloat32Array()             # how quickly it does as it is told; 0: it stays as it lies
var tips := PackedFloat32Array()             # and the last third of it, which is never quite still
var trail := Vector3.ZERO                    # through open water: where the arms stream to
var ground := 0.0                            # the floor, when there is no world round it
var door := Vector3.ZERO                     # where its hole begins, and the way out of it: it is dark in there
var door_out := Vector3.ZERO
var touching := PackedVector3Array()         # what each point lies on looks this way; ZERO: nothing

var _size := 1.0
var _gaps := PackedFloat32Array()            # to the next point (m), when its size is 1
var _mid := PackedFloat32Array()             # how far along the arm the middle of each piece is
var _thick := PackedFloat32Array()
var _clock := 0.0
var _turn := 0
var _ray: PhysicsRayQueryParameters3D
var _bright := PackedVector3Array()          # ups, as long as there is daylight


func _init(size := 1.0, ray: PhysicsRayQueryParameters3D = null) -> void:
	_size = size
	_ray = ray
	at.resize(TRUNK + BODY)
	ups.resize(TRUNK + BODY)
	_bright.resize(TRUNK + BODY)
	touching.resize(TRUNK + BODY)
	for a: PackedFloat32Array in [way, bend, coil, reach, dip, pace, tips]:
		a.resize(ARMS)
	var was := 0.0
	for j in JOINTS:
		var s := 1.0 - pow(1.0 - j / float(JOINTS - 1), 1.7)
		if j > 0:
			_gaps.append((s - was) * LONG)
			_mid.append((s + was) * 0.5)
		was = s
		var k := 1
		while k < ARM_R.size() - 1 and ARM_R[k].x < s:
			k += 1
		_thick.append(remap(s, ARM_R[k - 1].x, ARM_R[k].x, ARM_R[k - 1].y, ARM_R[k].y))


## The place of arm i round its head, from the front to the right.
static func seat(i: int) -> float:
	return (i + 0.5) * TAU / ARMS


func size() -> float:
	return _size


## Everything at once where it is wanted.
func lay(space: PhysicsDirectSpaceState3D = null) -> void:
	for i in ARMS:
		var out := -root.basis.z * cos(seat(i)) + root.basis.x * sin(seat(i))
		var p := root.origin + out * CROWN * _size
		for j in JOINTS:
			at[i * JOINTS + j] = p + out * (0.01 * j) * _size
			ups[i * JOINTS + j] = root.basis.y
			touching[i * JOINTS + j] = Vector3.ZERO
	for j in BODY:
		at[TRUNK + j] = root.origin + (root.basis.y * minf(j, 1.5) + mantle * maxf(j - 1.5, 0.0)) * PIECE * _size
		ups[TRUNK + j] = -root.basis.z
		touching[TRUNK + j] = Vector3.ZERO
	var paces := [pace.duplicate(), tips.duplicate()]
	pace.fill(40.0)
	tips.fill(40.0)
	var was := limp
	limp = 40.0
	for i in 14:
		live(0.1, space, true)
	pace = paces[0]
	tips = paces[1]
	limp = was


## One frame. `whole`: all the arms look where they are going, not just half of them.
func live(delta: float, space: PhysicsDirectSpaceState3D, whole := false) -> void:
	_clock += delta
	_turn += 1
	var front := -root.basis.z
	front = (front - floor_up * front.dot(floor_up)).normalized()
	var right := front.cross(floor_up)
	for i in ARMS:
		_arm(i, delta if whole else delta * 2.0, front, right, space, whole or (_turn + i) % 2 == 0)
	_trunk(delta, space)


func _arm(i: int, delta: float, front: Vector3, right: Vector3, space: PhysicsDirectSpaceState3D, looks: bool) -> void:
	var first := i * JOINTS
	var out := -root.basis.z * cos(seat(i)) + root.basis.x * sin(seat(i))
	var p := root.origin + out * CROWN * _size
	at[first] = p
	var n := floor_up
	var lies := false
	var before := out
	var up := root.basis.y
	ups[first] = up
	var own := i * 2.399
	for j in JOINTS - 1:
		var k := first + j + 1
		var gap := _gaps[j] * _size
		var d := at[k] - p
		var l := d.length()
		d = d / l if l > 0.0001 else before
		var s := _mid[j]
		var quick := lerpf(pace[i], tips[i], smoothstep(0.55, 0.80, s))
		if looks and quick > 0.0:
			var w: Vector3
			if trail != Vector3.ZERO:
				# streaming behind it, a little apart, never quite still
				w = trail + out * (0.34 - 0.30 * s) + (root.basis.x * sin(_clock * 5.0 + own - s * 6.0) + floor_up * cos(_clock * 4.3 + own * 2.0 - s * 5.0)) * 0.20 * s
			else:
				# (as its pieces get shorter toward the tip, equal turns draw a spiral)
				var a := way[i] + bend[i] * s + coil[i] * TAU * maxf((j + 0.5) / (JOINTS - 1.0) - reach[i], 0.0) / (1.0 - reach[i]) + 0.16 * s * sin(_clock * 0.7 + own + s * 4.0)
				w = front * cos(a) + right * sin(a)
				if lies:
					# along what it lies on, whichever way that looks
					w -= n * w.dot(n)
					if w.length_squared() < 0.09:
						w += floor_up * 0.4
					w = w.normalized() - n * 0.22
				else:
					w -= floor_up * dip[i]
			d = (d + (w.normalized() - d) * (1.0 - exp(-quick * (1.0 - 0.6 * s) * delta))).normalized()
			l = lerpf(l, gap, 1.0 - exp(-quick * 0.7 * delta))
		var straight := d.dot(before)
		if straight < BEND.x:
			# it bends so far from one piece to the next and no further
			var aside := d - before * straight
			d = before * BEND.x + (aside.normalized() if aside.length_squared() > 0.0001 else up) * BEND.y
		l = clampf(l, gap * SHORT, gap * STRETCHED)
		var r := _thick[j + 1] * _size * 0.72
		var q := p + d * l
		if space == null:
			lies = q.y < ground + r
			if lies:
				q.y = ground + r
			touching[k] = Vector3.UP if lies else Vector3.ZERO
		elif looks:
			_ray.from = p
			_ray.to = q + d * r
			var h := space.intersect_ray(_ray)
			var blocked := not h.is_empty()
			if not blocked and trail == Vector3.ZERO:
				# what is under it, within a finger's breadth
				_ray.from = q + n * r
				_ray.to = q - n * (r + 0.022 * _size)
				h = space.intersect_ray(_ray)
			lies = not h.is_empty()
			if lies:
				var on: Vector3 = (h["position"] as Vector3) + (h["normal"] as Vector3) * r
				if not blocked:
					on = q.lerp(on, 0.65)
					if (on - q).dot(n) < -0.3 * r:
						# down over an edge: round it, not through it
						_ray.from = p
						_ray.to = on
						var edge := space.intersect_ray(_ray)
						if not edge.is_empty():
							h = edge
							on = (h["position"] as Vector3) + (h["normal"] as Vector3) * r
				n = h["normal"]
				q = on
			else:
				n = (n + floor_up * 0.3).normalized()
			touching[k] = n if lies else Vector3.ZERO
		else:
			lies = touching[k] != Vector3.ZERO
			n = touching[k] if lies else n
		at[k] = q
		d = (q - p).normalized()
		# its back: away from what it lies on, and in a coil toward the middle of it
		var bow := d - before
		var c := bow.length()
		var want := (n if lies else up - d * up.dot(d))
		if c > 0.3 and j > 1:
			want = want.lerp(bow / c, smoothstep(0.30, 0.95, c))
		up = ups[k - 1]
		up = (up + (want.normalized() - up) * (1.0 - exp(-12.0 * delta)) if looks else up)
		if up.length_squared() < 0.01:
			up = want
		ups[k - 1] = up.normalized()
		up = ups[k - 1]
		before = d
		p = q
	ups[first + JOINTS - 1] = up


func _trunk(delta: float, space: PhysicsDirectSpaceState3D) -> void:
	var axis := root.basis.y
	var up := -root.basis.z
	for j in 2:
		at[TRUNK + j] = root.origin + axis * PIECE * j * _size
		ups[TRUNK + j] = up
	var p := at[TRUNK + 1]
	var before := axis
	for j in range(2, BODY):
		var k := TRUNK + j
		var w := axis.lerp(mantle, minf((j - 1) * 0.38, 1.0)).normalized()
		var d := (at[k] - p).normalized()
		d = (d + (w - d) * (1.0 - exp(-limp * delta))).normalized()
		if d.dot(before) < 0.55:
			d = (d + before * (0.6 - d.dot(before))).normalized()
		var r := BODY_R[j] * _size * 0.92
		var q := p + d * PIECE * _size
		if space == null:
			q.y = maxf(q.y, ground + r)
		else:
			_ray.from = p
			_ray.to = q + d * r
			var h := space.intersect_ray(_ray)
			if h.is_empty():
				_ray.from = q
				_ray.to = q - floor_up * r
				h = space.intersect_ray(_ray)
			if not h.is_empty():
				q = (h["position"] as Vector3) + (h["normal"] as Vector3) * r
		at[k] = q
		d = (q - p).normalized()
		up = (up - d * up.dot(d)).normalized()
		ups[k] = up
		before = d
		p = q


## Tells its skin where it lies. origin: where the node is.
func wear(m: ShaderMaterial, origin: Vector3) -> void:
	m.set_shader_parameter("line_at", Transform3D(Basis.IDENTITY, -origin) * at)
	if door_out == Vector3.ZERO:
		m.set_shader_parameter("line_up", ups)
	else:
		for k in at.size():
			_bright[k] = ups[k] * clampf(1.0 - (door - at[k]).dot(door_out) / 0.20, 0.10, 1.0)
		m.set_shader_parameter("line_up", _bright)
	# its pupils lie level however it holds its head
	var on := (at[TRUNK + 2] - at[TRUNK + 1]).normalized()
	var face := ups[TRUNK + 1] + ups[TRUNK + 2]
	face = (face - on * face.dot(on)).normalized()
	var side := on.cross(face)
	var level := Vector3.UP.cross(side)
	if level.dot(face) < 0.0:
		level = -level
	m.set_shader_parameter("eye_roll", atan2(side.dot(face.cross(level)), level.dot(face)))


## An octopus at rest on a flat floor at y = 0, for pictures of it.
static func still(m: ShaderMaterial, seed_v := 4, stretched := 0.0) -> AABB:
	var b := OctopusBody.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	b.root = Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(0.0, 0.020, -0.02))
	b.mantle = Vector3(0.0, -0.05, 1.0)
	for i in ARMS:
		var side := 1.0 if i < 4 else -1.0
		b.way[i] = seat(i) * 0.94 if i < 4 else TAU - (TAU - seat(i)) * 0.94
		b.bend[i] = side * rng.randf_range(-0.9, 0.5) * (1.0 - stretched)
		b.coil[i] = side * rng.randf_range(0.8, 1.35) * (1.0 if rng.randf() < 0.7 else -1.0) * (1.0 - stretched)
		b.reach[i] = rng.randf_range(0.36, 0.50)
		b.dip[i] = 0.5
	b.lay()
	b.wear(m, Vector3.ZERO)
	var box := AABB(b.at[0], Vector3.ZERO)
	for p in b.at:
		box = box.expand(p)
	return box.grow(0.02)
