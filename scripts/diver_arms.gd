class_name DiverArms
extends Node3D
## First-person hand gestures, laid over the motion-captured clips of the
## diver's body (DiverBody): the left wrist comes up to the face to read the
## dive computer while the rest of the body keeps swimming or walking, the
## right hand wipes the water off the mask when you surface (the drops clear
## where the palm passes, HUD.wipe_mask) and reaches out to take what you
## harvest; swimming at the surface the arms stroke over the water (front
## crawl, reversed when you swim backward). Each gesture is a two-bone IK pose worked out in camera space and
## blended over the animated arm by a SkeletonModifier3D, so it always lands
## after the clip. The dive computer sits on the left forearm; Tab / I raises
## it and it shows the inventory. (Child of the camera.)

const FINGER_NAMES := ["index", "middle", "ring", "pinky"]
const WATCH_AT := 0.8          # watch position along the forearm (0 elbow, 1 wrist)
# where the watch face sits (camera space) when you look at it
const LOOK_WATCH := Vector3(-0.03, -0.07, -0.25)
const LOOK_DIR := Vector3(1.0, 0.06, -0.32)   # forearm nearly level across the view: the dial reads upright
# swimming flat the breaststroke pulls under the chest, out of sight: the arms
# turn up and in at the shoulder by these angles so it plays in front of you
const SWIM_LIFT := 0.5
const SWIM_IN := 0.42
# front crawl at the surface, RIGHT hand, camera space: [t, position, palm
# roll, elbow high]. The hand enters the water ahead, pulls under the body,
# leaves the water at the hip and swings forward over the water with the elbow
# up; the left arm runs half a cycle behind. Swimming backward the cycle runs
# in reverse. Positions are for a shoulder at CRAWL_SHOULDER.
const CRAWL := [
	[0.00, Vector3(0.1, -0.1, -0.62), 0.15, 0.5],
	[0.14, Vector3(0.13, -0.3, -0.6), 0.0, 0.0],
	[0.32, Vector3(0.17, -0.52, -0.4), 0.1, 0.0],
	[0.48, Vector3(0.28, -0.64, -0.12), 0.5, 0.0],
	[0.60, Vector3(0.4, -0.5, -0.02), 1.2, 0.8],
	[0.80, Vector3(0.32, -0.02, -0.34), 1.0, 1.0],
	[1.00, Vector3(0.1, -0.1, -0.62), 0.15, 0.5],
]
const CRAWL_REF := Vector3(0.22, -0.46, 0.2)      # shoulder the keys were designed for
const CRAWL_SHOULDER := Vector3(0.18, -0.26, 0.16) # where that shoulder sits in view
const CRAWL_SCALE := 0.8

var player: Player
var body: DiverBody
var watch_open := false
var watch := 0.0               # 0 = arm in the clip, 1 = watch raised to the face
var _arms := []                # per side: dictionary of bones, rest frames, watch pivot
var _face: Control
var _vp: SubViewport
var _screen: MeshInstance3D    # the dial's display (turns upright when the wrist is raised)
var _screen_base := Transform3D.IDENTITY
var _upper := 0.3              # arm segment lengths (skeleton units)
var _fore := 0.24
var _time := 0.0
var _grab := 99.0              # seconds since the right hand reached out to take something
var _w := 0.0                  # gesture weights this frame
var _wipe := 0.0
var _wipe_y := 0.0
var _gw := 0.0
var _drown := 0.0              # 0 .. 1: out of air, clawing for the surface
var _crawl := 0.0              # 0 .. 1: swimming at the surface (front crawl)
var _crawl_dir := 1.0          # 1 forward, -1 swimming backward
var _curl := [0.45, 0.45]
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
	body = p.body
	var skel := body.character.skeleton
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
			joints.append([i, skel.get_bone_rest(i).basis.get_rotation_quaternion(), axis.normalized(), f == "thumb", k, fi])
	arm["joints"] = joints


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


