class_name GardenLife
extends Node3D
## The small animals of the garden of Camaño (scripts/camano.gd): Pacific seahorses that hold
## on to the twigs of its sunken trees and rock with the swell, and red-lipped batfish that
## sit on the bare silt, shuffle a hand's breadth on their fins now and then and, when a diver
## comes too close, scoot off across it in a puff of silt.

# brown and orange as in the photo, golden, grey, wine red
const DYES := [Vector3(1.0, 1.0, 1.0), Vector3(1.45, 1.25, 0.62), Vector3(0.70, 0.80, 0.86), Vector3(1.0, 0.58, 0.55)]
const SEEN := 16.0           # metres from which they are there at all
const SHY := 1.15            # metres from the diver's eyes at which a batfish moves off
const BELLY := 0.022         # how far under its origin a batfish of size 1 touches the ground
enum {SIT, WALK, DASH}

var garden: Camano
var horses: Array[Dictionary] = []
var bats: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _puff: GPUParticles3D
var _clock := 0.0


## horses: rows [tree, hold, size, colour, side]; holds: of each tree, its twigs [where, which
## way they run]; bare: rows [x, z, radius] of the silt.
func setup(of: Camano, rows: Array, holds: Array, bare: Array) -> void:
	garden = of
	name = "Life"
	_rng.seed = 1986
	for h: Array in rows:
		_seat(holds[int(h[0])][int(h[1])], float(h[2]), DYES[int(h[3])], float(h[4]))
	for s: Array in bare:
		_lay(Vector2(s[0], s[1]), float(s[2]))
	_puff = AssetFactory.make_particles(26, 2.6, 0.16, Color(0.26, 0.22, 0.11, 0.42), Vector3(0.07, 0.01, 0.07),
			Vector2(0.04, 0.24), Vector3(0.0, -0.015, 0.0), Vector3.UP, 78.0)
	_puff.one_shot = true
	_puff.emitting = false
	_puff.explosiveness = 0.85
	(_puff.process_material as ParticleProcessMaterial).damping_min = 0.10
	(_puff.process_material as ParticleProcessMaterial).damping_max = 0.22
	add_child(_puff)


