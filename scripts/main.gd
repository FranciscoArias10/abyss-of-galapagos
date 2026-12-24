class_name Game
extends Node3D
## Abyss of Galápagos — game bootstrap. Builds the world procedurally,
## drives the depth-based underwater atmosphere and handles death/respawn.
##
## Test flags (after `--` on the command line):
##   --pos=x,y,z  --look=yaw_deg,pitch_deg  --give  --testbase  --inside
##   --wraith (puts a wraith near the diver)  --build=N (build mode, piece N)
##   --noflash  --nohelp  --frames=N  --shot=C:/path.png  --quit=N  --log
##   --maskt=T [--maskon] (holds the mask take-off / put-on gesture at T s)
##   --press=action@T[-T2],... presses input actions at T seconds of play (until
##   T2, or one tap) and prints every change of the mask; run Godot with
##   --fixed-fps 60 so --shots=F frames fall at exact times
##   --gputime (prints the GPU/CPU render time, the script time (every
##   _process) and the physics step time averaged over the last 120 frames
##   before --frames; the FPS counter is capped when the window is in
##   the background, the measured render time is not)
##   --spin=deg_per_s turns the view and --drift=m_per_s moves the hovering
##   camera along it (with --hover), --shots=F1,F2,... saves <shot>_F.png at
##   those frames too: checks that nothing pops or vanishes while you move
##   --visit=moray_green[,N] [--from=2.0 | --from=3.0,0.6,4,9]: the diver is in front of the door of the Nth of them
##     from the start, that many metres off (or comes from 3 m to 0.6 m between seconds 4 and 9), looking at it;
##     --around=DEG: from that side of the door
##   --track=sea_lion (any of SeaCreature.KINDS, ReefFish.KINDS or Moray.KINDS, iguana or wraith) keeps the nearest one in view and
##   prints how far it is every second; a kind of FishSchool: fish --which=N of the nearest school,
##   from --beside=x,y,z metres off (along the axes of the world)
##   --site=cave_gruta[,N] --dive=far (or all) swims through a cave by itself and
##   says where it got stuck (tools/cave_pilot.gd)
##   --scatter=S: at second S the diver has opened something to eat, as far as the fish know
##   --hitch=MS prints every frame slower than that; --fauna_check
##   [--fauna_at=x,z] counts the swimmers' steps through a rock face

static var instance: Game

const SPAWN := Vector3(0.0, -1.0, 4.0)

var player: Player
var base: Base
var hud: HUD
var menu: GameMenu
var inventory_ui: InventoryUI
var dev_menu: DevMenu
var env: Environment
var sun: DirectionalLight3D
var water_mat: ShaderMaterial
var water_node: MeshInstance3D
var god_rays: GodRays
var _gpu_ms := 0.0
var _cpu_ms := 0.0
var _gpu_n := 0
var _script_ms := 0.0
var _script_last := 0.0
var _script_t0 := 0
var _phys_ms := 0.0
var _ray_fade := 0.0
var _cave_eyes := 0.0    # ...and how used to it the eyes are
var _air := 0.0                 # how much the eyes see of the daylight out of the water
var _cave_in := 0.0      # how deep in the dark of a cave the camera is, 0 .. 1
var _cave_t := 0.0
var _sealed := false             # see _seal
var _cave_told := ""             # the cave whose warning has been given
var _cave_tex: Texture3D         # the light grid the shaders have (cave.gdshaderinc)
var caves: Caves
var terrain: Terrain
var far_sea_mat: ShaderMaterial
var _max_dt := 0.0
var vents: Array[Vector3] = []
var vent_lights: Array[OmniLight3D] = []
var wraiths: Array[VentWraith] = []
var rng := RandomNumberGenerator.new()
var args := {}
var _frame := 0
var _t := 0.0
var _resource_root: Node3D
var beacon_light: OmniLight3D
# day / night: hours 0..24. A day lasts DAY_SECONDS of play, the night runs faster
const DAY_SECONDS := 1200.0
const NIGHT_SPEED := 2.0
var time_of_day := 9.0
var sky_mat: ShaderMaterial
var sun_dir := Vector3.UP       # towards the sun
var moon_dir := Vector3.DOWN
var daylight := 1.0             # 0 night .. 1 full day
var _fish_clock := Vector3.ZERO  # seconds of the fish of the day and of those of the night, and how dark it is
var _light_energy := 1.3        # sun / moon light before depth attenuation


func _init() -> void:
	instance = self


func _ready() -> void:
	instance = self
	# back from the main menu: what the game before this one left in the classes
	for c: Script in [Caves, Formations, WorldDecor, SeaFood, ReefLife, FarOff]:
		c.call("forget")
	rng.seed = 20261213
	_parse_args()
	setup_input()
	var t0 := Time.get_ticks_msec()
	_build_environment()
	_resource_root = Node3D.new()
	_resource_root.name = "Resources"
	add_child(_resource_root)
	terrain = Terrain.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.build()
	caves = Caves.new()
	caves.name = "Caves"
	add_child(caves)
	var camano := Camano.new()
	camano.name = "Camano"
	add_child(camano)
	for w: Array in Formations.WILD:
		Seabed.info(w[0])   # loaded now, not in the frame the diver comes near one
		Formations.vault_light(w[0])
	_build_surface()
	WorldDecor.populate(self, rng)
	_spawn_resources()
	base = Base.new()
	base.name = "Base"
	add_child(base)
	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.global_position = SPAWN
	player.died.connect(_on_player_died)
	_spawn_wraiths()
	hud = HUD.new()
	hud.name = "HUD"
	add_child(hud)
	print("[Game] world built in %d ms" % (Time.get_ticks_msec() - t0))
	hud.message("Baliza de emergencia activa. Busca titanio en el arrecife.", HUD.INFO)
	var audio := Audio.new()
	audio.name = "Audio"
	add_child(audio)
	var map := MapView.new()
	map.name = "Map"
	add_child(map)
	inventory_ui = InventoryUI.new()
	inventory_ui.name = "InventoryUI"
	add_child(inventory_ui)
	dev_menu = DevMenu.new()
	dev_menu.name = "DevMenu"
	add_child(dev_menu)
	menu = GameMenu.new()
	menu.name = "Menu"
	add_child(menu)
	Settings.load_settings()
	Settings.apply()
	_apply_test_args()
	# start menu on a normal launch (test runs skip it unless --menu=start)
	var want: String = args.get("menu", "start" if args.is_empty() else "")
	if args.has("nomenu"):
		want = ""
	if want == "start" and GameMenu.show_start:
		menu.open_start()
	else:
		Audio.music("music_ambient", 3.0)
	if want == "start" and GameMenu.show_start:
		pass
	elif want == "pause":
		menu.open_pause.call_deferred()
	elif want == "settings":
		menu.open_start()
		menu._show_settings(true)
	if args.has("map"):
		map.open.call_deferred()
	if args.has("inv"):
		var tab := int(args.get("invtab", "0"))
		inventory_ui.open.call_deferred(tab)
		if args.has("invsel"):   # with this card selected
			inventory_ui._select.call_deferred(args["invsel"])
	if args.has("dev"):
		dev_menu.open.call_deferred()
	if args.has("wet"):
		hud.splash_mask(float(args["wet"]))
	if args.has("hover"):   # test: hold the camera still (e.g. above the water)
		player.set_physics_process(false)
		player.set_process_unhandled_input(false)   # and ignore the real mouse
	if args.has("nomouse"):   # test: moving shots the real mouse cannot turn
		player.set_process_unhandled_input(false)
	if args.has("watch"):
		player.arms.set_watch(true)
	if args.has("fly"):     # test: start in fly mode (its HUD badge shows)
		player.toggle_fly_mode()
	if args.has("tp"):      # test: start in the third-person view
		player.third_person = true
	if args.has("oxygen"):  # test: --oxygen=0 starts out of air
		player.oxygen = float(args["oxygen"])
	if args.has("health"):
		player.health = float(args["health"])
	if args.has("hunger"):
		player.hunger = float(args["hunger"])
	if args.has("mask"):
		player.mask_tier = int(args["mask"])   # 0 to 2: the mask you wear
	if args.has("fov"):
		Settings.fov = float(args["fov"])      # only for this run
	if args.has("outfit"):
		# --outfit=shorts,gloves : wear exactly these items (wardrobe test)
		var ch := player.body.character
		for slot in ch.worn.keys():
			ch.take_off(slot)
		for id in String(args["outfit"]).split(","):
			ch.wear(id)

# ------------------------------------------------------------------ input

static func setup_input() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"swim_up": [KEY_SPACE], "swim_down": [KEY_CTRL, KEY_C], "crouch": [KEY_CTRL, KEY_C], "sprint": [KEY_SHIFT],
		"interact": [KEY_E], "flashlight": [KEY_F], "toggle_mask": [KEY_G], "quick_eat": [KEY_Q], "build_mode": [KEY_B],
		"deconstruct": [KEY_X], "repair": [KEY_R], "help": [KEY_H], "dev_menu": [KEY_F9], "release_mouse": [KEY_ESCAPE],
		"piece_1": [KEY_1], "piece_2": [KEY_2], "piece_3": [KEY_3],
		"piece_4": [KEY_4], "piece_5": [KEY_5], "piece_6": [KEY_6],
	}
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("place"):
		InputMap.add_action("place")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("place", mb)


