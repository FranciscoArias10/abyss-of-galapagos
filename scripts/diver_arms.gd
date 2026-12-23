class_name DiverArms
extends Node3D
## First-person hand gestures, laid over the motion-captured clips of the
## diver's body (DiverBody): the left wrist comes up to the face to read the
## dive computer while the rest of the body keeps swimming or walking, the
## right hand wipes the water off the visor when you surface (the drops clear
## where it has passed, HUD.wipe_mask), brings what you eat to the mouth and
## reaches out to take what you harvest; both hands take the mask off the face
## and put it back on (a 3D mask they hold by the sides, which takes over from
## the HUD's frame); swimming at the surface the arms stroke over the water
## (front crawl, reversed when you swim backward). Each gesture is a two-bone IK pose worked out in camera space
## and blended over the animated arm by a SkeletonModifier3D, so it always lands
## after the clip. The dive computer sits on the left forearm; Tab / I raises
## it and it shows the inventory. (Child of the camera.)

const FINGER_NAMES := ["index", "middle", "ring", "pinky"]
const WATCH_AT := 0.8          # watch position along the forearm (0 elbow, 1 wrist)
# where the watch / forearm projector sits (camera space) when you open the ARK-style wrist hologram
const LOOK_WATCH := Vector3(-0.18, -0.17, -0.30)
const LOOK_DIR := Vector3(0.95, 0.14, -0.30)   # forearm lifted cleanly in the lower-left view, projecting upward
# swimming flat underwater the breaststroke pulls under the chest, out of sight:
# the arms turn up (DiverBody.swim_turn) and in at the shoulder so it plays in front of you
const SWIM_IN := 0.42
const SWIM_CLEAR := 0.3        # the palms never pass closer than this to the eyes
# front crawl at the surface, RIGHT arm, relative to actual shoulder in body-horizon
# space (units = fraction of full arm reach up + fore, so the elbow never hyper-locks).
# 8 evenly spaced cyclic waypoints sampled with periodic Catmull-Rom (C1 smooth velocity):
#   [offset_R, palm_roll_rad, elbow_high (0..1), wrist_flex_rad]
const CRAWL_KEYS := [
	[Vector3(-0.08, -0.04, -0.84), -0.30, 0.55, -0.16],   # 0.000 water entry: clean finger-first slice
	[Vector3(-0.06, -0.32, -0.78),  0.05, 0.30, -0.24],   # 0.125 early catch: high-elbow anchor
	[Vector3(-0.10, -0.64, -0.44),  0.15, 0.05, -0.20],   # 0.250 mid pull: bent-elbow insweep under chest
	[Vector3( 0.08, -0.58, -0.06),  0.42, 0.15, -0.10],   # 0.375 push finish: accelerating past ribs/hip
	[Vector3( 0.28, -0.24,  0.10),  0.75, 0.72,  0.16],   # 0.500 release/exit: edgewise slip out at hip
	[Vector3( 0.34,  0.14, -0.16),  0.55, 1.00,  0.22],   # 0.625 early recovery: high-elbow lift
	[Vector3( 0.26,  0.24, -0.50),  0.20, 0.92,  0.10],   # 0.750 mid recovery: sweeping forward over waves
	[Vector3( 0.08,  0.16, -0.76), -0.18, 0.72, -0.06],   # 0.875 late recovery: extending into entry
]
# backward surface swimming: controlled low sculling / reverse breaststroke push
# (hands stay below chin height near the water surface, never swinging across the sky)
const BACK_SCULL_KEYS := [
	[Vector3( 0.02, -0.24, -0.42),  0.10, 0.10, -0.14],   # 0.000 gather in front of chest
	[Vector3( 0.10, -0.12, -0.68),  0.22, 0.14, -0.24],   # 0.167 forward push against water
	[Vector3( 0.28, -0.10, -0.66),  0.40, 0.16, -0.20],   # 0.333 outward sweep
	[Vector3( 0.42, -0.22, -0.46),  0.55, 0.14, -0.06],   # 0.500 finish sweep at side
	[Vector3( 0.34, -0.34, -0.24),  0.25, 0.08,  0.08],   # 0.667 feather edgewise back
	[Vector3( 0.14, -0.32, -0.26),  0.08, 0.08,  0.00],   # 0.833 glide inward
]

# --- what the hands hold ---
# The right hand on each thing, in that thing's space (m; x right, y up, z towards
# the diver): the wrist, the hand's direction, the back of the hand and the finger
# joints in radians ([spread, curl 1, 2, 3], and [opposition, spread, curl 1, 2, 3]
# for the thumb). Fitted by contact in Blender (tools/blender/fit_grip.py); the left
# hand mirrors it.
const GRIPS := {
	"mask": [Vector3(0.134, -0.070, 0.040), Vector3(-0.255, 0.868, -0.425), Vector3(0.921, 0.137, -0.364), [[-0.29, 0.26, 0.44, 0.31], [-0.33, 0.33, 0.83, 0.34], [-0.29, 0.58, 0.97, 0.28], [0.01, 0.74, 0.65, 0.36], [0.07, 0.17, -0.55, 0.70, 0.56]]],
	"oyster": [Vector3(0.067, -0.042, 0.068), Vector3(-0.720, 0.194, -0.667), Vector3(-0.035, -0.999, -0.020), [[-0.30, -0.12, 0.36, 0.54], [0.07, -0.14, 0.52, 0.48], [-0.05, -0.06, 0.70, 0.47], [-0.13, 0.54, 0.28, 0.12], [0.25, -0.04, -0.43, 0.36, 0.66]]],
	"ulva": [Vector3(0.061, -0.056, 0.046), Vector3(-0.469, 0.326, -0.821), Vector3(0.853, -0.011, -0.522), [[-0.22, 0.82, 1.43, 0.64], [0.16, 1.34, 0.90, 0.61], [-0.23, 1.13, 0.90, 0.67], [0.17, 1.37, 0.72, 0.27], [-0.05, 0.52, -0.36, 0.17, 0.09]]],
	"visor": [Vector3(-0.002, -0.093, -0.024), Vector3(0.019, 1.000, -0.013), Vector3(-0.021, -0.013, -1.000), [[-0.11, -0.03, 0.21, 0.11], [0.14, -0.01, 0.05, 0.00], [0.29, 0.03, -0.01, 0.01], [0.50, 0.16, -0.01, 0.03], [0.27, 0.02, -0.60, 0.14, 0.10]]],
}
const OPEN_FINGERS := [[-0.10, 0.10, 0.22, 0.12], [-0.02, 0.10, 0.25, 0.14], [0.05, 0.14, 0.28, 0.16],
		[0.12, 0.18, 0.30, 0.18], [-0.10, -0.25, -0.10, 0.10, 0.10]]
const GRIP_ELBOW := Vector3(0.7, -0.75, 0.2)       # where the elbow points (body space)
# --- drowning (_drowning_arm) ---
# fingers as in OPEN_FINGERS: strained wide open for the light, and with nobody in them
const SPREAD_FINGERS := [[0.24, -0.42, -0.34, -0.16], [0.07, -0.46, -0.36, -0.16], [-0.12, -0.42, -0.36, -0.16],
		[-0.32, -0.34, -0.32, -0.14], [0.0, 0.42, -0.10, -0.10, -0.10]]
const LIMP_FINGERS := [[0.05, 0.02, 0.24, 0.16], [0.0, 0.12, 0.34, 0.2], [-0.05, 0.22, 0.42, 0.24],
		[-0.10, 0.28, 0.46, 0.24], [0.0, 0.1, 0.05, 0.15, 0.15]]
# seconds, the wrist in camera space (right arm; x mirrored for the left), where the
# fingers point and the back of the hand
const DROWN_REACH := [
	[0.0, Vector3(0.17, -0.20, -0.25), Vector3(0.0, 0.75, -0.65), Vector3(0.3, 0.55, 0.8)],
	[0.45, Vector3(0.18, -0.17, -0.24), Vector3(0.0, 0.85, -0.55), Vector3(0.25, 0.5, 0.85)],
	[1.75, Vector3(0.075, -0.035, -0.30), Vector3(-0.08, 0.80, -0.60), Vector3(0.12, 0.58, 0.80)],
	[2.15, Vector3(0.078, -0.042, -0.295), Vector3(-0.08, 0.77, -0.63), Vector3(0.12, 0.61, 0.78)],
	[2.65, Vector3(0.045, 0.02, -0.325), Vector3(-0.06, 0.84, -0.54), Vector3(0.10, 0.52, 0.84)],
	[3.1, Vector3(0.045, 0.02, -0.325), Vector3(-0.06, 0.84, -0.54), Vector3(0.10, 0.52, 0.84)],
	[4.9, Vector3(0.115, -0.085, -0.265), Vector3(-0.30, 0.42, -0.86), Vector3(0.05, 0.90, 0.42)],
	[8.0, Vector3(0.20, -0.05, -0.23), Vector3(-0.25, 0.30, -0.92), Vector3(0.20, 0.93, 0.30)],
]
const DROWN_SLACK := [
	[0.0, Vector3(0.20, -0.05, -0.34), Vector3(0.0, 0.7, -0.7), Vector3(0.3, 0.6, 0.75)],
	[0.9, Vector3(0.23, -0.24, -0.22), Vector3(-0.2, 0.1, -0.97), Vector3(0.35, 0.92, 0.1)],
	[3.4, Vector3(0.27, -0.19, -0.24), Vector3(-0.15, 0.25, -0.95), Vector3(0.35, 0.9, 0.2)],
	[8.0, Vector3(0.29, -0.02, -0.24), Vector3(-0.2, 0.35, -0.91), Vector3(0.3, 0.9, 0.3)],
]
const REACH_VIA := Vector3(0.225, -0.20, -0.20)    # the hands come up in front of the chest, then in to the temples
const MASK_GLASS := 0.0689                         # half width of the held mask's glass (GLASS_A in make_gear.py)
const MASK_HELD := Vector3(0.004, -0.036, -0.232)  # held in front of the eyes (camera space)
const MASK_LOW := Vector3(0.055, -0.35, -0.21)     # on its way to the belt, out of sight
# --- eating (Player.eat_food) ---
# the food in camera space: where the hand shows it and its pitch, then at the lips
const EAT_POSES := {
	"oyster": [Vector3(0.040, -0.088, -0.200), 0.30, Vector3(0.012, -0.088, -0.075), 0.84],
	"ulva": [Vector3(0.045, -0.125, -0.205), 0.12, Vector3(0.015, -0.142, -0.085), 0.75],
}
const HELD_FOOD := {"edible_clam": "oyster", "sea_lettuce": "ulva", "green_urchin": "urchin", "slipper_lobster": "lobster"}
const LIKE_OYSTER := ["urchin", "lobster"]         # held and eaten as the oyster is: a bowl with its flesh
const EAT_BAG := Vector3(0.17, -0.36, -0.12)       # the bag at the hip, out of sight
const EAT_BITE := 1.10
const EAT_TIME := 1.70
# --- wiping the visor when the head comes out of the water ---
# the way of the knuckles over the glass, from the right to the lower left (a curve,
# camera space), and how much the hand leans to the left at both ends of it
const WIPE_PATH := [Vector3(0.26, 0.03, -0.150), Vector3(0.02, 0.15, -0.140), Vector3(-0.16, -0.125, -0.150)]
const WIPE_LEAN := Vector2(-0.14, 1.29)
const WIPE_REACH := Vector3(0.976, -1.755, 2.806)  # the arc its fingertips leave: centre and radius, at 1 m
const WIPE_TIME := 1.10
const WIPE_WAIT := 3.0       # s after surfacing the hand still comes

