"""The Galápagos penguin (Spheniscus mendiculus) of make_fauna.py.

Modelled as it swims: the neck drawn in, the feet behind it, the flippers held out. All the
rest is done by shaders/penguin.gdshader (#define BIRD): it raises and turns the head on its
neck, folds the flippers against the flanks, and turns the feet down and forward when it
stands up on land. Measured on photographs: 47 cm from the bill to the tail with the neck
drawn in, 11.5 cm through the breast.

UV2 (part = its second number): 0 what does not move by itself, 1 a flipper, 2 a foot, 3 the
bill below and the chin (the first number: how much they turn with the jaw), 8 the tail.
"""
import math

import numpy as np

from fauna_common import Patch, Skin, cells, curve, fbm, line_distance, mix, noise, rgb, scales, smooth, unit
from fauna_fish import Fish, groove
from fauna_wraith import loft

L = 0.385                    # metres from the front of the face, where the bill comes out, to the rump
HINGE = (0.019, -0.003)      # of the jaw: metres behind the front of the face, and up
NECK = (0.136, 0.076)        # where the neck begins, going forward, and how long it is
EYE = (0.0210, 0.0088)
RINGS = [0.0003, 0.0012, 0.003, 0.006, 0.010, 0.015, 0.0205, 0.0265, 0.033, 0.040, 0.047, 0.0545, 0.062, 0.069, 0.076, 0.083, 0.090, 0.097, 0.104, 0.111, 0.118, 0.126,
         0.135, 0.146, 0.158, 0.172, 0.188, 0.205, 0.223, 0.242, 0.262, 0.282, 0.302, 0.320, 0.336, 0.350, 0.362, 0.372, 0.380, 0.385]
TOP = [[0, 0.003], [0.003, 0.0112], [0.007, 0.0140], [0.012, 0.0174], [0.020, 0.0220], [0.032, 0.0262], [0.045, 0.0280], [0.060, 0.0280], [0.078, 0.0272], [0.098, 0.0286], [0.120, 0.0330],
       [0.150, 0.0410], [0.185, 0.0482], [0.225, 0.0520], [0.265, 0.0505], [0.305, 0.0442], [0.340, 0.0345], [0.365, 0.0240], [0.385, 0.0150]]
BOTTOM = [[0, -0.004], [0.003, -0.0100], [0.007, -0.0118], [0.012, -0.0142], [0.024, -0.0190], [0.040, -0.0220], [0.060, -0.0250], [0.082, -0.0292], [0.105, -0.0370], [0.130, -0.0470],
          [0.160, -0.0565], [0.195, -0.0628], [0.235, -0.0625], [0.275, -0.0545], [0.310, -0.0425], [0.340, -0.0290], [0.365, -0.0120], [0.385, 0.0020]]
WIDE = [[0, 0.0], [0.003, 0.0086], [0.007, 0.0106], [0.012, 0.0136], [0.020, 0.0174], [0.032, 0.0208], [0.045, 0.0224], [0.060, 0.0230], [0.078, 0.0240], [0.098, 0.0286], [0.120, 0.0375],
        [0.150, 0.0498], [0.185, 0.0575], [0.225, 0.0592], [0.265, 0.0555], [0.305, 0.0462], [0.340, 0.0340], [0.365, 0.0225], [0.385, 0.0130]]

BLACK, SLATE, TIP, BROWN = rgb("#161517"), rgb("#212226"), rgb("#747780"), rgb("#2a2521")
WHITE, CREAM = rgb("#dedbd1"), rgb("#bdb4a2")
PINK, HORN, FLESH = rgb("#a8766d"), rgb("#1b191b"), rgb("#6b3e39")


def lengths(rows):
    return [[v / L for v in r] for r in rows]


def signed(x, y, pts, reach=None):
    """Metres from a line: positive to its left as it goes."""
    d, _, side = line_distance(x, y, pts, reach)
    return d * side