# ------------------------------------------------------------------ world

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.25, 0.32)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.45, 0.55)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.03, 0.34, 0.44)
	env.fog_light_energy = 1.05
	env.fog_density = 0.024
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 1.05
	env.glow_strength = 1.12
	env.glow_bloom = 0.14
	env.glow_hdr_threshold = 1.18
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.75)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.80)
	env.set_glow_level(4, 0.45)
	env.set_glow_level(5, 0.20)
	env.ssao_enabled = false
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.0
	env.ssao_power = 1.6
	env.volumetric_fog_enabled = false
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.02
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.18
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62, 25, 0)
	sun.light_color = Color(0.75, 0.95, 1.0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.light_volumetric_fog_energy = 1.6
	sun.shadow_blur = 2.6
	sun.light_angular_distance = 2.0
	sun.directional_shadow_split_1 = 0.24
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	add_child(sun)


func _build_surface() -> void:
	var water := MeshInstance3D.new()
	water.name = "SeaPatch"
	water_node = water
	call_deferred("_build_far_sea")
	water.mesh = _sea_patch_mesh(330.0)
	water.extra_cull_margin = 4.0
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://shaders/water_surface.gdshader")
	water_mat.set_shader_parameter("normal_map", load("res://assets/textures/water/water_normal.png"))
	water_mat.set_shader_parameter("foam_map", load("res://assets/textures/water/water_foam.png"))
	water.material_override = water_mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	god_rays = GodRays.new()
	god_rays.name = "GodRays"
	add_child(god_rays)
	god_rays.build()
	# emergency beacon buoy at the spawn
	var beacon := MeshInstance3D.new()
	beacon.mesh = AssetFactory.get_mesh("beacon", func(): return AssetFactory.beacon_mesh())
	beacon.position = Vector3(0, 0, 0)
	add_child(beacon)
	var bl := OmniLight3D.new()
	bl.light_color = Color(1, 0.15, 0.1)
	bl.omni_range = 25.0
	bl.light_energy = 2.0
	bl.position = Vector3(0, 2.6, 0)
	bl.name = "BeaconLight"
	beacon.add_child(bl)
	beacon_light = bl


## Wave patch around the diver: rings growing geometrically from ~20 cm
## spacing under the camera to a few metres at the rim, so short waves stay
## smooth nearby without millions of vertices.
static func _sea_patch_mesh(radius: float) -> ArrayMesh:
	var seg := 112
	var rings: Array[float] = [0.0]
	var r := 0.6
	while r < radius:
		rings.append(r)
		r *= 1.0 + TAU / seg
	rings.append(radius)
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	for i in range(1, rings.size()):
		for s in seg:
			var a := TAU * s / seg
			verts.append(Vector3(cos(a) * rings[i], 0.0, sin(a) * rings[i]))
	for s in seg:   # centre fan
		idx.append_array([0, 1 + s, 1 + (s + 1) % seg])
	for i in range(1, rings.size() - 1):
		var b0 := 1 + (i - 1) * seg
		var b1 := 1 + i * seg
		for s in seg:
			var s1 := (s + 1) % seg
			idx.append_array([b0 + s, b1 + s, b0 + s1, b0 + s1, b1 + s, b1 + s1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var nrm := PackedVector3Array()
	nrm.resize(verts.size())
	nrm.fill(Vector3.UP)
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## Flat sea out to the horizon around the moving wave patch (which fades its
## waves to zero at its rim); the shader cuts a hole where the near patch is.
func _build_far_sea() -> void:
	var far := MeshInstance3D.new()
	far.name = "FarSea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(16000, 16000)
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	far.mesh = pm
	var m := water_mat.duplicate() as ShaderMaterial
	m.set_shader_parameter("far_plane", true)
	far.material_override = m
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far)
	far_sea_mat = m


func _spawn_resources() -> void:
	# guaranteed starter deposits (what there is to eat grows everywhere: SeaFood)
	for i in 14:
		_spawn_resource("titanium", "near")
	for i in 5:
		_spawn_resource("quartz", "near")
	for i in 3:
		_spawn_resource("copper", "near")
	for i in 45:
		_spawn_resource("titanium", "any")
	for i in 30:
		_spawn_resource("copper", "vents")
	for i in 25:
		_spawn_resource("quartz", "deep")
	# every island has deposits along its coast
	for i in 45:
		_spawn_resource("titanium", "island")
	for i in 25:
		_spawn_resource("copper", "island")
	for i in 18:
		_spawn_resource("quartz", "island")


func _spawn_resource(kind: String, region: String) -> void:
	var p := Vector2.ZERO
	for attempt in 40:
		match region:
			"near":
				var a := rng.randf() * TAU
				p = Vector2(cos(a), sin(a)) * rng.randf_range(8.0, 45.0)
				if Terrain.height_at(p.x, p.y) > -3.0:
					continue
			"island":
				var isl: Array = Terrain.meta["islands"]
				var spots: Array = isl[rng.randi() % isl.size()]["spots"]
				if spots.is_empty():
					continue
				var s: Array = spots[rng.randi() % spots.size()]
				p = Vector2(s[0], s[1]) + Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30))
				var hh := Terrain.height_at(p.x, p.y)
				if hh > -3.0 or hh < -60.0:
					continue
			"vents":
				var a := rng.randf() * TAU
				p = Terrain.VENT_CENTER + Vector2(cos(a), sin(a)) * rng.randf_range(6.0, 60.0)
			"deep":
				p = Vector2(rng.randf_range(-450, 450), rng.randf_range(-450, 450))
				if Terrain.height_at(p.x, p.y) > -55.0:
					continue
			_:
				p = Vector2(rng.randf_range(-250, 250), rng.randf_range(-250, 250))
				var ha := Terrain.height_at(p.x, p.y)
				if ha < -120.0 or ha > -3.0:
					continue
		if Terrain.normal_at(p.x, p.y).y > 0.55 and (_frame < 10 or Seabed.clear_of_rocks(p, 0.6)):
			break
	var n := ResourceNode.new()
	n.setup(kind, rng.randi_range(0, 3), rng)
	var h := Terrain.height_at(p.x, p.y)
	n.position = Vector3(p.x, h, p.y)   # WorldDecor settles it between the rocks as its chunk fills
	n.rotation.y = rng.randf() * TAU
	n.set_meta("region", region)
	_resource_root.add_child(n)


## An outcrop at a place already chosen (WorldDecor, in the caves): it grows back there.
func place_ore(kind: String, at: Transform3D, amount := 0) -> void:
	var n := ResourceNode.new()
	n.setup(kind, rng.randi_range(0, 3), rng)
	if amount > 0:
		n.amount = amount
	n.transform = at
	n.settled = true
	n.set_meta("region", "cave")
	_resource_root.add_child(n)


func free_of_ore(p: Vector3, r: float) -> bool:
	for n in get_tree().get_nodes_in_group("harvestable"):
		if (n as Node3D).global_position.distance_to(p) < r:
			return false
	return true


func on_resource_harvested(node: ResourceNode) -> void:
	var kind := node.kind
	var region: String = node.get_meta("region", "any")
	if region == "cave":
		var at := node.transform
		var amount := node.amount
		get_tree().create_timer(150.0).timeout.connect(func(): place_ore(kind, at, amount))
		return
	get_tree().create_timer(150.0).timeout.connect(func(): _spawn_resource(kind, region))


func _spawn_wraiths() -> void:
	# deep water near the dive site, the vent field and the trench
	# never right on top of the dive start: a ring 170-320 m out, in deep water
	var deep := Vector2(200, 0)
	for i in 60:
		var a := rng.randf() * TAU
		var q := Vector2(cos(a), sin(a)) * rng.randf_range(170.0, 320.0)
		if Terrain.height_at(q.x, q.y) < -45.0:
			deep = q
			break
	var v := Terrain.VENT_CENTER
	var tr := Terrain.TRENCH
	var homes := [
		[Vector3(deep.x, maxf(-40.0, Terrain.height_at(deep.x, deep.y) + 12.0), deep.y), 70.0],
		[Vector3(v.x, Terrain.height_at(v.x, v.y) + 15.0, v.y), 55.0],
		[Vector3(tr.x, Terrain.height_at(tr.x, tr.y) + 40.0, tr.y), 60.0],
	]
	for i in homes.size():
		var w := VentWraith.new()
		w.name = "VentWraith%d" % i
		w.setup(homes[i][0], 9000 + i, homes[i][1])
		w.debug_log = args.has("log")
		add_child(w)
		wraiths.append(w)


# ------------------------------------------------------------------ loop