@export_group("Surface & Airborne Animation")
@export var crawl_torso_roll := 0.36           # total spine + chest roll amplitude in front crawl (rad)
@export var crawl_clavicle_reach := 0.16       # clavicle forward protraction amplitude (rad)
@export var crawl_clavicle_shrug := 0.12       # clavicle lift during high-elbow recovery (rad)
@export var crawl_flutter_amp := 0.24          # hip pitch amplitude for surface flutter kick (rad)
@export var crawl_blend_speed := 3.8           # transition speed into/out of surface crawl (1/s)
@export var air_blend_speed := 5.5             # transition speed into airborne balance pose (1/s)
@export var finger_motion := 1.0               # organic finger cascade & wave articulation while swimming / airborne

var player: Player
var body: DiverBody
var watch_open := false
var watch := 0.0               # 0 = arm in the clip, 1 = watch raised to the face
var _arms := []                # per side: dictionary of bones, rest frames, watch pivot
var _legs := []                # per side: thigh/shin/foot bone indices, lengths & rest frames
var _torso := {}               # spine, chest, neck bone indices for crawl body roll
var _face: Control
var _vp: SubViewport
var _screen: MeshInstance3D    # the dial's display (turns upright when the wrist is raised)
var _screen_base := Transform3D.IDENTITY
var _holo_beam: MeshInstance3D # 3D glowing cyan holographic projector cone rising from the wrist computer
var _upper := 0.3              # arm segment lengths (skeleton units)
var _fore := 0.24
var _time := 0.0
var _grab := 99.0              # seconds since the right hand reached out to take something
var _eat := 99.0               # seconds into bringing food to the mouth
var _eat_kind := "oyster"      # what the hand holds (EAT_POSES)
var _eat_next := ""            # asked for while the hands were busy
var _eat_free := 1.0           # 0: the hand has left the food for something else
var _food_v := Vector3.INF     # the speed it falls at once let go (INF: in the hand)
var _w := 0.0                  # gesture weights this frame
var _wipe := 99.0              # seconds into wiping the visor
var _wipe_due := 0.0           # > 0: there is water on the glass and the hand has not come yet
var _wipe_free := 1.0          # 0: the hand has something better to do
var _wipe_w := 0.0
var _mask_u := 0.0             # point of the mask gesture the hands are at (Player.mask_move)
var _mask_hands := 1.0         # fades the hands out when the gesture is cut short
var _held: Node3D              # the 3D mask while it is in the hands
var _held_mesh: MeshInstance3D
var _held_tier := -1
var _focus: CameraAttributesPractical   # blurs what is right in front of the eyes during the gesture
var _strap: Node3D             # its strap, hinged at the buckles
var _strap_a := 0.0            # strap angle (0 round the head, PI/2 hanging) and its speed
var _strap_v := 0.0
var _eat_w := 0.0
var _food: Node3D              # what the right hand eats: one child for each kind
var _flesh := {}               # what the hand holds -> what is eaten of it
var _crouch := 0.0             # smoothed procedural crouch leg/spine blend (out of water only)
var _gw := 0.0
var _drown := 0.0              # 0 .. 1: out of air, clawing for the surface
var _claw := 0.0               # its strokes, in turns
var _crawl := 0.0              # 0 .. 1: forward surface front crawl
var _back_swim := 0.0          # 0 .. 1: backward surface sculling
var _air := 0.0                # 0 .. 1: airborne balance / fall brace (no mid-air swimming)
var _curl := [0.45, 0.45]
var _thumb_tuck := [0.0, 0.0]
static var _mats := {}


static func _m(id: String) -> Material:
	if _mats.is_empty():
		var sh: Shader = load("res://shaders/neoprene.gdshader")
		var suit := ShaderMaterial.new()
		suit.shader = sh
		suit.set_shader_parameter("uv_aspect", 1.4)
		suit.set_shader_parameter("base_color", Color(0.085, 0.095, 0.115))
		suit.set_shader_parameter("panel_color", Color(0.16, 0.2, 0.25))
		_mats["suit"] = suit
		var glove := ShaderMaterial.new()
		glove.shader = sh
		glove.set_shader_parameter("base_color", Color(0.11, 0.115, 0.125))
		glove.set_shader_parameter("panel", 0.0)
		glove.set_shader_parameter("grip", 0.35)
		glove.set_shader_parameter("knit_scale", 55.0)
		glove.set_shader_parameter("uv_aspect", 1.3)
		glove.set_shader_parameter("wet", 0.8)
		_mats["glove"] = glove
		var pad := ShaderMaterial.new()
		pad.shader = sh
		pad.set_shader_parameter("base_color", Color(0.035, 0.04, 0.05))
		pad.set_shader_parameter("panel", 0.0)
		pad.set_shader_parameter("grip", 0.6)
		pad.set_shader_parameter("knit_scale", 40.0)
		_mats["pad"] = pad
		var stripe := StandardMaterial3D.new()
		stripe.albedo_color = Color(0.95, 0.42, 0.05)
		stripe.roughness = 0.4
		stripe.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["stripe"] = stripe
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color(0.42, 0.44, 0.46)
		steel.metallic = 0.9
		steel.roughness = 0.42
		_mats["steel"] = steel
		var rubber := StandardMaterial3D.new()
		rubber.albedo_color = Color(0.03, 0.035, 0.04)
		rubber.roughness = 0.6
		rubber.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["rubber"] = rubber
		var pane := StandardMaterial3D.new()   # tempered glass of the held mask
		pane.albedo_color = Color(0.55, 0.82, 0.88, 0.14)
		pane.roughness = 0.06
		pane.metallic_specular = 0.7
		pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pane.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["pane"] = pane
		var silicone := StandardMaterial3D.new()   # black skirt and strap, like the HUD's frame
		silicone.albedo_color = Color(0.022, 0.026, 0.031)
		silicone.roughness = 0.6
		silicone.metallic_specular = 0.34
		_mats["silicone"] = silicone
		var lume := StandardMaterial3D.new()   # the Mk3's lights, dim enough to look at up close
		lume.albedo_color = Color(0.12, 0.5, 0.55)
		lume.roughness = 0.4
		lume.emission_enabled = true
		lume.emission = Color(0.3, 0.95, 1.0)
		lume.emission_energy_multiplier = 0.55
		_mats["lume"] = lume
		var button := StandardMaterial3D.new()
		button.albedo_color = Color(0.9, 0.35, 0.05)
		button.roughness = 0.35
		_mats["button"] = button
	return _mats[id]


## Tapered tube from z=0 to z=-1 (scaled along z to the bone length), with
## UVs around (x) and along (y) the limb for the neoprene shader.
static func _bone_mesh(r0: float, r1: float, bulge := 0.12) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 20
	var rings := 8
	for k in rings:
		var z0 := -float(k) / rings
		var z1 := -float(k + 1) / rings
		var ra := lerpf(r0, r1, float(k) / rings) * (1.0 + bulge * sin(PI * float(k) / rings))
		var rb := lerpf(r0, r1, float(k + 1) / rings) * (1.0 + bulge * sin(PI * float(k + 1) / rings))
		for s in sides:
			var u0 := float(s) / sides
			var u1 := float(s + 1) / sides
			var n0 := Vector3(cos(TAU * u0), sin(TAU * u0) * 0.85, 0)
			var n1 := Vector3(cos(TAU * u1), sin(TAU * u1) * 0.85, 0)
			var v0 := float(k) / rings
			var v1 := float(k + 1) / rings
			for v in [[n0, ra, z0, u0, v0], [n1, rb, z1, u1, v1], [n1, ra, z0, u1, v0], [n0, ra, z0, u0, v0], [n0, rb, z1, u0, v1], [n1, rb, z1, u1, v1]]:
				st.set_normal((v[0] as Vector3).normalized())
				st.set_uv(Vector2(v[3], v[4]))
				st.add_vertex(v[0] * float(v[1]) + Vector3(0, 0, v[2]))
	st.generate_tangents()
	return st.commit()


