class_name DiverArms
extends Node3D
## First-person diver arms (child of the camera). Each arm is a two-bone
## chain solved with IK toward a hand target that follows a breaststroke
## cycle driven by Player.swim_phase, so the visible stroke matches the
## thrust pulses of the swim physics. The arms are the diver character's own
## (DiverCharacter, built in Blender): the IK frames drive its skeleton and
## only the arm regions are drawn, so whatever the diver wears shows here.
## Fingers curl through the bones, and a dive computer on the left wrist:
## Tab / I raises the wrist to the face and the watch shows the inventory.

const FINGER_NAMES := ["index", "middle", "ring", "pinky"]
# the stroke key poses below were designed for this shoulder and arm length;
# they are rescaled to the character's real arms
const SHOULDER_REF := Vector3(0.22, -0.46, 0.2)
const REACH_REF := 0.705
# swimming view: shoulders sit a little lower / further back than anatomy so
# the hands enter the view from below
const FP_DROP := Vector3(0.0, -0.15, 0.06)
const WATCH_AT := 0.8          # watch position along the forearm (0 elbow, 1 wrist)
# breaststroke key poses for the RIGHT hand: [t, position, palm roll]
const KEYS := [
	[0.00, Vector3(0.16, -0.17, -0.55), 0.15],
	[0.18, Vector3(0.30, -0.19, -0.48), 0.9],
	[0.36, Vector3(0.37, -0.29, -0.31), 1.45],
	[0.54, Vector3(0.2, -0.36, -0.27), 0.5],
	[0.72, Vector3(0.15, -0.26, -0.38), 0.0],
	[1.00, Vector3(0.16, -0.17, -0.55), 0.15],
]
const IDLE := Vector3(0.24, -0.5, -0.4)
# front crawl at the surface, RIGHT hand: [t, position, palm roll, elbow high].
# The hand enters in front, pulls under the body, leaves the water at the hip
# and swings forward over the water with the elbow up; the left arm runs half
# a cycle behind.
const CRAWL := [
	[0.00, Vector3(0.1, -0.1, -0.62), 0.15, 0.5],
	[0.14, Vector3(0.13, -0.3, -0.6), 0.0, 0.0],
	[0.32, Vector3(0.17, -0.52, -0.4), 0.1, 0.0],
	[0.48, Vector3(0.28, -0.64, -0.12), 0.5, 0.0],
	[0.60, Vector3(0.4, -0.5, -0.02), 1.2, 0.8],
	[0.80, Vector3(0.32, -0.02, -0.34), 1.0, 1.0],
	[1.00, Vector3(0.1, -0.1, -0.62), 0.15, 0.5],
]
# where the watch face sits (camera space) when you look at it
const LOOK_WATCH := Vector3(-0.04, -0.075, -0.29)
const LOOK_DIR := Vector3(1.0, 0.06, -0.32)   # forearm nearly level across the view: the dial reads upright

var player: Player
var watch_open := false
var watch := 0.0               # 0 = arm in the stroke, 1 = watch raised to the face
var _land := 0.0               # 0 swimming, 1 walking
var _surf := 0.0               # 0 under water, 1 swimming at the surface
var _arms := []                # per side: dictionary of nodes
var _face: Control
var _vp: SubViewport
var _screen: MeshInstance3D    # the dial's display (turns upright when the wrist is raised)
var _screen_base := Transform3D.IDENTITY
var character: DiverCharacter
var _to_skel := Transform3D.IDENTITY   # this node's space -> skeleton space
var _upper := 0.3
var _fore := 0.24
var _time := 0.0
var _grab := 99.0              # seconds since the right hand reached out to take something
var _drown := 0.0              # 0 .. 1: out of air, fighting for the surface
var _dead_t := 0.0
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
	character = DiverCharacter.new()
	character.first_person = true
	add_child(character)
	var skel := character.skeleton
	# eyes of the model at the camera
	var eyes := character.part("Eyes")
	if eyes:
		character.position = -(_rel(eyes) * eyes.get_aabb().get_center())
	_to_skel = _rel(skel).affine_inverse()
	for side in [-1.0, 1.0]:
		var sfx := ".R" if side > 0.0 else ".L"
		var arm := {"side": side, "curl": 0.5, "sfx": sfx, "fo": [0.0, 0.0, 0.0, 0.0, 0.0]}
		# IK frames (unscaled pivots, also carry the watch)
		for b in ["upper", "fore", "hand"]:
			var piv := Node3D.new()
			add_child(piv)
			arm[b] = piv
		_rig_arm(arm, skel)
		if side < 0.0:
			_build_watch(arm["fore"])
		_arms.append(arm)
	# own render layer so the head-mounted flashlight does not blow them out
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = 2
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Transform of a descendant node relative to this node.
func _rel(n: Node3D) -> Transform3D:
	var tr := Transform3D.IDENTITY
	var at: Node = n
	while at != self and at != null:
		tr = (at as Node3D).transform * tr
		at = at.get_parent()
	return tr


