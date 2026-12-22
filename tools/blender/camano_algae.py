"""The algae of the garden of Camaño, grown as real geometry and then photographed.

A carpet of small algae cannot be drawn card by card and look alive, and cannot be made of
geometry either: there are too many threads in it. So every sprig is modelled here down to
its last filament (some tens of thousands of triangles each) and rendered flat, from the side
and from above, into one sheet of cut-outs: colour, relief and the shade the threads give one
another. make_camano.py cuts the clumps out of that sheet, and lays the same sprigs on the
ground to photograph the carpet as it is seen from above.

What grows there, after the photo of the islet the garden is made from:
  grape   Caulerpa racemosa, sea grapes: upright fronds crowded with little green beads
  moss    Cladophora and Bryopsis: soft green plumes of the finest threads
  rust    Laurencia and Hypnea: bushy, brown to rusty red, short branchlets all along
  twig    Gracilaria: bare forked twigs of a coral red, a few among the rest
  fluff   Sphacelaria and other browns, full of silt, on the wood and round the bare patches
"""
import math

import bpy
import numpy as np

GOLDEN = 2.399963


# ----------------------------------------------------------------- geometry
def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def ramp(t, stops):
    """Colour at t (any shape) along evenly spaced stops."""
    s = np.asarray(stops, float)
    t = np.clip(np.asarray(t, float), 0.0, 1.0) * (len(s) - 1)
    i = np.minimum(t.astype(int), len(s) - 2)
    f = (t - i)[..., None]
    return s[i] * (1.0 - f) + s[i + 1] * f


class Soup:
    """Faces with a colour at every vertex, gathered as arrays."""

    def __init__(self):
        self.v, self.c, self.q, self.n = [], [], [], 0

    def _add(self, v, c, q):
        self.v.append(v.reshape(-1, 3))
        self.c.append(np.broadcast_to(c, v.shape).reshape(-1, 3))
        self.q.append(q.reshape(-1, 4) + self.n)
        self.n += v.size // 3

    def tubes(self, p, r, c, sides=5):
        """Threads p (n, k, 3) of radius r (n, k) and colour c (n, k, 3)."""
        n, k, _ = p.shape
        if n == 0:
            return
        tan = unit(np.gradient(p, axis=1))
        ref = np.where(np.abs(tan[..., 2:3]) > 0.8, np.array([1.0, 0.0, 0.0]), np.array([0.0, 0.0, 1.0]))
        a = unit(np.cross(tan, ref))
        b = np.cross(tan, a)
        w = np.arange(sides) * math.tau / sides
        ring = (a[:, :, None] * np.cos(w)[None, None, :, None] + b[:, :, None] * np.sin(w)[None, None, :, None])
        v = p[:, :, None] + ring * r[:, :, None, None]
        idx = np.arange(n * k * sides).reshape(n, k, sides)
        nxt = np.roll(idx, -1, axis=2)
        q = np.stack([idx[:, :-1], nxt[:, :-1], nxt[:, 1:], idx[:, 1:]], axis=-1)
        self._add(v, c[:, :, None], q)

    def beads(self, p, d, r, inner, outer, club=0.35, rows=7, sides=10):
        """Little balls at p (n, 3) that hang on a stalk along d: narrower toward it."""
        n = len(p)
        if n == 0:
            return
        d = unit(d)
        ref = np.where(np.abs(d[:, 2:3]) > 0.8, np.array([1.0, 0.0, 0.0]), np.array([0.0, 0.0, 1.0]))
        a = unit(np.cross(d, ref))
        b = np.cross(d, a)
        th = np.linspace(0.06, math.pi - 0.04, rows)       # from the stalk to the outer end
        w = np.arange(sides) * math.tau / sides
        along = -np.cos(th)
        wide = np.sin(th) * (1.0 - club * np.clip(-along, 0.0, 1.0))
        ring = a[:, None, None] * np.cos(w)[None, None, :, None] + b[:, None, None] * np.sin(w)[None, None, :, None]
        v = p[:, None, None] + (d[:, None, None] * along[None, :, None, None] + ring * wide[None, :, None, None]) * r[:, None, None, None]
        t = (along * 0.5 + 0.5)[None, :, None, None]
        c = inner[:, None, None] * (1.0 - t) + outer[:, None, None] * t
        idx = np.arange(n * rows * sides).reshape(n, rows, sides)
        nxt = np.roll(idx, -1, axis=2)
        q = np.stack([idx[:, :-1], nxt[:, :-1], nxt[:, 1:], idx[:, 1:]], axis=-1)
        self._add(v, np.broadcast_to(c, v.shape), q)

    def arrays(self):
        return np.concatenate(self.v), np.concatenate(self.c), np.concatenate(self.q)

    def moved(self, turn, shift, scale=1.0):
        out = Soup()
        v, c, q = self.arrays()
        out._add(v @ np.asarray(turn, float).T * scale + np.asarray(shift, float), c, q)
        return out

    def join(self, other):
        v, c, q = other.arrays()
        self._add(v, c, q)

    def mesh(self, name):
        v, c, q = self.arrays()
        me = bpy.data.meshes.new(name)
        me.vertices.add(len(v))
        me.vertices.foreach_set("co", v.astype(np.float32).ravel())
        me.loops.add(q.size)
        me.loops.foreach_set("vertex_index", q.astype(np.int32).ravel())
        me.polygons.add(len(q))
        me.polygons.foreach_set("loop_start", np.arange(0, q.size, 4, dtype=np.int32))
        me.update(calc_edges=True)
        me.shade_smooth()
        at = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        at.data.foreach_set("color", np.concatenate([c, np.ones((len(c), 1))], axis=1).astype(np.float32).ravel())
        return me