func _process(delta: float) -> void:
	_t += delta
	FarOff.tick(delta)
	_max_dt = maxf(_max_dt, delta)
	if floori(SeaFood.clock) != floori(SeaFood.clock + delta) and player:
		SeaFood.tend(get_tree(), player.global_position)
	SeaFood.clock += delta
	if _frame == 150:
		_max_dt = 0.0
		terrain.worst_chunk_ms = 0.0   # ignore start-up (shader compilation)
		WorldDecor.worst_slice_ms = 0.0
	if args.has("trace") and player and _frame % maxi(int(args["trace"]), 1) == 0:
		print("[Test] frame %d pos %s" % [_frame, player.global_position])
	if args.has("fauna_check") and player and _frame > 20:
		_fauna_check()
	if _watched and args.has("log") and _frame % 60 == 0:
		print("[Test] school at %.1f s: %s" % [_t, _watched.doing(player.global_position)])
	if args.has("life_check") and player and _frame > 40:
		if _life == null:
			_life = FaunaTest.new(args.has("log"), args.get("life_trace", ""))
		_life.watch(self, delta)
		if _frame == int(args.get("frames", "0")) - 3:
			_life.report()
	if args.has("solid_check") and player and _frame == int(args.get("frames", "0")) - 3:
		_solid_check()
	if args.has("hitch") and player and _frame > 150 and delta * 1000.0 > float(args["hitch"]):
		# test: --hitch=MS prints every frame slower than that, with where the diver is
		var by := Caves.near(player.global_position, 230.0)
		print("[Test] hitch frame %d: %.1f ms at %s, %d chunks%s" % [_frame, delta * 1000.0, player.global_position.snappedf(0.1), terrain.loaded_chunk_count(),
				"" if by.is_empty() else ", %s %s at %.0f m, %.1f ms" % [by["name"], ["out", "asked", "coming", "here"][by["state"]], Caves.distance_to(by, player.global_position), caves.last_ms]])
	if args.has("hover") and player:       # its physics, which are off, tell the shaders where the diver is
		RenderingServer.global_shader_parameter_set("player_pos", player.global_position)
	if (args.has("spin") or args.has("drift")) and player and _frame > 30:
		# test: a moving view (turn and glide) without the real mouse or keys
		player.set_look(player.rotation.y + deg_to_rad(float(args.get("spin", "0"))) * delta, player._pitch)
		var fwd := -player.global_transform.basis.z
		player.global_position += Vector3(fwd.x, 0.0, fwd.z).normalized() * float(args.get("drift", "0")) * delta
	if args.has("shots") and args.has("shot") and str(_frame) in (args["shots"] as String).split(","):
		var path: String = (args["shot"] as String).get_basename() + "_%d.png" % _frame
		get_viewport().get_texture().get_image().save_png(path)
		print("[Test] screenshot saved: ", path)
	if args.has("tour") and _frame > 150 and _frame % 20 == 0 and player:
		# stress test: cross the archipelago at ~ 2 chunks per second
		player.global_position = Vector3(player.global_position.x + 7.0, -6.0, player.global_position.z + 4.0)
	_frame += 1
	if water_mat:
		water_mat.set_shader_parameter("wave_time", Water.time())
		_mark_afloat()
	if far_sea_mat:
		far_sea_mat.set_shader_parameter("wave_time", Water.time())
	if water_node and player:
		# the surface follows the diver (snapped so its far vertices don't shimmer)
		water_node.global_position.x = snappedf(player.global_position.x, 0.5)
		water_node.global_position.z = snappedf(player.global_position.z, 0.5)
	if args.has("swim") and not Input.is_action_pressed("move_forward"):
		Input.action_press("move_forward")   # test: keep swimming even without window focus
	if args.has("swimback") and not Input.is_action_pressed("move_back"):
		Input.action_press("move_back")      # test: swim backward
	if args.has("press") and player:
		_press_test()
	if args.has("scatter") and player and _t >= float(args["scatter"]) and not ReefLife.fresh(player.global_position, 60.0):
		var cam := player.camera.global_transform
		ReefLife.scatter(cam.origin - cam.basis.z * 0.5 + Vector3.DOWN * 0.35)
	if args.has("track") and player and _frame > 30 and FishSchool.HABITS.has(args["track"]):
		_follow_school(delta)
	elif args.has("track") and player and _frame > 30:
		var c: Node3D = null
		var all: Array = wraiths if args["track"] == "wraith" else (get_tree().get_nodes_in_group("sea_creatures") + get_tree().get_nodes_in_group("reef_fish") + get_tree().get_nodes_in_group("dwellers")).filter(func(s: Node3D) -> bool: return s.get("kind") == args["track"])
		var awake := all.filter(func(s: Node3D) -> bool: return s is SeaCreature or s.visible)
		all = awake if not awake.is_empty() else all           # (none within reach yet: go to the nearest)
		if args["track"] == "iguana":
			all = get_tree().get_nodes_in_group("iguanas").filter(func(i: MarineIguana) -> bool: return i.state != MarineIguana.BASK)
		for n: Node3D in all:
			if c == null or n.global_position.distance_to(player.global_position) < c.global_position.distance_to(player.global_position):
				c = n
		if args.has("which") and not all.is_empty():              # always the same one, by its number
			all = MarineIguana.all if args["track"] == "iguana" else all
			if not awake.is_empty() and not is_instance_valid(_tracked):
				_tracked = all[int(args["which"]) % all.size()]
			c = _tracked if is_instance_valid(_tracked) else c
		if c is SeaCreature and args.has("mood"):               # test: --mood=warn: it is held in that mood
			if c is Penguin:
				c.keep_at(args["mood"])
			else:
				c._mood = SeaCreature.MOODS.find(args["mood"])
			c._mood_t = 3.0
		if c and args.has("shots_while") and args.has("shot"):
			# test: --shots_while=leap,hop: a picture of every second frame while it does that, and a little after
			_film = 14 if String(args["shots_while"]).split(",").has(c.call("doing")) else _film - 1
			if _film > 0 and _frame % 2 == 0:
				get_viewport().get_texture().get_image().save_png("%s_%d.png" % [(args["shot"] as String).get_basename(), _frame])
		if c and args.has("beside"):
			# test: --beside=x,y,z --hover: the camera goes along with it, that far to its right, over and behind it
			# (--beside="1,0.5,1;9:0.3,0.2,0.3;11:stay": nearer from second 9 on, and still from second 11)
			var o := PackedFloat64Array()
			for part in String(args["beside"]).split(";"):
				if not part.contains(":") or _t >= float(part.get_slice(":", 0)):
					o = part.get_slice(":", part.get_slice_count(":") - 1).split_floats(",", false) if not part.ends_with("stay") else PackedFloat64Array()
			if o.size() == 3:
				var at := c.global_position + Basis(Vector3.UP, c.global_rotation.y) * Vector3(o[0], o[1], o[2])
				at.y = maxf(at.y, Seabed.ground_y(at.x, at.z) + 0.3)
				var off := at - player.camera.global_position
				player.global_position += off * (1.0 - exp(-2.5 * delta) if off.length() < 6.0 else 1.0)
		if c:
			var to := c.global_position - player.camera.global_position
			player.set_look(atan2(-to.x, -to.z), asin(clampf(to.normalized().y, -1.0, 1.0)))
			if _frame % 60 == 0:
				print("[Test] %d %s at %.1f m, %.1f m deep, %.1f m/s, mood %d" % [_frame, args["track"], to.length(), -c.global_position.y, c.vel.length(), c._mood if c is SeaCreature or c is ReefFish or c is Dweller else c.state])
	if args.has("visit") and player and _frame >= 25:
		_visit()
	if args.has("forage") and player and _frame == 20:       # the chunks round --pos are there by now
		_stand_at_food()
	if _foraged and is_instance_valid(_foraged):
		_look_at(_foraged.middle())
	if args.has("near_t") and player and _t >= float(args["near_t"]) and not has_meta("near_done"):
		set_meta("near_done", true)
		_stand_near()
	if args.has("maskt") and player:
		# test: hold the mask gesture at T seconds (taking it off; --maskon: putting it on)
		player.mask_worn = args.has("maskon")
		player.mask_anim_t = float(args["maskt"])
	if args.has("eatt") and player:
		# test: hold the eating gesture at T seconds
		player.arms._eat_next = "oyster"
		if player.arms._eat < 90.0:
			player.arms._eat = float(args["eatt"])
	if args.has("food") and player and player.arms._eat_next != "":
		# test: what the hand eats, whatever it was (oyster, ulva, urchin, lobster)
		player.arms._eat_next = str(args["food"])
	if args.has("wipet") and player:
		# test: hold the visor's wipe at T seconds
		player.arms._wipe = float(args["wipet"])
		player.arms._wipe_free = 1.0
	if args.has("surft") and player:
		# test: hold the surfacing animation at T seconds (--wet=0..1 water on the mask)
		player.surfacing_t = float(args["surft"])
		player.gasp = 1.0
		hud.wet = float(args.get("wet", "0"))
	_update_daylight(delta)
	_update_atmosphere(delta)
	for i in vent_lights.size():
		vent_lights[i].light_energy = 2.2 + sin(_t * 7.0 + i * 1.7) * 0.4 + sin(_t * 13.0 + i) * 0.25
	if beacon_light:
		beacon_light.light_energy = 2.5 if fmod(_t, 1.5) < 0.3 else 0.2
	_check_test_exit()


## Sun and moon across the sky. The archipelago sits on the equator, so the
## sun climbs almost straight overhead, rising in the east (+x).
func _update_daylight(delta: float) -> void:
	var night := time_of_day < 6.0 or time_of_day > 18.0
	time_of_day = fposmod(time_of_day + delta * 24.0 / DAY_SECONDS * (NIGHT_SPEED if night else 1.0), 24.0)
	var a := (time_of_day - 6.0) / 12.0 * PI     # 0 sunrise, PI/2 noon, PI sunset
	sun_dir = Vector3(cos(a), sin(a), 0.32 * sin(a) + 0.2).normalized()
	moon_dir = Vector3(-cos(a) * 0.9, -sin(a), -0.25).normalized()
	daylight = smoothstep(-0.12, 0.22, sun_dir.y)
	# the fish that live round the rocks (fauna.gdshader, roam) sleep at night, the soldierfish by day
	_fish_clock += Vector3(lerpf(0.07, 1.0, daylight), lerpf(1.0, 0.35, daylight), 0.0) * delta
	_fish_clock.z = 1.0 - daylight
	RenderingServer.global_shader_parameter_set("fish_clock", _fish_clock)
	var dusk := clampf(1.0 - absf(sun_dir.y - 0.02) / 0.22, 0.0, 1.0)
	var sun_up := smoothstep(-0.03, 0.12, sun_dir.y)
	var moon_up := smoothstep(-0.02, 0.15, moon_dir.y) * (1.0 - daylight)
	# one directional light: the sun by day, the moon (weak, blue) by night;
	# it changes over while both sit on the horizon and give no light
	var dir := sun_dir if sun_dir.y > -0.04 else moon_dir
	sun.global_transform.basis = Basis.looking_at(-dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.BACK)
	if sun_dir.y > -0.04:
		_light_energy = 1.3 * sun_up
		sun.light_color = Color(1.0, 0.62, 0.35).lerp(Color(0.85, 0.96, 1.0), smoothstep(0.05, 0.4, sun_dir.y))
	else:
		_light_energy = 0.26 * moon_up
		sun.light_color = Color(0.55, 0.7, 1.0)
	if sky_mat:
		sky_mat.set_shader_parameter("sun_dir", sun_dir)
		sky_mat.set_shader_parameter("moon_dir", moon_dir)
		sky_mat.set_shader_parameter("day", daylight)
		sky_mat.set_shader_parameter("dusk", dusk)


## Sky colours seen at the horizon / overhead right now (for fog and the sea's
## reflection), matching shaders/sky.gdshader.
func sky_colors() -> Array:
	var hor := Color(0.02, 0.04, 0.08).lerp(Color(0.68, 0.82, 0.94), daylight)
	var zen := Color(0.005, 0.01, 0.03).lerp(Color(0.22, 0.47, 0.84), daylight)
	var dusk := clampf(1.0 - absf(sun_dir.y - 0.02) / 0.22, 0.0, 1.0)
	hor = hor.lerp(Color(1.0, 0.55, 0.3), dusk * 0.45)
	return [hor, zen]


## Clock text for the HUD, e.g. "14:05".
func clock_text() -> String:
	var m := int(time_of_day * 60.0) % (24 * 60)
	return "%02d:%02d" % [m / 60, m % 60]


