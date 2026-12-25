class_name Fauna
extends RefCounted
## The animals of tools/blender/make_fauna.py: assets/fauna/<id>.glb and its painted
## textures, in the skin of shaders/fauna.gdshader. SWIM says how each one moves; the fish of
## the schools animate by themselves (time_freq), whoever drives a larger one sets the
## instance uniforms swim_phase, swim_amount and turn (and nod, those with a neck).

## wave_len: metres of one bend of the body, amp: how far the tail swings (m), still: how much
## of that the head keeps, flutter: how far the edges of the fins ripple (m); limb_fore, beat_fore:
## where the pectoral fins of a fish that rows with them turn (make_fauna.py prints it), and how
const BRIGHTNESS := 0.70     # of a skin under the tropical sun, unless SWIM says otherwise
const SWIM := {
	"salema": {"wave_len": 0.32, "amp": 0.022, "time_freq": 13.0, "flutter": 0.004},
	"creolefish": {"brightness": 0.62, "wave_len": 0.42, "amp": 0.026, "time_freq": 11.0, "flutter": 0.005},
	"snapper": {"brightness": 0.62, "wave_len": 0.36, "amp": 0.022, "time_freq": 11.0, "flutter": 0.005},
	"angelfish": {"wave_len": 0.48, "amp": 0.016, "time_freq": 6.5, "flutter": 0.006, "limb_fore": Vector3(0.0188, -0.0104, -0.0488), "beat_fore": Vector4(0.80, 0.40, 0.35, 15.0)},
	"surgeonfish": {"wave_len": 0.54, "amp": 0.022, "time_freq": 7.5, "flutter": 0.006, "limb_fore": Vector3(0.0201, -0.0012, -0.0764), "beat_fore": Vector4(0.95, 0.35, 0.40, 13.0)},
	"moorish_idol": {"wave_len": 0.45, "amp": 0.012, "time_freq": 6.5, "flutter": 0.007, "flutter_speed": 4.0, "limb_fore": Vector3(0.0115, -0.0067, -0.0240), "beat_fore": Vector4(0.80, 0.45, 0.35, 18.0)},
	"parrotfish": {"wave_len": 0.75, "amp": 0.020, "time_freq": 5.0, "flutter": 0.010, "limb_fore": Vector3(0.0345, -0.0079, -0.1032), "beat_fore": Vector4(1.00, 0.35, 0.40, 9.0)},
	"soldierfish": {"nocturnal": 1.0, "wave_len": 0.30, "amp": 0.013, "time_freq": 5.0, "flutter": 0.005},
	"grouper": {"wave_len": 1.0, "amp": 0.050, "flutter": 0.014, "flutter_speed": 4.0},
	# the fish of fauna_reef.py: the sergeants in schools, the others each on its own (ReefFish)
	"sergeant": {"wave_len": 0.34, "amp": 0.015, "time_freq": 10.0, "flutter": 0.005, "limb_fore": Vector3(0.0125, -0.0095, -0.0313), "beat_fore": Vector4(0.75, 0.45, 0.35, 18.0)},
	"damselfish": {"wave_len": 0.44, "amp": 0.040, "flutter": 0.007, "limb_fore": Vector3(0.0166, -0.0147, -0.0582), "beat_fore": Vector4(0.50, 0.38, 0.25, 15.0)},
	"hogfish": {"wave_len": 0.60, "amp": 0.042, "flutter": 0.009, "flutter_speed": 6.0, "limb_fore": Vector3(0.0198, -0.0150, -0.0805), "beat_fore": Vector4(0.62, 0.28, 0.28, 16.0)},
	"hogfish_male": {"wave_len": 0.95, "amp": 0.065, "flutter": 0.014, "flutter_speed": 5.0, "limb_fore": Vector3(0.0321, -0.0081, -0.1094), "beat_fore": Vector4(0.62, 0.28, 0.28, 10.0)},
	"puffer": {"wave_len": 0.55, "amp": 0.016, "flutter": 0.020, "flutter_speed": 9.0, "limb_fore": Vector3(0.0449, -0.0034, -0.0410), "beat_fore": Vector4(0.42, 0.55, 0.45, 22.0)},
	"puffer_golden": {"wave_len": 0.55, "amp": 0.016, "flutter": 0.020, "flutter_speed": 9.0, "limb_fore": Vector3(0.0449, -0.0034, -0.0410), "beat_fore": Vector4(0.42, 0.55, 0.45, 22.0)},
	"trumpetfish": {"wave_len": 1.1, "amp": 0.010, "flutter": 0.006, "flutter_speed": 15.0},
	"trumpetfish_yellow": {"wave_len": 1.1, "amp": 0.010, "flutter": 0.006, "flutter_speed": 15.0},
	# the fish of fauna_reef2.py: barberfish and rainbow wrasses in schools, the others each on its own
	"barberfish": {"wave_len": 0.40, "amp": 0.014, "time_freq": 6.5, "flutter": 0.005, "limb_fore": Vector3(0.0103, -0.0062, -0.0237), "beat_fore": Vector4(0.80, 0.40, 0.35, 18.0)},
	"rainbow_wrasse": {"brightness": 0.85, "wave_len": 0.30, "amp": 0.010, "time_freq": 9.0, "flutter": 0.004, "limb_fore": Vector3(0.0053, -0.0028, -0.0262), "beat_fore": Vector4(1.05, 0.35, 0.40, 26.0)},
	"rainbow_wrasse_male": {"brightness": 0.85, "wave_len": 0.36, "amp": 0.013, "time_freq": 8.0, "flutter": 0.005, "limb_fore": Vector3(0.0072, -0.0021, -0.0285), "beat_fore": Vector4(1.05, 0.35, 0.40, 22.0)},
	"hawkfish": {"brightness": 0.85, "wave_len": 0.22, "amp": 0.012, "flutter": 0.003, "flutter_speed": 5.0, "limb_fore": Vector3(0.0050, -0.0051, -0.0177), "beat_fore": Vector4(0.55, 0.30, 0.30, 24.0)},
	"boxfish": {"wave_len": 0.60, "amp": 0.004, "still": 0.02, "flutter": 0.012, "flutter_speed": 15.0, "limb_fore": Vector3(0.0226, -0.0166, -0.0262), "beat_fore": Vector4(0.45, 0.55, 0.45, 26.0)},
	"boxfish_male": {"wave_len": 0.60, "amp": 0.004, "still": 0.02, "flutter": 0.012, "flutter_speed": 15.0, "limb_fore": Vector3(0.0226, -0.0166, -0.0262), "beat_fore": Vector4(0.45, 0.55, 0.45, 26.0)},
	"porcupinefish": {"brightness": 0.62, "wave_len": 0.80, "amp": 0.022, "flutter": 0.022, "flutter_speed": 8.0, "limb_fore": Vector3(0.0563, 0.0054, -0.0600), "beat_fore": Vector4(0.42, 0.55, 0.45, 16.0)},
	# the fish of fauna_reef3.py: snappers and grunts in schools; the others sit on the bottom
	"yellow_snapper": {"wave_len": 0.52, "amp": 0.026, "time_freq": 8.5, "flutter": 0.006},
	"grunt": {"brightness": 0.62, "wave_len": 0.40, "amp": 0.022, "time_freq": 10.0, "flutter": 0.005},
	"blenny": {"brightness": 0.90, "wave_len": 0.13, "amp": 0.013, "flutter": 0.0025, "flutter_speed": 4.0, "limb_fore": Vector3(0.0086, -0.0033, -0.0350), "beat_fore": Vector4(0.50, 0.30, 0.30, 24.0)},
	"scorpionfish": {"brightness": 0.80, "wave_len": 0.36, "amp": 0.024, "flutter": 0.004, "flutter_speed": 2.0, "limb_fore": Vector3(0.0294, -0.0112, -0.0524), "beat_fore": Vector4(0.50, 0.30, 0.30, 8.0),
			"tuck_fore_a": Vector3(-1.05, 0.0, 0.10), "crest": Vector4(0.0219, 1.02, -0.10, 0.72)},
	"lizardfish": {"brightness": 0.85, "wave_len": 0.17, "amp": 0.016, "flutter": 0.002, "flutter_speed": 4.0},
	# the fish of fauna_reef4.py: all in schools but the dog snapper, which is a SeaCreature
	"white_salema": {"brightness": 0.62, "wave_len": 0.24, "amp": 0.015, "time_freq": 14.0, "flutter": 0.003},
	"burrito": {"wave_len": 0.52, "amp": 0.026, "time_freq": 8.5, "flutter": 0.006},
	"mullet": {"brightness": 0.62, "wave_len": 0.44, "amp": 0.032, "time_freq": 10.0, "flutter": 0.005},
	"dog_snapper": {"wave_len": 1.05, "amp": 0.060, "flutter": 0.012, "flutter_speed": 4.0},
	"trevally": {"brightness": 0.62, "wave_len": 0.90, "amp": 0.040, "still": 0.03, "time_freq": 7.0, "flutter": 0.004},
	"black_jack": {"wave_len": 1.05, "amp": 0.046, "still": 0.03, "time_freq": 6.0, "flutter": 0.005},
	# the fish of fauna_ocean.py: barracudas and tunas in schools; the others are SeaCreatures
	"barracuda": {"brightness": 0.62, "wave_len": 0.95, "amp": 0.036, "still": 0.03, "time_freq": 4.6, "flutter": 0.003},
	"tuna": {"brightness": 0.62, "wave_len": 1.7, "amp": 0.075, "still": 0.02, "stiff": 3.4, "time_freq": 9.0, "flutter": 0.003},
	"wahoo": {"brightness": 0.62, "wave_len": 1.7, "amp": 0.085, "still": 0.03, "stiff": 2.7, "flutter": 0.003},
	"sunfish": {"brightness": 1.05, "amp": 0.0, "flutter": 0.0, "wet": 0.35, "limb_fore": Vector3(0.2, 0.02, -0.37), "beat_fore": Vector4(0.10, 0.42, 0.25, 1.6)},
	"sailfish": {"brightness": 0.62, "neck": Vector2(-0.46, 0.36), "wave_len": 3.1, "amp": 0.120, "still": 0.03, "stiff": 2.7, "flutter": 0.004},
	"whitetip": {"wave_len": 1.5, "amp": 0.085, "flutter": 0.0},
	"bullhead": {"wave_len": 0.95, "amp": 0.060, "still": 0.05, "flutter": 0.0, "limb_fore": Vector3(0.0660, -0.0374, -0.1800), "beat_fore": Vector4(0.30, 0.34, 0.20, 1.5)},
	"hammerhead": {"brightness": 0.55, "wave_len": 2.7, "amp": 0.17, "still": 0.10, "flutter": 0.0},
	"galapagos_shark": {"brightness": 0.62, "wave_len": 2.2, "amp": 0.13, "still": 0.08, "flutter": 0.0, "neck": Vector2(-0.42, 0.50),
			"limb_fore": Vector3(0.1342, -0.0826, -0.3936), "tuck_fore_a": Vector3(0.0, 0.0, -0.75)},
	# the sharks of fauna_sharks.py, and the remora that rides on them
	"blacktip": {"brightness": 0.62, "wave_len": 1.45, "amp": 0.080, "still": 0.07, "flutter": 0.0, "neck": Vector2(-0.28, 0.32),
			"limb_fore": Vector3(0.0989, -0.0620, -0.2542), "tuck_fore_a": Vector3(0.0, 0.0, -0.75)},
	"silky": {"brightness": 0.62, "wave_len": 2.2, "amp": 0.13, "still": 0.08, "flutter": 0.0, "neck": Vector2(-0.44, 0.50),
			"limb_fore": Vector3(0.1234, -0.0745, -0.4273), "tuck_fore_a": Vector3(0.0, 0.0, -0.75)},
	"tiger_shark": {"brightness": 0.62, "wave_len": 3.5, "amp": 0.24, "still": 0.08, "flutter": 0.0, "neck": Vector2(-0.72, 0.80),
			"limb_fore": Vector3(0.3000, -0.1922, -0.6572), "tuck_fore_a": Vector3(0.0, 0.0, -0.60)},
	"whale_shark": {"brightness": 0.62, "wave_len": 13.0, "amp": 0.95, "still": 0.05, "stiff": 2.2, "flutter": 0.0, "wet": 0.40, "limb_fore": Vector3(0.9634, -0.4800, -2.7360)},
	"remora": {"brightness": 0.80, "wave_len": 0.45, "amp": 0.020, "flutter": 0.004},
	"eagle_ray": {"flap": 0.42, "wing_span": 1.0, "amp": 0.0, "flutter": 0.0},
	"manta": {"brightness": 0.62, "flap": 0.92, "wing_span": 2.184, "wing_lift": 0.30, "amp": 0.0, "flutter": 0.0, "wet": 0.45, "jaw_hinge": Vector3(0.0, -0.0585, -0.2925), "jaw_max": 0.52, "skull": 0.0,
			"lobe_root": Vector3(0.3822, 0.0429, -0.7312), "lobe_long": 0.6142},
	# the rays of fauna_rays.py: devil rays (the small ones in schools) and cownoses beat their
	# wings; the stingrays swim with a wave along the rim of their disc (disc.gdshader)
	"devil_ray": {"flap": 0.21, "wing_span": 0.510, "wing_lift": 0.20, "amp": 0.0, "flutter": 0.0, "wet": 0.45, "time_freq": 5.2, "jaw_hinge": Vector3(0.0, -0.0180, -0.1680), "jaw_max": 0.50, "skull": 0.0,
			"lobe_root": Vector3(0.0672, 0.0096, -0.2424), "lobe_long": 0.1290},
	"sicklefin_ray": {"flap": 0.50, "wing_span": 1.300, "wing_lift": 0.25, "amp": 0.0, "flutter": 0.0, "wet": 0.45, "jaw_hinge": Vector3(0.0, -0.0408, -0.3328), "jaw_max": 0.50, "skull": 0.0,
			"lobe_root": Vector3(0.1834, 0.0245, -0.5271), "lobe_long": 0.3505},
	"cownose_ray": {"flap": 0.20, "wing_span": 0.475, "wing_lift": 0.10, "amp": 0.0, "flutter": 0.0, "time_freq": 5.6},
	"stingray": {"amp": 0.0, "flutter": 0.0, "wet": 0.40, "disc": Vector4(0.085, 7.4, 0.0, 0.46), "whip": Vector3(0.0138, 0.2931, 1.4224)},
	"marbled_ray": {"amp": 0.0, "flutter": 0.0, "wet": 0.40, "disc": Vector4(0.125, 4.9, 0.0, 0.72), "whip": Vector3(0.0281, 0.4503, 1.6041)},
	"turtle": {"amp": 0.0, "flutter": 0.0, "neck": Vector2(-0.36, 0.11), "limb_fore": Vector3(0.19, 0.0, -0.25), "beat_fore": Vector4(0.62, 0.30, 0.45, 1.3),
			"limb_hind": Vector3(0.08, -0.003, 0.40), "beat_hind": Vector4(0.12, 0.26, 0.10, 1.0)},
	"sea_lion": {"upright": 1.0, "wave_len": 2.5, "amp": 0.055, "still": 0.12, "flutter": 0.0, "wet": 0.8, "neck": Vector2(-0.30, 0.30), "limb_fore": Vector3(0.145, -0.09, -0.17),
			"beat_fore": Vector4(0.55, 0.30, 0.45, 1.0), "limb_hind": Vector3(0.03, 0.003, 0.80), "beat_hind": Vector4(0.20, 0.12, 0.10, 1.5)},
	"penguin": {"brightness": 0.78, "amp": 0.0, "flutter": 0.0, "wet": 0.50, "limb_fore": Vector3(0.050, 0.003, -0.030), "beat_fore": Vector4(0.62, 0.14, 0.34, 4.5), "limb_hind": Vector3(0.029, -0.030, 0.162),
			"tuck_fore_a": Vector3(-0.7782, -0.4445, -1.3389), "jaw_hinge": Vector3(0.0, -0.003, -0.181), "jaw_max": 0.60, "skull": 0.0,
			"tail_root": Vector3(0.0, 0.009, 0.172), "neck_line": Vector4(-0.064, 0.076, 0.0, 0.50)},
	"seahorse": {"brightness": 1.0, "amp": 0.0, "flutter": 0.0028, "flutter_speed": 26.0},
	"iguana": {"brightness": 1.0, "amp": 0.085, "wave_len": 0.85, "still": 0.05, "flutter": 0.0, "wet": 0.6, "gait": 1.0, "neck": Vector2(-0.125, 0.12), "hip": 0.16,
			"limb_fore": Vector3(0.057, -0.010, -0.135), "joint_fore": Vector3(0.116, -0.003, -0.120), "beat_fore": Vector4(0.20, -0.42, 0.0, 0.0),
			"limb_hind": Vector3(0.041, -0.006, 0.112), "joint_hind": Vector3(0.112, 0.005, 0.072), "beat_hind": Vector4(0.17, -0.38, 0.0, 0.0),
			"tuck_fore_a": Vector3(0.220, -0.867, -0.268), "tuck_fore_b": Vector3(-1.375, -2.045, 0.288),
			"tuck_hind_a": Vector3(0.089, -1.652, -0.266), "tuck_hind_b": Vector3(-0.656, -0.952, 0.436)},
	# the shellfish (fauna_shell.py) only move what is soft in them: feelers and spines
	"slipper_lobster": {"brightness": 0.80, "amp": 0.0, "flutter": 0.006, "flutter_speed": 1.6, "wet": 0.6},
	"green_urchin": {"brightness": 0.85, "amp": 0.0, "flutter": 0.0011, "flutter_speed": 1.1},
	"pearl_oyster": {"brightness": 0.95, "amp": 0.0},
	"batfish": {"amp": 0.004, "wave_len": 0.5, "flutter": 0.002, "flutter_speed": 3.0},
	# the morays (fauna_eel.py, moray.gd): their bodies lie along a line, their jaws open
	"moray_green": {"brightness": 0.95, "amp": 0.0, "flutter": 0.004, "flutter_speed": 1.6, "wet": 0.6, "jaw_hinge": Vector3(0.0, -0.0170, 0.0707), "jaw_max": 0.62, "skull": -0.22},
	"moray_jewel": {"brightness": 0.80, "amp": 0.0, "flutter": 0.002, "flutter_speed": 1.6, "wet": 0.6, "jaw_hinge": Vector3(0.0, -0.0059, 0.0404), "jaw_max": 0.62, "skull": -0.22},
	"moray_dovii": {"brightness": 0.95, "amp": 0.0, "flutter": 0.004, "flutter_speed": 1.6, "wet": 0.6, "jaw_hinge": Vector3(0.0, -0.0113, 0.0689), "jaw_max": 0.62, "skull": -0.22},
	"moray_zebra": {"brightness": 0.95, "amp": 0.0, "flutter": 0.002, "flutter_speed": 1.6, "wet": 0.6, "jaw_hinge": Vector3(0.0, -0.0112, 0.0354), "jaw_max": 0.40, "skull": -0.22},
	# whoever walks on hard legs (crawler.gd)
	"spiny_lobster_red": {"brightness": 1.30, "amp": 0.0, "flutter": 0.0, "wet": 0.45},
	"spiny_lobster_green": {"brightness": 1.25, "amp": 0.0, "flutter": 0.0, "wet": 0.45},
	"zayapa": {"brightness": 0.68, "amp": 0.0, "flutter": 0.0, "wet": 0.35},
	"octopus": {"brightness": 0.62, "wet": 0.40},
	# the invented one, driven by vent_wraith.gd
	"wraith": {"brightness": 1.0, "wave_len": 7.0, "amp": 0.55, "flutter": 0.055, "flutter_speed": 2.6, "wet": 0.75, "caustic_strength": 0.8,
			"jaw_hinge": Vector3(0.0, -0.37, -0.82), "jaw_max": 0.62, "skull": -0.30},
}

