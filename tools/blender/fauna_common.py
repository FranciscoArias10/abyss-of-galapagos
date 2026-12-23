"""The workshop of make_fauna.py: smooth bodies and fins built as grids of points, each with
its own rectangle of the animal's texture, and the painting of those rectangles.

A Patch is a grid P[i, j] of points. Its texels know where on the animal they lie (the
point, its normal and whatever the patch carries: how far along the body, how high on the
flank, how far out along a fin ray...), so a skin is painted by functions of the place on
the body, and the relief, given in metres, becomes a normal map by the true shape of the
surface. A Model gathers the patches, packs their rectangles into one texture and writes
    assets/fauna/<id>.glb
    assets/fauna/<id>_albedo.png   colour, and in alpha what is cut away (fin edges)
    assets/fauna/<id>_normal.png   relief
    assets/fauna/<id>_look.png     R how much light goes through (fins), G roughness, B silver
Space (Blender's): the head looks toward +Y, +Z is up and +X is the animal's right; glTF
turns that into Godot's -Z, +Y and +X. Lengths in metres.
UV2 carries the motion of shaders/fauna.gdshader: x how much the vertex flutters or how
much it follows its limb, y the phase of the flutter or which limb it is.
"""
import math
import os
import struct
import time
import zlib

import bpy
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "fauna")
PAD = 6          # texels painted past the edges of every rectangle, for the mipmaps
DRAFT = float(os.environ.get("FAUNA_DRAFT", "1"))      # 0.5: textures of half the size, to try things quickly


# ----------------------------------------------------------------- numbers ---

def smooth(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    """Between a and b by t. Colours (3,) are mixed over maps t (W, H)."""
    a, b, t = np.asarray(a, float), np.asarray(b, float), np.asarray(t, float)
    if t.ndim and (a.ndim == t.ndim + 1 or b.ndim == t.ndim + 1 or (a.shape == (3,) or b.shape == (3,))):
        t = t[..., None]
    return a + (b - a) * t


def rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


def curve(table, u, col=None):
    """A smooth curve through the rows [x, a, b, ...] of a table, at u: monotone cubic, so
    it never swings past the points it goes through."""
    t = np.asarray(table, float)
    x, y = t[:, 0], t[:, 1:]
    h = np.diff(x)[:, None]
    d = np.diff(y, axis=0) / h
    m = np.zeros_like(y)
    m[0], m[-1] = d[0], d[-1]
    if len(x) > 2:
        w1, w2 = 2.0 * h[1:] + h[:-1], h[1:] + 2.0 * h[:-1]
        same = d[:-1] * d[1:] > 0.0
        with np.errstate(divide="ignore", invalid="ignore"):
            m[1:-1] = np.where(same, (w1 + w2) / (w1 / d[:-1] + w2 / d[1:]), 0.0)
    u = np.clip(np.asarray(u, float), x[0], x[-1])
    i = np.clip(np.searchsorted(x, u, side="right") - 1, 0, len(x) - 2)
    hh = (x[i + 1] - x[i])[..., None]
    k = ((u - x[i])[..., None]) / hh
    out = (y[i] * (1 + 2 * k) * (1 - k) ** 2 + m[i] * hh * k * (1 - k) ** 2
           + y[i + 1] * k * k * (3 - 2 * k) + m[i + 1] * hh * k * k * (k - 1))
    if col is not None:
        return out[..., col]
    return out[..., 0] if y.shape[1] == 1 else out


def path(points, n):
    """n points evenly spaced along a smooth curve through the given ones."""
    p = np.asarray(points, float)
    t = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1) ** 0.5)])
    fine = curve(np.column_stack([t, p]), np.linspace(0.0, t[-1], 400))
    run = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(fine, axis=0), axis=1))])
    want = np.linspace(0.0, run[-1], n)
    return np.column_stack([np.interp(want, run, fine[:, c]) for c in range(p.shape[1])])


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


# ------------------------------------------------------------------- noise ---

def _hash(ix, iy, iz, seed):
    n = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263
         + iz.astype(np.int64) * 1274126177 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n = ((n ^ (n >> 16)) * 2246822519) & 0xFFFFFFFF
    return ((n ^ (n >> 15)) & 0xFFFFFFFF) / 4294967296.0


