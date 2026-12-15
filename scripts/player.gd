class_name Player
extends CharacterBody3D
## First-person diver: 6-DOF swimming, walking on the islands and inside
## habitats (wading out of the sea onto the beach), survival
## stats (health / oxygen / stamina) and environmental hazards.

signal died(cause: String)

enum EnvState { LAND, IN_BASE, UNDERWATER, SURFACE, AIRBORNE }

const SWIM_SPEED := 5.5
const SPRINT_SPEED := 9.0
const WALK_SPEED := 4.0
const RUN_SPEED := 7.0
const GRAVITY := 16.0
const STAND_DEPTH := 0.88    # water shallower than this: feet on the bottom, wading/walking
const SWIM_DEPTH := 1.12     # deeper than this: seamlessly start swimming (waist/chest deep)
const MOUSE_SENS := 0.0022
const EYE_Y := 0.72           # eyes above the capsule centre (1.52 m above the feet)
const MAX_OXYGEN := 75.0      # base (Mk1) oxygen reserve; see MASK_TIERS for upgraded masks
const CRUSH_DEPTH := 160.0
const BOUND := 225.0
const LAND_MIN_PITCH := -1.08 # anatomical chin-to-chest downward look limit on land (~-62 deg)
const SWIM_MIN_PITCH := -1.48 # full downward pitch while diving underwater
const FLASHLIGHT_TIERS := [
	{
		"name": "Linterna Estándar (Mk1)",
		"short": "Mk1 · 45 m",
		"range": 45.0,
		"angle": 26.0,
		"energy": 3.2,
		"color": Color(0.85, 0.95, 1.0),
		"detect_bonus": 14.0,
		"cost": {},
		"desc": "Linterna frontal básica incluida con tu equipo de buceo.",
	},
	{
		"name": "Linterna de Arrecife (Mk2)",
		"short": "Mk2 · 75 m",
		"range": 75.0,
		"angle": 34.0,
		"energy": 5.4,
		"color": Color(0.90, 0.97, 1.0),
		"detect_bonus": 18.0,
		"cost": {"copper": 2, "quartz": 2, "titanium": 1},
		"desc": "Óptica de cuarzo con haz amplio y mayor alcance para explorar arrecifes y grietas.",
	},
	{
		"name": "Reflector Abisal (Mk3)",
		"short": "Mk3 · 120 m",
		"range": 120.0,
		"angle": 44.0,
		"energy": 8.2,
		"color": Color(0.86, 0.96, 1.0),
		"detect_bonus": 22.0,
		"cost": {"copper": 4, "quartz": 4, "titanium": 3},
		"desc": "Foco LED marino de ultra penetración diseñado para las profundidades de la fosa.",
	},
]
const MASK_TIERS := [
	{
		"name": "Máscara Estándar (Mk1)",
		"short": "Mk1 · 75 s O₂",
		"max_oxygen": 75.0,
		"depth_factor": 1.0,
		"cost": {},
		"desc": "Máscara y regulador iniciales con 75 segundos de reserva de oxígeno.",
	},
	{
		"name": "Máscara de Flujo Mejorado (Mk2)",
		"short": "Mk2 · 120 s O₂",
		"max_oxygen": 120.0,
		"depth_factor": 0.85,
		"cost": {"titanium": 3, "quartz": 2, "copper": 1},
		"desc": "Sello de cuarzo y válvula de alto flujo: 120 s de oxígeno y 15% menos gasto en profundidad.",
	},
	{
		"name": "Máscara Rebreather Abisal (Mk3)",
		"short": "Mk3 · 180 s O₂",
		"max_oxygen": 180.0,
		"depth_factor": 0.60,
		"cost": {"titanium": 5, "quartz": 4, "copper": 3},
		"desc": "Recirculador de circuito cerrado: 180 s de oxígeno y 40% menos consumo a gran profundidad.",
	},
]
const DRAG_LIN := 0.9
const DRAG_QUAD := 0.22
const BODY_BOTTOM_Y := -0.80  # capsule feet relative to origin
const BODY_TOP_Y := 0.76      # crown of head relative to origin (span 1.56 m)

