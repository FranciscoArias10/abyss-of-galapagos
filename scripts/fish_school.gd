class_name FishSchool
extends MultiMeshInstance3D
## Ambient school of passive "lantern-scale" fish. Cheap: one MultiMesh,
## transforms updated each frame. The school scatters away from the player.
## Out of sight (past 120 m) only its centre moves on, four times a second;
## in sight its fish ask for the waves only near the surface, for the rock
## footprints only with rock round the school, for the habitat only near it.

var anchor := Vector3.ZERO
var count := 25
var offsets: Array[Vector3] = []
var phases: PackedFloat32Array
var _t := 0.0
var _seed := 0
var _scatter := 0.0
var _center := Vector3.ZERO
var _prev_center := Vector3.ZERO
var _orbit := 1.0
var _spread := Vector3(3, 1.2, 3)
var _ray := PhysicsRayQueryParameters3D.new()   # sensor against the rocks and the seabed (layer 1)
var _walls: Array[Plane] = []                     # the rock faces round the school (_sense)
var _sense_t := 0.0
var _by_landmark := false   # the orbit can reach a landmark (out_of_landmarks)
var _by_cave := false
var _reach := 0.0           # the farthest fish from the centre, at rest
var _idle_t := 0.0          # time since an unseen school last moved
static var _dirs: Array[Vector3] = []             # the axes and the edge diagonals of a cube


func setup(mesh: Mesh, anchor_pos: Vector3, n: int, seed_v: int, spread := Vector3(3, 1.2, 3), orbit := 1.0) -> void:
	_orbit = orbit
	_spread = spread
	anchor_pos = Seabed.out_of_landmarks(anchor_pos, maxf(spread.x, spread.z) + 1.5)
	# the orbit swings the target up to 23 m * orbit off the anchor (_process),
	# and the rock columns can push it 3 m more
	_by_landmark = Seabed.near_landmarks(anchor_pos, 23.0 * orbit + 3.0 + maxf(spread.x, spread.z) + 1.5)
	_by_cave = Caves.rim_distance(anchor_pos.x, anchor_pos.z) < 23.0 * orbit + 20.0
	var ag := Terrain.height_at(anchor_pos.x, anchor_pos.z)
	anchor_pos.y = clampf(anchor_pos.y, ag + 1.4, minf(-1.2, maxf(ag + 1.4, -1.5)))
	anchor = anchor_pos
	_center = anchor
	_prev_center = anchor
	count = n
	_seed = seed_v
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	phases = PackedFloat32Array()
	for i in n:
		offsets.append(Vector3(rng.randf_range(-spread.x, spread.x), rng.randf_range(-spread.y, spread.y), rng.randf_range(-spread.z, spread.z)))
		phases.append(rng.randf() * TAU)
		_reach = maxf(_reach, offsets[i].length())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_t = rng.randf() * 100.0
	_sense_t = rng.randf() * 0.3
	_ray.collision_mask = 1 | WorldDecor.LIVING
	_ray.hit_back_faces = false
	if _dirs.is_empty():
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					if absi(x) + absi(y) + absi(z) in [1, 2]:
						_dirs.append(Vector3(x, y, z).normalized())


func _process(delta: float) -> void:
	_t += delta * 0.25
	var pl: Player = Game.instance.player if Game.instance else null
	var d := pl.global_position.distance_to(_center) if pl else 0.0
	if d > 120.0:
		# out of sight: the centre keeps to its orbit, four times a second
		visible = false
		_idle_t += delta
		if _idle_t >= 0.25:
			_steer(_idle_t)
			_idle_t = 0.0
		return
	_steer(delta + _idle_t)
	_idle_t = 0.0
	visible = true
	var base: Base = Game.instance.base if Game.instance else null
	var scatter_target := 0.0
	var away := Vector3.ZERO
	if pl:
		_sense(delta, d < 70.0)
		if d < 9.0:
			scatter_target = 1.0
			away = (_center - pl.global_position).normalized()
	_scatter = lerpf(_scatter, scatter_target, 1.0 - exp(-3.0 * delta))
	var vel := (_center - _prev_center)
	var fwd := vel.normalized() if vel.length() > 0.0001 else Vector3.FORWARD
	if _scatter > 0.1:
		fwd = fwd.lerp(away, _scatter).normalized()
	var basis := Basis.looking_at(fwd if absf(fwd.y) < 0.98 else Vector3.FORWARD, Vector3.UP)
	# what this frame's fish can meet, round the centre as far as they reach
	var reach := _reach * (1.0 + _scatter * 1.6) + 0.5 + _scatter * 3.5
	var rocks := WorldDecor.near_obstacles(_center, reach + 1.0)
	var at_base := base != null and base.nearest_module_distance(_center) < reach + 12.0
	var low := Water.lowest_surface() - 0.7
	for i in count:
		var ph := phases[i]
		var o := offsets[i] * (1.0 + _scatter * 1.6)
		var wob := Vector3(sin(_t * 9.0 + ph) * 0.3, sin(_t * 7.0 + ph) * 0.2, cos(_t * 8.0 + ph) * 0.3)
		var wp := _center + o + wob + away * _scatter * 3.5
		# Hard per-fish solid rock, habitat, seafloor & water-surface containment!
		if rocks:
			wp = WorldDecor.push_out_of_rocks(wp, 0.65)
		if at_base and base.is_point_inside(wp):
			wp = wp.lerp(_center, 0.85)
		var fg := _ground(wp)
		if maxf(wp.y, fg + 0.85) > low:
			# near the surface, or over ground too shallow for the school: the waves
			var fsurf := Water.wave_height(wp.x, wp.z) - 0.65
			if fg > fsurf - 0.85:
				wp = wp.lerp(_center, 0.78)
				if rocks:
					wp = WorldDecor.push_out_of_rocks(wp, 0.65)
				fg = _ground(wp)
				fsurf = Water.wave_height(wp.x, wp.z) - 0.65
			wp.y = clampf(wp.y, fg + 0.75, maxf(fg + 0.75, fsurf))
		else:
			wp.y = maxf(wp.y, fg + 0.75)
		# never in the rock round the school: in front of every face _sense found
		# (in a tunnel or a crevice the school closes up)
		for w in _walls:
			var dd := w.distance_to(wp)
			if dd < 0.45:
				wp += w.normal * (0.45 - dd)
		var p := wp - global_position
		var b := basis.rotated(Vector3.UP, sin(_t * 11.0 + ph) * 0.04)
		multimesh.set_instance_transform(i, Transform3D(b, p))