def noise(x, y, z=0.0, seed=0):
    """Smooth value noise, 0..1, a bump per unit."""
    x, y, z = np.broadcast_arrays(np.asarray(x, float), np.asarray(y, float), np.asarray(z, float))
    ix, iy, iz = np.floor(x), np.floor(y), np.floor(z)
    f = [x - ix, y - iy, z - iz]
    f = [a * a * a * (a * (a * 6 - 15) + 10) for a in f]
    flat = np.ptp(z) == 0.0
    out = 0.0
    for dz in (0, 1) if not flat else (0,):
        wz = 1.0 if flat else (f[2] if dz else 1.0 - f[2])
        for dy in (0, 1):
            wy = f[1] if dy else 1.0 - f[1]
            for dx in (0, 1):
                wx = f[0] if dx else 1.0 - f[0]
                out = out + _hash(ix + dx, iy + dy, iz + dz, seed) * wx * wy * wz
    return out


def fbm(x, y, z=0.0, seed=0, octaves=4, gain=0.5):
    out, amp, tot = 0.0, 1.0, 0.0
    for o in range(octaves):
        k = 2.03 ** o
        out = out + amp * noise(np.asarray(x) * k + 17.3 * o, np.asarray(y) * k + 9.1 * o, np.asarray(z) * k + 3.7 * o, seed + o * 13)
        tot += amp
        amp *= gain
    return out / tot


def cells(x, y, seed=0, jitter=0.8):
    """The jittered points of a grid of unit cells: distance to the nearest one, to the
    second nearest, a random number of the nearest, and the way to it (dx, dy)."""
    ix, iy = np.floor(x), np.floor(y)
    zero = np.zeros_like(ix)
    f1 = np.full(ix.shape, 9.0)
    f2 = np.full(ix.shape, 9.0)
    who, wx, wy = np.zeros_like(ix), np.zeros_like(ix), np.zeros_like(ix)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cx, cy = ix + dx, iy + dy
            px = cx + 0.5 + jitter * (_hash(cx, cy, zero, seed) - 0.5)
            py = cy + 0.5 + jitter * (_hash(cx, cy, zero + 1, seed) - 0.5)
            d = np.hypot(px - x, py - y)
            near = d < f1
            f2 = np.where(near, f1, np.minimum(f2, d))
            who = np.where(near, _hash(cx, cy, zero + 2, seed), who)
            wx, wy = np.where(near, px - x, wx), np.where(near, py - y, wy)
            f1 = np.where(near, d, f1)
    return f1, f2, who, wx, wy


def line_distance(x, y, pts, reach=None):
    """Distance from (x, y) to a polyline, how far along it (0..1) the nearest point lies,
    and on which side: positive to its left. reach: farther than this it may say 1e9."""
    pts = np.asarray(pts, float)
    if reach is not None:
        # only what lies near the line is worked out: a head has a dozen of them
        lo, hi = pts.min(axis=0) - reach, pts.max(axis=0) + reach
        near = (x > lo[0]) & (x < hi[0]) & (y > lo[1]) & (y < hi[1])
        out = [np.full(x.shape, 1e9), np.zeros(x.shape), np.ones(x.shape)]
        for o, part in zip(out, line_distance(x[near], y[near], pts)):
            o[near] = part
        return tuple(out)
    seg = np.diff(pts, axis=0)
    length = np.linalg.norm(seg, axis=1)
    run = np.concatenate([[0.0], np.cumsum(length)]) / max(length.sum(), 1e-9)
    best = np.full(np.broadcast(x, y).shape, 1e9)
    at, side = np.zeros_like(best), np.ones_like(best)
    for k in range(len(seg)):
        ax, ay = pts[k]
        t = np.clip(((x - ax) * seg[k, 0] + (y - ay) * seg[k, 1]) / max(length[k] ** 2, 1e-12), 0.0, 1.0)
        dx, dy = x - (ax + seg[k, 0] * t), y - (ay + seg[k, 1] * t)
        d = np.hypot(dx, dy)
        near = d < best
        best = np.where(near, d, best)
        at = np.where(near, run[k] + (run[k + 1] - run[k]) * t, at)
        side = np.where(near, np.sign(seg[k, 0] * dy - seg[k, 1] * dx), side)
    return best, at, side


