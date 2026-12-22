"""The marine iguana of make_fauna.py (Amblyrhynchus cristatus), the only lizard that feeds in
the sea: the blunt face and the crown of cones, the comb down its back, the arms of a climber
and the tail of an eel. It stands on the ground GROUND below its origin; fauna.gdshader folds
its limbs back along the body when it swims (uniforms printed at the end), and turns its head.
"""
import math

import numpy as np

from fauna_common import (Patch, Skin, cells, curve, fbm, line_distance, mix, noise, path, rgb, smooth, unit)
from fauna_fish import Fish, eye_skin, hue

TAU = math.tau
LENGTH, CENTRE = 1.15, 0.27
GROUND = -0.056          # in lengths, like all that follows
SOOT, COAL, ASH, FROST = rgb("#171614"), rgb("#2b2925"), rgb("#55514a"), rgb("#a5a08f")
RUST, MOSS, CLAY, IVORY = rgb("#65412f"), rgb("#454c38"), rgb("#776d5e"), rgb("#c4b48e")
EYE = (0.0405, 0.0290, 0.0053)          # s, h, radius

#          x      s      h       half its width and its thickness
FORE = [[0.018, 0.152, -0.010, 0.0210, 0.0250], [0.050, 0.153, -0.009, 0.0205, 0.0240], [0.080, 0.163, 0.001, 0.0165, 0.0185], [0.101, 0.166, -0.003, 0.0148, 0.0160],
        [0.111, 0.149, -0.025, 0.0150, 0.0150], [0.117, 0.131, -0.0435, 0.0105, 0.0095], [0.120, 0.119, -0.0500, 0.0128, 0.0064], [0.122, 0.106, -0.0528, 0.0092, 0.0034]]
HIND = [[0.010, 0.374, -0.006, 0.0300, 0.0290], [0.036, 0.367, -0.005, 0.0290, 0.0285], [0.068, 0.348, 0.004, 0.0235, 0.0245], [0.097, 0.333, 0.004, 0.0175, 0.0185],
        [0.106, 0.352, -0.018, 0.0172, 0.0168], [0.112, 0.376, -0.0395, 0.0108, 0.0100], [0.121, 0.371, -0.0495, 0.0118, 0.0070], [0.132, 0.357, -0.0528, 0.0092, 0.0034]]
UPS = [[0, 0, 1], [0, 0, 1], [0, 0.1, 1], [0.6, 0.4, 0.7], [0.5, 0.7, 0.5], [0.2, 0.5, 0.8], [0, 0, 1], [0, 0, 1]]
JOINT = 3                # the row of the elbow and of the knee
#          where it leaves the hand (x, s), its way (degrees from ahead to the outside), how long
FINGERS = [[0.112, 0.112, -44, 0.021], [0.117, 0.107, -14, 0.031], [0.122, 0.106, 12, 0.036], [0.127, 0.109, 40, 0.033], [0.130, 0.116, 84, 0.022]]
TOES = [[0.122, 0.360, 2, 0.021], [0.127, 0.357, 24, 0.034], [0.132, 0.356, 44, 0.046], [0.136, 0.359, 63, 0.055], [0.126, 0.375, 112, 0.031]]


# ----------------------------------------------------------------- pieces that share a painting

def again(f, patch, painter, P, N, sway=0.0, limb=0.0, mirror=True):
    """One more piece with the painting of `patch`: points and normals (m, n, 3)."""
    m = f.model
    m.paint(patch, painter)
    uu, vv = np.meshgrid(patch.u, patch.v, indexing="ij")
    flip = np.sum(np.cross(P[1:, :-1] - P[:-1, :-1], P[:-1, 1:] - P[:-1, :-1]) * N[:-1, :-1]) < 0.0
    w, k = np.broadcast_to(sway, uu.shape).astype(float), np.full(uu.shape, float(limb))
    for side in (1.0, -1.0) if mirror else (1.0,):
        q = np.array([side, 1.0, 1.0])
        m._quads(m._vertices(P * q, N * q, patch, uu, vv, w, k), flip != (side < 0.0))