## Bone indices, rest frames (camera space) and finger curl axes of one arm.
## Rest frames: segment direction + elbow hinge axis (arm hangs in the A-pose,
## elbow flexes forward), so IK frames built the same way map onto them.
func _rig_arm(arm: Dictionary, skel: Skeleton3D) -> void:
	var sfx: String = arm["sfx"]
	var side: float = arm["side"]
	var to_cam := _to_skel.affine_inverse()
	var rest := func(name: String) -> Transform3D: return to_cam * skel.get_bone_global_rest(skel.find_bone(name + sfx))
	var sh: Vector3 = rest.call("upper_arm").origin
	var el: Vector3 = rest.call("forearm").origin
	var wr: Vector3 = rest.call("hand").origin
	var kn: Vector3 = rest.call("middle_1").origin
	arm["S_rest"] = sh
	_upper = sh.distance_to(el)
	_fore = el.distance_to(wr)
	# hinge axis pointing outward on both arms (a plain cross product flips
	# sign on the mirrored left arm, which twisted its forearm against the hand)
	var hinge := (el - sh).normalized().cross(Vector3.FORWARD).normalized() * side
	var back := Vector3(side, 0, 0)    # back of the hand faces outward in the A-pose
	var frames := {"upper": _frame(sh, el, hinge), "fore": _frame(el, wr, hinge), "hand": _frame(wr, kn, back)}
	for key in [["upper", "upper_arm"], ["fore", "forearm"], ["hand", "hand"]]:
		var i := skel.find_bone(key[1] + sfx)
		arm["bone_" + key[0]] = i
		# bone pose relative to the segment frame (camera space)
		arm["rest_" + key[0]] = (frames[key[0]] as Transform3D).affine_inverse() * (rest.call(key[1]) as Transform3D)
	arm["bone_shoulder"] = skel.find_bone("shoulder" + sfx)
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
			var tw := _to_skel.basis * toward
			var axis := g.basis.inverse() * d.normalized().cross(tw).normalized()
			joints.append([i, skel.get_bone_rest(i).basis.get_rotation_quaternion(), axis.normalized(), f == "thumb", k, fi])
	arm["joints"] = joints


static func _frame(a: Vector3, b: Vector3, up: Vector3) -> Transform3D:
	var dir := (b - a).normalized()
	up = (up - dir * up.dot(dir))
	if up.length() < 0.001:
		up = Vector3.BACK - dir * dir.z
	return Transform3D(Basis.looking_at(dir, up.normalized()), a)


## Moves bone `b` so its segment follows the camera-space frame `f`.
func _pose(arm: Dictionary, b: String, f: Transform3D) -> void:
	character.skeleton.set_bone_global_pose(arm["bone_" + b], _to_skel * f * (arm["rest_" + b] as Transform3D))


## Dive computer on the left forearm. Its screen is a SubViewport drawn by
## _WatchFace: depth / oxygen while swimming, the inventory when raised.
func _build_watch(fore: Node3D) -> void:
	var w := Node3D.new()
	w.position = Vector3(0, 0, -_fore * WATCH_AT)
	fore.add_child(w)
	var ry := 0.031   # forearm radius (vertical) at the watch
	# strap around the wrist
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


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode != KEY_TAB and event.physical_keycode != KEY_I:
		return
	if player == null or player.dead or (MapView.instance and MapView.instance.is_open):
		return
	set_watch(not watch_open)
	get_viewport().set_input_as_handled()


