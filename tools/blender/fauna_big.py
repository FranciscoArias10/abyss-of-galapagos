"""The large animals of make_fauna.py: sharks, the eagle ray (the manta is in fauna_manta.py), the green turtle and the sea lion.

They use the kit of fauna_fish.py (outlines in lengths of the animal, s from the snout, h up)
with thick fins and flippers in place of membranes.
"""
import math

import numpy as np

from fauna_common import (Patch, Skin, cells, curve, fbm, grid_normals, line_distance, mix, noise, path, rgb, smooth, unit)
from fauna_fish import (TAU, Fish, eye_skin, groove, hue)


def denticles(t, size=0.0016, seed=51):
    """The grain of a shark's skin: relief in metres and a faint tone."""
    x, g = t.x / size, t.g / size
    n = noise(x * 0.55, g * 1.3, 0.0, seed) + 0.6 * noise(x * 1.3, g * 2.7, 0.0, seed + 1)
    return size * 0.045 * n, n / 1.6 - 0.5


def shark_skin(t, top, belly, line, seed, blur=0.020, wander=0.030):
    """Dark above and pale below; line: the height where one turns into the other."""
    w = wander * (fbm(t.s * 9.0, t.h * 14.0, 0.0, seed, 4) - 0.5) * 2.0
    below = smooth(blur, -blur, t.h - line + w)
    tone = 0.84 + 0.22 * hue(t, seed + 3, 4.0) + 0.16 * (fbm(t.s * 26.0, t.h * 34.0, 0.0, seed + 5, 3) - 0.5)
    c = mix(np.asarray(top) * tone[..., None], np.asarray(belly) * (0.92 + 0.10 * tone)[..., None], below)
    return c, below


def gills(t, c, first, step, top, bottom, n=5, lean=0.010, width=0.0021):
    """The slits: n short dark lines with a lifted front edge."""
    h = np.zeros_like(t.s)
    for k in range(n):
        x = first + step * k
        a, b = top - 0.0035 * abs(k - 1.5), bottom + 0.0030 * abs(k - 2.0)
        x = x + 0.0012 * math.sin(k * 7.0)
        g, _, d = groove(t, [(x + lean, a), (x + 0.15 * lean, 0.6 * a + 0.4 * b), (x + 0.1 * lean, 0.3 * a + 0.7 * b), (x + 0.45 * lean, b)], width, 0.30)
        c = c * (1.0 - 0.52 * g)[..., None]
        front = np.exp(-((t.s - x + 0.30 * step) / (0.34 * step)) ** 2) * smooth(b, b + 0.014, t.h) * smooth(a, a - 0.014, t.h)
        c = c * (1.0 + 0.07 * front)[..., None]
        h = h + 0.0016 * front - 0.0024 * g
    return c, h


def fleshy(t, c, thin=0.0, rough=0.62, edge=0.045, seed=61):
    """A thick fin: no rays to see, only grain, a ragged hair of a trailing edge."""
    wear = noise(t.r * 46.0, 0.0, 0.0, seed) * noise(t.r * 9.0, 4.0, 0.0, seed)
    q = t.c if "c" in t else t.q
    n = fbm(t.r * 40.0, q * 26.0, 0.0, seed + 1, 3) - 0.5
    faint = np.sin(t.r * 0.0 + q * 60.0 + 3.0 * noise(t.r * 4.0, q * 4.0, 0.0, seed + 2))
    c = c * (1.0 + 0.16 * n + 0.015 * faint)[..., None]
    return Skin(c, 0.0009 * n, alpha=smooth(1.0 - 0.6 * edge * wear, 0.985 - 0.6 * edge * wear, q) if "c" in t else 1.0, thin=thin, rough=rough)


def shark_tail(f, painter, px, upper=0.300, rise=0.150, lower=0.118, drop=0.105, fork=0.070, hp=0.030, thick=0.026):
    """The uneven tail of a shark: a long upper lobe with its notch, a short lower one."""
    m = 0.006
    f.blade("tail", [[0, 0.955, -hp * 0.80], [0.35, 0.985, -0.004], [0.7, 0.985, 0.014], [1, 0.945, hp]],
            [[0, 1.0 + lower * 0.55, m - drop], [0.05, 1.0 + lower * 0.86, m - drop * 1.02], [0.16, 1.0 + fork * 1.05, m - drop * 0.42], [0.30, 1.0 + fork * 0.86, m + rise * 0.04],
             [0.46, 1.0 + fork * 1.45, m + rise * 0.30], [0.60, 1.0 + upper * 0.60, m + rise * 0.52], [0.70, 1.0 + upper * 0.80, m + rise * 0.70], [0.745, 1.0 + upper * 0.812, m + rise * 0.745],
             [0.79, 1.0 + upper * 0.875, m + rise * 0.775], [0.90, 1.0 + upper * 0.975, m + rise * 0.920], [1.0, 1.0 + upper * 1.00, m + rise * 1.00]], painter, px, thick, nr=9, columns=23, flutter=0.0)


def whitetip():
    """Whitetip reef shark (Triaenodon obesus), 1.6 m: slim, grey-brown with a few dark spots, a
    short blunt head and white tips to its first back fin and its tail."""
    rings = np.array([0.0005, 0.003, 0.008, 0.016, 0.027, 0.041, 0.058, 0.078, 0.10, 0.125, 0.152, 0.182, 0.215, 0.25, 0.29, 0.335, 0.385, 0.44, 0.50,
                      0.56, 0.62, 0.68, 0.735, 0.785, 0.83, 0.87, 0.905, 0.935, 0.965, 1.0])
    f = Fish("whitetip", 1.27,
             top=[[0, 0.0], [0.008, 0.012], [0.025, 0.022], [0.06, 0.036], [0.11, 0.050], [0.17, 0.060], [0.25, 0.068], [0.35, 0.074], [0.45, 0.073],
                  [0.56, 0.064], [0.67, 0.053], [0.78, 0.043], [0.88, 0.034], [0.95, 0.030], [1.0, 0.030]],
             bottom=[[0, 0.0], [0.008, -0.010], [0.025, -0.018], [0.06, -0.028], [0.11, -0.038], [0.18, -0.049], [0.27, -0.057], [0.37, -0.061], [0.47, -0.059],
                     [0.58, -0.050], [0.69, -0.039], [0.80, -0.029], [0.90, -0.022], [1.0, -0.021]],
             wide=[[0, 0.0], [0.006, 0.026], [0.018, 0.043], [0.045, 0.059], [0.085, 0.068], [0.14, 0.072], [0.22, 0.075], [0.31, 0.076], [0.42, 0.070],
                   [0.54, 0.058], [0.66, 0.043], [0.78, 0.030], [0.88, 0.022], [0.95, 0.019], [1.0, 0.016]],
             mid=[[0, 0.0], [0.05, 0.004], [0.15, 0.006], [0.4, 0.004], [1.0, 0.004]], full=(2.25, 2.5), px=(1980, 760), tex=(2048, 1536), half=15, rings=rings)
    L = f.L
    grey, pale, dark, white = rgb("#69665e"), rgb("#bdb8aa"), rgb("#33322f"), rgb("#dedcd3")

    def skin(t):
        s, h, x = t.s, t.h, np.abs(t.P[..., 0]) / L
        line = curve([[0.0, -0.004], [0.10, -0.012], [0.25, -0.022], [0.5, -0.026], [0.8, -0.016], [1.0, -0.012]], s)
        c, below = shark_skin(t, grey, pale, line, 5, blur=0.034, wander=0.022)
        # a few scattered dark spots
        d, _, who, _, _ = cells(t.x / 0.085, t.g / 0.085, 8, 0.9)
        r = 0.085 * (0.5 + who)
        c = mix(c, dark, 0.50 * smooth(0.13 * (0.6 + who), 0.06, d + 0.05 * (noise(t.x / 0.01, t.g / 0.01, 0.0, 4) - 0.5)) * (who > 0.62) * (1.0 - below))
        c = mix(c, grey * 0.88, 0.8 * smooth(0.985, 1.02, s))
        c, slits = gills(t, c, 0.196, 0.0145, 0.026, -0.022)
        # the mouth, a wide bow under the snout; the flaps of the nostrils
        under = smooth(-0.004, -0.014, h)
        bow = 0.052 + 0.95 * np.maximum(x - 0.004, 0.0) ** 1.35 * 1.0
        mouth = np.exp(-((s - bow) / 0.0024) ** 2) * smooth(0.056, 0.047, x) * under
        c = mix(c, rgb("#2a1d1b"), 0.85 * mouth)
        c = mix(c, rgb("#b9a79a"), 0.45 * np.exp(-((s - bow + 0.007) / 0.006) ** 2) * smooth(0.052, 0.044, x) * under)
        nose = smooth(1.2, 0.7, np.hypot((s - 0.026) / 0.0065, (x - 0.027) / 0.0045)) * smooth(0.002, -0.008, h)
        c = mix(c, dark * 0.7, 0.8 * nose)
        grain, tone = denticles(t)
        c = c * (1.0 + 0.10 * tone)[..., None]
        pores = smooth(0.24, 0.14, cells(t.x / 0.010, t.g / 0.010, 12, 0.9)[0]) * smooth(0.075, 0.03, s) * (1.0 - below)
        c = c * (1.0 - 0.28 * pores)[..., None]
        return Skin(c, grain + L * slits - L * 0.004 * mouth - L * 0.004 * nose, rough=0.60 - 0.06 * below)

    f.body(skin, edge=(0.96, 0.80, 0.55))

    def fin(tip=None, under=False, seed=0):
        """Grey, darker toward the edge; white above the height `tip`."""
        def paint(t):
            q = t.c if "c" in t else t.q
            base = np.broadcast_to(pale if under else grey * 0.90, t.r.shape + (3,))
            c = mix(base, dark if not under else grey, (0.45 if not under else 0.6) * smooth(0.35, 0.95, t.r))
            if tip:
                k = t.h + 0.004 * (noise(q * 9.0, t.r * 9.0, 0.0, 70 + seed) - 0.5)
                w = smooth(tip - 0.0022, tip + 0.0022, k)
                c = mix(c, dark * 0.9, 0.55 * smooth(tip - 0.018, tip, k) * (1.0 - w))
                c = mix(c, white, w)
            return fleshy(t, c, seed=61 + seed)
        return paint

    f.blade("dorsal", [[0, 0.420, 0.062], [0.5, 0.490, 0.058], [1, 0.560, 0.052]],
            [[0, 0.500, 0.150], [0.10, 0.525, 0.174], [0.20, 0.548, 0.177], [0.36, 0.553, 0.150], [0.62, 0.562, 0.104], [0.86, 0.594, 0.068], [1, 0.604, 0.060]], fin(0.147), (280, 260), 0.024, columns=19)
    f.blade("dorsal2", [[0, 0.728, 0.036], [0.5, 0.775, 0.034], [1, 0.822, 0.028]],
            [[0, 0.782, 0.092], [0.10, 0.798, 0.108], [0.20, 0.812, 0.108], [0.40, 0.816, 0.086], [0.70, 0.828, 0.054], [1, 0.852, 0.040]], fin(0.0985, seed=1), (200, 180), 0.017, columns=17)
    f.blade("anal", [[0, 0.752, -0.022], [0.5, 0.795, -0.020], [1, 0.838, -0.016]],
            [[0, 0.806, -0.070], [0.12, 0.822, -0.084], [0.24, 0.834, -0.082], [0.45, 0.838, -0.060], [0.75, 0.850, -0.034], [1, 0.866, -0.026]], fin(seed=2), (180, 160), 0.015, columns=17)

    def tail(t):
        q = t.q
        c = np.broadcast_to(grey * 0.92, t.r.shape + (3,))
        c = mix(c, dark, 0.35 * smooth(0.4, 0.95, t.r))
        w = smooth(1.170, 1.195, t.s + 0.02 * (noise(q * 9.0, t.r * 9.0, 0.0, 77) - 0.5)) * smooth(0.075, 0.095, t.h)
        c = mix(c, white, w)
        return fleshy(t, c, seed=66)

    shark_tail(f, tail, (330, 360), upper=0.270, rise=0.115, lower=0.100, drop=0.088, fork=0.060, hp=0.027, thick=0.022)
    f.foil("pectoral", [[0, 0.030, 0.245, -0.028], [0.3, 0.085, 0.272, -0.036], [0.7, 0.145, 0.318, -0.052], [0.92, 0.175, 0.352, -0.061], [1, 0.183, 0.372, -0.063]],
           [[0, 0.030, 0.335, -0.030], [0.25, 0.078, 0.352, -0.036], [0.5, 0.112, 0.360, -0.046], [0.8, 0.156, 0.378, -0.058], [1, 0.184, 0.378, -0.063]],
           [[0, 0.018], [0.4, 0.012], [0.85, 0.006], [1, 0.0015]], fin(seed=3), fin(under=True, seed=4), (300, 210))
    f.foil("pelvic", [[0, 0.022, 0.545, -0.040], [0.5, 0.050, 0.566, -0.050], [1, 0.072, 0.602, -0.057]], [[0, 0.018, 0.625, -0.034], [0.5, 0.046, 0.622, -0.047], [1, 0.073, 0.609, -0.057]],
           [[0, 0.010], [0.6, 0.006], [1, 0.0015]], fin(seed=5), fin(under=True, seed=6), (150, 150), nr=7)
    f.eye(0.074, 0.020, 0.0088, lambda t: slit_eye(t, rgb("#a39a76"), grey * 0.45), bulge=0.35, px=128)
    f.save()


