class_name CreatureMeshes
extends RefCounted
## Procedural Galapagos sea life: lofted bodies (elliptical cross-sections
## along -Z = forward), thick plates for fins / cephalofoil / flippers and
## small spheres for eyes. Colours come from the creature shader patterns;
## vertex colour only darkens fins and eyes.

const EYE := Color(0.03, 0.03, 0.035)


## Small mesh builder with indexed vertices so the loft gets smooth normals.
class MB:
	var st := SurfaceTool.new()
	var n := 0
	var verts: Array[Vector3] = []

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func v(p: Vector3, c: Color) -> int:
		st.set_color(c)
		st.add_vertex(p)
		verts.append(p)
		n += 1
		return n - 1

	## Triangle whose front face points along `outward` (Godot: clockwise).
	func tri(a: int, b: int, c: int, outward: Vector3) -> void:
		var nrm := (verts[b] - verts[a]).cross(verts[c] - verts[a])
		if nrm.dot(outward) > 0.0:
			var t := b
			b = c
			c = t
		st.add_index(a)
		st.add_index(b)
		st.add_index(c)

	func commit(mat: Material) -> ArrayMesh:
		st.generate_normals()
		st.set_material(mat)
		return st.commit()


## stations: [[z, half_width, half_height, y_offset], ...] head (−z) to tail.
## flat: 0 = ellipse, 1 = flat belly.
static func loft(mb: MB, stations: Array, sides: int, col: Color, flat := 0.0) -> void:
	var rings: Array = []
	for s in stations:
		var z: float = s[0]
		var hw: float = s[1]
		var hh: float = s[2]
		var yo: float = s[3] if s.size() > 3 else 0.0
		var ring: Array[int] = []
		for j in sides:
			var a := TAU * j / sides
			var sn := sin(a)
			var y := yo + hh * (sn if sn >= 0.0 else sn * (1.0 - flat))
			ring.append(mb.v(Vector3(hw * cos(a), y, z), col))
		rings.append(ring)
	for i in rings.size() - 1:
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		var s0: Array = stations[i]
		var cy: float = s0[3] if s0.size() > 3 else 0.0
		for j in sides:
			var j1 := (j + 1) % sides
			var mid := (mb.verts[r0[j]] + mb.verts[r1[j1]]) * 0.5
			var out := Vector3(mid.x, mid.y - cy, 0.0)
			mb.tri(r0[j], r1[j], r1[j1], out)
			mb.tri(r0[j], r1[j1], r0[j1], out)
	# end caps (fans to a centre point)
	for e in [0, rings.size() - 1]:
		var s: Array = stations[e]
		var c := mb.v(Vector3(0, s[3] if s.size() > 3 else 0.0, s[0]), col)
		var r: Array = rings[e]
		var dir := Vector3(0, 0, -1 if e == 0 else 1)
		for j in sides:
			mb.tri(c, r[j], r[(j + 1) % sides], dir)


## Flat plate with thickness: outline in (u, v) mapped to origin + u*U + v*V,
## thick along U x V. Fan-triangulated from the centroid (star-shaped outlines).
static func plate(mb: MB, pts: Array, origin: Vector3, U: Vector3, V: Vector3, thick: float, col: Color, taper := true) -> void:
	var W := U.cross(V).normalized()
	var c2 := Vector2.ZERO
	for p: Vector2 in pts:
		c2 += p
	c2 /= pts.size()
	var cpos := origin + U * c2.x + V * c2.y
	var tops: Array[int] = []
	var bots: Array[int] = []
	var edge := 0.35 if taper else 1.0
	for p: Vector2 in pts:
		var q := origin + U * p.x + V * p.y
		tops.append(mb.v(q + W * thick * 0.5 * edge, col))
		bots.append(mb.v(q - W * thick * 0.5 * edge, col))
	var ct := mb.v(cpos + W * thick * 0.5, col)
	var cb := mb.v(cpos - W * thick * 0.5, col)
	var m := pts.size()
	for i in m:
		var i1 := (i + 1) % m
		mb.tri(ct, tops[i], tops[i1], W)
		mb.tri(cb, bots[i1], bots[i], -W)
		var q0 := origin + U * (pts[i] as Vector2).x + V * (pts[i] as Vector2).y
		var out := (q0 - cpos).normalized()
		mb.tri(tops[i], bots[i], bots[i1], out)
		mb.tri(tops[i], bots[i1], tops[i1], out)


static func sphere(mb: MB, c: Vector3, r: float, col: Color, seg := 8, rings := 6, scale := Vector3.ONE) -> void:
	var idx: Array = []
	for i in rings + 1:
		var th := PI * i / rings
		var row: Array[int] = []
		for j in seg:
			var ph := TAU * j / seg
			var d := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			row.append(mb.v(c + d * r * scale, col))
		idx.append(row)
	for i in rings:
		for j in seg:
			var j1 := (j + 1) % seg
			var a: int = idx[i][j]
			var b: int = idx[i + 1][j]
			var cc: int = idx[i + 1][j1]
			var d: int = idx[i][j1]
			var out := (mb.verts[a] + mb.verts[cc]) * 0.5 - c
			mb.tri(a, b, cc, out)
			mb.tri(a, cc, d, out)


## A thin fin: rays from its root to its edge and a soft skin between them. root and edge
## (as many points each) are outlines in (u, v), mapped to origin + u*U + v*V. `front` and
## `back` are the colours of its first and its last ray. Alpha 0 tells the shader: no scales.
static func fin(mb: MB, root: Array, edge: Array, origin: Vector3, U: Vector3, V: Vector3, col: Color, front: Color, back: Color, rays := 3) -> void:
	var W := U.cross(V).normalized()
	var n := (root.size() - 1) * rays * 2
	for side: float in [1.0, -1.0]:
		var was: Array[int] = []
		for k in n + 1:
			var f := float(k) / (rays * 2)
			var i := mini(int(f), root.size() - 2)
			var a := (root[i] as Vector2).lerp(root[i + 1], f - i)
			var b := (edge[i] as Vector2).lerp(edge[i + 1], f - i)
			var c := col.darkened(0.30) if k % 2 == 0 else col
			if k % 2 == 1 and k > 1 and k < n - 1:
				b = a.lerp(b, 0.95)          # the skin gives way between the rays
			if k <= 1:
				c = front
			elif k >= n - 1:
				c = back
			c.a = 0.0
			var now: Array[int] = []
			for w: float in [0.0, 0.5, 1.0]:
				var q := a.lerp(b, w)
				now.append(mb.v(origin + U * q.x + V * q.y + W * side * 0.0005 * (1.0 - w), c.darkened(0.25 * (1.0 - w))))
			if k > 0:
				for w in 2:
					mb.tri(was[w], now[w], now[w + 1], W * side)
					mb.tri(was[w], now[w + 1], was[w + 1], W * side)
			was = now


