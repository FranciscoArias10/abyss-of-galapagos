class_name Player
extends CharacterBody3D
## First-person diver: 6-DOF swimming, walking on the islands and inside
## habitats (wading out of the sea onto the beach), survival
## stats (health / oxygen / stamina) and environmental hazards.

signal died(cause: String)

const SWIM_SPEED := 5.5
const SPRINT_SPEED := 9.0
const WALK_SPEED := 4.0
const RUN_SPEED := 7.0
const GRAVITY := 16.0
const STAND_DEPTH := 1.0     # water shallower than this: feet on the bottom, walking
const SWIM_DEPTH := 1.45     # deeper than this: back to swimming
const MOUSE_SENS := 0.0022
const EYE_Y := 0.72           # eyes above the capsule centre (1.52 m above the feet)
const MAX_OXYGEN := 75.0
const CRUSH_DEPTH := 160.0
const BOUND := 225.0
const DRAG_LIN := 0.9
const DRAG_QUAD := 0.22

var health := 100.0
var oxygen := MAX_OXYGEN
var stamina := 100.0
var inventory := {"titanium": 0, "copper": 0, "quartz": 0}
var in_base := false
var dead := false
var sprinting := false
var flashlight_on := true
var interact_target = null
var head: Node3D
var camera: Camera3D
var flashlight: SpotLight3D
var builder: Builder
var arms: DiverArms
var body: DiverBody            # the whole diver: you are inside it (first person)
var third_person := false      # test only (--tp): camera behind the diver
var view_t := 0.0              # 0 first person .. 1 third person
var shake := 0.0
var hazards: Array[String] = []

var _pitch := 0.0
var _since_damage := 99.0
var _snow: GPUParticles3D
var _breath: GPUParticles3D
var _breath_t := 0.0
var swim_phase := 0.0
var swim_effort := 0.0
var water_vel := Vector3.ZERO
var _roll := 0.0
var _was_above := true
var _alarm_t := 0.0
var _warned_open := false
var on_land := false        # walking on an island / in the shallows
var walk_phase := 0.0
var walk_amt := 0.0
var _step_side := 0
var at_surface := false     # swimming with the head out of the water
var surfacing_t := 99.0     # seconds since the head broke the surface after a dive
var gasp := 0.0             # how desperate that breath was (0 calm .. 1 out of air)
var _under_t := 0.0         # time spent with the head under water
var _gasp_left := 0         # follow-up breaths after a desperate gasp
var _gasp_timer := 0.0
var _stroke_side := 0


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1 | 2 | 4
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.6
	cs.shape = cap
	add_child(cs)

	head = Node3D.new()
	head.position = Vector3(0, EYE_Y, 0)
	add_child(head)
	camera = Camera3D.new()
	camera.fov = 78.0
	camera.near = 0.05
	camera.far = 400.0
	camera.current = true
	head.add_child(camera)

	flashlight = SpotLight3D.new()
	flashlight.spot_range = 45.0
	flashlight.spot_angle = 26.0
	flashlight.spot_attenuation = 1.2
	flashlight.light_energy = 3.2
	flashlight.light_color = Color(0.85, 0.95, 1.0)
	flashlight.shadow_enabled = true
	flashlight.position = Vector3(0.12, 0.08, 0)
	flashlight.light_cull_mask = 0xFFFFF & ~2   # does not light the diver's own body (layer 2)
	head.add_child(flashlight)   # on the head: in third person it still lights ahead of the diver

	var glow := OmniLight3D.new()
	glow.omni_range = 5.0
	glow.light_energy = 0.25
	glow.light_color = Color(0.5, 0.8, 1.0)
	glow.light_cull_mask = 0xFFFFF & ~2   # nor this one, right next to it
	head.add_child(glow)

	# marine snow drifting through the water column around the diver
	_snow = AssetFactory.make_particles(700, 9.0, 0.05, Color(0.85, 0.92, 1.0, 0.45),
			Vector3(14, 8, 14), Vector2(0.0, 0.15), Vector3(0, -0.05, 0), Vector3.DOWN, 180.0)
	add_child(_snow)
	_breath = AssetFactory.make_particles(10, 2.5, 0.025, Color(0.9, 0.95, 1.0, 0.35),
			Vector3(0.05, 0.05, 0.05), Vector2(0.5, 1.2), Vector3(0, 2.0, 0), Vector3.UP, 25.0)
	_breath.one_shot = true
	_breath.explosiveness = 0.6
	_breath.position = Vector3(0, -0.45, -0.7)
	head.add_child(_breath)

	body = DiverBody.new()
	body.name = "Body"
	add_child(body)
	body.setup(self)
	arms = DiverArms.new()
	arms.name = "Arms"
	camera.add_child(arms)
	arms.setup(self)

	builder = Builder.new()
	builder.name = "Builder"
	add_child(builder)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not dead:
		var mm := event as InputEventMouseMotion
		var sens := MOUSE_SENS * Settings.mouse_sens
		rotate_y(-mm.relative.x * sens)
		_pitch = clampf(_pitch - mm.relative.y * sens * (-1.0 if Settings.invert_y else 1.0), -1.55, 1.55)
		head.rotation.x = _pitch
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return
	if dead:
		return
	if event.is_action_pressed("flashlight"):
		flashlight_on = not flashlight_on
		flashlight.visible = flashlight_on
	elif event.is_action_pressed("interact"):
		_interact()
	elif event.is_action_pressed("repair"):
		if in_base:
			Game.instance.base.repair(self)
		else:
			Game.instance.hud.message("Repairs must be done from inside the habitat.", HUD.WARN)


