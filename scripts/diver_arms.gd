class_name DiverArms
extends Node3D
## First-person diver arms (child of the camera). Each arm is a two-bone
## chain solved with IK toward a hand target that follows a breaststroke
## cycle driven by Player.swim_phase, so the visible stroke matches the
## thrust pulses of the swim physics. Wet-neoprene suit, gloves with
## articulated fingers, and a dive computer on the left wrist: Tab / I raises
## the wrist to the face and the watch shows the inventory.

const UPPER := 0.36
const FORE := 0.36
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
		# bones are unscaled pivots; only their tube mesh is stretched
		for b in [["upper", 0.054, 0.046], ["fore", 0.047, 0.034]]:
			var piv := Node3D.new()
			add_child(piv)
			var tube := _mesh(piv, _bone_mesh(b[1], b[2]), "suit")
			tube.set_instance_shader_parameter("side", side)
			arm[b[0]] = piv
			arm[b[0] + "_mesh"] = tube
		var elbow := SphereMesh.new()
		elbow.radius = 0.048
		elbow.height = 0.092
		arm["elbow"] = _mesh(self, elbow, "suit")
		(arm["elbow"] as MeshInstance3D).set_instance_shader_parameter("side", side)
		# elbow pad on the outside of the joint
		var pad := SphereMesh.new()
		pad.radius = 0.5
		pad.height = 1.0
		arm["pad"] = _mesh(arm["elbow"], pad, "pad", Vector3(0.012 * side, -0.02, 0.0), Vector3.ZERO, Vector3(0.07, 0.06, 0.08))
		_build_hand(arm)
		if side < 0.0:
			_build_watch(arm["fore"])
		_arms.append(arm)
	# own render layer so the head-mounted flashlight does not blow them out
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = 2
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_hand(arm: Dictionary) -> void:
	var side: float = arm["side"]
	var hand := Node3D.new()
	add_child(hand)
	arm["hand"] = hand
	# glove cuff over the end of the suit sleeve, with an orange seal ring
	_mesh(hand, _bone_mesh(0.041, 0.037, 0.0), "glove", Vector3(0, 0, 0.05), Vector3.ZERO, Vector3(1, 1, 0.055))
	_mesh(hand, _bone_mesh(0.0425, 0.0425, 0.0), "stripe", Vector3(0, 0, 0.052), Vector3.ZERO, Vector3(1, 1, 0.009))
	var parts := Node3D.new()
	parts.scale = Vector3(side, 1, 1)   # mirror the left glove
	hand.add_child(parts)
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	sph.radial_segments = 24
	sph.rings = 12
	# palm and back of the hand
	_mesh(parts, sph, "glove", Vector3(0, 0, -0.045), Vector3.ZERO, Vector3(0.084, 0.032, 0.1))
	_mesh(parts, sph, "glove", Vector3(0.004, 0.007, -0.05), Vector3.ZERO, Vector3(0.072, 0.024, 0.08))
	# fingers: 3 phalanges each, joints rotate to curl
	var fingers := []
	var xs := [-0.026, -0.009, 0.008, 0.024]
	var lens := [[0.036, 0.024, 0.019], [0.04, 0.026, 0.02], [0.037, 0.025, 0.019], [0.029, 0.019, 0.016]]
	var rads := [0.0098, 0.0102, 0.0096, 0.0085]
	for f in 4:
		fingers.append(_finger(parts, Vector3(xs[f], -0.002, -0.088), Vector3(0, (f - 1.5) * 0.07, 0), lens[f], rads[f]))
	arm["fingers"] = fingers
	arm["thumb"] = _finger(parts, Vector3(-0.034, -0.01, -0.03), Vector3(-0.25, 0.8, 0.35), [0.032, 0.027], 0.011)


func _finger(parent: Node3D, pos: Vector3, rot: Vector3, lens: Array, r: float) -> Array:
	var joints := []
	var at := parent
	for i in lens.size():
		var j := Node3D.new()
		j.position = pos if i == 0 else Vector3(0, 0, -float(lens[i - 1]))
		j.rotation = rot if i == 0 else Vector3.ZERO
		j.set_meta("base", j.rotation)
		at.add_child(j)
		var cap := CapsuleMesh.new()
		var rr := r * (1.0 - 0.07 * i)
		cap.radius = rr
		cap.height = float(lens[i]) + rr * 2.0
		cap.radial_segments = 12
		cap.rings = 4
		_mesh(j, cap, "glove", Vector3(0, 0, -float(lens[i]) * 0.5), Vector3(PI * 0.5, 0, 0))
		joints.append(j)
		at = j
	return joints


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
		_place_bone(arm["upper"], arm["upper_mesh"], S, E, Vector3.UP)
		_place_bone(arm["fore"], arm["fore_mesh"], E, H, fore_up)
		(arm["elbow"] as Node3D).transform = Transform3D((arm["fore"] as Node3D).basis, E)
		hand_up = (hand_up - hand_fwd * hand_up.dot(hand_fwd)).normalized()
		(arm["hand"] as Node3D).transform = Transform3D(Basis.looking_at(hand_fwd, hand_up), H)
		# finger curl: flat and together on the power stroke, relaxed otherwise
		var power := clampf(1.0 - absf(fposmod(t, 1.0) - 0.33) / 0.22, 0.0, 1.0)
		var curl := lerpf(0.5, lerpf(0.42, 0.12, power), eff)
		curl = lerpf(curl, 0.55 if side < 0.0 else 0.75, w)
		arm["curl"] = lerpf(float(arm["curl"]), curl, 1.0 - exp(-10.0 * delta))
		_curl(arm)


func _curl(arm: Dictionary) -> void:
	var c: float = arm["curl"]
	var weights := [0.55, 1.0, 0.75]
	for f: Array in arm["fingers"]:
		for i in f.size():
			var j := f[i] as Node3D
			var base: Vector3 = j.get_meta("base")
			j.rotation = Vector3(base.x - c * float(weights[i]) * (1.15 if i > 0 else 1.0), base.y, base.z)
	for i in (arm["thumb"] as Array).size():
		var j := arm["thumb"][i] as Node3D
		var base: Vector3 = j.get_meta("base")
		j.rotation = Vector3(base.x - c * 0.45, base.y, base.z)


func _solve_elbow(S: Vector3, H: Vector3, side: float) -> Vector3:
	var to := H - S
	var d := clampf(to.length(), 0.05, UPPER + FORE - 0.002)
	var dir := to.normalized()
	var x := (UPPER * UPPER - FORE * FORE + d * d) / (2.0 * d)
	var h := sqrt(maxf(UPPER * UPPER - x * x, 0.0))
	var pole := Vector3(side, -0.6, 0.15)
	pole = (pole - dir * pole.dot(dir)).normalized()
	return S + dir * x + pole * h


static func _place_bone(piv: Node3D, mesh: MeshInstance3D, a: Vector3, b: Vector3, up: Vector3) -> void:
	var v := b - a
	var L := v.length()
	if L < 0.001:
		return
	var dir := v / L
	if absf(dir.dot(up.normalized())) > 0.95:
		up = Vector3.BACK
	piv.transform = Transform3D(Basis.looking_at(dir, up), a)
	mesh.scale = Vector3(1, 1, L)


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
