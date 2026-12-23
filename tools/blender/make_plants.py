# The growths of the reef that a diver looks at from close by, modelled and painted from
# photographs of the real ones: Padina, the Pacifigorgia sea fans, Codium, the tube and the
# encrusting sponges, the anemones, the sea palm, the corals Pocillopora and Pavona, the thorny
# oyster, the giant barnacles, the sea stars and the sea cucumber. (make_reef.py has the rest of
# the seabed.) tools/flora_viewer.gd takes pictures of them with the materials of the game.
#
#   & "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python tools/blender/make_plants.py [-- padina sea_fan ...]
#   (names after --: only those models and their textures; `textures` or `models` alone: only that half)
# Then: godot --headless --path . --import ; python tools/texture_imports.py ; import again
#
# Outputs: assets/reef/<id>_<v>.glb and assets/textures/reef/<kind>_{albedo,normal,rough_ao}.png,
# with the conventions of make_reef.py (UV2.x = how much it gives, COLOR = shade, COLOR.a = glow),
# except that the colours here are linear. In the drawings of the textures a row is the v of the
# model, counted downwards from 0.

import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_reef as mr

TAU = math.tau
UP = np.array([0.0, 0.0, 1.0])


# ==============================================================================
# SHAPES
# ==============================================================================
def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def smooth(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    t = np.asarray(t, float)[..., None]
    return np.asarray(a, float) * (1.0 - t) + np.asarray(b, float) * t


def noise3(p, freq, seed):
    """Value noise in [0, 1] at the points p (..., 3)."""
    q = np.asarray(p, float) * freq + 100.0
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3.0 - 2.0 * f)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                h = mr._hash2(i[..., 0] + dx + 157 * (i[..., 2] + dz), i[..., 1] + dy, seed)
                out = out + h * (f[..., 0] if dx else 1.0 - f[..., 0]) * (f[..., 1] if dy else 1.0 - f[..., 1]) * (f[..., 2] if dz else 1.0 - f[..., 2])
    return out


def fbm3(p, freq, seed, octaves=3):
    return sum(noise3(p, freq * 2 ** k, seed + 31 * k) * 0.5 ** (k + 1) for k in range(octaves)) / (1.0 - 0.5 ** octaves)


def frames(path):
    """The tangents of a path (m, 3) and two axes carried along it without twisting."""
    t = unit(np.gradient(path, axis=0))
    ref = UP if abs(t[0][2]) < 0.92 else np.array([1.0, 0.0, 0.0])
    u = unit(np.cross(t[0], ref))
    us = [u]
    for k in range(1, len(path)):
        u = unit(us[-1] - t[k] * us[-1].dot(t[k]))
        us.append(u)
    us = np.array(us)
    return t, us, np.cross(t, us)


def tube(path, radius, n):
    """Rings of n + 1 points (the last is the first) round a path: (m, n + 1, 3).
    radius: one per point of the path, or one per point of the rings (m, n)."""
    _t, u, v = frames(path)
    a = TAU * np.arange(n + 1) / n
    a[-1] = 0.0
    r = np.asarray(radius, float)
    r = np.repeat(r[:, None], n + 1, 1) if r.ndim == 1 else np.concatenate([r, r[:, :1]], 1)
    return path[:, None] + u[:, None] * (np.cos(a) * r)[..., None] + v[:, None] * (np.sin(a) * r)[..., None]


def bend(a, d0, d1, length, n):
    """A path of n steps from a, that sets out along d0 and ends along d1."""
    t = (np.arange(n) + 0.5) / n
    d = unit(np.asarray(d0, float) * (1.0 - t)[:, None] + np.asarray(d1, float) * t[:, None])
    return np.concatenate([[a], np.asarray(a, float) + np.cumsum(d * (length / n), 0)])


def round_end(path, radii, steps=2):
    """A path and its radii with a half ball added at the end (its point is left for a cap)."""
    d = unit(path[-1] - path[-2])
    r = radii[-1]
    k = np.arange(1, steps + 1) * (math.pi / 2.0) / (steps + 0.6)
    return (np.concatenate([path, path[-1] + np.sin(k)[:, None] * d * r]), np.concatenate([radii, np.cos(k) * r]),
            path[-1] + d * r)


class Shape:
    """A model put together from grids of points; smooth across every seam."""

    def __init__(self):
        self.data = [[], [], [], [], []]        # points, uv, flex, rgb, glow
        self.quads, self.tris, self.n = [], [], 0

    def points(self, p, uv, flex, rgb, glow=0.0):
        p = np.asarray(p, float)
        s = p.shape[:-1]
        for k, (a, w) in enumerate(((p, 3), (uv, 2), (flex, 2), (rgb, 3), (np.asarray(glow, float)[..., None], 1))):
            self.data[k].append(np.broadcast_to(np.asarray(a, float), s + (w,)).reshape(-1, w))
        i = self.n + np.arange(int(np.prod(s))).reshape(s)
        self.n += i.size
        return i

    def grid(self, p, uv, flex, rgb, glow=0.0):
        """Rows of points joined to each other; seen from outside a tube whose rows climb along
        its axis and whose columns go round it counterclockwise."""
        i = self.points(p, uv, flex, rgb, glow)
        self.quads.append(np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4))
        return i

    def cap(self, ring, p, uv, flex, rgb, glow=0.0):
        """Closes a ring of a grid (its indices) with a point in front of it."""
        c = self.points(np.asarray(p, float)[None], uv, flex, rgb, glow)[0]
        self.tris.append(np.stack([ring[:-1], ring[1:], np.full(len(ring) - 1, c)], -1))

    def stem(self, path, radii, n, uv_of, flex, rgb, tip=True, steps=2, glow=0.0):
        """A round stem with a rounded end. uv_of(u, along) -> uv; flex and rgb: one per point
        of the path, the end takes the last."""
        m = len(path)
        end = None
        if tip:
            path, radii, end = round_end(np.asarray(path, float), np.asarray(radii, float), steps)
        p = tube(path, radii, n)
        along = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
        pick = np.minimum(np.arange(len(path)), m - 1)
        fl, co = np.asarray(flex, float)[pick][:, None], np.asarray(rgb, float)[pick][:, None]
        uv = uv_of(np.repeat((np.arange(n + 1) / n)[None], len(path), 0), np.repeat(along[:, None], n + 1, 1))
        i = self.grid(p, uv, fl, co, glow)
        if tip:
            self.cap(i[-1], end, uv_of(np.array(0.5), np.array(along[-1] + radii[-1])), fl[-1, 0], co[-1, 0], glow)
        return i

    def export(self, name, normals=None):
        """Writes assets/reef/<name>.glb. normals(points, own normals) -> other ones."""
        p, uv, flex, rgb, glow = [np.concatenate(d) for d in self.data]
        faces = [q for a in self.quads + self.tris for q in a.tolist()]
        # the normal of a place is that of all the faces that meet there, seams or not
        _u, weld = np.unique(np.round(p, 6), axis=0, return_inverse=True)
        weld = weld.reshape(-1)
        nrm = np.zeros((weld.max() + 1, 3))
        for a in self.quads + self.tris:
            fn = np.cross(p[a[:, 1]] - p[a[:, 0]], p[a[:, 2]] - p[a[:, 0]])
            if a.shape[1] == 4:
                fn = fn + np.cross(p[a[:, 2]] - p[a[:, 0]], p[a[:, 3]] - p[a[:, 0]])
            for k in range(a.shape[1]):
                np.add.at(nrm, weld[a[:, k]], fn)
        nrm = unit(nrm[weld])
        if normals is not None:
            nrm = unit(normals(p, nrm))
        me = bpy.data.meshes.new(name)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        me.from_pydata(p.tolist(), [], faces)
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        vi = np.empty(len(me.loops), np.int32)
        me.loops.foreach_get("vertex_index", vi)
        for layer, a in (("UVMap", np.stack([uv[:, 0], 1.0 - uv[:, 1]], 1)), ("UVMap2", flex)):     # (the exporter turns v over)
            me.uv_layers.new(name=layer).data.foreach_set("uv", a[vi].astype(np.float32).ravel())
        ca = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        ca.data.foreach_set("color", np.clip(np.concatenate([rgb, glow], 1), 0.0, 1.0)[vi].astype(np.float32).ravel())
        me.color_attributes.active_color = ca
        me.normals_split_custom_set_from_vertices(nrm.tolist())
        me.update()
        mat = bpy.data.materials.new(name=name)
        me.materials.append(mat)
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.gltf(filepath=os.path.join(mr.MESH_OUT, name + ".glb"), export_format="GLB", use_selection=True,
                                  export_yup=True, export_normals=True, export_tangents=True, export_texcoords=True,
                                  export_attributes=True, export_materials="PLACEHOLDER")
        tris = sum(len(a) * (a.shape[1] - 2) for a in self.quads + self.tris)
        print("  %s: %d triangles, %s m" % (name, tris, np.round(p.max(0) - p.min(0), 2)))
        for block, coll in ((ob, bpy.data.objects), (me, bpy.data.meshes), (mat, bpy.data.materials)):
            coll.remove(block, do_unlink=True)


def sunflower(n, k0=0.5):
    """n places spread evenly over a disc of radius 1, from its middle out: (radius, heading)."""
    i = np.arange(n)
    return np.sqrt((i + k0) / n), i * 2.399963


# ==============================================================================
# 1. PADINA, the peacock's tail
# ==============================================================================
def padina_texture():
    """A blade from its foot (v = 0) to its rim (1): olive brown, then cream with chalk between
    fine dark rings, and a golden rim one can see through."""
    R = 512
    v, u = np.mgrid[0:R, 0:R] / float(R)
    big, mid, fine = mr.tile_fbm(R, 3, 3, 6101), mr.tile_fbm(R, 12, 4, 6103), mr.tile_fbm(R, 48, 2, 6107)
    t = v + (big - 0.5) * 0.050 + (mid - 0.5) * 0.012
    rng = np.random.default_rng(6111)
    alb = mix((0.30, 0.24, 0.13), (0.60, 0.49, 0.32), smooth(0.05, 0.34, t))
    alb = mix(alb, (0.85, 0.79, 0.64), smooth(0.30, 0.62, t))
    h = np.zeros((R, R))
    at = 0.10
    while at < 0.95:
        # a ring of tiny hairs, and the chalk that follows it: neither goes all the way round
        gap = rng.uniform(0.026, 0.062)
        some = smooth(0.34, 0.60, np.roll(mid, int(rng.integers(R)), 1) * 0.6 + np.roll(big, int(rng.integers(R)), 1) * 0.4)
        ring = np.exp(-((t - at) / 0.0045) ** 2) * (0.15 + 0.85 * some) * rng.uniform(0.35, 1.0)
        chalk = smooth(at + 0.006, at + 0.016, t) * (1.0 - smooth(at + gap * 0.45, at + gap * 0.8, t)) * (0.35 + 0.65 * some)
        alb = mix(alb, (0.95, 0.93, 0.86), chalk * 0.62 * smooth(0.18, 0.5, t))
        alb = mix(alb, (0.33, 0.23, 0.12), ring * 0.62)
        h += ring * 0.5 + chalk * 0.22
        at += gap
    ray = mr.tile_value_noise(R, 128, 6113)
    ray = np.repeat(ray.mean(0, keepdims=True), R, 0)
    alb = alb * (0.90 + 0.10 * mid + 0.16 * (ray - 0.5) + 0.12 * (fine - 0.5))[..., None]
    alb = mix(alb, alb * np.array([0.66, 0.58, 0.44]), smooth(0.62, 0.74, fine) * smooth(0.50, 0.62, mid) * 0.8)     # what grows on it
    rim = smooth(0.915, 0.965, t)
    alb = mix(alb, np.array([0.70, 0.52, 0.27]) * (0.9 + 0.2 * mid[..., None]), rim * 0.85)
    mr.save_pbr_set("padina", np.clip(alb, 0, 1), h + 0.25 * mid + 0.1 * fine, 0.72 - 0.2 * rim, 0.72 + 0.28 * smooth(0.0, 0.5, t), nrm_strength=3.5)


def padina_blade(s, rng, foot, axis, size, shade):
    """One fan, rolled into a cup with an open side: it widens from its foot like a trumpet, its
    two edges pass each other and its rim curls in."""
    x = unit(np.cross(axis, UP if abs(axis[2]) < 0.9 else np.array([1.0, 0.0, 0.0])))
    y = np.cross(axis, x)
    lean = rng.uniform(0.75, 1.15)                    # how far it opens
    fine = np.linspace(0.0, 1.0, 61)
    ang = np.where(fine < 0.88, 0.14 + lean * (fine / 0.88) ** 1.15, 0.14 + lean - (fine - 0.88) / 0.12 * 2.3)
    rho = np.concatenate([[0.0], np.cumsum(np.sin(ang[1:]) / 60.0)])
    up = np.concatenate([[0.0], np.cumsum(np.cos(ang[1:]) / 60.0)])
    rows = np.array([0.03, 0.30, 0.56, 0.78, 0.92, 1.0])
    n = 14
    f = np.linspace(-1.0, 1.0, n + 1)
    wrap = rng.uniform(1.75, 2.85)
    phi = wrap * f + rng.uniform(0.0, TAU)
    # its outline: rounded at the two edges, with a shallow split or two
    reach = (0.36 + 0.64 * np.maximum(0.0, 1.0 - np.abs(f) ** 3.2) ** 0.55) * (1.0 - 0.10 * np.abs(np.sin(phi + rng.uniform(0, TAU))) ** 8)
    t = rows[:, None] * reach[None]
    r, z = np.interp(t, fine, rho), np.interp(t, fine, up)
    r = 0.012 / size + r * (1.0 + 0.17 * f + 0.07 * t * np.sin(2.0 * phi + rng.uniform(0, TAU)))
    z = z + t * t * (0.10 * f + 0.05 * np.sin(3.0 * phi + rng.uniform(0, TAU)))
    p = foot + size * ((r * np.cos(phi))[..., None] * x + (r * np.sin(phi))[..., None] * y + z[..., None] * axis)
    uv = np.stack([np.repeat((phi / TAU * 1.5 + rng.uniform())[None], len(rows), 0), 0.02 + 0.96 * rows[:, None] * np.ones(n + 1)], -1)
    dim = shade * (0.30 + 0.70 * smooth(0.0, 0.75, rows))[:, None, None]
    s.grid(p, uv, np.stack([0.35 * t * t, t], -1), dim * np.array([1.0, 0.985, 0.96]))