def rounded(pts, wide, thick, up, sides):
    """A round thing along pts (n, 3), in metres: half its width and its thickness at each, and
    which way its upper face looks."""
    T = unit(np.gradient(pts, axis=0))
    side = unit(np.cross(T, up))
    top = np.cross(side, T)
    a = np.linspace(0.0, 1.0, sides + 1)
    c, s = np.cos(a * TAU)[None, :, None], np.sin(a * TAU)[None, :, None]
    wide, thick = np.asarray(wide)[:, None, None], np.asarray(thick)[:, None, None]
    P = pts[:, None] + side[:, None] * c * wide + top[:, None] * s * thick
    N = unit(side[:, None] * c * thick + top[:, None] * s * wide)
    R, A = np.meshgrid(np.linspace(0.0, 1.0, len(pts)), a, indexing="ij")
    return P, N, R, A


def limb(f, name, rows, painter, px, number, n=19, sides=11):
    """An arm or a leg. UV2.x: 0..1 how much it follows the shoulder, 1..2 the elbow too."""
    rows = np.asarray(rows, float)
    fine = path(rows[:, :3], 400)
    at = [np.argmin(np.linalg.norm(fine - p, axis=1)) / 399.0 for p in rows[:, :3]]
    at[0], at[-1] = 0.0, 1.0
    r = np.linspace(0.0, 1.0, n)
    wide, thick = curve(np.column_stack([at, rows[:, 3:]]), r).T * f.L
    up = unit(np.column_stack([np.interp(r, at, np.asarray(UPS, float)[:, k]) for k in range(3)]))
    pts = f.place(*path(rows[:, :3], n).T)
    P, N, R, A = rounded(pts, wide, thick, up, sides)
    share = smooth(0.35 * at[1], 1.35 * at[1], r) + smooth(at[JOINT] - 0.055, at[JOINT] + 0.055, r)
    f.model.sheet(Patch(name, P, px, N=N, sway=share[:, None], phase=float(number), r=R, a=A, h=P[..., 2] / f.L, g=(A - 0.25) * TAU * (0.5 * (wide + thick))[:, None], x=R * np.linalg.norm(np.diff(pts, axis=0), axis=1).sum()), painter, mirror=True)


def digits(f, name, rows, number, painter, px):
    patch = None
    for x, s, turn, long in rows:
        a = math.radians(turn)
        go = np.array([math.sin(a), -math.cos(a)])               # x, s
        claw = 0.0125
        way = [(-0.010, 0.0095), (0.0, 0.0085), (0.34 * long, 0.0100), (0.70 * long, 0.0052), (0.93 * long, 0.0030), (long + 0.30 * claw, 0.0048), (long + 0.72 * claw, 0.0030), (long + claw, -0.0022)]
        pts = f.place(*np.array([(x + go[0] * d, s + go[1] * d, GROUND + h) for d, h in way]).T)
        thick = np.array([0.0052, 0.0050, 0.0046, 0.0044, 0.0040, 0.0030, 0.0017, 0.0002]) * f.L * (0.86 + 4.0 * long)
        P, N, R, A = rounded(pts, thick * 0.95, thick, np.tile([0.0, 0.0, 1.0], (len(way), 1)), 6)
        if patch is None:
            patch = Patch(name, P, px, u=np.array([0.0, 0.14, 0.32, 0.55, 0.70, 0.80, 0.92, 1.0]), N=N, r=np.array([0.0, 0.14, 0.32, 0.55, 0.70, 0.80, 0.92, 1.0])[:, None] * np.ones((1, 7)), a=A)
        again(f, patch, painter, P, N, 2.0, number)