## A smooth curve through a table of [u, a, b, ...] at u.
static func _along(table: Array, u: float) -> PackedFloat32Array:
	var i := 0
	while i < table.size() - 2 and u > float(table[i + 1][0]):
		i += 1
	var p0: Array = table[maxi(i - 1, 0)]
	var p1: Array = table[i]
	var p2: Array = table[i + 1]
	var p3: Array = table[mini(i + 2, table.size() - 1)]
	var out := PackedFloat32Array()
	for k in range(1, p1.size()):
		out.append(cubic_interpolate_in_time(p1[k], p2[k], p0[k], p3[k], clampf((u - p1[0]) / (float(p2[0]) - p1[0]), 0.0, 1.0),
				float(p2[0]) - p1[0], minf(float(p0[0]) - p1[0], -0.01), maxf(float(p3[0]) - p1[0], float(p2[0]) - p1[0] + 0.01)))
	return out


## A line drawn on the skin on both sides of the body, thinner towards its ends (gill
## slits, the mouth, bars). pts: [[along the body, height], ...]; skin(along, height, side,
## how proud of it) gives the points of the skin. blunt under 1 makes its ends round.
static func _ink(mb: MB, pts: Array, wide: float, ink: Color, skin: Callable, proud: float, blunt := 1.0) -> void:
	ink.a = 0.0
	var steps := (pts.size() - 1) * 3
	for sx: float in [-1.0, 1.0]:
		var was: Array[int] = []
		for k in steps + 1:
			var f := k / 3.0
			var i := mini(int(f), pts.size() - 2)
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var p := a.lerp(b, f - i)
			var go := (b - a).normalized().orthogonal() * wide * 0.5 * pow(sin(PI * lerpf(0.03, 0.97, float(k) / steps)), blunt)
			var now: Array[int] = [mb.v(skin.call(p.x - go.x, p.y - go.y, sx, proud), ink), mb.v(skin.call(p.x + go.x, p.y + go.y, sx, proud), ink)]
			if k > 0:
				mb.tri(was[0], now[0], now[1], Vector3(sx, 0, 0))
				mb.tri(was[0], now[1], was[1], Vector3(sx, 0, 0))
			was = now


## A shark's fin: a solid blade between its root and its free edge (outlines in (u, v),
## front to back, as many points each), thickest at the root and rounded in front. bow: how
## far its front edge curves forward. Within `tip` metres of the first point of the edge it
## has the colour `white`.
static func blade(mb: MB, root: Array, edge: Array, origin: Vector3, U: Vector3, V: Vector3, thick: float, bow: float, col: Color, white: Color, tip: float) -> void:
	var W := U.cross(V).normalized()
	var cols := (root.size() - 1) * 4
	var rows := 7
	for side: float in [1.0, -1.0]:
		var was: Array[int] = []
		for k in cols + 1:
			var f := k / 4.0
			var i := mini(int(f), root.size() - 2)
			var n := root.size() - 1
			var a := (root[i] as Vector2).cubic_interpolate(root[i + 1], root[maxi(i - 1, 0)], root[mini(i + 2, n)], f - i)
			var b := (edge[i] as Vector2).cubic_interpolate(edge[i + 1], edge[maxi(i - 1, 0)], edge[mini(i + 2, n)], f - i)
			var s := float(k) / cols
			var lead := (edge[0] as Vector2) - (root[0] as Vector2)
			var now: Array[int] = []
			for r in rows + 1:
				var w := float(r) / rows
				var q := a.lerp(b, w) + lead.normalized().orthogonal() * bow * sin(PI * w) * pow(1.0 - s, 2.0)
				var t := thick * 0.5 * pow(1.0 - w, 0.7) * pow(sin(PI * lerpf(0.0, 1.0, pow(s, 0.6))), 0.5)
				var c := col.lerp(white, 1.0 - smoothstep(tip * 0.82, tip, q.distance_to(edge[0]))) if tip > 0.0 else col
				now.append(mb.v(origin + U * q.x + V * q.y + W * side * t, c))
			if k > 0:
				for r in rows:
					mb.tri(was[r], now[r], now[r + 1], W * side)
					mb.tri(was[r], now[r + 1], was[r + 1], W * side)
			was = now


# ------------------------------------------------------------------ materials

static func material(p: Dictionary) -> ShaderMaterial:
	# make sure the shared scale normal texture exists
	AssetFactory.creature_material(null, false)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/creature.gdshader")
	m.set_shader_parameter("scale_tex", AssetFactory._scale_tex)
	m.set_shader_parameter("use_vcolor", 1.0)
	m.set_shader_parameter("countershade", 1.0)
	m.set_shader_parameter("rim", 0.3)
	for k in p:
		m.set_shader_parameter(k, p[k])
	return m


# ------------------------------------------------------------------ species