@export_group("Water & Air Physics")
@export var air_gravity := GRAVITY             # downward acceleration in air (m/s^2)
@export var air_drag := 0.14                   # aerodynamic drag in open air
@export var air_control := 1.8                 # minimal horizontal steering while airborne
@export var surface_float_offset := 0.52       # capsule centre below wave at float equilibrium (eyes ~0.20 m above water, shoulders at waterline)
@export var surface_swim_lift := 0.06          # dynamic hydrodynamic lift when crawling fast at surface
@export var surface_buoyancy_gain := 1.0       # Archimedes restoring multiplier at the surface
@export var surface_vertical_damp := 5.4       # hydrodynamic vertical damping at the surface
@export var water_entry_damp := 3.8            # extra drag on plunging from air into water
@export var breach_exit_submersion := 0.34     # below this submersion fraction the diver enters AIRBORNE
@export var breach_enter_submersion := 0.45    # above this submersion fraction an airborne diver re-enters water
@export var surface_hop_speed := 3.6           # Space tap while floating: brief surface bob/hop (m/s)

var health := 100.0
var oxygen := MAX_OXYGEN
var stamina := 100.0
var inventory := {"titanium": 0, "copper": 0, "quartz": 0}
var flashlight_tier := 0
var mask_tier := 0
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
var _was_in_water := false
var _alarm_t := 0.0
var _warned_open := false
var on_land := false        # walking on an island / in the shallows
var walk_phase := 0.0
var walk_amt := 0.0
var _step_side := 0
var at_surface := false     # swimming with the head out of the water
var env_state: EnvState = EnvState.UNDERWATER
var submersion := 1.0       # 0.0 completely in air .. 1.0 fully submerged
var surface_height := 0.0   # Gerstner wave height at player (x, z)
var air_time := 0.0         # continuous seconds spent airborne
var surfacing_t := 99.0     # seconds since the head broke the surface after a dive
var gasp := 0.0             # how desperate that breath was (0 calm .. 1 out of air)
var _under_t := 0.0         # time spent with the head under water
var _gasp_left := 0         # follow-up breaths after a desperate gasp
var _gasp_timer := 0.0
var _stroke_side := 0
var _water_entry_t := 99.0  # seconds since splashing down from air
var _entry_impact := 0.0    # 0..1 splashdown intensity for camera dip & drag
var _crawl_fwd_w := 0.0     # smoothed forward vs backward ratio at surface (-1..1)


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
	apply_equipment()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func max_oxygen() -> float:
	return float(MASK_TIERS[clampi(mask_tier, 0, MASK_TIERS.size() - 1)]["max_oxygen"])


func depth_o2_factor() -> float:
	return float(MASK_TIERS[clampi(mask_tier, 0, MASK_TIERS.size() - 1)]["depth_factor"])


func flashlight_detect_bonus() -> float:
	return float(FLASHLIGHT_TIERS[clampi(flashlight_tier, 0, FLASHLIGHT_TIERS.size() - 1)]["detect_bonus"])


func apply_equipment() -> void:
	var ft: Dictionary = FLASHLIGHT_TIERS[clampi(flashlight_tier, 0, FLASHLIGHT_TIERS.size() - 1)]
	if flashlight:
		flashlight.spot_range = float(ft["range"])
		flashlight.spot_angle = float(ft["angle"])
		flashlight.light_energy = float(ft["energy"])
		flashlight.light_color = ft["color"]
	oxygen = minf(oxygen, max_oxygen())