def thorn(foot, up, along, long, thick, high, lean, sides=4):
    """A spine or a cone in metres: from its foot, `high` along up, leaning back along `along`."""
    r = np.array([0.0, 0.40, 0.75, 1.0])
    k = np.array([1.0, 0.74, 0.40, 0.03])
    a = np.linspace(0.0, 1.0, sides + 1) * TAU
    across = np.cross(up, along)
    c, s = np.cos(a)[None, :, None], np.sin(a)[None, :, None]
    mid = foot + up * (high * r)[:, None] + along * (lean * high * r ** 1.6)[:, None]
    P = mid[:, None] + (along * c * long + across * s * thick) * k[:, None, None]
    N = unit(along * c * thick + across * s * long + up * 0.12 * thick)
    return P, np.broadcast_to(N, P.shape).copy()


def comb(f):
    """The spines of the neck and the back, down to the end of the tail."""
    rng = np.random.default_rng(8)
    tall = [[0.066, 0.0070], [0.078, 0.0190], [0.092, 0.0270], [0.108, 0.0255], [0.124, 0.0165], [0.140, 0.0125], [0.17, 0.0135], [0.24, 0.0145], [0.31, 0.0125], [0.38, 0.0090], [0.48, 0.0082], [0.62, 0.0070], [0.78, 0.0048], [0.93, 0.0022]]
    kinds = []
    s = 0.066
    k = 0
    while s < 0.93:
        high = float(curve(tall, np.array(s))) * rng.uniform(0.78, 1.12)
        long = 0.0026 + 0.085 * high
        e = 0.003
        foot = f.place(0.0, s, float(f.top(np.array(s))) - 0.0035)
        along = unit(f.place(0.0, s + e, float(f.top(np.array(s + e)))) - f.place(0.0, s - e, float(f.top(np.array(s - e)))))
        up = unit(np.array([rng.normal(0.0, 0.05), along[2] * -1.0 if along[1] < 0 else along[2], abs(along[1])]))
        P, N = thorn(foot, up, along, long * f.L, 0.0011 * f.L + 0.05 * high * f.L, (high + 0.0035) * f.L, rng.uniform(0.35, 0.60))
        if len(kinds) < 4:
            R = np.array([0.0, 0.40, 0.75, 1.0])[:, None] * np.ones((1, P.shape[1]))
            kinds.append(Patch("spine%d" % k, P, (44, 26), N=N, r=R, a=np.linspace(0.0, 1.0, P.shape[1])[None] * np.ones((4, 1)), own=np.full_like(R, float(k))))
        again(f, kinds[k % len(kinds)], horn, P, N, mirror=False)
        s += max(long * 1.55, 0.0056)
        k += 1


def crown(f):
    """The cones on the top of its head, the tallest between the eyes and the neck."""
    rng = np.random.default_rng(5)
    patch = None
    for s in np.arange(0.013, 0.081, 0.0064):
        for k, scale in ((0.99, 1.0), (0.94, 1.0), (0.82, 0.80)):
            at = s + rng.uniform(-0.0012, 0.0012) + 0.0031 * (k < 0.98) * (k > 0.9)
            c, t = float(f.middle(np.array(at))), float(f.top(np.array(at)))
            h = c + (t - c) * min(k + rng.uniform(-0.02, 0.02), 0.995)
            if math.hypot((at - EYE[0]) / 0.0092, (h - EYE[1]) / 0.0074) < 1.0:
                continue                                         # not on the eye
            P0, N0 = f.skin(np.array(at), np.array(h), -0.0012)
            N0 = unit(N0 * (1.0, 1.0, 1.0) + (0.0, -0.25, 0.35))
            back = unit(np.array([0.0, -1.0, 0.0]) + N0 * N0[1])
            size = scale * rng.uniform(0.75, 1.30) * (0.50 + 0.85 * math.exp(-((at - 0.060) / 0.019) ** 2))
            P, N = thorn(P0, N0, back, 0.0037 * size * f.L, 0.0034 * size * f.L, 0.0092 * size * f.L, 0.22, sides=5)
            if patch is None:
                R = np.array([0.0, 0.40, 0.75, 1.0])[:, None] * np.ones((1, P.shape[1]))
                patch = Patch("cone", P, (48, 48), N=N, r=R, a=np.linspace(0.0, 1.0, P.shape[1])[None] * np.ones((4, 1)))
            again(f, patch, cone, P, N)


