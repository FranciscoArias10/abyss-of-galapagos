class_name DiverArms
extends Node3D
## First-person diver arms (child of the camera). Each arm is a two-bone
## chain solved with IK toward a hand target that follows a breaststroke
## cycle driven by Player.swim_phase, so the visible stroke matches the
## thrust pulses of the swim physics. The arm is a skinned model built in
## Blender (tools/blender/make_arms.py: one continuous suit + glove mesh with
## an armature down to every finger joint); the IK frames drive its bones and
## the left arm is the same model mirrored. Fingers curl through the bones, and a dive computer on the left wrist: Tab / I raises
## the wrist to the face and the watch shows the inventory.

const UPPER := 0.36
const FORE := 0.345
const ARM_SCENE := preload("res://assets/models/diver_arms.glb")
const FINGER_NAMES := ["index", "middle", "ring", "pinky"]
const SHOULDER := Vector3(0.22, -0.46, 0.2)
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
# where the watch face sits (camera space) when you look at it
const LOOK_WATCH := Vector3(-0.05, -0.085, -0.31)
const LOOK_DIR := Vector3(1.0, 0.28, -0.45)

var player: Player
var watch_open := false
var watch := 0.0               # 0 = arm in the stroke, 1 = watch raised to the face
var _land := 0.0               # 0 swimming, 1 walking
var _arms := []                # per side: dictionary of nodes
var _face: Control
var _vp: SubViewport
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
	for side in [-1.0, 1.0]:
		var arm := {"side": side, "curl": 0.5}
		# IK frames (unscaled pivots, also carry the watch) ...
		for b in ["upper", "fore", "hand"]:
			var piv := Node3D.new()
			add_child(piv)
			arm[b] = piv
		# ... drive the bones of the skinned arm (mirrored for the left side)
		var mount := Node3D.new()
		mount.scale = Vector3(side, 1, 1)
		add_child(mount)
		var model := ARM_SCENE.instantiate() as Node3D
		mount.add_child(model)
		_rig_arm(arm, model)
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = _arm_material()
		if side < 0.0:
			_build_watch(arm["fore"])
		_arms.append(arm)
	# own render layer so the head-mounted flashlight does not blow them out
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = 2
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _arm_material() -> Material:
	_m("suit")   # fills the shared material table first
	if not _mats.has("arm"):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/diver_arm.gdshader")
		m.set_shader_parameter("albedo_tex", load("res://assets/models/arm_albedo.png"))
		m.set_shader_parameter("normal_tex", load("res://assets/models/arm_normal.png"))
		m.set_shader_parameter("rough_tex", load("res://assets/models/arm_rough.png"))
		_mats["arm"] = m
	return _mats["arm"]


## Bone indices and rest frames of the skinned arm, and the curl axis of
## every finger joint expressed in that bone's own frame.
func _rig_arm(arm: Dictionary, model: Node3D) -> void:
	var skel := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	arm["skel"] = skel
	# mount space -> skeleton space (identity unless the importer adds a root)
	var rel := Transform3D.IDENTITY
	var n: Node = skel
	while n != model.get_parent():
		rel = (n as Node3D).transform * rel
		n = n.get_parent()
	arm["to_skel"] = rel.affine_inverse()
	var rest := func(name: String) -> Transform3D: return skel.get_bone_global_rest(skel.find_bone(name))
	var segs := {"upper": "fore", "fore": "hand", "hand": "middle_1"}
	for b in segs:
		var i := skel.find_bone(b)
		var o: Vector3 = rest.call(b).origin
		arm["bone_" + b] = i
		arm["rest_" + b] = _frame(o, (rest.call(segs[b]) as Transform3D).origin, Vector3.UP).affine_inverse() * skel.get_bone_global_rest(i)
	var joints := []
	for f in FINGER_NAMES + ["thumb"]:
		var toward := Vector3.DOWN if f != "thumb" else Vector3(0.7, -1.0, 0.0).normalized()
		for k in 3:
			var i := skel.find_bone("%s_%d" % [f, k + 1])
			var g := skel.get_bone_global_rest(i)
			var nxt := skel.find_bone("%s_%d" % [f, k + 2])
			var d := (skel.get_bone_global_rest(nxt).origin - g.origin) if nxt >= 0 else g.basis.y
			var axis := g.basis.inverse() * d.normalized().cross(toward).normalized()
			joints.append([i, skel.get_bone_rest(i).basis.get_rotation_quaternion(), axis.normalized(), f == "thumb", k])
	arm["joints"] = joints


static func _frame(a: Vector3, b: Vector3, up: Vector3) -> Transform3D:
	var dir := (b - a).normalized()
	if absf(dir.dot(up.normalized())) > 0.95:
		up = Vector3.BACK
	return Transform3D(Basis.looking_at(dir, up), a)


## Moves bone `b` so its segment follows the camera-space frame `f`.
func _pose(arm: Dictionary, b: String, f: Transform3D) -> void:
	var m := Transform3D(Basis.from_scale(Vector3(arm["side"], 1, 1)), Vector3.ZERO)
	var fm: Transform3D = arm["to_skel"] * (m * f * m)
	(arm["skel"] as Skeleton3D).set_bone_global_pose(arm["bone_" + b], fm * (arm["rest_" + b] as Transform3D))


## Dive computer on the left forearm. Its screen is a SubViewport drawn by
## _WatchFace: depth / oxygen while swimming, the inventory when raised.
func _build_watch(fore: Node3D) -> void:
	var w := Node3D.new()
	w.position = Vector3(0, 0, -FORE * WATCH_AT)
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


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode != KEY_TAB and event.physical_keycode != KEY_I:
		return
	if player == null or player.dead or (MapView.instance and MapView.instance.is_open):
		return
	set_watch(not watch_open)
	get_viewport().set_input_as_handled()


