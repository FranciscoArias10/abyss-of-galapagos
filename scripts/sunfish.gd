class_name Sunfish
extends SeaCreature
## The giant sunfish (Mola alexandrini), the heaviest of the bony fish, that is in Galápagos all year.
## It has no tail: it rows with the two paddles of its back and its belly, both to the same side at
## once, and is in no haste. By day it comes to be cleaned over a rock of the reef, always about the
## same place: it hangs there tilted, its snout up, and hardly stirs, while the barberfish, the
## angelfish and the hogfish pick at its skin. Then it goes down into the cold to feed, out of sight,
## and after that lies on its side at the surface to get warm. At night it keeps nearer the surface.
## A diver who comes too close spoils it: it turns away and is gone; one that has only just come
## goes the sooner.

const CLOSE := 1.75           # metres from the diver to its middle lines at which it has had enough...
const NEW := 3.4              # ...while it has not settled yet...
const SETTLED := 10.0         # ...as it has after so many seconds
const OFF := 2.3              # m/s, when it leaves
const TILT := 0.72            # how far its snout is raised at the station (radians)
const GRID := Vector2i(14, 10)
const FROM := Vector2(-0.82, -0.52)          # the part of its flank that is cleaned (z, y; m at size 1)
const TO := Vector2(0.74, 0.52)
const FIN := Vector3(-0.22, 0.03, 0.24)      # ...but for its breast fin, that never stops (z, y, how far about it)

static var at_rest: Array[Sunfish] = []      # those that hang at a station just now
static var _flank := PackedFloat32Array()    # half the width of its body at each place of the GRID (m at size 1)

var _here := false            # it hangs at its station
var _still := 0.0             # for so long
var _next := 0                # which thing of its day comes next
var _deep := Vector3.ZERO     # where it goes down
var _lying := false           # it is at the surface, on its side
var _away := Vector3.ZERO
var _press := 0.0
var _head := 0.0              # how it is turned, tilted and laid over (radians)
var _tilt := 0.0
var _list := 0.0
var _over := 1.0              # the side it lies down on
var _amount := 0.6
var _rate := 0.8


func _ready() -> void:
	super()
	_head = rotation.y
	_over = 1.0 if _rng.randf() < 0.5 else -1.0
	_mood_t = 1.0 + 3.0 * _own
	if _flank.is_empty():
		_learn(_body.mesh)


func _exit_tree() -> void:
	super()
	at_rest.erase(self)


## So little water over its middle; the more it lies over, the less.
func _draught() -> float:
	return 0.21 * size + 1.15 * cos(_list)


func _wary() -> bool:
	return _mood == ROAM


## Rocks beyond its station do not keep it from there.
func _sight() -> float:
	return 0.0 if _here else maxf(global_position.distance_to(_station) + 0.4, 1.4) if _mood == CLEAN else INF


func _mind(delta: float, pl: Player, far: bool) -> Vector3:
	var speed: float = _cfg[0]
	var on := (target - global_position).normalized() * speed
	if far or pl == null:
		if _mood != ROAM:
			_leave(ROAM, _rng.randf_range(1.0, 6.0))
		return on
	if _mood != BOLT and _spoilt(delta, pl):
		_flee(pl)
	var go := on
	match _mood:
		BOLT:
			go = _away * lerpf(speed, OFF, smoothstep(0.0, 2.0, _mood_t))
			if _mood_t <= 0.0:
				_leave(ROAM, _rng.randf_range(35.0, 70.0))
				_pick_target()
		CLEAN:
			go = _hang(delta, speed)
		DIVE:
			var to := _deep - global_position
			go = to.normalized() * speed * 1.7 * clampf(to.length() * 0.3, 0.3, 1.0)
			if _mood_t <= 0.0:
				_leave(BASK, _rng.randf_range(60.0, 100.0))
		BASK:
			go = _bask(delta, speed)
		_:
			if _mood_t <= 0.0:
				_what_next(pl)
	return _arc(go, 0.9 if _mood != CLEAN else 1.5)


func _leave(mood: int, t: float) -> void:
	_here = false
	_lying = false
	at_rest.erase(self)
	_go(mood, t)