def scales(a, b, cover=1.32, squash=1.0, seed=0):
    """Overlapping scales in staggered rows. a counts scales toward the tail, b rows. Each
    one lies over the next one behind it. Returns how close to its free edge a texel is
    (0 centre .. 1 edge), where along its scale (-1 front .. 1 back), across it (-1..1), and
    two random numbers of the scale."""
    j0 = np.floor(b)
    best = np.full(a.shape, 1e9)
    edge, along, across = np.ones_like(a), np.ones_like(a), np.zeros_like(a)
    r1, r2 = np.zeros_like(a), np.zeros_like(a)
    zero = np.zeros_like(a)
    rb = 0.5 * cover * 1.18
    ra = cover * 0.80 * squash
    for dj in (-1, 0, 1):
        j = j0 + dj
        off = 0.5 * np.mod(j, 2.0)
        i0 = np.floor(a - off)
        for di in (-1, 0, 1):
            i = i0 + di
            ca, cb = i + off + 0.5, j + 0.5
            x, y = (a - ca) / ra, (b - cb) / rb
            e = np.sqrt(np.maximum(x, 0.0) ** 2 + np.minimum(x, 0.0) ** 2 * 0.25 + np.abs(y) ** 2.3)
            top = (e < 1.0) & (ca < best)
            best = np.where(top, ca, best)
            edge, along, across = np.where(top, e, edge), np.where(top, x, along), np.where(top, y, across)
            r1 = np.where(top, _hash(i, j, zero, seed + 5), r1)
            r2 = np.where(top, _hash(i, j, zero + 1, seed + 5), r2)
    return edge, along, across, r1, r2


# ----------------------------------------------------------------- patches ---

class Patch:
    """A grid of points P (m, n, 3) painted on its own rectangle of `size` pixels. u and v:
    where its rows and columns fall in it (0..1). maps: more numbers per point, by name."""

    def __init__(self, name, P, size, u=None, v=None, N=None, sway=None, phase=None, **maps):
        self.name, self.P, self.size = name, np.asarray(P, float), (int(size[0] * DRAFT), int(size[1] * DRAFT))
        m, n = self.P.shape[:2]
        self.u = np.linspace(0.0, 1.0, m) if u is None else np.asarray(u, float)
        self.v = np.linspace(0.0, 1.0, n) if v is None else np.asarray(v, float)
        self.N = grid_normals(self.P) if N is None else N
        self.sway = np.zeros((m, n)) if sway is None else np.broadcast_to(sway, (m, n)).astype(float)
        self.phase = np.zeros((m, n)) if phase is None else np.broadcast_to(phase, (m, n)).astype(float)
        self.maps = {k: np.broadcast_to(a, (m, n)).astype(float) for k, a in maps.items()}
        self.at = (0, 0)

    def texels(self):
        """The maps of the patch at each of its texels, padding included: arrays (W, H)."""
        w, h = self.size
        x = np.interp((np.arange(-PAD, w + PAD) + 0.5) / w, self.u, np.arange(len(self.u)))
        y = np.interp((np.arange(-PAD, h + PAD) + 0.5) / h, self.v, np.arange(len(self.v)))
        i, j = np.minimum(x.astype(int), len(self.u) - 2), np.minimum(y.astype(int), len(self.v) - 2)
        a, b = x - i, y - j

        def take(g):
            g = np.asarray(g, float)
            sh = (-1,) + (1,) * (g.ndim - 1)
            rows = g[i] * (1.0 - a.reshape(sh)) + g[i + 1] * a.reshape(sh)
            sh = (1, -1) + (1,) * (g.ndim - 2)
            return rows[:, j] * (1.0 - b.reshape(sh)) + rows[:, j + 1] * b.reshape(sh)

        out = {k: take(g) for k, g in self.maps.items()}
        out["P"], out["N"] = take(self.P), unit(take(self.N))
        # the texture's own coordinates, for whatever is drawn flat on it
        out["U"], out["V"] = np.meshgrid((np.arange(-PAD, w + PAD) + 0.5) / w, (np.arange(-PAD, h + PAD) + 0.5) / h, indexing="ij")
        return Texels(out)