def slit_eye(t, iris, skin, tilt=0.25, width=0.17):
    """A shark's eye: a pale iris and an upright cat's pupil, a pale lid under it."""
    x, y = t.ex + tilt * t.ey, t.ey
    d = np.hypot(t.ex, t.ey * 1.18)
    spokes = fbm(np.arctan2(y, x) * 7.0, d * 3.0, 0.0, 4, 3)
    c = np.asarray(iris, float) * (0.62 + 0.62 * spokes)[..., None]
    c = c * (1.0 - 0.45 * smooth(0.4, 0.95, d))[..., None]
    slit = smooth(1.0, 0.78, np.hypot(x / width, y / 0.74))
    c = mix(c, np.array([0.004, 0.005, 0.006]), slit)
    c = mix(c, np.asarray(skin, float) * 0.55, smooth(0.94, 1.04, d))
    return Skin(c, 0.0, alpha=smooth(1.062, 1.035, np.hypot(t.ex, t.ey)), rough=mix(0.14, 0.5, smooth(0.9, 1.0, d)), silver=0.25 * smooth(0.9, 0.7, d) * (1.0 - slit))


def hammerhead():
    """Scalloped hammerhead (Sphyrna lewini), 3 m: bronze-grey over white, a broad hammer with a
    notch in the middle of its front edge, a tall first fin, dusky tips under the pectorals."""
    W = 0.158                                       # half the hammer

    def bow(x, s):
        """The hammer sweeps back to its ends; its front edge is scalloped."""
        k = np.abs(x) / W
        sweep = 0.036 * k ** 2.1 + 0.0085 * np.exp(-(k / 0.11) ** 2) + 0.0060 * np.exp(-((k - 0.42) / 0.10) ** 2) + 0.0080 * np.exp(-((k - 0.80) / 0.075) ** 2)
        front = smooth(0.075, 0.0, s)
        return sweep * smooth(0.150, 0.060, s) - 0.010 * k ** 2 * (1.0 - front) * smooth(0.150, 0.085, s) + (0.036 * k ** 2.1 - sweep) * (1.0 - front) * smooth(0.150, 0.060, s)

    rings = np.array([0.0004, 0.0025, 0.007, 0.014, 0.024, 0.036, 0.048, 0.058, 0.066, 0.073, 0.080, 0.088, 0.098, 0.112, 0.130, 0.152, 0.180, 0.212, 0.248, 0.288,
                      0.332, 0.38, 0.43, 0.49, 0.55, 0.61, 0.67, 0.725, 0.775, 0.82, 0.86, 0.895, 0.93, 0.965, 1.0])
    f = Fish("hammerhead", 2.35,
             top=[[0, 0.0], [0.004, 0.0075], [0.014, 0.0135], [0.032, 0.0185], [0.055, 0.023], [0.075, 0.029], [0.10, 0.040], [0.14, 0.056], [0.20, 0.074], [0.28, 0.089],
                  [0.37, 0.095], [0.47, 0.090], [0.58, 0.074], [0.69, 0.057], [0.79, 0.043], [0.88, 0.034], [0.95, 0.031], [1.0, 0.031]],
             bottom=[[0, 0.0], [0.004, -0.0070], [0.014, -0.0125], [0.032, -0.017], [0.055, -0.021], [0.075, -0.027], [0.10, -0.036], [0.14, -0.047], [0.20, -0.060],
                     [0.28, -0.071], [0.37, -0.076], [0.47, -0.072], [0.58, -0.058], [0.69, -0.043], [0.79, -0.031], [0.88, -0.024], [1.0, -0.022]],
             wide=[[0, 0.0], [0.0025, 0.090], [0.008, 0.128], [0.018, 0.148], [0.032, 0.157], [0.048, W], [0.060, 0.152], [0.068, 0.136], [0.075, 0.108], [0.082, 0.080],
                   [0.092, 0.062], [0.108, 0.055], [0.14, 0.057], [0.20, 0.069], [0.28, 0.080], [0.37, 0.083], [0.48, 0.074], [0.60, 0.055], [0.72, 0.037], [0.84, 0.024],
                   [0.94, 0.019], [1.0, 0.016]],
             mid=[[0, 0.0], [0.08, 0.0], [0.2, 0.004], [0.5, 0.006], [1.0, 0.005]], full=(2.0, 2.1), px=(1980, 900), tex=(2048, 2048), half=19, rings=rings, bow=bow)
    L = f.L
    bronze, pale, dark = rgb("#6f6a5c"), rgb("#dcdad0"), rgb("#2c2b2a")

    def skin(t):
        x = np.abs(t.P[..., 0]) / L
        s, h = t.s, t.h
        on = smooth(0.125, 0.085, s)                                                    # on the hammer
        line = mix(curve([[0.0, -0.010], [0.12, -0.014], [0.25, -0.024], [0.5, -0.026], [0.8, -0.016], [1.0, -0.012]], s), -0.0035, on)
        c, below = shark_skin(t, bronze, pale, line, 15, blur=mix(0.020, 0.0045, on), wander=mix(0.030, 0.004, on))
        c = c * (1.0 - 0.15 * on * (1.0 - below) * smooth(0.05, 0.14, x))[..., None]
        c, slits = gills(t, c, 0.196, 0.0150, 0.030, -0.030, width=0.0018)
        under = smooth(-0.003, -0.010, h)
        # the mouth: a bow under the root of the hammer, teeth behind a thin lip
        k = x / 0.050
        arch = 0.080 + 0.040 * k ** 2.0
        mouth = np.exp(-((s - arch) / 0.0026) ** 2) * smooth(1.02, 0.90, k) * under
        c = mix(c, rgb("#2b1a19"), 0.88 * mouth)
        lip = np.exp(-((s - arch - 0.0055) / 0.0035) ** 2) * smooth(1.0, 0.85, k) * under
        c = mix(c, rgb("#c9aaa0"), 0.35 * lip)
        # nostrils near the ends of the front edge, and the groove that runs in from them
        front = s - 0.0
        slit = smooth(1.2, 0.6, np.hypot((x - 0.118) / 0.012, (front - 0.0075) / 0.0042)) * smooth(0.0015, -0.003, h)
        c = mix(c, dark * 0.5, 0.75 * slit)
        run = np.exp(-((front - 0.0055) / 0.0022) ** 2) * smooth(0.060, 0.080, x) * smooth(0.112, 0.105, x) * smooth(0.001, -0.003, h)
        c = c * (1.0 - 0.35 * run)[..., None]
        # pores under the snout
        d = cells(t.P[..., 0] / 0.011, s * L / 0.011, 12, 0.9)[0]
        pores = smooth(0.26, 0.13, d) * on * under * (1.0 - mouth)
        c = c * (1.0 - 0.16 * pores)[..., None]
        c = mix(c, bronze * 0.90, 0.8 * smooth(0.985, 1.02, s))
        grain, tone = denticles(t, 0.0024)
        c = c * (1.0 + 0.09 * tone)[..., None]
        lateral = np.exp(-((h - curve([[0.2, 0.030], [0.5, 0.026], [1.0, 0.010]], np.clip(s, 0.2, 1.0))) / 0.0016) ** 2) * smooth(0.2, 0.26, s)
        c = c * (1.0 - 0.10 * lateral)[..., None]
        return Skin(c, grain + L * slits + L * (0.0015 * lip - 0.004 * mouth - 0.003 * slit - 0.0012 * run), rough=0.58 - 0.05 * below)

    f.body(skin, edge=(0.96, 0.80, 0.55))

    def fin(under=False, tip=0.0, seed=0):
        def paint(t):
            c = np.broadcast_to(pale if under else bronze * 0.92, t.r.shape + (3,))
            c = mix(c, dark if not under else dark * 1.1, (0.35 if not under else tip) * smooth(0.55 if not under else 0.76, 0.95, t.r + 0.06 * (noise(t.r * 6.0, 3.0, 0.0, seed) - 0.5)))
            return fleshy(t, c, seed=91 + seed)
        return paint

    f.blade("dorsal", [[0, 0.315, 0.084], [0.5, 0.380, 0.084], [1, 0.440, 0.082]],
            [[0, 0.404, 0.214], [0.08, 0.424, 0.248], [0.16, 0.442, 0.257], [0.30, 0.440, 0.215], [0.55, 0.440, 0.140], [0.82, 0.468, 0.100], [1, 0.482, 0.090]], fin(), (430, 430), 0.024, nr=9, columns=21)
    f.blade("dorsal2", [[0, 0.795, 0.036], [0.5, 0.822, 0.034], [1, 0.850, 0.030]],
            [[0, 0.824, 0.058], [0.15, 0.836, 0.063], [0.35, 0.850, 0.057], [0.70, 0.876, 0.042], [1, 0.900, 0.036]], fin(seed=1), (190, 110), 0.013)
    f.blade("anal", [[0, 0.770, -0.026], [0.5, 0.810, -0.024], [1, 0.850, -0.020]],
            [[0, 0.808, -0.058], [0.15, 0.824, -0.068], [0.32, 0.834, -0.058], [0.65, 0.852, -0.036], [1, 0.880, -0.028]], fin(seed=2), (220, 130), 0.013)
    shark_tail(f, fin(seed=3), (560, 560), upper=0.330, rise=0.205, lower=0.150, drop=0.112, fork=0.066, hp=0.028, thick=0.024)
    f.foil("pectoral", [[0, 0.036, 0.245, -0.040], [0.3, 0.084, 0.268, -0.052], [0.7, 0.140, 0.312, -0.074], [0.92, 0.168, 0.346, -0.087], [1, 0.174, 0.362, -0.090]],
           [[0, 0.036, 0.330, -0.042], [0.25, 0.074, 0.336, -0.051], [0.5, 0.106, 0.344, -0.064], [0.8, 0.150, 0.364, -0.082], [1, 0.175, 0.367, -0.090]],
           [[0, 0.021], [0.4, 0.013], [0.85, 0.006], [1, 0.0015]], fin(seed=4), fin(True, 0.80, seed=5), (440, 290))
    f.foil("pelvic", [[0, 0.022, 0.560, -0.048], [0.5, 0.050, 0.582, -0.060], [1, 0.070, 0.616, -0.068]], [[0, 0.018, 0.640, -0.042], [0.5, 0.046, 0.636, -0.057], [1, 0.071, 0.623, -0.068]],
           [[0, 0.010], [0.6, 0.006], [1, 0.0015]], fin(seed=6), fin(True, 0.4, seed=7), (210, 190), nr=7)
    f.eye(0.046, 0.0008, 0.0084, lambda t: round_eye(t, bronze * 0.5, (0.34, 0.32, 0.25), 0.50), bulge=0.62, px=140, ball=True)
    f.save()