func _animal(id: String, size: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Fauna.mesh(id)
	mi.visibility_range_end = SEEN
	mi.scale = Vector3.ONE * size
	add_child(mi)
	return mi


func live(delta: float, eye: Vector3) -> void:
	_clock += delta
	for h in horses:
		_rock(h, delta, eye)
	for b in bats:
		_creep(b, delta, eye)


# ----------------------------------------------------------------- the seahorses

## It holds on to its twig, which goes through the ring of its tail (the model's x axis), and
## keeps upright whichever way the twig slopes.
func _seat(twig: Array, size: float, dye: Vector3, side: float) -> void:
	var along: Vector3 = twig[1] * side
	var x := along.lerp(Vector3(along.x, 0.0, along.z).normalized(), 0.6).normalized()
	var y := (Vector3.UP - x * x.y).normalized()
	var mi := _animal("seahorse", size)
	mi.set_instance_shader_parameter("dye", dye)
	mi.position = twig[0]
	var rest := Basis(x, y, x.cross(y))
	mi.basis = rest.scaled(Vector3.ONE * size)
	horses.append({"node": mi, "rest": rest, "size": size, "shy": 0.0})


## They rock with the same swell as the algae, and lean away behind their twig from a diver
## who comes close.
func _rock(h: Dictionary, delta: float, eye: Vector3) -> void:
	var mi: MeshInstance3D = h["node"]
	var at := mi.position
	var off := eye - at
	var far := off.length()
	if far > SEEN:
		return
	var rest: Basis = h["rest"]
	var shy := 1.0 - smoothstep(0.7, 1.7, far)
	h["shy"] = lerpf(h["shy"], -signf(off.dot(rest.z)) * shy, 1.0 - exp(-0.8 * delta))
	var ph := _clock * 1.15 - at.x * 0.21 - at.z * 0.13
	var swell := sin(ph) + 0.35 * sin(ph * 2.3 + 1.0)
	# the swell runs to the south-east; what of it crosses the twig rocks them about it
	var push := Vector3(0.86, 0.0, 0.50)
	var rock := 0.11 * swell * push.dot(rest.z) + 0.03 * sin(_clock * 0.7 + at.x * 3.0) + 0.34 * float(h["shy"])
	var roll := -0.045 * swell * push.dot(rest.x) + 0.02 * sin(_clock * 0.9 + at.z * 5.0)
	mi.basis = (rest * Basis(Vector3.RIGHT, rock) * Basis(Vector3.BACK, roll)).scaled(Vector3.ONE * float(h["size"]))


# ----------------------------------------------------------------- the batfish

func _lay(home: Vector2, r: float) -> void:
	var size := _rng.randf_range(1.15, 1.35)
	var mi := _animal("batfish", size)
	mi.set_instance_shader_parameter("dye", Vector3(1.18, 1.0, 0.80) * _rng.randf_range(0.95, 1.2))
	var at := home + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * r * 0.4
	var b := {"node": mi, "home": home, "room": maxf(r - 0.35, 0.3), "size": size, "at": at, "yaw": _rng.randf() * TAU,
			"mode": SIT, "left": _rng.randf_range(2.0, 9.0), "to": at, "long": 1.0, "gait": _rng.randf() * TAU, "lift": 0.0}
	bats.append(b)
	_put(b, 0.0, 0.0)


func _creep(b: Dictionary, delta: float, eye: Vector3) -> void:
	var mi: MeshInstance3D = b["node"]
	var far := mi.position.distance_to(eye)
	if far > SEEN + 2.0:
		return
	b["left"] = float(b["left"]) - delta
	var mode: int = b["mode"]
	if mode != DASH and far < SHY:
		mode = DASH
		b["to"] = _refuge(b, eye)
		b["long"] = maxf((b["to"] as Vector2).distance_to(b["at"]), 0.1)
		_stir(mi.position)
	elif mode == SIT and float(b["left"]) <= 0.0:
		mode = WALK
		b["to"] = (b["home"] as Vector2) + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * float(b["room"])
		b["left"] = _rng.randf_range(3.0, 7.0)
	var at: Vector2 = b["at"]
	var way: Vector2 = (b["to"] as Vector2) - at
	var left := way.length()
	var sway := 0.0
	var beat := 0.0
	if mode != SIT:
		var want := atan2(-way.x, -way.y)
		var rate := 7.0 if mode == DASH else 0.9
		b["yaw"] = rotate_toward(float(b["yaw"]), want, rate * delta)
		var facing := maxf(0.0, cos(angle_difference(float(b["yaw"]), want)))
		var fwd := Vector2(-sin(float(b["yaw"])), -cos(float(b["yaw"])))
		if mode == DASH:
			# a clumsy swim just over the ground, all of it from the tail
			var gone := clampf(1.0 - left / float(b["long"]), 0.0, 1.0)
			at += fwd * minf(left, facing * lerpf(1.25, 0.35, gone * gone) * delta)
			b["lift"] = lerpf(float(b["lift"]), 0.09 * sin(PI * clampf(gone + 0.08, 0.0, 1.0)), 1.0 - exp(-9.0 * delta))
			b["gait"] = float(b["gait"]) + 17.0 * delta
			sway = 0.16 * sin(float(b["gait"]))
			beat = 6.0
			if left < 0.05:
				mode = SIT
				b["left"] = _rng.randf_range(5.0, 12.0)
				_stir(mi.position)
		else:
			# step by step, swinging from one fin to the other
			b["gait"] = float(b["gait"]) + 6.5 * delta
			at += fwd * minf(left, facing * 0.065 * (0.35 + 0.65 * absf(sin(float(b["gait"])))) * delta)
			sway = 0.10 * sin(float(b["gait"]))
			beat = 1.0
			if left < 0.03 or float(b["left"]) <= 0.0:
				mode = SIT
				b["left"] = _rng.randf_range(6.0, 18.0)
	if mode != DASH:
		b["lift"] = move_toward(float(b["lift"]), 0.0, 0.25 * delta)
	b["at"] = at
	b["mode"] = mode
	_put(b, sway, beat)


## The place on its silt that is farthest from the diver, and off its own by a good stretch.
func _refuge(b: Dictionary, eye: Vector3) -> Vector2:
	var best: Vector2 = b["home"]
	var most := -INF
	for i in 12:
		var q: Vector2 = (b["home"] as Vector2) + Vector2.from_angle(i * TAU / 12.0) * float(b["room"])
		var score := q.distance_to(Vector2(eye.x, eye.z)) - 0.35 * absf(q.distance_to(b["at"]) - 1.3)
		if score > most:
			most = score
			best = q
	return best


## Sets it down where it is, flat on the ground.
func _put(b: Dictionary, sway: float, beat: float) -> void:
	var mi: MeshInstance3D = b["node"]
	var at: Vector2 = b["at"]
	var size: float = b["size"]
	var d := 0.09
	var up := Vector3(garden.top(at.x - d, at.y) - garden.top(at.x + d, at.y), 2.0 * d, garden.top(at.x, at.y - d) - garden.top(at.x, at.y + d)).normalized()
	var fwd := Basis(Vector3.UP, float(b["yaw"]) + sway) * Vector3.FORWARD
	mi.basis = Basis.looking_at((fwd - up * fwd.dot(up)).normalized(), up).scaled(Vector3.ONE * size)
	mi.position = Vector3(at.x, garden.top(at.x, at.y) + BELLY * size + float(b["lift"]), at.y)
	mi.set_instance_shader_parameter("swim_phase", float(b["gait"]))
	mi.set_instance_shader_parameter("swim_amount", beat)


func _stir(at: Vector3) -> void:
	_puff.global_position = at
	_puff.restart()