# ----------------------------------------------------------------- the painting

def horn(t):
    """A spine of the comb: dark at its foot, then the colour of old bone, worn and stained."""
    grain = fbm(t.a * 9.0 + 7.0 * t.own, t.r * 2.2, 0.0, 3, 3)
    c = mix(COAL, mix(CLAY * 0.9, IVORY, (0.12 + 0.20 * t.own) * smooth(0.0, 0.5, t.r) + 0.35 * smooth(0.45, 1.0, t.r)), smooth(0.14, 0.72, t.r + 0.40 * (grain - 0.5)))
    c = c * (0.66 + 0.55 * grain)[..., None]
    c = mix(c, MOSS, 0.35 * smooth(0.55, 0.75, noise(t.a * 3.0 + 3.1 * t.own, t.r * 3.0, 0.0, 6)))
    return Skin(c, 0.0010 * grain, thin=0.25 * smooth(0.3, 1.0, t.r), rough=0.50)


def cone(t):
    grain = fbm(t.a * 8.0, t.r * 3.0, 0.0, 13, 3)
    c = mix(COAL * 0.8, FROST, smooth(0.12, 0.85, t.r + 0.4 * (grain - 0.5)) * 0.85) * (0.70 + 0.5 * grain)[..., None]
    return Skin(c, 0.0008 * grain, rough=0.62)


def beads(a, b, seed, jitter=0.55):
    """Small round scales: how high each stands (0..1), a number of its own, and the skin between."""
    f1, f2, who, _, _ = cells(a, b, seed, jitter)
    gap = smooth(0.03, 0.30, f2 - f1)
    return gap * (1.0 - 0.55 * f1), who, gap, f1


def ground(s, h, seed):
    """The drift of its tones: soot and ash, stained with rust and with the green of algae."""
    c = mix(COAL, ASH, np.clip(0.10 + 1.5 * (fbm(s * 9.0, h * 13.0, 0.0, seed, 4) - 0.36), 0.0, 1.0))
    c = mix(c, RUST, 0.62 * smooth(0.47, 0.72, fbm(s * 15.0 + 3.0, h * 20.0, 0.0, seed + 1, 5, 0.62)))
    return mix(c, MOSS, 0.42 * smooth(0.48, 0.70, fbm(s * 13.0 + 9.0, h * 17.0, 0.0, seed + 2, 5, 0.6)))


