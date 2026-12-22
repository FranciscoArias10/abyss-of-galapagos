class_name MarineIguana
extends Node3D
## The marine iguanas of the islet of Camaño. Some lie on its lava in the sun. The others graze
## on the algae of its slopes, a few metres down: they hold on with their claws, tear at the
## rock with the side of the mouth, crawl on a little, and after a minute or so let go, swim up
## with their limbs along the body, breathe with the head out and dive to another place. They
## do not mind a diver, unless he comes within reach.

enum {BASK, GRAZE, UP, AIR, DOWN}
const SPEED := 0.85          # m/s, swimming
const CRAWL := 0.15
const PACE := 0.19           # metres of a whole step
const FEET := 0.0644         # metres from its origin down to the ground (tools/blender/fauna_iguana.py, GROUND)
const SEEN := 75.0
const REACH := 1.0           # metres from the diver's eyes at which it leaves
const DEEP := Vector2(-6.2, -1.7)        # where they graze
const HIGH := Vector2(0.9, 3.4)          # where they lie in the sun

static var _taken: Array[Vector3] = []          # the places of all of them

var state := GRAZE
var vel := Vector3.ZERO
var size := 1.0
var _rng := RandomNumberGenerator.new()
var _body: MeshInstance3D
var _place := -1             # its row in _taken
var _at := Vector3.ZERO      # where it stands or is going to
var _up := Vector3.UP
var _yaw := 0.0
var _t := 0.0                # seconds left of what it is doing
var _clock := 0.0
var _goal := Vector3.ZERO    # where it comes up
var _bite := 0.0             # seconds left of this bite, of _long
var _long := 1.0
var _side := 1.0             # the side of the mouth it bites with
var _way := 0.0              # metres it still has to crawl
var _veer := 0.0             # and how much it turns on the way (radians per metre)
var _look := 0.0             # seconds it goes on looking at the diver...
var _calm := 0.0             # ...and until it may look again
var _fold := 0.0
var _phase := 0.0
var _amount := 0.0
var _stride := 0.0
var _nod := Vector2.ZERO
var _turn := 0.0


## All of them: grazing ones and others in the sun.
static func colony(root: Node3D, seed_v: int, grazing: int, basking: int) -> void:
	_taken.clear()
	Camano.stones()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for i in grazing + basking:
		var g := MarineIguana.new()
		g.state = GRAZE if i < grazing else BASK
		g._rng.seed = rng.randi()
		g.size = rng.randf_range(0.80, 1.12)
		g._place = _taken.size()
		_taken.append(Vector3.INF)
		if g._settle():
			root.add_child(g)
		else:
			g.free()


func _ready() -> void:
	add_to_group("iguanas")
	_body = MeshInstance3D.new()
	_body.mesh = Fauna.mesh("iguana")
	_body.visibility_range_end = SEEN
	_body.scale = Vector3.ONE * size
	_body.set_instance_shader_parameter("dye", Vector3(1.0, 1.0, 1.0) * _rng.randf_range(0.82, 1.2) * Vector3(_rng.randf_range(0.95, 1.12), 1.0, _rng.randf_range(0.88, 1.0)))
	add_child(_body)
	_clock = _rng.randf() * 60.0
	_phase = _rng.randf() * TAU
	_t = _rng.randf_range(12.0, 70.0)
	_calm = _rng.randf_range(1.0, 6.0)
	_stand()


# ----------------------------------------------------------------- the ground

## The ground under a body of its size at (x, z): its height, its normal, and how far from
## flat it is.
func _ground(x: float, z: float) -> Array:
	var r := 0.34 * size
	var h := Seabed.ground_y(x, z)
	var e := Seabed.ground_y(x + r, z)
	var w := Seabed.ground_y(x - r, z)
	var n := Seabed.ground_y(x, z - r)
	var s := Seabed.ground_y(x, z + r)
	return [maxf(h, (e + w + n + s) * 0.25), Vector3(w - e, 2.0 * r, n - s).normalized(), maxf(absf(e + w - 2.0 * h), absf(n + s - 2.0 * h))]