def build_padina(v):
    """A cushion of cups grown into each other (0), or three small ones side by side (1)."""
    rng = np.random.default_rng(6200 + v)
    s = Shape()
    for cx, cy, R, n in ([(0.0, 0.0, 0.135, 15)] if v == 0 else [(-0.12, -0.05, 0.080, 6), (0.13, -0.07, 0.075, 5), (0.02, 0.14, 0.085, 6)]):
        rad, az = sunflower(n)
        for k in range(n):
            a = az[k] + rng.uniform(-0.3, 0.3)
            out = np.array([math.cos(a), math.sin(a), 0.0])
            tilt = 1.0 * rad[k] ** 1.3 + rng.uniform(-0.12, 0.12)
            axis = UP * math.cos(tilt) + out * math.sin(tilt)
            foot = np.array([cx, cy, 0.0]) + out * R * rad[k] * 0.78 + UP * (R * 0.24 * (1.0 - rad[k] ** 2) - 0.012)
            padina_blade(s, rng, foot, axis, rng.uniform(0.085, 0.130) * (1.05 - 0.20 * (v == 1)), rng.uniform(0.80, 1.0))
    s.export("padina_%d" % v)


# ==============================================================================
# 2. PACIFIGORGIA, the sea fans
# ==============================================================================
# Two fans side by side in the texture, each with a strip of bark at its right edge. A fan is
# drawn in units of its square's side, its foot at FAN_FOOT; heading 0 is straight up.
FAN_FOOT = (0.488, 0.10)
FAN_BARK = 0.985
# of each fan: how high its middle lies over its foot and how wide it is, and its clefts
# (heading, how far from the foot it begins, how wide it gets)
FANS = [(0.35, 0.46, 1.00, [(-0.66, 0.42, 0.055), (0.30, 0.52, 0.060), (1.08, 0.24, 0.10)]),
        (0.39, 0.42, 0.84, [(-0.40, 0.50, 0.050), (0.50, 0.40, 0.075)])]
FAN_SWEEP = 2.25


def fan_rim(kind, th, frayed=False):
    c, rad, wide, clefts = FANS[kind]
    th = np.asarray(th, float)
    s = np.sin(th) / wide
    r = c * np.cos(th) + np.sqrt(np.maximum(rad * rad - (c * s) ** 2, 1e-4))
    for at, _r0, _w in clefts:                                # the lobes are round beside a cleft
        r = r * (1.0 - 0.13 * np.exp(-((th - at) / 0.12) ** 2))
    r = r * (1.0 + 0.045 * np.sin(3.0 * th + 0.7 + kind * 2.0) + 0.035 * np.sin(7.0 * th - 0.8 * kind) + 0.018 * np.sin(17.0 * th + 2.0 * kind))
    if frayed:                                                # and it is full of small cracks
        rng = np.random.default_rng(1720 + kind)
        for _k in range(17):
            at, wd, deep = rng.uniform(-2.0, 2.0), rng.uniform(0.018, 0.045), rng.uniform(0.05, 0.20)
            r = r * (1.0 - deep * np.exp(-((th - at) / wd) ** 2))
    return r


def fan_inside(kind, x, y, grow=0.0):
    r, th = np.hypot(x, y), np.arctan2(x, y)
    ok = (r < fan_rim(kind, th, True) + grow) & (np.abs(th) < FAN_SWEEP - 0.1)
    for at, r0, w in FANS[kind][3]:
        cut = w * (np.maximum(0.0, r - r0) / np.maximum(fan_rim(kind, at) - r0, 0.05)) ** 0.7 + 0.012 * np.sin(r * 34.0)
        ok &= ~((np.abs(th - at) < cut - grow) & (r > r0))
    return ok


def fan_veins(kind):
    """The few thick branches that carry a fan: (a, b, half width at a, at b)."""
    rng = np.random.default_rng(1700 + kind)
    out = []

    def grow(p, th, w, left, turn):
        for k in range(left):
            step = rng.uniform(0.055, 0.085)
            th2 = th + turn + rng.uniform(-0.07, 0.07)
            q = (p[0] + math.sin(th2) * step, p[1] + math.cos(th2) * step)
            if not fan_inside(kind, q[0], q[1], -0.05):
                return
            out.append((p, q, w, w * 0.90))
            p, th, w = q, th2, w * 0.90
            if k > 0 and w > 0.0022 and rng.uniform() < 0.62:
                side = 1.0 if rng.uniform() < 0.5 else -1.0
                grow(p, th + side * rng.uniform(0.35, 0.6), w * 0.72, left - k, -side * 0.035)

    for th in ((-1.35, -0.72, -0.18, 0.40, 0.95, 1.6) if kind == 0 else (-1.15, -0.5, 0.05, 0.62, 1.3)):
        grow((0.0, 0.0), th * 0.75, 0.0072, 9, th * 0.045)
    return out