static func _mesh(parent: Node3D, mesh: Mesh, mat: String, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _m(mat)
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


func setup(p: Player) -> void:
	player = p
	body = p.body
	var skel := body.character.skeleton
	_torso = {
		"spine": skel.find_bone("spine"),
		"chest": skel.find_bone("chest"),
		"neck": skel.find_bone("neck"),
	}
	for side in [-1.0, 1.0]:
		var sfx := ".R" if side > 0.0 else ".L"
		var arm := {"side": side, "sfx": sfx}
		var piv := Node3D.new()   # follows the forearm: carries the watch
		add_child(piv)
		arm["fore"] = piv
		_rig_arm(arm, skel)
		if side < 0.0:
			_build_watch(piv)
		_arms.append(arm)
		var leg := {"side": side, "sfx": sfx}
		_rig_leg(leg, skel)
		_legs.append(leg)
	_build_held_mask()
	_build_food()
	# own render layer so the head-mounted flashlight does not blow it out
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = 2
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mod := _ArmPose.new()
	mod.arms = self
	skel.add_child(mod)


## Bone indices, rest frames (skeleton space) and finger curl axes of one
## arm. Rest frames: segment direction + elbow hinge axis (arm hangs in the
## A-pose, elbow flexes forward), so IK frames built the same way map onto them.
func _rig_arm(arm: Dictionary, skel: Skeleton3D) -> void:
	var sfx: String = arm["sfx"]
	var side: float = arm["side"]
	var rest := func(name: String) -> Transform3D: return skel.get_bone_global_rest(skel.find_bone(name + sfx))
	var sh: Vector3 = rest.call("upper_arm").origin
	var el: Vector3 = rest.call("forearm").origin
	var wr: Vector3 = rest.call("hand").origin
	var kn: Vector3 = rest.call("middle_1").origin
	_upper = sh.distance_to(el)
	_fore = el.distance_to(wr)
	# hinge axis pointing outward on both arms (a plain cross product flips
	# sign on the mirrored left arm, which twisted its forearm against the hand)
	var hinge := (el - sh).normalized().cross(Vector3.FORWARD).normalized() * side
	var back := Vector3(side, 0, 0)    # back of the hand faces outward in the A-pose
	var frames := {"upper": _frame(sh, el, hinge), "fore": _frame(el, wr, hinge), "hand": _frame(wr, kn, back)}
	for key in [["upper", "upper_arm"], ["fore", "forearm"], ["hand", "hand"]]:
		arm["bone_" + key[0]] = skel.find_bone(key[1] + sfx)
		# bone pose relative to the segment frame
		arm["rest_" + key[0]] = (frames[key[0]] as Transform3D).affine_inverse() * (rest.call(key[1]) as Transform3D)
	arm["bone_clav"] = skel.find_bone("shoulder" + sfx)
	var joints := []
	var palm := Vector3(-side, 0, 0)
	for fi in 5:
		var f: String = (FINGER_NAMES + ["thumb"])[fi]
		var toward := palm if f != "thumb" else Vector3(-side * 0.4, 0.0, 1.0).normalized()
		for k in 3:
			var i := skel.find_bone("%s_%d%s" % [f, k + 1, sfx])
			var g := skel.get_bone_global_rest(i)
			var nxt := skel.find_bone("%s_%d%s" % [f, k + 2, sfx])
			var d := (skel.get_bone_global_rest(nxt).origin - g.origin) if nxt >= 0 else g.basis.y
			var axis := g.basis.inverse() * d.normalized().cross(toward).normalized()
			joints.append([i, skel.get_bone_rest(i).basis.get_rotation_quaternion(), axis.normalized(), f == "thumb", k, fi,
					(g.basis.inverse() * Vector3.RIGHT).normalized(),                      # spread axis
					(g.basis.inverse() * ((kn - wr).normalized() * side)).normalized()])   # thumb opposition axis
	arm["joints"] = joints


## Leg bone indices, rest lengths and sagittal-plane rest frames (for surface
## flutter kick and airborne posture).
func _rig_leg(leg: Dictionary, skel: Skeleton3D) -> void:
	var sfx: String = leg["sfx"]
	var rest := func(name: String) -> Transform3D: return skel.get_bone_global_rest(skel.find_bone(name + sfx))
	var hip: Vector3 = rest.call("thigh").origin
	var knee: Vector3 = rest.call("shin").origin
	var ank: Vector3 = rest.call("foot").origin
	var toe: Vector3 = rest.call("toe").origin
	leg["len_thigh"] = hip.distance_to(knee)
	leg["len_shin"] = knee.distance_to(ank)
	leg["len_foot"] = ank.distance_to(toe)
	var frames := {
		"thigh": _frame(hip, knee, Vector3.RIGHT),
		"shin": _frame(knee, ank, Vector3.RIGHT),
		"foot": _frame(ank, toe, Vector3.RIGHT),
	}
	for key in ["thigh", "shin", "foot"]:
		leg["bone_" + key] = skel.find_bone(key + sfx)
		leg["rest_" + key] = (frames[key] as Transform3D).affine_inverse() * (rest.call(key) as Transform3D)


static func _frame(a: Vector3, b: Vector3, up: Vector3) -> Transform3D:
	var dir := (b - a).normalized()
	up = (up - dir * up.dot(dir))
	if up.length() < 0.001:
		up = Vector3.BACK - dir * dir.z
	return Transform3D(Basis.looking_at(dir, up.normalized()), a)


## Dive computer on the left forearm. Its screen is a SubViewport drawn by
## _WatchFace: depth / oxygen while swimming, the inventory when raised.
func _build_watch(fore: Node3D) -> void:
	var w := Node3D.new()
	w.position = Vector3(0, 0, -_fore * WATCH_AT)
	fore.add_child(w)
	var ry := 0.031   # forearm radius (vertical) at the watch
	# titanium case, ceramic bezel, pushers, lugs and strap modelled in
	# Blender (tools/blender/make_gear.py), authored in this node's frame
	var model := AssetFactory.gear_mesh("dive_computer")
	if model:
		var mi := MeshInstance3D.new()
		mi.mesh = model
		w.add_child(mi)
	else:
		_build_watch_fallback(w, ry)
	# screen
	_vp = SubViewport.new()
	_vp.size = Vector2i(256, 256)
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_face = _WatchFace.new()
	_face.arms = self
	_face.size = Vector2(256, 256)
	_vp.add_child(_face)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _vp.get_texture()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.albedo_color = Color(0.82, 0.82, 0.82)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	var scr := MeshInstance3D.new()
	scr.mesh = quad
	scr.material_override = mat
	# texture right -> toward the hand (-z), texture up -> -x, facing +y
	scr.transform = Transform3D(Basis(Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)), Vector3(0, ry + 0.0128, 0))
	w.add_child(scr)
	_screen = scr
	_screen_base = scr.transform
	# 3D translucent holographic projector halo rising cleanly from the watch crystal
	var cone := CylinderMesh.new()
	cone.top_radius = 0.042
	cone.bottom_radius = 0.017
	cone.height = 0.062
	cone.radial_segments = 24
	cone.cap_top = false
	cone.cap_bottom = false
	var hmat := StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	hmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	hmat.albedo_color = Color(0.28, 0.90, 1.0, 0.14)
	_holo_beam = MeshInstance3D.new()
	_holo_beam.mesh = cone
	_holo_beam.material_override = hmat
	_holo_beam.position = Vector3(0, ry + 0.044, 0)
	_holo_beam.visible = false
	w.add_child(_holo_beam)


## Primitive watch body, used only when the Blender model is missing.
func _build_watch_fallback(w: Node3D, ry: float) -> void:
	_mesh(w, _bone_mesh(0.0405, 0.0405, 0.0), "rubber", Vector3(0, 0, 0.012), Vector3.ZERO, Vector3(1, 1, 0.024))
	var body := CylinderMesh.new()
	body.top_radius = 0.028
	body.bottom_radius = 0.03
	body.height = 0.013
	body.radial_segments = 32
	_mesh(w, body, "rubber", Vector3(0, ry + 0.006, 0))
	var bezel := TorusMesh.new()
	bezel.inner_radius = 0.0245
	bezel.outer_radius = 0.0305
	bezel.rings = 32
	bezel.ring_segments = 8
	_mesh(w, bezel, "steel", Vector3(0, ry + 0.0125, 0), Vector3.ZERO, Vector3(1, 0.45, 1))
	# buttons on the sides (crown side faces the hand)
	var btn := CylinderMesh.new()
	btn.top_radius = 0.004
	btn.bottom_radius = 0.004
	btn.height = 0.008
	for z in [-0.031, 0.031]:
		_mesh(w, btn, "button" if z < 0 else "steel", Vector3(0.012, ry + 0.007, z), Vector3(PI * 0.5, 0, 0))


## Screen-space 2D coordinates of the raised wrist dive computer (for holographic projection rays).
func watch_screen_pos() -> Vector2:
	var cam := get_parent() as Camera3D
	if cam == null or _screen == null or _w < 0.05:
		return Vector2(-1, -1)
	var wp := _screen.global_position
	if cam.is_position_behind(wp):
		return Vector2(-1, -1)
	return cam.unproject_position(wp)


## The right hand reaches out and closes on what you harvest.
func grab() -> void:
	_grab = 0.0


## Brings a piece of food (Player.FOOD_ITEMS) to the mouth. With the hands busy it
## waits its turn; reading the watch there is only the sound of it.
func eat_gesture(item: String) -> void:
	if watch_open or player.dead or not HELD_FOOD.has(item):
		_bite()
		return
	_eat_next = HELD_FOOD[item]


## The right hand is eating or wiping the visor.
func hand_busy() -> bool:
	return _eat < EAT_TIME or _eat_next != "" or _wipe < WIPE_TIME or _wipe_due > 0.0


func _bite() -> void:
	Audio.play("harvest", -7.0, 0.12)


## The head came out of the water after a dive: the hand will wipe the visor as soon
## as it can.
func wipe_gesture() -> void:
	_wipe_due = WIPE_WAIT


func set_watch(on: bool) -> void:
	if on == watch_open:
		return
	watch_open = on