static var _meshes := {}
static var _roaming := {}
static var _rigs := {}


static func shader_of(id: String) -> String:
	if id.begins_with("moray"):
		return "eel"
	if id.begins_with("spiny") or id == "zayapa":
		return "shell"
	if id == "porcupinefish":
		return "porcupine"
	if id in ["devil_ray", "sicklefin_ray"]:
		return "manta"
	if id in ["stingray", "marbled_ray"]:
		return "disc"
	return id if id in ["wraith", "octopus", "manta", "penguin", "sunfish", "sailfish"] else "fauna"


static func has(id: String) -> bool:
	return SWIM.has(id)


## The mesh of an animal with its skin on: the imported one, that keeps its levels of detail.
static func mesh(id: String) -> Mesh:
	if _meshes.has(id):
		return _meshes[id]
	var scene := (load("res://assets/fauna/%s.glb" % id) as PackedScene).instantiate()
	var body := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var out := body.mesh
	out.resource_name = id
	out.surface_set_material(0, _skin(id, out.get_aabb()))
	scene.free()
	_meshes[id] = out
	return out


## The mesh of a model that goes with another one, without a skin of its own.
static func bare(id: String) -> Mesh:
	if not _meshes.has(id):
		var scene := (load("res://assets/fauna/%s.glb" % id) as PackedScene).instantiate()
		_meshes[id] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
	return _meshes[id]