func craft_upgrade(kind: String, tier: int) -> bool:
	var table: Array = FLASHLIGHT_TIERS if kind == "flashlight" else MASK_TIERS
	var cur := flashlight_tier if kind == "flashlight" else mask_tier
	if tier != cur + 1 or tier >= table.size():
		return false
	var spec: Dictionary = table[tier]
	var cost: Dictionary = spec["cost"]
	if not can_afford(cost):
		return false
	pay(cost)
	if kind == "flashlight":
		flashlight_tier = tier
		flashlight_on = true
		if flashlight:
			flashlight.visible = true
	else:
		mask_tier = tier
		oxygen = max_oxygen()
	apply_equipment()
	Audio.play("build", -4.0, 0.05)
	if Game.instance and Game.instance.hud:
		Game.instance.hud.message("Equipado: %s" % spec["name"], HUD.GOOD)
	return true


func _unhandled_input(event: InputEvent) -> void:
	var ui_open := (InventoryUI.instance and InventoryUI.instance.is_open) or (MapView.instance and MapView.instance.is_open)
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not dead and not ui_open:
		var mm := event as InputEventMouseMotion
		var sens := MOUSE_SENS * Settings.mouse_sens
		rotate_y(-mm.relative.x * sens)
		var min_p := LAND_MIN_PITCH if (on_land or in_base) else SWIM_MIN_PITCH
		_pitch = clampf(_pitch - mm.relative.y * sens * (-1.0 if Settings.invert_y else 1.0), min_p, 1.48)
		head.rotation.x = _pitch
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if not ui_open:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
		return
	if dead or ui_open:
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
	var min_p := LAND_MIN_PITCH if (on_land or in_base) else SWIM_MIN_PITCH
	_pitch = clampf(pitch, min_p, 1.48)
	head.rotation.x = _pitch


func get_depth() -> float:
	return maxf(0.0, surface_height - head.global_position.y)


## True when the diver is unsupported in open air (breaching out of water,
## jumping off an island/rock, or falling before hitting the sea).
func is_airborne() -> bool:
	return env_state == EnvState.AIRBORNE or ((on_land or in_base) and not is_on_floor() and air_time > 0.08)


func _physics_process(delta: float) -> void:
	if dead:
		surface_height = Water.wave_height(global_position.x, global_position.z)
		submersion = _compute_submersion(global_position.y, surface_height)
		if submersion > 0.1:
			velocity = velocity.lerp(Vector3(0, -0.5, 0), 1.0 - exp(-1.5 * delta))
		else:
			velocity.y -= air_gravity * delta
		move_and_slide()
		return
	var base := Game.instance.base
	in_base = base.is_point_inside(global_position)
	surface_height = Water.wave_height(global_position.x, global_position.z)
	submersion = _compute_submersion(global_position.y, surface_height)
	_water_entry_t += delta
	var input_v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var was_land := on_land
	_update_land_state()
	if on_land and not was_land and _was_in_water and not in_base:
		# Stepping/climbing out of the sea onto a beach leaves seawater dripping on the mask glass
		if Game.instance and Game.instance.hud:
			Game.instance.hud.splash_mask(0.95)
	if in_base or on_land:
		env_state = EnvState.IN_BASE if in_base else EnvState.LAND
		at_surface = false
		_was_in_water = false
		_walk_physics(input_v, delta)
	else:
		motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		_water_air_physics(input_v, delta)
		if (env_state == EnvState.UNDERWATER or env_state == EnvState.SURFACE) and submersion > 0.72:
			_was_in_water = true
	_snow.visible = env_state == EnvState.UNDERWATER and not _was_above
	move_and_slide()
	var p := global_position
	p.x = clampf(p.x, -6000.0, 6000.0)   # no wall: open ocean beyond the shelf
	p.z = clampf(p.z, -6000.0, 6000.0)
	if p != global_position:
		global_position = p
	_update_interact()
	RenderingServer.global_shader_parameter_set("player_pos", global_position)
	RenderingServer.global_shader_parameter_set("water_current", water_vel)


