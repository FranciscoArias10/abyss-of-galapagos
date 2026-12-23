"""The moray eels of make_fauna.py: the Panamic green moray, the jewel moray, the fine-spotted
moray and the zebra moray.

One eel with four skins: EELS holds what is its own in each, taken from photographs of the
species. Lengths are heads, from the tip of the snout to the hole of the gills: d behind the
snout, h up from the axis of the body. The origin of the model is the tip of its snout.
The jaw and, a little, the skull turn about their joint (part 3 of fauna.gdshaderinc); the
whole body lies along a line that scripts/moray.gd draws (SPINE, in eel.gdshader).
"""
import math

import numpy as np

from fauna_common import Skin, Patch, cells, curve, fbm, mix, noise, path, rgb, smooth, unit
from fauna_fish import Fish, eye_skin, fin_skin, groove
from fauna_wraith import creases, loft, pipe

INNER, OUTER = 10, 20         # quads round half a head: the roof of its mouth, and the outside of it
SKULL = -0.22                 # the skull turns this much for each turn of the jaw, the other way
BLACK = rgb("#0c0a09")

GREEN_TOP = [[0, .030], [.02, .075], [.06, .115], [.11, .150], [.20, .205], [.265, .260], [.35, .325], [.45, .375], [.55, .400], [.70, .405], [.85, .397], [1, .390]]
GREEN_BOTTOM = [[0, -.020], [.02, -.075], [.06, -.110], [.10, -.130], [.20, -.165], [.30, -.195], [.42, -.235], [.55, -.290], [.70, -.335], [.85, -.360], [1, -.370]]
GREEN_WIDE = [[0, 0], [.02, .040], [.06, .070], [.15, .100], [.285, .135], [.41, .185], [.60, .222], [.80, .238], [1, .240]]
DOVII_TOP = [[0, .020], [.02, .055], [.036, .068], [.094, .106], [.165, .135], [.237, .160], [.324, .200], [.381, .226], [.525, .262], [.67, .282], [.85, .290], [1, .290]]
DOVII_BOTTOM = [[0, -.020], [.03, -.055], [.094, -.080], [.237, -.110], [.424, -.150], [.554, -.185], [.70, -.225], [.85, -.250], [1, -.260]]

EELS = {
    # head: its length (m), total: that of the whole eel (heads), mouth: the line between the
    # lips, up to its corner, eye: d, h, radius of the ring, fin: the height of the one on the
    # back, spout: the tubes of the nostrils in front, horn: those over the eyes
    "moray_green": dict(head=0.152, total=7.9, top=GREEN_TOP + [[1.6, .385], [2.6, .365], [4.0, .310], [5.4, .235], [6.5, .155], [7.3, .085], [7.9, .010]],
                        bottom=GREEN_BOTTOM + [[1.6, -.365], [2.6, -.345], [4.0, -.290], [5.4, -.215], [6.5, -.140], [7.3, -.078], [7.9, -.010]],
                        wide=GREEN_WIDE + [[1.6, .245], [2.6, .238], [4.0, .200], [5.4, .140], [6.5, .085], [7.3, .045], [7.9, .008]],
                        mouth=[[0, -.010], [.1, -.030], [.2, -.045], [.3, -.065], [.41, -.100]], eye=(.285, .062, .037), teeth=(11, .036), spout=.050, horn=.012,
                        fin=[[0, -.04], [.02, .03], [.08, .11], [.25, .15], [.6, .17], [.85, .15], [1, .05]], start=.72),
    "moray_jewel": dict(head=0.080, total=7.4, top=[[0, .028], [.02, .070], [.06, .108], [.11, .140], [.20, .190], [.30, .245], [.40, .305], [.52, .345], [.70, .360], [1, .352], [1.6, .350], [2.6, .335], [3.8, .290], [5.1, .215], [6.1, .140], [6.9, .075], [7.4, .010]],
                        bottom=[[0, -.022], [.02, -.070], [.06, -.102], [.10, -.118], [.20, -.145], [.30, -.170], [.42, -.205], [.55, -.255], [.70, -.300], [1, -.335], [1.6, -.335], [2.6, -.315], [3.8, -.270], [5.1, -.195], [6.1, -.125], [6.9, -.070], [7.4, -.010]],
                        wide=[[0, 0], [.02, .040], [.06, .068], [.15, .098], [.285, .128], [.41, .170], [.60, .205], [.80, .218], [1, .222], [1.6, .225], [2.6, .215], [3.8, .180], [5.1, .125], [6.1, .078], [6.9, .040], [7.4, .008]],
                        mouth=[[0, -.012], [.1, -.024], [.2, -.030], [.3, -.040], [.45, -.062]], eye=(.265, .092, .046), teeth=(12, .040), spout=.075, horn=.115,
                        fin=[[0, -.04], [.02, .04], [.08, .14], [.25, .19], [.6, .20], [.85, .17], [1, .05]], start=.56),
    "moray_dovii": dict(head=0.145, total=7.8, top=DOVII_TOP + [[1.6, .295], [2.6, .290], [4.0, .250], [5.4, .190], [6.5, .125], [7.2, .070], [7.8, .010]],
                        bottom=DOVII_BOTTOM + [[1.6, -.275], [2.6, -.272], [4.0, -.232], [5.4, -.172], [6.5, -.112], [7.2, -.065], [7.8, -.010]],
                        wide=[[0, 0], [.02, .034], [.06, .058], [.15, .084], [.285, .112], [.41, .150], [.60, .182], [.80, .196], [1, .200], [1.6, .205], [2.6, .200], [4.0, .165], [5.4, .118], [6.5, .072], [7.2, .040], [7.8, .008]],
                        mouth=[[0, -.012], [.1, -.024], [.2, -.030], [.3, -.040], [.42, -.066]], eye=(.225, .052, .034), teeth=(12, .034), spout=.048, horn=.012,
                        fin=[[0, -.04], [.02, .03], [.08, .09], [.25, .12], [.6, .14], [.85, .13], [1, .05]], start=.74),
    "moray_zebra": dict(head=0.092, total=10.6, top=[[0, .045], [.03, .115], [.08, .170], [.16, .222], [.28, .275], [.42, .318], [.60, .350], [.80, .362], [1, .365], [2.0, .372], [4.0, .365], [6.5, .310], [8.3, .220], [9.4, .140], [10.2, .070], [10.6, .012]],
                        bottom=[[0, -.030], [.03, -.100], [.08, -.142], [.16, -.180], [.28, -.220], [.42, -.262], [.60, -.310], [.80, -.340], [1, -.352], [2.0, -.362], [4.0, -.352], [6.5, -.292], [8.3, -.205], [9.4, -.130], [10.2, -.066], [10.6, -.012]],
                        wide=[[0, 0], [.03, .070], [.08, .112], [.16, .148], [.28, .180], [.42, .212], [.60, .242], [.80, .258], [1, .264], [2.0, .275], [4.0, .270], [6.5, .222], [8.3, .148], [9.4, .090], [10.2, .042], [10.6, .010]],
                        mouth=[[0, -.020], [.08, -.052], [.16, -.075], [.24, -.092], [.33, -.110]], eye=(.205, .060, .034), teeth=(0, 0), spout=.036, horn=.012,
                        fin=[[0, -.04], [.4, .03], [.85, .06], [1, .03]], start=7.6),
}