func set_look(yaw: float, pitch: float) -> void:
	rotation.y = yaw
	_pitch = pitch
	head.rotation.x = pitch


func get_depth() -> float:
	return maxf(0.0, -head.global_position.y)


func _physics_process(delta: float) -> void:
	if dead:
		velocity = velocity.lerp(Vector3(0, -0.5, 0), 1.0 - exp(-1.0 * delta))
		move_and_slide()
		return
	var base := Game.instance.base
	in_base = base.is_point_inside(global_position)
	_snow.visible = not in_base and not on_land and not _was_above
	var input_v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_update_land_state()
	if in_base or on_land:
		_walk_physics(input_v, delta)
	else:
		motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		_swim_physics(input_v, delta)
	move_and_slide()
	var p := global_position
	p.x = clampf(p.x, -6000.0, 6000.0)   # no wall: open ocean beyond the shelf
	p.z = clampf(p.z, -6000.0, 6000.0)
	if p != global_position:
		global_position = p
	_update_interact()
	RenderingServer.global_shader_parameter_set("player_pos", global_position)
	RenderingServer.global_shader_parameter_set("water_current", water_vel)


## Standing water depth at the diver (surface minus ground), with hysteresis
## between walking (shallows, beaches, islands) and swimming.
func _update_land_state() -> void:
	if in_base:
		on_land = false
		return
	var p := global_position
	var ground := Terrain.height_at(p.x, p.z)
	var water := Water.wave_height(p.x, p.z) * 0.5 - ground
	var feet := p.y - 0.8
	if on_land:
		if water > SWIM_DEPTH or feet > ground + 3.0 and water > STAND_DEPTH:
			on_land = false
	elif water < STAND_DEPTH and feet < ground + 0.6:
		on_land = true
		velocity.y = minf(velocity.y, 0.0)