def galapagos_shark():
    """Galápagos shark (Carcharhinus galapagensis), 2.5 m: a heavy grey-bronze shark with a tall
    first fin over the end of its pectorals, a low ridge from there to the second one, a pale
    band that climbs its flank, plain fins with dusky ends and a dark hem to its tail."""
    rings = np.array([0.0005, 0.003, 0.008, 0.016, 0.027, 0.041, 0.056, 0.072, 0.088, 0.104, 0.121, 0.140, 0.161, 0.184, 0.210, 0.238, 0.268, 0.300, 0.336, 0.376, 0.42, 0.47,
                      0.52, 0.57, 0.62, 0.67, 0.72, 0.765, 0.81, 0.85, 0.885, 0.915, 0.94, 0.962, 0.982, 1.0])
    f = Fish("galapagos_shark", 1.92,
             top=[[0, 0.0], [0.006, 0.0095], [0.02, 0.0165], [0.05, 0.027], [0.10, 0.041], [0.16, 0.054], [0.23, 0.066], [0.31, 0.078], [0.39, 0.087], [0.46, 0.091],
                  [0.55, 0.086], [0.65, 0.074], [0.75, 0.058], [0.85, 0.041], [0.93, 0.030], [0.965, 0.026], [1.0, 0.029]],
             bottom=[[0, 0.0], [0.006, -0.0085], [0.02, -0.0145], [0.05, -0.0215], [0.09, -0.031], [0.13, -0.044], [0.18, -0.055], [0.25, -0.065], [0.33, -0.074], [0.42, -0.079],
                     [0.52, -0.077], [0.62, -0.066], [0.71, -0.050], [0.80, -0.035], [0.88, -0.025], [0.95, -0.020], [1.0, -0.021]],
             wide=[[0, 0.0], [0.005, 0.019], [0.015, 0.031], [0.035, 0.043], [0.065, 0.054], [0.105, 0.063], [0.15, 0.069], [0.21, 0.075], [0.29, 0.081], [0.38, 0.083],
                   [0.48, 0.077], [0.58, 0.066], [0.68, 0.051], [0.78, 0.036], [0.87, 0.024], [0.94, 0.0175], [1.0, 0.014]],
             mid=[[0, 0.0], [0.05, 0.002], [0.12, 0.000], [0.25, 0.002], [0.5, 0.003], [1.0, 0.004]], full=(2.0, 2.2), px=(1990, 860), tex=(2048, 2048), half=19, rings=rings)
    L = f.L
    bronze, umber, pale, dark = rgb("#77716a"), rgb("#5d574f"), rgb("#e2dfd6"), rgb("#2b2a29")

    def skin(t):
        s, h, x = t.s, t.h, np.abs(t.P[..., 0]) / L
        # the white of the belly begins low on the head, and behind the pectorals a pale band climbs the flank
        line = curve([[0.0, -0.004], [0.06, -0.010], [0.13, -0.018], [0.22, -0.016], [0.32, -0.024], [0.45, -0.034], [0.62, -0.030], [0.80, -0.016], [1.0, -0.010]], s)
        c, below = shark_skin(t, mix(bronze, umber, 0.55 * smooth(0.0, 0.085, h)), pale, line, 25, blur=0.017, wander=0.020)
        band = np.exp(-((h - curve([[0.0, 0.0], [0.36, -0.012], [0.55, 0.000], [0.72, 0.010], [0.90, 0.014], [1.0, 0.014]], s)) / 0.0085) ** 2) * smooth(0.33, 0.50, s) * smooth(0.90, 0.74, s)
        c = mix(c, pale * 0.80, 0.38 * band)
        c = c * (1.0 - 0.10 * np.exp(-((h - line - 0.017) / 0.009) ** 2) * smooth(0.36, 0.5, s) * smooth(0.86, 0.7, s))[..., None]
        cut, slits = gills(t, c, 0.262, 0.0165, 0.026, -0.026, width=0.0016, lean=0.007)
        c = mix(c, cut, 0.80)
        # the mouth: a wide arch under the snout whose corners turn down, a lip a shade darker
        under = smooth(-0.010, -0.016, h)
        k = x / 0.0475
        arch = 0.077 + 0.079 * np.abs(np.clip(k, 0.0, 1.2)) ** 2.2
        ends = smooth(1.03, 0.95, k)
        thin = 0.0010 + 0.0013 * smooth(1.0, 0.45, k) * (0.75 + 0.5 * noise(x * 160.0, s * 60.0, 0.0, 14))
        mouth = np.exp(-((s - arch + 0.0012 * (noise(x * 90.0, 0.0, 0.0, 15) - 0.5)) / thin) ** 2) * ends * under
        inner = np.exp(-(np.maximum(s - arch, 0.0) / 0.0065) ** 2) * (s > arch) * smooth(1.0, 0.8, k) * under
        c = mix(c, rgb("#b9a79b"), 0.42 * inner)
        c = mix(c, rgb("#8c8379"), 0.42 * np.exp(-((s - arch + 0.006) / 0.007) ** 2) * ends * under)
        c = mix(c, rgb("#3a2c28"), 0.84 * mouth)
        jowl = np.exp(-(np.hypot((s - 0.163) / 0.012, (h + 0.041) / 0.010)) ** 2)                      # the hollow behind them
        c = c * (1.0 - 0.16 * jowl)[..., None]
        # the nostrils: a slit with a small flap over it
        nose = smooth(1.15, 0.70, np.hypot((s - 0.036 - 0.35 * (x - 0.030)) / 0.0045, (x - 0.030) / 0.0085)) * smooth(0.002, -0.006, h)
        c = mix(c, dark * 0.6, 0.85 * nose)
        flap = smooth(1.15, 0.70, np.hypot((s - 0.030 - 0.35 * (x - 0.030)) / 0.0045, (x - 0.028) / 0.0060)) * smooth(0.002, -0.006, h)
        c = mix(c, pale * 0.82, 0.35 * flap)
        # pores about the snout, the line along its flank, a paler ring round the eye
        d = cells(t.x / 0.0105, t.g / 0.0105, 12, 0.95)[0]
        pores = smooth(0.24, 0.12, d) * smooth(0.10, 0.03, s) * (1.0 - mouth)
        c = c * (1.0 - 0.17 * pores)[..., None]
        ring = np.hypot(s - 0.1085, (h - 0.0125) * 1.1)
        c = mix(c, pale * 0.80, 0.16 * smooth(0.0165, 0.0100, ring))
        c = c * (1.0 - 0.30 * np.exp(-((ring - 0.0086) / 0.0014) ** 2))[..., None]
        lateral = np.exp(-((h - curve([[0.2, 0.034], [0.45, 0.034], [0.75, 0.022], [1.0, 0.010]], np.clip(s, 0.2, 1.0))) / 0.0013) ** 2) * smooth(0.2, 0.26, s)
        c = c * (1.0 - 0.09 * lateral)[..., None]
        # the scars of a life among others: bites of courtship on the flanks, nicks
        luck = np.random.default_rng(7)
        scar = np.zeros_like(s)
        for _ in range(13):
            o, a, long = np.array([luck.uniform(0.24, 0.90), luck.uniform(-0.02, 0.055)]), luck.uniform(-0.6, 0.6), luck.uniform(0.008, 0.030)
            way = np.array([math.cos(a), math.sin(a)]) * long
            e, at, _ = line_distance(s, h, path([o - way, o + 0.12 * np.array([-way[1], way[0]]), o + way], 7), reach=0.01)
            scar = np.maximum(scar, smooth(0.0013, 0.0004, e) * smooth(0.0, 0.25, at) * smooth(1.0, 0.7, at))
        c = mix(c, rgb("#a49d92"), 0.40 * scar)
        c = mix(c, umber, 0.6 * smooth(0.985, 1.02, s))
        grain, tone = denticles(t, 0.0021)
        c = c * (1.0 + 0.09 * tone)[..., None]
        keel = np.exp(-(x / 0.0035) ** 2) * smooth(0.57, 0.62, s) * smooth(0.87, 0.83, s) * (h > 0.0)            # the ridge between its fins
        return Skin(c, grain + L * slits + L * (0.0022 * keel + 0.0016 * inner - 0.0045 * mouth - 0.0035 * nose + 0.0012 * flap - 0.0016 * jowl - 0.0004 * scar), rough=0.58 - 0.05 * below)

    f.body(skin, edge=(0.96, 0.80, 0.55))

    def fin(under=False, tip=0.45, seed=0, start=0.62):
        def paint(t):
            q = t.c if "c" in t else t.q
            c = np.broadcast_to(pale * 0.96 if under else mix(bronze, umber, 0.45), t.r.shape + (3,))
            wob = 0.10 * (noise(q * 5.0, t.r * 6.0, 0.0, seed) - 0.5)
            c = mix(c, dark, tip * smooth(start, 0.99, t.r + wob))
            c = mix(c, dark, 0.30 * smooth(0.80, 0.98, q + 0.5 * wob) * (0.3 if under else 1.0))                  # its hind edge
            return fleshy(t, c, seed=121 + seed)
        return paint

    f.blade("dorsal", [[0, 0.392, 0.082], [0.5, 0.455, 0.083], [1, 0.520, 0.080]],
            [[0, 0.476, 0.185], [0.07, 0.498, 0.216], [0.14, 0.519, 0.230], [0.22, 0.529, 0.222], [0.40, 0.527, 0.168], [0.62, 0.533, 0.122], [0.85, 0.558, 0.094], [1, 0.574, 0.085]], fin(tip=0.35), (420, 420), 0.024, nr=9, columns=21)
    f.blade("dorsal2", [[0, 0.843, 0.038], [0.5, 0.872, 0.034], [1, 0.900, 0.030]],
            [[0, 0.876, 0.062], [0.12, 0.888, 0.070], [0.26, 0.898, 0.067], [0.55, 0.910, 0.050], [0.82, 0.932, 0.038], [1, 0.946, 0.034]], fin(seed=1, tip=0.6), (170, 120), 0.013)
    f.blade("anal", [[0, 0.836, -0.026], [0.5, 0.866, -0.023], [1, 0.896, -0.020]],
            [[0, 0.866, -0.056], [0.13, 0.880, -0.066], [0.28, 0.889, -0.060], [0.58, 0.898, -0.040], [0.84, 0.918, -0.029], [1, 0.932, -0.026]], fin(seed=2, tip=0.6), (170, 120), 0.012)

    def tail(t):
        c = np.broadcast_to(mix(bronze, umber, 0.40), t.r.shape + (3,))
        c = mix(c, pale * 0.8, 0.25 * smooth(0.010, -0.030, t.h) * smooth(0.6, 0.2, t.r))
        hem = np.maximum(smooth(0.80, 1.0, t.r + 0.05 * (noise(t.q * 14.0, 0.0, 0.0, 131) - 0.5)) * smooth(0.10, 0.30, t.q), smooth(0.11, 0.17, t.h))
        return fleshy(t, mix(c, dark, 0.80 * hem), seed=127)

    shark_tail(f, tail, (430, 470), upper=0.292, rise=0.190, lower=0.128, drop=0.098, fork=0.062, hp=0.026, thick=0.024)
    # the pectorals: long and hooked; it lowers them when it threatens (limb 1 of the shader)
    f.foil("pectoral", [[0, 0.040, 0.296, -0.042], [0.2, 0.082, 0.318, -0.052], [0.5, 0.144, 0.362, -0.068], [0.78, 0.200, 0.418, -0.084], [0.94, 0.229, 0.460, -0.092], [1, 0.236, 0.482, -0.094]],
           [[0, 0.040, 0.404, -0.046], [0.14, 0.074, 0.421, -0.052], [0.32, 0.104, 0.424, -0.059], [0.6, 0.156, 0.446, -0.072], [0.86, 0.212, 0.482, -0.087], [1, 0.237, 0.493, -0.094]],
           [[0, 0.022], [0.4, 0.014], [0.85, 0.006], [1, 0.0015]], fin(seed=4, tip=0.45), fin(True, 0.85, seed=5, start=0.80), (460, 330), sway=[[0, 0.0], [0.10, 0.35], [0.25, 1.0], [1, 1.0]], limb=1.0)
    f.foil("pelvic", [[0, 0.022, 0.655, -0.046], [0.5, 0.048, 0.676, -0.055], [1, 0.066, 0.708, -0.061]], [[0, 0.018, 0.735, -0.038], [0.5, 0.044, 0.728, -0.052], [1, 0.067, 0.716, -0.061]],
           [[0, 0.010], [0.6, 0.006], [1, 0.0015]], fin(seed=6), fin(True, 0.5, seed=7), (190, 170), nr=7)
    P0, _ = f.skin(np.array(0.345), np.array(-0.043))
    print("  galapagos_shark: limb_fore Vector3(%.4f, %.4f, %.4f)" % (P0[0], P0[2], -P0[1]))
    f.eye(0.1085, 0.0125, 0.0084, lambda t: slit_eye(t, rgb("#6b6656"), umber * 0.55, tilt=0.10, width=0.42), bulge=0.36, px=150)
    f.save()


