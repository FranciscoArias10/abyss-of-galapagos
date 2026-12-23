"""More bony fishes for make_fauna.py, the ones a diver meets first over the lava of the islands:
the sergeant major, the giant damselfish, the Mexican hogfish (female and male), the guineafowl
puffer (black and golden) and the trumpetfish (grey and yellow).

Built with the kit of fauna_fish.py (Fish), from outlines measured on photographs.
"""
import math

import numpy as np

from fauna_common import (Skin, cells, curve, fbm, line_distance, mix, noise, path, rgb, smooth)
from fauna_fish import (Fish, eye_skin, face, fin_skin, forked_tail, hue, nape, scaly, shaded, shingle, silver_side)

TAU = math.tau


def band(t, line, ragged=0.0, seed=51):
    """How far inside a band that crosses the body a texel lies (1 in it, 0 out): line rows are
    [h, s of its middle, half its width], from the belly up."""
    tab = np.asarray(line, float)
    mid, half = np.interp(t.h, tab[:, 0], tab[:, 1]), np.interp(t.h, tab[:, 0], tab[:, 2])
    off = ragged * (fbm(t.s * 55.0, t.h * 55.0, 0.0, seed, 2) - 0.5)
    return smooth(half + 0.0045, half - 0.0045, np.abs(t.s - mid) + off)


# --------------------------------------------------------------- sergeant major ---

def sergeant():
    """Panamic sergeant major (Abudefduf troschelii), ~20 cm: a deep silver-lilac body crossed by
    five black bars, yellow between them over the back, a golden ring in its eye."""
    eye = (0.150, 0.030, 0.0455)
    f = Fish("sergeant", 0.155,
             top=[[0, 0.004], [0.012, 0.018], [0.030, 0.036], [0.055, 0.061], [0.10, 0.106], [0.15, 0.160], [0.20, 0.210], [0.25, 0.250], [0.30, 0.281], [0.36, 0.305],
                  [0.43, 0.316], [0.51, 0.310], [0.60, 0.282], [0.70, 0.234], [0.79, 0.180], [0.86, 0.133], [0.91, 0.099], [0.95, 0.082], [1.0, 0.077]],
             bottom=[[0, -0.022], [0.012, -0.040], [0.05, -0.071], [0.10, -0.119], [0.15, -0.164], [0.20, -0.200], [0.25, -0.232], [0.30, -0.255], [0.36, -0.270],
                     [0.43, -0.275], [0.52, -0.272], [0.62, -0.257], [0.71, -0.232], [0.79, -0.190], [0.85, -0.142], [0.90, -0.105], [0.95, -0.088], [1.0, -0.085]],
             wide=[[0, 0.008], [0.015, 0.020], [0.05, 0.040], [0.12, 0.064], [0.22, 0.084], [0.35, 0.091], [0.50, 0.083], [0.68, 0.057], [0.83, 0.033], [0.94, 0.021], [1.0, 0.017]],
             full=(1.65, 1.8), px=(1000, 540), head=1.5, tex=(1024, 1024))
    L = f.L
    lilac, pearl, grey, ink = rgb("#aaa5b8"), rgb("#cfcad6"), rgb("#76757f"), rgb("#101119")
    gold, amber, navy = rgb("#dfae1b"), rgb("#c78a14"), rgb("#27346b")
    bars = [[[-0.10, 0.348, 0.018], [-0.03, 0.357, 0.022], [0.10, 0.352, 0.024], [0.22, 0.334, 0.024], [0.32, 0.318, 0.020]],
            [[-0.23, 0.505, 0.012], [-0.12, 0.505, 0.022], [0.02, 0.503, 0.026], [0.15, 0.484, 0.031], [0.26, 0.458, 0.035], [0.34, 0.440, 0.034]],
            [[-0.22, 0.655, 0.011], [-0.12, 0.666, 0.021], [0.02, 0.680, 0.026], [0.15, 0.672, 0.032], [0.24, 0.655, 0.036], [0.32, 0.640, 0.036]],
            [[-0.14, 0.796, 0.012], [-0.06, 0.806, 0.019], [0.03, 0.818, 0.022], [0.12, 0.818, 0.025], [0.20, 0.808, 0.027]],
            [[-0.09, 0.912, 0.010], [0.00, 0.918, 0.014], [0.08, 0.918, 0.016], [0.16, 0.912, 0.018]]]

    def skin(t):
        s, h = t.s, t.h
        body = nape(t, 0.17, 0.26, 0.05)
        edge, along, across, r1, r2, glint = silver_side(t, f, 21, 8, 0.86, bare=body)
        cloud = hue(t, 33, 6.0)
        c = mix(lilac, pearl, np.clip(0.30 + 0.75 * smooth(0.02, -0.16, h) + 0.7 * (hue(t) - 0.5), 0, 1))
        c = mix(c, rgb("#93a3c0"), 0.30 * smooth(0.45, 0.75, hue(t, 35, 4.0)) * smooth(0.12, 0.02, h))
        # yellow over the back, scale by scale down the flank, between the first bar and the tail
        low = 0.085 + 0.045 * np.sin(s * 9.0 + 0.6) + 0.055 * (r1 - 0.5) + 0.05 * (hue(t, 36, 5.0) - 0.5)
        sun = smooth(low - 0.060, low + 0.055, h) * smooth(0.300, 0.375, s + 0.10 * (h - 0.15)) * smooth(0.945, 0.880, s)
        sun = np.maximum(sun, 0.55 * smooth(0.15, 0.22, h) * smooth(0.225, 0.27, s) * smooth(0.330, 0.310, s))
        c = mix(c, mix(gold, amber, np.clip(0.9 * hue(t, 38, 6.0) - 0.15 + 0.5 * smooth(0.20, 0.30, h), 0, 1)), 0.94 * sun)
        # the head: smoke over the brow, mother-of-pearl on the cheek
        face_ = mix(mix(lilac, pearl, smooth(0.0, -0.12, h) * 0.7), grey, 0.75 * smooth(0.01, 0.13, h - 0.25 * (s - 0.10)))
        face_ = mix(face_, rgb("#8d93bb"), 0.35 * smooth(0.40, 0.75, cloud) * smooth(0.07, 0.0, h))
        face_ = mix(face_, rgb("#6b6258"), 0.45 * smooth(0.45, 0.70, fbm(s * 30.0, h * 22.0, 0.0, 77, 4)) * smooth(-0.02, 0.06, h))
        face_ = mix(face_, rgb("#a98f9c"), 0.45 * smooth(0.075, 0.015, s) * smooth(0.02, -0.02, h))
        c = mix(face_ * (0.88 + 0.24 * cloud)[..., None], c, body)
        c = c * (0.90 + 0.18 * r1 * body - 0.17 * smooth(0.60, 0.95, edge) * body)[..., None]
        # the bars run along the rims of the scales, never ruled
        dye = np.zeros_like(s)
        for k, line in enumerate(bars):
            b = band(t, line, 0.008 + 0.010 * body, 51 + k)
            low_, high_ = line[0][0], 0.40
            b = b * smooth(low_ - 0.015, low_ + 0.060, h + 0.05 * (r1 - 0.5)) * smooth(high_, high_ - 0.02, h)
            dye = np.maximum(dye, b * ([0.93, 0.97, 0.97, 0.96, 0.90][k]))
        root = band(t, [[-0.06, 0.982, 0.006], [0.03, 0.985, 0.009], [0.08, 0.985, 0.011]], 0.012, 60) * smooth(-0.05, 0.01, h)
        dye = np.maximum(dye, 0.62 * root)
        # each scale of a bar keeps a paler heart
        ink_ = mix(ink, navy * 0.75, np.clip(0.50 * smooth(0.55, 0.15, edge) * (0.4 + 0.6 * r2), 0, 1))
        c = mix(c, ink_, dye * (1.0 - 0.12 * smooth(0.5, 0.1, edge) * body))
        # the black patch in the armpit of the pectoral fin
        c = mix(c, ink * 0.8, smooth(1.10, 0.75, np.hypot((s - 0.342) / 0.017, (h + 0.062) / 0.022)))
        c = mix(c, grey * 1.05, 0.55 * smooth(0.965, 1.0, s))
        c = mix(c, navy, 0.65 * smooth(0.965, 0.995, t.t) * smooth(0.28, 0.36, s))              # blue along the ridge of the back
        c = shaded(t, c, 0.80, 1.03, 0.09)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, -0.002), (0.012, -0.014), (0.031, -0.030), (0.049, -0.049)], lips=rgb("#b19fae"), lip=0.0082, gape=0.0016,
                         lid=[(0.268, 0.105), (0.300, 0.050), (0.311, -0.010), (0.293, -0.075), (0.246, -0.135), (0.185, -0.172)],
                         pre=[(0.212, 0.050), (0.221, 0.000), (0.214, -0.048), (0.186, -0.092), (0.140, -0.118)], nostril=[(0.083, 0.058)], cheek=0.0230,
                         creases=(1.62, 1.95))
        height = height + shingle(edge, along, across, r1, r2, L * 0.022, 0.6) * body
        shine = mix(0.18 + 0.20 * cloud, 0.42 * glint + 0.05, body) * (1.0 - 0.85 * dye) * (1.0 - 0.75 * sun) * (1.0 - 0.6 * smooth(0.05, 0.15, h))
        return Skin(c, height, rough=0.40 + 0.08 * sun, silver=np.clip(shine, 0, 0.55))

    f.body(skin)
    dusk, bone = rgb("#6f7180"), rgb("#33343f")

    def dorsal(t):
        k = fin_skin(t, 26, dusk, bone, grey, spines=13, notch=0.30, L=L, thin=0.80, seed=2)
        # the colours of the back go on into the fin, under a blue hem
        at = 0.335 + 0.59 * t.q
        dark = np.zeros_like(at)
        for m, w in ((0.440, 0.034), (0.638, 0.036), (0.812, 0.030)):
            dark = np.maximum(dark, smooth(w + 0.012, w - 0.012, np.abs(at + 0.02 * t.r - m)))
        c = mix(k.color, mix(gold, amber, 0.5) * 0.9, 0.80 * smooth(0.80, 0.70, t.q) * smooth(0.95, 0.55, t.r))
        c = mix(c, ink, 0.88 * dark * smooth(1.0, 0.70, t.r) * smooth(0.86, 0.78, t.q))
        c = mix(c, navy, 0.80 * smooth(0.72, 0.90, t.r) * smooth(0.84, 0.74, t.q))
        c = mix(c, bone, 0.55 * smooth(0.78, 0.96, t.r) * smooth(0.74, 0.84, t.q))
        k.color = c
        return k

    f.back_fin("dorsal", 0.335, 0.925, [[0, 0.010, 0.012], [0.07, 0.026, 0.040], [0.30, 0.036, 0.052], [0.60, 0.042, 0.050], [0.74, 0.062, 0.060], [0.84, 0.150, 0.082], [0.90, 0.168, 0.074],
                                        [0.96, 0.100, 0.040], [1.0, 0.035, 0.014]], dorsal, (400, 100), ripple=0.003)

    def anal(t):
        k = fin_skin(t, 15, dusk, bone, lilac * 0.9, spines=2, notch=0.10, L=L, thin=0.75, seed=3)
        k.color = mix(k.color, navy * 0.8, 0.60 * smooth(0.70, 0.95, t.r))
        k.color = mix(k.color, amber, 0.35 * smooth(0.45, 0.20, t.r) * smooth(0.6, 0.9, t.q))
        return k

    f.back_fin("anal", 0.695, 0.900, [[0, 0.012, 0.012], [0.12, 0.050, 0.040], [0.35, 0.095, 0.048], [0.60, 0.130, 0.050], [0.82, 0.118, 0.058], [0.95, 0.070, 0.048], [1.0, 0.035, 0.022]],
               anal, (190, 90), below=True, ripple=0.003)

    def tail(t):
        k = fin_skin(t, 17, dusk * 1.10, bone, lilac * 0.85, L=L, thin=0.75, split=0.22, cut=0.015, seed=4)
        side = np.abs(t.q * 2.0 - 1.0)
        k.color = mix(k.color, ink * 1.4, 0.72 * smooth(0.80, 0.97, side))
        k.color = mix(k.color, rgb("#9c7f8d"), 0.25 * smooth(0.6, 0.1, t.r))
        return k

    forked_tail(f, 1.345, 0.172, 1.160, tail, root=(-0.081, 0.073), px=(250, 230))

    def pectoral(t):
        k = fin_skin(t, 17, rgb("#a7abbd"), rgb("#5b5d6d"), lilac, L=L, thin=1.0, seed=6)
        k.color = mix(k.color, ink * 1.3, 0.75 * smooth(0.16, 0.05, t.r) * smooth(0.45, 0.10, t.q))
        return k

    def pelvic(t):
        return fin_skin(t, 6, rgb("#a4a5b6"), rgb("#5d5f70"), lilac, L=L, thin=0.85, seed=8, fray=0.02)

    f.paired_fin("pectoral", 0.348, -0.062, (0.012, -0.056), [[0, 0.275, 0.52], [0.3, 0.255, 0.34], [0.65, 0.185, 0.04], [1, 0.095, -0.42]], pectoral, (140, 200), open_=0.50, tilt=0.12, row=True)
    f.paired_fin("pelvic", 0.370, -0.258, (0.040, -0.004), [[0, 0.265, -0.13], [0.3, 0.200, -0.17], [1, 0.075, -0.12]], pelvic, (70, 170), open_=0.14, tilt=0.1, flutter=0.35)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#a87f1c"), rgb("#77707f"), pupil=0.57, skin=grey * 0.70, glow=rgb("#e6cb6a"), rim=rgb("#a9a3b6"), dark_top=0.55, notch=0.06), px=150)
    f.save()