## Finds itself a free place on the islet: on one of its pastures (Camano.PASTURES) to graze or
## above the water to lie in the sun; near `by` if that is given. False if there is none.
func _settle(by := Vector3.INF) -> bool:
	var band := HIGH if state == BASK else DEEP
	for i in 260:
		var p := Vector2(Camano.ISLET.x + _rng.randf_range(-24.0, 16.0), Camano.ISLET.y + _rng.randf_range(-14.0, 18.0))
		if state != BASK:
			var c: Vector3 = Camano.PASTURES[_rng.randi() % Camano.PASTURES.size()]
			p = Vector2(c.x, c.y) + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * (c.z - 0.6)
			if by != Vector3.INF and Vector2(by.x, by.z).distance_to(p) > 12.0:
				continue
		elif Camano.lava(p.x, p.y) < 0.6 or Camano.on_stone(p.x, p.y, 0.35, true):
			continue
		var g := _ground(p.x, p.y)
		var n: Vector3 = g[1]
		var y: float = g[0]
		if y < band.x or y > band.y or g[2] > 0.10 or n.y < (0.80 if state == BASK else 0.5) or n.y > 0.985 and state != BASK:
			continue
		if WorldDecor.is_blocked(p.x, p.y, 0.7, y + 0.3) or _near_another(Vector3(p.x, y, p.y), 1.1):
			continue
		_at = Vector3(p.x, y, p.y)
		_up = n
		# head up the slope, more or less; those in the sun as they please
		_yaw = atan2(n.x, n.z) + _rng.randf_range(-1.3, 1.3) if state != BASK else _rng.randf() * TAU
		_taken[_place] = _at
		return true
	return false


func _near_another(p: Vector3, r: float) -> bool:
	for i in _taken.size():
		if i != _place and _taken[i].distance_squared_to(p) < r * r:
			return true
	return false


func _on_ground() -> Basis:
	var fwd := Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	return Basis.looking_at((fwd - _up * fwd.dot(_up)).normalized(), _up)


func _stand() -> void:
	position = _at + _up * FEET * size
	basis = _on_ground()


# ----------------------------------------------------------------- what it does

func _process(delta: float) -> void:
	var g := Game.instance
	if g == null or g.player == null:
		return
	var eye := g.player.camera.global_position
	var to := eye - global_position
	var far := to.length()
	if far > SEEN + 5.0:
		return
	delta = minf(delta, 0.1)
	_clock += delta
	_t -= delta
	var nod := Vector2.ZERO
	var quick := 4.0
	match state:
		BASK:
			nod = _in_the_sun(delta)
		GRAZE:
			nod = _graze(delta, to, far)
			quick = 11.0
		_:
			nod = _swim(delta, eye, to, far)
	_nod = _nod.lerp(nod, 1.0 - exp(-quick * delta))
	_body.set_instance_shader_parameter("nod", _nod)
	if state == BASK:
		return
	_body.set_instance_shader_parameter("swim_phase", _phase)
	_body.set_instance_shader_parameter("swim_amount", _amount)
	_body.set_instance_shader_parameter("stride", _stride / maxf(_amount, 0.05))
	_body.set_instance_shader_parameter("fold", smoothstep(0.0, 1.0, _fold))
	_body.set_instance_shader_parameter("turn", _turn)


