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
const CROUCH_EYE_Y := 0.24    # eyes while crouching on land / in base (1.04 m above the feet)
const STAND_HEIGHT := 1.60
const CROUCH_HEIGHT := 1.05
const SWIM_HEIGHT := 0.86        # of a diver stretched out in a gallery
const MAX_OXYGEN := 75.0      # base (Mk1) oxygen reserve; see MASK_TIERS for upgraded masks
const CRUSH_DEPTH := 160.0
const BOUND := 225.0
const LAND_MIN_PITCH := -1.08 # anatomical chin-to-chest downward look limit on land (~-62 deg)
const SWIM_MIN_PITCH := -1.48 # full downward pitch while diving underwater
const SUIT_REPAIR_COST := {"titanium": 1, "copper": 1}
const FOOD_ITEMS := {
	"sea_lettuce": {"name": "Alga Comestible (Ulva)", "hunger": 28.0, "health": 18.0, "desc": "Lechuga de mar verde recolectada del arrecife. Restaura +28 hambre y +18 salud."},
	"edible_clam": {"name": "Ostra Perlera", "hunger": 42.0, "health": 32.0, "desc": "Ostra perlera del Pacífico (Pinctada mazatlanica), con nácar por dentro. Vive sujeta a las paredes de roca, hasta 35 m. Restaura +42 hambre y +32 salud."},
	"green_urchin": {"name": "Erizo Verde", "hunger": 16.0, "health": 10.0, "desc": "Erizo verde (Lytechinus semituberculatus). Se abre en dos y se comen sus cinco lenguas de huevas. Vive en grupos sobre la roca somera. Restaura +16 hambre y +10 salud."},
	"slipper_lobster": {"name": "Langostino de Galápagos", "hunger": 60.0, "health": 45.0, "desc": "Langosta sin pinzas (Scyllarides astori) con mucha carne en la cola. De día se esconde bajo las cornisas y en las cuevas; de noche sale a comer. Restaura +60 hambre y +45 salud."},
}
const TORCH_EASE := 7.0       # metres from which the rock no longer dazzles by torchlight
const CAVE_PACE := 4.4        # metres a second a diver makes finding the way out of a cave
const TORCH_GAIN := 1.7       # how much brighter the torch looks in the dark of a cave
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
var hunger := 100.0
var suit_integrity := 100.0
var oxygen := MAX_OXYGEN
var stamina := 100.0
var _hand_reach: PhysicsShapeQueryParameters3D
var inventory := {"titanium": 0, "copper": 0, "quartz": 0, "sea_lettuce": 0, "edible_clam": 0, "green_urchin": 0, "slipper_lobster": 0}
var flashlight_tier := 0
var mask_tier := 0
var mask_worn := true            # what the diver wants: on the face or off (G)
var mask_anim_t := 99.0          # seconds into the gesture of taking it off / putting it on
const MASK_OFF_TIME := 1.80      # take-off gesture length (s)
const MASK_ON_TIME := 1.72       # put-on gesture length (s)
const MASK_DIVE_TIME := 2.0      # swimming this long (s) counts as a dive...
const MASK_DRY_TIME := 0.9       # ...and this long dry on land as having left the water
# --- drowning, as one scene (seconds from the moment the health runs out) ---
const DROWNED := "Te ahogaste"
const DROWN_LIMP := 3.1          # until here the hand strains for the light; then it lets go
const DROWN_BLACK := 7.3         # nothing left to see
const DROWN_TIME := 10.6         # and back to life
const DROWN_LOOK := 1.16         # the view ends up here, on the light overhead (rad)
const DROWN_RISE := 0.75         # m/s, the last push up
const DROWN_SHORT := 0.92        # the eyes get this near (m) to the surface: the fingertips do not make it
var is_crouching := false
var crouch_t := 0.0           # 0 standing .. 1 fully crouched (out of water only)
var fly_mode := false         # toggled by triple-tapping 'ñ' (or from DevMenu)
var in_base := false
var dead := false
var dying := -1.0              # seconds since the diver died (< 0: alive)
var drowning := false          # this death is a drowning: the hand reaches for the light before it lets go
var sinking := false           # died in the water: seconds of the scene (DROWN_*) in sink_t()
var choke := 0.0               # 0 .. 1 out of air: how near the diver is to drowning
var heart := 0.0               # 1 at each heartbeat heard while choking, then fading
var sprinting := false
var flashlight_on := true
var interact_target = null
var head: Node3D
var camera: Camera3D
var flashlight: SpotLight3D
var _glow: OmniLight3D
var way_out := -1.0           # metres to the open sea when inside a submarine cave, else -1 (Game._update_cave)
var _stretched := 0.0         # 1 while swimming in a cave or in the garden of Camaño (_update_crouch_shape)
var _squint := 1.0            # what the eye leaves of the torch's light when the rock is close (_shine)
var in_the_dark := 0.0        # how deep in the dark of a cave the eyes are, 0 .. 1 (Game._update_cave)
var sunlit := 0.0             # how much of the noon sun gets down here, 0 .. 1 (Game._update_atmosphere)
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
var _last_air: GPUParticles3D  # what the lungs held, let go at the end
var _air_health := 100.0       # the health left when the air ran out
var _heart_t := 0.0
var _spasm_t := 0.0
var _spasm := 0.0              # the chest jerking for air
var swim_phase := 0.0
var swim_effort := 0.0
var water_vel := Vector3.ZERO
var _roll := 0.0
var _was_above := true
var _mask_needs_clear := false  # true ONLY after the mask glass was genuinely submerged underwater
var _dry_land_t := 0.0          # continuous seconds standing completely dry on land
var _mask_swim_t := 0.0         # continuous seconds swimming with the mask on
var _mask_dived := false        # dived with the mask on: it comes off once, on the way out of the water
var _mask_lift_was := 0.0
var _prev_vy := 0.0             # vertical velocity before move_and_slide (catches fast water entry)
var _fast_entry_lock := 0.0     # prevents walking underwater after plunging at high speed
var _col_shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _ntilde_taps := 0
var _ntilde_last_ms := 0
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
	collision_mask = 1 | 2 | 4 | WorldDecor.LIVING | SeaCreature.FLESH
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_col_shape = CollisionShape3D.new()
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.35
	_capsule.height = STAND_HEIGHT
	_col_shape.shape = _capsule
	add_child(_col_shape)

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
	flashlight.shadow_caster_mask = 0xFFFFF & ~2   # nor does the head it is worn on stand in its way
	head.add_child(flashlight)   # on the head: in third person it still lights ahead of the diver

	_glow = OmniLight3D.new()
	_glow.omni_range = 5.0
	_glow.light_energy = 0.25
	_glow.light_color = Color(0.5, 0.8, 1.0)
	_glow.light_cull_mask = 0xFFFFF & ~2   # nor this one, right next to it
	head.add_child(_glow)

	# marine snow drifting through the water column around the diver
	_snow = AssetFactory.make_particles(700, 9.0, 0.05, Color(0.85, 0.92, 1.0, 0.45),
			Vector3(14, 8, 14), Vector2(0.0, 0.15), Vector3(0, -0.05, 0), Vector3.DOWN, 180.0)
	AssetFactory.fade_near(_snow, 0.7, 2.6)      # up against the glass a flake would look like a snowball
	add_child(_snow)
	_breath = AssetFactory.make_bubbles(16, 2.8, 0.036, Vector3(0.05, 0.04, 0.04), 0.6)
	_breath.position = Vector3(0, -0.45, -0.7)
	head.add_child(_breath)
	_last_air = AssetFactory.make_bubbles(80, 4.5, 0.052, Vector3(0.12, 0.06, 0.08), 0.6)
	_last_air.position = Vector3(0, -0.24, -0.46)
	head.add_child(_last_air)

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