# ----------------------------------------------------------------- threads
def grow(rng, p, d, length, k=7, wander=0.12, droop=0.0, rise=0.0):
    """Threads from p (n, 3) along d, each its length: (n, k, 3)."""
    n = len(p)
    d = unit(np.asarray(d, float))
    out = np.empty((n, k, 3))
    out[:, 0] = p
    step = (np.asarray(length, float) * np.ones(n) / (k - 1))[:, None]
    for i in range(1, k):
        d = unit(d + rng.normal(0.0, wander, (n, 3)) + np.array([0.0, 0.0, rise - droop * i / k]))
        out[:, i] = out[:, i - 1] + d * step
    return out


def shoots(rng, mother, m, t0, t1, angle, length, k=4, wander=0.1, droop=0.0, rise=0.0, taper=0.6, spin=GOLDEN):
    """m branchlets on every thread of mother, between t0 and t1 of its way, turning round it:
    the threads (n * m, k, 3) and where on its mother each one sits."""
    n, kk, _ = mother.shape
    t = (np.arange(m) + rng.uniform(0.0, 1.0, (n, m))) / m
    t = t0 + (t1 - t0) * t
    f = t * (kk - 1)
    i = np.minimum(f.astype(int), kk - 2)
    w = (f - i)[..., None]
    row = np.arange(n)[:, None]
    p = mother[row, i] * (1.0 - w) + mother[row, i + 1] * w
    tan = unit(mother[row, i + 1] - mother[row, i])
    ref = np.where(np.abs(tan[..., 2:3]) > 0.85, np.array([1.0, 0.0, 0.0]), np.array([0.0, 0.0, 1.0]))
    a = unit(np.cross(tan, ref))
    b = np.cross(tan, a)
    az = np.arange(m)[None] * spin + rng.uniform(0.0, math.tau, (n, 1)) + rng.normal(0.0, 0.35, (n, m))
    an = angle * rng.uniform(0.75, 1.25, (n, m))
    d = tan * np.cos(an)[..., None] + (a * np.cos(az)[..., None] + b * np.sin(az)[..., None]) * np.sin(an)[..., None]
    size = length * (1.0 - taper * t) * rng.uniform(0.65, 1.2, (n, m))
    q = grow(rng, p.reshape(-1, 3), d.reshape(-1, 3), size.ravel(), k, wander, droop, rise)
    return q, t.ravel()


def width(p, r0, r1):
    k = p.shape[1]
    return np.broadcast_to(np.linspace(r0, r1, k)[None], p.shape[:2])


def tones(rng, p, t0, t1, stops, vary=0.16):
    """The colour along threads that go from t0 to t1 (each a number or one per thread)."""
    n, k, _ = p.shape
    s = np.linspace(0.0, 1.0, k)[None]
    t = np.reshape(t0, (-1, 1)) * (1.0 - s) + np.reshape(t1, (-1, 1)) * s
    c = ramp(np.broadcast_to(t, (n, k)), stops)
    return c * (1.0 + rng.normal(0.0, vary, (n, 1, 1)))


