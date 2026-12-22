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

## Panamic soldierfish (Myripristis leiognathus), ~20 cm: red, deep-bodied, with huge
## dark eyes; hangs in groups in the dark of the caves by day.
static func soldierfish() -> ArrayMesh:
	var mb := MB.new()
	var L := 0.23
	var depth := 0.098
	_fish_body(mb, L, depth, 0.40, 0.85, Color(1, 1, 1), Color(1.0, 0.62, 0.55), 0.9, Color(1.0, 0.55, 0.45))
	for sx in [-1.0, 1.0]:
		# the eye, a third of the head, in its silver ring
		sphere(mb, Vector3(sx * 0.0128, depth * 0.10, -L * 0.375), 0.0150, Color(1.0, 0.9, 0.86), 10, 8, Vector3(0.45, 1.0, 1.0))
		sphere(mb, Vector3(sx * 0.0158, depth * 0.10, -L * 0.377), 0.0118, EYE, 10, 8, Vector3(0.5, 1.0, 1.0))
		# the dark bar behind the gills
		plate(mb, [Vector2(-L * 0.225, -depth * 0.22), Vector2(-L * 0.235, depth * 0.30), Vector2(-L * 0.205, depth * 0.31), Vector2(-L * 0.195, -depth * 0.24)],
			Vector3(sx * 0.0186, 0, 0), Vector3.BACK, Vector3.UP, 0.002, Color(0.35, 0.06, 0.05), false)
	return mb.commit(material({
		"albedo": Color(0.80, 0.20, 0.13), "belly_color": Color(0.96, 0.66, 0.58),
		"belly_line": 0.0, "belly_soft": 0.05, "metallic": 0.1, "roughness": 0.45, "rim": 0.15, "countershade": 0.75,
		"stripe_color": Color(0.96, 0.58, 0.48, 0.45), "stripe_freq": 62.0, "stripe_axis": 0.0, "stripe_sharp": 0.3,
		"scale_strength": 0.5, "scale_density": 48.0,
		"z_head": -0.115, "body_length": 0.25, "wave_len": 0.34, "amp": 0.018, "time_freq": 5.0,
	}))


## Whitetip reef shark (Triaenodon obesus), ~1.6 m: slender, grey-brown, a short blunt
## head and white tips on the first dorsal and the upper tail lobe. Its belly is at y = -0.1.
static func whitetip() -> ArrayMesh:
	var mb := MB.new()
	var skin := Color(0.46, 0.44, 0.41)
	var fin := Color(0.38, 0.365, 0.345)
	var white := Color(0.97, 0.97, 0.95)
	loft(mb, [
		[-0.80, 0.045, 0.018, -0.030], [-0.775, 0.078, 0.036, -0.026], [-0.72, 0.100, 0.055, -0.018], [-0.63, 0.112, 0.074, -0.008],
		[-0.50, 0.114, 0.092, 0.0], [-0.34, 0.112, 0.104, 0.004], [-0.15, 0.106, 0.104, 0.004], [0.05, 0.090, 0.090, 0.004],
		[0.25, 0.066, 0.070, 0.006], [0.42, 0.043, 0.050, 0.010], [0.55, 0.029, 0.037, 0.014], [0.64, 0.020, 0.028, 0.018]], 16, skin, 0.22)
	for sx in [-1.0, 1.0]:
		sphere(mb, Vector3(sx * 0.098, 0.018, -0.675), 0.012, Color(0.80, 0.82, 0.70), 8, 6, Vector3(0.5, 0.8, 1.2))
		sphere(mb, Vector3(sx * 0.103, 0.018, -0.675), 0.0075, EYE, 6, 5, Vector3(0.5, 0.9, 1.1))
		# nasal flaps
		plate(mb, [Vector2(0.0, 0.0), Vector2(0.018, -0.004), Vector2(0.014, -0.022), Vector2(-0.002, -0.018)],
			Vector3(sx * 0.052, -0.045, -0.782), Vector3(sx, 0, 0.2).normalized(), Vector3.UP, 0.006, skin, false)
		# gill slits
		for g in 5:
			plate(mb, [Vector2(-0.032, -0.0025), Vector2(0.030, -0.0025), Vector2(0.030, 0.0025), Vector2(-0.032, 0.0025)],
				Vector3(sx * 0.1135, -0.006, -0.475 + g * 0.026), Vector3.UP, Vector3.BACK, 0.004, Color(0.16, 0.15, 0.14))
		# pectorals, broad and held out flat, and pelvics
		var U := Vector3(sx, -0.12, 0).normalized()
		plate(mb, [Vector2(0.06, -0.40), Vector2(0.20, -0.31), Vector2(0.335, -0.17), Vector2(0.315, -0.135), Vector2(0.18, -0.175), Vector2(0.07, -0.21)],
			Vector3(0, -0.055, 0), U, Vector3.BACK, 0.016, fin)
		plate(mb, [Vector2(0.03, 0.10), Vector2(0.115, 0.175), Vector2(0.10, 0.205), Vector2(0.03, 0.20)],
			Vector3(0, -0.062, 0), Vector3(sx, -0.35, 0).normalized(), Vector3.BACK, 0.010, fin)
	# first dorsal, set far back, its tip white; the second almost as large; anal fin
	plate(mb, [Vector2(-0.10, 0.09), Vector2(0.0, 0.20), Vector2(0.045, 0.232), Vector2(0.088, 0.222), Vector2(0.085, 0.16), Vector2(0.11, 0.085)],
		Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.014, fin)
	plate(mb, [Vector2(0.028, 0.213), Vector2(0.052, 0.248), Vector2(0.082, 0.262), Vector2(0.094, 0.250), Vector2(0.090, 0.212)],
		Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.015, white)
	plate(mb, [Vector2(0.28, 0.066), Vector2(0.35, 0.135), Vector2(0.395, 0.150), Vector2(0.40, 0.115), Vector2(0.42, 0.055)],
		Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.010, fin)
	plate(mb, [Vector2(0.31, -0.050), Vector2(0.375, -0.118), Vector2(0.415, -0.122), Vector2(0.42, -0.035)],
		Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.010, fin)
	# the tail: a long upper lobe tipped with white, a short lower one
	plate(mb, [Vector2(0.60, 0.045), Vector2(0.70, 0.115), Vector2(0.84, 0.205), Vector2(0.86, 0.175), Vector2(0.77, 0.08),
		Vector2(0.725, 0.02), Vector2(0.735, -0.045), Vector2(0.72, -0.085), Vector2(0.655, -0.035), Vector2(0.61, -0.008)],
		Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.014, fin)
	plate(mb, [Vector2(0.80, 0.176), Vector2(0.865, 0.228), Vector2(0.888, 0.215), Vector2(0.862, 0.168), Vector2(0.822, 0.142)],
		Vector3.ZERO, Vector3.BACK, Vector3.UP, 0.015, white)
	return mb.commit(material({
		"albedo": Color(1.0, 1.0, 1.0), "belly_color": Color(0.80, 0.79, 0.76),
		"belly_line": -0.012, "belly_soft": 0.05, "metallic": 0.0, "roughness": 0.55, "rim": 0.2, "countershade": 0.9,
		"mottle_color": Color(0.16, 0.15, 0.14, 0.4), "mottle_scale": 2.4,
		"spot_color": Color(0.10, 0.095, 0.09, 0.5), "spot_scale": 5.5, "spot_size": 0.12,
		"scale_strength": 0.05, "scale_density": 24.0,
		"z_head": -0.8, "body_length": 1.66, "wave_len": 1.5, "amp": 0.085,
	}))
