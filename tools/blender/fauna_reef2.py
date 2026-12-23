"""More fish of the lava reefs for make_fauna.py: the barberfish, the Cortez rainbow wrasse (in
its striped phase and as a blue male), the coral hawkfish, the spotted boxfish (female and
male) and the spot-fin porcupinefish, whose spines are real ones: they lie along its skin and
stand up as it fills itself with water (shaders/porcupine.gdshader).

Built with the kit of fauna_fish.py (Fish), from outlines measured on photographs.
"""
import math

import numpy as np

from fauna_common import _hash, Patch, Skin, cells, fbm, line_distance, mix, noise, path, rgb, smooth, unit
from fauna_fish import (Fish, behind, eye_skin, face, fin_skin, hue, nape, scaly, shaded, shingle)

TAU = math.tau


def swath(s, h, pts, soft=0.0035, ragged=0.0, seed=95, reach=0.12):
    """How far inside a painted line (s, h) lies (1 in it, 0 out): pts [s, h, half its width]."""
    p = path(pts, 60)
    d, at, _ = line_distance(s, h, p[:, :2], reach)
    w = np.interp(at, np.linspace(0.0, 1.0, 60), p[:, 2])
    return smooth(w + soft, w - soft, d + ragged * (fbm(s * 60.0, h * 60.0, 0.0, seed, 2) - 0.5))


def blots(s, h, list_, soft=0.18, ragged=0.35, seed=97):
    """Spots, each [s, h, half its length, half its height]: how deep inside one a texel lies."""
    wob = ragged * (fbm(s * 48.0, h * 48.0, 0.0, seed, 3) - 0.5)
    out = np.zeros_like(s)
    for a, b, ra, rb in list_:
        near = (np.abs(s - a) < ra * 1.7) & (np.abs(h - b) < rb * 1.7)
        d = np.hypot((s[near] - a) / ra, (h[near] - b) / rb) + wob[near]
        out[near] = np.maximum(out[near], smooth(1.0 + soft, 1.0 - soft, d))
    return out


def dotted(t, L, apart, seed, jitter=0.55, grain=0.05):
    """Dots over a body, `apart` [s, how far from each other they lie]: how far a texel is from
    the middle of the nearest one, in spaces between them, a random number of that dot, and how
    much higher up the flank its middle lies (in lengths of the fish). They are laid out over the
    skin, so that they stay round on a steep forehead; a row of them runs along the middle of the
    back and another along that of the belly, where any other would be cut in two."""
    way = np.arange(420) / 399.0
    k = np.interp(t.s, way, np.interp(way, *np.asarray(apart, float).T))
    step = np.linalg.norm(np.diff(t.P, axis=0, prepend=t.P[:1]), axis=2) / L
    a = np.cumsum(step / k, axis=0)
    m = len(a) // 2
    a = a - a[m][None]
    a[m:] = a[m:].mean(axis=1, keepdims=True)
    b = t.g / L / k
    wob = 0.34 * (fbm(t.s * 16.0, t.g / L * 16.0, 0.0, seed, 2) - 0.5)
    d, _, who, dx, dy = cells(a + wob, b + wob, seed + 1, jitter)
    for n, edge in enumerate((b[:, -1:], b[:, :1])):
        d = np.where(np.abs(edge - b - dy) < 0.52, 9.0, d)
        for o in (-1.0, 0.0, 1.0):
            i = np.floor(a) + o
            near = np.hypot(i + 0.5 + jitter * (_hash(i, i * 0.0 + n, i * 0.0, seed + 7) - 0.5) - a, edge - b)
            who = np.where(near < d, _hash(i, i * 0.0 + n, i * 0.0 + 1.0, seed + 7), who)
            dy = np.where(near < d, edge - b, dy)
            d = np.minimum(d, near)
    return d + grain * (fbm(t.P[..., 1] / L * 110.0, t.g / L * 110.0, 0.0, seed + 2, 2) - 0.5) * 2.0, who, dy * k


# ------------------------------------------------------------------ barberfish ---

