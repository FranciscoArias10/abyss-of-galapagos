"""Five fish of the open water, for make_fauna.py: the pelican barracuda, that stands in tall
columns off the drop-offs, the yellowfin tuna, the wahoo, the giant sunfish and the sailfish.

Built with the kit of fauna_fish.py (Fish), from outlines measured on photographs.
"""
import numpy as np

from fauna_common import Patch, Skin, cells, curve, fbm, line_distance, mix, noise, path, rgb, smooth
from fauna_fish import (RINGS, Fish, behind, eye_skin, face, fin_skin, hue, scaly, shaded, shingle)
from fauna_reef2 import blots, swath
from fauna_reef4 import glassy, level, lunate, sickle


def finlets(f, name, a, b, n, tall, web, hem, px, below=False, seed=0):
    """The row of little triangles that a tuna or a wahoo has between the fins of its back and its
    tail, or under it: one strip, of which only they are left. hem: the colour of their edge."""
    def paint(t):
        k = t.q * n
        i = np.floor(k)
        k = k - i
        own = noise(i * 3.7, 2.0, 0.0, seed) - 0.5
        lead, trail = 0.08 + (0.82 + 0.10 * own) * t.r ** 0.80, 0.70 + (0.26 + 0.10 * own) * t.r ** 1.6
        inside = np.minimum(k - lead, trail - k)
        c = mix(np.broadcast_to(web, t.q.shape + (3,)), hem, 0.85 * smooth(0.085, 0.02, inside) * smooth(0.10, 0.35, t.r))
        c = c * (0.90 + 0.22 * noise(k * 9.0 - 7.0 * t.r, i * 5.0, 0.0, seed + 1))[..., None]
        return Skin(c, 0.0, alpha=smooth(-0.012, 0.030, inside) * smooth(1.0, 0.97, t.r), thin=0.35, rough=0.5)

    f.back_fin(name, a, b, [[0, 0.004, tall], [0.35, 0.004, tall], [1.0, 0.002, 0.52 * tall]], paint, px, below=below, sink=0.004, columns=13, flutter=0.12)


def scimitar(f, name, a, b, lobe, painter, px, below=False, sink=0.010, flutter=0.35, columns=23, bow=0.24):
    """One of the long sickles of a tuna, from a to b along the back (or under the belly): all its
    foot goes into a narrow blade, lobe = (how far back its tip leans, how tall it stands)."""
    q = np.linspace(0.0, 1.0, columns)
    way = [[0.0, 0.0], [0.30, 0.34], [0.60, 0.66], [1.0, 1.0]]
    s = a + (b - a) * curve(way, q)
    lean = lobe[0] * curve([[0.0, 0.22], [0.045, 0.62], [0.09, 1.0], [0.16, 0.52], [0.26, 0.27], [0.40, 0.150], [0.60, 0.090], [1.0, 0.035]], q)
    tall = lobe[1] * curve([[0.0, 0.20], [0.045, 0.62], [0.09, 1.0], [0.16, 0.66], [0.26, 0.37], [0.40, 0.170], [0.60, 0.070], [1.0, 0.020]], q)
    foot = f.bottom(s) + sink if below else f.top(s) - sink
    tip = foot - sink - tall if below else foot + sink + tall
    f.fin(name, np.column_stack([q, s, foot]), np.column_stack([q, s + lean, tip]), painter, px, nr=8, columns=columns, flutter=flutter, bow=bow)


def rooted(painter, flesh, shine=0.0, far=0.16):
    """A breast fin that grows out of its flank: its foot is round and of the colour of the flesh
    there (with its silver, shine), and not a straight cut."""
    def paint(t):
        k = painter(t)
        meat = smooth(far, 0.03, t.r)
        k.color = mix(k.color, flesh, 0.85 * meat)
        k.silver = np.maximum(k.silver, shine * meat)
        k.alpha = k.alpha * smooth(-0.012, 0.012, t.r - 0.17 * np.abs(2.0 * t.q - 1.0) ** 2.6)
        return k
    return paint


def keels(f, a, b, out, color, px=(56, 30)):
    """The blade that stands out of each side of the root of a tail that never rests."""
    m = 0.5 * (a + b)
    w, y = float(f.width(np.array(m))), float(f.middle(np.array(m)))
    lead = [[0, 0.55 * w, a, y], [0.5, w + 0.45 * out, a + 0.22 * (b - a), y], [1, w + out, m, y]]
    trail = [[0, 0.55 * w, b, y], [0.5, w + 0.45 * out, b - 0.16 * (b - a), y], [1, w + out, m + 0.16 * (b - a), y]]
    paint = lambda t: Skin(mix(np.broadcast_to(color, t.r.shape + (3,)), np.asarray(color) * 0.62, smooth(0.35, 1.0, t.r)), 0.0, rough=0.45)
    f.foil("keel", lead, trail, [[0, 0.012], [1, 0.002]], paint, paint, px, nr=5, nc=6)


def fangs(t, line, n, size, seed=0):
    """Pointed teeth along a mouth that is not quite shut, from the upper jaw and from the lower by
    turns: how much a texel is tooth (0..1). size: how long the longest are."""
    d, at, side = line_distance(t.s, t.h, path(line, 8 * len(line)), 0.03)
    k = at * n
    i = np.floor(k)
    far = np.abs(k - i - 0.5) * 2.0
    own = noise(i * 5.3, 1.0, 0.0, seed)
    from_above = np.mod(i, 2.0) < 0.5
    y = np.where(side < 0.0, -d, d) * np.where(from_above, 1.0, -1.0)                 # from the root of the tooth to its tip
    long = size * (0.35 + 0.95 * own) * smooth(1.02, 0.86, at)
    reach = (y + 0.5 * size) / np.maximum(long, 1e-5)
    return smooth(0.10, -0.10, far - 0.72 * (1.0 - reach)) * (reach > -0.1) * (at < 0.985) * (at > 0.02)


# ----------------------------------------------------------- pelican barracuda ---

