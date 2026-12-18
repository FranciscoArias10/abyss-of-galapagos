class_name SeaCreature
extends Node3D
## Ambient large sea life: hammerhead sharks, eagle rays and green turtles.
## Each wanders between random points around its home area at a depth band,
## turns smoothly, banks into turns and drives the creature shader's swim
## phase from its speed. Rays and turtles give the diver some room.

const KINDS := {
	# speed m/s, turn rate, swim freq, altitude above floor [min, max], shy distance
	"shark": [2.2, 0.9, 3.2, Vector2(4.0, 22.0), 0.0],
	"ray": [1.4, 0.8, 2.4, Vector2(1.5, 7.0), 5.0],
	"turtle": [0.9, 0.7, 1.6, Vector2(1.5, 10.0), 3.5],
}

var kind := "shark"
var home := Vector3.ZERO
var radius := 60.0
var vel := Vector3.ZERO
var target := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _body: MeshInstance3D
var _phase := 0.0
var _retarget := 0.0
var _bank := 0.0
var _turn := 0.0
var _flippers: Array = []   # [node, side, front]
var _cfg: Array
var _ray := PhysicsRayQueryParameters3D.new()   # sensor against the rocks and the seabed (layer 1)
var _idle_t := 0.0   # time since an unseen creature last moved


func setup(k: String, home_pos: Vector3, seed_v: int, area := 60.0) -> void:
	kind = k
	home = home_pos
	radius = area
	_rng.seed = seed_v
	_cfg = KINDS[kind]
	position = home_pos
	_phase = _rng.randf() * TAU
	_ray.collision_mask = 1
	_ray.hit_back_faces = false   # from inside a rock (spawned there) it can swim out


func _ready() -> void:
	_body = MeshInstance3D.new()
	add_child(_body)
	match kind:
		"shark":
			_body.mesh = AssetFactory.get_mesh("sl_hammerhead", CreatureMeshes.hammerhead)
			scale = Vector3.ONE * _rng.randf_range(0.85, 1.15)
		"ray":
			_body.mesh = AssetFactory.get_mesh("sl_eagle_ray", CreatureMeshes.eagle_ray)
			scale = Vector3.ONE * _rng.randf_range(0.8, 1.2)
		"turtle":
			_body.mesh = AssetFactory.get_mesh("sl_turtle", CreatureMeshes.turtle_body)
			var front := AssetFactory.get_mesh("sl_turtle_front", func(): return CreatureMeshes.turtle_flipper(0.55))
			var rear := AssetFactory.get_mesh("sl_turtle_rear", func(): return CreatureMeshes.turtle_flipper(0.22))
			for sx in [-1.0, 1.0]:
				for is_front in [true, false]:
					var pivot := Node3D.new()
					pivot.position = Vector3(sx * (0.3 if is_front else 0.22), -0.03, -0.22 if is_front else 0.36)
					var fm := MeshInstance3D.new()
					fm.mesh = front if is_front else rear
					fm.scale = Vector3(sx, 1, 1)   # mirror the left flipper
					pivot.add_child(fm)
					add_child(pivot)
					_flippers.append([pivot, sx, is_front])
			scale = Vector3.ONE * _rng.randf_range(0.9, 1.25)
	_body.visibility_range_end = 140.0
	_pick_target()
	vel = (target - position).normalized() * float(_cfg[0])


func _pick_target() -> void:
	var p := home
	var g := Terrain.height_at(p.x, p.z)
	for i in 10:   # stay in the water: no targets on the islands or in the shallows
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * radius
		p = home + Vector3(cos(a) * r, 0, sin(a) * r)
		g = Terrain.height_at(p.x, p.z)
		if g < -5.0:
			break
	if g >= -5.0:
		p = home
		g = Terrain.height_at(p.x, p.z)
	var alt: Vector2 = _cfg[3]
	p.y = minf(g + _rng.randf_range(alt.x, alt.y), -3.0)
	target = p
	_retarget = _rng.randf_range(12.0, 25.0)