func _update_atmosphere(delta: float) -> void:
	if player == null:
		return
	var cp := player.camera.global_position
	# above or below the actual wave at the camera, not just y = 0
	var cam_y := cp.y - Water.wave_height(cp.x, cp.z)
	var d := maxf(0.0, -cp.y)
	var k := clampf(d / 180.0, 0.0, 1.0)
	var shallow := Color(0.03, 0.34, 0.44)
	var mid := Color(0.008, 0.10, 0.18)
	var deep := Color(0.0, 0.008, 0.020)
	var c := shallow.lerp(mid, k / 0.35) if k < 0.35 else mid.lerp(deep, (k - 0.35) / 0.65)
	var green := Camano.water(cp)
	if green > 0.0:
		c = c.lerp(Camano.SEA, green)
	# the sea gets dark at night (a little moonlight stays in the shallows)
	var lum := lerpf(0.12, 1.0, daylight)
	c = Color(c.r * lum, c.g * lum, c.b * lum)
	var skyc := sky_colors()
	var density := lerpf(lerpf(0.024, 0.052, k), Camano.HAZE, green)
	# above water the whole archipelago is visible; below, cull right past opaque fog for high FPS
	player.camera.far = 6000.0 if cam_y > 0.0 else lerpf(135.0, 82.0, k)
	if terrain and terrain._far:
		terrain._far.visible = cam_y > -2.5
	env.background_mode = Environment.BG_SKY if cam_y > 0.0 else Environment.BG_COLOR
	# under water the background must take the same fog as everything else, or
	# open water past the last geometry shows up as a dark band; in the air the
	# sky is drawn unfogged
	env.fog_sky_affect = 0.0 if cam_y > 0.0 else 1.0
	env.volumetric_fog_sky_affect = 0.0 if cam_y > 0.0 else 1.0
	if cam_y > 0.0:
		c = skyc[0]
		density = 0.0004
	elif player.in_base:
		density *= 0.6
	env.background_color = c
	env.fog_light_color = c
	env.fog_density = lerpf(env.fog_density, density, 1.0 - exp(-4.0 * delta))
	_update_cave(cp, delta)
	env.ambient_light_color = c.lightened(0.35)
	env.ambient_light_energy = lerpf(0.6, 0.04, clampf(d / 140.0, 0.0, 1.0)) * lerpf(0.35, 1.0, daylight)
	if cam_y > 0.0:   # open air: neutral daylight instead of the sea's blue
		env.ambient_light_color = Color(0.74, 0.82, 0.92).lerp(Color(0.3, 0.4, 0.6), 1.0 - daylight)
		env.ambient_light_energy = lerpf(0.12, 0.46, daylight)
	# what the light grid does not reach darkens in a cave too: the diver above all
	env.ambient_light_energy *= lerpf(1.0, 0.25, _cave_in)
	# and the eyes get used to it little by little
	_cave_eyes = lerpf(_cave_eyes, _cave_in, 1.0 - exp(-0.9 * delta))
	# out in the open air by day there is light enough: no veil of it over everything, but the
	# hard white sun of the equator, with the shadows it makes
	_air = move_toward(_air, daylight if cam_y > 0.0 else 0.0, delta * 3.0)
	sun.light_color = sun.light_color.lerp(sun.light_color * Color(1.16, 0.99, 0.86), _air)
	sun.light_angular_distance = lerpf(2.0, 0.6, _air)
	sun.shadow_blur = lerpf(2.6, 1.3, _air)
	sun.light_specular = lerpf(1.0, 0.3, _air)
	env.glow_bloom = lerpf(0.14, 0.0, _air)
	env.glow_intensity = lerpf(1.05, 0.45, _air)
	env.tonemap_exposure = 1.15 * lerpf(1.0, 1.9, _cave_eyes) * lerpf(1.0, 0.80, _air)
	var sunny := _light_energy * lerpf(1.0, 0.0, clampf(d / 110.0, 0.0, 1.0)) * lerpf(1.0, Camano.SUN, green)
	sun.light_energy = sunny * lerpf(1.0, 1.75, _air)
	player.sunlit = clampf(sunny / 1.3, 0.0, 1.0) * daylight * (1.0 - _cave_in)
	if god_rays:
		# sunbeams: by day, under water, fading in the habitat and with the sun low
		var want := daylight * smoothstep(0.04, 0.45, sun_dir.y) * (1.0 - smoothstep(-0.3, 0.25, cam_y))
		if player.in_base:
			want = 0.0
		_ray_fade = move_toward(_ray_fade, want * lerpf(1.0, 0.35, green), delta * 1.5)
		god_rays.update(cp, sun_dir, _ray_fade, env.fog_density, sun.global_transform.basis.z)
		god_rays.tint(green)
	if water_mat:
		var under := c if cam_y <= 0.0 else Color(0.04 * lum, 0.3 * lum, 0.38 * lum)
		var sd := sun.global_transform.basis.z
		for m in [water_mat, far_sea_mat]:
			if m:
				m.set_shader_parameter("underwater_color", under)
				# green water lets the green through, not the blue: the surface seen from under it
				m.set_shader_parameter("absorb", Vector3(0.32, 0.065, 0.05).lerp(Vector3(0.14, 0.11, 0.50), green if cam_y <= 0.0 else 0.0))
				m.set_shader_parameter("sun_dir", sd)
				m.set_shader_parameter("sky_horizon", skyc[0])
				m.set_shader_parameter("sky_zenith", skyc[1])
				m.set_shader_parameter("scatter_color", Color(0.02 * lum, 0.16 * lum, 0.22 * lum))


## Hands the water the animals at its surface: it draws no shore on them (water_surface.gdshader).
func _mark_afloat() -> void:
	var near: Array[Array] = []
	var eye := player.camera.global_position if player else Vector3.DOWN * 9.0
	if eye.y > Water.lowest_surface():
		for n: Node3D in get_tree().get_nodes_in_group("sea_creatures") + get_tree().get_nodes_in_group("iguanas"):
			var p := n.global_position
			if p.y > -1.7 and p.y < 1.3 and n.visible and p.distance_squared_to(eye) < 6400.0:
				near.append([p.distance_squared_to(eye), n])
	if near.is_empty() and not _any_afloat:
		return
	_any_afloat = not near.is_empty()
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var from := PackedVector4Array()
	var to := PackedVector3Array()
	for e in near.slice(0, 16):
		var pts: PackedVector3Array = e[1].call("spine")
		var on := (pts[-1] - pts[0]).normalized() * 0.12
		var wide: float = SeaCreature.TRUNK[e[1].kind][3] * e[1].size if e[1] is SeaCreature else 0.0
		from.append(Vector4(pts[0].x - on.x, pts[0].y - on.y, pts[0].z - on.z, maxf(float(e[1].call("girth")) * 1.5 + 0.12, wide * 1.5 + 0.12)))
		to.append(pts[-1] + on)
	from.resize(16)
	to.resize(16)
	water_mat.set_shader_parameter("afloat_from", from)
	water_mat.set_shader_parameter("afloat_to", to)


## The cave the camera is in or beside, or the ledge or lava tube over it: its daylight
## for the shaders (cave.gdshaderinc), the eyes and the ears.
func _update_cave(cp: Vector3, delta: float) -> void:
	var near := 0.0
	var day := 1.0
	var light: Texture3D = null
	var rows: Array[Vector4] = []
	var on_seabed := 0.0
	var s := Caves.near(cp, 60.0) if cp.y < 0.0 else {}
	_cave_t -= delta
	if _cave_t <= 0.0:
		_cave_t = 0.2
		var was := player.way_out
		var there := Caves.where(s, cp) if not s.is_empty() and Caves.distance_to(s, cp) <= 0.0 else {"inside": false}
		player.way_out = there["out"] if there["inside"] else -1.0
		_seal(there.get("sealed", false))
		if was < 0.0 and player.way_out > 0.0 and _cave_told != s["name"] and hud:
			_cave_told = s["name"]
			hud.message("%s: aquí dentro no hay aire. Da la vuelta con la mitad del oxígeno." % s["name"], HUD.WARN)
		elif s.is_empty():
			_cave_told = ""
	if _sealed and (s.is_empty() or Caves.distance_to(s, cp) > 0.0):
		_seal(false)
	if not s.is_empty():
		var d := Caves.info(s["id"])
		near = 1.0 - smoothstep(45.0, 59.0, Caves.distance_to(s, cp))
		light = d["light"]
		rows = Caves.rows(s["inv"], d["min"], d["n"], d["cell"])
		day = Caves.daylight(s, cp)
	else:
		var e := Formations.shelter_near(cp, 50.0) if cp.y < 0.0 else {}
		var v := {} if e.is_empty() else Formations.vault_light(e["id"])
		if not v.is_empty():
			var xf: Transform3D = e["xf"]
			near = 1.0 - smoothstep(38.0, 49.0, cp.distance_to(xf.origin))
			light = v["tex"]
			rows = Caves.rows(xf.affine_inverse(), v["min"], v["n"], v["cell"])
			day = 1.0 - Formations.shade(cp)
			on_seabed = 1.0
	if light != null:
		if light != _cave_tex:
			_cave_tex = light
			RenderingServer.global_shader_parameter_set("cave_light", light)
		RenderingServer.global_shader_parameter_set("cave_a", rows[0])
		RenderingServer.global_shader_parameter_set("cave_b", rows[1])
		RenderingServer.global_shader_parameter_set("cave_c", rows[2])
	RenderingServer.global_shader_parameter_set("cave_k", Vector4(near, on_seabed, 0.0, 0.0))
	_cave_in = lerpf(_cave_in, 1.0 - smoothstep(0.0, 0.42, day), 1.0 - exp(-3.5 * delta))
	RenderingServer.global_shader_parameter_set("cave_eye", Vector2(_cave_in, 0.0 if sun.shadow_enabled else 1.0))
	var glow := env.fog_light_color.srgb_to_linear() * env.fog_light_energy
	RenderingServer.global_shader_parameter_set("cave_sea", Vector4(glow.r, glow.g, glow.b, env.fog_density))
	var beam := -player.flashlight.global_basis.z
	RenderingServer.global_shader_parameter_set("cave_torch", Vector4(beam.x, beam.y, beam.z, 0.030 * _cave_in if player.flashlight.visible else 0.0))
	player.in_the_dark = _cave_in
	Audio.cave(_cave_in)