def barracuda():
    """Pelican barracuda (Sphyraena idiastes), ~84 cm: a silver lance, blue-grey over the back, with
    a long pointed jaw that juts out below, a great eye, some twenty short dusky bars along the
    upper half of its side, two small fins far apart on its back and a dark forked tail."""
    eye = (0.170, 0.0085, 0.0178)
    f = Fish("barracuda", 0.720,
             top=[[0, -0.0040], [0.008, -0.0015], [0.013, 0.0025], [0.025, 0.0062], [0.05, 0.0110], [0.08, 0.0166], [0.12, 0.0240], [0.16, 0.0315], [0.20, 0.0372], [0.26, 0.0430], [0.33, 0.0475], [0.42, 0.0510], [0.50, 0.0515],
                  [0.58, 0.0500], [0.66, 0.0465], [0.74, 0.0410], [0.82, 0.0330], [0.89, 0.0258], [0.94, 0.0226], [1.0, 0.0245]],
             bottom=[[0, -0.0070], [0.008, -0.0115], [0.025, -0.0160], [0.05, -0.0208], [0.08, -0.0262], [0.12, -0.0328], [0.16, -0.0385], [0.20, -0.0428], [0.26, -0.0468], [0.33, -0.0502], [0.42, -0.0525], [0.50, -0.0520],
                     [0.58, -0.0495], [0.66, -0.0450], [0.74, -0.0390], [0.82, -0.0310], [0.89, -0.0245], [0.94, -0.0215], [1.0, -0.0235]],
             wide=[[0, 0.0030], [0.01, 0.0075], [0.04, 0.0135], [0.08, 0.0190], [0.13, 0.0250], [0.18, 0.0300], [0.26, 0.0360], [0.36, 0.0405], [0.48, 0.0415], [0.60, 0.0385], [0.72, 0.0320], [0.82, 0.0240], [0.90, 0.0175],
                   [0.96, 0.0140], [1.0, 0.0100]],
             full=(2.05, 2.05), px=(1000, 260), head=1.7, tex=(1024, 640), rings=np.sort(np.append(RINGS, 0.0145)))
    L = f.L
    back, steel, silver, white = rgb("#33444d"), rgb("#71858c"), rgb("#bcc6c7"), rgb("#e4e8e6")
    moss, ink = rgb("#7f8a58"), rgb("#141a1f")
    lid = [(0.262, 0.030), (0.283, 0.014), (0.289, -0.008), (0.275, -0.029), (0.236, -0.043)]
    gape = [(-0.004, -0.0030), (0.030, -0.0045), (0.070, -0.0095), (0.112, -0.0165), (0.140, -0.0225)]
    side = [(0.286, 0.0175), (0.40, 0.0135), (0.60, 0.0070), (0.80, 0.0030), (1.02, 0.0008)]

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 41, 5.0)
        up = level(f, t)
        body = smooth(-0.002, 0.010, behind(t, lid))
        edge, along, across, r1, r2 = scaly(t, f, 27, 0.95, seed=91, bare=body)
        mid = np.interp(s, *np.array(side).T)

        def coat(c):
            """What the head and the flanks share: dark steel over the back, by and by, and a white belly."""
            c = mix(c, steel, 0.85 * smooth(0.12, 0.45, up + 0.20 * (cloud - 0.5)))
            c = mix(c, back, 0.94 * smooth(0.42, 0.82, up + 0.20 * (cloud - 0.5)))
            return mix(c, white, 0.85 * smooth(-0.10, -0.60, up))

        c = coat(silver * np.ones(3))
        c = mix(c, moss, 0.30 * smooth(0.20, 0.45, up) * smooth(0.90, 0.60, up) * (0.5 + cloud))
        # the bars: short, a little aslant, each one its own length and strength
        k = (s - 0.302 + 0.42 * (h - mid) + 0.004 * (fbm(s * 22.0, h * 60.0, 0.0, 44, 2) - 0.5)) / 0.0300
        i = np.floor(k)
        own, two = noise(i * 4.1, 3.0, 0.0, 43), noise(i * 6.7, 8.0, 0.0, 44)
        d = np.abs(k - i - 0.5 - 0.26 * (own - 0.5))
        high = np.interp(s, [0.3, 0.6, 1.0], [0.0270, 0.0330, 0.0165]) * (0.70 + 0.5 * two)
        w = 0.11 + 0.10 * two + 0.05 * smooth(mid, high, h)
        bar = smooth(w + 0.10, w - 0.06, d) * smooth(mid - 0.0065, mid + 0.0035, h) * smooth(high + 0.006, high - 0.008, h) * smooth(0.296, 0.330, s) * smooth(0.970, 0.900, s)
        c = mix(c, ink, (0.34 + 0.30 * own) * bar)
        c = c * (0.93 + 0.14 * r1)[..., None]
        c = mix(c, rgb("#3b464b"), 0.90 * smooth(0.965, 1.012, s))
        c = c * (1.0 - 0.34 * swath(s, h, [(a, b, 0.0007) for a, b in side], soft=0.0008))[..., None]
        head = coat(mix(white, silver, np.clip(0.4 + 1.2 * (cloud - 0.5), 0, 1)))
        head = mix(head, moss * 1.15, 0.55 * smooth(-0.05, 0.35, up) * smooth(1.0, 0.75, up) * smooth(0.27, 0.10, s))
        head = mix(head, back * 0.85, 0.65 * smooth(0.020, 0.0, s))
        c = mix(head * (0.93 + 0.14 * cloud)[..., None], c, body)
        c = shaded(t, c, 0.84, 1.02, 0.06)
        c, height = face(t, L, c, eye=eye, mouth=gape, lips=rgb("#97a19f"), lip=0.0036, gape=0.0021, lid=lid, pre=[(0.222, 0.018), (0.234, -0.004), (0.226, -0.028), (0.190, -0.036)],
                         nostril=[(0.128, 0.0135), (0.136, 0.0150)], creases=(1.5, 1.9), deep=0.8)
        # a mouth like a pair of saws, never quite shut
        c = mix(c, rgb("#e9e6da"), 0.95 * fangs(t, gape, 30, 0.0052, 12))
        blade = swath(s, h, [(0.030, 0.0015, 0.0016), (0.085, -0.0045, 0.0032), (0.146, -0.0165, 0.0062)], soft=0.0008)      # the bone of its upper jaw
        c = c * (1.0 + 0.08 * blade)[..., None]
        height = height + L * 0.0011 * blade + shingle(edge, along, across, r1, r2, L * 0.0065, 0.4) * body
        shine = mix(0.62, 0.74 * (0.55 + 0.6 * r2) + 0.06, body) * (1.0 - 0.72 * smooth(0.22, 0.65, up)) * (1.0 - 0.8 * bar) * smooth(0.995, 0.93, s)
        return Skin(c, height, rough=0.30 + 0.14 * smooth(0.2, 0.8, up), silver=np.clip(shine, 0.0, 0.82))

    f.body(skin)
    dusk, smoke, pale = rgb("#22292d"), rgb("#5f6a69"), rgb("#aab2ab")

    def fins(n, seed, web, dark, thin=0.5, **kw):
        def paint(t):
            k = fin_skin(t, n, web, web * 0.6, steel, L=L, thin=thin, seed=seed, split=0.30, **kw)
            k.color = mix(k.color, dusk, dark * smooth(0.10, 0.80, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.432, 0.508, [[0, 0.040, 0.021], [0.35, 0.044, 0.020], [0.7, 0.036, 0.011], [1.0, 0.024, 0.004]], fins(5, 2, smoke, 0.6, spines=5, notch=0.45), (90, 40), flutter=0.2)
    f.back_fin("dorsal2", 0.728, 0.798, [[0, 0.038, 0.034], [0.14, 0.046, 0.046], [0.45, 0.034, 0.024], [0.8, 0.030, 0.014], [1.0, 0.040, 0.012]], fins(10, 3, smoke, 0.75), (100, 60), flutter=0.25)
    f.back_fin("anal", 0.742, 0.808, [[0, 0.034, 0.030], [0.14, 0.042, 0.042], [0.45, 0.032, 0.022], [0.8, 0.028, 0.013], [1.0, 0.036, 0.011]], fins(9, 5, smoke, 0.65), (94, 56), below=True, flutter=0.25)

    def tail(t):
        k = fin_skin(t, 17, rgb("#4d585b"), rgb("#363f42"), steel * 0.8, L=L, thin=0.40, split=0.16, cut=0.012, seed=4)
        k.color = mix(k.color, dusk, 0.85 * smooth(0.25, 0.80, t.r))
        return k

    lunate(f, 1.152, 0.114, 1.056, tail, (-0.0215, 0.0225), px=(180, 230), hollow=1.05)
    f.paired_fin("pectoral", 0.306, -0.0135, (0.006, -0.020), [[0, 0.088, 0.10], [0.3, 0.082, 0.02], [0.7, 0.052, -0.16], [1, 0.024, -0.34]],
                 rooted(glassy(lambda t: fin_skin(t, 12, pale, pale * 0.7, silver, L=L, thin=0.80, seed=6), rgb("#a7b0ae"), 0.60), rgb("#a9b3b3"), 0.60), (90, 44), open_=0.26, tilt=0.08, nr=5, flutter=0.5, sink=0.0010)
    f.paired_fin("pelvic", 0.388, -0.0480, (0.016, -0.003), [[0, 0.050, -0.30], [0.5, 0.046, -0.20], [1, 0.024, -0.06]],
                 lambda t: fin_skin(t, 6, pale, pale * 0.75, white, L=L, thin=0.80, seed=8), (50, 40), open_=0.18, tilt=0.1, flutter=0.30)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#c5c09a"), rgb("#8d9488"), pupil=0.56, skin=rgb("#84918f"), glow=rgb("#ece3ae"), rim=rgb("#dadcd0"), dark_top=0.30, silver=0.50), px=120)
    f.save()


# -------------------------------------------------------------- yellowfin tuna ---

def tuna():
    """Yellowfin tuna (Thunnus albacares), ~1.25 m: a spindle as round as a barrel, midnight blue over
    the back with a broad band of green gold below it and a pale belly crossed by broken lines, two
    long yellow sickles, a row of yellow finlets to each side of the root of its tail and long,
    dark breast fins."""
    eye = (0.0715, 0.0065, 0.0150)
    f = Fish("tuna", 1.130,
             top=[[0, 0.0], [0.006, 0.0085], [0.020, 0.0215], [0.045, 0.0400], [0.08, 0.0620], [0.12, 0.0840], [0.17, 0.1060], [0.23, 0.1270], [0.30, 0.1435], [0.37, 0.1510], [0.44, 0.1500], [0.51, 0.1425], [0.58, 0.1290],
                  [0.65, 0.1090], [0.72, 0.0850], [0.79, 0.0595], [0.85, 0.0385], [0.90, 0.0240], [0.945, 0.0160], [0.975, 0.0145], [1.0, 0.0165]],
             bottom=[[0, -0.0060], [0.006, -0.0150], [0.020, -0.0270], [0.045, -0.0430], [0.08, -0.0620], [0.12, -0.0815], [0.17, -0.1025], [0.23, -0.1235], [0.30, -0.1395], [0.37, -0.1465], [0.44, -0.1450], [0.51, -0.1370],
                     [0.58, -0.1230], [0.65, -0.1025], [0.72, -0.0790], [0.79, -0.0555], [0.85, -0.0360], [0.90, -0.0225], [0.945, -0.0150], [0.975, -0.0135], [1.0, -0.0155]],
             wide=[[0, 0.0070], [0.02, 0.0260], [0.07, 0.0480], [0.13, 0.0700], [0.21, 0.0900], [0.31, 0.1010], [0.41, 0.1010], [0.53, 0.0890], [0.66, 0.0640], [0.78, 0.0380], [0.87, 0.0220], [0.92, 0.0165], [0.96, 0.0150], [1.0, 0.0090]],
             full=(2.05, 2.05), px=(1480, 640), head=1.5, tex=(1536, 1280), half=13)
    L = f.L
    night, blue, gold, green = rgb("#13202f"), rgb("#2b4960"), rgb("#a88f34"), rgb("#6b7d52")
    pearl, white, ink = rgb("#c2cbcd"), rgb("#e3e7e6"), rgb("#10151a")
    yellow = rgb("#e6be1f")
    lid = [(0.205, 0.066), (0.234, 0.036), (0.243, 0.000), (0.231, -0.040), (0.196, -0.078)]
    # how far down its flank the dark of the back comes, and the band of gold below it
    dark = [[0.0, -0.002], [0.05, 0.022], [0.12, 0.034], [0.25, 0.050], [0.40, 0.057], [0.55, 0.050], [0.68, 0.034], [0.80, 0.017], [0.90, 0.006], [1.0, 0.002]]
    band = [[0.0, -0.004], [0.08, 0.006], [0.20, 0.004], [0.35, -0.012], [0.50, -0.022], [0.65, -0.022], [0.78, -0.016], [0.90, -0.008], [1.0, -0.004]]

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 45, 5.0)
        up = level(f, t)
        body = smooth(-0.002, 0.012, behind(t, lid))
        a = np.interp(s, *np.array(dark).T) + 0.006 * (cloud - 0.5)
        b = np.interp(s, *np.array(band).T) + 0.010 * (cloud - 0.5)
        fine = fbm(t.x / 0.0034, t.g / 0.0034, 0.0, 46, 2)
        c = mix(pearl * np.ones(3), white, 0.75 * smooth(-0.35, -0.85, up))
        # some twenty pale lines across the belly, every other one a row of dots
        k = (s - 0.30 + 0.10 * (h + 0.05)) / 0.0262
        i = np.floor(k)
        d = np.abs(k - i - 0.5)
        j = h / 0.0135 + 0.37 * i
        dots = np.where(np.mod(i, 2.0) < 0.5, 1.0, smooth(0.34, 0.20, np.abs(j - np.floor(j) - 0.5)))
        lines = smooth(0.13, 0.05, d) * dots * smooth(b + 0.004, b - 0.012, h) * smooth(-0.92, -0.70, up) * smooth(0.27, 0.33, s) * smooth(0.90, 0.80, s)
        c = c * (1.0 - 0.13 * smooth(0.32, 0.42, s) * smooth(-0.2, -0.45, up) * smooth(0.95, 0.80, s))[..., None]
        c = mix(c, rgb("#f1f4f2"), 0.62 * lines)
        # green gold between them: brightest in its middle and toward the tail, in blurred bars
        in_band = smooth(b - 0.016, b + 0.010, h)
        w = np.clip((h - b) / np.maximum(a - b, 1e-4), 0.0, 1.0)
        c = mix(c, green, 0.92 * in_band)
        c = mix(c, gold, 0.90 * in_band * smooth(0.0, 0.35, w) * smooth(1.05, 0.65, w) * (0.45 + 0.55 * smooth(0.20, 0.50, s)))
        c = c * (1.0 - 0.10 * in_band * smooth(0.4, 0.8, np.sin((s - 0.2) / 0.040 * 2.0 * np.pi + 3.0 * cloud)))[..., None]
        # the back comes down over it in a line of fine grains
        edge = (h - a) / 0.0045 + 7.5 * (fine - 0.5) * smooth(0.02, 0.0, np.abs(h - a))
        c = mix(c, blue, 0.94 * smooth(-1.0, 0.6, edge))
        c = mix(c, night, 0.92 * smooth(0.0, 0.40, (h - a) / np.maximum(f.top(s) - a, 1e-4) + 0.25 * (cloud - 0.5)))
        # behind its head the scales are larger: the corselet
        big = smooth(0.24, 0.27, s) * smooth(0.46, 0.36, s + 0.9 * np.abs(h - 0.01)) * body
        e1, along, across, r1, r2 = scaly(t, f, 110, 0.95, seed=47, bare=body)
        c = c * (1.0 + (0.05 + 0.08 * big) * (2.0 * r1 - 1.0))[..., None]
        # the groove in which its first back fin lies folded
        groove_ = smooth(0.0036, 0.0014, np.abs(t.P[..., 0])) * smooth(0.0, 0.004, h) * smooth(0.305, 0.320, s) * smooth(0.545, 0.525, s)
        c = mix(c, ink, 0.8 * groove_)
        head = mix(mix(pearl, rgb("#98a9b4"), smooth(0.42, 0.68, cloud)), white, 0.6 * smooth(-0.2, -0.7, up))
        head = mix(head, blue, 0.95 * smooth(a - 0.010, a + 0.004, h))
        head = mix(head, mix(green, gold, 0.4), 0.62 * smooth(b - 0.004, b + 0.010, h) * smooth(a + 0.002, a - 0.008, h) * smooth(0.06, 0.12, s))
        head = mix(head, night, 0.92 * smooth(a, a + 0.030, h))
        head = mix(head, night, 0.60 * smooth(0.030, 0.004, s) * smooth(-0.012, 0.004, h))
        c = mix(head, c, body)
        c = mix(c, night, 0.94 * smooth(0.925, 0.985, s + 0.4 * np.abs(h)))
        c = shaded(t, c, 0.86, 1.02, 0.06)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.008, -0.0040), (0.018, -0.0120), (0.046, -0.0255), (0.066, -0.0370)], lips=rgb("#5c6a72"), lip=0.0045, gape=0.0011,
                         jaw=[(0.018, -0.0060), (0.044, -0.0180), (0.073, -0.0360)], jaw_w=(0.0040, 0.0085), lid=lid, pre=[(0.136, 0.040), (0.156, 0.004), (0.148, -0.034), (0.114, -0.060)],
                         nostril=[(0.036, 0.0205), (0.044, 0.0245)], creases=(1.5, 1.9), deep=0.75)
        height = height + shingle(e1, along, across, r1, r2, L * 0.0055, 0.3) * (0.35 + 0.9 * big) * body - 0.0025 * groove_
        shine = mix(0.50, 0.56 * (0.75 + 0.35 * r2), body) * (1.0 - 0.55 * in_band) * (1.0 - 0.95 * smooth(-0.8, 0.8, (h - a) / 0.006)) * smooth(0.98, 0.92, s)
        return Skin(c, height, rough=0.27 + 0.10 * smooth(0.0, 0.03, h - a), silver=np.clip(shine, 0.0, 0.72))

    f.body(skin, motion=None)

    def scythe(n, seed, foot):
        """Yellow, darker at its foot and along its front edge."""
        def paint(t):
            k = fin_skin(t, n, yellow, yellow * 0.72, foot, L=L, thin=0.45, seed=seed, split=0.35, cut=0.01, fray=0.015)
            k.color = mix(k.color, rgb("#3a3f2a"), 0.75 * smooth(0.42, 0.10, t.r))
            k.color = mix(k.color, rgb("#6f6a22"), 0.45 * smooth(0.040, 0.010, t.q) * smooth(0.95, 0.6, t.r))
            return k
        return paint

    # the first back fin, folded in its groove, and the two sickles
    f.back_fin("dorsal", 0.318, 0.530, [[0, 0.060, 0.007], [0.3, 0.070, 0.011], [0.7, 0.045, 0.008], [1.0, 0.012, 0.002]], lambda t: fin_skin(t, 13, rgb("#4e5140"), rgb("#2a3034"), night, L=L, thin=0.3, seed=2, split=1.0), (220, 26), flutter=0.0)
    scimitar(f, "dorsal2", 0.545, 0.632, (0.310, 0.185), scythe(13, 3, night), (420, 250))
    scimitar(f, "anal", 0.572, 0.655, (0.280, 0.195), scythe(12, 5, pearl), (400, 250), below=True)
    finlets(f, "finlets", 0.642, 0.972, 9, 0.0245, yellow, ink, (460, 34), seed=7)
    finlets(f, "finlets2", 0.664, 0.972, 8, 0.0215, yellow * 0.92, ink, (430, 30), below=True, seed=9)
    keels(f, 0.905, 0.992, 0.0150, night)

    def tail(t):
        k = fin_skin(t, 21, rgb("#5d5f45"), rgb("#33372f"), night, L=L, thin=0.25, split=0.12, cut=0.006, fray=0.012, seed=4)
        k.color = mix(k.color, rgb("#8a8238"), 0.35 * smooth(0.15, 0.5, t.r) * smooth(0.95, 0.6, t.r))
        k.color = mix(k.color, ink, 0.45 * smooth(0.12, 0.0, np.minimum(t.q, 1.0 - t.q)))
        return k

    lunate(f, 1.120, 0.172, 1.022, tail, (-0.0150, 0.0160), px=(230, 400), soft=0.25, hollow=1.35)

    def pectoral(t):
        k = fin_skin(t, 20, rgb("#2c3942"), rgb("#1a242c"), night, L=L, thin=0.30, seed=6, split=0.30, fray=0.012, cut=0.008)
        k.color = mix(k.color, rgb("#6d7436"), 0.25 * smooth(0.4, 0.9, t.q))
        return k

    f.paired_fin("pectoral", 0.252, 0.0035, (0.006, -0.034), [[0, 0.292, 0.13], [0.12, 0.246, 0.09], [0.28, 0.160, 0.03], [0.50, 0.086, -0.10], [0.76, 0.048, -0.32], [1, 0.030, -0.55]], rooted(pectoral, rgb("#4b5348"), 0.15), (350, 100), open_=0.20, tilt=0.06, cup=-0.12, nr=9, sweep=-0.50, flutter=0.3, sink=0.0012)
    f.paired_fin("pelvic", 0.292, -0.1330, (0.026, -0.004), [[0, 0.098, -0.24], [0.4, 0.082, -0.16], [1, 0.036, -0.04]], lambda t: fin_skin(t, 6, mix(yellow, pearl, 0.35), yellow * 0.7, pearl, L=L, thin=0.5, seed=8), (110, 74), open_=0.16, tilt=0.1, flutter=0.2)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#8d8c74"), rgb("#4c5252"), pupil=0.50, skin=rgb("#2f3d47"), glow=rgb("#d8c98a"), rim=rgb("#a9a98f"), dark_top=0.45, silver=0.45), px=130)
    f.save()