## In the dark of a cave the torch is all there is: the eyes open to it, and what it
## lights sends some of it back around the diver.
func _shine(delta: float) -> void:
	var tier: Dictionary = FLASHLIGHT_TIERS[clampi(flashlight_tier, 0, FLASHLIGHT_TIERS.size() - 1)]
	# the darker it is, the more the torch gives: all of it in a cave, a good part at night
	# and in the deep, next to nothing in full sun
	var gloom := maxf(in_the_dark, 0.65 * (1.0 - sunlit))
	# a wall at arm's length would dazzle: the eye settles for less when what the torch
	# lights is near
	var want := 1.0
	if flashlight.visible:
		var b := camera.global_basis
		var eye := camera.global_position
		var space := get_world_3d().direct_space_state
		var glare := 0.0
		for o: Vector2 in [Vector2.ZERO, Vector2(0.25, 0.0), Vector2(-0.25, 0.0), Vector2(0.0, 0.2), Vector2(0.0, -0.2)]:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + (b * Vector3(o.x, o.y, -1.0)).normalized() * TORCH_EASE, 1))
			glare += pow(TORCH_EASE / maxf((hit["position"] as Vector3).distance_to(eye), 0.4), flashlight.spot_attenuation) if not hit.is_empty() else 0.8
		want = lerpf(1.0, 1.0 / maxf(glare / 5.0, 1.0), lerpf(0.8, 1.0, gloom))
	_squint = lerpf(_squint, want, 1.0 - exp(-(9.0 if want < _squint else 3.5) * delta))
	flashlight.light_energy = float(tier["energy"]) * (1.0 + TORCH_GAIN * gloom) * _squint * lerpf(1.0, 0.3, sunlit)
	flashlight.spot_angle = float(tier["angle"]) + 13.0 * gloom
	flashlight.spot_angle_attenuation = lerpf(1.0, 1.7, gloom)
	flashlight.spot_attenuation = lerpf(1.2, 0.8, gloom)      # the far end of a gallery shows, the wall at hand does not dazzle
	_glow.light_energy = (0.25 + (0.35 * in_the_dark if flashlight.visible else 0.0)) * sqrt(_squint)
	_glow.omni_attenuation = lerpf(1.0, 0.45, in_the_dark)
	_glow.light_color = Color(0.5, 0.8, 1.0).lerp(Color(0.92, 0.96, 0.93), in_the_dark)
	_glow.omni_range = 5.0 + 5.0 * in_the_dark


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


func effective_crush_depth() -> float:
	# Torn diving suit reduces pressure resistance (160 m at 100% down to 85 m at 0%)
	return lerpf(85.0, CRUSH_DEPTH, clampf(suit_integrity / 100.0, 0.0, 1.0))


func damage_suit(amount: float) -> void:
	if amount <= 0.0 or fly_mode:
		return
	suit_integrity = maxf(0.0, suit_integrity - amount)
	if Game.instance and Game.instance.hud:
		if suit_integrity <= 0.0:
			Game.instance.hud.message("¡Traje destruido! Repáralo con Titanio + Cobre (Tab o R).", HUD.DANGER)
		elif suit_integrity < 60.0:
			Game.instance.hud.message("Traje dañado (%d%%) — repara con 1 Titanio + 1 Cobre." % int(suit_integrity), HUD.WARN)


