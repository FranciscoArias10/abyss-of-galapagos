class_name VentWraith
extends Node3D
## VENT WRAITH — an undescribed abyssal predator of the Galápagos rift: a dragonfish
## fourteen metres long (tools/blender/fauna_wraith.py, worn as Fauna's "wraith"). Its jaw drops
## and its skull is thrown back to bite; its lamps and its lure brighten as it hunts.
##
## AI states:
##   PATROL   - roams its territory between random waypoints
##   STALK    - circles the diver, tightening the orbit, lights pulsing
##   ATTACK   - high-speed lunge with prediction; bites on contact
##   RETREAT  - pulls away after a bite or a failed lunge, then re-stalks
##   RAM_BASE - if the diver hides in a habitat nearby, rams the hull

enum State { PATROL, STALK, ATTACK, RETREAT, RAM_BASE }
const STATE_NAMES := ["PATROL", "STALK", "ATTACK", "RETREAT", "RAM_BASE"]
const LURE_POS := Vector3(0.0, 1.605, -3.17)
const SNOUT := 2.6
const LOSE_RANGE := 75.0
const LEASH := 90.0             # how far beyond its territory it follows the diver
const MIN_WATER_DEPTH := 4.5
const FLOOR_CLEARANCE := 1.45
const SURFACE_CLEARANCE := 2.4

var state := State.PATROL
var home := Vector3.ZERO
var territory := 70.0
var vel := Vector3.ZERO
var waypoint := Vector3.ZERO
var state_time := 0.0
var stalk_duration := 6.0
var orbit_dir := 1.0
var bite_cooldown := 0.0
var ram_cooldown := 10.0
var debug_log := false

var _body: MeshInstance3D
var _swim_phase := 0.0
var _turn := 0.0
var _glow_col := Color(0.25, 0.9, 1.0)
var _lure: OmniLight3D
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _glow := 0.4
var _los_timer := 0.0
var _has_los := true
var _jaw := 0.0       # 0 closed .. 1 fully open (drives the shader jaw hinge)
var _snap := 0.0      # time left in the bite snap / head-thrash
var _growl_t := 5.0


func setup(home_pos: Vector3, seed_v: int, radius := 70.0) -> void:
	home = _clamp_to_water(home_pos)
	territory = radius
	_rng.seed = seed_v
	position = home


func _clamp_to_water(pos: Vector3) -> Vector3:
	var g := Terrain.height_at(pos.x, pos.z)
	var surf := Water.wave_height(pos.x, pos.z)
	var lo := g + FLOOR_CLEARANCE
	var hi := surf - SURFACE_CLEARANCE
	pos.y = clampf(pos.y, lo, maxf(lo, hi))
	return pos


func _ready() -> void:
	_body = MeshInstance3D.new()
	_body.name = "Body"
	_body.mesh = Fauna.mesh("wraith")
	_body.extra_cull_margin = 2.5        # the shader swings its tail and drops its jaw out of the box
	add_child(_body)
	_lure = OmniLight3D.new()
	_lure.light_color = Color(0.2, 0.9, 1.0)
	_lure.omni_range = 11.0
	_lure.light_energy = 1.5
	_lure.shadow_enabled = false
	_lure.position = LURE_POS
	add_child(_lure)
	_swim_phase = _rng.randf() * TAU
	_pick_waypoint()

func _set_state(s: State) -> void:
	if s == state:
		return
	if debug_log:
		print("[Wraith %s] %s -> %s" % [name, STATE_NAMES[state], STATE_NAMES[s]])
	state = s
	state_time = 0.0
	if s == State.ATTACK or s == State.RAM_BASE:
		Audio.play_at("wraith_roar", snout_position(), 6.0, 120.0)
	match s:
		State.STALK:
			stalk_duration = _rng.randf_range(5.0, 9.0)
			orbit_dir = -1.0 if _rng.randf() < 0.5 else 1.0
			if Game.instance and Game.instance.hud and _dist_to_player() < 45.0:
				Game.instance.hud.message("Algo te está rondando...", HUD.DANGER)
		State.PATROL:
			_pick_waypoint()


