"""The animals of the algae gardens of make_fauna.py: the seahorse that holds on to the sunken
branches and the red-lipped batfish that walks on the bottom.
"""
import math

import numpy as np

from fauna_common import Skin, cells, curve, fbm, mix, noise, rgb, smooth
from fauna_fish import Fish, eye_skin, fin_skin, groove

TAU = math.tau


class Bent(Fish):
    """A fish laid along a curve. heading: [s, degrees], where its spine points from the snout to
    the tail in the plane (forward, up); then `coil` = (from s, radius of the twig) winds the
    rest of it round a twig that crosses that plane, and the twig becomes the model's origin."""

    def __init__(self, name, length, heading, coil, **kw):
        super().__init__(name, length, **kw)
        u = np.linspace(-0.02, 1.02, 4161)
        du = u[1] - u[0]
        a = np.radians(curve(heading, u))
        depth = 0.5 * (self.top(np.clip(u, 0, 1)) - self.bottom(np.clip(u, 0, 1)))
        turn = np.cumsum(np.where(u > coil[0], du / (coil[1] + depth), 0.0))
        a = np.where(u > coil[0], np.interp(coil[0], u, a) + turn, a)
        line = np.cumsum(np.column_stack([np.cos(a), np.sin(a)]) * du, axis=0)
        k = np.searchsorted(u, coil[0])
        twig = line[k] + np.array([-math.sin(a[k]), math.cos(a[k])]) * (coil[1] + depth[k])
        self.u, self.line, self.a = u, line - twig, a

    def place(self, x, s, h):
        x, s, h = np.broadcast_arrays(np.asarray(x, float), np.asarray(s, float), np.asarray(h, float))
        a = np.interp(s, self.u, self.a)
        y, z = np.interp(s, self.u, self.line[:, 0]), np.interp(s, self.u, self.line[:, 1])
        return np.stack([x, y + np.sin(a) * h, z - np.cos(a) * h], axis=-1) * self.L