## Fraction of the diver's body below the wave surface (0 = feet clear of water,
## ~0.8 = shoulders at waterline, 1 = head completely submerged).
func _compute_submersion(y: float, surf: float) -> float:
	return clampf((surf - (y + BODY_BOTTOM_Y)) / (BODY_TOP_Y - BODY_BOTTOM_Y), 0.0, 1.0)


## Standing water depth at the diver (surface minus ground), with hysteresis
## between walking (shallows, beaches, islands) and ocean states.
## Never allows walking underwater when deeply submerged or plunging fast into the sea.
func _update_land_state() -> void:
	if in_base:
		on_land = false
		return
	var p := global_position
	var ground := Terrain.height_at(p.x, p.z)
	var water := surface_height - ground
	var feet := p.y + BODY_BOTTOM_Y
	if on_land:
		# leave land immediately once water reaches chest depth, body is submerged,
		# or the diver steps/jumps off a shore/rock over swimmable water
		var actual_water := surface_height - feet
		if water > SWIM_DEPTH or actual_water > SWIM_DEPTH or submersion > 0.72 or (not is_on_floor() and water > STAND_DEPTH) or (feet > ground + 2.5 and water > 0.6):
			on_land = false
	elif water < STAND_DEPTH and submersion < 0.58 and feet < ground + 0.45 and velocity.y <= 1.5 and (water < 0.25 or velocity.y > -4.0) and not Input.is_action_pressed("swim_down"):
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
	var wade := clampf((surface_height - (p.y + BODY_BOTTOM_Y)) / 1.0, 0.0, 1.0) if not in_base else 0.0
	spd *= 1.0 - 0.45 * wade
	var target := dir.normalized() * minf(1.0, input_v.length()) * spd
	var accel := 10.0 if is_on_floor() else 2.5
	velocity.x = lerpf(velocity.x, target.x, 1.0 - exp(-accel * delta))
	velocity.z = lerpf(velocity.z, target.z, 1.0 - exp(-accel * delta))
	if is_on_floor():
		air_time = 0.0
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
		air_time += delta
		velocity.y -= air_gravity * delta
		walk_amt = lerpf(walk_amt, 0.0, 1.0 - exp(-4.0 * delta))
	swim_effort = lerpf(swim_effort, 0.0, 1.0 - exp(-6.0 * delta))
	_crawl_fwd_w = lerpf(_crawl_fwd_w, 0.0, 1.0 - exp(-6.0 * delta))
	water_vel = Vector3.ZERO