# ------------------------------------------------------------- giant damselfish ---

def damselfish():
    """Giant damselfish (Microspathodon dorsalis), ~30 cm: slate from end to end, a steep blunt
    head, violet dashes between the scales behind, long sickle fins with a pale blue hem."""
    eye = (0.079, 0.135, 0.0255)
    f = Fish("damselfish", 0.210,
             top=[[0, 0.050], [0.006, 0.083], [0.028, 0.129], [0.050, 0.180], [0.080, 0.240], [0.110, 0.288], [0.150, 0.334], [0.20, 0.364], [0.26, 0.381], [0.33, 0.388],
                  [0.41, 0.382], [0.50, 0.362], [0.60, 0.324], [0.70, 0.266], [0.78, 0.198], [0.84, 0.142], [0.89, 0.105], [0.94, 0.090], [1.0, 0.090]],
             bottom=[[0, 0.000], [0.008, -0.020], [0.040, -0.045], [0.080, -0.069], [0.15, -0.110], [0.22, -0.149], [0.28, -0.177], [0.35, -0.199], [0.43, -0.209], [0.55, -0.210],
                     [0.67, -0.197], [0.76, -0.166], [0.83, -0.125], [0.88, -0.101], [0.94, -0.092], [1.0, -0.094]],
             wide=[[0, 0.022], [0.010, 0.040], [0.04, 0.058], [0.10, 0.082], [0.20, 0.104], [0.32, 0.112], [0.48, 0.102], [0.66, 0.072], [0.82, 0.041], [0.93, 0.026], [1.0, 0.021]],
             full=(1.75, 1.95), px=(1150, 640), head=1.5, tex=(1408, 1152))
    L = f.L
    slate, steel, coal = rgb("#434a5b"), rgb("#646c7e"), rgb("#1d1f2a")
    violet, hem, plum = rgb("#28245e"), rgb("#9cc3ea"), rgb("#443f4f")

    def skin(t):
        s, h = t.s, t.h
        body = nape(t, 0.20, 0.27, 0.0)
        edge, along, across, r1, r2 = scaly(t, f, 19, 0.80, cover=1.28, seed=12, bare=body)
        cloud = hue(t, 33, 6.0)
        c = mix(slate, plum, np.clip(1.3 * hue(t) - 0.25, 0, 0.85))
        # every scale paler in its middle, dark where the next one covers it
        c = mix(c, steel, 0.50 * smooth(0.75, 0.20, np.hypot(across, along * 0.9 - 0.15)) * body * (0.55 + 0.6 * r1))
        c = mix(c, coal, 0.46 * smooth(0.70, 0.98, edge) * body)
        far = smooth(0.42, 0.80, s + 0.22 * (r2 - 0.5)) * smooth(-0.21, -0.10, h) * smooth(0.985, 0.93, s)
        dash = smooth(-0.15, -0.45, along) * smooth(0.90, 0.55, np.abs(across)) * (r1 > 0.30)
        c = mix(c, violet, 0.92 * far * dash)
        # the head: small scales in wavy rows, a little browner
        c = mix(c, mix(slate * 0.86, plum, 0.35 + 0.4 * cloud), 1.0 - body)
        rows = np.sin((s * 0.80 - h * 0.62) * 210.0 + 5.0 * fbm(s * 22.0, h * 22.0, 0.0, 61, 3))
        c = c * (1.0 + 0.10 * rows * (1.0 - body) * smooth(0.03, 0.07, s))[..., None]
        c = shaded(t, c, 0.82, 1.04, 0.11)
        c = mix(c, rgb("#5d6b86"), 0.30 * (1.0 - body) * smooth(0.45, 0.8, cloud))
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, 0.018), (0.010, 0.010), (0.026, -0.003), (0.043, -0.022)], lips=rgb("#6f7688"), lip=0.0100, gape=0.0017,
                         lid=[(0.204, 0.150), (0.228, 0.085), (0.234, 0.020), (0.222, -0.045), (0.186, -0.105), (0.13, -0.098)],
                         pre=[(0.140, 0.090), (0.147, 0.035), (0.142, -0.015), (0.122, -0.060), (0.085, -0.066)], nostril=[(0.036, 0.098)], cheek=0.0165, creases=(1.8, 2.5), deep=1.15)
        # the pale lower lip that shows when it opens its mouth to scrape
        low = smooth(1.0, 0.55, np.hypot((s - 0.017) / 0.021, (h + 0.013) / 0.0115))
        c = mix(c, rgb("#c4ccd6"), 0.85 * low)
        height = height + shingle(edge, along, across, r1, r2, L * 0.024, 0.6) * body + 0.00022 * rows * (1.0 - body) * smooth(0.03, 0.07, s)
        return Skin(c, height, rough=0.50, silver=0.05 * body)

    f.body(skin)

    def edged(n, spines, seed, notch=0.05, first=False, thin=0.45):
        """A dark fin with its scales far out on it and a pale blue hem on its leading edge."""
        def paint(t):
            k = fin_skin(t, n, slate * 0.72, coal, slate * 0.95, spines=spines, notch=notch, L=L, thin=thin, seed=seed, split=0.5)
            c = mix(k.color, slate, 0.55 * smooth(0.55, 0.10, t.r))
            c = mix(c, hem, 0.85 * smooth(0.940, 0.985, t.r))
            if first:
                c = mix(c, hem, 0.80 * smooth(0.055, 0.015, t.q) * smooth(0.25, 0.6, t.r))
            k.color = c
            return k
        return paint

    f.back_fin("dorsal", 0.235, 0.862, [[0, 0.008, 0.008], [0.10, 0.018, 0.028], [0.35, 0.028, 0.040], [0.58, 0.050, 0.056], [0.70, 0.110, 0.100], [0.78, 0.215, 0.150], [0.845, 0.290, 0.170],
                                        [0.90, 0.190, 0.090], [0.955, 0.075, 0.030], [1.0, 0.025, 0.012]], edged(26, 12, 2), (520, 150), ripple=0.004)
    f.back_fin("anal", 0.690, 0.880, [[0, 0.020, 0.014], [0.18, 0.090, 0.040], [0.40, 0.210, 0.078], [0.58, 0.315, 0.098], [0.74, 0.200, 0.052], [0.90, 0.080, 0.026], [1.0, 0.030, 0.014]],
               edged(16, 2, 3), (260, 130), below=True, ripple=0.004)

    def tail(t):
        k = fin_skin(t, 17, slate * 0.75, coal, slate * 0.95, L=L, thin=0.45, split=0.25, cut=0.010, seed=4)
        side = np.abs(t.q * 2.0 - 1.0)
        k.color = mix(k.color, hem, 0.85 * smooth(0.952, 0.985, side) * smooth(0.10, 0.35, t.r))
        k.color = mix(k.color, hem, 0.55 * smooth(0.955, 0.990, t.r) * smooth(0.95, 0.7, side))
        k.color = mix(k.color, violet, 0.55 * smooth(0.40, 0.25, cells(t.q * 11.0, t.r * 9.0, 5, 0.5)[0]) * smooth(0.40, 0.10, t.r))
        return k

    f.fin("tail", [[0, 0.985, -0.090], [0.5, 1.0, -0.002], [1, 0.985, 0.086]],
          [[0, 1.440, -0.215], [0.05, 1.395, -0.186], [0.14, 1.300, -0.142], [0.28, 1.185, -0.084], [0.5, 1.130, -0.002], [0.72, 1.185, 0.080], [0.86, 1.300, 0.140], [0.95, 1.395, 0.188], [1, 1.440, 0.218]],
          tail, (300, 330), nr=6, ripple=0.004, flutter=0.35, columns=17)

    def pectoral(t):
        k = fin_skin(t, 18, slate * 0.68, coal, slate, L=L, thin=0.55, seed=6, fray=0.05)
        k.color = mix(k.color, hem, 0.75 * smooth(0.935, 0.985, t.r) + 0.55 * smooth(0.06, 0.02, t.q) * smooth(0.2, 0.5, t.r) * (t.r < 0.93))
        return k

    f.paired_fin("pectoral", 0.272, -0.072, (0.014, -0.085), [[0, 0.225, 0.62], [0.25, 0.250, 0.38], [0.6, 0.215, 0.02], [1, 0.120, -0.50]], pectoral, (210, 220), open_=0.62, tilt=0.14, row=True)
    f.paired_fin("pelvic", 0.335, -0.190, (0.045, -0.006), [[0, 0.315, -0.34], [0.22, 0.250, -0.31], [1, 0.080, -0.15]], edged(6, 0, 8, first=True), (100, 220), open_=0.16, tilt=0.1, flutter=0.35)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#191c29"), rgb("#262a3a"), pupil=0.60, skin=slate * 0.65, glow=rgb("#4a5068"), rim=rgb("#3d4458"), dark_top=0.35, silver=0.12), bulge=0.24, px=140)
    f.save()