## Scalloped hammerhead (Sphyrna lewini), ~3 m. Bronze-grey back, white belly.
static func hammerhead() -> ArrayMesh:
	var mb := MB.new()
	var body := Color(1, 1, 1)
	var fin := Color(0.82, 0.84, 0.86)
	loft(mb, [
		[-1.42, 0.05, 0.035, 0.0], [-1.32, 0.1, 0.07, 0.0], [-1.15, 0.16, 0.14, 0.0],
		[-0.9, 0.21, 0.2, 0.0], [-0.55, 0.235, 0.245, 0.0], [-0.15, 0.22, 0.235, 0.0],
		[0.25, 0.17, 0.18, 0.0], [0.6, 0.11, 0.12, 0.01], [0.9, 0.065, 0.08, 0.02],
		[1.1, 0.04, 0.055, 0.03], [1.2, 0.03, 0.045, 0.035]], 18, body, 0.25)
	# cephalofoil (the "hammer"): wide, thin, swept-back lobes
	var hammer := []
	for i in 21:
		var u := -1.0 + 2.0 * i / 20.0
		var x := u * 0.48
		var front := -1.5 + 0.05 * u * u + 0.02 * absf(sin(u * 9.0)) * (1.0 - absf(u))
		hammer.append(Vector2(x, front))
	for i in 21:
		var u := 1.0 - 2.0 * i / 20.0
		var x := u * 0.48
		var back := -1.32 + 0.06 * u * u - 0.06 * (1.0 - absf(u))
		hammer.append(Vector2(x, back))
	plate(mb, hammer, Vector3(0, 0.01, 0), Vector3.RIGHT, Vector3.BACK, 0.075, body, false)
	for sx in [-1.0, 1.0]:
		sphere(mb, Vector3(sx * 0.475, 0.01, -1.43), 0.028, EYE)
	# first dorsal (tall, falcate) and second dorsal
	plate(mb, [Vector2(-0.48, 0.17), Vector2(-0.32, 0.5), Vector2(-0.16, 0.74), Vector2(-0.1, 0.72),
		Vector2(-0.09, 0.5), Vector2(-0.02, 0.2)], Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.03, fin)
	plate(mb, [Vector2(0.62, 0.1), Vector2(0.72, 0.22), Vector2(0.78, 0.2), Vector2(0.8, 0.08)], Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.015, fin)
	# anal fin
	plate(mb, [Vector2(0.6, -0.09), Vector2(0.7, -0.2), Vector2(0.76, -0.19), Vector2(0.78, -0.06)], Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.015, fin)
	# heterocercal caudal (long upper lobe)
	plate(mb, [Vector2(1.08, 0.06), Vector2(1.35, 0.36), Vector2(1.62, 0.66), Vector2(1.6, 0.56), Vector2(1.42, 0.2),
		Vector2(1.38, 0.08), Vector2(1.42, -0.12), Vector2(1.38, -0.26), Vector2(1.18, -0.04)], Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.03, fin)
	# pectorals (swept, angled down) and pelvics
	for sx in [-1.0, 1.0]:
		var U := Vector3(sx, -0.32, 0).normalized()
		plate(mb, [Vector2(0.12, -0.72), Vector2(0.4, -0.48), Vector2(0.62, -0.2), Vector2(0.55, -0.14), Vector2(0.14, -0.4)],
			Vector3(0, -0.12, 0), U, Vector3.BACK, 0.03, fin)
		plate(mb, [Vector2(0.08, 0.3), Vector2(0.2, 0.42), Vector2(0.17, 0.46), Vector2(0.06, 0.44)],
			Vector3(0, -0.13, 0), Vector3(sx, -0.5, 0).normalized(), Vector3.BACK, 0.015, fin)
	# gill slits: thin dark bands on the flank
	for sx in [-1.0, 1.0]:
		for g in 5:
			var z := -0.98 + g * 0.06
			plate(mb, [Vector2(-0.07, -0.004), Vector2(0.07, -0.004), Vector2(0.07, 0.004), Vector2(-0.07, 0.004)],
				Vector3(sx * 0.2, -0.02, z), Vector3.UP, Vector3.BACK, 0.01, Color(0.35, 0.35, 0.36))
	return mb.commit(material({
		"albedo": Color(0.36, 0.38, 0.36), "belly_color": Color(0.88, 0.88, 0.86),
		"belly_line": -0.04, "belly_soft": 0.1, "metallic": 0.05, "roughness": 0.42,
		"mottle_color": Color(0.28, 0.27, 0.22, 0.35), "mottle_scale": 1.3,
		"scale_strength": 0.04, "scale_density": 18.0,
		"z_head": -1.5, "body_length": 3.1, "wave_len": 2.6, "amp": 0.16,
	}))


## Spotted eagle ray (Aetobatus laticeps): dark back with white spots, white
## belly, pointed wings, domed head, long whip tail. ~2 m span.
static func eagle_ray() -> ArrayMesh:
	var mb := MB.new()
	var w := Color(1, 1, 1)
	loft(mb, [
		[-0.78, 0.03, 0.03, 0.0], [-0.72, 0.08, 0.06, 0.0], [-0.62, 0.12, 0.085, 0.01],
		[-0.5, 0.2, 0.1, 0.01], [-0.4, 0.42, 0.1, 0.0], [-0.3, 0.68, 0.095, 0.0],
		[-0.2, 0.9, 0.085, 0.0], [-0.12, 1.02, 0.075, 0.0], [-0.04, 0.96, 0.07, 0.0],
		[0.06, 0.72, 0.065, 0.0], [0.16, 0.45, 0.06, 0.0], [0.26, 0.24, 0.055, 0.0],
		[0.34, 0.1, 0.045, 0.0], [0.42, 0.04, 0.03, 0.0], [0.9, 0.022, 0.02, 0.0],
		[1.6, 0.012, 0.012, 0.0], [2.4, 0.004, 0.004, 0.0]], 28, w, 0.35)
	for sx in [-1.0, 1.0]:
		sphere(mb, Vector3(sx * 0.12, 0.06, -0.56), 0.022, EYE)
		# cephalic lobes under the snout
		sphere(mb, Vector3(sx * 0.05, -0.04, -0.76), 0.035, w, 8, 6, Vector3(0.8, 0.5, 1.6))
	return mb.commit(material({
		"albedo": Color(0.05, 0.07, 0.1), "belly_color": Color(0.92, 0.92, 0.9),
		"belly_line": -0.004, "belly_soft": 0.02, "metallic": 0.0, "roughness": 0.5,
		"spot_color": Color(0.92, 0.94, 0.95, 0.95), "spot_scale": 9.0, "spot_size": 0.2,
		"mottle_color": Color(0.1, 0.12, 0.16, 0.3), "mottle_scale": 2.0,
		"scale_strength": 0.0, "z_head": -0.78, "body_length": 3.2,
		"flap": 0.42, "wing_span": 1.05, "amp": 0.0,
	}))