## The right hand reaches out and closes on what you harvest.
func grab() -> void:
	_grab = 0.0


func set_watch(on: bool) -> void:
	if on == watch_open:
		return
	watch_open = on
	Audio.play("ui_hover" if on else "ui_click", -12.0, 0.05)


static func _sample(t: float, keys := KEYS) -> Array:
	t = fposmod(t, 1.0)
	for i in keys.size() - 1:
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if t <= float(b[0]):
			var u := (t - float(a[0])) / (float(b[0]) - float(a[0]))
			u = u * u * (3.0 - 2.0 * u)
			var hi := lerpf(a[3], b[3], u) if a.size() > 3 else 0.0
			return [(a[1] as Vector3).lerp(b[1], u), lerpf(a[2], b[2], u), hi]
	return [keys[0][1], keys[0][2], 0.0]


## 0 before a, eases up to 1 by b, holds until c, eases back to 0 by d.
static func _env(x: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, x) * (1.0 - smoothstep(c, d, x))


func _process(delta: float) -> void:
	if player == null:
		return
	if player.dead:
		watch_open = false
	_dead_t = _dead_t + delta if player.dead else 0.0
	var swimming := not player.on_land and not player.in_base
	_grab += delta
	var no_air := player.oxygen <= 0.0 and swimming and not player.at_surface and not player.dead
	_drown = move_toward(_drown, 1.0 if no_air else 0.0, delta * 2.5)
	# dying in the water: the arms go limp and float up in front of the face
	var limp := smoothstep(0.0, 2.5, _dead_t) if player.dead and swimming else 0.0
	watch = move_toward(watch, 1.0 if watch_open else 0.0, delta * 3.2)
	var w := watch * watch * (3.0 - 2.0 * watch)
	var cam := get_parent() as Camera3D
	if cam:
		cam.fov = Settings.fov - 12.0 * w   # focus on the wrist
	visible = (not player.in_base or w > 0.01) and (not player.dead or (swimming and _dead_t < 7.0)) and player.view_t < 0.5
	if not visible:
		return
	if _face:
		_face.queue_redraw()
	_land = move_toward(_land, 1.0 if player.on_land else 0.0, delta * 3.0)
	_surf = move_toward(_surf, 1.0 if player.at_surface and not player.on_land and not player.in_base else 0.0, delta * 2.5)
	var ceff := clampf(player.swim_effort * 1.3, 0.0, 1.0)
	# surfacing: a last strong push down with both arms, then the right hand
	# comes up and wipes the water off the mask
	var st := player.surfacing_t
	var push := _env(st, 0.0, 0.08, 0.3, 0.55)
	var wipe := _env(st, 0.45, 0.72, 1.3, 1.65)
	var wipe_y := lerpf(0.02, -0.34, smoothstep(0.75, 1.4, st))
	_time += delta
	var eff_base := clampf(player.swim_effort * 1.2, 0.0, 1.0) * (1.0 - _land)
	var t := player.swim_phase / TAU
	var k := (_upper + _fore) / REACH_REF
	var skel := character.skeleton
	for arm in _arms:
		var side: float = arm["side"]
		# the watch arm leaves the stroke; the free arm keeps swimming
		var eff := eff_base * (1.0 - w * 0.7 if side < 0.0 else 1.0)
		var smp := _sample(t)
		var stroke: Vector3 = smp[0]
		var idle := IDLE + Vector3(0.03 * sin(player.swim_phase * 0.9), 0.02 * sin(player.swim_phase * 1.3 + side), 0)
		if side > 0.0:
			# reading the watch narrows the view: the free hand rides a little
			# higher and inward so it stays in frame
			idle = idle.lerp(Vector3(0.2, -0.33, -0.47), w)
			stroke = stroke.lerp(stroke + Vector3(-0.03, 0.06, -0.02), w)
		var target := idle.lerp(stroke, eff)
		var roll_r: float = lerpf(0.3, float(smp[1]), eff)
		var high := 0.0
		if _surf > 0.001:
			# crawl when moving, sculling (treading water) when still
			var cs := _sample(t + (0.0 if side > 0.0 else 0.5), CRAWL)
			var sp := _time * 2.6
			var tread := Vector3(0.25 + 0.08 * sin(sp), -0.3 + 0.015 * sin(sp * 2.0), -0.44 + 0.03 * cos(sp))
			var s_target: Vector3 = tread.lerp(cs[0], ceff)
			if side > 0.0:
				s_target = s_target.lerp(s_target + Vector3(-0.03, 0.06, -0.02), w)
			target = target.lerp(s_target, _surf)
			roll_r = lerpf(roll_r, lerpf(0.55 * sin(sp + 0.6), float(cs[1]), ceff), _surf)
			high = float(cs[2]) * ceff * _surf
		target = target.lerp(Vector3(0.3, -0.6, -0.12), push)
		roll_r = lerpf(roll_r, 0.7, push)
		high *= 1.0 - push
		if _drown > 0.001:
			# out of air: the hands claw upward toward the surface, out of time
			var ph := _time * (5.2 + side * 0.9) + side * 1.7
			var reach := Vector3(0.2 + 0.07 * sin(ph * 0.7), -0.02 + 0.2 * sin(ph), -0.42 + 0.1 * cos(ph * 0.8))
			target = target.lerp(reach, _drown)
			roll_r = lerpf(roll_r, 0.9 + 0.6 * sin(ph * 1.3), _drown)
		if limp > 0.001:
			var dr := _time * 0.6 + side
			target = target.lerp(Vector3(0.3 + 0.03 * sin(dr), -0.2 + 0.04 * sin(dr * 0.7), -0.4), limp)
			roll_r = lerpf(roll_r, 0.5, limp)
		var gw := _env(_grab, 0.0, 0.16, 0.28, 0.6) if side > 0.0 else 0.0
		if gw > 0.001:
			# a quick reach forward and down, then back with the catch
			target = target.lerp(Vector3(0.1, -0.24, -0.6), gw)
			roll_r = lerpf(roll_r, 0.25, gw)
		if _land > 0.001:
			# walking: arms hang low and swing opposite to the legs
			var sw := sin(player.walk_phase + (0.0 if side > 0.0 else PI)) * player.walk_amt
			target = target.lerp(Vector3(0.27, -0.6 + 0.03 * absf(sw), -0.3 - 0.1 * sw), _land)
		# hands never cross the midline: keep a gap between the gloves
		target.x = maxf(target.x, 0.14) * side
		var roll: float = roll_r * side
		var S_rest: Vector3 = arm["S_rest"]
		var S := S_rest + FP_DROP
		# designed poses -> this character's shoulder and arm length
		target = S + (target - Vector3(SHOULDER_REF.x * side, SHOULDER_REF.y, SHOULDER_REF.z)) * k
		var lw := w if side < 0.0 else 0.0
		S = S.lerp(S_rest, lw)   # the watch arm lifts its shoulder
		var hand_fwd: Vector3
		var hand_up: Vector3
		var res := _solve_elbow(S, target, side, high)
		var E: Vector3 = res[0]
		var hinge: Vector3 = res[1]
		var H := E + (target - E).normalized() * _fore
		hand_fwd = (H - E).normalized().lerp(Vector3(side * 0.12, -0.05, -1.0).normalized(), 0.45).normalized()
		hand_up = Vector3.UP.rotated(hand_fwd, -roll)
		if lw > 0.0:
			var d := LOOK_DIR.normalized()
			var lH := LOOK_WATCH + d * _fore * (1.0 - WATCH_AT)
			var wres := _solve_elbow(S, lH, side)
			var wE: Vector3 = wres[0]
			E = E.lerp(wE, lw)
			H = H.lerp(wE + (lH - wE).normalized() * _fore, lw)
			hinge = hinge.slerp(wres[1], lw)
			var face := (-LOOK_WATCH).normalized()
			# relaxed wrist: the hand drops slightly away from the face
			hand_fwd = hand_fwd.lerp(((H - E).normalized() - face * 0.3).normalized(), lw).normalized()
			hand_up = hand_up.lerp(face, lw).normalized()
			# small living wrist motion while holding the watch up
			hand_fwd = hand_fwd.rotated(face, sin(_time * 0.8) * 0.05 * lw).normalized()
			hand_up = hand_up.rotated(hand_fwd, sin(_time * 0.57 + 1.0) * 0.06 * lw)
		var ww := wipe if side > 0.0 else 0.0
		if ww > 0.001:
			# palm over the mask, fingers up, sliding down across the glass
			var wt := Vector3(0.025, wipe_y - 0.12, -0.18)
			var wres := _solve_elbow(S, wt, side)
			var wE: Vector3 = wres[0]
			E = E.lerp(wE, ww)
			H = H.lerp(wE + (wt - wE).normalized() * _fore, ww)
			hinge = hinge.slerp(wres[1], ww)
			hand_fwd = hand_fwd.lerp(Vector3(-0.2, 1.0, 0.05).normalized(), ww).normalized()
			hand_up = hand_up.lerp(Vector3(0.1, 0.0, -1.0).normalized(), ww).normalized()
		var fdir := (H - E).normalized()
		hand_up = (hand_up - hand_fwd * hand_up.dot(hand_fwd)).normalized()
		# forearm takes half the wrist's twist (pronation), the hand the rest
		var h_perp := (hinge - fdir * hinge.dot(fdir)).normalized()
		var u_perp := (hand_up - fdir * hand_up.dot(fdir)).normalized()
		var fore_up := h_perp.slerp(u_perp, 0.5) if h_perp.dot(u_perp) > -0.95 else h_perp
		if lw > 0.0:
			fore_up = fore_up.lerp((-LOOK_WATCH).normalized(), lw).normalized()
		(arm["upper"] as Node3D).transform = _frame(S, E, hinge)
		(arm["fore"] as Node3D).transform = _frame(E, H, fore_up)
		(arm["hand"] as Node3D).transform = Transform3D(Basis.looking_at(hand_fwd, hand_up), H)
		# the clavicle follows the shoulder offset
		var sb: int = arm["bone_shoulder"]
		var off := _to_skel.basis * (S - S_rest)
		skel.set_bone_global_pose(sb, Transform3D(Basis.IDENTITY, off) * skel.get_bone_global_rest(sb))
		_pose(arm, "upper", (arm["upper"] as Node3D).transform)
		_pose(arm, "fore", (arm["fore"] as Node3D).transform)
		_pose(arm, "hand", (arm["hand"] as Node3D).transform)
		# finger curl: flat and together on the power stroke, relaxed otherwise
		var power := clampf(1.0 - absf(fposmod(t, 1.0) - 0.33) / 0.22, 0.0, 1.0)
		var curl := lerpf(0.5, lerpf(0.42, 0.12, power), eff)
		if _surf > 0.001:
			var cp := fposmod(t + (0.0 if side > 0.0 else 0.5), 1.0)
			var cpow := clampf(1.0 - absf(cp - 0.3) / 0.25, 0.0, 1.0)
			curl = lerpf(curl, lerpf(0.42, lerpf(0.42, 0.14, cpow), ceff), _surf)
		curl = lerpf(curl, 0.15, push)
		curl = lerpf(curl, 0.22, ww)
		curl = lerpf(curl, 0.45, lw)
		curl = lerpf(curl, 0.78 + 0.18 * sin(_time * (9.0 + side)), _drown)
		curl = lerpf(curl, 0.55, limp)
		if side > 0.0:
			curl = lerpf(curl, 0.95, _env(_grab, 0.12, 0.24, 0.4, 0.7))
		arm["curl"] = lerpf(float(arm["curl"]), curl, 1.0 - exp(-10.0 * delta))
		# per-finger motion: a slight trailing wave through the stroke, and
		# idle fidgeting (a ripple across the fingers, thumb rubbing the index)
		# while the hand is held up to read the watch
		var fo: Array = arm["fo"]
		for fi in 5:
			var want := 0.07 * sin(player.swim_phase - fi * 0.45) * eff
			if fi < 4:
				want += lw * (0.2 * sin(_time * 1.6 - fi * 0.75) + 0.1 * sin(_time * 0.53 + fi * 2.1) + 0.12)
			else:
				want += lw * (0.3 + 0.25 * sin(_time * 2.3))
			fo[fi] = lerpf(float(fo[fi]), want, 1.0 - exp(-8.0 * delta))
		_curl(arm)
	# the display turns to read upright while the wrist is raised (a digital
	# screen, like a smartwatch): no more reading it sideways
	if _screen and cam:
		var g := (_screen.get_parent() as Node3D).global_transform * _screen_base
		var n := g.basis.z.normalized()
		var cu := cam.global_transform.basis.y
		var want := (cu - n * cu.dot(n)).normalized()
		var ang := g.basis.y.normalized().signed_angle_to(want, n)
		_screen.transform = _screen_base * Transform3D(Basis(Vector3(0, 0, 1), ang * w), Vector3.ZERO)