# ---------------------------------------------------------------- the skin ---

def plumage(x, y, dark, seed, long=0.0040, wide=0.0030, tips=1.0):
    """Short stiff feathers in rows, of which little shows but a pale dash at the tip of each:
    colour and relief (m)."""
    x = x + 0.0016 * (noise(x / 0.009, y / 0.009, 0.0, seed) - 0.5) + 0.0010 * (noise(x / 0.0035, y / 0.0035, 0.0, seed + 6) - 0.5)
    y = y + 0.0016 * (noise(x / 0.010, y / 0.010, 0.0, seed + 1) - 0.5)
    edge, along, across, r1, r2 = scales(x / long, y / wide, cover=1.5, seed=seed)
    dash = smooth(0.30, 0.70, along) * smooth(1.0, 0.80, edge) * smooth(0.75, 0.25, np.abs(across))
    clump = fbm(x / 0.034, y / 0.016, 0.0, seed + 2, 3)
    barbs = noise(x / 0.0026, y / 0.0005, 0.0, seed + 3)
    c = np.asarray(dark) * (0.80 + 0.12 * r1 + 0.16 * barbs + 0.34 * (clump - 0.5))[..., None]
    c = mix(c, TIP * (0.60 + 0.7 * r2)[..., None], 0.46 * tips * dash * smooth(0.25, 0.75, clump + 0.55 * (r2 - 0.5)))
    return c, 0.00010 * (1.0 - edge) + 0.00004 * barbs + 0.0008 * (clump - 0.5)


def velvet(x, y, dark, seed):
    """The feathers of the head, so short and thin that they look like the pile of a cloth."""
    pile = fbm(x / 0.0036, y / 0.00055, 0.0, seed, 3)
    soft = fbm(x / 0.012, y / 0.006, 0.0, seed + 1, 3)
    c = np.asarray(dark) * (0.62 + 0.52 * pile + 0.30 * (soft - 0.5) * 2.0)[..., None]
    return mix(c, TIP * 0.8, 0.13 * smooth(0.62, 0.85, pile)), 0.00005 * pile + 0.00035 * (soft - 0.5)


def ragged(x, y, seed, big=0.0050, fine=0.0040):
    """How far the edge of a patch of feathers wanders (m): in lobes, and feather by feather."""
    return big * (fbm(x / 0.015, y / 0.009, 0.0, seed, 3) - 0.5) * 2.0 + fine * (noise(x / 0.0062, y / 0.0012, 0.0, seed + 4) - 0.5) * 2.0