## The height of the seabed under p, with the lava crust round the opening of a cave.
func _ground(p: Vector3) -> float:
	return Terrain.height_fast(p.x, p.z) + (Caves.crust(p.x, p.z) if _by_cave else 0.0)


## The centre follows its orbit round the anchor over swimmable water, out of
## the rock footprints and round the landmarks (dt: since it last moved).
func _steer(dt: float) -> void:
	_prev_center = _center
	var target_c := anchor + Vector3(sin(_t) * 18.0 * _orbit, sin(_t * 1.7) * 2.0, sin(_t * 0.8 + 1.0) * 14.0 * _orbit)
	# Keep the school strictly over swimmable water (never orbit through sandbanks or islands!)
	var cg := _ground(target_c)
	if cg > -2.5:
		# Smoothly pull the orbit radius inward toward the safe deep-water anchor
		var k := clampf((cg + 2.5) / 2.2, 0.25, 0.92)
		target_c = target_c.lerp(anchor, k)
		cg = _ground(target_c)
	if maxf(target_c.y, cg + 1.25) > Water.lowest_surface() - 1.0:
		target_c.y = clampf(target_c.y, cg + 1.25, maxf(cg + 1.25, Water.wave_height(target_c.x, target_c.z) - 1.0))
	else:
		target_c.y = maxf(target_c.y, cg + 1.25)
	target_c = WorldDecor.push_out_of_rocks(target_c, 1.2)
	# round the formations and over them, never into their tunnels and crevices
	if _by_landmark:
		target_c = Seabed.out_of_landmarks(target_c, maxf(_spread.x, _spread.z) + 1.5)
	_center = _center.lerp(target_c, 1.0 - exp(-4.0 * dt))
	_center = WorldDecor.push_out_of_rocks(_center, 0.9)


## Ray sensors against the real collision of the rocks: the centre never moves
## through a rock face (it stops against it and slides on), and near the diver
## every 0.3 s eighteen rays from it find the faces round the school, kept as
## world planes (still true while the school moves on) that no fish may pass.
func _sense(delta: float, near: bool) -> void:
	var space := get_world_3d().direct_space_state
	var step := _center - _prev_center
	if step.length_squared() > 0.000001:
		_ray.from = _prev_center
		_ray.to = _center + step.normalized() * 0.9
		var hit := space.intersect_ray(_ray)
		if not hit.is_empty():
			_center = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.9
	# a face the centre got behind (round a corner) no longer bounds the school
	for i in range(_walls.size() - 1, -1, -1):
		if _walls[i].distance_to(_center) < 0.45:
			_walls.remove_at(i)
	_sense_t -= delta
	if _sense_t > 0.0:
		return
	_sense_t = 0.3
	_walls.clear()
	if not near:
		return
	var reach := maxf(_spread.x, _spread.z) * (1.0 + 1.6 * _scatter) + 1.0 + 3.5 * _scatter
	for dv in _dirs:
		_ray.from = _center
		_ray.to = _center + dv * reach
		var h := space.intersect_ray(_ray)
		if h.is_empty():
			continue
		var w := Plane(h["normal"], h["position"])
		# two rays on one face give one plane: each fish tests every plane
		var dup := false
		for o in _walls:
			if o.normal.dot(w.normal) > 0.96 and absf(o.d - w.d) < 0.3:
				dup = true
				break
		if not dup:
			_walls.append(w)
