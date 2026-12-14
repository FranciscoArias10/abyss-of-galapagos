class_name DiverArms
extends Node3D
## First-person diver arms (child of the camera). Each arm is a two-bone
## chain solved with IK toward a hand target that follows a breaststroke
## cycle driven by Player.swim_phase, so the visible stroke matches the
## thrust pulses of the swim physics.

const UPPER := 0.36
const FORE := 0.36
const SHOULDER := Vector3(0.22, -0.46, 0.2)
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

var player: Player
var _arms := []   # per side: {upper, fore, hand, side}
static var _mats := {}


static func _m(id: String) -> StandardMaterial3D:
	if _mats.is_empty():
		var suit := StandardMaterial3D.new()
		suit.albedo_color = Color(0.09, 0.11, 0.14)
		suit.roughness = 0.5
		suit.rim_enabled = true
		suit.rim = 0.35
		suit.rim_tint = 0.3
		suit.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["suit"] = suit
		var glove := suit.duplicate() as StandardMaterial3D
		glove.albedo_color = Color(0.13, 0.13, 0.14)
		glove.roughness = 0.75
		_mats["glove"] = glove
		var stripe := suit.duplicate() as StandardMaterial3D
		stripe.albedo_color = Color(0.95, 0.42, 0.05)
		stripe.roughness = 0.45
		_mats["stripe"] = stripe
		var screen := StandardMaterial3D.new()
		screen.albedo_color = Color(0.02, 0.06, 0.06)
		screen.emission_enabled = true
		screen.emission = Color(0.2, 1.0, 0.85)
		screen.emission_energy_multiplier = 1.6
		_mats["screen"] = screen
	return _mats[id]


## Tapered tube from z=0 to z=-1 (scaled along z to the bone length).
static func _bone_mesh(r0: float, r1: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 14
	var rings := 6
	for k in rings:
		var z0 := -float(k) / rings
		var z1 := -float(k + 1) / rings
		# slight muscle bulge
		var ra := lerpf(r0, r1, float(k) / rings) * (1.0 + 0.12 * sin(PI * float(k) / rings))
		var rb := lerpf(r0, r1, float(k + 1) / rings) * (1.0 + 0.12 * sin(PI * float(k + 1) / rings))
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var n0 := Vector3(cos(a0), sin(a0) * 0.85, 0)
			var n1 := Vector3(cos(a1), sin(a1) * 0.85, 0)
			for v in [[n0, ra, z0], [n1, rb, z1], [n1, ra, z0], [n0, ra, z0], [n0, rb, z1], [n1, rb, z1]]:
				st.set_normal((v[0] as Vector3).normalized())
				st.add_vertex(v[0] * float(v[1]) + Vector3(0, 0, v[2]))
	return st.commit()


func setup(p: Player) -> void:
	player = p
	for side in [-1.0, 1.0]:
		var upper := MeshInstance3D.new()
		upper.mesh = _bone_mesh(0.052, 0.044)
		upper.material_override = _m("suit")
		var fore := MeshInstance3D.new()
		fore.mesh = _bone_mesh(0.046, 0.034)
		fore.material_override = _m("suit")
		var hand := _build_hand(side)
		for n in [upper, fore]:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(n)
		add_child(hand)
		# orange stripe on the forearm cuff
		var cuff := MeshInstance3D.new()
		cuff.mesh = _bone_mesh(0.037, 0.036)
		cuff.material_override = _m("stripe")
		cuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fore.add_child(cuff)
		cuff.position = Vector3(0, 0, -0.86)
		cuff.scale = Vector3(1, 1, 0.07)
		if side < 0.0:
			_add_computer(fore)
		# own render layer so the head-mounted flashlight does not blow them out
		for mi in [upper, fore] + hand.find_children("*", "MeshInstance3D", true, false) + fore.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).layers = 2
		_arms.append({"upper": upper, "fore": fore, "hand": hand, "side": side})