class Texels(dict):
    __getattr__ = dict.__getitem__


def grid_normals(P, wrap=False):
    du = np.gradient(P, axis=0)
    if wrap:
        dv = (np.roll(P, -1, axis=1) - np.roll(P, 1, axis=1)) * 0.5
    else:
        dv = np.gradient(P, axis=1)
    return unit(np.cross(du, dv))


def relief(P, N, h):
    """Tangent-space normals (as colours) of a surface raised by h metres."""
    Pu, Pv = np.gradient(P, axis=0), np.gradient(P, axis=1)
    hu, hv = np.gradient(h, axis=0)[..., None], np.gradient(h, axis=1)[..., None]
    det = np.sum(N * np.cross(Pu, Pv), axis=-1, keepdims=True)
    small = np.maximum(np.linalg.norm(Pu, axis=-1, keepdims=True) * np.linalg.norm(Pv, axis=-1, keepdims=True), 1e-14)
    det = np.where(np.abs(det) < 0.05 * small, np.where(det < 0.0, -0.05, 0.05) * small, det)
    n = unit(N - (hu * np.cross(Pv, N) + hv * np.cross(N, Pu)) / det)
    T = unit(Pu - N * np.sum(N * Pu, axis=-1, keepdims=True))
    B = np.cross(N, T) * np.sign(det)
    t = np.stack([np.sum(n * T, -1), np.sum(n * B, -1), np.sum(n * N, -1)], axis=-1)
    t[..., 2] = np.maximum(t[..., 2], 0.12)
    # where the texture is squeezed to a point (the tip of a snout) there is no relief to tell
    lu, lv = np.linalg.norm(Pu, axis=-1), np.linalg.norm(Pv, axis=-1)
    whole = np.minimum(smooth(0.05, 0.30, lu / max(np.median(lu), 1e-9)), smooth(0.05, 0.30, lv / max(np.median(lv), 1e-9)))[..., None]
    t = unit(t) * whole + np.array([0.0, 0.0, 1.0]) * (1.0 - whole)
    return unit(t) * 0.5 + 0.5


class Skin:
    """What a painter gives back for a patch: colour (sRGB), relief in metres and the rest."""

    def __init__(self, color, height=None, alpha=None, thin=0.0, rough=0.55, silver=0.0):
        self.color = np.asarray(color, float)
        shape = self.color.shape[:2]
        full = lambda a: np.broadcast_to(np.asarray(a, float), shape)
        self.height = full(0.0 if height is None else height)
        self.alpha = full(1.0 if alpha is None else alpha)
        self.thin, self.rough, self.silver = full(thin), full(rough), full(silver)


# ------------------------------------------------------------------ models ---

