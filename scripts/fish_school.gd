class_name FishSchool
extends MultiMeshInstance3D
## Ambient school of passive "lantern-scale" fish. Cheap: one MultiMesh,
## transforms updated each frame. The school scatters away from the player.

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
var last_min_floor_clear := 99.0
var last_max_surf_margin := -99.0


func setup(mesh: Mesh, anchor_pos: Vector3, n: int, seed_v: int, spread := Vector3(3, 1.2, 3), orbit := 1.0) -> void:
	_orbit = orbit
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
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_t = rng.randf() * 100.0


func _process(delta: float) -> void:
	_t += delta * 0.25
	_prev_center = _center
	var target_c := anchor + Vector3(sin(_t) * 18.0 * _orbit, sin(_t * 1.7) * 2.0, sin(_t * 0.8 + 1.0) * 14.0 * _orbit)
	# Keep the school strictly over swimmable water (never orbit through sandbanks or islands!)
	var cg := Terrain.height_at(target_c.x, target_c.z)
	if cg > -2.5:
		# Smoothly pull the orbit radius inward toward the safe deep-water anchor
		var k := clampf((cg + 2.5) / 2.2, 0.25, 0.92)
		target_c = target_c.lerp(anchor, k)
		cg = Terrain.height_at(target_c.x, target_c.z)
	var c_surf := Water.wave_height(target_c.x, target_c.z) - 1.0
	target_c.y = clampf(target_c.y, cg + 1.25, maxf(cg + 1.25, c_surf))
	target_c = WorldDecor.push_out_of_rocks(target_c, 1.2)
	_center = _center.lerp(target_c, 1.0 - exp(-4.0 * delta))
	_center = WorldDecor.push_out_of_rocks(_center, 0.9)
	var pl: Player = Game.instance.player if Game.instance else null
	var base: Base = Game.instance.base if Game.instance else null
	var scatter_target := 0.0
	var away := Vector3.ZERO
	if pl:
		var d := pl.global_position.distance_to(_center)
		if d > 120.0:
			visible = false
			return
		visible = true
		if d < 9.0:
			scatter_target = 1.0
			away = (_center - pl.global_position).normalized()
	_scatter = lerpf(_scatter, scatter_target, 1.0 - exp(-3.0 * delta))
	var vel := (_center - _prev_center)
	var fwd := vel.normalized() if vel.length() > 0.0001 else Vector3.FORWARD
	if _scatter > 0.1:
		fwd = fwd.lerp(away, _scatter).normalized()
	var basis := Basis.looking_at(fwd if absf(fwd.y) < 0.98 else Vector3.FORWARD, Vector3.UP)
	last_min_floor_clear = 99.0
	last_max_surf_margin = -99.0
	for i in count:
		var ph := phases[i]
		var o := offsets[i] * (1.0 + _scatter * 1.6)
		var wob := Vector3(sin(_t * 9.0 + ph) * 0.3, sin(_t * 7.0 + ph) * 0.2, cos(_t * 8.0 + ph) * 0.3)
		var wp := _center + o + wob + away * _scatter * 3.5
		# Hard per-fish solid rock, habitat, seafloor & water-surface containment!
		wp = WorldDecor.push_out_of_rocks(wp, 0.65)
		if base and base.is_point_inside(wp):
			wp = wp.lerp(_center, 0.85)
		var fg := Terrain.height_at(wp.x, wp.z)
		var fsurf := Water.wave_height(wp.x, wp.z) - 0.65
		if fg > fsurf - 0.85:
			wp = wp.lerp(_center, 0.78)
			wp = WorldDecor.push_out_of_rocks(wp, 0.65)
			fg = Terrain.height_at(wp.x, wp.z)
			fsurf = Water.wave_height(wp.x, wp.z) - 0.65
		wp.y = clampf(wp.y, fg + 0.75, maxf(fg + 0.75, fsurf))
		last_min_floor_clear = minf(last_min_floor_clear, wp.y - fg)
		last_max_surf_margin = maxf(last_max_surf_margin, wp.y - Water.wave_height(wp.x, wp.z))
		var p := wp - global_position
		var b := basis.rotated(Vector3.UP, sin(_t * 11.0 + ph) * 0.04)
		multimesh.set_instance_transform(i, Transform3D(b, p))