func set_watch(on: bool) -> void:
	if on == watch_open:
		return
	watch_open = on
	Audio.play("ui_hover" if on else "ui_click", -12.0, 0.05)


static func _sample(t: float) -> Array:
	t = fposmod(t, 1.0)
	for i in KEYS.size() - 1:
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if t <= float(b[0]):
			var u := (t - float(a[0])) / (float(b[0]) - float(a[0]))
			u = u * u * (3.0 - 2.0 * u)
			return [(a[1] as Vector3).lerp(b[1], u), lerpf(a[2], b[2], u)]
	return [KEYS[0][1], KEYS[0][2]]


func _process(delta: float) -> void:
	if player == null:
		return
	if player.dead:
		watch_open = false
	watch = move_toward(watch, 1.0 if watch_open else 0.0, delta * 3.2)
	var w := watch * watch * (3.0 - 2.0 * watch)
	var cam := get_parent() as Camera3D
	if cam:
		cam.fov = Settings.fov - 12.0 * w   # focus on the wrist
	visible = (not player.in_base or w > 0.01) and not player.dead
	if not visible:
		return
	if _face:
		_face.queue_redraw()
	_land = move_toward(_land, 1.0 if player.on_land else 0.0, delta * 3.0)
	var eff := clampf(player.swim_effort * 1.2, 0.0, 1.0) * (1.0 - w * 0.7) * (1.0 - _land)
	var t := player.swim_phase / TAU
	for arm in _arms:
		var side: float = arm["side"]
		var smp := _sample(t)
		var stroke: Vector3 = smp[0]
		var idle := IDLE + Vector3(0.03 * sin(player.swim_phase * 0.9), 0.02 * sin(player.swim_phase * 1.3 + side), 0)
		var target := idle.lerp(stroke, eff)
		if _land > 0.001:
			# walking: arms hang low and swing opposite to the legs
			var sw := sin(player.walk_phase + (0.0 if side > 0.0 else PI)) * player.walk_amt
			target = target.lerp(Vector3(0.27, -0.6 + 0.03 * absf(sw), -0.3 - 0.1 * sw), _land)
		# hands never cross the midline: keep a gap between the gloves
		target.x = maxf(target.x, 0.14) * side
		var roll: float = lerpf(0.3, float(smp[1]), eff) * side
		var S := Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		if side > 0.0:
			# right arm drops out of the way while reading the watch
			target = target.lerp(Vector3(0.3, -0.6, -0.28), w)
		var E := _solve_elbow(S, target, side)
		var H := E + (target - E).normalized() * FORE
		var fore_up := Vector3.UP
		var hand_fwd := (H - E).normalized().lerp(Vector3(side * 0.12, -0.05, -1.0).normalized(), 0.45).normalized()
		var hand_up := Vector3.UP.rotated(hand_fwd, -roll)
		if side < 0.0 and w > 0.0:
			var d := LOOK_DIR.normalized()
			var lE := LOOK_WATCH - d * FORE * WATCH_AT
			var lH := LOOK_WATCH + d * FORE * (1.0 - WATCH_AT)
			E = E.lerp(lE, w)
			H = H.lerp(lH, w)
			var face := (-LOOK_WATCH).normalized()
			fore_up = Vector3.UP.lerp(face, w).normalized()
			hand_fwd = hand_fwd.lerp(d, w).normalized()
			hand_up = hand_up.lerp(face, w).normalized()
		(arm["upper"] as Node3D).transform = _frame(S, E, Vector3.UP)
		(arm["fore"] as Node3D).transform = _frame(E, H, fore_up)
		hand_up = (hand_up - hand_fwd * hand_up.dot(hand_fwd)).normalized()
		(arm["hand"] as Node3D).transform = Transform3D(Basis.looking_at(hand_fwd, hand_up), H)
		_pose(arm, "upper", (arm["upper"] as Node3D).transform)
		_pose(arm, "fore", (arm["fore"] as Node3D).transform)
		_pose(arm, "hand", (arm["hand"] as Node3D).transform)
		# finger curl: flat and together on the power stroke, relaxed otherwise
		var power := clampf(1.0 - absf(fposmod(t, 1.0) - 0.33) / 0.22, 0.0, 1.0)
		var curl := lerpf(0.5, lerpf(0.42, 0.12, power), eff)
		curl = lerpf(curl, 0.55 if side < 0.0 else 0.75, w)
		arm["curl"] = lerpf(float(arm["curl"]), curl, 1.0 - exp(-10.0 * delta))
		_curl(arm)


func _curl(arm: Dictionary) -> void:
	# the model's rest pose is already relaxed (~0.15 rad per joint)
	var c: float = arm["curl"] - 0.15
	var weights := [0.55, 1.0, 0.75]
	var skel := arm["skel"] as Skeleton3D
	for j: Array in arm["joints"]:
		var k: int = j[4]
		var ang := c * 0.45 if j[3] else c * float(weights[k]) * (1.15 if k > 0 else 1.0)
		skel.set_bone_pose_rotation(j[0], (j[1] as Quaternion) * Quaternion(j[2], ang))


func _solve_elbow(S: Vector3, H: Vector3, side: float) -> Vector3:
	var to := H - S
	var d := clampf(to.length(), 0.05, UPPER + FORE - 0.002)
	var dir := to.normalized()
	var x := (UPPER * UPPER - FORE * FORE + d * d) / (2.0 * d)
	var h := sqrt(maxf(UPPER * UPPER - x * x, 0.0))
	var pole := Vector3(side, -0.6, 0.15)
	pole = (pole - dir * pole.dot(dir)).normalized()
	return S + dir * x + pole * h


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