func _build_hand(side: float) -> Node3D:
	var hand := Node3D.new()
	var parts := Node3D.new()
	parts.scale = Vector3(side, 1, 1)   # mirror the left glove
	hand.add_child(parts)
	var palm := MeshInstance3D.new()
	var pm := CapsuleMesh.new()
	pm.radius = 0.04
	pm.height = 0.11
	palm.mesh = pm
	palm.material_override = _m("glove")
	palm.rotation = Vector3(PI * 0.5, 0, 0)
	palm.scale = Vector3(1.05, 1.0, 0.42)
	palm.position = Vector3(0, 0, -0.05)
	parts.add_child(palm)
	for f in 4:
		var x := -0.027 + f * 0.018
		var L: float = [0.07, 0.08, 0.076, 0.062][f]
		var seg := Node3D.new()
		seg.position = Vector3(x, -0.002, -0.095)
		seg.rotation = Vector3(-0.25 - f * 0.03, (f - 1.5) * 0.06, 0)
		parts.add_child(seg)
		var fm := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.0105
		cm.height = L
		fm.mesh = cm
		fm.material_override = _m("glove")
		fm.rotation = Vector3(PI * 0.5, 0, 0)
		fm.position = Vector3(0, 0, -L * 0.45)
		seg.add_child(fm)
	var thumb := Node3D.new()
	thumb.position = Vector3(-0.036, -0.012, -0.05)
	thumb.rotation = Vector3(-0.45, 0.38, 0.2)
	parts.add_child(thumb)
	var tm := MeshInstance3D.new()
	var tc := CapsuleMesh.new()
	tc.radius = 0.012
	tc.height = 0.055
	tm.mesh = tc
	tm.material_override = _m("glove")
	tm.rotation = Vector3(PI * 0.5, 0, 0)
	tm.position = Vector3(0, 0, -0.03)
	thumb.add_child(tm)
	for n in hand.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return hand


func _add_computer(fore: Node3D) -> void:
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.055, 0.022, 0.06)
	body.mesh = bm
	body.material_override = _m("glove")
	body.position = Vector3(0, 0.045, -0.78)
	body.scale = Vector3(1, 1, 1.0 / 1.0)
	fore.add_child(body)
	var scr := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.042, 0.004, 0.045)
	scr.mesh = sm
	scr.material_override = _m("screen")
	scr.position = Vector3(0, 0.012, 0)
	body.add_child(scr)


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


func _process(_delta: float) -> void:
	if player == null:
		return
	visible = not player.in_base and not player.dead
	if not visible:
		return
	var eff := clampf(player.swim_effort * 1.2, 0.0, 1.0)
	var t := player.swim_phase / TAU
	for arm in _arms:
		var side: float = arm["side"]
		var smp := _sample(t)
		var stroke: Vector3 = smp[0]
		var idle := IDLE + Vector3(0.03 * sin(player.swim_phase * 0.9), 0.02 * sin(player.swim_phase * 1.3 + side), 0)
		var target := idle.lerp(stroke, eff)
		# hands never cross the midline: keep a gap between the gloves
		target.x = maxf(target.x, 0.14) * side
		var roll: float = lerpf(0.3, float(smp[1]), eff) * side
		var S := Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		var E := _solve_elbow(S, target, side)
		var H := E + (target - E).normalized() * FORE
		_place_bone(arm["upper"], S, E)
		_place_bone(arm["fore"], E, H)
		# point the hand mostly forward so the fingertips don't converge
		var fwd := (H - E).normalized().lerp(Vector3(side * 0.12, -0.05, -1.0).normalized(), 0.45).normalized()
		var up := Vector3.UP.rotated(fwd, -roll)
		up = (up - fwd * up.dot(fwd)).normalized()
		(arm["hand"] as Node3D).transform = Transform3D(Basis.looking_at(fwd, up), H)


func _solve_elbow(S: Vector3, H: Vector3, side: float) -> Vector3:
	var to := H - S
	var d := clampf(to.length(), 0.05, UPPER + FORE - 0.002)
	var dir := to.normalized()
	var x := (UPPER * UPPER - FORE * FORE + d * d) / (2.0 * d)
	var h := sqrt(maxf(UPPER * UPPER - x * x, 0.0))
	var pole := Vector3(side, -0.6, 0.15)
	pole = (pole - dir * pole.dot(dir)).normalized()
	return S + dir * x + pole * h


static func _place_bone(n: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var v := b - a
	var L := v.length()
	if L < 0.001:
		return
	var up := Vector3.UP if absf(v.normalized().y) < 0.95 else Vector3.BACK
	n.transform = Transform3D(Basis.looking_at(v / L, up) * Basis.from_scale(Vector3(1, 1, L)), a)
