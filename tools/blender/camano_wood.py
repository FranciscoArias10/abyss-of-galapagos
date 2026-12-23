"""The sunken trees of the garden of Camaño: red mangroves that a storm tore off the shore of
Santa Cruz, black with years under water, furred with silt and small algae.

A tree is a list of limbs, each a line through a few points set by hand with its thickness at
each of them, and what sprouts from it by chance: side twigs, stubs of broken ones, knots.
Out of the limbs come
  - the wood: a tube round each limb, knotty, grooved along the grain, broken at its end;
  - the fur: strips of the sheet that stand along the limbs, and tufts of every alga;
  - the solid parts (capsules) for whoever swims into it;
  - the holds: thin twigs a seahorse can wind its tail round.
Blender axes, metres, z up, the seabed at z = 0."""
import math

import numpy as np

from camano_algae import GOLDEN, unit
from camano_cards import CELLS, SQUARES, Cut
from fauna_common import fbm, noise, path

UP = np.array([0.0, 0.0, 1.0])


class Limb:
    def __init__(self, points, broken=True, hold=None, kind="limb", parent=0.0):
        """points: rows (x, y, z, radius). hold: where on it (0 .. 1) a seahorse can sit.
        parent: how thick the limb it comes from is there."""
        p = np.asarray(points, float)
        run = np.linalg.norm(np.diff(p[:, :3], axis=0), axis=1).sum()
        step = max(0.028, 0.8 * float(np.median(p[:, 3])))
        q = path(p, max(4, int(run / step) + 1))
        self.p, self.r, self.run = q[:, :3], np.maximum(q[:, 3], 0.002), run
        self.broken, self.hold, self.kind, self.parent = broken, hold, kind, parent
        self.s = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(self.p, axis=0), axis=1))])

    def tangent(self):
        return unit(np.gradient(self.p, axis=0))

    def at(self, f):
        s = f * self.s[-1]
        p = np.array([np.interp(s, self.s, self.p[:, i]) for i in range(3)])
        t = np.array([np.interp(s, self.s, self.tangent()[:, i]) for i in range(3)])
        return p, unit(t), float(np.interp(s, self.s, self.r))


def crook(rng, limb, much=1.0):
    """No limb runs straight: it wanders by about its own thickness."""
    seed = int(rng.integers(1 << 20))
    f = limb.s / max(0.10, 5.0 * float(limb.r.mean()))
    ease = np.clip(limb.s / max(0.15, 0.2 * limb.run), 0.0, 1.0)[:, None]
    amp = 0.9 * limb.r[:, None] + 0.004
    d = np.stack([noise(f, np.full_like(f, 3.1 * i), 0.0, seed + i) - 0.5 for i in range(3)], axis=1) * 2.0
    limb.p = limb.p + d * amp * ease * much
    return limb


def sprout(rng, limb, every, reach, low=0.12, high=0.96, thick=0.42, deep=1):
    """Side twigs of a limb, some of them broken off short."""
    out = []
    s = rng.uniform(0.4, 1.0) * every + low * limb.run
    az = rng.uniform(0.0, math.tau)
    while s < high * limb.run:
        f = s / limb.run
        p, t, r = limb.at(f)
        az += GOLDEN + rng.normal(0.0, 0.5)
        a = unit(np.cross(t, UP + 0.01))
        b = np.cross(t, a)
        side = a * math.cos(az) + b * math.sin(az)
        d = unit(side + t * rng.uniform(0.35, 1.0) + UP * rng.uniform(-0.1, 0.45))
        r0 = max(0.0045, min(r * thick * rng.uniform(0.6, 1.2), 0.028))
        stub = rng.uniform() < 0.36
        long = r0 * rng.uniform(3.0, 6.0) if stub else reach * rng.uniform(0.45, 1.2) * (1.0 - 0.45 * f)
        pts = [(*p, r0 * 1.15)]
        q, dd = p + side * r * 0.5, d
        for k in range(1, 5):
            dd = unit(dd + rng.normal(0.0, 0.17, 3) + UP * 0.05)
            q = q + dd * long / 4.0
            pts.append((*q, r0 * (1.0 - (0.10 if stub else 0.72) * k / 4.0)))
        if pts[-1][2] > 0.03 or deep == 0:
            twig = Limb(pts, stub, None, "stub" if stub else "twig", r)
            out.append(twig)
            if deep > 0 and not stub and long > 0.35:
                out += sprout(rng, twig, long * 0.34, long * 0.5, 0.25, 0.95, 0.62, deep - 1)
        s += every * rng.uniform(0.6, 1.5)
    return out