def hide(f):
    L = f.L

    def paint(t):
        s, h = t.s, t.h
        flank = smooth(0.115, 0.165, s) * smooth(0.46, 0.39, s) * smooth(-0.046, -0.026, h) * smooth(0.050, 0.030, h)
        tail = smooth(0.395, 0.455, s)
        head = smooth(0.082, 0.066, s)
        dull = mix(SOOT * 1.35, ASH * 0.92, np.clip(1.4 * (hue(t, 7, 6.0) - 0.22), 0.0, 1.0))
        c = mix(dull, ground(s, h, 21), 0.35 + 0.65 * flank)
        c = mix(c, CLAY * 0.86, 0.75 * smooth(-0.022, -0.040, h - 0.004 * tail) * (1.0 - 0.6 * tail) * smooth(0.02, 0.06, s))        # the belly and the throat
        c = mix(c, rgb("#54483c") * (0.72 + 0.56 * fbm(s * 34.0, h * 20.0, 0.0, 4, 3))[..., None], 0.60 * tail)
        c = mix(c, SOOT * 1.3, 0.45 * smooth(0.026, 0.046, h) * (1.0 - head))

        # three kinds of scales: beads on the body, keeled plates in rings on the tail, pyramids on the head
        d1, w1, g1, _ = beads(t.x / 0.0036, t.g / 0.0034, 3)
        row = t.x / 0.0060
        k = t.g / 0.0040 + 0.5 * np.mod(np.floor(row), 2.0)
        u, v = row - np.floor(row), k - np.floor(k)
        g2 = smooth(0.0, 0.16, u) * smooth(1.0, 0.90, u) * smooth(0.0, 0.14, v) * smooth(1.0, 0.86, v)
        d2 = g2 * (0.45 + 0.35 * u + 0.45 * np.exp(-((v - 0.5) / 0.16) ** 2))
        w2 = np.modf(np.abs(np.sin(np.floor(row) * 12.99 + np.floor(k) * 78.23) * 43758.5))[0]
        high = smooth(-0.004, 0.016, h)                                # larger ones on the crown
        d3a, w3a, g3a, f3a = beads(t.x / 0.0078, t.g / 0.0074, 9, 0.8)
        d3b, w3b, g3b, f3b = beads(t.x / 0.0044, t.g / 0.0042, 10, 0.75)
        d3, w3, g3, f3 = (mix(b, a, high) for a, b in ((d3a, d3b), (w3a, w3b), (g3a, g3b), (f3a, f3b)))
        peak = g3 * np.maximum(1.0 - 1.45 * f3, 0.0)
        d, who, gap = (mix(mix(a, b, tail), e, head) for a, b, e in ((d1, d2, 0.45 * d3 + 0.75 * peak), (w1, w2, w3), (g1, g2, g3)))
        c = c * (0.62 + 0.30 * gap + 0.24 * (who - 0.5) + 0.20 * d)[..., None]
        c = mix(c, FROST, 0.50 * smooth(0.40, 0.95, peak) * head * (0.35 + 0.65 * high))            # salt and algae whiten the tips
        dust = smooth(0.55, 0.72, fbm(s * 22.0, t.g * 24.0, 0.0, 41, 4)) * (1.0 - head)
        c = mix(c, FROST * 0.9, 0.34 * dust * smooth(0.55, 0.95, d))
        lift = 0.0011 * d1 * (1.0 - tail) * (1.0 - head) + 0.0015 * d2 * tail * (1.0 - head) + (0.0012 * d3 + 0.0030 * peak * (0.4 + 0.6 * high)) * head

        # the loose skin of the neck and along the flank
        neck = smooth(0.074, 0.088, s) * smooth(0.150, 0.128, s) * smooth(0.036, 0.018, h) * (0.25 + 1.1 * noise(s * 60.0, h * 34.0, 0.0, 17))
        fold = np.sin(s * 330.0 + 11.0 * noise(s * 26.0, h * 30.0, 0.0, 12) + 46.0 * h)
        side = np.exp(-((h + 0.024 + 0.006 * np.sin(s * 40.0)) / 0.0045) ** 2) * smooth(0.15, 0.19, s) * smooth(0.36, 0.32, s)
        c = c * (1.0 + 0.20 * fold * neck - 0.22 * side)[..., None]
        lift = lift + 0.0026 * fold * neck - 0.0050 * side

        # the mouth, a long line that rises to its corner, between two rows of square scales
        d, at, up = line_distance(s, h, path([(-0.002, -0.0040), (0.010, -0.0058), (0.024, -0.0062), (0.036, -0.0040), (0.047, 0.0004), (0.056, 0.0022)], 36), 0.05)
        ends = smooth(1.0, 0.94, at)
        lip = smooth(0.0072, 0.0058, d) * ends
        k = at * 17.0 + 0.4 * (up > 0.0) + 0.5 * noise(at * 9.0, 0.0, 0.0, 18)
        part = np.abs(k - np.round(k))
        square = smooth(0.02, 0.16, part) * smooth(0.0004, 0.0018, d) * smooth(0.0072, 0.0052, d)
        c = mix(c, dull * (0.72 + 0.42 * square + 0.20 * (noise(k, up, 0.0, 19) - 0.5))[..., None], 0.80 * lip)
        lift = lift * (1.0 - lip) + 0.0013 * square * lip
        line = np.exp(-(d / 0.0008) ** 2) * ends
        c = mix(c, SOOT * 0.45, 0.85 * line)
        # the nostril, on top of the snout and looking up and out
        hole = np.hypot((s - 0.0072) / 0.0027, (h - 0.0205) / 0.0022)
        c = mix(c, ASH * 0.85, 0.5 * smooth(1.9, 1.3, hole))
        c = mix(c, SOOT * 0.3, 0.96 * smooth(1.05, 0.75, hole))
        lift = lift * smooth(1.0, 1.9, hole) + 0.0016 * np.exp(-((hole - 1.35) / 0.35) ** 2) - 0.0040 * smooth(1.05, 0.5, hole)
        # the ear, a bare drum behind the corner of the mouth
        drum = np.hypot((s - 0.0705 + 0.18 * (h - 0.0160)) / 0.0040, (h - 0.0160) / 0.0066)
        c = mix(c, mix(SOOT, CLAY, 0.22 + 0.16 * smooth(0.7, 0.0, drum)) * (0.80 + 0.35 * noise(s * 700.0, h * 700.0, 0.0, 9))[..., None], 0.90 * smooth(1.15, 0.80, drum))
        lift = lift * smooth(0.95, 1.12, drum) - 0.0030 * smooth(1.05, 0.80, drum) + 0.0014 * np.exp(-((drum - 1.18) / 0.14) ** 2)
        # wrinkled lids
        ring = np.hypot((s - EYE[0]) / EYE[2], (h - EYE[1]) / (0.93 * EYE[2]))
        lid = smooth(1.95, 1.55, ring)
        bead, _, seam, _ = beads(t.x / 0.0030, t.g / 0.0030, 30)
        c = mix(c, mix(COAL, ASH, 0.75) * (0.62 + 0.30 * seam + 0.18 * np.cos(ring * 17.0))[..., None], 0.80 * lid)
        lift = lift * (1.0 - lid) + lid * (0.0008 * bead + 0.0011 * np.cos(ring * 17.0))
        c = mix(c, SOOT * 0.6, 0.8 * smooth(1.18, 1.02, ring))
        return Skin(c, lift, rough=0.56 - 0.10 * (1.0 - gap) + 0.10 * line)
    return paint