func _pick_waypoint() -> void:
	for i in 10:
		var p := home + Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * territory
		var ground := Terrain.height_at(p.x, p.z)
		if ground > -12.0:
			continue
		p.y = _rng.randf_range(ground + 4.0, minf(ground + 25.0, -8.0))
		waypoint = p
		return
	waypoint = home


func _dist_to_player() -> float:
	if Game.instance == null or Game.instance.player == null:
		return 1e9
	return Game.instance.player.global_position.distance_to(global_position)


func detect_range() -> float:
	var pl := Game.instance.player
	var r := 30.0
	if pl.flashlight_on:
		r += pl.flashlight_detect_bonus()
	if pl.sprinting:
		r += 10.0
	return r


func _process(delta: float) -> void:
	if Game.instance == null or Game.instance.player == null:
		return
	_t += delta
	state_time += delta
	# low growls carry through the water while it patrols / stalks nearby
	_growl_t -= delta
	if _growl_t <= 0.0:
		_growl_t = _rng.randf_range(7.0, 13.0) if state != State.STALK else _rng.randf_range(4.0, 7.0)
		if state != State.ATTACK and _dist_to_player() < 85.0:
			Audio.play_at("wraith_growl", global_position, 2.0, 100.0, 0.12)
	bite_cooldown -= delta
	ram_cooldown -= delta
	var pl := Game.instance.player
	var base := Game.instance.base
	var to_player := pl.global_position - global_position
	var dist := to_player.length()
	_los_timer -= delta
	if _los_timer <= 0.0 and dist < LOSE_RANGE:
		_los_timer = 0.35
		var q := PhysicsRayQueryParameters3D.create(global_position, pl.global_position, 1)
		_has_los = get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	var pl_ground := Terrain.height_at(pl.global_position.x, pl.global_position.z)
	var pl_in_water := not pl.dead and not pl.in_base and not pl.on_land and pl.env_state != Player.EnvState.AIRBORNE and pl_ground < -3.6
	var in_reach := Vector2(pl.global_position.x - home.x, pl.global_position.z - home.z).length() < territory + LEASH
	var can_see := pl_in_water and in_reach and dist < detect_range() and _has_los

	var desired := Vector3.ZERO
	var speed := 4.5
	var turn := 1.6
	match state:
		State.PATROL:
			if global_position.distance_to(waypoint) < 5.0 or state_time > 25.0:
				_pick_waypoint()
				state_time = 0.0
			desired = (waypoint - global_position).normalized()
			if can_see:
				_set_state(State.STALK)
			elif pl.in_base and ram_cooldown <= 0.0 and not base.modules.is_empty() and base.nearest_module_distance(global_position) < 45.0:
				_set_state(State.RAM_BASE)
		State.STALK:
			if not pl_in_water or not in_reach or dist > LOSE_RANGE:
				_set_state(State.PATROL)
			else:
				var r := lerpf(22.0, 9.0, clampf(state_time / stalk_duration, 0.0, 1.0))
				var flat := Vector3(to_player.x, 0, to_player.z)
				if flat.length() < 0.1:
					flat = Vector3.FORWARD
				var tangent := flat.cross(Vector3.UP).normalized() * orbit_dir
				var target := pl.global_position - flat.normalized() * r + tangent * 9.0 + Vector3(0, sin(_t * 0.7) * 2.5, 0)
				target = _clamp_to_water(target)
				desired = (target - global_position).normalized()
				speed = 7.0
				turn = 2.2
				if state_time > stalk_duration:
					_set_state(State.ATTACK)
					if dist < 40.0:
						Game.instance.hud.message("¡El Vent Wraith se abalanza!", HUD.DANGER)
		State.ATTACK:
			if not pl_in_water:
				_set_state(State.RETREAT)
			else:
				var target := pl.global_position + pl.velocity * 0.25
				var tg := Terrain.height_at(target.x, target.z)
				var tsurf := Water.wave_height(target.x, target.z)
				# Swoop right down onto the swimming diver without ever nose-diving into the sand
				target.y = clampf(target.y, tg + 1.2, maxf(tg + 1.2, tsurf - 2.0))
				desired = (target - global_position).normalized()
				speed = 17.0
				turn = 4.2
				var snout := snout_position()
				var jaw_closest := Geometry3D.get_closest_point_to_segment(pl.global_position, global_position, snout)
				if (pl.global_position.distance_to(snout) < 3.4 or pl.global_position.distance_to(jaw_closest) < 2.6) and bite_cooldown <= 0.0:
					_bite(pl, to_player)
				elif state_time > 5.0:
					_set_state(State.RETREAT)
		State.RETREAT:
			desired = (-to_player.normalized() + Vector3(0, 0.25, 0)).normalized()
			speed = 10.0
			turn = 2.5
			if state_time > 4.0:
				_set_state(State.STALK if (dist < LOSE_RANGE and pl_in_water) else State.PATROL)
		State.RAM_BASE:
			var mod := base.nearest_module(global_position)
			if mod == null or not pl.in_base:
				_set_state(State.PATROL)
			else:
				var c := mod.global_position + Vector3(0, mod.height() * 0.5, 0)
				desired = (c - global_position).normalized()
				speed = 14.0
				turn = 3.0
				if global_position.distance_to(c) < mod.half() + 2.5:
					base.damage_hull(12.0)
					ram_cooldown = 22.0
					_set_state(State.RETREAT)
				elif state_time > 12.0:
					ram_cooldown = 10.0
					_set_state(State.PATROL)

	# gentle heading weave (the body wave itself is done by the swim shader)
	desired = desired.rotated(Vector3.UP, sin(_t * 1.3) * (0.12 if state != State.ATTACK else 0.04))

	# Horror proximity dread pulse & camera shudder when the abyssal monster closes in
	if dist < 34.0 and not pl.dead and not pl.fly_mode:
		var dread_w := clampf(1.0 - dist / 34.0, 0.0, 1.0)
		if Game.instance.hud:
			Game.instance.hud.dread = maxf(Game.instance.hud.dread, dread_w * (1.0 if state == State.ATTACK else 0.65))
		if state == State.ATTACK and dist < 20.0:
			pl.shake = maxf(pl.shake, dread_w * 0.22)

	# Look-ahead terrain + real 3D solid-world whisker raycasts (boulders, arch, vents, habitat!)
	var space := get_world_3d().direct_space_state
	var mask_solid := 1 if state == State.RAM_BASE else (1 | 2)
	var probe_len := 5.5 if state == State.ATTACK else 8.0
	var ahead := global_position + desired * probe_len
	var ahead_g := Terrain.height_at(ahead.x, ahead.z)
	var avoid_clear := 1.05 if state == State.ATTACK else (FLOOR_CLEARANCE + 0.7)
	var ray_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, ahead, mask_solid))
	if not ray_hit.is_empty():
		var hit_n: Vector3 = ray_hit["normal"]
		desired = (desired + hit_n * 1.65 + Vector3(0.0, 0.28, 0.0)).normalized()
	elif ahead_g > -MIN_WATER_DEPTH:
		var tn := Terrain.normal_at(ahead.x, ahead.z)
		var away_slope := Vector3(tn.x, 0.0, tn.z)
		if away_slope.length_squared() < 0.01:
			away_slope = Vector3(home.x - global_position.x, 0.0, home.z - global_position.z)
		away_slope = away_slope.normalized()
		desired = (desired * 0.35 + away_slope * 0.85 + Vector3(0.0, 0.30, 0.0)).normalized()
	elif ahead.y < ahead_g + avoid_clear:
		desired.y = maxf(desired.y, 0.30 if state == State.ATTACK else 0.42)
		desired = desired.normalized()

	vel = vel.lerp(desired * speed, 1.0 - exp(-turn * delta))
	var p := global_position + vel * delta
	# Hard solid-object sweep + rock-hash push: never phase through rocks, arch pillars, or walls!
	var step_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, p + vel.normalized() * 2.1, mask_solid))
	if not step_hit.is_empty():
		var sn: Vector3 = step_hit["normal"]
		p = (step_hit["position"] as Vector3) + sn * 2.15
		vel = vel.slide(sn)
		if vel.length() < speed * 0.4:
			vel = (vel + sn * speed * 0.8 + Vector3(0, 1.2, 0)).normalized() * speed * 0.75
	p = WorldDecor.push_out_of_rocks(p, 2.2)
	var ground := Terrain.height_at(p.x, p.z)
	# Hard horizontal water-only barrier: never enter beaches, islands or unswimmable shallows
	if ground > -4.0:
		var tn := Terrain.normal_at(p.x, p.z)
		var push_dir := Vector3(tn.x, 0.0, tn.z)
		if push_dir.length_squared() < 0.01:
			push_dir = Vector3(home.x - p.x, 0.0, home.z - p.z)
		push_dir = push_dir.normalized()
		p.x = global_position.x + push_dir.x * maxf(speed * delta * 0.75, 0.35)
		p.z = global_position.z + push_dir.z * maxf(speed * delta * 0.75, 0.35)
		vel.x = push_dir.x * speed * 0.65
		vel.z = push_dir.z * speed * 0.65
		ground = Terrain.height_at(p.x, p.z)

	# Full 14 m spine terrain clearance (snout, center, mid-body, and tail never dip below sand!)
	var fwd_h := -global_transform.basis.z
	fwd_h.y = 0.0
	if fwd_h.length_squared() > 0.001:
		fwd_h = fwd_h.normalized()
	else:
		fwd_h = Vector3.FORWARD
	var g_snout := Terrain.height_at(p.x + fwd_h.x * SNOUT, p.z + fwd_h.z * SNOUT)
	var g_mid := Terrain.height_at(p.x - fwd_h.x * 5.0, p.z - fwd_h.z * 5.0)
	var g_tail := Terrain.height_at(p.x - fwd_h.x * 10.5, p.z - fwd_h.z * 10.5)
	var head_clear := 1.15 if state == State.ATTACK else FLOOR_CLEARANCE
	var floor_y := maxf(ground + head_clear, g_snout + 1.15)
	if state != State.ATTACK:
		floor_y = maxf(floor_y, maxf(g_mid + 1.35, g_tail + 1.15))
	else:
		floor_y = maxf(floor_y, g_mid + 1.05)
	var surf_y := Water.wave_height(p.x, p.z) - SURFACE_CLEARANCE
	if p.y < floor_y:
		p.y = floor_y
		vel.y = maxf(vel.y, 0.25)
	if p.y > surf_y:
		p.y = maxf(floor_y, surf_y)
		vel.y = minf(vel.y, 0.0)
	global_position = p
	var old_fwd := -global_transform.basis.z
	if vel.length() > 0.3:
		var fwd := vel.normalized()
		# Prevent nose from pitching downward into the seafloor when swimming near the bottom
		var min_pitch_y := -0.05 if (p.y < g_snout + 2.0) else -0.75
		fwd.y = clampf(fwd.y, min_pitch_y, 0.75)
		var target_basis := Basis.looking_at(fwd.normalized(), Vector3.UP)
		global_transform.basis = global_transform.basis.slerp(target_basis, 1.0 - exp(-5.0 * delta)).orthonormalized()
	var new_fwd := -global_transform.basis.z
	var yaw_rate := old_fwd.signed_angle_to(new_fwd, Vector3.UP) / maxf(delta, 0.001)
	_turn = lerpf(_turn, clampf(yaw_rate * 0.35, -0.6, 0.6), 1.0 - exp(-4.0 * delta))
	_update_body(delta)