def seahorse():
    """Pacific seahorse (Hippocampus ingens), 20 cm tall with its tail round a twig: a body in
    bony rings, thin pale lines across it, the snout of a horse and a small crown."""
    trunk, tail, last = 0.165, 0.415, 0.985
    ring = lambda s: np.where(s < tail, (s - trunk) / (tail - trunk) * 11.0, 11.0 + (s - tail) / (last - tail) * 38.0)
    # two rows on each ring as far as they can be seen, one further down the tail
    rows = [0.0006, 0.0025, 0.006, 0.012, 0.022, 0.034, 0.046, 0.055, 0.062, 0.069, 0.076, 0.084, 0.092, 0.100, 0.108, 0.115, 0.122, 0.130, 0.138, 0.147, 0.156]
    rows += [trunk + (tail - trunk) * (k + d) / 11.0 for k in range(11) for d in (0.0, 0.33, 0.67)]
    rows += [tail + (last - tail) * (k + d) / 38.0 for k in range(16) for d in (0.0, 0.5)] + [tail + (last - tail) * k / 38.0 for k in range(16, 39)]
    f = Bent("seahorse", 0.345, [[0, 146], [0.088, 146], [0.108, 158], [0.135, 196], [0.165, 238], [0.21, 256], [0.29, 270], [0.38, 288], [0.46, 292], [0.58, 288], [0.66, 296], [0.72, 318], [0.76, 345]], (0.755, 0.021),
             top=[[0, 0.0], [0.0025, 0.0072], [0.006, 0.0094], [0.012, 0.0088], [0.030, 0.0082], [0.047, 0.0096], [0.058, 0.0140], [0.069, 0.0215], [0.082, 0.0262], [0.100, 0.0285], [0.118, 0.0300], [0.136, 0.0240],
                  [0.156, 0.0190], [0.18, 0.0200], [0.215, 0.0222], [0.255, 0.0232], [0.30, 0.0230], [0.345, 0.0218], [0.385, 0.0198], [0.415, 0.0180], [0.45, 0.0162], [0.55, 0.0132], [0.70, 0.0098], [0.85, 0.0060], [0.95, 0.0032], [1.0, 0.0014]],
             bottom=[[0, 0.0], [0.0025, -0.0070], [0.006, -0.0090], [0.012, -0.0084], [0.030, -0.0086], [0.047, -0.0100], [0.058, -0.0128], [0.070, -0.0168], [0.084, -0.0225], [0.100, -0.0268], [0.115, -0.0262], [0.134, -0.0225],
                     [0.155, -0.0215], [0.18, -0.0285], [0.215, -0.0425], [0.255, -0.0535], [0.30, -0.0560], [0.345, -0.0480], [0.385, -0.0335], [0.415, -0.0215], [0.45, -0.0172], [0.55, -0.0132], [0.70, -0.0098], [0.85, -0.0060], [0.95, -0.0032], [1.0, -0.0014]],
             wide=[[0, 0.0], [0.0025, 0.0060], [0.006, 0.0080], [0.012, 0.0074], [0.030, 0.0068], [0.047, 0.0078], [0.058, 0.0108], [0.069, 0.0150], [0.082, 0.0184], [0.100, 0.0205], [0.118, 0.0190], [0.136, 0.0160],
                   [0.156, 0.0150], [0.18, 0.0178], [0.215, 0.0222], [0.255, 0.0255], [0.30, 0.0262], [0.345, 0.0243], [0.385, 0.0208], [0.415, 0.0182], [0.45, 0.0162], [0.55, 0.0132], [0.70, 0.0098], [0.85, 0.0060], [0.95, 0.0032], [1.0, 0.0014]],
             full=(1.9, 1.75), tex=(2048, 768), px=(2020, 430), half=12, rings=np.array(rows))
    L = f.L
    ember, umber, wine, bone, gold = rgb("#985a2e"), rgb("#57331f"), rgb("#773726"), rgb("#d9c19a"), rgb("#b98740")

    def ridges(s, a):
        """The keels that run along the body: seven on the trunk, four on the tail."""
        on = smooth(0.150, 0.180, s)
        t = smooth(0.385, 0.445, s)
        d = math.radians(1.0)
        w = 0.20
        many = sum(np.exp(-((a - k * d) / w) ** 2) for k in (-90.0, -42.0, 2.0, 50.0))
        four = sum(np.exp(-((a - k * d) / 0.26) ** 2) for k in (-44.0, 44.0)) * 1.15
        return on * (many * (1.0 - t) + four * t)

    def carve(s, a, x, h):
        c = f.middle(s)
        k = ridges(s, a)
        r = ring(s)
        bump = np.exp(-((r - np.round(r)) / 0.17) ** 2) * (s > trunk - 0.004)
        away = 1.0 - smooth(0.70, 0.90, s)
        grow = 0.93 + 0.085 * k + (0.030 + 0.050 * k) * bump * away
        grow = np.where(s < 0.15, 1.0, mix(1.0, grow, smooth(0.150, 0.170, s)))
        return x * grow, c + (h - c) * grow

    def skin(t):
        s, a, h = t.s, t.f, t.h
        r = ring(s)
        k = ridges(s, a)
        head = smooth(0.158, 0.140, s)
        near = np.exp(-((r - np.round(r)) / 0.13) ** 2) * (1.0 - head)
        knob = near * k
        # orange brown, deeper on the back, reddish in broad bands
        up = smooth(-0.6, 1.0, a)
        c = mix(ember, umber, 0.20 + 0.45 * up + 0.35 * (fbm(s * 26.0, a * 1.3, 0.0, 3, 4) - 0.5) * 2.0)
        c = mix(c, wine, 0.42 * smooth(0.52, 0.70, fbm(s * 17.0 + 3.0, a * 0.5, 0.0, 9, 3)))
        c = mix(c, gold, 0.35 * smooth(0.54, 0.72, fbm(s * 34.0, a * 2.0, 0.0, 12, 4)) * (1.0 - up))
        # thin pale lines across the body, broken, two or three to a ring
        wave = s * 168.0 + 0.9 * (fbm(a * 2.6, s * 55.0, 0.0, 14, 3) - 0.5) + 0.22 * np.sin(a * 2.0)
        thin = np.exp(-((np.mod(wave, 1.0) - 0.5) / 0.085) ** 2)
        thin = thin * smooth(0.34, 0.62, fbm(a * 2.2, s * 90.0, 0.0, 15, 3)) * smooth(1.45, 0.9, a) * (1.0 - 0.6 * smooth(0.70, 0.92, s))
        on = smooth(0.140, 0.185, s)
        c = mix(c, bone, 0.66 * thin * on)
        # every knob is worn pale, every hollow between the rings holds the dark
        c = c * (1.0 - 0.26 * smooth(0.32, 0.5, np.abs(r - np.round(r))) * (1.0 - head) * (1.0 - 0.5 * smooth(0.7, 0.95, s)))[..., None]
        c = mix(c, bone, 0.55 * smooth(0.55, 1.05, knob))
        # specks of silt and algae on the back
        speck = cells(t.x / 0.0021, t.g / 0.0021, 31)
        c = mix(c, bone, 0.38 * smooth(0.24, 0.06, speck[0]) * (speck[2] > 0.80))
        c = mix(c, umber * 0.55, 0.50 * smooth(0.30, 0.08, speck[0]) * (speck[2] < 0.20))
        # the head: pale lines that leave the eye like the spokes of a wheel, a banded snout
        ex, ey = s - 0.0705, h - 0.0050
        d, w = np.hypot(ex, ey), np.arctan2(ey, ex)
        spokes = smooth(0.55, 0.95, np.sin(w * 11.0 + 0.8 * noise(d * 300.0, w * 3.0, 0.0, 17))) * smooth(0.0085, 0.0105, d) * smooth(0.030, 0.014, d)
        c = mix(c, bone, 0.55 * spokes * head)
        c = mix(c, umber * 0.8, 0.45 * np.exp(-((d - 0.0092) / 0.0016) ** 2))
        snout = smooth(0.056, 0.046, s)
        band = smooth(0.45, 0.70, fbm(s * 120.0, a * 0.8, 0.0, 19, 3))
        c = mix(c, mix(ember * 0.95, bone * 0.85, 0.55 * band), 0.65 * snout)
        c = mix(c, wine * 0.8, 0.7 * smooth(0.0075, 0.003, s))
        gape = groove(t, [(-0.002, 0.0015), (0.0035, -0.0010), (0.0068, -0.0045)], 0.0010, 0.05)[0]
        c = mix(c, umber * 0.25, 0.9 * gape)
        gill, _, _ = groove(t, [(0.096, 0.020), (0.110, 0.016), (0.1185, 0.004), (0.116, -0.010), (0.104, -0.021)], 0.0013, 0.15)
        c = c * (1.0 - 0.45 * gill)[..., None]
        rays = np.sin(np.arctan2(h - 0.004, s - 0.087) * 17.0) * smooth(0.006, 0.012, np.hypot(s - 0.087, h - 0.002)) * smooth(0.030, 0.022, np.hypot(s - 0.092, h)) * smooth(0.080, 0.088, s)
        hole = smooth(1.2, 0.6, np.hypot((s - 0.0585) / 0.0016, (h - 0.0075) / 0.0013))
        c = mix(c, umber * 0.3, 0.85 * hole)
        fine = fbm(t.x / 0.0011, t.g / 0.0011, 0.0, 22, 3) - 0.5
        c = c * (1.0 + 0.16 * fine)[..., None]
        relief = 0.00055 * near + 0.00055 * k * (1.0 - head) + 0.00085 * knob + 0.00022 * fine + 0.00018 * thin * on - L * 0.0030 * gape - L * 0.0022 * gill + 0.00020 * rays - 0.0006 * hole
        return Skin(c, relief, rough=0.50 + 0.12 * fine, thin=0.10 * smooth(0.6, 0.95, s))

    # the tail winds sideways along the twig as it goes round it
    f.body(skin, edge=False, carve=carve, shift=lambda s: 0.0275 * np.maximum(s - 0.785, 0.0) / 0.215)

    def bony(tone):
        return lambda t: Skin(mix(mix(ember, umber, 0.45) * tone, bone * 0.9, 0.75 * smooth(0.62, 1.0, t.r)) * (0.8 + 0.4 * noise(t.r * 9.0, t.a * 7.0, 0.0, 2))[..., None], 0.0002 * noise(t.r * 20.0, t.a * 12.0, 0.0, 3), rough=0.5)

    # the crown: a stalk with five points
    f.tube("crown", [(0.0, 0.1130, 0.0240), (0.0, 0.1165, 0.0345), (0.0, 0.1185, 0.0415)], [[0, 0.0115], [0.45, 0.0066], [0.80, 0.0064], [0.93, 0.0045], [1, 0.0002]], bony(0.8), (70, 60), sides=8, flat=1.0)
    for k, (x, s, h) in enumerate(((0.0, 0.1138, 0.0436), (0.0, 0.1246, 0.0420))):
        f.tube("point%d" % k, [(x, 0.1175 + 0.35 * (s - 0.1175), 0.0370), (x, 0.1175 + 0.80 * (s - 0.1175), 0.5 * (h + 0.0385)), (x, s, h)], [[0, 0.0033], [0.55, 0.0022], [1, 0.0005]], bony(0.9), (24, 24), sides=5)
    for k, (x, s, h) in enumerate(((0.0058, 0.1146, 0.0428), (0.0052, 0.1222, 0.0428))):
        f.tube("side%d" % k, [(0.0030, 0.1175 + 0.3 * (s - 0.1175), 0.0370), (0.82 * x, 0.1175 + 0.8 * (s - 0.1175), 0.5 * (h + 0.0385)), (x, s, h)], [[0, 0.0033], [0.55, 0.0022], [1, 0.0005]], bony(0.9), (24, 24), sides=5, mirror=True)
    # spines: over the eye, on the cheek, at the shoulder
    for k, (s, h, ds, dh, out, r) in enumerate(((0.0735, 0.0175, 0.003, 0.0085, 0.0040, 0.0030), (0.0945, -0.0180, 0.004, -0.0060, 0.0050, 0.0026), (0.1080, -0.0140, 0.005, -0.0045, 0.0055, 0.0024), (0.1650, 0.0100, 0.002, 0.0050, 0.0060, 0.0030))):
        x = float(f.side(np.array(s), np.array(h)))
        f.tube("spine%d" % k, [(x * 0.85, s, h), (x + 0.6 * out, s + 0.5 * ds, h + 0.6 * dh), (x + out, s + ds, h + dh)], [[0, r], [0.5, r * 0.6], [1, 0.0003]], bony(0.9), (24, 24), sides=5, mirror=True)

    # the fin on its back beats like a fan, the ones behind the cheeks steer
    clear, ray = rgb("#c79a5c"), rgb("#8c5a30")

    def edge(c, line):
        return c
    f.back_fin("dorsal", 0.345, 0.428, [[0, 0.004, 0.022], [0.2, 0.004, 0.034], [0.5, 0.006, 0.038], [0.8, 0.010, 0.033], [1, 0.013, 0.020]],
               lambda t: fin_skin(t, 19, mix(clear, umber * 0.6, 0.75 * np.exp(-((t.r - 0.84) / 0.07) ** 2)), ray, root=ember * 0.8, split=1.0, cut=0.04, seed=5, thin=0.85, L=L), (220, 110), sink=0.004, ripple=0.004, flutter=1.0, beat=11.0)
    f.paired_fin("pectoral", 0.1460, -0.002, (0.004, 0.019), [[0, 0.016, -0.75], [0.3, 0.021, -0.35], [0.6, 0.022, 0.05], [1, 0.016, 0.55]],
                 lambda t: fin_skin(t, 15, clear, ray, root=ember * 0.9, split=1.0, seed=8, thin=0.9, L=L), (100, 80), open_=0.95, flutter=0.8, phase=0.3)
    f.eye(0.0705, 0.0050, 0.0078, lambda t: eye_skin(t, rgb("#a87a3c"), umber, pupil=0.44, skin=ember * 0.8, dark_top=0.3, seed=4, glow=(0.72, 0.55, 0.30)), bulge=0.55, px=96)
    f.save()