# ----------------------------------------------------------------- the surface
def bark(cut, rng, limb):
    """The tube of a limb: more sides the thicker it is, knots, grooves along the grain."""
    k = len(limb.p)
    r = limb.r.copy()
    sides = int(np.clip(round(5 + 90.0 * r.max()), 5, 18))
    tan = limb.tangent()
    a = unit(np.cross(tan[0], UP if abs(tan[0][2]) < 0.9 else np.array([1.0, 0.0, 0.0])))
    frame = []
    for t in tan:                       # the frame is carried along, so the bark never twists
        a = unit(a - t * a.dot(t))
        frame.append(a)
    frame = np.array(frame)
    side = np.cross(tan, frame)
    w = np.arange(sides + 1) * math.tau / sides
    ring = frame[:, None] * np.cos(w)[None, :, None] + side[:, None] * np.sin(w)[None, :, None]
    if limb.parent > 0.0:               # a collar where it leaves the limb it grew from
        r = r * (1.0 + 0.55 * np.exp(-(limb.s / (1.3 * limb.parent + 0.01)) ** 2))
    seed = int(rng.integers(1 << 20))
    size = max(float(limb.r.max()), 0.01)
    q = (limb.p[:, None] + ring * r[:, None, None]) / size
    lump = fbm(q[..., 0] * 0.55, q[..., 1] * 0.55, q[..., 2] * 0.55, seed, 3) - 0.5
    s = limb.s[:, None] / size
    c = np.cos(w)[None], np.sin(w)[None]
    groove = np.abs(noise(c[0] * 1.9 + 5.0, c[1] * 1.9 + 5.0, s * 0.10, seed + 7) - 0.5) * 2.0
    rr = r[:, None] * (1.0 + 0.42 * lump + 0.16 * (groove - 0.5))
    for _ in range(int(limb.run / max(0.12, 7.0 * size)) if size > 0.018 else 0):
        ks, kw = rng.uniform(0.08, 0.95) * limb.s[-1], rng.uniform(0.0, math.tau)
        d = np.hypot((limb.s[:, None] - ks) / (1.2 * size), (np.angle(np.exp(1j * (w[None] - kw)))) / 0.75)
        rr = rr + r[:, None] * rng.uniform(0.18, 0.42) * np.exp(-d * d)
    p = limb.p[:, None] + ring * rr[..., None]
    if limb.broken:                     # splintered, not sawn
        jag = noise(c[0] * 2.5 + 3.0, c[1] * 2.5 + 3.0, 0.0, seed + 9)[0]
        p[-1] = p[-1] + tan[-1] * (r[-1] * 2.2 * (jag - 0.35))[:, None]
        end = limb.p[-1] - tan[-1] * r[-1] * 0.25 + ring[-1] * 0.45 * r[-1]
        tip = np.repeat((limb.p[-1] - tan[-1] * r[-1] * 0.4)[None], sides + 1, axis=0)
        p = np.concatenate([p, end[None], tip[None]])
    else:
        tip = limb.p[-1] + tan[-1] * r[-1] * 1.2
        p = np.concatenate([p, np.repeat(tip[None, None], sides + 1, axis=1)])
    p[:, -1] = p[:, 0]
    # normals from the shape itself, the seam shut
    pu = np.roll(p[:, :-1], -1, 1) - np.roll(p[:, :-1], 1, 1)
    pv = np.gradient(p, axis=0)[:, :-1]
    n = np.cross(pu, pv)
    n = np.where(np.linalg.norm(n, axis=2, keepdims=True) < 1e-12, np.concatenate([ring[:, :-1], np.repeat(tan[-1:, None], sides, 1).repeat(len(p) - k, 0)]), n)
    n = np.concatenate([n, n[:, :1]], axis=1)
    turns = max(1, round(math.tau * size / 0.30))
    v = np.concatenate([limb.s, limb.s[-1] + size * (1.0 + np.arange(len(p) - k))]) / 0.62
    uv = np.stack(np.broadcast_arrays(np.linspace(0.0, turns, sides + 1)[None], v[:, None]), axis=2)
    z = np.clip(p[..., 2] / 0.28, 0.0, 1.0)
    shade = 0.50 + 0.50 * z
    if limb.parent > 0.0:
        ss = np.concatenate([limb.s, np.full(len(p) - k, limb.s[-1])])[:, None]
        shade = shade * (0.55 + 0.45 * np.clip(ss / (2.2 * limb.parent + 0.02), 0.0, 1.0))
    if limb.broken:
        shade[-2:] *= 0.6
    cut.grid(p, n, uv, 0.0, shade, rng.uniform(0.0, 1.0))