# ----------------------------------------------------------------------- wahoo ---

def wahoo():
    """Wahoo (Acanthocybium solandri), ~1.4 m: a mackerel drawn out to a spear, with a beak for a snout,
    steel blue over the back, some twenty-five wavy pale bars down its flanks, a long low back fin
    and small stiff lobes to its tail."""
    eye = (0.148, 0.0065, 0.0130)
    f = Fish("wahoo", 1.300,
             top=[[0, 0.0], [0.006, 0.0040], [0.025, 0.0092], [0.05, 0.0150], [0.08, 0.0222], [0.115, 0.0310], [0.148, 0.0385], [0.20, 0.0515], [0.264, 0.0630], [0.33, 0.0725], [0.40, 0.0790], [0.47, 0.0820], [0.54, 0.0810],
                  [0.61, 0.0755], [0.68, 0.0655], [0.75, 0.0515], [0.82, 0.0365], [0.88, 0.0240], [0.93, 0.0155], [0.965, 0.0122], [1.0, 0.0125]],
             bottom=[[0, -0.0040], [0.006, -0.0085], [0.025, -0.0150], [0.05, -0.0205], [0.08, -0.0265], [0.115, -0.0340], [0.148, -0.0405], [0.20, -0.0545], [0.264, -0.0685], [0.33, -0.0750], [0.40, -0.0765], [0.47, -0.0755],
                     [0.54, -0.0720], [0.61, -0.0655], [0.68, -0.0560], [0.75, -0.0440], [0.82, -0.0318], [0.88, -0.0215], [0.93, -0.0145], [0.965, -0.0115], [1.0, -0.0115]],
             wide=[[0, 0.0040], [0.02, 0.0120], [0.06, 0.0190], [0.11, 0.0270], [0.16, 0.0345], [0.23, 0.0440], [0.32, 0.0520], [0.42, 0.0555], [0.53, 0.0530], [0.64, 0.0445], [0.75, 0.0310], [0.85, 0.0190], [0.92, 0.0130], [0.96, 0.0115], [1.0, 0.0075]],
             full=(2.05, 2.05), px=(1480, 330), head=1.6, tex=(1536, 800))
    L = f.L
    back, blue, silver, white = rgb("#2f4450"), rgb("#5d7c90"), rgb("#b9c6cc"), rgb("#e4e8e8")
    pale, ink, olive = rgb("#b4cfe2"), rgb("#141b21"), rgb("#6f7a5e")
    lid = [(0.232, 0.046), (0.258, 0.028), (0.266, -0.004), (0.254, -0.038), (0.214, -0.054)]
    gape = [(-0.004, -0.0015), (0.035, -0.0055), (0.080, -0.0125), (0.118, -0.0225), (0.134, -0.0285)]
    side = [(0.268, 0.0480), (0.36, 0.0500), (0.450, 0.0470), (0.478, 0.0300), (0.510, 0.0080), (0.560, 0.0020), (0.68, 0.0010), (0.80, 0.0020), (0.95, 0.0010)]

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 49, 5.0)
        up = level(f, t)
        body = smooth(-0.002, 0.010, behind(t, lid))
        edge, along, across, r1, r2 = scaly(t, f, 60, 0.95, seed=93, bare=body)

        def coat(c):
            """What the head and the flanks share: steel over the back, by and by, and a white belly."""
            c = mix(c, blue, 0.88 * smooth(-0.25, 0.25, up + 0.30 * (cloud - 0.5)))
            c = mix(c, back, 0.92 * smooth(0.25, 0.80, up + 0.30 * (cloud - 0.5)))
            return mix(c, white, 0.80 * smooth(-0.30, -0.80, up))

        c = coat(silver * np.ones(3))
        # the bars: wavy, of uneven width, and here and there two run into one
        wave = 0.0022 * np.sin(h * 80.0 + 5.0 * noise(s * 20.0, 0.0, 0.0, 51)) + 0.0075 * (fbm(s * 13.0, h * 20.0, 0.0, 52, 2) - 0.5)
        k = (s - 0.290 + wave) / 0.0268
        i = np.floor(k)
        own, two = noise(i * 3.9, 4.0, 0.0, 53), noise(i * 7.7, 9.0, 0.0, 54)
        d = np.abs(k - i - 0.5 - 0.22 * (own - 0.5))
        fork = smooth(0.60, 0.72, two) * smooth(0.010, 0.045, h)
        d = np.abs(d - 0.17 * fork)
        low = -0.018 - 0.022 * own + 0.030 * smooth(0.80, 0.96, s)
        bar = smooth(0.27, 0.04, d + 0.10 * fork) * smooth(low - 0.012, low + 0.016, h) * smooth(0.284, 0.305, s) * smooth(0.985, 0.955, s)
        c = mix(c, pale, (0.58 - 0.26 * smooth(0.45, 1.0, up)) * (0.75 + 0.5 * own) * bar)
        c = c * (1.0 - 0.08 * smooth(0.25, 0.45, d) * smooth(low, low + 0.03, h) * body)[..., None]
        c = c * (0.95 + 0.10 * r1)[..., None]
        c = mix(c, back, 0.92 * smooth(0.950, 0.995, s))
        c = c * (1.0 - 0.35 * swath(s, h, [(a, b, 0.0006) for a, b in side], soft=0.0007))[..., None]
        head = coat(mix(white, silver, np.clip(0.4 + 1.2 * (cloud - 0.5), 0, 1)))
        head = mix(head, olive, 0.40 * smooth(0.0, 0.5, up) * smooth(1.05, 0.7, up))
        head = mix(head, back * 0.8, 0.55 * smooth(0.030, 0.0, s))
        c = mix(head * (0.92 + 0.16 * cloud)[..., None], c, body)
        c = shaded(t, c, 0.84, 1.02, 0.06)
        c, height = face(t, L, c, eye=eye, mouth=gape, lips=rgb("#8c999d"), lip=0.0034, gape=0.0014, jaw=[(0.030, -0.0010), (0.085, -0.0080), (0.140, -0.0250)], jaw_w=(0.0022, 0.0062), lid=lid,
                         pre=[(0.200, 0.030), (0.215, 0.000), (0.206, -0.034), (0.172, -0.044)], nostril=[(0.098, 0.0185), (0.106, 0.0205)], creases=(1.5, 1.9), deep=0.75)
        c = mix(c, rgb("#dfe0d6"), 0.70 * fangs(t, gape, 46, 0.0022, 14))
        height = height + shingle(edge, along, across, r1, r2, L * 0.0036, 0.4) * body
        shine = mix(0.58, 0.62 * (0.65 + 0.5 * r2), body) * (1.0 - 0.78 * smooth(-0.10, 0.50, up)) * smooth(0.985, 0.94, s)
        return Skin(c, height, rough=0.29 + 0.12 * smooth(0.0, 0.6, up), silver=np.clip(shine, 0.0, 0.76))

    f.body(skin)
    dusk, web = rgb("#1f2a33"), rgb("#4a5d6a")

    def fins(n, seed, dark, thin=0.45, **kw):
        def paint(t):
            k = fin_skin(t, n, web, web * 0.55, blue * 0.8, L=L, thin=thin, seed=seed, **kw)
            k.color = mix(k.color, dusk, dark * smooth(0.10, 0.85, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.290, 0.682, [[0, 0.028, 0.016], [0.04, 0.036, 0.026], [0.25, 0.034, 0.021], [0.55, 0.030, 0.016], [0.85, 0.024, 0.012], [1.0, 0.012, 0.004]], fins(26, 2, 0.6, spines=26, notch=0.42), (600, 40), flutter=0.25, columns=27)
    sickle(f, "dorsal2", 0.690, 0.742, (0.052, 0.036), 0.004, fins(12, 3, 0.7, split=0.3), (110, 66), part=0.80, columns=13)
    sickle(f, "anal", 0.714, 0.762, (0.050, 0.034), 0.004, fins(12, 5, 0.4, split=0.3), (104, 62), below=True, part=0.80, columns=13)
    finlets(f, "finlets", 0.752, 0.985, 9, 0.0125, web * 0.8, dusk, (380, 24), seed=7)
    finlets(f, "finlets2", 0.772, 0.985, 9, 0.0115, web * 0.9, dusk, (350, 22), below=True, seed=9)
    keels(f, 0.925, 0.996, 0.0095, mix(back, blue, 0.5))

    def tail(t):
        k = fin_skin(t, 21, rgb("#4a5b66"), rgb("#2c3942"), back, L=L, thin=0.28, split=0.14, cut=0.006, fray=0.012, seed=4)
        k.color = mix(k.color, dusk, 0.60 * smooth(0.30, 0.95, t.r))
        return k

    lunate(f, 1.080, 0.135, 1.028, tail, (-0.0112, 0.0122), px=(200, 330), soft=0.25, hollow=1.25)
    f.paired_fin("pectoral", 0.280, -0.0020, (0.004, -0.022), [[0, 0.082, 0.06], [0.3, 0.072, -0.02], [0.7, 0.042, -0.20], [1, 0.020, -0.42]],
                 rooted(lambda t: fin_skin(t, 14, rgb("#51636f"), rgb("#33414b"), blue, L=L, thin=0.45, seed=6), rgb("#7a94a4"), 0.35), (120, 60), open_=0.22, tilt=0.08, nr=5, flutter=0.35, sink=0.0008)
    f.paired_fin("pelvic", 0.296, -0.0680, (0.014, -0.003), [[0, 0.050, -0.34], [0.5, 0.044, -0.24], [1, 0.022, -0.08]], lambda t: fin_skin(t, 6, rgb("#aebac0"), rgb("#7d8a92"), white, L=L, thin=0.7, seed=8), (70, 50), open_=0.2, tilt=0.1, flutter=0.3)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#b8baa6"), rgb("#7e8a8c"), pupil=0.52, skin=rgb("#7d8d94"), glow=rgb("#e6dfb8"), rim=rgb("#d3d8d2"), dark_top=0.30, silver=0.50), px=130)
    f.save()


# --------------------------------------------------------------- giant sunfish ---

def sunfish():
    """Giant sunfish (Mola alexandrini), a disc of 2 m from its mouth to its rim and 3 m from tip to tip:
    a bump over its eye and another under its chin, slate skin in long ridges, with pale spots that
    run into a net about its breast fins and down to a pale belly, a small round mouth that never
    shuts, and two great paddles, one on its back and one below it, instead of a tail, that beat
    together (SCULL in fauna.gdshaderinc)."""
    eye = (0.148, 0.0700, 0.0185)
    f = Fish("sunfish", 2.000,
             top=[[0, 0.0], [0.002, 0.0210], [0.006, 0.0330], [0.014, 0.0520], [0.03, 0.0890], [0.06, 0.1470], [0.10, 0.2090], [0.14, 0.2520], [0.18, 0.2770], [0.23, 0.2930], [0.29, 0.3040], [0.36, 0.3160], [0.44, 0.3290], [0.52, 0.3390],
                  [0.60, 0.3430], [0.68, 0.3390], [0.75, 0.3260], [0.81, 0.3040], [0.865, 0.2690], [0.910, 0.2240], [0.945, 0.1740], [0.970, 0.1250], [0.988, 0.0720], [1.0, 0.0100]],
             bottom=[[0, 0.0], [0.002, -0.0200], [0.006, -0.0310], [0.014, -0.0500], [0.03, -0.0940], [0.06, -0.1500], [0.10, -0.1960], [0.14, -0.2240], [0.18, -0.2440], [0.23, -0.2640], [0.29, -0.2840], [0.36, -0.3010], [0.44, -0.3140], [0.52, -0.3210],
                     [0.60, -0.3220], [0.68, -0.3160], [0.75, -0.3020], [0.81, -0.2800], [0.865, -0.2470], [0.910, -0.2050], [0.945, -0.1590], [0.970, -0.1130], [0.988, -0.0650], [1.0, -0.0100]],
             wide=[[0, 0.0], [0.002, 0.0190], [0.008, 0.0280], [0.02, 0.0380], [0.05, 0.0580], [0.09, 0.0800], [0.14, 0.0990], [0.21, 0.1150], [0.30, 0.1230], [0.40, 0.1190], [0.50, 0.1060], [0.60, 0.0870], [0.70, 0.0630], [0.79, 0.0400], [0.86, 0.0250],
                   [0.91, 0.0165], [0.95, 0.0120], [0.98, 0.0085], [1.0, 0.0050]],
             mid=[[0, 0.0], [0.10, 0.0100], [0.30, 0.0100], [0.60, 0.0080], [1.0, 0.0]], full=(1.72, 1.68), px=(1880, 1240), head=1.15, tex=(2048, 2048), half=21,
             rings=np.array([0.0006, 0.002, 0.0045, 0.009, 0.016, 0.026, 0.038, 0.052, 0.068, 0.085, 0.103, 0.122, 0.142, 0.164, 0.190, 0.222, 0.260, 0.305, 0.355, 0.41, 0.465, 0.52, 0.575, 0.63, 0.68, 0.73, 0.775, 0.815, 0.85, 0.88, 0.907, 0.930, 0.950, 0.967, 0.981, 0.992, 0.9985]))
    L = f.L
    slate, brown, night = rgb("#3d454b"), rgb("#4c4a47"), rgb("#23292e")
    pale, belly = rgb("#a9b3b1"), rgb("#bcc3bf")
    # where the rim lies behind each height, for the bands that follow it
    q = np.linspace(0.62, 0.9995, 300)
    rim_h = np.concatenate([f.bottom(q)[::1], f.top(q)[::-1]])
    rim_s = np.concatenate([q, q[::-1]])
    order = np.argsort(rim_h)

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 55, 4.0)
        up = level(f, t)
        gap = np.interp(h, rim_h[order], rim_s[order]) - s                          # how far before the rim
        about = np.arctan2(h, s - 0.45)                                             # round it
        c = mix(slate * np.ones(3), brown, np.clip(0.5 + 1.6 * (cloud - 0.5), 0, 1) * 0.55)
        c = mix(c, night, 0.55 * smooth(0.35, 0.95, up + 0.3 * (cloud - 0.5)))
        # the net: one field of blots, which are spots where only its peaks are pale, a labyrinth where
        # half of it is, and run together into the belly
        wob = 0.7 * (fbm(s * 34.0, h * 34.0, 0.0, 56, 3) - 0.5)
        blot = 0.70 * noise(s * 42.0 + wob, h * 46.0, 0.0, 57) + 0.30 * noise(s * 88.0, h * 92.0 + wob, 0.0, 58)
        fin_ = np.exp(-(((s - 0.360) / 0.230) ** 2 + ((h + 0.020 - 0.20 * (s - 0.33)) / 0.150) ** 2) ** 1.3)
        under = smooth(-0.090, -0.215, h + 0.10 * (cloud - 0.5) - 0.06 * smooth(0.55, 0.80, s)) * smooth(0.055, 0.13, s) * smooth(0.90, 0.78, s)
        mask = np.exp(-((h - 0.055 - 0.10 * (s - 0.12)) / 0.050) ** 2) * smooth(0.27, 0.20, s)             # a dark mask from its snout past the eye
        far = 0.84 - 0.37 * fin_ - 0.72 * under + 0.30 * mask
        net = smooth(far - 0.050, far + 0.040, blot)
        spots = np.zeros_like(s)
        for apart, few, much, seed in ((0.034, 0.25, 0.55, 59), (0.090, 0.62, 0.42, 75)):
            # small ones, close together, and among them a few as large as a hand
            d, _, who, _, _ = cells(s / apart + 0.6 * wob, h / apart + 0.5 * wob, seed, 0.85)
            own = np.clip((who - few) / (1.0 - few), 0.0, 1.0)
            size = 0.12 + 0.20 * own
            spots = np.maximum(spots, much * (0.45 + 0.55 * own) * smooth(size + 0.09, size - 0.07, d) * (who > few))
        spots = spots * smooth(0.24, 0.46, s) * smooth(0.055, 0.085, gap) * smooth(1.0, 0.55, up) * (1.0 - mask)
        tone = mix(pale, belly, smooth(0.0, 1.0, under))
        c = mix(c, tone * (0.84 + 0.32 * cloud)[..., None], np.maximum((0.62 + 0.26 * under + 0.10 * cloud) * net, spots))
        c = mix(c, rgb("#8d9797"), 0.55 * under * smooth(0.48, 0.70, fbm(s * 9.0, h * 13.0, 0.0, 76, 4)))
        c = mix(c, night, 0.45 * mask * (1.0 - net))
        # old scratches, and the rasp of its skin
        rasp = fbm(t.x / 0.006, t.g / 0.006, 0.0, 60, 3) - 0.5
        scar = np.zeros_like(s)
        for a, b, e, g in ((0.44, 0.17, 0.60, 0.215), (0.52, -0.05, 0.66, -0.12), (0.24, 0.17, 0.33, 0.215), (0.62, 0.10, 0.72, 0.075), (0.40, -0.14, 0.50, -0.10)):
            scar = np.maximum(scar, swath(s, h, [(a, b, 0.0006), (0.5 * (a + e), 0.5 * (b + g) + 0.006, 0.0014), (e, g, 0.0005)], soft=0.0010, ragged=0.004))
        c = mix(c, pale, 0.40 * scar)
        c = c * (1.0 + 0.24 * rasp)[..., None]
        # long folds along its flank, and the smooth pleated band where the paddle of its rear begins
        folds = np.zeros_like(s)
        for i, y in enumerate((0.205, 0.150, 0.095, 0.045, -0.010, -0.065)):
            line = y + 0.014 * np.sin(s * 7.0 + i * 1.7) + 0.020 * (fbm(s * 5.0, i * 3.0, 0.0, 61, 2) - 0.5) - 0.10 * (s - 0.6) * y / 0.2
            folds = np.maximum(folds, np.exp(-((h - line) / 0.0075) ** 2) * smooth(0.40, 0.52, s) * smooth(0.055, 0.12, gap) * (0.55 + 0.45 * noise(s * 9.0, i * 5.0, 0.0, 62)))
        c = c * (1.0 + 0.10 * folds)[..., None]
        pleat = smooth(0.095, 0.080, gap) * smooth(0.036, 0.050, gap) * smooth(0.70, 0.78, s)
        fan = np.sin(about * 62.0 + 3.0 * noise(about * 9.0, gap * 30.0, 0.0, 63))
        c = mix(c, night, 0.40 * pleat)
        c = c * (1.0 - 0.35 * np.exp(-((gap - 0.088) / 0.0040) ** 2) * smooth(0.70, 0.78, s) + 0.12 * pleat * fan)[..., None]
        # small knobs of bone along the rim
        k = about / 0.150
        knob = smooth(1.15, 0.75, np.hypot((k - np.floor(k) - 0.5) / 0.23, (gap - 0.010) / 0.0085)) * smooth(0.86, 0.92, s)
        c = mix(c, rgb("#7f8784"), 0.65 * knob)
        # the round hole of its gill, before the fin, and a mouth that never shuts
        hole = blots(s, h, [(0.318, 0.012, 0.0125, 0.0200)], 0.20, 0.15)
        ring = np.exp(-((np.hypot((s - 0.318) / 0.0125, (h - 0.012) / 0.0200) - 1.45) / 0.30) ** 2)
        c = mix(c, night * 0.35, 0.92 * hole)
        c = mix(c, pale, 0.25 * ring)
        r = np.hypot(t.P[..., 0] / L, h)
        c = mix(c, rgb("#8f8a86"), 0.75 * smooth(0.045, 0.026, r) * smooth(0.030, 0.012, s))              # the skin round it
        c = mix(c, rgb("#1a0f10"), 0.97 * smooth(0.0165, 0.0140, r) * (s < 0.05))
        c = mix(c, rgb("#d6cfbd"), 0.90 * smooth(0.0165, 0.0150, r) * smooth(0.0100, 0.0115, r) * smooth(0.0040, 0.0070, np.abs(h)) * (s < 0.05))   # the edges of its beak
        c = shaded(t, c, 0.84, 1.03, 0.10)
        c, height = face(t, L, c, eye=eye, lips=None, creases=(1.55, 1.95), deep=0.0)
        height = height + 0.0016 * rasp + 0.0100 * folds + 0.0030 * pleat * fan - 0.0070 * np.exp(-((gap - 0.088) / 0.0050) ** 2) * smooth(0.70, 0.78, s) + 0.0070 * knob \
            - 0.0180 * hole + 0.0060 * ring + 0.0016 * net + 0.0014 * spots - 0.0015 * scar
        return Skin(c, height, rough=0.56 + 0.10 * rasp, silver=0.10 * under)

    f.body(skin, edge=False)

    def lip(t):
        c = mix(rgb("#8b8684") * np.ones(t.r.shape + (3,)), rgb("#b9aaa2"), 0.6 * noise(t.r * 14.0, t.a * 5.0, 0.0, 64))
        fold = noise(t.r * 34.0, t.a * 3.0, 0.0, 65) - 0.5
        return Skin(c * (1.0 + 0.30 * fold)[..., None], 0.0010 * fold, rough=0.5)

    f.tube("lip", [(0.0, 0.0010, 0.0215), (0.0125, 0.0008, 0.0165), (0.0185, 0.0018, 0.0), (0.0125, 0.0010, -0.0165), (0.0, 0.0018, -0.0210)], [[0, 0.0066], [0.5, 0.0056], [1, 0.0074]], lip, (150, 40), sides=8, mirror=True)

    def paddle(seed, spotted):
        def paint(t):
            cloud = fbm(t.s * 9.0, t.h * 9.0, 0.0, seed, 4)
            c = mix(slate * np.ones(3), brown, np.clip(0.4 + 1.6 * (cloud - 0.5), 0, 1) * 0.6)
            c = mix(c, night, 0.45 * smooth(0.35, 1.0, t.r))
            rays = np.sin((t.q * (1.0 - 0.15 * t.r)) * 46.0 + 1.5 * noise(t.q * 6.0, t.r * 5.0, 0.0, seed + 1))
            wob = 0.4 * (fbm(t.s * 22.0, t.h * 22.0, 0.0, seed + 2, 2) - 0.5)
            d, _, who, _, _ = cells(t.s / 0.040 + wob, t.h / (0.085 if spotted else 0.050) + wob, seed + 3, 0.8)
            size = 0.08 + 0.24 * who
            spots = smooth(size + 0.10, size - 0.06, d) * (who > (0.45 if spotted else 0.75)) * smooth(0.92, 0.70, t.r) * smooth(0.12, 0.28, t.r)
            c = mix(c, pale, (0.45 if spotted else 0.16) * (0.5 + 0.5 * who) * spots)
            c = mix(c, night, 0.40 * smooth(0.24, 0.08, t.r))
            rasp = fbm(t.s * 150.0, t.h * 150.0, 0.0, seed + 4, 2) - 0.5
            c = c * (1.0 + 0.07 * rays * smooth(0.05, 0.4, t.r) + 0.20 * rasp)[..., None]
            return Skin(c, 0.0022 * rays * smooth(0.05, 0.4, t.r) + 0.0012 * rasp, rough=0.56, thin=0.10 * smooth(0.5, 1.0, t.r))
        return paint

    up, dn = (lambda s: float(f.top(np.array(s)))), (lambda s: float(f.bottom(np.array(s))))
    f.blade("dorsal", [[0, 0.605, up(0.605) - 0.055], [0.5, 0.735, up(0.735) - 0.045], [1, 0.870, up(0.870) - 0.030]],
            [[0, 0.786, 0.690], [0.12, 0.790, 0.728], [0.32, 0.803, 0.752], [0.55, 0.820, 0.752], [0.80, 0.838, 0.722], [1, 0.846, 0.680]], paddle(71, False), (640, 400), 0.052, nr=13, columns=15, bend=[[0, 0.050, -0.030], [0.35, 0.050, -0.022], [0.7, 0.012, -0.004], [1, 0.0, 0.0]], limb=2.0)
    f.blade("anal", [[0, 0.625, dn(0.625) + 0.055], [0.5, 0.745, dn(0.745) + 0.045], [1, 0.868, dn(0.868) + 0.030]],
            [[0, 0.798, -0.655], [0.12, 0.802, -0.692], [0.32, 0.815, -0.716], [0.55, 0.832, -0.716], [0.80, 0.850, -0.686], [1, 0.857, -0.645]], paddle(81, True), (640, 400), 0.052, nr=13, columns=15, bend=[[0, 0.050, -0.030], [0.35, 0.050, -0.022], [0.7, 0.012, -0.004], [1, 0.0, 0.0]], limb=2.0)
    for name, k, y in (("dorsal", 1.0, up(0.735) - 0.02), ("anal", -1.0, dn(0.745) + 0.02)):
        print("  sunfish: %s turns about y %.4f, z %.4f" % (name, y * L, (0.735 - f.centre) * L))

    def fan(t):
        k = fin_skin(t, 13, slate * 0.95, night, slate, L=L * 0.6, thin=0.10, seed=73, split=0.55, cut=0.012, fray=0.02, rough=0.58)
        k.color = mix(k.color, pale, 0.14 * smooth(0.60, 0.80, noise(t.q * 9.0, t.r * 6.0, 0.0, 74)))
        return k

    f.paired_fin("pectoral", 0.366, 0.0120, (0.006, -0.066), [[0, 0.122, 0.92], [0.2, 0.150, 0.62], [0.42, 0.160, 0.26], [0.64, 0.150, -0.08], [0.84, 0.122, -0.40], [1, 0.082, -0.72]], rooted(fan, slate * 0.9, far=0.22), (230, 230), open_=0.42, tilt=0.10, nr=7, cup=0.18, row=True, sink=0.0015)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#6f6a5a"), rgb("#4b4d4a"), pupil=0.50, skin=rgb("#4c5356"), glow=rgb("#c8bf9c"), rim=rgb("#8d918a"), dark_top=0.35, silver=0.25), px=130, bulge=0.36)
    f.save()