def bullhead():
    """Galápagos bullhead shark (Heterodontus quoyi), 0.9 m: a stout grey-brown shark strewn with
    black spots as big as its eye, a blunt head with a ridge over each eye, a thorn before each of
    its two back fins. It lies on ledges, and walks about on its pectorals."""
    rings = np.array([0.0004, 0.0025, 0.007, 0.014, 0.024, 0.037, 0.052, 0.068, 0.085, 0.103, 0.122, 0.143, 0.166, 0.192, 0.222, 0.256, 0.295, 0.34, 0.39, 0.445, 0.50,
                      0.555, 0.61, 0.665, 0.72, 0.775, 0.825, 0.87, 0.91, 0.945, 0.975, 1.0])
    f = Fish("bullhead", 0.72,
             top=[[0, -0.0240], [0.004, -0.0040], [0.014, 0.0140], [0.032, 0.0350], [0.060, 0.0620], [0.095, 0.0850], [0.135, 0.0960], [0.18, 0.0970], [0.25, 0.0985], [0.34, 0.0975],
                  [0.43, 0.0930], [0.53, 0.0790], [0.63, 0.0620], [0.73, 0.0480], [0.82, 0.0390], [0.90, 0.0310], [0.96, 0.0270], [1.0, 0.0270]],
             bottom=[[0, -0.0240], [0.004, -0.0370], [0.014, -0.0450], [0.032, -0.0520], [0.060, -0.0580], [0.095, -0.0630], [0.14, -0.0690], [0.20, -0.0750], [0.29, -0.0820],
                     [0.38, -0.0840], [0.48, -0.0760], [0.59, -0.0570], [0.69, -0.0410], [0.79, -0.0290], [0.89, -0.0210], [1.0, -0.0180]],
             wide=[[0, 0.0], [0.003, 0.0250], [0.010, 0.0420], [0.025, 0.0600], [0.050, 0.0770], [0.085, 0.0910], [0.13, 0.0990], [0.19, 0.1020], [0.27, 0.1010], [0.36, 0.0940],
                   [0.46, 0.0790], [0.57, 0.0600], [0.68, 0.0430], [0.79, 0.0300], [0.89, 0.0210], [0.96, 0.0165], [1.0, 0.0140]],
             mid=[[0, -0.0240], [0.014, -0.0200], [0.05, -0.0120], [0.14, -0.0080], [0.3, -0.012], [0.5, -0.008], [0.8, 0.002], [1.0, 0.004]], full=(2.15, 2.5), px=(1990, 900), tex=(2048, 1536), half=21, rings=rings)
    L = f.L
    dun, umber, pale, ink, white = rgb("#8d8177"), rgb("#6a5f57"), rgb("#ccc4b7"), rgb("#1c1918"), rgb("#ded9ce")

    def ridges(s, a, x, h):
        """The ridge over each eye, that ends in a step behind it, and the hollow between the two."""
        along = smooth(0.030, 0.075, s) * smooth(0.215, 0.175, s)
        up = np.exp(-((a - 0.90) / 0.20) ** 2) * along
        hollow = np.exp(-((a - 0.5 * math.pi) / 0.34) ** 2) * along
        socket = np.exp(-((a - 0.46) / 0.22) ** 2) * np.exp(-((s - 0.112) / 0.040) ** 2)
        return x + 0.0160 * up - 0.0070 * socket, h + 0.0175 * up - 0.0080 * hollow

    def spots(x, g, keep):
        """The black spots at (x, g) metres of the skin: single, in twos and threes."""
        out = np.zeros(np.shape(x))
        for size, seed, share in ((0.050 * L, 5, 0.60), (0.034 * L, 6, 0.24)):
            d, _, who, _, _ = cells(x / size, g / size, seed, 0.85)
            r = (0.0135 * L if seed == 5 else 0.0082 * L) / size * (0.62 + 0.62 * ((who * 7.0) % 1.0))
            wob = 0.05 * (noise(x / (0.007 * L), g / (0.007 * L), 0.0, seed + 9) - 0.5)
            out = np.maximum(out, smooth(r + 0.055, r - 0.045, d + wob) * (who > 1.0 - share * keep))
        return out

    def skin(t):
        s, h, x = t.s, t.h, np.abs(t.P[..., 0]) / L
        line = curve([[0.0, -0.036], [0.10, -0.044], [0.25, -0.052], [0.42, -0.052], [0.6, -0.034], [0.8, -0.016], [1.0, -0.008]], s)
        c, below = shark_skin(t, mix(dun, umber, 0.85 * smooth(0.01, 0.085, h + 0.012 * (noise(s * 22.0, h * 30.0, 0.0, 7) - 0.5))), pale, line, 35, blur=0.026, wander=0.022)
        saddle = np.exp(-((s - 0.15) / 0.05) ** 2) + np.exp(-((s - 0.47) / 0.05) ** 2) + np.exp(-((s - 0.82) / 0.05) ** 2)                 # faint dark saddles
        c = c * (1.0 - 0.14 * saddle * smooth(0.0, 0.05, h))[..., None]
        dots = spots(t.x, t.g, 1.0) * (1.0 - 0.96 * below) * smooth(0.018, 0.05, s)
        c = mix(c, ink, 0.92 * dots)
        c, slits = gills(t, c, 0.222, 0.0190, 0.028, -0.034, width=0.0021, lean=0.004)
        under = smooth(-0.034, -0.044, h)
        # a small mouth right under the snout, thick folds round it; the nostrils run into it
        k = x / 0.046
        arch = 0.046 + 0.030 * np.clip(k, 0.0, 1.3) ** 2
        mouth = np.exp(-((s - arch) / 0.0030) ** 2) * smooth(1.06, 0.92, k) * under
        folds = np.exp(-((s - arch + 0.012) / 0.0065) ** 2) * smooth(1.15, 0.8, k) * under
        c = mix(c, pale * 0.85, 0.5 * folds)
        c = mix(c, rgb("#3a2723"), 0.88 * mouth)
        q = np.hypot((s - 0.026) / 0.0095, (x - 0.030) / 0.0075)
        nose = smooth(1.15, 0.70, q) * smooth(-0.022, -0.032, h)
        curl_ = np.exp(-((q - 1.45) / 0.22) ** 2) * smooth(-0.022, -0.032, h)
        c = mix(c, ink, 0.85 * nose)
        c = mix(c, umber * 0.8, 0.45 * curl_)
        # it is darker under the ridge, round the eye
        c = c * (1.0 - 0.34 * smooth(1.3, 0.4, np.hypot((s - 0.115) / 0.040, (h - 0.036) / 0.020)))[..., None]
        grain, tone = denticles(t, 0.0013)
        rough_ = fbm(t.x / 0.006, t.g / 0.006, 0.0, 41, 3) - 0.5
        c = c * (1.0 + 0.16 * tone + 0.26 * rough_)[..., None]
        c = mix(c, umber, 0.4 * smooth(0.985, 1.02, s))
        return Skin(c, 1.7 * grain + 0.0004 * rough_ + L * slits + L * (0.0030 * folds - 0.006 * mouth - 0.006 * nose + 0.002 * curl_), rough=0.66 - 0.04 * below)

    f.body(skin, edge=(0.96, 0.80, 0.55), carve=ridges)

    def fin(under=False, seed=0, dots=1.0):
        """Spotted like its body, with a pale hem."""
        def paint(t):
            q = t.c if "c" in t else t.q
            c = np.broadcast_to(pale * 0.97 if under else mix(dun, umber, 0.45), t.r.shape + (3,))
            if "c" in t:
                a, b = t.P[..., 1], t.P[..., 0]
            else:
                a, b = t.s * L, t.h * L
            c = mix(c, umber * 0.8, (0.30 if not under else 0.15) * smooth(0.3, 0.9, t.r))
            c = mix(c, ink, 0.90 * dots * spots(a * 1.12 + 0.3 * seed, b * 1.12, 1.0) * (0.0 if under else 1.0))
            hem = np.maximum(smooth(0.93, 0.985, t.r), smooth(0.93, 0.985, q) * smooth(0.10, 0.25, t.r))
            c = mix(c, white * 0.9, 0.50 * hem)
            return fleshy(t, c, seed=201 + seed)
        return paint

    # the back fins, tall and round at the tip, each behind its thorn
    f.blade("dorsal", [[0, 0.420, 0.086], [0.5, 0.505, 0.076], [1, 0.590, 0.062]],
            [[0, 0.490, 0.176], [0.07, 0.507, 0.202], [0.15, 0.530, 0.217], [0.25, 0.556, 0.218], [0.36, 0.576, 0.203], [0.50, 0.587, 0.168], [0.68, 0.600, 0.124], [0.86, 0.640, 0.090], [1, 0.664, 0.076]], fin(), (330, 320), 0.030, columns=21)
    f.blade("dorsal2", [[0, 0.755, 0.040], [0.5, 0.815, 0.035], [1, 0.875, 0.028]],
            [[0, 0.812, 0.112], [0.07, 0.826, 0.133], [0.16, 0.846, 0.145], [0.27, 0.868, 0.143], [0.38, 0.884, 0.128], [0.54, 0.892, 0.098], [0.72, 0.904, 0.070], [0.88, 0.930, 0.051], [1, 0.946, 0.043]], fin(seed=1), (270, 260), 0.024, columns=19)
    horn = lambda t: Skin(mix(mix(umber, ink, 0.4), rgb("#e6dfcc"), smooth(0.45, 0.70, t.r)), rough=0.42)
    f.tube("thorn", [(0.0, 0.424, 0.082), (0.0, 0.447, 0.122), (0.0, 0.482, 0.160)], [[0, 0.0100], [0.5, 0.0075], [0.9, 0.0030], [1, 0.0008]], horn, (90, 40), sides=7)
    f.tube("thorn2", [(0.0, 0.758, 0.036), (0.0, 0.778, 0.070), (0.0, 0.809, 0.104)], [[0, 0.0090], [0.5, 0.0066], [0.9, 0.0026], [1, 0.0007]], horn, (80, 36), sides=7)
    f.blade("anal", [[0, 0.850, -0.020], [0.5, 0.885, -0.018], [1, 0.920, -0.015]],
            [[0, 0.900, -0.062], [0.12, 0.918, -0.080], [0.26, 0.938, -0.084], [0.45, 0.950, -0.066], [0.72, 0.958, -0.038], [1, 0.972, -0.024]], fin(seed=2), (190, 170), 0.020, columns=17)
    # a broad tail with a square end and a deep notch under it
    f.blade("tail", [[0, 0.955, -0.021], [0.35, 0.985, -0.004], [0.7, 0.985, 0.014], [1, 0.945, 0.026]],
            [[0, 1.050, -0.082], [0.05, 1.076, -0.098], [0.12, 1.100, -0.094], [0.22, 1.106, -0.056], [0.33, 1.108, -0.014], [0.46, 1.144, 0.010], [0.58, 1.186, 0.036], [0.655, 1.212, 0.054],
             [0.70, 1.222, 0.060], [0.745, 1.246, 0.048], [0.82, 1.286, 0.076], [0.90, 1.300, 0.112], [0.95, 1.290, 0.138], [1.0, 1.262, 0.150]], fin(seed=3), (430, 420), 0.026, nr=9, columns=25)
    # broad pectorals, that carry it when it walks (limb 1 of the shader)
    f.foil("pectoral", [[0, 0.056, 0.262, -0.050], [0.2, 0.108, 0.268, -0.058], [0.5, 0.176, 0.300, -0.070], [0.78, 0.232, 0.352, -0.080], [0.93, 0.256, 0.398, -0.084], [1, 0.258, 0.428, -0.085]],
           [[0, 0.056, 0.372, -0.052], [0.2, 0.090, 0.426, -0.058], [0.45, 0.132, 0.478, -0.066], [0.7, 0.190, 0.505, -0.076], [0.9, 0.240, 0.494, -0.083], [1, 0.258, 0.462, -0.085]],
           [[0, 0.030], [0.4, 0.019], [0.85, 0.009], [1, 0.002]], fin(seed=4), fin(True, seed=5), (380, 300), sway=[[0, 0.0], [0.10, 0.35], [0.25, 1.0], [1, 1.0]], limb=1.0)
    f.foil("pelvic", [[0, 0.026, 0.610, -0.044], [0.5, 0.062, 0.634, -0.052], [1, 0.090, 0.680, -0.057]], [[0, 0.018, 0.730, -0.032], [0.5, 0.050, 0.734, -0.046], [1, 0.088, 0.708, -0.056]],
           [[0, 0.016], [0.6, 0.010], [1, 0.002]], fin(seed=6), fin(True, seed=7), (210, 180), nr=8)
    P0, _ = f.skin(np.array(0.300), np.array(-0.052))
    print("  bullhead: limb_fore Vector3(%.4f, %.4f, %.4f), its belly %.4f" % (P0[0], P0[2], -P0[1], -0.084 * L))

    def eye(t):
        """A cat's eye lying down, in a pale silver iris."""
        x, y = t.ey - 0.30 * t.ex, t.ex
        d = np.hypot(t.ex, t.ey * 1.18)
        c = rgb("#a9a795") * (0.55 + 0.60 * fbm(np.arctan2(y, x) * 7.0, d * 3.0, 0.0, 4, 3))[..., None]
        c = c * (1.0 - 0.45 * smooth(0.45, 0.95, d))[..., None]
        slit = smooth(1.0, 0.78, np.hypot(x / 0.20, y / 0.72))
        c = mix(c, np.array([0.004, 0.005, 0.006]), slit)
        c = mix(c, umber * 0.45, smooth(0.92, 1.03, d))
        return Skin(c, 0.0, alpha=smooth(1.062, 1.035, np.hypot(t.ex, t.ey)), rough=mix(0.14, 0.5, smooth(0.9, 1.0, d)), silver=0.25 * smooth(0.9, 0.7, d) * (1.0 - slit))

    f.eye(0.112, 0.044, 0.0125, eye, bulge=0.42, px=150, aim=(1.0, 0.15, 0.22), out=0.001)
    f.save()