static func _catmull_v3(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


static func _catmull_f(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


## Periodic Catmull-Rom spline over evenly spaced cyclic waypoints:
## returns [offset_in_R, palm_roll, elbow_high, wrist_flex] with continuous
## velocity (no pauses or hitches at keyframe boundaries).
static func _sample_cyclic(u: float, keys: Array) -> Array:
	var n := keys.size()
	var s := fposmod(u, 1.0) * float(n)
	var i1 := int(floorf(s)) % n
	var t := s - floorf(s)
	var i0 := (i1 - 1 + n) % n
	var i2 := (i1 + 1) % n
	var i3 := (i1 + 2) % n
	var k0: Array = keys[i0]
	var k1: Array = keys[i1]
	var k2: Array = keys[i2]
	var k3: Array = keys[i3]
	return [
		_catmull_v3(k0[0], k1[0], k2[0], k3[0], t),
		_catmull_f(float(k0[1]), float(k1[1]), float(k2[1]), float(k3[1]), t),
		clampf(_catmull_f(float(k0[2]), float(k1[2]), float(k2[2]), float(k3[2]), t), 0.0, 1.0),
		_catmull_f(float(k0[3]), float(k1[3]), float(k2[3]), float(k3[3]), t),
	]


## 0 before a, eases up to 1 by b, holds until c, eases back to 0 by d.
static func _env(x: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, x) * (1.0 - smoothstep(c, d, x))


func _process(delta: float) -> void:
	if player == null:
		return
	visible = true
	if player.dead:
		watch_open = false
	_time += delta
	_grab += delta
	watch = move_toward(watch, 1.0 if watch_open else 0.0, delta * 3.2)
	_w = watch * watch * (3.0 - 2.0 * watch)
	var cam := get_parent() as Camera3D
	if cam:
		cam.fov = Settings.fov - 6.0 * _w   # gentle focus on the wrist hologram
	if _holo_beam:
		_holo_beam.visible = _w > 0.08
		if _holo_beam.visible:
			_holo_beam.scale = Vector3(1.0, _w, 1.0)
			(_holo_beam.material_override as StandardMaterial3D).albedo_color.a = 0.14 * _w
	if _face:
		_face.queue_redraw()
	var airborne := player.is_airborne()
	_update_eating(delta)
	_update_wipe(delta, airborne)
	_update_mask(delta)
	_gw = _env(_grab, 0.0, 0.16, 0.28, 0.6) if not player.dead else 0.0
	var no_air := player.oxygen <= 0.0 and player.env_state == Player.EnvState.UNDERWATER and not player.dead
	_drown = move_toward(_drown, 1.0 if no_air else 0.0, delta * 2.5)
	_claw += delta * lerpf(1.15, 0.6, smoothstep(0.2, 1.0, player.choke)) if no_air else 0.0
	var pose := body.current_pose if body else "stand"
	_crawl = move_toward(_crawl, 1.0 if pose == "surface_crawl" and not player.dead else 0.0, delta * crawl_blend_speed)
	_back_swim = move_toward(_back_swim, 1.0 if pose == "surface_back" and not player.dead else 0.0, delta * crawl_blend_speed)
	_air = move_toward(_air, 1.0 if pose == "air" and not player.dead else 0.0, delta * (air_blend_speed if pose == "air" else 4.0))
	_crouch = player.crouch_t if (pose == "stand" and not player.dead) else 0.0


## The mask the hands hold: the equipped tier's model and its strap.
func _build_held_mask() -> void:
	_held = Node3D.new()
	_held.name = "HeldMask"
	_held.visible = false
	add_child(_held)
	_held_mesh = MeshInstance3D.new()
	_held.add_child(_held_mesh)
	_strap = Node3D.new()
	_strap.position = Vector3(0, 0, 0.016)
	_held.add_child(_strap)
	var mi := MeshInstance3D.new()
	mi.mesh = AssetFactory.gear_mesh("mask_held_strap")
	mi.material_override = _m("silicone")
	_strap.add_child(mi)


func _show_mask_tier(tier: int) -> void:
	if tier == _held_tier:
		return
	_held_tier = tier
	var mesh := AssetFactory.gear_mesh("mask_held_%d" % tier)
	_held_mesh.mesh = mesh
	if mesh == null:
		return
	for i in mesh.get_surface_count():
		var own: String = {"gear_mask_pane": "pane", "gear_silicone": "silicone", "gear_lume": "lume"}.get(mesh.surface_get_material(i).resource_name, "")
		_held_mesh.set_surface_override_material(i, _m(own) if own != "" else null)


## Half the view's width and height at one metre.
func _view_half() -> Vector2:
	var vs := get_viewport().get_visible_rect().size
	var t := tan(deg_to_rad((get_parent() as Camera3D).fov) * 0.5)
	return Vector2(t * vs.x / maxf(vs.y, 1.0), t)


## Glass to eyes with the mask on: where the 3D mask's opening matches the HUD's
## frame (MASK_SHADER: 1.04 times the view's width), whatever the field of view.
func _worn_dist() -> float:
	return clampf(MASK_GLASS / (1.04 * _view_half().x), 0.03, 0.07)


## The point the picture is taken from, in camera space: the view sways and bobs
## through the camera's offsets, and the mask on the face has to go with it.
func _view_origin() -> Vector3:
	var cam := get_parent() as Camera3D
	return Vector3(cam.h_offset, cam.v_offset, 0.0)


## The mask in camera space at point `u` of the gesture (1 on the face, 2 held in
## front, 3 out of sight).
func _mask_pose(u: float) -> Transform3D:
	var pull := clampf(u - 1.0, 0.0, 1.0)
	var low := clampf(u - 2.0, 0.0, 1.0)
	var p := Vector3(0, 0, -_worn_dist() + 0.003 * player.mask_press())
	# straight off the face, the lower edge first, then down to look at it
	p = Vector3(MASK_HELD.x * pull, MASK_HELD.y * pull * pull, lerpf(p.z, MASK_HELD.z, pull))
	var pitch := 0.13 * sin(PI * clampf(pull / 0.75, 0.0, 1.0)) - 0.16 * smoothstep(0.35, 1.0, pull)
	var roll := -0.03 * pull
	# and away to the belt, turning the glass down
	p = p.lerp(MASK_LOW, low) + Vector3(0, 0, -0.03) * sin(PI * low)
	pitch -= 0.95 * low
	roll -= 0.22 * low
	# hands are never perfectly still
	var alive := pull * (1.0 - low)
	p += Vector3(sin(_time * 2.1), sin(_time * 2.9 + 1.0), 0.0) * 0.0015 * alive
	roll += 0.012 * sin(_time * 1.7) * alive
	p += _view_origin() * lerpf(1.0, 0.75, pull)
	return Transform3D(Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch), p)


## Follows the mask gesture: the 3D mask in the hands, its strap and the view's focus.
func _update_mask(delta: float) -> void:
	var u := player.mask_move()
	if (player.dead or watch_open) and u > 0.0 and u < 4.0:
		# the hands are needed elsewhere: the mask is on or off at once
		_mask_u = u
		_mask_hands = 0.999
		player.mask_anim_t = 99.0
		u = player.mask_move()
	if _mask_hands < 1.0:
		_mask_hands = move_toward(_mask_hands, 0.0, delta * 6.0)
		if _mask_hands <= 0.0:
			_mask_hands = 1.0
			_mask_u = u
	else:
		_mask_u = u
	var moving := u > 0.0 and u < 4.0
	var cam := get_parent() as Camera3D
	if cam:
		# what the hands bring to the face comes closer than an eye can focus
		var near := maxf(clampf(minf(u, 4.0 - u) * 2.0, 0.0, 1.0), maxf(_eat_w, _wipe_w))
		cam.near = 0.02 if near > 0.0 else 0.05
		if _focus == null:
			_focus = CameraAttributesPractical.new()
			_focus.dof_blur_near_distance = 0.125
			_focus.dof_blur_near_transition = 0.085
			cam.attributes = _focus
		# the head gives a little: back when the seal lets go, into the mask to put it on
		var nod := (-0.02 if player.mask_worn else 0.024) * sin(PI * clampf(u - 1.0, 0.0, 1.0)) - 0.01 * sin(PI * clampf(u, 0.0, 1.0))
		# and meets the food, then tips back to swallow it
		nod += _eat_w * (0.05 * _env(_eat, EAT_BITE - 0.05, EAT_BITE + 0.12, EAT_BITE + 0.2, EAT_TIME) - 0.03 * _env(_eat, 0.80, 1.0, 1.02, EAT_BITE + 0.05))
		cam.rotation.x = lerpf(cam.rotation.x, nod, 1.0 - exp(-14.0 * delta))
		_focus.dof_blur_near_enabled = near > 0.0
		_focus.dof_blur_amount = (0.10 if _eat_w > 0.0 else 0.16) * near
	_held.visible = u > 1.0 and u < 3.0
	if not _held.visible:
		_strap_a = 0.0 if u <= 1.0 else 1.2
		_strap_v = 0.0
		return
	_show_mask_tier(clampi(player.mask_tier, 0, 2))
	_held.transform = _mask_pose(u)
	_m("pane").albedo_color.a = 0.14 * smoothstep(0.0, 0.3, u - 1.0)
	# the strap: tight round the head, then it swings down and hangs (under water
	# it only sinks a little, slowly)
	var g := _held.global_transform.basis.inverse() * Vector3.DOWN
	var wet := player.env_state == Player.EnvState.UNDERWATER
	var want := clampf(atan2(-g.y, g.z), 0.2, 2.0) * (0.8 if wet else 1.0) * smoothstep(0.12, 0.5, u - 1.0)
	var w := 10.0 if wet else 15.0
	var dt := minf(delta, 0.05) * 0.5
	for i in 2:
		_strap_v += ((want - _strap_a) * w * w - 2.0 * (0.8 if wet else 0.3) * w * _strap_v) * dt
		_strap_a += _strap_v * dt
	_strap.rotation.x = _strap_a


## How the HUD draws the mask's frame: [centre offset in screen units, size,
## opacity]. As the mask leaves the face the frame follows it and fades into the
## 3D mask, which is in the same place.
func mask_frame() -> Array:
	var u := player.mask_move()
	if u <= 1.0:
		return [Vector2.ZERO, 1.0 + 0.014 * player.mask_press(), 1.0]
	var fade := 1.0 - smoothstep(0.0, 0.07, u - 1.0)
	var p := _mask_pose(u).origin - _view_origin()
	var half := _view_half()
	return [Vector2(-p.x / half.x, p.y / half.y) * 0.5 / p.z, _worn_dist() / -p.z, fade]


## One arm of the mask gesture.
func _mask_arm(skel: Skeleton3D, arm: Dictionary, T: Transform3D, TH: Transform3D, up_c: float, fo_c: float) -> void:
	var at_face := _mask_u < 2.0
	var r := clampf(_mask_u if at_face else 4.0 - _mask_u, 0.0, 1.0) * _mask_hands
	# fingers open on the way and close on the sides of the mask
	_hold(skel, arm, T, TH, up_c, fo_c, _mask_pose(clampf(_mask_u, 1.0, 3.0)), GRIPS["mask"], r,
			smoothstep(0.72, 1.0, r) if at_face else 1.0, REACH_VIA if at_face else Vector3.INF)


## The end of a diver in the water (Player.sink_t): drowning, one hand stretches for the
## light, strains, falls short and lets go, and the other gave up before. In any other
## death both just float up as the body sinks.
func _drowning_arm(skel: Skeleton3D, arm: Dictionary, T: Transform3D, TH: Transform3D, up_c: float, fo_c: float) -> void:
	var t := player.sink_t()
	var reaching: bool = player.drowning and arm["side"] > 0.0
	var w := smoothstep(0.0, 0.55 if player.drowning else 1.4, player.dying) * (1.0 - clampf(minf(_mask_u, 4.0 - _mask_u), 0.0, 1.0) * _mask_hands)
	var limp := smoothstep(Player.DROWN_LIMP, Player.DROWN_LIMP + 1.5, t)
	var drift := Vector3(sin(t * 0.8), sin(t * 1.1 + 1.0), 0.0) * 0.012
	var keys: Array = DROWN_REACH if reaching else DROWN_SLACK
	var i := 0
	while i < keys.size() - 2 and t > float(keys[i + 1][0]):
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var k := smoothstep(float(a[0]), float(b[0]), t)
	var at := (a[1] as Vector3).lerp(b[1], k) + drift * (1.0 if arm["side"] > 0.0 else -0.8)
	if reaching:
		# the strain of it, all the way out
		var strain := smoothstep(1.2, 2.0, t) * (1.0 - smoothstep(Player.DROWN_LIMP - 0.15, Player.DROWN_LIMP + 0.3, t))
		at += Vector3(sin(t * 67.0), sin(t * 79.0 + 1.0), 0.0) * 0.0028 * strain + Vector3(sin(t * 21.0), sin(t * 17.0), 0.0) * 0.004 * strain
	var grip := [Vector3.ZERO, (a[2] as Vector3).lerp(b[2], k), (a[3] as Vector3).lerp(b[3], k), []]
	for f in 5:
		var row := []
		for j in (SPREAD_FINGERS[f] as Array).size():
			row.append(lerpf(SPREAD_FINGERS[f][j], LIMP_FINGERS[f][j], limp if reaching else 1.0))
		grip[3].append(row)
	_hold(skel, arm, T, TH, up_c, fo_c, Transform3D(Basis.IDENTITY, at * Vector3(arm["side"], 1.0, 1.0)), grip, w, w,
			Vector3.INF, lerpf(0.995, 0.93, limp))


## Lays a hand on the thing it holds, which is at `m` in camera space, over whatever
## pose the arm is in. What is blended (`r`, 0 .. 1) is the hand's target, so the arm
## keeps its length all the way; it gets there past `via`, if there is one, with the
## fingers open until `close` shuts them.
func _hold(skel: Skeleton3D, arm: Dictionary, T: Transform3D, TH: Transform3D, up_c: float, fo_c: float,
		m: Transform3D, grip: Array, r: float, close: float, via := Vector3.INF, straight := 0.96) -> void:
	if r <= 0.001:
		return
	var side: float = arm["side"]
	var mir := Vector3(side, 1.0, 1.0)
	var Ti := T.affine_inverse()
	var S := Ti * skel.get_bone_global_pose(arm["bone_upper"]).origin
	var elbow := Ti * skel.get_bone_global_pose(arm["bone_fore"]).origin
	var hand := _hand_frame(skel, arm, Ti)
	var target: Vector3 = m * ((grip[0] as Vector3) * mir)
	var H := hand.origin.lerp(target, r)
	if via != Vector3.INF:
		H = hand.origin.lerp(via * mir, r).lerp((via * mir).lerp(target, r), r)
	var turn := Basis.looking_at(m.basis * ((grip[1] as Vector3) * mir), m.basis * ((grip[2] as Vector3) * mir)).get_rotation_quaternion()
	var hb := Basis(hand.basis.get_rotation_quaternion().slerp(turn, r))
	# the shoulder comes forward when a stride or a stroke has it too far back
	var far := H.distance_to(S) - (up_c + fo_c) * straight
	if far > 0.0:
		S += (H - S).normalized() * far
		elbow += (H - S).normalized() * far
	# the elbows hang from the body, wherever the diver looks
	var pole := Ti.basis.orthonormalized() * TH.basis.orthonormalized() * (GRIP_ELBOW * mir)
	var res := _elbow(S, H, side, up_c, fo_c, (elbow - S).normalized().lerp(pole, r))
	var E: Vector3 = res[0]
	H = E + (H - E).normalized() * fo_c
	_set_arm(skel, arm, T, S, E, H, res[1], -hb.z, hb.y, Vector3.ZERO, smoothstep(0.0, 0.3, r))
	var fw := smoothstep(0.0, 0.4, r)
	for j: Array in arm["joints"]:
		var o: Array = OPEN_FINGERS[j[5]]
		var c: Array = grip[3][j[5]]
		var k: int = j[4]
		var first := 2 if j[3] else 1
		var q: Quaternion = j[1]
		if k == 0:
			if j[3]:
				q *= Quaternion(j[7], lerpf(o[0], c[0], close))
			q *= Quaternion(j[6], lerpf(o[first - 1], c[first - 1], close))
		q *= Quaternion(j[2], lerpf(o[first + k], c[first + k], close))
		skel.set_bone_pose_rotation(j[0], skel.get_bone_pose_rotation(j[0]).slerp(q, fw))


## The hand as it is posed now, in camera space (-Z along it, +Y its back), without
## the body's scale.
func _hand_frame(skel: Skeleton3D, arm: Dictionary, Ti: Transform3D) -> Transform3D:
	var h := Ti * skel.get_bone_global_pose(arm["bone_hand"]) * (arm["rest_hand"] as Transform3D).affine_inverse()
	return Transform3D(h.basis.orthonormalized(), h.origin)


## What the diver eats, ready in the hand: half an oyster and a handful of sea lettuce
## (tools/blender/make_reef.py), half an urchin and the tail of a lobster (fauna_shell.py),
## each shell with its flesh in it.
func _build_food() -> void:
	_food = Node3D.new()
	_food.name = "HeldFood"
	_food.visible = false
	add_child(_food)
	for part in [["oyster", "oyster_held_0"], ["oyster", "oyster_meat_0"], ["ulva", "ulva_held_0"],
			["urchin", "urchin_open"], ["urchin", "urchin_roe"], ["lobster", "lobster_tail"], ["lobster", "lobster_meat"]]:
		var kind: Node3D = _food.get_node_or_null(NodePath(part[0]))
		if kind == null:
			kind = Node3D.new()
			kind.name = part[0]
			_food.add_child(kind)
		var mi := MeshInstance3D.new()
		mi.mesh = AssetFactory.reef_mesh(part[1]) if part[0] in ["oyster", "ulva"] else AssetFactory.mesh_from_scene(load("res://assets/fauna/%s.glb" % part[1]), part[1])
		mi.material_override = AssetFactory.held_food_material(part[1])
		kind.add_child(mi)
		if kind.get_child_count() > 1:
			_flesh[part[0]] = mi


## Eating: the hand goes to the bag at the hip, shows the food, takes it to the lips
## and goes back down.
func _update_eating(delta: float) -> void:
	var before := _eat
	_eat += delta
	var u := player.mask_move()
	var masking := u > 0.0 and u < 4.0
	if _eat_next != "" and (watch_open or player.dead):
		_eat_next = ""
		_bite()
	if _eat_next != "" and _eat >= EAT_TIME and not masking:
		_eat_kind = _eat_next
		_eat_next = ""
		_eat = 0.0
		_eat_free = 1.0
		_food_v = Vector3.INF
		_food.top_level = false
		if _eat_kind != "ulva" and player.submersion > 0.5:
			ReefLife.scatter(player.camera.global_position - player.camera.global_transform.basis.z * 0.5 + Vector3.DOWN * 0.35)
		for kind in _food.get_children():
			kind.visible = kind.name == _eat_kind
	if _eat < EAT_TIME and _eat_free >= 1.0 and (masking or watch_open or player.dead):
		# called away: it lets go of what it holds
		_eat_free = 0.999
		if _eat < EAT_BITE:
			_bite()
		if _food.visible:
			var at := _food.global_transform
			_food.top_level = true
			_food.global_transform = at
			_food_v = player.velocity
	elif before < EAT_BITE and _eat >= EAT_BITE and _eat_free >= 1.0:
		_bite()
	if _eat_free < 1.0:
		_eat_free = maxf(_eat_free - delta * 6.0, 0.0)
	_eat_w = _env(_eat, 0.0, 0.24, EAT_TIME - 0.28, EAT_TIME) * _eat_free
	if _food_v != Vector3.INF:
		_food.visible = _eat < EAT_TIME + 0.6
		if _food.visible:
			var wet := player.env_state == Player.EnvState.UNDERWATER
			_food_v = _food_v.lerp(Vector3.DOWN * 0.5, 1.0 - exp(-3.0 * delta)) if wet else _food_v + Vector3.DOWN * 9.8 * delta
			_food.global_position += _food_v * delta
		return
	# it comes out of the bag and what is left goes back there, both out of sight
	_food.visible = _eat_w > 0.0 and _eat > 0.22 and _eat < EAT_TIME - 0.12
	if not _food.visible:
		return
	# the flesh slides out of its shell; the sheets are bitten off short
	var gone := smoothstep(EAT_BITE - 0.10, EAT_BITE + 0.05, _eat)
	if _flesh.has(_eat_kind):
		(_flesh[_eat_kind] as Node3D).position = Vector3(0.0, 0.004, 0.045) * gone
		(_flesh[_eat_kind] as Node3D).visible = gone < 1.0
	(_food.get_node("ulva") as Node3D).scale = Vector3(1.0, 1.0 - 0.6 * gone, 1.0)


## The way the hand holds what he eats (GRIPS, EAT_POSES).
func _grip() -> String:
	return "oyster" if _eat_kind in LIKE_OYSTER else _eat_kind


## The food in camera space `t` seconds into the gesture.
func _food_pose(t: float) -> Transform3D:
	var at: Array = EAT_POSES[_grip()]
	var up := smoothstep(0.20, 0.60, t)
	var lips := smoothstep(0.76, 1.06, t)
	var away := smoothstep(EAT_BITE + 0.14, EAT_TIME - 0.08, t)
	var p := EAT_BAG.lerp(at[0], up).lerp(at[2], lips).lerp(EAT_BAG, away)
	p.z -= 0.03 * sin(PI * up)
	var pitch := lerpf(lerpf(0.0, at[1], up), at[3], lips)
	pitch += 0.28 * _env(t, EAT_BITE - 0.10, EAT_BITE + 0.03, EAT_BITE + 0.06, EAT_BITE + 0.3)   # tipped into the mouth
	pitch = lerpf(pitch, 0.1, away)
	var roll := -0.35 * (1.0 - up) - 0.3 * away
	# hands are never perfectly still
	p += Vector3(sin(_time * 2.3), sin(_time * 3.1 + 1.0), 0.0) * 0.0015 * up
	return Transform3D(Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch), p + _view_origin())