def barberfish():
    """Barberfish (Johnrandallia nigrirostris), ~18 cm: a flat yellow disc of pearly scales with a
    white face, a brown wedge on its brow, a black nose, black round the eye, black marks on the
    edge of its gills and a black band along the root of its back fin, down to the tail."""
    eye = (0.183, 0.049, 0.0430)
    f = Fish("barberfish", 0.150,
             top=[[0, 0.006], [0.012, 0.015], [0.029, 0.025], [0.064, 0.049], [0.094, 0.073], [0.112, 0.096], [0.130, 0.119], [0.154, 0.143], [0.177, 0.168], [0.201, 0.199],
                  [0.225, 0.233], [0.255, 0.277], [0.296, 0.334], [0.332, 0.374], [0.38, 0.408], [0.45, 0.431], [0.53, 0.434], [0.60, 0.420], [0.68, 0.380], [0.76, 0.314], [0.83, 0.236],
                  [0.88, 0.166], [0.92, 0.102], [0.95, 0.064], [0.975, 0.047], [1.0, 0.043]],
             bottom=[[0, -0.008], [0.012, -0.024], [0.040, -0.046], [0.088, -0.092], [0.154, -0.142], [0.20, -0.179], [0.243, -0.205], [0.302, -0.235], [0.368, -0.256], [0.45, -0.267],
                     [0.535, -0.268], [0.62, -0.257], [0.70, -0.229], [0.78, -0.184], [0.85, -0.131], [0.90, -0.091], [0.94, -0.067], [0.97, -0.057], [1.0, -0.055]],
             wide=[[0, 0.007], [0.012, 0.016], [0.04, 0.026], [0.10, 0.047], [0.18, 0.068], [0.28, 0.083], [0.42, 0.081], [0.60, 0.060], [0.75, 0.040], [0.88, 0.024], [0.95, 0.018], [1.0, 0.015]],
             full=(1.60, 1.72), px=(1000, 640), half=13, head=1.45, tex=(1024, 1152),
             rings=np.array([0.0006, 0.004, 0.011, 0.022, 0.037, 0.055, 0.075, 0.097, 0.120, 0.145, 0.172, 0.200, 0.232, 0.268, 0.306, 0.346, 0.39, 0.44, 0.49, 0.54, 0.59, 0.64, 0.69, 0.735,
                             0.778, 0.818, 0.854, 0.886, 0.914, 0.938, 0.958, 0.978, 1.0]))
    L = f.L
    pearl, straw, gold, amber = rgb("#ebe4c4"), rgb("#d6c25c"), rgb("#e2ba22"), rgb("#a98420")
    white, lilac, ink, brown = rgb("#dcd9e0"), rgb("#b9b3c4"), rgb("#17100e"), rgb("#3b221b")

    def black(s, h):
        """The band along the root of its back fin, round the root of its tail."""
        b = swath(s, h, [(0.530, 0.452, 0.006), (0.585, 0.443, 0.020), (0.66, 0.405, 0.034), (0.75, 0.334, 0.040), (0.84, 0.237, 0.041), (0.905, 0.133, 0.034), (0.945, 0.055, 0.031), (0.972, 0.004, 0.034)],
                  ragged=0.012)
        return np.maximum(b, smooth(1.10, 0.86, np.hypot((s - 0.968) / 0.027, (h + 0.004) / 0.060)))

    def skin(t):
        s, h = t.s, t.h
        gill = behind(t, [(0.337, 0.385), (0.330, 0.250), (0.343, 0.110), (0.366, -0.020), (0.352, -0.110), (0.310, -0.235)])
        body = smooth(-0.012, 0.030, gill)
        edge, along, across, r1, r2 = scaly(t, f, 26, 0.84, cover=1.30, seed=41, bare=smooth(-0.05, -0.01, gill))
        cloud = hue(t, 33, 6.0)
        heart = smooth(0.80, 0.12, np.hypot(across, along * 0.9))
        # straw and pearl, yellower along its edges and over the back
        rim = np.clip(smooth(0.10, -0.02, f.top(s) - h) + smooth(0.10, 0.0, h - f.bottom(s)) + 0.75 * smooth(0.55, 0.85, s), 0, 1)
        ground = mix(straw, gold, np.clip(0.12 + 0.62 * rim + 0.50 * (hue(t) - 0.5), 0, 1))
        c = mix(ground, pearl, 0.70 * heart * (0.55 + 0.6 * r1) * (1.0 - 0.45 * rim))
        c = mix(c, amber, 0.40 * smooth(0.62, 0.97, edge))
        c = mix(c, rgb("#8f8f86"), 0.28 * smooth(0.45, 0.80, cloud) * smooth(-0.02, -0.12, h) * smooth(0.40, 0.55, s))
        # the face and the breast are white, with a touch of lilac
        pale = mix(white, lilac, np.clip(0.9 * cloud - 0.15 + 0.35 * smooth(0.0, 0.10, h), 0, 0.8))
        breast = smooth(0.62, 0.36, s + 0.55 * np.maximum(h + 0.17, 0.0))
        c = mix(pale * (0.94 + 0.10 * heart)[..., None], c, body * (1.0 - 0.70 * breast))
        # its lateral line, a golden arc
        c = mix(c, rgb("#dd9d10"), 0.85 * swath(s, h, [(0.352, 0.150, 0.004), (0.40, 0.193, 0.006), (0.47, 0.232, 0.006), (0.55, 0.246, 0.006), (0.64, 0.240, 0.006), (0.71, 0.216, 0.005), (0.78, 0.160, 0.005),
                                                       (0.84, 0.092, 0.004), (0.90, 0.030, 0.003)], ragged=0.006))
        # the wedge on its brow
        back = s - np.interp(h, [0.09, 0.15, 0.22, 0.30, 0.38], [0.270, 0.285, 0.300, 0.317, 0.337])
        low = h - np.interp(s, [0.140, 0.200, 0.280], [0.170, 0.148, 0.106])
        wedge = smooth(0.006, -0.006, back + 0.012 * (cloud - 0.5)) * smooth(-0.007, 0.007, low + 0.010 * (cloud - 0.5))
        speck, _, who, _, _ = cells(s * 90.0, h * 90.0, 43, 0.9)
        c = mix(c, mix(brown, ink, 0.55 * smooth(0.18, 0.33, h)), 0.93 * wedge)
        c = mix(c, lilac, 0.55 * wedge * smooth(0.24, 0.10, speck) * (who > 0.66))
        # nose, the mark round the eye, and those on the edge of the gills
        dark = swath(s, h, [(0.074, 0.070, 0.024), (0.071, 0.030, 0.030), (0.064, -0.010, 0.026), (0.060, -0.038, 0.016)], ragged=0.012)
        dark = np.maximum(dark, smooth(1.37, 1.24, np.hypot(s - eye[0], h - eye[1]) / eye[2] + 0.10 * (cloud - 0.5)))
        dark = np.maximum(dark, swath(s, h, [(0.324, 0.100, 0.005), (0.333, 0.055, 0.0125), (0.344, 0.010, 0.0145), (0.358, -0.032, 0.0075)], ragged=0.010))
        dark = np.maximum(dark, 0.90 * swath(s, h, [(0.343, 0.150, 0.004), (0.350, 0.100, 0.0068), (0.352, 0.052, 0.0025)], ragged=0.008))
        dark = np.maximum(dark, swath(s, h, [(0.345, -0.034, 0.005), (0.370, -0.050, 0.0085), (0.393, -0.076, 0.0075), (0.404, -0.103, 0.003)], ragged=0.010))
        dark = np.maximum(dark, 0.85 * swath(s, h, [(0.345, -0.036, 0.004), (0.311, -0.074, 0.0034), (0.271, -0.111, 0.0022), (0.243, -0.129, 0.001)]))
        c = mix(c, ink, 0.96 * dark)
        band = black(s, h)
        c = mix(c, mix(ink, brown, 0.22 * heart), 0.97 * band)
        c = shaded(t, c, 0.86, 1.02, 0.09)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, -0.003), (0.010, -0.008), (0.026, -0.018)], lips=rgb("#d9cfd2"), lip=0.0110, gape=0.0016,
                         lid=[(0.332, 0.112), (0.350, 0.050), (0.362, -0.012), (0.350, -0.062), (0.313, -0.112), (0.258, -0.142)],
                         pre=[(0.272, 0.022), (0.286, -0.030), (0.276, -0.076), (0.232, -0.110)], nostril=[(0.112, 0.071), (0.121, 0.080)], cheek=0.0150, creases=(1.62, 1.95), deep=0.8)
        height = height + shingle(edge, along, across, r1, r2, L * 0.022, 0.5) * smooth(-0.05, -0.01, gill)
        return Skin(c, height * (1.0 - 0.45 * band), rough=0.42 + 0.26 * band, silver=np.clip(0.30 * heart * (0.4 + 0.8 * r2) * body + 0.16 * (1.0 - body), 0, 0.4) * (1.0 - dark) * (1.0 - band) * (1.0 - wedge))

    f.body(skin)
    lime, bone = rgb("#cfca3c"), rgb("#9b8a1e")

    def edged(n, spines, seed, front, notch=0.30):
        def paint(t):
            k = fin_skin(t, n, lime, bone, gold, spines=spines, notch=notch, L=L, thin=0.62, seed=seed, split=0.6)
            c = mix(k.color, front, 0.70 * smooth(0.36, 0.22, t.q) * smooth(0.15, 0.6, t.r))
            c = mix(c, rgb("#dfe08a"), 0.55 * smooth(0.93, 0.985, t.r) * smooth(0.3, 0.5, t.q))
            # the scales of the body go on over the root of the fin
            c = mix(c, mix(gold, straw, 0.4 + 0.5 * noise(t.s * 120.0, t.h * 120.0, 0.0, seed)), 0.85 * smooth(0.42, 0.18, t.r))
            band = black(t.s, t.h)
            k.color = mix(c, ink, 0.96 * band)
            k.thin = k.thin * (1.0 - 0.9 * band)
            return k
        return paint

    f.fin("dorsal", [[0, 0.345, 0.372], [0.15, 0.43, 0.418], [0.33, 0.55, 0.424], [0.5, 0.665, 0.378], [0.65, 0.765, 0.300], [0.80, 0.850, 0.205], [0.92, 0.912, 0.107], [1.0, 0.945, 0.060]],
          [[0, 0.372, 0.430], [0.15, 0.470, 0.496], [0.33, 0.615, 0.504], [0.5, 0.748, 0.455], [0.65, 0.862, 0.378], [0.80, 0.945, 0.276], [0.92, 0.982, 0.160], [1.0, 0.972, 0.076]],
          edged(36, 12, 2, rgb("#e08a1c")), (440, 150), nr=6, ripple=0.002, flutter=0.35, columns=19)
    f.fin("anal", [[0, 0.630, -0.246], [0.3, 0.740, -0.199], [0.6, 0.835, -0.131], [0.85, 0.905, -0.078], [1.0, 0.940, -0.056]],
          [[0, 0.690, -0.338], [0.10, 0.775, -0.366], [0.18, 0.835, -0.366], [0.32, 0.882, -0.336], [0.5, 0.940, -0.282], [0.7, 0.984, -0.198], [0.87, 0.990, -0.122], [1.0, 0.970, -0.064]],
          edged(22, 3, 3, rgb("#dfa91d")), (270, 160), nr=6, ripple=0.002, flutter=0.35, columns=15)

    def tail(t):
        k = fin_skin(t, 15, lime, bone, gold, L=L, thin=0.9, split=0.24, cut=0.015, seed=4)
        k.color = mix(k.color, ink, 0.90 * black(t.s, t.h))
        k.color = mix(k.color, rgb("#c5cf9a"), 0.35 * smooth(0.45, 0.9, t.r))
        return k

    f.fin("tail", [[0, 0.985, -0.053], [0.5, 1.0, -0.005], [1, 0.985, 0.041]],
          [[0, 1.176, -0.150], [0.12, 1.192, -0.112], [0.5, 1.183, -0.004], [0.88, 1.192, 0.104], [1, 1.176, 0.142]], tail, (230, 240), nr=5, ripple=0.002, flutter=0.35)

    def pectoral(t):
        return fin_skin(t, 15, rgb("#cfc983"), rgb("#a8963c"), gold, L=L, thin=1.0, seed=6)

    def pelvic(t):
        return fin_skin(t, 6, rgb("#e3c32c"), rgb("#b8921a"), gold, L=L, thin=0.70, seed=8, fray=0.02)

    f.paired_fin("pectoral", 0.392, -0.042, (0.010, -0.058), [[0, 0.265, 0.72], [0.3, 0.250, 0.45], [0.65, 0.190, 0.08], [1, 0.090, -0.42]], pectoral, (160, 190), open_=0.50, tilt=0.10, row=True)
    f.paired_fin("pelvic", 0.385, -0.243, (0.042, -0.004), [[0, 0.235, -0.62], [0.3, 0.195, -0.46], [1, 0.090, -0.12]], pelvic, (90, 180), open_=0.10, tilt=0.1, flutter=0.35)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#5b2a18"), rgb("#1c1210"), pupil=0.56, skin=ink * 1.2, glow=rgb("#b0522a"), rim=rgb("#a84a25"), dark_top=0.35, notch=0.05, silver=0.25), px=150)
    f.save()


# --------------------------------------------------------------- rainbow wrasse ---