def fan_drawing(kind, N, mesh=24.0):
    """The net of a fan: how much of each pixel it covers, its relief, how far from the foot, how
    thick the branch is, where the net is (its meshes included), and paler and darker streaks
    along the growth."""

    def drawn(x, y, a, b, seed):                              # noise drawn out away from the foot
        return noise3(np.stack([np.arctan2(x, y) * a, np.hypot(x, y) * b, np.zeros_like(x)], -1), 1.0, seed)

    def torn(x, y):                                           # here and there it has a hole
        f = np.hypot(x, y) / fan_rim(kind, np.arctan2(x, y))
        return (drawn(x, y, 10.0, 6.0, 1770 + kind) > 0.79) & (f > 0.30) & (f < 0.88)

    rng = np.random.default_rng(1750 + kind)
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    x, y = (xx + 0.5) / N - FAN_FOOT[0], 1.0 - (yy + 0.5) / N - FAN_FOOT[1]
    r = np.hypot(x, y) + 1e-6
    ex, ey = x / r, y / r                                     # away from the foot
    # meshes drawn out along the growth: the cells round scattered points, in a measure in
    # which that way is shorter
    G = int(N / mesh)
    gx, gy = np.meshgrid(np.arange(-2, G + 3), np.arange(-2, G + 3), indexing="ij")
    px = ((gx + rng.uniform(0.05, 0.95, gx.shape)) / G - FAN_FOOT[0]).astype(np.float32)
    py = ((gy + rng.uniform(0.05, 0.95, gy.shape)) / G - FAN_FOOT[1]).astype(np.float32)
    keep = fan_inside(kind, px, py) & ~torn(px, py)
    ci, cj = np.floor((x + FAN_FOOT[0]) * G).astype(np.int32) + 2, np.floor((y + FAN_FOOT[1]) * G).astype(np.int32) + 2
    best = [np.full((N, N), 1e9, np.float32) for _ in range(2)]
    vec = [np.zeros((N, N, 2), np.float32) for _ in range(2)]
    who = [np.zeros((N, N, 2), np.int32) for _ in range(2)]
    kept = np.full((N, N), 1e9, np.float32)                   # to the nearest mesh that is part of the fan
    for di in range(-2, 3):
        for dj in range(-2, 3):
            i, j = np.clip(ci + di, 0, G + 4), np.clip(cj + dj, 0, G + 4)
            dx, dy = px[i, j] - x, py[i, j] - y
            along, across = (dx * ex + dy * ey) / 1.75, dx * ey - dy * ex
            d = along * along + across * across
            kept = np.where(keep[i, j], np.minimum(kept, d), kept)
            a, b = d < best[0], (d >= best[0]) & (d < best[1])
            for m, src in ((a, 0), (b, None)):
                if src == 0:                                  # the nearest so far becomes the second
                    best[1][m], vec[1][m], who[1][m] = best[0][m], vec[0][m], who[0][m]
                k = 0 if src == 0 else 1
                best[k][m] = d[m]
                vec[k][m] = np.stack([along[m], across[m]], -1)
                who[k][m] = np.stack([i[m], j[m]], -1)
    gap = vec[1] - vec[0]
    size = np.sqrt((gap * gap).sum(-1)) + 1e-9
    edge = (best[1] - best[0]) / (2.0 * size) * N             # pixels from the branch's axis
    k0, k1 = keep[who[0][..., 0], who[0][..., 1]], keep[who[1][..., 0], who[1][..., 1]]
    draw = ((who[0].sum(-1) * 7 + who[1].sum(-1) * 13) % 10) < 7
    # free ends that stick out of the rim, no longer than most of a mesh
    twig = (np.abs(gap[..., 0]) < 0.55 * size) & draw & ((np.sqrt(kept) - np.sqrt(best[1])) * N < 10.0)
    rim = fan_rim(kind, np.arctan2(x, y))
    half = 2.8 + 1.7 * np.clip(1.0 - r / rim, 0.0, 1.0) + 0.9 * (mr.tile_fbm(N, 24, 2, 1760 + kind) - 0.5)
    d = np.where(k0 | k1 | twig, edge / half, 9.0)            # 0 on the axis, 1 at the skin
    thick = np.full((N, N), 1.0, np.float32)
    for (ax, ay), (bx, by), wa, wb in fan_veins(kind) + [((0.0, -0.085), (0.0, 0.02), 0.013, 0.010)]:
        m = 0.02
        c0, c1 = int((min(ax, bx) - m + FAN_FOOT[0]) * N), int((max(ax, bx) + m + FAN_FOOT[0]) * N) + 1
        r0, r1 = int((1.0 - max(ay, by) - m - FAN_FOOT[1]) * N), int((1.0 - min(ay, by) + m - FAN_FOOT[1]) * N) + 1
        box = np.s_[max(r0, 0):r1, max(c0, 0):c1]
        lx, ly = bx - ax, by - ay
        t = np.clip(((x[box] - ax) * lx + (y[box] - ay) * ly) / max(lx * lx + ly * ly, 1e-9), 0.0, 1.0)
        dd = np.hypot(x[box] - ax - lx * t, y[box] - ay - ly * t) / (wa + (wb - wa) * t)
        take = dd < d[box]
        d[box] = np.where(take, dd, d[box])
        thick[box] = np.where(take & (dd < 1.2), 1.0 + (wa + (wb - wa) * t) * N / 3.2, thick[box])
    cover = np.clip((1.0 - d) * half * 0.8 + 0.5, 0.0, 1.0)
    # no loose bits: only what can be reached from the foot (looked for at half the size)
    m = (cover > 0.45).reshape(N // 2, 2, N // 2, 2).any(axis=(1, 3))
    got = np.zeros_like(m)
    got[int((1.0 - FAN_FOOT[1] - 0.03) * N / 2):, int(FAN_FOOT[0] * N / 2) - 3:int(FAN_FOOT[0] * N / 2) + 4] = True
    got &= m
    while True:
        last = got.sum()
        for _k in range(16):
            g = got.copy()
            g[1:] |= got[:-1]
            g[:-1] |= got[1:]
            g[:, 1:] |= got[:, :-1]
            g[:, :-1] |= got[:, 1:]
            got = g & m
        if got.sum() == last:
            break
    g = got.copy()
    g[1:] |= got[:-1]
    g[:-1] |= got[1:]
    g[:, 1:] |= got[:, :-1]
    g[:, :-1] |= got[:, 1:]
    cover = cover * np.repeat(np.repeat(g, 2, 0), 2, 1)
    round_ = np.sqrt(np.clip(1.0 - d * d, 0.0, 1.0)) * thick
    net = fan_inside(kind, x, y, -0.006) & ~torn(x, y)
    return cover, round_, np.clip(r / rim, 0.0, 1.0), thick, net, drawn(x, y, 17.0, 2.4, 1775 + kind)


FAN_COLOURS = {      # the bark by the foot and at the rim, and the polyps
    "pacifigorgia_red": ((0.50, 0.09, 0.06), (0.86, 0.27, 0.12), (0.99, 0.74, 0.55)),
    "pacifigorgia_purple": ((0.36, 0.06, 0.22), (0.66, 0.15, 0.42), (0.90, 0.84, 0.95)),
    "pacifigorgia_yellow": ((0.55, 0.30, 0.07), (0.89, 0.62, 0.17), (1.00, 0.93, 0.72)),
}


def sea_fan_texture():
    N = 1024
    both = [fan_drawing(k, N) for k in (0, 1)]
    cover, round_, out, thick, net, streak = [np.concatenate([both[0][k], both[1][k]], 1) for k in range(6)]
    x = (np.arange(2 * N) % N) / float(N)
    bark = np.repeat((x > FAN_BARK - 0.008)[None], N, 0)
    big, fine = np.tile(mr.tile_fbm(N, 6, 4, 1781), (1, 2)), np.tile(mr.tile_fbm(N, 90, 2, 1783), (1, 2))
    f1, _ = mr.tile_worley(N, 150, 1787)
    polyp = np.tile(np.clip(1.25 - f1 * 2.4, 0.0, 1.0), (1, 2)) * smooth(0.25, 0.7, round_) * np.where(thick > 1.5, 0.35, 1.0)
    cover = np.where(bark, 1.0, cover)
    round_ = np.where(bark, 1.0 + 0.6 * fine, round_)
    polyp = np.where(bark, 0.0, polyp)
    for name, (dark, light, pol) in FAN_COLOURS.items():
        c = mix(dark, light, np.clip(0.10 + 0.74 * out + 0.4 * (big - 0.5) + 0.55 * (streak - 0.5), 0.0, 1.0))
        c = np.where((thick > 1.5)[..., None], mix(c, light, np.full_like(out, 0.35)), c)
        c = np.where(bark[..., None], mix(dark, light, 0.30 + 0.5 * big), c)
        c = c * (0.62 + 0.38 * np.clip(round_, 0.0, 1.0) + 0.22 * (fine - 0.5))[..., None]
        c = mix(c, pol, polyp * 0.80)
        # what shows through the meshes is what is behind them, darker: from afar, when they
        # cannot be told apart, the fan darkens instead of turning into a coloured sheet (but
        # not round it, or it would have a dark edge)
        c = mix(np.where(net[..., None], np.array(dark) * 0.45, c * 1.3), c, cover)
        mr.save_png(os.path.join(mr.TEX_OUT, name + "_albedo.png"), np.concatenate([np.clip(c, 0, 1), cover[..., None]], -1).astype(np.float32))
    mr.save_png(os.path.join(mr.TEX_OUT, "pacifigorgia_normal.png"), mr.height_to_normal(round_ + 0.5 * polyp, 1.3))
    print("  painted the fans: %.0f%% of a fan is branches" % (100.0 * cover[:, :N][out[:, :N] < 0.8].mean()))


def fan_blade(s, rng, kind, frame, size, curve, top, shade):
    """One fan: its lobes, between the clefts, lean each its own way."""
    origin, xa, ya, za = frame
    clefts = FANS[kind][3]
    ends = [-FAN_SWEEP] + [c[0] for c in clefts] + [FAN_SWEEP]
    begin = [0.2] + [c[1] for c in clefts] + [0.2]
    ph = rng.uniform(0.0, TAU, 2)
    lean0 = 0.0
    for k in range(len(ends) - 1):
        n = max(2, int(math.ceil((ends[k + 1] - ends[k]) / 0.27)))
        th = np.linspace(ends[k], ends[k + 1], n + 1)
        R = fan_rim(kind, th) * 1.05 + 0.01
        f = np.array([0.03, 0.26, 0.48, 0.68, 0.85, 1.0])[:, None]
        r = f * R
        lean0 = (1.0 if lean0 <= 0.0 else -1.0) * rng.uniform(0.10, 0.24)
        free = np.maximum(0.0, r - min(begin[k], begin[k + 1]) * 0.8)
        x, y = r * np.sin(th), r * np.cos(th)
        off = curve * x * x + lean0 * free ** 1.5 + 0.045 * r * r * np.sin(6.0 * th + ph[0]) + 0.05 * r * np.sin(5.0 * r + ph[1])
        p = origin + size * (x[..., None] * xa + y[..., None] * za + off[..., None] * ya)
        uv = np.stack([(kind + FAN_FOOT[0] + x) * 0.5, np.clip(1.0 - FAN_FOOT[1] - y, 0.002, 0.998)], -1)
        up = np.clip((p[..., 2]) / top, 0.0, 1.0)
        s.grid(p, uv, np.stack([0.55 * up ** 1.2, up], -1), shade * (0.70 + 0.30 * np.clip(f, 0, 1))[..., None] * np.ones(3))
    for a, b, wa, wb in fan_veins(kind):                      # its thick branches stand out of the net
        if wa < 0.0055:
            continue
        pts = np.linspace(a, b, 2)
        off = curve * pts[:, 0] ** 2 + 0.05 * np.hypot(*pts.T) * np.sin(5.0 * np.hypot(*pts.T) + ph[1]) + 0.045 * (pts ** 2).sum(1) * np.sin(6.0 * np.arctan2(*pts.T) + ph[0])
        path = origin + size * (pts[:, :1] * xa + pts[:, 1:] * za + off[:, None] * ya)
        up = np.clip(path[:, 2] / top, 0.0, 1.0)
        s.stem(path, np.array([wa, wb]) * size * 0.95, 4, lambda u, l: np.stack([np.full_like(u, (kind + FAN_BARK + 0.004) * 0.5), 0.2 + l * 2.0], -1),
               np.stack([0.55 * up ** 1.2, up], -1), np.full((2, 3), shade * 0.9), tip=False)


def build_sea_fan(v):
    """A colony: a large fan and a smaller one beside it, out of the same foot."""
    rng = np.random.default_rng(1800 + v)
    s = Shape()
    main = 0.70 if v == 0 else 0.76
    top = main * 0.92
    root = np.array([0.0, 0.0, 0.055])
    bark = lambda u, l: np.stack([np.full_like(u, (FAN_BARK + 0.004) * 0.5), 0.1 + l * 2.0], -1)
    # the foot, spread over the rock
    a = TAU * np.arange(13) / 12.0
    a[-1] = 0.0
    wide = 1.0 + 0.22 * np.sin(3.0 * a + v) + 0.12 * np.sin(5.0 * a + 2.0)
    rows = np.array([[0.060, -0.012], [0.040, 0.004], [0.020, 0.018], [0.0125, 0.045], [0.0105, 0.075]])
    p = np.stack([rows[:, :1] * np.cos(a) * np.where(rows[:, :1] > 0.03, wide, 1.0), rows[:, :1] * np.sin(a) * np.where(rows[:, :1] > 0.03, wide, 1.0),
                  np.repeat(rows[:, 1:], 13, 1)], -1)
    s.grid(p, bark(np.zeros((5, 13)), 0.05 * a + rows[:, 1:]), (0.0, 0.0), (0.7, 0.7, 0.7))
    fans = [(v, main, 0.0, 0.0, 1.0), (1 - v, main * 0.52, 0.38, 0.20, 0.95) if v == 0 else (1 - v, main * 0.44, -0.45, 0.24, 0.95)]
    for kind, size, yaw, lean, shade in fans:
        xa = np.array([math.cos(yaw), math.sin(yaw), 0.0])
        n0 = np.array([-math.sin(yaw), math.cos(yaw), 0.0])
        fan_blade(s, rng, kind, (root, xa, n0 * math.cos(lean) - UP * math.sin(lean), UP * math.cos(lean) + n0 * math.sin(lean)),
                  size, rng.uniform(0.15, 0.32) * (1.0 if yaw >= 0.0 else -1.0), top, shade)
    s.export("sea_fan_%d" % v)


# ==============================================================================
# 3. CODIUM
# ==============================================================================
def codium_texture():
    """Codium: dark green velvet, packed with tiny round utricles."""
    R = 256
    n1, n2 = mr.tile_fbm(R, 4, 3, 1821), mr.tile_fbm(R, 40, 2, 1823)
    f1, _e = mr.tile_worley(R, 34, 1827)
    dot = np.clip(1.0 - f1 * 1.15, 0.0, 1.0)
    alb = (np.array([0.235, 0.285, 0.15])[None, None, :] * (1.0 - dot[..., None]) + np.array([0.33, 0.39, 0.21])[None, None, :] * dot[..., None])
    alb = alb * (0.80 + 0.36 * n1[..., None]) * (0.88 + 0.24 * n2[..., None])
    mr.save_pbr_set("codium", alb, 0.6 * dot + 0.3 * n2, 0.82 + 0.10 * (1.0 - dot), 0.84 + 0.16 * dot, nrm_strength=1.3)


def build_codium(v):
    """A bush of velvet fingers that fork in two again and again, all as thick, with round ends."""
    rng = np.random.default_rng(6500 + v * 53)
    s = Shape()
    top = 0.30 if v == 0 else 0.25
    n_axes = 6

    def shade(z):
        t = np.clip(np.asarray(z) / top, 0.0, 1.0)
        return mix((0.24, 0.25, 0.22), (1.0, 0.98, 0.90), t ** 0.8), np.stack([0.5 * t ** 1.5, t], -1)

    def uv(u, l, z0=0.0):
        return np.stack([u, z0 + l * 13.0], -1)

    def grow(p, d, level, r):
        seg = top / 3.3 * rng.uniform(0.8, 1.15) * (1.0, 0.9, 0.78, 0.7)[level]
        d1 = unit(d + UP * 0.30 + np.array([p[0], p[1], 0.0]) * 1.3)
        last = level == 3 or (level == 2 and rng.uniform() < 0.25)
        path = bend(p, d, d1, seg, 2)
        rgb, flex = shade(path[:, 2])
        s.stem(path, np.array([r, r * 0.94, r * (0.98 if last else 0.92)]), 6 if level < 2 else 5,
               lambda u, l: uv(u, l, p[2] * 13.0), flex, rgb, tip=last, steps=1)
        if last:
            return
        side = unit(np.cross(d1, rng.normal(size=3)))
        for k in (1.0, -1.0):
            grow(path[-1] - d1 * r * 0.35, unit(d1 + side * k * rng.uniform(0.38, 0.58)), level + 1, r * 0.95)

    for i in range(n_axes):
        a = i * TAU / n_axes + rng.uniform(-0.3, 0.3)
        out = np.array([math.cos(a), math.sin(a), 0.0])
        grow(out * 0.022 - UP * 0.03, unit(UP + out * rng.uniform(0.35, 1.05)), 0, rng.uniform(0.0085, 0.0105))
    s.export("codium_%d" % v)



# ==============================================================================
# 4. TUBE SPONGES (Aplysina)
# ==============================================================================
def sponge_tube_texture():
    """The skin of a tube: ridges and knobs that run into each other like wax, with pores between."""
    R = 512
    warp = mr.tile_fbm(R, 4, 3, 3101)
    a, b = mr.tile_fbm(R, 9, 3, 3103), mr.tile_fbm(R, 26, 3, 3107)
    f1, _ = mr.tile_worley(R, 17, 3109)
    g1, _ = mr.tile_worley(R, 60, 3113)
    ridge = 1.0 - np.abs(2.0 * np.clip(a + 0.5 * (warp - 0.5), 0, 1) - 1.0)
    knob = np.clip(1.0 - f1 * 1.1, 0.0, 1.0)
    pore = np.clip(1.0 - g1 * 4.0, 0.0, 1.0) * smooth(0.80, 0.55, ridge)
    h = 0.75 * ridge ** 1.6 + 0.28 * knob + 0.16 * b - 0.12 * pore
    low, high = np.percentile(h, 4), np.percentile(h, 97)
    t = np.clip((h - low) / (high - low), 0.0, 1.0)
    alb = mix((0.86, 0.77, 0.67), (0.95, 0.89, 0.78), smooth(0.0, 1.0, t)) * (0.86 + 0.22 * warp)[..., None]
    alb = mix(alb, (0.60, 0.48, 0.40), pore * 0.35)
    mr.save_pbr_set("sponge_tube", np.clip(alb, 0, 1), h, 0.92 - 0.08 * t, 0.80 + 0.20 * smooth(0.0, 0.6, t), nrm_strength=5.0)


def build_sponge(v):
    """A cluster of tubes from one foot, each with its open mouth."""
    rng = np.random.default_rng(3200 + v * 7)
    s = Shape()
    tall = [0.92, 0.70, 0.62, 0.40, 0.27, 0.18] if v == 0 else [0.84, 0.78, 0.52, 0.45, 0.30, 0.22, 0.14]
    wide = [0.100, 0.082, 0.078, 0.070, 0.060, 0.052] if v == 0 else [0.092, 0.085, 0.074, 0.070, 0.062, 0.055, 0.046]
    for k, (H, R) in enumerate(zip(tall, wide)):
        a = k * 2.399963 + rng.uniform(-0.25, 0.25)
        off = 0.0 if k == 0 else (0.135 + 0.028 * k) * (0.92 if v else 1.0)
        out = np.array([math.cos(a), math.sin(a), 0.0])
        lean = rng.uniform(0.05, 0.16) if k == 0 else rng.uniform(0.18, 0.42)
        n_u = 13 if k < 3 else 10
        n_l = max(4, int(H / 0.054))
        path = bend(out * off - UP * 0.07, unit(UP + out * lean * 1.6), unit(UP + out * lean * 0.3 + rng.normal(size=3) * 0.06), H + 0.07, n_l)
        t = np.linspace(0.0, 1.0, n_l + 1)
        prof = R * (0.80 + 0.30 * np.sin(math.pi * np.clip(t * 0.95, 0, 1)) ** 0.8 + 0.30 * np.exp(-t * H / 0.05)) * (1.0 - 0.16 * smooth(0.86, 1.0, t))
        p = tube(path, prof, n_u)
        # the ridges and knobs that make its outline
        q = p * np.array([1.0, 1.0, 0.62])
        n1 = 1.0 - np.abs(2.0 * fbm3(q, 11.0, 3301 + k, 2) - 1.0)
        n2 = noise3(q, 26.0, 3401 + k)
        push = (0.17 * (n1 - 0.62) + 0.13 * (n2 - 0.5)) * (1.0 - 0.75 * smooth(0.93, 1.0, t))[:, None]
        p = p + (p - path[:, None]) * push[..., None] * 2.1
        p[:, -1] = p[:, 0]
        u = np.repeat((np.arange(n_u + 1) / n_u * 2.0)[None], n_l + 1, 0)
        along = np.repeat((t * H * 2.6)[:, None], n_u + 1, 1) + k * 0.37
        shade = (0.42 + 0.58 * smooth(0.0, 0.35, t))[:, None] * (0.86 + 0.5 * push)
        s.grid(p, np.stack([u, along], -1), (0.0, 0.0), shade[..., None] * np.array([1.0, 0.98, 0.95]))
        # its mouth: a smooth pale lip that turns in, and the dark inside
        c, d = path[-1], unit(path[-1] - path[-2])
        rows = [(1.0, 0.0, 1.0), (0.93, 0.13, 1.15), (0.80, 0.17, 1.25), (0.68, 0.06, 0.85), (0.60, -0.45, 0.24), (0.50, -1.5, 0.05)]
        ring = (p[-1] - c)
        q = np.array([c + ring * f + d * prof[-1] * z for f, z, _s in rows])
        col = np.array([r[2] for r in rows])[:, None, None] * np.array([1.0, 0.95, 0.82]) * 0.80
        vv = along[-1, 0] + np.array([0.0, 0.03, 0.05, 0.08, 0.16, 0.3])
        i = s.grid(q, np.stack([np.repeat(u[:1], 6, 0), np.repeat(vv[:, None], n_u + 1, 1)], -1), (0.0, 0.0), col)
        s.cap(i[-1], c - d * prof[-1] * 1.7, (1.0, vv[-1] + 0.1), (0.0, 0.0), (0.02, 0.02, 0.02))
    s.export("sponge_%d" % v)


# ==============================================================================
# 5. ENCRUSTING SPONGES
# ==============================================================================
CRUST_SPAN = 0.72        # metres of rock each half of the texture covers


class Crust:
    """A sheet over the rock: its outline, its relief and its vents, the same for the model and
    for its drawing."""

    def __init__(self, v):
        rng = np.random.default_rng(23000 + v * 79)
        self.v, self.R = v, 0.205 if v == 0 else 0.262
        self.waves = [(k, rng.uniform(0.6, 1.0) * w, rng.uniform(0.0, TAU)) for k, w in ((2, 0.13), (3, 0.11), (5, 0.075), (8, 0.05), (13, 0.034), (21, 0.02))]
        self.vents = []
        while len(self.vents) < (4 if v == 0 else 6):
            a, f = rng.uniform(0.0, TAU), math.sqrt(rng.uniform(0.0, 0.42))
            r = float(self.rim(a)) * f
            q = (r * math.cos(a), r * math.sin(a), rng.uniform(0.0075, 0.0115))
            if all(math.hypot(q[0] - o[0], q[1] - o[1]) > 0.095 for o in self.vents):
                self.vents.append(q)

    def rim(self, phi):
        return self.R * (1.0 + sum(w * np.sin(k * phi + p) for k, w, p in self.waves))

    def height(self, x, y):
        f = np.hypot(x, y) / self.rim(np.arctan2(y, x))
        q = np.stack([x, y, np.zeros_like(x)], -1)
        lump = fbm3(q, 15.0, 23100 + self.v, 2)
        z = 0.024 * np.maximum(0.0, 1.0 - np.clip(f, 0, 1) ** 3.0) ** 0.5 * (0.45 + 1.25 * lump)
        for vx, vy, _r in self.vents:                        # the skin rises towards each vent
            z = z + 0.010 * np.exp(-((x - vx) ** 2 + (y - vy) ** 2) / 0.022 ** 2)
        return z

    def drape(self, x, y):
        return (x * x + y * y) / (2.0 * mr.CRUST_BEND)


def sponge_crust_texture():
    N = 512
    alb, hgt, rough, ao = [np.zeros((N, 2 * N) + sh) for sh in ((3,), (), (), ())]
    fine, mid = mr.tile_fbm(N, 70, 2, 23201), mr.tile_fbm(N, 10, 4, 23203)
    g1, _ = mr.tile_worley(N, 86, 23207)
    for v in (0, 1):
        c = Crust(v)
        yy, xx = np.mgrid[0:N, 0:N]
        x, y = ((xx + 0.5) / N - 0.5) * CRUST_SPAN, (0.5 - (yy + 0.5) / N) * CRUST_SPAN
        f = np.hypot(x, y) / c.rim(np.arctan2(y, x))
        h = 9.0 * c.height(x, y) + 0.030 * fine + 0.05 * mid
        vein = np.zeros((N, N))
        for k, (vx, vy, _r) in enumerate(c.vents):
            # the canals under the skin that meet at a vent, forking as they go away from it
            dx, dy = x - vx, y - vy
            r, a = np.hypot(dx, dy), np.arctan2(dy, dx)
            wob = a + 2.4 * (mid - 0.5) * smooth(0.0, 0.06, r)
            star = np.abs(np.sin(wob * 3.5 + k)) * np.minimum(1.0, np.abs(np.sin(wob * 7.0 + 0.6 + k)) * 1.2 + smooth(0.045, 0.02, r))
            vein = np.maximum(vein, smooth(0.30, 0.05, star) * smooth(0.012, 0.022, r) * smooth(0.10, 0.03, r))
        pore = np.clip(1.0 - g1 * 5.0, 0.0, 1.0) * smooth(0.25, 0.0, vein)
        s = np.s_[:, v * N:(v + 1) * N]
        base = 0.80 + 0.26 * (mid - 0.5) + 0.12 * (fine - 0.5)
        base = base * (1.0 - 0.16 * smooth(0.80, 1.0, f)) + 0.12 * vein - 0.22 * pore
        alb[s] = np.clip(base, 0, 1)[..., None] * np.array([1.0, 0.97, 0.93])
        hgt[s] = h + 0.055 * vein - 0.045 * pore
        rough[s] = 0.80 - 0.18 * vein
        ao[s] = np.clip(0.75 + 0.25 * mid - 0.35 * pore, 0, 1)
    mr.save_pbr_set("sponge_crust", alb, hgt, rough, ao, nrm_strength=9.0)


def build_encrusting_sponge(v):
    c, s = Crust(v), Shape()
    f = np.array([0.0, 0.16, 0.32, 0.47, 0.60, 0.72, 0.82, 0.90, 0.96, 1.0])[:, None]
    n = 44
    phi = TAU * np.arange(n + 1) / n
    r = f * c.rim(phi)
    r[:, -1] = r[:, 0]
    x, y = r * np.cos(phi), r * np.sin(phi)
    x[:, -1], y[:, -1] = x[:, 0], y[:, 0]
    z = c.height(x, y) - c.drape(x, y) - 0.005 * f ** 8

    def uv(x, y):
        return np.stack([(c.v + 0.5 + x / CRUST_SPAN) * 0.5, 0.5 - y / CRUST_SPAN], -1)

    col = np.repeat((1.0 - 0.18 * smooth(0.85, 1.0, f))[..., None], n + 1, 1) * np.ones(3)
    s.grid(np.stack([x, y, z], -1)[::-1], uv(x, y)[::-1], (0.0, 0.0), col[::-1])
    a = TAU * np.arange(11) / 10.0
    a[-1] = 0.0
    for vx, vy, ro in c.vents:                               # its vents: little chimneys with a thin edge
        z0 = float(c.height(np.array(vx), np.array(vy)) - c.drape(vx, vy))
        rows = [(1.75, -0.004, 1.0), (1.25, 0.0025, 1.03), (0.98, 0.0075, 1.10), (0.78, 0.0076, 0.9), (0.62, 0.001, 0.25), (0.45, -0.008, 0.05)]
        px, py = [at + np.array([q[0] for q in rows])[:, None] * fn(a) * ro for at, fn in ((vx, np.cos), (vy, np.sin))]
        px[:, -1], py[:, -1] = px[:, 0], py[:, 0]
        pz = np.repeat(np.array([[z0 + q[1]] for q in rows]), 11, 1)
        i = s.grid(np.stack([px, py, pz], -1), uv(px, py), (0.0, 0.0), np.array([q[2] for q in rows])[:, None, None] * np.ones(3))
        s.cap(i[-1], (vx, vy, z0 - 0.009), uv(np.array(vx), np.array(vy)), (0.0, 0.0), (0.02, 0.02, 0.02))
    s.export("encrusting_sponge_%d" % v)


# ==============================================================================
# 6. ANEMONES
# ==============================================================================
def anemone_texture():
    """Down the texture: a tentacle from its foot to its tip (0 .. 0.60), the disc from the mouth
    to its edge (0.64 .. 0.80) and the column, with its rows of warts (0.84 .. 1)."""
    R = 512
    v, u = np.mgrid[0:R, 0:R] / float(R)
    big, mid, fine = mr.tile_fbm(R, 4, 3, 607), mr.tile_fbm(R, 16, 3, 611), mr.tile_fbm(R, 64, 2, 613)
    t = np.clip(v / 0.60, 0.0, 1.0)
    alb = mix((0.38, 0.33, 0.24), (0.60, 0.54, 0.41), smooth(0.0, 0.6, t))
    band = smooth(0.40, 0.70, mr.tile_fbm(R, 9, 2, 617)) * smooth(0.10, 0.3, t)
    alb = mix(alb, (0.80, 0.76, 0.64), band * 0.40)
    line = np.exp(-((u - 0.5) / 0.055) ** 2)
    alb = mix(alb, (0.32, 0.27, 0.20), line * 0.55 * (1.0 - 0.7 * smooth(0.5, 0.9, t)))
    alb = mix(alb, (0.62, 0.36, 0.52), smooth(0.78, 0.97, t) * 0.80)
    h = 0.10 * band + 0.12 * fine
    d = np.clip((v - 0.64) / 0.16, 0.0, 1.0)
    ray = np.sin(u * TAU * 24.0 + 1.2 * (mid - 0.5)) * 0.5 + 0.5
    disc = mix(mix((0.58, 0.48, 0.33), (0.40, 0.36, 0.26), d), (0.74, 0.69, 0.55), smooth(0.55, 0.9, ray) * 0.40)
    disc = mix(disc, (0.70, 0.36, 0.42), smooth(0.20, 0.05, d) * 0.85)
    on = (v > 0.62) & (v < 0.82)
    alb, h = np.where(on[..., None], disc, alb), np.where(on, 0.3 * ray, h)
    col = v >= 0.82
    wart = np.clip(1.0 - mr.tile_worley(R, 34, 619)[0] * 2.0, 0.0, 1.0)
    alb = np.where(col[..., None], mix(np.array([0.42, 0.31, 0.23]) * (0.8 + 0.4 * mid[..., None]), (0.60, 0.50, 0.38), wart), alb)
    h = np.where(col, wart * 0.8, h)
    alb = alb * (0.88 + 0.24 * mid)[..., None]
    mr.save_pbr_set("anemone", np.clip(alb, 0, 1), h, 0.36 + 0.2 * mid, np.clip(0.55 + 0.45 * smooth(0.0, 0.3, t) + on, 0, 1), nrm_strength=4.0)


def build_anemone(v):
    """A short column, a disc with its mouth, and rings of tentacles, the inner ones upright and
    the outer ones over the rock: short and stout on one, long and thin on the other."""
    rng = np.random.default_rng(6300 + v)
    s = Shape()
    n = 16
    a = TAU * np.arange(n + 1) / n
    a[-1] = 0.0

    def ringed(rows, v0, v1, laps, shade, glow):
        rows = np.array(rows)
        p = np.stack([rows[:, :1] * np.cos(a), rows[:, :1] * np.sin(a), np.repeat(rows[:, 1:2], n + 1, 1)], -1)
        t = np.linspace(v0, v1, len(rows))[:, None] * np.ones(n + 1)
        return s.grid(p, np.stack([np.arange(n + 1) / n * laps * np.ones((len(rows), 1)), t], -1), (0.0, 0.0),
                      np.asarray(shade)[:, None, None] * np.ones(3), np.asarray(glow)[:, None] * np.ones(n + 1))

    ringed([(0.104, -0.03), (0.095, 0.002), (0.088, 0.024), (0.096, 0.050), (0.106, 0.060)], 0.99, 0.85, 2.0, [0.25, 0.4, 0.5, 0.5, 0.42], [0.0] * 5)
    i = ringed([(0.106, 0.060), (0.075, 0.056), (0.045, 0.061), (0.020, 0.069), (0.010, 0.065), (0.006, 0.050)], 0.79, 0.65, 1.0,
               [0.5, 0.7, 0.9, 0.95, 0.4, 0.06], [0.1, 0.25, 0.5, 0.6, 0.2, 0.0])
    s.cap(i[-1], (0.0, 0.0, 0.046), (0.5, 0.65), (0.0, 0.0), (0.03, 0.02, 0.02))
    # (how many, how far out, how far they lean, length, radius) of each ring
    rings = ([(7, 0.056, 0.45, 0.070, 0.0112), (11, 0.072, 0.85, 0.085, 0.0115), (15, 0.088, 1.25, 0.095, 0.0108), (19, 0.102, 1.65, 0.095, 0.0096)] if v == 0 else
             [(6, 0.050, 0.35, 0.150, 0.0072), (10, 0.068, 0.70, 0.175, 0.0074), (15, 0.086, 1.10, 0.190, 0.0072), (20, 0.102, 1.50, 0.185, 0.0066)])
    m = 3 if v == 0 else 4
    for ring, (count, r0, tilt, length, thick) in enumerate(rings):
        for k in range(count):
            h = TAU * (k + 0.5 * (ring % 2)) / count + rng.uniform(-0.13, 0.13)
            out = np.array([math.cos(h), math.sin(h), 0.0])
            side = np.array([-math.sin(h), math.cos(h), 0.0])
            q = tilt + rng.uniform(-0.22, 0.22)
            d0 = UP * math.cos(q * 0.7) + out * math.sin(q * 0.7) + side * rng.uniform(-0.25, 0.25)
            q1 = q + rng.uniform(-0.5, 0.7)
            bow = rng.uniform(-0.6, 0.6) * (1.0 if v == 0 else 1.9)
            d1 = unit(UP * math.cos(q1) + out * math.sin(q1) + side * bow)
            path = bend(out * r0 + UP * 0.054, d0, d1, length * rng.uniform(0.75, 1.2), m)
            path[:, 2] = np.maximum(path[:, 2], 0.004 + thick)
            t = np.linspace(0.0, 1.0, m + 1)
            shade = (0.30 + 0.62 * smooth(0.0, 0.6, t)) * rng.uniform(0.82, 1.0)
            lap, L = rng.uniform(), float(np.linalg.norm(np.diff(path, axis=0), axis=1).sum())
            s.stem(path, thick * (np.array([1.0, 1.05, 0.84, 0.42]) if v == 0 else np.array([1.0, 0.98, 0.88, 0.74, 0.55])), 5 - v,
                   lambda u, l, L=L, lap=lap: np.stack([u + lap, 0.01 + 0.575 * np.clip(l / L, 0, 1)], -1),
                   np.stack([0.42 * t ** 1.4, 0.2 + 0.8 * t], -1), shade[:, None] * np.ones(3), steps=1, glow=0.45)
    s.export("anemone_%d" % v)


# ==============================================================================
# 7. SEA STARS: Nidorellia armata (0) and Pentaceraster cumingi (1)
# ==============================================================================
class Star:
    """The outline, the relief and the spines of a star, the same for the model and its skin."""

    def __init__(self, v):
        rng = np.random.default_rng(31000 + v * 7)
        self.v = v
        self.arm, self.inner, self.high, self.sharp = (0.094, 0.057, 0.034, 1.55) if v == 0 else (0.128, 0.050, 0.037, 2.15)
        self.long = 1.0 + rng.uniform(-0.06, 0.05, 5)
        self.turn = rng.uniform(-0.09, 0.09, 5)
        self.spines = []                                     # x, y, radius, height, how dark or bright
        r0 = (0.0052, 0.0088) if v == 0 else (0.0046, 0.0050)

        def add(arm, along, side, size):
            r = along * self.arm * self.long[arm]
            a = arm * TAU / 5.0 + self.turn[arm] * (r / self.arm) ** 2 + side / max(r, 0.01)
            self.spines.append((r * math.cos(a), r * math.sin(a), r0[0] * size, r0[1] * size * rng.uniform(0.85, 1.2)))

        for arm in range(5):
            for along in ((0.20, 0.33, 0.46, 0.59, 0.71, 0.82, 0.92) if v == 0 else (0.17, 0.30, 0.42, 0.54, 0.65, 0.76, 0.86, 0.95)):
                add(arm, along, rng.uniform(-0.001, 0.001), (1.15 - 0.45 * along) * rng.uniform(0.9, 1.1))
            for k in (-1.0, 1.0):
                for along, off, size in (((0.42, 0.018, 0.72), (0.60, 0.014, 0.62), (0.76, 0.012, 0.55), (0.56, 0.030, 0.55), (0.90, 0.010, 0.5)) if v == 0
                                         else ((0.36, 0.013, 0.8), (0.50, 0.013, 0.72), (0.64, 0.012, 0.66), (0.78, 0.010, 0.6), (0.44, 0.027, 0.7), (0.58, 0.022, 0.6))):
                    add(arm, along, k * off * rng.uniform(0.85, 1.15), size * rng.uniform(0.85, 1.15))
        self.spines.append((0.0, 0.0, r0[0], r0[1]))

    def heading(self, x, y):
        """Which arm a place belongs to and how far from its axis it is (0, 1 between two arms)."""
        r, a = np.hypot(x, y), np.arctan2(y, x) % TAU
        arm = np.round(a / (TAU / 5.0)).astype(int) % 5
        d = (a - arm * TAU / 5.0 - self.turn[arm] * (r / self.arm) ** 2 + math.pi) % TAU - math.pi
        return r, arm, np.clip(np.abs(d) / (TAU / 10.0), 0.0, 1.0)

    def rim(self, arm, u):
        return self.inner + (self.arm * self.long[arm] - self.inner) * np.cos(u * math.pi * 0.5) ** self.sharp

    def height(self, x, y):
        r, arm, u = self.heading(x, y)
        f = np.clip(r / self.rim(arm, u), 0.0, 1.0)
        ridge = 1.0 - 0.66 * np.clip(r / self.arm, 0, 1) ** 1.15
        return self.high * ridge * np.maximum(0.0, 1.0 - f ** 2.8) ** 0.55 * (1.0 - 0.14 * u * smooth(0.2, 0.7, r / self.inner))


def sea_star_texture():
    N = 512
    for v in (0, 1):
        st = Star(v)
        span = 2.12 * st.arm
        yy, xx = np.mgrid[0:N, 0:N]
        x, y = ((xx + 0.5) / N - 0.5) * span, (0.5 - (yy + 0.5) / N) * span
        r, arm, u = st.heading(x, y)
        f = r / st.rim(arm, u)
        out = np.clip(r / st.arm, 0.0, 1.0)
        big, mid, fine = mr.tile_fbm(N, 5, 4, 31101 + v), mr.tile_fbm(N, 20, 3, 31103 + v), mr.tile_fbm(N, 80, 2, 31107 + v)
        off = u * (TAU / 10.0) * r                           # metres from the axis of the arm
        near = np.full((N, N), 99.0)
        for sx, sy, sr, _h in st.spines:
            near = np.minimum(near, np.hypot(x - sx, y - sy) / sr)
        if v == 0:
            # cream and gold, with black bands down the arms and round the spines, and black tips
            f1, edge = mr.tile_worley(N, 46, 31111)
            c = mix((0.88, 0.76, 0.50), (0.76, 0.54, 0.27), smooth(0.30, 1.0, f + 0.6 * (big - 0.5)))
            c = c * (0.86 + 0.22 * mid + 0.16 * (1.0 - f1))[..., None]
            black = smooth(0.0046, 0.0022, off + 0.006 * (mid - 0.5)) * smooth(0.10, 0.20, out) * smooth(0.28, 0.42, mid + 0.3 * out)
            black = np.maximum(black, smooth(1.5, 0.95, near + 0.9 * (fine - 0.5)))
            black = np.maximum(black, smooth(0.86, 0.99, out + 0.22 * (mid - 0.5)))
            c = mix(c, (0.085, 0.055, 0.045), black * 0.94)
            h = 0.30 * (1.0 - f1) + 0.14 * fine + 0.25 * black
            rough = 0.72 - 0.12 * black
        else:
            # pale blue plates in a net of dark red skin, redder on the disc and at the tips
            f1, edge = mr.tile_worley(N, 30, 31113)
            plate = smooth(0.09, 0.22, edge + 0.10 * (fine - 0.5))
            c = mix((0.52, 0.57, 0.64), (0.40, 0.42, 0.51), big) * (0.86 + 0.28 * mid)[..., None]
            warm = np.clip(smooth(0.52, 0.10, out) * 0.75 + smooth(0.74, 0.96, out) * 0.95 + 0.5 * (big - 0.5), 0.0, 1.0)
            c = mix(c, np.array([0.74, 0.27, 0.16]) * (0.85 + 0.3 * mid[..., None]), warm * 0.80)
            c = mix(np.array([0.22, 0.055, 0.060]) * (0.8 + 0.5 * mid[..., None]), c, plate * smooth(1.7, 2.3, near))
            c = mix(c, (0.80, 0.27, 0.085), smooth(1.25, 0.9, near))
            h = 0.55 * plate * (1.0 - 0.5 * f1) + 0.10 * fine + 0.3 * smooth(1.6, 0.9, near)
            rough = 0.62 - 0.1 * plate
        mr.save_pbr_set("sea_star_%d" % v, np.clip(c, 0, 1), h, rough, np.clip(0.65 + 0.5 * h, 0, 1), nrm_strength=5.0)


def build_sea_star(v):
    st, s = Star(v), Shape()
    span = 2.12 * st.arm
    per = 12
    k = np.linspace(-1.0, 1.0, per + 1)[:-1]
    off = np.sign(k) * np.abs(k) ** 1.45                     # closer together along the arms
    u = np.concatenate([np.abs(off)] * 5)
    arm = np.repeat(np.arange(5), per)
    a0 = np.concatenate([(i + off * 0.5) * TAU / 5.0 for i in range(5)])
    u, arm, a0 = [np.concatenate([q, q[:1]]) for q in (u, arm, a0)]
    f = np.array([0.0, 0.24, 0.46, 0.66, 0.82, 0.93, 1.0, 0.93])[:, None]
    R = st.rim(arm, u)
    r = f * R
    a = a0 + st.turn[arm] * (r / st.arm) ** 2 * (1.0 - u)
    x, y = r * np.cos(a), r * np.sin(a)
    z = st.high * (1.0 - 0.66 * np.clip(r / st.arm, 0, 1) ** 1.15) * np.maximum(0.0, 1.0 - f ** 2.8) ** 0.55 * (1.0 - 0.14 * u * smooth(0.2, 0.7, r / st.inner))
    z[-1] = -0.005
    z[-2] = 0.002

    def uv(x, y):
        return np.stack([0.5 + x / span, 0.5 - y / span], -1)

    col = np.concatenate([np.ones(5), [0.85, 0.55, 0.25]])[:, None, None] * np.ones(3)
    s.grid(np.stack([x, y, z], -1)[::-1], uv(x, y)[::-1], (0.0, 0.0), col[::-1])
    n = 5
    b = TAU * np.arange(n + 1) / n
    b[-1] = 0.0
    e = 0.002
    for sx, sy, sr, sh in st.spines:
        z0 = float(st.height(np.array(sx), np.array(sy)))
        gx = float(st.height(np.array(sx + e), np.array(sy)) - st.height(np.array(sx - e), np.array(sy))) / (2 * e)
        gy = float(st.height(np.array(sx), np.array(sy + e)) - st.height(np.array(sx), np.array(sy - e))) / (2 * e)
        up = unit(np.array([-gx * 0.6, -gy * 0.6, 1.0]))
        ax = unit(np.cross(np.array([0.0, 1.0, 0.0]), up))
        ay = np.cross(up, ax)
        ring = np.cos(b)[:, None] * ax + np.sin(b)[:, None] * ay
        rows = [(1.05, -0.30), (0.62, 0.62)] if v == 0 else [(1.08, -0.35), (0.86, 0.66)]
        p0 = np.array([sx, sy, z0])
        p = np.array([p0 + ring * sr * q + up * sh * h for q, h in rows])
        i = s.grid(p, uv(np.full((2, n + 1), sx) + ring[:, 0] * sr * 0.4, np.full((2, n + 1), sy) + ring[:, 1] * sr * 0.4), (0.0, 0.0),
                   np.array([0.75, 1.08])[:, None, None] * np.ones(3))
        s.cap(i[-1], p0 + up * sh, uv(np.array(sx), np.array(sy)), (0.0, 0.0), (1.0, 1.0, 1.0))
    s.export("sea_star_%d" % v)


# ==============================================================================
# 8. THE SEA CUCUMBER, Isostichopus fuscus
# ==============================================================================
def cucumber_warts():
    """Its papillae: (along the body 0..1, round it 0..1 from the belly, size)."""
    rng = np.random.default_rng(32000)
    out = []
    for side in (0.205, 0.795):                              # a fringe down each flank
        for k in range(17):
            out.append((0.05 + 0.90 * (k + rng.uniform(0.2, 0.8)) / 17.0, side + rng.uniform(-0.015, 0.015), rng.uniform(0.9, 1.35)))
    tries = 0
    while len(out) < 96 and tries < 6000:
        tries += 1
        q = (rng.uniform(0.06, 0.94), rng.uniform(0.27, 0.73), rng.uniform(0.5, 0.85))
        if all(math.hypot((q[0] - o[0]) * 2.0, q[1] - o[1]) > 0.066 for o in out):
            out.append(q)
    return out


def sea_cucumber_texture():
    N = 512
    v, u = np.mgrid[0:N, 0:N] / float(N)                    # v along the body, u round it
    big, mid, fine = mr.tile_fbm(N, 5, 4, 32101), mr.tile_fbm(N, 18, 4, 32103), mr.tile_fbm(N, 72, 2, 32107)
    fold = np.sin((v * 34.0 + 2.2 * (big - 0.5) + 0.8 * (mid - 0.5)) * TAU) * 0.5 + 0.5
    c = mix((0.46, 0.35, 0.26), (0.72, 0.60, 0.47), np.clip(0.55 * big + 0.6 * mid - 0.1, 0, 1))
    c = mix(c, (0.26, 0.17, 0.12), smooth(0.62, 0.78, mid) * 0.7)
    c = c * (0.93 + 0.07 * fold + 0.20 * (fine - 0.5))[..., None]
    near = np.full((N, N), 99.0)
    for t, a, size in cucumber_warts():
        near = np.minimum(near, np.hypot((v - t) * 0.26, ((u - a + 0.5) % 1.0 - 0.5) * 0.17) / (0.0045 * size))
    halo = smooth(2.3, 1.1, near + 0.8 * (fine - 0.5))
    c = mix(c, (0.82, 0.54, 0.25), halo * 0.75)
    belly = smooth(0.13, 0.06, np.minimum(u, 1.0 - u))
    c = mix(c, (0.78, 0.60, 0.46), belly * 0.7)
    h = 0.34 * fold + 0.30 * mid + 0.12 * fine + 0.4 * halo
    mr.save_pbr_set("sea_cucumber", np.clip(c, 0, 1), h, 0.52 + 0.2 * mid, np.clip(0.6 + 0.4 * fold, 0, 1), nrm_strength=4.0)


def build_sea_cucumber(v):
    rng = np.random.default_rng(32200 + v)
    s = Shape()
    L, W, H = (0.255, 0.038, 0.050) if v == 0 else (0.215, 0.042, 0.056)
    tint = np.array([0.92, 0.72, 0.58]) if v == 0 else np.array([0.80, 0.88, 0.70])
    n_l, n_u = 18, 22
    t = 0.5 - 0.5 * np.cos(np.linspace(0.02, 0.98, n_l + 1) * math.pi)
    ph = rng.uniform(0.0, TAU)

    def place(t, a, lift=0.0):
        """A point of the skin: t along the body, a round it from the belly (fractions)."""
        t, a = np.asarray(t, float), np.asarray(a, float)
        fat = np.maximum(1.0 - np.abs(2.0 * t - 1.0) ** 2.7, 0.0) ** 0.5 * (1.0 + 0.05 * np.sin(t * 15.0 + ph)) * (0.92 + 0.12 * t)
        q = (a - 0.25) * TAU
        y = np.cos(q) * (W + lift) * fat
        z = np.sin(q)
        z = np.where(z < 0.0, z * 0.30, z * (1.0 + 0.10 * np.sin(t * 9.0 + ph))) * (H + lift) * fat
        x = (t - 0.5) * L
        side = 0.030 * np.sin(t * 3.4 + ph) * (1.0 if v == 0 else -1.4)
        return np.stack([x, y + side, z + 0.30 * H * fat - 0.006], -1)

    a = np.arange(n_u + 1) / n_u
    tt, aa = np.repeat(t[:, None], n_u + 1, 1), np.repeat(a[None], n_l + 1, 0)
    p = place(tt, aa)
    p[:, -1] = p[:, 0]
    under = smooth(0.10, 0.24, np.minimum(aa, 1.0 - aa))
    col = (0.30 + 0.70 * under)[..., None] * tint
    i = s.grid(p, np.stack([aa, tt], -1), (0.0, 0.0), col)
    s.cap(i[-1], p[-1].mean(0) + np.array([0.004, 0.0, 0.0]), (0.5, 0.995), (0.0, 0.0), tint * 0.5)
    s.cap(i[0][::-1], p[0].mean(0) - np.array([0.004, 0.0, 0.0]), (0.5, 0.005), (0.0, 0.0), tint * 0.5)
    n = 5
    b = TAU * np.arange(n + 1) / n
    b[-1] = 0.0
    for t0, a0, size in cucumber_warts():
        c0, up = place(t0, a0), None
        up = unit(place(t0, a0, 0.01) - c0)
        ax = unit(np.cross(np.array([0.0, 0.31, 0.95]), up))
        ay = np.cross(up, ax)
        ring = np.cos(b)[:, None] * ax + np.sin(b)[:, None] * ay
        r, h = 0.0045 * size, 0.0062 * size * rng.uniform(0.7, 1.35)
        q = np.array([c0 + ring * r * 1.25 - up * h * 0.25, c0 + ring * r * 0.70 + up * h * 0.62])
        i = s.grid(q, np.stack([np.full((2, n + 1), a0), np.full((2, n + 1), t0)], -1), (0.0, 0.0), np.array([[0.75], [0.95]])[:, None] * np.array([1.0, 0.94, 0.84]))
        s.cap(i[-1], c0 + up * h, (a0, t0), (0.0, 0.0), (1.0, 0.94, 0.82))
    s.export("sea_cucumber_%d" % v)


# ==============================================================================
# 9. THE SEA PALM, Eisenia galapagensis
# ==============================================================================
def eisenia_texture():
    """A blade from its foot to its tip in the left four fifths, wrinkled along, and the bark of
    the stipe in a strip at the right."""
    R = 512
    v, u = np.mgrid[0:R, 0:R] / float(R)
    x = u / 0.80
    big, mid, fine = mr.tile_fbm(R, 4, 4, 7101), mr.tile_fbm(R, 14, 3, 7103), mr.tile_fbm(R, 56, 2, 7107)
    # wrinkles drawn out along the blade
    rows = (np.arange(R) * 0.28).astype(int) % R
    long_ = mr.tile_fbm(R, 26, 3, 7109)[rows]
    f1 = mr.tile_worley(R, 17, 7111)[0][(np.arange(R) * 0.42).astype(int) % R]
    bump = 0.6 * (1.0 - f1) + 0.6 * long_
    c = mix((0.30, 0.215, 0.080), (0.50, 0.385, 0.165), np.clip(0.55 * bump + 0.9 * (big - 0.5) + 0.12, 0, 1))
    edge = np.abs(x - 0.5) * 2.0
    c = mix(c, (0.60, 0.47, 0.21), smooth(0.80, 0.98, edge) * 0.45)
    c = mix(c, (0.20, 0.13, 0.06), smooth(0.14, 0.0, np.abs(x - 0.5)) * smooth(0.55, 0.0, v) * 0.55)
    c = mix(c, (0.62, 0.52, 0.36), smooth(0.66, 0.76, mid) * smooth(0.45, 0.6, fine) * 0.55)          # what grows on it
    c = c * (0.86 + 0.22 * fine)[..., None]
    bark = u > 0.82
    line = mr.tile_fbm(R, 40, 2, 7113)[(np.arange(R) * 0.12).astype(int) % R]
    c = np.where(bark[..., None], mix((0.16, 0.095, 0.045), (0.36, 0.23, 0.11), np.clip(1.3 * line - 0.15, 0, 1)), c)
    h = np.where(bark, 0.5 * line + 0.2 * fine, 0.75 * bump + 0.08 * fine)
    mr.save_pbr_set("eisenia", np.clip(c, 0, 1), h, np.where(bark, 0.62, 0.44 + 0.2 * mid), np.clip(0.55 + 0.5 * bump, 0, 1), nrm_strength=5.0)


def eisenia_blade(s, rng, foot, d0, d1, L, W, top, shade):
    """A long narrow blade with teeth along both edges, that ripples and hangs with the swell."""
    n = 9
    path = bend(foot, d0, d1, L, n)
    t = np.linspace(0.0, 1.0, n + 1)
    tan, _u, _v = frames(path)
    side = unit(np.cross(tan, UP + np.array([0.01, 0.0, 0.0])))
    twist = rng.uniform(-0.8, 0.8) * t + rng.uniform(-0.35, 0.35)
    nrm = np.cross(side, tan)
    side = side * np.cos(twist)[:, None] + nrm * np.sin(twist)[:, None]
    nrm = np.cross(side, tan)
    w = W * np.sin(math.pi * np.clip(0.05 + 0.93 * t ** 0.72, 0, 1)) ** 0.65
    teeth = np.where(np.arange(n + 1) % 2 == 1, 1.12, 0.90)
    teeth[0] = 1.0
    ph = rng.uniform(0.0, TAU, 2)
    p = np.empty((n + 1, 3, 3))
    for j, k in enumerate((-1.0, 0.0, 1.0)):
        wave = 0.20 * W * np.sin(t * 17.0 + ph[0] + 2.4 * k) * smooth(0.0, 0.3, t) if k else 0.10 * W * np.sin(t * 11.0 + ph[1])
        p[:, j] = path + side * (k * w * teeth if k else np.zeros(n + 1))[:, None] + nrm * wave[:, None]
    up = np.clip(p[..., 2] / top, 0.0, 1.0)
    uv = np.stack([np.repeat(np.array([[0.012, 0.40, 0.788]]), n + 1, 0), np.repeat((0.01 + 0.98 * t)[:, None], 3, 1)], -1)
    dim = shade * (0.42 + 0.58 * smooth(0.0, 0.4, t))
    s.grid(p, uv, np.stack([0.05 * up + 0.85 * np.repeat((t ** 1.3)[:, None], 3, 1), up], -1), dim[:, None, None] * np.ones(3))


def eisenia_plant(s, rng, foot, tall, count, L):
    top = tall + L * 0.55
    lean = unit(UP + np.array([rng.uniform(-0.16, 0.16), rng.uniform(-0.16, 0.16), 0.0]))
    path = bend(foot - UP * 0.05, lean, unit(lean + np.array([rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 0.0])), tall + 0.05, 5)
    up = np.clip(path[:, 2] / top, 0.0, 1.0)

    def bark(u, l):
        return np.stack([0.84 + 0.145 * np.abs(2.0 * u - 1.0), l * 2.2], -1)

    r = tall * np.array([0.034, 0.024, 0.020, 0.019, 0.020, 0.022])
    s.stem(path, r, 7, bark, np.stack([0.05 * up, up], -1), np.linspace(0.6, 0.95, 6)[:, None] * np.ones(3), tip=False)
    # the holdfast: a knot of short roots
    for k in range(7):
        a = k * TAU / 7.0 + rng.uniform(-0.25, 0.25)
        out = np.array([math.cos(a), math.sin(a), 0.0])
        q = bend(foot + UP * tall * 0.055 + out * tall * 0.015, unit(out + UP * 0.1), unit(out - UP * 1.4), tall * rng.uniform(0.09, 0.13), 3)
        s.stem(q, tall * np.array([0.013, 0.011, 0.009, 0.007]), 4, bark, (np.zeros((4, 2))), np.full((4, 3), 0.55), steps=1)
    # at the top it forks into two short arms, and the blades stand along them
    head, ax = path[-1], unit(path[-1] - path[-2])
    turn = rng.uniform(0.0, TAU)
    cross = unit(np.cross(ax, np.array([math.cos(turn), math.sin(turn), 0.0])))
    arms = []
    for k in (-1.0, 1.0):
        q = bend(head - ax * 0.01, unit(ax + cross * k * 0.9), unit(cross * k + ax * 0.55), tall * 0.13, 3)
        fl = np.clip(q[:, 2] / top, 0, 1)
        s.stem(q, tall * np.array([0.020, 0.018, 0.015, 0.011]), 5, bark, np.stack([0.05 * fl, fl], -1), np.full((4, 3), 0.85), steps=1)
        arms.append(q)
    for k in range(count):
        q = arms[k % 2]
        f = ((k // 2) + rng.uniform(0.0, 0.8)) / (count / 2.0)
        at = q[0] + (q[-1] - q[0]) * (0.25 + 0.75 * f)
        a = k * 2.399963 + rng.uniform(-0.3, 0.3)
        out = np.array([math.cos(a), math.sin(a), 0.0])
        rise = 1.25 - 1.15 * rng.uniform() ** 0.8           # some stand up, most open out and hang
        d0 = unit(out + UP * rise)
        d1 = unit(out * rng.uniform(0.5, 1.0) + UP * (rise * 0.6 - rng.uniform(0.7, 1.5)))
        eisenia_blade(s, rng, at, d0, d1, L * rng.uniform(0.60, 1.15), L * rng.uniform(0.034, 0.047), top, rng.uniform(0.70, 1.0))


def build_eisenia(v):
    rng = np.random.default_rng(7200 + v)
    s = Shape()
    if v == 0:
        eisenia_plant(s, rng, np.zeros(3), 0.66, 36, 0.52)
    else:
        eisenia_plant(s, rng, np.array([-0.09, 0.03, 0.0]), 0.78, 32, 0.54)
        eisenia_plant(s, rng, np.array([0.24, -0.10, 0.0]), 0.36, 16, 0.36)
    s.export("eisenia_%d" % v)


# ==============================================================================
# 10. POCILLOPORA: heads of stout branches (elegans) and bushes of thin ones (damicornis)
# ==============================================================================
def pocillopora_texture():
    """The verrucae, little round warts side by side, each with its polyps."""
    R = 512
    f1, _ = mr.tile_worley(R, 21, 5101)
    g1, _ = mr.tile_worley(R, 74, 5103)
    big, mid = mr.tile_fbm(R, 4, 4, 5107), mr.tile_fbm(R, 22, 3, 5109)
    wart = np.sqrt(np.clip(1.0 - (f1 / 0.56) ** 2, 0.0, 1.0))
    polyp = np.clip(1.0 - g1 * 2.6, 0.0, 1.0)
    c = mix((0.76, 0.64, 0.52), (0.95, 0.88, 0.77), smooth(0.05, 0.75, wart)) * (0.80 + 0.36 * big)[..., None]
    c = mix(c, (0.60, 0.46, 0.34), polyp * 0.34)
    h = 0.95 * wart - 0.08 * polyp + 0.05 * mid
    mr.save_pbr_set("coral_pocillopora", np.clip(c, 0, 1), h, 0.82 - 0.06 * wart, 0.62 + 0.38 * smooth(0.0, 0.5, wart), nrm_strength=6.0)


def coral_head(s, rng, size, count, inner, thick, club, flat, n, ends, tile):
    """Branches out to the skin of a dome, as crowded as they grow, that lean upwards; what shows
    between them are the lumps of others, in their shadow."""
    a = np.arange(count)
    z = 1.0 - (a + 0.5) / count * 1.12                       # from straight up to a little under the horizon,
    z = np.sign(z) * np.abs(z) ** (0.5 + 0.5 * min(1.0, size[2] / size[0]))     # as close together on a flat top
    h = a * 2.399963 + rng.uniform(0.0, TAU)
    c0 = np.array([0.0, 0.0, size[2] * 0.06])
    seed = int(rng.integers(1000, 9000))

    def reach(d):
        """How far the dome goes that way: it bulges here and there."""
        return np.linalg.norm(d * size, axis=-1) * (0.80 + 0.40 * noise3(d, 1.9, seed))

    for k in range(count):
        zz = np.clip(z[k] + rng.uniform(-0.06, 0.06), -0.10, 1.0)
        g = math.sqrt(1.0 - zz * zz)
        d = unit(np.array([math.cos(h[k]) * g, math.sin(h[k]) * g, zz]) + rng.normal(size=3) * 0.06)
        d1 = unit(d * size)
        far = float(reach(d)) * rng.uniform(0.92, 1.06)
        tip = c0 + d1 * far
        tip[2] = max(tip[2], thick * 0.8)
        up = unit(d1 + UP * 0.42 + rng.normal(size=3) * 0.16)   # which way its end looks
        long_ = far * (1.0 - inner)
        path = np.array([tip - unit(d1 * 0.65 + up * 0.35) * long_, tip])
        r = thick * rng.uniform(0.78, 1.22) * np.array([0.74, club])
        # oval in section, the broad way at random
        wide = rng.uniform(1.0, flat)
        q = TAU * np.arange(n) / n + rng.uniform(0.0, TAU)
        oval = 1.0 / np.sqrt((np.cos(q) / wide) ** 2 + (np.sin(q) * wide ** 0.5) ** 2)
        full, radii, end = round_end(path, r, ends)
        p = tube(full, radii[:, None] * oval, n)
        p = p + (p - full[:, None]) * (0.55 * (noise3(p, 0.62 / thick, seed + 7) - 0.5))[..., None]     # knobbly
        p[:, -1] = p[:, 0]
        along = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(full, axis=0), axis=1))]) + k * 0.31
        laps = max(1.0, round(TAU * thick * 1.15 / tile))
        uv = np.stack([np.repeat((np.arange(n + 1) / n * laps)[None], len(full), 0), np.repeat((along / tile)[:, None], n + 1, 1)], -1)
        lit = np.concatenate([[0.16, 0.78], np.linspace(0.86, 0.94, ends)]) * rng.uniform(0.90, 1.06)
        col = lit[:, None, None] * np.array([1.0, 0.98, 0.95])
        s.grid(p[:-1], uv[:-1], (0.0, 0.0), col[:-1])
        # its end is painted as seen from the tip, so that the warts do not run together there
        _t, uu, vv = frames(full)
        top = p[-2:] - end
        i = s.grid(p[-2:], np.stack([top.dot(uu[-1]), top.dot(vv[-1])], -1) / tile + k * 0.17, (0.0, 0.0), col[-2:])
        s.cap(i[-1], end, (k * 0.17, k * 0.17), (0.0, 0.0), (1.0, 0.98, 0.95))
    b = TAU * np.arange(16) / 15.0
    b[-1] = 0.0
    m = np.linspace(0.0, 1.62, 7)[:, None]
    d = np.stack([np.sin(m) * np.cos(b), np.sin(m) * np.sin(b), np.cos(m) * np.ones(16)], -1)
    lump = noise3(d, 5.2, seed + 3)
    core = c0 + unit(d * size) * (reach(d) * (inner - 0.02 + 0.14 * lump))[..., None]
    core[..., 2] = np.maximum(core[..., 2], -0.03)
    core[:, -1] = core[:, 0]
    s.grid(core[::-1], np.stack([np.repeat(b[None], 7, 0) * size[0], np.repeat(m, 16, 1) * size[0]], -1)[::-1] / tile, (0.0, 0.0),
           (0.05 + 0.11 * smooth(0.45, 0.85, lump))[::-1][..., None] * np.array([1.0, 0.94, 0.88]))