## Walking like a person: gravity, run (uses stamina), jump; slower while
## wading through water. Also used inside the habitat.
func _walk_physics(input_v: Vector2, delta: float) -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	at_surface = false
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)
	var dir := transform.basis * Vector3(input_v.x, 0, input_v.y)
	dir.y = 0.0
	var moving := input_v.length() > 0.1
	sprinting = Input.is_action_pressed("sprint") and stamina > 2.0 and moving and not in_base
	var spd := (RUN_SPEED if sprinting else WALK_SPEED) * (1.3 if in_base and Input.is_action_pressed("sprint") else 1.0)
	# wading: water around the legs slows you down
	var p := global_position
	var wade := clampf((Water.wave_height(p.x, p.z) - (p.y - 0.8)) / 1.0, 0.0, 1.0) if not in_base else 0.0
	spd *= 1.0 - 0.45 * wade
	var target := dir.normalized() * minf(1.0, input_v.length()) * spd
	var accel := 10.0 if is_on_floor() else 2.5
	velocity.x = lerpf(velocity.x, target.x, 1.0 - exp(-accel * delta))
	velocity.z = lerpf(velocity.z, target.z, 1.0 - exp(-accel * delta))
	if is_on_floor():
		if Input.is_action_just_pressed("swim_up"):
			velocity.y = 5.2
		var hs := Vector2(velocity.x, velocity.z).length()
		walk_amt = lerpf(walk_amt, clampf(hs / RUN_SPEED * 1.4, 0.0, 1.0), 1.0 - exp(-8.0 * delta))
		var prev := walk_phase
		walk_phase += delta * hs * 1.9
		# a footstep on every half cycle
		if hs > 0.6 and floori(prev / PI) != floori(walk_phase / PI):
			_step_side = 1 - _step_side
			Audio.play("splash" if wade > 0.25 else "step", (-20.0 if wade > 0.25 else -9.0) + (3.0 if sprinting else 0.0), 0.12)
	else:
		velocity.y -= GRAVITY * delta
		walk_amt = lerpf(walk_amt, 0.0, 1.0 - exp(-4.0 * delta))
	swim_effort = lerpf(swim_effort, 0.0, 1.0 - exp(-6.0 * delta))
	water_vel = Vector3.ZERO


## Swimming as a body in water: each arm stroke gives a pulse of thrust,
## drag acts on the velocity relative to the moving water (so you glide
## after a stroke and drift with currents / surge / vent plumes), and the
## surface pushes you back down once your head breaks it.
func _swim_physics(input_v: Vector2, delta: float) -> void:
	var dir := camera.global_transform.basis * Vector3(input_v.x, 0, input_v.y)
	dir += Vector3.UP * Input.get_axis("swim_down", "swim_up")
	if dir.length() > 1.0:
		dir = dir.normalized()
	var surf := Water.wave_height(global_position.x, global_position.z)
	# floating at the surface: head out, swimming flat (front crawl) until you
	# look down and swim, or press dive, to go under
	if at_surface:
		if global_position.y < surf - 1.4:
			at_surface = false
	elif global_position.y > surf - 0.55 and velocity.y > -1.5:
		at_surface = true
	var diving := Input.is_action_pressed("swim_down") or dir.y < -0.4
	var floating := at_surface and not diving
	if floating:
		var flat := Vector3(dir.x, 0.0, dir.z)
		dir = flat.normalized() * minf(1.0, Vector2(input_v.x, input_v.y).length()) if flat.length() > 0.01 else Vector3.ZERO
	var effort := dir.length()
	sprinting = Input.is_action_pressed("sprint") and stamina > 2.0 and effort > 0.1
	var max_spd := SPRINT_SPEED if sprinting else SWIM_SPEED
	var prev_phase := swim_phase
	if effort > 0.05:
		swim_phase += delta * ((5.6 if sprinting else 3.9) if floating else (7.8 if sprinting else 5.2))
		swim_effort = lerpf(swim_effort, effort, 1.0 - exp(-6.0 * delta))
	else:
		swim_effort = lerpf(swim_effort, 0.0, 1.0 - exp(-3.0 * delta))
		swim_phase += delta * 1.2   # idle sculling
	if floating:
		# front crawl: a hand enters the water twice per cycle
		if effort > 0.05 and swim_effort > 0.3 and floor(prev_phase / PI) != floor(swim_phase / PI):
			Audio.play("splash", -24.0 + (3.0 if sprinting else 0.0), 0.15)
			Audio.play("swim", -18.0, 0.1)
	elif effort > 0.05 and swim_effort > 0.3 and floor((prev_phase - 0.3) / TAU) != floor((swim_phase - 0.3) / TAU):
		Audio.play("swim", lerpf(-16.0, -6.0, swim_effort) + (2.0 if sprinting else 0.0), 0.1)
	# power phase of the stroke (arms sweeping back) gives most of the thrust
	var pulse := 0.45 + 0.55 * maxf(0.0, sin(swim_phase))
	if floating:   # crawl: alternating arms, a steadier push (and a bit slower)
		pulse = 0.62 + 0.3 * absf(sin(swim_phase))
		max_spd *= 0.85
	var thrust := max_spd * (DRAG_LIN + DRAG_QUAD * max_spd) / 0.62
	velocity += dir * thrust * pulse * delta
	water_vel = Water.current_at(global_position)
	var rel := velocity - water_vel
	var k := minf(1.0, (DRAG_LIN + DRAG_QUAD * rel.length()) * delta)
	velocity -= rel * k
	# surface: float with the head out and ride the waves; otherwise heavy out
	# of the water and gently buoyant just below it
	if floating and global_position.y < surf + 0.3:
		var want := surf - 0.22
		velocity.y += ((want - global_position.y) * 18.0 - velocity.y * 5.0) * delta
	elif global_position.y > surf - 0.45:
		velocity.y -= 22.0 * delta
	elif global_position.y > surf - 2.0 and Input.get_axis("swim_down", "swim_up") >= 0.0:
		velocity.y += 4.0 * delta
	else:
		velocity.y += 0.15 * delta   # almost neutral buoyancy
	# at the surface, swimming into a low shore: haul yourself out
	if global_position.y > surf - 1.0 and effort > 0.3:
		var fwd := -global_transform.basis.z
		var ahead := global_position + Vector3(fwd.x, 0, fwd.z).normalized() * 0.9
		var g := Terrain.height_at(ahead.x, ahead.z)
		if g > surf - 0.6 and g < surf + 1.4:
			velocity.y = maxf(velocity.y, 4.0)
			velocity += Vector3(fwd.x, 0, fwd.z).normalized() * 2.0 * delta
	walk_amt = lerpf(walk_amt, 0.0, 1.0 - exp(-6.0 * delta))