## Samples a key-pose cycle at t (0..1, wraps): [position, palm roll, elbow high].
static func _sample(t: float, keys: Array) -> Array:
	t = fposmod(t, 1.0)
	for i in keys.size() - 1:
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if t <= float(b[0]):
			var u := (t - float(a[0])) / (float(b[0]) - float(a[0]))
			u = u * u * (3.0 - 2.0 * u)
			return [(a[1] as Vector3).lerp(b[1], u), lerpf(a[2], b[2], u), lerpf(a[3], b[3], u)]
	return [keys[0][1], keys[0][2], keys[0][3]]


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
		cam.fov = Settings.fov - 12.0 * _w   # focus on the wrist
	if _face:
		_face.queue_redraw()
	# surfacing: the right hand comes up to the mask and wipes it top to bottom
	var st := player.surfacing_t
	_wipe = _env(st, 0.4, 0.68, 1.3, 1.65) if not player.dead and not player.on_land else 0.0
	_wipe_y = lerpf(0.07, -0.13, smoothstep(0.7, 1.35, st))
	_gw = _env(_grab, 0.0, 0.16, 0.28, 0.6) if not player.dead else 0.0
	var no_air := player.oxygen <= 0.0 and not player.on_land and not player.in_base and not player.at_surface and not player.dead
	_drown = move_toward(_drown, 1.0 if no_air else 0.0, delta * 2.5)
	# at the surface, moving: the arms stroke over the water (front crawl),
	# reversed when swimming backward
	var lv := player.global_transform.basis.inverse() * player.velocity
	var surf_swim := player.at_surface and not player.on_land and not player.in_base and not player.dead 			and player.swim_effort > 0.25 and Vector2(lv.x, lv.z).length() > 0.4
	_crawl = move_toward(_crawl, 1.0 if surf_swim else 0.0, delta * 3.0)
	if surf_swim:
		_crawl_dir = move_toward(_crawl_dir, -1.0 if lv.z > 0.3 else 1.0, delta * 4.0)