## It hardly moves: a slow look round, now and then the sneeze that rids it of the salt.
func _in_the_sun(delta: float) -> Vector2:
	if _amount == 0.0:
		_amount = _rng.randf_range(0.5, 1.1)           # its tail lies in a curve
		_body.set_instance_shader_parameter("swim_phase", _phase)
		_body.set_instance_shader_parameter("swim_amount", _amount)
		_body.set_instance_shader_parameter("stride", 0.0)
		_body.set_instance_shader_parameter("dry", 1.0)
		_way = 0.25
	if _t <= 0.0:
		_t = _rng.randf_range(4.0, 14.0)
		_veer = _rng.randf_range(-0.55, 0.55)
		_way = _rng.randf_range(0.05, 0.38)
		_bite = 0.45 if _rng.randf() < 0.25 else 0.0
	_bite = maxf(_bite - delta, 0.0)
	return Vector2(_way - 0.5 * sin(_bite / 0.45 * PI), _veer)


## The bites, the steps between them and the looks at whoever comes near.
func _graze(delta: float, to: Vector3, far: float) -> Vector2:
	var swell := sin(_clock * 1.15 - _at.x * 0.21 - _at.z * 0.13)
	_fold = move_toward(_fold, 0.0, 1.8 * delta)
	_turn = lerpf(_turn, 0.75 * swell, 1.0 - exp(-2.0 * delta))
	if far < REACH or _t <= 0.0:
		_let_go(to)
		return Vector2.ZERO
	var nod := Vector2(-0.12, 0.0)
	if _way > 0.0:
		var step := minf(CRAWL * delta, _way)
		_way -= step
		_yaw += _veer * step
		var go := Basis(Vector3.UP, _yaw) * Vector3.FORWARD
		var p := _at + go * step
		var g := _ground(p.x, p.z)
		if not Camano.cropped(p.x, p.z, -0.5) or g[0] < DEEP.x or g[0] > DEEP.y or (g[1] as Vector3).y < 0.42 or WorldDecor.is_blocked(p.x, p.z, 0.45, p.y + 0.3) or _near_another(p, 0.9):
			_way = 0.0
			_yaw += _rng.randf_range(-0.05, 0.05)
		else:
			_at = Vector3(p.x, g[0], p.z)
			_up = _up.lerp(g[1], 1.0 - exp(-4.0 * delta)).normalized()
			_taken[_place] = _at
		_phase += TAU * step / PACE
		_stride = move_toward(_stride, 1.0, 5.0 * delta)
	else:
		_stride = move_toward(_stride, 0.0, 5.0 * delta)
		_phase += 0.5 * delta
		_bite -= delta
		if _bite <= 0.0:
			_long = _rng.randf_range(1.5, 2.7)
			_bite = _long
			_side = 1.0 if _rng.randf() < 0.5 else -1.0
			if _rng.randf() < 0.30:
				_way = _rng.randf_range(0.10, 0.45)
				_veer = _rng.randf_range(-3.0, 3.0)
		var k := 1.0 - _bite / _long
		if k < 0.24:                       # down to the rock, cheek first
			nod = Vector2(-0.50, 0.26 * _side)
		elif k < 0.44:                     # it tears
			nod = Vector2(-0.44 + 0.06 * sin(_clock * 31.0), 0.26 * _side * cos((k - 0.24) / 0.20 * PI))
		else:                              # and chews
			nod = Vector2(-0.20 + 0.035 * sin(_clock * 10.0), 0.05 * _side)
			_calm -= delta
			if _calm <= 0.0 and far < 4.5:
				_look = _rng.randf_range(1.4, 3.0)
				_calm = _look + _rng.randf_range(3.0, 8.0)
			if _look > 0.0:
				_look -= delta
				_bite += delta                # it stops chewing
				var o := basis.inverse() * to
				nod = Vector2(clampf(atan2(o.y, Vector2(o.x, o.z).length()), -0.2, 0.42), clampf(atan2(-o.x, -o.z), -0.62, 0.62))
	_amount = lerpf(_amount, 0.42, 1.0 - exp(-3.0 * delta))
	_stand()
	# the swell pulls at it
	basis = basis * Basis(Vector3.BACK, 0.035 * swell) * Basis(Vector3.UP, 0.022 * swell)
	vel = Vector3.ZERO
	return nod