def fan(rng, n, spread, flat=0.55):
    """n directions upward, spread to the sides, less toward and away from the eye."""
    az = np.arange(n) * GOLDEN + rng.uniform(0.0, math.tau)
    lean = spread * np.sqrt((np.arange(n) + 0.5) / n)
    return np.stack([np.cos(az) * np.sin(lean), np.sin(az) * np.sin(lean) * flat, np.cos(lean)], axis=1)


# ----------------------------------------------------------------- the algae
GRAPE = ((0.056, 0.110, 0.020), (0.150, 0.275, 0.042), (0.305, 0.475, 0.080), (0.480, 0.620, 0.155))
MOSS = ((0.028, 0.040, 0.012), (0.078, 0.120, 0.025), (0.165, 0.240, 0.044), (0.315, 0.390, 0.088))
RUST = ((0.032, 0.016, 0.010), (0.095, 0.040, 0.022), (0.200, 0.082, 0.040), (0.360, 0.170, 0.085))
TWIG = ((0.100, 0.022, 0.012), (0.270, 0.042, 0.020), (0.430, 0.090, 0.040), (0.560, 0.200, 0.100))
FLUFF = ((0.030, 0.021, 0.010), (0.085, 0.056, 0.024), (0.175, 0.118, 0.050), (0.300, 0.215, 0.100))
SILT = np.array([0.300, 0.190, 0.085])


def grape_frond(rng, s, base, d, height, bead):
    """One upright of sea grapes: beads on short stalks all round the axis."""
    ax = grow(rng, base[None], d[None], [height], 9, 0.05, 0.0, 0.05)
    s.tubes(ax, width(ax, 0.30 * bead, 0.18 * bead), tones(rng, ax, 0.15, 0.6, GRAPE))
    m = max(12, int(height / bead * 3.0))
    st, t = shoots(rng, ax, m, 0.14, 1.0, 1.05, bead * 1.9, 3, 0.05, 0.0, 0.10, 0.32)
    s.tubes(st, width(st, 0.16 * bead, 0.2 * bead), tones(rng, st, 0.2, 0.45, GRAPE), 4)
    r = bead * rng.uniform(0.62, 1.10, len(t)) * (0.80 + 0.28 * np.sin(math.pi * np.clip(t, 0.0, 1.0)))
    lum = np.clip(0.20 + 0.72 * t ** 1.2 + rng.normal(0.0, 0.13, len(t)), 0.05, 1.0)
    out = ramp(lum, GRAPE)
    ill = rng.uniform(0.0, 1.0, len(t)) < 0.05             # here and there one has gone pale
    out[ill] = out[ill] * 0.4 + np.array([0.52, 0.55, 0.26]) * 0.6
    s.beads(st[:, -1] + unit(st[:, -1] - st[:, 0]) * r[:, None] * 0.6, st[:, -1] - st[:, 0], r, out * 0.42, out)
    tip = ax[:, -1] + unit(ax[:, -1] - ax[:, -2]) * bead * 0.6
    s.beads(tip, ax[:, -1] - ax[:, -2], np.array([bead * 0.95]), ramp([0.6], GRAPE), ramp([1.0], GRAPE))


def grape(rng, tall=1.0, n=4, bead=0.034):
    s = Soup()
    for i in range(n):
        x = (i - (n - 1) / 2.0) * 0.17 + rng.uniform(-0.03, 0.03)
        d = np.array([x * 0.55 + rng.normal(0.0, 0.10), rng.normal(0.0, 0.18), 1.0])
        grape_frond(rng, s, np.array([x * 0.6, rng.uniform(-0.05, 0.05), 0.0]), d, tall * rng.uniform(0.55, 0.88), bead * rng.uniform(0.88, 1.10))
    # small ones at the foot, and the runner they all stand on
    for i in range(n + 2):
        x = rng.uniform(-0.36, 0.36)
        d = np.array([x * 1.4, rng.normal(0.0, 0.5), 1.0])
        grape_frond(rng, s, np.array([x * 0.8, rng.uniform(-0.12, 0.12), 0.0]), d, tall * rng.uniform(0.2, 0.42), bead * rng.uniform(0.7, 0.95))
    run = np.stack([np.linspace(-0.46, 0.46, 12), 0.03 * np.sin(np.arange(12) * 1.3), 0.018 + 0.012 * np.sin(np.arange(12) * 2.1)], axis=1)[None]
    s.tubes(run, width(run, 0.011, 0.011), tones(rng, run, 0.45, 0.6, GRAPE))
    return s