## Wiping the visor: once, when the head is well out of the water and the glass wet.
func _update_wipe(delta: float, airborne: bool) -> void:
	_wipe += delta
	_wipe_due = maxf(_wipe_due - delta, 0.0)
	var hud := Game.instance.hud if Game.instance else null
	if hud == null:
		return
	var free := player.mask_worn and player.mask_move() <= 0.0 and not player.dead and not watch_open and _eat >= EAT_TIME
	if _wipe_due > 0.0 and free and hud.drops() > 0.3 and player.surfacing_t > 0.2 and not airborne and absf(player.velocity.y) < 1.6:
		_wipe_due = 0.0
		_wipe = 0.0
		_wipe_free = 1.0
	if _wipe >= WIPE_TIME:
		_wipe_w = 0.0
		return
	if free and hud.drops() <= 0.0 and _wipe_free >= 1.0 and _wipe < WIPE_TIME * 0.6:
		_wipe_due = WIPE_WAIT - player.surfacing_t   # a wave went over: there will be water to wipe again
		free = false
	if not free or _wipe_free < 1.0:
		_wipe_free = maxf(_wipe_free - delta * 6.0, 0.0)
	_wipe_w = _env(_wipe, 0.0, 0.24, 0.84, WIPE_TIME) * _wipe_free
	# the glass is clean where the hand has passed: behind the edge of the thumb and
	# as far as the fingertips reach
	var m := _wipe_pose(_wipe)
	var p := m.origin - _view_origin()
	var half := _view_half().y * 2.0
	if _wipe_w > 0.5 and _wipe > 0.2 and _wipe < 0.88:
		var x := m.basis.x
		hud.wipe_mask(Vector2(p.x, -p.y) / (-p.z * half), Vector2(x.x, -x.y).normalized(),
				Vector3(WIPE_REACH.x, -WIPE_REACH.y, WIPE_REACH.z) / half, smoothstep(0.2, 0.88, _wipe))