## Drives the swim shader: tail-beat frequency follows speed.
func _update_body(delta: float) -> void:
	var spd := vel.length()
	_swim_phase = fmod(_swim_phase + delta * (1.6 + spd * 0.55), TAU * 1000.0)
	_body.set_instance_shader_parameter("swim_phase", _swim_phase)
	_body.set_instance_shader_parameter("swim_amount", clampf(0.45 + spd * 0.06, 0.45, 1.3))
	_body.set_instance_shader_parameter("turn", _turn)
	_update_jaw(delta)
	_update_glow(delta)


## Jaw: slow menacing gape while patrolling/stalking, gapes wide during the
## lunge, then snaps shut on a bite with a violent head thrash.
func _update_jaw(delta: float) -> void:
	var target := 0.06 + 0.08 * maxf(0.0, sin(_t * 0.45))
	var rate := 3.0
	if _snap > 0.0:
		_snap -= delta
		target = 0.0
		rate = 45.0
		var k := clampf(_snap / 0.7, 0.0, 1.0)
		_body.rotation = Vector3(sin(_snap * 31.0) * 0.05 * k, sin(_snap * 38.0) * 0.16 * k, sin(_snap * 27.0) * 0.1 * k)
		if _snap < 0.35:
			target = 0.25   # opens a little again after the thrash
			rate = 4.0
	else:
		_body.rotation = _body.rotation.lerp(Vector3.ZERO, 1.0 - exp(-6.0 * delta))
		match state:
			State.ATTACK:
				var d := _dist_to_player()
				# Unhinged abyssal horror gape + erratic predatory head twitching
				target = 1.35 if d < 20.0 else 0.65
				rate = 8.5
				if d < 22.0:
					_body.rotation.z = sin(_t * 24.0) * 0.08
			State.STALK:
				target = 0.28 + 0.22 * maxf(0.0, sin(_t * 1.4))
			State.RAM_BASE:
				target = 0.95
	_jaw = lerpf(_jaw, target, 1.0 - exp(-rate * delta))
	_open_jaw(_jaw)