## Deep in a cave, where no daylight can be seen, the sun and the world outside are not
## drawn: it halves the work of the graphics card there.
func _seal(on: bool) -> void:
	if on == _sealed:
		return
	_sealed = on
	sun.visible = not on
	terrain.visible = not on
	if water_node:
		water_node.visible = not on


func _on_player_died(cause: String) -> void:
	var line := ""
	if player.drowning:
		var up := player.surface_height - player.head.global_position.y
		line = "Te faltó un palmo para llegar a la superficie" if up < 2.5 else "La superficie quedaba a %d metros" % roundi(up)
		if player.way_out > 0.0:
			line = "La salida de la cueva quedaba a %d metros" % roundi(player.way_out)
	hud.show_death(cause, line)
	await get_tree().create_timer(Player.DROWN_TIME if player.drowning else 7.0, false).timeout
	var rp = base.respawn_point()
	player.respawn(rp if rp != null else SPAWN)
	hud.hide_death()
	hud.message("Despiertas jadeando. Perdiste la mitad de tus materiales.", HUD.WARN)


# ------------------------------------------------------------------ test hooks

## test: --near=<mesh name>: camera in front of the model of that kind nearest to the
## spawn (or to --pos), far enough back to frame all of it, on the side it faces when it
## grows from a wall; --near_dist=<m> sets how far, --near_t=<s> when (what lives in a
## cave is not there from the start).
func _stand_near() -> void:
	var from := player.global_position
	var best := Vector3.INF
	var box := AABB()
	var face := Vector3.BACK
	var grown := Vector3.UP
	for n in find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		var xforms: Array[Transform3D] = []
		if n is MeshInstance3D and n.mesh and n.mesh.resource_name == args["near"]:
			mesh = n.mesh
			xforms.append(n.global_transform)
		elif n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh and n.multimesh.mesh.resource_name == args["near"]:
			mesh = n.multimesh.mesh
			for i in mini(n.multimesh.instance_count, 200):
				xforms.append(n.global_transform * n.multimesh.get_instance_transform(i))
		for t in xforms:
			if t.origin.distance_to(from) < best.distance_to(from):
				best = t.origin
				box = t * mesh.get_aabb()
				var up := t.basis.y.normalized()
				grown = up
				if WorldDecor.SHELF.any(func(f: String) -> bool: return String(args["near"]).begins_with(f)):
					up = -t.basis.z.normalized()   # a shelf coral faces out of its rock face
				face = Vector3(up.x, 0.0, up.z).normalized() if Vector2(up.x, up.z).length() > 0.3 else Vector3.BACK
	if best != Vector3.INF:
		var c := box.get_center()
		var back := maxf(box.size.x, box.size.z) * 0.5 + clampf(maxf(box.size.x, box.size.y) * 2.2, 0.8, 2.5) + box.size.y * 0.35
		back = float(args.get("near_dist", str(back)))
		var eye := c + face * back + Vector3(0, box.size.y * 0.2 + 0.25, 0)
		if args.has("near_t"):
			# inside a cave: straight off the rock it holds on to, a little to one side
			eye = c + (grown + Vector3(0.35, 0.1, 0.25)).normalized() * back
		player.global_position = eye - Vector3(0.0, player.camera.global_position.y - player.global_position.y, 0.0)
		var to := (c - eye).normalized()
		player.set_look(atan2(-to.x, -to.z), asin(clampf(to.y, -1.0, 1.0)))
		print("[Test] near ", args["near"], " at ", best, " size ", box.size)
	else:
		print("[Test] near: no ", args["near"], " loaded")


func _look_at(at: Vector3) -> void:
	var to := (at - player.camera.global_position).normalized()
	player.set_look(atan2(-to.x, -to.z), asin(clampf(to.y, -1.0, 1.0)))


## test: --forage=KIND[,N] puts the diver where he can reach the Nth food of that kind
## (SeaFood; the nearest to --pos first) and keeps his eyes on it; --forage_dist=<m> how
## far from it.
## Test: before the hole of somebody who lives in the rocks.
func _visit() -> void:
	var want := (args["visit"] as String).split(",")
	if _visited == null or not is_instance_valid(_visited):
		var all := get_tree().get_nodes_in_group("dwellers").filter(func(d: Dweller) -> bool: return d.kind == want[0])
		all.sort_custom(func(a: Dweller, b: Dweller) -> bool: return a.home.distance_to(SPAWN) < b.home.distance_to(SPAWN))
		if all.is_empty():
			return
		_visited = all[mini(int(want[1]) if want.size() > 1 else 0, all.size() - 1)]
		print("[Test] visit: %s at %s, %.0f m from the start" % [_visited.name, _visited.home.snappedf(0.1), _visited.home.distance_to(SPAWN)])
	var d := String(args.get("from", "2.0")).split_floats(",")
	var off := d[0] if d.size() < 4 else lerpf(d[0], d[1], smoothstep(d[2], d[3], _t))
	var at := _visited.home + _visited.front().rotated(Vector3.UP, deg_to_rad(float(args.get("around", "0")))) * off
	at.y = maxf(at.y, Seabed.ground_y(at.x, at.z) + 0.35)
	player.global_position += at - player.camera.global_position
	_look_at(_visited.home)
	if _frame % 60 == 0:
		print("[Test] %d %s: %s, %s, snout at %s, %.2f m from the eye" % [_frame, _visited.kind, _visited.call("doing"), "there" if _visited.visible else "not there",
				(_visited.global_position - _visited.home).snappedf(0.01), _visited.global_position.distance_to(player.camera.global_position)])


func _stand_at_food() -> void:
	var want: PackedStringArray = (args["forage"] as String).split(",")
	var from := player.global_position
	var all: Array = get_tree().get_nodes_in_group("harvestable").filter(func(n: Node) -> bool: return n is SeaFood and n.kind == want[0])
	all.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(from) < b.global_position.distance_to(from))
	var n := int(want[1]) if want.size() > 1 else 0
	if n >= all.size():
		print("[Test] forage: only %d %s loaded" % [all.size(), want[0]])
		return
	var it: SeaFood = all[n]
	_foraged = it
	var up := it.global_basis.y.normalized()
	var p := it.middle()
	var back := float(args.get("forage_dist", "1.6"))
	var space := get_world_3d().direct_space_state
	# the freest way to it, rather from a swimmer's height than from right above
	var best := Vector3.ZERO
	var score := -1.0
	for k in 96:
		var d := Vector3(cos(k * 2.4), 0.0, sin(k * 2.4)) * sqrt(1.0 - pow(k / 48.0 - 1.0, 2.0)) + Vector3.UP * (k / 48.0 - 1.0)
		if d.dot(up) < 0.12:
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + up * 0.05, p + d * (back + 0.45), 1 | WorldDecor.LIVING))
		var free := (back + 0.45) if hit.is_empty() else (hit["position"] as Vector3).distance_to(p)
		var s := free / (back + 0.45) - 0.25 * absf(d.y - 0.5)
		if s > score:
			score = s
			best = d * minf(back, free - 0.4)
	var eye := p + best
	player.global_position = eye - Vector3(0.0, player.camera.global_position.y - player.global_position.y, 0.0)
	_look_at(p)
	print("[Test] forage %s %d of %d at %s, %.1f m deep, seen from %.1f m%s" % [want[0], n, all.size(), p.snappedf(0.01), -p.y, best.length(), ", out for the night" if it.out else ""])


## test: --site=ID[,N] goes to the Nth formation of that kind, the nearest to --pos first;
## --at=x,y,z puts the camera there and --to=x,y,z makes it look there, both in the
## formation's own space (they open to -x, y = 0 is the seabed). The submarine caves too
## (Caves.SITES; their first gallery runs to +x, y = 0 is their rim).
func _stand_at_site() -> void:
	var want: PackedStringArray = (args["site"] as String).split(",")
	var from := Vector2(player.global_position.x, player.global_position.z)
	var found: Array = []
	var c := Formations.square(from.x, from.y)
	for dz in range(-26, 27):
		for dx in range(-26, 27):
			for e: Dictionary in Formations.site(c + Vector2i(dx, dz)):
				if e["id"] == want[0]:
					found.append(e)
	for e: Dictionary in Seabed.landmarks() + Caves.sites():
		if e["id"] == want[0]:
			found.append(e)
	var far := func(e: Dictionary) -> float:
		var o: Vector3 = (e["xf"] as Transform3D).origin
		return from.distance_to(Vector2(o.x, o.z))
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return far.call(a) < far.call(b))
	var n := int(want[1]) if want.size() > 1 else 0
	if n >= found.size():
		print("[Test] site: only %d of %s" % [found.size(), want[0]])
		return
	var xf: Transform3D = found[n]["xf"]
	var eye := xf * _vec(args.get("at", "-22,3,0"))
	var to := xf * _vec(args.get("to", "0,1.5,0"))
	player.global_position = eye - Vector3(0.0, player.camera.global_position.y - player.global_position.y, 0.0)
	var d := (to - eye).normalized()
	player.set_look(atan2(-d.x, -d.z), asin(d.y))
	print("[Test] site %s %d of %d at %s, turned %.0f, %s" % [want[0], n, found.size(), xf.origin.snappedf(0.1), rad_to_deg(xf.basis.get_euler().y), Terrain.biome_at(xf.origin)])


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s: String = a.trim_prefix("--")
		var parts := s.split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else ""