## Green sea turtle (Chelonia mydas) shell + head; flippers are separate.
static func turtle_body() -> ArrayMesh:
	var mb := MB.new()
	var shell := Color(0.73, 0.6, 0.43)
	loft(mb, [
		[-0.46, 0.06, 0.03, 0.0], [-0.42, 0.22, 0.09, 0.0], [-0.34, 0.32, 0.14, 0.0],
		[-0.2, 0.38, 0.17, 0.0], [0.0, 0.4, 0.18, 0.0], [0.2, 0.37, 0.16, 0.0],
		[0.36, 0.28, 0.12, 0.0], [0.46, 0.15, 0.07, 0.0], [0.52, 0.03, 0.02, 0.0]], 20, shell, 0.82)
	# head and neck (skin tone via vertex colour)
	var skin := Color(0.8, 0.9, 0.95)
	loft(mb, [
		[-0.74, 0.02, 0.02, 0.02], [-0.7, 0.06, 0.05, 0.02], [-0.62, 0.085, 0.07, 0.02],
		[-0.52, 0.08, 0.065, 0.0], [-0.42, 0.075, 0.06, -0.01]], 12, skin, 0.3)
	for sx in [-1.0, 1.0]:
		sphere(mb, Vector3(sx * 0.07, 0.04, -0.64), 0.018, EYE)
	return mb.commit(material({
		"albedo": Color(0.45, 0.42, 0.3), "belly_color": Color(0.95, 0.9, 0.7),
		"belly_line": -0.01, "belly_soft": 0.04, "metallic": 0.0, "roughness": 0.4,
		"scute": 1.0, "scute_scale": 4.2, "scute_color": Color(0.95, 0.72, 0.35),
		"mottle_color": Color(0.12, 0.1, 0.05, 0.5), "mottle_scale": 5.0,
		"scale_strength": 0.15, "scale_density": 6.0, "amp": 0.0,
	}))


## One flipper paddle extending along +X from the shoulder (origin).
static func turtle_flipper(length: float) -> ArrayMesh:
	var mb := MB.new()
	var c := Color(1, 1, 1)
	var L := length
	plate(mb, [Vector2(0.0, -0.05), Vector2(L * 0.35, -0.07 * L / 0.5), Vector2(L * 0.75, -0.04),
		Vector2(L, 0.05), Vector2(L * 0.8, 0.09), Vector2(L * 0.4, 0.1), Vector2(0.0, 0.06)],
		Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, 0.035, c)
	return mb.commit(material({
		"albedo": Color(0.32, 0.33, 0.26), "belly_color": Color(0.7, 0.68, 0.55),
		"belly_line": 0.0, "belly_soft": 0.01, "roughness": 0.55,
		"spot_color": Color(0.75, 0.72, 0.6, 0.5), "spot_scale": 22.0, "spot_size": 0.35,
		"scale_strength": 0.0, "amp": 0.0,
	}))


## Generic fusiform reef fish (length L, head at -L/2).
static func _fish_body(mb: MB, L: float, depth: float, width: float, fork: float, col: Color,
		fin := Color(0.85, 0.85, 0.85), dorsal := 1.0, tail_col := Color(0, 0, 0, 0)) -> void:
	var st := []
	for u in [0.0, 0.03, 0.08, 0.15, 0.25, 0.37, 0.5, 0.62, 0.74, 0.84, 0.92, 1.0]:
		var hh := depth * 0.5 * sin(PI * pow(u, 0.85)) * (1.0 - 0.55 * smoothstep(0.75, 1.0, u)) + 0.004 * L
		var hw := hh * width + 0.002 * L
		st.append([-L * 0.5 + u * L * 0.86, hw, hh, 0.0])
	loft(mb, st, 14, col, 0.0)
	var zt := -L * 0.5 + L * 0.86
	var tcol := fin if tail_col.a == 0.0 else tail_col
	# forked tail
	plate(mb, [Vector2(zt - L * 0.02, 0.02 * L), Vector2(zt + L * 0.16, depth * 0.55 * fork + 0.1 * L), Vector2(zt + L * 0.12, 0.02 * L),
		Vector2(zt + L * 0.06, 0.0), Vector2(zt + L * 0.12, -0.02 * L), Vector2(zt + L * 0.16, -depth * 0.55 * fork - 0.1 * L), Vector2(zt - L * 0.02, -0.02 * L)],
		Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.006 * L, tcol)
	# dorsal + anal fins
	plate(mb, [Vector2(-L * 0.12, depth * 0.45), Vector2(-L * 0.04, depth * (0.45 + 0.4 * dorsal)), Vector2(L * 0.22, depth * (0.45 + 0.15 * dorsal)), Vector2(L * 0.26, depth * 0.3)],
		Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.006 * L, fin)
	plate(mb, [Vector2(L * 0.08, -depth * 0.4), Vector2(L * 0.14, -depth * 0.7), Vector2(L * 0.26, -depth * 0.5), Vector2(L * 0.27, -depth * 0.25)],
		Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.006 * L, fin)
	for sx in [-1.0, 1.0]:
		plate(mb, [Vector2(0.0, 0.0), Vector2(L * 0.12, L * 0.08), Vector2(L * 0.1, L * 0.12), Vector2(0.0, L * 0.04)],
			Vector3(sx * width * depth * 0.45, -depth * 0.12, -L * 0.22), Vector3(sx, -0.4, 0).normalized(), Vector3.BACK, 0.004 * L, fin)
		sphere(mb, Vector3(sx * (width * depth * 0.36 + 0.004 * L), depth * 0.08, -L * 0.4), L * 0.035, EYE)


## Black-striped salema (Xenichthys agassizii): silver with dark lengthwise
## stripes, forms huge dense schools around the islands.
static func salema() -> ArrayMesh:
	var mb := MB.new()
	_fish_body(mb, 0.26, 0.075, 0.42, 1.0, Color(1, 1, 1))
	return mb.commit(material({
		"albedo": Color(0.72, 0.78, 0.84), "belly_color": Color(0.95, 0.96, 0.97),
		"belly_line": -0.005, "belly_soft": 0.02, "metallic": 0.15, "roughness": 0.3, "rim": 0.6,
		"stripe_color": Color(0.06, 0.07, 0.09, 0.85), "stripe_freq": 70.0, "stripe_axis": 0.0, "stripe_sharp": 0.22,
		"scale_strength": 0.3, "scale_density": 70.0,
		"z_head": -0.13, "body_length": 0.3, "wave_len": 0.34, "amp": 0.03, "time_freq": 14.0,
	}))


