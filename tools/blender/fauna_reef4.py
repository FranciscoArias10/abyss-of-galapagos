"""Six fish that live beside the rocks and over them, for make_fauna.py: the white salema and the
burrito grunt, that rest by day in dense schools, the yellow-tailed mullet of the sandy shallows,
the Pacific dog snapper with its fangs, and two jacks: the bigeye trevally, that whirls in great
schools, and the black jack of the drop-offs.

Built with the kit of fauna_fish.py (Fish), from outlines measured on photographs.
"""
from types import SimpleNamespace

import numpy as np

from fauna_common import Skin, curve, fbm, line_distance, mix, noise, path, rgb, smooth
from fauna_fish import (RINGS, Fish, behind, eye_skin, face, fin_skin, forked_tail, hue, nape, scaly, shaded, shingle, silver_side)
from fauna_reef2 import blots, swath

# more places along the head, for the great foreheads that are seen from near
BROW = np.sort(np.concatenate([RINGS, 0.5 * (RINGS[4:13] + RINGS[5:14])]))


def sickle(f, name, a, b, lobe, low, painter, px, below=False, sink=0.010, part=0.30, flutter=0.30, columns=25, bow=0.16):
    """The fin of a fast swimmer, from a to b along the back (or under the belly): a lobe like the
    blade of a sickle, lobe = (how far back its tip leans, how tall it stands), and a low hem
    behind it. part: how much of its foot the lobe takes. The painter gets q evenly along the foot,
    as the rays stand, and the lobe's own share as t.lobe (its tip lies about 0.1)."""
    q = np.linspace(0.0, 1.0, columns)
    way = [[0.0, 0.0], [0.25, 0.42 * part], [0.5, part], [0.75, part + 0.46 * (1.0 - part)], [1.0, 1.0]]
    s = a + (b - a) * curve(way, q)
    lean = curve([[0.0, 0.24 * lobe[0]], [0.09, lobe[0]], [0.20, 0.74 * lobe[0]], [0.33, 0.46 * lobe[0]], [0.46, 0.29 * lobe[0]], [0.60, 0.20 * lobe[0]], [0.9, 0.032], [1.0, 0.040]], q)
    tall = curve([[0.0, 0.20 * lobe[1]], [0.09, lobe[1]], [0.20, 0.60 * lobe[1]], [0.33, 0.30 * lobe[1] + 0.20 * low], [0.46, 0.10 * lobe[1] + 0.75 * low], [0.60, low], [0.9, 0.80 * low], [1.0, 0.55 * low]], q)
    foot = f.bottom(s) + sink if below else f.top(s) - sink
    tip = foot - sink - tall if below else foot + sink + tall
    f.fin(name, np.column_stack([q, s, foot]), np.column_stack([q, s + lean, tip]),
          lambda t: painter(SimpleNamespace(q=np.clip(curve(way, t.q), 0.0, 1.0), r=t.r, lobe=t.q)), px, nr=6, columns=columns, flutter=flutter, bow=bow)


def glassy(painter, flank, shine, show=0.62):
    """A fin that lies along the flank and is as thin as wet glass: through its web shows what is
    behind it, flank (its colour there) with its silver (shine), and only the rays stand out."""
    def paint(t):
        k = painter(t)
        web = k.thin / max(float(np.max(k.thin)), 1e-3)
        k.color = mix(k.color, flank * 0.90, show * web)
        k.silver = shine * (0.35 + 0.60 * web)
        return k
    return paint


def level(f, t):
    """How high on its flank a texel lies: -1 the belly, 0 the widest line, 1 the back."""
    m, up, dn = f.middle(t.s), f.top(t.s), f.bottom(t.s)
    return np.where(t.h > m, (t.h - m) / np.maximum(up - m, 1e-4), (t.h - m) / np.maximum(m - dn, 1e-4))


def lunate(f, tip, spread, fork, painter, root, px=(300, 420), soft=0.30, hollow=1.20):
    """The tail of a fish that is never still: two narrow lobes with their tips at s = tip, h =
    +-spread, on a thin root, and a hollow hem between them."""
    a, b = root
    m = 0.5 * (a + b)
    rows = []
    for q in (0.0, 0.05, 0.12, 0.22, 0.34, 0.43, 0.5):
        k = 1.0 - 2.0 * q
        rows.append([q, fork + (tip - fork) * k ** hollow - (0.010 if q == 0.0 else 0.0), m - spread * k ** 0.95])
    rows += [[1.0 - r[0], r[1], 2.0 * m - r[2]] for r in rows[-2::-1]]
    f.fin("tail", [[0, 0.968, a], [0.5, 1.0, m], [1, 0.968, b]], rows, painter, px, nr=7, ripple=0.003, flutter=soft, columns=21, bow=0.09)


def armour(s, h, line, wide, n):
    """The bony shields along the side of a jack: line (s, h) of their keels, wide [way along it,
    half their height], n of them. How much a texel is shield, and how near its keel (0..1)."""
    d, at, _ = line_distance(s, h, path(line, 60), 0.03)
    k = at * n
    k = k - np.floor(k)
    half = np.interp(at, *np.asarray(wide, float).T) * (0.42 + 0.58 * (1.0 - np.abs(2.0 * k - 1.05) ** 1.5))
    on = smooth(half + 0.0011, half - 0.0009, d) * smooth(0.0, 0.012, at) * smooth(1.0, 0.992, at)
    return on, np.clip(1.0 - d / np.maximum(half, 1e-4), 0.0, 1.0) * on, k


def filmed(k, t, color, much=0.45, slit=0.40):
    """The lids of clear fat of a mullet or a jack: a film over the front and the back of its eye,
    open in an upright slit."""
    d = np.hypot(t.ex, t.ey)
    k.color = mix(k.color, color, much * smooth(slit, slit + 0.25, np.abs(t.ex) + 0.18 * np.abs(t.ey)) * smooth(1.03, 0.94, d))
    return k


# --------------------------------------------------------------- white salema ---