func _vec(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _apply_test_args() -> void:
	if args.has("hide"):   # test: --hide=FarSea,SeaPatch hides those nodes
		for nm in String(args["hide"]).split(","):
			var n := find_child(nm, true, false)
			if n:
				n.set_deferred("visible", false)
	if args.has("quality"):   # test: --quality=0..3 for this run only
		Settings.quality = int(args["quality"])
		Settings.apply()
	if args.has("time"):
		time_of_day = float(args["time"])
	if args.has("give"):
		for k in player.inventory:
			player.inventory[k] = 50
	if args.has("nohelp"):
		hud.help_panel.visible = false
		hud.title_label.visible = false
	if args.has("noflash"):
		player.flashlight_on = false
		player.flashlight.visible = false
	if args.has("testbase"):
		var c0 := base.cell_for_ground(18.0, -12.0)
		var r1 := base.add_module("room", c0)
		base.add_module("corridor", c0 + Vector3i(1, 0, 0))
		base.add_module("room", c0 + Vector3i(2, 0, 0))
		base.add_hatch(r1, 1)
		base.add_reinforcement(r1, 3)
		var gp := base.cell_to_world(c0) + Vector3(-10, 0, 6)
		base.add_generator("solar", Vector3(gp.x, Terrain.height_at(gp.x, gp.z), gp.z))
		print("[Test] base cell %s  integrity %.2f  capacity %d  modules %d" % [c0, base.integrity, base.capacity(), base.modules.size()])
		if args.has("inside"):
			player.global_position = r1.global_position + Vector3(0, 1.0, 0)
		else:
			player.global_position = r1.global_position + Vector3(-14, 2.5, 4)
	if args.has("pos"):
		var pp := _vec(args["pos"])
		if not args.has("exact"):   # --exact: keep y as given (inside a cave, under a ledge)
			pp.y = maxf(pp.y, Terrain.height_at(pp.x, pp.z) + 6.0)
		player.global_position = pp
	if args.has("site"):
		_stand_at_site()
	if args.has("vel"):
		player.velocity = _vec(args["vel"])
	if args.has("look"):
		var p := (args["look"] as String).split(",")
		player.set_look(deg_to_rad(float(p[0])), deg_to_rad(float(p[1])))
	if args.has("fish"):
		var schools := find_children("*", "MultiMeshInstance3D", true, false).filter(func(n): return n is FishSchool)
		print("[Test] fish schools: ", schools.size())
		if not schools.is_empty():
			var sc: FishSchool = schools[2]
			var want := (args["fish"] as String).split(",")
			if Fauna.has(want[0]):      # --fish=salema,1: the second nearest school of its kind
				var of_kind := schools.filter(func(s: FishSchool) -> bool: return s.multimesh.mesh.resource_name == want[0])
				of_kind.sort_custom(func(a: FishSchool, b: FishSchool) -> bool: return a.middle().distance_to(SPAWN) < b.middle().distance_to(SPAWN))
				sc = of_kind[int(want[1]) if want.size() > 1 else 0]
			elif args["fish"] != "":
				sc = schools[int(want[0])]
			_watched = sc
			player.global_position = sc.middle() + Vector3(0, 0.3, float(args.get("fishdist", "3.5")))
			if not args.has("look"):
				player.set_look(0.0, deg_to_rad(-4.0))
			print("[Test] beside a school of ", sc.count, " ", sc.multimesh.mesh.resource_name, " at ", sc.middle())
	if args.has("school"):
		var fm := Fauna.mesh(args["school"])
		var sc := FishSchool.new()
		var fwd := -player.camera.global_transform.basis.z
		var sd := float(args.get("schooldist", "11"))
		sc.setup(fm, player.camera.global_position + fwd * sd, 70 if sd > 4.0 else 6, 7, Vector3(2.5, 1.0, 2.5) * minf(sd / 11.0, 1.0) + Vector3(0.3, 0.1, 0.3), 0.0)
		add_child(sc)
	if args.has("anim"):   # test: the diver playing a clip, in front of the camera
		var dc := DiverCharacter.new()
		add_child(dc)
		var cb := player.camera.global_transform.basis
		var fwd := Vector3(-cb.z.x, 0, -cb.z.z).normalized()
		dc.global_position = player.camera.global_position + fwd * float(args.get("animd", "3.2")) + Vector3(0, -1.0, 0)
		dc.look_at(dc.global_position + fwd.rotated(Vector3.UP, deg_to_rad(float(args.get("animyaw", "200")))), Vector3.UP)
		dc.play(args["anim"], 0.0)
		dc.anim.seek(float(args.get("animt", "0")), true)
		if args.has("animpause"):
			dc.anim.pause()
	if args.has("specimens"):   # test: animals side by side, their left flank to the diver
		var ids := (args["specimens"] as String).split(",", false)
		if ids.is_empty():
			ids = ["angelfish", "surgeonfish", "moorish_idol", "parrotfish"]
		var cb := player.camera.global_transform.basis
		var cols := ceili(sqrt(ids.size() * 1.2))
		var rows := ceili(float(ids.size()) / cols)
		var far := float(args.get("dist", "2.2"))
		for i in ids.size():
			var mi := MeshInstance3D.new()
			mi.mesh = Fauna.mesh(ids[i])
			add_child(mi)
			var wide := far * 1.5 / cols
			mi.global_position = (player.camera.global_position - cb.z * far + cb.x * ((i % cols) - (cols - 1) * 0.5) * wide
					- cb.y * ((i / cols) - (rows - 1) * 0.5) * wide * 0.62)
			mi.global_basis = Basis(cb.y, PI * 0.5 + deg_to_rad(float(args.get("yaw", "0")))) * cb   # head to the left
	if args.has("sealife"):
		var best: SeaCreature = null
		for n in find_children("*", "Node3D", true, false):
			if n is SeaCreature and n.kind == args["sealife"]:
				if best == null or n.global_position.distance_to(SPAWN) < best.global_position.distance_to(SPAWN):
					best = n
		if best:
			var fwd := -best.global_transform.basis.z
			var side := fwd.cross(Vector3.UP).normalized()
			var dist := float(args.get("dist", "5"))
			player.global_position = best.global_position + side * dist + Vector3(0, 0.6, 0) + fwd * dist * 0.3
			var to := best.global_position - player.global_position
			player.set_look(atan2(-to.x, -to.z), asin(clampf(to.normalized().y, -1, 1)) - 0.12)
			best.set_meta("freeze_speed", true)
			print("[Test] sealife ", best.kind, " at ", best.global_position)
	if args.has("swim"):		Input.action_press("move_forward")
	if args.has("near") and not args.has("near_t"):
		_stand_near()
	if args.has("dive"):
		add_child(load("res://tools/cave_pilot.gd").new())
	if args.has("wraith"):
		var w := wraiths[0]
		w.global_position = player.global_position - player.camera.global_transform.basis.z * 14.0 + Vector3(2, 0, 0)
		w.home = w.global_position
		w.ram_cooldown = 0.0
		w.waypoint = w.global_position
	if args.has("gallery"):
		# clean showroom of the Sculta-made models in front of the camera
		var fwd := -player.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var c := player.global_position + fwd * 12.0
		WorldDecor.clear_flora(AABB(c - Vector3(22, 60, 22), Vector3(44, 80, 44)))
		for w in wraiths:
			w.set_process(false)
		wraiths[0].pose_showcase(c + Vector3(0, 2.5, 0) + right * 4.0, -right, float(args.get("jaw", "0.0")))
		var g1 := c - right * 5.0 + fwd * 2.0
		base.add_generator("thermal", Vector3(g1.x, Terrain.height_at(g1.x, g1.z), g1.z))
		var g2 := c - right * 9.0 - fwd * 1.0
		base.add_generator("solar", Vector3(g2.x, Terrain.height_at(g2.x, g2.z), g2.z))
	if args.has("flora"):
		_flora_gallery(int(args["flora"]))
	if args.has("proto"):
		_place_protos(String(args["proto"]))
	if args.has("build"):
		player.builder.set_active(true)
		player.builder.selected = clampi(int(args["build"]) - 1, 0, Builder.PIECES.size() - 1)


## Test: --flora=<page> lays out every seabed plant, coral and shellfish model
## (5 a page, in a row, with the material world_decor pairs it with) on the
## sand in front of the camera, labelled with its id and natural size; the
## regular flora there and all rocks are hidden. Page 0 also prints the list
## with triangle counts.
const _GALLERY_MAT := {
	"eisenia": "eisenia", "rock_algae_turf_0": "algae_turf_green", "rock_algae_turf_1": "algae_turf_olive",
	"black_coral": "black_coral", "caulerpa": "caulerpa", "sargassum": "sargassum", "pocillopora_0": "pocillopora_tan",
	"pocillopora_1": "pocillopora_rose", "porites_0": "porites_tan", "porites_1": "porites_cream", "anemone": "anemone_sun",
	"sea_fan": "fan_red", "tubastraea": "tubastraea_sun", "pavona_plate_0": "pavona_plate_brown", "pavona_plate_1": "pavona_plate_olive",
	"sponge_0": "sponge_ochre", "sponge_1": "sponge_plum", "damicornis_0": "damicornis_cream",
	"damicornis_1": "damicornis_pink", "padina": "padina", "codium": "codium", "reef_mound_0": "pavona_ochre",
	"reef_mound_1": "pavona_olive", "urchin_cluster": "urchin_black", "spondylus": "spondylus",
	"pencil_urchin": "urchin_pencil", "barnacle": "barnacle", "encrusting_sponge_0": "sponge_crust_orange",
	"encrusting_sponge_1": "sponge_crust_red", "coralline_crust_0": "coralline_pink", "coralline_crust_1": "coralline_lilac",
	"sea_star_0": "sea_star_0", "sea_star_1": "sea_star_1", "sea_cucumber": "sea_cucumber",
}


func _flora_gallery(page: int) -> void:
	var meshes := WorldDecor._chunk_meshes()
	var mats: Dictionary = meshes["mats"]
	var items: Array[String] = []
	for id: String in meshes:
		if id != "mats":
			items.append(id)
	items.sort()
	items.append("ore:sea_lettuce")
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var base := player.global_position
	WorldDecor.clear_flora(AABB(base + fwd * 5.0 - Vector3(14, 40, 14), Vector3(28, 60, 28)))
	for n in find_children("Rocks_*", "MultiMeshInstance3D", true, false):
		n.visible = false
	var g0 := Seabed.ground_y(base.x, base.z)
	player.global_position = Vector3(base.x, g0 + 1.2, base.z)
	player.set_look(player.rotation.y, deg_to_rad(-16.0))
	for k in items.size():
		var id := items[k]
		var mesh: Mesh
		var mat: Material = null
		var label := id
		if id.begins_with("ore:"):
			mesh = SpeciesData.preview_mesh(id.substr(4))
			label = "%s (recurso)" % id.substr(4)
		else:
			mesh = meshes[id]
			var mid: String = _GALLERY_MAT.get(id, _GALLERY_MAT.get(id.left(id.length() - 2), ""))
			if mid != "":
				mat = mats[mid]
				label = "%s
%s" % [id, mid]
		var box := mesh.get_aabb()
		var size := maxf(box.size.x, maxf(box.size.y, box.size.z))
		if page == 0:
			var tris := 0
			for si in mesh.get_surface_count():
				var arr := mesh.surface_get_arrays(si)
				var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				tris += (ix.size() if ix.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
			print("[Flora] %-22s %-18s tris %6d  size %.2f x %.2f x %.2f m" % [id, mat.resource_name if mat else "-", tris, box.size.x, box.size.y, box.size.z])
		if k / 5 != page:
			continue
		var col := k % 5
		var dist := float(args.get("flora_dist", "3.4"))   # --flora_dist=M for a closer look
		var pos := base + fwd * dist + right * (float(col) - 2.0) * 1.75
		var s := 1.3 / maxf(size, 0.05)
		var gy := Seabed.ground_y(pos.x, pos.z)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = 1
		var turn := deg_to_rad(float(args.get("flora_yaw", "0")))   # --flora_yaw=DEG shows another side
		# its base a little into the sand: 3 cm, less for flat ones (crusts, barnacles)
		var sink := minf(0.03, box.size.y * 0.12) * s
		mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, player.rotation.y + turn).scaled(Vector3.ONE * s), Vector3(pos.x, gy - sink, pos.z)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if mat:
			mmi.material_override = mat
		add_child(mmi)
		var lb := Label3D.new()
		lb.text = "%s
%.1f m" % [label, size]
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.font_size = 34
		lb.outline_size = 10
		lb.pixel_size = 0.0028
		lb.position = Vector3(pos.x, gy + box.end.y * s + 0.28, pos.z)
		add_child(lb)


## Test: --proto=id@x,z,yaw[,pitch[,scale]];... stands volcanic formations of
## assets/reef/rocks that the layout does not use yet on the seabed (lowest
## ground under their footprint, tilted by pitch along their length), with
## their trimesh collision; the plants and rocks inside them are removed.
func _place_protos(spec: String) -> void:
	for item in spec.split(";"):
		var parts := item.split("@")
		var id := parts[0]
		var v := parts[1].split(",")
		var x := float(v[0])
		var z := float(v[1])
		var yaw := deg_to_rad(float(v[2])) if v.size() > 2 else 0.0
		var pitch := deg_to_rad(float(v[3])) if v.size() > 3 else 0.0
		var sc := float(v[4]) if v.size() > 4 else 1.0
		var inf := Seabed.info(id)
		if not inf.has("mesh"):
			print("[Test] proto: no ", id)
			continue
		var b := (Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, pitch)).scaled(Vector3.ONE * sc)
		var box: AABB = inf["aabb"]
		var low := INF
		for i in 7:
			for j in 5:
				var lp := Vector3(lerpf(box.position.x, box.end.x, i / 6.0), 0.0, lerpf(box.position.z, box.end.z, j / 4.0)) * 0.85
				var wp := b * lp
				low = minf(low, Seabed.ground_y(x + wp.x, z + wp.z) - wp.y)
		var xf := Transform3D(b, Vector3(x, low - 0.15 * sc, z))
		var wbox := xf * box
		WorldDecor.clear_flora(wbox)
		_hide_rocks_in(wbox)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = inf["mesh"]
		mm.instance_count = 1
		mm.set_instance_transform(0, xf)
		mm.set_instance_custom_data(0, Seabed.skirt_data({"xf": xf, "s": sc, "foot": float(inf["foot"]) * sc}))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Proto_" + id
		mmi.multimesh = mm
		add_child(mmi)
		var body := StaticBody3D.new()
		body.collision_mask = 0
		body.transform = xf
		var cs := CollisionShape3D.new()
		cs.shape = inf["shape"]
		body.add_child(cs)
		add_child(body)
		print("[Test] proto %s at %s, size %s, xf %s" % [id, xf.origin, wbox.size, xf])