def coat(t):
    d, g = t.x, t.g                    # metres behind the face, and round the body from its widest line
    v = t.t * t.girth                  # and round it from the middle of the belly
    head = smooth(0.100, 0.060, d)
    base = mix(SLATE, BLACK, head)
    base = mix(base, BROWN, (0.75 * smooth(0.055, 0.080, d) * smooth(0.150, 0.110, d) * smooth(0.005, -0.020, g)))
    # rows of stiff feathers on the back, a velvet on the head
    big, h1 = plumage(d, g, base, 11)
    small, h2 = velvet(d, g, base, 31)
    k = smooth(0.080, 0.135, d + 0.03 * (fbm(d / 0.02, g / 0.02, 0.0, 33, 3) - 0.5))
    c, relief = mix(small, big, k), h2 * (1.0 - k) + h1 * k
    down = fbm(d / 0.0055, g / 0.0014, 0.0, 41, 3)
    white = WHITE * (0.88 + 0.16 * down)[..., None]
    white = mix(white, CREAM, 0.55 * smooth(0.30, 0.37, d) + 0.22 * smooth(0.55, 0.8, fbm(d / 0.05, v / 0.04, 0.0, 43, 3)))
    rag = ragged(d, g, 51)

    # the belly, its edge against the collar and down the flanks
    border = [(0.106, -0.010), (0.1075, 0.012), (0.113, 0.026), (0.122, 0.040), (0.138, 0.053), (0.160, 0.066), (0.200, 0.078), (0.250, 0.075), (0.300, 0.058), (0.335, 0.040), (0.356, 0.024), (0.370, 0.010), (0.376, -0.010)]
    inside = -signed(d, v, border) + rag
    belly = smooth(-0.0010, 0.0012, inside)
    # beyond a dark band, a thin line of white, broken here and there, runs down the flank
    along = smooth(0.140, 0.165, d) * smooth(0.352, 0.325, d)
    flank = smooth(0.0032, 0.0012, np.abs(inside + 0.0128 + 0.6 * rag)) * along * smooth(0.30, 0.44, fbm(d / 0.020, v / 0.03, 0.0, 57, 3))
    # and another, all specks, across the collar
    speck = noise(d / 0.0052, g / 0.0017, 0.0, 61)
    collar = smooth(0.0040, 0.0008, np.abs(inside + 0.0095 + 0.8 * rag)) * smooth(0.150, 0.118, d) * smooth(0.42, 0.58, speck + 0.20 * smooth(0.040, 0.0, v))
    # the narrow line round the black cheek, from over the eye to the throat
    line = [(0.0230, 0.0150), (0.0290, 0.0180), (0.0370, 0.0186), (0.0460, 0.0156), (0.0530, 0.0092), (0.0565, 0.0010), (0.0555, -0.0072), (0.0495, -0.0146), (0.0400, -0.0204), (0.0300, -0.0258), (0.0215, -0.0305)]
    hair = noise(d / 0.0042, g / 0.0007, 0.0, 63)
    far, at, _ = line_distance(d - 0.0030 * (hair - 0.5), g + 0.30 * rag, line, 0.012)
    wide = curve([[0, 0.0008], [0.12, 0.0013], [0.45, 0.0015], [0.70, 0.0024], [0.90, 0.0032], [1, 0.0026]], at)
    cheek = smooth(1.45, 0.45, (far + 0.0010 * (noise(d / 0.0040, g / 0.0010, 0.0, 65) - 0.5) * 2.0) / wide) * smooth(-0.02, 0.08, at) * smooth(0.10, 0.42, hair + 0.35 * (at - 0.2))
    chin = smooth(-0.0135, -0.0165, t.h * L + 0.25 * rag) * smooth(0.024, 0.017, d) * 0.85
    pale = np.maximum.reduce([belly, 0.92 * flank, 0.95 * collar, 0.96 * cheek, chin])
    # a few black feathers in the white
    rng = np.random.default_rng(8)
    fleck = np.zeros_like(d)
    for i in range(8):
        a, b, r = rng.uniform(0.130, 0.30), rng.uniform(0.026, 0.064), rng.uniform(0.0008, 0.0019)
        fleck = np.maximum(fleck, smooth(1.3, 0.4, np.hypot((d - a) / 1.9, v - b) / r + 1.3 * (speck - 0.5)))
    pale = pale * (1.0 - 0.88 * fleck)
    c = mix(c, white, pale)
    relief = mix(relief, 0.00016 * down + 0.0007 * (fbm(d / 0.030, v / 0.014, 0.0, 67, 3) - 0.5), pale)

    # bare pink skin from the corner of the bill to the eye, and round it
    bare, at, _ = line_distance(d, g, [(-0.004, 0.0000), (0.006, 0.0006), (0.012, 0.0024), (0.017, 0.0048)], 0.012)
    skin = smooth(0.0012, -0.0010, bare - curve([[0, 0.0050], [0.5, 0.0030], [1, 0.0016]], at) + 0.0016 * (hair - 0.5) * 2.0) * smooth(0.22, 0.45, hair + 0.9 * smooth(0.013, 0.004, d))
    e = np.hypot(d - EYE[0], (g - 0.0072) * 1.05)
    lid = smooth(0.0068, 0.0056, e + 0.0012 * (hair - 0.5)) * (0.45 + 0.55 * noise(d / 0.004, g / 0.004, 0.0, 69))
    wrinkle = noise(d / 0.0012, g / 0.0006, 0.0, 71)
    pink = PINK * (0.62 + 0.42 * wrinkle)[..., None]
    c = mix(c, pink, 0.86 * skin)
    c = mix(c, mix(pink, BLACK, 0.40), 0.80 * lid * (1.0 - skin))
    c = mix(c, BLACK * 0.8, 0.70 * np.exp(-((e - 0.0048) / 0.0006) ** 2))
    relief = relief + 0.0005 * lid + 0.0002 * wrinkle * np.maximum(skin, lid)
    # what shows of the throat when the bill is open
    deep = smooth(0.0036, 0.0022, d) * smooth(0.0085, 0.0065, np.abs(t.h * L))
    c = mix(c, FLESH * (0.55 + 0.4 * noise(d / 0.0010, g / 0.0016, 0.0, 73))[..., None], deep)
    rough = mix(mix(0.62, 0.70, pale), 0.36, np.maximum(skin, np.maximum(lid, deep)))
    return Skin(c, relief, rough=rough)