def batfish():
    """Red-lipped batfish (Ogcocephalus darwini), 24 cm: a flat arrowhead that stands on its fins
    as on four feet, with a horn, and lips painted red."""
    K = 0.085                    # the horn: everything below is measured from the face, in 0.205 m

    def T(rows, points=False):
        """From lengths behind the face to lengths behind the tip of the horn."""
        if points:
            return [(x / (1 + K), (s + K) / (1 + K), h / (1 + K)) for x, s, h in rows]
        return [[(r[0] + K) / (1 + K)] + [v / (1 + K) for v in r[1:]] for r in rows]

    def W(rows):
        """Rows [r, x, s, h] of a foil, or [r, thickness]."""
        return [[r[0], r[1] / (1 + K), (r[2] + K) / (1 + K), r[3] / (1 + K)] if len(r) == 4 else [r[0], r[1] / (1 + K)] for r in rows]

    f = Fish("batfish", 0.205 * (1 + K),
             top=T([[-K, 0.126], [-0.0835, 0.1335], [-0.078, 0.1375], [-0.060, 0.1405], [-0.030, 0.1385], [0.0, 0.1385], [0.035, 0.1425], [0.07, 0.148], [0.12, 0.156], [0.19, 0.161], [0.28, 0.158], [0.38, 0.146], [0.48, 0.130],
                    [0.60, 0.111], [0.74, 0.092], [0.88, 0.074], [1.0, 0.060]]),
             bottom=T([[-K, 0.126], [-0.0835, 0.1195], [-0.078, 0.1155], [-0.060, 0.1100], [-0.030, 0.1020], [-0.012, 0.0935], [-0.005, 0.0820], [0.000, 0.0560], [0.004, 0.0270], [0.010, 0.0050], [0.022, -0.0110], [0.050, -0.0220],
                       [0.10, -0.029], [0.18, -0.033], [0.28, -0.034], [0.40, -0.032], [0.50, -0.026], [0.62, -0.012], [0.76, 0.004], [0.90, 0.014], [1.0, 0.018]]),
             wide=T([[-K, 0.0], [-0.0835, 0.0080], [-0.078, 0.0128], [-0.060, 0.0180], [-0.030, 0.0235], [-0.012, 0.0310], [-0.005, 0.0390], [0.000, 0.0500], [0.004, 0.0610], [0.012, 0.0750], [0.025, 0.0910], [0.05, 0.116], [0.09, 0.150], [0.14, 0.187],
                     [0.20, 0.224], [0.27, 0.262], [0.34, 0.292], [0.395, 0.302], [0.435, 0.282], [0.475, 0.222], [0.52, 0.166], [0.58, 0.128], [0.67, 0.100], [0.78, 0.076], [0.90, 0.052], [1.0, 0.032]]),
             mid=T([[-K, 0.126], [-0.060, 0.1245], [-0.030, 0.1180], [-0.012, 0.1110], [-0.005, 0.1000], [0.000, 0.0820], [0.005, 0.0600], [0.014, 0.0420], [0.030, 0.0280], [0.06, 0.012], [0.14, -0.006], [0.28, -0.016], [0.42, -0.012], [0.55, 0.014],
                    [0.75, 0.036], [1.0, 0.038]]), full=(1.32, 2.4), tex=(1536, 1280), px=(1500, 640), half=15, centre=0.49,
             rings=np.array([r[0] for r in T([[v] for v in (-0.0848, -0.0835, -0.081, -0.075, -0.064, -0.048, -0.030, -0.018, -0.010, -0.0055, -0.002, 0.001, 0.004, 0.008, 0.014, 0.024, 0.038, 0.058, 0.085, 0.12, 0.155, 0.19, 0.23, 0.27, 0.31,
                                                                0.345, 0.375, 0.40, 0.425, 0.45, 0.475, 0.50, 0.53, 0.57, 0.62, 0.68, 0.74, 0.80, 0.86, 0.93, 1.0)])]))
    L = f.L
    dun, soot, sand, belly, red, pink = rgb("#6b5849"), rgb("#2b211b"), rgb("#a08a71"), rgb("#cdbfae"), rgb("#a8242a"), rgb("#9a5a4e")

    eye = ((0.098 + K) / (1 + K), 0.094 / (1 + K), 0.0205)

    def hide(t, x, s, up):
        """The back: grey brown, two dark bands along it, pale blotches; all of it knobbly."""
        c = mix(dun, sand, 0.75 * smooth(0.50, 0.72, fbm(x * 8.0, s * 8.0, 0.0, 5, 4)))
        c = mix(c, soot, 0.55 * smooth(0.52, 0.74, fbm(x * 11.0 + 4.0, s * 9.0, 0.0, 8, 4)))
        lane = 0.052 + 0.065 * np.exp(-((s - 0.30) / 0.17) ** 2) - 0.018 * smooth(0.6, 1.0, s)
        band = np.exp(-((x - lane + 0.016 * (noise(s * 13.0, x * 9.0, 0.0, 11) - 0.5)) / (0.020 + 0.012 * np.exp(-((s - 0.3) / 0.2) ** 2))) ** 2) * smooth(0.05, 0.14, s) * smooth(1.02, 0.85, s)
        c = mix(c, soot, 0.80 * band)
        c = mix(c, sand * 1.08, 0.45 * np.exp(-((x - lane - 0.050) / 0.014) ** 2) * smooth(0.10, 0.18, s) * smooth(0.55, 0.40, s))
        f1, f2, who, _, _ = cells(x / 0.024, s / 0.024, 21, 0.95)
        horny = smooth(0.34, 0.02, f1) * smooth(0.45, 0.95, who)
        g1, _, who2, _, _ = cells(x / 0.0085, s / 0.0085, 24, 0.95)
        grit = smooth(0.50, 0.10, g1) * (0.4 + 0.6 * who2)
        mud = fbm(x * 60.0, s * 60.0, 0.0, 26, 4)
        c = mix(c, sand * 1.12, (0.36 * horny ** 2 + 0.14 * grit) * up)
        c = c * (0.80 + 0.14 * grit + 0.08 * horny + 0.22 * mud)[..., None]
        return c, L * (0.0060 * horny + 0.0018 * grit + 0.0030 * mud) * mix(0.35, 1.0, up)

    def skin(t):
        s, h, x = t.s * (1 + K) - K, t.h * (1 + K), np.abs(t.P[..., 0]) / L * (1 + K)
        up = smooth(-0.88, -0.50, t.N[..., 2] + 0.25 * (fbm(x * 20.0, s * 20.0, 0.0, 29, 3) - 0.5))
        horn = smooth(0.030, -0.030, s)
        up = np.maximum(up, horn)
        c, n = hide(t, mix(x, t.t * 0.09, horn), s, up)
        c = mix(c, rgb("#54332a") * (0.8 + 0.4 * fbm(s * 90.0, t.t * 7.0, 0.0, 4, 3))[..., None], 0.75 * smooth(0.0, -0.05, s))
        under = mix(belly, pink, 0.55 * smooth(0.30, 0.05, s) + 0.25 * (fbm(x * 9.0, s * 9.0, 0.0, 30, 3) - 0.3))
        c = mix(under, c, up)
        # the face is flushed round the mouth, as if it had been at the lipstick
        front = smooth(0.055, 0.004, s + 0.02 * (fbm(x * 30.0, h * 30.0, 0.0, 33, 3) - 0.5)) * smooth(0.074, 0.040, h) * smooth(0.12, 0.05, x)
        c = mix(c, mix(pink, red, 0.55) * (0.75 + 0.4 * fbm(x * 40.0, h * 40.0, 0.0, 34, 3))[..., None], 0.80 * front)
        gill = np.exp(-((s - 0.445) / 0.006) ** 2) * smooth(0.17, 0.19, x) * smooth(0.25, 0.23, x) * up
        c = c * (1.0 - 0.55 * gill)[..., None]
        # the rim of flesh its eyes sit in, and the folds round it
        out = np.linalg.norm(t.P - f.skin(np.array(eye[0]), np.array(eye[1]))[0], axis=-1) / (eye[2] * f.L)
        rim = np.exp(-((out - 1.22) / 0.16) ** 2)
        fold = np.exp(-((out - 1.62) / 0.09) ** 2) + 0.6 * np.exp(-((out - 2.05) / 0.09) ** 2)
        c = c * ((1.0 + 0.14 * rim) * (1.0 - 0.22 * fold) * (1.0 - 0.45 * np.exp(-((out - 1.0) / 0.10) ** 2)))[..., None]
        return Skin(c, n - L * 0.004 * gill + eye[2] * f.L * (0.16 * rim - 0.06 * fold), rough=0.66)

    f.body(skin)

    def lip(t):
        """Swollen, chapped, redder where the light goes through."""
        fine = fbm(t.r * 60.0, t.a * 9.0, 0.0, 3, 4)
        crack = smooth(0.60, 0.74, noise(t.r * 42.0, t.a * 3.0, 0.0, 4))
        c = mix(red, rgb("#c8504a"), 0.60 * fine)
        c = mix(c, rgb("#5c1014"), 0.45 * crack + 0.35 * smooth(0.55, 0.75, fbm(t.r * 9.0, t.a * 3.0, 0.0, 5, 3)))
        return Skin(c, 0.00035 * fine - 0.00025 * crack, rough=0.50)
    f.tube("lip_up", T([(0.0, -0.0050, 0.036), (0.030, 0.0000, 0.031), (0.055, 0.013, 0.017), (0.067, 0.028, 0.000)], True), W([[0, 0.0105], [0.5, 0.0098], [0.85, 0.0070], [1, 0.0020]]), lip, (130, 60), sides=8, mirror=True)
    f.tube("lip_down", T([(0.0, -0.0010, 0.016), (0.026, 0.0030, 0.011), (0.050, 0.015, -0.002), (0.064, 0.027, -0.007)], True), W([[0, 0.0115], [0.5, 0.0105], [0.85, 0.0070], [1, 0.0020]]), lip, (130, 60), sides=8, mirror=True)

    # arms: out from the corners of the disc, an elbow, and a hand of rays set down behind
    def arm(t):
        x, s = np.abs(t.x) * (1 + K), t.s * (1 + K) - K
        c, n = hide(t, x + 0.03 * np.sin(t.a * TAU), s + 0.02 * np.cos(t.a * TAU), 1.0)
        return Skin(mix(c, dun * 0.8, 0.35), n * 0.6, rough=0.64)
    f.tube("arm", T([(0.225, 0.385, -0.004), (0.315, 0.402, 0.010), (0.392, 0.432, 0.016), (0.432, 0.482, 0.000), (0.452, 0.545, -0.030)], True), W([[0, 0.050], [0.3, 0.038], [0.55, 0.034], [0.8, 0.028], [0.93, 0.022], [1, 0.006]]), arm, (260, 120), sides=9, mirror=True, flat=0.75)

    def hand(n, c0, c1, seed):
        def paint(t):
            rays = np.sin(t.c * n * math.pi) ** 2
            c = mix(np.asarray(c0, float), np.asarray(c1, float), smooth(0.15, 0.95, t.r) * (0.75 + 0.25 * noise(t.r * 9.0, t.c * 6.0, 0.0, seed)))
            c = c * (0.70 + 0.38 * rays)[..., None]
            bars = np.sin(t.r * 40.0) * 0.5 + 0.5
            c = c * (0.94 + 0.08 * bars)[..., None]
            tips = 0.13 * (1.0 - rays) + 0.05 * noise(t.c * 9.0, 0.0, 0.0, seed + 1)
            return Skin(c, 0.0009 * rays, alpha=smooth(0.999 - tips, 0.985 - tips, t.r), thin=0.25 * smooth(0.2, 0.9, t.r) * (1.0 - rays), rough=0.55)
        return paint
    f.foil("hand", W([[0, 0.474, 0.520, -0.022], [0.4, 0.520, 0.590, -0.062], [1, 0.556, 0.690, -0.104]]), W([[0, 0.428, 0.548, -0.030], [0.4, 0.434, 0.640, -0.068], [1, 0.448, 0.752, -0.106]]), W([[0, 0.036], [0.4, 0.020], [1, 0.005]]),
           hand(9, dun * 0.8, soot, 3), hand(9, sand * 0.8, dun * 0.6, 4), (150, 170), nr=8, nc=7)

    # legs: the pelvic fins, two pink stalks under the chest with a foot of rays
    f.tube("leg", T([(0.060, 0.205, -0.024), (0.076, 0.200, -0.058), (0.090, 0.212, -0.086)], True), W([[0, 0.026], [0.5, 0.0185], [0.88, 0.0150], [1, 0.0050]]), lambda t: Skin(mix(dun, pink, 0.35 + 0.5 * smooth(0.0, 0.8, t.r)) * (0.7 + 0.5 * fbm(t.r * 9.0, t.a * 7.0, 0.0, 2, 4))[..., None], 0.0005 * noise(t.r * 24.0, t.a * 12.0, 0.0, 3), rough=0.6), (90, 70), sides=8, mirror=True)
    f.foil("foot", W([[0, 0.104, 0.206, -0.080], [0.5, 0.126, 0.222, -0.098], [1, 0.146, 0.252, -0.106]]), W([[0, 0.076, 0.220, -0.082], [0.5, 0.078, 0.258, -0.100], [1, 0.086, 0.302, -0.107]]), W([[0, 0.026], [0.4, 0.014], [1, 0.004]]),
           hand(5, pink * 0.9, mix(pink, red, 0.5) * 0.85, 7), hand(5, pink, pink * 0.8, 8), (100, 100), nr=6, nc=6)

    dark = soot * 1.15
    f.fin("caudal", [[r[0]] + T([r[1:]])[0] for r in [[0, 0.965, 0.018], [0.5, 1.000, 0.039], [1, 0.965, 0.060]]], [[r[0]] + T([r[1:]])[0] for r in [[0, 1.215, -0.038], [0.25, 1.245, 0.000], [0.5, 1.252, 0.038], [0.75, 1.245, 0.076], [1, 1.215, 0.114]]],
          lambda t: fin_skin(t, 9, mix(dun * 0.75, dark, smooth(0.35, 0.95, t.r)), dun * 0.9, root=dun, split=0.55, cut=0.05, seed=3, thin=0.35, L=L), (230, 200), nr=5, flutter=0.6)
    f.back_fin("dorsal", 0.687, 0.756, [[0, 0.018, 0.034], [0.5, 0.026, 0.042], [1, 0.034, 0.026]], lambda t: fin_skin(t, 4, dun * 0.8, sand * 0.9, root=dun, seed=6, thin=0.4, L=L), (80, 70), sink=0.010, flutter=0.4)
    f.back_fin("anal", 0.806, 0.862, [[0, 0.024, 0.022], [0.5, 0.034, 0.030], [1, 0.044, 0.020]], lambda t: fin_skin(t, 4, belly * 0.8, sand, root=belly, seed=7, thin=0.5, L=L), (70, 60), below=True, sink=0.008, flutter=0.4)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#a9762f"), rgb("#5a3218"), pupil=0.46, skin=dun * 0.6, dark_top=0.25, seed=5), bulge=0.50, px=128, ball=True, aim=(0.90, 0.30, 0.30), out=0.004)
    f.save()


SPECIES = {"seahorse": seahorse, "batfish": batfish}