def build_pocillopora(v):
    rng = np.random.default_rng(5200 + v)
    s = Shape()
    coral_head(s, rng, np.array([0.33, 0.30, 0.35]) if v == 0 else np.array([0.37, 0.31, 0.30]), 86 if v == 0 else 82, 0.60,
               0.0328, 1.16, 1.7, 6, 1, 0.13)
    s.export("pocillopora_%d" % v)


def build_damicornis(v):
    rng = np.random.default_rng(5300 + v)
    s = Shape()
    coral_head(s, rng, np.array([0.28, 0.25, 0.30]) if v == 0 else np.array([0.31, 0.25, 0.25]), 108 if v == 0 else 100, 0.62,
               0.0220, 0.98, 1.6, 5, 1, 0.10)
    s.export("damicornis_%d" % v)


# ==============================================================================
# 11. PAVONA: the plates of the walls (varians) and the columns of the mounds (clavus)
# ==============================================================================
def pavona_plate_texture():
    """Seen from its foot (bottom) to its growing edge (top): fine ridges that run outwards, rows
    of small star-like corallites across them, and a pale rim (in the vertex colours)."""
    R = 512
    v, u = np.mgrid[0:R, 0:R] / float(R)
    big, mid, fine = mr.tile_fbm(R, 4, 4, 9101), mr.tile_fbm(R, 18, 3, 9103), mr.tile_fbm(R, 70, 2, 9107)
    ridge = np.sin((u * 46.0 + 1.6 * (mid - 0.5)) * TAU) * 0.5 + 0.5
    # corallites: little pits in rows that wave across the ridges
    row = (v + 0.030 * (big - 0.5)) * 21.0
    col = u * 24.0 + 0.5 * (np.floor(row) % 2) + 0.35 * mid
    pit = np.clip(1.0 - np.hypot(((col % 1.0) - 0.5) * 1.35, (row % 1.0) - 0.5) * 3.1, 0.0, 1.0)
    collar = smooth(0.0, 0.25, pit) * (1.0 - smooth(0.30, 0.65, pit))
    h = 0.30 * ridge + 0.34 * collar - 0.45 * smooth(0.35, 0.9, pit) + 0.20 * mid + 0.10 * fine
    c = mix((0.62, 0.52, 0.40), (0.86, 0.78, 0.64), np.clip(0.42 * ridge + 0.55 * mid + 0.2 * collar, 0, 1)) * (0.84 + 0.30 * big)[..., None]
    c = mix(c, (0.46, 0.37, 0.27), smooth(0.35, 0.9, pit) * 0.55)
    mr.save_pbr_set("coral_pavona_plate", np.clip(c, 0, 1), h, 0.80 + 0.1 * mid, 0.72 + 0.28 * ridge, nrm_strength=5.0)