def rainbow_wrasse():
    """Cortez rainbow wrasse (Thalassoma lucasanum), ~12 cm, as nearly all of them are: black and
    dark red along the flank between two yellow stripes, red below them, a yellow chin."""
    eye = (0.122, 0.026, 0.0185)
    f = Fish("rainbow_wrasse", 0.105,
             top=[[0, 0.003], [0.008, 0.015], [0.020, 0.028], [0.043, 0.048], [0.08, 0.069], [0.13, 0.088], [0.20, 0.105], [0.28, 0.115], [0.38, 0.119], [0.50, 0.116], [0.62, 0.105], [0.74, 0.086],
                  [0.84, 0.066], [0.91, 0.055], [0.96, 0.053], [1.0, 0.054]],
             bottom=[[0, -0.012], [0.008, -0.023], [0.022, -0.034], [0.048, -0.048], [0.09, -0.063], [0.15, -0.079], [0.24, -0.095], [0.34, -0.105], [0.46, -0.107], [0.58, -0.099], [0.70, -0.084],
                     [0.80, -0.067], [0.88, -0.056], [0.94, -0.055], [1.0, -0.059]],
             wide=[[0, 0.007], [0.010, 0.017], [0.03, 0.026], [0.07, 0.037], [0.13, 0.048], [0.21, 0.056], [0.32, 0.060], [0.46, 0.057], [0.60, 0.048], [0.75, 0.034], [0.88, 0.022], [1.0, 0.016]],
             full=(1.95, 2.0), px=(1000, 400), half=11, head=1.7, tex=(1024, 768))
    L = f.L
    navy, wine, red, lemon = rgb("#141a35"), rgb("#6d2030"), rgb("#c03a34"), rgb("#e6e02c")
    lime, pale, rose, blue = rgb("#c4dc3a"), rgb("#dfe9c4"), rgb("#e0b3b4"), rgb("#1f8fd0")

    def skin(t):
        s, h = t.s, t.h
        top, low = np.asarray(f.top(s)), np.asarray(f.bottom(s))
        y = (h - low) / np.maximum(top - low, 1e-4)                               # 0 belly .. 1 back
        body = nape(t, 0.25, 0.31, 0.0)
        edge, along, across, r1, r2 = scaly(t, f, 13, 0.84, cover=1.30, seed=45, bare=body)
        cloud = hue(t, 33, 7.0)
        wob = 0.020 * (cloud - 0.5) + 0.018 * (r1 - 0.5) * body
        yy = y + wob
        # the dark of the flank, black before and wine red behind
        c = mix(navy, wine, np.clip(smooth(0.25, 0.75, s + 0.35 * (0.62 - y)) * 0.95 + 0.30 * (hue(t) - 0.5), 0, 1) * smooth(0.78, 0.60, y))
        # below: red, then a pale belly
        c = mix(c, mix(red, rgb("#b0375c"), np.clip(1.2 * hue(t, 36, 5.0) - 0.2, 0, 1)), smooth(0.235, 0.205, yy) * smooth(0.22, 0.32, s))
        c = mix(c, mix(rose, rgb("#e9e2e6"), 0.5), smooth(0.105, 0.045, yy) * smooth(0.18, 0.34, s))
        # the lower stripe, that begins as the whole of the chin and the cheek
        chin = np.interp(s, [0.0, 0.05, 0.12, 0.20, 0.30, 0.36], [0.40, 0.36, 0.34, 0.35, 0.355, 0.350])
        floor = np.interp(s, [0.0, 0.18, 0.31, 0.40], [-0.2, -0.15, 0.16, 0.225])
        lower = smooth(0.018, -0.018, yy - chin) * smooth(-0.022, 0.022, yy - floor)
        c = mix(c, mix(lemon, lime, np.clip(1.3 * smooth(0.35, 0.05, s) - 0.3 + 0.4 * (cloud - 0.5), 0, 1)), 0.95 * lower)
        # the upper one: pale over the eye, then yellow, let down in bars between the rows of scales
        mid = np.interp(s, [0.03, 0.07, 0.12, 0.20, 0.30, 0.60, 1.0], [0.80, 0.80, 0.80, 0.735, 0.695, 0.680, 0.70])
        half = np.interp(s, [0.02, 0.06, 0.20, 0.35, 0.60, 0.95], [0.0, 0.030, 0.036, 0.046, 0.055, 0.050])
        upper = smooth(half + 0.018, half - 0.018, np.abs(yy - mid)) * smooth(0.030, 0.055, s)
        bar = s * 22.0 + 0.8 * (cloud - 0.5) + 0.9 * (y - 0.6)
        which = np.floor(bar)
        hang = 0.12 + 0.17 * noise(which * 7.3, 0.0, 0.0, 14)                       # how far each comes down
        down = np.clip((mid - yy) / hang, 0.0, 2.0)
        drip = smooth(0.40 - 0.30 * down, 0.22 - 0.30 * down, np.abs(bar - which - 0.5)) * smooth(1.05, 0.80, down) * smooth(mid + 0.02, mid - 0.02, yy)
        drip = drip * smooth(0.34, 0.46, s) * smooth(1.0, 0.90, s)
        c = mix(c, mix(lemon, lime, 0.35), 0.80 * drip)
        c = mix(c, mix(mix(lemon, lime, 0.25), pale, smooth(0.30, 0.13, s)), 0.96 * upper)
        # a thread of yellow along the ridge of the back, a black snout
        c = mix(c, lime, 0.85 * smooth(0.945, 0.975, yy) * smooth(0.10, 0.22, s))
        c = mix(c, navy, 0.80 * smooth(0.055, 0.015, s) * smooth(0.40, 0.55, y))
        c = mix(c, wine * 1.3, 0.55 * smooth(0.90, 1.0, s))
        # the blue spot at the root of the fin
        c = mix(c, blue * 0.85, 0.80 * smooth(1.35, 0.45, 0.35 * (cloud - 0.5) + np.hypot((s - 0.292) / 0.014, (h - np.interp(0.292, s[:, 0], (low + 0.36 * (top - low))[:, 0])) / 0.017)))
        c = c * (1.0 + 0.16 * (r2 - 0.5) * body - 0.14 * smooth(0.60, 0.95, edge) * body)[..., None]
        c = shaded(t, c, 0.90, 1.02, 0.07)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, -0.003), (0.010, -0.009), (0.028, -0.017), (0.040, -0.022)], lips=lime * 0.9, lip=0.0070, gape=0.0014,
                         lid=[(0.232, 0.070), (0.262, 0.030), (0.268, -0.015), (0.247, -0.058), (0.195, -0.080)], pre=[(0.178, 0.030), (0.187, -0.012), (0.170, -0.048), (0.135, -0.060)],
                         nostril=[(0.068, 0.042)], creases=(1.8, 2.5), deep=0.55)
        height = height + shingle(edge, along, across, r1, r2, L * 0.026, 0.4) * body
        return Skin(c, height, rough=0.40, silver=0.10 * body * smooth(0.45, 0.10, y))

    f.body(skin)

    def dorsal(t):
        k = fin_skin(t, 21, rgb("#6d2a3a"), rgb("#431a2a"), wine, spines=8, notch=0.12, L=L, thin=0.7, seed=2)
        k.color = mix(k.color, lime, 0.75 * smooth(0.62, 0.74, t.r) * smooth(0.90, 0.80, t.r))
        k.color = mix(k.color, blue, 0.75 * smooth(0.90, 0.96, t.r))
        k.color = mix(k.color, navy, 0.90 * smooth(0.10, 0.05, t.q) * smooth(0.0, 0.2, t.r))
        return k

    f.back_fin("dorsal", 0.285, 0.885, [[0, 0.010, 0.014], [0.08, 0.022, 0.030], [0.35, 0.030, 0.037], [0.70, 0.036, 0.040], [0.92, 0.050, 0.040], [1.0, 0.024, 0.016]], dorsal, (430, 70), ripple=0.002)

    def anal(t):
        k = fin_skin(t, 14, rgb("#d79a9e"), rgb("#a8525e"), rose, spines=3, notch=0.12, L=L, thin=0.85, seed=3)
        k.color = mix(k.color, blue, 0.60 * smooth(0.88, 0.96, t.r))
        return k

    f.back_fin("anal", 0.545, 0.885, [[0, 0.012, 0.014], [0.15, 0.026, 0.032], [0.60, 0.034, 0.038], [0.92, 0.046, 0.036], [1.0, 0.022, 0.014]], anal, (260, 64), below=True, ripple=0.002)

    def tail(t):
        k = fin_skin(t, 13, rgb("#c98a94"), rgb("#93384a"), wine, L=L, thin=0.85, split=0.22, cut=0.012, seed=4)
        side = np.abs(t.q * 2.0 - 1.0)
        k.color = mix(k.color, red * 0.85, 0.85 * smooth(0.55, 0.80, side) * smooth(1.0, 0.92, side))
        k.color = mix(k.color, rgb("#3a2a66"), 0.80 * smooth(0.90, 0.975, side))
        return k

    f.fin("tail", [[0, 0.985, -0.058], [0.5, 1.0, -0.003], [1, 0.985, 0.053]],
          [[0, 1.205, -0.098], [0.10, 1.180, -0.080], [0.28, 1.150, -0.045], [0.5, 1.142, -0.003], [0.72, 1.150, 0.040], [0.90, 1.180, 0.075], [1, 1.205, 0.093]], tail, (190, 180), nr=5, ripple=0.002, flutter=0.35)

    def clear(t):
        k = fin_skin(t, 13, rgb("#9fb0b2"), rgb("#6c7f86"), lemon * 0.8, L=L, thin=1.0, seed=6)
        k.color = mix(k.color, blue, 0.70 * smooth(0.10, 0.03, t.q) * smooth(0.1, 0.3, t.r))
        return k

    f.paired_fin("pectoral", 0.300, -0.028, (0.008, -0.040), [[0, 0.175, 0.70], [0.3, 0.165, 0.38], [0.65, 0.125, -0.02], [1, 0.060, -0.50]], clear, (130, 130), open_=0.55, tilt=0.12, flutter=1.2, row=True)
    f.paired_fin("pelvic", 0.335, -0.098, (0.022, -0.002), [[0, 0.095, -0.12], [1, 0.035, -0.10]], lambda t: fin_skin(t, 5, rgb("#e2c9c6"), rgb("#b88a8a"), rose, L=L, thin=0.9, seed=8, fray=0.02), (50, 70),
                 open_=0.12, tilt=0.1, flutter=0.35)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#7c2a1e"), rgb("#2a2036"), pupil=0.50, skin=navy, glow=rgb("#d98a3a"), rim=rgb("#6fae5a"), dark_top=0.35, notch=0.05, silver=0.3), px=110)
    f.save()