def eye_skin(t):
    """A dark red-brown eye with a large pupil."""
    d = np.hypot(t.ex, t.ey)
    spokes = fbm(np.arctan2(t.ey, t.ex) * 5.0, d * 3.0, 0.0, 9, 3)
    c = mix(rgb("#44251c"), rgb("#1f0f0b"), smooth(0.58, 0.88, d)) * (0.65 + 0.55 * spokes)[..., None]
    c = mix(c, np.array([0.005, 0.005, 0.006]), smooth(0.60, 0.53, d))
    c = mix(c, BLACK * 0.6, smooth(0.80, 0.94, d))
    return Skin(c, 0.0, alpha=smooth(1.062, 1.035, d), rough=mix(0.08, 0.45, smooth(0.86, 1.0, d)))


# ---------------------------------------------------------------- the bill ---

def bill(f):
    """Two horny sheaths, each closed all round: the one above ends in a hook, the one below
    is a trough that turns with the jaw."""
    parts = (
        ("upper", [-0.0464, -0.0450, -0.0430, -0.0400, -0.0360, -0.0300, -0.0220, -0.0130, -0.0040, 0.0060], (0.0, -0.0470, -0.0036), 0.0,
         [[-0.0470, -0.0028], [-0.0455, 0.0008], [-0.0430, 0.0030], [-0.0380, 0.0048], [-0.0300, 0.0061], [-0.0200, 0.0075], [-0.0100, 0.0092], [0.0, 0.0108], [0.0060, 0.0113]],
         [[-0.0470, -0.0040], [-0.0455, -0.0042], [-0.0430, -0.0027], [-0.0380, -0.0012], [-0.0300, -0.0006], [-0.0150, -0.0010], [0.0, -0.0014], [0.0060, -0.0016]],
         [[-0.0470, 0.0005], [-0.0455, 0.0014], [-0.0430, 0.0023], [-0.0380, 0.0034], [-0.0300, 0.0045], [-0.0200, 0.0057], [-0.0100, 0.0070], [0.0, 0.0081], [0.0060, 0.0086]],
         [0.0, 0.45, 0.82, 0.97, 1.0, 0.93, 0.78, 0.56, 0.30, 0.0], [0.16, 0.14, 0.04, 0.0, 0.12, 0.36, 0.58, 0.78, 0.93, 1.0]),
        ("lower", [-0.0430, -0.0415, -0.0385, -0.0340, -0.0280, -0.0200, -0.0110, -0.0020, 0.0100], (0.0, -0.0436, -0.0033), 1.0,
         [[-0.0436, -0.0032], [-0.0400, -0.0019], [-0.0300, -0.0009], [-0.0150, -0.0013], [0.0, -0.0017], [0.0100, -0.0022]],
         [[-0.0436, -0.0036], [-0.0410, -0.0050], [-0.0360, -0.0061], [-0.0280, -0.0075], [-0.0180, -0.0083], [-0.0080, -0.0089], [0.0, -0.0095], [0.0100, -0.0102]],
         [[-0.0436, 0.0006], [-0.0410, 0.0019], [-0.0360, 0.0030], [-0.0280, 0.0042], [-0.0180, 0.0053], [-0.0080, 0.0063], [0.0, 0.0071], [0.0100, 0.0079]],
         [0.0, 0.38, 0.68, 0.88, 1.0, 0.98, 0.78, 0.42, 0.0], [0.0, 0.06, 0.26, 0.54, 0.86, 1.0, 0.86, 0.66, 0.72]))
    for name, rows, tip, turns, high, low, half, x, y in parts:
        x, y = np.asarray(x), np.asarray(y)
        above, below, w = (np.asarray(v, float) for v in (high, low, half))

        def shape(s, above=above, below=below, w=w, x=x, y=y):
            d = s * L
            a, b = curve(above, d), curve(below, d)
            return curve(w, d)[:, None] * x[None] / L, (b[:, None] + (a - b)[:, None] * y[None]) / L, np.linspace(0.0, 1.0, len(x))

        def paint(t, lower=turns > 0.5):
            d, h, k = t.d * L, t.h * L, t.k
            streak = fbm(d / 0.012, t.g / 0.0011, 0.0, 81 + lower, 3)
            horn = HORN * (0.75 + 0.7 * streak)[..., None]
            if lower:
                # flesh-coloured at its root, with a black point
                pale = rgb("#b29887") * (0.66 + 0.45 * streak)[..., None]
                c = mix(horn, mix(pale, PINK, 0.6 * smooth(-0.014, 0.004, d)), smooth(-0.0275, -0.0125, d + 0.009 * (streak - 0.5) + 0.9 * (h + 0.005)))
                inner = smooth(0.66, 0.74, k)
            else:
                c = mix(horn, mix(PINK, HORN, 0.35), 0.75 * smooth(-0.013, 0.002, d - 1.4 * (h - 0.001) + 0.004 * (streak - 0.5)) * smooth(0.0068, 0.0025, h))
                inner = smooth(0.27, 0.20, k)
            # a groove along each side, and in the upper one the nostril
            side = groove_at(d, h, [(-0.0400, 0.0012), (-0.0300, 0.0026), (-0.0180, 0.0034), (-0.0060, 0.0044)] if not lower else [(-0.0330, -0.0036), (-0.0200, -0.0046), (-0.0040, -0.0052)], 0.00045) * (1.0 - inner)
            slot = smooth(1.15, 0.75, np.hypot((d + 0.0135) / 0.0036, (h - 0.0036 - 0.10 * (d + 0.0135)) / 0.0009)) if not lower else 0.0 * d
            c = c * (1.0 - 0.45 * side)[..., None]
            c = mix(c, np.array([0.01, 0.009, 0.01]), 0.9 * slot)
            c = mix(c, FLESH * (0.75 + 0.45 * noise(d / 0.0014, t.g / 0.0008, 0.0, 83))[..., None], inner * smooth(-0.045, -0.034, d))
            return Skin(c, 0.00010 * streak - 0.00035 * side - 0.0006 * slot, rough=mix(0.44 + 0.12 * streak, 0.42, inner))

        loft(f, name, np.asarray(rows) / L, shape, (360, 150), paint, lambda D, w=turns: (np.full_like(D, w), np.full_like(D, 3.0 * w)), tip=f.place(tip[0] / L, tip[1] / L, tip[2] / L))