func repair_suit() -> bool:
	if suit_integrity >= 99.5:
		if Game.instance and Game.instance.hud:
			Game.instance.hud.message("El traje ya está al 100%.", HUD.INFO)
		return false
	if not can_afford(SUIT_REPAIR_COST):
		if Game.instance and Game.instance.hud:
			Game.instance.hud.message("Necesitas 1 Titanio y 1 Cobre para reparar el traje.", HUD.WARN)
		return false
	pay(SUIT_REPAIR_COST)
	suit_integrity = minf(100.0, suit_integrity + 45.0)
	Audio.play("build", -5.0, 0.06)
	if Game.instance and Game.instance.hud:
		Game.instance.hud.message("Traje reparado (%d%%)." % int(suit_integrity), HUD.GOOD)
	return true


func eat_food(kind := "") -> bool:
	var pick := kind
	if pick == "":
		pick = _best_food()
		if pick == "":
			if Game.instance and Game.instance.hud:
				Game.instance.hud.message("No tienes comida marina (recoge algas, ostras, erizos o langostinos con E).", HUD.WARN)
			return false
	if not FOOD_ITEMS.has(pick) or int(inventory.get(pick, 0)) <= 0:
		return false
	if hunger >= 99.5 and health >= 99.5:
		if Game.instance and Game.instance.hud:
			Game.instance.hud.message("Salud y hambre ya están al máximo.", HUD.INFO)
		return false
	inventory[pick] = int(inventory[pick]) - 1
	var spec: Dictionary = FOOD_ITEMS[pick]
	hunger = minf(100.0, hunger + float(spec["hunger"]))
	health = minf(100.0, health + float(spec["health"]))
	if arms:
		arms.eat_gesture(pick)
	if Game.instance and Game.instance.hud:
		Game.instance.hud.message("Comiste %s (+%d hambre, +%d salud)." % [spec["name"], int(spec["hunger"]), int(spec["health"])], HUD.GOOD)
	return true


## What to eat first: of what he carries, what feeds him most without wasting any of it; when
## everything is too much, the least of it.
func _best_food() -> String:
	var best := ""
	for kind: String in FOOD_ITEMS:
		if int(inventory.get(kind, 0)) <= 0:
			continue
		var fills: float = FOOD_ITEMS[kind]["hunger"]
		var now: float = FOOD_ITEMS[best]["hunger"] if best != "" else 0.0
		var room := 100.0 - hunger
		if best == "" or (fills > now if fills <= room else now > room and fills < now):
			best = kind
	return best


## Takes the mask off or puts it on, with a two-hand gesture (DiverArms). It is
## the player's choice (G), in and out of the water; the only automatic change is
## taking it off when you walk out of the sea after a dive (`auto`).
func toggle_mask(put_on := not mask_worn, auto := false) -> void:
	if put_on == mask_worn:
		return
	var at := mask_move()
	mask_worn = put_on
	mask_anim_t = _mask_time_at(at, put_on)   # halfway through, the hands turn back from where they are
	_mask_dived = false      # put back on ashore, it stays on until the next dive
	_mask_swim_t = 0.0
	if not mask_worn:
		_mask_needs_clear = false
	if Game.instance and Game.instance.hud and not auto:
		Game.instance.hud.message("Máscara puesta" if put_on else "Máscara retirada (pulsa G para volver a ponerla)", HUD.INFO)


## The gesture as a single number: 0 mask on the face and hands away, 1 hands on
## the mask, 2 mask held in front of the eyes, 3 lowered out of sight, 4 hands
## away. Taking it off runs 0 -> 4 and putting it on 4 -> 0.
func mask_move() -> float:
	return _mask_track(mask_anim_t, mask_worn)


static func _mask_track(t: float, putting_on: bool) -> float:
	if putting_on:
		return 3.0 - smoothstep(0.0, 0.24, t) - smoothstep(0.24, 0.72, t) + _mask_away(1.0 - smoothstep(0.80, 1.20, t)) - smoothstep(1.34, MASK_ON_TIME, t)
	return smoothstep(0.0, 0.44, t) + _mask_away(smoothstep(0.46, 0.98, t)) + smoothstep(1.08, 1.52, t) + smoothstep(1.52, MASK_OFF_TIME, t)


## Face to hands (0..1) so that the mask's size in the view changes evenly: a
## centimetre right in front of the eyes counts as much as ten further away.
static func _mask_away(e: float) -> float:
	return 0.2 * e / (1.0 - 0.8 * e)


## When one of the two gestures passes through that point of the movement.
static func _mask_time_at(at: float, putting_on: bool) -> float:
	var a := 0.0
	var b := MASK_ON_TIME if putting_on else MASK_OFF_TIME
	for i in 12:
		var m := (a + b) * 0.5
		if (_mask_track(m, putting_on) > at) == putting_on:
			a = m
		else:
			b = m
	return a


## How far the mask is from the face: 0 = fitted, 1 = held in front or put away.
func mask_lift() -> float:
	return clampf(mask_move() - 1.0, 0.0, 1.0)


## The mask is on the eyes right now (it seals, you see and breathe normally).
func mask_on_face() -> bool:
	return mask_lift() < 0.08