def white_salema():
    """White salema (Xenichthys agassizii), ~18 cm, that lives nowhere but in Galápagos: a slim
    steel-grey spindle with a great dark eye close behind its snout, fine rows of scales, two back
    fins, clear white fins below and a grey swallow's tail with a dark mark at its root."""
    eye = (0.128, 0.008, 0.0415)
    f = Fish("white_salema", 0.150,
             top=[[0, 0.004], [0.010, 0.015], [0.025, 0.028], [0.05, 0.045], [0.10, 0.068], [0.15, 0.085], [0.20, 0.099], [0.25, 0.111], [0.30, 0.121], [0.35, 0.129], [0.41, 0.135], [0.47, 0.136], [0.54, 0.132],
                  [0.61, 0.125], [0.68, 0.114], [0.74, 0.099], [0.80, 0.079], [0.85, 0.058], [0.90, 0.042], [0.95, 0.035], [1.0, 0.037]],
             bottom=[[0, -0.006], [0.010, -0.017], [0.025, -0.031], [0.05, -0.050], [0.10, -0.080], [0.15, -0.101], [0.20, -0.115], [0.25, -0.126], [0.30, -0.133], [0.36, -0.138], [0.43, -0.140], [0.52, -0.139],
                     [0.60, -0.135], [0.66, -0.129], [0.71, -0.120], [0.76, -0.106], [0.81, -0.090], [0.86, -0.073], [0.91, -0.061], [0.96, -0.057], [1.0, -0.059]],
             wide=[[0, 0.008], [0.015, 0.021], [0.06, 0.041], [0.13, 0.056], [0.25, 0.067], [0.40, 0.069], [0.56, 0.058], [0.72, 0.039], [0.86, 0.025], [0.95, 0.019], [1.0, 0.015]],
             full=(2.0, 2.0), px=(1000, 400), head=1.8, tex=(1024, 768))
    L = f.L
    slate, steel, silver, white = rgb("#4a565f"), rgb("#78858d"), rgb("#a9b3b8"), rgb("#d3d8d9")
    dusk, clear, bone = rgb("#3b4248"), rgb("#c3cacc"), rgb("#838d92")

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 33, 6.0)
        body = nape(t, 0.17, 0.25, 0.14)
        edge, along, across, r1, r2, glint = silver_side(t, f, 31, 71, 0.90, bare=body)
        c = mix(silver, steel, 0.90 * smooth(-0.035, 0.085, h + 0.030 * (cloud - 0.5)))
        c = mix(c, slate, 0.80 * smooth(0.070, 0.128, h + 0.012 * (cloud - 0.5)))
        c = mix(c, white, 0.85 * smooth(-0.045, -0.115, h))
        c = c * (0.86 + 0.24 * r1)[..., None]
        # a fine dark thread runs between one row of its scales and the next
        seam = smooth(0.50, 0.92, np.abs(across)) * body
        c = c * (1.0 - 0.24 * seam * smooth(-0.125, -0.040, h))[..., None]
        # and here and there over the shoulders a scale that throws the light back
        flash = smooth(0.62, 0.90, r2) * smooth(0.75, 0.35, edge) * body * smooth(0.02, 0.06, h) * smooth(0.60, 0.35, s)
        c = mix(c, white * 1.05, 0.50 * flash)
        # the head: dusky over the brow and the snout, mother-of-pearl on the cheek
        head = mix(silver, white, np.clip(0.25 + 1.1 * (cloud - 0.5) + 0.4 * smooth(0.0, -0.05, h), 0, 1))
        head = mix(head, slate, 0.85 * smooth(0.010, 0.045, h - 0.22 * (s - 0.10)))
        head = mix(head, dusk, 0.75 * smooth(0.075, 0.020, s) * smooth(-0.045, -0.005, h))
        c = mix(head * (0.90 + 0.20 * cloud)[..., None], c, body)
        c = mix(c, dusk * 1.2, 0.50 * smooth(0.970, 1.012, s))
        c = shaded(t, c, 0.80, 1.02, 0.08)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, 0.002), (0.012, -0.007), (0.034, -0.024), (0.052, -0.041)], lips=rgb("#777f83"), lip=0.0048, gape=0.0011,
                         jaw=[(0.016, -0.003), (0.040, -0.020), (0.064, -0.042)], jaw_w=(0.0040, 0.0080),
                         lid=[(0.232, 0.066), (0.268, 0.036), (0.277, -0.006), (0.256, -0.056), (0.198, -0.096)],
                         pre=[(0.206, 0.026), (0.218, -0.018), (0.204, -0.056), (0.160, -0.080)], nostril=[(0.056, 0.030), (0.065, 0.034)], cheek=0.0120)
        height = height + shingle(edge, along, across, r1, r2, L * 0.021, 0.6) * body
        shine = mix(0.40 + 0.25 * cloud, 0.62 * glint + 0.16, body) * (1.0 - 0.55 * smooth(0.05, 0.12, h))
        return Skin(c, height, rough=0.35 + 0.12 * smooth(0.03, 0.11, h), silver=np.clip(shine, 0, 0.78))

    f.body(skin)

    def plain(n, spines, seed, notch=0.35, dark=0.30):
        def paint(t):
            k = fin_skin(t, n, clear, bone, steel, spines=spines, notch=notch, L=L, thin=1.0, seed=seed)
            k.color = mix(k.color, dusk, dark * smooth(0.80, 0.98, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.388, 0.600, [[0, 0.018, 0.028], [0.12, 0.042, 0.090], [0.28, 0.058, 0.126], [0.48, 0.052, 0.090], [0.72, 0.036, 0.044], [0.90, 0.026, 0.018], [1.0, 0.015, 0.008]], plain(10, 10, 2), (240, 120))
    f.back_fin("dorsal2", 0.635, 0.855, [[0, 0.020, 0.014], [0.10, 0.055, 0.052], [0.24, 0.056, 0.064], [0.50, 0.050, 0.050], [0.80, 0.046, 0.030], [1.0, 0.036, 0.016]], plain(18, 1, 3), (220, 76))
    f.back_fin("anal", 0.630, 0.855, [[0, 0.018, 0.014], [0.12, 0.052, 0.062], [0.26, 0.044, 0.076], [0.50, 0.046, 0.054], [0.80, 0.046, 0.030], [1.0, 0.036, 0.016]], plain(18, 3, 5, dark=0.0), (220, 84), below=True)

    def tail(t):
        k = fin_skin(t, 17, rgb("#8d989e"), rgb("#5b666c"), steel * 0.9, L=L, thin=0.85, split=0.20, cut=0.02, seed=4)
        k.color = mix(k.color, dusk * 0.8, 0.85 * smooth(0.13, 0.05, np.abs(t.q - 0.5)) * smooth(0.66, 0.35, t.r))      # the mark at its root
        k.color = mix(k.color, dusk, 0.35 * smooth(0.90, 0.99, t.r))
        return k

    forked_tail(f, 1.225, 0.160, 1.105, tail, root=(-0.056, 0.034))

    def paired(t):
        return fin_skin(t, 14, clear * 1.05, rgb("#a2abaf"), silver, L=L, thin=1.0, seed=6)

    f.paired_fin("pectoral", 0.300, -0.036, (0.012, -0.036), [[0, 0.205, 0.24], [0.3, 0.172, 0.10], [0.65, 0.108, -0.10], [1, 0.055, -0.42]], glassy(paired, rgb("#a0a9ae"), 0.47), (110, 170), open_=0.46, tilt=0.1)
    f.paired_fin("pelvic", 0.352, -0.126, (0.030, -0.004), [[0, 0.150, -0.40], [0.4, 0.128, -0.30], [1, 0.050, -0.15]], paired, (80, 120), open_=0.20, tilt=0.1, flutter=0.35)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#737b7f"), rgb("#949c9e"), pupil=0.645, skin=slate, glow=rgb("#c9cdc2"), rim=rgb("#aeb5b6"), dark_top=0.25, silver=0.50), px=160)
    f.save()


# -------------------------------------------------------------- burrito grunt ---

def burrito():
    """Burrito grunt (Anisotremus espinozai), ~35 cm: a high arched back and a steep brow over a
    small mouth with thick pale lips; silver-white, a dark mark on every scale of its upper half
    that makes a fine net, a golden-ringed eye, and olive-yellow fins and tail."""
    eye = (0.132, 0.108, 0.0335)
    f = Fish("burrito", 0.285,
             top=[[0, 0.012], [0.008, 0.037], [0.020, 0.069], [0.040, 0.106], [0.07, 0.142], [0.10, 0.170], [0.15, 0.209], [0.20, 0.241], [0.25, 0.266], [0.30, 0.284], [0.35, 0.294], [0.41, 0.298], [0.48, 0.292],
                  [0.55, 0.277], [0.62, 0.254], [0.69, 0.223], [0.75, 0.187], [0.81, 0.143], [0.86, 0.102], [0.90, 0.077], [0.95, 0.063], [1.0, 0.061]],
             bottom=[[0, -0.012], [0.008, -0.025], [0.025, -0.035], [0.06, -0.045], [0.10, -0.053], [0.15, -0.064], [0.20, -0.077], [0.26, -0.092], [0.33, -0.107], [0.42, -0.120], [0.52, -0.127], [0.62, -0.129],
                     [0.70, -0.125], [0.76, -0.113], [0.82, -0.092], [0.87, -0.068], [0.92, -0.052], [0.96, -0.048], [1.0, -0.050]],
             wide=[[0, 0.010], [0.015, 0.024], [0.06, 0.045], [0.13, 0.066], [0.24, 0.083], [0.38, 0.087], [0.52, 0.077], [0.68, 0.054], [0.82, 0.032], [0.92, 0.021], [1.0, 0.017]],
             full=(1.75, 2.05), px=(1000, 620), head=1.6, tex=(1024, 1024))
    L = f.L
    silver, ash, white, ink = rgb("#bcc4c6"), rgb("#8f9ba0"), rgb("#e0e4e3"), rgb("#26282d")
    brow, olive, gold = rgb("#65727a"), rgb("#777330"), rgb("#9c8f30")
    lid = [(0.258, 0.168), (0.298, 0.118), (0.313, 0.062), (0.303, 0.012), (0.270, -0.032), (0.208, -0.060)]

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 33, 6.0)
        soft = mix(0.010, 0.050, smooth(0.13, 0.20, h))
        body = smooth(-soft * 0.4, soft, behind(t, [(0.160, 0.235), (0.205, 0.200)] + lid))
        edge, along, across, r1, r2 = scaly(t, f, 28, 0.80, cover=1.26, seed=73, bare=body)
        net = smooth(0.025, 0.075, h + 0.028 * (cloud - 0.5) + 0.05 * smooth(0.55, 0.85, s)) * smooth(0.985, 0.90, s)
        c = mix(white, silver, smooth(-0.10, 0.02, h))
        c = mix(c, ash, 0.55 * smooth(0.08, 0.27, h + 0.03 * (cloud - 0.5)))
        c = c * (0.93 + 0.13 * r1)[..., None]
        # every scale of the upper half is dark where it comes out from under the one before
        size = 0.82 + 0.42 * r1 + 0.30 * (cloud - 0.5)
        spot = smooth(0.80, 0.36, np.hypot(across * 0.98 + 0.16 * along, (along + 0.24) * 0.86) / size) * body
        c = mix(c, ink, (0.66 + 0.30 * r2) * spot * net * mix(0.50, 1.0, smooth(0.20, 0.36, s)))
        # lower down only a faint row of shadows
        c = c * (1.0 - 0.13 * smooth(0.62, 0.95, edge) * body * (1.0 - net))[..., None]
        # the stalk of its tail turns yellow
        c = mix(c, mix(gold, white, 0.35 * smooth(0.02, -0.03, h)), 0.72 * smooth(0.835, 0.985, s + 0.05 * (cloud - 0.5) + 0.03 * (r1 - 0.5)))
        # the head: bare, blue-grey over the brow, white on the cheek
        head = mix(white, silver, np.clip(0.30 + 1.0 * (cloud - 0.5), 0, 1))
        head = mix(head, brow, 0.88 * smooth(-0.015, 0.045, h - 0.085 - 0.62 * (s - 0.085)))
        head = mix(head, brow * 1.15, 0.55 * smooth(0.075, 0.025, s) * smooth(0.010, 0.030, h))
        c = mix(head * (0.92 + 0.16 * cloud)[..., None], c, body)
        c = shaded(t, c, 0.84, 1.02, 0.07)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, 0.000), (0.012, -0.007), (0.034, -0.018), (0.054, -0.028)], lips=rgb("#cbc5bf"), lip=0.0125, gape=0.0011, lid=lid,
                         pre=[(0.214, 0.086), (0.230, 0.034), (0.222, -0.012), (0.176, -0.044)], nostril=[(0.072, 0.092), (0.083, 0.102)], cheek=0.0120, creases=(1.55, 1.95), deep=0.75)
        hem = swath(s, h, [(0.290, 0.132, 0.0010), (0.313, 0.080, 0.0026), (0.314, 0.030, 0.0030), (0.292, -0.012, 0.0024), (0.262, -0.038, 0.0008)], soft=0.0013, ragged=0.004)
        c = mix(c, ink, 0.80 * hem)
        height = height + shingle(edge, along, across, r1, r2, L * 0.026, 0.5) * body
        bright = mix(0.40 * (0.45 + 0.8 * r2) * smooth(0.9, 0.3, edge), 0.36, 1.0 - body) * (1.0 - 0.6 * smooth(0.10, 0.25, h)) + 0.10
        return Skin(c, height, rough=0.38, silver=np.clip(bright, 0.0, 0.55) * (1.0 - 0.8 * spot * net) * (1.0 - hem))

    f.body(skin)
    web, ray = rgb("#837d36"), rgb("#58541c")

    def yellow(n, spines, seed, dusky=0.0, thin=0.8):
        def paint(t):
            k = fin_skin(t, n, web, ray, mix(olive, silver, 0.35), spines=spines, notch=0.30, L=L, thin=thin, seed=seed)
            k.color = mix(k.color, gold, 0.55 * smooth(0.15, 0.70, t.r))
            k.color = mix(k.color, rgb("#6d6f58"), dusky * smooth(0.70, 0.40, t.q))                # the spines are greyer than the soft rays
            k.color = mix(k.color, rgb("#5a571f"), 0.35 * smooth(0.90, 0.99, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.335, 0.905, [[0, 0.05, 0.010], [0.05, 0.085, 0.032], [0.16, 0.110, 0.046], [0.34, 0.095, 0.034], [0.52, 0.062, 0.026], [0.64, 0.066, 0.052], [0.80, 0.080, 0.074], [0.93, 0.070, 0.054], [1.0, 0.040, 0.022]],
               yellow(29, 12, 2, dusky=0.75), (460, 100))
    f.back_fin("anal", 0.715, 0.868, [[0, 0.02, 0.016], [0.14, 0.055, 0.060], [0.38, 0.072, 0.064], [0.80, 0.066, 0.046], [1.0, 0.035, 0.020]], yellow(12, 3, 3), (170, 90), below=True)

    def tail(t):
        k = fin_skin(t, 17, rgb("#8f8730"), rgb("#625c1c"), rgb("#9c924c"), L=L, thin=0.75, split=0.20, cut=0.015, seed=4)
        k.color = mix(k.color, gold, 0.45 * smooth(0.1, 0.5, t.r))
        k.color = mix(k.color, rgb("#6a651c"), 0.45 * smooth(0.92, 0.995, t.r))
        return k

    forked_tail(f, 1.245, 0.186, 1.135, tail, root=(-0.046, 0.057), px=(260, 250))
    f.paired_fin("pectoral", 0.337, 0.046, (0.014, -0.056), [[0, 0.310, 0.12], [0.25, 0.280, 0.02], [0.6, 0.180, -0.16], [1, 0.080, -0.50]],
                 glassy(lambda t: fin_skin(t, 17, rgb("#a5a35c"), rgb("#76752f"), silver, L=L, thin=0.92, seed=6), rgb("#969c9f"), 0.18, 0.42), (150, 210), open_=0.34, tilt=0.1)
    f.paired_fin("pelvic", 0.392, -0.108, (0.032, -0.004), [[0, 0.195, -0.28], [0.4, 0.165, -0.20], [1, 0.060, -0.08]], yellow(6, 1, 8), (100, 130), open_=0.20, tilt=0.1, flutter=0.35)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#c9c6b4"), rgb("#aeab92"), pupil=0.53, skin=rgb("#5a666c"), glow=rgb("#d9bf52"), rim=rgb("#b39f4c"), dark_top=0.28, silver=0.5), px=150)
    f.save()


# --------------------------------------------------------------------- mullet ---

def mullet():
    """Yellow-tailed mullet (Mugil galapagensis), ~38 cm, the "lisa rabo amarillo" of Galápagos:
    a round grey fish with a broad flat head, lids of clear fat over its eyes, large scales in
    rows with a dark dash on each, two short back fins far apart, and a yellow tail."""
    eye = (0.081, 0.013, 0.0215)
    f = Fish("mullet", 0.310,
             top=[[0, 0.008], [0.010, 0.021], [0.025, 0.033], [0.05, 0.045], [0.10, 0.063], [0.15, 0.080], [0.20, 0.094], [0.25, 0.105], [0.30, 0.113], [0.36, 0.120], [0.43, 0.124], [0.50, 0.125], [0.57, 0.123],
                  [0.64, 0.118], [0.71, 0.112], [0.78, 0.101], [0.84, 0.085], [0.90, 0.069], [0.95, 0.060], [1.0, 0.057]],
             bottom=[[0, -0.006], [0.010, -0.016], [0.025, -0.027], [0.05, -0.042], [0.10, -0.064], [0.15, -0.080], [0.20, -0.092], [0.25, -0.102], [0.30, -0.110], [0.37, -0.118], [0.45, -0.122], [0.55, -0.123],
                     [0.65, -0.121], [0.72, -0.115], [0.78, -0.102], [0.84, -0.085], [0.90, -0.066], [0.95, -0.054], [1.0, -0.050]],
             wide=[[0, 0.016], [0.010, 0.032], [0.03, 0.045], [0.07, 0.058], [0.13, 0.070], [0.22, 0.080], [0.34, 0.085], [0.48, 0.081], [0.62, 0.067], [0.76, 0.046], [0.88, 0.030], [0.95, 0.022], [1.0, 0.018]],
             full=(2.45, 2.2), px=(1000, 470), head=1.7, tex=(1024, 832))
    L = f.L
    back, grey, silver, white = rgb("#46525a"), rgb("#7b8788"), rgb("#b2bab6"), rgb("#dcdeda")
    dash, brass, yellow = rgb("#2f3436"), rgb("#b0a27a"), rgb("#988639")
    lid = [(0.190, 0.080), (0.234, 0.056), (0.254, 0.014), (0.250, -0.034), (0.216, -0.072), (0.158, -0.083)]

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 33, 6.0)
        # the scales run on over the head as far as the snout, smaller, and stop at the cheek
        body = smooth(-0.004, 0.010, behind(t, lid))
        body = np.maximum(body, smooth(0.030, 0.050, h - 0.20 * (s - 0.10)) * smooth(0.05, 0.10, s))
        edge, along, across, r1, r2 = scaly(t, f, 16, 0.93, cover=1.24, seed=75, bare=body)
        c = mix(silver, grey, 0.85 * smooth(-0.045, 0.055, h + 0.02 * (cloud - 0.5)))
        c = mix(c, back, 0.92 * smooth(0.035, 0.105, h + 0.012 * (cloud - 0.5)))
        c = mix(c, white, 0.90 * smooth(-0.040, -0.100, h))
        c = c * (0.90 + 0.19 * r1)[..., None]
        # a pale hem on each scale and a dark dash along its middle: the dashes join in lines
        flank = smooth(-0.075, -0.010, h) * body
        c = mix(c, silver * 1.12, 0.34 * smooth(0.70, 0.93, edge) * flank * smooth(0.12, 0.06, h))
        line = smooth(0.46, 0.16, np.abs(across) + 0.10 * (r2 - 0.5)) * smooth(-1.0, -0.6, along) * smooth(1.0, 0.55, along)
        c = mix(c, dash, 0.62 * line * flank * smooth(0.18, 0.26, s) * mix(0.6, 1.0, r1))
        c = c * (1.0 - 0.22 * smooth(0.93, 1.0, edge) * body)[..., None]
        # the cheek and the gill cover: bright, brass where they catch the light
        head = mix(white, silver * 0.94, np.clip(0.55 + 1.2 * (cloud - 0.5), 0, 1))
        head = mix(head, brass, 0.55 * smooth(0.40, 0.70, fbm(s * 11.0, h * 11.0, 0.0, 77, 3)) * smooth(0.10, 0.18, s))
        head = mix(head, back * 1.15, 0.90 * smooth(0.012, 0.045, h - 0.24 * (s - 0.08)))
        head = mix(head, rgb("#8f8a80"), 0.60 * smooth(0.050, 0.012, s))
        c = mix(head * (0.92 + 0.16 * cloud)[..., None], c, body)
        # the fat round its eye: a clear pale oval
        fat = smooth(1.08, 0.86, np.hypot((s - 0.092) / 0.053, (h - 0.010) / 0.0285))
        c = mix(c, rgb("#a4ada6"), 0.62 * fat)
        c = c * (1.0 - 0.22 * np.exp(-((np.hypot((s - 0.092) / 0.053, (h - 0.010) / 0.0285) - 1.0) / 0.09) ** 2))[..., None]
        # a dark blotch in the armpit of its fin
        c = mix(c, rgb("#1d2430"), 0.85 * smooth(1.10, 0.55, np.hypot((s - 0.283) / 0.016, (h - 0.024) / 0.026)))
        c = mix(c, mix(yellow, silver, 0.25), 0.60 * smooth(0.925, 1.010, s + 0.05 * (cloud - 0.5)))
        c = shaded(t, c, 0.80, 1.02, 0.08)
        c, height = face(t, L, c, eye=None, mouth=[(-0.01, 0.000), (0.010, -0.006), (0.026, -0.016), (0.040, -0.026)], lips=rgb("#b9a79b"), lip=0.0052, gape=0.0011, lid=lid,
                         pre=[(0.140, 0.036), (0.156, -0.002), (0.146, -0.044), (0.110, -0.066)], nostril=[(0.036, 0.024), (0.047, 0.030)], deep=0.75)
        height = height + shingle(edge, along, across, r1, r2, L * 0.040, 0.45) * body
        height = height + L * 0.0016 * fat
        shine = mix(0.44, 0.52 * smooth(0.95, 0.4, edge) * (0.45 + 0.8 * r2) + 0.08, body) * smooth(0.09, 0.0, h) * (1.0 - 0.7 * line * flank)
        return Skin(c, height, rough=mix(0.40, 0.24, fat), silver=np.clip(shine, 0.0, 0.62))

    f.body(skin)
    clear, bone = rgb("#99a09a"), rgb("#5e6663")

    def dusky(n, spines, seed, warm=0.0, notch=0.35):
        def paint(t):
            k = fin_skin(t, n, clear, bone, grey, spines=spines, notch=notch, L=L, thin=0.90, seed=seed)
            k.color = mix(k.color, yellow, warm * smooth(0.10, 0.45, t.r))
            k.color = mix(k.color, dash, (0.45 - 0.35 * warm) * smooth(0.72, 0.98, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.500, 0.602, [[0, 0.070, 0.092], [0.30, 0.078, 0.084], [0.62, 0.068, 0.056], [0.85, 0.050, 0.026], [1.0, 0.034, 0.008]], dusky(4, 4, 2, notch=0.22), (130, 120), columns=13)
    sickle(f, "dorsal2", 0.752, 0.876, (0.088, 0.078), 0.026, dusky(10, 1, 3), (150, 110), part=0.55, flutter=0.35, columns=15)
    sickle(f, "anal", 0.722, 0.880, (0.086, 0.096), 0.028, dusky(12, 3, 5, warm=0.55), (170, 120), below=True, part=0.50, flutter=0.35, columns=15)

    def tail(t):
        k = fin_skin(t, 15, yellow, rgb("#8d7a26"), rgb("#a99c56"), L=L, thin=0.75, split=0.20, cut=0.015, seed=4)
        k.color = mix(k.color, rgb("#4f4a26"), 0.60 * smooth(0.86, 0.995, t.r))
        return k

    forked_tail(f, 1.235, 0.128, 1.120, tail, root=(-0.046, 0.053), px=(260, 210))
    f.paired_fin("pectoral", 0.276, 0.018, (0.012, -0.044), [[0, 0.196, 0.22], [0.3, 0.184, 0.08], [0.65, 0.130, -0.12], [1, 0.062, -0.46]],
                 glassy(lambda t: fin_skin(t, 15, rgb("#a7aba0"), rgb("#5f665f"), back, L=L, thin=0.95, seed=6), rgb("#717a7a"), 0.24, 0.75), (150, 170), open_=0.50, tilt=0.1)
    f.paired_fin("pelvic", 0.392, -0.108, (0.034, -0.004), [[0, 0.138, -0.36], [0.4, 0.122, -0.26], [1, 0.055, -0.10]],
                 lambda t: fin_skin(t, 6, rgb("#c9c6ae"), rgb("#98947a"), silver, L=L, thin=0.90, seed=8), (90, 120), open_=0.22, tilt=0.1, flutter=0.35)
    f.eye(*eye, lambda t: filmed(eye_skin(t, rgb("#b08d4c"), rgb("#7d6a45"), pupil=0.46, skin=rgb("#8e958d"), glow=rgb("#e2c067"), rim=rgb("#8a7a58"), dark_top=0.30, silver=0.40), t, rgb("#aab2a8"), 0.50, 0.44), px=140)
    f.save()


# --------------------------------------------------------- Pacific dog snapper ---

def dog_snapper():
    """Pacific dog snapper (Lutjanus novemfasciatus), ~90 cm, the greatest of its kind: a heavy
    fish with a long pointed face and fangs in its upper jaw; purple-brown and dark over the back,
    copper below, each scale pale behind and dark before, with slate fins and a broad tail."""
    eye = (0.133, 0.083, 0.0190)
    f = Fish("dog_snapper", 0.740,
             top=[[0, 0.006], [0.008, 0.024], [0.020, 0.044], [0.05, 0.070], [0.10, 0.101], [0.15, 0.134], [0.20, 0.162], [0.25, 0.184], [0.30, 0.198], [0.36, 0.210], [0.43, 0.218], [0.50, 0.218], [0.57, 0.213],
                  [0.64, 0.203], [0.70, 0.190], [0.76, 0.169], [0.81, 0.140], [0.85, 0.109], [0.89, 0.082], [0.94, 0.071], [1.0, 0.072]],
             bottom=[[0, -0.018], [0.008, -0.031], [0.020, -0.041], [0.05, -0.053], [0.10, -0.066], [0.15, -0.077], [0.20, -0.087], [0.26, -0.098], [0.33, -0.112], [0.40, -0.124], [0.48, -0.132], [0.55, -0.133],
                     [0.62, -0.128], [0.69, -0.118], [0.75, -0.106], [0.81, -0.087], [0.86, -0.067], [0.91, -0.055], [0.96, -0.053], [1.0, -0.055]],
             wide=[[0, 0.014], [0.012, 0.028], [0.04, 0.043], [0.10, 0.061], [0.20, 0.083], [0.33, 0.096], [0.48, 0.090], [0.62, 0.070], [0.76, 0.045], [0.87, 0.030], [0.95, 0.024], [1.0, 0.021]],
             full=(1.90, 2.10), px=(1880, 880), head=1.55, tex=(2048, 1536), half=13, rings=BROW)
    L = f.L
    slate, plum, copper, rose = rgb("#333238"), rgb("#5d504d"), rgb("#7b6659"), rgb("#978073")
    pale, dark, rust = rgb("#a89c92"), rgb("#352c2b"), rgb("#6a4a3d")
    lid = [(0.262, 0.138), (0.306, 0.092), (0.327, 0.038), (0.318, -0.018), (0.284, -0.068), (0.216, -0.092)]

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 33, 5.0)
        broad = fbm(s * 4.0, h * 7.0, 0.0, 78, 3) - 0.5
        up = level(f, t)
        soft = mix(0.010, 0.050, smooth(0.10, 0.17, h))
        body = smooth(-soft * 0.4, soft, behind(t, [(0.190, 0.200), (0.222, 0.172)] + lid) + 0.026 * (noise(s * 60.0, h * 60.0, 0.0, 60) - 0.5) * smooth(0.10, 0.16, h))
        edge, along, across, r1, r2 = scaly(t, f, 25, 0.80, cover=1.24, seed=79, bare=body)
        c = mix(copper, plum, 0.85 * smooth(-0.45, 0.45, up + 0.5 * broad))
        c = mix(c, slate, 0.92 * smooth(0.35, 0.95, up + 0.5 * broad))
        c = mix(c, rose, 0.70 * smooth(-0.40, -0.95, up))
        c = c * (0.86 + 0.25 * r1)[..., None]
        # each scale: dark where it comes out from under the last, a pale rim behind
        c = mix(c, dark, 0.42 * smooth(0.10, -0.75, along) * smooth(1.0, 0.6, np.abs(across)) * body * smooth(-0.125, -0.06, h))
        c = mix(c, pale, 0.40 * smooth(0.60, 0.88, edge) * smooth(-0.3, 0.3, along) * body * smooth(0.19, 0.09, h) * (0.5 + 0.8 * r2))
        c = c * (1.0 - 0.32 * smooth(0.955, 1.0, edge) * body)[..., None]
        # what is left of the nine pale bars of its youth
        bars = 0.5 + 0.5 * np.cos((s + 0.10 * h - 0.375) / 0.066 * 2.0 * np.pi + 1.2 * broad)
        c = mix(c, pale, 0.13 * smooth(0.62, 0.95, bars) * smooth(0.33, 0.38, s) * smooth(0.93, 0.86, s) * smooth(-0.07, 0.02, h) * smooth(0.40, 0.60, cloud + 0.2))
        # the head: bare and dark over the brow, brown on the cheek, freckled on the gill cover
        head = mix(copper * 0.95, plum, np.clip(0.45 + 1.2 * (cloud - 0.5), 0, 1))
        head = mix(head, slate, 0.90 * smooth(0.22, 0.85, up + 0.4 * broad))
        head = mix(head, slate * 1.2, 0.55 * smooth(0.080, 0.020, s) * smooth(-0.005, 0.020, h))
        freckle = smooth(0.52, 0.80, fbm(s * 95.0, h * 95.0, 0.0, 81, 2)) * smooth(0.17, 0.24, s)
        head = mix(head, dark, 0.38 * freckle)
        head = mix(head, rose, 0.45 * smooth(-0.030, -0.075, h + 0.12 * s))
        c = mix(head * (0.90 + 0.20 * cloud)[..., None], c, body)
        c = shaded(t, c, 0.78, 1.03, 0.11)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, -0.006), (0.020, -0.012), (0.064, -0.030), (0.106, -0.050)], lips=rust, lip=0.0082, gape=0.0017,
                         jaw=[(0.028, -0.004), (0.074, -0.021), (0.122, -0.048)], jaw_w=(0.0055, 0.0130), lid=lid,
                         pre=[(0.222, 0.066), (0.240, 0.010), (0.228, -0.044), (0.178, -0.080)], nostril=[(0.080, 0.064), (0.094, 0.073)], cheek=0.0125, creases=(1.8, 2.5))
        height = height + shingle(edge, along, across, r1, r2, L * 0.030, 0.45) * body
        return Skin(c, height, rough=0.47, silver=np.clip(0.12 * smooth(0.10, -0.02, h) * (0.4 + r2), 0.0, 0.2))

    f.body(skin)
    web, ray, night = rgb("#5a5044"), rgb("#38312b"), rgb("#1f2026")

    def unpaired(n, spines, seed, much, thin=0.45):
        def paint(t):
            k = fin_skin(t, n, web, ray, mix(plum, slate, 0.6), spines=spines, notch=0.42, L=L, thin=thin, seed=seed, split=0.32, cut=0.02, rough=0.74)
            if spines:
                k.color = mix(k.color, rgb("#74694f"), 0.40 * smooth(0.46, 0.38, t.q) * smooth(0.15, 0.6, t.r))         # olive between the spines
            k.color = mix(k.color, night, much * smooth(0.35, 0.90, t.r) * smooth(0.25, 0.5, t.q + (0.3 if spines < 5 else 0.0)))
            return k
        return paint

    f.back_fin("dorsal", 0.365, 0.882, [[0, 0.03, 0.022], [0.08, 0.050, 0.050], [0.24, 0.060, 0.080], [0.42, 0.050, 0.060], [0.58, 0.040, 0.040], [0.70, 0.048, 0.062], [0.86, 0.052, 0.072], [0.96, 0.040, 0.050], [1.0, 0.022, 0.020]],
               unpaired(24, 10, 2, 0.80), (900, 190), columns=19)
    f.back_fin("anal", 0.722, 0.878, [[0, 0.02, 0.020], [0.18, 0.045, 0.048], [0.50, 0.062, 0.066], [0.84, 0.058, 0.052], [1.0, 0.026, 0.020]], unpaired(11, 3, 3, 0.85), (330, 170), below=True)

    def tail(t):
        k = fin_skin(t, 17, rgb("#494248"), rgb("#2b2830"), mix(plum, slate, 0.5), L=L, thin=0.40, split=0.20, cut=0.012, seed=4, rough=0.74)
        k.color = mix(k.color, night, 0.80 * smooth(0.20, 0.75, t.r))
        return k

    f.fin("tail", [[0, 0.985, -0.053], [0.5, 1.0, 0.008], [1, 0.985, 0.070]],
          [[0, 1.200, -0.130], [0.08, 1.206, -0.112], [0.28, 1.176, -0.052], [0.5, 1.158, 0.008], [0.72, 1.176, 0.068], [0.92, 1.206, 0.128], [1, 1.200, 0.146]], tail, (440, 440), nr=5, ripple=0.003, flutter=0.35)

    def pectoral(t):
        k = fin_skin(t, 16, rgb("#8d857f"), rgb("#5f5753"), rgb("#b49f84"), L=L, thin=0.60, seed=6, rough=0.74)
        k.color = mix(k.color, night, 0.85 * smooth(0.45, 0.85, t.r))
        return k

    f.paired_fin("pectoral", 0.336, -0.022, (0.014, -0.052), [[0, 0.265, 0.10], [0.25, 0.248, 0.00], [0.6, 0.170, -0.18], [1, 0.080, -0.50]], pectoral, (400, 260), open_=0.36, tilt=0.1)
    f.paired_fin("pelvic", 0.374, -0.112, (0.034, -0.004), [[0, 0.165, -0.34], [0.4, 0.150, -0.24], [1, 0.062, -0.10]],
                 lambda t: fin_skin(t, 6, rgb("#66544a"), rgb("#403531"), copper, L=L, thin=0.55, seed=8, rough=0.74), (230, 200), open_=0.20, tilt=0.1, flutter=0.35)
    # the fangs that give it its name: two in the upper jaw, that its lips do not cover
    out = lambda s, h, by: (float(f.side(np.array(s), np.array(h))) + by, s, h)
    f.tube("fangs", [out(0.0265, -0.0080, -0.0004), out(0.0270, -0.0175, 0.0018), out(0.0290, -0.0265, 0.0008)], [[0, 0.0034], [0.45, 0.0026], [0.85, 0.0011], [1, 0.0002]],
           lambda t: Skin(mix(rgb("#b9ab8e"), rgb("#d9d0bb"), smooth(0.2, 0.8, t.r)), 0.0, rough=0.25), (24, 24), sides=6, mirror=True)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#7a4e33"), rgb("#4a3129"), pupil=0.55, skin=rgb("#4b413f"), glow=rgb("#c98e4c"), rim=rgb("#7e6350"), dark_top=0.45), px=180)
    f.save()


