"""Animals of the Galápagos seabed that hold still (Blender headless).

    blender --background --factory-startup --python tools/blender/make_bottom_life.py [-- sea_star sea_cucumber garden_eel slipper_lobster]

Meshes to assets/reef/<id>.glb and one shared, near-white skin (fine granules)
to assets/textures/reef/bottom_skin_*.png: their colours are in the vertices.
They use shaders/flora.gdshader through WorldDecor like the corals, so the
vertex layout is that of make_reef.py (UV2.x = how far a point sways).

  sea_star_0       Nidorellia armata, the chocolate chip star: thick, short
                   arms, cream with dark brown knobs
  sea_star_1       Pentaceraster cumingi, the Panamic cushion star: grey-green
                   with orange-red knobs and arm tips
                   (the two commonest stars of the Galápagos rocky bottom)
  sea_cucumber_0/1 Isostichopus fuscus: brown, set with orange warts
  garden_eel_0/1   Heteroconger klausewitzi, the Galápagos garden eel: half out
                   of its burrow in the sand, facing the current (model +X)
  slipper_lobster_0 Scyllarides astori: broad and flat, russet, in the caves
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_reef as mr
import numpy as np
from mathutils import Vector


def skin_texture():
    R = 256
    n1, n2 = mr.tile_fbm(R, 5, 4, seed=2501), mr.tile_fbm(R, 28, 3, seed=2503)
    f1, _e = mr.tile_worley(R, 30, seed=2507)
    gran = np.clip(1.0 - f1 * 1.2, 0.0, 1.0)
    alb = np.ones((R, R, 3)) * (0.74 + 0.20 * gran + 0.10 * (n1 - 0.5) + 0.12 * (n2 - 0.5))[..., None]
    mr.save_pbr_set("bottom_skin", alb, 0.6 * gran + 0.3 * n2, 0.62 + 0.2 * (1.0 - gran), 0.80 + 0.20 * gran, nrm_strength=1.6)


def knob(bm, uv1, uv2, col, at, up, r, h, rgb, tip_rgb, sides=5):
    """A blunt cone: a tubercle or a wart."""
    a, b = mr._frame(up)
    ring = [(bm.verts.new(at + (a * math.cos(math.tau * k / sides) + b * math.sin(math.tau * k / sides)) * r - up * r * 0.25),
             (k / sides * 0.2, 0.0), (0.0, 0.0), rgb + (0.0,)) for k in range(sides)]
    top = (bm.verts.new(at + up * h), (0.1, 0.1), (0.0, 0.0), tip_rgb + (0.0,))
    for k in range(sides):
        mr._face(bm, uv1, uv2, col, [ring[k], ring[(k + 1) % sides], top])


def build_sea_star(variant):
    rng = np.random.default_rng(31000 + variant * 7)
    ob, me, bm, uv1, uv2, col = mr.make_mesh_object(f"sea_star_{variant}")
    if variant == 0:
        r_arm, r_in, high, narrow = 0.088, 0.050, 0.032, 1.7
        body, edge, knob_c, tip_c = (0.80, 0.66, 0.46), (0.62, 0.44, 0.28), (0.34, 0.19, 0.11), (0.20, 0.10, 0.06)
    else:
        r_arm, r_in, high, narrow = 0.118, 0.050, 0.036, 2.1
        body, edge, knob_c, tip_c = (0.46, 0.50, 0.42), (0.40, 0.36, 0.30), (0.80, 0.34, 0.16), (0.90, 0.36, 0.14)
    per = 6
    n_a = per * 5
    arm_len = [rng.uniform(0.93, 1.06) for _ in range(5)]
    twist = [rng.uniform(-0.10, 0.10) for _ in range(5)]

    def outline(j):
        u = ((j % per) / per)                                # 0 on an arm's axis, 0.5 between two arms
        arm = (j // per + (1 if u > 0.5 else 0)) % 5
        u = min(u, 1.0 - u) * 2.0
        w = math.cos(u * math.pi * 0.5) ** narrow
        return r_in + (r_arm * arm_len[arm] - r_in) * w, w, arm

    def at(j, f):
        R, w, arm = outline(j)
        ang = math.tau * j / n_a + twist[arm] * w * f * f
        r = R * f
        z = high * math.sqrt(max(0.0, 1.0 - f ** 2.2)) * (0.42 + 0.58 * max(0.0, 1.0 - (r / r_arm) ** 1.2)) - 0.003 * f ** 4
        return Vector((r * math.cos(ang), r * math.sin(ang), z)), w

    rings = []
    for f in (0.34, 0.66, 0.90, 1.0):
        ring = []
        for j in range(n_a):
            p, w = at(j, f)
            t = max(0.0, (f - 0.6) / 0.4)
            c = [body[k] + (edge[k] - body[k]) * t for k in range(3)]
            if variant == 1:                                   # red towards the arm tips
                k_tip = max(0.0, w - 0.55) / 0.45 * f ** 2
                c = [c[k] + (tip_c[k] - c[k]) * 0.8 * k_tip for k in range(3)]
            ring.append((p, (p.x * 7.0, p.y * 7.0), (0.0, 0.0), (c[0], c[1], c[2], 0.0)))
        ring.append((None, ring[0][1], (0.0, 0.0), ring[0][3]))
        rings.append(ring)
    vr = mr.add_ring_grid(bm, uv1, uv2, col, rings)
    top = (bm.verts.new(Vector((0.0, 0.0, high))), (0.0, 0.0), (0.0, 0.0), body + (0.0,))
    for j in range(n_a):
        a, b = rings[0][j], rings[0][j + 1]
        mr._face(bm, uv1, uv2, col, [(vr[0][j],) + a[1:], (vr[0][(j + 1) % n_a],) + b[1:], top])
    # knobs along every arm, some between, one ring on the disc
    z_up = Vector((0.0, 0.0, 1.0))
    for arm in range(5):
        for f, size in ((0.26, 1.0), (0.50, 1.0), (0.72, 0.85), (0.90, 0.6)):
            p, _w = at(arm * per, f)
            up = (z_up + Vector((p.x, p.y, 0.0)).normalized() * 0.35 * f).normalized()
            r = (0.0078 if variant == 0 else 0.0068) * size * rng.uniform(0.85, 1.15)
            knob(bm, uv1, uv2, col, p, up, r, r * (1.5 if variant == 0 else 1.15), knob_c, tip_c)
        for f in (0.55, 0.86):
            for side in (1, per - 1):
                p, _w = at(arm * per + side, f)
                r = 0.0048 * rng.uniform(0.8, 1.2)
                knob(bm, uv1, uv2, col, p, z_up, r, r * 1.2, knob_c, tip_c, 4)
    mr.finish_and_export(ob, me, bm, f"sea_star_{variant}.glb")


def build_sea_cucumber(variant):
    rng = np.random.default_rng(32000 + variant * 7)
    ob, me, bm, uv1, uv2, col = mr.make_mesh_object(f"sea_cucumber_{variant}")
    length, r0 = (0.27, 0.036) if variant == 0 else (0.23, 0.040)
    bend = 0.045 if variant == 0 else -0.03
    n, sides = 11, 10
    brown, belly, wart, wart_tip = (0.40, 0.25, 0.15), (0.66, 0.42, 0.24), (0.66, 0.36, 0.16), (0.88, 0.50, 0.18)

    def mid(t):
        return Vector(((t - 0.5) * length, bend * math.sin(t * math.pi * 1.6 + 0.3), 0.0))

    def girth(t):
        return r0 * (max(0.0, 1.0 - abs(2.0 * t - 1.0) ** 3.2)) ** 0.5 * (1.0 + 0.07 * math.sin(t * 17.0 + variant))

    def skin(t, a):
        g = girth(t)
        d = mid(min(t + 0.02, 1.0)) - mid(max(t - 0.02, 0.0))
        side = Vector((-d.y, d.x, 0.0)).normalized()
        nn = side * math.cos(a) + Vector((0.0, 0.0, 1.0)) * math.sin(a)
        z = g * 0.80 * (math.sin(a) + 0.72)                    # a flat sole
        p = mid(t) + side * (g * 1.12 * math.cos(a))
        return Vector((p.x, p.y, max(z, 0.0) - 0.004)), nn

    rings = []
    for i in range(n):
        t = 0.004 + 0.992 * i / (n - 1.0)
        ring = []
        for k in range(sides + 1):
            a = math.tau * k / sides - math.pi * 0.5
            p, _nn = skin(t, a)
            m = max(0.0, -math.sin(a) * 0.9 + 0.25)
            c = [brown[q] + (belly[q] - brown[q]) * min(1.0, m) for q in range(3)]
            mot = rng.uniform(0.86, 1.10) if k < sides else 1.0
            ring.append((p if k < sides else None, (t * 1.9, k / sides * 1.6), (0.0, 0.0), (min(1.0, c[0] * mot), min(1.0, c[1] * mot), min(1.0, c[2] * mot), 0.0)))
        rings.append(ring)
    mr.add_ring_grid(bm, uv1, uv2, col, rings)
    for i in range(30):
        t = 0.06 + 0.88 * (i + rng.uniform(0.0, 1.0)) / 30.0
        a = math.pi * 0.5 + (i % 5 - 2) * 0.58 + rng.uniform(-0.2, 0.2)
        p, nn = skin(t, a)
        r = 0.0055 * rng.uniform(0.7, 1.25)
        knob(bm, uv1, uv2, col, p, nn, r, r * 1.5, wart, wart_tip, 4)
    mr.finish_and_export(ob, me, bm, f"sea_cucumber_{variant}.glb")


def build_garden_eel(variant):
    """Upright out of the sand, the head bent into the current (+X); the body
    goes on 6 cm under the surface. Chocolate brown, white blotches down the
    side, a pale throat, a big dark eye."""
    rng = np.random.default_rng(33000 + variant * 7)
    ob, me, bm, uv1, uv2, col = mr.make_mesh_object(f"garden_eel_{variant}")
    top = 0.40 if variant == 0 else 0.31
    lean = 0.05 if variant == 0 else 0.09
    pts, n = [], 13
    for i in range(n):
        t = i / (n - 1.0)
        z = -0.06 + (top + 0.06) * t
        x = lean * math.sin(t * 2.6) * t - 0.02 * t
        pts.append(Vector((x, 0.012 * math.sin(t * 5.0 + variant), z)))
    # the neck curves over and the head points into the current, a little down
    neck = pts[-1]
    for dx, dz in ((0.013, 0.016), (0.031, 0.022), (0.049, 0.020), (0.064, 0.013), (0.073, 0.008)):
        pts.append(neck + Vector((dx, 0.0, dz)))
    m = len(pts)
    sides = 6
    total = top
    rings = []
    for i, p in enumerate(pts):
        tan = (pts[min(i + 1, m - 1)] - pts[max(i - 1, 0)]).normalized()
        a = Vector((0.0, 1.0, 0.0))
        b = tan.cross(a).normalized()
        head = i - n
        r = 0.0062 + 0.0012 * min(1.0, i / n)
        if head >= 0:
            r = (0.0082, 0.0090, 0.0086, 0.0066, 0.0028)[head]
        flex = min(1.0, max(0.0, p.z / total)) ** 1.6
        ring = []
        for k in range(sides + 1):
            ang = math.tau * k / sides
            q = p + (a * math.cos(ang) + b * math.sin(ang)) * r
            low = math.sin(ang)                                # b points to the belly side of the bend
            c = (0.36, 0.235, 0.16)
            if 0 < i < n and k % 3 == 0 and (i + k // 3) % 2 == 0:
                c = (0.86, 0.80, 0.70)                          # the blotches, down both sides
            if head >= 1 and low < -0.4:
                c = (0.70, 0.60, 0.48)
            sh = rng.uniform(0.92, 1.05) if k < sides else 1.0
            ring.append((q if k < sides else None, (k / sides * 0.3, i * 0.12), (0.62 * flex + 0.001, flex), (c[0] * sh, c[1] * sh, c[2] * sh, 0.0)))
        rings.append(ring)
    mr.add_ring_grid(bm, uv1, uv2, col, rings)
    eye = (pts[n + 2] + pts[n + 3]) * 0.5
    for sgn in (1.0, -1.0):
        c0 = eye + Vector((0.0, sgn * 0.0070, 0.0022))
        a, b, o = Vector((1.0, 0.0, 0.0)), Vector((0.0, 0.0, 1.0)), Vector((0.0, sgn, 0.0))
        ring = [(bm.verts.new(c0 + (a * math.cos(math.tau * k / 6) + b * math.sin(math.tau * k / 6)) * 0.0034), (0.0, 0.0), (0.62, 1.0),
                 (0.80, 0.72, 0.52, 0.0)) for k in range(6)]
        mid = (bm.verts.new(c0 + o * 0.0022), (0.0, 0.0), (0.62, 1.0), (0.02, 0.02, 0.02, 0.0))
        for k in range(6):
            mr._face(bm, uv1, uv2, col, [ring[k], ring[(k + 1) % 6], mid])
    mr.finish_and_export(ob, me, bm, f"garden_eel_{variant}.glb")


def build_slipper_lobster(variant):
    """Scyllarides astori: a broad flattened carapace, plate-like antennae in
    front (+X), the tail half tucked under; mottled russet with pale edges."""
    rng = np.random.default_rng(34000)
    ob, me, bm, uv1, uv2, col = mr.make_mesh_object(f"slipper_lobster_{variant}")
    russet, dark, pale = (0.250, 0.098, 0.052), (0.105, 0.045, 0.030), (0.430, 0.235, 0.110)

    def shell(sections, uv_k):
        """sections: (x, half width, height, colour mix) from tail to head; a low vault over each."""
        prof = [(-1.0, 0.0), (-1.0, 0.24), (-0.84, 0.60), (-0.58, 0.84), (-0.28, 0.93), (0.0, 1.0), (0.28, 0.93), (0.58, 0.84), (0.84, 0.60), (1.0, 0.24), (1.0, 0.0)]
        rows = []
        for x, hw, hh, mx in sections:
            row = []
            for y, z in prof:
                e = abs(y) ** 4
                spot = rng.uniform(0.0, 1.0)            # blotched all over, a pale grain here and there
                c = [(russet[k] + (dark[k] - russet[k]) * mx) * (1.0 - e) + pale[k] * e * 0.8 for k in range(3)]
                c = [v * (0.62 + 0.75 * spot) for v in c] if spot < 0.86 else [0.5 * v + 0.5 * p for v, p in zip(c, pale)]
                row.append((Vector((x, y * hw * (1.0 + 0.03 * math.sin(x * 190.0)), z * hh + 0.004 + (0.0018 * rng.uniform(-1.0, 1.0) if abs(y) < 0.9 else 0.0))), (x * uv_k, y * hw * uv_k), (0.0, 0.0), (c[0], c[1], c[2], 0.0)))
            rows.append(row)
        mr.add_quad_ring_strip(bm, uv1, uv2, col, rows, wrap=False)

    shell([(-0.02, 0.062, 0.030, 0.5), (-0.005, 0.071, 0.042, 0.2), (0.02, 0.074, 0.048, 0.1), (0.045, 0.075, 0.052, 0.0), (0.07, 0.074, 0.046, 0.5),
           (0.095, 0.073, 0.048, 0.1), (0.12, 0.069, 0.040, 0.2), (0.138, 0.063, 0.030, 0.4), (0.150, 0.056, 0.012, 0.7)], 6.0)
    # six tail rings, each lapping over the next, curling down to the fan
    x = -0.012
    for i in range(6):
        w = 0.069 - 0.0040 * i
        h = 0.040 - 0.0040 * i
        shell([(x - 0.030, w * 0.93, h * 0.72, 0.7), (x - 0.016, w, h * 0.98, 0.25), (x, w * 0.96, h, 0.0)], 8.0)
        x -= 0.021
    fan = [(-0.052, 0.0), (-0.044, 0.55), (-0.026, 0.92), (0.0, 1.0), (0.026, 0.92), (0.044, 0.55), (0.052, 0.0)]
    row0 = [(Vector((x, y * 0.85, 0.014)), (0.0, y * 6.0), (0.0, 0.0), dark + (0.0,)) for y, _f in fan]
    row1 = [(Vector((x - 0.014 - 0.038 * f, y * 1.16, 0.006)), (0.3, y * 6.0), (0.0, 0.0), tuple(0.55 * v for v in pale) + (0.0,)) for y, f in fan]
    mr.add_quad_ring_strip(bm, uv1, uv2, col, [row0, row1], wrap=False)
    # the shovel-like antennae: two scalloped plates each side
    for sgn in (1.0, -1.0):
        for ang, off, size in ((0.22, 0.020, 0.036), (0.80, 0.046, 0.033)):
            c0 = Vector((0.142, sgn * off, 0.014))
            d = Vector((math.cos(ang), sgn * math.sin(ang), 0.0))
            s = Vector((-d.y, d.x, 0.0))
            mid = (bm.verts.new(c0 + d * size * 0.5 + Vector((0.0, 0.0, 0.008))), (0.2, 0.2), (0.0, 0.0), russet + (0.0,))
            rim = []
            for k in range(10):
                t = math.tau * k / 10
                r = size * (0.62 + 0.10 * math.cos(5.0 * t))
                p = c0 + d * (size * 0.55 + r * math.cos(t)) + s * (r * 0.86 * math.sin(t))
                rim.append((bm.verts.new(p), (0.2 + 0.2 * math.cos(t), 0.2 + 0.2 * math.sin(t)), (0.0, 0.0), pale + (0.0,)))
            for k in range(10):
                mr._face(bm, uv1, uv2, col, [rim[k], rim[(k + 1) % 10], mid])
        # eyes on the corners of the shell and three folded legs
        knob(bm, uv1, uv2, col, Vector((0.128, sgn * 0.048, 0.030)), Vector((0.4, sgn * 0.3, 1.0)).normalized(), 0.005, 0.009, (0.08, 0.05, 0.05), (0.02, 0.02, 0.02), 5)
        for lx in (0.015, 0.055, 0.095):
            a = Vector((lx, sgn * 0.058, 0.018))
            b = a + Vector((0.012, sgn * 0.036, 0.012))
            c = b + Vector((0.020, sgn * 0.012, -0.034))
            mr.add_tube_chain(bm, uv1, uv2, col, [a, b, c], [0.0075, 0.0062, 0.0024], 4, [dark + (0.0,), russet + (0.0,), pale + (0.0,)], [(0.0, 0.0)] * 3)
    mr.finish_and_export(ob, me, bm, f"slipper_lobster_{variant}.glb", facing=(0.0, 0.0, 1.0))


BUILDERS = [("sea_star", build_sea_star, 2), ("sea_cucumber", build_sea_cucumber, 2), ("garden_eel", build_garden_eel, 2),
            ("slipper_lobster", build_slipper_lobster, 1)]

if __name__ == "__main__":
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    mr.reset_scene()
    if not only or "skin" in only:
        skin_texture()
    for name, fn, count in BUILDERS:
        if not only or name in only:
            for v in range(count):
                mr.reset_scene()
                fn(v)