## Test: --fauna_check counts the swimmers' steps that cross a rock face: a ray
## from where each creature, school centre and fish (within 60 m of the check
## point) was a frame ago to where it is now, back faces included (the seabed's
## own collision is left out). --fauna_at=x,z first lets turtles, rays, sharks
## and fish schools loose round that point (the check point; else the diver).
## Also counts the fish in the sand (their centre under the drawn
## ground) and out of the water. Prints the totals two frames before --frames.
var _life: FaunaTest
var _watched: FishSchool        # test: --fish with --log tells what this school is at
var _fauna_ray: PhysicsRayQueryParameters3D
var _fauna_nodes: Array = []
var _fauna_last := {}
var _fauna_at := Vector3.INF
var _fauna_n := [0, 0, 0, 0]   # creature steps, their crossings, fish steps, theirs
var _fauna_where := {}         # crossings per rock: a landmark's id, or "rock"
var _fauna_bad := [0, 0]       # fish in the sand (centre within 0.3 m of the drawn ground), out of the water


func _fauna_check() -> void:
	if _fauna_ray == null:
		_fauna_ray = PhysicsRayQueryParameters3D.new()
		_fauna_ray.collision_mask = 1
		_fauna_ray.hit_back_faces = true
		if args.has("fauna_at"):
			var v := (args["fauna_at"] as String).split(",")
			var c := Vector2(float(v[0]), float(v[1]))
			_fauna_at = Vector3(c.x, Terrain.height_at(c.x, c.y), c.y)
			var rng := RandomNumberGenerator.new()
			rng.seed = 4242
			for i in 4:
				WorldDecor._creature(self, rng, "turtle", c + Vector2(rng.randf_range(-12, 12), rng.randf_range(-12, 12)), 26.0)
				WorldDecor._creature(self, rng, "ray", c + Vector2(rng.randf_range(-12, 12), rng.randf_range(-12, 12)), 30.0)
			WorldDecor._company(self, rng, "shark", c, 4, 70.0)
			WorldDecor._scattered(self, rng, "galapagos_shark", c, 3, 40.0)
			WorldDecor._creature(self, rng, "manta", c, 45.0)
			for i in 5:
				WorldDecor._school(self, rng, ["surgeonfish", "surgeonfish", "salema", "rainbow_wrasse", "barberfish"][i], c + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6)), 40)
		_fauna_nodes = find_children("*", "Node3D", true, false).filter(func(n): return n is SeaCreature or n is FishSchool)
		print("[Test] fauna check: %d creatures and schools" % _fauna_nodes.size())
	var at := _fauna_at if _fauna_at != Vector3.INF else player.global_position
	var space := get_world_3d().direct_space_state
	for n in _fauna_nodes:
		if not is_instance_valid(n):
			continue
		var pts: Array[Vector3] = []
		if n is SeaCreature:
			pts.append(n.global_position)
		else:
			var c: Vector3 = n.get("_center")
			if c.distance_to(at) > 60.0 or not n.visible:
				_fauna_last.erase(n.get_instance_id())
				continue
			pts.append(c)
			pts.append_array((n as FishSchool)._at)
		var last: Array = _fauna_last.get(n.get_instance_id(), [])
		if last.size() == pts.size():
			for k in pts.size():
				if (last[k] as Vector3).distance_to(pts[k]) > 2.0:
					continue   # not a swim: a school's fish set out on its first frame
				_fauna_ray.from = last[k]
				_fauna_ray.to = pts[k]
				var hit := space.intersect_ray(_fauna_ray)
				var in_cave: bool = not hit.is_empty() and caves.is_ancestor_of(hit["collider"])
				var rock: bool = in_cave or (not hit.is_empty() and (hit["collider"] as Node).get_parent() is StaticBody3D)
				var slot := 0 if n is SeaCreature or k == 0 else 2
				_fauna_n[slot] += 1
				if slot == 2 and not (not (n as FishSchool)._fly.is_empty() and (n as FishSchool)._fly[k - 1] > 0.0):      # (nor those that leap)
					var q: Vector3 = pts[k]
					if q.y < Terrain.height_fast(q.x, q.z) + 0.02:      # (they feed and sleep right over it)
						_fauna_bad[0] += 1
					elif q.y > Water.wave_height(q.x, q.z) - (0.0 if (n as FishSchool)._grazes else 0.2):
						_fauna_bad[1] += 1
						if _fauna_bad[1] in [1, 30, 100]:
							print("[Test] fauna out of the water, frame %d: %s at %s, its school at %s" % [_frame, (n as FishSchool).multimesh.mesh.resource_name, q, pts[0]])
				if rock:
					_fauna_n[slot + 1] += 1
					var where := "cave" if in_cave else "rock"
					var body := hit["collider"] as Node3D
					for e: Dictionary in Formations.by(Vector2(body.global_position.x, body.global_position.z)):
						if (e["xf"] as Transform3D).origin.distance_to(body.global_position) < 0.05:
							where = e["id"]
					_fauna_where[where] = int(_fauna_where.get(where, 0)) + 1
					if _fauna_n[slot + 1] <= 6:
						print("[Test] fauna crossing (%s) frame %d: %s %s -> %s at %s normal %s" % [where, _frame, (n as FishSchool).multimesh.mesh.resource_name if n is FishSchool else (n as SeaCreature).kind,
								last[k], pts[k], hit["position"], hit["normal"]])
						if n is FishSchool and k > 0:
							var s := n as FishSchool
							print("[Test]   fish %d: %.1f s left at %s, wall %s %.3f m off, %.3f m over the ground, going %s" % [k - 1, s._left[k - 1], s._spot[k - 1].snappedf(0.001), s._wall[k - 1].snappedf(0.01),
									s._wall[k - 1].dot(pts[k]) - s._back[k - 1], pts[k].y - s._ground(pts[k].x, pts[k].z), s._go[k - 1].snappedf(0.01)])
		_fauna_last[n.get_instance_id()] = pts
	if _frame == int(args.get("frames", "0")) - 2:
		print("[Test] fauna: %d creature and school steps, %d crossing rock; %d fish steps, %d crossing rock; %d fish in the sand, %d out of the water" % (_fauna_n + _fauna_bad))
		print("[Test] fauna crossings by rock: ", _fauna_where)


