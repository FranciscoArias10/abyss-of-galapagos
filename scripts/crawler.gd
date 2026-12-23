class_name Crawler
extends RefCounted
## The legs of a lobster or a crab (shell.gdshader bends them). Each foot stays where it was set
## down until the body has gone on without it; then it is lifted and set down ahead, on whatever
## is there, while the ones beside it hold on.

var feet := PackedVector3Array()     # where each of them is now, in the world
var stride := 0.045                  # metres the body may leave a foot behind
var lift := 0.018                    # how high it is raised for a step

var _skin: ShaderMaterial
var _rest: PackedVector3Array        # in the space of the model: where they stand by themselves...
var _hip: PackedVector3Array         # ...and where the legs begin
var _from := PackedVector3Array()
var _to := PackedVector3Array()
var _t := PackedFloat32Array()       # how much of its step each has made; 1: it stands
var _size := 1.0
var _ray: PhysicsRayQueryParameters3D


func setup(id: String, skin: ShaderMaterial, size: float, ray: PhysicsRayQueryParameters3D) -> void:
	_skin = skin
	_size = size
	_ray = ray
	_rest = Fauna.rig(id)["foot"]
	_hip = Fauna.rig(id)["hip"]
	feet = _rest.duplicate()
	_from = _rest.duplicate()
	_to = _rest.duplicate()
	_t.resize(_rest.size())
	_t.fill(1.0)


## All of them on the ground at once.
func plant(xf: Transform3D, space: PhysicsDirectSpaceState3D) -> void:
	for i in _rest.size():
		feet[i] = _ground(i, xf, Vector3.ZERO, space)
		_t[i] = 1.0
	_show(xf)


## The body is at xf now and goes on at vel (m/s).
func walk(delta: float, xf: Transform3D, vel: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	var up := xf.basis.y.normalized()
	var go := vel - up * vel.dot(up)
	var speed := go.length()
	var quick := delta / clampf(stride * 0.55 / maxf(speed, 0.001), 0.06, 0.30)
	var ahead := go / speed * stride * 0.62 if speed > 0.012 else Vector3.ZERO
	for i in _rest.size():
		if _t[i] < 1.0:
			_t[i] = minf(_t[i] + quick, 1.0)
			var e := smoothstep(0.0, 1.0, _t[i])
			feet[i] = _from[i].lerp(_to[i], e) + up * lift * _size * sin(PI * e)
			continue
		var lag := feet[i] - xf * _rest[i]
		var far := (lag - up * lag.dot(up)).length() / stride
		if far > 2.2 or (far > 1.0 and _others_hold(i)) or absf(lag.dot(up)) > 0.05 * _size and _others_hold(i):
			_t[i] = 0.0
			_from[i] = feet[i]
			_to[i] = _ground(i, xf, ahead, space)
	_show(xf)


## Nothing to stand on: they are held where they would stand times `spread`, plus `shift`.
func trail(delta: float, xf: Transform3D, spread: Vector3, shift: Vector3) -> void:
	for i in _rest.size():
		feet[i] = feet[i].lerp(xf * (_rest[i] * spread + shift), 1.0 - exp(-14.0 * delta))
		_t[i] = 1.0
	_show(xf)


## One foot does something else: it is at p (in the space of the model) until it steps again.
func use(i: int, xf: Transform3D, p: Vector3, share: float) -> void:
	feet[i] = feet[i].lerp(xf * p, share)
	_t[i] = 1.0


## The way up from the ground they stand on.
func slope() -> Vector3:
	var side := Vector3.ZERO
	for i in feet.size():
		side += feet[i] if i % 2 == 0 else -feet[i]
	var n := feet.size()
	var up := side.cross(feet[0] + feet[1] + feet[2] + feet[3] - feet[n - 1] - feet[n - 2] - feet[n - 3] - feet[n - 4]).normalized()
	return up if up.y > 0.25 else Vector3.UP


func _others_hold(i: int) -> bool:
	for k: int in [i - 2, i + 2, i ^ 1]:
		if k >= 0 and k < _t.size() and _t[k] < 1.0:
			return false
	return true


## Where foot i comes down: on the ground, or against what rises beside it.
func _ground(i: int, xf: Transform3D, ahead: Vector3, space: PhysicsDirectSpaceState3D) -> Vector3:
	var up := xf.basis.y.normalized() * _size
	var goal := xf * _rest[i] + ahead
	_ray.from = xf * (_hip[i] + Vector3(0.0, 0.014, 0.0))
	_ray.to = goal + up * 0.055
	var h := space.intersect_ray(_ray)
	if h.is_empty():
		_ray.from = _ray.to
		_ray.to = goal - up * 0.15
		h = space.intersect_ray(_ray)
	return h["position"] if not h.is_empty() else goal - up * 0.02


func _show(xf: Transform3D) -> void:
	_skin.set_shader_parameter("foot_at", xf.affine_inverse() * feet)