def round_eye(t, skin, iris=(0.50, 0.47, 0.34), pupil=0.46):
    d = np.hypot(t.ex, t.ey)
    spokes = fbm(np.arctan2(t.ey, t.ex) * 6.0, d * 3.0, 0.0, 9, 3)
    c = np.asarray(iris, float) * (0.62 + 0.6 * spokes)[..., None] * (1.0 - 0.5 * smooth(0.5, 0.95, d))[..., None]
    c = mix(c, np.array([0.004, 0.005, 0.006]), smooth(pupil + 0.03, pupil - 0.03, d))
    c = mix(c, np.asarray(skin, float) * 0.4, smooth(0.86, 0.98, d))
    return Skin(c, 0.0, alpha=smooth(1.062, 1.035, d), rough=mix(0.13, 0.5, smooth(0.9, 1.0, d)), silver=0.2 * smooth(0.95, 0.8, d) * smooth(pupil, pupil + 0.06, d))


def eagle_ray():
    """Pacific white-spotted eagle ray (Aetobatus laticeps), 2 m across: a dark back full of white
    spots, a white belly, the snout of a duck and a whip of a tail."""
    f = Fish("eagle_ray", 1.20,
             top=[[0, 0.002], [0.010, 0.016], [0.035, 0.028], [0.075, 0.046], [0.12, 0.068], [0.17, 0.086], [0.24, 0.098], [0.34, 0.102], [0.46, 0.092], [0.58, 0.072],
                  [0.70, 0.050], [0.80, 0.035], [0.90, 0.026], [1.0, 0.021]],
             bottom=[[0, -0.004], [0.010, -0.018], [0.035, -0.030], [0.08, -0.042], [0.13, -0.050], [0.20, -0.056], [0.30, -0.060], [0.44, -0.056], [0.58, -0.044],
                     [0.72, -0.029], [0.85, -0.019], [1.0, -0.015]],
             wide=[[0, 0.0], [0.006, 0.024], [0.020, 0.038], [0.05, 0.050], [0.09, 0.061], [0.13, 0.072], [0.18, 0.086], [0.26, 0.104], [0.36, 0.112], [0.48, 0.106],
                   [0.60, 0.088], [0.72, 0.064], [0.82, 0.044], [0.91, 0.028], [1.0, 0.017]],
             mid=[[0, 0.0], [0.06, 0.004], [0.14, 0.010], [0.3, 0.012], [0.6, 0.006], [1.0, 0.002]], full=(1.75, 1.9), px=(1000, 560), tex=(2048, 2048), half=15, centre=0.42)
    L = f.L
    back, brown, white, ink = rgb("#23262b"), rgb("#3c3633"), rgb("#e9e9e2"), rgb("#14161a")

    def spots(x, s, keep=1.0):
        """The white spots of the back at (x, s): rounder in the middle, streaks and rings out on
        the wings, smaller toward the edges."""
        # rows that follow the sweep of the wing
        a, b = s - 0.10 * x, x + 0.06 * s
        f1, f2, who, dx, dy = cells(a / 0.056, b / 0.056, 5, 0.66)
        r = np.hypot(dx * (1.0 - 0.20 * smooth(0.3, 0.75, x)), dy * (1.0 + 0.25 * smooth(0.3, 0.75, x)))
        wob = 0.07 * (noise(a / 0.013, b / 0.013, 0.0, 9) - 0.5)
        big = 0.205 * (0.70 + 0.55 * who) * (1.0 - 0.30 * smooth(0.45, 0.83, x))
        dot = smooth(big + 0.045, big - 0.045, r + wob)
        ring = dot * (1.0 - 0.9 * smooth(big * 0.52, big * 0.30, r + wob) * (who > 0.72) * smooth(0.30, 0.45, x))
        return ring * keep

    def hide(t, x, s, below, edge):
        """Colour and relief; below: 0 back .. 1 belly, edge: 0..1 toward the rim of the wing."""
        tone = 0.85 + 0.30 * fbm(x * 6.0, s * 6.0, 0.0, 3, 4)
        top = mix(back, brown, 0.55 * fbm(x * 3.0, s * 3.0, 0.0, 6, 3)) * tone[..., None]
        top = mix(top, white * (0.93 + 0.1 * tone)[..., None], 0.94 * spots(x, s) * (1.0 - smooth(0.93, 0.99, edge)))
        under = white * (0.80 + 0.22 * tone)[..., None]
        under = mix(under, rgb("#8d9296"), 0.55 * smooth(0.66, 0.92, edge))
        under = mix(under, ink * 2.0, 0.80 * smooth(0.86, 0.96, edge))
        c = mix(top, under, below)
        n = fbm(x / 0.012, s / 0.012, 0.0, 12, 3) - 0.5
        return c * (1.0 + 0.07 * n)[..., None], 0.0007 * n

    def skin(t):
        s, h, x = t.s, t.h, np.abs(t.P[..., 0]) / L
        arc = (1.0 - t.t) * t.girth / L                               # how far round from the middle of the back
        head = smooth(0.17, 0.11, s)
        line = mix(-0.012, curve([[0.0, 0.004], [0.05, -0.004], [0.12, -0.012]], np.clip(s, 0.0, 0.12)), head)
        below = smooth(0.010, -0.010, h - line + 0.012 * (noise(s * 40.0, h * 40.0, 0.0, 3) - 0.5))
        c, n = hide(t, arc, s, below, np.zeros_like(s))
        # the snout is paler and bare of spots
        bill = smooth(0.060, 0.030, s)
        c = mix(c, mix(rgb("#4d4a49"), rgb("#9a938c"), below), 0.75 * bill)
        under = smooth(-0.022, -0.030, h)
        mouth = np.exp(-((s - 0.118 - 0.9 * x ** 2) / 0.0036) ** 2) * smooth(0.050, 0.040, x) * under
        c = mix(c, rgb("#3a2322"), 0.8 * mouth)
        for k in range(5):
            slit = np.exp(-((s - 0.205 - 0.024 * k + 0.25 * (x - 0.05)) / 0.0032) ** 2) * smooth(0.032, 0.040, x) * smooth(0.074, 0.066, x) * under
            c = c * (1.0 - 0.45 * slit)[..., None]
        # the hole it breathes in through, behind the eye
        hole = smooth(1.2, 0.7, np.hypot((s - 0.128) / 0.017, (h - 0.037) / 0.010))
        c = mix(c, ink * 0.5, 0.9 * hole)
        return Skin(c, n - L * 0.004 * mouth - L * 0.010 * hole, rough=0.50)

    f.body(skin, edge=False)

    def wing(below):
        def paint(t):
            x, s = np.abs(t.x), t.s
            edge = np.maximum(smooth(0.80, 1.0, t.r), np.maximum(smooth(0.93, 1.0, t.c), smooth(0.05, 0.0, t.c)))
            # the dark back folds round the front edge, all the way down where it meets the head
            lip = below * smooth(0.06 + 0.16 * (1.0 - t.r) ** 4, 0.02, t.c)
            c, n = hide(t, x, s, below - lip, edge)
            # the rays of the wing show faintly through the skin
            rays = np.sin((t.r * 90.0) + 6.0 * t.c)
            wear = noise(t.r * 60.0, 0.0, 0.0, 3) * noise(t.r * 11.0, 2.0, 0.0, 4)
            return Skin(c, n + 0.0006 * rays * smooth(0.2, 0.5, t.r), alpha=smooth(0.999 - 0.02 * wear, 0.985 - 0.02 * wear, t.c), thin=0.10 * smooth(0.5, 1.0, t.r), rough=0.48)
        return paint

    lead = [[0, 0.028, 0.135, 0.012], [0.06, 0.078, 0.150, 0.012], [0.20, 0.196, 0.202, 0.012], [0.45, 0.416, 0.306, 0.008], [0.70, 0.629, 0.420, 0.002], [0.88, 0.771, 0.506, -0.002], [0.97, 0.827, 0.566, -0.004], [1, 0.833, 0.604, -0.004]]
    trail = [[0, 0.028, 0.905, 0.004], [0.06, 0.078, 0.893, 0.006], [0.20, 0.196, 0.832, 0.008], [0.45, 0.416, 0.720, 0.006], [0.70, 0.629, 0.654, 0.002], [0.88, 0.771, 0.634, -0.002], [0.97, 0.827, 0.630, -0.004], [1, 0.833, 0.622, -0.004]]
    f.foil("wing", lead, trail, [[0, 0.112], [0.08, 0.106], [0.25, 0.074], [0.5, 0.042], [0.75, 0.020], [0.92, 0.009], [1, 0.002]], wing(0.0), wing(1.0), (900, 760), nr=22, nc=13)

    def lobe(below):
        def paint(t):
            c, n = hide(t, np.abs(t.x), t.s, np.full(t.r.shape, below), 0.5 * smooth(0.8, 1.0, t.r))
            return Skin(c, n, alpha=smooth(0.998, 0.97, t.c), rough=0.5)
        return paint

    f.foil("pelvic", [[0, 0.022, 0.820, 0.002], [0.5, 0.062, 0.905, -0.002], [1, 0.078, 0.990, -0.006]], [[0, 0.004, 0.940, 0.0], [0.5, 0.020, 0.990, -0.002], [1, 0.060, 1.012, -0.006]],
           [[0, 0.020], [0.6, 0.012], [1, 0.003]], lobe(0.0), lobe(1.0), (180, 130), nr=9, nc=7)
    f.blade("dorsal", [[0, 0.900, 0.018], [0.5, 0.935, 0.018], [1, 0.970, 0.016]], [[0, 0.945, 0.052], [0.2, 0.965, 0.068], [0.45, 0.990, 0.064], [0.75, 1.000, 0.040], [1, 1.006, 0.026]], lambda t: fleshy(t, np.broadcast_to(back * 1.1, t.r.shape + (3,))), (110, 90), 0.014)

    # the whip
    n = 34
    r = np.linspace(0.0, 1.0, n)
    line = path([(0.985, 0.004), (1.25, 0.012), (1.60, 0.010), (1.98, -0.006), (2.32, -0.030)], n)
    a = np.linspace(0.0, TAU, 8)
    R, A = np.meshgrid(r, a, indexing="ij")
    thick = 0.0175 * (1.0 - r) ** 0.75 + 0.0011
    P = f.place(thick[:, None] * np.cos(A), line[:, None, 0], line[:, None, 1] + thick[:, None] * np.sin(A) * 0.9)
    N = unit(np.stack([np.cos(A), np.zeros_like(A), np.sin(A)], axis=-1))

    def whip(t):
        band = 0.5 + 0.5 * np.sin(t.r * 160.0 + 5.0 * noise(t.r * 40.0, 0.0, 0.0, 2))
        c = mix(back * 1.05, rgb("#6b6864"), 0.35 * band * smooth(0.02, 0.10, t.r))
        return Skin(c, 0.0, rough=0.55)

    f.model.sheet(Patch("whip", P, (900, 24), N=N, r=R), whip)
    f.eye(0.098, 0.030, 0.0165, lambda t: round_eye(t, brown, (0.30, 0.27, 0.22), 0.55), bulge=0.55, px=120, ball=True)
    f.save()