static func _skin(id: String, box: AABB) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader_of(id))
	for map: String in ["albedo", "normal", "look"]:
		m.set_shader_parameter(map + "_tex", load("res://assets/fauna/%s_%s.png" % [id, map]))
	m.set_shader_parameter("z_head", box.position.z)
	m.set_shader_parameter("body_length", box.size.z)
	m.set_shader_parameter("brightness", BRIGHTNESS)
	for k: String in SWIM[id]:
		m.set_shader_parameter(k, SWIM[id][k])
	if shader_of(id) == "shell":
		rig_up(m, id)
	elif id == "octopus":
		OctopusBody.still(m)
	elif shader_of(id) == "disc":
		m.set_shader_parameter("grain_tex", load("res://assets/textures/seafloor/grain.png"))
		m.set_shader_parameter("macro", Terrain.macro_tex())
	return m


## Where the joints of a lobster or a crab are, as tools/blender/fauna_crab.py wrote it: "hip",
## "knee" and "foot" of each leg, and the roots of its antennae, its claws and its tail.
static func rig(id: String) -> Dictionary:
	if not _rigs.has(id):
		var got: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/fauna/%s_rig.json" % id))
		var out := {}
		for i in 3:
			var points := PackedVector3Array()
			for leg: Array in got["legs"]:
				points.append(Vector3(leg[i][0], leg[i][1], leg[i][2]))
			out[["hip", "knee", "foot"][i]] = points
		for k: String in got:
			if k != "legs":
				out[k] = Vector3(got[k][0], got[k][1], got[k][2]) if got[k] is Array else float(got[k])
		_rigs[id] = out
	return _rigs[id]


## Tells a skin of shell.gdshader about them, and stands it on its feet.
static func rig_up(m: ShaderMaterial, id: String) -> void:
	var r := rig(id)
	m.set_shader_parameter("hip_at", r["hip"])
	m.set_shader_parameter("knee_at", r["knee"])
	m.set_shader_parameter("foot_rest", r["foot"])
	m.set_shader_parameter("foot_at", r["foot"])
	for k: String in ["horn", "whip", "claw", "tail"]:
		if r.has(k):
			m.set_shader_parameter(k + "_root", r[k])
	if r.has("tail_long"):
		m.set_shader_parameter("tail_long", r["tail_long"])


## The skin of the fish that live round a rock (WorldDecor._emit_residents): the shader takes
## each one on its round.
static func roaming(id: String) -> ShaderMaterial:
	if not _roaming.has(id):
		var m := mesh(id).surface_get_material(0).duplicate() as ShaderMaterial
		m.set_shader_parameter("roam", 1.0)
		_roaming[id] = m
	return _roaming[id]