## The hands press the mask against the face: to seat it at the end of putting it
## on, and lightly when they take hold of it.
func mask_press() -> float:
	if mask_worn:
		return sin(PI * clampf((mask_anim_t - 1.14) / 0.26, 0.0, 1.0))
	return 0.5 * sin(PI * clampf((mask_anim_t - 0.36) / 0.14, 0.0, 1.0))


func toggle_fly_mode() -> void:
	fly_mode = not fly_mode
	velocity = Vector3.ZERO
	is_crouching = false
	if Game.instance and Game.instance.hud:
		Game.instance.hud.message("Modo Vuelo ACTIVADO (ñ×3 para salir)" if fly_mode else "Modo Vuelo DESACTIVADO", HUD.GOOD if fly_mode else HUD.INFO)


func _is_ntilde_event(ev: InputEventKey) -> bool:
	return ev.unicode == 0x00F1 or ev.unicode == 0x00D1 or int(ev.keycode) == 0x00D1 or int(ev.keycode) == 0x00F1


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and not dead:
		var kev := event as InputEventKey
		if _is_ntilde_event(kev):
			var now := Time.get_ticks_msec()
			if now - _ntilde_last_ms > 650:
				_ntilde_taps = 0
			_ntilde_taps += 1
			_ntilde_last_ms = now
			if _ntilde_taps >= 3:
				_ntilde_taps = 0
				toggle_fly_mode()
				get_viewport().set_input_as_handled()
		else:
			_ntilde_taps = 0


func _unhandled_input(event: InputEvent) -> void:
	var ui_open := (InventoryUI.instance and InventoryUI.instance.is_open) or (MapView.instance and MapView.instance.is_open) or (DevMenu.instance and DevMenu.instance.is_open)
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not dead and not ui_open:
		var mm := event as InputEventMouseMotion
		var sens := MOUSE_SENS * Settings.mouse_sens
		rotate_y(-mm.relative.x * sens)
		var min_p := LAND_MIN_PITCH if ((on_land or in_base) and not fly_mode) else SWIM_MIN_PITCH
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
	elif event.is_action_pressed("toggle_mask"):
		toggle_mask(not mask_worn, false)
	elif event.is_action_pressed("quick_eat"):
		eat_food("")
	elif event.is_action_pressed("interact"):
		_interact()
	elif event.is_action_pressed("repair"):
		if in_base and Game.instance.base.hull < 100.0:
			Game.instance.base.repair(self)
		elif suit_integrity < 99.5:
			repair_suit()
		elif in_base:
			Game.instance.base.repair(self)
		else:
			Game.instance.hud.message("Traje al 100%. Las reparaciones del casco se hacen dentro del hábitat.", HUD.INFO)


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
			# one last push for the surface, stopping an arm's length short of it, then down
			var v := lerpf(DROWN_RISE, -0.75, smoothstep(DROWN_LIMP - 0.6, DROWN_LIMP + 2.0, sink_t()))
			v = minf(v, maxf((surface_height - head.global_position.y - DROWN_SHORT) * 3.0, -1.2))
			velocity = velocity.lerp(Vector3(0, v, 0), 1.0 - exp(-2.6 * delta))
		else:
			velocity.y -= air_gravity * delta
		move_and_slide()
		return
	var base := Game.instance.base
	in_base = base.is_point_inside(global_position)
	surface_height = Water.wave_height(global_position.x, global_position.z)
	submersion = _compute_submersion(global_position.y, surface_height)
	_water_entry_t += delta
	_fast_entry_lock = maxf(0.0, _fast_entry_lock - delta)
	var input_v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var ui_block := (InventoryUI.instance and InventoryUI.instance.is_open) or (DevMenu.instance and DevMenu.instance.is_open)
	if ui_block:
		input_v = Vector2.ZERO
	if fly_mode:
		on_land = false
		at_surface = false
		is_crouching = false
		_update_crouch_shape(delta)
		_fly_physics(input_v, delta)
		_snow.visible = false
		move_and_slide()
		_update_interact()
		RenderingServer.global_shader_parameter_set("player_pos", global_position)
		RenderingServer.global_shader_parameter_set("water_current", Vector3.ZERO)
		return
	_update_land_state()
	if in_base or on_land:
		env_state = EnvState.IN_BASE if in_base else EnvState.LAND
		at_surface = false
		_walk_physics(input_v, delta)
	else:
		is_crouching = false
		motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		_water_air_physics(input_v, delta)
	_update_crouch_shape(delta)
	_snow.visible = env_state == EnvState.UNDERWATER and not _was_above
	_prev_vy = velocity.y
	move_and_slide()
	# Post-collision high-speed water plunge safeguard: if hitting the seabed or a submerged
	# rock at high speed while under swimmable water, immediately force swimming state
	if not in_base:
		var post_water := surface_height - (global_position.y + BODY_BOTTOM_Y)
		var post_sub := _compute_submersion(global_position.y, surface_height)
		if _prev_vy < -3.2 and (post_water > 0.72 or post_sub > 0.48):
			on_land = false
			is_crouching = false
			_fast_entry_lock = 0.55
			if env_state == EnvState.LAND or env_state == EnvState.AIRBORNE:
				env_state = EnvState.UNDERWATER if post_sub > 0.62 else EnvState.SURFACE
				motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var p := global_position
	p.x = clampf(p.x, -6000.0, 6000.0)   # no wall: open ocean beyond the shelf
	p.z = clampf(p.z, -6000.0, 6000.0)
	if p != global_position:
		global_position = p
	_update_interact()
	RenderingServer.global_shader_parameter_set("player_pos", global_position)
	RenderingServer.global_shader_parameter_set("water_current", water_vel)