def build_pavona_plate(v):
    """Thin plates in overlapping tiers on a steep face (the plane y = 0; out of the rock is +Y),
    each joined to the rock over its whole width, wavy, its edge pale and hanging a little."""
    rng = np.random.default_rng(16000 + v * 41)
    s = Shape()
    tiers = ([(0.02, 0.08, 0.27, 0.20), (-0.09, 0.19, 0.31, 0.25), (0.10, 0.30, 0.26, 0.22), (-0.03, 0.41, 0.20, 0.16),
              (0.31, 0.17, 0.15, 0.12), (-0.32, 0.08, 0.14, 0.11), (-0.27, 0.33, 0.13, 0.11)] if v == 0 else
             [(-0.05, 0.06, 0.22, 0.17), (0.12, 0.16, 0.33, 0.26), (-0.14, 0.26, 0.27, 0.23), (0.08, 0.37, 0.29, 0.21),
              (-0.10, 0.47, 0.18, 0.14), (0.35, 0.31, 0.14, 0.11), (-0.33, 0.13, 0.15, 0.13)])
    n = 16
    phi = math.pi * np.arange(n + 1) / n
    top = np.array([0.0, 0.30, 0.56, 0.76, 0.90, 0.97])
    for x0, z0, a, b in tiers:
        ph = rng.uniform(0.0, TAU, 4)
        edge = 1.0 + 0.07 * np.sin(3.0 * phi + ph[0]) + 0.05 * np.sin(5.0 * phi + ph[1]) + 0.035 * np.sin(9.0 * phi + ph[2])
        rise, droop = rng.uniform(0.00, 0.03), b * rng.uniform(0.50, 0.68)

        def face(f):
            """The upper skin at a share f of the way out."""
            f = np.asarray(f, float)[:, None]
            x = x0 + a * np.cos(phi) * f * edge
            y = -0.025 + (b + 0.025) * np.sin(phi) ** 0.92 * f * edge
            wave = 0.016 * np.sin(5.0 * phi + ph[1]) + 0.010 * np.sin(9.0 * phi + ph[3])
            z = z0 + 0.03 + rise * f - droop * f ** 1.9 * (0.35 + 0.65 * np.sin(phi)) + f ** 1.6 * wave
            return np.stack([x, y, np.broadcast_to(z, x.shape)], -1)

        up = face(top)
        thick = (0.030 * (1.0 - top) + 0.009)[:, None]
        rim = face([1.0])[0] - UP * 0.0045
        low = up[::-1] - UP * thick[::-1][..., None]
        p = np.concatenate([up, rim[None], low[:5]])
        tile = 0.24
        long_ = np.concatenate([top * b, [b], np.full(5, b) + (b - top[::-1][:5] * b)]) / tile
        uv = np.stack([np.repeat((phi / math.pi * max(1.0, round(2.6 * a / tile)))[None], len(p), 0), np.repeat(-long_[:, None], n + 1, 1)], -1)
        lit = rng.uniform(0.84, 1.0)
        tone = np.concatenate([[0.36, 0.60, 0.74, 0.82, 0.98, 1.0], [1.0], [0.55, 0.34, 0.24, 0.18, 0.14]]) * lit
        pale = np.concatenate([[0.0, 0.0, 0.0, 0.10, 0.65, 1.0], [1.0], [0.4, 0.0, 0.0, 0.0, 0.0]])
        rgb = mix((0.74, 0.70, 0.64), (1.0, 0.98, 0.94), pale) * tone[:, None]
        s.grid(p[::-1], uv[::-1], (0.0, 0.0), rgb[::-1][:, None] * np.ones((1, n + 1, 1)))
    s.export("pavona_plate_%d" % v)