## Unified ocean / surface / airborne physics:
## - AIRBORNE (submersion < breach_exit_submersion): full gravity, aerodynamic
##   drag, ballistic inertia, minimal air steering, zero aquatic thrust or
##   currents — no "swimming in mid-air".
## - SURFACE: continuous Archimedean buoyancy around the natural waterline
##   (shoulders at wave height), wave-riding damping, front crawl / back scull
##   thrust coupled to submersion.
## - UNDERWATER: 6-DOF stroke-driven swimming, quadratic drag relative to
##   currents / surge / vent plumes, near-neutral buoyancy.
func _water_air_physics(input_v: Vector2, delta: float) -> void:
	var surf := surface_height
	var raw_dir := camera.global_transform.basis * Vector3(input_v.x, 0, input_v.y)
	var vert_in := Input.get_axis("swim_down", "swim_up")
	var swim_dir := raw_dir + Vector3.UP * vert_in
	if swim_dir.length() > 1.0:
		swim_dir = swim_dir.normalized()
	var diving := Input.is_action_pressed("swim_down") or (raw_dir.y < -0.35 and input_v.length() > 0.1)

	# --- environment state transitions with hysteresis
	# Hard invariant: once outside land/base, env_state must immediately enter AIRBORNE,
	# SURFACE, or UNDERWATER (never stay stuck in LAND/IN_BASE when walking into the sea!)
	if env_state == EnvState.LAND or env_state == EnvState.IN_BASE:
		if submersion < breach_exit_submersion:
			env_state = EnvState.AIRBORNE
		elif diving or global_position.y < surf - 0.72 or submersion > 0.92:
			env_state = EnvState.UNDERWATER
		else:
			env_state = EnvState.SURFACE
	elif env_state == EnvState.AIRBORNE:
		if submersion >= breach_enter_submersion:
			# splashdown: scale sound and water-entry damping by impact speed
			var impact := clampf(-velocity.y / 11.0, 0.2, 1.0)
			if air_time > 0.18:
				Audio.play("splash", lerpf(-12.0, -1.0, impact), 0.12)
				_water_entry_t = 0.0
				_entry_impact = impact
				if impact > 0.45 and Game.instance.hud:
					Game.instance.hud.splash_mask(clampf(impact * 0.9, 0.3, 1.0))
			env_state = EnvState.UNDERWATER if (velocity.y < -5.0 or diving) else EnvState.SURFACE
			air_time = 0.0
	else:
		if submersion < breach_exit_submersion:
			env_state = EnvState.AIRBORNE
		elif env_state == EnvState.SURFACE:
			if global_position.y < surf - 1.15 or (diving and global_position.y < surf - 0.68):
				env_state = EnvState.UNDERWATER
		else:
			# underwater -> surface once near the top without fast breaching momentum
			if not diving and global_position.y > surf - 0.62 and velocity.y > -2.0 and velocity.y < 3.2:
				env_state = EnvState.SURFACE
	at_surface = env_state == EnvState.SURFACE

	if env_state == EnvState.AIRBORNE:
		_airborne_physics(input_v, delta)
		return

	air_time = 0.0
	var floating := env_state == EnvState.SURFACE and not diving

	# --- swimming direction & propulsion (fades smoothly to zero as body leaves water)
	var dir := swim_dir
	var dir_speed_mult := 1.0
	if floating:
		var flat := Vector3(raw_dir.x, 0.0, raw_dir.z)
		dir = flat.normalized() * minf(1.0, input_v.length()) if flat.length() > 0.01 else Vector3.ZERO
		# front crawl is fastest forward; strafing and backward sculling are slower
		var fwd_ratio := clampf(-input_v.y, -1.0, 1.0)
		if input_v.length() > 0.05:
			if fwd_ratio >= 0.0:
				dir_speed_mult = lerpf(0.68, 0.86, fwd_ratio)
			else:
				dir_speed_mult = lerpf(0.68, 0.54, -fwd_ratio)
		else:
			dir_speed_mult = 0.85
		_crawl_fwd_w = lerpf(_crawl_fwd_w, fwd_ratio if input_v.length() > 0.08 else 0.0, 1.0 - exp(-6.0 * delta))
	else:
		_crawl_fwd_w = lerpf(_crawl_fwd_w, 0.0, 1.0 - exp(-6.0 * delta))

	var effort := dir.length()
	var prop_water := smoothstep(0.26, 0.76, submersion)
	sprinting = Input.is_action_pressed("sprint") and stamina > 2.0 and effort > 0.1 and prop_water > 0.5
	var max_spd := (SPRINT_SPEED if sprinting else SWIM_SPEED) * dir_speed_mult
	var horiz_spd := Vector2(velocity.x, velocity.z).length()
	var spd_ratio := clampf((horiz_spd if floating else velocity.length()) / maxf(max_spd, 0.5), 0.0, 1.2)

	# stroke phase coupled to both effort and actual water speed
	var prev_phase := swim_phase
	if effort > 0.05 and prop_water > 0.25:
		var base_rate := (5.4 if sprinting else 3.7) if floating else (7.6 if sprinting else 5.1)
		var speed_scale := lerpf(0.78, 1.12, clampf(spd_ratio, 0.0, 1.0))
		swim_phase += delta * base_rate * speed_scale * prop_water
		swim_effort = lerpf(swim_effort, effort * prop_water, 1.0 - exp(-6.0 * delta))
	else:
		swim_effort = lerpf(swim_effort, 0.0, 1.0 - exp(-3.5 * delta))
		swim_phase += delta * 1.15 * prop_water   # calm sculling when submerged

	# stroke SFX only when hands actually work in water
	if prop_water > 0.55 and effort > 0.05 and swim_effort > 0.3:
		if floating:
			# hand water-entry splash on alternating crawl strokes (softer when sculling backward)
			if floor(prev_phase / PI) != floor(swim_phase / PI):
				var splash_db := (-23.0 if _crawl_fwd_w >= -0.2 else -28.0) + (3.0 if sprinting else 0.0)
				Audio.play("splash", splash_db, 0.15)
				Audio.play("swim", -18.5, 0.1)
		elif floor((prev_phase - 0.3) / TAU) != floor((swim_phase - 0.3) / TAU):
			Audio.play("swim", lerpf(-16.0, -6.0, swim_effort) + (2.0 if sprinting else 0.0), 0.1)

	# thrust pulse (underwater breaststroke vs surface crawl/scull)
	var pulse := 0.45 + 0.55 * maxf(0.0, sin(swim_phase))
	if floating:
		pulse = 0.66 + 0.26 * absf(sin(swim_phase))
	var thrust := max_spd * (DRAG_LIN + DRAG_QUAD * max_spd) / 0.62
	velocity += dir * thrust * pulse * prop_water * delta

	# water current & drag scale continuously with submersion (no water drag in air)
	water_vel = Water.current_at(global_position) * submersion
	var rel := velocity - water_vel
	var k_water := DRAG_LIN + DRAG_QUAD * rel.length()
	var k_drag := minf(1.0, lerpf(air_drag, k_water, submersion) * delta)
	velocity -= rel * k_drag

	# --- vertical forces: continuous Archimedes buoyancy & gravity near/above surface
	var planing := surface_swim_lift * clampf(horiz_spd / SWIM_SPEED, 0.0, 1.0) * maxf(0.0, _crawl_fwd_w)
	var eq_offset := surface_float_offset - planing
	var s_eq := clampf((eq_offset - BODY_BOTTOM_Y) / (BODY_TOP_Y - BODY_BOTTOM_Y), 0.5, 0.95)
	if floating:
		# continuous net vertical acceleration: -air_gravity at submersion=0, 0 at s_eq, buoyant lift below s_eq
		var buoy := air_gravity * (submersion / s_eq)
		if submersion > s_eq:
			buoy += (submersion - s_eq) * 16.0 * surface_buoyancy_gain
		velocity.y += (buoy - air_gravity) * delta
		# wave-following vertical damping + entry cushion (no Space jumping out of water!)
		var extra_damp := water_entry_damp * maxf(0.0, 1.0 - _water_entry_t / 0.45)
		var vd := minf(1.0, (surface_vertical_damp + extra_damp) * submersion * delta)
		velocity.y -= (velocity.y - water_vel.y) * vd
	elif submersion < 0.99:
		# breaching upward or diving just under the film: real gravity minus partial buoyancy
		var buoy := air_gravity * (submersion / s_eq)
		var net_y := minf(buoy - air_gravity, 0.0)   # above s_eq gravity wins smoothly
		velocity.y += net_y * delta
		if vert_in > 0.0 and velocity.y > 1.8:
			velocity.y = lerpf(velocity.y, 1.8, 1.0 - exp(-8.0 * delta))
		if _water_entry_t < 0.45:
			var ed := minf(1.0, water_entry_damp * (1.0 - _water_entry_t / 0.45) * submersion * delta)
			velocity.y -= velocity.y * ed
	else:
		# fully submerged underwater: gentle surface lift only in top 1.6 m when not diving,
		# otherwise near-neutral 6-DOF buoyancy
		if _water_entry_t < 0.45:
			var ed := minf(1.0, water_entry_damp * (1.0 - _water_entry_t / 0.45) * delta)
			velocity.y -= velocity.y * ed
		if global_position.y > surf - 1.6 and not diving and vert_in >= 0.0:
			var near_top := smoothstep(surf - 1.6, surf - 0.6, global_position.y)
			velocity.y += lerpf(0.15, 2.2, near_top) * delta
			if global_position.y > surf - 0.95 and velocity.y > 2.2:
				velocity.y = lerpf(velocity.y, 2.2, 1.0 - exp(-7.0 * delta))
		else:
			velocity.y += 0.15 * delta

	# smooth beach / low-shore exit (steps smoothly along slope instead of launching into mid-air)
	if global_position.y > surf - 1.0 and effort > 0.25 and not diving:
		var fwd := -global_transform.basis.z
		var fwd_flat := Vector3(fwd.x, 0.0, fwd.z).normalized()
		var ahead := global_position + fwd_flat * 0.9
		var g := Terrain.height_at(ahead.x, ahead.z)
		if g > surf - 0.65 and g < surf + 1.15:
			var want_y := g - BODY_BOTTOM_Y + 0.04
			if global_position.y < want_y:
				var climb_v := clampf((want_y - global_position.y) * 3.8, 0.6, 2.6)
				velocity.y = lerpf(velocity.y, climb_v, 1.0 - exp(-8.0 * delta))
			velocity += fwd_flat * 2.2 * delta
	walk_amt = lerpf(walk_amt, 0.0, 1.0 - exp(-6.0 * delta))