class Model:
    def __init__(self, name, tex=1024):
        self.name = name
        self.tex = tuple(int(n * DRAFT) + (0 if DRAFT == 1.0 else 160) for n in (tex if isinstance(tex, tuple) else (tex, tex)))
        self.patches = []       # (patch, painter)
        self.co, self.no, self.uv, self.uv2, self.tri = [], [], [], [], []
        self.count = 0

    # -- geometry

    def _vertices(self, P, N, patch, uu, vv, sway, phase):
        at = self.count
        self.co.append(P.reshape(-1, 3))
        self.no.append(N.reshape(-1, 3))
        self.uv.append((patch, uu.ravel(), vv.ravel()))
        self.uv2.append(np.column_stack([sway.ravel(), phase.ravel()]))
        self.count += P.shape[0] * P.shape[1]
        return np.arange(at, self.count).reshape(P.shape[:2])

    def _quads(self, idx, flip):
        a, b, c, d = idx[:-1, :-1].ravel(), idx[1:, :-1].ravel(), idx[1:, 1:].ravel(), idx[:-1, 1:].ravel()
        t = np.concatenate([np.column_stack([a, b, c]), np.column_stack([a, c, d])])
        self.tri.append(t[:, ::-1] if flip else t)

    def paint(self, patch, painter):
        if all(p is not patch for p, _ in self.patches):
            self.patches.append((patch, painter))

    def sheet(self, patch, painter, mirror=False):
        """A patch as it is (fins, eyes); mirror adds its twin on the other flank. Its triangles
        face the way its normals point."""
        self.paint(patch, painter)
        P = patch.P
        flip = np.sum(np.cross(P[1:, :-1] - P[:-1, :-1], P[:-1, 1:] - P[:-1, :-1]) * patch.N[:-1, :-1]) < 0.0
        uu, vv = np.meshgrid(patch.u, patch.v, indexing="ij")
        for side in (1.0, -1.0) if mirror else (1.0,):
            s = np.array([side, 1.0, 1.0])
            idx = self._vertices(patch.P * s, patch.N * s, patch, uu, vv, patch.sway, patch.phase)
            self._quads(idx, flip != (side < 0.0))

    def body(self, patch, painter, tip=None, end=None, shift=None):
        """The right half of a body (columns from the belly's midline to the back's), and its
        mirror image welded to it. tip and end close it with a point. shift: metres each row
        (or both flanks together) lies off the middle plane, for a tail that winds round a twig."""
        first = len(self.co)
        self.paint(patch, painter)
        P, N = patch.P.copy(), patch.N
        P[:, 0, 0] = P[:, -1, 0] = 0.0
        uu, vv = np.meshgrid(patch.u, patch.v, indexing="ij")
        right = self._vertices(P, N, patch, uu, vv, patch.sway, patch.phase)
        s = np.array([-1.0, 1.0, 1.0])
        inner = slice(1, -1)
        left_in = self._vertices(P[:, inner] * s, N[:, inner] * s, patch, uu[:, inner], vv[:, inner], patch.sway[:, inner], patch.phase[:, inner])
        left = np.concatenate([right[:, :1], left_in, right[:, -1:]], axis=1)
        flip = np.sum(np.cross(P[1:, :-1] - P[:-1, :-1], P[:-1, 1:] - P[:-1, :-1])[..., 0]) < 0.0
        self._quads(right, flip)
        self._quads(left, not flip)
        for point, row, u, ahead in ((tip, 0, 0.0, True), (end, -1, 1.0, False)):
            if point is None:
                continue
            face = unit(np.asarray(point, float) - P[row].mean(axis=0) * np.array([0.0, 1.0, 1.0]))
            c = self._vertices(np.asarray(point, float).reshape(1, 1, 3), face.reshape(1, 1, 3), patch,
                               np.array([[u]]), np.array([[0.5]]), patch.sway[row:, :1][:1], patch.phase[row:, :1][:1])[0, 0]
            ring = np.concatenate([right[row], left[row][::-1][1:]])
            t = np.column_stack([np.full(len(ring) - 1, c), ring[:-1], ring[1:]])
            self.tri.append(t if flip != ahead else t[:, ::-1])
        if shift is not None:
            shift = np.asarray(shift, float)
            rows = [np.repeat(shift, P.shape[1]), np.repeat(shift, P.shape[1] - 2)] + [np.array([shift[row]]) for point, row in ((tip, 0), (end, -1)) if point is not None]
            for block, dx in zip(self.co[first:], rows):
                block[:, 0] += dx

    # -- texture

    def _pack(self):
        """Shelves, from the bottom of the texture up: the tallest rectangles first, each on the
        first shelf with room for it."""
        W, H = self.tex
        gap = 2 * PAD
        shelves, top = [], PAD                  # [where its next rectangle goes, its height]
        for p, _ in sorted(self.patches, key=lambda e: -e[0].size[1]):
            w, h = p.size
            shelf = next((s for s in shelves if s[0] + w + PAD <= W), None)
            if shelf is None:
                if w + gap > W or top + h + PAD > H:
                    raise RuntimeError("%s: no room in %s for %s %s" % (self.name, self.tex, p.name, p.size))
                shelf = [PAD, top]
                shelves.append(shelf)
                top += h + gap
            p.at = tuple(shelf)
            shelf[0] += w + gap
        return top - PAD

    def textures(self):
        W, H = self.tex
        used = self._pack()
        color, normal, look = np.zeros((W, H, 4)), np.zeros((W, H, 3)), np.zeros((W, H, 3))
        normal[..., :] = (0.5, 0.5, 1.0)
        look[..., 1] = 0.6
        for p, painter in self.patches:
            t = p.texels()
            s = painter(t)
            x, y = p.at
            box = (slice(x - PAD, x + p.size[0] + PAD), slice(y - PAD, y + p.size[1] + PAD))
            color[box] = np.concatenate([np.clip(s.color, 0, 1), np.clip(s.alpha, 0, 1)[..., None]], axis=-1)
            normal[box] = relief(t.P, t.N, s.height)
            look[box] = np.stack([s.thin, s.rough, s.silver], axis=-1)
        # what lies between the rectangles never shows: the mean colour keeps the smallest mipmaps right
        empty = color[..., 3] == 0.0
        full = color[..., 3] > 0.5
        color[empty, :3] = color[full][:, :3].mean(axis=0)
        print("  %s: texture %dx%d, %d%% of its height used" % (self.name, W, H, 100 * used / H))
        return color, normal, look

    def save(self):
        os.makedirs(OUT, exist_ok=True)
        color, normal, look = self.textures()
        base = os.path.join(OUT, self.name)
        write_png(base + "_albedo.png", color)
        write_png(base + "_normal.png", normal)
        write_png(base + "_look.png", look)
        W, H = self.tex
        uv = np.concatenate([np.column_stack([(p.at[0] + u * p.size[0]) / W, (p.at[1] + v * p.size[1]) / H]) for p, u, v in self.uv])
        export_mesh(self.name, np.concatenate(self.co), unit(np.concatenate(self.no)), uv, np.concatenate(self.uv2), np.concatenate(self.tri))