def pavona_texture():
    """The skin of the columns: small stars side by side, joined by their ridges."""
    R = 512
    f1, edge = mr.tile_worley(R, 26, 9201)
    big, mid, fine = mr.tile_fbm(R, 4, 4, 9203), mr.tile_fbm(R, 20, 3, 9205), mr.tile_fbm(R, 80, 2, 9207)
    pit = smooth(0.42, 0.10, f1)
    h = 0.50 * smooth(0.0, 0.5, edge) * 0.4 + 0.35 * mid + 0.18 * fine - 0.40 * pit
    c = mix((0.60, 0.51, 0.40), (0.88, 0.80, 0.66), np.clip(0.5 * mid + 0.5 * (1.0 - pit), 0, 1)) * (0.82 + 0.34 * big)[..., None]
    c = mix(c, (0.42, 0.33, 0.23), pit * 0.55)
    mr.save_pbr_set("coral_pavona", np.clip(c, 0, 1), h, 0.84 - 0.05 * mid, 0.70 + 0.30 * (1.0 - pit), nrm_strength=4.5)


def build_reef_mound(v):
    """Pavona clavus: a mound of blunt upright columns, thick as an arm and more, side by side,
    the tops of which make a low dome."""
    rng = np.random.default_rng(11000 + v * 67)
    s = Shape()
    ax, ay, high, count = (1.28, 1.08, 0.78, 52) if v == 0 else (1.42, 1.18, 0.68, 58)
    rad, head = sunflower(count, 0.35)
    spin = rng.uniform(0.0, TAU)
    n, tile = 8, 0.40
    for k in range(count):
        f, h = rad[k], head[k] + spin
        x, y = ax * f * math.cos(h) + rng.uniform(-0.05, 0.05), ay * f * math.sin(h) + rng.uniform(-0.05, 0.05)
        top = high * (0.24 + 0.76 * max(0.0, 1.0 - f ** 2.2) ** 0.7) * (0.84 + 0.30 * float(noise3(np.array([x, y, 0.0]), 2.1, 11100 + v))) * rng.uniform(0.93, 1.05)
        out = np.array([math.cos(h), math.sin(h), 0.0])
        ax0 = unit(UP + out * 0.75 * f ** 2 + rng.normal(size=3) * 0.07)
        ax1 = unit(UP + out * 0.35 * f ** 2 + rng.normal(size=3) * 0.10)
        long_ = min(0.42, top * 0.85 + 0.10)
        tip = np.array([x, y, top])
        r = rng.uniform(0.142, 0.226) * (1.0 - 0.15 * f)       # (they run into each other)
        path = np.array([tip - ax0 * long_, tip - ax1 * long_ * 0.42, tip - ax1 * r * 0.55])
        wide = rng.uniform(1.0, 1.40)
        q = TAU * np.arange(n) / n + rng.uniform(0.0, TAU)
        oval = 1.0 / np.sqrt((np.cos(q) / wide) ** 2 + (np.sin(q) * wide ** 0.5) ** 2)
        # blunt: the top is a low cap, not half a ball
        ends = [(0.0, 1.02), (0.30, 0.86), (0.48, 0.50)]
        full = np.concatenate([path[:2], [path[2] + ax1 * r * e for e, _w in ends]])
        radii = np.concatenate([[r * 0.92, r * 1.0], [r * w for _e, w in ends]])
        p = tube(full, radii[:, None] * oval, n)
        p = p + (p - full[:, None]) * (0.5 * (noise3(p, 7.5, 11200 + v) - 0.5) + 0.35 * (noise3(p, 15.0, 11300 + v) - 0.5))[..., None]
        p[3:] += (ax1 * r) * (0.35 * (noise3(p[3:], 9.0, 11400 + v) - 0.5))[..., None]
        p[:, -1] = p[:, 0]
        along = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(full, axis=0), axis=1))]) + k * 0.31
        uv = np.stack([np.repeat((np.arange(n + 1) / n * 2.0)[None], 5, 0), np.repeat((along / tile)[:, None], n + 1, 1)], -1)
        tone = np.array([0.08, 0.26, 0.62, 0.92, 1.0]) * rng.uniform(0.86, 1.04)
        rgb = mix((0.88, 0.82, 0.76), (1.0, 0.98, 0.94), np.array([0.0, 0.2, 0.6, 1.0, 1.0])) * tone[:, None]
        s.grid(p[:4], uv[:4], (0.0, 0.0), rgb[:4, None] * np.ones((1, n + 1, 1)))
        last = p[3:] - tip
        flat = np.stack([last[..., 0], last[..., 1]], -1) / tile + k * 0.17
        i = s.grid(p[3:], flat, (0.0, 0.0), rgb[3:, None] * np.ones((1, n + 1, 1)))
        s.cap(i[-1], path[2] + ax1 * r * 0.53, (k * 0.17, k * 0.17), (0.0, 0.0), rgb[-1])
    # the dead rock they stand on, in their shadow
    b = TAU * np.arange(19) / 18.0
    b[-1] = 0.0
    m = np.array([0.0, 0.35, 0.65, 0.88, 1.0])[:, None]
    z = high * (0.62 * np.maximum(0.0, 1.0 - m ** 2.2) ** 0.7) - 0.04 - 0.10 * (m > 0.95)
    p = np.stack([ax * m * np.cos(b), ay * m * np.sin(b), np.broadcast_to(z, (5, 19))], -1)
    s.grid(p[::-1], (p[..., :2] / tile)[::-1], (0.0, 0.0), (0.10, 0.085, 0.07))
    s.export("reef_mound_%d" % v)