# ------------------------------------------------------------- Mexican hogfish ---

def hogfish():
    """Mexican hogfish (Bodianus diplotaenia), a female, ~35 cm: cream scales netted in brown, two
    broken rows of dark blotches, rose below, yellow tail, a pointed snout and a red eye."""
    eye = (0.108, 0.020, 0.0225)
    f = Fish("hogfish", 0.290,
             top=[[0, 0.004], [0.010, 0.015], [0.030, 0.029], [0.070, 0.054], [0.110, 0.077], [0.16, 0.101], [0.21, 0.122], [0.27, 0.139], [0.34, 0.149], [0.43, 0.151],
                  [0.54, 0.145], [0.65, 0.136], [0.76, 0.123], [0.84, 0.103], [0.90, 0.085], [0.95, 0.079], [1.0, 0.081]],
             bottom=[[0, -0.012], [0.010, -0.027], [0.030, -0.044], [0.070, -0.072], [0.120, -0.106], [0.18, -0.142], [0.25, -0.176], [0.32, -0.200], [0.41, -0.213], [0.52, -0.213],
                     [0.63, -0.202], [0.73, -0.178], [0.81, -0.142], [0.87, -0.110], [0.93, -0.090], [1.0, -0.086]],
             wide=[[0, 0.008], [0.012, 0.018], [0.04, 0.032], [0.10, 0.051], [0.18, 0.066], [0.30, 0.076], [0.46, 0.074], [0.62, 0.060], [0.78, 0.040], [0.90, 0.026], [1.0, 0.020]],
             full=(1.95, 2.05), px=(1300, 560), head=1.7, tex=(1536, 1024))
    L = f.L
    cream, bark, rose, wine = rgb("#e0cbb0"), rgb("#6a4a3a"), rgb("#c8767a"), rgb("#7c2f38")
    dark, yellow, lemon = rgb("#231817"), rgb("#dca914"), rgb("#efc32a")
    rows = [([[0.140, 0.034], [0.215, 0.054], [0.300, 0.080], [0.400, 0.079], [0.500, 0.070], [0.600, 0.062], [0.700, 0.058], [0.800, 0.053], [0.905, 0.048], [0.985, 0.042]], 0.0195, 0.0),
            ([[0.140, 0.002], [0.200, -0.010], [0.280, -0.020], [0.380, -0.027], [0.500, -0.040], [0.600, -0.043], [0.700, -0.042], [0.800, -0.036], [0.900, -0.024], [0.985, -0.018]], 0.0185, 2.1)]

    def skin(t):
        s, h = t.s, t.h
        body = nape(t, 0.205, 0.275, 0.05)
        edge, along, across, r1, r2 = scaly(t, f, 15, 0.86, cover=1.30, seed=21, bare=body)
        cloud = hue(t, 33, 6.0)
        up = smooth(0.02, 0.13, h + 0.02 * (cloud - 0.5))
        down = smooth(-0.06, -0.17, h + 0.03 * (cloud - 0.5))
        heart = mix(cream, rose, np.clip(0.50 * down + 0.25 * hue(t) - 0.05, 0, 1))
        heart = mix(heart, rgb("#b9a98f"), 0.45 * up)
        net = mix(mix(bark, wine, np.clip(0.15 + 0.75 * down, 0, 1)), dark, 0.45 * up)
        # toward the tail everything turns yellow
        gold = smooth(0.70, 0.93, s + 0.10 * (r1 - 0.5) * body + 0.05 * (cloud - 0.5) - 0.12 * np.maximum(h, 0.0))
        heart, net = mix(heart, lemon, 0.85 * gold), mix(net, rgb("#8f6a14"), 0.70 * gold)
        k = smooth(0.56, 0.90, edge + 0.10 * (r2 - 0.5))
        c = mix(heart * (0.86 + 0.24 * r1)[..., None], net, 0.80 * k)
        # the two rows of blotches, each a few scales long
        for pts, w, start in rows:
            d, at, _ = line_distance(s, h, path(pts, 40), 0.08)
            beat = np.sin(at * 44.0 + start + 2.2 * np.sin(at * 13.0 + start) + 1.4 * (noise(at * 9.0, 0.0, 0.0, 75) - 0.5))
            w_ = w * (0.86 + 0.75 * (r1 - 0.5)) * (0.55 + 0.45 * smooth(-0.8, 0.6, beat))
            on = smooth(w_ * 1.12, w_ * 0.88, d + 0.018 * (r2 - 0.5) + 0.006 * (cloud - 0.5)) * smooth(-0.80, -0.45, beat + 1.1 * (r2 - 0.5)) * smooth(0.0, 0.03, at)
            on = on * smooth(0.50, 0.66, w_ / w) * mix(1.0, smooth(0.35, 0.55, fbm(s * 40.0, h * 60.0, 0.0, 71, 3)), (1.0 - body) * 0.8)
            c = mix(c, dark * (0.85 + 0.5 * r1)[..., None], 0.93 * on)
        # the head: rose under, cream over, scribbled with brown lines that run back from the snout
        ground = mix(mix(cream, rose, 0.40 + 0.50 * smooth(-0.02, -0.09, h + 0.1 * s)), rgb("#6f5d4c"), 0.80 * smooth(0.014, 0.060, h - 0.42 * (s - 0.05) + 0.015 * (cloud - 0.5)))
        wx, wy = s * 1.0 + 0.55 * h, h - 0.42 * s
        # threads that run back from the snout, wavy and broken
        lines = smooth(0.35, 0.95, np.sin(wy * 330.0 + 11.0 * (fbm(wx * 19.0, wy * 26.0, 0.0, 73, 3) - 0.5)))
        lines = lines * smooth(0.44, 0.60, fbm(wx * 34.0, wy * 60.0, 0.0, 74, 3))
        ground = mix(ground, rgb("#7d5230"), 0.62 * lines * smooth(0.050, 0.10, s) * smooth(-0.085, -0.045, wy))
        c = mix(ground * (0.90 + 0.20 * cloud)[..., None], c, body)
        # the bridle through the eye and the wine-red band along the jaw
        for pts, w, much, ink in (([(0.004, 0.004), (0.040, 0.007), (0.085, 0.016)], 0.0068, 0.80, mix(wine, dark, 0.35)),
                                  ([(0.062, -0.036), (0.105, -0.052), (0.150, -0.075), (0.186, -0.110)], 0.0085, 0.72, wine)):
            d, at, _ = line_distance(s, h, path(pts, 20), 0.05)
            c = mix(c, ink, much * smooth(w * 1.35, w * 0.65, d + 0.007 * (cloud - 0.5)) * smooth(0.0, 0.10, at) * smooth(1.0, 0.85, at))
        c = mix(c, rgb("#e4cfd0"), 0.70 * smooth(-0.045, -0.070, h + 0.52 * (s - 0.05)) * smooth(0.02, 0.05, s) * smooth(0.19, 0.13, s))          # a pale chin
        c = mix(c, yellow, 0.88 * smooth(1.0, 0.70, np.hypot((s - 0.107) / 0.021, (h - 0.045) / 0.0085)))         # the yellow lid over the eye
        c = shaded(t, c, 0.80, 1.03, 0.10)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, -0.002), (0.012, -0.009), (0.036, -0.022), (0.058, -0.036)], lips=rgb("#cf8e8e"), lip=0.0074, gape=0.0014,
                         lid=[(0.235, 0.075), (0.262, 0.030), (0.268, -0.020), (0.250, -0.075), (0.200, -0.130), (0.150, -0.118)],
                         pre=[(0.180, 0.035), (0.190, -0.010), (0.183, -0.055), (0.150, -0.085)], nostril=[(0.058, 0.032), (0.067, 0.037)], creases=(1.9, 2.8))
        height = height + shingle(edge, along, across, r1, r2, L * 0.026, 0.5) * body - 0.00006 * lines * (1.0 - body)
        return Skin(c, height, rough=0.44 + 0.05 * k, silver=0.06 * body * (1.0 - k))

    f.body(skin)

    def unpaired(n, spines, seed, notch=0.22):
        def paint(t):
            k = fin_skin(t, n, rgb("#b2685c"), rgb("#7d3a35"), mix(cream, rose, 0.5), spines=spines, notch=notch, L=L, thin=0.75, seed=seed)
            far = smooth(0.62, 0.80, t.q)
            k.color = mix(k.color, mix(lemon, yellow, 0.4 + 0.5 * np.sin(t.q * n * TAU) * 0.5), 0.92 * far)
            k.color = mix(k.color, rgb("#8d5a66"), 0.55 * smooth(0.80, 0.97, t.r) * (1.0 - far))
            return k
        return paint

    f.back_fin("dorsal", 0.275, 0.890, [[0, 0.012, 0.014], [0.08, 0.026, 0.036], [0.30, 0.034, 0.046], [0.62, 0.040, 0.044], [0.78, 0.070, 0.056], [0.90, 0.180, 0.088], [0.95, 0.110, 0.050], [1.0, 0.030, 0.014]],
               unpaired(22, 12, 2), (440, 100), ripple=0.003)
    f.back_fin("anal", 0.560, 0.880, [[0, 0.014, 0.014], [0.20, 0.034, 0.034], [0.55, 0.050, 0.044], [0.80, 0.110, 0.066], [0.90, 0.165, 0.076], [0.96, 0.090, 0.036], [1.0, 0.030, 0.014]],
               unpaired(15, 3, 3), (260, 90), below=True, ripple=0.003)

    def tail(t):
        k = fin_skin(t, 14, yellow, rgb("#c18a08"), lemon, L=L, thin=0.75, split=0.20, cut=0.015, seed=4)
        for q, r in ((0.63, 0.22), (0.36, 0.20)):
            k.color = mix(k.color, dark, 0.92 * smooth(1.05, 0.80, np.hypot((t.q - q) / 0.075, (t.r - r) / 0.115)))
        return k

    f.fin("tail", [[0, 0.985, -0.084], [0.5, 1.0, -0.002], [1, 0.985, 0.079]],
          [[0, 1.215, -0.190], [0.08, 1.180, -0.150], [0.25, 1.130, -0.090], [0.5, 1.112, -0.002], [0.75, 1.130, 0.086], [0.92, 1.180, 0.148], [1, 1.215, 0.190]], tail, (240, 300), nr=5, ripple=0.003, flutter=0.35)

    def pectoral(t):
        k = fin_skin(t, 16, rgb("#d6a694"), rgb("#a86a55"), rose, L=L, thin=1.0, seed=6)
        k.color = mix(k.color, rgb("#d9c36a"), 0.30 * smooth(0.5, 1.0, t.r))
        return k

    def pelvic(t):
        return fin_skin(t, 6, rgb("#d3a39a"), rgb("#b06f64"), rose, L=L, thin=0.80, seed=8, fray=0.02)

    f.paired_fin("pectoral", 0.272, -0.052, (0.012, -0.050), [[0, 0.165, 0.62], [0.3, 0.172, 0.38], [0.65, 0.140, 0.02], [1, 0.080, -0.48]], pectoral, (170, 180), open_=0.60, tilt=0.14, flutter=1.4, row=True)
    f.paired_fin("pelvic", 0.318, -0.186, (0.036, -0.004), [[0, 0.205, -0.44], [0.35, 0.150, -0.36], [1, 0.060, -0.15]], pelvic, (90, 150), open_=0.18, tilt=0.1, flutter=0.35)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#9c4430"), rgb("#6b2622"), pupil=0.55, skin=rgb("#7c5140"), glow=rgb("#d99a5c"), rim=rgb("#b87a3c"), dark_top=0.35, notch=0.07), px=150)
    f.save()