def write_png(path_, a):
    """An image (W, H, 3 or 4) of 0..1, x to the right and y up."""
    px = (np.clip(a, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8).transpose(1, 0, 2)[::-1]
    h, w, c = px.shape
    raw = px.reshape(h, w * c)
    up = np.zeros_like(raw)
    up[1:] = raw[:-1]
    rows = np.concatenate([np.full((h, 1), 2, np.uint8), raw - up], axis=1)

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    data = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6 if c == 4 else 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows.tobytes(), 7)) + chunk(b"IEND", b""))
    for again in range(20):          # an antivirus or an open Godot may hold the file for a moment
        try:
            with open(path_, "wb") as f:
                f.write(data)
            return
        except OSError:
            if again == 19:
                raise
            time.sleep(0.3)


def export_mesh(name, co, no, uv, uv2, tri):
    a, b, c = co[tri[:, 0]], co[tri[:, 1]], co[tri[:, 2]]
    tri = tri[np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-12]
    me = bpy.data.meshes.new(name)
    me.from_pydata(co.tolist(), [], tri.tolist())
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    loops = np.empty(len(me.loops), dtype=np.int64)
    me.loops.foreach_get("vertex_index", loops)
    for layer, data in (("UVMap", uv), ("Motion", uv2)):
        me.uv_layers.new(name=layer).data.foreach_set("uv", data[loops].astype(np.float32).ravel())
    me.uv_layers.active = me.uv_layers["UVMap"]
    me.uv_layers["UVMap"].active_render = True
    me.normals_split_custom_set_from_vertices(no.tolist())
    me.materials.append(bpy.data.materials.new(name))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    ob.select_set(True)          # the only object there is: each one is removed once written
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True,
                              export_normals=True, export_tangents=True, export_texcoords=True, export_materials="PLACEHOLDER",
                              export_animations=False)
    size = co.max(axis=0) - co.min(axis=0)
    print("  %s: %d triangles, %d vertices, %.3f x %.3f x %.3f m" % (name, len(tri), len(co), size[0], size[2], size[1]))
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(me, do_unlink=True)