def arm(f, seed):
    """The skin of a limb: coarse beads above, finer and paler in the bend, dark hands."""
    def paint(t):
        c = ground(t.x * 2.1 + 0.3 * seed, t.g * 2.4, 50 + seed)
        c = mix(c, SOOT * 1.6, 0.70 * smooth(0.58, 0.82, t.r))
        under = smooth(0.62, 0.78, t.a) * smooth(1.0, 0.88, t.a)                    # what looks down or to the body
        c = mix(c, CLAY * 0.75, 0.45 * under)
        d1, who, gap, _ = beads(t.x / 0.0042, t.g / 0.0038, seed)
        d2, w2, g2, _ = beads(t.x / 0.0032, t.g / 0.0030, seed + 1)
        d, who, gap = (mix(a, b, under) for a, b in ((d1, d2), (who, w2), (gap, g2)))
        c = c * (0.62 + 0.30 * gap + 0.26 * (who - 0.5) + 0.20 * d)[..., None]
        c = mix(c, FROST * 0.9, 0.30 * smooth(0.55, 0.72, fbm(t.x * 26.0, t.g * 26.0, 0.0, seed + 4, 4)) * smooth(0.5, 0.95, d))
        fold = np.sin(t.x * 330.0 + 5.0 * noise(t.x * 40.0, t.g * 30.0, 0.0, seed + 6))
        bend = np.exp(-((t.r - 0.50) / 0.11) ** 2)
        c = c * (1.0 + 0.16 * fold * bend)[..., None]
        return Skin(c, 0.0014 * d + 0.0016 * fold * bend, rough=0.55)
    return paint