## Pacific creolefish (Paranthias colonus): salmon-red, deeper body.
static func creolefish() -> ArrayMesh:
	var mb := MB.new()
	_fish_body(mb, 0.32, 0.12, 0.38, 0.8, Color(1, 1, 1))
	return mb.commit(material({
		"albedo": Color(0.62, 0.2, 0.18), "belly_color": Color(0.85, 0.5, 0.42),
		"belly_line": -0.01, "belly_soft": 0.04, "metallic": 0.25, "roughness": 0.35,
		"mottle_color": Color(0.45, 0.1, 0.12, 0.5), "mottle_scale": 18.0,
		"spot_color": Color(0.95, 0.9, 0.85, 0.6), "spot_scale": 22.0, "spot_size": 0.14,
		"scale_strength": 0.35, "scale_density": 60.0,
		"z_head": -0.16, "body_length": 0.36, "wave_len": 0.4, "amp": 0.035, "time_freq": 12.0,
	}))


# Real reef fish of the Galápagos (see docs/galapagos_species.md). Colours
# come from the vertex colour (fins, bars) times the skin shader.

## King angelfish (Holacanthus passer), ~30 cm: deep body, dark blue-grey,
## a white bar behind the gills, yellow tail, fins edged in blue.
static func king_angelfish() -> ArrayMesh:
	var mb := MB.new()
	var L := 0.3
	var depth := 0.17
	_fish_body(mb, L, depth, 0.3, 0.25, Color(0.07, 0.075, 0.12), Color(0.06, 0.09, 0.3), 1.3, Color(1.0, 0.78, 0.2))
	for sx in [-1.0, 1.0]:
		plate(mb, [Vector2(-L * 0.19, -depth * 0.28), Vector2(-L * 0.19, depth * 0.32), Vector2(-L * 0.15, depth * 0.34), Vector2(-L * 0.15, -depth * 0.3)],
			Vector3(sx * 0.0262, 0, 0), Vector3.BACK, Vector3.UP, 0.002, Color(0.97, 0.97, 0.95), false)
	return mb.commit(material({
		"albedo": Color(0.95, 0.95, 0.95), "belly_color": Color(1.0, 1.0, 1.0),
		"belly_line": -0.02, "belly_soft": 0.05, "metallic": 0.0, "roughness": 0.7, "rim": 0.12, "countershade": 0.3,
		"tail_color": Color(0.95, 0.72, 0.15, 1.0), "tail_start": 0.84,
		"scale_strength": 0.35, "scale_density": 55.0,
		"z_head": -0.15, "body_length": 0.32, "wave_len": 0.5, "amp": 0.02, "time_freq": 7.0,
	}))


## Yellowtail surgeonfish (Prionurus laticlavius), ~40 cm: slate grey, a bright
## yellow tail, dark scalpel plates before it; grazes in big roving schools.
static func yellowtail_surgeonfish() -> ArrayMesh:
	var mb := MB.new()
	var L := 0.36
	_fish_body(mb, L, 0.16, 0.3, 0.55, Color(0.45, 0.46, 0.48), Color(0.16, 0.17, 0.19), 1.0, Color(1.0, 0.82, 0.1))
	for sx in [-1.0, 1.0]:
		for i in 3:
			sphere(mb, Vector3(sx * 0.0075, 0.0, L * (0.2 + 0.04 * i)), 0.007, Color(0.05, 0.05, 0.06), 5, 4, Vector3(0.4, 1.0, 1.4))
	return mb.commit(material({
		"albedo": Color(0.36, 0.38, 0.4), "belly_color": Color(0.5, 0.52, 0.54),
		"belly_line": -0.02, "belly_soft": 0.05, "metallic": 0.0, "roughness": 0.7, "rim": 0.12, "countershade": 0.5,
		"stripe_color": Color(0.12, 0.12, 0.14, 0.45), "stripe_freq": 9.0, "stripe_axis": 1.0, "stripe_sharp": 0.3,
		"tail_color": Color(1.0, 0.8, 0.08, 1.0), "tail_start": 0.86,
		"scale_strength": 0.25, "scale_density": 60.0,
		"z_head": -0.18, "body_length": 0.4, "wave_len": 0.5, "amp": 0.025, "time_freq": 8.0,
	}))


## Moorish idol (Zanclus cornutus), ~20 cm: a tall disc with broad black and
## white-yellow bars, a long trailing white dorsal filament and a tube snout.
static func moorish_idol() -> ArrayMesh:
	var mb := MB.new()
	var L := 0.2
	var depth := 0.15
	_fish_body(mb, L, depth, 0.28, 0.2, Color(1, 1, 1), Color(0.95, 0.93, 0.85), 1.6, Color(0.04, 0.04, 0.05))
	# snout
	loft(mb, [[-L * 0.62, 0.003, 0.004, -depth * 0.08], [-L * 0.5, 0.008, 0.012, -depth * 0.04]], 8, Color(0.95, 0.7, 0.3))
	# the dorsal filament, sweeping back
	plate(mb, [Vector2(-L * 0.1, depth * 1.0), Vector2(-L * 0.06, depth * 1.08), Vector2(L * 0.25, depth * 1.5),
		Vector2(L * 0.55, depth * 1.6), Vector2(L * 0.54, depth * 1.55), Vector2(L * 0.2, depth * 1.38), Vector2(-L * 0.02, depth * 0.95)],
		Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.0015, Color(0.98, 0.97, 0.94))
	return mb.commit(material({
		"albedo": Color(0.95, 0.84, 0.4), "belly_color": Color(0.97, 0.94, 0.8),
		"belly_line": -0.01, "belly_soft": 0.04, "metallic": 0.0, "roughness": 0.7, "rim": 0.12, "countershade": 0.3,
		"stripe_color": Color(0.02, 0.02, 0.025, 1.0), "stripe_freq": 7.0, "stripe_axis": 1.0, "stripe_sharp": 0.12,
		"spot_color": Color(0.98, 0.75, 0.2, 0.4), "spot_scale": 14.0, "spot_size": 0.3,
		"scale_strength": 0.2, "scale_density": 80.0,
		"z_head": -0.1, "body_length": 0.22, "wave_len": 0.5, "amp": 0.015, "time_freq": 7.0,
	}))


