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
var _puffs: Array[GPUParticles3D] = []     # by turns: one where it leaves, one where it lands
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
	for i in 3:
		_puffs.append(_silt())
		add_child(_puffs[i])


## The silt a batfish stirs up: wisps without an edge, that swell as they thin out.
func _silt() -> GPUParticles3D:
	var p := AssetFactory.make_particles(38, 4.2, 0.24, Color(0.41, 0.34, 0.21, 0.36), Vector3(0.08, 0.01, 0.08),
			Vector2(0.03, 0.26), Vector3(0.0, -0.004, 0.0), Vector3.UP, 84.0)
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.9
	var pm := p.process_material as ParticleProcessMaterial
	pm.damping_min = 0.10
	pm.damping_max = 0.24
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_min = 0.8
	pm.scale_max = 1.9
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.18))
	grow.add_point(Vector2(0.3, 0.62))
	grow.add_point(Vector2(1.0, 1.0))
	pm.scale_curve = CurveTexture.new()
	(pm.scale_curve as CurveTexture).curve = grow
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.07, Color.WHITE)
	g.add_point(0.45, Color(1, 1, 1, 0.45))
	pm.color_ramp = GradientTexture1D.new()
	(pm.color_ramp as GradientTexture1D).gradient = g
	var noise := FastNoiseLite.new()
	noise.frequency = 0.05
	var im := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	for y in 48:
		for x in 48:
			var r := Vector2(x - 23.5, y - 23.5).length() / 24.0
			im.set_pixel(x, y, Color(1, 1, 1, pow(maxf(1.0 - r, 0.0), 1.5) * clampf(0.6 + 1.5 * noise.get_noise_2d(x, y), 0.0, 1.0)))
	var m := (p.draw_pass_1 as QuadMesh).material as StandardMaterial3D
	m.albedo_texture = ImageTexture.create_from_image(im)
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	m.roughness = 1.0
	m.metallic_specular = 0.0
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.09
	return p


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
	var p: GPUParticles3D = _puffs.pop_front()
	_puffs.append(p)
	p.global_position = at
	p.restart()