def finger(t):
    """Rings of scales and a long black claw."""
    ring = t.r * 24.0
    cut = smooth(0.0, 0.18, ring - np.floor(ring)) * smooth(1.0, 0.86, ring - np.floor(ring))
    c = mix(SOOT * 1.5, ASH * 0.9, 0.55 * noise(ring * 0.7, t.a * 5.0, 0.0, 3)) * (0.55 + 0.55 * cut)[..., None]
    nail = smooth(0.735, 0.755, t.r)
    streak = noise(t.a * 16.0, t.r * 4.0, 0.0, 8)
    c = mix(c, mix(rgb("#0f0d0b"), rgb("#4b3d2c"), 0.55 * streak * smooth(1.0, 0.8, t.r)), nail)
    return Skin(c, 0.0009 * cut * (1.0 - nail) + 0.0002 * streak * nail, rough=mix(0.55, 0.28, nail))


# ----------------------------------------------------------------- the animal

def carve(S, F, X, H):
    """The ledge of the brow over the hollow of the eye, the jowls, the flat crown."""
    near = np.exp(-((S - 0.041) / 0.0115) ** 2)
    brow = near * np.exp(-((F - 0.98) / 0.20) ** 2)
    hollow = near * np.exp(-((F - 0.52) / 0.20) ** 2)
    jowl = np.exp(-((S - 0.060) / 0.012) ** 2) * np.exp(-((F + 0.30) / 0.42) ** 2)
    snout = np.exp(-((S - 0.012) / 0.012) ** 2) * np.exp(-((F - 0.70) / 0.35) ** 2)          # square at the corners
    out = 0.0040 * brow - 0.0012 * hollow + 0.0036 * jowl + 0.0022 * snout
    return X + out * (np.cos(F) > 0.05), H + 0.0018 * brow + 0.0012 * snout