## Called by the skeleton modifier once the clip has posed the body.
func _apply(delta: float) -> void:
	var skel := body.character.skeleton
	var T := skel.global_transform.affine_inverse() * global_transform   # camera -> skeleton
	var Ti := T.affine_inverse()
	var cl := 1.0 / T.basis.get_scale().x        # skeleton units -> camera metres
	var up_c := _upper * cl
	var fo_c := _fore * cl
	for a in 2:
		var arm: Dictionary = _arms[a]
		var side: float = arm["side"]
		var iu: int = arm["bone_upper"]
		var i_f: int = arm["bone_fore"]
		var ih: int = arm["bone_hand"]
		var wt := 0.0
		var curl := 0.45
		var sv := body.swim_view
		if sv > 0.001:
			var rc := Basis(Vector3.RIGHT, SWIM_LIFT * sv) * Basis(Vector3.UP, SWIM_IN * sv * side)
			var tb := T.basis.orthonormalized()
			var rs := tb * rc * tb.inverse()
			var gu := skel.get_bone_global_pose(iu)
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
			# relaxed wrist: the hand drops slightly away from the face, with a
			# small living motion while it is held up
			hand_fwd = (d - face * 0.3).normalized()
			hand_up = face
			hand_fwd = hand_fwd.rotated(face, sin(_time * 0.8) * 0.05).normalized()
			hand_up = hand_up.rotated(hand_fwd, sin(_time * 0.57 + 1.0) * 0.06)
			fore_up = (face - d * face.dot(d)).normalized()
			curl = 0.45 + 0.04 * sin(_time * 1.3)
		elif side > 0.0 and maxf(_wipe, _gw) > 0.001:
			var tgt: Vector3
			if _wipe >= _gw:
				# palm on the mask, fingers up, sliding down across the glass
				wt = _wipe
				tgt = Vector3(0.02, _wipe_y, -0.13)
				hand_fwd = Vector3(-0.2, 1.0, 0.05).normalized()
				hand_up = Vector3(0.1, 0.0, -1.0).normalized()
				curl = 0.22
			else:
				# a quick reach forward and down, then back with the catch
				wt = _gw
				tgt = Vector3(0.1, -0.26, -0.6)
				hand_fwd = Vector3(0.12, -0.25, -1.0).normalized()
				hand_up = Vector3.UP.rotated(hand_fwd, -0.25)
				curl = lerpf(0.3, 0.95, _env(_grab, 0.12, 0.24, 0.4, 0.7))
			var res := _solve_elbow(S, tgt, side, up_c, fo_c)
			E = res[0]
			hinge = res[1]
			H = E + (tgt - E).normalized() * fo_c
		if _crawl > 0.001 and wt < 0.001:
			wt = _crawl
			var ph := player.swim_phase / TAU * (1.0 if _crawl_dir >= 0.0 else -1.0) + (0.0 if side > 0.0 else 0.5)
			var smp := _sample(ph, CRAWL)
			var key: Vector3 = smp[0]
			var tgt := Vector3(CRAWL_SHOULDER.x * side, CRAWL_SHOULDER.y, CRAWL_SHOULDER.z) 					+ (Vector3(key.x * side, key.y, key.z) - Vector3(CRAWL_REF.x * side, CRAWL_REF.y, CRAWL_REF.z)) * CRAWL_SCALE
			tgt.x = maxf(tgt.x * side, 0.12) * side   # hands never cross the midline
			var res := _solve_elbow(S, tgt, side, up_c, fo_c, float(smp[2]))
			E = res[0]
			hinge = res[1]
			H = E + (tgt - E).normalized() * fo_c
			hand_fwd = (H - E).normalized().lerp(Vector3(side * 0.12, -0.05, -1.0).normalized(), 0.45).normalized()
			hand_up = Vector3.UP.rotated(hand_fwd, -float(smp[1]) * side)
			# flat, fingers together on the pull; relaxed on the recovery
			var cp := fposmod(ph, 1.0)
			curl = lerpf(0.42, 0.14, clampf(1.0 - absf(cp - 0.3) / 0.25, 0.0, 1.0))
		if _drown > 0.001 and wt < 0.001:
			# out of air: the hands claw upward toward the surface, out of time
			wt = _drown
			var ph := _time * (5.2 + side * 0.9) + side * 1.7
			var tgt := Vector3((0.2 + 0.07 * sin(ph * 0.7)) * side, -0.04 + 0.18 * sin(ph), -0.34 + 0.08 * cos(ph * 0.8))
			var res := _solve_elbow(S, tgt, side, up_c, fo_c)
			E = res[0]
			hinge = res[1]
			H = E + (tgt - E).normalized() * fo_c
			hand_fwd = ((H - E).normalized() + Vector3(0, 0.8, 0)).normalized()
			hand_up = Vector3(side * 0.3, 0.0, 1.0).normalized().rotated(hand_fwd, 0.6 * sin(ph * 1.3) * side)
			curl = 0.78 + 0.18 * sin(_time * (9.0 + side))
		if wt > 0.001:
			var fdir := (H - E).normalized()
			hand_up = (hand_up - hand_fwd * hand_up.dot(hand_fwd)).normalized()
			if fore_up == Vector3.ZERO:
				# the forearm takes half the wrist's twist (pronation), the hand the rest
				var h_perp := (hinge - fdir * hinge.dot(fdir)).normalized()
				var u_perp := (hand_up - fdir * hand_up.dot(fdir)).normalized()
				fore_up = h_perp.slerp(u_perp, 0.5) if h_perp.dot(u_perp) > -0.95 else h_perp
			var b := T.basis
			var Ss := T * S
			var Es := T * E
			var Hs := T * H
			var ik_u := _frame(Ss, Es, (b * hinge).normalized()) * (arm["rest_upper"] as Transform3D)
			var ik_f := _frame(Es, Hs, (b * fore_up).normalized()) * (arm["rest_fore"] as Transform3D)
			var ik_h := Transform3D(Basis.looking_at((b * hand_fwd).normalized(), (b * hand_up).normalized()), Hs) * (arm["rest_hand"] as Transform3D)
			var an_u := skel.get_bone_global_pose(iu)
			var an_f := skel.get_bone_global_pose(i_f)
			var an_h := skel.get_bone_global_pose(ih)
			skel.set_bone_global_pose(iu, an_u.interpolate_with(ik_u, wt))
			skel.set_bone_global_pose(i_f, an_f.interpolate_with(ik_f, wt))
			skel.set_bone_global_pose(ih, an_h.interpolate_with(ik_h, wt))
		# fingers
		_curl[a] = lerpf(float(_curl[a]), curl, 1.0 - exp(-10.0 * delta))
		if wt > 0.001:
			_pose_fingers(arm, float(_curl[a]), wt, side)
		# the watch rides on the forearm, whatever pose it ended in
		if side < 0.0:
			var fg := skel.get_bone_global_pose(i_f) * (arm["rest_fore"] as Transform3D).affine_inverse()
			(arm["fore"] as Node3D).transform = Ti * fg
	# the hand passing over the mask clears the drops above it
	if _wipe > 0.3 and Game.instance and Game.instance.hud:
		var cam := get_parent() as Camera3D
		var hand := skel.global_transform * skel.get_bone_global_pose(_arms[1]["bone_hand"]).origin
		if cam and not cam.is_position_behind(hand):
			var vs := get_viewport().get_visible_rect().size
			Game.instance.hud.wipe_mask(cam.unproject_position(hand).y / maxf(vs.y, 1.0) + 0.1)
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