# -------------------------------------------------------------------- sailfish ---

SAIL = dict(foot=(0.292, 0.782), lean=(0.42, 0.62), long=[[0, 0.140], [0.035, 0.158], [0.075, 0.150], [0.115, 0.112], [0.17, 0.116], [0.24, 0.150], [0.31, 0.198], [0.38, 0.226], [0.46, 0.236], [0.56, 0.232], [0.66, 0.212], [0.76, 0.172], [0.85, 0.122], [0.93, 0.070], [1.0, 0.026]])


def sailfish():
    """Sailfish (Istiophorus platypterus), ~2.6 m: a flat blade of a fish behind a long round bill, dark
    blue over the back, bronze and blue on its flanks, with some twenty rows of pale blue dots, a sail
    along its back that folds away into a groove (SAIL in fauna.gdshaderinc), and two threads for
    pelvic fins."""
    eye = (0.2440, 0.0065, 0.0125)
    f = Fish("sailfish", 2.200,
             top=[[0, 0.0], [0.010, 0.0022], [0.05, 0.0042], [0.10, 0.0066], [0.140, 0.0092], [0.175, 0.0135], [0.205, 0.0215], [0.230, 0.0295], [0.255, 0.0375], [0.285, 0.0475], [0.32, 0.0555], [0.37, 0.0597], [0.43, 0.0605], [0.50, 0.0588],
                  [0.58, 0.0552], [0.66, 0.0503], [0.74, 0.0440], [0.81, 0.0372], [0.87, 0.0306], [0.92, 0.0246], [0.96, 0.0212], [1.0, 0.0215]],
             bottom=[[0, 0.0], [0.010, -0.0018], [0.05, -0.0036], [0.10, -0.0056], [0.140, -0.0078], [0.1475, -0.0120], [0.158, -0.0170], [0.175, -0.0208], [0.205, -0.0268], [0.230, -0.0315], [0.255, -0.0362], [0.285, -0.0418], [0.32, -0.0472],
                     [0.37, -0.0532], [0.43, -0.0572], [0.50, -0.0585], [0.58, -0.0572], [0.66, -0.0530], [0.74, -0.0462], [0.81, -0.0390], [0.87, -0.0320], [0.92, -0.0255], [0.96, -0.0212], [1.0, -0.0205]],
             wide=[[0, 0.0], [0.010, 0.0024], [0.05, 0.0046], [0.10, 0.0066], [0.145, 0.0084], [0.175, 0.0140], [0.205, 0.0200], [0.24, 0.0258], [0.28, 0.0305], [0.34, 0.0345], [0.42, 0.0358], [0.52, 0.0345], [0.64, 0.0300], [0.76, 0.0236], [0.86, 0.0172], [0.93, 0.0130],
                   [0.97, 0.0112], [1.0, 0.0080]],
             full=(1.95, 2.0), px=(1980, 330), head=1.35, tex=(2048, 1152),
             rings=np.array([0.0006, 0.004, 0.012, 0.030, 0.055, 0.085, 0.115, 0.138, 0.146, 0.152, 0.162, 0.178, 0.194, 0.212, 0.230, 0.250, 0.272, 0.298, 0.330, 0.37, 0.415, 0.46, 0.51, 0.56, 0.61, 0.66, 0.71, 0.76, 0.805, 0.845, 0.882, 0.915, 0.945, 0.973, 1.0]))
    L = f.L
    night, navy, bronze, silver = rgb("#121a29"), rgb("#24405f"), rgb("#7c8885"), rgb("#b3bfc6")
    white, sky, ink = rgb("#dfe4e4"), rgb("#6fb2e6"), rgb("#0d1118")
    lid = [(0.302, 0.030), (0.322, 0.010), (0.328, -0.012), (0.316, -0.032), (0.280, -0.040)]
    gape = [(0.140, -0.0080), (0.168, -0.0105), (0.198, -0.0145), (0.226, -0.0205)]
    side = [(0.330, 0.0300), (0.370, 0.0270), (0.410, 0.0150), (0.460, 0.0045), (0.56, 0.0020), (0.75, 0.0010), (0.98, 0.0005)]

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 65, 5.0)
        up = level(f, t)
        body = smooth(-0.002, 0.010, behind(t, lid))

        def coat(c):
            """What the head and the flanks share: night blue over the back, by and by, and a white belly."""
            c = mix(c, bronze, 0.62 * smooth(-0.55, -0.10, up + 0.35 * (cloud - 0.5)))
            c = mix(c, navy, 0.93 * smooth(0.10, 0.42, up + 0.16 * (cloud - 0.5)))
            c = mix(c, night, 0.90 * smooth(0.48, 0.80, up + 0.20 * (cloud - 0.5)))
            return mix(c, white, 0.80 * smooth(-0.35, -0.85, up))

        c = coat(silver * np.ones(3))
        # its scales are splinters under the skin: a fine grain along it
        grain = fbm(t.s * L / 0.010, t.g / 0.0022, 0.0, 66, 3) - 0.5
        c = c * (1.0 + 0.16 * grain)[..., None]
        # the bars, each a file of pale blue dots; they light up when it hunts
        k = (s - 0.338 + 0.05 * h) / 0.0315
        i = np.floor(k)
        d = (k - i - 0.5) * 0.0315
        j = h / 0.0088 + 0.5 * np.mod(i, 2.0)
        e = (j - np.floor(j) - 0.5) * 0.0088
        zone = smooth(-0.045, -0.030, h) * smooth(0.70, 0.45, up) * smooth(0.332, 0.350, s) * smooth(0.965, 0.945, s)
        dot = smooth(0.0027, 0.0015, np.hypot(d, e)) * zone
        bar = smooth(0.0085, 0.0040, np.abs(d)) * zone
        c = mix(c, navy * 1.15, 0.30 * bar)
        c = mix(c, sky, 0.62 * dot)
        c = mix(c, night, 0.92 * smooth(0.945, 0.992, s))
        c = c * (1.0 - 0.28 * swath(s, h, [(a, b, 0.0006) for a, b in side], soft=0.0007))[..., None]
        groove_ = smooth(0.0045, 0.0015, np.abs(t.P[..., 0])) * smooth(0.0, 0.004, h) * smooth(0.280, 0.292, s) * smooth(0.800, 0.785, s)
        c = mix(c, ink, 0.85 * groove_)
        head = coat(mix(white, silver, np.clip(0.4 + 1.2 * (cloud - 0.5), 0, 1)))
        head = mix(head, night * 1.1, 0.80 * smooth(0.012, 0.026, h - 0.10 * (s - 0.244)))
        bill = smooth(0.168, 0.140, s)
        head = mix(head, mix(rgb("#2a2f36"), rgb("#5d6167"), smooth(0.2, -0.6, up)), 0.92 * bill * smooth(-0.0125, -0.0095, h + 0.02 * smooth(0.14, 0.17, s)))
        c = mix(head * (0.92 + 0.16 * cloud)[..., None], c, body)
        c = shaded(t, c, 0.84, 1.02, 0.06)
        c, height = face(t, L, c, eye=eye, mouth=gape, lips=rgb("#4d555c"), lip=0.0026, gape=0.0012, lid=lid, pre=[(0.268, 0.018), (0.284, -0.004), (0.276, -0.026), (0.246, -0.033)],
                         nostril=[(0.222, 0.0165), (0.2265, 0.0175)], creases=(1.5, 1.9), deep=0.75)
        rasp = fbm(t.s * L / 0.0022, t.g / 0.0022, 0.0, 67, 2) - 0.5                 # the bill is as rough as a file
        height = height + 0.0009 * grain * body + 0.0007 * rasp * bill - 0.0030 * groove_
        shine = mix(0.42, 0.50, body) * (1.0 - 0.85 * smooth(-0.30, 0.15, up)) * (1.0 - bill) * (1.0 - dot) * smooth(0.98, 0.93, s)
        return Skin(c, height, alpha=1.0 - 0.25 * bar, rough=0.29 + 0.10 * smooth(0.0, 0.6, up) + 0.15 * bill, silver=np.clip(shine, 0.0, 0.60))      # (alpha: SAIL in fauna.gdshaderinc)

    f.body(skin)
    dusk = rgb("#1b2436")

    # the sail: straight rays, each with a lean of its own, so that the shader can lay them down
    columns, nr = 41, 9
    q, r = np.linspace(0.0, 1.0, columns), np.linspace(0.0, 1.0, nr)
    foot = SAIL["foot"][0] + (SAIL["foot"][1] - SAIL["foot"][0]) * q
    long, lean = curve(SAIL["long"], q), SAIL["lean"][0] + SAIL["lean"][1] * q
    Q, R = np.meshgrid(q, r, indexing="ij")
    S = foot[:, None] + np.sin(lean)[:, None] * long[:, None] * R
    H = f.top(foot)[:, None] - 0.0030 + np.cos(lean)[:, None] * long[:, None] * R
    P = f.place(0.0 * S, S, H)
    N = np.zeros_like(P)
    N[..., 0] = 1.0

    def sail(t):
        n = 42
        k = fin_skin(t, n, rgb("#18233e"), rgb("#26334f"), night, L=L * 0.4, thin=0.34, seed=68, split=1.0, spines=n, notch=0.10, rough=0.55)
        k.color = mix(k.color, rgb("#3d3a5e"), 0.45 * smooth(0.45, 0.75, fbm(t.q * 7.0, t.r * 4.0, 0.0, 69, 3)) * smooth(0.3, 0.9, t.r))
        # files of round spots, one between each two rays
        a = t.q * n
        far = np.interp(t.q, q, long) * t.r
        b = far / 0.0150 + 0.5 * np.mod(np.floor(a), 2.0)
        apart = (SAIL["foot"][1] - SAIL["foot"][0]) / n
        spot = smooth(0.0042, 0.0026, np.hypot((a - np.floor(a) - 0.5) * apart, (b - np.floor(b) - 0.5) * 0.0150)) * smooth(0.015, 0.03, far) * smooth(0.95, 0.80, t.r)
        k.color = mix(k.color, ink, 0.80 * spot * (noise(np.floor(a) * 3.1, np.floor(b) * 5.7, 0.0, 70) > 0.32))
        k.color = mix(k.color, rgb("#2a4f8c"), 0.30 * smooth(0.20, 0.02, t.r))
        return k

    print("  sailfish: sail Vector4(%.4f, %.3f, %.3f, z of its first ray %.4f), back %s" % (long.max() * L, SAIL["lean"][0], SAIL["lean"][1], (foot[0] - f.centre) * L, np.round(f.top(np.array([0.30, 0.45, 0.60, 0.75, 0.90, 1.0])) * L, 4)))
    f.model.sheet(Patch("sail", P, (1180, 520), N=N, sway=R * (long / long.max())[:, None], phase=3.0 + 0.9 * Q, q=Q, r=R, s=S, h=H), sail)

    def fins(n, seed, web, dark, thin=0.3, **kw):
        def paint(t):
            k = fin_skin(t, n, web, web * 0.6, navy * 0.8, L=L * 0.5, thin=thin, seed=seed, **kw)
            k.color = mix(k.color, dusk, dark * smooth(0.10, 0.85, t.r))
            return k
        return paint

    web = rgb("#33456a")
    sickle(f, "dorsal2", 0.884, 0.926, (0.040, 0.024), 0.004, fins(7, 3, web, 0.7), (110, 60), part=0.75, columns=13)
    sickle(f, "anal2", 0.880, 0.920, (0.038, 0.022), 0.004, fins(7, 5, web, 0.5), (104, 56), below=True, part=0.75, columns=13)
    f.back_fin("anal", 0.668, 0.738, [[0, 0.050, 0.026], [0.2, 0.062, 0.038], [0.5, 0.050, 0.024], [1.0, 0.020, 0.005]], fins(11, 6, web, 0.6), (190, 80), below=True, flutter=0.25)
    keels(f, 0.938, 0.996, 0.0060, night)

    def tail(t):
        k = fin_skin(t, 21, rgb("#2f3d58"), rgb("#1b2436"), night, L=L * 0.6, thin=0.18, split=0.12, cut=0.005, fray=0.010, seed=4)
        k.color = mix(k.color, rgb("#56708f"), 0.35 * smooth(0.45, 0.95, t.r))
        return k

    lunate(f, 1.195, 0.184, 1.048, tail, (-0.0200, 0.0210), px=(420, 620), soft=0.22, hollow=1.12)

    def pectoral(t):
        k = fin_skin(t, 18, rgb("#34435a"), rgb("#1f2a3d"), navy, L=L * 0.6, thin=0.22, seed=8, split=0.3, cut=0.008, fray=0.012)
        return k

    f.paired_fin("pectoral", 0.340, -0.0280, (0.004, -0.018), [[0, 0.150, -0.02], [0.14, 0.132, -0.05], [0.32, 0.094, -0.10], [0.56, 0.055, -0.20], [0.80, 0.032, -0.36], [1, 0.018, -0.52]], rooted(pectoral, rgb("#8d989b"), 0.25), (330, 90), open_=0.20, tilt=0.06, cup=-0.08, nr=8, sweep=-0.40, flutter=0.3, sink=0.0008)

    def thread(t):
        return Skin(mix(rgb("#4a5870") * np.ones(t.r.shape + (3,)), dusk, smooth(0.3, 1.0, t.r)), 0.0, rough=0.5)

    f.tube("pelvic", [(0.0100, 0.376, -0.0500), (0.0125, 0.420, -0.0600), (0.0140, 0.465, -0.0690), (0.0140, 0.510, -0.0740)], [[0, 0.0022], [0.6, 0.0014], [1, 0.0005]], thread, (170, 12), sides=4, mirror=True, flat=0.6)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#9fb0b8"), rgb("#4d6070"), pupil=0.50, skin=rgb("#33404f"), glow=rgb("#dfe3cf"), rim=rgb("#b8c4c6"), dark_top=0.40, silver=0.45), px=150)
    f.save()


SPECIES = {"barracuda": barracuda, "tuna": tuna, "wahoo": wahoo, "sunfish": sunfish, "sailfish": sailfish}