def iguana():
    """Marine iguana of Santa Cruz (A. cristatus hassi): a male of 1.15 m, charcoal stained with
    rust and green, pale cones on its head and a comb the colour of old bone."""
    rings = [0.0005, 0.002, 0.005, 0.009, 0.014, 0.020, 0.027, 0.034, 0.041, 0.048, 0.056, 0.064, 0.073, 0.083, 0.094, 0.106, 0.120, 0.136, 0.155, 0.178, 0.205, 0.235, 0.265, 0.295, 0.325, 0.352, 0.376, 0.398,
             0.420, 0.450, 0.490, 0.540, 0.600, 0.660, 0.720, 0.780, 0.840, 0.900, 0.950, 0.985, 1.0]
    f = Fish("iguana", LENGTH,
             top=[[0, 0.0], [0.0012, 0.0140], [0.0036, 0.0236], [0.008, 0.0296], [0.015, 0.0330], [0.025, 0.0372], [0.037, 0.0432], [0.049, 0.0470], [0.062, 0.0478], [0.075, 0.0455], [0.090, 0.0418], [0.106, 0.0408], [0.124, 0.0420],
                  [0.146, 0.0455], [0.18, 0.0500], [0.23, 0.0535], [0.28, 0.0530], [0.33, 0.0475], [0.375, 0.0395], [0.41, 0.0335], [0.45, 0.0300], [0.53, 0.0268], [0.65, 0.0222], [0.78, 0.0165], [0.90, 0.0095], [0.97, 0.0045], [1.0, 0.0018]],
             bottom=[[0, 0.0], [0.0012, -0.0085], [0.0040, -0.0135], [0.010, -0.0170], [0.024, -0.0210], [0.042, -0.0255], [0.060, -0.0300], [0.080, -0.0330], [0.100, -0.0332], [0.120, -0.0335], [0.15, -0.0372], [0.19, -0.0430], [0.24, -0.0470],
                     [0.29, -0.0465], [0.34, -0.0415], [0.38, -0.0340], [0.41, -0.0300], [0.45, -0.0272], [0.53, -0.0242], [0.65, -0.0202], [0.78, -0.0147], [0.90, -0.0085], [0.97, -0.0042], [1.0, -0.0018]],
             wide=[[0, 0.0], [0.0012, 0.0125], [0.0040, 0.0196], [0.010, 0.0240], [0.022, 0.0268], [0.036, 0.0292], [0.052, 0.0328], [0.067, 0.0338], [0.082, 0.0312], [0.097, 0.0300], [0.113, 0.0335], [0.137, 0.0440], [0.17, 0.0570], [0.21, 0.0670],
                   [0.26, 0.0705], [0.31, 0.0645], [0.355, 0.0490], [0.385, 0.0365], [0.41, 0.0290], [0.45, 0.0232], [0.53, 0.0175], [0.65, 0.0118], [0.78, 0.0076], [0.90, 0.0045], [0.97, 0.0025], [1.0, 0.0010]],
             mid=[[0, 0.004], [0.03, 0.005], [0.06, 0.003], [0.10, 0.0], [0.20, -0.012], [0.30, -0.012], [0.40, 0.0], [1.0, 0.0]], full=(2.0, 2.35), tex=(2048, 1024), px=(2020, 540), half=15, rings=np.array(rings), centre=CENTRE)
    f.body(hide(f), edge=False, carve=carve)
    limb(f, "fore", FORE, arm(f, 2), (430, 250), 1.0)
    limb(f, "hind", HIND, arm(f, 5), (470, 290), 2.0)
    digits(f, "finger", FINGERS, 1.0, finger, (230, 56))
    digits(f, "toe", TOES, 2.0, finger, (270, 56))
    comb(f)
    crown(f)
    f.eye(*EYE, lambda t: eye_skin(t, (0.27, 0.16, 0.085), (0.10, 0.062, 0.036), pupil=0.50, skin=tuple(SOOT), dark_top=0.65, glow=(0.36, 0.24, 0.13)), bulge=0.40, px=128, out=-0.0006)
    f.save()
    swimming(f)


def swimming(f):
    """How the limbs lie along the body when it swims, for the uniforms of fauna.gdshader: where
    they turn (metres, Godot's axes) and by how much (axis x radians, the right ones)."""
    def godot(row):
        return np.array([row[0], row[2], row[1] - f.centre]) * f.L

    def turn(a, b):
        """The rotation that takes the frame of the directions a to that of b."""
        def frame(p, q):
            x = unit(np.asarray(p, float))
            z = unit(np.cross(x, np.asarray(q, float)))
            return np.stack([x, np.cross(z, x), z], axis=1)
        m = frame(*b) @ frame(*a).T
        angle = math.acos(np.clip((np.trace(m) - 1.0) * 0.5, -1.0, 1.0))
        return np.array([m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1]]) / (2.0 * math.sin(angle)) * angle
    for name, rows, upper, lower, palm in (("fore", FORE, (0.42, -0.22, 0.88), (-0.22, -0.16, 0.96), (0.60, -0.10, 0.80)), ("hind", HIND, (0.40, -0.12, 0.90), (-0.42, -0.14, 0.90), (0.90, -0.12, 0.45))):
        root, joint, wrist, tip = (godot(rows[k]) for k in (1, JOINT, 5, 7))
        up = (0.0, 1.0, 0.0)
        a = turn((joint - root, up), (upper, up))
        b = turn((wrist - joint, tip - wrist), (lower, palm))
        print("  iguana %s: root %s, joint %s, tuck %s and %s" % (name, *(np.array2string(v, precision=3, separator=", ") for v in (root, joint, a, b))))


SPECIES = {"iguana": iguana}