func _fly_physics(input_v: Vector2, delta: float) -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	env_state = EnvState.AIRBORNE if submersion < 0.35 else EnvState.UNDERWATER
	var raw_dir := camera.global_transform.basis * Vector3(input_v.x, 0.0, input_v.y)
	var vert := Input.get_axis("swim_down", "swim_up")
	var wish := raw_dir + Vector3.UP * vert
	if wish.length() > 1.0:
		wish = wish.normalized()
	var spd := 28.0 if Input.is_action_pressed("sprint") else 12.0
	velocity = velocity.lerp(wish * spd, 1.0 - exp(-10.0 * delta))
	swim_effort = 0.0
	walk_amt = 0.0
	water_vel = Vector3.ZERO


func _can_stand_up() -> bool:
	var from := global_position + Vector3(0.0, 0.15, 0.0)
	var to := global_position + Vector3(0.0, BODY_TOP_Y + 0.05, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _update_crouch_shape(delta: float) -> void:
	var allow := (on_land or in_base) and not fly_mode
	var want := allow and Input.is_action_pressed("crouch")
	if not want and is_crouching and allow and not _can_stand_up():
		want = true
	is_crouching = want
	crouch_t = move_toward(crouch_t, 1.0 if is_crouching else 0.0, delta * 7.5)
	var s := crouch_t * crouch_t * (3.0 - 2.0 * crouch_t)
	if _capsule and _col_shape:
		var h := lerpf(STAND_HEIGHT, CROUCH_HEIGHT, s)
		# Keep capsule feet pinned at BODY_BOTTOM_Y (-0.80) so crouching never sinks/floats
		var low := BODY_BOTTOM_Y
		# in the galleries of a cave the diver swims stretched out: no legs hang under the
		# head to catch on the floor, and there is room over it for the roof not to touch the
		# eyes; and over the garden of Camaño, to get down to the seahorses
		var flat := way_out > 0.0 or Camano.edge(global_position.x, global_position.z) < 1.5
		_stretched = move_toward(_stretched, 1.0 if flat and not allow else 0.0, delta * 2.5)
		if _stretched > 0.0:
			h = lerpf(h, SWIM_HEIGHT, _stretched)
			low = lerpf(low, EYE_Y - SWIM_HEIGHT * 0.68, _stretched)
		_capsule.height = h
		_col_shape.position.y = low + h * 0.5
	if head:
		head.position.y = lerpf(EYE_Y, CROUCH_EYE_Y, s)


## Standing water depth at the diver (surface minus ground), with hysteresis
## between walking (shallows, beaches, islands) and ocean states.
## Never allows walking underwater when deeply submerged or plunging fast into the sea.
func _compute_submersion(y: float, surf: float) -> float:
	return clampf((surf - (y + BODY_BOTTOM_Y)) / (BODY_TOP_Y - BODY_BOTTOM_Y), 0.0, 1.0)


func _update_land_state() -> void:
	if in_base:
		on_land = false
		return
	var p := global_position
	var ground := Terrain.height_at(p.x, p.z)
	var water := surface_height - ground
	var feet := p.y + BODY_BOTTOM_Y
	var actual_water := surface_height - feet
	var fast_down := velocity.y < -3.2 or _prev_vy < -3.2
	# Any fast plunge into knee/waist+ water immediately locks out land-walking
	if fast_down and (water > 0.72 or actual_water > 0.65 or submersion > 0.42):
		on_land = false
		_fast_entry_lock = 0.55
		return
	if _fast_entry_lock > 0.0 and (water > 0.45 or submersion > 0.30):
		on_land = false
		return
	if on_land:
		# leave land immediately once water reaches waist/chest depth, body is submerged,
		# or the diver steps/jumps off a shore/rock over swimmable water
		if water > SWIM_DEPTH or actual_water > SWIM_DEPTH or submersion > 0.68 or (not is_on_floor() and water > STAND_DEPTH) or (feet > ground + 2.2 and water > 0.55):
			on_land = false
	elif water < STAND_DEPTH and actual_water < STAND_DEPTH and submersion < 0.52 and feet < ground + 0.45 and velocity.y <= 1.5 and (water < 0.25 or not fast_down) and not Input.is_action_pressed("swim_down"):
		on_land = true
		velocity.y = minf(velocity.y, 0.0)


## Walking like a person: gravity, run (uses stamina), crouch (out of water only),
## jump; slower while wading through water. Also used inside the habitat.
func _walk_physics(input_v: Vector2, delta: float) -> void:
	# Hard guard: never walk underwater outside the habitat
	if not in_base and (surface_height - (global_position.y + BODY_BOTTOM_Y) > SWIM_DEPTH or submersion > 0.68):
		on_land = false
		is_crouching = false
		env_state = EnvState.UNDERWATER
		motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		return
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	at_surface = false
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)
	var dir := transform.basis * Vector3(input_v.x, 0, input_v.y)
	dir.y = 0.0
	var moving := input_v.length() > 0.1
	sprinting = Input.is_action_pressed("sprint") and stamina > 2.0 and moving and not in_base and not is_crouching
	var spd := (RUN_SPEED if sprinting else WALK_SPEED) * (1.3 if in_base and Input.is_action_pressed("sprint") and not is_crouching else 1.0)
	spd *= lerpf(1.0, 0.52, crouch_t)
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
		if Input.is_action_just_pressed("swim_up") and not is_crouching:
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
	var q := PhysicsRayQueryParameters3D.create(from, to, 4 | ResourceNode.GRAB)
	q.exclude = [get_rid()]
	q.hit_from_inside = true         # with his nose on it
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var col = hit.get("collider")
		# never through a rock
		if col != null and col.has_method("harvest") and space.intersect_ray(PhysicsRayQueryParameters3D.create(from, hit["position"], 1)).is_empty():
			interact_target = col
	if interact_target == null:
		interact_target = _at_hand(from, (to - from).normalized(), space)


