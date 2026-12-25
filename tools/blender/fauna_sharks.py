"""Four more sharks of make_fauna.py: the blacktip of the mangrove bays, the silky shark of the open
sea, the tiger shark and the whale shark; and the remora that rides on them.

They use the kit of fauna_fish.py, as the sharks of fauna_big.py do: outlines in lengths of the
animal, s from the snout to the root of the tail, h up, measured on photographs of each species.
"""
import math

import numpy as np

from fauna_big import denticles, fleshy, gills, round_eye, shark_skin, shark_tail, slit_eye
from fauna_common import Skin, cells, curve, fbm, line_distance, mix, noise, path, rgb, smooth
from fauna_fish import TAU, Fish, groove, hue

RINGS = np.array([0.0005, 0.003, 0.008, 0.016, 0.027, 0.041, 0.056, 0.072, 0.088, 0.104, 0.121, 0.140, 0.161, 0.184, 0.210, 0.238, 0.268, 0.300, 0.336, 0.376, 0.42, 0.47,
                  0.52, 0.57, 0.62, 0.67, 0.72, 0.765, 0.81, 0.85, 0.885, 0.915, 0.94, 0.962, 0.982, 1.0])


def muzzle(t, c, L, first, deep, half, nose, skin, low=-0.010, power=2.2, seed=14):
    """The underside of a shark's snout: the wide arch of its mouth, `first` behind the tip, whose
    corners lie `deep` farther back and `half` to each side, a lip, and the slits of the nostrils
    at nose = (s, x). The colour, and the relief in lengths."""
    s, x = t.s, np.abs(t.P[..., 0]) / L
    under = smooth(low, low - 0.006, t.h)
    k = np.clip(x / half, 0.0, 1.2)
    arch = first + deep * k ** power
    d = (s - arch + 0.0012 * (noise(x * 90.0, 0.0, 0.0, seed + 1) - 0.5)) / np.sqrt(1.0 + (deep * power * k ** (power - 1.0) / half) ** 2)
    ends = smooth(1.03, 0.95, k)
    thin = 0.0011 + 0.0011 * smooth(1.0, 0.45, k) * (0.75 + 0.5 * noise(x * 160.0, s * 60.0, 0.0, seed))
    mouth = np.exp(-(d / thin) ** 2) * ends * under
    inner = np.exp(-(np.maximum(d, 0.0) / 0.0055) ** 2) * (d > 0.0) * smooth(1.0, 0.8, k) * under
    c = mix(c, rgb("#b9a79b"), 0.42 * inner)
    c = mix(c, np.asarray(skin) * 1.15, 0.36 * np.exp(-((d + 0.0055) / 0.0060) ** 2) * ends * under)
    c = mix(c, rgb("#3a2c28"), 0.86 * mouth)
    lean = 0.35 * (x - nose[1])
    slit = smooth(1.15, 0.70, np.hypot((s - nose[0] - lean) / 0.0045, (x - nose[1]) / 0.0085)) * smooth(0.002, -0.006, t.h)
    lid = smooth(1.15, 0.70, np.hypot((s - nose[0] + 0.006 - lean) / 0.0045, (x - nose[1] + 0.002) / 0.0060)) * smooth(0.002, -0.006, t.h)
    c = mix(c, rgb("#171615"), 0.85 * slit)
    c = mix(c, np.asarray(skin) * 1.3, 0.30 * lid)
    pores = smooth(0.24, 0.12, cells(t.x / (0.0055 * L), t.g / (0.0055 * L), 12, 0.95)[0]) * smooth(first + 0.02, 0.03, s) * (1.0 - mouth)
    c = c * (1.0 - 0.17 * pores)[..., None]
    return c, 0.0016 * inner - 0.0045 * mouth - 0.0035 * slit + 0.0012 * lid


def scars(t, c, tone, seed, n=13, front=0.24):
    """The scars of a life among others: scratches along the flanks."""
    luck = np.random.default_rng(seed)
    scar = np.zeros_like(t.s)
    for _ in range(n):
        o, a, long = np.array([luck.uniform(front, 0.92), luck.uniform(-0.03, 0.065)]), luck.uniform(-0.6, 0.6), luck.uniform(0.007, 0.028)
        way = np.array([math.cos(a), math.sin(a)]) * long
        e, at, _ = line_distance(t.s, t.h, path([o - way, o + 0.12 * np.array([-way[1], way[0]]), o + way], 7), reach=0.01)
        scar = np.maximum(scar, smooth(0.0012, 0.0004, e) * smooth(0.0, 0.25, at) * smooth(1.0, 0.7, at))
    return mix(c, tone, 0.36 * scar), -0.0004 * scar


def socket(t, c, s, h, r, pale):
    """The paler skin round an eye, and the dark fold it lies in."""
    d = np.hypot(t.s - s, (t.h - h) * 1.1)
    c = mix(c, pale, 0.16 * smooth(2.0 * r, 1.2 * r, d))
    return c * (1.0 - 0.32 * np.exp(-((d - 1.03 * r) / (0.17 * r)) ** 2))[..., None]