def fur(cut, rng, limb):
    """Strips of short threads that stand along a limb, so that its outline is soft."""
    if limb.run < 0.12:
        return
    r = float(limb.r.mean())
    # thin twigs have less of it
    high = 0.010 + 0.15 * min(r, 0.12)
    k = max(2, int(limb.run / 0.10) + 1)
    s = np.linspace(0.02, 0.985, k) * limb.s[-1]
    p = np.stack([np.interp(s, limb.s, limb.p[:, i]) for i in range(3)], axis=1)
    rr = np.interp(s, limb.s, limb.r)
    tan = unit(np.gradient(p, axis=0))
    a = unit(np.cross(tan, UP + np.array([0.02, 0.01, 0.0])))
    top = np.cross(a, tan)
    top = np.where(top[:, 2:3] < 0.0, -top, top)
    cx, cz = SQUARES["strip"][0]
    span = high * 2.0 / 0.62            # metres of limb the strip covers, 2 squares by the height it fills
    if limb.hold is not None:           # room for the tail
        hs = limb.hold * limb.s[-1]
    for i, base in enumerate((0.0, 1.05, -1.05, 2.15, -2.15) if r > 0.012 else (0.5, -1.4)):
        seed = int(rng.integers(1 << 20))
        w = base + 0.9 * (noise(s / 0.25, np.full_like(s, 2.0), 0.0, seed) - 0.5)
        d = top * np.cos(w)[:, None] + a * np.sin(w)[:, None]
        off = rng.uniform(0.0, 1.0)
        for j in range(k - 1):
            if limb.hold is not None and s[j] < hs + 0.03 and s[j + 1] > hs - 0.03:
                continue
            u0, u1 = off + s[j] / span, off + s[j + 1] / span
            u1 = u1 - math.floor(u0)
            u0 = u0 - math.floor(u0)
            if u1 > 1.0:                # the strip starts over inside this piece: begin at its beginning
                u0, u1 = 0.0, u1 - u0
            u1 = min(u1, 1.0)
            h = high * rng.uniform(0.75, 1.3) * (1.0 if i < 3 else 0.7)
            lo = np.stack([p[j] + d[j] * rr[j] * 0.80, p[j + 1] + d[j + 1] * rr[j + 1] * 0.80])
            hi = np.stack([p[j] + d[j] * (rr[j] + h), p[j + 1] + d[j + 1] * (rr[j + 1] + h)])
            uv = np.array([[[(cx + 2.0 * u0) / CELLS, (cz + 0.02) / CELLS], [(cx + 2.0 * u1) / CELLS, (cz + 0.02) / CELLS]],
                           [[(cx + 2.0 * u0) / CELLS, (cz + 0.66) / CELLS], [(cx + 2.0 * u1) / CELLS, (cz + 0.66) / CELLS]]])
            n = np.stack([d[j:j + 2], d[j:j + 2]])
            cut.grid(np.stack([lo, hi]), n + UP * 0.25, uv, np.array([[0.0], [0.10]]), np.array([[0.6], [1.0]]))