def rainbow_wrasse_male():
    """The same wrasse, a terminal male, ~15 cm: a blue head marked in violet and teal, a broad
    yellow collar, a purple body drawn over with fine pale lines, a blue tail."""
    eye = (0.130, 0.045, 0.0190)
    f = Fish("rainbow_wrasse_male", 0.125,
             top=[[0, 0.004], [0.006, 0.018], [0.016, 0.037], [0.038, 0.064], [0.076, 0.094], [0.12, 0.117], [0.163, 0.138], [0.20, 0.150], [0.25, 0.164], [0.30, 0.170], [0.38, 0.170], [0.50, 0.163],
                  [0.60, 0.148], [0.70, 0.123], [0.80, 0.094], [0.875, 0.076], [0.93, 0.070], [1.0, 0.070]],
             bottom=[[0, -0.012], [0.006, -0.026], [0.016, -0.038], [0.043, -0.057], [0.087, -0.076], [0.13, -0.089], [0.174, -0.097], [0.24, -0.104], [0.33, -0.109], [0.43, -0.112], [0.52, -0.106],
                     [0.60, -0.098], [0.70, -0.085], [0.80, -0.073], [0.875, -0.067], [0.93, -0.069], [1.0, -0.076]],
             wide=[[0, 0.008], [0.010, 0.020], [0.03, 0.031], [0.07, 0.043], [0.13, 0.055], [0.21, 0.064], [0.32, 0.068], [0.46, 0.065], [0.60, 0.054], [0.75, 0.038], [0.88, 0.025], [1.0, 0.018]],
             full=(2.0, 2.0), px=(1000, 460), half=11, head=1.6, tex=(1024, 832))
    L = f.L
    indigo, violet, teal, sun = rgb("#343f8c"), rgb("#76409a"), rgb("#14707e"), rgb("#ecd616")
    plum, mauve, thread, cobalt = rgb("#6a2f78"), rgb("#8a5a86"), rgb("#a5b4cf"), rgb("#1950b8")

    def skin(t):
        s, h = t.s, t.h
        body = nape(t, 0.30, 0.36, 0.0)
        edge, along, across, r1, r2 = scaly(t, f, 14, 0.80, cover=1.26, seed=47, bare=body)
        cloud = hue(t, 33, 6.0)
        # the body: plum below, dustier over the back; each scale with a pale thread along its edge
        c = mix(plum, mauve, np.clip(0.15 + 0.75 * smooth(-0.04, 0.12, h) + 0.5 * (hue(t) - 0.5), 0, 1))
        c = mix(c, rgb("#6d1290"), 0.75 * smooth(-0.045, -0.085, h) * smooth(0.95, 0.70, s))
        c = mix(c, rgb("#9c4a52"), 0.35 * smooth(0.58, 0.80, hue(t, 36, 8.0)) * smooth(0.45, 0.60, s))
        line = smooth(0.60, 0.80, edge) * smooth(1.0, 0.90, edge) * smooth(0.10, 0.45, along) * smooth(1.0, 0.70, np.abs(across))
        c = mix(c, thread, 0.62 * line * body * smooth(-0.095, -0.045, h) * smooth(0.13, 0.09, h) * (0.6 + 0.6 * r1))
        c = mix(c, cobalt, 0.88 * smooth(0.925, 1.0, s + 0.05 * (cloud - 0.5)))
        # the head: indigo, violet over the cheek and behind the eye, teal lines between them
        head = mix(indigo, violet, np.clip(1.25 * smooth(0.06, 0.16, s) * smooth(-0.03, 0.05, h) * smooth(0.135, 0.09, h) + 0.6 * (cloud - 0.5), 0, 1))
        head = mix(head, rgb("#4b63b4"), 0.55 * smooth(0.02, 0.07, h - 0.45 * s))
        head = mix(head, rgb("#7a1fa0"), 0.90 * np.maximum(swath(s, h, [(0.085, -0.028, 0.014), (0.130, -0.034, 0.022), (0.185, -0.034, 0.023), (0.196, -0.024, 0.010)], ragged=0.02),
                                                         swath(s, h, [(0.212, -0.062, 0.005), (0.228, -0.045, 0.011), (0.246, -0.030, 0.007)], ragged=0.02)))
        lines = swath(s, h, [(0.020, -0.004, 0.006), (0.070, 0.004, 0.010), (0.130, 0.008, 0.009), (0.200, 0.003, 0.010), (0.262, -0.012, 0.008)], ragged=0.014)
        lines = np.maximum(lines, swath(s, h, [(0.206, -0.002, 0.008), (0.202, -0.035, 0.009), (0.200, -0.068, 0.007)], ragged=0.014))
        lines = np.maximum(lines, swath(s, h, [(0.250, 0.105, 0.005), (0.276, 0.060, 0.011), (0.297, 0.018, 0.010), (0.300, -0.006, 0.006)], ragged=0.010))
        head = mix(head, teal, 0.92 * lines)
        gill = behind(t, [(0.212, 0.170), (0.236, 0.130), (0.262, 0.080), (0.292, 0.020), (0.300, -0.004), (0.262, -0.050), (0.215, -0.080), (0.180, -0.110)])
        front = smooth(-0.004, 0.005, gill)
        c = mix(head * (0.92 + 0.16 * cloud)[..., None], c, front)
        # the collar, from the edge of the gills to behind the root of the fin
        end = np.interp(h, [-0.12, -0.085, -0.045, 0.0, 0.05, 0.10, 0.145, 0.18], [0.325, 0.332, 0.375, 0.398, 0.405, 0.408, 0.412, 0.395])
        collar = front * smooth(0.010, -0.010, s - end + 0.020 * (r1 - 0.5) * body + 0.012 * (cloud - 0.5))
        c = mix(c, mix(sun, rgb("#d2a80e"), np.clip(1.2 * cloud - 0.2 + 0.5 * smooth(-0.03, -0.09, h), 0, 0.9)), 0.97 * collar)
        c = mix(c, plum * 0.7, 0.60 * smooth(1.2, 0.4, np.hypot((s - 0.319) / 0.011, (h - 0.008) / 0.011)))                # the dark spot over the root of the fin
        c = c * (1.0 + 0.14 * (r2 - 0.5) * body - 0.12 * smooth(0.80, 1.0, edge) * body)[..., None]
        c = shaded(t, c, 0.90, 1.02, 0.07)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, -0.003), (0.012, -0.010), (0.034, -0.017), (0.046, -0.021)], lips=rgb("#4f74b8"), lip=0.0085, gape=0.0015,
                         lid=[(0.236, 0.110), (0.276, 0.050), (0.300, 0.000), (0.268, -0.045), (0.212, -0.082)], pre=[(0.196, 0.050), (0.206, 0.005), (0.190, -0.038), (0.150, -0.064)],
                         nostril=[(0.074, 0.062)], creases=(1.8, 2.5), deep=0.55)
        height = height + shingle(edge, along, across, r1, r2, L * 0.026, 0.4) * body
        return Skin(c, height, rough=0.40, silver=0.06 * body * (1.0 - collar))

    f.body(skin)
    hem = rgb("#5a93d6")

    def unpaired(n, spines, seed):
        def paint(t):
            k = fin_skin(t, n, rgb("#6b3a92"), rgb("#43246a"), plum, spines=spines, notch=0.12, L=L, thin=0.65, seed=seed)
            k.color = mix(k.color, cobalt, 0.80 * smooth(0.66, 0.80, t.r))
            k.color = mix(k.color, hem, 0.85 * smooth(0.90, 0.96, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.290, 0.885, [[0, 0.010, 0.012], [0.08, 0.022, 0.026], [0.35, 0.030, 0.034], [0.70, 0.036, 0.038], [0.92, 0.052, 0.038], [1.0, 0.024, 0.016]], unpaired(21, 8, 2), (430, 76), ripple=0.002)
    f.back_fin("anal", 0.530, 0.885, [[0, 0.012, 0.014], [0.15, 0.026, 0.032], [0.60, 0.034, 0.038], [0.92, 0.048, 0.036], [1.0, 0.022, 0.014]], unpaired(14, 3, 3), (260, 70), below=True, ripple=0.002)

    def tail(t):
        k = fin_skin(t, 13, rgb("#2a6bd0"), rgb("#123a86"), cobalt, L=L, thin=0.70, split=0.22, cut=0.012, seed=4)
        side = np.abs(t.q * 2.0 - 1.0)
        k.color = mix(k.color, rgb("#4a2f86"), 0.70 * smooth(0.70, 0.88, side))
        k.color = mix(k.color, hem, 0.80 * smooth(0.94, 0.985, side))
        return k

    f.fin("tail", [[0, 0.985, -0.075], [0.5, 1.0, -0.003], [1, 0.985, 0.069]],
          [[0, 1.255, -0.128], [0.07, 1.215, -0.107], [0.20, 1.145, -0.074], [0.36, 1.105, -0.034], [0.5, 1.097, -0.003], [0.64, 1.105, 0.028], [0.80, 1.145, 0.068], [0.93, 1.215, 0.101], [1, 1.255, 0.122]],
          tail, (250, 230), nr=5, ripple=0.002, flutter=0.35, columns=15)

    def pectoral(t):
        k = fin_skin(t, 14, rgb("#e6cf2a"), rgb("#b99a12"), sun, L=L, thin=0.75, seed=6)
        k.color = mix(k.color, mix(cobalt, rgb("#2e6fe0"), 0.5), 0.95 * smooth(0.52, 0.66, t.r + 0.10 * t.q + 0.05 * noise(t.q * 14.0, 0.0, 0.0, 6)) * smooth(0.92, 0.70, t.q))
        k.color = mix(k.color, rgb("#1b2c6a"), 0.75 * smooth(0.07, 0.02, t.q) * smooth(0.1, 0.3, t.r))
        return k

    f.paired_fin("pectoral", 0.322, -0.018, (0.010, -0.048), [[0, 0.200, 0.78], [0.3, 0.185, 0.45], [0.65, 0.140, 0.02], [1, 0.075, -0.50]], pectoral, (160, 170), open_=0.50, tilt=0.12, flutter=1.2, row=True)
    f.paired_fin("pelvic", 0.345, -0.100, (0.024, -0.002), [[0, 0.100, -0.12], [1, 0.040, -0.10]], lambda t: fin_skin(t, 5, rgb("#8a6ab4"), rgb("#5c3f8c"), plum, L=L, thin=0.8, seed=8, fray=0.02), (54, 80),
                 open_=0.12, tilt=0.1, flutter=0.35)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#8a3226"), rgb("#2c3a70"), pupil=0.48, skin=indigo * 0.8, glow=rgb("#d6863e"), rim=rgb("#6a86c8"), dark_top=0.35, notch=0.05, silver=0.3), px=110)
    f.save()


# --------------------------------------------------------------- coral hawkfish ---

def hawkfish():
    """Coral hawkfish (Cirrhitichthys oxycephalus), ~10 cm: a pointed snout, eyes that stand out of
    its head, tufts of threads at the tips of its spines, and thick lower rays in its breast fins,
    on which it sits; pink, with large blotches, brown before and crimson toward the tail."""
    eye = (0.146, 0.054, 0.0400)
    f = Fish("hawkfish", 0.085,
             top=[[0, 0.008], [0.014, 0.028], [0.043, 0.054], [0.074, 0.074], [0.10, 0.090], [0.13, 0.104], [0.176, 0.121], [0.216, 0.144], [0.261, 0.166], [0.3125, 0.183], [0.364, 0.194], [0.42, 0.200],
                  [0.523, 0.200], [0.614, 0.188], [0.705, 0.164], [0.773, 0.134], [0.84, 0.099], [0.90, 0.070], [0.955, 0.053], [1.0, 0.049]],
             bottom=[[0, -0.010], [0.017, -0.035], [0.057, -0.056], [0.114, -0.078], [0.18, -0.098], [0.25, -0.115], [0.33, -0.127], [0.42, -0.131], [0.52, -0.126], [0.62, -0.113], [0.72, -0.094],
                     [0.80, -0.077], [0.88, -0.064], [0.95, -0.060], [1.0, -0.062]],
             wide=[[0, 0.012], [0.014, 0.025], [0.05, 0.041], [0.10, 0.056], [0.18, 0.072], [0.28, 0.083], [0.42, 0.081], [0.60, 0.060], [0.75, 0.040], [0.88, 0.027], [1.0, 0.019]],
             full=(1.80, 1.95), px=(1000, 500), half=11, head=1.7, tex=(1024, 1024))
    L = f.L
    pink, chalk, lilac = rgb("#dfaeb4"), rgb("#ead9da"), rgb("#c79cc0")
    umber, brick, crimson, maroon = rgb("#7a4636"), rgb("#ad4a36"), rgb("#a3283c"), rgb("#4a1418")
    large = [(0.392, 0.043, 0.053, 0.027), (0.498, 0.041, 0.038, 0.033), (0.631, 0.043, 0.038, 0.034), (0.767, 0.026, 0.036, 0.025), (0.843, 0.006, 0.022, 0.015), (0.420, -0.022, 0.045, 0.027),
             (0.339, -0.013, 0.020, 0.020), (0.548, -0.024, 0.042, 0.025), (0.659, -0.026, 0.030, 0.027), (0.764, -0.032, 0.022, 0.018), (0.835, -0.036, 0.017, 0.012), (0.903, -0.018, 0.019, 0.015),
             (0.965, -0.004, 0.022, 0.011), (0.597, -0.066, 0.020, 0.024), (0.500, -0.080, 0.022, 0.018), (0.700, -0.068, 0.016, 0.014), (0.905, 0.028, 0.017, 0.013), (0.958, 0.030, 0.014, 0.010),
             (0.945, -0.040, 0.014, 0.010), (0.426, 0.091, 0.022, 0.017), (0.560, 0.098, 0.020, 0.025), (0.705, 0.088, 0.019, 0.022), (0.748, 0.082, 0.021, 0.019), (0.818, 0.070, 0.024, 0.022),
             (0.636, 0.112, 0.042, 0.030), (0.525, 0.150, 0.062, 0.036), (0.640, 0.166, 0.044, 0.018), (0.752, 0.130, 0.030, 0.016), (0.415, 0.158, 0.050, 0.030), (0.330, 0.098, 0.034, 0.030)]
    small = [(0.174, -0.052, 0.018, 0.013), (0.153, -0.080, 0.012, 0.007), (0.178, -0.008, 0.014, 0.008), (0.212, 0.028, 0.011, 0.013), (0.242, 0.051, 0.010, 0.012), (0.278, 0.050, 0.018, 0.013),
             (0.290, 0.004, 0.024, 0.017), (0.268, -0.044, 0.020, 0.013), (0.247, -0.080, 0.014, 0.008), (0.302, -0.082, 0.019, 0.013), (0.332, -0.110, 0.014, 0.010), (0.112, -0.061, 0.012, 0.007),
             (0.212, 0.092, 0.012, 0.010), (0.248, 0.108, 0.013, 0.010), (0.285, 0.128, 0.016, 0.011), (0.230, 0.130, 0.010, 0.007), (0.222, -0.018, 0.010, 0.008), (0.205, -0.092, 0.009, 0.006),
             (0.385, -0.090, 0.016, 0.013), (0.440, -0.100, 0.014, 0.011), (0.345, 0.150, 0.016, 0.012), (0.300, 0.088, 0.013, 0.010), (0.262, 0.082, 0.010, 0.009)]

    def skin(t):
        s, h = t.s, t.h
        body = nape(t, 0.24, 0.31, 0.0)
        edge, along, across, r1, r2 = scaly(t, f, 17, 0.86, cover=1.30, seed=51, bare=body)
        cloud = hue(t, 33, 6.0)
        c = mix(pink, chalk, np.clip(0.30 + 0.60 * smooth(0.02, -0.08, h) + 0.9 * (hue(t) - 0.5), 0, 1))
        c = mix(c, lilac, 0.75 * smooth(0.62, 0.92, s + 0.10 * (cloud - 0.5)))
        c = mix(c, rgb("#c9b06a"), 0.50 * smooth(0.02, 0.12, h) * smooth(0.20, 0.30, s) * smooth(0.60, 0.42, s))            # sand over the shoulders
        c = mix(c, umber, 0.38 * smooth(0.07, 0.16, h) * smooth(0.22, 0.32, s) * smooth(0.72, 0.55, s) * (0.6 + 0.7 * (r1 - 0.2)))
        wob = 0.014 * (r1 - 0.5) * body
        tone = mix(mix(umber, brick, smooth(0.30, 0.55, s + 0.5 * np.maximum(0.06 - h, 0.0))), crimson, smooth(0.62, 0.82, s))
        c = mix(c, tone * (0.90 + 0.22 * r2)[..., None], 0.90 * blots(s + wob, h + wob, large, 0.22, 0.55, 97))
        c = mix(c, mix(maroon, umber, 0.35 + 0.4 * smooth(0.0, 0.06, h)), 0.92 * blots(s, h, small, 0.20, 0.45, 98))
        # bars on the snout: from its tip to the eye, below the eye, and down from it
        bars = swath(s, h, [(0.030, 0.026, 0.006), (0.060, 0.038, 0.008), (0.104, 0.052, 0.009)], ragged=0.014)
        bars = np.maximum(bars, swath(s, h, [(0.120, 0.010, 0.010), (0.094, -0.014, 0.012), (0.070, -0.030, 0.007)], ragged=0.016))
        bars = np.maximum(bars, 0.85 * swath(s, h, [(0.020, -0.008, 0.004), (0.045, -0.022, 0.006), (0.075, -0.045, 0.004)], ragged=0.014))
        c = mix(c, mix(crimson, umber, 0.45), 0.82 * bars)
        c = mix(c, maroon, 0.70 * smooth(0.40, 0.60, fbm(s * 70.0, h * 70.0, 0.0, 99, 3)) * smooth(0.090, 0.115, h - 0.35 * (s - 0.15)) * smooth(0.27, 0.22, s))           # mottled between the eyes
        c = c * (1.0 + 0.12 * (r2 - 0.5) * body - 0.16 * smooth(0.60, 0.95, edge) * body)[..., None]
        c = shaded(t, c, 0.86, 1.03, 0.08)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, -0.002), (0.018, -0.012), (0.050, -0.022), (0.078, -0.030)], lips=rgb("#d38f97"), lip=0.0100, gape=0.0017,
                         lid=[(0.268, 0.095), (0.308, 0.040), (0.318, -0.015), (0.296, -0.066), (0.240, -0.102), (0.18, -0.098)], pre=[(0.214, 0.045), (0.226, -0.004), (0.214, -0.046), (0.176, -0.076)],
                         nostril=[(0.066, 0.058), (0.084, 0.066)], cheek=0.0150, creases=(1.50, 1.80), deep=0.9)
        height = height + shingle(edge, along, across, r1, r2, L * 0.030, 0.6) * body
        return Skin(c, height, rough=0.46, silver=0.04 * body)

    f.body(skin)

    def dorsal(t):
        # ten spines, each with a tuft of threads at its tip, then a dotted soft fin
        n, spines = 21, 10
        k = fin_skin(t, n, rgb("#b9c0d0"), rgb("#8f5a62"), pink, spines=0, cut=0.05, L=L, thin=0.95, seed=2)
        x = t.q * n
        near = np.abs(x - np.round(x))
        spiny = smooth(spines + 0.45, spines + 0.15, x)
        # the web is cut out between the spines, and beyond it there are only the threads
        web = smooth(0.030, -0.030, t.r - (0.56 + 0.20 * np.clip(1.0 - 2.0 * (x - np.floor(x)), 0.0, 1.0) ** 0.7))
        spine = smooth(0.105, 0.065, near * (0.75 + 0.55 * t.r)) * smooth(0.86, 0.83, t.r)
        out = np.clip((t.r - 0.80) / 0.20, 0.0, 1.0)
        threads = np.zeros_like(x)
        for a in (-0.42, -0.20, 0.02, 0.24, 0.44):
            threads = np.maximum(threads, smooth(0.055, 0.025, np.abs(x - np.round(x) - a * out ** 0.8)))
        threads = threads * smooth(0.80, 0.82, t.r) * smooth(0.995, 0.97, t.r + 0.05 * noise(x * 5.0, 1.0, 0.0, 3))
        k.alpha = mix(k.alpha, np.maximum(np.maximum(web, spine), threads), spiny)
        c = mix(k.color, mix(rgb("#8b5a3c"), crimson, smooth(0.55, 0.80, t.r)), 0.90 * spine * spiny)
        c = mix(c, rgb("#f0ece6"), spiny * np.clip(threads + 0.85 * np.exp(-((t.r - 0.60) / 0.05) ** 2) * spine, 0, 1))
        c = mix(c, umber, 0.55 * web * spiny * smooth(0.45, 0.60, noise(x * 1.4, t.r * 5.0, 0.0, 12)))
        d, _, who, _, _ = cells(x * 0.95, t.r * 6.5, 14, 0.5)
        c = mix(c, mix(crimson, rgb("#5a2d6a"), 0.45), 0.85 * (1.0 - spiny) * smooth(0.42, 0.26, d) * smooth(0.05, 0.2, t.r))
        k.color = c
        return k

    f.back_fin("dorsal", 0.312, 0.880, [[0, 0.022, 0.050], [0.05, 0.040, 0.080], [0.10, 0.062, 0.110], [0.20, 0.085, 0.118], [0.30, 0.092, 0.100], [0.40, 0.088, 0.080], [0.465, 0.082, 0.064],
                                        [0.50, 0.170, 0.086], [0.56, 0.110, 0.094], [0.75, 0.088, 0.088], [0.92, 0.066, 0.062], [1.0, 0.040, 0.030]], dorsal, (620, 190), ripple=0.003, nr=6)

    def anal(t):
        k = fin_skin(t, 9, rgb("#aab4d8"), rgb("#7f7fae"), lilac, spines=3, notch=0.22, L=L, thin=0.95, seed=3)
        k.color = mix(k.color, rgb("#5a78c8"), 0.55 * smooth(0.70, 0.98, t.r))
        return k

    f.back_fin("anal", 0.640, 0.815, [[0, 0.026, 0.030], [0.20, 0.070, 0.070], [0.45, 0.115, 0.078], [0.75, 0.125, 0.064], [1.0, 0.090, 0.036]], anal, (180, 100), below=True, ripple=0.003)

    def tail(t):
        k = fin_skin(t, 14, rgb("#9aa4d2"), rgb("#6d6aa6"), lilac, L=L, thin=0.90, split=0.25, cut=0.02, seed=4)
        d, _, who, _, _ = cells(t.q * 7.5, t.r * 7.0, 15, 0.6)
        k.color = mix(k.color, mix(crimson, rgb("#5d2350"), smooth(0.2, 0.8, t.r)), 0.88 * smooth(0.38, 0.24, d) * smooth(0.98, 0.85, t.r))
        return k

    f.fin("tail", [[0, 0.985, -0.060], [0.5, 1.0, -0.006], [1, 0.985, 0.047]],
          [[0, 1.195, -0.140], [0.10, 1.213, -0.112], [0.5, 1.190, -0.006], [0.90, 1.213, 0.099], [1, 1.195, 0.127]], tail, (230, 240), nr=5, ripple=0.002, flutter=0.35)

    def prop(t):
        """The breast fin: a clear fan above, and below six thick rays, free at their tips."""
        n = 14
        k = fin_skin(t, n, rgb("#e6cdd2"), rgb("#c08a94"), pink, L=L, thin=1.0, seed=6, split=0.55)
        x = t.q * n
        near = np.abs(x - np.round(x))
        thick = smooth(7.4, 8.1, x)
        ray = smooth(0.34, 0.24, near * (1.0 + 0.35 * t.r)) * smooth(1.0, 0.975, t.r)
        web = smooth(0.030, -0.030, t.r - 0.56)
        k.alpha = mix(k.alpha, np.maximum(web, ray), thick)
        k.color = mix(k.color, mix(rgb("#e9c9cc"), rgb("#c9868f"), 0.35 + 0.4 * noise(x, t.r * 4.0, 0.0, 9)), 0.80 * thick * ray)
        k.thin = k.thin * (1.0 - 0.5 * thick * ray)
        k.height = k.height + 0.0005 * thick * np.sqrt(np.clip(1.0 - (near / 0.33) ** 2, 0.0, 1.0))
        return k

    f.paired_fin("pectoral", 0.342, -0.062, (0.016, -0.082), [[0, 0.215, 0.28], [0.25, 0.235, -0.02], [0.45, 0.240, -0.34], [0.60, 0.270, -0.62], [0.80, 0.262, -0.92], [1, 0.195, -1.18]], prop, (230, 230),
                 open_=0.62, tilt=0.55, nr=5, row=True)
    f.paired_fin("pelvic", 0.405, -0.124, (0.030, -0.002), [[0, 0.170, -0.50], [0.4, 0.165, -0.38], [1, 0.080, -0.16]], lambda t: fin_skin(t, 6, rgb("#e3cad0"), rgb("#bb8b95"), pink, L=L, thin=0.95, seed=8, fray=0.03),
                 (80, 130), open_=0.42, tilt=0.1, flutter=0.3)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#c98f8a"), rgb("#8e3a3c"), pupil=0.44, skin=rgb("#8b4a44"), glow=rgb("#e9cf8a"), rim=rgb("#d8b0a6"), dark_top=0.30, notch=0.08, silver=0.25), bulge=0.46, px=150, out=0.010)
    f.save()