def groove_at(x, y, pts, width):
    far, at, _ = line_distance(x, y, pts, width * 5.0)
    return np.exp(-(far / width) ** 2) * smooth(0.0, 0.08, at) * smooth(1.0, 0.92, at)


# ------------------------------------------------- flippers, tail and feet ---

def flipper_top(t):
    a, b = t.r * 0.140, t.c * curve([[0, 0.042], [0.35, 0.042], [0.7, 0.032], [1, 0.012]], t.r)
    c, h = plumage(a, b, SLATE, 91, 0.0026, 0.0021, 0.7)
    edge = smooth(0.905, 0.935, t.c + 0.05 * (noise(t.r * 60.0, 0.0, 0.0, 93) - 0.5)) * smooth(0.08, 0.2, t.r) * smooth(0.97, 0.88, t.r)
    c = mix(c, WHITE * 0.92, 0.85 * edge)
    return Skin(c, h, rough=0.46)


def flipper_under(t):
    a, b = t.r * 0.140, t.c * curve([[0, 0.042], [0.35, 0.042], [0.7, 0.032], [1, 0.012]], t.r)
    c, h = plumage(a, b, rgb("#3a3835"), 101, 0.0026, 0.0021, 0.4)
    cloud = fbm(t.r * 7.0, t.c * 3.0, 0.0, 103, 4)
    fleck = noise(a / 0.0028, b / 0.0022, 0.0, 105)
    pale = smooth(0.16, 0.34, t.c) * smooth(0.98, 0.80, t.r) * smooth(0.36, 0.60, cloud + 0.20 * (fleck - 0.5))
    c = mix(c, mix(WHITE, rgb("#8d877d"), 0.45) * (0.80 + 0.3 * fleck)[..., None], 0.88 * pale)
    return Skin(c, h, rough=0.50)