class Eel(Fish):
    def __init__(self, name, e, tex=1024):
        self.e = e
        self.T = e["total"]
        super().__init__(name, e["head"], e["top"], e["bottom"], e["wide"], mid=[[0, 0.5 * (e["top"][0][1] + e["bottom"][0][1])], [.3, -.005], [1, -.01], [self.T, 0.0]],
                         full=(2.05, 2.15), tex=tex, centre=0.0)
        self.corner = e["mouth"][-1][0]
        self.hinge = (self.corner + 0.055, e["mouth"][-1][1] - 0.012)

    def lips(self, d):
        """The height of the line between the lips; behind their corner it goes on along the cheek."""
        return curve(self.e["mouth"] + [[self.corner + 0.6, self.e["mouth"][-1][1] - 0.02]], d)

    def outside(self, d, a):
        """The skin at d (m,) by the angle a (m, n) round the body: -90 degrees the belly, 90 the back."""
        c, up, dn, w = (v[:, None] for v in (self.middle(d), self.top(d), self.bottom(d), self.width(d)))
        e = np.where(a >= 0.0, 2.0 / self.full[0], 2.0 / self.full[1])
        sn, cs = np.abs(np.sin(a)) ** e, np.maximum(np.cos(a), 0.0) ** e
        return w * cs, np.where(a >= 0.0, c + (up - c) * sn, c - (c - dn) * sn)

    def lip_angle(self, d):
        c, up, dn, m = self.middle(d), self.top(d), self.bottom(d), self.lips(d)
        k = np.where(m > c, (m - c) / np.maximum(up - c, 1e-6), (c - m) / np.maximum(c - dn, 1e-6))
        n = np.where(m > c, self.full[0], self.full[1])
        return np.where(m > c, 1.0, -1.0) * np.arcsin(np.clip(k, 0.0, 0.98) ** (n / 2.0))

    def round(self, d, a):
        """How far round the body (heads) from its widest line the skin at the angle a lies."""
        q = np.linspace(-0.5 * math.pi, 0.5 * math.pi, 73)
        X, H = self.outside(d, np.repeat(q[None], len(d), axis=0))
        run = np.concatenate([np.zeros((len(d), 1)), np.cumsum(np.hypot(np.diff(X, axis=1), np.diff(H, axis=1)), axis=1)], axis=1)
        run -= run[:, 36:37]
        return np.stack([np.interp(a[i], q, run[i]) for i in range(len(d))])

    # -- the head with the roof of its mouth, going over into the body behind it

    def upper_angles(self, d):
        lip = self.lip_angle(d)[:, None]
        i = np.arange(INNER + OUTER + 1)[None]
        low = -0.5 * math.pi + (lip + 0.5 * math.pi) * np.minimum(i / INNER, 1.0)
        # closer together near the lip than on the crown
        q = np.clip((i - INNER) / OUTER, 0.0, 1.0)
        return np.where(i <= INNER, low, lip + (0.5 * math.pi - lip) * q ** 1.12)

    def closed(self, d):
        """How far each point of the roof of the mouth has become the skin of the throat."""
        u = np.minimum(np.arange(INNER + OUTER + 1) / INNER, 1.0)[None]
        return smooth(0.0, 0.07, d[:, None] - self.corner - 0.01 - (1.0 - u) * 0.20)

    def upper(self, d):
        a = self.upper_angles(d)
        X, H = self.outside(d, a)
        m, xl = self.lips(d)[:, None], X[:, INNER:INNER + 1]
        q = np.minimum(np.arange(INNER + OUTER + 1) / INNER, 1.0)[None]
        roof = (np.minimum(0.52 * (self.top(d) - self.lips(d)), 0.10) * smooth(0.0, 0.05, d))[:, None]
        Xi = xl * q * (1.0 - 0.05 * q ** 6)
        Hi = m + roof * (1.0 - q ** 2.4) - 0.012 * np.exp(-((q - 0.86) / 0.09) ** 2) * smooth(0.0, 0.03, d)[:, None]
        t = np.where(np.arange(INNER + OUTER + 1)[None] <= INNER, self.closed(d), 1.0)
        X, H = Xi * (1.0 - t) + X * t, Hi * (1.0 - t) + H * t
        X[:, 0] = X[:, -1] = 0.0
        return X, H, np.arange(INNER + OUTER + 1) / INNER

    # -- the lower jaw, and the throat behind it until it is one with the neck

    def reach(self, d):
        """How far up from the belly (0) to the line of the lips (1) the skin of the jaw goes."""
        return np.clip(1.0 - (d - self.corner - 0.10) / 0.21, 0.03, 1.0)

    def lower_angles(self, d):
        lip = self.lip_angle(d)[:, None]
        i = np.arange(OUTER // 2 + INNER + 4)[None]
        n = OUTER // 2 + 3
        return -0.5 * math.pi + (lip + 0.5 * math.pi) * np.minimum(i / n, 1.0) * self.reach(d)[:, None]

    def lower(self, d):
        a = self.lower_angles(d)
        X, H = self.outside(d, a)
        n = OUTER // 2 + 3
        i = np.arange(X.shape[1])[None]
        # behind the corner of the mouth it goes under the skin of the cheek
        under = smooth(0.70, 1.0, np.minimum(i / n, 1.0)) * smooth(self.corner - 0.01, self.corner + 0.10, d)[:, None]
        X, H = X * (1.0 - 0.07 * under), H + 0.010 * under
        xl, m = X[:, n:n + 1], H[:, n:n + 1]
        q = 1.0 - np.clip((i - n) / (X.shape[1] - 1 - n), 0.0, 1.0)
        floor = 0.50 * (m - self.bottom(d)[:, None]) * smooth(0.012, 0.07, d)[:, None]
        Xi = xl * q * (1.0 - 0.06 * smooth(0.0, 0.2, 1.0 - q))
        Hi = m - 0.004 - floor * (1.0 - q ** 2.6) + 0.010 * np.exp(-((q - 0.85) / 0.09) ** 2) * smooth(0.012, 0.05, d)[:, None]
        X, H = np.where(i <= n, X, Xi), np.where(i <= n, H, Hi)
        X[:, 0] = X[:, -1] = 0.0
        return X, H, i[0] / n


def turn_of_skull(d):
    return SKULL * smooth(0.98, 0.52, d)


def tube(f, name, line, radii, *args, **kw):
    """pipe() with its radii in heads."""
    pipe(f, name, line, [[r, w * f.L] for r, w in radii], *args, **kw)


# ---------------------------------------------------------------- the skins ---

def wrinkles(d, g, seed, size=1.0):
    """The net of fine folds of a skin without scales."""
    a = creases(d / (0.036 * size), g / (0.021 * size), seed)
    b = creases(d / (0.021 * size), g / (0.036 * size), seed + 31)
    return np.maximum(a, 0.8 * b) * smooth(0.25, 0.62, fbm(d * 3.0 / size, g * 3.0 / size, 0.0, seed + 5, 3))


def throat_lines(f, t):
    """The folds that run from the corner of the mouth back over the gills, deeper lower down."""
    m, low = f.lips(t.d), f.bottom(t.d)
    u = (t.h - low) / np.maximum(m + 0.10 * smooth(0.35, 0.9, t.d) - low, 1e-3)
    phase = u * 6.5 + 1.5 * (fbm(t.d * 2.6, t.h * 5.0, 0.0, 91, 3) - 0.5)
    on = smooth(1.25, 0.9, u) * smooth(0.05, 0.25, u) * smooth(0.12, 0.34, t.d) * smooth(1.45, 1.0, t.d)
    line = np.exp(-((phase - np.round(phase)) / 0.15) ** 2)
    return line * on * (0.45 + 0.55 * noise(t.d * 9.0, np.round(phase) * 3.7, 0.0, 93))


def pores(f, t):
    """The holes of the line that feels the water: along both lips, two on the snout."""
    out = np.zeros_like(t.d)
    rim = np.zeros_like(t.d)
    s = f.corner / 0.41
    for d, up in ((0.055, 0.050), (0.125, 0.046), (0.205, 0.044), (0.290, 0.044), (0.035, 0.085), (0.115, 0.128)):
        q = np.hypot(t.d - d * s, t.h - f.lips(np.array(d * s)) - up) / 0.0085
        out, rim = np.maximum(out, smooth(1.15, 0.6, q)), np.maximum(rim, np.exp(-((q - 1.5) / 0.4) ** 2))
    for d in (0.050, 0.110, 0.180, 0.260, 0.345):
        q = np.hypot(t.d - d * s, t.h - f.lips(np.array(d * s)) + 0.052 + 0.03 * d) / 0.0085
        out, rim = np.maximum(out, smooth(1.15, 0.6, q)), np.maximum(rim, np.exp(-((q - 1.5) / 0.4) ** 2))
    return out, rim


def finish(f, t, c, relief, rough, inside, flesh, gill=0.030):
    """What all of them have: gill hole, socket, lips, pores, the inside of the mouth."""
    e = f.e["eye"]
    L = f.L
    hole, rim = pores(f, t)
    c = c * (1.0 - 0.75 * hole)[..., None]
    relief = relief - 0.006 * hole + 0.003 * rim
    q = np.hypot((t.d - 1.0) / 1.25, t.h + 0.03) / gill
    c = mix(c, BLACK, 0.94 * smooth(1.15, 0.75, q))
    c = c * (1.0 - 0.30 * np.exp(-((q - 1.3) / 0.5) ** 2))[..., None]
    relief = relief - 0.030 * smooth(1.2, 0.6, q) + 0.012 * np.exp(-((q - 1.6) / 0.45) ** 2)
    # the socket, and the folds of skin round it
    q = np.hypot(t.d - e[0], t.h - e[1]) / e[2]
    c = c * (1.0 - 0.42 * smooth(1.45, 1.0, q))[..., None]
    relief = relief + 0.007 * np.exp(-((q - 1.32) / 0.18) ** 2) - 0.006 * np.exp(-((q - 1.68) / 0.16) ** 2)
    # the lips: a soft roll with a dark line where they meet
    gap = t.h - f.lips(t.d)
    lip = smooth(f.corner + 0.03, f.corner - 0.02, t.d)
    c = c * (1.0 - 0.62 * np.exp(-(gap / 0.010) ** 2) * lip)[..., None]
    fold = np.exp(-((np.abs(gap) - 0.030) / 0.006) ** 2) * lip * smooth(0.02, 0.08, t.d)
    relief = relief - 0.005 * fold + 0.006 * np.exp(-((np.abs(gap) - 0.014) / 0.009) ** 2) * lip
    c = c * (1.0 - 0.22 * fold)[..., None]
    # inside: wet flesh in folds, darker toward the gullet
    n = fbm(t.d * 30.0, t.g * 30.0, 0.0, 41, 4)
    ridge = np.sin(t.g * 95.0 + 5.0 * fbm(t.d * 5.0, t.g * 6.0, 0.0, 42, 3)) * smooth(0.05, 0.15, t.d)
    f2 = np.asarray(flesh, float) * (0.55 + 0.40 * n + 0.08 * ridge)[..., None]
    f2 = mix(f2, BLACK, 0.92 * smooth(f.corner - 0.14, f.corner + 0.12, t.d))
    c = mix(c, f2, inside)
    relief = mix(relief, 0.004 * (n - 0.5) + 0.003 * ridge, inside)
    rough = mix(rough, 0.52, inside)
    return Skin(np.clip(c, 0.0, 1.0), relief * L, rough=np.clip(rough, 0.15, 0.9))


def green_colour(t):
    """Panamic green moray: olive brown, greener over the crown, greyer under the throat."""
    d, g, h = t.d, t.g, t.h
    broad, mid, fine = fbm(d * 1.6, g * 2.0, 0.0, 3, 4), fbm(d * 7.0, g * 8.0, 0.0, 5, 4), fbm(d * 32.0, g * 32.0, 0.0, 7, 4)
    c = mix(rgb("#66624a"), rgb("#525838"), smooth(-0.05, 0.25, g + 0.25 * (mid - 0.5)))
    c = mix(c, rgb("#716657"), 0.75 * smooth(-0.10, -0.32, g + 0.20 * (mid - 0.5)))
    c = mix(c, rgb("#8a7a3e"), 0.55 * smooth(0.5, 0.2, d) * smooth(0.42, 0.66, mid))                   # ochre on the jaws
    c = mix(c, rgb("#3b3a24"), 0.55 * smooth(0.48, 0.72, broad))
    c = c * (0.72 + 0.56 * fine)[..., None]
    f1, _, who, _, _ = cells(d / 0.055 + 0.6 * mid, g / 0.055, 11, 0.95)
    fleck = smooth(0.20 * who + 0.04, 0.12 * who, f1) * (who > 0.35) * smooth(0.40, 0.62, fbm(d * 2.2, g * 2.6, 0.0, 13, 3) + 0.10 * smooth(2.0, 6.0, d))
    c = mix(c, rgb("#b7ae72"), 0.55 * fleck)
    # torn pale patches on the snout and the cheeks, where the skin has healed
    worn = creases(d / 0.030, g / 0.022, 15) * smooth(0.55, 0.70, fbm(d * 6.0, g * 7.0, 0.0, 17, 3)) * smooth(0.55, 0.25, d)
    c = mix(c, rgb("#b5b36a"), 0.55 * worn)
    return c, 0.0045 * (fine - 0.5) + 0.006 * (mid - 0.5), 0.46 + 0.20 * (fine - 0.5), fine


def jewel_colour(t):
    """Jewel moray: golden spots in dark rings, close together, on beige."""
    d, g = t.d, t.g
    grid = np.linspace(0.0, 8.0, 500)
    size = np.interp(grid, [0, .08, .20, .35, .60, 1.0, 2.0, 5.0, 7.4], [.026, .030, .038, .050, .066, .082, .096, .090, .060])
    run = np.concatenate([[0.0], np.cumsum(np.diff(grid) / size[1:])])
    a, z = np.interp(d, grid, run), np.interp(d, grid, size)
    warp = fbm(a * 0.8, g / z * 0.8, 0.0, 21, 3) - 0.5
    f1, f2, who, wx, wy = cells(a + 0.7 * warp, g / z - 0.6 * warp, 23, 0.62)
    angle = np.arctan2(wy, wx)
    r = (0.21 + 0.15 * who ** 0.7) * (1.0 + 0.36 * (noise(np.cos(angle) * 1.4 + who * 50.0, np.sin(angle) * 1.4, 0.0, 25) - 0.5))
    r = np.minimum(r, 0.50 * (f1 + f2) - 0.075)
    fine, mid = fbm(d * 34.0, g * 34.0, 0.0, 27, 4), fbm(d * 8.0, g * 9.0, 0.0, 29, 4)
    ground = mix(rgb("#c4a77c"), rgb("#93734c"), smooth(0.35, 0.70, mid))
    ground = mix(ground, rgb("#c7a07c"), smooth(0.20, 0.06, d))                                          # a rosy snout
    ground = ground * (0.70 + 0.55 * fine)[..., None]
    f3, _, w3, _, _ = cells(d / 0.016, g / 0.016, 31, 0.95)
    ground = mix(ground, rgb("#33200f"), 0.70 * smooth(0.36, 0.18, f3) * (w3 > 0.45))                    # dust between them
    spot = smooth(r + 0.030, r - 0.030, f1)
    ring = np.exp(-((f1 - r - 0.045) / 0.052) ** 2)
    # a second, broken line half way to the next spot
    ground = mix(ground, rgb("#4a2f18"), 0.55 * smooth(0.10, 0.03, np.abs(f2 - f1)) * smooth(0.40, 0.62, noise(d * 14.0, g * 14.0, 0.0, 35)))
    gold = mix(rgb("#e9cc68"), rgb("#cf9f3c"), smooth(0.0, 1.0, f1 / np.maximum(r, 0.05)) * 0.55 + 0.35 * (mid - 0.3))
    gold = mix(gold, rgb("#e2cb9a"), 0.5 * smooth(0.30, 0.10, g + 0.35))
    c = mix(ground, gold * (0.80 + 0.40 * fine)[..., None], spot)
    c = mix(c, rgb("#24140a"), 0.92 * ring * (1.0 - 0.6 * spot))
    c = mix(c, c * 0.55, 0.45 * smooth(0.55, 0.85, fbm(d * 1.0, g * 1.6, 0.0, 33, 3)))
    return c, 0.004 * (fine - 0.5) + 0.006 * spot, 0.44 + 0.18 * (fine - 0.5), fine


def dovii_colour(t):
    """Fine-spotted moray: dark brown, all over it white dots like grains of sand."""
    d, g = t.d, t.g
    fine, mid, broad = fbm(d * 32.0, g * 32.0, 0.0, 37, 4), fbm(d * 7.0, g * 8.0, 0.0, 39, 4), fbm(d * 1.5, g * 2.0, 0.0, 41, 4)
    c = mix(rgb("#4a3f2b"), rgb("#2c2519"), smooth(0.35, 0.68, broad))
    c = mix(c, rgb("#5a4d33"), 0.5 * smooth(0.45, 0.70, mid))
    c = mix(c, rgb("#6b5c46"), 0.45 * smooth(-0.08, -0.26, g))
    c = c * (0.70 + 0.60 * fine)[..., None]
    out = np.zeros_like(d)
    for k, (size, seed) in enumerate(((0.040, 43), (0.074, 47))):
        z = size * np.interp(d, [0, .3, 1.0, 3.0, 7.8], [.55, .75, 1.0, 1.15, .85])
        f1, _, who, _, _ = cells(d / z, g / z, seed, 0.95)
        out = np.maximum(out, smooth(0.10 + 0.10 * who, 0.04 + 0.07 * who, f1) * (who > 0.30))
    c = mix(c, rgb("#e4e2d2"), 0.88 * out)
    return c, 0.0045 * (fine - 0.5) + 0.004 * out, 0.46 + 0.20 * (fine - 0.5), fine


def zebra_colour(t):
    """Zebra moray: chocolate brown with narrow white rings that wander, fork and break off."""
    d, g = t.d, t.g
    fine, mid = fbm(d * 32.0, g * 32.0, 0.0, 51, 4), fbm(d * 7.0, g * 7.0, 0.0, 53, 4)
    dark = mix(rgb("#4b2a24"), rgb("#2a1615"), smooth(0.35, 0.65, mid)) * (0.72 + 0.55 * fine)[..., None]
    way = d + 0.20 * (fbm(d * 0.9, g * 1.1, 0.0, 55, 3) - 0.5) - 0.16 * g * smooth(1.2, 0.3, d)
    a = way / 0.335
    i = np.round(a)
    rnd = lambda k: np.modf(np.abs(np.sin(i * 12.9898 + k * 7.13) * 43758.5453))[0]
    half = 0.075 + 0.060 * rnd(1.0) + 0.110 * (fbm(g * 2.6 + 9.0 * rnd(5.0), i * 3.7, 0.0, 58, 3) - 0.45) + 0.035 * (noise(d * 22.0, g * 22.0, 0.0, 57) - 0.5)
    # here and there a ring thins out and stops, and goes on again round the other side
    gap = np.abs(g - (rnd(3.0) - 0.5) * 0.7) - 0.020 - 0.05 * noise(d * 26.0, g * 26.0, 0.0, 56)
    half = np.where(rnd(4.0) > 0.66, half * smooth(0.0, 0.16, gap), half)
    line = smooth(half + 0.020, half - 0.020, np.abs(a - i - 0.30 * (rnd(2.0) - 0.5))) * (half > 0.012) * (i > 1.5)
    # on the snout only scattered spots
    f1, _, who, _, _ = cells(d / 0.115, g / 0.115, 59, 0.9)
    spots = smooth(0.24, 0.16, f1) * (who > 0.42) * smooth(0.50, 0.38, d)
    white = np.maximum(line, spots)
    pale = mix(rgb("#e9e4d6"), rgb("#c9bfae"), smooth(0.4, 0.7, mid)) * (0.84 + 0.30 * fine)[..., None]
    return mix(dark, pale, white), 0.004 * (fine - 0.5) + 0.003 * white, 0.44 + 0.18 * (fine - 0.5), fine


COLOURS = {"moray_green": (green_colour, rgb("#6b5a62"), 1.0), "moray_jewel": (jewel_colour, rgb("#7a5a4a"), 0.45), "moray_dovii": (dovii_colour, rgb("#5f5153"), 0.8), "moray_zebra": (zebra_colour, rgb("#6d4a4c"), 0.35)}
EYES = {
    "moray_green": dict(iris=rgb("#7b7a88"), ring=rgb("#433f50"), pupil=0.52, skin=rgb("#4c4c33"), glow=rgb("#d5d9e6"), rim=rgb("#6f7ba6"), dark_top=0.35),
    "moray_jewel": dict(iris=rgb("#a08d74"), ring=rgb("#5c5148"), pupil=0.44, skin=rgb("#7d5c37"), glow=rgb("#f3e6c8"), rim=rgb("#c8a878"), dark_top=0.25),
    "moray_dovii": dict(iris=rgb("#c9b088"), ring=rgb("#5a4a33"), pupil=0.46, skin=rgb("#3a3122"), glow=rgb("#f3e2b8"), rim=rgb("#a08a60"), dark_top=0.25),
    "moray_zebra": dict(iris=rgb("#7d6f8f"), ring=rgb("#32232e"), pupil=0.46, skin=rgb("#33201c"), glow=rgb("#cfc0dc"), rim=rgb("#a58fb0"), dark_top=0.25),
}


# ---------------------------------------------------------------- the parts ---

def teeth(f):
    count, length = f.e["teeth"]
    rng = np.random.default_rng(12)

    def ivory(t):
        c = mix(rgb("#b99a86"), rgb("#efe9da"), smooth(0.10, 0.45, t.r))
        return Skin(c, 0.0, thin=0.35 * t.r, rough=0.22)

    def tooth(name, x, d, h, long, down, weight):
        back = long * (0.42 + 0.20 * rng.random())
        line = [(x, d, h - down * 0.25 * long), (x * 0.99, d + 0.25 * back, h + down * 0.45 * long), (x * 0.955, d + back, h + down * long)]
        tube(f, name, line, [[0, 0.17 * long], [0.5, 0.125 * long], [1, 0.012 * long]], ivory, (26, 12), 4, lambda R: weight, 3.0, mirror=x > 0.0, n=4, up=(1.0, 0.0, 0.0) if x == 0.0 else (0.0, 1.0, 0.0))
    if not count:
        return
    q = (np.arange(count) + 0.5) / count
    for i, d in enumerate(0.020 + (f.corner - 0.075) * q ** 1.12):
        big = length * (1.25 - 0.55 * q[i]) * (0.72 if i % 2 else 1.0) * (0.9 + 0.2 * rng.random())
        X, H, _ = f.upper(np.array([d]))
        tooth("up%d" % i, X[0, INNER - 1] * 0.97, d, H[0, INNER - 1], big, -1.0, SKULL)
        d2 = d + 0.012
        X, H, k = f.lower(np.array([d2]))
        j = OUTER // 2 + 4
        tooth("low%d" % i, X[0, j] * 0.95, d2, H[0, j], big * 0.95, 1.0, 1.0)
    for i, d in enumerate((0.075, 0.120, 0.165)):               # the fangs in the middle of the palate
        X, H, _ = f.upper(np.array([d]))
        tooth("mid%d" % i, 0.0, d, H[0, 0], length * (1.5 - 0.15 * i), -1.0, SKULL)


def web(f, colour):
    """The skin at the corner of the mouth, that stretches when it opens."""
    r, q = np.linspace(0.0, 1.0, 6), np.linspace(0.0, 1.0, 7)
    R, Q = np.meshgrid(r, q, indexing="ij")
    D = (f.corner - 0.10 + 0.055 * np.sin(math.pi * R)) * (1.0 - Q) + (f.corner + 0.035) * Q
    d = np.linspace(f.corner - 0.12, f.corner + 0.06, 40)
    Xu, Hu, _ = f.upper(d)
    Xl, Hl, _ = f.lower(d)
    j = OUTER // 2 + 4
    at = lambda table, col: np.interp(D, d, table[:, col])
    P = f.place((at(Xu, INNER - 1) * (1 - R) + at(Xl, j) * R) * 0.985, D, (at(Hu, INNER - 1) + 0.006) * (1 - R) + (at(Hl, j) - 0.006) * R)
    N = np.zeros_like(P)
    N[..., 0] = 1.0

    def paint(t):
        fold = np.sin(t.r * 24.0 + 3.0 * noise(t.q * 5.0, t.r * 4.0, 0.0, 55))
        c = np.asarray(colour, float) * (0.62 + 0.25 * fbm(t.q * 6.0, t.r * 6.0, 0.0, 57, 3) + 0.10 * fold)[..., None]
        return Skin(c, 0.0004 * fold, thin=0.25, rough=0.34)
    f.model.sheet(Patch("web", P, (60, 60), N=N, sway=SKULL + (1.0 - SKULL) * R, phase=np.full(R.shape, 3.0), r=R, q=Q), paint, mirror=True)


def nostrils(f, name):
    e = f.e
    tint = {"moray_green": rgb("#6d6c40"), "moray_jewel": rgb("#ded7cc"), "moray_dovii": rgb("#7a6c50"), "moray_zebra": rgb("#e6dcd6")}[name]

    def skin(t):
        n = fbm(t.r * 9.0, t.a * 5.0, 0.0, 61, 3)
        c = tint * (0.62 + 0.55 * n)[..., None]
        c = mix(c, tint * 1.2, 0.6 * smooth(0.75, 0.95, t.r))
        return Skin(np.clip(c, 0, 1), 0.0003 * n, thin=0.25 * t.r, rough=0.45)
    long = e["spout"]
    d = 0.026
    x, h = float(f.side(np.array(d), np.array(f.top(d) * 0.62))) * 0.92, f.top(d) * 0.62
    r = 0.24 * min(long, 0.055)
    tube(f, "spout", [(x * 0.7, d + 0.012, h), (x + 0.35 * long, d - 0.35 * long, h + 0.12 * long), (x + 0.62 * long, d - 0.95 * long, h + 0.20 * long)],
         [[0, r * 1.15], [0.6, r], [1, r * 0.86]], skin, (40, 24), 7, lambda R: SKULL, 3.0, mirror=True, n=5)
    long = e["horn"]
    if long > 0.05:            # Muraena: a tall tube over each eye, frayed at its end
        def horn(t):
            c = mix(rgb("#8c6a42"), rgb("#d9c39b"), smooth(0.35, 0.9, t.r + 0.25 * (fbm(t.r * 8.0, t.a * 5.0, 0.0, 63, 3) - 0.5)))
            ragged = smooth(0.02, -0.02, t.r - 0.80 - 0.24 * noise(t.a * 9.0, 0.0, 0.0, 65))
            return Skin(c * (0.72 + 0.5 * noise(t.r * 12.0, t.a * 6.0, 0.0, 67))[..., None], 0.0, alpha=ragged, thin=0.4 * t.r, rough=0.5)
        d = e["eye"][0] - 0.035
        h = f.top(d) * 0.86
        x = float(f.side(np.array(d), np.array(h)))
        tube(f, "horn", [(x * 0.8, d + 0.008, h - 0.02), (x + 0.012, d - 0.012, h + 0.5 * long), (x + 0.030, d + 0.006, h + long)], [[0, 0.017], [0.5, 0.013], [1, 0.016]], horn, (44, 40), 8, lambda R: SKULL, 3.0, mirror=True, n=6)


def crest(f, name, a, b, tall, painter, px, columns, below=False):
    """The fin along the back (or under the tail) that ends round the tip of the tail."""
    q = np.linspace(0.0, 1.0, columns)
    s = a + (b - a) * q
    H = curve(tall, q)
    lean = 0.35 * H + 0.10 * smooth(0.93, 1.0, q)
    sink = 0.05 * smooth(1.0, 0.9, q) + 0.004
    foot = f.bottom(s) + sink if below else f.top(s) - sink
    end = smooth(0.90, 1.0, q)
    tip = foot + (-1.0 if below else 1.0) * (sink + H * (1.0 - 0.85 * end ** 2))
    f.fin(name, np.column_stack([q, s, foot]), np.column_stack([q, s + lean, tip]), painter, px, nr=4, columns=columns, flutter=0.35, beat=26.0)
    for uv2 in f.model.uv2[-1:]:
        uv2[:, 1] = np.mod(uv2[:, 1], 0.995)              # 1 and more means a limb


def moray(name):
    e = EELS[name]
    f = Eel(name, e)
    colour, flesh, lines = COLOURS[name]
    T, c = f.T, f.corner
    # everything is painted by d and by how far round the body it lies (g, in heads)
    maps = lambda angles: lambda d: dict(g=f.round(d, angles(d)))
    pull = lambda d: smooth(c + 0.285, c + 0.05, d)              # how much of the turn of the jaw the throat takes

    def stretch(D):
        """The cheek goes with the skull, the skin of the throat with the jaw."""
        d = D[:, 0]
        n = D.shape[1]
        u = np.minimum(np.arange(n) / (INNER * (n - 1.0) / (INNER + OUTER)), 1.0)[None]
        skull = turn_of_skull(D)
        return skull + (pull(D) - skull) * f.closed(d)[:, :1 + INNER + OUTER] * smooth(1.0, 0.55, u), 3.0

    def folds(t):
        """Fine on the head, wider on the trunk, where the texture could not show the fine ones."""
        k = smooth(0.80, 1.08, t.d)
        fine = wrinkles(t.d, t.g, 71) * (1.0 - k) if np.any(k < 1.0) else 0.0
        return fine * smooth(0.30, 0.9, t.d) + 0.55 * k * wrinkles(t.d, t.g, 75, 2.4)

    def upper_skin(t):
        col, relief, rough, _ = colour(t)
        w, l = folds(t), throat_lines(f, t) * lines
        col = col * (1.0 - 0.26 * w - 0.55 * l)[..., None]
        return finish(f, t, col, relief - 0.0025 * w - 0.010 * l, rough, t.inside, flesh)

    def lower_skin(t):
        col, relief, rough, _ = colour(t)
        l = throat_lines(f, t) * lines
        col = col * (1.0 - 0.55 * l)[..., None]
        return finish(f, t, col, relief - 0.010 * l, rough, t.inside, flesh)

    def trunk_skin(t):
        col, relief, rough, _ = colour(t)
        w, l = folds(t), throat_lines(f, t) * lines
        # the packets of muscle show faintly, bent like arrows
        v = np.abs(t.g) / np.maximum(0.25 * t.girth / f.L, 0.02)
        m = t.d / 0.105 + 1.1 * np.abs(v - 0.5)
        seam = np.exp(-((m - np.round(m)) / 0.16) ** 2) * smooth(1.6, 1.2, v) * smooth(0.35, 0.65, fbm(t.d * 1.5, t.g * 2.0, 0.0, 73, 3)) * smooth(1.2, 2.2, t.d)
        col = col * (1.0 - 0.26 * w - 0.05 * seam - 0.55 * l)[..., None]
        return finish(f, t, col, relief - 0.0025 * w - 0.0014 * seam - 0.010 * l, rough, np.zeros_like(t.d), flesh)

    head = np.concatenate([[0.0015, 0.006, 0.014, 0.027, 0.045, 0.068, 0.096, 0.13, 0.165, 0.20, 0.235, 0.27, 0.305, 0.34], np.linspace(0.375, c - 0.01, 3), c + np.array([0.015, 0.04, 0.07, 0.10, 0.135, 0.17, 0.205, 0.24, 0.28]), np.linspace(c + 0.33, 1.12, 5)])
    trunk = np.concatenate([[1.12], np.arange(1.30, T - 1.3, 0.205 if T < 9.0 else 0.27), np.linspace(T - 1.2, T - 0.02, 9)])
    up_in = lambda d: dict(maps(f.upper_angles)(d), inside=np.where(np.arange(INNER + OUTER + 1)[None] < INNER, 1.0 - f.closed(d), 0.0))
    loft(f, "head", head, f.upper, (600, 470), upper_skin, stretch, tip=f.place(0.0, 0.0, 0.5 * (f.top(0.0) + f.lips(0.0))), after=trunk[1], more=up_in)
    # behind the head half the points are enough
    thin = lambda g: lambda d: g(d)[:, ::2]

    def body(d):
        X, H, k = f.upper(d)
        return X[:, ::2], H[:, ::2], k[::2]
    loft(f, "trunk", trunk, body, (1010, 260), trunk_skin, lambda d: (0.0, 0.0), end=f.place(0.0, T, 0.0), before=head[-2], more=lambda d: dict(g=thin(lambda x: f.round(x, f.upper_angles(x)))(d)))
    tip = 0.012
    jaw = np.concatenate([tip + np.array([0.0015, 0.006, 0.014, 0.027, 0.045, 0.070, 0.10, 0.135, 0.17, 0.205, 0.24, 0.275, 0.31]), np.linspace(0.35, c, 3), c + np.array([0.03, 0.06, 0.09, 0.125, 0.16, 0.20, 0.24, 0.285])])
    low_in = lambda d: dict(maps(f.lower_angles)(d), inside=np.repeat((np.arange(OUTER // 2 + INNER + 4)[None] > OUTER // 2 + 3) * 1.0, len(d), axis=0))
    shift = lambda d: np.maximum(d - tip * smooth(0.10, tip, d), 0.0008)      # the lower jaw begins a little behind the upper one

    def lower(d):
        return f.lower(shift(d))
    loft(f, "jaw", jaw, lower, (396, 330), lower_skin, lambda d: (pull(d), 3.0), tip=f.place(0.0, tip, 0.5 * (f.bottom(0.0) + f.lips(0.0))), end=f.place(0.0, jaw[-1] + 0.01, f.bottom(jaw[-1]) + 0.02), more=lambda d: low_in(shift(d)))
    teeth(f)
    web(f, flesh)
    nostrils(f, name)
    look = dict(EYES[name])
    f.eye(e["eye"][0], e["eye"][1], e["eye"][2], lambda t: eye_skin(t, look["iris"], look["ring"], look["pupil"], skin=look["skin"], dark_top=look["dark_top"], glow=look["glow"], rim=look["rim"], notch=0.0, silver=0.12),
          bulge=0.42, px=120, motion=(SKULL, 3.0))

    def fin(t):
        t.d = t.s
        t.g = np.maximum(t.h, 0.0) * 1.35 + 0.05 if t.above else np.minimum(t.h, 0.0) * 1.35 - 0.05
        col, _, _, fine = colour(t)
        k = fin_skin(t, 190 if t.above else 120, col, col * 0.80, root=col * 0.72, notch=0.10, cut=0.012, fray=0.02, thin=0.22, L=f.L * 0.5, rough=0.48)
        if name == "moray_green":
            k.color = k.color * mix(0.80, 1.12, smooth(0.10, 0.95, t.r))[..., None]
        elif name != "moray_zebra":
            k.color = mix(k.color, rgb("#d9c69a") if name == "moray_jewel" else rgb("#cfc8b0"), 0.65 * smooth(0.90, 0.97, t.r))         # a pale hem
        return k

    def of(above):
        def paint(t):
            t["above"] = above
            return fin(t)
        return paint
    crest(f, "dorsal", e["start"], T + 0.02, e["fin"], of(True), (1010, 60), 54 if e["start"] < 2.0 else 14)
    vent = 0.5 * T if name != "moray_zebra" else e["start"]
    under = [[r[0], 0.72 * r[1]] for r in e["fin"]]
    crest(f, "anal", vent, T + 0.02, under, of(False), (640, 44), 30 if e["start"] < 2.0 else 14, below=True)
    f.save()
    print("  %s: jaw_hinge Vector3(0.0, %.4f, %.4f), length %.3f" % (name, f.hinge[1] * f.L, f.hinge[0] * f.L, T * f.L))


SPECIES = {n: (lambda n=n: moray(n)) for n in EELS}