## Its day: to the station, down, up to the sun, and to the station again.
func _what_next(pl: Player) -> void:
	if _night() > 0.4:
		_leave(ROAM, _rng.randf_range(30.0, 60.0))
		return
	_next = (_next + 1) % 2
	if _next == 1 and _find_station():
		_leave(CLEAN, _rng.randf_range(110.0, 200.0))
		_late = 0.0
		if minf(global_position.distance_to(pl.global_position), _station.distance_to(pl.global_position)) > 60.0:
			global_position = _station          # nobody is there to see it come
	elif _find_deep():
		_leave(DIVE, _rng.randf_range(70.0, 110.0))
	else:
		_leave(ROAM, _rng.randf_range(20.0, 40.0))


## Over the fish that clean, rather where there are hogfish too; and it hangs between them and those.
func _find_station() -> bool:
	if not super():
		return false
	var near := 16.0
	var them := Vector3.INF
	for f: ReefFish in get_tree().get_nodes_in_group("reef_fish"):
		if f.kind == "hogfish_male":
			var d := Vector2(f.home.x - _station.x, f.home.z - _station.z).length()
			if d < near:
				near = d
				them = f.home
	if them != Vector3.INF and near > 3.0:
		var q := _station.lerp(Vector3(them.x, _station.y, them.z), 0.45)
		var top := -INF
		for k in 9:
			var at := q + (Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 8.0) * 2.0 if k < 8 else Vector3.ZERO)
			_ray.from = Vector3(at.x, Water.lowest_surface() - 1.0, at.z)
			_ray.to = _ray.from + Vector3.DOWN * 50.0
			var h := get_world_3d().direct_space_state.intersect_ray(_ray)
			if not h.is_empty():
				top = maxf(top, (h["position"] as Vector3).y)
		q.y = maxf(q.y - 0.6, top + 2.3)
		if q.y < Water.lowest_surface() - 2.6 and top > -INF:
			_station = q
	return true


## The deepest place about.
func _find_deep() -> bool:
	var low := -16.0
	for i in 14:
		var q := home + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf()) * radius * 1.3
		var g := Terrain.height_at(q.x, q.z)
		if g < low:
			low = g
			_deep = Vector3(q.x, maxf(g + 4.0, -70.0), q.z)
	return low < -16.0


# ----------------------------------------------------------------- the diver

## Whether he has been too close to it for a moment.
func _spoilt(delta: float, pl: Player) -> bool:
	if pl.submersion < 0.3:
		return false
	var him := diver_line(pl)
	var line := _lines(global_position)
	var d := INF
	for i in range(0, line.size(), 2):
		var q := Geometry3D.get_closest_points_between_segments(him[0], him[1], line[i], line[i + 1])
		d = minf(d, q[0].distance_to(q[1]))
	var enough := CLOSE if _mood != CLEAN or _still > SETTLED else NEW
	var rushes := d < 5.0 and pl.velocity.dot((global_position - pl.global_position).normalized()) > 3.4
	_press = _press + delta if d < enough or rushes else maxf(_press - delta, 0.0)
	return _press > 0.45


## Away from him, and rather out to the deep than in to the reef.
func _flee(pl: Player) -> void:
	_press = 0.0
	var off := global_position - pl.global_position
	var out := Terrain.normal_at(global_position.x, global_position.z)
	_away = (Vector3(off.x, 0.0, off.z).normalized() + 1.2 * Vector3(out.x, 0.0, out.z) + Vector3.DOWN * 0.12).normalized()
	_leave(BOLT, _rng.randf_range(4.5, 7.0))


# ----------------------------------------------------------------- at the station, and in the sun

func settled() -> bool:
	return _mood == CLEAN and _here