## The hand's place on the glass `t` seconds into the wipe (its knuckles; +Y along the
## fingers, +Z towards the eyes).
func _wipe_pose(t: float) -> Transform3D:
	var s := smoothstep(0.16, 0.90, t)
	var p := (WIPE_PATH[0] as Vector3).lerp(WIPE_PATH[1], s).lerp((WIPE_PATH[1] as Vector3).lerp(WIPE_PATH[2], s), s)
	return Transform3D(Basis(Vector3.BACK, lerpf(WIPE_LEAN.x, WIPE_LEAN.y, s)), p + _view_origin())


## Rotates a bone's global pose by an incremental rotation expressed in `ref_basis` space.
static func _rotate_bone_in(skel: Skeleton3D, idx: int, ref_basis: Basis, axis: Vector3, angle: float) -> void:
	if idx < 0 or absf(angle) < 0.0001:
		return
	var rs := ref_basis * Basis(axis, angle) * ref_basis.inverse()
	var g := skel.get_bone_global_pose(idx)
	skel.set_bone_global_pose(idx, Transform3D(rs * g.basis, g.origin))


## Called by the skeleton modifier once the clip has posed the body.
func _apply(delta: float) -> void:
	var skel := body.character.skeleton
	var T := skel.global_transform.affine_inverse() * global_transform   # camera -> skeleton
	var Ti := T.affine_inverse()
	var cl := 1.0 / T.basis.get_scale().x        # skeleton units -> metres
	var up_c := _upper * cl
	var fo_c := _fore * cl
	var reach := up_c + fo_c

	# Body-horizontal reference frame at eye height (yaw-aligned with the player,
	# level with the ocean horizon). Surface strokes and airborne arms use this
	# space so looking up at the sky or cliffs never lifts the arms into mid-air.
	var h_pitch := clampf(player._pitch * 0.14, -0.14, 0.03)
	var H_world := Transform3D(player.global_transform.basis * Basis(Vector3.RIGHT, h_pitch), player.head.global_position)
	var TH := skel.global_transform.affine_inverse() * H_world   # body-horizon -> skeleton
	var THi := TH.affine_inverse()
	var tb_h := TH.basis.orthonormalized()
	var surf_y_h := clampf(player.surface_height - player.head.global_position.y, -0.44, -0.16)

	# --- 1. Torso roll & clavicle protraction/shrug during surface front crawl
	# Applied BEFORE reading shoulder positions S, so arm IK starts from the
	# rolled, reaching shoulder joint in one unbroken anatomical chain.
	if _crawl > 0.001:
		var cw := _crawl * _crawl * (3.0 - 2.0 * _crawl)
		var roll_wave := sin(player.swim_phase)
		_rotate_bone_in(skel, _torso["spine"], tb_h, Vector3.BACK, -crawl_torso_roll * 0.42 * roll_wave * cw)
		_rotate_bone_in(skel, _torso["chest"], tb_h, Vector3.BACK, -crawl_torso_roll * 0.58 * roll_wave * cw)
		# vestibulo-ocular stabilization: keep neck/head steady toward the horizon
		_rotate_bone_in(skel, _torso["neck"], tb_h, Vector3.BACK, crawl_torso_roll * 0.72 * roll_wave * cw)
		for a in 2:
			var arm: Dictionary = _arms[a]
			var side: float = arm["side"]
			var clav: int = arm["bone_clav"]
			var arm_ph := player.swim_phase + (0.0 if side > 0.0 else PI)
			# protract clavicle forward on entry/glide, elevate slightly on high-elbow recovery
			var protract := cos(arm_ph) * crawl_clavicle_reach * cw
			var shrug := maxf(0.0, -sin(arm_ph + 0.45)) * crawl_clavicle_shrug * cw
			_rotate_bone_in(skel, clav, tb_h, Vector3.UP, side * protract)
			_rotate_bone_in(skel, clav, tb_h, Vector3.BACK, side * shrug)

	# Gentle stealth forward torso lean while crouching out of water
	if _crouch > 0.001:
		var cw_c := _crouch * _crouch * (3.0 - 2.0 * _crouch)
		_rotate_bone_in(skel, _torso["spine"], tb_h, Vector3.RIGHT, -0.16 * cw_c)
		_rotate_bone_in(skel, _torso["chest"], tb_h, Vector3.RIGHT, -0.14 * cw_c)
		_rotate_bone_in(skel, _torso["neck"], tb_h, Vector3.RIGHT, 0.24 * cw_c)

	# --- 2. Arms: camera-space gestures (watch, grab, drown) and body-horizon
	# biomechanical locomotion (front crawl, back scull, airborne brace); what the hands
	# hold (_hold: the visor's wipe, food, the mask) goes over all of them
	for a in 2:
		var arm: Dictionary = _arms[a]
		var side: float = arm["side"]
		var iu: int = arm["bone_upper"]
		var i_f: int = arm["bone_fore"]
		var ih: int = arm["bone_hand"]
		var wt := 0.0
		var curl := 0.48
		var tuck := 0.0
		var finger_mode := ""
		var finger_u := 0.0
		var use_horizon := false
		var sv := body.swim_view
		if sv > 0.001:
			var rc := Basis(Vector3.RIGHT, body.swim_turn * sv) * Basis(Vector3.UP, SWIM_IN * sv * side)
			var tb := T.basis.orthonormalized()
			var rs := tb * rc * tb.inverse()
			var gu := skel.get_bone_global_pose(iu)
			skel.set_bone_global_pose(iu, Transform3D(rs * gu.basis, gu.origin))
			# never closer than this to the eyes: the arm swings out at the shoulder
			var sh := Ti * skel.get_bone_global_pose(iu).origin
			var palm := Ti * (skel.get_bone_global_pose(ih) * (arm["rest_hand"] as Transform3D).affine_inverse() * Vector3(0, 0, -0.09))
			var push := palm.normalized() * maxf(SWIM_CLEAR - palm.length(), 0.0) * sv
			var ax := (palm - sh).cross(push)
			if ax.length() > 0.0001:
				gu = skel.get_bone_global_pose(iu)
				rs = tb * Basis(ax.normalized(), ax.length() / (palm - sh).length_squared()) * tb.inverse()
				skel.set_bone_global_pose(iu, Transform3D(rs * gu.basis, gu.origin))
		var S := Ti * skel.get_bone_global_pose(iu).origin
		var E: Vector3
		var H: Vector3
		var hinge: Vector3
		var hand_fwd: Vector3
		var hand_up: Vector3
		var fore_up := Vector3.ZERO
		if side < 0.0 and _w > 0.001:
			# the watch: the forearm lies across the view at reading distance, the
			# dial facing the eyes; the elbow goes out to the side and the
			# shoulder comes forward as far as the upper arm needs
			wt = _w
			var d := LOOK_DIR.normalized()
			E = LOOK_WATCH - d * fo_c * WATCH_AT
			H = E + d * fo_c
			var se := E - S
			S = E - se.normalized() * up_c
			hinge = se.normalized().cross(d).normalized() * side
			var face := (-LOOK_WATCH).normalized()
			hand_fwd = (d - face * 0.3).normalized()
			hand_up = face
			hand_fwd = hand_fwd.rotated(face, sin(_time * 0.8) * 0.05).normalized()
			hand_up = hand_up.rotated(hand_fwd, sin(_time * 0.57 + 1.0) * 0.06)
			fore_up = (face - d * face.dot(d)).normalized()
			curl = 0.45 + 0.04 * sin(_time * 1.3)
		elif side > 0.0 and _gw > 0.001:
			# a quick reach forward and down, then back with the catch
			wt = _gw
			var tgt := Vector3(0.1, -0.26, -0.6)
			hand_fwd = Vector3(0.12, -0.25, -1.0).normalized()
			hand_up = Vector3.UP.rotated(hand_fwd, -0.25)
			curl = lerpf(0.35, 0.95, _env(_grab, 0.12, 0.24, 0.4, 0.7))
			var res := _solve_elbow(S, tgt, side, up_c, fo_c)
			E = res[0]
			hinge = res[1]
			H = E + (tgt - E).normalized() * fo_c
		elif _drown > 0.001:
			# out of air underwater: climbing for the surface hand over hand, as if up a
			# ladder that is not there; wilder at first, weaker and lower near the end
			wt = _drown
			var u := fposmod(_claw + (0.5 if side > 0.0 else 0.0), 1.0)
			var tired := smoothstep(0.35, 1.0, player.choke)
			var up_t := smoothstep(0.0, 0.34, u) - smoothstep(0.42, 1.0, u)
			var tgt := Vector3(0.20, -0.27, -0.25).lerp(Vector3(0.13, lerpf(0.045, -0.04, tired), -0.34), up_t)
			tgt.x += 0.07 * sin(PI * clampf(u / 0.34, 0.0, 1.0)) * (1.0 - 0.5 * tired)
			tgt += Vector3(sin(_time * 31.0 + side), sin(_time * 37.0 - side), 0.0) * 0.006 * tired
			tgt.x *= side
			var res := _solve_elbow(S, tgt, side, up_c, fo_c)
			E = res[0]
			hinge = res[1]
			H = E + (tgt - E).normalized() * fo_c
			hand_fwd = ((H - E).normalized() + Vector3(0, lerpf(0.15, 0.9, up_t), 0)).normalized()
			hand_up = Vector3(side * 0.35, 0.35, 1.0).normalized()
			curl = lerpf(0.98, 0.26, up_t)
		elif _air > 0.001:
			# airborne (breaching / jumping / falling): natural athletic forward
			# balance & fall brace — elbows bent comfortably down, never T-posed or swimming
			use_horizon = true
			wt = _air * _air * (3.0 - 2.0 * _air)
			S = THi * skel.get_bone_global_pose(iu).origin
			var vy_n := clampf(player.velocity.y / 8.0, -1.0, 1.0)
			var fall_w := clampf(-vy_n, 0.0, 1.0)
			var sway := sin(_time * 4.2 + side * 1.3) * 0.025
			var off_air := Vector3(
				lerpf(0.14, 0.22, fall_w) * side,
				lerpf(-0.46, -0.14, fall_w) + sway,
				lerpf(-0.46, -0.58, fall_w)
			) * reach
			var tgt := S + off_air
			tgt.x = maxf(tgt.x * side, 0.14) * side
			var res := _solve_elbow(S, tgt, side, up_c, fo_c, 0.0)
			E = res[0]
			hinge = res[1]
			H = E + (tgt - E).normalized() * fo_c
			var fdir_a := (H - E).normalized()
			hand_fwd = (fdir_a + Vector3(0.0, -0.08, -0.18)).normalized()
			hand_up = Vector3(side * 0.3, 1.0, 0.1).normalized()
			curl = 0.55 + 0.08 * fall_w
			tuck = 0.15
			finger_mode = "air"
		elif _crawl > 0.001:
			# surface front crawl in body-horizon space (anchored to rolled shoulder & water plane)
			use_horizon = true
			wt = _crawl * _crawl * (3.0 - 2.0 * _crawl)
			S = THi * skel.get_bone_global_pose(iu).origin
			var u := fposmod(player.swim_phase / TAU + (0.0 if side > 0.0 else 0.5), 1.0)
			var smp := _sample_cyclic(u, CRAWL_KEYS)
			var off_r: Vector3 = smp[0]
			var palm_roll: float = smp[1]
			var el_high: float = smp[2]
			var wrist_flex: float = smp[3]
			var tgt := S + Vector3(off_r.x * side, off_r.y, off_r.z) * reach
			# keep the stroke anchored cleanly to the actual wave height (entry slices water,
			# recovery skims cleanly above waves without climbing into the sky)
			var water_anchor := surf_y_h + 0.08
			tgt.y = lerpf(tgt.y, water_anchor + off_r.y * reach, 0.38)
			tgt.y = minf(tgt.y, -0.07)   # stays cleanly below eye level (never blocks sky/horizon)
			tgt.x = maxf(tgt.x * side, 0.10) * side   # hands never cross past midline
			var res := _solve_elbow(S, tgt, side, up_c, fo_c, el_high)
			E = res[0]
			hinge = res[1]
			H = E + (tgt - E).normalized() * fo_c
			# ergonomic wrist: stays aligned with forearm + subtle catch flexion / recovery droop
			var fdir_c := (H - E).normalized()
			var bend_axis := hinge.normalized() * side
			hand_fwd = fdir_c.rotated(bend_axis, wrist_flex).normalized()
			var base_up := Vector3.UP
			if absf(hand_fwd.dot(base_up)) > 0.92:
				base_up = Vector3.FORWARD
			hand_up = base_up.rotated(hand_fwd, -palm_roll * side)
			# streamlined flat/cupped swimmer's hand on entry & pull; relaxed cascade on aerial recovery
			var rec_w := smoothstep(0.46, 0.64, u) * (1.0 - smoothstep(0.84, 0.98, u))
			var entry_w := clampf(1.0 - minf(u, 1.0 - u) / 0.14, 0.0, 1.0)
			curl = lerpf(lerpf(0.38, 0.28, entry_w), 0.62, rec_w)
			tuck = lerpf(0.85, 0.30, rec_w)
			finger_mode = "crawl"
			finger_u = u
		elif _back_swim > 0.001:
			# backward surface swimming: low controlled forward-outward sculling push
			use_horizon = true
			wt = _back_swim * _back_swim * (3.0 - 2.0 * _back_swim)
			S = THi * skel.get_bone_global_pose(iu).origin
			var u := fposmod(player.swim_phase / TAU + (0.0 if side > 0.0 else 0.12), 1.0)
			var smp := _sample_cyclic(u, BACK_SCULL_KEYS)
			var off_r: Vector3 = smp[0]
			var palm_roll: float = smp[1]
			var el_high: float = smp[2]
			var wrist_flex: float = smp[3]
			var tgt := S + Vector3(off_r.x * side, off_r.y, off_r.z) * reach
			tgt.y = minf(tgt.y, surf_y_h + 0.12)   # stays cleanly at water height, never across the face
			tgt.x = maxf(tgt.x * side, 0.12) * side
			var res := _solve_elbow(S, tgt, side, up_c, fo_c, el_high)
			E = res[0]
			hinge = res[1]
			H = E + (tgt - E).normalized() * fo_c
			var fdir_b := (H - E).normalized()
			hand_fwd = fdir_b.rotated(hinge.normalized() * side, wrist_flex).normalized()
			hand_up = Vector3.UP.rotated(hand_fwd, -palm_roll * side)
			var push_w := smoothstep(0.05, 0.22, u) * (1.0 - smoothstep(0.42, 0.60, u))
			curl = lerpf(0.60, 0.34, push_w)
			tuck = lerpf(0.35, 0.85, push_w)
			finger_mode = "back"
			finger_u = u

		if wt > 0.001:
			_set_arm(skel, arm, TH if use_horizon else T, S, E, H, hinge, hand_fwd, hand_up, fore_up, wt)
		# fingers
		_curl[a] = lerpf(float(_curl[a]), curl, 1.0 - exp(-12.0 * delta))
		_thumb_tuck[a] = lerpf(float(_thumb_tuck[a]), tuck, 1.0 - exp(-12.0 * delta))
		if wt > 0.001:
			_pose_fingers(arm, float(_curl[a]), float(_thumb_tuck[a]), wt, side, finger_mode, finger_u)
		if side > 0.0:
			_hold(skel, arm, T, TH, up_c, fo_c, _wipe_pose(_wipe), GRIPS["visor"], _wipe_w, 1.0)
			_hold(skel, arm, T, TH, up_c, fo_c, _food_pose(_eat), GRIPS[_grip()], _eat_w, smoothstep(0.14, 0.24, _eat))
		_mask_arm(skel, arm, T, TH, up_c, fo_c)
		if player.sinking:
			_drowning_arm(skel, arm, T, TH, up_c, fo_c)
		if side > 0.0 and _food.visible and _food_v == Vector3.INF:
			var g: Array = GRIPS[_grip()]
			_food.transform = _hand_frame(skel, arm, Ti) * Transform3D(Basis.looking_at(g[1], g[2]), g[0]).affine_inverse()
		# the watch rides on the forearm, whatever pose it ended in
		if side < 0.0:
			var fg := skel.get_bone_global_pose(i_f) * (arm["rest_fore"] as Transform3D).affine_inverse()
			(arm["fore"] as Node3D).transform = Ti * fg

	# --- 3. Legs: freestyle flutter kick at surface, upright airborne leg poise,
	# and anatomical knee/hip bend when crouching out of water
	if _crawl > 0.001 or _air > 0.001 or _crouch > 0.001:
		_apply_legs(skel, TH, THi, cl)

	# the display turns to read upright while the wrist is raised (a digital
	# screen, like a smartwatch): no more reading it sideways
	var cam3 := get_parent() as Camera3D
	if _screen and cam3:
		var g := (_screen.get_parent() as Node3D).global_transform * _screen_base
		var n := g.basis.z.normalized()
		var cu := cam3.global_transform.basis.y
		var want := (cu - n * cu.dot(n)).normalized()
		var ang := g.basis.y.normalized().signed_angle_to(want, n)
		_screen.transform = _screen_base * Transform3D(Basis(Vector3(0, 0, 1), ang * _w), Vector3.ZERO)