# --------------------------------------------------------------- spotted boxfish ---

class Box(Fish):
    """A boxfish: all but its mouth, its fins and its tail is a stiff shell with a flat floor, a
    keel along each edge of it, slightly hollow flanks and a round roof. shell: rows [s, how much
    of a shell it is there, half the width of the floor, how high the keel stands over the belly,
    half the width of the roof, how far below the back its edge lies]."""

    def __init__(self, *a, shell=None, **kw):
        super().__init__(*a, **kw)
        self.shell = np.asarray(shell, float)

    def section(self, s, n=61):
        """Half of the cross-section at s, from the belly's middle to the back's: x, h, and how
        much of it is shell. Its points lie closer together at the edges."""
        k, wk, hk, wr, hr = (float(np.interp(s, self.shell[:, 0], self.shell[:, i])) for i in range(1, 6))
        lo, hi = float(self.bottom(s)), float(self.top(s))
        mid = 0.5 * (lo + hk + hi - hr)
        pts = [(0.0, lo), (0.45 * wk, lo + 0.05 * hk), (0.84 * wk, lo + 0.42 * hk), (wk, lo + hk), (0.975 * wk, lo + hk + 0.030), (max(0.48 * (wk + wr), min(wk, wr)), mid),
               (0.985 * wr, hi - hr - 0.030), (wr, hi - hr), (0.86 * wr, hi - 0.48 * hr), (0.46 * wr, hi - 0.10 * hr), (0.0, hi)]
        return path(pts, n), k

    def side(self, s, h):
        s, h = np.broadcast_arrays(np.asarray(s, float), np.asarray(h, float))
        out = np.asarray(super().side(s, h), float).copy()
        flat = out.reshape(-1)
        for i, (a, b) in enumerate(zip(s.reshape(-1), h.reshape(-1))):
            line, k = self.section(a)
            if k > 0.0:
                flat[i] += (np.interp(b, line[3:-3, 1], line[3:-3, 0]) - flat[i]) * k
        return flat.reshape(s.shape)

    def carve(self, S, F, X, H):
        X, H = X.copy(), H.copy()
        n = X.shape[1]
        for i in range(X.shape[0]):
            line, k = self.section(S[i, 0], 121)
            if k > 0.0:
                u = np.linspace(0.0, 1.0, 121)
                keel, ridge = u[np.argmax(line[:, 0] - 2.0 * np.maximum(line[:, 1] - line[60, 1], 0.0))], u[60 + np.argmax((line[:, 0] + 0.8 * line[:, 1])[60:])]
                dense = 1.0 + 1.8 * np.exp(-((u - keel) / 0.05) ** 2) + 1.3 * np.exp(-((u - ridge) / 0.06) ** 2)
                run = np.concatenate([[0.0], np.cumsum(0.5 * (dense[1:] + dense[:-1]))])
                j = np.interp(np.linspace(0.0, run[-1], n), run, np.arange(121.0))
                X[i] += (np.interp(j, np.arange(len(line)), line[:, 0]) - X[i]) * k
                H[i] += (np.interp(j, np.arange(len(line)), line[:, 1]) - H[i]) * k
        return X, H