# ------------------------------------------------------------ bigeye trevally ---

def trevally():
    """Bigeye trevally (Caranx sexfasciatus), ~62 cm: a silver jack, blue-green over the back, with
    a large eye, a small black mark at the top of its gill cover, a row of dark shields along the
    rear of its side, and a dark back fin with a white tip."""
    eye = (0.117, 0.050, 0.0305)
    f = Fish("trevally", 0.520,
             top=[[0, 0.010], [0.010, 0.023], [0.025, 0.040], [0.05, 0.065], [0.10, 0.105], [0.15, 0.133], [0.20, 0.151], [0.25, 0.162], [0.30, 0.168], [0.36, 0.171], [0.43, 0.169], [0.50, 0.162], [0.56, 0.151],
                  [0.62, 0.135], [0.68, 0.114], [0.74, 0.091], [0.80, 0.067], [0.85, 0.046], [0.90, 0.028], [0.94, 0.019], [0.97, 0.017], [1.0, 0.020]],
             bottom=[[0, -0.010], [0.010, -0.019], [0.025, -0.029], [0.05, -0.043], [0.10, -0.068], [0.15, -0.088], [0.20, -0.103], [0.25, -0.114], [0.30, -0.121], [0.38, -0.128], [0.47, -0.131], [0.54, -0.129],
                     [0.60, -0.121], [0.66, -0.108], [0.72, -0.090], [0.78, -0.069], [0.84, -0.047], [0.89, -0.030], [0.94, -0.017], [0.97, -0.015], [1.0, -0.018]],
             wide=[[0, 0.009], [0.015, 0.021], [0.06, 0.040], [0.13, 0.056], [0.24, 0.070], [0.38, 0.075], [0.52, 0.067], [0.66, 0.050], [0.80, 0.030], [0.90, 0.020], [0.95, 0.020], [1.0, 0.014]],
             full=(1.85, 1.95), px=(1000, 480), head=1.6, tex=(1024, 1024))
    L = f.L
    back, sea, silver, white = rgb("#46595e"), rgb("#7d9091"), rgb("#b7c0bf"), rgb("#dfe2df")
    bronze, ink = rgb("#a89d7c"), rgb("#1c2023")
    lid = [(0.226, 0.108), (0.266, 0.080), (0.287, 0.036), (0.282, -0.014), (0.250, -0.062), (0.190, -0.094)]

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 33, 5.0)
        up = level(f, t)
        body = smooth(-0.003, 0.012, behind(t, lid)) * smooth(0.13, 0.19, s + 0.02 * (cloud - 0.5))
        edge, along, across, r1, r2 = scaly(t, f, 84, 0.90, seed=83, bare=body)

        def coat(c):
            """What the head and the flanks share: the dark of the back, by and by, and a white belly."""
            c = mix(c, sea, 0.85 * smooth(0.05, 0.62, up + 0.25 * (cloud - 0.5)))
            c = mix(c, back, 0.92 * smooth(0.50, 0.98, up + 0.25 * (cloud - 0.5)))
            return mix(c, white, 0.90 * smooth(0.0, -0.6, up))

        c = coat(silver * np.ones(3))
        c = mix(c, bronze, 0.30 * smooth(0.42, 0.70, cloud) * smooth(-0.15, 0.20, up) * smooth(0.80, 0.40, up))
        c = mix(c, rgb("#5c6253"), 0.75 * smooth(0.945, 1.005, s))
        c = c * (0.93 + 0.13 * r1)[..., None]
        # the flakes of muscle show through its skin, in chevrons
        ribs = 0.5 + 0.5 * np.cos((s + 0.55 * np.abs(h - 0.018)) / 0.026 * 2.0 * np.pi)
        c = c * (1.0 - 0.045 * smooth(0.5, 1.0, ribs) * smooth(0.30, 0.38, s) * smooth(0.95, 0.85, s))[..., None]
        # the line of its side: arched before, straight and armoured behind
        arch = swath(s, h, [(0.290, 0.098, 0.0007), (0.360, 0.089, 0.0009), (0.430, 0.064, 0.0009), (0.500, 0.034, 0.0010)], soft=0.0011)
        c = c * (1.0 - 0.25 * arch)[..., None]
        plate, keel, k = armour(s, h, [(0.495, 0.0345), (0.62, 0.0250), (0.80, 0.0095), (0.905, 0.0015), (0.985, 0.0005)], [[0.0, 0.0022], [0.25, 0.0052], [0.60, 0.0078], [0.85, 0.0074], [1.0, 0.0040]], 32)
        c = mix(c, mix(ink, rgb("#59656a"), 0.55 * smooth(0.55, 1.0, keel)), 0.90 * plate)
        # the head is bare and bright, with fine creases on the cheek
        head = coat(mix(white, silver, np.clip(0.55 + 1.1 * (cloud - 0.5), 0, 1)))
        head = mix(head, sea * 0.9, 0.50 * smooth(0.075, 0.020, s) * smooth(0.0, 0.02, h))
        c = mix(head * (0.92 + 0.16 * cloud)[..., None], c, body)
        c = shaded(t, c, 0.82, 1.02, 0.07)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, 0.000), (0.020, -0.009), (0.065, -0.027), (0.108, -0.047)], lips=rgb("#9aa3a2"), lip=0.0060, gape=0.0014,
                         jaw=[(0.026, -0.004), (0.074, -0.022), (0.122, -0.045)], jaw_w=(0.0055, 0.0125), lid=lid,
                         pre=[(0.192, 0.050), (0.208, 0.004), (0.196, -0.046), (0.148, -0.078)], nostril=[(0.058, 0.048), (0.066, 0.053)], creases=(1.5, 1.9), deep=0.8)
        mark = blots(s, h, [(0.279, 0.079, 0.0095, 0.0085)], 0.22, 0.25)                  # on the gill cover
        c = mix(c, ink, 0.92 * mark)
        height = height * (1.0 - 0.9 * mark) + shingle(edge, along, across, r1, r2, L * 0.0085, 0.4) * body * (1.0 - plate) * (1.0 - mark) + L * 0.0032 * keel * (0.7 + 0.6 * k)
        shine = mix(0.52, 0.66 * (0.55 + 0.6 * r2) + 0.06, body) * (1.0 - 0.60 * smooth(0.35, 0.9, up)) * (1.0 - plate) * (1.0 - mark) * smooth(1.0, 0.95, s)
        return Skin(c, height, rough=0.33 + 0.10 * smooth(0.3, 0.9, up), silver=np.clip(shine, 0.0, 0.80))

    f.body(skin)
    olive, dusk, pale = rgb("#6d7462"), rgb("#2a2f30"), rgb("#cfd2c4")

    def fins(n, seed, web, dark, tip=None, thin=0.55):
        def paint(t):
            k = fin_skin(t, n, web, web * 0.62, sea, L=L, thin=thin, seed=seed, split=0.30, cut=0.02)
            k.color = mix(k.color, dusk, dark * smooth(0.15, 0.85, t.r))
            if tip is not None:                     # the white point of its lobe
                k.color = mix(k.color, tip, 0.95 * smooth(0.82, 0.92, t.r) * smooth(0.20, 0.14, t.lobe) * smooth(0.050, 0.080, t.lobe))
            return k
        return paint

    f.back_fin("dorsal", 0.335, 0.480, [[0, 0.040, 0.014], [0.20, 0.060, 0.034], [0.55, 0.055, 0.026], [1.0, 0.020, 0.006]], fins(8, 2, olive * 0.9, 0.6), (130, 46))
    sickle(f, "dorsal2", 0.495, 0.940, (0.165, 0.112), 0.024, fins(22, 3, olive, 0.85, rgb("#e9ebe6")), (430, 150), part=0.26)
    sickle(f, "anal", 0.545, 0.940, (0.145, 0.098), 0.022, fins(18, 5, rgb("#8f9283"), 0.40, rgb("#e4e6de")), (400, 140), below=True, part=0.28)

    def tail(t):
        k = fin_skin(t, 19, rgb("#6f7164"), rgb("#484b42"), sea * 0.8, L=L, thin=0.45, split=0.16, cut=0.012, seed=4)
        k.color = mix(k.color, dusk, 0.70 * smooth(0.45, 0.98, t.r) * mix(0.75, 1.0, smooth(0.4, 0.6, t.q)))
        return k

    lunate(f, 1.235, 0.196, 1.068, tail, (-0.016, 0.018), px=(280, 350))
    f.paired_fin("pectoral", 0.304, -0.004, (0.008, -0.036), [[0, 0.310, 0.30], [0.14, 0.262, 0.24], [0.32, 0.176, 0.14], [0.56, 0.104, -0.06], [0.80, 0.062, -0.30], [1, 0.040, -0.55]],
                 glassy(lambda t: fin_skin(t, 18, rgb("#9ba394"), rgb("#6d7468"), silver, L=L, thin=0.80, seed=6, split=0.30), rgb("#a4aba8"), 0.60), (280, 130), open_=0.22, tilt=0.08, cup=-0.10, nr=7, sweep=-0.55, flutter=0.6)
    f.paired_fin("pelvic", 0.312, -0.112, (0.028, -0.004), [[0, 0.105, -0.26], [0.4, 0.095, -0.18], [1, 0.045, -0.06]],
                 lambda t: fin_skin(t, 6, pale, pale * 0.75, white, L=L, thin=0.80, seed=8), (80, 90), open_=0.18, tilt=0.1, flutter=0.30)
    f.eye(*eye, lambda t: filmed(eye_skin(t, rgb("#b9bcae"), rgb("#8f958c"), pupil=0.52, skin=rgb("#7f8c8c"), glow=rgb("#e3dcb2"), rim=rgb("#d0d3ca"), dark_top=0.25, silver=0.55), t, rgb("#a9b4b3"), 0.35, 0.58), px=150)
    f.save()