def hogfish_male():
    """The same fish, a male, ~65 cm: a hump on its brow, a white jaw with four canines, rose head,
    mauve-grey body with a yellow bar behind the fin, and streamers on all its fins."""
    eye = (0.150, 0.086, 0.0185)
    f = Fish("hogfish_male", 0.480,
             top=[[0, 0.004], [0.008, 0.018], [0.020, 0.036], [0.040, 0.066], [0.058, 0.098], [0.068, 0.136], [0.080, 0.170], [0.102, 0.194], [0.140, 0.206], [0.19, 0.211],
                  [0.24, 0.222], [0.30, 0.236], [0.38, 0.243], [0.48, 0.238], [0.58, 0.220], [0.68, 0.190], [0.76, 0.150], [0.83, 0.114], [0.89, 0.096], [0.95, 0.090], [1.0, 0.092]],
             bottom=[[0, -0.018], [0.010, -0.040], [0.030, -0.058], [0.060, -0.071], [0.11, -0.082], [0.18, -0.094], [0.26, -0.107], [0.35, -0.117], [0.46, -0.119], [0.57, -0.112],
                     [0.67, -0.098], [0.76, -0.080], [0.83, -0.070], [0.90, -0.071], [0.95, -0.078], [1.0, -0.086]],
             wide=[[0, 0.014], [0.012, 0.028], [0.04, 0.044], [0.09, 0.060], [0.16, 0.072], [0.28, 0.080], [0.44, 0.078], [0.60, 0.064], [0.76, 0.042], [0.89, 0.028], [1.0, 0.022]],
             full=(2.05, 2.1), px=(1600, 620), head=1.6, tex=(1792, 1280),
             rings=np.array([0.0006, 0.004, 0.011, 0.021, 0.033, 0.046, 0.056, 0.064, 0.071, 0.079, 0.089, 0.102, 0.120, 0.142, 0.168, 0.198, 0.232, 0.270, 0.312, 0.36, 0.41, 0.46,
                             0.51, 0.56, 0.61, 0.66, 0.71, 0.755, 0.80, 0.84, 0.875, 0.91, 0.94, 0.97, 1.0]))
    L = f.L
    mauve, steel, coral, wine = rgb("#8d7f83"), rgb("#75807f"), rgb("#bd6464"), rgb("#6d3b41")
    chalk, sun, olive = rgb("#dcdcdc"), rgb("#e6b510"), rgb("#8f7f4c")

    def skin(t):
        s, h = t.s, t.h
        body = nape(t, 0.235, 0.305, 0.0)
        edge, along, across, r1, r2 = scaly(t, f, 16, 0.86, cover=1.30, seed=23, bare=body)
        cloud = hue(t, 33, 6.0)
        heart = mix(mauve, coral, np.clip(0.62 * smooth(0.55, 0.28, s + 0.08 * (cloud - 0.5)) + 0.20 * (hue(t) - 0.5), 0, 1))
        heart = mix(heart, steel, 0.80 * smooth(0.50, 0.82, s + 0.10 * (hue(t, 35, 4.0) - 0.5)))
        heart = mix(heart, rgb("#a9a2a4"), 0.35 * smooth(-0.03, -0.10, h))
        k = smooth(0.62, 0.92, edge + 0.08 * (r2 - 0.5))
        c = mix(heart * (0.88 + 0.22 * r1)[..., None], mix(wine, rgb("#33393c"), smooth(0.40, 0.75, s)), 0.78 * k)
        # the yellow bar: whole scales of it, ragged at both sides
        mid = 0.528 + 0.012 * np.sin(h * 30.0) + 0.030 * (r1 - 0.5) * body
        bar = smooth(0.026, 0.014, np.abs(s - mid) + 0.010 * (r2 - 0.5)) * smooth(-0.060, -0.030, h + 0.03 * (r1 - 0.5)) * smooth(0.180, 0.150, h + 0.03 * (r2 - 0.5))
        c = mix(c, sun * (0.88 + 0.2 * r1)[..., None], 0.95 * bar)
        # the head: rose, dotted finely behind the eye; an olive snout; the jaw white as chalk
        ground = mix(coral, rgb("#c98177"), np.clip(1.2 * cloud - 0.2, 0, 1))
        maze = sum(noise((s * math.cos(a) + h * math.sin(a)) * 205.0, (h * math.cos(a) - s * math.sin(a)) * 205.0, 0.0, 25 + k) for k, a in enumerate((0.35, 1.40, 2.45))) / 3.0
        worms = smooth(0.46, 0.60, maze)
        ground = mix(ground, rgb("#93404a"), 0.46 * worms * smooth(0.125, 0.185, s + 0.10 * np.abs(h - 0.08)))
        ground = mix(ground, olive, 0.60 * smooth(0.105, 0.030, s + 0.35 * np.maximum(h - 0.05, 0.0)) * smooth(-0.02, 0.01, h))
        hump = smooth(0.140, 0.190, h) * smooth(0.27, 0.17, s)
        ground = mix(ground, rgb("#a2766d"), 0.45 * hump)
        c = mix(ground * (0.92 + 0.16 * cloud)[..., None], c, body)
        jaw = smooth(-0.010, -0.048, h + 0.10 * (s - 0.02) + 0.030 * (hue(t, 41, 11.0) - 0.5)) * smooth(0.300, 0.205, s) * smooth(-0.016, -0.022, h)
        c = mix(c, chalk * (0.92 + 0.10 * cloud)[..., None], 0.90 * jaw)
        c = shaded(t, c, 0.80, 1.02, 0.10)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, -0.005), (0.020, -0.017), (0.060, -0.023), (0.105, -0.022)], lips=rgb("#b98d86"), lip=0.0088, gape=0.0017,
                         lid=[(0.272, 0.130), (0.304, 0.070), (0.312, 0.010), (0.292, -0.045), (0.240, -0.086), (0.18, -0.086)],
                         pre=[(0.222, 0.075), (0.232, 0.020), (0.222, -0.030), (0.182, -0.062)], nostril=[(0.092, 0.082), (0.104, 0.086)], creases=(1.7, 2.5), deep=0.9)
        # its canines, two above and two below, close over the lips
        for ts, th, way in ((0.011, -0.014, -1.0), (0.020, -0.017, -1.0), (0.016, -0.017, 1.0)):
            up_ = (h - th) * way
            tooth = smooth(0.0036 * (1.0 - np.clip(up_ / 0.0085, 0, 1)) + 0.0003, 0.0, np.abs(s - ts)) * smooth(-0.001, 0.001, up_) * smooth(0.0085, 0.0070, up_)
            c = mix(c, rgb("#d3cbb4"), 0.92 * tooth)
            height = height + 0.0010 * tooth
        height = height + shingle(edge, along, across, r1, r2, L * 0.024, 0.5) * body
        return Skin(c, height, rough=0.46, silver=0.05 * body * (1.0 - k))

    f.body(skin)
    blue, web, ray = rgb("#7f9fd0"), rgb("#6f6468"), rgb("#4d3f44")

    def unpaired(n, spines, seed):
        def paint(t):
            k = fin_skin(t, n, web, ray, mauve, spines=spines, notch=0.14, L=L, thin=0.55, seed=seed)
            k.color = mix(k.color, coral * 0.8, 0.30 * smooth(0.5, 0.0, t.r))
            k.color = mix(k.color, blue, 0.75 * smooth(0.925, 0.975, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.290, 0.850, [[0, 0.010, 0.012], [0.08, 0.022, 0.028], [0.30, 0.030, 0.036], [0.62, 0.044, 0.040], [0.78, 0.120, 0.060], [0.90, 0.270, 0.078], [0.95, 0.140, 0.040], [1.0, 0.030, 0.012]],
               unpaired(22, 12, 2), (640, 130), ripple=0.003)
    f.back_fin("anal", 0.600, 0.850, [[0, 0.014, 0.012], [0.25, 0.050, 0.034], [0.55, 0.120, 0.060], [0.78, 0.275, 0.122], [0.90, 0.130, 0.050], [1.0, 0.030, 0.012]],
               unpaired(15, 3, 3), (330, 140), below=True, ripple=0.003)

    def tail(t):
        k = fin_skin(t, 14, web, ray, steel, L=L, thin=0.55, split=0.20, cut=0.012, seed=4)
        side = np.abs(t.q * 2.0 - 1.0)
        k.color = mix(k.color, blue, 0.70 * smooth(0.955, 0.985, side) * smooth(0.10, 0.4, t.r))
        k.color = mix(k.color, rgb("#9c5f62"), 0.35 * smooth(0.75, 0.95, side))
        return k

    f.fin("tail", [[0, 0.985, -0.084], [0.5, 1.0, 0.003], [1, 0.985, 0.090]],
          [[0, 1.420, -0.215], [0.05, 1.330, -0.178], [0.13, 1.205, -0.128], [0.28, 1.125, -0.072], [0.5, 1.105, 0.003], [0.72, 1.125, 0.078], [0.87, 1.205, 0.134], [0.95, 1.330, 0.184], [1, 1.420, 0.221]],
          tail, (420, 420), nr=6, ripple=0.004, flutter=0.35, columns=17)

    def pectoral(t):
        k = fin_skin(t, 16, rgb("#a36a66"), rgb("#6b3c3d"), coral, L=L, thin=0.80, seed=6)
        k.color = mix(k.color, blue, 0.40 * smooth(0.93, 0.98, t.r))
        return k

    def pelvic(t):
        k = fin_skin(t, 6, rgb("#94736f"), rgb("#6b4a49"), mauve, L=L, thin=0.60, seed=8, fray=0.02)
        k.color = mix(k.color, blue, 0.6 * smooth(0.08, 0.02, t.q))
        return k

    f.paired_fin("pectoral", 0.322, -0.018, (0.012, -0.046), [[0, 0.165, 0.60], [0.3, 0.168, 0.34], [0.65, 0.130, 0.00], [1, 0.070, -0.50]], pectoral, (260, 260), open_=0.60, tilt=0.14, flutter=1.4, row=True)
    f.paired_fin("pelvic", 0.350, -0.105, (0.034, -0.003), [[0, 0.280, -0.24], [0.25, 0.170, -0.24], [1, 0.060, -0.12]], pelvic, (110, 270), open_=0.14, tilt=0.1, flutter=0.35)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#8f8a3c"), rgb("#7c4a3c"), pupil=0.52, skin=rgb("#9c5b54"), glow=rgb("#d9b45c"), rim=rgb("#b98668"), dark_top=0.35, notch=0.05), px=170)
    f.save()


# ----------------------------------------------------------- guineafowl puffer ---

def _puffer(name, golden):
    """Guineafowl puffer (Arothron meleagris), ~34 cm: as wide as it is tall, no scales, a parrot's
    beak; black all over with white dots, or in its golden phase yellow with a few black specks
    and slate-blue fins. It rows with its fins, that stand far back."""
    eye = (0.222, 0.064, 0.0290)
    f = Fish(name, 0.260,
             top=[[0, 0.010], [0.006, 0.034], [0.020, 0.056], [0.045, 0.084], [0.080, 0.112], [0.115, 0.139], [0.150, 0.171], [0.190, 0.200], [0.24, 0.220], [0.31, 0.239], [0.39, 0.254],
                  [0.47, 0.259], [0.56, 0.250], [0.65, 0.228], [0.73, 0.198], [0.80, 0.160], [0.86, 0.122], [0.92, 0.090], [0.96, 0.075], [1.0, 0.068]],
             bottom=[[0, -0.010], [0.006, -0.030], [0.020, -0.052], [0.045, -0.077], [0.085, -0.101], [0.14, -0.124], [0.21, -0.146], [0.30, -0.167], [0.40, -0.185], [0.50, -0.194],
                     [0.60, -0.189], [0.69, -0.168], [0.77, -0.136], [0.84, -0.103], [0.90, -0.080], [0.95, -0.067], [1.0, -0.060]],
             wide=[[0, 0.018], [0.006, 0.034], [0.020, 0.052], [0.045, 0.071], [0.09, 0.098], [0.15, 0.128], [0.21, 0.149], [0.30, 0.170], [0.42, 0.184], [0.54, 0.180], [0.67, 0.150],
                   [0.79, 0.102], [0.89, 0.062], [1.0, 0.036]],
             full=(2.15, 2.10), px=(1200, 700), half=13, head=1.4, tex=(1408, 1152))
    L = f.L
    ink, soot, olive, bone = rgb("#13141a"), rgb("#262831"), rgb("#4b4a34"), rgb("#d9dee2")
    gold, ochre, lemon = rgb("#d9a616"), rgb("#a87813"), rgb("#e8c235")
    steel, blue = rgb("#51687c"), rgb("#263f57")
    way = np.arange(420) / 399.0
    size = curve([[0.0, 0.0210], [0.10, 0.0250], [0.25, 0.0270], [0.45, 0.0240], [0.70, 0.0215], [1.0, 0.0200]], way)
    run = np.concatenate([[0.0], np.cumsum(np.diff(way) / size[1:])])

    def dots(t, far=1.0):
        """The white dots: closer together behind and on the back, ovals drawn out along the body."""
        k = np.interp(t.s, way, size) * mix(1.0, 0.86, smooth(0.05, 0.20, t.h))
        wx = 0.35 * (fbm(t.s * 20.0, t.h * 20.0, 0.0, 81, 2) - 0.5)
        d, _, who, _, _ = cells(np.interp(t.s, way, run) + wx, t.g / L / k + wx, 83, 0.62)
        ragged = 0.10 * (noise(t.s * 260.0, t.h * 260.0, 0.0, 84) - 0.5)
        r = far * (0.255 + 0.085 * smooth(0.0, -0.12, t.h) + 0.07 * (who - 0.5))
        return smooth(r + 0.075, r - 0.055, d + ragged) * (who > 0.03)

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 33, 6.0)
        grain = fbm(t.x / 0.0016, t.g / 0.0016, 0.0, 85, 3) - 0.5
        if golden:
            c = mix(gold, lemon, np.clip(1.2 * hue(t) - 0.25, 0, 1))
            c = mix(c, ochre, np.clip(0.45 * smooth(0.10, 0.24, h) + 0.65 * smooth(0.55, 0.85, cloud), 0, 0.75))
            c = mix(c, rgb("#b8a27a"), 0.45 * smooth(-0.09, -0.18, h))
            d, _, who, _, _ = cells(s * 15.0 + cloud, t.g / L * 15.0, 87, 0.9)
            speck = smooth(0.115, 0.075, d + 0.05 * grain) * (who > 0.70)
            d2, _, who2, _, _ = cells(s * 34.0, t.g / L * 34.0 + cloud, 88, 0.9)
            speck = np.maximum(speck, smooth(0.13, 0.08, d2) * (who2 > 0.88))
            c = mix(c, rgb("#2a2114"), 0.90 * speck)
            lips = rgb("#7f8d90")
            c = mix(c, lips, 0.85 * smooth(0.062, 0.035, s + 0.10 * np.abs(h) + 0.02 * (cloud - 0.5)))
        else:
            c = mix(ink, soot, np.clip(1.3 * hue(t) - 0.2, 0, 1))
            c = mix(c, olive, 0.55 * smooth(0.45, 0.75, hue(t, 35, 3.5)) * smooth(0.02, 0.16, h) * smooth(0.75, 0.55, s))
            c = mix(c, bone * (0.90 + 0.10 * cloud)[..., None], 0.96 * dots(t) * smooth(0.022, 0.040, s))
            lips = rgb("#3b3b40")
        # loose skin: it wrinkles about the mouth, the eye and the root of the fins
        fold = np.sin(s * 150.0 + 9.0 * fbm(s * 14.0, h * 14.0, 0.0, 89, 3) + 40.0 * h * np.sign(h)) * smooth(0.13, 0.03, s)
        c = shaded(t, c, 0.80, 1.02, 0.08)
        mouth = [(-0.02, 0.004), (0.010, 0.001), (0.026, -0.005), (0.038, -0.014)]
        c, height = face(t, L, c, eye=eye, mouth=mouth, lips=lips, lip=0.0150, gape=0.0085, nostril=[(0.112, 0.096)], creases=(1.55, 1.95), deep=0.6)
        d, at, _ = line_distance(s, h, path(mouth, 30), 0.05)
        beak = smooth(0.0092, 0.0070, d) * smooth(0.99, 0.80, at)                # the plates of its beak, one above and one below
        c = mix(c, rgb("#dcd8c6") * (0.86 + 0.2 * cloud)[..., None], 0.96 * beak)
        c = mix(c, rgb("#15110f"), np.exp(-(d / 0.0016) ** 2) * smooth(0.99, 0.85, at))
        # the gill is a slit before the fin
        d, at, _ = line_distance(s, h, path([(0.352, 0.036), (0.361, -0.010), (0.352, -0.062)], 24), 0.05)
        slit = np.exp(-(d / 0.0055) ** 2) * smooth(0.0, 0.2, at) * smooth(1.0, 0.8, at)
        c = mix(c, blue * 0.5 if golden else ink * 0.4, 0.80 * slit)
        height = height * 0.7 + 0.00040 * grain + 0.00022 * fold - 0.0016 * slit + 0.0011 * beak
        return Skin(c, height, rough=0.52 - 0.12 * beak)

    f.body(skin)

    def fan(n, seed, thin=0.45):
        def paint(t):
            if golden:
                k = fin_skin(t, n, steel, blue, gold, L=L, thin=thin, seed=seed, split=0.35, fray=0.05)
                k.color = mix(k.color, gold * 0.95, 0.85 * smooth(0.62, 0.25, t.r + 0.25 * (noise(t.q * n, 1.0, 0.0, seed) - 0.5)))
            else:
                k = fin_skin(t, n, soot, ink, ink * 1.2, L=L, thin=thin * 0.8, seed=seed, split=0.35, fray=0.05)
                d, _, who, _, _ = cells(t.q * n * 0.62, t.r * n * 0.55, seed + 90, 0.6)
                k.color = mix(k.color, bone, 0.92 * smooth(0.33, 0.20, d) * smooth(0.96, 0.80, t.r))
                k.color = mix(k.color, rgb("#8f8a70"), 0.45 * smooth(0.93, 0.99, t.r))
            return k
        return paint

    # the two fins it sculls with swing as one piece each, not in ripples
    f.fin("dorsal", [[0, 0.785, 0.160], [0.5, 0.855, 0.118], [1, 0.922, 0.083]],
          [[0, 0.868, 0.224], [0.22, 0.915, 0.238], [0.50, 0.966, 0.226], [0.78, 0.980, 0.170], [1, 0.952, 0.104]], fan(10, 2), (210, 200), nr=5, flutter=1.0, beat=0.9)
    f.fin("anal", [[0, 0.795, -0.118], [0.5, 0.868, -0.086], [1, 0.932, -0.064]],
          [[0, 0.820, -0.194], [0.22, 0.852, -0.236], [0.50, 0.903, -0.226], [0.78, 0.960, -0.155], [1, 0.972, -0.090]], fan(10, 3), (210, 200), nr=5, flutter=1.0, beat=0.9)
    f.fin("tail", [[0, 0.985, -0.056], [0.5, 1.0, 0.004], [1, 0.985, 0.064]],
          [[0, 1.255, -0.126], [0.10, 1.285, -0.108], [0.3, 1.312, -0.056], [0.5, 1.320, 0.004], [0.7, 1.312, 0.064], [0.9, 1.285, 0.116], [1, 1.255, 0.134]], fan(9, 4), (300, 290), nr=5, ripple=0.002, flutter=0.30)
    f.paired_fin("pectoral", 0.392, -0.014, (0.010, -0.086), [[0, 0.128, 0.80], [0.3, 0.150, 0.36], [0.7, 0.146, -0.14], [1, 0.108, -0.62]], fan(16, 6, 0.6), (190, 230), open_=0.75, tilt=0.10, flutter=1.0, row=True)

    def flap_(t):
        return Skin(mix((gold if golden else ink), rgb("#1a1712"), 0.6 * t.r), 0.0, rough=0.6)

    for dx in (0.0, 0.011):                                                      # the forked flaps of its nostrils
        P0, _ = f.skin(np.array(0.112 + dx * 0.5), np.array(0.098), -0.002)
        x, y, z = P0 / L
        f.tube("nose%d" % int(dx * 1000), [(x, f.centre - y, z), (x + 0.005, f.centre - y - dx * 0.7, z + 0.008), (x + 0.007, f.centre - y - dx * 1.2, z + 0.013)],
               [[0, 0.0034], [0.6, 0.0027], [1, 0.0009]], flap_, (24, 24), sides=6, mirror=True)
    if golden:
        f.eye(*eye, lambda t: eye_skin(t, rgb("#1d2a33"), rgb("#4a6472"), pupil=0.66, skin=rgb("#8d7a35"), glow=rgb("#4c5f68"), rim=rgb("#6f8792"), dark_top=0.25, silver=0.15), bulge=0.34, px=150)
    else:
        f.eye(*eye, lambda t: eye_skin(t, rgb("#26301f"), rgb("#1f2824"), pupil=0.58, skin=ink, glow=rgb("#59663f"), rim=rgb("#48543f"), dark_top=0.30, silver=0.15), bulge=0.34, px=150)
    f.save()