def fins(back, belly, dark, seed):
    """The painter of a fin: `back` above, `belly` under, the last of it (from `start` on) as dark as
    `tip` says: a cloud, or a black tip with an edge if it is `sharp`; its hind edge a little dark."""
    def fin(under=False, tip=0.45, start=0.62, sharp=False, more=0, hem=0.30):
        def paint(t):
            q = t.c if "c" in t else t.q
            c = np.broadcast_to(np.asarray(belly) * 0.96 if under else np.asarray(back), t.r.shape + (3,))
            wob = 0.10 * (noise(q * 5.0, t.r * 6.0, 0.0, seed + more) - 0.5)
            if sharp:
                edge = start + 0.5 * wob + 0.05 * (q - 0.5)
                c = mix(c, dark, 0.25 * smooth(edge - 0.16, edge, t.r))
                c = mix(c, dark, tip * smooth(edge - 0.030, edge + 0.030, t.r))
            else:
                c = mix(c, dark, tip * smooth(start, 0.99, t.r + wob))
            c = mix(c, dark, hem * smooth(0.80, 0.98, q + 0.5 * wob) * (0.3 if under else 1.0))
            return fleshy(t, c, seed=seed + more // 2)              # both faces of a pair are worn alike
        return paint
    return fin


def blacktip():
    """Blacktip shark (Carcharhinus limbatus), 1.6 m: stout, with a long pointed snout, a tall
    sickle of a first fin over the end of its pectorals and no ridge behind it, a white band that
    runs forward along its flank, and black tips to its fins, all but the anal one."""
    f = Fish("blacktip", 1.24,
             top=[[0, 0.0], [0.006, 0.0080], [0.02, 0.0142], [0.05, 0.0245], [0.09, 0.0375], [0.14, 0.0525], [0.20, 0.0710], [0.27, 0.0890], [0.34, 0.1035], [0.41, 0.1120],
                  [0.47, 0.1130], [0.55, 0.1065], [0.64, 0.0915], [0.74, 0.0700], [0.83, 0.0500], [0.91, 0.0345], [0.96, 0.0270], [1.0, 0.0290]],
             bottom=[[0, 0.0], [0.006, -0.0070], [0.02, -0.0122], [0.05, -0.0190], [0.085, -0.0275], [0.12, -0.0395], [0.17, -0.0560], [0.24, -0.0745], [0.32, -0.0890],
                     [0.41, -0.0960], [0.51, -0.0920], [0.61, -0.0770], [0.71, -0.0580], [0.80, -0.0405], [0.88, -0.0285], [0.95, -0.0215], [1.0, -0.0220]],
             wide=[[0, 0.0], [0.005, 0.0150], [0.015, 0.0255], [0.035, 0.0375], [0.065, 0.0490], [0.105, 0.0605], [0.15, 0.0710], [0.21, 0.0815], [0.29, 0.0905], [0.38, 0.0925],
                   [0.48, 0.0855], [0.58, 0.0710], [0.68, 0.0530], [0.78, 0.0360], [0.87, 0.0240], [0.94, 0.0178], [1.0, 0.0140]],
             mid=[[0, 0.0], [0.05, 0.001], [0.12, -0.002], [0.25, 0.000], [0.5, 0.004], [1.0, 0.004]], full=(2.0, 2.2), px=(1990, 830), tex=(2048, 1792), half=19, rings=RINGS)
    L = f.L
    grey, slate, pale, black = rgb("#767673"), rgb("#54544f"), rgb("#eae8e1"), rgb("#161617")
    eye = (0.0975, 0.0135, 0.0076)

    def skin(t):
        s, h = t.s, t.h
        line = curve([[0.0, -0.002], [0.06, -0.006], [0.13, -0.014], [0.22, -0.016], [0.32, -0.032], [0.45, -0.050], [0.58, -0.050], [0.68, -0.036], [0.76, -0.012], [0.84, -0.002], [1.0, -0.006]], s)
        c, below = shark_skin(t, mix(grey, slate, 0.70 * smooth(0.005, 0.095, h)), pale, line, 45, blur=0.017, wander=0.018)
        # behind its pelvic fins the white of the belly climbs the flank and runs forward along it, to
        # a point under the first fin, over a tongue of grey
        w = curve([[0.0, 0.0], [0.36, 0.0], [0.46, 0.0025], [0.58, 0.0070], [0.70, 0.0125], [0.80, 0.0120], [0.88, 0.0060], [0.94, 0.0], [1.0, 0.0]], s)
        up = curve([[0.0, 0.012], [0.36, 0.012], [0.50, 0.006], [0.66, 0.000], [0.80, 0.002], [1.0, 0.006]], s)
        off = np.abs(h - up + 0.020 * (fbm(s * 9.0, h * 14.0, 0.0, 48, 4) - 0.5)) - w
        band = smooth(0.0100, -0.0060, off) * smooth(0.0, 0.006, w)
        c = mix(c, pale * 0.94, (0.42 + 0.30 * smooth(0.46, 0.72, s)) * band * (1.0 - below))
        c = c * (1.0 - 0.10 * np.exp(-((h - up - w - 0.016) / 0.011) ** 2) * smooth(0.0, 0.006, w))[..., None]
        cut, slits = gills(t, c, 0.232, 0.0172, 0.036, -0.036, width=0.0018, lean=0.008)
        c = mix(c, cut, 0.85)
        c, face = muzzle(t, c, L, 0.086, 0.062, 0.0430, (0.043, 0.0275), grey)
        c = socket(t, c, *eye, pale * 0.9)
        lateral = np.exp(-((h - curve([[0.2, 0.034], [0.45, 0.036], [0.75, 0.024], [1.0, 0.010]], np.clip(s, 0.2, 1.0))) / 0.0012) ** 2) * smooth(0.2, 0.26, s)
        c = c * (1.0 - 0.08 * lateral)[..., None]
        c, marks = scars(t, c, rgb("#aeaca6"), 17, 9)
        c = mix(c, slate, 0.6 * smooth(0.985, 1.02, s))
        grain, tone = denticles(t, 0.0017)
        c = c * (1.0 + 0.08 * tone)[..., None]
        return Skin(c, grain + L * (slits + face + marks), rough=0.56 - 0.05 * below)

    f.body(skin, edge=(0.96, 0.80, 0.55))
    fin = fins(mix(grey, slate, 0.45), pale, black, 221)
    f.blade("dorsal", [[0, 0.402, 0.102], [0.5, 0.468, 0.104], [1, 0.538, 0.098]],
            [[0, 0.486, 0.212], [0.06, 0.508, 0.247], [0.12, 0.530, 0.268], [0.19, 0.546, 0.266], [0.36, 0.541, 0.208], [0.60, 0.545, 0.152], [0.84, 0.574, 0.118], [1, 0.592, 0.106]],
            fin(tip=0.80, start=0.85, hem=0.45), (420, 440), 0.024, nr=9, columns=21)
    f.blade("dorsal2", [[0, 0.842, 0.041], [0.5, 0.874, 0.035], [1, 0.905, 0.030]],
            [[0, 0.878, 0.072], [0.12, 0.893, 0.083], [0.25, 0.903, 0.080], [0.55, 0.913, 0.057], [0.82, 0.938, 0.040], [1, 0.955, 0.035]], fin(more=1, tip=0.90, start=0.66, sharp=True), (190, 150), 0.014)
    f.blade("anal", [[0, 0.836, -0.032], [0.5, 0.867, -0.028], [1, 0.898, -0.023]],
            [[0, 0.869, -0.071], [0.13, 0.884, -0.084], [0.26, 0.893, -0.079], [0.56, 0.900, -0.051], [0.83, 0.921, -0.035], [1, 0.936, -0.030]], fin(more=2, tip=0.0, hem=0.0), (190, 150), 0.013)

    def tail(t):
        c = np.broadcast_to(mix(grey, slate, 0.40), t.r.shape + (3,))
        c = mix(c, pale * 0.9, 0.40 * smooth(0.012, -0.040, t.h) * smooth(0.9, 0.3, t.r))
        hem = smooth(0.90, 1.0, t.r + 0.05 * (noise(t.q * 14.0, 0.0, 0.0, 231) - 0.5)) * smooth(0.16, 0.34, t.q)
        c = mix(c, black, 0.85 * np.maximum(hem, smooth(0.180, 0.200, t.h)))
        k = t.h + 0.010 * (noise(t.q * 40.0, t.r * 8.0, 0.0, 233) - 0.5)
        return fleshy(t, mix(c, black, 0.92 * smooth(-0.068, -0.079, k)), seed=227)

    shark_tail(f, tail, (430, 480), upper=0.285, rise=0.205, lower=0.135, drop=0.108, fork=0.060, hp=0.026, thick=0.024)
    # its pectorals: long, hooked, pointed, with a black tip under each (limb 1 of the shader)
    f.foil("pectoral", [[0, 0.044, 0.292, -0.050], [0.2, 0.086, 0.314, -0.061], [0.5, 0.147, 0.357, -0.078], [0.78, 0.202, 0.412, -0.095], [0.94, 0.231, 0.455, -0.104], [1, 0.239, 0.480, -0.106]],
           [[0, 0.044, 0.398, -0.055], [0.14, 0.078, 0.413, -0.062], [0.32, 0.106, 0.413, -0.069], [0.6, 0.156, 0.434, -0.083], [0.86, 0.214, 0.475, -0.099], [1, 0.2395, 0.489, -0.106]],
           [[0, 0.022], [0.4, 0.014], [0.85, 0.006], [1, 0.0015]], fin(more=4, tip=0.55, start=0.80), fin(True, 0.95, 0.835, True, more=5), (450, 320), sway=[[0, 0.0], [0.10, 0.35], [0.25, 1.0], [1, 1.0]], limb=1.0)
    f.foil("pelvic", [[0, 0.022, 0.658, -0.051], [0.5, 0.050, 0.680, -0.061], [1, 0.070, 0.714, -0.068]], [[0, 0.018, 0.742, -0.042], [0.5, 0.046, 0.736, -0.058], [1, 0.071, 0.723, -0.068]],
           [[0, 0.010], [0.6, 0.006], [1, 0.0015]], fin(more=6, tip=0.75, start=0.80, sharp=True), fin(True, 0.90, 0.80, True, more=7), (190, 170), nr=7)
    root(f, 0.345, -0.050)
    f.eye(*eye, lambda t: slit_eye(t, rgb("#8d8a7c"), slate * 0.6, tilt=0.10, width=0.34), bulge=0.36, px=140)
    f.save()


def root(f, s, h):
    """Prints the place its pectorals turn about, for Fauna.SWIM."""
    P, _ = f.skin(np.array(s), np.array(h))
    print("  %s: limb_fore Vector3(%.4f, %.4f, %.4f)" % (f.name, P[0], P[2], -P[1]))


def silky():
    """Silky shark (Carcharhinus falciformis), 2.5 m: slim and smooth, golden bronze over white,
    with a small round first fin set behind its long, narrow pectorals, a second one that is hardly
    more than its trailing tip, and a low ridge between the two."""
    f = Fish("silky", 1.96,
             top=[[0, 0.0], [0.006, 0.0088], [0.02, 0.0152], [0.05, 0.0248], [0.10, 0.0375], [0.16, 0.0500], [0.23, 0.0615], [0.31, 0.0715], [0.39, 0.0785], [0.46, 0.0805],
                  [0.55, 0.0765], [0.65, 0.0655], [0.75, 0.0510], [0.85, 0.0370], [0.93, 0.0270], [0.965, 0.0240], [1.0, 0.0270]],
             bottom=[[0, 0.0], [0.006, -0.0078], [0.02, -0.0130], [0.05, -0.0195], [0.09, -0.0280], [0.13, -0.0395], [0.18, -0.0505], [0.25, -0.0610], [0.33, -0.0690], [0.42, -0.0715],
                     [0.52, -0.0680], [0.62, -0.0580], [0.71, -0.0450], [0.80, -0.0325], [0.88, -0.0235], [0.95, -0.0190], [1.0, -0.0200]],
             wide=[[0, 0.0], [0.005, 0.0172], [0.015, 0.0290], [0.035, 0.0405], [0.065, 0.0505], [0.105, 0.0585], [0.15, 0.0640], [0.21, 0.0690], [0.29, 0.0730], [0.38, 0.0735],
                   [0.48, 0.0685], [0.58, 0.0585], [0.68, 0.0450], [0.78, 0.0320], [0.87, 0.0220], [0.94, 0.0167], [1.0, 0.0135]],
             mid=[[0, 0.0], [0.05, 0.002], [0.12, 0.000], [0.25, 0.002], [0.5, 0.003], [1.0, 0.004]], full=(2.0, 2.2), px=(1990, 800), tex=(2048, 1792), half=19, rings=RINGS)
    L = f.L
    bronze, umber, pale, dark = rgb("#726753"), rgb("#403a31"), rgb("#ebe7dd"), rgb("#24211e")
    eye = (0.1040, 0.0100, 0.0088)

    def skin(t):
        s, h, x = t.s, t.h, np.abs(t.P[..., 0]) / L
        line = curve([[0.0, -0.003], [0.06, -0.008], [0.13, -0.015], [0.22, -0.014], [0.32, -0.018], [0.45, -0.024], [0.62, -0.024], [0.80, -0.013], [1.0, -0.008]], s)
        c, below = shark_skin(t, mix(bronze, umber, 0.85 * smooth(-0.005, 0.070, h)), pale, line, 65, blur=0.020, wander=0.012)
        band = np.exp(-((h - curve([[0.0, 0.0], [0.36, -0.004], [0.60, 0.002], [0.90, 0.010], [1.0, 0.010]], s)) / 0.0075) ** 2) * smooth(0.33, 0.50, s) * smooth(0.88, 0.70, s)
        c = mix(c, pale * 0.80, 0.24 * band)
        cut, slits = gills(t, c, 0.250, 0.0150, 0.024, -0.024, width=0.0015, lean=0.006)
        c = mix(c, cut, 0.80)
        c, face = muzzle(t, c, L, 0.084, 0.066, 0.0440, (0.041, 0.0290), bronze)
        c = socket(t, c, *eye, pale * 0.8)
        lateral = np.exp(-((h - curve([[0.2, 0.030], [0.45, 0.030], [0.75, 0.020], [1.0, 0.009]], np.clip(s, 0.2, 1.0))) / 0.0011) ** 2) * smooth(0.2, 0.26, s)
        c = c * (1.0 - 0.08 * lateral)[..., None]
        c, marks = scars(t, c, rgb("#a89e8c"), 27, 8)
        c = mix(c, umber, 0.6 * smooth(0.985, 1.02, s))
        grain, tone = denticles(t, 0.0014)
        c = c * (1.0 + 0.05 * tone)[..., None]
        keel = np.exp(-(x / 0.0026) ** 2) * smooth(0.59, 0.63, s) * smooth(0.88, 0.84, s) * (h > 0.0)            # the ridge between its fins
        # smooth as silk: it shines more than the others
        return Skin(c, 0.6 * grain + L * (slits + face + marks + 0.0018 * keel), rough=0.47 - 0.04 * below, silver=0.10 * (1.0 - below))

    f.body(skin, edge=(0.96, 0.80, 0.55))
    fin = fins(mix(bronze, umber, 0.55), pale, dark, 241)
    f.blade("dorsal", [[0, 0.442, 0.072], [0.5, 0.500, 0.071], [1, 0.558, 0.067]],
            [[0, 0.508, 0.119], [0.08, 0.526, 0.142], [0.17, 0.548, 0.155], [0.28, 0.567, 0.153], [0.42, 0.573, 0.127], [0.62, 0.577, 0.097], [0.85, 0.606, 0.075], [1, 0.628, 0.068]],
            fin(tip=0.25), (400, 330), 0.022, nr=9, columns=21)
    f.blade("dorsal2", [[0, 0.860, 0.033], [0.5, 0.884, 0.030], [1, 0.906, 0.027]],
            [[0, 0.880, 0.045], [0.14, 0.889, 0.050], [0.30, 0.901, 0.047], [0.58, 0.926, 0.037], [0.82, 0.958, 0.031], [1, 0.984, 0.029]], fin(more=1, tip=0.4), (220, 90), 0.011)
    f.blade("anal", [[0, 0.848, -0.022], [0.5, 0.878, -0.020], [1, 0.906, -0.017]],
            [[0, 0.875, -0.044], [0.14, 0.888, -0.053], [0.30, 0.898, -0.047], [0.60, 0.918, -0.031], [0.84, 0.946, -0.023], [1, 0.966, -0.021]], fin(more=2, tip=0.45), (200, 110), 0.011)

    def tail(t):
        c = np.broadcast_to(mix(bronze, umber, 0.50), t.r.shape + (3,))
        c = mix(c, pale * 0.8, 0.22 * smooth(0.010, -0.030, t.h) * smooth(0.6, 0.2, t.r))
        return fleshy(t, mix(c, dark, 0.35 * smooth(0.75, 1.0, t.r + 0.05 * (noise(t.q * 14.0, 0.0, 0.0, 251) - 0.5))), seed=247)

    shark_tail(f, tail, (420, 480), upper=0.262, rise=0.200, lower=0.120, drop=0.108, fork=0.058, hp=0.025, thick=0.022)
    # long, narrow sickles, dusky at the tips
    f.foil("pectoral", [[0, 0.036, 0.284, -0.038], [0.2, 0.086, 0.308, -0.049], [0.5, 0.158, 0.357, -0.066], [0.78, 0.222, 0.421, -0.083], [0.94, 0.254, 0.469, -0.091], [1, 0.262, 0.496, -0.093]],
           [[0, 0.036, 0.376, -0.042], [0.14, 0.076, 0.394, -0.049], [0.32, 0.114, 0.402, -0.058], [0.6, 0.172, 0.434, -0.071], [0.86, 0.235, 0.484, -0.086], [1, 0.2625, 0.504, -0.093]],
           [[0, 0.020], [0.4, 0.013], [0.85, 0.0055], [1, 0.0015]], fin(more=4, tip=0.45), fin(True, 0.75, more=5, start=0.74), (480, 300), sway=[[0, 0.0], [0.10, 0.35], [0.25, 1.0], [1, 1.0]], limb=1.0)
    f.foil("pelvic", [[0, 0.020, 0.664, -0.041], [0.5, 0.044, 0.683, -0.050], [1, 0.060, 0.712, -0.055]], [[0, 0.016, 0.736, -0.034], [0.5, 0.040, 0.730, -0.047], [1, 0.061, 0.720, -0.055]],
           [[0, 0.009], [0.6, 0.006], [1, 0.0015]], fin(more=6), fin(True, 0.35, more=7), (180, 160), nr=7)
    root(f, 0.332, -0.038)
    f.eye(*eye, lambda t: slit_eye(t, rgb("#a39c86"), umber * 0.6, tilt=0.08, width=0.38), bulge=0.38, px=150)
    f.save()


def tiger():
    """Tiger shark (Galeocerdo cuvier), 4 m: a massive head, broad and blunt, with a big round eye
    and long furrows at the corners of a wide mouth; a body that tapers to a long thin tail, and
    down its flanks the bars it was born with, faded."""
    def keels(s, a, x, h):
        """The low keel on each side of the root of its tail."""
        return x + 0.0070 * np.exp(-(a / 0.20) ** 2) * smooth(0.84, 0.95, s) * smooth(1.05, 1.01, s), h

    f = Fish("tiger_shark", 3.10,
             top=[[0, 0.0], [0.004, 0.0130], [0.014, 0.0238], [0.035, 0.0370], [0.07, 0.0530], [0.12, 0.0700], [0.18, 0.0865], [0.25, 0.1015], [0.32, 0.1120], [0.39, 0.1165],
                  [0.46, 0.1135], [0.55, 0.1010], [0.65, 0.0815], [0.75, 0.0600], [0.85, 0.0410], [0.93, 0.0300], [0.965, 0.0262], [1.0, 0.0280]],
             bottom=[[0, 0.0], [0.004, -0.0120], [0.014, -0.0208], [0.035, -0.0315], [0.06, -0.0440], [0.095, -0.0615], [0.14, -0.0785], [0.20, -0.0945], [0.28, -0.1065], [0.37, -0.1100],
                     [0.47, -0.1030], [0.58, -0.0825], [0.68, -0.0595], [0.78, -0.0400], [0.87, -0.0270], [0.95, -0.0205], [1.0, -0.0205]],
             wide=[[0, 0.0], [0.003, 0.0290], [0.010, 0.0470], [0.025, 0.0670], [0.05, 0.0840], [0.085, 0.0970], [0.13, 0.1055], [0.19, 0.1105], [0.27, 0.1115], [0.36, 0.1065],
                   [0.46, 0.0935], [0.57, 0.0730], [0.68, 0.0520], [0.78, 0.0340], [0.87, 0.0230], [0.94, 0.0180], [1.0, 0.0155]],
             mid=[[0, 0.0], [0.05, 0.002], [0.12, 0.000], [0.25, -0.004], [0.5, 0.002], [1.0, 0.004]], full=(2.12, 2.45), px=(1990, 900), tex=(2048, 2048), half=21,
             rings=np.concatenate([[0.0004, 0.002, 0.005, 0.010, 0.018, 0.029], RINGS[5:]]))
    L = f.L
    grey, olive, pale, ink = rgb("#77786f"), rgb("#575850"), rgb("#e4e2d8"), rgb("#262723")
    eye = (0.0760, 0.0190, 0.0078)

    def bars(s, h, u, v):
        """Its stripes: blots that run together into bars across its back and flanks, `s` along it and
        `h` up; u, v the same place in metres over the skin."""
        wob = 0.62 * (fbm(s * 12.0, h * 14.0, 0.0, 85, 4) - 0.5) * 2.0
        k = s / 0.0310 + wob + 0.7 * h / 0.10
        row = np.floor(k)
        bar = smooth(0.42, 0.06, np.abs(k - row - 0.5))
        blot = smooth(0.36, 0.66, fbm(u / 0.115 + row * 3.1, v / 0.070, 0.0, 86, 3))
        return bar * (0.32 + 0.68 * blot)

    def skin(t):
        s, h, x = t.s, t.h, np.abs(t.P[..., 0]) / L
        line = curve([[0.0, -0.004], [0.05, -0.014], [0.12, -0.030], [0.22, -0.034], [0.32, -0.044], [0.45, -0.050], [0.62, -0.040], [0.80, -0.020], [1.0, -0.010]], s)
        c, below = shark_skin(t, mix(grey, olive, 0.75 * smooth(0.0, 0.095, h)), pale, line, 75, blur=0.013, wander=0.022)
        # darkest behind the gills, faint on the belly's edge
        on = smooth(0.20, 0.36, s) * smooth(-0.045, 0.015, h) * smooth(1.0, 0.94, s)
        marks_ = bars(s, h, t.x, t.g)
        c = mix(c, ink, 0.32 * marks_ * on * (1.0 - below))
        c = mix(c, pale * 0.80, 0.12 * (1.0 - marks_) * on * (1.0 - below))
        cloud = fbm(t.x / 0.10, t.g / 0.08, 0.0, 87, 4) - 0.5                          # the head is mottled, without bars
        c = c * (1.0 + 0.24 * cloud * smooth(0.34, 0.20, s))[..., None]
        cut, slits = gills(t, c, 0.222, 0.0190, 0.032, -0.036, width=0.0017, lean=0.008)
        c = mix(c, cut, 0.80)
        c, face = muzzle(t, c, L, 0.045, 0.092, 0.0900, (0.021, 0.0410), grey, low=-0.006, power=2.6)
        # the furrows at the corners of its mouth, that run forward to under the eye
        fold, _, near = groove(t, [(0.139, -0.0460), (0.128, -0.0365), (0.108, -0.0290), (0.086, -0.0245)], 0.0015, 0.20)
        c = c * (1.0 - 0.55 * fold)[..., None]
        c = socket(t, c, *eye, pale * 0.7)
        slot = smooth(1.2, 0.6, np.hypot((s - 0.108) / 0.0045, (h - 0.0185) / 0.0014))              # the spiracle, a slit behind the eye
        c = mix(c, ink, 0.7 * slot)
        lateral = np.exp(-((h - curve([[0.2, 0.036], [0.45, 0.034], [0.75, 0.022], [1.0, 0.008]], np.clip(s, 0.2, 1.0))) / 0.0010) ** 2) * smooth(0.2, 0.26, s)
        c = c * (1.0 - 0.10 * lateral)[..., None]
        c, marks = scars(t, c, rgb("#b3b1a5"), 37, 22, front=0.10)
        c = mix(c, olive, 0.6 * smooth(0.985, 1.02, s))
        grain, tone = denticles(t, 0.0024)
        c = c * (1.0 + 0.10 * tone)[..., None]
        ridge = np.exp(-(x / 0.0030) ** 2) * smooth(0.60, 0.64, s) * smooth(0.86, 0.82, s) * (h > 0.0)
        return Skin(c, grain + L * (slits + face + marks + 0.0018 * ridge - 0.0025 * fold - 0.002 * slot + 0.0008 * np.exp(-(near / 0.004) ** 2)), rough=0.60 - 0.05 * below)

    f.body(skin, edge=(0.96, 0.80, 0.55), carve=keels)

    fin = fins(mix(grey, olive, 0.55), pale, ink, 261)

    def striped(paint):
        """The bars go on up the fins of its back and into its tail."""
        def over(t):
            k = paint(t)
            k.color = k.color * (1.0 - 0.14 * bars(t.s, t.h, t.s * L, t.h * L) * smooth(1.0, 0.5, t.r))[..., None]
            return k
        return over

    f.blade("dorsal", [[0, 0.392, 0.106], [0.5, 0.462, 0.106], [1, 0.532, 0.096]],
            [[0, 0.482, 0.190], [0.07, 0.507, 0.222], [0.14, 0.531, 0.235], [0.23, 0.545, 0.228], [0.42, 0.543, 0.177], [0.64, 0.551, 0.135], [0.86, 0.582, 0.107], [1, 0.606, 0.094]],
            striped(fin(tip=0.30)), (440, 400), 0.026, nr=9, columns=21)
    f.blade("dorsal2", [[0, 0.836, 0.042], [0.5, 0.872, 0.036], [1, 0.908, 0.030]],
            [[0, 0.874, 0.070], [0.12, 0.890, 0.079], [0.26, 0.902, 0.075], [0.56, 0.918, 0.054], [0.83, 0.948, 0.038], [1, 0.968, 0.033]], striped(fin(more=1, tip=0.4)), (210, 140), 0.014)
    f.blade("anal", [[0, 0.856, -0.028], [0.5, 0.884, -0.024], [1, 0.912, -0.020]],
            [[0, 0.884, -0.057], [0.13, 0.900, -0.069], [0.27, 0.908, -0.062], [0.57, 0.916, -0.040], [0.84, 0.938, -0.029], [1, 0.953, -0.026]], fin(more=2, tip=0.3), (190, 130), 0.013)

    def tail(t):
        c = np.broadcast_to(mix(grey, olive, 0.50), t.r.shape + (3,))
        c = mix(c, pale * 0.8, 0.30 * smooth(0.010, -0.040, t.h) * smooth(0.8, 0.2, t.r))
        c = mix(c, ink, 0.45 * smooth(0.80, 1.0, t.r + 0.05 * (noise(t.q * 14.0, 0.0, 0.0, 271) - 0.5)))
        return fleshy(t, mix(c, ink, 0.45 * smooth(0.13, 0.19, t.h)), seed=267)

    shark_tail(f, striped(tail), (480, 480), upper=0.325, rise=0.205, lower=0.128, drop=0.106, fork=0.052, hp=0.025, thick=0.022)
    f.foil("pectoral", [[0, 0.056, 0.284, -0.058], [0.2, 0.100, 0.304, -0.069], [0.5, 0.164, 0.345, -0.086], [0.78, 0.216, 0.394, -0.101], [0.94, 0.242, 0.433, -0.108], [1, 0.248, 0.456, -0.110]],
           [[0, 0.056, 0.400, -0.063], [0.14, 0.094, 0.414, -0.070], [0.32, 0.124, 0.415, -0.077], [0.6, 0.174, 0.428, -0.090], [0.86, 0.227, 0.457, -0.104], [1, 0.2485, 0.467, -0.110]],
           [[0, 0.026], [0.4, 0.016], [0.85, 0.007], [1, 0.0018]], fin(more=4, tip=0.40), fin(True, 0.55, more=5, start=0.80), (470, 340), sway=[[0, 0.0], [0.10, 0.35], [0.25, 1.0], [1, 1.0]], limb=1.0)
    f.foil("pelvic", [[0, 0.026, 0.652, -0.050], [0.5, 0.056, 0.675, -0.060], [1, 0.078, 0.710, -0.067]], [[0, 0.020, 0.738, -0.041], [0.5, 0.050, 0.733, -0.056], [1, 0.079, 0.720, -0.067]],
           [[0, 0.011], [0.6, 0.007], [1, 0.0018]], fin(more=6), fin(True, 0.4, more=7), (200, 180), nr=7)
    root(f, 0.338, -0.062)

    def iris(t):
        """Big, dark and round, a thin pale ring about it."""
        d = np.hypot(t.ex, t.ey * 1.04)
        c = rgb("#4a463a") * (0.55 + 0.7 * fbm(np.arctan2(t.ey, t.ex) * 6.0, d * 3.0, 0.0, 9, 3))[..., None]
        c = mix(c, np.array([0.004, 0.005, 0.006]), smooth(0.70, 0.60, np.hypot(t.ex * 1.12, t.ey)))
        c = mix(c, rgb("#8d8b7e"), 0.75 * np.exp(-((d - 0.90) / 0.055) ** 2))
        c = mix(c, olive * 0.45, smooth(0.96, 1.05, d))
        return Skin(c, 0.0, alpha=smooth(1.062, 1.035, np.hypot(t.ex, t.ey)), rough=mix(0.12, 0.5, smooth(0.92, 1.02, d)))

    f.eye(*eye, iris, bulge=0.40, px=150)
    f.save()


class Stamps:
    """Dots laid one by one on a painted patch, round on the skin itself however the texture is
    stretched there."""

    def __init__(self, t, L):
        self.t, self.L = t, L
        self.mask = np.zeros(t.s.shape)
        self.du = np.linalg.norm(np.gradient(t.P, axis=0), axis=-1) / L            # lengths to a texel
        self.dv = np.linalg.norm(np.gradient(t.P, axis=1), axis=-1) / L
        self.wob = noise(t.P[..., 1] / (0.0042 * L) + 7.0, (t.P[..., 2] + 1.7 * t.P[..., 0]) / (0.0042 * L), 0.0, 303) - 0.5

    def at(self, s, g):
        """The texel at (s, g): along the body, and lengths round it from its widest line."""
        i = int(np.searchsorted(self.t.s[:, 0], s))
        i = min(max(i, 0), self.t.s.shape[0] - 1)
        j = int(np.searchsorted(self.t.g[i], g * self.L))
        return i, min(max(j, 0), self.t.s.shape[1] - 1)

    def free(self, i, j, r):
        """Whether there is nothing yet within r of a texel."""
        a, b = int(r / max(self.du[i, j], 1e-6)) + 1, int(r / max(self.dv[i, j], 1e-6)) + 1
        return self.mask[max(i - a, 0):i + a + 1, max(j - b, 0):j + b + 1].max() < 0.2

    def dot(self, i, j, r, strength=1.0, soft=0.30):
        a, b = r * 1.5 / max(self.du[i, j], 1e-6), r * 1.5 / max(self.dv[i, j], 1e-6)
        a, b = int(min(a, 260)) + 2, int(min(b, 260)) + 2
        box = (slice(max(i - a, 0), i + a + 1), slice(max(j - b, 0), j + b + 1))
        d = np.linalg.norm(self.t.P[box] - self.t.P[i, j], axis=-1) / (self.L * r) + 0.36 * self.wob[box]
        self.mask[box] = np.maximum(self.mask[box], strength * smooth(1.0 + 0.5 * soft, 1.0 - soft, d))


def whale_shark():
    """Whale shark (Rhincodon typus), 11.5 m, the largest fish there is: a broad flat head with the
    mouth right across its front and tiny eyes behind the corners of it, five tall gill slits,
    three ridges along each flank, and on the slate of its back rows of pale spots between pale
    bars, crowded into a cloud of small dots on the head: no two have the same."""
    LIP = -0.0120                                       # how high its mouth runs, right through the tip of the snout
    ridge = [[[0.0, 1.16], [0.16, 1.14], [0.60, 1.04], [1.0, 0.90]], [[0.0, 0.74], [0.18, 0.72], [0.60, 0.62], [1.0, 0.44]], [[0.0, 0.34], [0.22, 0.32], [0.60, 0.20], [0.84, 0.03], [1.0, 0.0]]]
    from_ = (0.13, 0.17, 0.24)

    def carve(s, a, x, h):
        """The ridges (the lowest grows into the keel of its tail), the hollow round the eye, and the
        slit of the mouth, that runs along the widest line of its face."""
        out = np.zeros_like(s)
        for k in range(3):
            tall = 0.0030 * smooth(from_[k], from_[k] + 0.10, s) * smooth(1.04, 0.98, s)
            tall = tall + (0.0130 * smooth(0.74, 0.96, s) * smooth(1.05, 1.0, s) if k == 2 else 0.0)
            out = out + tall * np.exp(-((a - curve(ridge[k], s)) / 0.13) ** 2)
        x = x + out * np.cos(a)
        h = h + out * np.sin(a)
        gape = np.exp(-(a / 0.055) ** 2) * smooth(0.046, 0.030, s)
        return x - 0.0045 * gape * smooth(0.0, 0.010, s), h, s + 0.0060 * gape * smooth(0.034, 0.008, s)

    rings = np.array([0.0003, 0.0012, 0.0028, 0.0052, 0.0085, 0.013, 0.019, 0.026, 0.034, 0.042, 0.051, 0.062, 0.076, 0.093, 0.112, 0.133, 0.157, 0.184, 0.214, 0.247, 0.283, 0.322, 0.365, 0.41, 0.46,
                      0.51, 0.56, 0.61, 0.66, 0.71, 0.755, 0.80, 0.84, 0.875, 0.905, 0.93, 0.952, 0.97, 0.986, 1.0])
    f = Fish("whale_shark", 9.6,
             top=[[0, LIP], [0.0020, 0.0040], [0.0060, 0.0130], [0.014, 0.0230], [0.030, 0.0370], [0.055, 0.0530], [0.09, 0.0700], [0.13, 0.0850], [0.18, 0.0985], [0.24, 0.1090], [0.32, 0.1180],
                  [0.42, 0.1230], [0.52, 0.1215], [0.60, 0.1130], [0.70, 0.0890], [0.80, 0.0630], [0.89, 0.0400], [0.95, 0.0280], [1.0, 0.0260]],
             bottom=[[0, LIP], [0.0020, -0.0250], [0.0060, -0.0320], [0.014, -0.0385], [0.030, -0.0455], [0.055, -0.0525], [0.09, -0.0600], [0.13, -0.0675], [0.18, -0.0750], [0.26, -0.0835],
                     [0.36, -0.0870], [0.46, -0.0830], [0.57, -0.0730], [0.68, -0.0610], [0.79, -0.0480], [0.88, -0.0355], [0.95, -0.0265], [1.0, -0.0250]],
             wide=[[0, 0.0], [0.0010, 0.0320], [0.0030, 0.0500], [0.0070, 0.0635], [0.015, 0.0750], [0.030, 0.0855], [0.055, 0.0942], [0.09, 0.1010], [0.13, 0.1070], [0.18, 0.1110], [0.25, 0.1135],
                   [0.32, 0.1125], [0.41, 0.1070], [0.51, 0.0965], [0.61, 0.0815], [0.71, 0.0630], [0.81, 0.0445], [0.89, 0.0315], [0.95, 0.0250], [1.0, 0.0205]],
             mid=[[0, LIP], [0.015, LIP], [0.05, LIP], [0.10, -0.008], [0.20, 0.000], [0.4, 0.004], [0.8, 0.004], [1.0, 0.003]], full=(2.15, 2.6), px=(3960, 1330), tex=(4096, 2048), half=29, rings=rings, head=1.35)
    L = f.L
    slate, night, brown, white, dot_ = rgb("#434d50"), rgb("#2b3438"), rgb("#5b554a"), rgb("#dfdfd8"), rgb("#dfe4dc")
    eye = (0.0445, -0.0150, 0.0034)
    luck = np.random.default_rng(11)

    def columns():
        """Where the columns of spots stand, closer together toward the tail."""
        s, out = 0.292, []
        while s < 0.985:
            out.append(s)
            s += float(np.interp(s, [0.28, 0.45, 0.62, 0.80, 0.98], [0.036, 0.047, 0.052, 0.038, 0.027])) * luck.uniform(0.92, 1.08)
        return out

    def pattern(t):
        """Its spots and bars: how pale each texel is."""
        ink = Stamps(t, L)
        girth = lambda s: (np.interp(s, t.s[:, 0], t.g[:, 0]) / L, np.interp(s, t.s[:, 0], t.g[:, -1]) / L)        # to the middle of its belly, of its back
        edge = lambda s: curve([[0.0, -0.012], [0.06, -0.026], [0.14, -0.042], [0.25, -0.058], [0.45, -0.062], [0.62, -0.050], [0.80, -0.028], [1.0, -0.012]], np.asarray(s))
        stand = columns()
        # the trunk: rows of spots, the largest low on its flank, small on its back
        for n, s in enumerate(stand):
            low, high = girth(s)
            g = float(edge(s)) + 0.006 * luck.random()
            row = 0
            step = 0.0395 * float(np.interp(s, [0.3, 0.6, 1.0], [1.0, 1.0, 0.52]))
            while g < high - 0.004:
                r = float(np.interp(g / high, [-1.0, 0.0, 0.45, 1.0], [0.0062, 0.0068, 0.0054, 0.0030])) * float(np.interp(s, [0.3, 0.6, 1.0], [0.95, 1.0, 0.58]))
                i, j = ink.at(s + luck.normal(0.0, 0.0035), g + luck.normal(0.0, 0.0028))
                ink.dot(i, j, r * luck.uniform(0.80, 1.18), 1.0 if luck.random() > 0.06 else 0.4)
                g += step * float(np.interp(g / high, [0.0, 1.0], [1.0, 0.62])) * luck.uniform(0.88, 1.12)
                row += 1
        # between two columns a thin bar, from its back down to the edge of the belly, that sways,
        # breaks, and now and then turns into a row of dots or closes round a spot
        for a, b in zip([stand[0] - 0.036] + stand[:-1], stand):
            low, high = girth(0.5 * (a + b))
            g, end = high * 0.97, float(edge(0.5 * (a + b))) - 0.004 + 0.030 * luck.random()
            off, turn = 0.0, luck.uniform(-1.0, 1.0)
            wide = 0.0017 * float(np.interp(a, [0.3, 0.6, 1.0], [1.0, 1.0, 0.65]))
            on = 1.0
            while g > end:
                turn += luck.normal(0.0, 0.22) - 0.10 * turn - 45.0 * off * 0.25
                off = min(max(off + 0.00042 * turn, -0.0085), 0.0085)
                if luck.random() < 0.030:
                    on = 0.0 if on > 0.0 else 1.0
                if on > 0.0 or luck.random() < 0.10:
                    i, j = ink.at(0.5 * (a + b) + off, g)
                    ink.dot(i, j, wide * (0.80 + 0.45 * noise(np.array(g * 90.0), np.array(a * 50.0), 0.0, 5)), 0.55 * float(smooth(end, end + 0.025, g)), soft=0.55)
                g -= 0.0017
        # behind the gills and over the pectorals the bars go to pieces: short worms and dots, each
        # as far as it finds free skin
        for _ in range(170):
            s, g = luck.uniform(0.238, 0.296), luck.uniform(-0.060, 0.135)
            a, long = luck.uniform(1.15, 2.0), luck.uniform(0.0, 0.034)
            way = []
            while len(way) <= long / 0.0014 and ink.free(*ink.at(s, g), 0.0075):
                way.append(ink.at(s, g))
                s, g, a = s + 0.0014 * math.cos(a), g + 0.0014 * math.sin(a), a + luck.normal(0.0, 0.07)
            for i, j in way:
                ink.dot(i, j, 0.0018 if len(way) > 3 else 0.0036, 0.70, soft=0.5)
        # the head: hundreds of dots, each kept clear of the rest, smaller toward the snout
        kept = []
        for _ in range(9000):
            s = luck.uniform(0.0, 1.0) ** 1.35 * 0.262
            low, high = girth(s)
            g = luck.uniform(max(low, float(edge(s)) - 0.010), high)
            i, j = ink.at(s, g)
            p = t.P[i, j] / L
            room = float(np.interp(s, [0.0, 0.03, 0.12, 0.25], [0.0066, 0.0082, 0.0110, 0.0150]))
            if any(abs(p[1] - q[1]) < room and np.dot(p - q, p - q) < room * room for q in kept[-900:]):
                continue
            if s > 0.225 and not ink.free(i, j, 0.0050):
                continue
            kept.append(p)
            r = room * luck.uniform(0.24, 0.34)
            ink.dot(i, j, r, luck.uniform(0.72, 1.0) * float(smooth(edge(s) - 0.016, edge(s) + 0.004, g)))
        print("  whale_shark: %d columns, %d dots on the head" % (len(stand), len(kept)))
        return ink.mask

    def skin(t):
        s, h, x, g = t.s, t.h, np.abs(t.P[..., 0]) / L, t.g / L
        line = curve([[0.0, -0.030], [0.03, -0.034], [0.08, -0.042], [0.16, -0.055], [0.28, -0.068], [0.42, -0.066], [0.55, -0.056], [0.64, -0.040], [0.76, -0.022], [0.90, -0.013], [1.0, -0.010]], s)
        low = smooth(0.020, -0.045, h) * smooth(0.16, 0.30, s)
        back = mix(mix(slate, night, 0.55 * smooth(0.0, 0.10, h)), brown, 0.55 * low)
        back = mix(back, white * 0.72, 0.34 * smooth(0.040, 0.004, h - line))
        c, below = shark_skin(t, back, white, line, 95, blur=0.016, wander=0.016)
        cloud = fbm(t.x / 0.34, t.g / 0.26, 0.0, 97, 4) - 0.5
        c = c * (1.0 + 0.30 * cloud * (1.0 - 0.7 * below))[..., None]
        # dark lines along the ridges
        crest = np.zeros_like(s)
        for k in range(3):
            d = (t.f - curve(ridge[k], s)) * np.maximum(0.5 * (f.top(s) - f.bottom(s)), 0.02)
            on = smooth(from_[k], from_[k] + 0.08, s)
            crest = crest + on * np.exp(-(d / 0.0024) ** 2)
            c = c * (1.0 - 0.22 * on * np.exp(-((d + 0.006) / 0.008) ** 2) * (1.0 - below))[..., None]
        pale = pattern(t)
        c = mix(c, dot_, 0.80 * pale * (1.0 - 0.75 * below))
        # five tall slits, each with a fold of skin before it
        slits = np.zeros_like(s)
        for k in range(5):
            at = 0.151 + 0.0245 * k
            top, foot = 0.050 - 0.002 * k, (-0.058, -0.060, -0.058, -0.040, -0.026)[k]
            cut, _, _ = groove(t, [(at + 0.012, top), (at + 0.004, 0.5 * top), (at, 0.4 * foot), (at + 0.005, foot)], 0.0016, 0.14)
            front = np.exp(-((s - at - 0.004 + 0.0060) / 0.0070) ** 2) * smooth(foot, foot + 0.02, h) * smooth(top, top - 0.02, h)
            c = c * (1.0 - 0.72 * cut)[..., None]
            slits = slits + 0.0011 * front - 0.0032 * cut
        # the mouth right across its front: dark between two pale lips
        wide_ = np.abs(g) + 0.0010 * (noise(t.x * 9.0, x * 90.0, 0.0, 104) - 0.5)
        on = smooth(0.043, 0.036, s)
        mouth = smooth(0.0030, 0.0014, wide_) * on
        lips = np.exp(-((wide_ - 0.0058) / 0.0030) ** 2) * on
        c = mix(c, mix(slate, white, 0.45), 0.34 * lips)
        c = mix(c, rgb("#0f1213"), 0.94 * mouth)
        nose = smooth(1.2, 0.7, np.hypot((x - 0.054) / 0.0055, (g - 0.0090) / 0.0024)) * smooth(0.024, 0.016, s)            # a slit on the upper lip
        c = mix(c, rgb("#111516"), 0.85 * nose)
        d = np.hypot(s - eye[0], (h - eye[1]) * 1.1)
        c = c * (1.0 - 0.45 * np.exp(-((d - 0.0042) / 0.0011) ** 2))[..., None]
        folds = np.cos(np.minimum(d, 0.02) * 2400.0) * smooth(0.0110, 0.0060, d) * smooth(0.0036, 0.0046, d)
        hole = smooth(1.15, 0.75, np.hypot((s - 0.0640) / 0.0030, (h + 0.0105) / 0.0036))                               # the spiracle
        c = mix(c, rgb("#0d1011"), 0.92 * hole)
        c, marks = scars(t, c, rgb("#99a09d"), 57, 26, front=0.05)
        c = mix(c, night, 0.6 * smooth(0.985, 1.02, s))
        grain, tone = denticles(t, 0.0060)
        fine = noise(t.x / 0.011, t.g / 0.011, 0.0, 106) - 0.5
        c = c * (1.0 + 0.10 * tone + 0.07 * fine)[..., None]
        return Skin(c, 0.8 * grain + 0.0006 * fine + 0.0010 * pale + L * (slits + 0.0011 * crest + 0.0008 * lips - 0.0030 * mouth - 0.002 * nose - 0.0020 * hole + 0.00018 * folds + marks), rough=0.60 - 0.05 * below)

    f.body(skin, edge=(0.96, 0.80, 0.55), carve=carve)

    def fin(under=False, seed=0, dots=0.0, size=0.030, back=None):
        """Dark above, sown with spots of about `size` as far out as `dots` says."""
        def paint(t):
            q = t.c if "c" in t else t.q
            c = np.broadcast_to(white * 0.93 if under else (mix(slate, night, 0.45) if back is None else back), t.r.shape + (3,))
            c = c * (1.0 + 0.34 * (fbm(t.r * 5.0, q * 4.0, 0.0, seed + 3, 4) - 0.5))[..., None]
            if under:
                c = mix(c, slate, 0.65 * smooth(0.70, 1.0, t.r + 0.16 * (noise(q * 4.0, t.r * 5.0, 0.0, seed) - 0.5)))
            a, b = (t.P[..., 0], t.P[..., 1]) if "c" in t else (t.s * L, t.h * L)
            if dots > 0.0 and not under:
                d, _, who, _, _ = cells(a / (size * L), b / (size * L), seed, 0.62)
                wob = 0.09 * (noise(a / 0.05, b / 0.05, 0.0, seed + 5) - 0.5)
                spot = smooth(0.245, 0.165, d / (0.75 + 0.55 * who) + wob) * smooth(dots + 0.12, dots - 0.12, t.r + 0.18 * (who - 0.5)) * smooth(0.02, 0.09, q)
                c = mix(c, dot_, 0.80 * spot)
            c = mix(c, night, 0.35 * smooth(0.82, 0.98, q) * (0.3 if under else 1.0))
            return fleshy(t, c, seed=281 + seed)
        return paint

    f.blade("dorsal", [[0, 0.560, 0.110], [0.5, 0.632, 0.103], [1, 0.705, 0.082]],
            [[0, 0.638, 0.163], [0.06, 0.663, 0.186], [0.13, 0.687, 0.197], [0.22, 0.705, 0.192], [0.36, 0.707, 0.165], [0.60, 0.708, 0.126], [0.84, 0.726, 0.095], [1, 0.738, 0.083]],
            fin(dots=0.62, size=0.0235), (620, 430), 0.030, nr=9, columns=21)
    f.blade("dorsal2", [[0, 0.822, 0.051], [0.5, 0.855, 0.042], [1, 0.888, 0.033]],
            [[0, 0.856, 0.077], [0.13, 0.872, 0.086], [0.28, 0.883, 0.082], [0.58, 0.889, 0.059], [0.84, 0.902, 0.044], [1, 0.912, 0.038]], fin(seed=1, dots=0.35, size=0.018), (240, 190), 0.018)
    f.blade("anal", [[0, 0.812, -0.039], [0.5, 0.843, -0.034], [1, 0.874, -0.030]],
            [[0, 0.844, -0.067], [0.13, 0.859, -0.078], [0.28, 0.869, -0.073], [0.58, 0.875, -0.051], [0.84, 0.888, -0.038], [1, 0.896, -0.034]], fin(seed=2, back=mix(slate, white, 0.62)), (220, 180), 0.016)
    # a tall tail, both lobes narrow, with no notch in the upper one
    f.blade("tail", [[0, 0.955, -0.020], [0.35, 0.985, -0.005], [0.7, 0.985, 0.012], [1, 0.945, 0.025]],
            [[0, 1.058, -0.132], [0.05, 1.090, -0.148], [0.13, 1.099, -0.116], [0.25, 1.086, -0.056], [0.37, 1.082, -0.008], [0.49, 1.098, 0.042], [0.63, 1.131, 0.108], [0.78, 1.169, 0.176], [0.90, 1.199, 0.228], [1.0, 1.212, 0.254]],
            fin(seed=3, dots=0.34, size=0.0225), (620, 560), 0.030, nr=11, columns=25)
    f.foil("pectoral", [[0, 0.092, 0.202, -0.046], [0.2, 0.140, 0.228, -0.061], [0.5, 0.208, 0.280, -0.084], [0.78, 0.264, 0.342, -0.106], [0.94, 0.291, 0.388, -0.117], [1, 0.297, 0.411, -0.120]],
           [[0, 0.092, 0.328, -0.052], [0.14, 0.132, 0.346, -0.062], [0.32, 0.162, 0.342, -0.074], [0.6, 0.216, 0.362, -0.093], [0.86, 0.272, 0.399, -0.113], [1, 0.2975, 0.419, -0.120]],
           [[0, 0.030], [0.4, 0.019], [0.85, 0.008], [1, 0.002]], fin(seed=4, dots=1.05, size=0.0215), fin(True, seed=5), (740, 440), sway=[[0, 0.0], [0.10, 0.35], [0.25, 1.0], [1, 1.0]], limb=1.0)
    f.foil("pelvic", [[0, 0.030, 0.585, -0.063], [0.5, 0.068, 0.613, -0.077], [1, 0.096, 0.656, -0.087]], [[0, 0.022, 0.698, -0.052], [0.5, 0.062, 0.692, -0.071], [1, 0.097, 0.668, -0.087]],
           [[0, 0.012], [0.6, 0.008], [1, 0.002]], fin(seed=6, dots=0.45, size=0.020, back=mix(slate, white, 0.45)), fin(True, seed=7), (300, 260), nr=7)
    root(f, 0.265, -0.050)

    def ball(t):
        """A tiny dark eye in a ring of wrinkled skin."""
        d = np.hypot(t.ex, t.ey)
        c = rgb("#3b3a35") * (0.6 + 0.7 * fbm(np.arctan2(t.ey, t.ex) * 6.0, d * 3.0, 0.0, 9, 3))[..., None]
        c = mix(c, np.array([0.004, 0.005, 0.006]), smooth(0.60, 0.48, d))
        c = mix(c, rgb("#a7aca6"), 0.55 * np.exp(-((d - 0.86) / 0.07) ** 2))
        c = mix(c, night * 0.8, smooth(0.93, 1.03, d))
        return Skin(c, 0.0, alpha=smooth(1.062, 1.035, d), rough=mix(0.12, 0.5, smooth(0.90, 1.0, d)))

    f.eye(*eye, ball, bulge=0.62, px=130, out=0.0004)
    f.save()


def remora():
    """Remora (Remora remora), 45 cm: a dark, stout little fish with a flat head and on it the disc
    with which it holds on to sharks, mantas and turtles: a back fin turned into a row of slats."""
    disc = (0.150, 0.150, 0.066)                      # the middle of the disc, half its length and its width

    def flat(s, a, x, h):
        return x, np.where(a > 0.0, np.minimum(h, 0.056 + 0.05 * smooth(0.32, 0.45, s) + 0.010 * np.sin(a)), h)

    f = Fish("remora", 0.38,
             top=[[0, 0.012], [0.006, 0.024], [0.02, 0.034], [0.05, 0.044], [0.10, 0.054], [0.18, 0.062], [0.28, 0.070], [0.38, 0.076], [0.50, 0.076], [0.64, 0.064], [0.78, 0.046], [0.90, 0.032], [1.0, 0.030]],
             bottom=[[0, 0.012], [0.006, 0.002], [0.02, -0.010], [0.05, -0.024], [0.10, -0.040], [0.18, -0.058], [0.28, -0.070], [0.40, -0.075], [0.52, -0.070], [0.66, -0.052], [0.80, -0.034], [0.92, -0.024], [1.0, -0.024]],
             wide=[[0, 0.0], [0.006, 0.030], [0.02, 0.046], [0.05, 0.060], [0.10, 0.070], [0.18, 0.076], [0.28, 0.076], [0.40, 0.068], [0.54, 0.054], [0.68, 0.038], [0.82, 0.022], [0.93, 0.013], [1.0, 0.009]],
             mid=[[0, 0.012], [0.1, 0.022], [0.25, 0.016], [0.5, 0.004], [1.0, 0.003]], full=(2.5, 2.1), px=(900, 380), tex=(1024, 768), half=13)
    L = f.L
    slate, dusk, belly = rgb("#5a5751"), rgb("#33312e"), rgb("#7b766d")

    def skin(t):
        s, h, x = t.s, t.h, np.abs(t.P[..., 0]) / L
        c = mix(mix(slate, dusk, smooth(-0.02, 0.05, h)), belly, 0.7 * smooth(-0.02, -0.06, h))
        c = c * (0.85 + 0.35 * hue(t, 14, 5.0) + 0.24 * (fbm(t.x / 0.007, t.g / 0.007, 0.0, 15, 3) - 0.5))[..., None]
        a, b = (s - disc[0]) / disc[1], x / disc[2]
        inside = np.hypot(a, b)
        up = smooth(0.030, 0.042, h)
        plate = smooth(1.0, 0.95, inside) * up
        slat = np.sin((s + 0.10 * x) * TAU / 0.0148) * smooth(0.92, 0.84, inside) * smooth(0.02, 0.10, b)
        rim = np.exp(-((inside - 0.97) / 0.045) ** 2) * up
        c = mix(c, rgb("#8f8a80"), 0.55 * plate)
        c = c * (1.0 + 0.45 * slat * plate)[..., None]
        c = mix(c, rgb("#a29c90"), 0.6 * rim)
        c = c * (1.0 - 0.5 * plate * smooth(0.06, 0.0, b))[..., None]
        gill, _, _ = groove(t, [(0.225, 0.020), (0.245, 0.000), (0.240, -0.030), (0.215, -0.052)], 0.0035, 0.2)
        mouth, _, _ = groove(t, [(0.002, 0.012), (0.03, 0.008), (0.062, 0.000)], 0.0035, 0.3)
        c = c * (1.0 - 0.5 * gill - 0.6 * mouth)[..., None]
        return Skin(c, L * (0.004 * rim + 0.003 * slat * plate - 0.004 * gill - 0.004 * mouth), rough=0.52)

    f.body(skin, carve=flat)

    def fin(t):
        return Skin(mix(dusk, slate, 0.3 + 0.5 * noise(t.q * 34.0, t.r * 2.0, 0.0, 5))[..., :], 0.0004 * np.sin(t.q * 34.0 * TAU), alpha=smooth(1.0, 0.985, t.r), thin=0.25 * smooth(0.1, 0.6, t.r), rough=0.5)

    f.back_fin("dorsal", 0.56, 0.93, [[0, 0.03, 0.020], [0.10, 0.055, 0.066], [0.25, 0.060, 0.070], [0.6, 0.050, 0.044], [1, 0.045, 0.026]], fin, (300, 110))
    f.back_fin("anal", 0.56, 0.92, [[0, 0.03, 0.020], [0.10, 0.055, 0.064], [0.25, 0.060, 0.066], [0.6, 0.050, 0.042], [1, 0.045, 0.024]], fin, (300, 110), below=True)
    f.fin("tail", [[0, 0.985, -0.022], [0.5, 0.995, 0.003], [1, 0.985, 0.028]], [[0, 1.150, -0.092], [0.2, 1.165, -0.050], [0.5, 1.155, 0.003], [0.8, 1.165, 0.056], [1, 1.150, 0.098]], fin, (180, 200))
    f.paired_fin("pectoral", 0.265, 0.006, (0.012, -0.044), [[0, 0.11, 0.55], [0.35, 0.145, 0.25], [0.7, 0.130, -0.10], [1, 0.085, -0.45]], fin, (150, 130), open_=0.55)
    f.paired_fin("pelvic", 0.300, -0.062, (0.050, -0.004), [[0, 0.10, -0.12], [0.5, 0.10, 0.02], [1, 0.07, 0.10]], fin, (120, 90), open_=0.25)
    f.eye(0.082, 0.014, 0.0125, lambda t: round_eye(t, dusk, (0.55, 0.47, 0.30), 0.55), bulge=0.35, px=90)
    f.save()


SPECIES = {"blacktip": blacktip, "silky": silky, "tiger_shark": tiger, "whale_shark": whale_shark, "remora": remora}