func _hang(delta: float, speed: float) -> Vector3:
	if _mood_t <= 0.0 or _night() > 0.45:
		_leave(ROAM, _rng.randf_range(15.0, 35.0))
		_pick_target()
		return Vector3.ZERO
	var off := _station - global_position
	var d := off.length()
	if not _here:
		_mood_t += delta
		_late += delta
		if _late > 100.0:
			_mood_t = 0.0               # there is no getting there
		if d < 1.1:
			_here = true
			_still = 0.0
			at_rest.append(self)
		# the slower the more it has to turn to it still: else it would go round it for ever
		var ahead := maxf(Vector2(vel.x, vel.z).normalized().dot(Vector2(off.x, off.z).normalized()), 0.0)
		return off / maxf(d, 0.01) * speed * clampf(0.7 * d, 0.25, 1.5) * lerpf(lerpf(0.25, 1.0, ahead), 1.0, smoothstep(3.0, 8.0, d))
	_still += delta
	var drift := Vector3(0.30 * sin(0.13 * _clock), 0.16 * sin(0.21 * _clock + 1.0), 0.30 * cos(0.11 * _clock))
	return (off + drift) * 0.25


## Up to the surface, and down on its side there; it goes with the waves.
func _bask(delta: float, speed: float) -> Vector3:
	var p := global_position
	var up := Water.wave_height(p.x, p.z) - p.y
	if not _lying:
		_mood_t += delta
		_lying = up < 1.9 * size
	if _mood_t <= 0.0 or _night() > 0.45:
		_leave(ROAM, _rng.randf_range(12.0, 30.0))
		_pick_target()
	var on := Vector3(-sin(_head), 0.0, -cos(_head))
	return on * speed * (0.16 if _lying else 0.7) + Vector3.UP * (0.9 if not _lying else 0.5)


# ----------------------------------------------------------------- how it is turned

## Upright as it goes along; at the station its snout up; on its side in the sun.
func _turn_to(delta: float) -> void:
	if has_meta("freeze_speed"):
		return
	var flat := Vector2(vel.x, vel.z).length()
	var by := angle_difference(_head, atan2(-vel.x, -vel.z)) if flat > 0.06 and not _here else 0.10 * sin(0.09 * _clock + _own * 6.0)
	var rate := clampf(by * 1.3, -0.75, 0.75) * (1.6 if _mood == BOLT else 1.0)
	_head = wrapf(_head + rate * delta, -PI, PI)
	var tilt := clampf(atan2(vel.y, maxf(flat, 0.12)), -0.95, 0.85)
	var list := clampf(-0.35 * rate, -0.3, 0.3)
	if _here:
		tilt = TILT + 0.08 * sin(0.17 * _clock)
		list = 0.17 * sin(0.23 * _clock + _own * 4.0)
	elif _lying:
		tilt = 0.0
		list = 1.44 * _over
	var ease := 1.0 - exp(-0.9 * delta)
	_tilt = lerpf(_tilt, tilt, ease)
	_list = lerpf(_list, list, ease)
	_turn = lerpf(_turn, clampf(rate, -0.6, 0.6), ease)
	var b := Basis.from_euler(Vector3(_tilt, _head, _list))
	if _lying:
		# flat on the water, however the wave goes under it
		var p := global_position
		var y := Water.wave_height(p.x, p.z)
		var n := Vector3(y - Water.wave_height(p.x + 0.8, p.z), 0.8, y - Water.wave_height(p.x, p.z + 0.8)).normalized()
		b = Basis(Quaternion(Vector3.UP, Vector3.UP.lerp(n, 0.8 * absf(_list) / 1.44).normalized())) * b
	global_transform.basis = b


func _animate(delta: float, spd: float) -> void:
	var k := spd / float(_cfg[0])
	var amount := clampf(0.42 + 0.38 * k, 0.4, 1.0)
	var rate := 0.62 + 0.38 * minf(k, 1.6)
	if _here:
		amount = 0.09 + 0.06 * sin(0.31 * _clock)
		rate = 0.55
	elif _lying:
		amount = 0.12 + 0.16 * maxf(0.0, sin(0.37 * _clock))
		rate = 0.55
	elif _mood == BOLT:
		amount = 1.30
		rate = 1.0 + 0.28 * k
	_amount = lerpf(_amount, amount, 1.0 - exp(-1.6 * delta))
	_rate = lerpf(_rate, rate, 1.0 - exp(-2.0 * delta))
	_phase += delta * float(_cfg[2]) * _rate
	_body.set_instance_shader_parameter("swim_phase", _phase)
	_body.set_instance_shader_parameter("swim_amount", _amount)
	_body.set_instance_shader_parameter("turn", _turn)


