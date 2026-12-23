class_name Fauna
extends RefCounted
## The animals of tools/blender/make_fauna.py: assets/fauna/<id>.glb and its painted
## textures, in the skin of shaders/fauna.gdshader. SWIM says how each one moves; the fish of
## the schools animate by themselves (time_freq), whoever drives a larger one sets the
## instance uniforms swim_phase, swim_amount and turn (and nod, those with a neck).

## wave_len: metres of one bend of the body, amp: how far the tail swings (m), still: how much
## of that the head keeps, flutter: how far the edges of the fins ripple (m)
const BRIGHTNESS := 0.70     # of a skin under the tropical sun, unless SWIM says otherwise
const SWIM := {
	"salema": {"wave_len": 0.32, "amp": 0.022, "time_freq": 13.0, "flutter": 0.004},
	"creolefish": {"brightness": 0.62, "wave_len": 0.42, "amp": 0.026, "time_freq": 11.0, "flutter": 0.005},
	"snapper": {"brightness": 0.62, "wave_len": 0.36, "amp": 0.022, "time_freq": 11.0, "flutter": 0.005},
	"angelfish": {"wave_len": 0.48, "amp": 0.016, "time_freq": 6.5, "flutter": 0.006},
	"surgeonfish": {"wave_len": 0.54, "amp": 0.022, "time_freq": 7.5, "flutter": 0.006},
	"moorish_idol": {"wave_len": 0.45, "amp": 0.012, "time_freq": 6.5, "flutter": 0.007, "flutter_speed": 4.0},
	"parrotfish": {"wave_len": 0.75, "amp": 0.020, "time_freq": 5.0, "flutter": 0.010},
	"soldierfish": {"nocturnal": 1.0, "wave_len": 0.30, "amp": 0.013, "time_freq": 5.0, "flutter": 0.005},
	"grouper": {"wave_len": 1.0, "amp": 0.050, "flutter": 0.014, "flutter_speed": 4.0},
	"whitetip": {"wave_len": 1.5, "amp": 0.085, "flutter": 0.0},
	"hammerhead": {"brightness": 0.55, "wave_len": 2.7, "amp": 0.17, "still": 0.10, "flutter": 0.0},
	"eagle_ray": {"flap": 0.42, "wing_span": 1.0, "amp": 0.0, "flutter": 0.0},
	"turtle": {"amp": 0.0, "flutter": 0.0, "neck": Vector2(-0.36, 0.11), "limb_fore": Vector3(0.19, 0.0, -0.25), "beat_fore": Vector4(0.62, 0.30, 0.45, 1.3),
			"limb_hind": Vector3(0.08, -0.003, 0.40), "beat_hind": Vector4(0.12, 0.26, 0.10, 1.0)},
	"sea_lion": {"upright": 1.0, "wave_len": 2.5, "amp": 0.055, "still": 0.12, "flutter": 0.0, "wet": 0.8, "neck": Vector2(-0.30, 0.30), "limb_fore": Vector3(0.145, -0.09, -0.17),
			"beat_fore": Vector4(0.55, 0.30, 0.45, 1.0), "limb_hind": Vector3(0.03, 0.003, 0.80), "beat_hind": Vector4(0.20, 0.12, 0.10, 1.5)},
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
	# the invented one, driven by vent_wraith.gd
	"wraith": {"brightness": 1.0, "wave_len": 7.0, "amp": 0.55, "flutter": 0.055, "flutter_speed": 2.6, "wet": 0.75, "caustic_strength": 0.8,
			"jaw_hinge": Vector3(0.0, -0.37, -0.82), "jaw_max": 0.62, "skull": -0.30},
}

static var _meshes := {}
static var _roaming := {}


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


static func _skin(id: String, box: AABB) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % ("wraith" if id == "wraith" else "fauna"))
	for map: String in ["albedo", "normal", "look"]:
		m.set_shader_parameter(map + "_tex", load("res://assets/fauna/%s_%s.png" % [id, map]))
	m.set_shader_parameter("z_head", box.position.z)
	m.set_shader_parameter("body_length", box.size.z)
	m.set_shader_parameter("brightness", BRIGHTNESS)
	for k: String in SWIM[id]:
		m.set_shader_parameter(k, SWIM[id][k])
	return m


## The skin of the fish that live round a rock (WorldDecor._emit_residents): the shader takes
## each one on its round.
static func roaming(id: String) -> ShaderMaterial:
	if not _roaming.has(id):
		var m := mesh(id).surface_get_material(0).duplicate() as ShaderMaterial
		m.set_shader_parameter("roam", 1.0)
		_roaming[id] = m
	return _roaming[id]