func _update_interact() -> void:
	interact_target = null
	var from := head.global_position
	var to := from - camera.global_transform.basis.z * 3.8
	var q := PhysicsRayQueryParameters3D.create(from, to, 4)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var col = hit.get("collider")
		if col != null and col.has_method("harvest"):
			interact_target = col


func _interact() -> void:
	if interact_target != null and is_instance_valid(interact_target):
		var before := inventory.duplicate()
		interact_target.harvest(self)
		Audio.play("harvest", -6.0, 0.08)
		arms.grab()
		if on_land or in_base:
			body.one_shot("pick_up", 0.7, 4.2, 1.7)
		var names := {"titanium": "Titanio", "copper": "Cobre", "quartz": "Cuarzo"}
		for k in inventory:
			var got := int(inventory[k]) - int(before.get(k, 0))
			if got > 0:
				Game.instance.hud.message("+%d %s  (total %d · Tab para ver el reloj)" % [got, names.get(k, k), int(inventory[k])], HUD.GOOD)


func _process(delta: float) -> void:
	# camera shake
	var sx := 0.0
	var sy := 0.0
	if shake > 0.0:
		shake = maxf(0.0, shake - delta * 2.5)
		sx = randf_range(-1, 1) * shake * 0.15
		sy = randf_range(-1, 1) * shake * 0.15
	var swim := not in_base and not dead and not on_land
	var local_v := global_transform.basis.inverse() * velocity
	_roll = lerpf(_roll, clampf(-local_v.x * 0.025, -0.12, 0.12) if swim else 0.0, 1.0 - exp(-3.0 * delta))
	head.rotation.z = _roll + (sin(Water.time() * 0.7) * 0.01 if swim else 0.0)
	var bob := sin(swim_phase * 2.0) * 0.025 * swim_effort if swim else 0.0
	if swim and at_surface:
		# crawl: the head rolls a little toward each arm as it pulls
		head.rotation.z += sin(swim_phase) * 0.035 * swim_effort
		bob = absf(sin(swim_phase)) * 0.03 * swim_effort
	# surfacing: the head comes up and tips back for the first breath
	var st := surfacing_t
	surfacing_t += delta
	if st < 2.0:
		var tip := sin(PI * clampf(st / 1.1, 0.0, 1.0)) * (0.06 + 0.1 * gasp)
		head.rotation.x = _pitch + tip
		bob += exp(-st * 3.5) * sin(st * 8.0) * 0.08
	elif absf(head.rotation.x - _pitch) > 0.0001:
		head.rotation.x = _pitch
	if on_land or in_base:
		bob = -absf(sin(walk_phase)) * 0.055 * walk_amt
		sx += sin(walk_phase) * 0.025 * walk_amt
	# reading the watch: the view steadies so the dial can be read
	var steady := 1.0 - 0.75 * arms.watch
	camera.h_offset = sx * steady
	camera.v_offset = (sy + bob) * steady
	head.rotation.z *= lerpf(1.0, 0.4, arms.watch)
	_update_view(delta)
	if dead:
		return
	_since_damage += delta
	hazards.clear()
	var depth := get_depth()
	var head_above := head.global_position.y > Water.wave_height(head.global_position.x, head.global_position.z) - 0.1
	var base := Game.instance.base
	var base_air := in_base and base.has_air()
	if head_above or base_air:
		oxygen = minf(MAX_OXYGEN, oxygen + 30.0 * delta)
	else:
		var use := (1.0 + (0.9 if sprinting else 0.0)) * (1.0 + depth / 300.0)
		oxygen = maxf(0.0, oxygen - use * delta)
		var prev_b := _breath_t
		_breath_t -= delta
		if prev_b > 1.5 and _breath_t <= 1.5:
			Audio.play("inhale", -15.0, 0.05)
		if _breath_t <= 0.0:
			_breath_t = 3.5 + randf_range(-0.3, 0.5)
			_breath.restart()
			Audio.play("bubbles", -9.0, 0.08)
	if head_above != _was_above and not in_base:
		Audio.play("splash", -6.0 if head_above else -9.0, 0.1)
		if head_above and _under_t > 1.2 and not on_land:
			_surfaced()
	_under_t = 0.0 if head_above else _under_t + delta
	_was_above = head_above
	if _gasp_left > 0:
		_gasp_timer -= delta
		if _gasp_timer <= 0.0:
			_gasp_left -= 1
			_gasp_timer = 1.5
			Audio.play("inhale", -6.0, 0.08)
	if oxygen < MAX_OXYGEN * 0.25 and not head_above and not base_air:
		_alarm_t -= delta
		if _alarm_t <= 0.0:
			_alarm_t = 1.6 if oxygen > 0.0 else 0.9
			Audio.play("alarm", -10.0, 0.0)
	if oxygen <= 0.0:
		hazards.append("NO OXYGEN")
		take_damage(9.0 * delta, "Drowned", false)
	elif oxygen < MAX_OXYGEN * 0.25:
		hazards.append("OXYGEN LOW")

	if sprinting:
		stamina = maxf(0.0, stamina - 20.0 * delta)
	else:
		stamina = minf(100.0, stamina + 12.0 * delta)

	# open ocean past the shelf: nothing to hold on to, the cold and the
	# currents slowly wear the diver down (faster the farther out)
	var out := Terrain.outside_amount(global_position.x, global_position.z)
	if out > 0.0:
		hazards.append("MAR ABIERTO — REGRESA")
		take_damage((0.8 + out * 0.015) * delta, "Lost in the open ocean", false)
		if not _warned_open:
			_warned_open = true
			Game.instance.hud.message("Te alejaste del archipiélago: en mar abierto pierdes salud. Regresa hacia las islas.", HUD.DANGER)
	elif out < -10.0:
		_warned_open = false
	if depth > CRUSH_DEPTH and not in_base:
		hazards.append("CRUSH DEPTH")
		take_damage((3.0 + (depth - CRUSH_DEPTH) * 0.2) * delta, "Crushed by the pressure of the deep", false)
	elif depth > CRUSH_DEPTH - 20.0 and not in_base:
		hazards.append("APPROACHING CRUSH DEPTH")

	for v in Game.instance.vents:
		var top: Vector3 = v
		var rel := global_position - top
		var horiz := Vector2(rel.x, rel.z).length()
		if (rel.length() < 4.0) or (horiz < 2.2 and rel.y > 0.0 and rel.y < 14.0):
			hazards.append("THERMAL BURN")
			take_damage(22.0 * delta, "Scalded by a hydrothermal vent", false)
			break

	if oxygen > 15.0 and health < 100.0 and _since_damage > 5.0:
		health = minf(100.0, health + 1.2 * delta)