def puffer():
    _puffer("puffer", False)


def puffer_golden():
    _puffer("puffer_golden", True)


# ----------------------------------------------------------------- trumpetfish ---

def _trumpetfish(name, yellow):
    """Trumpetfish (Aulostomus chinensis), ~60 cm: a stick with a long flat snout, a beard on its
    chin and its two fins far back, by a small tail; grey-brown with pale stripes and a black
    end, or yellow from snout to tail."""
    eye = (0.276, 0.0235, 0.0145)
    f = Fish(name, 0.550,
             top=[[0, 0.016], [0.003, 0.025], [0.010, 0.0285], [0.030, 0.0260], [0.060, 0.0230], [0.10, 0.0240], [0.15, 0.0285], [0.20, 0.0350], [0.24, 0.0415], [0.28, 0.0470], [0.33, 0.0505],
                  [0.40, 0.0510], [0.50, 0.0485], [0.60, 0.0445], [0.70, 0.0400], [0.78, 0.0365], [0.84, 0.0320], [0.89, 0.0240], [0.92, 0.0165], [0.95, 0.0118], [1.0, 0.0102]],
             bottom=[[0, 0.006], [0.003, -0.005], [0.010, -0.0115], [0.030, -0.0150], [0.060, -0.0160], [0.12, -0.0165], [0.20, -0.0185], [0.26, -0.0215], [0.32, -0.0275], [0.36, -0.0270],
                     [0.40, -0.0300], [0.50, -0.0425], [0.60, -0.0475], [0.70, -0.0465], [0.78, -0.0415], [0.84, -0.0335], [0.89, -0.0220], [0.92, -0.0142], [0.95, -0.0112], [1.0, -0.0108]],
             wide=[[0, 0.0040], [0.003, 0.0080], [0.015, 0.0110], [0.05, 0.0118], [0.12, 0.0130], [0.20, 0.0165], [0.28, 0.0225], [0.36, 0.0275], [0.48, 0.0315], [0.62, 0.0320], [0.74, 0.0280],
                   [0.84, 0.0210], [0.91, 0.0112], [0.95, 0.0078], [1.0, 0.0056]],
             full=(2.35, 2.30), px=(1880, 270), half=11, head=1.25, tex=(2048, 512),
             rings=np.array([0.0006, 0.003, 0.008, 0.016, 0.030, 0.050, 0.078, 0.11, 0.145, 0.18, 0.212, 0.242, 0.27, 0.30, 0.332, 0.366, 0.40, 0.44, 0.49, 0.54, 0.59, 0.64, 0.69, 0.74, 0.785,
                             0.825, 0.86, 0.89, 0.915, 0.94, 0.97, 1.0]))
    L = f.L
    drab, umber, pale, ink = rgb("#6f685d"), rgb("#453f38"), rgb("#b9c0c2"), rgb("#14151b")
    gold, olive, lemon = rgb("#cdb01a"), rgb("#8f7d1b"), rgb("#e4cd3e")

    def skin(t):
        s, h = t.s, t.h
        top, low = np.asarray(f.top(s)), np.asarray(f.bottom(s))
        y = (h - low) / np.maximum(top - low, 1e-4)                               # 0 belly .. 1 back
        cloud = hue(t, 33, 9.0)
        wave = 0.018 * np.sin(s * 23.0) + 0.05 * (fbm(s * 12.0, y * 2.0, 0.0, 91, 3) - 0.5)
        body = smooth(0.300, 0.370, s)
        stripe = np.zeros_like(s)
        for at, w in ((0.20, 0.030), (0.37, 0.034), (0.55, 0.036), (0.71, 0.034), (0.86, 0.030)):
            stripe = np.maximum(stripe, smooth(w * 1.4, w * 0.5, np.abs(y + wave - at)))
        stripe = stripe * body * smooth(0.955, 0.915, s) * (0.72 + 0.5 * (fbm(s * 40.0, y * 3.0, 0.0, 92, 2) - 0.5))
        # fine scales in slanting rows
        edge, along, across, r1, r2 = scaly(t, f, 44, 0.80, cover=1.25, seed=27, bare=body)
        # on the head the marks run across the snout, worn and broken
        cross = fbm(s * 62.0 + 0.8 * np.sin(y * 5.0), y * 2.2, 0.0, 93, 3)
        marks = smooth(0.50, 0.62, cross) * (1.0 - body) * smooth(0.012, 0.035, s)
        if yellow:
            c = mix(gold, lemon, np.clip(1.1 * hue(t) - 0.15, 0, 1))
            c = mix(c, olive, np.clip(0.75 * smooth(0.70, 1.0, y) + 0.45 * smooth(0.55, 0.85, cloud) * (1.0 - 0.4 * body), 0, 0.8))
            c = mix(c, lemon * 1.04, 0.42 * stripe)
            c = mix(c, olive * 0.8, 0.28 * marks)
            streak = smooth(0.60, 0.72, fbm(s * 26.0, y * 11.0, 0.0, 94, 3)) * (1.0 - body)
            c = mix(c, rgb("#4e4417"), 0.40 * streak)
        else:
            c = mix(drab, umber, np.clip(0.55 * smooth(0.55, 1.0, y) + 0.6 * hue(t) - 0.15, 0, 1))
            c = mix(c, rgb("#8d8478"), 0.45 * smooth(0.30, 0.0, y))
            rear = smooth(0.735, 0.845, s + 0.10 * (y - 0.5) + 0.05 * (cloud - 0.5)) * smooth(0.948, 0.925, s)
            c = mix(c, ink, 0.93 * rear)
            c = mix(c, pale, 0.80 * stripe)
            c = mix(c, pale * 0.95, 0.55 * marks)
            spot = smooth(1.0, 0.6, np.hypot((s - 0.924) / 0.0060, (y - 0.80) / 0.13)) + smooth(1.0, 0.6, np.hypot((s - 0.905) / 0.0055, (y - 0.16) / 0.10))
            c = mix(c, rgb("#e6eaec"), 0.95 * np.clip(spot, 0, 1))
            stalk = smooth(0.930, 0.955, s)                                       # the stalk of the tail, ringed
            c = mix(c, mix(rgb("#8d6f35"), rgb("#d9cfae"), 0.8 * smooth(0.55, 0.85, np.sin(s * 330.0))), 0.95 * stalk)
        c = c * (0.93 + 0.14 * r1 * body - 0.10 * smooth(0.65, 0.95, edge) * body)[..., None]
        # a dark line through the eye, and the black slot on the jaw
        d, at, _ = line_distance(s, h, path([(0.20, 0.018), (0.262, 0.022), (0.330, 0.020)], 24), 0.05)
        c = mix(c, umber * 0.7 if not yellow else olive * 0.6, 0.40 * smooth(0.0065, 0.0025, d) * smooth(0.0, 0.2, at) * smooth(1.0, 0.8, at))
        slot = smooth(1.0, 0.55, np.hypot((s - 0.026 - 0.35 * (h - 0.008)) / 0.0095, (h - 0.008) / 0.0040))
        c = mix(c, ink, (0.90 if not yellow else 0.55) * slot)
        c = shaded(t, c, 0.80, 1.02, 0.07)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.010, 0.0215), (0.008, 0.0175), (0.018, 0.0105), (0.024, 0.0010)], lips=(gold if yellow else drab), lip=0.0045, gape=0.0012,
                         lid=[(0.318, 0.036), (0.345, 0.020), (0.352, 0.002), (0.340, -0.014), (0.305, -0.024)],
                         pre=[(0.306, 0.012), (0.312, 0.000), (0.300, -0.012), (0.275, -0.018)], nostril=[(0.252, 0.027), (0.258, 0.029)], creases=(1.7, 2.3), deep=0.8)
        # the bones of the snout: long plates with a ridge between them
        ridge = np.exp(-((y - 0.62 - 0.05 * np.sin(s * 14.0)) / 0.055) ** 2) * smooth(0.04, 0.08, s) * smooth(0.265, 0.22, s)
        c = c * (1.0 - 0.16 * ridge)[..., None]
        height = height * 0.6 - 0.00045 * ridge + shingle(edge, along, across, r1, r2, L * 0.0030, 0.5) * body
        return Skin(c, height, rough=0.46)

    f.body(skin)

    def triangle(seed):
        def paint(t):
            web, ray = (rgb("#d8c451"), rgb("#a48d1e")) if yellow else (rgb("#a5a9a8"), rgb("#6a6862"))
            k = fin_skin(t, 22, web, ray, gold if yellow else ink, L=L * 0.5, thin=1.0, seed=seed, split=0.6)
            if yellow:
                k.color = mix(k.color, ink, 0.55 * smooth(0.32, 0.10, t.q) * smooth(0.95, 0.7, t.r) * smooth(0.1, 0.3, t.r))
            else:
                k.color = mix(k.color, ink, 0.95 * smooth(0.42, 0.20, t.q + 0.25 * t.r))
                k.color = mix(k.color, rgb("#dfe4e4"), 0.7 * smooth(0.05, 0.015, t.q))
            return k
        return paint

    f.fin("dorsal", [[0, 0.856, 0.028], [0.5, 0.896, 0.021], [1, 0.930, 0.012]],
          [[0, 0.900, 0.084], [0.25, 0.922, 0.079], [0.6, 0.950, 0.058], [1, 0.956, 0.028]], triangle(2), (170, 110), nr=5, flutter=1.0, beat=2.4)
    f.fin("anal", [[0, 0.852, -0.029], [0.5, 0.893, -0.019], [1, 0.928, -0.010]],
          [[0, 0.894, -0.082], [0.25, 0.917, -0.077], [0.6, 0.946, -0.056], [1, 0.952, -0.026]], triangle(3), (170, 110), nr=5, flutter=1.0, beat=2.4)

    def tail(t):
        k = fin_skin(t, 12, lemon * 0.92, olive, gold, L=L * 0.5, thin=0.7, seed=4, split=0.3)
        for q, r, much in ((0.80, 0.40, 0.95), (0.20, 0.40, 0.55 if yellow else 0.9)):
            k.color = mix(k.color, ink, much * smooth(1.05, 0.75, np.hypot((t.q - q) / 0.085, (t.r - r) / 0.17)))
        return k

    f.fin("tail", [[0, 0.988, -0.0095], [0.5, 1.0, 0.0], [1, 0.988, 0.0090]],
          [[0, 1.052, -0.034], [0.2, 1.074, -0.027], [0.5, 1.088, 0.0], [0.8, 1.074, 0.027], [1, 1.052, 0.034]], tail, (130, 110), nr=4, ripple=0.001, flutter=0.4)

    def clear(t):
        return fin_skin(t, 14, rgb("#cfc58a") if yellow else rgb("#b3b1a8"), rgb("#8d7d33") if yellow else rgb("#78746a"), gold if yellow else drab, L=L * 0.5, thin=1.0, seed=6)

    f.paired_fin("pectoral", 0.372, -0.002, (0.004, -0.022), [[0, 0.036, 0.55], [0.5, 0.041, 0.0], [1, 0.030, -0.55]], clear, (90, 90), open_=0.65, tilt=0.1, flutter=1.0)
    f.paired_fin("pelvic", 0.690, -0.0445, (0.008, -0.0005), [[0, 0.034, -0.35], [1, 0.016, -0.15]], clear, (50, 50), open_=0.25, tilt=0.1, flutter=0.4)

    def beard(t):
        return Skin(mix(gold if yellow else drab, rgb("#8a7f6a"), 0.4 * t.r), 0.0, rough=0.6)

    f.tube("beard", [(0.0, 0.010, -0.010), (0.0, 0.002, -0.022), (0.0, -0.008, -0.034)], [[0, 0.0030], [0.5, 0.0022], [1, 0.0007]], beard, (40, 24), sides=6)
    iris, ring = (rgb("#b79a35"), rgb("#7d6c22")) if yellow else (rgb("#a7a084"), rgb("#6d6757"))
    f.eye(*eye, lambda t: eye_skin(t, iris, ring, pupil=0.50, skin=(olive if yellow else umber) * 0.8, squash=0.78, glow=rgb("#d9cf9a"), rim=ring * 1.25, dark_top=0.50, notch=0.10, silver=0.3), px=110)
    f.save()


def trumpetfish():
    _trumpetfish("trumpetfish", False)


def trumpetfish_yellow():
    _trumpetfish("trumpetfish_yellow", True)


SPECIES = {"sergeant": sergeant, "damselfish": damselfish, "hogfish": hogfish, "hogfish_male": hogfish_male, "puffer": puffer, "puffer_golden": puffer_golden,
           "trumpetfish": trumpetfish, "trumpetfish_yellow": trumpetfish_yellow}