# ==============================================================================
# 12. THE THORNY OYSTER, Spondylus
# ==============================================================================
def spondylus_texture():
    """Top half: a valve from its beak (top) to its margin, round it from side to side: ribs,
    growth lines and what grows on it. Then the porcelain margin (0.52 .. 0.60) and the mantle
    (0.62 .. 1) with a row of eyes along its edge. Grey: the colours are in the vertices."""
    R = 512
    v, u = np.mgrid[0:R, 0:R] / float(R)
    big, mid, fine = mr.tile_fbm(R, 5, 4, 12101), mr.tile_fbm(R, 18, 3, 12103), mr.tile_fbm(R, 70, 2, 12107)
    t = np.clip(v / 0.5, 0.0, 1.0)
    rib = np.abs(np.sin((u + 0.004 * (mid - 0.5)) * math.pi * 44.0))
    big_rib = np.abs(np.sin(u * math.pi * 11.0)) ** 6
    ring = np.sin((t ** 1.4 * 15.0 + 0.7 * (big - 0.5) + 0.12 * rib) * TAU) * 0.5 + 0.5
    lamella = ring ** 5
    h = 0.34 * rib + 0.30 * big_rib + 0.26 * lamella + 0.16 * fine
    g = 0.56 + 0.20 * rib + 0.16 * lamella + 0.24 * (mid - 0.5) - 0.12 * smooth(0.3, 0.0, t)
    c = np.stack([g, g, g], -1)
    grown = smooth(0.52, 0.66, big + 0.25 * (fine - 0.5)) * (1.0 - 0.5 * smooth(0.6, 1.0, t))
    c = mix(c, (0.62, 0.66, 0.60), grown * 0.8)
    h = h * (1.0 - 0.6 * grown) + 0.35 * grown * mid
    porcelain = (v > 0.51) & (v <= 0.61)
    c = np.where(porcelain[..., None], 0.80 + 0.12 * fine[..., None], c)
    h = np.where(porcelain, 0.5, h)
    m = np.clip((v - 0.62) / 0.38, 0.0, 1.0)
    fold = np.sin((u * 30.0 + 0.8 * (mid - 0.5)) * TAU) * 0.5 + 0.5
    blot = smooth(0.45, 0.62, mid)
    mantle = v > 0.61
    c = np.where(mantle[..., None], (0.62 + 0.25 * fold + 0.30 * (blot - 0.5))[..., None] * np.ones(3), c)
    h = np.where(mantle, 0.4 * fold + 0.2 * fine, h)
    eye = np.clip(1.0 - np.hypot(((u * 40.0) % 1.0 - 0.5) * 0.9, (m - 0.80) * 13.0) * 3.4, 0.0, 1.0) * mantle
    c = mix(c, (0.75, 0.95, 1.0), smooth(0.0, 0.3, eye))
    mr.save_pbr_set("spondylus", np.clip(c, 0, 1), h, np.where(mantle, 0.42, 0.78), np.clip(0.62 + 0.4 * rib + mantle, 0, 1), nrm_strength=5.0, em_mask=eye)