def plume(rng, s, base, d, height, stops, hair, thick=1.0, side=0.24, joints=26, wander=0.10, droop=0.0):
    """A feather of threads: an axis, branchlets all round it and hairs on those."""
    ax = grow(rng, base, d, height, 9, wander, droop, 0.06)
    s.tubes(ax, width(ax, 0.0062 * thick, 0.0026 * thick), tones(rng, ax, 0.05, 0.72, stops))
    b, t = shoots(rng, ax, joints, 0.05, 0.99, 0.80, side, 6, 0.12, droop * 1.5, 0.10, 0.62)
    s.tubes(b, width(b, 0.0036 * thick, 0.0018 * thick), tones(rng, b, 0.12 + 0.50 * t, 0.34 + 0.62 * t, stops), 4)
    c, tc = shoots(rng, b, hair, 0.08, 1.0, 0.70, side * 0.34, 4, 0.14, droop, 0.06, 0.45)
    tb = np.repeat(t, hair)
    s.tubes(c, width(c, 0.0023 * thick, 0.0013 * thick), tones(rng, c, 0.16 + 0.52 * tb, 0.40 + 0.60 * tb, stops), 3)
    return b


def moss(rng, n=6, spread=0.55):
    s = Soup()
    d = fan(rng, n, spread)
    plume(rng, s, d * np.array([0.10, 0.10, 0.0]), d, rng.uniform(0.60, 0.92, n), MOSS, 12, 0.92, 0.25, 34, 0.11, 0.05)
    d = fan(rng, n + 2, spread * 1.7)
    plume(rng, s, d * np.array([0.16, 0.10, 0.0]), d, rng.uniform(0.25, 0.50, n + 2), MOSS, 9, 0.92, 0.19, 20, 0.13, 0.05)
    return s


def rust(rng, n=7, spread=0.75):
    """Bushy axes that fork, with short stiff branchlets, a little like antlers."""
    s = Soup()
    d = fan(rng, n, spread)
    ax = grow(rng, d * np.array([0.10, 0.10, 0.0]), d, rng.uniform(0.50, 0.86, n), 9, 0.16, 0.0, 0.05)
    s.tubes(ax, width(ax, 0.0105, 0.0060), tones(rng, ax, 0.05, 0.70, RUST))
    b, t = shoots(rng, ax, 9, 0.15, 0.95, 0.72, 0.40, 7, 0.16, 0.0, 0.10, 0.55)
    s.tubes(b, width(b, 0.0078, 0.0048), tones(rng, b, 0.10 + 0.45 * t, 0.45 + 0.45 * t, RUST), 5)
    both = [(ax, 26, 0.0), (b, 13, 0.25)]
    for mother, m, up in both:
        c, tc = shoots(rng, mother, m, 0.10, 1.0, 1.0, 0.085, 4, 0.12, 0.0, 0.14, 0.35)
        s.tubes(c, width(c, 0.0056, 0.0034), tones(rng, c, 0.12 + 0.45 * tc + up * 0.4, 0.42 + 0.55 * tc + up * 0.4, RUST), 4)
        e, te = shoots(rng, c, 3, 0.3, 1.0, 0.8, 0.034, 3, 0.1, 0.0, 0.1, 0.3)
        tt = np.repeat(tc, 3)
        s.tubes(e, width(e, 0.0042, 0.0030), tones(rng, e, 0.25 + 0.5 * tt + up * 0.4, 0.55 + 0.5 * tt + up * 0.4, RUST, 0.22), 4)
    return s


def twig(rng, n=9):
    """Bare round twigs that fork and fork again."""
    s = Soup()
    d = fan(rng, n, 0.80)
    ax = grow(rng, d * np.array([0.10, 0.06, 0.0]), d, rng.uniform(0.34, 0.60, n), 9, 0.22, 0.0, 0.04)
    s.tubes(ax, width(ax, 0.0085, 0.0066), tones(rng, ax, 0.0, 0.35, TWIG), 6)
    level, r, size, t = ax, 0.0066, 0.30, 0.35
    for g in range(3):
        nx, _ = shoots(rng, level, 3 if g < 2 else 2, 0.45, 1.0, 0.48, size, 6, 0.12, 0.0, 0.08, 0.35, math.pi * 0.9)
        s.tubes(nx, width(nx, r, r * 0.72), tones(rng, nx, t, t + 0.24, TWIG, 0.10), 5)
        level, r, size, t = nx, r * 0.76, size * 0.72, t + 0.22
    return s