## Bluechin parrotfish (Scarus ghobban), ~50 cm. Females: yellow-orange with
## five pale blue bars; they scrape algae off the basalt with their beak.
static func bluechin_parrotfish() -> ArrayMesh:
	var mb := MB.new()
	var L := 0.48
	_fish_body(mb, L, 0.15, 0.4, 0.35, Color(0.85, 0.48, 0.16), Color(0.7, 0.45, 0.2), 0.7, Color(0.6, 0.6, 0.45))
	# blue-green beak (fused teeth)
	sphere(mb, Vector3(0, -0.01, -L * 0.5), 0.016, Color(0.25, 0.6, 0.6), 6, 4, Vector3(0.9, 0.8, 1.0))
	return mb.commit(material({
		"albedo": Color(0.95, 0.95, 0.95), "belly_color": Color(1.0, 0.97, 0.88),
		"belly_line": -0.02, "belly_soft": 0.05, "metallic": 0.0, "roughness": 0.7, "rim": 0.12,
		"stripe_color": Color(0.3, 0.55, 0.75, 0.75), "stripe_freq": 12.0, "stripe_axis": 1.0, "stripe_sharp": 0.3,
		"scale_strength": 0.55, "scale_density": 35.0,
		"z_head": -0.24, "body_length": 0.52, "wave_len": 0.55, "amp": 0.03, "time_freq": 6.0,
	}))


# The dwellers of the sea caves (WorldDecor._cave_fauna).

## Panamic soldierfish (Myripristis leiognathus), ~20 cm: a deep, flat-sided red fish
## with silvery flanks, big scales edged in dark red, huge dark eyes, a dark bar behind the
## gills and white front edges on its fins; hangs in groups in the dark of the caves by day.
static func soldierfish() -> ArrayMesh:
	var mb := MB.new()
	var S := 0.165                    # snout to the root of the tail
	var z0 := -0.095
	# along the body: half its width, its back, its belly (in lengths S)
	var shape := [
		[0.00, 0.010, 0.006, -0.040], [0.03, 0.030, 0.052, -0.078], [0.08, 0.050, 0.108, -0.118], [0.15, 0.068, 0.156, -0.150],
		[0.25, 0.082, 0.196, -0.178], [0.37, 0.085, 0.210, -0.190], [0.50, 0.076, 0.198, -0.182], [0.62, 0.058, 0.163, -0.150],
		[0.74, 0.037, 0.108, -0.100], [0.84, 0.021, 0.062, -0.058], [0.92, 0.014, 0.046, -0.044], [1.00, 0.008, 0.050, -0.048]]
	var back := Color(0.30, 0.016, 0.010)
	var flank := Color(0.47, 0.070, 0.042)
	var belly := Color(0.56, 0.235, 0.185)
	var rings: Array = []
	var sides := 18
	for k in 27:
		var u := k / 26.0
		var d := _along(shape, u)
		var ring: Array[int] = []
		for j in sides:
			var a := TAU * j / sides
			var v := sin(a)
			var y := (d[1] + d[2]) * 0.5 + (d[1] - d[2]) * 0.5 * v
			var c := back.lerp(flank, smoothstep(0.85, 0.10, v)).lerp(belly, smoothstep(0.05, -0.80, v))
			c = c.lerp(back, 0.55 * smoothstep(0.16, 0.0, u))                                # the head is darker
			c.a = 1.0 if u > 0.34 else 0.0                                                    # and smooth
			ring.append(mb.v(Vector3(d[0] * cos(a), y, u) * S + Vector3(0, 0, z0), c))
		if k > 0:
			for j in sides:
				var j1 := (j + 1) % sides
				var was: Array[int] = rings[-1]
				var out := (mb.verts[was[j]] + mb.verts[ring[j1]]) * 0.5
				out.z = 0.0
				mb.tri(was[j], ring[j], ring[j1], out)
				mb.tri(was[j], ring[j1], was[j1], out)
		rings.append(ring)
	for j in range(1, sides - 1):
		mb.tri(rings[0][0], rings[0][j], rings[0][j + 1], Vector3.FORWARD)
		mb.tri(rings[-1][0], rings[-1][j], rings[-1][j + 1], Vector3.BACK)
	# a point of its skin at (u, y), a little proud of it
	var skin := func(u: float, y: float, sx: float, proud: float) -> Vector3:
		u = maxf(u, 0.0)
		var d := _along(shape, u)
		var v := clampf((y - (d[1] + d[2]) * 0.5) / ((d[1] - d[2]) * 0.5), -1.0, 1.0)
		return Vector3(sx * (d[0] * sqrt(1.0 - v * v) + proud), y, u) * S + Vector3(0, 0, z0)
	# the bar behind the gills, the edge of the gill cover, the mouth
	_ink(mb, [[0.335, 0.125], [0.350, 0.075], [0.352, 0.020], [0.342, -0.035], [0.325, -0.080]], 0.017, Color(0.075, 0.006, 0.006), skin, 0.0035)
	_ink(mb, [[0.215, 0.080], [0.232, 0.020], [0.228, -0.045], [0.205, -0.095], [0.165, -0.125]], 0.003, Color(0.17, 0.018, 0.012), skin, 0.0035)
	_ink(mb, [[0.004, -0.030], [0.030, -0.046], [0.060, -0.066], [0.088, -0.088]], 0.004, Color(0.05, 0.008, 0.008), skin, 0.0035)
	for sx: float in [-1.0, 1.0]:
		# the eye: a third of the head, flat to it; a red ring, then the great pupil
		var e: Vector3 = skin.call(0.128, 0.040, sx, -0.012)
		sphere(mb, e, 0.0112, Color(0.40, 0.070, 0.042, 0.0), 18, 12, Vector3(0.30, 1.0, 1.0))
		sphere(mb, e + Vector3(sx * 0.0017, 0.0, -0.0002), 0.0088, Color(0.010, 0.007, 0.009, 0.0), 20, 14, Vector3(0.34, 1.0, 1.0))
	# the fins, in lengths S: u from the snout, v up
	var red := Color(0.46, 0.060, 0.036)
	var white := Color(0.62, 0.52, 0.48)
	var o := Vector3(0, 0, z0)
	var Z := Vector3.BACK * S
	var Y := Vector3.UP * S
	# the spiny half of the one on the back, then the tall soft half
	fin(mb, [Vector2(0.30, 0.200), Vector2(0.42, 0.203), Vector2(0.54, 0.182), Vector2(0.64, 0.150)],
			[Vector2(0.345, 0.285), Vector2(0.475, 0.300), Vector2(0.590, 0.262), Vector2(0.675, 0.182)], o, Z, Y, red, red, red)
	fin(mb, [Vector2(0.645, 0.148), Vector2(0.72, 0.114), Vector2(0.80, 0.076), Vector2(0.86, 0.055)],
			[Vector2(0.745, 0.325), Vector2(0.815, 0.235), Vector2(0.875, 0.145), Vector2(0.920, 0.085)], o, Z, Y, red, white, red)
	fin(mb, [Vector2(0.635, -0.140), Vector2(0.71, -0.108), Vector2(0.79, -0.074), Vector2(0.86, -0.052)],
			[Vector2(0.745, -0.300), Vector2(0.810, -0.215), Vector2(0.870, -0.135), Vector2(0.920, -0.078)], o, Z, Y, red, white, red)
	# the tail: two pointed lobes
	fin(mb, [Vector2(0.97, 0.047), Vector2(0.99, 0.026), Vector2(1.00, 0.0), Vector2(0.99, -0.026), Vector2(0.97, -0.047)],
			[Vector2(1.290, 0.225), Vector2(1.200, 0.105), Vector2(1.100, 0.0), Vector2(1.200, -0.105), Vector2(1.290, -0.225)], o, Z, Y, red, white, white)
	for sx: float in [-1.0, 1.0]:
		# breast fins held out from the flanks, belly fins trailing under it
		var out := Vector3(sx * 0.62, -0.18, 0.76).normalized() * S
		fin(mb, [Vector2(0.0, 0.022), Vector2(0.0, 0.0), Vector2(0.0, -0.022)], [Vector2(0.205, 0.040), Vector2(0.190, -0.020), Vector2(0.110, -0.060)],
				skin.call(0.365, -0.035, sx, -0.004), out, Y, Color(0.50, 0.11, 0.075), red, red)
		fin(mb, [Vector2(0.0, 0.0), Vector2(0.025, 0.004), Vector2(0.050, 0.008)], [Vector2(0.150, -0.110), Vector2(0.170, -0.060), Vector2(0.155, -0.010)],
				skin.call(0.375, -0.170, sx, -0.006), Vector3(sx * 0.22, 0, 1).normalized() * S, Y, red, white, red)
	return mb.commit(material({
		"albedo": Color(1, 1, 1), "belly_color": Color(1, 1, 1), "countershade": 0.0,
		"metallic": 0.12, "roughness": 0.5, "rim": 0.12,
		"scale_edge": 0.62, "scale_size": 0.0062, "scale_strength": 0.3, "scale_density": 48.0,
		"z_head": z0, "body_length": S * 1.3, "wave_len": 0.34, "amp": 0.018, "time_freq": 5.0,
	}))