def _boxfish(name, male):
    """Spotted boxfish (Ostracion meleagris), ~16 cm: a female nearly black with cream dots from
    lips to tail; a male with a dotted black roof, gold over its brow and along the edge of the
    roof, and blue flanks with golden dots. It rows with its fins; only its tail can bend."""
    eye = (0.255, 0.046, 0.0400)
    f = Box(name, 0.130,
            top=[[0, 0.010], [0.006, 0.019], [0.017, 0.028], [0.040, 0.040], [0.064, 0.051], [0.091, 0.073], [0.112, 0.092], [0.131, 0.113], [0.150, 0.147], [0.168, 0.192], [0.184, 0.226], [0.206, 0.252],
                 [0.244, 0.266], [0.30, 0.270], [0.40, 0.270], [0.49, 0.263], [0.59, 0.241], [0.68, 0.208], [0.744, 0.178], [0.80, 0.143], [0.845, 0.108], [0.872, 0.088], [0.89, 0.080], [0.93, 0.077], [1.0, 0.076]],
            bottom=[[0, -0.012], [0.006, -0.030], [0.017, -0.046], [0.034, -0.055], [0.065, -0.060], [0.097, -0.067], [0.153, -0.096], [0.216, -0.127], [0.284, -0.156], [0.364, -0.188], [0.41, -0.201], [0.49, -0.213],
                    [0.55, -0.214], [0.62, -0.206], [0.69, -0.180], [0.76, -0.143], [0.818, -0.096], [0.855, -0.056], [0.876, -0.028], [0.89, -0.019], [0.94, -0.018], [1.0, -0.026]],
            wide=[[0, 0.012], [0.006, 0.026], [0.017, 0.037], [0.04, 0.045], [0.07, 0.050], [0.10, 0.063], [0.14, 0.095], [0.20, 0.137], [0.28, 0.166], [0.42, 0.178], [0.58, 0.172], [0.72, 0.134], [0.81, 0.088],
                  [0.86, 0.054], [0.885, 0.036], [0.93, 0.028], [1.0, 0.022]],
            shell=[[0.0, 0.0, 0.03, 0.02, 0.03, 0.03], [0.055, 0.0, 0.050, 0.020, 0.040, 0.030], [0.13, 0.75, 0.098, 0.030, 0.070, 0.045], [0.20, 1.0, 0.142, 0.036, 0.100, 0.062], [0.30, 1.0, 0.176, 0.042, 0.128, 0.066],
                   [0.42, 1.0, 0.192, 0.046, 0.138, 0.066], [0.56, 1.0, 0.186, 0.050, 0.132, 0.064], [0.68, 1.0, 0.152, 0.052, 0.110, 0.058], [0.78, 1.0, 0.108, 0.046, 0.080, 0.046], [0.845, 0.8, 0.068, 0.030, 0.056, 0.034],
                   [0.885, 0.0, 0.038, 0.018, 0.036, 0.024], [1.0, 0.0, 0.022, 0.018, 0.022, 0.024]],
            full=(2.1, 2.1), px=(1100, 760), half=27, head=1.3, tex=(1152, 1216),
            rings=np.array([0.0006, 0.004, 0.011, 0.022, 0.036, 0.052, 0.070, 0.090, 0.108, 0.126, 0.143, 0.158, 0.173, 0.190, 0.212, 0.240, 0.275, 0.315, 0.36, 0.41, 0.46, 0.51, 0.56, 0.61, 0.66, 0.705,
                            0.745, 0.782, 0.815, 0.842, 0.862, 0.877, 0.892, 0.915, 0.945, 0.975, 1.0]))
    L = f.L
    ink, bark, cream, straw = rgb("#120e0c"), rgb("#2b2018"), rgb("#ecebdc"), rgb("#e6dc9a")
    azure, violet, gold, orange = rgb("#23459f"), rgb("#4b3a86"), rgb("#eeb414"), rgb("#e79a12")

    def dots(t, size, seed, jitter=0.55, big=0.30, vary=0.09, few=0.02):
        d, who, _ = dotted(t, L, size, seed, jitter)
        return d, big + vary * (who - 0.5) * 2.0, who > few

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 33, 6.0)
        grain = fbm(t.x / 0.0009, t.g / 0.0009, 0.0, 85, 3) - 0.5
        shell = smooth(0.060, 0.085, s) * smooth(0.895, 0.880, s)
        # the plates of the shell show as a faint honeycomb
        row = np.floor(t.g / L * 17.0)
        comb, second, _, _, _ = cells(s * 15.0 + 0.5 * np.mod(row, 2.0), t.g / L * 17.0, 71, 0.10)
        seam = smooth(0.12, 0.0, second - comb) * shell * smooth(0.10, 0.18, s)
        roof = smooth(-0.012, 0.012, h - (np.asarray(f.top(s)) - np.interp(s, f.shell[:, 0], f.shell[:, 5]) * 0.92))
        c = mix(ink, bark, np.clip(1.2 * hue(t) - 0.2 + 0.35 * smooth(0.0, 0.2, h), 0, 1))
        d, r, on = dots(t, [[0.0, 0.026], [0.08, 0.027], [0.18, 0.032], [0.32, 0.042], [0.50, 0.050], [0.70, 0.049], [0.86, 0.042], [1.0, 0.048]], 61)
        r = r * np.interp(h, [-0.2, -0.05, 0.10, 0.25], [1.18, 1.05, 0.82, 0.74])
        white = smooth(r + 0.07, r - 0.05, d) * on * smooth(0.050, 0.075, s)
        if not male:
            c = mix(c, mix(cream, straw, np.clip(smooth(-0.02, 0.14, h) * 0.9 + 0.2 * (cloud - 0.5), 0, 1)), 0.96 * white)
            snout = smooth(0.085, 0.055, s)
            c = mix(c, rgb("#5d5a68"), 0.80 * snout)
            lips = rgb("#7e7986")
        else:
            c = mix(c, mix(cream, straw, 0.35), 0.96 * white * roof)
            flank = mix(azure, violet, np.clip(0.9 * hue(t) - 0.10 + 0.45 * smooth(0.45, 0.20, s), 0, 1))
            flank = mix(flank, rgb("#2f62c8"), 0.40 * smooth(0.5, 0.8, cloud))
            d2, r2, on2 = dots(t, [[0.0, 0.040], [0.25, 0.043], [0.45, 0.052], [0.75, 0.050], [1.0, 0.046]], 65, 0.6, 0.27, 0.10, 0.06)
            flank = mix(flank, rgb("#0d1230"), 0.80 * smooth(r2 + 0.22, r2 + 0.08, d2) * on2)
            flank = mix(flank, mix(gold, orange, cloud), 0.97 * smooth(r2 + 0.05, r2 - 0.05, d2) * on2)
            c = mix(flank, c, roof)
            # the face has no dots: aubergine, with a pale patch on the cheek
            bare = smooth(0.012, -0.012, behind(t, [(0.150, 0.215), (0.176, 0.197), (0.215, 0.165), (0.244, 0.125), (0.250, 0.060), (0.246, 0.0), (0.232, -0.050), (0.205, -0.130)]) + 0.03 * (cloud - 0.5))
            c = mix(c, mix(rgb("#4c3350"), rgb("#33265a"), np.clip(1.3 * cloud - 0.2, 0, 1)), 0.97 * bare)
            c = mix(c, rgb("#b8936c"), 0.72 * smooth(1.15, 0.55, np.hypot((s - 0.205) / 0.040, (h + 0.040) / 0.045) + 0.7 * (fbm(s * 30.0, h * 30.0, 0.0, 88, 3) - 0.5)))
            # gold: over the brow from eye to eye, round the eye, and a wavy line along the edge of the roof
            brow = swath(s, h, [(0.158, 0.205, 0.020), (0.196, 0.190, 0.040), (0.240, 0.140, 0.034), (0.268, 0.100, 0.016)], ragged=0.05, soft=0.006)
            ridge = np.asarray(f.top(s)) - np.interp(s, f.shell[:, 0], f.shell[:, 5]) * 1.05
            wavy = smooth(0.0125, 0.0065, np.abs(h - ridge - 0.010 * np.sin(s * 74.0) - 0.006 * np.sin(s * 31.0 + 1.0)) - 0.004 * smooth(0.4, 0.8, cloud)) * smooth(0.22, 0.27, s) * smooth(0.995, 0.96, s)
            ring = smooth(0.24, 0.12, np.abs(np.hypot(s - eye[0], h - eye[1]) / eye[2] - 1.20))
            c = mix(c, mix(gold, orange, np.clip(1.3 * cloud - 0.3, 0, 1)), 0.97 * np.clip(np.maximum(np.maximum(brow, wavy), 0.9 * ring), 0, 1))
            c = mix(c, cream, 0.80 * brow * smooth(r * 0.8 + 0.05, r * 0.8 - 0.05, d) * on)
            lips = rgb("#54507e")
        c = c * (1.0 - 0.05 * seam)[..., None]
        c = shaded(t, c, 0.92, 1.0, 0.07)
        mouth = [(-0.02, 0.000), (0.008, -0.004), (0.020, -0.011), (0.030, -0.020)]
        c, height = face(t, L, c, eye=eye, mouth=mouth, lips=lips, lip=0.0160, gape=0.0040, nostril=[(0.166, 0.092)], creases=(1.5, 1.8), deep=0.5)
        # its gill is a slit before the fin, set in soft skin; the shell ends round the root of the tail
        d_, at, _ = line_distance(s, h, path([(0.322, -0.062), (0.330, -0.090), (0.326, -0.120)], 24), 0.05)
        slit = np.exp(-(d_ / 0.0062) ** 2) * smooth(0.0, 0.2, at) * smooth(1.0, 0.8, at)
        soft = smooth(1.15, 0.8, np.hypot((s - 0.334) / 0.026, (h + 0.092) / 0.042))
        c = mix(c, rgb("#2a2430") if male else rgb("#3a3334"), 0.55 * soft)
        c = mix(c, ink * 0.5, 0.85 * slit)
        rim = np.exp(-((s - 0.882) / 0.006) ** 2)
        c = c * (1.0 - 0.45 * rim)[..., None]
        height = height * 0.5 + 0.00012 * grain - 0.00005 * seam - 0.0010 * slit + 0.0007 * smooth(0.892, 0.876, s) * smooth(0.06, 0.09, s)
        return Skin(c, height, rough=0.44)

    f.body(skin, carve=f.carve)
    clear, ray = (rgb("#7f8bb0"), rgb("#33437c")) if male else (rgb("#8c7a6c"), rgb("#4a372c"))
    root = azure * 0.7 if male else ink

    def fan(n, seed, thin=0.95):
        def paint(t):
            k = fin_skin(t, n, clear, ray, root, L=L, thin=thin, seed=seed, split=0.40, fray=0.04)
            k.color = mix(k.color, root, 0.92 * smooth(0.26, 0.10, t.r))
            return k
        return paint

    f.fin("dorsal", [[0, 0.732, 0.172], [0.5, 0.778, 0.144], [1, 0.822, 0.112]],
          [[0, 0.775, 0.330], [0.15, 0.822, 0.322], [0.40, 0.886, 0.280], [0.65, 0.930, 0.224], [0.85, 0.946, 0.168], [1, 0.930, 0.112]], fan(9, 2), (210, 190), nr=5, flutter=1.0, beat=0.9)
    f.fin("anal", [[0, 0.770, -0.122], [0.5, 0.814, -0.090], [1, 0.852, -0.052]],
          [[0, 0.768, -0.232], [0.2, 0.805, -0.242], [0.45, 0.866, -0.218], [0.70, 0.918, -0.160], [0.88, 0.938, -0.105], [1, 0.930, -0.062]], fan(9, 3), (200, 190), nr=5, flutter=1.0, beat=0.9)

    def tail(t):
        k = fin_skin(t, 10, clear, ray, root, L=L, thin=0.80, split=0.42, seed=4, fray=0.05, cut=0.02)
        line = np.abs(t.q * 10.0 - np.round(t.q * 10.0))
        arm = smooth(0.46, 0.26, line + 0.42 * smooth(0.45, 0.95, t.r))
        k.color = mix(k.color, root * 1.1, 0.92 * arm * smooth(0.95, 0.60, t.r))
        d, _, who, _, _ = cells(t.q * 10.0 + 0.5, t.r * 6.0, 16, 0.15)
        k.color = mix(k.color, gold if male else cream, 0.94 * smooth(0.26, 0.14, d) * smooth(0.62, 0.50, t.r) * (who > 0.35))
        k.color = mix(k.color, rgb("#c9cfe2") if male else rgb("#b9a98f"), 0.40 * smooth(0.80, 0.99, t.r))
        k.thin = k.thin * (1.0 - 0.7 * arm * smooth(0.95, 0.60, t.r))
        return k

    f.fin("tail", [[0, 0.985, -0.024], [0.5, 1.0, 0.025], [1, 0.985, 0.074]],
          [[0, 1.140, -0.168], [0.08, 1.182, -0.172], [0.22, 1.232, -0.134], [0.38, 1.262, -0.062], [0.5, 1.270, 0.018], [0.62, 1.266, 0.086], [0.80, 1.236, 0.158], [0.92, 1.184, 0.196], [1, 1.140, 0.190]],
          tail, (270, 300), nr=5, ripple=0.002, flutter=0.30, columns=15)
    f.paired_fin("pectoral", 0.348, -0.128, (0.026, -0.052), [[0, 0.165, 0.70], [0.3, 0.180, 0.18], [0.65, 0.176, -0.42], [1, 0.150, -0.95]], fan(10, 6), (180, 200), open_=0.95, tilt=0.12, flutter=1.0, row=True)
    if male:
        f.eye(*eye, lambda t: eye_skin(t, rgb("#6a5230"), rgb("#3a2f3c"), pupil=0.55, skin=gold * 0.8, glow=rgb("#e3b43a"), rim=gold, dark_top=0.25, notch=0.04, silver=0.2), bulge=0.36, px=150)
    else:
        f.eye(*eye, lambda t: eye_skin(t, rgb("#2b2a30"), rgb("#17161c"), pupil=0.60, skin=ink * 1.4, glow=rgb("#7c7a6a"), rim=rgb("#59606e"), dark_top=0.25, notch=0.04, silver=0.2), bulge=0.36, px=150)
    f.save()