def fluff(rng, n=11, spread=0.62):
    """A soft brown tuft that holds the silt which rains on it."""
    s = Soup()
    d = fan(rng, n, spread)
    b = plume(rng, s, d * np.array([0.22, 0.12, 0.0]), d, rng.uniform(0.40, 0.80, n), FLUFF, 10, 1.0, 0.22, 26, 0.17, 0.08)
    grains(rng, s, b, 1500, 0.0036)
    return s


def grains(rng, s, threads, n, size):
    """Specks of silt caught on threads."""
    i, k = rng.integers(0, threads.shape[0], n), rng.integers(1, threads.shape[1], n)
    p = threads[i, k] + rng.normal(0.0, 0.004, (n, 3))
    c = SILT * rng.uniform(0.55, 1.5, (n, 1))
    s.beads(p, rng.normal(0.0, 1.0, (n, 3)), size * rng.uniform(0.6, 1.6, n), c, c, 0.0, 4, 5)


KINDS = {"grape": grape, "moss": moss, "rust": rust, "twig": twig, "fluff": fluff}


def turned(up, rng):
    """A turn that stands a sprig along up, round itself anyhow."""
    side = unit(np.cross(up, rng.normal(0.0, 1.0, 3)))
    return np.stack([side, np.cross(up, side), up], axis=1)


def crown(kind, rng, n, size):
    """A cushion seen from above, in the plane of the sheet (x, z) with the eye along +y: a few
    sprigs, and where each of them stands [(which, turn, place, scale)], the outer ones leaning
    out. Fills a circle of radius 0.48 about (0.5, 0.5)."""
    make = {"grape": lambda: grape(rng, 0.8, 2, 0.044), "moss": lambda: moss(rng, 3, 0.75), "rust": lambda: rust(rng, 4, 0.85),
            "fluff": lambda: fluff(rng, 6, 0.8)}[kind]
    kinds = [make() for _ in range(3)]
    at = []
    ph = rng.uniform(0.0, math.tau)
    for i in range(n):
        f = math.sqrt((i + 0.5) / n)
        az = i * GOLDEN + rng.uniform(-0.25, 0.25)
        lean = 1.15 * f ** 1.4 + rng.normal(0.0, 0.10)
        up = np.array([math.cos(az) * math.sin(lean), -math.cos(lean), math.sin(az) * math.sin(lean)])
        lobe = 1.0 + 0.09 * math.sin(3.0 * az + ph) + 0.06 * math.sin(5.0 * az - ph)
        place = np.array([0.5 + math.cos(az) * f * 0.30 * lobe, 0.16 * f * f, 0.5 + math.sin(az) * f * 0.30 * lobe])
        at.append((i % 3, turned(up, rng), place, size * rng.uniform(0.82, 1.12)))
    return kinds, at


def fitted(s, wide=0.95, high=0.965):
    """The sprig scaled to fill its square of the sheet, its foot on the lower edge."""
    v, _, _ = s.arrays()
    lo, hi = np.percentile(v[:, 0], 0.2), np.percentile(v[:, 0], 99.8)
    top = np.percentile(v[:, 2], 99.9)
    k = min(wide / (hi - lo), high / top)
    return s.moved(np.eye(3), (0.5 - k * 0.5 * (lo + hi), 0.0, 0.012), k)


def strip(rng):
    """The fur of silt and fine threads on the wood, two squares long and without an end."""
    s = Soup()
    n = 420
    x = np.sort(rng.uniform(0.0, 2.0, n))
    tall = 0.30 + 0.32 * (0.5 + 0.5 * np.sin(x * math.pi * 3.0 + 1.0)) * (0.5 + 0.5 * np.sin(x * math.pi * 7.0)) + rng.uniform(0.0, 0.22, n)
    p = np.stack([x, rng.uniform(-0.10, 0.10, n), np.zeros(n)], axis=1)
    d = np.stack([rng.normal(0.0, 0.34, n), rng.normal(0.0, 0.3, n), np.ones(n)], axis=1)
    b = plume(rng, s, p, d, tall * 0.8, FLUFF, 5, 1.0, 0.15, 12, 0.16, 0.06)
    grains(rng, s, b, 5000, 0.0052)
    # what leans out over one end comes in at the other
    v, c, q = s.arrays()
    out = Soup()
    for shift in (-2.0, 0.0, 2.0):
        x = v[q, 0] + shift
        on = (x.max(axis=1) > 0.0) & (x.min(axis=1) < 2.0)
        if on.any():
            out._add(v + np.array([shift, 0.0, 0.0]), c, q[on])
    return out