def tail_skin(t):
    """A short brush of stiff feathers that ends in as many points."""
    n = 5.0
    q = t.c * n + 0.35 * noise(t.r * 3.0, t.c * 4.0, 0.0, 111)
    f = np.abs(q - np.floor(q) - 0.5) * 2.0                    # 0 the shaft .. 1 between two feathers
    barb = noise(t.r * 50.0 + 14.0 * f, q * 3.0, 0.0, 113)
    c = mix(BLACK, rgb("#2e2925"), 0.30 + 0.40 * barb) * (1.0 - 0.45 * smooth(0.72, 1.0, f))[..., None]
    c = mix(c, rgb("#453b33"), 0.5 * smooth(0.12, 0.03, f))
    end = 0.985 - 0.05 * f ** 1.6 - 0.09 * noise(np.floor(q) * 3.7, 2.0, 0.0, 115) - 0.10 * smooth(0.45, 0.0, t.c)
    return Skin(c, 0.0009 * (1.0 - f), alpha=smooth(end + 0.012, end - 0.012, t.r), rough=0.62)


def foot_skin(t):
    """Dark skin in small scales with pale seams, pink where the feathers end."""
    long = t.long if "long" in t else t.r * 0.045
    round_ = t.round if "round" in t else t.a * 0.030
    f1, f2, who, _, _ = cells(long / 0.0021, round_ / 0.0021, 121)
    seam = smooth(0.16, 0.03, f2 - f1)
    c = mix(rgb("#262322"), rgb("#3b3633"), who)
    c = mix(c, rgb("#7d7269"), 0.55 * seam)
    if "down" not in t:
        return Skin(c, 0.0004 * (1.0 - seam), rough=0.52)
    # the feathers of the belly end on the leg, over a little of pink skin
    c = mix(c, rgb("#7d5b53") * (0.8 + 0.3 * who)[..., None], 0.55 * smooth(0.10, -0.12, t.down))
    hair = noise(long / 0.0060, round_ / 0.0011, 0.0, 123)
    k = smooth(0.03, -0.03, t.down + 0.10 * (hair - 0.5) * 2.0)
    down = WHITE * (0.80 + 0.16 * fbm(long / 0.0055, round_ / 0.0014, 0.0, 125, 3))[..., None]
    # behind and outside they are the dark ones of the flank
    back = smooth(-0.35, 0.10, np.cos((t.a - 0.36) * 2.0 * math.pi) + 1.3 * (noise(long / 0.0075, round_ / 0.0016, 0.0, 127) - 0.5))
    c = mix(c, mix(down, BLACK * (0.75 + 0.5 * hair)[..., None], back), k)
    return Skin(c, 0.0004 * (1.0 - seam) * (1.0 - k), rough=0.55)