def boxfish():
    _boxfish("boxfish", False)


def boxfish_male():
    _boxfish("boxfish_male", True)


# ---------------------------------------------------- spot-fin porcupinefish ---

def porcupinefish():
    """Spot-fin porcupinefish (Diodon hystrix), ~50 cm: a broad blunt head with great eyes and a
    white beak that sticks out below, sandy and dotted with black down to the ends of its fins,
    white under it. Its spines, as long as its eye is wide, lie flat until it fills with water."""
    eye = (0.120, 0.044, 0.0330)
    f = Fish("porcupinefish", 0.420,
             top=[[0, 0.004], [0.006, 0.010], [0.017, 0.019], [0.033, 0.041], [0.050, 0.071], [0.078, 0.104], [0.10, 0.125], [0.134, 0.147], [0.179, 0.165], [0.246, 0.176], [0.335, 0.181], [0.413, 0.180],
                  [0.49, 0.170], [0.58, 0.151], [0.67, 0.125], [0.742, 0.099], [0.804, 0.073], [0.87, 0.057], [0.9375, 0.047], [1.0, 0.040]],
             bottom=[[0, -0.010], [0.006, -0.026], [0.017, -0.045], [0.033, -0.060], [0.050, -0.072], [0.10, -0.090], [0.167, -0.096], [0.246, -0.098], [0.324, -0.099], [0.402, -0.098], [0.49, -0.093],
                     [0.60, -0.083], [0.692, -0.071], [0.742, -0.066], [0.80, -0.059], [0.87, -0.052], [0.9375, -0.046], [1.0, -0.043]],
             wide=[[0, 0.014], [0.006, 0.030], [0.017, 0.048], [0.035, 0.072], [0.06, 0.099], [0.10, 0.127], [0.16, 0.149], [0.24, 0.157], [0.34, 0.154], [0.46, 0.136], [0.58, 0.108], [0.70, 0.075],
                   [0.80, 0.050], [0.90, 0.034], [1.0, 0.025]],
             full=(2.15, 2.35), px=(1300, 760), half=15, head=1.4, tex=(1408, 1280))
    L = f.L
    sand, olive, white, ink = rgb("#c2ad8a"), rgb("#7f7354"), rgb("#e4e1d8"), rgb("#17130f")

    def spots(t):
        """Black spots, smaller than its pupil: smaller down the flank, none on the belly."""
        d, who, up = dotted(t, L, [[0.0, 0.034], [0.10, 0.038], [0.30, 0.044], [0.60, 0.043], [0.85, 0.040], [1.0, 0.036]], 83, 0.75, 0.04)
        up = t.h + up - np.asarray(f.bottom(t.s))                                  # how high over the belly its middle lies
        r = (0.185 + 0.085 * (who - 0.5)) * smooth(0.030, 0.085, up)
        return smooth(r + 0.050, r - 0.040, d) * smooth(0.02, 0.06, r) * (who > 0.08)

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 33, 6.0)
        grain = fbm(t.x / 0.0022, t.g / 0.0022, 0.0, 85, 3) - 0.5
        low = np.asarray(f.bottom(s))
        up = smooth(0.020, 0.105, h - low + 0.020 * (cloud - 0.5))                # 0 the white belly .. 1 the flank
        c = mix(sand, olive, np.clip(0.75 * smooth(0.03, 0.17, h) + 0.9 * (hue(t) - 0.5), 0, 0.9))
        c = mix(c, rgb("#d9c7a8"), 0.45 * smooth(0.50, 0.80, cloud) * smooth(0.12, 0.02, h))
        c = mix(white * (0.94 + 0.08 * cloud)[..., None], c, up)
        # shadows of the back that cross behind the eye and over the shoulders, very faint
        for at, w in ((0.175, 0.022), (0.40, 0.034), (0.66, 0.040)):
            c = mix(c, olive * 0.72, 0.38 * smooth(w * 1.6, w * 0.3, np.abs(s + 0.10 * (h - 0.10) - at) + 0.03 * (cloud - 0.5)) * smooth(0.06, 0.14, h))
        c = mix(c, ink, 0.92 * spots(t))
        # the skin wrinkles about the mouth and the throat
        fold = np.sin(s * 130.0 + 8.0 * fbm(s * 12.0, h * 12.0, 0.0, 89, 3) + 36.0 * h * np.sign(h)) * smooth(0.10, 0.03, s)
        pleat = np.sin(t.g / L * 330.0 + 5.0 * fbm(s * 8.0, t.g / L * 30.0, 0.0, 90, 2)) * smooth(0.055, 0.02, h - low) * smooth(0.12, 0.22, s) * smooth(0.75, 0.62, s)
        c = c * (1.0 + 0.10 * pleat)[..., None]
        c = shaded(t, c, 0.86, 1.02, 0.09)
        mouth = [(-0.02, -0.002), (0.014, -0.008), (0.030, -0.020), (0.040, -0.034)]
        c, height = face(t, L, c, eye=eye, mouth=mouth, lips=rgb("#b7a58c"), lip=0.0130, gape=0.0050, nostril=[(0.066, 0.072)], creases=(1.5, 1.85), deep=0.6)
        d, at, side = line_distance(s, h, path(mouth, 30), 0.05)
        beak = smooth(0.0105, 0.0080, d) * smooth(0.95, 0.70, at)                  # one plate above, one below
        c = mix(c, rgb("#e6e2d6") * (0.88 + 0.16 * cloud)[..., None], 0.96 * beak)
        c = mix(c, rgb("#1a1512"), 0.9 * np.exp(-(d / 0.0014) ** 2) * smooth(0.99, 0.85, at))
        # the gill is a slit before the fin
        d, at, _ = line_distance(s, h, path([(0.352, 0.070), (0.366, 0.020), (0.356, -0.034)], 24), 0.05)
        slit = np.exp(-(d / 0.0055) ** 2) * smooth(0.0, 0.2, at) * smooth(1.0, 0.8, at)
        c = mix(c, rgb("#6a4438"), 0.80 * slit)
        height = height * 0.7 + 0.00055 * grain + 0.00030 * fold + 0.00040 * pleat - 0.0026 * slit + 0.0016 * beak
        return Skin(c, height, rough=0.52 - 0.14 * beak)

    f.body(skin)

    def fan(n, seed, thin=0.8, much=1.0):
        def paint(t):
            k = fin_skin(t, n, rgb("#a9a482"), rgb("#6f6a4c"), sand * 0.95, L=L * 0.7, thin=thin, seed=seed, split=0.35, fray=0.05)
            d, _, who, _, _ = cells(t.q * 7.5 + 0.3, t.r * 5.5, seed + 90, 0.70)
            k.color = mix(k.color, ink, 0.88 * much * smooth(0.27, 0.19, d) * smooth(0.99, 0.86, t.r) * (who > 0.12))
            k.color = mix(k.color, rgb("#c9c79a"), 0.45 * smooth(0.90, 0.99, t.r))
            return k
        return paint

    f.fin("dorsal", [[0, 0.728, 0.100], [0.5, 0.776, 0.080], [1, 0.822, 0.062]],
          [[0, 0.768, 0.164], [0.18, 0.806, 0.174], [0.42, 0.856, 0.166], [0.68, 0.896, 0.136], [0.88, 0.906, 0.096], [1, 0.888, 0.066]], fan(14, 2), (220, 180), nr=5, flutter=1.0, beat=0.9)
    f.fin("anal", [[0, 0.732, -0.062], [0.5, 0.782, -0.056], [1, 0.828, -0.050]],
          [[0, 0.752, -0.130], [0.18, 0.788, -0.166], [0.42, 0.836, -0.169], [0.68, 0.876, -0.146], [0.88, 0.892, -0.104], [1, 0.880, -0.066]], fan(14, 3), (220, 180), nr=5, flutter=1.0, beat=0.9)
    f.fin("tail", [[0, 0.985, -0.040], [0.5, 1.0, -0.002], [1, 0.985, 0.037]],
          [[0, 1.090, -0.094], [0.10, 1.134, -0.108], [0.26, 1.180, -0.090], [0.5, 1.212, -0.004], [0.74, 1.180, 0.084], [0.90, 1.134, 0.100], [1, 1.090, 0.088]], fan(10, 4), (270, 270), nr=5, ripple=0.002, flutter=0.30)
    f.paired_fin("pectoral", 0.408, 0.012, (0.010, -0.118), [[0, 0.128, 0.72], [0.3, 0.150, 0.34], [0.7, 0.146, -0.14], [1, 0.108, -0.56]], fan(23, 6, 0.75), (230, 260), open_=0.75, tilt=0.10, flutter=1.0, row=True)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#6d6a52"), rgb("#34332c"), pupil=0.60, skin=rgb("#5c5442"), glow=rgb("#c9c39a"), rim=rgb("#5a7688"), dark_top=0.35, notch=0.03, silver=0.35), bulge=0.34, px=160)
    quills(f)
    f.save()