## What there is to eat is small, and swimming nobody holds a steady aim: a few degrees off
## the middle of the view will do, the nearest to it first.
func _at_hand(from: Vector3, ahead: Vector3, space: PhysicsDirectSpaceState3D) -> SeaFood:
	if _hand_reach == null:
		_hand_reach = PhysicsShapeQueryParameters3D.new()
		_hand_reach.shape = SphereShape3D.new()
		(_hand_reach.shape as SphereShape3D).radius = 1.6
		_hand_reach.collision_mask = ResourceNode.GRAB
	_hand_reach.transform = Transform3D(Basis(), from + ahead * 1.6)
	var best: SeaFood = null
	var off := 0.15                  # tangent of the angle: some 8 degrees
	for hit in space.intersect_shape(_hand_reach, 24):
		var it := hit["collider"] as SeaFood
		if it == null:
			continue
		var at := it.middle()
		var along := (at - from).dot(ahead)
		var o := (at - from - ahead * along).length() / maxf(along, 0.3)
		if o < off and space.intersect_ray(PhysicsRayQueryParameters3D.create(from, at, 1)).is_empty():
			off = o
			best = it
	return best


func _interact() -> void:
	if interact_target != null and is_instance_valid(interact_target):
		var before := inventory.duplicate()
		interact_target.harvest(self)
		Audio.play("harvest", -6.0, 0.08)
		arms.grab()
		if on_land or in_base:
			body.one_shot("pick_up", 0.7, 4.2, 1.7)
		var names := {
			"titanium": "Titanio", "copper": "Cobre", "quartz": "Cuarzo",
			"sea_lettuce": "Alga Comestible", "edible_clam": "Ostra Perlera", "green_urchin": "Erizo Verde", "slipper_lobster": "Langostino",
		}
		for k in inventory:
			var got := int(inventory[k]) - int(before.get(k, 0))
			if got > 0:
				var tip := "Q para comer · Tab inventario" if FOOD_ITEMS.has(k) else "Tab inventario"
				Game.instance.hud.message("+%d %s  (total %d · %s)" % [got, names.get(k, k), int(inventory[k]), tip], HUD.GOOD)