def claw_skin(t):
    return Skin(np.broadcast_to(rgb("#1b1716"), t.r.shape + (3,)) * (0.8 + 0.6 * t.r)[..., None], 0.0, rough=0.34)


ANKLE = np.array([0.029, 0.362, -0.030])     # (x, metres behind the face, up)
TOES = ((-0.20, 0.040, 0.0046), (0.09, 0.049, 0.0052), (0.40, 0.042, 0.0046))      # which way, how long, how thick


def feet(f):
    """They trail behind it, soles up."""
    def tube(name, pts, radius, px, sides=8, flat=1.0, sway=((0, 1.0), (1, 1.0)), painter=foot_skin):
        f.tube(name, [(p[0] / L, p[1] / L, p[2] / L) for p in pts], [[r, w / L] for r, w in radius], painter, px, sides=sides, mirror=True, flat=flat, sway=sway, limb=2.0)

    def shank(t):
        t["down"] = t.r - 0.56
        t["long"], t["round"] = t.r * 0.050, t.a * 0.045
        return foot_skin(t)
    tube("shank", [(0.017, 0.316, -0.016), (0.0245, 0.341, -0.0255), ANKLE + [0.0, 0.004, 0.0]], [[0, 0.0125], [0.5, 0.0100], [0.72, 0.0074], [0.88, 0.0064], [1, 0.0050]], (150, 100), sway=((0, 0.0), (0.35, 0.15), (0.85, 1.0), (1, 1.0)), painter=shank)
    ends = []
    for k, (a, long, thick) in enumerate(TOES):
        on = np.array([math.sin(a), math.cos(a), 0.0])
        pts = [ANKLE + [0.0, -0.004, 0.0], ANKLE + on * long * 0.35 + [0, 0, -0.0016], ANKLE + on * long * 0.72 + [0, 0, -0.0012], ANKLE + on * long + [0, 0, 0.0004]]
        tube("toe%d" % k, pts, [[0, thick * 1.05], [0.3, thick * 0.92], [0.7, thick * 0.80], [0.92, thick * 0.70], [1, thick * 0.35]], (120, 56), sides=7, flat=0.80)
        tip = pts[-1]
        tube("claw%d" % k, [tip - on * 0.003 + [0, 0, -0.0010], tip + on * 0.0040 + [0, 0, -0.0012], tip + on * 0.0095 + [0, 0, 0.0018]], [[0, 0.0021], [0.5, 0.0015], [1, 0.0002]], (36, 20), sides=5, painter=claw_skin)
        ends.append((on, long))
    for k in range(2):
        r, c = np.linspace(0.12, 1.0, 6), np.linspace(0.0, 1.0, 6)
        (a, la), (b, lb) = ends[k], ends[k + 1]
        R, C = np.meshgrid(r, c, indexing="ij")
        reach = (la * (1.0 - C) + lb * C) * (0.93 - 0.20 * np.sin(math.pi * C)) * R          # its edge hangs back between the toes
        on = unit(a * (1.0 - C[..., None]) + b * C[..., None])
        P = ANKLE + on * reach[..., None] + np.array([0.0, 0.0, 0.0006]) * np.sin(math.pi * C)[..., None]
        P = f.place(P[..., 0] / L, P[..., 1] / L, P[..., 2] / L)
        N = np.zeros_like(P)
        N[..., 2] = -1.0
        f.model.sheet(Patch("web%d" % k, P, (90, 70), N=N, sway=1.0, phase=2.0, r=R, c=C, long=reach, round=C * reach * 0.5, a=C), foot_skin, mirror=True)


