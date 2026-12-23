"""The Galápagos garden eel, Heteroconger klausewitzi (Blender headless): half out
of its burrow in the sand, facing the current (model +X).

    blender --background --factory-startup --python tools/blender/make_bottom_life.py

Meshes to assets/reef/garden_eel_{0,1}.glb and a near-white skin (fine granules)
to assets/textures/reef/bottom_skin_*.png: its colours are in the vertices. It
uses shaders/flora.gdshader through WorldDecor like the corals, so the vertex
layout is that of make_reef.py (UV2.x = how far a point sways).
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


BUILDERS = [("garden_eel", build_garden_eel, 2)]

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