func _process(delta: float) -> void:
	_shine(delta)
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
	_update_choke(delta)
	if dead:
		dying += delta
	if sinking:
		# the eyes find the light and stay on it; then the head lolls and the body goes under it
		var t := sink_t()
		_pitch = lerpf(_pitch, DROWN_LOOK + 0.12 * smoothstep(DROWN_LIMP, DROWN_LIMP + 3.0, t),
				1.0 - exp(-(3.2 if drowning else 0.8) * smoothstep(0.0, 0.7, dying) * delta))
		head.rotation.z += 0.26 * smoothstep(DROWN_LIMP + 0.1, DROWN_LIMP + 3.4, t) + 0.02 * sin(dying * 1.1)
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
	if _spasm > 0.0:
		head.rotation.x -= 0.075 * _spasm
		head.rotation.z += 0.03 * _spasm * sin(_spasm_t * 40.0)
		sy -= 0.03 * _spasm
	mask_anim_t += delta
	if on_land or in_base:
		bob = -absf(sin(walk_phase)) * 0.055 * walk_amt * lerpf(1.0, 0.55, crouch_t)
		sx += sin(walk_phase) * 0.025 * walk_amt * lerpf(1.0, 0.55, crouch_t)
		if not fly_mode and _pitch < LAND_MIN_PITCH:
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

	# The mask comes off by itself only once per dive, when you have walked out of
	# the sea. The rest is up to the player: put back on ashore it stays on, going
	# into the water never takes it off, and it never goes back on by itself.
	if mask_worn and not on_land and not in_base and not fly_mode and submersion > 0.5:
		_mask_swim_t += delta   # a wave that lifts you off the beach is not a dive
		if _mask_swim_t > MASK_DIVE_TIME:
			_mask_dived = true
	else:
		_mask_swim_t = 0.0
	if on_land and not in_base and submersion < 0.08:
		_dry_land_t += delta
		if _dry_land_t > MASK_DRY_TIME and _mask_dived and not arms.watch_open and not arms.hand_busy():
			toggle_mask(false, true)
	else:
		_dry_land_t = 0.0
	# the seal lets go / the mask is seated
	var lift := mask_lift()
	if _mask_lift_was < 0.02 and lift >= 0.02 and not mask_worn:
		Audio.play("mask_off", -7.0, 0.05)
		if not head_above and not base_air:
			_breath.restart()   # the air inside the mask escapes
			Audio.play("bubbles", -12.0, 0.1)
	elif _mask_lift_was >= 0.02 and lift < 0.02 and mask_worn:
		Audio.play("mask_on", -8.0, 0.05)
	_mask_lift_was = lift

	var submerged_no_mask := not head_above and not base_air and not mask_on_face() and not fly_mode
	if fly_mode:
		oxygen = minf(o2_cap, oxygen + 50.0 * delta)
		stamina = minf(100.0, stamina + 40.0 * delta)
	elif head_above or base_air:
		oxygen = minf(o2_cap, oxygen + 36.0 * delta)
	else:
		# Suit damage & missing mask both penalize underwater endurance sharply
		var suit_leak := lerpf(1.60, 1.0, clampf(suit_integrity / 100.0, 0.0, 1.0))
		var mask_pen := 1.0 if mask_on_face() else 3.2
		var use := (1.0 + (0.9 if sprinting else 0.0)) * (1.0 + (depth / 300.0) * depth_o2_factor()) * suit_leak * mask_pen
		oxygen = maxf(0.0, oxygen - use * delta)
		var prev_b := _breath_t
		_breath_t -= delta
		if prev_b > 1.5 and _breath_t <= 1.5:
			Audio.play("inhale", -15.0, 0.05)
		if _breath_t <= 0.0:
			_breath_t = 3.5 + randf_range(-0.3, 0.5)
			_breath.restart()
			Audio.play("bubbles", -9.0, 0.08)

	# Clean mask-fogging state machine:
	# - _mask_needs_clear is ONLY armed while the mask glass itself is submerged underwater
	# - When head rises above water, it fogs/drips ONCE and clears _mask_needs_clear
	# - If head was already above water and mask is clear, stepping onto land NEVER re-fogs!
	if not head_above and not in_base and mask_worn and _under_t > 0.20:
		_mask_needs_clear = true
	if head_above != _was_above:
		# seen from below, the surface must not be painted over the bubbles in front of it
		for p in [_breath, _last_air, _snow]:
			((p.draw_pass_1 as QuadMesh).material as StandardMaterial3D).render_priority = 0 if head_above else 1
	if head_above != _was_above and not in_base:
		if _water_entry_t > 0.35:
			Audio.play("splash", -6.0 if head_above else -9.0, 0.1)
		if head_above and _mask_needs_clear and mask_worn:
			_mask_needs_clear = false
			_surfaced(_under_t > 0.9)
	_under_t = 0.0 if head_above else _under_t + delta
	_was_above = head_above

	if _gasp_left > 0:
		_gasp_timer -= delta
		if _gasp_timer <= 0.0:
			_gasp_left -= 1
			_gasp_timer = 1.5
			Audio.play("inhale", -6.0, 0.08)
	if not fly_mode:
		if submerged_no_mask:
			hazards.append("SIN MÁSCARA [G] — O₂ Y ENERGÍA BAJAN RÁPIDO")
		if oxygen < o2_cap * 0.25 and not head_above and not base_air:
			_alarm_t -= delta
			if _alarm_t <= 0.0:
				_alarm_t = 1.6 if oxygen > 0.0 else 0.9
				Audio.play("alarm", -10.0, 0.0)
		if oxygen <= 0.0:
			hazards.append("SIN OXÍGENO")
			take_damage(10.0 * delta, DROWNED, false)
		elif oxygen < o2_cap * 0.25:
			hazards.append("OXÍGENO BAJO")
		# in a cave what counts is the air it takes to get out of it
		if way_out > 0.0 and oxygen > 0.0 and not head_above:
			var need := (way_out / CAVE_PACE + 5.0) * (1.0 + (depth / 300.0) * depth_o2_factor()) * (1.0 if mask_on_face() else 3.2)
			if oxygen < need * 1.25:
				hazards.append("VUELVE YA — LA SALIDA ESTÁ A %d m" % roundi(way_out))
				if oxygen > o2_cap * 0.25:
					_alarm_t -= delta
					if _alarm_t <= 0.0:
						_alarm_t = 2.4
						Audio.play("alarm", -13.0, 0.0)

		# Stamina: severe underwater drain without mask; slower recovery when hungry
		if submerged_no_mask:
			var sdrain := 32.0 if sprinting else 14.5
			stamina = maxf(0.0, stamina - sdrain * delta)
		elif sprinting:
			stamina = maxf(0.0, stamina - 20.0 * delta)
		else:
			var rec := 12.0 if hunger > 25.0 else 5.5
			stamina = minf(100.0, stamina + rec * delta)

		# Hunger drains steadily over time (eat ocean food with Q or Inventory to recover hunger & health!)
		var h_rate := 0.65 if sprinting else (0.44 if swim_effort > 0.2 or walk_amt > 0.2 else 0.28)
		hunger = maxf(0.0, hunger - h_rate * delta)
		if hunger <= 0.0:
			hazards.append("INANICIÓN — COME ALGO DEL OCÉANO")
			take_damage(2.0 * delta, "Moriste de hambre", false)
		elif hunger < 25.0:
			hazards.append("HAMBRE (Q PARA COMER)")

		if suit_integrity < 50.0:
			hazards.append("TRAJE DAÑADO (%d%%) — REPARA [R / Tab]" % int(suit_integrity))

		# open ocean past the shelf
		var out := Terrain.outside_amount(global_position.x, global_position.z)
		if out > 0.0:
			hazards.append("MAR ABIERTO — REGRESA")
			take_damage((0.8 + out * 0.015) * delta, "Te perdiste en mar abierto", false)
			if not _warned_open:
				_warned_open = true
				Game.instance.hud.message("Te alejaste del archipiélago: en mar abierto pierdes salud. Regresa hacia las islas.", HUD.DANGER)
		elif out < -10.0:
			_warned_open = false

		var crush := effective_crush_depth()
		if depth > crush and not in_base:
			hazards.append("PROFUNDIDAD APLASTANTE")
			take_damage((3.5 + (depth - crush) * 0.22) * delta, "Te aplastó la presión del abismo", false)
		elif depth > crush - 20.0 and not in_base:
			hazards.append("CERCA DEL LÍMITE DE PRESIÓN")

		for v in Game.instance.vents:
			var top: Vector3 = v
			var rel := global_position - top
			var horiz := Vector2(rel.x, rel.z).length()
			if (rel.length() < 4.0) or (horiz < 2.2 and rel.y > 0.0 and rel.y < 14.0):
				hazards.append("QUEMADURA TÉRMICA")
				take_damage(22.0 * delta, "Te abrasó una fumarola hidrotermal", false)
				break
	# NO automatic health regeneration: player must eat ocean food to heal!