def scute_lines(x, s):
    """How far (x, s) lies from the seams of a turtle's shell, and which plate it is on. x is
    measured from the middle in half-widths of the shell, s 0..1 along it."""
    x = np.abs(x)
    rim = 0.835 - 0.045 * np.cos(s * TAU * 5.5 + 0.6)                                      # the plates of the edge begin here
    marks = [0.045, 0.245, 0.435, 0.625, 0.795, 0.945]                                     # seams of the middle row
    plate = np.zeros(x.shape)
    gap = np.full(x.shape, 1e9)
    # the middle row: five six-sided plates
    half = 0.300 + 0.075 * np.cos((np.interp(s, marks, np.arange(6.0)) % 1.0 - 0.5) * TAU) * 1.0
    half = half * (1.0 - 0.30 * smooth(0.70, 0.95, s))
    inside = x < half
    row = np.clip(np.searchsorted(marks, s.ravel()).reshape(s.shape) - 1, 0, 4)
    for m in marks:
        gap = np.where(inside, np.minimum(gap, np.abs(s - m)), gap)
    gap = np.minimum(gap, np.abs(x - half) * 0.42)
    # four plates on each side, their seams half way between those of the middle
    sides = [0.145, 0.340, 0.530, 0.715, 0.900]
    lean = 0.10 * (x - 0.4)
    col = np.clip(np.searchsorted(sides, (s - lean).ravel()).reshape(s.shape), 0, 5)
    for m in sides[1:4]:
        gap = np.where(~inside & (x < rim), np.minimum(gap, np.abs(s - lean - m)), gap)
    plate = np.where(inside, row + 1, 10 + col)
    # the edge, eleven to a side
    edge = x >= rim
    k = s * 11.5
    gap = np.where(edge, np.minimum(np.abs(k - np.round(k)) / 11.5, np.abs(x - rim) * 0.42), np.minimum(gap, np.abs(x - rim) * 0.42))
    plate = np.where(edge, 30 + np.floor(k + 0.5), plate)
    return gap, plate


def turtle():
    """Galápagos green turtle (Chelonia mydas), 1.2 m: an olive-brown shell of radiating plates,
    flippers and head in dark scales edged with cream."""
    # the shell and the breastplate, one lens-shaped body
    s0, s1 = 0.215, 0.935                                                                  # where the shell begins and ends, in lengths
    top = [[0.0, 0.010], [0.02, 0.040], [0.06, 0.066], [0.14, 0.102], [0.26, 0.138], [0.40, 0.158], [0.54, 0.156], [0.68, 0.132], [0.81, 0.094], [0.91, 0.056], [0.97, 0.028], [1.0, 0.008]]
    bottom = [[0.0, -0.004], [0.02, -0.018], [0.07, -0.038], [0.16, -0.054], [0.30, -0.064], [0.50, -0.064], [0.68, -0.054], [0.83, -0.036], [0.94, -0.018], [1.0, 0.002]]
    wide = [[0.0, 0.0], [0.010, 0.080], [0.035, 0.140], [0.08, 0.200], [0.16, 0.258], [0.27, 0.296], [0.39, 0.306], [0.52, 0.292], [0.66, 0.250], [0.79, 0.186], [0.90, 0.112], [0.97, 0.048], [1.0, 0.0]]
    k = s1 - s0
    shell_rings = np.array([0.0006, 0.004, 0.012, 0.026, 0.046, 0.075, 0.11, 0.155, 0.205, 0.26, 0.32, 0.38, 0.445, 0.51, 0.575, 0.64, 0.70, 0.76, 0.815, 0.865, 0.905, 0.94, 0.968, 0.988])
    f = Fish("turtle", 1.18, top=[[0, 0.0], [1, 0.0]], bottom=[[0, 0.0], [1, 0.0]], wide=[[0, 0.0], [1, 0.0]], tex=(2048, 2048), centre=0.52)
    L = f.L
    olive, umber, honey, seam, cream, horn, dark = rgb("#4c4a2f"), rgb("#33291b"), rgb("#8c6d33"), rgb("#1d1a12"), rgb("#cbbd92"), rgb("#4a4033"), rgb("#2c2720")

    shell = _Loft(f, s0, k, top, bottom, wide, mid=[[0, 0.002], [0.1, 0.004], [0.5, 0.000], [0.9, 0.002], [1, 0.003]], full=(1.55, 1.9))

    def carapace(t):
        x, y = np.abs(t.P[..., 0]) / L, (t.s - s0) / k
        half = np.maximum(shell.width(np.clip(y, 0.0, 1.0)), 1e-3)
        above = smooth(-0.004, 0.004, t.h - shell.middle(np.clip(y, 0, 1)))
        gap, plate = scute_lines(x / half, y)
        gap = gap + 0.0022 * (noise(x * 160.0, y * 120.0, 0.0, 4) - 0.5)
        who = _pick(plate)
        # streaks that fan out from the back corner of each plate
        cx, cy = _plate_heart(plate)
        ang = np.arctan2(x / half - cx, (y - cy) * 1.6)
        far = np.hypot(x / half - cx, (y - cy) * 1.6)
        fan = fbm(ang * 9.0 + plate * 3.1, far * 2.2, 0.0, 8, 4)
        fine = noise(ang * 34.0 + plate, far * 5.0, 0.0, 9)
        c = mix(olive, umber, 0.35 + 0.45 * who)
        burst = smooth(0.02, 0.22, far)                       # the rays melt together where they start
        c = mix(c, honey, 0.70 * smooth(0.50, 0.72, fan) * (0.50 + 0.50 * fine) * burst)
        c = mix(c, umber * 0.8, 0.60 * smooth(0.46, 0.30, fan) * (0.4 + 0.6 * burst))
        c = c * (0.86 + 0.26 * fbm(x * 9.0, y * 9.0, 0.0, 2, 4))[..., None]
        line = smooth(0.0052, 0.0018, gap)
        c = mix(c, seam, 0.82 * line)
        c = mix(c, honey * 0.75, 0.35 * smooth(0.012, 0.006, gap) * (1.0 - line))
        # a film of algae and a few scars
        film = smooth(0.52, 0.70, fbm(x * 13.0, y * 12.0, 0.0, 21, 4))
        c = mix(c, rgb("#5c6637"), 0.32 * film)
        scar = smooth(0.012, 0.004, np.abs(fbm(x * 7.0, y * 5.0, 0.0, 33, 3) - 0.5)) * smooth(0.60, 0.70, noise(x * 5.0, y * 5.0, 0.0, 34))
        c = mix(c, rgb("#a39a78"), 0.30 * scar)
        rim = smooth(0.955, 0.995, x / half)
        c = mix(c, honey, 0.35 * rim)
        rings = np.sin(np.minimum(gap, 0.06) * 520.0)
        relief = L * (0.0040 * smooth(0.0, 0.010, gap) + 0.00045 * rings + 0.0012 * (fan - 0.5))
        # the breastplate: pale, wide plates
        px = x / half
        g2 = np.minimum(np.abs(px), np.abs(px - 0.62) * 0.6 + 0.3 * smooth(0.12, 0.0, np.abs(y - 0.5) - 0.3))
        rows = np.array([0.10, 0.24, 0.40, 0.55, 0.70, 0.84])
        g3 = np.min(np.abs(y[..., None] + 0.05 * px[..., None] - rows), axis=-1)
        gg = np.minimum(np.minimum(np.abs(px) * 0.25, np.abs(px - 0.60) * 0.25), g3)
        belly = mix(rgb("#cdb877"), rgb("#a98f55"), fbm(x * 8.0, y * 8.0, 0.0, 40, 4))
        belly = mix(belly, rgb("#6f5c38"), 0.6 * smooth(0.0050, 0.0015, gg))
        belly = mix(belly, umber, 0.45 * smooth(0.80, 1.0, px))
        c = mix(belly, c, above)
        relief = mix(L * 0.0025 * smooth(0.0, 0.007, gg), relief, above)
        return Skin(c, relief, rough=mix(0.55, 0.44 + 0.22 * film, above))

    shell.build("shell", shell_rings, 21, (1500, 860), carapace)

    def scaled(t, a, b, seed, size, big=None, pale=cream, plate=horn):
        """Skin of plates: dark, edged in cream. a, b: place in units of `size`."""
        f1, f2, who, _, _ = cells(a / size, b / size, seed, 0.75)
        d = f2 - f1
        edge = smooth(0.13, 0.03, d + 0.05 * (noise(a / size * 5.0, b / size * 5.0, 0.0, seed + 6) - 0.5))
        c = mix(plate, dark, 0.35 + 0.55 * who)
        c = mix(c, honey * 0.8, 0.30 * smooth(0.55, 0.75, noise(a / size * 1.7, b / size * 1.7, 0.0, seed + 2)))
        c = mix(c, pale, 0.92 * edge)
        return c, smooth(0.0, 0.16, d), edge

    # head and neck
    head = _Loft(f, 0.0, 0.34,
                 [[0, 0.0], [0.010, 0.018], [0.04, 0.033], [0.10, 0.052], [0.20, 0.070], [0.32, 0.079], [0.45, 0.076], [0.58, 0.064], [0.75, 0.060], [1.0, 0.066]],
                 [[0, 0.0], [0.010, -0.016], [0.05, -0.030], [0.14, -0.043], [0.28, -0.053], [0.42, -0.054], [0.56, -0.047], [0.75, -0.046], [1.0, -0.046]],
                 [[0, 0.0], [0.010, 0.017], [0.05, 0.031], [0.13, 0.046], [0.24, 0.057], [0.36, 0.062], [0.48, 0.060], [0.62, 0.055], [0.80, 0.066], [1.0, 0.085]],
                 mid=[[0, 0.0], [0.2, 0.006], [0.5, 0.004], [1.0, 0.004]], full=(2.05, 2.05), lift=0.012)

    def face_skin(t):
        s, h, x = t.s, t.h, np.abs(t.P[..., 0]) / L
        y = s / 0.34
        c, bump, edge = scaled(t, t.g / L, s, 3, 0.026)
        # the crown and the cheeks have larger plates; the pair in front of the eyes marks a green turtle
        c2, bump2, edge2 = scaled(t, t.g / L * 0.8, s, 11, 0.046)
        on = smooth(0.50, 0.42, y) * smooth(-0.022, -0.004, h - 0.012)
        c, bump = mix(c, c2, on), mix(bump, bump2, on)
        neck = smooth(0.50, 0.62, y)
        wrinkle = 0.5 + 0.5 * np.sin(s * 520.0 + 9.0 * noise(t.g / L * 40.0, s * 30.0, 0.0, 6))
        c = mix(c, mix(rgb("#8e8163"), dark, 0.45 * wrinkle), 0.75 * neck)
        throat = smooth(-0.006, -0.026, h - 0.012) * smooth(0.06, 0.12, y)
        c = mix(c, cream * (0.78 + 0.2 * noise(s * 60.0, t.g / L * 60.0, 0.0, 5))[..., None], 0.85 * throat)
        # the beak
        beak = smooth(0.135, 0.105, y + 0.8 * np.maximum(h - 0.030, 0.0))
        c = mix(c, mix(rgb("#8a7a50"), umber, 0.5 * noise(t.g / L * 90.0, s * 20.0, 0.0, 7)), beak)
        mouth = groove(t, [(-0.004, 0.004), (0.020, -0.002), (0.055, -0.001), (0.086, -0.008)], 0.0026, 0.05)[0]
        c = mix(c, seam * 0.6, 0.85 * mouth)
        hole = smooth(1.2, 0.6, np.hypot((s - 0.0085) / 0.0040, (x - 0.007) / 0.0035)) * smooth(0.012, 0.018, h)
        c = mix(c, seam * 0.5, 0.9 * hole)
        # wrinkled lids round the eye
        d = np.hypot((s - 0.062) / 0.030, (h - 0.044) / 0.024)
        lid = smooth(1.05, 0.85, d)
        fold = np.sin(d * 30.0 + 5.0 * noise(s * 110.0, h * 110.0, 0.0, 15))
        c = mix(c, mix(dark, rgb("#74684c"), 0.42 + 0.30 * fold), 0.85 * lid)
        return Skin(c, L * (0.0016 * bump * (1.0 - neck) * (1.0 - beak) * (1.0 - lid) + 0.0016 * wrinkle * neck - 0.0030 * mouth - 0.002 * hole + 0.0008 * lid * fold), rough=0.50)

    head.build("head", np.array([0.0010, 0.006, 0.018, 0.04, 0.075, 0.12, 0.17, 0.225, 0.285, 0.35, 0.42, 0.49, 0.56, 0.64, 0.73, 0.83, 0.93, 1.0]), 13, (620, 420), face_skin, end=False)
    f.top, f.bottom, f.width, f.middle, f.full = head.fish_top, head.fish_bottom, head.fish_width, head.fish_middle, head.full
    f.eye(0.062, 0.046, 0.0165, lambda t: turtle_eye(t), bulge=0.40, px=110)

    def flipper(below, rows=3):
        """Large plates along the front edge, smaller and smaller toward the back."""
        def paint(t):
            size = 0.058 * (1.0 - 0.45 * smooth(0.1, 0.8, t.c))
            u = t.r * 0.40 / 0.058
            c, bump, edge = scaled(t, u * 0.058 + 0.02 * t.c, t.c * 0.115 + 0.006 * np.sin(t.r * 30.0), 5 + below, 0.030)
            c2, bump2, edge2 = scaled(t, u * 0.058 * 0.85, t.c * 0.060, 9 + below, 0.034)
            front = smooth(0.26, 0.18, t.c)
            c, bump = mix(c, c2, front), mix(bump, bump2, front)
            c = c * (0.86 + 0.24 * fbm(t.r * 9.0, t.c * 5.0, 0.0, 7, 3))[..., None]
            if below:
                pale = mix(cream, rgb("#8f8468"), 0.5 * fbm(t.r * 12.0, t.c * 7.0, 0.0, 9, 3))
                c = mix(pale, c * 0.9, smooth(0.42, 0.95, t.r) * 0.85 + 0.12)
            edgy = smooth(0.90, 1.0, t.c)
            c = mix(c, cream, 0.55 * edgy)
            root = smooth(0.13, 0.03, t.r)
            c = mix(c, rgb("#8e8163") * (0.7 + 0.4 * noise(t.r * 60.0, t.c * 14.0, 0.0, 3))[..., None], 0.8 * root)
            wear = noise(t.r * 40.0, 0.0, 0.0, 13) * noise(t.r * 7.0, 1.0, 0.0, 14)
            return Skin(c, L * 0.0016 * bump, alpha=smooth(0.997 - 0.03 * wear, 0.980 - 0.03 * wear, t.c), rough=0.50)
        return paint

    # fore flippers: long blades that sweep back
    f.foil("fore", [[0, 0.130, 0.250, 0.000], [0.12, 0.205, 0.238, 0.002], [0.30, 0.300, 0.262, 0.004], [0.55, 0.415, 0.345, 0.000], [0.80, 0.505, 0.460, -0.010], [0.95, 0.545, 0.545, -0.018], [1, 0.550, 0.580, -0.020]],
           [[0, 0.120, 0.385, -0.004], [0.12, 0.190, 0.392, -0.002], [0.30, 0.268, 0.412, 0.000], [0.55, 0.375, 0.462, -0.002], [0.80, 0.478, 0.540, -0.012], [0.95, 0.536, 0.588, -0.019], [1, 0.550, 0.592, -0.020]],
           [[0, 0.052], [0.15, 0.044], [0.4, 0.028], [0.75, 0.014], [1, 0.003]], flipper(0), flipper(1), (720, 270), nr=20, nc=9,
           sway=[[0, 0.0], [0.10, 0.10], [0.30, 0.75], [0.5, 1.0], [1, 1.0]], limb=1.0)
    f.foil("hind", [[0, 0.075, 0.800, 0.000], [0.3, 0.150, 0.850, -0.004], [0.7, 0.205, 0.940, -0.010], [1, 0.205, 1.030, -0.014]],
           [[0, 0.030, 0.880, -0.004], [0.3, 0.075, 0.935, -0.006], [0.7, 0.120, 1.015, -0.011], [1, 0.180, 1.052, -0.014]],
           [[0, 0.036], [0.4, 0.020], [1, 0.003]], flipper(0), flipper(1), (360, 200), nr=12, nc=8, sway=[[0, 0.0], [0.2, 0.3], [0.5, 1.0], [1, 1.0]], limb=2.0)
    tail = _Loft(f, 0.900, 0.110, [[0, 0.018], [0.6, 0.012], [1, 0.002]], [[0, -0.016], [0.6, -0.012], [1, -0.004]], [[0, 0.022], [0.6, 0.013], [1, 0.0015]], full=(2, 2))
    tail.build("tail", np.linspace(0.0, 1.0, 6), 7, (110, 80), lambda t: Skin(mix(rgb("#6f6550"), dark, 0.6 * noise(t.s * 160.0, t.g * 90.0, 0.0, 3)), 0.0, rough=0.55), end=False, tip=False)
    f.save()