# ----------------------------------------------------------------- black jack ---

def black_jack():
    """Black jack (Caranx lugubris), ~75 cm, of clear deep water: a tall forehead that falls steeply
    to a hollow over its nostrils, olive to charcoal with a sheen of pewter, jet black shields along
    its side, and long black sickles for fins."""
    eye = (0.112, 0.062, 0.0240)
    f = Fish("black_jack", 0.600,
             top=[[0, 0.012], [0.010, 0.027], [0.025, 0.044], [0.05, 0.071], [0.075, 0.104], [0.10, 0.139], [0.13, 0.172], [0.17, 0.200], [0.22, 0.219], [0.28, 0.232], [0.35, 0.241], [0.43, 0.243], [0.50, 0.238],
                  [0.56, 0.226], [0.62, 0.207], [0.68, 0.180], [0.74, 0.147], [0.80, 0.110], [0.85, 0.077], [0.90, 0.045], [0.94, 0.025], [0.97, 0.019], [1.0, 0.021]],
             bottom=[[0, -0.014], [0.010, -0.025], [0.025, -0.035], [0.05, -0.046], [0.10, -0.064], [0.15, -0.079], [0.20, -0.092], [0.26, -0.104], [0.33, -0.115], [0.40, -0.126], [0.47, -0.137], [0.54, -0.143],
                     [0.60, -0.139], [0.66, -0.127], [0.72, -0.109], [0.78, -0.086], [0.84, -0.060], [0.90, -0.034], [0.94, -0.020], [0.97, -0.016], [1.0, -0.019]],
             wide=[[0, 0.011], [0.015, 0.025], [0.06, 0.043], [0.13, 0.058], [0.24, 0.072], [0.38, 0.077], [0.52, 0.069], [0.66, 0.051], [0.80, 0.031], [0.90, 0.021], [0.95, 0.021], [1.0, 0.014]],
             full=(1.70, 1.90), px=(1480, 820), head=1.5, tex=(1536, 1600), rings=BROW)
    L = f.L
    coal, bronze, pewter, blue = rgb("#262927"), rgb("#45483d"), rgb("#5d6462"), rgb("#737d81")
    jet = rgb("#0c0d0f")
    lid = [(0.222, 0.140), (0.262, 0.104), (0.284, 0.050), (0.280, -0.004), (0.250, -0.056), (0.188, -0.086)]

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 33, 5.0)
        up = level(f, t)
        body = smooth(-0.003, 0.012, behind(t, lid)) * smooth(0.12, 0.18, s + 0.02 * (cloud - 0.5))
        edge, along, across, r1, r2 = scaly(t, f, 92, 0.90, seed=87, bare=body)

        def coat(c):
            """What the head and the flanks share: charcoal over the back, blue-grey under the belly."""
            c = mix(c, bronze, 0.90 * smooth(-0.10, 0.45, up + 0.35 * (cloud - 0.5)))
            c = mix(c, coal, 0.90 * smooth(0.40, 0.95, up + 0.30 * (cloud - 0.5)))
            return mix(c, blue, 0.75 * smooth(-0.05, -0.75, up))

        c = coat(pewter * np.ones(3))
        c = mix(c, rgb("#5d5c43"), 0.35 * smooth(0.45, 0.70, cloud) * smooth(0.05, 0.40, up))
        c = mix(c, jet * 1.6, 0.85 * smooth(0.935, 1.000, s))
        c = c * (0.90 + 0.18 * r1)[..., None]
        ribs = 0.5 + 0.5 * np.cos((s + 0.55 * np.abs(h - 0.018)) / 0.027 * 2.0 * np.pi)
        c = c * (1.0 - 0.050 * smooth(0.5, 1.0, ribs) * smooth(0.30, 0.38, s) * smooth(0.95, 0.85, s))[..., None]
        arch = swath(s, h, [(0.280, 0.126, 0.0007), (0.355, 0.122, 0.0009), (0.450, 0.090, 0.0009), (0.540, 0.047, 0.0010)], soft=0.0010)
        c = c * (1.0 - 0.32 * arch)[..., None]
        plate, keel, k = armour(s, h, [(0.535, 0.0480), (0.66, 0.0330), (0.80, 0.0160), (0.905, 0.0040), (0.985, 0.0010)], [[0.0, 0.0022], [0.25, 0.0058], [0.60, 0.0086], [0.85, 0.0080], [1.0, 0.0042]], 29)
        c = mix(c, mix(jet, rgb("#3a4044"), 0.55 * smooth(0.55, 1.0, keel)), 0.96 * plate)
        head = coat(mix(pewter, bronze, np.clip(0.55 + 1.2 * (cloud - 0.5), 0, 1)))
        c = mix(head * (0.90 + 0.20 * cloud)[..., None], c, body)
        c = shaded(t, c, 0.80, 1.03, 0.09)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, -0.003), (0.020, -0.012), (0.060, -0.027), (0.094, -0.043)], lips=rgb("#4b4f4a"), lip=0.0072, gape=0.0015,
                         jaw=[(0.026, -0.005), (0.066, -0.021), (0.108, -0.043)], jaw_w=(0.0058, 0.0135), lid=lid,
                         pre=[(0.190, 0.066), (0.208, 0.012), (0.196, -0.042), (0.146, -0.074)], nostril=[(0.056, 0.058), (0.065, 0.066)], creases=(1.6, 2.1), deep=0.8)
        mark = blots(s, h, [(0.274, 0.104, 0.0090, 0.0080)], 0.22, 0.25)
        c = mix(c, jet, 0.92 * mark)
        height = height * (1.0 - 0.9 * mark) + shingle(edge, along, across, r1, r2, L * 0.0080, 0.4) * body * (1.0 - plate) * (1.0 - mark) + L * 0.0034 * keel * (0.7 + 0.6 * k)
        shine = mix(0.24, 0.34 * (0.5 + 0.7 * r2), body) * (1.0 - 0.75 * smooth(0.2, 0.8, up)) * (1.0 - plate) * (1.0 - mark) * smooth(1.0, 0.95, s)
        return Skin(c, height, rough=0.38 + 0.08 * smooth(0.2, 0.9, up), silver=np.clip(shine, 0.0, 0.42))

    f.body(skin)
    web = rgb("#33393c")

    def black(n, seed, thin=0.30):
        def paint(t):
            k = fin_skin(t, n, web, web * 0.55, mix(coal, bronze, 0.4), L=L, thin=thin, seed=seed, split=0.30, cut=0.02, rough=0.70)
            k.color = mix(k.color, jet, 0.75 * smooth(0.10, 0.60, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.360, 0.510, [[0, 0.040, 0.012], [0.20, 0.060, 0.030], [0.55, 0.055, 0.022], [1.0, 0.020, 0.006]], black(8, 2), (190, 60))
    sickle(f, "dorsal2", 0.530, 0.945, (0.285, 0.150), 0.027, black(22, 3), (640, 240), part=0.25, flutter=0.25, columns=29)
    sickle(f, "anal", 0.560, 0.945, (0.235, 0.172), 0.027, black(18, 5), (600, 240), below=True, part=0.27, flutter=0.25, columns=29)
    lunate(f, 1.270, 0.232, 1.072, black(19, 4), (-0.017, 0.019), px=(380, 500))

    def pectoral(t):
        k = fin_skin(t, 18, rgb("#5f655c"), rgb("#3e433d"), bronze, L=L, thin=0.60, seed=6, split=0.30, rough=0.70)
        k.color = mix(k.color, jet, 0.45 * smooth(0.55, 0.98, t.r))
        return k

    f.paired_fin("pectoral", 0.300, 0.012, (0.008, -0.042), [[0, 0.370, 0.46], [0.14, 0.312, 0.38], [0.32, 0.206, 0.24], [0.56, 0.118, 0.00], [0.80, 0.068, -0.28], [1, 0.045, -0.55]], pectoral, (440, 200), open_=0.22, tilt=0.08, cup=-0.10, nr=7, sweep=-0.95, flutter=0.6)
    f.paired_fin("pelvic", 0.312, -0.108, (0.028, -0.004), [[0, 0.130, -0.26], [0.4, 0.110, -0.18], [1, 0.048, -0.06]], black(6, 8, 0.4), (150, 140), open_=0.18, tilt=0.1, flutter=0.30)
    f.eye(*eye, lambda t: filmed(eye_skin(t, rgb("#7f7f6a"), rgb("#4d4f47"), pupil=0.54, skin=rgb("#4a4e48"), glow=rgb("#c3b67c"), rim=rgb("#8b8e80"), dark_top=0.35, silver=0.35), t, rgb("#6d7470"), 0.35, 0.60), px=170)
    f.save()


SPECIES = {"white_salema": white_salema, "burrito": burrito, "mullet": mullet, "dog_snapper": dog_snapper, "trevally": trevally, "black_jack": black_jack}