## Pure ballistic air physics when out of the water (breaching, cliff jump, fall):
## full gravity, aerodynamic drag, preserved launch momentum, minimal air steering,
## and smooth decay of aquatic swim effort.
func _airborne_physics(input_v: Vector2, delta: float) -> void:
	air_time += delta
	sprinting = false
	water_vel = Vector3.ZERO
	# gravity (reduced only slightly if feet still graze the top wave crest)
	var crest_buoy := air_gravity * submersion * 0.45
	velocity.y -= (air_gravity - crest_buoy) * delta
	# aerodynamic drag (preserves horizontal launch inertia)
	var k_air := minf(1.0, (air_drag + 0.6 * submersion) * delta)
	velocity.x -= velocity.x * k_air
	velocity.z -= velocity.z * k_air
	velocity.y -= velocity.y * minf(1.0, (air_drag * 0.5 + 1.2 * submersion) * delta)
	# minimal horizontal air control (cannot swim or accelerate freely in air)
	if input_v.length() > 0.05:
		var flat := transform.basis * Vector3(input_v.x, 0.0, input_v.y)
		flat.y = 0.0
		if flat.length() > 0.01:
			var wish := flat.normalized() * minf(1.0, input_v.length())
			var hvel := Vector3(velocity.x, 0.0, velocity.z)
			if hvel.dot(wish) < WALK_SPEED * 0.85:
				velocity += wish * air_control * delta
	# stop swim stroke immediately in mid-air
	swim_effort = lerpf(swim_effort, 0.0, 1.0 - exp(-9.0 * delta))
	_crawl_fwd_w = lerpf(_crawl_fwd_w, 0.0, 1.0 - exp(-8.0 * delta))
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
	var swim := (env_state == EnvState.UNDERWATER or env_state == EnvState.SURFACE) and not dead
	var airborne := is_airborne() and not dead
	var local_v := global_transform.basis.inverse() * velocity
	_roll = lerpf(_roll, clampf(-local_v.x * 0.025, -0.12, 0.12) if swim else 0.0, 1.0 - exp(-3.5 * delta))
	head.rotation.z = _roll + (sin(Water.time() * 0.7) * 0.01 if swim else 0.0)
	var bob := sin(swim_phase * 2.0) * 0.025 * swim_effort if swim else 0.0
	if swim and at_surface:
		# crawl: gentle head stabilization roll toward the pulling shoulder (scaled by forward crawl weight)
		var crawl_w := maxf(0.0, _crawl_fwd_w)
		head.rotation.z += sin(swim_phase) * 0.042 * swim_effort * crawl_w
		bob = absf(sin(swim_phase)) * 0.024 * swim_effort
	elif airborne:
		bob = 0.0
	# brief splashdown dip when plunging into the sea from air
	if _water_entry_t < 0.8:
		bob -= exp(-_water_entry_t * 5.0) * sin(_water_entry_t * 10.0) * 0.12 * _entry_impact
	# surfacing: the head comes up and tips back for the first breath
	var st := surfacing_t
	surfacing_t += delta
	if st < 2.0 and not airborne:
		var tip := sin(PI * clampf(st / 1.1, 0.0, 1.0)) * (0.06 + 0.1 * gasp)
		head.rotation.x = _pitch + tip
		bob += exp(-st * 3.5) * sin(st * 8.0) * 0.08
	elif absf(head.rotation.x - _pitch) > 0.0001:
		head.rotation.x = _pitch
	if on_land or in_base:
		bob = -absf(sin(walk_phase)) * 0.055 * walk_amt
		sx += sin(walk_phase) * 0.025 * walk_amt
		if _pitch < LAND_MIN_PITCH:
			_pitch = move_toward(_pitch, LAND_MIN_PITCH, delta * 3.8)
			head.rotation.x = _pitch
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
	var cam_wave := Water.wave_height(camera.global_position.x, camera.global_position.z)
	var head_above := camera.global_position.y > cam_wave - 0.04
	var base := Game.instance.base
	var base_air := in_base and base.has_air()
	var o2_cap := max_oxygen()
	if head_above or base_air:
		oxygen = minf(o2_cap, oxygen + 34.0 * delta)
	else:
		var use := (1.0 + (0.9 if sprinting else 0.0)) * (1.0 + (depth / 300.0) * depth_o2_factor())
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
		if _water_entry_t > 0.35:
			Audio.play("splash", -6.0 if head_above else -9.0, 0.1)
		if head_above and _under_t > 0.25:
			_surfaced(_under_t > 1.1)
	_under_t = 0.0 if head_above else _under_t + delta
	_was_above = head_above
	if _gasp_left > 0:
		_gasp_timer -= delta
		if _gasp_timer <= 0.0:
			_gasp_left -= 1
			_gasp_timer = 1.5
			Audio.play("inhale", -6.0, 0.08)
	if oxygen < o2_cap * 0.25 and not head_above and not base_air:
		_alarm_t -= delta
		if _alarm_t <= 0.0:
			_alarm_t = 1.6 if oxygen > 0.0 else 0.9
			Audio.play("alarm", -10.0, 0.0)
	if oxygen <= 0.0:
		hazards.append("NO OXYGEN")
		take_damage(9.0 * delta, "Drowned", false)
	elif oxygen < o2_cap * 0.25:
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


## The head just broke the surface after a dive: water sheets and drips down
## the mask glass, plus a breath gasp & hand wipe after a longer dive.
func _surfaced(full_breath := true) -> void:
	if Game.instance and Game.instance.hud:
		Game.instance.hud.splash_mask(1.0)
	if not full_breath:
		return
	surfacing_t = 0.0
	gasp = clampf(1.0 - oxygen / (max_oxygen() * 0.4), 0.0, 1.0)
	Audio.play("inhale", lerpf(-8.0, 0.0, gasp), 0.05)
	if gasp > 0.5:
		_gasp_left = 2
		_gasp_timer = 1.3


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
	oxygen = max_oxygen()
	stamina = 100.0
	velocity = Vector3.ZERO
	global_position = pos
	dead = false
	on_land = false
	env_state = EnvState.UNDERWATER
	air_time = 0.0
	_water_entry_t = 99.0
	_since_damage = 99.0