## Third-person view: the camera backs off behind and above the head (pulled
## in when something is in the way); reading the watch returns to first person.
func _update_view(delta: float) -> void:
	var want := 1.0 if third_person and not arms.watch_open and not builder.active else 0.0
	view_t = move_toward(view_t, want, delta * 3.0)
	var w := view_t * view_t * (3.0 - 2.0 * view_t)
	var off := Vector3(0.42, -0.02, 3.2) * w
	if w > 0.001:
		var from := head.global_position
		var to := head.global_transform * off
		var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 4)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			off *= maxf(0.0, from.distance_to(hit["position"]) - 0.25) / maxf(off.length(), 0.01)
	# falling down / getting up: the view goes with the body's eyes
	if body.cam_follow > 0.001:
		var eye := head.global_transform.affine_inverse() * (body.global_transform * body.eye_local())
		off = off.lerp(eye, body.cam_follow)
	camera.position = off
	body.third_person = view_t > 0.35


## The head just broke the surface after a dive: a breath (a desperate gasp
## and panting when the air ran out), water on the mask, and the arms'
## surfacing animation (DiverArms reads surfacing_t / gasp).
func _surfaced() -> void:
	surfacing_t = 0.0
	gasp = clampf(1.0 - oxygen / (MAX_OXYGEN * 0.4), 0.0, 1.0)
	Audio.play("inhale", lerpf(-8.0, 0.0, gasp), 0.05)
	if gasp > 0.5:
		_gasp_left = 2
		_gasp_timer = 1.3
	if Game.instance.hud:
		Game.instance.hud.splash_mask(1.0)