func _curl(arm: Dictionary) -> void:
	var c: float = arm["curl"] - 0.38   # the model's hands are already relaxed
	var weights := [0.55, 1.0, 0.75]
	var skel := character.skeleton
	for j: Array in arm["joints"]:
		var k: int = j[4]
		var cf := c + float(arm["fo"][j[5]])
		var ang := cf * 0.45 if j[3] else cf * float(weights[k]) * (1.15 if k > 0 else 1.0)
		skel.set_bone_pose_rotation(j[0], (j[1] as Quaternion) * Quaternion(j[2], ang))


## Elbow position for a shoulder S and wrist target H, plus the elbow's hinge
## axis (the elbow points down / out, the forearm folds forward).
func _solve_elbow(S: Vector3, H: Vector3, side: float, high := 0.0) -> Array:
	var to := H - S
	var d := clampf(to.length(), 0.05, _upper + _fore - 0.002)
	var dir := to.normalized()
	var x := (_upper * _upper - _fore * _fore + d * d) / (2.0 * d)
	var h := sqrt(maxf(_upper * _upper - x * x, 0.0))
	# elbow out and down; out and UP for the crawl's recovery over the water
	var pole := Vector3(side, -0.6, 0.15).lerp(Vector3(side * 0.7, 0.8, 0.25), high)
	pole = (pole - dir * pole.dot(dir)).normalized()
	return [S + dir * x + pole * h, pole.cross(dir).normalized() * side]