## Out of air: the heart pounds and the chest jerks for a breath, more and more, and
## at the very end both slow down. HUD, DiverArms and Audio follow `choke` and `heart`.
func _update_choke(delta: float) -> void:
	var out := not dead and oxygen <= 0.0 and submersion > 0.6 and not in_base and not fly_mode
	if not out and not dead:
		_air_health = maxf(health, 1.0)
	if not dead:
		choke = move_toward(choke, clampf(1.0 - health / _air_health, 0.02, 1.0) if out else 0.0, delta * (3.0 if out else 0.8))
	heart *= exp(-5.0 * delta)
	_spasm = maxf(0.0, _spasm - delta * 3.6)
	Audio.muffle(maxf(choke * 0.55, smoothstep(0.6, DROWN_BLACK, sink_t()) if sinking else 0.0))
	if choke <= 0.0 or (dead and (not drowning or dying > DROWN_BLACK - 0.9)):
		return
	_heart_t -= delta
	if _heart_t <= 0.0:
		_heart_t = lerpf(0.72, 0.5, smoothstep(0.0, 0.6, choke)) + 0.3 * smoothstep(0.75, 1.0, choke) + 0.22 * maxf(dying, 0.0)
		heart = 1.0
		Audio.play("heartbeat", lerpf(-12.0, -1.0, smoothstep(0.0, 0.5, choke)) - 1.6 * maxf(dying, 0.0), 0.02)
	_spasm_t -= delta
	if _spasm_t <= 0.0 and not dead:
		_spasm_t = lerpf(2.3, 0.95, choke) * randf_range(0.85, 1.15)
		_spasm = lerpf(0.35, 1.0, choke)
		_breath.restart()   # a little of what is left gets away each time
		Audio.play("bubbles", -13.0, 0.2)


## How much of the sight is gone (0 .. 1: black), from the edges in.
func sight_lost() -> float:
	if not dead:
		return 0.5 * smoothstep(0.1, 1.0, choke) + 0.07 * heart * choke
	if not sinking:
		return smoothstep(2.0, 4.4, dying)
	# it clears a little for the light, and then it goes for good
	var before := (0.5 - 0.22 * smoothstep(0.2, 1.6, dying)) if drowning else 0.0
	return lerpf(before, 1.0, smoothstep(DROWN_LIMP + 0.3, DROWN_BLACK, sink_t())) + 0.05 * heart


## Where the scene of a death in the water is (DROWN_*, s): drowning plays all of it,
## any other death starts where the hands let go.
func sink_t() -> float:
	return dying if drowning else dying + DROWN_LIMP - 0.5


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
		var eye := body.global_transform * body.eye_local()
		var from := head.global_position
		var q := PhysicsRayQueryParameters3D.create(from, eye + (eye - from).normalized() * 0.2, 1 | 2)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():   # uphill the ground is nearer than the clip thinks
			eye = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.2
		off = off.lerp(head.global_transform.affine_inverse() * eye, body.cam_follow)
	camera.position = off
	body.third_person = view_t > 0.35


## The head just broke the surface after a dive: water sheets and drips down
## the mask glass, plus a breath gasp & hand wipe after a longer dive.
func _surfaced(full_breath := true) -> void:
	if mask_worn and Game.instance and Game.instance.hud:
		Game.instance.hud.splash_mask(1.0)
	if not full_breath:
		return
	surfacing_t = 0.0
	if arms:
		arms.wipe_gesture()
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
		dying = 0.0
		drowning = cause == DROWNED
		sinking = env_state == EnvState.UNDERWATER or env_state == EnvState.SURFACE
		builder.set_active(false)
		if drowning:
			_last_air.restart()
			_spasm = 1.0
			_heart_t = 0.5
		Audio.play("drown" if drowning else "death", -2.0, 0.0)
		died.emit(cause)


func add_item(kind: String, n: int) -> void:
	inventory[kind] = int(inventory.get(kind, 0)) + n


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
	hunger = 100.0
	suit_integrity = 100.0
	oxygen = max_oxygen()
	stamina = 100.0
	mask_worn = true
	mask_anim_t = 99.0
	_mask_needs_clear = false
	_mask_dived = false
	_mask_swim_t = 0.0
	_mask_lift_was = 0.0
	is_crouching = false
	crouch_t = 0.0
	velocity = Vector3.ZERO
	global_position = pos
	dead = false
	dying = -1.0
	drowning = false
	sinking = false
	choke = 0.0
	_spasm = 0.0
	_pitch = 0.0
	on_land = false
	env_state = EnvState.UNDERWATER
	air_time = 0.0
	_water_entry_t = 99.0
	_fast_entry_lock = 0.0
	_since_damage = 99.0