def build_spondylus(v):
    """Two valves on a hinge, the lower one stuck to the rock and the upper one ajar, with rows of
    flat curved spines along its ribs; between them the edges of its mantle, full of eyes."""
    rng = np.random.default_rng(12000 + v * 71)
    s = Shape()
    L, W = (0.150, 0.148) if v == 0 else (0.140, 0.132)
    shell, beak = [((0.86, 0.22, 0.09), (0.92, 0.66, 0.50)), ((0.52, 0.15, 0.36), (0.86, 0.74, 0.80))][v]
    flesh = [(1.0, 0.50, 0.12), (0.98, 0.42, 0.22)][v]
    n = 30
    phi = TAU * np.arange(n + 1) / n - math.pi                 # round the beak, 0 towards the lip
    wob = 1.0 + 0.030 * np.sin(3.0 * phi + rng.uniform(0, TAU)) + 0.022 * np.sin(5.0 * phi + rng.uniform(0, TAU))
    mid = 0.46 * L
    far = (mid * np.cos(phi) + np.sqrt((0.5 * L) ** 2 - (mid * np.sin(phi)) ** 2)) * wob
    far[-1] = far[0]
    teeth = np.where(np.arange(n + 1) % 2 == 0, 1.0, 0.975)
    tilt, gape = math.radians(20.0), math.radians(17.0 if v == 0 else 14.0)
    hinge = np.array([0.0, -0.066, 0.016])

    def place(f, ph, r, height, ang):
        """A point of a valve: f of the way from the beak to the margin, raised over its plane."""
        r = f * r
        x, y = np.sin(ph) * r * (W / L), np.cos(ph) * r
        ca, sa = math.cos(ang), math.sin(ang)
        return hinge + np.stack([x, y * ca - height * sa, y * sa + height * ca], -1)

    def dome(f, ph, r):
        """How high a valve bulges there."""
        x, y = np.sin(ph) * f * r, np.cos(ph) * f * r - mid
        q = np.clip((x * x + y * y) / (0.505 * L) ** 2, 0.0, 1.0)
        return (1.0 - q) ** 0.62

    f = np.array([0.0, 0.22, 0.44, 0.64, 0.80, 0.92, 1.0])[:, None]
    up = tilt + gape
    z = 0.043 * dome(f, phi, far) + 0.0035 * np.cos(phi * 11.0) ** 2 * smooth(0.1, 0.8, f)
    skin = lambda f: np.stack([np.repeat((phi / TAU * 1.0)[None], len(f), 0), np.repeat(0.012 + 0.47 * f, n + 1, 1)], -1)
    tone = mix(beak, shell, smooth(0.10, 0.62, f[:, 0]))[:, None] * np.ones((1, n + 1, 1))
    s.grid(place(f, phi, far * np.where(f > 0.95, teeth, 1.0), z, up), skin(f), (0.0, 0.0), tone * rng.uniform(0.9, 1.0))
    # its edge, turned in: porcelain, then the dark
    e = np.array([1.0, 0.93, 0.80])[:, None]
    band = np.stack([np.repeat((phi / TAU * 3.0)[None], 3, 0), np.repeat(np.array([[0.53], [0.56], [0.59]]), n + 1, 1)], -1)
    white = np.array([np.array(shell) * 0.80, mix(shell, (0.66, 0.60, 0.54), 0.55), [0.06, 0.03, 0.03]])[:, None] * np.ones((1, n + 1, 1))
    s.grid(place(e, phi, far * np.where(e > 0.95, teeth, 1.0), np.array([[0.0], [-0.003], [0.012]]) * np.ones(n + 1), up)[::-1], band[::-1], (0.0, 0.0), white[::-1])
    # the lower valve: a deep cup that spreads on the rock
    f = np.array([1.0, 0.96, 0.86, 0.82, 0.94])[:, None]
    drop = np.array([[0.0], [-0.012], [-0.030], [-0.050], [-0.066]])
    p = place(f, phi, far * np.where(f > 0.99, teeth, 1.0), drop * np.ones(n + 1), tilt)
    p[1:-1] += (p[1:-1] - hinge) * (0.16 * (noise3(p[1:-1], 34.0, 12200 + v) - 0.5))[..., None]
    p[:, -1] = p[:, 0]
    p[-2:, :, 2] = np.minimum(p[-2:, :, 2], np.array([[-0.004], [-0.025]]))
    dark = np.array([0.95, 0.80, 0.55, 0.40, 0.25])[:, None, None]
    s.grid(p[::-1], np.stack([np.repeat((phi / TAU)[None], 5, 0), np.repeat(np.array([[0.49], [0.46], [0.42], [0.38], [0.34]]), n + 1, 1)], -1)[::-1],
           (0.0, 0.0), (dark * np.array(mix(shell, (0.60, 0.52, 0.44), 0.65)))[::-1] * np.ones((1, n + 1, 1)))
    s.grid(place(e, phi, far * np.where(e > 0.95, teeth, 1.0), np.array([[0.0], [0.003], [-0.014]]) * np.ones(n + 1), tilt), band, (0.0, 0.0), white)
    # the mantle: a frilled lip along the inside of each valve, that nearly meets the other
    for ang, k, w in ((up, -1.0, 0.0), (tilt, 1.0, 1.3)):
        g = np.array([0.80, 0.90, 0.945])[:, None]
        high = np.array([0.0, 0.007, 0.015])[:, None] * smooth(2.6, 1.2, np.abs(phi)) * k * (1.0 + 0.28 * np.sin(phi * 13.0 + w))
        m = place(g * (1.0 + 0.012 * np.sin(phi * 13.0 + w)), phi, far, high, ang)
        uvm = np.stack([np.repeat((phi / TAU)[None], 3, 0), np.repeat(np.array([[0.66], [0.84], [0.985]]), n + 1, 1)], -1)
        rgb = np.array([0.30, 0.85, 1.0])[:, None, None] * np.array(flesh) * np.ones((1, n + 1, 1))
        s.grid(m if k > 0 else m[::-1], uvm if k > 0 else uvm[::-1], (0.0, 0.0), rgb if k > 0 else rgb[::-1])
    # the spines, flat and curved, longer towards the margin
    pale = np.array(mix(shell, (0.86, 0.72, 0.62), 0.50)) * 0.86
    for k in range(-5, 6):
        ph0 = k * TAU / 11.0 * 0.5 * 1.0 + rng.uniform(-0.03, 0.03)
        r0 = float(np.interp(ph0, phi, far))
        for f0 in (0.46, 0.66, 0.84, 0.97):
            if rng.uniform() < (0.16 if v == 0 else 0.10):
                continue
            f1 = f0 + rng.uniform(-0.04, 0.03)
            base = place(np.array(f1), np.array(ph0), r0, 0.043 * float(dome(f1, ph0, r0)) + 0.0015, up)
            ahead = place(np.array(f1 + 0.02), np.array(ph0), r0, 0.043 * float(dome(f1 + 0.02, ph0, r0)) + 0.0015, up)
            go = unit(ahead - base)
            side = unit(place(np.array(f1), np.array(ph0 + 0.05), r0, 0.0, up) - place(np.array(f1), np.array(ph0 - 0.05), r0, 0.0, up))
            nrm = unit(np.cross(side, go))
            nrm = nrm if nrm[2] > 0.0 else -nrm
            length = (0.012 + 0.020 * f0) * rng.uniform(0.7, 1.25) * (0.85 if v == 0 else 1.25)
            w = (0.0052 if v == 0 else 0.0038) * rng.uniform(0.8, 1.2)
            path = bend(base - nrm * 0.002, unit(go * 0.5 + nrm), unit(go + nrm * 0.35 + side * rng.uniform(-0.2, 0.2)), length, 3)
            ww = w * np.array([1.0, 1.0, 0.72, 0.12])
            q = np.stack([path - side * ww[:, None], path + nrm * 0.0012 * np.array([1, 1, 1, 0.0])[:, None], path + side * ww[:, None]], 1)
            tint = mix(np.array(shell) * 0.9, pale, np.array([0.1, 0.45, 0.8, 1.0]))[:, None] * np.ones((1, 3, 1))
            s.grid(q, np.stack([np.full((4, 3), 0.25) + np.array([0.0, 0.006, 0.012]), np.repeat(np.array([[0.54], [0.555], [0.57], [0.585]]), 3, 1)], -1), (0.0, 0.0), tint)
    s.export("spondylus_%d" % v)


# ==============================================================================
# 13. GIANT BARNACLES, Megabalanus
# ==============================================================================
def barnacle_texture():
    """Round one shell (left to right), from its foot (bottom) to its rim (0.30); above, the inside
    (0.18 .. 0.28), the plates that shut it (0.06 .. 0.16) and the feathers (0 .. 0.04)."""
    R = 512
    v, u = np.mgrid[0:R, 0:R] / float(R)
    big, mid, fine = mr.tile_fbm(R, 5, 4, 22101), mr.tile_fbm(R, 20, 3, 22103), mr.tile_fbm(R, 72, 2, 22107)
    # stripes: of all widths, that spread a little towards the foot, the same all the way up
    row = (np.arange(R) * 0.06).astype(int)
    a, b = mr.tile_fbm(R, 28, 2, 22109)[row], mr.tile_fbm(R, 9, 2, 22111)[row]
    stripe = smooth(0.46, 0.56, 0.65 * a + 0.35 * b + 0.05 * (fine - 0.5))
    seam = np.exp(-(((u * 6.0 + 0.5) % 1.0 - 0.5) / 0.045) ** 2)
    line = np.sin((v * 34.0 + 0.8 * (mid - 0.5)) * TAU) * 0.5 + 0.5
    c = mix((0.86, 0.78, 0.76), (0.62, 0.30, 0.42), stripe * (0.60 + 0.4 * mid)) * (0.86 + 0.22 * mid)[..., None]
    c = mix(c, (0.90, 0.86, 0.82), seam * 0.75)
    old = smooth(0.62, 0.95, v + 0.35 * (big - 0.5))        # worn and overgrown by the foot
    c = mix(c, (0.52, 0.47, 0.40), old * 0.75)
    h = 0.30 * a + 0.16 * line - 0.55 * seam + 0.15 * fine + 0.2 * old * mid
    c = np.where((v < 0.29)[..., None], np.array([0.60, 0.50, 0.50]) * (0.8 + 0.4 * mid[..., None]), c)
    lid = (v > 0.05) & (v < 0.17)
    c = np.where(lid[..., None], np.array([0.80, 0.72, 0.62]) * (0.75 + 0.35 * line[..., None]), c)
    h = np.where(v < 0.29, 0.3 * line, h)
    c = np.where((v < 0.045)[..., None], np.array([0.30, 0.20, 0.16]) * (0.8 + 0.5 * fine[..., None]), c)
    mr.save_pbr_set("barnacle", np.clip(c, 0, 1), h, 0.62 + 0.15 * old, np.clip(1.0 - 0.5 * seam, 0, 1), nrm_strength=5.0)


def build_barnacle(v):
    """A clump of giant barnacles, wall against wall, the big ones in the middle and small ones
    on their flanks: most are shut, a few comb the water with their feathers, one is empty."""
    rng = np.random.default_rng(22000 + v * 73)
    s = Shape()
    count, spread = (11, 0.115) if v == 0 else (14, 0.150)
    spots, tries = [], 0
    while len(spots) < count and tries < 6000:
        tries += 1
        rb = (0.030 if len(spots) < 4 else 0.022 if len(spots) < 9 else 0.015) * rng.uniform(0.88, 1.12)
        a, d = rng.uniform(0.0, TAU), rng.uniform(0.0, 1.0) ** 0.7 * spread * min(1.0, 0.45 + 0.08 * len(spots))
        q = (d * math.cos(a), d * math.sin(a))
        gap = [math.hypot(q[0] - o[0], q[1] - o[1]) / (rb + o[2]) for o in spots]
        if not spots or (min(gap) > 0.78 and min(gap) < 0.98):      # against another one
            spots.append((q[0], q[1], rb))
    order = rng.permutation(len(spots))
    n = 12
    b = TAU * np.arange(n + 1) / n
    b[-1] = 0.0
    turn = np.arange(n + 1) / n
    for k, (x0, y0, rb) in enumerate(spots):
        kind = "feeding" if k in order[:2 + v] else ("empty" if k == order[-1] else "shut")
        away = np.array([x0, y0, 0.0]) / spread
        ax = unit(UP + away * 0.55 + rng.normal(size=3) * 0.07)
        xa = unit(np.cross(np.array([0.1, 1.0, 0.0]), ax))
        ya = np.cross(ax, xa)
        h = rb * rng.uniform(1.45, 2.0)
        foot = np.array([x0, y0, -mr._drape(x0, y0) - 0.006])
        r0 = rng.uniform(0.0, TAU)
        plate = np.where(np.arange(n + 1) % 2 == 0, 1.0, 0.955)
        curve = rng.normal(size=2) * 0.10                        # none stands quite straight

        def ring(t, r, teeth=0.0, flat=1.0):
            c = foot + ax * h * t + (xa * curve[0] + ya * curve[1]) * h * t * t
            rr = rb * r * (1.0 + (plate - 1.0) * flat)
            off = teeth * h * np.where(np.arange(n + 1) % 2 == 0, 1.0, -0.6)
            return c + (np.cos(b + r0) * rr)[:, None] * xa + (np.sin(b + r0) * rr)[:, None] * ya + off[:, None] * ax

        rows = [ring(0.0, 1.10), ring(0.45, 0.84), ring(1.0, 0.60, 0.045)]
        rows[0][:, 2] = np.minimum(rows[0][:, 2], -mr._drape(x0, y0) - 0.002)
        lit = np.array([0.55, 0.90, 1.0]) * rng.uniform(0.88, 1.0)
        vv = np.array([0.99, 0.68, 0.31])
        s.grid(np.array(rows), np.stack([np.repeat(turn[None], 3, 0), np.repeat(vv[:, None], n + 1, 1)], -1), (0.0, 0.0), lit[:, None, None] * np.ones(3))
        deep = {"shut": 0.80, "feeding": 0.80, "empty": 0.35}[kind]
        ins = np.array([ring(1.0, 0.60, 0.045), ring(0.93, 0.50, 0.0, 0.3), ring(deep, 0.44, 0.0, 0.0)])
        dark = np.array([0.95, 0.60, 0.22 if kind != "empty" else 0.03])
        i = s.grid(ins, np.stack([np.repeat(turn[None], 3, 0), np.repeat(np.array([[0.28], [0.24], [0.19]]), n + 1, 1)], -1), (0.0, 0.0), dark[:, None, None] * np.ones(3))
        mouth = foot + ax * h * deep
        if kind == "empty":
            s.cap(i[-1], mouth, (0.5, 0.2), (0.0, 0.0), (0.02, 0.02, 0.02))
            continue
        # its lids: two pairs of plates that meet along a ridge
        q = ring(deep, 0.44, 0.0, 0.0) - mouth
        peak = 0.26 * rb * (1.0 - np.abs(np.cos(b + 0.4)) * 0.4)
        lids = np.array([mouth + q, mouth + q * 0.45 + ax * peak[:, None]])
        i = s.grid(lids, np.stack([np.repeat(turn[None], 2, 0), np.repeat(np.array([[0.155], [0.10]]), n + 1, 1)], -1), (0.0, 0.0), np.array([[0.35], [0.85]])[:, None] * np.ones(3))
        s.cap(i[-1], mouth + ax * rb * 0.30, (0.5, 0.075), (0.0, 0.0), (0.9, 0.9, 0.9))
        if kind == "feeding":
            side = unit(rng.normal() * xa + rng.normal() * ya)
            out = np.cross(ax, side)
            for j in range(8):
                f = (j - 3.5) / 3.5
                d0 = unit(ax * 1.2 + side * f * 0.55)
                path = bend(mouth + ax * rb * 0.2, d0, unit(ax * 0.35 + out * 1.0 + side * f * 0.9), rb * rng.uniform(1.25, 1.5) * (1.0 - 0.25 * abs(f)), 3)
                w = np.array([0.0011, 0.0016, 0.0013, 0.0003])[:, None] * unit(np.cross(d0, out))
                s.grid(np.stack([path - w, path + w], 1), np.stack([np.full((4, 2), 0.3), np.full((4, 2), 0.02)], -1), (0.0, 0.0), np.full((4, 2, 3), 0.8))
    s.export("barnacle_%d" % v)


# ==============================================================================
MODELS = {"padina": (build_padina, 2), "sea_fan": (build_sea_fan, 2), "codium": (build_codium, 2),
          "sponge": (build_sponge, 2), "encrusting_sponge": (build_encrusting_sponge, 2), "anemone": (build_anemone, 2),
          "sea_star": (build_sea_star, 2), "sea_cucumber": (build_sea_cucumber, 2), "eisenia": (build_eisenia, 2),
          "pocillopora": (build_pocillopora, 2), "damicornis": (build_damicornis, 2),
          "pavona_plate": (build_pavona_plate, 2), "reef_mound": (build_reef_mound, 2), "spondylus": (build_spondylus, 2),
          "barnacle": (build_barnacle, 2)}
TEXTURES = {"padina": padina_texture, "sea_fan": sea_fan_texture, "codium": codium_texture, "sponge": sponge_tube_texture,
            "encrusting_sponge": sponge_crust_texture,
            "anemone": anemone_texture, "sea_star": sea_star_texture, "sea_cucumber": sea_cucumber_texture, "eisenia": eisenia_texture,
            "pocillopora": pocillopora_texture, "pavona_plate": pavona_plate_texture, "reef_mound": pavona_texture, "spondylus": spondylus_texture,
            "barnacle": barnacle_texture}

if __name__ == "__main__":
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    half = [a for a in only if a in ("textures", "models")]
    only = [a for a in only if a not in half]
    mr.reset_scene()
    if half != ["models"]:
        for name, fn in TEXTURES.items():
            if not only or name in only:
                fn()
    if half != ["textures"]:
        for name, (fn, count) in MODELS.items():
            if not only or name in only:
                for v in range(count):
                    fn(v)
    print("[make_plants] done")