## --solid_check: of every sort of thing within 45 m of the diver, more than 35 cm large two
## ways, how many there are and how many he would go through (needs a window).
func _solid_check() -> void:
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = player.collision_mask
	ray.hit_from_inside = true
	var seen := {}
	for n: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		if not n.is_visible_in_tree() or player.is_ancestor_of(n) or n is GPUParticles3D or n is FishSchool:
			continue
		var mesh: Mesh
		var all: Array[Transform3D] = []
		if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
			var mm := (n as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			for i in mm.instance_count:
				all.append(n.global_transform * mm.get_instance_transform(i))
		elif n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
			all.append(n.global_transform)
		if mesh == null:
			continue
		var id := mesh.resource_name if mesh.resource_name != "" else (mesh.resource_path.get_file() if mesh.resource_path != "" else String(n.name))
		for xf in all:
			var box := xf * mesh.get_aabb()
			var c := box.get_center()
			var by := [box.size.x, box.size.y, box.size.z]
			by.sort()
			if c.distance_to(player.global_position) > (13.0 if _animal(n) else 45.0) or by[1] < 0.35 or by[2] > 40.0:
				continue
			var through := true
			for d: Vector3 in [Vector3.UP, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
				ray.from = c + d * (box.size * 0.5 + Vector3.ONE * 0.2)
				ray.to = c - d * box.size * 0.1
				if not space.intersect_ray(ray).is_empty():
					through = false
					break
			if not seen.has(id):
				seen[id] = [0, 0, Vector3.ZERO]
			seen[id][0] += 1
			if through:
				seen[id][1] += 1
				seen[id][2] = c
	for id: String in seen:
		print("[Test] solid: %-26s %4d, gone through %4d%s" % [id, seen[id][0], seen[id][1], "  e.g. at %.1f,%.1f,%.1f" % [seen[id][2].x, seen[id][2].y, seen[id][2].z] if seen[id][1] > 0 else ""])


## Part of an animal: its body is only there for a diver within some metres (SeaCreature.wake).
func _animal(n: Node) -> bool:
	while n and n != self:
		if n is SeaCreature or n is MarineIguana:
			return true
		n = n.get_parent()
	return false


func _hide_rocks_in(box: AABB) -> void:
	var inner := box.grow(-0.4)
	for n in find_children("Rocks_*", "MultiMeshInstance3D", true, false):
		var mm := (n as MultiMeshInstance3D).multimesh
		for i in mm.instance_count:
			var t := mm.get_instance_transform(i)
			if inner.has_point(t.origin):
				mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), t.origin))
	for n in find_children("*", "StaticBody3D", true, false):
		var body := n as StaticBody3D
		if body.get_child_count() == 1 and body.get_child(0) is CollisionShape3D 				and (body.get_child(0) as CollisionShape3D).shape is ConcavePolygonShape3D 				and inner.has_point(body.global_position):
			body.queue_free()


var _pressed := {}         # --press: entries already down (true) or done (false)
var _foraged: SeaFood          # --forage: the one he keeps his eyes on
var _visited: Dweller          # --visit: whose hole he is in front of
var _tracked: Node3D              # --which


## Test: --track with a kind of FishSchool.
func _follow_school(delta: float) -> void:
	var eye := player.camera.global_position
	if _watched == null:
		for s in FishSchool.all:
			if s.multimesh.mesh.resource_name == args["track"] and (_watched == null or s.middle().distance_to(eye) < _watched.middle().distance_to(eye)):
				_watched = s
	if _watched == null or not _watched._seen:
		if _watched:
			player.global_position = _watched.middle() + Vector3(0.0, 1.0, 4.0)
		return
	var p := _watched._at[int(args.get("which", "0")) % _watched.count]
	if args.has("beside"):
		var at := p + _vec(args["beside"])
		at.y = maxf(at.y, Seabed.ground_y(at.x, at.z) + 0.3)
		var off := at - eye
		player.global_position += off * (1.0 - exp(-1.6 * delta) if off.length() < 6.0 else 1.0)
	var to := p - player.camera.global_position
	player.set_look(atan2(-to.x, -to.z), asin(clampf(to.normalized().y, -1.0, 1.0)))
	if _frame % 60 == 0:
		print("[Test] %d %s at %.1f m: %s" % [_frame, args["track"], to.length(), _watched.doing(eye)])
var _film := 0                   # test: frames it goes on being filmed (--shots_while)
var _any_afloat := false
var _mask_was := -1


## --press=toggle_mask@6,move_forward@7-9: the real input actions, through the
## same events as the keys.
func _press_test() -> void:
	for e in String(args["press"]).split(",", false):
		var kv := e.split("@")
		var span := kv[1].split("-")
		var t0 := float(span[0])
		var t1 := float(span[1]) if span.size() > 1 else t0 + 0.1
		var want := _t >= t0 and _t < t1
		if want != bool(_pressed.get(e, false)):
			_pressed[e] = want
			if kv[0].begins_with("arms."):   # a gesture on its own, e.g. arms.grab
				if want:
					player.arms.call(kv[0].trim_prefix("arms."))
				continue
			if not InputMap.has_action(kv[0]):   # a key by its name, e.g. tab
				var key := InputEventKey.new()
				key.keycode = OS.find_keycode_from_string(kv[0])
				key.physical_keycode = key.keycode
				key.pressed = want
				Input.parse_input_event(key)
				continue
			var ev := InputEventAction.new()
			ev.action = kv[0]
			ev.pressed = want
			ev.strength = 1.0 if want else 0.0
			Input.parse_input_event(ev)
			if not player.is_processing_unhandled_input():
				player._unhandled_input(ev)   # --nomouse / --hover turned the key handler off
			print("[Test] %.2f s: %s %s" % [_t, kv[0], "down" if want else "up"])
	if int(player.mask_worn) != _mask_was:
		_mask_was = int(player.mask_worn)
		print("[Test] %.2f s: mask %s (env %d, land %s, submersion %.2f, y %.2f)" % [_t, "ON" if player.mask_worn else "OFF", player.env_state, player.on_land, player.submersion, player.global_position.y])


func _check_test_exit() -> void:
	# --esc=N presses Esc at frame N (pause toggle); --play=N presses "Jugar"
	if args.has("esc") and _frame == int(args["esc"]):
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_ESCAPE
		ev.pressed = true
		Input.parse_input_event(ev)
		print("[Test] esc -> menu mode ", menu.mode)
	if args.has("esc") and _frame == int(args["esc"]) + 5:
		print("[Test] after esc: paused=%s mode=%d" % [get_tree().paused, menu.mode])
	if args.has("reload") and _frame == int(args["reload"]) and not GameMenu.show_start:
		print("[Test] back to main menu")
		menu._to_main_menu()
		return
	if args.has("play") and _frame == int(args["play"]):
		menu.close()
		print("[Test] play: cam current=%s player proc=%d" % [player.camera.current, player.process_mode])
	var frames := int(args.get("frames", "120"))
	if args.has("gputime"):
		var rid := get_viewport().get_viewport_rid()
		if _frame == 2:
			RenderingServer.viewport_set_measure_render_time(rid, true)
			# the scripts: every _process and the deferred calls, from the start
			# of the process step to the start of drawing
			get_tree().process_frame.connect(func() -> void: _script_t0 = Time.get_ticks_usec())
			RenderingServer.frame_pre_draw.connect(func() -> void: _script_last = (Time.get_ticks_usec() - _script_t0) / 1000.0)
		elif _frame > frames - 120:
			_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(rid)
			_gpu_n += 1
			_script_ms += _script_last
			_phys_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		if _frame == frames - 1 and _gpu_n > 0:
			print("[Perf] gpu=%.2fms cpu=%.2fms scripts=%.2fms physics=%.2fms (avg of %d frames) tris=%d draws=%d" % [_gpu_ms / _gpu_n, _cpu_ms / _gpu_n,
					_script_ms / _gpu_n, _phys_ms / _gpu_n, _gpu_n,
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	if args.has("shot") and _frame == frames:
		var img := get_viewport().get_texture().get_image()
		img.save_png(args["shot"])
		print("[Test] screenshot saved: ", args["shot"])
		_print_status()
		Audio.quit_game(get_tree())
	if args.has("quit") and _frame == int(args["quit"]):
		_print_status()
		Audio.quit_game(get_tree())


func _print_status() -> void:
	var states := []
	for w in wraiths:
		states.append("%s:%s@%.0fm, %.0fm from home, %.0fm deep" % [w.name, VentWraith.STATE_NAMES[w.state], w.global_position.distance_to(player.global_position), w.global_position.distance_to(w.home), -w.global_position.y])
	print("[Status] fps=%d pos=%s depth=%.1f hp=%.1f o2=%.1f stam=%.1f in_base=%s inv=%s" % [
		Engine.get_frames_per_second(), player.global_position, player.get_depth(), player.health,
		player.oxygen, player.stamina, player.in_base, player.inventory])
	print("[Status] base modules=%d power=%.1f integrity=%.2f hull=%.0f state=%d" % [base.modules.size(), base.power, base.integrity, base.hull, base.state])
	print("[Status] wraiths ", states)
	print("[Status] on_land=%s env=%d sub=%.2f pose=%s chunks=%d worst_frame=%.1fms worst_chunk=%.1fms worst_decor_slice=%.1fms biome=%s" % [
		player.on_land, int(player.env_state), player.submersion, player.body.current_pose,
		terrain.loaded_chunk_count(), _max_dt * 1000.0, terrain.worst_chunk_ms, WorldDecor.worst_slice_ms, Terrain.biome_at(player.global_position)])
	_max_dt = 0.0
	if Audio.instance:
		var a := Audio.instance
		print("[Status] audio music=%s playing=%s db=%.1f danger=%.2f sfx_busy=%d" % [a._current, a._music[a._deck].playing, a._music[a._deck].volume_db, a._danger, a._pool.filter(func(p): return p.playing).size()])
	print("[Status] vents=%d resources=%d" % [vents.size(), _resource_root.get_child_count()])