def penguin():
    f = Fish("penguin", L, lengths(TOP), lengths(BOTTOM), lengths(WIDE), full=(2.0, 2.05), px=(1880, 760), tex=(2048, 1536), half=15,
             rings=np.asarray(RINGS) / L, centre=0.200 / L, head=2.3)

    def chin(s, h):
        """The feathers under the bill go down with it when it opens."""
        d, h = s * L, h * L
        w = smooth(0.040, 0.012, d) * smooth(0.0025, -0.0060, h)
        return w, np.where(w > 0.0005, 3.0, 0.0)

    def thighs(s, a, x, h):
        """The feathers over its legs."""
        d = s * L
        mid = (f.middle(s[:, 0]) * L)[:, None]
        out = 0.0085 * np.exp(-((d - 0.330) / 0.021) ** 2) * np.exp(-((a + 0.78) / 0.40) ** 2)
        x, h = x * L, h * L
        r = np.maximum(np.hypot(x, h - mid), 1e-6)
        return x * (1.0 + out / r) / L, (mid + (h - mid) * (1.0 + out / r)) / L

    f.body(coat, edge=False, motion=chin, carve=thighs)
    f.eye(EYE[0] / L, EYE[1] / L, 0.0050 / L, eye_skin, bulge=0.42, px=96)
    bill(f)
    at = lambda rows: [[r, x / L, d / L, h / L] for r, x, d, h in rows]
    f.foil("flipper", at([[0, 0.036, 0.150, 0.004], [0.12, 0.058, 0.149, 0.003], [0.35, 0.092, 0.163, 0.001], [0.65, 0.127, 0.197, -0.001], [0.88, 0.149, 0.231, -0.002], [1, 0.157, 0.250, -0.002]]),
           at([[0, 0.036, 0.190, 0.004], [0.12, 0.052, 0.193, 0.003], [0.35, 0.077, 0.205, 0.001], [0.65, 0.109, 0.229, -0.001], [0.88, 0.138, 0.250, -0.002], [1, 0.154, 0.2555, -0.002]]),
           [[0, 0.0100 / L], [0.15, 0.0090 / L], [0.4, 0.0066 / L], [0.75, 0.0042 / L], [1, 0.0018 / L]], flipper_top, flipper_under, (560, 200), nr=16, nc=9,
           sway=[[0, 0.0], [0.08, 0.25], [0.22, 0.95], [0.35, 1.0], [1, 1.0]], limb=1.0)
    f.foil("tail", at([[0, 0.012, 0.345, 0.004], [0.3, 0.0165, 0.378, 0.007], [0.7, 0.0190, 0.404, 0.010], [1, 0.0185, 0.422, 0.012]]),
           at([[0, -0.011, 0.345, 0.006], [0.3, -0.011, 0.380, 0.009], [0.7, -0.010, 0.408, 0.013], [1, -0.009, 0.430, 0.015]]),
           [[0, 0.0100 / L], [0.3, 0.0075 / L], [0.7, 0.0034 / L], [1, 0.0010 / L]], tail_skin, tail_skin, (240, 110), nr=8, nc=7, sway=[[0, 0.0], [0.25, 0.35], [0.5, 1.0], [1, 1.0]], limb=8.0)
    feet(f)
    pivot = f.place(0.050 / L, 0.170 / L, 0.003 / L)
    ankle = f.place(*(ANKLE / L))
    hinge = f.place(0.0, HINGE[0] / L, HINGE[1] / L)
    root = f.place(0.0, 0.372 / L, 0.009 / L)
    for name, p in (("limb_fore", pivot), ("limb_hind", ankle), ("jaw_hinge", hinge), ("tail_root", root)):
        print("  penguin: %s Vector3(%.4f, %.4f, %.4f)" % (name, p[0], p[2], -p[1]))
    print("  penguin: neck_line z %.4f, long %.4f" % (NECK[0] - 0.200, NECK[1]))
    f.save()


SPECIES = {"penguin": penguin}