func _pose_fingers(arm: Dictionary, curl: float, wt: float, side: float) -> void:
	var c := curl - 0.38   # the model's hands are already relaxed
	var weights := [0.55, 1.0, 0.75]
	var skel := body.character.skeleton
	for j: Array in arm["joints"]:
		var k: int = j[4]
		var fo := 0.0
		if side < 0.0:
			# idle fidgeting while the hand is held up: a ripple across the
			# fingers, the thumb rubbing the index
			fo = 0.12 * sin(_time * 1.6 - int(j[5]) * 0.75) + 0.06 if not j[3] else 0.15 * sin(_time * 2.3)
		var cf := c + fo
		var ang := cf * 0.45 if j[3] else cf * float(weights[k]) * (1.15 if k > 0 else 1.0)
		var q := (j[1] as Quaternion) * Quaternion(j[2], ang)
		skel.set_bone_pose_rotation(j[0], skel.get_bone_pose_rotation(j[0]).slerp(q, wt))


## Elbow position for a shoulder S and wrist target H (camera space), plus the
## elbow's hinge axis (the elbow points down / out, the forearm folds forward).
func _solve_elbow(S: Vector3, H: Vector3, side: float, up: float, fo: float, high := 0.0) -> Array:
	var to := H - S
	var d := clampf(to.length(), 0.05, up + fo - 0.002)
	var dir := to.normalized()
	var x := (up * up - fo * fo + d * d) / (2.0 * d)
	var h := sqrt(maxf(up * up - x * x, 0.0))
	# elbow out and down; out and UP for the crawl's recovery over the water
	var pole := Vector3(side, -0.6, 0.15).lerp(Vector3(side * 0.7, 0.8, 0.25), high)
	pole = (pole - dir * pole.dot(dir)).normalized()
	return [S + dir * x + pole * h, pole.cross(dir).normalized() * side]


## Runs DiverArms._apply after the animation has posed the skeleton.
class _ArmPose extends SkeletonModifier3D:
	var arms: DiverArms

	func _process_modification_with_delta(delta: float) -> void:
		if arms and arms.player:
			arms._apply(delta)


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