def quills(f):
    """The spines of a porcupinefish, in rows over all of it but the face and the root of the
    tail: thin blades that lie back along the skin. Their normals are those of the skin they
    stand on, and UV2 says how far each corner is from it: that is all that
    shaders/porcupine.gdshader needs to put them upright."""
    L = f.L
    skin = f.model.patches[0][0]                    # the body: a grid of points with their normals
    s, P, N = skin.maps["s"][:, 0], skin.P, skin.N
    rng = np.random.default_rng(7)
    root, normal, long = [], [], []
    at, row = 0.115, 0
    while at < 0.90:
        i = np.interp(at, s, np.arange(len(s)))
        a, k = int(i), i - int(i)
        ring, nr = P[a] * (1 - k) + P[a + 1] * k, unit(N[a] * (1 - k) + N[a + 1] * k)
        way = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(ring, axis=0), axis=1))]) / L
        gap = np.interp(at, [0.1, 0.3, 0.6, 0.9], [0.036, 0.044, 0.042, 0.036])
        n = max(int(way[-1] / gap), 3)
        for j in range(n + 1):
            u = (j + (0.5 if row % 2 else 0.0)) / n * way[-1] + rng.normal(0.0, 0.004)
            if u < 0.0 or u > way[-1]:
                continue
            p = np.array([np.interp(u, way, ring[:, c]) for c in range(3)])
            m = unit(np.array([np.interp(u, way, nr[:, c]) for c in range(3)]))
            high = u / way[-1]                      # 0 under the belly .. 1 on the back
            here = f.centre - p[1] / L
            if np.hypot(here - 0.120, p[2] / L - 0.044) < 0.062 or (abs(here - 0.375) < 0.035 and abs(p[2] / L - 0.01) < 0.085) or (here < 0.17 and high < 0.62 and high > 0.25):
                continue                            # not on the eye, the gill, nor the cheek
            p[1] += rng.normal(0.0, 0.004) * L
            size = np.interp(high, [0.0, 0.25, 0.50, 1.0], [0.032, 0.040, 0.066, 0.086]) * np.interp(at, [0.115, 0.22, 0.36, 0.70, 0.90], [0.55, 0.85, 1.0, 0.80, 0.42])
            root.append(p)
            normal.append(m)
            long.append(size * rng.uniform(0.82, 1.15) * L)
        at += gap * 0.92
        row += 1
    root, normal, long = np.array(root), np.array(normal), np.array(long)
    back = np.array([0.0, -1.0, 0.0])
    flat = unit(back - normal * normal[:, 1:2] * -1.0 + normal * 0.12)            # as in the shader: lying() of each
    across = unit(np.cross(normal, flat))
    w = np.minimum(0.0042 * L, long * 0.10)[:, None]
    count = len(root)
    corners = np.stack([root + across * w - normal * 0.0008, root - across * w - normal * 0.0008, root + normal * w * 0.75 + back * w * 1.1, root + flat * long[:, None]], axis=1)      # (count, 4, 3)
    tip = np.zeros((count, 4))
    tip[:, 3] = long

    def paint(t):
        c = mix(rgb("#7d7253"), rgb("#e3dabb"), smooth(0.0, 0.45, t.U))
        c = mix(c, rgb("#c9b586"), 0.5 * smooth(0.75, 1.0, t.U))
        return Skin(c, 0.0, rough=0.42)

    flat_ = np.zeros((2, 2, 3))
    flat_[1, :, 1], flat_[:, 1, 2] = -0.01, 0.01
    n_ = np.zeros((2, 2, 3))
    n_[..., 0] = 1.0
    patch = Patch("quill", flat_, (64, 32), N=n_)
    f.model.paint(patch, paint)
    for side in (1.0, -1.0):
        mirror = np.array([side, 1.0, 1.0])
        U = np.broadcast_to(np.array([0.05, 0.05, 0.10, 0.96]), (count, 4))
        V = np.broadcast_to(np.array([0.2, 0.8, 0.5, 0.5]), (count, 4))
        idx = f.model._vertices(corners * mirror, np.repeat(normal[:, None], 4, axis=1) * mirror, patch, U, V, tip, np.full((count, 4), 3.0))
        for a, b, c in ((0, 2, 3), (2, 1, 3), (1, 0, 3)):
            f.model.tri.append(np.column_stack([idx[:, a], idx[:, b], idx[:, c]]))
    print("  %s: %d spines" % (f.name, 2 * count))


SPECIES = {"barberfish": barberfish, "rainbow_wrasse": rainbow_wrasse, "rainbow_wrasse_male": rainbow_wrasse_male, "hawkfish": hawkfish, "boxfish": boxfish, "boxfish_male": boxfish_male,
           "porcupinefish": porcupinefish}
