class_name Player
extends CharacterBody3D
## First-person diver: 6-DOF swimming, walking inside habitats, survival
## stats (health / oxygen / stamina) and environmental hazards.

signal died(cause: String)

const SWIM_SPEED := 5.5
const SPRINT_SPEED := 9.0
const WALK_SPEED := 4.0
const MOUSE_SENS := 0.0022
const MAX_OXYGEN := 75.0
const CRUSH_DEPTH := 160.0
const BOUND := 225.0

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
var shake := 0.0
var hazards: Array[String] = []

var _pitch := 0.0
var _since_damage := 99.0
var _snow: GPUParticles3D
var _breath: GPUParticles3D
var _breath_t := 0.0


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
	head.position = Vector3(0, 0.6, 0)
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
	flashlight.position = Vector3(0.25, -0.25, 0)
	camera.add_child(flashlight)

	var glow := OmniLight3D.new()
	glow.omni_range = 5.0
	glow.light_energy = 0.25
	glow.light_color = Color(0.5, 0.8, 1.0)
	camera.add_child(glow)

	# marine snow drifting through the water column around the diver
	_snow = AssetFactory.make_particles(700, 9.0, 0.05, Color(0.85, 0.92, 1.0, 0.45),
			Vector3(14, 8, 14), Vector2(0.0, 0.15), Vector3(0, -0.05, 0), Vector3.DOWN, 180.0)
	add_child(_snow)
	_breath = AssetFactory.make_particles(10, 2.5, 0.025, Color(0.9, 0.95, 1.0, 0.35),
			Vector3(0.05, 0.05, 0.05), Vector2(0.5, 1.2), Vector3(0, 2.0, 0), Vector3.UP, 25.0)
	_breath.one_shot = true
	_breath.explosiveness = 0.6
	_breath.position = Vector3(0, -0.45, -0.7)
	camera.add_child(_breath)

	builder = Builder.new()
	builder.name = "Builder"
	add_child(builder)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not dead:
		var mm := event as InputEventMouseMotion
		rotate_y(-mm.relative.x * MOUSE_SENS)
		_pitch = clampf(_pitch - mm.relative.y * MOUSE_SENS, -1.55, 1.55)
		head.rotation.x = _pitch
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return
	if dead:
		return
	if event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed("flashlight"):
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
	return maxf(0.0, -camera.global_position.y)


func _physics_process(delta: float) -> void:
	if dead:
		velocity = velocity.lerp(Vector3(0, -0.5, 0), 1.0 - exp(-1.0 * delta))
		move_and_slide()
		return
	var base := Game.instance.base
	in_base = base.is_point_inside(global_position)
	_snow.visible = not in_base
	var input_v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if in_base:
		motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
		var dir := transform.basis * Vector3(input_v.x, 0, input_v.y)
		dir.y = 0.0
		sprinting = false
		var spd := WALK_SPEED * (1.4 if Input.is_action_pressed("sprint") else 1.0)
		var target := dir.normalized() * minf(1.0, input_v.length()) * spd
		velocity.x = lerpf(velocity.x, target.x, 1.0 - exp(-10.0 * delta))
		velocity.z = lerpf(velocity.z, target.z, 1.0 - exp(-10.0 * delta))
		if is_on_floor():
			if Input.is_action_just_pressed("swim_up"):
				velocity.y = 5.0
		else:
			velocity.y -= 14.0 * delta
	else:
		motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		var dir := camera.global_transform.basis * Vector3(input_v.x, 0, input_v.y)
		dir += Vector3.UP * Input.get_axis("swim_down", "swim_up")
		if dir.length() > 1.0:
			dir = dir.normalized()
		sprinting = Input.is_action_pressed("sprint") and stamina > 2.0 and dir.length() > 0.1
		var spd := SPRINT_SPEED if sprinting else SWIM_SPEED
		velocity = velocity.lerp(dir * spd, 1.0 - exp(-3.0 * delta))
		# out of the water: fall back in
		if global_position.y > -0.45:
			velocity.y -= 22.0 * delta
		elif global_position.y > -2.0 and Input.get_axis("swim_down", "swim_up") >= 0.0:
			velocity.y += 4.0 * delta   # buoyancy: bob up to breathe
	move_and_slide()
	var p := global_position
	p.x = clampf(p.x, -BOUND, BOUND)
	p.z = clampf(p.z, -BOUND, BOUND)
	if p != global_position:
		global_position = p
	_update_interact()


func _update_interact() -> void:
	interact_target = null
	var from := camera.global_position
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
		interact_target.harvest(self)


func _process(delta: float) -> void:
	# camera shake
	if shake > 0.0:
		shake = maxf(0.0, shake - delta * 2.5)
		camera.h_offset = randf_range(-1, 1) * shake * 0.15
		camera.v_offset = randf_range(-1, 1) * shake * 0.15
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
	if dead:
		return
	_since_damage += delta
	hazards.clear()
	var depth := get_depth()
	var head_above := camera.global_position.y > -0.35
	var base := Game.instance.base
	var base_air := in_base and base.has_air()
	if head_above or base_air:
		oxygen = minf(MAX_OXYGEN, oxygen + 30.0 * delta)
	else:
		var use := (1.0 + (0.9 if sprinting else 0.0)) * (1.0 + depth / 300.0)
		oxygen = maxf(0.0, oxygen - use * delta)
		_breath_t -= delta
		if _breath_t <= 0.0:
			_breath_t = 3.5
			_breath.restart()
	if oxygen <= 0.0:
		hazards.append("NO OXYGEN")
		take_damage(9.0 * delta, "Drowned", false)
	elif oxygen < MAX_OXYGEN * 0.25:
		hazards.append("OXYGEN LOW")

	if sprinting:
		stamina = maxf(0.0, stamina - 20.0 * delta)
	else:
		stamina = minf(100.0, stamina + 12.0 * delta)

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


func take_damage(amount: float, cause: String, flash := true) -> void:
	if dead:
		return
	health -= amount
	_since_damage = 0.0
	if flash:
		shake = 1.0
		if Game.instance.hud:
			Game.instance.hud.flash_damage(clampf(amount / 30.0, 0.3, 1.0))
	if health <= 0.0:
		health = 0.0
		dead = true
		builder.set_active(false)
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