## Off the rock, and up to the air by a way that leads away from the islet and the diver.
func _let_go(to: Vector3) -> void:
	state = UP
	var out := Vector3(_at.x - Camano.ISLET.x, 0.0, _at.z - Camano.ISLET.y).normalized()
	if to.length() < 4.0:
		out = (out - Vector3(to.x, 0.0, to.z).normalized() * 1.2).normalized()
	_goal = _at + out.rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5)) * (-_at.y * 0.9 + 2.0)
	vel = _up * 0.45 - basis.z * 0.25
	_taken[_place] = Vector3.INF
	_t = 30.0


func _swim(delta: float, eye: Vector3, to: Vector3, far: float) -> Vector2:
	var p := position
	var nod := Vector2.ZERO
	var want := Vector3.ZERO
	var top := Water.wave_height(p.x, p.z) - 0.045 * size
	var landing := 0.0
	match state:
		UP:
			want = (Vector3(_goal.x, top + 0.25, _goal.z) - p).normalized() * SPEED
			if p.y > top - 0.08:
				state = AIR
				_t = _rng.randf_range(7.0, 15.0)
		AIR:
			# along the surface, back to the islet, with the head out
			var back := Vector3(_at.x - p.x, 0.0, _at.z - p.z)
			want = back.normalized() * SPEED * (0.42 if back.length() > 2.0 else 0.15) + Vector3.UP * (top - p.y) * 3.0
			nod = Vector2(0.24, 0.12 * sin(_clock * 0.6))
			if _t <= 0.0:
				if _settle(_at):
					state = DOWN
					_t = 40.0
				else:
					_t = 3.0
		DOWN:
			var feet := _at + _up * FEET * size
			var d := p.distance_to(feet)
			# down onto the place from over it
			var over := feet + _up * clampf(d * 0.45, 0.0, 0.9)
			want = (over - p).normalized() * SPEED * clampf(d * 0.9, 0.22, 1.0)
			landing = 1.0 - smoothstep(0.25, 0.95, d)
			if _t <= 0.0:                      # it cannot get there
				_let_go(to)
			elif d < 0.05:
				state = GRAZE
				_t = _rng.randf_range(35.0, 85.0)
				_bite = 0.0
				_way = 0.0
				return nod
	if far < 1.9 and landing < 0.5:
		want -= to / maxf(far, 0.1) * SPEED * 1.5 * (1.0 - far / 1.9)
	vel = vel.lerp(want, 1.0 - exp(-(2.2 + 5.0 * landing) * delta))
	p += vel * delta
	if landing < 0.4:
		p = WorldDecor.push_out_of_rocks(p, 0.38)
		var floor_y := Seabed.ground_y(p.x, p.z) + lerpf(0.20, FEET * size, landing)
		if p.y < floor_y:
			p.y = floor_y
			vel.y = maxf(vel.y, 0.05)
	if p.y > top:
		p.y = top
		vel.y = minf(vel.y, 0.0)
	position = p
	var speed := vel.length()
	_fold = move_toward(_fold, 1.0 - smoothstep(0.15, 0.75, landing), 2.0 * delta)
	_stride = 0.0
	_phase += delta * (3.0 + 6.0 * speed / SPEED)
	_amount = lerpf(_amount, 0.45 + 0.75 * clampf(speed / SPEED, 0.0, 1.0), 1.0 - exp(-3.0 * delta))
	_turn = lerpf(_turn, 0.0, 1.0 - exp(-2.0 * delta))
	if speed > 0.03:
		var fwd := vel / speed
		if state == AIR:
			fwd.y = 0.10
		fwd.y = clampf(fwd.y, -0.8, 0.85)
		var b := Basis.looking_at(fwd.normalized(), Vector3.UP)
		if landing > 0.0:
			b = b.slerp(_on_ground(), landing)
		basis = basis.orthonormalized().slerp(b, 1.0 - exp(-(2.6 + 3.0 * landing) * delta))
	return nod