def turtle_eye(t):
    d = np.hypot(t.ex, t.ey * 1.12)
    c = mix(np.array([0.010, 0.010, 0.010]), rgb("#2a2015"), smooth(0.45, 0.80, d))
    c = mix(c, rgb("#5e5238"), smooth(0.84, 0.98, d))
    return Skin(c, 0.0, alpha=smooth(1.062, 1.035, np.hypot(t.ex, t.ey)), rough=mix(0.09, 0.5, smooth(0.86, 1.0, d)))


def _pick(plate):
    """A random number for each numbered plate."""
    return np.modf(np.abs(np.sin(plate * 12.9898 + 4.1) * 43758.5453))[0]


def _plate_heart(plate):
    """Where the streaks of each plate of the shell start from: its rear, in the middle."""
    marks = np.array([0.045, 0.245, 0.435, 0.625, 0.795, 0.945])
    sides = np.array([0.030, 0.145, 0.340, 0.530, 0.715, 0.900, 1.0])
    k = np.clip(plate.astype(int) - 1, 0, 4)
    cx, cy = np.zeros(plate.shape), marks[np.clip(k + 1, 0, 5)] - 0.02
    side = (plate >= 10) & (plate < 30)
    j = np.clip(plate.astype(int) - 10, 0, 5)
    cx, cy = np.where(side, 0.36, cx), np.where(side, sides[np.clip(j + 1, 0, 6)] - 0.03, cy)
    rim = plate >= 30
    return np.where(rim, 1.05, cx), np.where(rim, (plate - 30.0) / 11.5, cy)