## Lays an arm (shoulder S, elbow E, wrist H and the hand's directions, in the
## space `T_use` takes to the skeleton) over its current pose with weight `wt`.
func _set_arm(skel: Skeleton3D, arm: Dictionary, T_use: Transform3D, S: Vector3, E: Vector3, H: Vector3,
		hinge: Vector3, hand_fwd: Vector3, hand_up: Vector3, fore_up: Vector3, wt: float) -> void:
	var fdir := (H - E).normalized()
	hand_up = (hand_up - hand_fwd * hand_up.dot(hand_fwd))
	if hand_up.length() < 0.001:
		hand_up = Vector3.RIGHT * float(arm["side"])
	hand_up = hand_up.normalized()
	if fore_up == Vector3.ZERO:
		# the forearm takes half the wrist's twist (pronation), the hand the rest
		var h_perp := (hinge - fdir * hinge.dot(fdir)).normalized()
		var u_perp := (hand_up - fdir * hand_up.dot(fdir)).normalized()
		fore_up = h_perp.slerp(u_perp, 0.5) if h_perp.dot(u_perp) > -0.95 else h_perp
	var b := T_use.basis
	var Ss := T_use * S
	var Es := T_use * E
	var Hs := T_use * H
	var ik := {
		"upper": _frame(Ss, Es, (b * hinge).normalized()),
		"fore": _frame(Es, Hs, (b * fore_up).normalized()),
		"hand": Transform3D(Basis.looking_at((b * hand_fwd).normalized(), (b * hand_up).normalized()), Hs),
	}
	var now := {}
	for key: String in ik:
		now[key] = skel.get_bone_global_pose(arm["bone_" + key])
	for key: String in ik:   # parents first
		skel.set_bone_global_pose(arm["bone_" + key], (now[key] as Transform3D).interpolate_with(
				(ik[key] as Transform3D) * (arm["rest_" + key] as Transform3D), wt))