class _WatchFace extends Control:
	var arms: DiverArms

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var c := Vector2(128, 128)
		var p := arms.player
		draw_circle(c, 126.0, Color(0.015, 0.03, 0.035))
		# minute ticks
		for i in 60:
			var a := TAU * i / 60.0
			var d := Vector2(sin(a), -cos(a))
			var l := 10.0 if i % 5 == 0 else 5.0
			draw_line(c + d * 122.0, c + d * (122.0 - l), Color(0.3, 0.75, 0.72, 0.8 if i % 5 == 0 else 0.4), 2.0 if i % 5 == 0 else 1.0)
		if p == null:
			return
		var o2 := clampf(p.oxygen / Player.MAX_OXYGEN, 0.0, 1.0)
		var o2c := Color(0.3, 0.85, 1.0) if o2 > 0.25 else Color(1.0, 0.35, 0.25)
		# oxygen ring
		draw_arc(c, 108.0, -PI * 0.5, -PI * 0.5 + TAU * o2, 64, o2c, 6.0, true)
		var white := Color(0.88, 0.98, 0.96)
		var dim := Color(0.45, 0.75, 0.72)
		if arms.watch > 0.35:
			_center(font, "INVENTARIO", 64, 20, dim)
			var y := 100.0
			for it in [["titanium", "Titanio"], ["copper", "Cobre"], ["quartz", "Cuarzo"]]:
				var tex := HudIcons.tex(it[0], 34)
				if tex:
					draw_texture_rect(tex, Rect2(Vector2(46, y - 26), Vector2(30, 30)), false)
				draw_string(font, Vector2(84, y), it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, white)
				var n := str(int(p.inventory.get(it[0], 0)))
				draw_string(font, Vector2(150, y), n, HORIZONTAL_ALIGNMENT_RIGHT, 64, 28, Color(1.0, 0.92, 0.6))
				y += 40.0
			_center(font, "SALUD %d   O₂ %ds" % [int(p.health), int(p.oxygen)], 222, 15, dim)
		else:
			_center(font, "PROF.", 76, 18, dim)
			_center(font, "%d m" % int(maxf(0.0, -p.global_position.y)), 142, 58, white)
			_center(font, "O₂ %ds" % int(p.oxygen), 186, 22, o2c)

	func _center(font: Font, s: String, y: float, fs: int, col: Color) -> void:
		var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, Vector2(128 - w * 0.5, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