## Whitetip reef shark (Triaenodon obesus), ~1.6 m: slender, grey-brown over a pale belly,
## a broad flat head with a very short snout, the first dorsal set far back, white tips on it
## and on the upper lobe of the tail, a few dark spots. Its belly is at y = -0.1.
static func whitetip() -> ArrayMesh:
	var mb := MB.new()
	# along the body (z): half its width, its back, its belly
	var shape := [
		[-0.800, 0.026, -0.020, -0.044], [-0.792, 0.054, -0.006, -0.056], [-0.765, 0.081, 0.012, -0.067], [-0.720, 0.100, 0.030, -0.076],
		[-0.660, 0.110, 0.048, -0.084], [-0.580, 0.114, 0.068, -0.090], [-0.480, 0.114, 0.088, -0.095], [-0.340, 0.112, 0.105, -0.097],
		[-0.180, 0.106, 0.109, -0.096], [0.000, 0.094, 0.101, -0.088], [0.150, 0.078, 0.087, -0.074], [0.300, 0.058, 0.069, -0.054],
		[0.430, 0.040, 0.053, -0.034], [0.540, 0.027, 0.043, -0.016], [0.640, 0.018, 0.041, 0.002]]
	var back := Color(0.098, 0.085, 0.070)
	var flank := Color(0.150, 0.132, 0.110)
	var belly := Color(0.43, 0.41, 0.37)
	var fins := Color(0.105, 0.091, 0.076)
	var white := Color(0.80, 0.80, 0.76)
	# the widest line lies low: the belly is flat, the back round
	var wide_at := func(d: PackedFloat32Array) -> float: return lerpf(d[2], d[1], 0.40)
	var rings: Array = []
	var sides := 24
	var count := 40
	for k in count + 1:
		# closer together at the head
		var z := lerpf(-0.80, 0.64, pow(float(k) / count, 1.45))
		var d := _along(shape, z)
		var yc: float = wide_at.call(d)
		var ring: Array[int] = []
		for j in sides:
			var a := TAU * j / sides
			var sn := sin(a)
			var v := sn if sn >= 0.0 else -pow(-sn, 0.62)
			var y := yc + (d[1] - yc) * v if v >= 0.0 else yc + (yc - d[2]) * v
			var c := flank.lerp(back, smoothstep(0.1, 0.85, v)).lerp(belly, smoothstep(-0.30, -0.82, v + 0.07 * sin(z * 9.0)))
			ring.append(mb.v(Vector3(d[0] * cos(a), y, z), c))
		if k > 0:
			var was: Array[int] = rings[-1]
			for j in sides:
				var j1 := (j + 1) % sides
				var out := (mb.verts[was[j]] + mb.verts[ring[j1]]) * 0.5 - Vector3(0, yc, 0)
				out.z = 0.0
				mb.tri(was[j], ring[j], ring[j1], out)
				mb.tri(was[j], ring[j1], was[j1], out)
		rings.append(ring)
	for j in range(1, sides - 1):
		mb.tri(rings[0][0], rings[0][j], rings[0][j + 1], Vector3.FORWARD)
		mb.tri(rings[-1][0], rings[-1][j], rings[-1][j + 1], Vector3.BACK)
	# a point of its skin at (z, y)
	var skin := func(z: float, y: float, sx: float, proud: float) -> Vector3:
		var d := _along(shape, maxf(z, -0.80))
		var yc: float = wide_at.call(d)
		var v := clampf((y - yc) / (d[1] - yc) if y >= yc else (y - yc) / (yc - d[2]), -1.0, 1.0)
		var sn := v if v >= 0.0 else -pow(-v, 1.0 / 0.62)
		return Vector3(sx * (d[0] * sqrt(1.0 - sn * sn) + proud), y + proud * v, z)
	# five gill slits, the last ones over the breast fin, and the short mouth under the snout
	for g in 5:
		var z := -0.520 + g * 0.027
		_ink(mb, [[z + 0.006, 0.026 - g * 0.004], [z, 0.004], [z + 0.001, -0.022], [z + 0.008, -0.044 + g * 0.004]], 0.0065, Color(0.020, 0.017, 0.014), skin, 0.0018)
	_ink(mb, [[-0.772, -0.0665], [-0.752, -0.066], [-0.728, -0.060], [-0.706, -0.050]], 0.006, Color(0.030, 0.022, 0.018), skin, 0.0018)
	# a few dark spots on the flanks and the back
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in 9:
		var z := -0.34 + (k + rng.randf_range(0.1, 0.9)) * 0.072
		var y := rng.randf_range(0.0, 0.070) * (1.0 - 0.45 * smoothstep(0.0, 0.4, z))
		var l := rng.randf_range(0.006, 0.015)
		_ink(mb, [[z - l, y], [z - l * 0.3, y + rng.randf_range(-0.2, 0.2) * l], [z + l * 0.4, y + rng.randf_range(-0.2, 0.2) * l], [z + l, y]], l * rng.randf_range(1.0, 1.6),
				Color(0.050, 0.043, 0.036), skin, 0.0014, 0.45)
	for sx: float in [-1.0, 1.0]:
		# oval eyes high on the sides of the head, and the ridge over them
		var e: Vector3 = skin.call(-0.690, 0.012, sx, -0.0035)
		sphere(mb, e, 0.0135, Color(0.20, 0.20, 0.145), 14, 10, Vector3(0.5, 0.62, 1.1))
		sphere(mb, e + Vector3(sx * 0.0030, 0.0002, 0.0), 0.0082, Color(0.006, 0.006, 0.007), 12, 8, Vector3(0.55, 0.92, 0.80))
		blade(mb, [Vector2(-0.030, 0.0), Vector2(0.0, 0.002), Vector2(0.032, 0.0)], [Vector2(-0.018, 0.0075), Vector2(0.0, 0.0085), Vector2(0.020, 0.0070)],
				e + Vector3(sx * -0.004, 0.0065, 0.0), Vector3.BACK, Vector3(sx * 0.88, 0.47, 0.0), 0.010, 0.0, fins, white, 0.0)
		# the flaps of its nostrils
		blade(mb, [Vector2(-0.009, 0.0), Vector2(0.0, 0.0), Vector2(0.009, 0.0)], [Vector2(-0.005, 0.017), Vector2(0.0, 0.019), Vector2(0.006, 0.015)],
				skin.call(-0.786, -0.050, sx, -0.004), Vector3(sx * 0.8, 0.0, 0.6), Vector3(sx * 0.25, -0.75, -0.6).normalized(), 0.007, 0.0, flank, white, 0.0)
		# breast fins, broad and held out nearly flat, and belly fins
		blade(mb, [Vector2(-0.415, 0.0), Vector2(-0.345, 0.0), Vector2(-0.275, 0.0)], [Vector2(-0.165, 0.300), Vector2(-0.160, 0.165), Vector2(-0.225, 0.035)],
				Vector3(sx * 0.078, -0.064, 0.0), Vector3.BACK, Vector3(sx, -0.20, 0.0).normalized(), 0.026, 0.022, fins, white, 0.0)
		blade(mb, [Vector2(0.055, 0.0), Vector2(0.105, 0.0), Vector2(0.150, 0.0)], [Vector2(0.165, 0.098), Vector2(0.190, 0.055), Vector2(0.195, 0.012)],
				Vector3(sx * 0.052, -0.071, 0.0), Vector3.BACK, Vector3(sx, -0.42, 0.0).normalized(), 0.016, 0.008, fins, white, 0.0)
	# the first dorsal, far back, and the second, almost as large; the anal fin under it
	blade(mb, [Vector2(-0.115, 0.098), Vector2(-0.030, 0.096), Vector2(0.065, 0.086)], [Vector2(0.055, 0.262), Vector2(0.060, 0.175), Vector2(0.110, 0.104)],
			Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.026, -0.016, fins, white, 0.062)
	blade(mb, [Vector2(0.265, 0.068), Vector2(0.325, 0.062), Vector2(0.385, 0.052)], [Vector2(0.385, 0.166), Vector2(0.395, 0.115), Vector2(0.435, 0.070)],
			Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.018, -0.010, fins, white, 0.018)
	blade(mb, [Vector2(0.300, -0.050), Vector2(0.350, -0.042), Vector2(0.395, -0.034)], [Vector2(0.405, -0.130), Vector2(0.410, -0.088), Vector2(0.440, -0.046)],
			Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.014, 0.008, fins, white, 0.0)
	# the tail: a long upper lobe with its notch and its white tip, a short lower one
	blade(mb, [Vector2(0.560, 0.042), Vector2(0.605, 0.036), Vector2(0.635, 0.024), Vector2(0.640, 0.012), Vector2(0.610, -0.002), Vector2(0.570, -0.012)],
			[Vector2(0.868, 0.222), Vector2(0.850, 0.158), Vector2(0.785, 0.108), Vector2(0.700, 0.026), Vector2(0.706, -0.030), Vector2(0.716, -0.094)],
			Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.020, -0.012, fins, white, 0.070)
	return mb.commit(material({
		"albedo": Color(1, 1, 1), "belly_color": Color(1, 1, 1), "countershade": 0.0,
		"metallic": 0.0, "roughness": 0.62, "rim": 0.12,
		"mottle_color": Color(0.21, 0.19, 0.165, 0.22), "mottle_scale": 5.5,
		"scale_strength": 0.10, "scale_density": 60.0,
		"z_head": -0.8, "body_length": 1.66, "wave_len": 1.5, "amp": 0.085,
	}))