## Poses the legs in body-horizon space for surface front-crawl flutter kick or
## upright airborne falling/jumping posture.
func _apply_legs(skel: Skeleton3D, TH: Transform3D, THi: Transform3D, cl: float) -> void:
	var right_s := (TH.basis * Vector3.RIGHT).normalized()
	var vy_n := clampf(player.velocity.y / 8.0, -1.0, 1.0)
	var fall_w := clampf(-vy_n, 0.0, 1.0)
	for leg: Dictionary in _legs:
		var side: float = leg["side"]
		var it: int = leg["bone_thigh"]
		var is_: int = leg["bone_shin"]
		var if_: int = leg["bone_foot"]
		if it < 0 or is_ < 0 or if_ < 0:
			continue
		var l_th: float = float(leg["len_thigh"]) * cl
		var l_sh: float = float(leg["len_shin"]) * cl
		var l_fo: float = float(leg["len_foot"]) * cl
		var hip_h := THi * skel.get_bone_global_pose(it).origin
		var wt := 0.0
		var thigh_dir := Vector3.DOWN
		var shin_dir := Vector3.DOWN
		var foot_dir := Vector3.FORWARD
		if _air >= _crawl and _air > 0.001:
			# upright airborne stance: dynamic athletic jump/fall silhouette (asymmetric knee tuck)
			wt = _air * _air * (3.0 - 2.0 * _air)
			var lead := side < 0.0
			var hip_fwd := (0.44 + 0.22 * fall_w) if lead else (0.14 + 0.12 * fall_w)
			var knee_back := (0.72 + 0.30 * fall_w) if lead else (0.36 + 0.22 * fall_w)
			thigh_dir = Vector3(side * 0.06, -cos(hip_fwd), -sin(hip_fwd)).normalized()
			var shin_a := hip_fwd - knee_back
			shin_dir = Vector3(side * 0.04, -cos(shin_a), -sin(shin_a)).normalized()
			foot_dir = Vector3(side * 0.04, -0.38, -0.92).normalized()
		elif _crawl > 0.001:
			# 4-beat freestyle flutter kick trailing cleanly behind the hips under water
			wt = _crawl * _crawl * (3.0 - 2.0 * _crawl)
			var kph := player.swim_phase * 2.0 + (0.0 if side > 0.0 else PI)
			# base downward trail (~14 deg) + alternating hip whip
			var th_a := -0.24 + crawl_flutter_amp * sin(kph)
			# flexible knee bend lagging behind the hip downbeat
			var knee_flex := 0.14 + 0.34 * maxf(0.0, sin(kph - 0.85))
			var sh_a := th_a - knee_flex
			# streamlined plantar-flexed foot trailing along the kick
			var fo_a := sh_a - 0.18 + 0.14 * sin(kph - 1.35)
			thigh_dir = Vector3(side * 0.03, sin(th_a), cos(th_a)).normalized()
			shin_dir = Vector3(side * 0.02, sin(sh_a), cos(sh_a)).normalized()
			foot_dir = Vector3(side * 0.02, sin(fo_a), cos(fo_a)).normalized()
		elif _crouch > 0.001:
			# Out-of-water stealth crouch: thighs pitch forward, knees flex ~58 deg, feet stay grounded
			wt = _crouch * _crouch * (3.0 - 2.0 * _crouch)
			var stride := sin(player.walk_phase) * 0.18 * player.walk_amt * side
			var th_fwd := 0.76 + stride
			var sh_back := 0.72 - stride * 0.5
			thigh_dir = Vector3(side * 0.05, -cos(th_fwd), -sin(th_fwd)).normalized()
			shin_dir = Vector3(side * 0.04, -cos(sh_back), sin(sh_back)).normalized()
			foot_dir = Vector3(side * 0.04, -0.12, -0.99).normalized()
		if wt > 0.001:
			var knee_h := hip_h + thigh_dir * l_th
			var ank_h := knee_h + shin_dir * l_sh
			var toe_h := ank_h + foot_dir * l_fo
			var hip_s := TH * hip_h
			var knee_s := TH * knee_h
			var ank_s := TH * ank_h
			var toe_s := TH * toe_h
			var ik_t := _frame(hip_s, knee_s, right_s) * (leg["rest_thigh"] as Transform3D)
			var ik_s := _frame(knee_s, ank_s, right_s) * (leg["rest_shin"] as Transform3D)
			var ik_f := _frame(ank_s, toe_s, right_s) * (leg["rest_foot"] as Transform3D)
			skel.set_bone_global_pose(it, skel.get_bone_global_pose(it).interpolate_with(ik_t, wt))
			skel.set_bone_global_pose(is_, skel.get_bone_global_pose(is_).interpolate_with(ik_s, wt))
			skel.set_bone_global_pose(if_, skel.get_bone_global_pose(if_).interpolate_with(ik_f, wt))


func _pose_fingers(arm: Dictionary, curl: float, tuck: float, wt: float, side: float, mode := "", u := 0.0) -> void:
	var c := curl - 0.38   # the model's hands are already relaxed
	var weights := [0.55, 1.0, 0.75]
	var cascade := [0.0, 0.08, 0.17, 0.27]   # natural anatomical curl increase from index to pinky
	var skel := body.character.skeleton
	var arm_ph := u * TAU
	var rec_w := smoothstep(0.45, 0.65, u) * (1.0 - smoothstep(0.84, 0.98, u)) if mode == "crawl" else 0.0
	for j: Array in arm["joints"]:
		var k: int = j[4]
		var fi: int = j[5]
		var fo := 0.0
		# idle watch fidgeting while reading the watch
		if side < 0.0 and _w > 0.05:
			var raw_fo := 0.12 * sin(_time * 1.6 - fi * 0.75) + 0.06 if not j[3] else 0.15 * sin(_time * 2.3)
			fo += raw_fo * _w
		# organic finger articulation during surface swimming & airborne balance
		if finger_motion > 0.001 and _w < 0.5:
			if mode == "crawl":
				if j[3]:
					fo += sin(arm_ph - 0.5) * 0.08 * finger_motion
				else:
					# fingers curl loosely in a pinky-led cascade over the water during recovery,
					# then unfurl wave-like from index to pinky as the hand slices into the sea
					var wave := sin(arm_ph * 2.0 - fi * 0.65) * 0.12 + sin(arm_ph - fi * 0.48) * 0.10
					var casc := float(cascade[mini(fi, 3)]) * lerpf(0.28, 1.0, rec_w)
					var tip_loosen := 0.08 * float(k) * rec_w
					fo += (wave + casc + tip_loosen) * finger_motion
			elif mode == "back":
				if j[3]:
					fo += sin(arm_ph) * 0.07 * finger_motion
				else:
					var wave := sin(arm_ph - fi * 0.55) * 0.14
					var casc := float(cascade[mini(fi, 3)]) * 0.65
					fo += (wave + casc) * finger_motion
			elif mode == "air":
				if j[3]:
					fo += sin(_time * 3.8 + side) * 0.06 * finger_motion
				else:
					var wave := sin(_time * 4.4 + side * 1.1 - fi * 0.55) * 0.11
					var casc := float(cascade[mini(fi, 3)]) * 0.75
					fo += (wave + casc) * finger_motion
		var ang := 0.0
		if j[3]:
			# thumb: gentle streamline alignment without hooking downward under the palm
			var thumb_c := clampf((c + fo) * 0.35 + tuck * 0.12, -0.08, 0.28)
			ang = thumb_c * (0.40 if k == 0 else 0.22)
		else:
			var cf := c + fo
			ang = cf * float(weights[k]) * (1.15 if k > 0 else 1.0)
		var q := (j[1] as Quaternion) * Quaternion(j[2], ang)
		skel.set_bone_pose_rotation(j[0], skel.get_bone_pose_rotation(j[0]).slerp(q, wt))


## Elbow position for a shoulder S and wrist target H (camera space), plus the
## elbow's hinge axis (the elbow points down / out, the forearm folds forward).
func _solve_elbow(S: Vector3, H: Vector3, side: float, up: float, fo: float, high := 0.0) -> Array:
	# elbow out and down; out and UP for the crawl's recovery over the water
	return _elbow(S, H, side, up, fo, Vector3(side, -0.6, 0.15).lerp(Vector3(side * 0.7, 0.8, 0.25), high))


func _elbow(S: Vector3, H: Vector3, side: float, up: float, fo: float, pole: Vector3) -> Array:
	var to := H - S
	var d := clampf(to.length(), 0.05, up + fo - 0.002)
	var dir := to.normalized()
	var x := (up * up - fo * fo + d * d) / (2.0 * d)
	var h := sqrt(maxf(up * up - x * x, 0.0))
	pole = (pole - dir * pole.dot(dir)).normalized()
	return [S + dir * x + pole * h, pole.cross(dir).normalized() * side]


## Runs DiverArms._apply after the animation has posed the skeleton.
class _ArmPose extends SkeletonModifier3D:
	var arms: DiverArms

	func _process_modification_with_delta(delta: float) -> void:
		if arms and arms.player:
			arms._apply(delta)


class _WatchFace extends Control:
	## Minimalist icon-only smartwatch display (zero cluttered text; full details live in InventoryUI).
	var arms: DiverArms

	func _draw() -> void:
		var c := Vector2(128, 128)
		var p := arms.player
		draw_circle(c, 126.0, Color(0.014, 0.028, 0.036))
		# Clean minimalist bezel ticks (12 hour dots, no numbers)
		for i in 12:
			var a := TAU * i / 12.0
			var d := Vector2(sin(a), -cos(a))
			draw_circle(c + d * 117.0, 3.0 if i % 3 == 0 else 1.8, Color(0.32, 0.80, 0.82, 0.75 if i % 3 == 0 else 0.38))
		if p == null:
			return
		var o2_cap := p.max_oxygen()
		var o2 := clampf(p.oxygen / o2_cap, 0.0, 1.0)
		var hp := clampf(p.health / 100.0, 0.0, 1.0)
		var hg := clampf(p.hunger / 100.0, 0.0, 1.0)
		var st := clampf(p.suit_integrity / 100.0, 0.0, 1.0)
		var o2c := Color(0.32, 0.88, 1.0) if o2 > 0.25 else Color(1.0, 0.32, 0.25)

		# Outer ring: Oxygen gauge (pure graphic arc)
		draw_arc(c, 102.0, 0.0, TAU, 48, Color(0.32, 0.88, 1.0, 0.14), 8.0, true)
		if o2 > 0.01:
			draw_arc(c, 102.0, -PI * 0.5, -PI * 0.5 + TAU * o2, 56, o2c, 8.0, true)

		# Three minimalist inner status arcs: Health (top-left), Hunger (bottom), Suit (top-right)
		_mini_arc(c, 82.0, deg_to_rad(155.0), deg_to_rad(250.0), hp, Color(0.96, 0.32, 0.30))
		_mini_arc(c, 82.0, deg_to_rad(35.0), deg_to_rad(130.0), hg, Color(0.96, 0.62, 0.24))
		_mini_arc(c, 82.0, deg_to_rad(280.0), deg_to_rad(375.0), st, Color(0.35, 0.92, 0.76))

		# Center status icon ONLY (no text!)
		var icon_id := "oxygen"
		if arms.watch > 0.35:
			icon_id = "holo"
			draw_arc(c, 58.0, 0.0, TAU, 36, Color(0.38, 0.96, 1.0, 0.45), 2.5, true)
		elif not p.hazards.is_empty():
			icon_id = "warning"
		elif not p.mask_on_face():
			icon_id = "mask"
		elif p.on_land or p.in_base:
			icon_id = "suit"
		var tex := HudIcons.tex(icon_id, 68)
		if tex:
			draw_texture_rect(tex, Rect2(c - Vector2(34, 34), Vector2(68, 68)), false)

		# Tiny glowing status dots for flashlight & mask along inner dial edge (purely iconic)
		draw_circle(c + Vector2(-40, 44), 5.0, Color(1.0, 0.94, 0.55) if p.flashlight_on else Color(0.25, 0.32, 0.36))
		draw_circle(c + Vector2(40, 44), 5.0, Color(0.38, 0.94, 1.0) if p.mask_worn else Color(1.0, 0.35, 0.28))

	func _mini_arc(c: Vector2, r: float, a0: float, a1: float, frac: float, col: Color) -> void:
		draw_arc(c, r, a0, a1, 20, Color(col, 0.16), 5.5, true)
		if frac > 0.01:
			draw_arc(c, r, a0, lerpf(a0, a1, frac), 20, col, 5.5, true)