func _process(delta: float) -> void:
	var pl: Player = Game.instance.player if Game.instance else null
	var far := pl != null and pl.global_position.distance_to(global_position) > 160.0
	visible = not far
	if far:
		# out of sight: keeps wandering, four times a second
		_idle_t += delta
		if _idle_t < 0.25:
			return
		delta = _idle_t
	_idle_t = 0.0
	_retarget -= delta
	if _retarget <= 0.0 or global_position.distance_to(target) < 4.0:
		_pick_target()
	var speed: float = _cfg[0]
	var desired := (target - global_position).normalized() * speed
	# shy creatures veer away from the diver
	var shy: float = _cfg[4]
	if pl and shy > 0.0:
		var away := global_position - pl.global_position
		var d := away.length()
		if d < shy * 2.0:
			desired += away.normalized() * speed * 1.6 * (1.0 - d / (shy * 2.0))
	# Look-ahead terrain & solid rock avoidance: steer cleanly around islands, boulders, and habitat
	var dir_n := desired.normalized() if desired.length_squared() > 0.001 else Vector3.FORWARD
	var ahead := global_position + dir_n * 4.8
	var g_ahead := Terrain.height_fast(ahead.x, ahead.z)
	if g_ahead > -3.8 or WorldDecor.is_blocked(ahead.x, ahead.z, 1.6):
		var tn := Terrain.normal_fast(ahead.x, ahead.z)
		var away_slope := Vector3(tn.x, 0.0, tn.z)
		if away_slope.length_squared() < 0.01 or g_ahead <= -3.8:
			away_slope = dir_n.cross(Vector3.UP)
		desired = (away_slope.normalized() * 0.85 + Vector3(0.0, 0.28, 0.0)).normalized() * speed
		_retarget = minf(_retarget, 0.5)
	# ray sensors against the real collision: a rock face ahead turns the swim
	# along it (cave and tunnel walls, roofs and overhangs, which the footprint
	# columns can't tell), and below no step ever crosses a face
	var space: PhysicsDirectSpaceState3D = null if far else get_world_3d().direct_space_state
	var body_r := 0.6 + 0.25 * speed
	if space:
		_ray.from = global_position
		_ray.to = global_position + dir_n * (3.0 + speed * 1.2)
		var hit := space.intersect_ray(_ray)
		if not hit.is_empty():
			var hn: Vector3 = hit["normal"]
			desired = (desired.slide(hn) + hn * speed * 0.6).normalized() * speed
			_retarget = minf(_retarget, 1.0)
	vel = vel.lerp(desired, 1.0 - exp(-float(_cfg[1]) * delta))
	var p := global_position + vel * delta
	var alt: Vector2 = _cfg[3]
	# Solid rock & habitat collision resolution
	var pushed := WorldDecor.push_out_of_rocks(p, 1.45)
	if pushed.distance_squared_to(p) > 0.0001:
		var defl := (pushed - p).normalized()
		p = pushed
		vel = (vel - defl * minf(0.0, vel.dot(defl)) * 1.4).normalized() * speed
	var base: Base = Game.instance.base if Game.instance else null
	if base and base.is_point_inside(p):
		var away_b := Vector3(global_position.x - p.x, 0.25, global_position.z - p.z).normalized()
		p = global_position + away_b * speed * delta
		vel = away_b * speed
	var g := Terrain.height_fast(p.x, p.z)
	if g > -3.2:   # hard water-only barrier: never beach or clip into sand slopes
		var tn := Terrain.normal_fast(p.x, p.z)
		var push_dir := Vector3(tn.x, 0.0, tn.z)
		if push_dir.length_squared() < 0.01:
			push_dir = Vector3(home.x - p.x, 0.0, home.z - p.z)
		push_dir = push_dir.normalized()
		p.x = global_position.x + push_dir.x * maxf(speed * delta, 0.2)
		p.z = global_position.z + push_dir.z * maxf(speed * delta, 0.2)
		vel = push_dir * speed
		g = Terrain.height_fast(p.x, p.z)
		_retarget = 0.0
	var fwd_h := Vector3(vel.x, 0.0, vel.z)
	fwd_h = fwd_h.normalized() if fwd_h.length_squared() > 0.001 else Vector3.FORWARD
	var g_nose := Terrain.height_fast(p.x + fwd_h.x * 2.0, p.z + fwd_h.z * 2.0)
	var min_y := maxf(g, g_nose) + maxf(1.2, alt.x)
	# the waves only matter within reach of the lowest the surface gets
	var max_y := 999.0 if p.y < Water.lowest_surface() - 1.4 else Water.wave_height(p.x, p.z) - 1.35
	if p.y < min_y:
		p.y = min_y
		vel.y = maxf(vel.y, 0.0)
	if p.y > max_y:
		p.y = maxf(min_y, max_y)
		vel.y = minf(vel.y, 0.0)
	if space:
		var step := p - global_position
		var sl := step.length()
		if sl > 0.0001:
			var sd := step / sl
			_ray.from = global_position
			_ray.to = p + sd * body_r
			var sh := space.intersect_ray(_ray)
			if not sh.is_empty():
				var hn: Vector3 = sh["normal"]
				p = global_position + sd * maxf(0.0, ((sh["position"] as Vector3) - global_position).dot(sd) - body_r)
				vel = vel.slide(hn)
				# the body's width off that face too, not only its nose: sliding
				# along a wall at a glancing angle would creep up to it
				_ray.from = p
				_ray.to = p - hn * body_r
				var bh := space.intersect_ray(_ray)
				if not bh.is_empty():
					p = (bh["position"] as Vector3) + hn * body_r
	if not has_meta("freeze_speed"):   # test screenshots hold the pose
		global_position = p
	if far:
		return
	# orientation + banking into turns
	var old_fwd := -global_transform.basis.z
	if vel.length() > 0.05 and not has_meta("freeze_speed"):
		var fwd := vel.normalized()
		var min_fy := -0.05 if p.y < maxf(g, g_nose) + 2.0 else -0.45
		fwd.y = clampf(fwd.y, min_fy, 0.45)
		var yaw_rate := old_fwd.signed_angle_to(fwd, Vector3.UP) / maxf(delta, 0.001)
		_bank = lerpf(_bank, clampf(-yaw_rate * (0.9 if kind == "ray" else 0.4), -0.6, 0.6), 1.0 - exp(-2.0 * delta))
		_turn = lerpf(_turn, clampf(yaw_rate * 0.6, -0.5, 0.5), 1.0 - exp(-3.0 * delta))
		var b := Basis.looking_at(fwd.normalized(), Vector3.UP)
		b = b.rotated(fwd.normalized(), _bank)
		global_transform.basis = global_transform.basis.orthonormalized().slerp(b, 1.0 - exp(-2.5 * delta)).scaled(scale)
	var spd := vel.length()
	_phase += delta * float(_cfg[2]) * (0.55 + 0.45 * spd / speed)
	_body.set_instance_shader_parameter("swim_phase", _phase)
	_body.set_instance_shader_parameter("swim_amount", clampf(0.6 + spd / speed * 0.4, 0.5, 1.2))
	_body.set_instance_shader_parameter("turn", _turn if kind == "shark" else 0.0)
	for f in _flippers:
		var n: Node3D = f[0]
		var sx: float = f[1]
		if f[2]:
			# front flippers: big, slow underwater "flight" strokes
			n.rotation = Vector3(0.0, sx * (0.25 + cos(_phase) * 0.35), sx * (-sin(_phase) * 0.7 - 0.1))
		else:
			n.rotation = Vector3(0.0, sx * (-0.6 + sin(_phase * 0.5) * 0.15), sx * sin(_phase + 1.0) * 0.2)