def tufts(cut, rng, limb, every, mix_):
    """Tufts of algae on the upper side of a limb, thicker near the ground."""
    kinds, share = zip(*mix_)
    s = rng.uniform(0.3, 1.0) * every
    while s < 0.98 * limb.run:
        f = s / limb.run
        p, t, r = limb.at(f)
        s += every * rng.uniform(0.35, 1.7)
        if limb.hold is not None and abs(f - limb.hold) * limb.run < 0.07 or p[2] < 0.0:
            continue
        a = unit(np.cross(t, UP + np.array([0.02, 0.01, 0.0])))
        b = np.cross(a, t)
        b = b if b[2] > 0.0 else -b
        w = rng.normal(0.0, 0.75)
        d = unit(b * math.cos(w) + a * math.sin(w))
        up = unit(d + UP * rng.uniform(0.2, 0.9))
        kind = str(rng.choice(kinds, p=np.array(share) / sum(share)))
        size = rng.uniform(0.045, 0.11) * (0.75 + 2.2 * min(r, 0.12) / 0.12 * 0.5)
        for i in range(2 if size < 0.075 else 3):
            turn = i * math.pi / (2 if size < 0.075 else 3) + rng.uniform(-0.3, 0.3)
            x = unit(np.cross(up, np.array([math.cos(turn), math.sin(turn), 0.21])))
            sq = SQUARES[kind]
            cut.side(sq[int(rng.integers(len(sq)))], p + d * r * 0.8, up, x, size * 1.15, size, up + d * 0.6, rng.uniform(-0.1, 0.2), 2,
                     (0.55, 1.0), 1.0, 0.45)
        if size > 0.085 and kind != "twig":
            cut.top(SQUARES[kind + "_top"][0], p + d * (r + size * 0.45), up, size * 1.5, rng.uniform(0.0, 6.0), 0.4, 2, (1.0, 0.8), 0.3)


def solids(limbs, least=0.011):
    """The limbs as capsules, but for the thinnest tips: rows (ax, ay, az, bx, by, bz, radius)."""
    out = []
    for b in limbs:
        if b.r.max() < least:
            continue
        n = max(1, int(round(b.run / max(0.35, 3.0 * b.r.max()))))
        f = np.linspace(0.0, 1.0, n + 1)
        q = [b.at(x) for x in f]
        for (p0, _, r0), (p1, _, r1) in zip(q[:-1], q[1:]):
            if max(r0, r1) >= 0.7 * least:
                out.append([*p0, *p1, max(0.5 * (r0 + r1), 0.02)])
    return out


# ----------------------------------------------------------------- the trees
def roots(rng, at, r, n, reach, high):
    """The arched prop roots of a mangrove, from the trunk down into the ground."""
    out = []
    for i in range(n):
        az = i * math.tau / n + rng.uniform(-0.35, 0.35)
        d = np.array([math.cos(az), math.sin(az), 0.0])
        z = high * rng.uniform(0.65, 1.15)
        far = reach * rng.uniform(0.75, 1.25)
        q = r * rng.uniform(0.24, 0.32)
        rows = [(*(at + d * r * 0.45 + UP * z), q * 1.25), (*(at + d * far * 0.42 + UP * z * 1.10), q * 1.1), (*(at + d * far * 0.80 + UP * z * 0.62), q),
                (*(at + d * far + UP * 0.05), q * 0.95), (*(at + d * far * 1.06 - UP * 0.30), q * 0.9)]
        out.append(crook(rng, Limb(rows, True, None, "root", r)))
    return out