func take_damage(amount: float, cause: String, flash := true) -> void:
	if dead:
		return
	health -= amount
	_since_damage = 0.0
	if flash:
		shake = 1.0
		if amount >= 4.0:
			Audio.play("hurt", -4.0, 0.08)
		if Game.instance.hud:
			Game.instance.hud.flash_damage(clampf(amount / 30.0, 0.3, 1.0))
	if health <= 0.0:
		health = 0.0
		dead = true
		builder.set_active(false)
		Audio.play("death", -2.0, 0.0)
		died.emit(cause)


func add_item(kind: String, n: int) -> void:
	inventory[kind] = int(inventory.get(kind, 0)) + n
	if Game.instance.hud:
		Game.instance.hud.message("+%d %s" % [n, kind.capitalize()], HUD.GOOD)


func can_afford(cost: Dictionary) -> bool:
	for k in cost:
		if int(inventory.get(k, 0)) < int(cost[k]):
			return false
	return true


func pay(cost: Dictionary) -> void:
	for k in cost:
		inventory[k] = int(inventory[k]) - int(cost[k])


func refund(cost: Dictionary) -> void:
	for k in cost:
		inventory[k] = int(inventory.get(k, 0)) + int(cost[k])


func respawn(pos: Vector3) -> void:
	for k in inventory:
		inventory[k] = int(inventory[k]) / 2
	health = 100.0
	oxygen = MAX_OXYGEN
	stamina = 100.0
	velocity = Vector3.ZERO
	global_position = pos
	dead = false
	_since_damage = 99.0