# ----------------------------------------------------------------- its skin

## Measures how thick it is all over its flank.
static func _learn(m: Mesh) -> void:
	var all_ := m.surface_get_arrays(0)
	var uv: PackedVector2Array = all_[Mesh.ARRAY_TEX_UV2]
	var pts := PackedVector3Array()
	var i := 0
	for v: Vector3 in all_[Mesh.ARRAY_VERTEX]:
		if v.x > 0.01 and uv[i].x < 0.001 and uv[i].y > 0.999:
			pts.append(v)
		i += 1
	for r in GRID.y:
		for c in GRID.x:
			var z := lerpf(FROM.x, TO.x, c / (GRID.x - 1.0))
			var y := lerpf(FROM.y, TO.y, r / (GRID.y - 1.0))
			var sum := 0.0
			var share := 0.0
			for q in pts:
				var d := (q.z - z) * (q.z - z) + (q.y - y) * (q.y - y)
				var w := 1.0 / (d * d + 0.000002)
				sum += q.x * w
				share += w
			_flank.append(sum / maxf(share, 0.000001))


static func _thick(z: float, y: float) -> float:
	var u := clampf((z - FROM.x) / (TO.x - FROM.x), 0.0, 0.999) * (GRID.x - 1)
	var v := clampf((y - FROM.y) / (TO.y - FROM.y), 0.0, 0.999) * (GRID.y - 1)
	var i := int(v) * GRID.x + int(u)
	u -= int(u)
	v -= int(v)
	return lerpf(lerpf(_flank[i], _flank[i + 1], u), lerpf(_flank[i + GRID.x], _flank[i + GRID.x + 1], u), v)


## Each goes over the flank on its own side of it, from one bite to the next.
func spot(own: float, t: float, from := Vector3.INF) -> Transform3D:
	var side := 1.0 if own < PI else -1.0
	if from != Vector3.INF:
		side = 1.0 if (from - global_position).dot(global_transform.basis.x) > 0.0 else -1.0
	var k := floorf(t / 3.2 + own * 2.0)
	var a := k * 0.5 + own * 5.0
	var r := 0.58 + 0.38 * sin(k * 1.3 + own * 3.0)
	var z := -0.05 + 0.66 * r * cos(a)
	var y := 0.44 * r * sin(a)
	var off := Vector2(z - FIN.x, y - FIN.y)
	if off.length() < FIN.z:
		off = off.normalized() * FIN.z
		z = FIN.x + off.x
		y = FIN.y + off.y
	var n := Vector3(1.0, (_thick(z, y - 0.05) - _thick(z, y + 0.05)) / 0.10, (_thick(z - 0.05, y) - _thick(z + 0.05, y)) / 0.10).normalized()
	n.x *= side
	var b := global_transform.basis.orthonormalized()
	var out := b * n
	var across := out.cross(b.z).normalized()
	return Transform3D(Basis(across, out, across.cross(out)), global_transform * (Vector3(side * _thick(z, y), y, z) * size))


func way_out(p: Vector3) -> Vector3:
	var b := global_transform.basis.orthonormalized()
	var o := (p - global_position) * b / size
	if o.z < FROM.x or o.z > TO.x or absf(o.y) > TO.y:
		return Vector3.ZERO
	var deep := _thick(o.z, o.y) + 0.012 - absf(o.x)
	return b.x * (signf(o.x) * deep * size) if deep > 0.0 else Vector3.ZERO


func spine() -> PackedVector3Array:
	var pts := PackedVector3Array()
	for q: Vector3 in [Vector3(0, 0, -1.02), Vector3(0, 0, 0.37), Vector3(0, 1.40, 0.50), Vector3(0, 0, 0.37), Vector3(0, -1.32, 0.52), Vector3(0, 0, 0.37), Vector3(0, 0, 0.85)]:
		pts.append(global_transform * (q * size))
	return pts