## The skull tips back as the jaw drops, and takes the lure along.
func _open_jaw(open: float) -> void:
	_body.set_instance_shader_parameter("jaw_open", open)
	var w: Dictionary = Fauna.SWIM["wraith"]
	var hinge: Vector3 = w["jaw_hinge"]
	_lure.position = hinge + (LURE_POS - hinge).rotated(Vector3.RIGHT, -open * float(w["jaw_max"]) * float(w["skull"]))


## Test/showcase helper: freeze the AI and hold a mid-stroke pose.
func pose_showcase(pos: Vector3, facing: Vector3, jaw := 0.0) -> void:
	_open_jaw(jaw)
	set_process(false)
	global_transform = Transform3D(Basis.looking_at(facing, Vector3.UP), pos)
	_body.set_instance_shader_parameter("swim_phase", 1.2)
	_body.set_instance_shader_parameter("swim_amount", 1.0)
	_body.set_instance_shader_parameter("turn", 0.15)
	_body.set_instance_shader_parameter("glow", 2.5)


func snout_position() -> Vector3:
	return global_position - global_transform.basis.z * SNOUT


func _bite(pl: Player, to_player: Vector3) -> void:
	bite_cooldown = 2.4
	_snap = 0.75
	Audio.play("bite", 2.0, 0.05)
	pl.shake = maxf(pl.shake, 1.25)
	pl.take_damage(42.0, "Te devoró el Vent Wraith")
	pl.damage_suit(26.0)
	pl.velocity += to_player.normalized() * 12.5
	if Game.instance.hud:
		Game.instance.hud.message("¡El Vent Wraith te muerde (-42 salud) y rasga tu traje (-26%)!", HUD.DANGER)
	_set_state(State.RETREAT)


func _update_glow(delta: float) -> void:
	var target := 0.85 + 0.35 * sin(_t * 3.1)
	var col := Color(0.18, 0.85, 0.92)
	match state:
		State.STALK:
			# Sinister flickering crimson-orange hunter glare through the murky deep
			var flick := 1.0 if sin(_t * 17.0) > -0.4 else 0.35
			target = (2.4 + sin(_t * 6.5) * 1.2) * flick
			col = Color(0.95, 0.16, 0.10)
		State.ATTACK, State.RAM_BASE:
			target = 6.2
			col = Color(1.0, 0.08, 0.04)
		State.RETREAT:
			target = 1.2
			col = Color(0.75, 0.18, 0.28)
	_glow = lerpf(_glow, target, 1.0 - exp(-6.0 * delta))
	_glow_col = _glow_col.lerp(col, 1.0 - exp(-5.0 * delta))
	_body.set_instance_shader_parameter("glow", _glow)
	_body.set_instance_shader_parameter("glow_color", _glow_col)
	_lure.light_color = _glow_col
	_lure.light_energy = 1.0 + _glow * 0.85