class _Loft:
    """A closed body of its own along part of an animal: s = start + size * u, u 0..1."""

    def __init__(self, fish, start, size, top, bottom, wide, mid=None, full=(2.0, 2.0), lift=0.0):
        self.f, self.start, self.size, self.full, self.lift = fish, start, size, full, lift
        self.part = Fish(fish.name, fish.L, top, bottom, wide, mid=mid, full=full, centre=fish.centre)
        self.top, self.bottom, self.width, self.middle = self.part.top, self.part.bottom, self.part.width, self.part.middle
        u = lambda s: np.clip((np.asarray(s, float) - start) / size, 0.0, 1.0)
        self.fish_top = lambda s: self.top(u(s)) + lift
        self.fish_bottom = lambda s: self.bottom(u(s)) + lift
        self.fish_width = lambda s: self.width(u(s))
        self.fish_middle = lambda s: self.middle(u(s)) + lift

    def build(self, name, rings, half, px, painter, end=True, tip=True):
        f, u = self.f, np.asarray(rings, float)
        s = self.start + self.size * u
        a = np.linspace(-0.5 * math.pi, 0.5 * math.pi, half)
        c, up, dn, w = self.middle(u), self.top(u), self.bottom(u), self.width(u)
        sn, cs = np.abs(np.sin(a)), np.maximum(np.cos(a), 0.0)
        e = np.where(a >= 0.0, 2.0 / self.full[0], 2.0 / self.full[1])
        H = np.where(a >= 0.0, c[:, None] + (up - c)[:, None] * sn ** e, c[:, None] - (c - dn)[:, None] * sn ** e) + self.lift
        X, S = w[:, None] * cs ** e, np.repeat(s[:, None], half, axis=1)
        P = f.place(X, S, H)
        nose = f.place(0.0, self.start, self.top(0.0) + self.lift)
        ring = np.concatenate([P, (P * [-1.0, 1.0, 1.0])[:, 1:-1][:, ::-1]], axis=1)
        if tip:
            du = np.gradient(np.concatenate([np.broadcast_to(nose, (1,) + ring.shape[1:]), ring]), axis=0)[1:]
        else:
            du = np.gradient(ring, axis=0)
        dv = (np.roll(ring, -1, axis=1) - np.roll(ring, 1, axis=1)) * 0.5
        N = unit(np.cross(du, dv))[:, :half]
        N = N if np.mean(N[:, half // 2, 0]) > 0.0 else -N
        N[:, 0, 0] = N[:, -1, 0] = 0.0
        N = unit(N)
        run = np.concatenate([np.zeros((len(s), 1)), np.cumsum(np.linalg.norm(np.diff(P, axis=1), axis=2), axis=1)], axis=1)
        tt = run / np.maximum(run[:, -1:], 1e-9)
        v = tt[len(s) // 4: -max(1, len(s) // 5)].mean(axis=0)
        v[0], v[-1] = 0.0, 1.0
        patch = Patch(name, P, px, u=(u - u[0]) / (u[-1] - u[0]), v=v, N=N, s=S, h=H, g=run - run[:, half // 2][:, None], t=tt, x=S * f.L)
        f.model.body(patch, painter, tip=nose if tip else None, end=f.place(0.0, self.start + self.size, 0.5 * (up[-1] + dn[-1]) + self.lift) if end else None)


def sea_lion():
    """Galápagos sea lion (Zalophus wollebaeki), 1.9 m with its flippers: a sleek grey-brown body,
    the face of a dog, long whiskers, wings of dark leather to swim with."""
    rings = np.array([0.0005, 0.0025, 0.006, 0.012, 0.020, 0.030, 0.042, 0.055, 0.068, 0.082, 0.098, 0.116, 0.138, 0.165, 0.198, 0.236, 0.28, 0.33, 0.385, 0.445, 0.51,
                      0.575, 0.64, 0.70, 0.76, 0.815, 0.865, 0.91, 0.95, 0.98, 1.0])
    f = Fish("sea_lion", 1.62,
             top=[[0, 0.004], [0.004, 0.012], [0.012, 0.0165], [0.026, 0.0205], [0.040, 0.0265], [0.055, 0.0375], [0.072, 0.0465], [0.094, 0.0520], [0.125, 0.0535], [0.165, 0.0560],
                  [0.22, 0.0640], [0.29, 0.0820], [0.37, 0.1000], [0.46, 0.1085], [0.56, 0.1030], [0.67, 0.0850], [0.78, 0.0610], [0.88, 0.0400], [0.95, 0.0290], [1.0, 0.0240]],
             bottom=[[0, 0.0], [0.004, -0.0085], [0.014, -0.0155], [0.035, -0.0215], [0.065, -0.0290], [0.10, -0.0390], [0.14, -0.0490], [0.19, -0.0630], [0.25, -0.0830], [0.32, -0.1010],
                     [0.40, -0.1100], [0.50, -0.1060], [0.61, -0.0900], [0.73, -0.0650], [0.84, -0.0420], [0.93, -0.0275], [1.0, -0.0210]],
             wide=[[0, 0.0], [0.003, 0.0100], [0.010, 0.0160], [0.022, 0.0205], [0.036, 0.0235], [0.052, 0.0300], [0.070, 0.0380], [0.092, 0.0440], [0.122, 0.0465], [0.165, 0.0510],
                   [0.22, 0.0640], [0.29, 0.0850], [0.37, 0.1010], [0.47, 0.1030], [0.58, 0.0920], [0.70, 0.0710], [0.81, 0.0500], [0.90, 0.0360], [1.0, 0.0260]],
             mid=[[0, 0.003], [0.03, 0.0005], [0.07, 0.008], [0.12, 0.004], [0.2, 0.0], [0.4, -0.006], [0.7, 0.0], [1.0, 0.001]], full=(2.1, 2.05), px=(1980, 760), tex=(2048, 2048), half=15, rings=rings, centre=0.46)
    L = f.L
    back, side, tan, muzzle, black = rgb("#453c34"), rgb("#695a4a"), rgb("#94806a"), rgb("#827363"), rgb("#17130f")

    def skin(t):
        s, h, x = t.s, t.h, np.abs(t.P[..., 0]) / L
        up = smooth(-0.075, 0.085, h + 0.030 * (hue(t, 5, 4.0) - 0.5) * 2.0)
        c = mix(mix(tan, side, smooth(0.0, 0.5, up)), back, smooth(0.35, 1.0, up))
        # wet fur: fine strands along the body, darker where it parts
        a, b = t.x / 0.030, t.g / 0.0030
        strand = fbm(a + 0.6 * noise(t.x / 0.05, t.g / 0.02, 0.0, 3), b, 0.0, 7, 3)
        clump = fbm(t.x / 0.12, t.g / 0.016, 0.0, 8, 3)
        c = c * (0.80 + 0.26 * strand + 0.20 * clump)[..., None]
        c = mix(c, tan * 1.05, 0.30 * smooth(0.56, 0.75, fbm(s * 7.0, h * 9.0, 0.0, 31, 4)))
        # the face: greyer muzzle, pale brows, a dark patch round the eye
        face = smooth(0.13, 0.06, s)
        c = mix(c, muzzle * (0.82 + 0.3 * strand)[..., None], 0.55 * smooth(0.050, 0.020, s))
        d = np.hypot((s - 0.0545) / 0.0150, (h - 0.0200) / 0.0115)
        c = mix(c, black * 1.6, 0.62 * smooth(1.25, 0.55, d))
        c = mix(c, tan, 0.40 * np.exp(-((d - 1.55) / 0.30) ** 2) * smooth(0.016, 0.026, h))
        # nose pad, the closed slits of the nostrils, the mouth, the dots the whiskers grow from
        nose = smooth(0.0085, 0.0055, s) * smooth(-0.0015, 0.0015, h)
        c = mix(c, black, 0.95 * nose)
        slit = np.exp(-((x - 0.0040 - 0.35 * (h - 0.004)) / 0.0010) ** 2) * smooth(0.0080, 0.0060, s) * smooth(0.0005, 0.002, h) * smooth(0.0095, 0.0075, h)
        mouth = groove(t, [(-0.002, -0.0035), (0.012, -0.0050), (0.028, -0.0085), (0.040, -0.0095), (0.046, -0.0070)], 0.0011, 0.06)[0]
        c = mix(c, black, 0.92 * mouth)
        col, row = (s - 0.0125) / 0.0042, (h + 0.0005) / 0.0030
        dots = smooth(0.30, 0.16, np.hypot(col - np.round(col), row - np.round(row))) * smooth(0.010, 0.014, s) * smooth(0.029, 0.024, s) * smooth(-0.0055, -0.0040, h) * smooth(0.0095, 0.0080, h)
        c = mix(c, black, 0.6 * dots)
        # folds of the neck, scars
        fold = np.sin(s * 330.0 + 7.0 * noise(s * 26.0, t.g / L * 26.0, 0.0, 12)) * smooth(0.115, 0.145, s) * smooth(0.25, 0.20, s) * smooth(0.045, 0.0, h)
        fold = fold * smooth(0.35, 0.75, fbm(s * 18.0, t.g / L * 9.0, 0.0, 19, 3))
        c = c * (1.0 + 0.03 * fold)[..., None]
        # a few old scratches
        scar = 0.0
        for k, (s1, h1, s2, h2) in enumerate(((0.400, 0.045, 0.437, 0.020), (0.412, 0.050, 0.446, 0.028), (0.655, -0.005, 0.690, 0.018), (0.262, 0.030, 0.281, 0.004))):
            scar = np.maximum(scar, groove(t, [(s1, h1), (0.5 * (s1 + s2) + 0.004, 0.5 * (h1 + h2)), (s2, h2)], 0.0011, 0.3)[0] * (0.5 + 0.5 * noise(s * 300.0, h * 300.0, 0.0, 60 + k)))
        c = mix(c, tan * 1.15, 0.45 * scar)
        end = smooth(0.93, 1.0, s)
        c = mix(c, black * 2.0, 0.7 * end)
        relief = 0.0011 * (strand - 0.5) * (1.0 - 0.6 * face) + 0.0014 * (clump - 0.5) + 0.0010 * fold - 0.0030 * mouth - 0.002 * slit * nose - 0.0007 * dots
        return Skin(c, relief, rough=0.44 - 0.16 * nose + 0.10 * (strand - 0.5))

    f.body(skin, edge=False)

    def leather(digits, seed, below=0.0):
        """The skin of a flipper: black, wrinkled over its bones, fur only at the root."""
        def paint(t):
            c = mix(rgb("#2a231d"), rgb("#40362c"), fbm(t.r * 9.0, t.c * 5.0, 0.0, seed, 4))
            c = mix(c, mix(side, tan, 0.45 + 0.35 * below) * (0.80 + 0.3 * fbm(t.r * 30.0, t.c * 90.0, 0.0, seed + 8, 3))[..., None], smooth(0.44, 0.16, t.r + 0.10 * (noise(t.c * 12.0, t.r * 9.0, 0.0, seed + 6) - 0.5)))
            bone = np.sin((t.c * 0.9 + 0.12) * digits * math.pi) ** 2
            c = c * (0.84 + 0.22 * bone * smooth(0.15, 0.4, t.r))[..., None]
            wrinkle = noise(t.r * 46.0 + 4.0 * noise(t.r * 5.0, t.c * 5.0, 0.0, seed + 1), t.c * 9.0, 0.0, seed + 2)
            c = c * (0.90 + 0.18 * wrinkle)[..., None]
            lobes = 0.10 * (0.5 + 0.5 * np.cos((t.c - 0.05) * digits * TAU)) if digits > 4.6 else 0.035 * noise(t.c * 16.0, 0.0, 0.0, seed + 4)
            wear = 0.030 * noise(t.r * 34.0, 0.0, 0.0, seed + 5)
            return Skin(c, 0.0022 * bone * smooth(0.15, 0.4, t.r) + 0.0012 * wrinkle, alpha=smooth(0.999 - lobes, 0.985 - lobes, t.r) * smooth(0.999 - wear, 0.982 - wear, t.c), rough=0.42)
        return paint

    f.foil("fore", [[0, 0.060, 0.292, -0.038], [0.12, 0.095, 0.300, -0.056], [0.35, 0.155, 0.340, -0.086], [0.65, 0.218, 0.420, -0.110], [0.88, 0.254, 0.505, -0.120], [1, 0.264, 0.560, -0.121]],
           [[0, 0.056, 0.408, -0.046], [0.12, 0.086, 0.418, -0.062], [0.35, 0.130, 0.440, -0.088], [0.65, 0.188, 0.486, -0.109], [0.88, 0.238, 0.548, -0.119], [1, 0.262, 0.578, -0.121]],
           [[0, 0.044], [0.15, 0.033], [0.4, 0.021], [0.75, 0.011], [1, 0.0035]], leather(4.5, 5), leather(4.5, 15, 1.0), (640, 300), nr=18, nc=9,
           sway=[[0, 0.0], [0.08, 0.08], [0.30, 0.75], [0.5, 1.0], [1, 1.0]], limb=1.0)
    f.foil("hind", [[0, 0.022, 0.940, 0.004], [0.25, 0.040, 1.000, 0.003], [0.6, 0.066, 1.090, 0.0], [1, 0.086, 1.200, -0.003]],
           [[0, 0.001, 0.985, 0.002], [0.25, 0.004, 1.040, 0.002], [0.6, 0.012, 1.125, 0.0], [1, 0.020, 1.225, -0.003]],
           [[0, 0.036], [0.3, 0.022], [0.7, 0.011], [1, 0.003]], leather(5.0, 25), leather(5.0, 35, 1.0), (440, 170), nr=12, nc=9, sway=[[0, 0.0], [0.2, 0.2], [0.6, 0.8], [1, 1.0]], limb=2.0)
    # ears: little rolled leaves
    f.tube("ear", [(0.0435, 0.098, 0.016), (0.0490, 0.104, 0.0145), (0.0510, 0.113, 0.0115)], [[0, 0.0042], [0.4, 0.0048], [1, 0.0008]],
           lambda t: Skin(mix(back * 0.8, black, 0.6 * smooth(0.55, 0.75, t.a)), 0.0, rough=0.5), (40, 40), sides=6, mirror=True, flat=0.55)
    # whiskers
    rng = np.random.default_rng(4)
    for k in range(9):
        s0, h0 = 0.0140 + 0.0042 * (k % 3) + rng.uniform(-0.0008, 0.0008), -0.0025 + 0.0045 * (k // 3)
        x0 = float(f.side(np.array(s0), np.array(h0)))
        far = 0.055 + 0.030 * rng.random() - 0.008 * (k // 3)
        line = [(x0 * 0.92, s0, h0), (x0 + far * 0.42, s0 + far * 0.22, h0 - 0.002 + 0.004 * (k // 3 - 1)), (x0 + far * 0.72, s0 + far * 0.72, h0 - 0.008 + 0.010 * (k // 3 - 1))]
        f.tube("whisker%d" % k, line, [[0, 0.00080], [0.6, 0.00058], [1, 0.00020]], lambda t: Skin(np.broadcast_to(rgb("#b9ac92"), t.r.shape + (3,)) * (0.55 + 0.45 * t.r)[..., None], 0.0, rough=0.35), (24, 6), sides=3, mirror=True)
    f.eye(0.0545, 0.0205, 0.0086, lambda t: dark_eye(t, black), bulge=0.42, px=128)
    f.save()


def dark_eye(t, skin):
    """The great dark eye of a seal."""
    d = np.hypot(t.ex, t.ey * 1.10)
    c = mix(np.array([0.006, 0.005, 0.005]), rgb("#2c1c10"), smooth(0.52, 0.80, d))
    c = mix(c, np.asarray(skin, float), smooth(0.86, 0.98, d))
    return Skin(c, 0.0, alpha=smooth(1.062, 1.035, np.hypot(t.ex, t.ey)), rough=mix(0.07, 0.45, smooth(0.88, 1.0, d)))


SPECIES = {"whitetip": whitetip, "bullhead": bullhead, "hammerhead": hammerhead, "galapagos_shark": galapagos_shark, "eagle_ray": eagle_ray, "turtle": turtle, "sea_lion": sea_lion}