def tree(which, rng):
    """[Limb] of one of the trees."""
    out = []

    def limb(rows, every=0.0, reach=0.6, broken=True, hold=None, parent=0.0, much=1.0):
        b = crook(rng, Limb(rows, broken, hold, "limb", parent), much)
        out.append(b)
        if every > 0.0:
            out.extend(sprout(rng, b, every, reach))
        return b

    def perch(b, f, d, long=0.24, r=0.0090):
        """A thin twig off b at f, for a seahorse."""
        p, _, br = b.at(f)
        d = unit(np.asarray(d, float))
        rows = [(*(p + d * br * 0.3), r * 1.35), (*(p + d * (br + long * 0.35)), r * 1.05), (*(p + d * (br + long * 0.75) + UP * 0.01), r), (*(p + d * (br + long)), r * 0.8)]
        out.append(Limb(rows, True, 0.66, "perch", br))

    if which == "tree_0":               # a trunk that forks, as in the photo
        t = limb([(-0.03, -0.02, -0.50, 0.185), (0.0, 0.0, 0.0, 0.165), (0.08, 0.05, 0.45, 0.135), (0.22, 0.08, 0.92, 0.120), (0.36, 0.03, 1.38, 0.128), (0.42, 0.02, 1.52, 0.105)], much=0.6)
        a = limb([(0.36, 0.02, 1.34, 0.095), (0.16, 0.10, 1.74, 0.080), (-0.18, 0.22, 2.12, 0.064), (-0.34, 0.20, 2.58, 0.048), (-0.66, 0.32, 2.98, 0.034)], 0.40, 0.75, parent=0.12)
        b = limb([(0.38, 0.02, 1.36, 0.100), (0.80, -0.08, 1.84, 0.084), (1.25, -0.05, 2.28, 0.068), (1.78, 0.15, 2.58, 0.055), (2.42, 0.30, 2.62, 0.044), (3.05, 0.42, 2.30, 0.035), (3.62, 0.50, 1.66, 0.027), (3.92, 0.50, 1.02, 0.020)], 0.42, 0.7, parent=0.12)
        c = limb([(0.20, 0.06, 0.86, 0.070), (0.52, -0.46, 1.10, 0.058), (0.98, -1.12, 1.12, 0.050), (1.50, -1.78, 0.88, 0.043), (1.95, -2.32, 0.52, 0.036), (2.24, -2.68, 0.27, 0.019), (2.36, -2.83, 0.18, 0.0085)], 0.62, 0.35, hold=0.982, parent=0.11, much=0.5)
        d = limb([(0.12, 0.06, 0.62, 0.052), (-0.32, 0.52, 0.98, 0.044), (-0.95, 0.92, 1.12, 0.036), (-1.62, 1.18, 0.92, 0.029), (-2.18, 1.22, 0.46, 0.022), (-2.42, 1.20, 0.10, 0.015)], 0.50, 0.45, parent=0.12)
        limb([(-0.20, 0.22, 2.12, 0.040), (-0.62, -0.10, 2.36, 0.032), (-1.10, -0.32, 2.42, 0.024), (-1.62, -0.42, 2.20, 0.016)], 0.34, 0.45, parent=0.06)
        limb([(1.26, -0.05, 2.28, 0.040), (1.52, -0.52, 2.62, 0.031), (1.95, -0.92, 2.82, 0.022), (2.38, -1.05, 2.78, 0.013)], 0.34, 0.45, parent=0.07)
        perch(c, 0.62, (0.55, 0.40, 0.18))
        perch(c, 0.40, (-0.75, -0.35, 0.10), 0.20)
        perch(d, 0.66, (0.35, 0.90, 0.16), 0.22)
        perch(b, 0.90, (0.20, -0.90, 0.10), 0.22)
        out += roots(rng, np.array([0.02, 0.01, 0.0]), 0.16, 6, 0.80, 0.52)
    elif which == "tree_1":             # one that lies as it fell, its roots in the air
        t = limb([(-2.42, 0.0, 0.17, 0.215), (-1.25, 0.10, 0.16, 0.180), (-0.05, 0.02, 0.20, 0.158), (1.10, -0.12, 0.32, 0.130), (2.02, -0.10, 0.54, 0.100), (2.74, 0.10, 0.88, 0.074), (3.34, 0.36, 1.26, 0.050), (3.76, 0.52, 1.62, 0.030)], 0.75, 0.6, much=0.7)
        e = limb([(-0.20, 0.03, 0.24, 0.090), (-0.30, 0.36, 0.86, 0.072), (-0.12, 0.76, 1.46, 0.052), (0.18, 1.02, 2.04, 0.032)], 0.36, 0.7, parent=0.16)
        f = limb([(1.18, -0.12, 0.34, 0.070), (1.46, -0.56, 0.78, 0.056), (1.92, -1.12, 0.98, 0.046), (2.42, -1.66, 0.84, 0.036), (2.82, -2.10, 0.50, 0.021), (3.02, -2.32, 0.26, 0.0085)], 0.50, 0.42, hold=0.978, parent=0.13)
        limb([(-1.20, 0.10, 0.20, 0.070), (-1.05, -0.40, 0.62, 0.055), (-0.72, -0.95, 0.80, 0.043), (-0.25, -1.42, 0.62, 0.032), (0.10, -1.72, 0.22, 0.022), (0.18, -1.80, -0.05, 0.018)], 0.45, 0.40, parent=0.18)
        perch(e, 0.55, (0.80, -0.30, 0.15), 0.22)
        perch(f, 0.50, (0.50, 0.75, 0.12), 0.22)
        for i in range(9):              # the torn roots
            az = i * math.tau / 9 + rng.uniform(-0.3, 0.3)
            d = np.array([-0.45, math.cos(az), math.sin(az)])
            if d[2] < -0.75:
                continue
            long = rng.uniform(0.45, 0.95)
            q = rng.uniform(0.032, 0.056)
            at = np.array([-2.38, 0.0, 0.17]) + np.array([0.0, math.cos(az), math.sin(az)]) * 0.10
            d2 = unit(d + rng.normal(0.0, 0.25, 3) + np.array([-0.5, 0.0, -0.25]))
            limb([(*at, q * 1.35), (*(at + unit(d) * long * 0.4), q), (*(at + unit(d) * long * 0.7 + d2 * long * 0.15), q * 0.7), (*(at + unit(d) * long * 0.8 + d2 * long * 0.5), q * 0.35)], 0.22, 0.2, parent=0.2)
    elif which == "branch_0":           # a long pole propped on another, its worn end near the ground
        a = limb([(0.0, 0.0, 0.17, 0.0085), (0.12, 0.03, 0.24, 0.017), (0.34, 0.08, 0.36, 0.033), (0.92, 0.20, 0.66, 0.040), (1.56, 0.34, 0.98, 0.046), (2.20, 0.44, 1.26, 0.052), (2.62, 0.50, 1.42, 0.050)], 0.55, 0.40, hold=0.018, much=0.6)
        limb([(2.30, 1.10, -0.35, 0.058), (2.30, 0.86, 0.22, 0.052), (2.27, 0.52, 1.12, 0.045), (2.20, 0.20, 1.82, 0.032), (2.06, 0.05, 2.20, 0.020)], 0.45, 0.45, much=0.6)
        perch(a, 0.46, (-0.30, 0.90, 0.14), 0.22)
    elif which == "branch_1":           # an arch
        a = limb([(0.0, 0.0, -0.30, 0.046), (0.10, 0.02, 0.18, 0.044), (0.36, 0.06, 0.58, 0.042), (0.90, 0.10, 0.90, 0.038), (1.52, 0.04, 0.92, 0.034), (2.08, -0.10, 0.62, 0.028), (2.42, -0.20, 0.16, 0.021), (2.50, -0.24, -0.25, 0.018)], 0.42, 0.45)
        perch(a, 0.52, (0.20, -0.90, 0.16), 0.24)
        perch(a, 0.74, (0.30, 0.90, 0.10), 0.20)
    elif which == "branch_2":           # one that lies on the algae, its twigs up
        a = limb([(0.0, 0.0, 0.06, 0.046), (0.60, 0.10, 0.10, 0.040), (1.22, 0.0, 0.15, 0.033), (1.80, 0.15, 0.24, 0.024), (2.24, 0.32, 0.42, 0.013)], 0.24, 0.6)
        limb([(0.62, 0.10, 0.12, 0.030), (0.82, -0.32, 0.36, 0.024), (1.16, -0.66, 0.52, 0.018), (1.55, -0.86, 0.46, 0.011)], 0.26, 0.35, parent=0.04)
        perch(a, 0.70, (0.10, 0.90, 0.28), 0.20)
    else:                               # branch_3: a stump on its roots
        limb([(0.0, 0.0, -0.40, 0.120), (0.0, 0.0, 0.0, 0.108), (0.04, 0.02, 0.36, 0.094), (0.12, 0.0, 0.70, 0.088)], 0.0)
        limb([(0.05, 0.02, 0.42, 0.050), (-0.22, 0.20, 0.72, 0.040), (-0.46, 0.30, 1.10, 0.028), (-0.58, 0.32, 1.42, 0.016)], 0.28, 0.4, parent=0.09)
        out += roots(rng, np.zeros(3), 0.12, 7, 0.62, 0.40)
    return out


MIX = (("fluff", 5.0), ("rust", 2.2), ("moss", 2.0), ("grape", 0.7), ("twig", 0.5))
TREES = ("tree_0", "tree_1", "branch_0", "branch_1", "branch_2", "branch_3")


def build(which):
    """The wood and the fur of one, its solid parts and its holds [(point, along, radius)]."""
    rng = np.random.default_rng(8800 + TREES.index(which) * 411)
    limbs = tree(which, rng)
    wood, soft = Cut(), Cut()
    holds = []
    for b in limbs:
        bark(wood, rng, b)
        if b.kind != "perch":
            fur(soft, rng, b)
            tufts(soft, rng, b, 0.20 if b.kind in ("limb", "root") else 0.26, MIX)
        if b.hold is not None:
            p, t, r = b.at(b.hold)
            holds.append((p, t, r))
    return wood, soft, solids(limbs), holds
