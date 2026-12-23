"""Five more fish of the lava reefs for make_fauna.py: the yellow snapper and Forbes' grunt, that
rest by day in schools beside the rocks, and three that sit on the bottom: the Panamic fanged
blenny of the surge, the stone scorpionfish, with its rags of skin and its fin of poisoned
spines, and the sauro lizardfish.

Built with the kit of fauna_fish.py (Fish), from outlines measured on photographs.
"""
import math
from types import SimpleNamespace

import numpy as np

from fauna_common import Patch, Skin, cells, curve, fbm, line_distance, mix, noise, path, rgb, scales, smooth, unit
from fauna_fish import (Fish, behind, eye_skin, face, fin_skin, forked_tail, hue, nape, ray_lines, scale_grid, scaly, shaded, shingle)
from fauna_reef2 import blots, dotted, swath

TAU = math.tau


def mosaic(t, f, rows, long=0.92, cover=1.30, seed=0):
    """scaly(), and where the middle of its scale lies: along the body (s) and round it (0 the
    belly .. 1 the back). A pattern read there gives every scale a colour of its own."""
    a, b = scale_grid(t, f, rows, long)
    edge, along, across, r1, r2 = scales(a, b, cover, 1.0, seed)
    way = np.linspace(0.0, 1.05, 700)
    run = scale_grid(SimpleNamespace(s=way, t=way * 0.0), f, rows, long)[0]
    return edge, along, across, r1, r2, np.interp(a - along * cover * 0.80, run, way), (b - across * cover * 0.59) / rows


def _stand(f, s, h, lean, off=-0.004):
    """A place of the right flank, the way a growth points there (lean radians back from straight
    out) and the two across it."""
    P0, N0 = f.skin(np.array(s, float), np.array(h, float), off)
    back = np.array([0.0, -1.0, 0.0])
    back = unit(back - N0 * np.dot(back, N0))
    up = np.cross(back, N0)
    up = up if up[2] > 0.0 else -up
    along = N0 * math.cos(lean) + back * math.sin(lean)
    return P0, N0, along, up, unit(np.cross(up, along))


def tags(f, name, rows, painter, px=(72, 72), sway=1.0, lanes=1):
    """Little flaps and tufts of skin that stand on the flanks: rows [s, h, how long, how wide,
    how far it leans back (radians), how far it is turned about its foot, which picture]. painter:
    U from the foot to the tip, V across, one picture beside the other (lanes)."""
    rng = np.random.default_rng(len(name) + 5)
    flat = np.zeros((2, 2, 3))
    flat[1, :, 1], flat[:, 1, 2] = -0.01, 0.01
    normal = np.zeros((2, 2, 3))
    normal[..., 0] = 1.0
    patch = Patch(name, flat, px, N=normal)
    f.model.paint(patch, painter)
    corners, normals, beat, lane = [], [], [], []
    for row in rows:
        s, h, long, wide, lean, twist = row[:6]
        P0, N0, along, up, other = _stand(f, s, h, lean)
        across = unit(up * math.cos(twist) + other * math.sin(twist))
        a, w = along * long * f.L, across * wide * 0.5 * f.L
        corners.append([P0 - w * 0.75, P0 + w * 0.75, P0 + a + w, P0 + a - w])
        normals.append([N0] * 4)
        beat.append([rng.uniform(0.02, 0.45)] * 4)
        lane.append(row[6] if len(row) > 6 else 0)
    P, N, lane = np.array(corners), np.array(normals), np.array(lane, float)[:, None]
    n = len(P)
    U = np.broadcast_to(np.array([0.02, 0.02, 0.98, 0.98]), (n, 4))
    V = (lane + np.broadcast_to(np.array([0.03, 0.97, 0.97, 0.03]), (n, 4))) / lanes
    weight = np.broadcast_to(np.array([0.0, 0.0, sway, sway]), (n, 4))
    for side in (1.0, -1.0):
        k = np.array([side, 1.0, 1.0])
        idx = f.model._vertices(P * k, N * k, patch, U, V, weight, np.array(beat))
        f.model.tri.append(np.concatenate([idx[:, [0, 1, 2]], idx[:, [0, 2, 3]]]))


def thorns(f, name, rows, painter, px=(40, 24)):
    """Hard points of three sides on the flanks: rows [s, h, how long, how thick, how far it leans
    back]."""
    flat = np.zeros((2, 2, 3))
    flat[1, :, 1], flat[:, 1, 2] = -0.01, 0.01
    normal = np.zeros((2, 2, 3))
    normal[..., 0] = 1.0
    patch = Patch(name, flat, px, N=normal)
    f.model.paint(patch, painter)
    P, N = [], []
    for s, h, long, thick, lean in rows:
        P0, N0, along, up, other = _stand(f, s, h, lean)
        ring = [up * math.cos(a) + other * math.sin(a) for a in (0.0, TAU / 3, 2 * TAU / 3)]
        P.append([P0 + r * thick * 0.5 * f.L for r in ring] + [P0 + along * long * f.L] * 3)
        N.append(ring + [unit(ring[i] + ring[(i + 1) % 3]) for i in range(3)])
    P, N = np.array(P), np.array(N)
    U = np.broadcast_to(np.array([0.03] * 3 + [0.97] * 3), P.shape[:2])
    V = np.broadcast_to(np.array([0.1, 0.5, 0.9] * 2), P.shape[:2])
    for side in (1.0, -1.0):
        k = np.array([side, 1.0, 1.0])
        idx = f.model._vertices(P * k, N * k, patch, U, V, np.zeros(P.shape[:2]), np.zeros(P.shape[:2]))
        f.model.tri.append(np.concatenate([idx[:, [0, 1, 3]], idx[:, [1, 2, 4]], idx[:, [2, 0, 5]]]))


def tuft(color, tip, n=5, thin=0.075, spread=0.78):
    """A tuft of threads that part on their way out, for tags()."""
    def paint(t):
        x, u = (t.V - 0.5) * 2.0, np.clip(t.U, 0.0, 1.0)
        a = np.zeros_like(x)
        for k in range(n):
            way = 2.0 * k / (n - 1) - 1.0 if n > 1 else 0.0
            long = 1.0 - 0.30 * abs(way) - 0.12 * ((k * 7) % 3)
            line = way * (0.10 + spread * u ** 0.8) + 0.06 * np.sin(u * 5.0 + k)
            a = np.maximum(a, smooth(thin * 1.5, thin * 0.8, np.abs(x - line) * (0.7 + 0.6 * u)) * smooth(long, long - 0.05, u))
        a = np.maximum(a, smooth(0.30, 0.22, np.abs(x)) * smooth(0.16, 0.10, u))
        return Skin(mix(color, tip, smooth(0.35, 1.0, u)), 0.0, alpha=a, thin=0.35, rough=0.6)
    return paint


# -------------------------------------------------------------- yellow snapper ---

def yellow_snapper():
    """Yellow snapper (Lutjanus argentiventris), ~38 cm: a long steep brow and a pointed snout,
    silver before and yellow behind; each scale olive with a pale hem, so that a pale net lies over
    its flanks, a fine blue thread under its eye, and yellow fins."""
    eye = (0.124, 0.064, 0.0290)
    f = Fish("yellow_snapper", 0.300,
             top=[[0, 0.004], [0.010, 0.014], [0.025, 0.028], [0.05, 0.052], [0.10, 0.099], [0.15, 0.146], [0.20, 0.186], [0.25, 0.214], [0.30, 0.232], [0.36, 0.245], [0.43, 0.252], [0.52, 0.250],
                  [0.60, 0.240], [0.68, 0.220], [0.75, 0.190], [0.81, 0.152], [0.86, 0.116], [0.90, 0.085], [0.945, 0.064], [1.0, 0.060]],
             bottom=[[0, -0.014], [0.010, -0.027], [0.03, -0.040], [0.06, -0.055], [0.10, -0.071], [0.15, -0.087], [0.20, -0.100], [0.26, -0.113], [0.33, -0.124], [0.42, -0.133], [0.52, -0.137],
                     [0.62, -0.137], [0.70, -0.134], [0.77, -0.121], [0.83, -0.101], [0.88, -0.081], [0.93, -0.067], [1.0, -0.066]],
             wide=[[0, 0.008], [0.015, 0.019], [0.06, 0.041], [0.13, 0.064], [0.22, 0.082], [0.34, 0.092], [0.48, 0.087], [0.62, 0.068], [0.75, 0.045], [0.86, 0.029], [0.95, 0.020], [1.0, 0.017]],
             full=(1.85, 2.05), px=(1000, 560), head=1.7, tex=(1024, 920))
    L = f.L
    mauve, silver, white = rgb("#8f8984"), rgb("#aeaca4"), rgb("#dad7d0")
    olive, gold, hem, straw = rgb("#7d7850"), rgb("#b8942a"), rgb("#cdd0c8"), rgb("#e0cc78")
    lid = [(0.258, 0.130), (0.300, 0.086), (0.324, 0.030), (0.318, -0.022), (0.283, -0.072), (0.222, -0.104)]

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 33, 6.0)
        # the scales begin behind the gill cover, and by and by on the nape
        soft = mix(0.012, 0.050, smooth(0.09, 0.15, h))
        body = smooth(-soft * 0.4, soft, behind(t, [(0.196, 0.215), (0.222, 0.165)] + lid) + 0.030 * (noise(s * 60.0, h * 60.0, 0.0, 60) - 0.5) * smooth(0.09, 0.15, h))
        edge, along, across, r1, r2 = scaly(t, f, 24, 0.78, cover=1.24, seed=61, bare=body)
        # yellow toward the tail, sooner over the back than along the flank
        warm = np.clip(smooth(0.42, 0.96, s + 0.18 * (cloud - 0.5) + 0.8 * np.clip(h, 0.0, 0.2)), 0, 1)
        heart = mix(mix(silver * 0.88, olive, 0.30 + 0.55 * smooth(-0.04, 0.12, h)), gold, warm)
        heart = heart * (0.90 + 0.22 * r1)[..., None]
        net = mix(hem, straw, 0.85 * warm)
        line = smooth(0.70, 0.90, edge) * smooth(-0.14, -0.05, h) * mix(0.45, 1.0, smooth(-0.35, 0.45, across))      # brighter where it faces up
        c = mix(heart, net, 0.68 * line)
        c = c * (1.0 - 0.30 * smooth(0.965, 1.0, edge) * body)[..., None]                       # what lies under the next scale
        c = mix(c, white, 0.80 * smooth(-0.060, -0.120, h) * smooth(0.80, 0.55, s))
        c = mix(c, rgb("#d9bb4a"), 0.45 * smooth(-0.075, -0.120, h) * smooth(0.55, 0.75, s))
        # the head: bare, mauve grey over the brow, paler on the cheek, white along the jaw
        head = mix(silver, mauve, np.clip(0.5 + 0.9 * (cloud - 0.5) + 0.6 * smooth(-0.01, 0.07, h - 0.36 * (s - 0.10)), 0, 1))
        head = mix(head, rgb("#b39d94"), 0.45 * smooth(0.35, 0.65, cloud) * smooth(0.06, 0.0, h))
        head = mix(head, white, 0.75 * smooth(-0.028, -0.066, h + 0.12 * s))
        c = mix(head * (0.92 + 0.16 * cloud)[..., None], c, body)
        thread = swath(s, h, [(0.040, -0.020, 0.0008), (0.085, -0.008, 0.0018), (0.130, 0.004, 0.0020), (0.180, 0.016, 0.0018), (0.238, 0.030, 0.0008)], soft=0.0016, ragged=0.003)
        c = mix(c, rgb("#6fa9b4"), 0.70 * thread * smooth(0.22, 0.45, noise(s * 60.0, 3.0, 0.0, 62)))
        c = mix(c, white * 1.05, 0.80 * swath(s, h, [(0.250, 0.132, 0.0010), (0.268, 0.116, 0.0040), (0.292, 0.096, 0.0045), (0.306, 0.078, 0.0010)], soft=0.0020, ragged=0.006))
        c = shaded(t, c, 0.80, 1.02, 0.09)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, -0.005), (0.018, -0.012), (0.056, -0.028), (0.096, -0.045)], lips=rgb("#c4b3aa"), lip=0.0070,
                         jaw=[(0.028, -0.008), (0.070, -0.022), (0.110, -0.044)], jaw_w=(0.0050, 0.0100), lid=lid,
                         pre=[(0.220, 0.058), (0.236, 0.006), (0.226, -0.046), (0.180, -0.084)], nostril=[(0.078, 0.052), (0.090, 0.061)], cheek=0.0150)
        height = height + shingle(edge, along, across, r1, r2, L * 0.032, 0.5) * body
        bare = (1.0 - body) * smooth(0.06, -0.03, h)
        return Skin(c, height, rough=0.42 + 0.05 * body, silver=np.clip((0.10 + 0.16 * line * (1.0 - warm)) * body + 0.20 * bare, 0.0, 0.5))

    f.body(skin)

    def unpaired(n, spines, seed, bright):
        def paint(t):
            k = fin_skin(t, n, rgb("#c3b16a"), rgb("#97843a"), rgb("#a98f38"), spines=spines, notch=0.40, L=L, thin=0.85, seed=seed)
            k.color = mix(k.color, rgb("#e6b91c"), bright * smooth(0.10, 0.60, t.r))
            k.color = mix(k.color, rgb("#efe6bc"), 0.50 * smooth(0.90, 0.98, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.362, 0.882, [[0, 0.04, 0.018], [0.08, 0.075, 0.034], [0.20, 0.095, 0.042], [0.40, 0.080, 0.036], [0.58, 0.060, 0.034], [0.72, 0.070, 0.050], [0.90, 0.080, 0.050], [1.0, 0.050, 0.024]],
               unpaired(24, 10, 2, 0.25), (430, 80))
    f.back_fin("anal", 0.735, 0.880, [[0, 0.02, 0.026], [0.20, 0.055, 0.056], [0.50, 0.070, 0.060], [0.85, 0.070, 0.044], [1.0, 0.04, 0.022]], unpaired(11, 3, 3, 0.85), (170, 86), below=True)

    def tail(t):
        k = fin_skin(t, 17, rgb("#e3b91f"), rgb("#bd9216"), rgb("#c39f2c"), L=L, thin=0.75, split=0.20, cut=0.015, seed=4)
        k.color = mix(k.color, rgb("#e8d684"), 0.45 * smooth(0.25, 0.05, np.abs(t.q - 0.5)) * smooth(0.3, 0.7, t.r))
        return k

    forked_tail(f, 1.262, 0.166, 1.192, tail, root=(-0.063, 0.057))
    f.paired_fin("pectoral", 0.345, -0.028, (0.012, -0.046), [[0, 0.310, 0.16], [0.3, 0.270, 0.05], [0.65, 0.170, -0.16], [1, 0.080, -0.48]],
                 lambda t: fin_skin(t, 16, rgb("#b2b9b4"), rgb("#8d9691"), silver, L=L, thin=0.95, seed=6), (150, 200), open_=0.36, tilt=0.1)
    f.paired_fin("pelvic", 0.395, -0.128, (0.030, -0.004), [[0, 0.190, -0.30], [0.4, 0.160, -0.22], [1, 0.060, -0.08]],
                 lambda t: fin_skin(t, 6, mix(rgb("#e8e2c4"), rgb("#e6bd2c"), 0.8 * smooth(0.45, 0.1, t.q)), rgb("#c3ad62"), silver, L=L, thin=0.85, seed=8), (90, 130), open_=0.20, tilt=0.1, flutter=0.35)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#6d5a48"), rgb("#4a443e"), pupil=0.55, skin=rgb("#6f6862"), glow=rgb("#e0b860"), rim=rgb("#9a8a74"), dark_top=0.45), px=150)
    f.save()


# ---------------------------------------------------------------- Forbes' grunt ---

def grunt():
    """Forbes' grunt (Orthopristis forbesi), ~27 cm, that lives nowhere but in Galápagos: long and
    silver-grey, its small scales each with a dark dash, thick pale lips under a blunt snout, a
    great eye ringed with gold, a black hem on its gill cover, its back fin folded down to a dark
    line, and a dusky tail with a pale root."""
    eye = (0.152, 0.074, 0.0325)
    f = Fish("grunt", 0.215,
             top=[[0, 0.002], [0.008, 0.013], [0.018, 0.027], [0.030, 0.043], [0.061, 0.072], [0.091, 0.097], [0.131, 0.123], [0.183, 0.147], [0.233, 0.167], [0.283, 0.181], [0.333, 0.190], [0.39, 0.196],
                  [0.45, 0.196], [0.50, 0.191], [0.55, 0.180], [0.60, 0.164], [0.65, 0.145], [0.70, 0.126], [0.75, 0.106], [0.80, 0.084], [0.845, 0.060], [0.885, 0.044], [0.935, 0.038], [1.0, 0.040]],
             bottom=[[0, -0.007], [0.008, -0.021], [0.030, -0.031], [0.061, -0.040], [0.091, -0.051], [0.131, -0.063], [0.183, -0.076], [0.233, -0.084], [0.283, -0.091], [0.333, -0.100], [0.383, -0.108],
                     [0.433, -0.115], [0.533, -0.122], [0.60, -0.123], [0.66, -0.121], [0.72, -0.114], [0.78, -0.101], [0.835, -0.083], [0.885, -0.062], [0.935, -0.047], [1.0, -0.041]],
             wide=[[0, 0.009], [0.015, 0.021], [0.06, 0.040], [0.13, 0.061], [0.24, 0.077], [0.38, 0.082], [0.52, 0.073], [0.68, 0.052], [0.82, 0.032], [0.92, 0.021], [1.0, 0.017]],
             full=(1.95, 2.05), px=(1000, 500), head=1.7, tex=(1024, 832))
    L = f.L
    silver, steel, slate, white = rgb("#a9b0ab"), rgb("#7d8885"), rgb("#535e5c"), rgb("#dcdeda")
    bronze, ink = rgb("#4a4434"), rgb("#161412")
    lid = [(0.283, 0.122), (0.318, 0.078), (0.334, 0.026), (0.324, -0.026), (0.288, -0.064), (0.226, -0.078)]

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 33, 6.0)
        soft = mix(0.010, 0.045, smooth(0.09, 0.14, h))
        body = smooth(-soft * 0.3, soft, behind(t, [(0.225, 0.190), (0.250, 0.155)] + lid))
        edge, along, across, r1, r2 = scaly(t, f, 32, 0.88, cover=1.28, seed=63, bare=body)
        up = smooth(-0.03, 0.15, h + 0.030 * (cloud - 0.5))
        c = mix(silver, steel, 0.80 * up)
        c = mix(c, slate, 0.60 * smooth(0.11, 0.19, h))
        c = mix(c, white, 0.85 * smooth(-0.030, -0.095, h))
        # a dark dash on each scale: they run in lines up and back over its shoulders
        dash = smooth(0.66, 0.26, np.hypot(across * 1.05, (along + 0.12) * 0.80))
        c = mix(c, bronze, 0.60 * dash * smooth(-0.075, 0.03, h) * body * (0.45 + 0.75 * r1))
        c = c * (1.0 - 0.17 * smooth(0.66, 0.96, edge) * body)[..., None]
        c = mix(c, rgb("#d6c5bd"), 0.72 * smooth(0.880, 0.985, s + 0.10 * (r2 - 0.5) + 0.05 * (cloud - 0.5)) * smooth(1.030, 0.995, s))           # the pale root of its tail
        # the head is bare and bright, grey over the brow, a little pink about the snout
        head = mix(white, silver, np.clip(0.35 + 1.0 * (cloud - 0.5) + 0.35 * smooth(-0.03, 0.05, h), 0, 1))
        head = mix(head, slate * 1.1, 0.82 * smooth(0.028, 0.080, h - 0.42 * (s - 0.10)))
        head = mix(head, rgb("#b8a59c"), 0.50 * smooth(0.080, 0.030, s))
        head = mix(head, rgb("#8f9c9e"), 0.35 * smooth(0.55, 0.75, cloud))
        c = mix(head * (0.94 + 0.12 * cloud)[..., None], c, body)
        c = shaded(t, c, 0.82, 1.02, 0.07)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.01, -0.004), (0.014, -0.012), (0.036, -0.023), (0.056, -0.032)], lips=rgb("#cfc6c0"), lip=0.0120, gape=0.0010, lid=lid,
                         pre=[(0.230, 0.060), (0.246, 0.012), (0.238, -0.036), (0.192, -0.062)], nostril=[(0.082, 0.060), (0.094, 0.068)], cheek=0.0110, creases=(1.6, 2.0), deep=0.8)
        # the black hem of its gill cover, with a thread of rust before it, above
        hem = swath(s, h, [(0.290, 0.112, 0.0012), (0.317, 0.078, 0.0036), (0.333, 0.030, 0.0052), (0.326, -0.022, 0.0042), (0.296, -0.056, 0.0012)], soft=0.0014, ragged=0.004)
        rust = swath(s, h, [(0.284, 0.108, 0.001), (0.310, 0.076, 0.003), (0.326, 0.034, 0.003), (0.322, 0.000, 0.001)], soft=0.0018, ragged=0.004)
        c = mix(c, rgb("#8c5a32"), 0.55 * rust)
        c = mix(c, ink, 0.92 * hem)
        height = height + shingle(edge, along, across, r1, r2, L * 0.022, 0.4) * body
        bright = mix(0.36 * smooth(0.85, 0.2, edge) * (0.45 + 0.8 * r2), 0.34, 1.0 - body) * smooth(0.17, 0.04, h) + 0.10
        return Skin(c, height, rough=0.38, silver=np.clip(bright, 0.0, 0.52) * (1.0 - hem))

    f.body(skin)
    clear, ray, dusk = rgb("#7f8a86"), rgb("#525d5a"), rgb("#272f2f")

    def dusky(n, spines, seed, much, thin=0.8):
        def paint(t):
            k = fin_skin(t, n, clear, ray, steel, spines=spines, notch=0.25, L=L, thin=thin, seed=seed)
            k.color = mix(k.color, dusk, much * smooth(0.35, 0.90, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.322, 0.868, [[0, 0.05, 0.010], [0.06, 0.085, 0.022], [0.18, 0.100, 0.028], [0.38, 0.080, 0.022], [0.56, 0.060, 0.020], [0.72, 0.060, 0.027], [0.92, 0.060, 0.025], [1.0, 0.04, 0.014]],
               dusky(28, 12, 2, 0.75), (430, 56))
    f.back_fin("anal", 0.640, 0.868, [[0, 0.02, 0.018], [0.12, 0.060, 0.036], [0.35, 0.060, 0.034], [0.90, 0.055, 0.024], [1.0, 0.03, 0.014]], dusky(15, 3, 3, 0.45), (200, 60), below=True)

    def tail(t):
        k = fin_skin(t, 17, rgb("#626d6b"), rgb("#3b4544"), rgb("#a59a90"), L=L, thin=0.60, split=0.20, cut=0.015, seed=4)
        k.color = mix(k.color, dusk, 0.75 * smooth(0.22, 0.70, t.r))
        k.color = mix(k.color, rgb("#8d9a98"), 0.45 * smooth(0.965, 0.995, t.r))
        return k

    forked_tail(f, 1.235, 0.168, 1.112, tail, root=(-0.038, 0.037))
    f.paired_fin("pectoral", 0.346, 0.006, (0.012, -0.050), [[0, 0.285, 0.20], [0.25, 0.265, 0.08], [0.6, 0.165, -0.12], [1, 0.075, -0.46]],
                 lambda t: fin_skin(t, 16, rgb("#66716e"), rgb("#444e4b"), steel, L=L, thin=0.90, seed=6), (150, 200), open_=0.30, tilt=0.1)
    f.paired_fin("pelvic", 0.375, -0.104, (0.030, -0.004), [[0, 0.175, -0.32], [0.4, 0.145, -0.24], [1, 0.055, -0.10]],
                 lambda t: fin_skin(t, 6, rgb("#c3cac5"), rgb("#929c98"), silver, L=L, thin=0.9, seed=8), (90, 130), open_=0.22, tilt=0.1, flutter=0.35)
    f.eye(*eye, lambda t: eye_skin(t, rgb("#cdc49a"), rgb("#8f8c74"), pupil=0.52, skin=rgb("#3e403c"), glow=rgb("#f0c23c"), rim=rgb("#201e1b"), dark_top=0.35, silver=0.5), px=150)
    f.save()


# ------------------------------------------------------- Panamic fanged blenny ---

def blenny():
    """Panamic fanged blenny (Ophioblennius steindachneri), ~14 cm: a blunt mauve face under a
    red-brown cap freckled with pale green, a comb of red threads on each side of its nape, one
    thread over each eye and a tuft at its nose, a dark spot in a pale ring behind the eye; a naked
    olive body, bluer and darker toward the tail, long low fins edged with blue, and thick lower
    rays in its breast fins to sit on."""
    eye = (0.064, 0.084, 0.0270)
    f = Fish("blenny", 0.115,
             top=[[0, 0.012], [0.003, 0.034], [0.009, 0.058], [0.017, 0.080], [0.032, 0.107], [0.052, 0.130], [0.079, 0.148], [0.109, 0.161], [0.163, 0.173], [0.22, 0.174], [0.274, 0.166], [0.328, 0.152],
                  [0.38, 0.136], [0.435, 0.121], [0.543, 0.099], [0.652, 0.079], [0.761, 0.060], [0.87, 0.045], [0.94, 0.038], [1.0, 0.035]],
             bottom=[[0, -0.010], [0.003, -0.022], [0.009, -0.032], [0.020, -0.039], [0.054, -0.049], [0.109, -0.067], [0.163, -0.085], [0.22, -0.100], [0.274, -0.112], [0.328, -0.119], [0.435, -0.119],
                     [0.543, -0.112], [0.652, -0.094], [0.761, -0.070], [0.87, -0.048], [0.94, -0.038], [1.0, -0.035]],
             wide=[[0, 0.014], [0.003, 0.028], [0.009, 0.042], [0.020, 0.056], [0.040, 0.067], [0.07, 0.076], [0.13, 0.087], [0.22, 0.090], [0.34, 0.080], [0.50, 0.062], [0.66, 0.045], [0.82, 0.029],
                   [0.93, 0.019], [1.0, 0.015]],
             full=(2.0, 2.15), px=(1000, 470), half=11, head=1.6, tex=(1024, 792),
             rings=np.array([0.0005, 0.003, 0.008, 0.016, 0.028, 0.043, 0.061, 0.082, 0.106, 0.134, 0.165, 0.200, 0.238, 0.280, 0.325, 0.375, 0.43, 0.485, 0.54, 0.595, 0.65, 0.70, 0.75, 0.80, 0.845, 0.885, 0.92, 0.95, 0.977, 1.0]))
    L = f.L
    olive, moss, night = rgb("#69644f"), rgb("#7a7859"), rgb("#2b2e3b")
    mauve, ash, rust, mint = rgb("#857975"), rgb("#958f87"), rgb("#6d3f30"), rgb("#97a48f")
    brick = rgb("#a5442a")

    def skin(t):
        s, h = t.s, t.h
        cloud = hue(t, 33, 6.0)
        fine = fbm(t.x / 0.0014, t.g / 0.0014, 0.0, 65, 3) - 0.5
        wob = 0.030 * (fbm(s * 20.0, h * 20.0, 0.0, 66, 3) - 0.5)
        c = mix(olive, moss, np.clip(1.2 * (cloud - 0.35) + 0.5 * smooth(0.02, -0.07, h), 0, 1))
        c = mix(c, rgb("#a08e76"), 0.55 * smooth(-0.045, -0.105, h) * smooth(0.62, 0.35, s))
        c = mix(c, night, 0.92 * smooth(0.46, 0.98, s + 0.16 * (cloud - 0.5)))
        bar = np.abs(np.mod(s * 8.6 + 0.8 * h + 0.5 * (cloud - 0.5), 1.0) - 0.5)                  # bars that hardly show
        c = mix(c, night, 0.20 * smooth(0.32, 0.12, bar) * smooth(0.30, 0.42, s) * smooth(0.02, 0.07, h + 0.10 * s))
        # the cheeks
        front = smooth(0.205, 0.150, s + 0.30 * (h + 0.02) + wob)
        cheek = mix(mauve, ash, np.clip(0.4 + 1.3 * (cloud - 0.5), 0, 1))
        cheek = mix(cheek, rgb("#8fa096"), 0.45 * swath(s, h, [(0.055, 0.050, 0.006), (0.075, 0.020, 0.010), (0.100, 0.000, 0.006)], soft=0.012, ragged=0.03))
        c = mix(c, cheek, front)
        # the red-brown cap, that runs out in streaks over the shoulders, and its pale freckles
        low = np.interp(s, [0.0, 0.03, 0.08, 0.15, 0.21, 0.27, 0.36, 0.45], [0.046, 0.058, 0.060, 0.066, 0.060, 0.076, 0.118, 0.150])
        cap = smooth(-0.010, 0.010, h - low + wob) * smooth(0.44, 0.24, s + 0.5 * wob + 0.05 * np.sin(h * 210.0 + 6.0 * s))
        c = mix(c, mix(rust, rgb("#5c3327"), cloud), 0.90 * cap)
        d, who, _ = dotted(t, L, [[0.0, 0.026], [0.10, 0.030], [0.20, 0.048], [0.50, 0.060]], 67, 0.85, 0.16)
        freckle = smooth(0.40, 0.20, d + 0.26 * (who - 0.35)) * (who > 0.20) * (0.55 + 0.45 * smooth(0.05, 0.20, d))
        c = mix(c, mix(mint, rgb("#858d5c"), smooth(0.16, 0.24, s)), 0.74 * freckle * smooth(0.55, 0.85, cap) * smooth(0.36, 0.30, s))
        # the spot in its ring, the red of the gill's edge and of the foot of the breast fin
        a, b = (s - 0.127) * 0.96 + (h - 0.089) * 0.28, (h - 0.089) * 0.96 - (s - 0.127) * 0.28
        spot = np.hypot(a / 0.0205, b / 0.0165) + 0.42 * (fbm(s * 34.0, h * 34.0, 0.0, 68, 3) - 0.5)
        c = mix(c, mint * 0.94, 0.70 * smooth(1.58, 1.34, spot) * smooth(1.00, 1.16, spot) * (0.70 + 0.6 * cloud))
        c = mix(c, mix(rgb("#5a2b20"), rgb("#86402c"), cloud), 0.92 * smooth(1.05, 0.90, spot))
        c = mix(c, brick, 0.62 * swath(s, h, [(0.194, 0.048, 0.001), (0.200, 0.016, 0.0055), (0.184, -0.022, 0.0055), (0.160, -0.052, 0.001)], soft=0.004, ragged=0.010))
        c = mix(c, rgb("#c9c6c2"), 0.65 * swath(s, h, [(0.186, 0.050, 0.0005), (0.193, 0.016, 0.0016), (0.176, -0.024, 0.0016), (0.150, -0.052, 0.0005)], soft=0.0014, ragged=0.003))
        c = mix(c, brick, 0.80 * swath(s, h, [(0.224, 0.016, 0.001), (0.233, -0.010, 0.0085), (0.243, -0.036, 0.003)], soft=0.004, ragged=0.012))
        # red flesh behind the eye
        ex, eh, er = eye
        way = np.arctan2(h - eh, s - ex)
        c = mix(c, brick, 0.75 * np.exp(-((np.hypot(s - ex, h - eh) / er - 1.20) / 0.16) ** 2) * smooth(-0.3, 0.5, np.cos(way - 0.5)))
        c = c * (1.0 + 0.14 * fine)[..., None]
        c = shaded(t, c, 0.86, 1.02, 0.09)
        c, height = face(t, L, c, eye=eye, mouth=[(-0.02, -0.012), (0.006, -0.016), (0.028, -0.024), (0.052, -0.037)], lips=rgb("#9a8781"), lip=0.0150, gape=0.0020, deep=0.55,
                         lid=[(0.168, 0.106), (0.200, 0.060), (0.208, 0.008), (0.190, -0.044), (0.146, -0.074)], pre=[(0.130, 0.040), (0.140, 0.004), (0.126, -0.036), (0.092, -0.050)],
                         nostril=[(0.017, 0.058)], creases=(1.55, 1.95))
        return Skin(c, height + 0.00010 * fine, rough=0.46)

    f.body(skin)
    web, ray_, blue = rgb("#4a4842"), rgb("#5f5a50"), rgb("#4c6fae")

    def long_fin(n, spines, seed, ruddy):
        def paint(t):
            k = fin_skin(t, n, web, ray_, olive * 0.8, spines=spines, notch=0.14, L=L, thin=0.65, seed=seed)
            k.color = mix(k.color, night, 0.75 * smooth(0.40, 0.90, t.q))
            k.color = mix(k.color, rgb("#7c4433"), ruddy * smooth(0.10, 0.70, noise(t.q * 9.0, t.r * 1.5, 0.0, 69)) * smooth(0.55, 0.15, t.q))
            k.color = mix(k.color, blue, 0.75 * smooth(0.89, 0.96, t.r) * smooth(0.05, 0.30, t.q))
            return k
        return paint

    f.back_fin("dorsal", 0.262, 0.965, [[0, 0.018, 0.012], [0.06, 0.036, 0.024], [0.16, 0.044, 0.030], [0.30, 0.040, 0.028], [0.42, 0.030, 0.018], [0.46, 0.034, 0.026], [0.56, 0.046, 0.044], [0.80, 0.054, 0.048],
                                        [0.94, 0.056, 0.040], [1.0, 0.036, 0.020]], long_fin(35, 12, 2, 0.60), (520, 72), ripple=0.003, columns=23)
    f.back_fin("anal", 0.545, 0.960, [[0, 0.008, 0.016], [0.12, 0.026, 0.032], [0.50, 0.040, 0.038], [0.88, 0.050, 0.036], [1.0, 0.030, 0.018]], long_fin(24, 2, 3, 0.0), (330, 66), below=True, ripple=0.003)

    def tail(t):
        k = fin_skin(t, 13, rgb("#2d3046"), rgb("#23263a"), night, L=L, thin=0.55, split=0.55, cut=0.05, seed=4)
        k.color = mix(k.color, rgb("#3c5c9c"), 0.80 * np.maximum(smooth(0.86, 0.97, t.q), smooth(0.14, 0.03, t.q)) * smooth(0.1, 0.4, t.r))
        k.color = mix(k.color, rgb("#6d5a7c"), 0.45 * smooth(0.55, 0.80, t.q) * smooth(0.3, 0.8, t.r))
        return k

    f.fin("tail", [[0, 0.985, -0.034], [0.5, 1.0, 0.0], [1, 0.985, 0.034]],
          [[0, 1.218, -0.078], [0.12, 1.232, -0.058], [0.30, 1.205, -0.030], [0.5, 1.192, 0.0], [0.70, 1.205, 0.030], [0.88, 1.240, 0.060], [1, 1.228, 0.080]], tail, (230, 150), nr=5, ripple=0.002, flutter=0.30)

    def prop(t):
        """The breast fin, whose lower rays are thick and free at their tips: it sits on them."""
        n = 14
        k = fin_skin(t, n, rgb("#8f8f85"), rgb("#6f7069"), rgb("#857a70"), L=L, thin=0.75, seed=6, split=0.9)
        x = t.q * n
        near = np.abs(x - np.round(x))
        thick = smooth(7.2, 8.4, x)
        ray = smooth(0.36, 0.26, near * (1.0 + 0.30 * t.r)) * smooth(1.0, 0.97, t.r)
        k.alpha = mix(k.alpha, np.maximum(smooth(0.030, -0.030, t.r - 0.74), ray), thick)
        k.color = mix(k.color, mix(rgb("#a39184"), rgb("#6a86ae"), smooth(0.55, 0.95, t.r)), 0.80 * thick * ray)
        k.thin = k.thin * (1.0 - 0.6 * thick * ray)
        k.height = k.height + 0.0005 * thick * np.sqrt(np.clip(1.0 - (near / 0.35) ** 2, 0.0, 1.0))
        return k

    f.paired_fin("pectoral", 0.246, -0.030, (0.016, -0.072), [[0, 0.150, 0.42], [0.25, 0.185, 0.06], [0.5, 0.205, -0.34], [0.75, 0.205, -0.72], [1, 0.150, -1.10]], prop, (200, 200),
                 open_=0.60, tilt=0.45, nr=5, row=True)
    f.paired_fin("pelvic", 0.190, -0.090, (0.010, -0.002), [[0, 0.135, -0.95], [0.5, 0.120, -0.86], [1, 0.050, -0.70]],
                 lambda t: fin_skin(t, 3, rgb("#a08f84"), rgb("#8d7a70"), mauve, L=L, thin=0.6, seed=8, cut=0.35), (60, 110), open_=0.45, tilt=0.1, flutter=0.10)
    tags(f, "nose", [(0.016, 0.052, 0.046, 0.050, -0.45, 0.3)], tuft(rgb("#6d6668"), rgb("#a09a9e"), 6, 0.055), sway=0.6)
    tags(f, "brow", [(0.058, 0.109, 0.050, 0.022, 0.15, 1.2)], tuft(rgb("#6b3326"), rgb("#3f211c"), 1, 0.16), px=(64, 24), sway=0.6)
    tags(f, "nape", [(0.152, 0.150, 0.030, 0.042, 0.35, 1.3)], tuft(brick, rgb("#c4573a"), 8, 0.050), sway=0.6)

    def gleam(t):
        k = eye_skin(t, rgb("#55512f"), rgb("#2b302b"), pupil=0.58, skin=rgb("#6e3426"), glow=rgb("#b89a4a"), rim=rgb("#46544e"), dark_top=0.35, notch=0.04, silver=0.16)
        k.color = mix(k.color, np.array([0.010, 0.012, 0.012]), 0.92 * np.exp(-((np.hypot(t.ex, t.ey) - 0.90) / 0.080) ** 2))
        return k

    f.eye(*eye, gleam, bulge=0.50, px=140, out=0.008)
    f.save()


# --------------------------------------------------------- stone scorpionfish ---

def scorpionfish():
    """Stone scorpionfish (Scorpaena mystes), ~32 cm: a stone with a mouth. A great head full of
    pits, thorns and rags of skin, the marbled wine, pink and cream of the crusts it lies on,
    twelve poisoned spines along its back, a banded tail, and breast fins like fans of thick rays:
    when it is disturbed it turns them forward and shows what is behind them, white spots on black.
    The fin of spines moves by `crest` in fauna.gdshaderinc, its breast fins by tuck_fore_a, both
    with `fold`."""
    eye = (0.143, 0.082, 0.0250)
    f = Fish("scorpionfish", 0.255,
             top=[[0, 0.012], [0.004, 0.019], [0.020, 0.032], [0.042, 0.043], [0.070, 0.052], [0.097, 0.064], [0.115, 0.092], [0.130, 0.106], [0.150, 0.112], [0.175, 0.110], [0.195, 0.110], [0.217, 0.124],
                  [0.24, 0.139], [0.265, 0.148], [0.30, 0.159], [0.36, 0.166], [0.41, 0.163], [0.48, 0.155], [0.55, 0.144], [0.62, 0.132], [0.70, 0.119], [0.76, 0.104], [0.82, 0.083], [0.87, 0.065],
                  [0.91, 0.055], [0.95, 0.052], [1.0, 0.053]],
             bottom=[[0, -0.016], [0.004, -0.034], [0.020, -0.052], [0.045, -0.070], [0.072, -0.085], [0.101, -0.099], [0.14, -0.111], [0.19, -0.119], [0.24, -0.126], [0.30, -0.135], [0.37, -0.141],
                     [0.45, -0.143], [0.525, -0.141], [0.60, -0.135], [0.70, -0.122], [0.76, -0.108], [0.82, -0.089], [0.87, -0.073], [0.92, -0.063], [1.0, -0.060]],
             wide=[[0, 0.022], [0.004, 0.040], [0.012, 0.058], [0.030, 0.078], [0.06, 0.096], [0.10, 0.110], [0.16, 0.126], [0.25, 0.136], [0.35, 0.131], [0.47, 0.112], [0.60, 0.086], [0.73, 0.060],
                   [0.85, 0.039], [0.94, 0.028], [1.0, 0.022]],
             mid=[[0, -0.004], [0.10, -0.030], [0.22, -0.034], [0.40, -0.022], [0.65, -0.006], [1.0, -0.003]],
             full=(1.9, 2.5), px=(1240, 700), half=14, head=1.6, tex=(1408, 1264))
    L = f.L
    brick, umber, wine, rose = rgb("#6b3228"), rgb("#3f271f"), rgb("#4b1e22"), rgb("#a77872")
    olive, cream, ink, pale = rgb("#5f5c39"), rgb("#c9c2a2"), rgb("#150f0d"), rgb("#b9a79c")

    def marbled(x, y, seed=71):
        """The colours of its skin at a place (x, y) of it, in metres, and how high its crusts are."""
        wx = 0.012 * (fbm(x / 0.030, y / 0.030, 0.0, seed + 9, 2) - 0.5)
        big = fbm((x + wx) / 0.036, (y - wx) / 0.030, 0.0, seed, 4)
        two = fbm((x - wx) / 0.026, (y + wx) / 0.026, 0.0, seed + 1, 4)
        fine = fbm(x / 0.0060, y / 0.0060, 0.0, seed + 2, 3)
        dust = fbm(x / 0.0026, y / 0.0026, 0.0, seed + 5, 3)
        c = mix(brick, umber, smooth(0.42, 0.58, big + 0.30 * (fine - 0.5)))
        c = mix(c, wine, 0.75 * smooth(0.53, 0.66, two))
        c = mix(c, olive, 0.60 * smooth(0.40, 0.28, two + 0.25 * (fine - 0.5)))
        # pink skin, eaten into by dark cells
        d, second, who, _, _ = cells(x / 0.0068 + 2.2 * (fine - 0.5), y / 0.0068 + 2.2 * (two - 0.5), seed + 3, 0.95)
        some = smooth(0.50, 0.62, fbm((x + wx) / 0.040, y / 0.032, 0.0, seed + 4, 3))
        c = mix(c, mix(rose, pale, who), 0.80 * some * smooth(0.42, 0.10, second - d + 0.5 * (dust - 0.5)))
        # crumbs of cream in clouds, as of lime and weed
        cloud = smooth(0.44, 0.64, fbm(x / 0.022, y / 0.019, 0.0, seed + 6, 3))
        crumb = smooth(0.60 - 0.10 * cloud, 0.67 - 0.10 * cloud, dust + 0.30 * (fine - 0.5)) * (0.25 + 0.75 * cloud)
        c = mix(c, mix(cream, pale, smooth(0.35, 0.65, two)), 0.80 * crumb)
        return c * (0.86 + 0.28 * fine)[..., None], crumb, fine

    def skin(t):
        s, h = t.s, t.h
        body = nape(t, 0.30, 0.40, 0.0)
        edge, along, across, r1, r2 = scaly(t, f, 23, 0.86, cover=1.35, seed=75, bare=body)
        c, crumb, fine = marbled(t.x, t.g)
        cloud = hue(t, 33, 6.0)
        # dark saddles under the spines and under the soft fin, pale between them and before the tail
        for at, w, much, tone in ((0.405, 0.070, 0.62, ink), (0.800, 0.052, 0.66, ink), (0.625, 0.046, 0.42, rose), (0.930, 0.020, 0.55, pale)):
            k = smooth(w * 1.5, w * 0.5, np.abs(s + 0.10 * h - at) + 0.12 * (cloud - 0.5) + 0.05 * (fine - 0.5)) * (smooth(-0.09, 0.02, h) if tone is ink else 1.0)
            c = mix(c, tone, much * k * (0.80 + 0.5 * (r1 - 0.5)) * (1.0 - 0.6 * crumb))
        c = mix(c, mix(pale, rose, 0.5), 0.55 * smooth(-0.075, -0.125, h) * (0.4 + 0.8 * cloud))
        # frilled scales: the hem of each stands off, crusted here and there
        frill = smooth(0.66, 0.90, edge + 0.30 * (fine - 0.5)) * body
        c = mix(c, mix(cream, pale, r2), 0.55 * frill * smooth(0.45, 0.75, r1 + 0.6 * (cloud - 0.5)))
        c = c * (1.0 - 0.40 * smooth(0.93, 1.0, edge) * body)[..., None]
        # dark rays that run out from its eye
        for pts in ([(0.120, 0.060, 0.006), (0.092, 0.036, 0.009), (0.066, 0.004, 0.006)], [(0.146, 0.054, 0.006), (0.146, 0.016, 0.011), (0.132, -0.030, 0.007)],
                    [(0.170, 0.066, 0.006), (0.200, 0.040, 0.009), (0.232, 0.018, 0.005)]):
            c = mix(c, umber * 0.6, 0.60 * swath(s, h, pts, soft=0.006, ragged=0.07) * (1.0 - 0.7 * crumb))
        c = shaded(t, c, 0.90, 1.0, 0.13)
        mouth = [(-0.02, 0.004), (0.012, -0.004), (0.060, -0.034), (0.118, -0.078)]
        c, height = face(t, L, c, eye=eye, mouth=mouth, lips=mix(brick, umber, 0.35), lip=0.0125, gape=0.0034, jaw=[(0.040, -0.014), (0.088, -0.046), (0.130, -0.080)], jaw_w=(0.0070, 0.0165),
                         lid=[(0.270, 0.104), (0.330, 0.070), (0.352, 0.018), (0.318, -0.052), (0.246, -0.104)], pre=[(0.205, 0.028), (0.226, -0.012), (0.214, -0.058), (0.170, -0.094)],
                         nostril=[(0.074, 0.040)], creases=(1.55, 1.95), deep=0.8)
        # blotches of pale skin on its lips
        d, at, _ = line_distance(s, h, path(mouth, 40), 0.05)
        c = mix(c, mix(pale, rose, 0.5), 0.60 * smooth(0.52, 0.64, noise(at * 9.0, d * 40.0, 0.0, 77) + 0.3 * (fine - 0.5)) * smooth(0.024, 0.014, d) * smooth(0.0030, 0.0060, d))
        # pits and warts over the head, small tatters everywhere
        pit = fbm(t.x / 0.0120, t.g / 0.0120, 0.0, 78, 3) - 0.5
        height = height + 0.0042 * pit * smooth(0.42, 0.25, s) * smooth(0.0, 0.05, s) + 0.0014 * (fine - 0.5) + 0.0009 * crumb + shingle(edge, along, across, r1, r2, L * 0.032, 1.1) * body
        c = c * (1.0 - 0.55 * smooth(-0.08, -0.22, pit) * smooth(0.42, 0.25, s))[..., None]
        return Skin(c, height, rough=0.70)

    def carve(S, F, X, H):
        """A hollow between its eyes, a pit on its nape, and lumps all over it."""
        X, H = X.copy(), H.copy()
        over = np.exp(-(X / 0.042) ** 2) * smooth(0.2, 0.9, np.sin(F))
        H = H - over * (0.038 * np.exp(-((S - 0.148) / 0.036) ** 2) + 0.016 * np.exp(-((S - 0.250) / 0.022) ** 2))
        lump = (fbm(S * 13.0, F * 3.4, 0.0, 79, 3) - 0.5) * smooth(0.0, 0.06, S) * smooth(1.0, 0.75, S)
        c = np.asarray(f.middle(S))
        return X * (1.0 + 0.36 * lump), c + (H - c) * (1.0 + 0.20 * lump)

    f.body(skin, carve=carve)

    def tiled(t, n, blocks, seed, split=0.75, pale_=1.0, warm=0.0):
        """The colours of a fin of thick rays: along each of them dark blocks end in a pale
        crescent, in rows across the fin that never quite meet."""
        i = np.round(t.q * n)
        line, near = ray_lines(t.q, t.r, n, split)
        own = noise(i * 0.61, 0.0, 0.0, seed) - 0.5
        k = t.r * blocks + 0.9 * own + 0.22 * (noise(i * 5.3, 0.0, 0.0, seed + 1) - 0.5) + 0.30 * near
        u, j = k - np.floor(k), np.floor(k)
        dice = noise(i * 7.7, j * 5.1, 0.0, seed + 2)
        fine = fbm(t.q * n * 1.6, t.r * 22.0, 0.0, seed + 3, 3) - 0.5
        block = mix(mix(wine, umber, dice), brick, smooth(0.55, 0.80, dice + fine))
        block = mix(block, ink, 0.55 * smooth(0.45, 0.62, noise(j * 0.9 + 3.0, 0.0, 0.0, seed + 4)))
        worn = fbm(t.q * 4.5, t.r * 3.6, 0.0, seed + 6, 3)
        crescent = smooth(0.58, 0.74, u + 0.60 * fine) * smooth(1.0, 0.93, u) * smooth(0.16, 0.62, dice + 0.35 * pale_ - 0.9 * (worn - 0.45))
        tone = mix(rgb("#b0a585"), rgb("#94824a"), smooth(0.45, 0.85, noise(i * 3.1, j * 2.3, 0.0, seed + 5)))
        block = mix(block, rose * 0.72, 0.55 * smooth(0.52, 0.66, worn + 0.4 * fine))
        c = mix(block, mix(tone, rgb("#a4572c"), warm), 0.74 * crescent)
        c = c * (1.0 - 0.55 * smooth(0.30, 0.48, near))[..., None] * (1.0 + 0.5 * fine)[..., None]
        return c, near, crescent

    def painted(t, n, spines, seed, blocks, notch=0.35, thin=0.25, split=0.45, warm=0.0, meat=None):
        k = fin_skin(t, n, brick, umber, None, spines=spines, notch=notch, L=L, thin=thin, seed=seed, split=split, fray=0.06, cut=0.07)
        c, near, crescent = tiled(t, n, blocks, seed + 80, split, 1.0, warm)
        if meat is not None:
            c = mix(c, meat, 0.75 * smooth(0.26, 0.04, t.r + 0.10 * noise(t.q * 9.0, 0.0, 0.0, seed)))
        k.color = c
        k.height = k.height + 0.0005 * crescent
        k.rough = np.full_like(k.rough, 0.66)
        return k

    # the fin of spines lies half folded; its tips move by crest: sway says how much, and a phase over a half that it is this fin
    q = np.linspace(0.0, 1.0, 25)
    rays = [[0, 0.020, 0.046], [0.09, 0.050, 0.092], [0.18, 0.072, 0.122], [0.27, 0.084, 0.134], [0.36, 0.086, 0.128], [0.50, 0.082, 0.112], [0.65, 0.074, 0.090], [0.80, 0.064, 0.062], [0.92, 0.050, 0.040], [1.0, 0.038, 0.030]]
    long = curve(rays, q)[:, 1]
    s0 = 0.300 + 0.385 * q
    r = np.linspace(0.0, 1.0, 5)
    lean = 1.02 - 0.10 * q                                                      # radians back from upright, at rest
    foot = f.top(s0) - 0.014
    A, B = np.column_stack([s0, foot]), np.column_stack([s0 + np.sin(lean) * long, foot + np.cos(lean) * long + 0.014])
    Q, R = np.meshgrid(q, r, indexing="ij")
    S, H = A[:, None, 0] * (1 - R) + B[:, None, 0] * R, A[:, None, 1] * (1 - R) + B[:, None, 1] * R
    P = f.place(0.004 * R * np.sin(Q * 24.0), S, H)
    N = np.zeros_like(P)
    N[..., 0] = 1.0

    def spiny(t):
        n = 12
        k = painted(t, n, n, 2, 3.0, notch=0.50, thin=0.20, meat=brick)
        c, _, _ = marbled(t.s * L, t.h * L, 74)
        k.color = mix(k.color, c, 0.55)
        x = t.q * n
        near = np.abs(x - np.round(x))
        spine = smooth(0.150, 0.100, near * (0.70 + 0.75 * t.r)) * smooth(0.998, 0.985, t.r)
        k.alpha = np.maximum(k.alpha, spine)
        band = smooth(0.42, 0.58, noise(t.r * 6.0, np.round(x), 0.0, 84))
        k.color = mix(k.color, mix(umber, cream, 0.70 * band), 0.75 * spine)
        k.color = mix(k.color, cream, 0.60 * spine * smooth(0.90, 0.99, t.r))
        k.height = k.height + 0.0008 * spine
        return k

    f.model.sheet(Patch("spines", P, (560, 210), N=N, sway=R * (long / long.max())[:, None], phase=0.55 + 0.38 * Q, q=Q, r=R, s=S, h=H), spiny)
    f.back_fin("dorsal", 0.694, 0.880, [[0, 0.020, 0.054], [0.20, 0.044, 0.088], [0.50, 0.064, 0.096], [0.80, 0.074, 0.084], [1.0, 0.052, 0.050]],
               lambda t: painted(t, 9, 1, 3, 4.0, meat=brick), (240, 120), ripple=0.004, beat=2.6)
    f.back_fin("anal", 0.690, 0.868, [[0, 0.022, 0.034], [0.25, 0.060, 0.062], [0.60, 0.088, 0.072], [0.90, 0.098, 0.062], [1.0, 0.070, 0.038]],
               lambda t: painted(t, 8, 3, 4, 3.2, warm=0.25, meat=rgb("#8d3f28")), (220, 130), below=True, ripple=0.004, beat=2.6)
    f.fin("tail", [[0, 0.985, -0.056], [0.5, 1.0, -0.003], [1, 0.985, 0.050]],
          [[0, 1.160, -0.140], [0.10, 1.200, -0.136], [0.30, 1.232, -0.076], [0.5, 1.240, -0.002], [0.70, 1.232, 0.072], [0.90, 1.200, 0.132], [1, 1.160, 0.136]],
          lambda t: painted(t, 12, 0, 5, 5.0, meat=rgb("#9a6a4a")), (260, 270), nr=5, ripple=0.003, flutter=0.35, beat=2.6)

    # its breast fins: two sheets back to back, the outer one of the colour of the stone
    breast = dict(rays=[[0, 0.215, 1.02], [0.15, 0.270, 0.80], [0.35, 0.300, 0.50], [0.55, 0.292, 0.18], [0.75, 0.250, -0.10], [0.90, 0.200, -0.22], [1, 0.150, -0.28]], open_=0.92, tilt=0.42, nr=5, cup=0.22)

    def lobed(t, k):
        """The rays below are thick, and stand out beyond the skin between them."""
        x = t.q * 17.0
        near = np.abs(x - np.round(x))
        thick = smooth(6.0, 9.0, x)
        ray = smooth(0.44, 0.34, near * (1.0 + 0.20 * t.r)) * smooth(1.0, 0.97, t.r)
        k.alpha = mix(k.alpha, np.maximum(smooth(0.030, -0.030, t.r - 0.86), ray), thick)
        k.height = k.height + 0.0014 * np.sqrt(np.clip(1.0 - (near / 0.46) ** 2, 0.0, 1.0)) * (0.35 + 0.65 * thick)
        return k

    def outer(t):
        return lobed(t, painted(t, 17, 0, 6, 8.0, thin=0.15, split=0.82, meat=rgb("#8a4a34")))

    def inner(t):
        k = fin_skin(t, 17, ink, rgb("#2b1c16"), None, L=L, thin=0.10, seed=6, split=0.82, fray=0.06, cut=0.07)
        d, _, who, _, _ = cells(t.q * 8.0, t.r * t.rayl / 0.30 * 6.0, 88, 0.55)
        white = smooth(0.36, 0.28, d - 0.10 * (who - 0.5)) * smooth(0.62, 0.50, t.r) * (who > 0.12)
        k.color = mix(k.color, rgb("#e6e8dc"), 0.95 * white)
        k.color = mix(k.color, mix(rgb("#c06a32"), rgb("#caa24a"), noise(t.q * 17.0, t.r * 6.0, 0.0, 89)), 0.85 * smooth(0.60, 0.74, t.r))
        k.color = mix(k.color, ink, 0.80 * smooth(0.12, 0.06, np.abs(t.r - 0.86)))
        return lobed(t, k)

    f.paired_fin("pectoral", 0.345, -0.045, (-0.070, -0.150), painter=outer, px=(330, 300), row=True, **breast)
    before = len(f.model.co)
    f.paired_fin("behind", 0.345, -0.045, (-0.070, -0.150), painter=inner, px=(330, 300), row=True, **breast)
    for P in f.model.co[before:]:                       # behind the other: nearer to the body and to the tail
        P[:, 0] -= np.sign(P[:, 0]) * 0.0022
        P[:, 1] -= 0.0010
    f.paired_fin("pelvic", 0.330, -0.126, (0.040, -0.004), [[0, 0.150, -0.16], [0.3, 0.215, -0.10], [0.7, 0.215, 0.06], [1, 0.120, 0.18]],
                 lambda t: painted(t, 6, 0, 7, 4.0, meat=brick), (170, 150), open_=0.10, tilt=1.25, flutter=0.12)

    def rag(t):
        """Four rags of skin, side by side: a branch, a leaf, a tatter and a forked thread."""
        lane = np.clip(np.floor(t.V * 4.0), 0, 3)
        x, u = (t.V * 4.0 - lane - 0.5) * 2.0, np.clip(t.U, 0.0, 1.0)
        rough_ = fbm(u * 7.0, t.V * 22.0, 0.0, 91, 3) - 0.5
        branch = np.zeros_like(x)
        for way, start, long in ((0.0, 0.0, 1.0), (0.75, 0.25, 0.72), (-0.80, 0.18, 0.62), (0.45, 0.50, 0.92), (-0.50, 0.46, 0.94)):
            line = way * np.clip((u - start) / 0.45, 0.0, 1.0) ** 0.8 + 0.10 * np.sin(u * 9.0 + way * 5.0)
            branch = np.maximum(branch, smooth(0.19, 0.11, np.abs(x - line) + 0.25 * rough_) * (u > start) * smooth(long, long - 0.05, u))
        leaf = np.interp(u, [0.0, 0.15, 0.45, 0.75, 1.0], [0.36, 0.40, 0.82, 0.60, 0.06]) + 0.5 * rough_
        tatter = np.interp(u, [0.0, 0.3, 0.7, 1.0], [0.75, 0.90, 0.80, 0.10]) + 0.9 * rough_ - 0.30 * smooth(0.45, 0.9, u) * (0.5 + 0.5 * np.cos(x * 9.0))
        fork = np.minimum(np.abs(x - 0.55 * u), np.abs(x + 0.55 * u ** 1.4))
        a = np.where(lane == 0, branch, np.where(lane == 1, smooth(0.06, -0.06, np.abs(x) - leaf), np.where(lane == 2, smooth(0.06, -0.06, np.abs(x) - tatter), smooth(0.20, 0.12, fork) * smooth(1.0, 0.95, u))))
        base = np.where((lane == 1)[..., None], mix(wine, brick, 0.4), np.where((lane == 2)[..., None], mix(rose, brick, 0.5), brick))
        tip = np.where((lane == 1)[..., None], mix(olive, cream, 0.35), np.where((lane == 2)[..., None], pale, cream))
        c = mix(base, tip, smooth(0.35, 0.95, u + 0.8 * rough_))
        return Skin(mix(c, umber, 0.45 * smooth(0.30, 0.05, u)), 0.0, alpha=a, thin=0.30, rough=0.70)

    rng = np.random.default_rng(1909)
    rows = [(0.142, 0.106, 0.074, 0.050, 0.10, 0.9, 0), (0.150, 0.104, 0.046, 0.036, 0.35, 0.4, 1), (0.055, 0.044, 0.028, 0.024, -0.2, 0.7, 0), (0.090, 0.058, 0.022, 0.020, 0.2, 0.6, 3)]
    for s in np.linspace(0.022, 0.150, 9):                                      # the fringe under its chin
        rows.append((s, float(f.bottom(s)) * 0.80 + rng.uniform(-0.004, 0.006), rng.uniform(0.030, 0.046), rng.uniform(0.026, 0.038), 0.25 + rng.uniform(-0.1, 0.4), rng.uniform(0.0, 0.7), int(rng.integers(0, 3))))
    while len(rows) < 66:                                                       # and all over it, thicker on the head
        s = 0.03 + 0.90 * rng.random() ** 1.5
        low, top = float(f.bottom(s)), float(f.top(s))
        h = low + (top - low) * rng.uniform(0.16, 0.90)
        if math.hypot((s - eye[0]) / 0.040, (h - eye[1]) / 0.040) < 1.0 or (s < 0.13 and abs(h - np.interp(s, [0.0, 0.06, 0.118], [0.0, -0.034, -0.078])) < 0.014) or abs(s - 0.33) < 0.045 and h < 0.05:
            continue
        size = rng.uniform(0.020, 0.036) * mix(1.0, 0.75, smooth(0.35, 0.8, s))
        rows.append((s, h, size * 1.15, size, rng.uniform(0.6, 1.15), rng.uniform(-0.5, 0.9), int(rng.integers(0, 4))))
    tags(f, "rags", rows, rag, px=(96, 300), sway=0.5, lanes=4)
    thorns(f, "thorns", [(0.118, 0.090, 0.018, 0.011, 0.7), (0.172, 0.104, 0.019, 0.011, 0.9), (0.206, 0.108, 0.019, 0.011, 0.9), (0.246, 0.122, 0.018, 0.011, 1.0), (0.214, 0.030, 0.019, 0.011, 1.1),
                         (0.232, -0.010, 0.023, 0.013, 1.1), (0.226, -0.040, 0.017, 0.010, 1.1), (0.206, -0.070, 0.016, 0.010, 1.1), (0.318, 0.078, 0.018, 0.011, 1.2), (0.336, 0.036, 0.017, 0.010, 1.2)],
           lambda t: Skin(mix(brick, pale, smooth(0.25, 0.95, t.U)), 0.0, rough=0.55))

    def iris(t):
        """Cream and rust, with dark spokes, round a tall pupil: another blotch of the stone."""
        k = eye_skin(t, rgb("#a98a5c"), rgb("#7a4a30"), pupil=0.40, skin=umber, glow=rgb("#cdbb84"), rim=rgb("#5a3526"), dark_top=0.35, squash=1.28, notch=0.03, silver=0.08)
        d, a = np.hypot(t.ex, t.ey), np.arctan2(t.ey, t.ex)
        spoke = smooth(0.50, 0.62, noise(np.cos(a) * 3.2 + 7.0, np.sin(a) * 3.2, d * 0.8, 93)) * smooth(0.46, 0.60, d) * smooth(1.0, 0.94, d)
        k.color = mix(k.color, rgb("#4a241b"), 0.75 * spoke)
        k.rough = np.where(d < 0.98, 0.22, k.rough)
        return k

    f.eye(*eye, iris, bulge=0.42, px=150, out=0.006, aim=(0.90, 0.16, 0.36))
    f.save()


# ----------------------------------------------------------- sauro lizardfish ---

def lizardfish():
    """Sauro lizardfish (Synodus lacertinus), ~20 cm: a round tapering body with the head of a lizard,
    a mouth far longer than its eye is from its snout and full of needles, dark red saddles over a
    back of bronze scales with pale hems, a broken pale blue band and a rusty one along its flank,
    white patches between the saddles below them, and long banded pelvic fins, on which it sits
    with its head up."""
    eye = (0.073, 0.0125, 0.0138)
    f = Fish("lizardfish", 0.170,
             top=[[0, 0.001], [0.005, 0.008], [0.018, 0.0145], [0.032, 0.0235], [0.044, 0.034], [0.052, 0.042], [0.064, 0.0495], [0.081, 0.0510], [0.094, 0.0485], [0.124, 0.0505], [0.163, 0.0530], [0.213, 0.0535],
                  [0.262, 0.0520], [0.312, 0.0490], [0.361, 0.0465], [0.411, 0.0440], [0.51, 0.0360], [0.609, 0.0300], [0.708, 0.0285], [0.7455, 0.0270], [0.807, 0.0215], [0.858, 0.0180], [0.906, 0.0175], [0.955, 0.0210], [1.0, 0.0240]],
             bottom=[[0, -0.003], [0.006, -0.0127], [0.018, -0.0223], [0.0376, -0.0347], [0.0644, -0.0467], [0.091, -0.0570], [0.114, -0.0640], [0.1376, -0.0700], [0.163, -0.0750], [0.191, -0.0785], [0.213, -0.0820],
                     [0.262, -0.0855], [0.312, -0.0870], [0.361, -0.0870], [0.411, -0.0870], [0.51, -0.0850], [0.609, -0.0785], [0.658, -0.0725], [0.708, -0.0645], [0.757, -0.0560], [0.807, -0.0480], [0.856, -0.0400],
                     [0.906, -0.0345], [0.955, -0.0310], [1.0, -0.0290]],
             wide=[[0, 0.006], [0.006, 0.014], [0.018, 0.024], [0.038, 0.034], [0.064, 0.043], [0.10, 0.051], [0.15, 0.059], [0.21, 0.065], [0.32, 0.068], [0.46, 0.064], [0.60, 0.053], [0.74, 0.039], [0.86, 0.027],
                   [0.94, 0.020], [1.0, 0.016]],
             full=(2.15, 2.2), px=(1240, 400), half=12, head=1.6, tex=(1280, 600))
    L = f.L
    bronze, sand, hem, blood = rgb("#87684a"), rgb("#a89a7c"), rgb("#d9d0ac"), rgb("#4a1f18")
    rust, sky, chalk, blush = rgb("#9a5e3e"), rgb("#9ab3b3"), rgb("#cfcdbd"), rgb("#bfa89a")
    # its saddles: where, how wide, how dark; between them, below, the white patches
    saddles = ((0.222, 0.015, 0.8), (0.302, 0.009, 0.7), (0.413, 0.025, 1.0), (0.496, 0.009, 0.7), (0.577, 0.024, 1.0), (0.676, 0.011, 0.75), (0.770, 0.023, 1.0), (0.845, 0.008, 0.6), (0.908, 0.017, 1.0), (0.988, 0.014, 1.0))
    patches = ((0.262, 0.018), (0.342, 0.014), (0.374, 0.011), (0.455, 0.018), (0.522, 0.011), (0.545, 0.008), (0.624, 0.019), (0.655, 0.009), (0.713, 0.018), (0.738, 0.008), (0.808, 0.015), (0.872, 0.014), (0.946, 0.018))

    def skin(t):
        s, h = t.s, t.h
        body = nape(t, 0.165, 0.215, 0.0)
        edge, along, across, r1, r2, sc, tc = mosaic(t, f, 19, 0.90, 1.24, 93)
        cloud = hue(t, 33, 7.0)
        # each scale has the colour of the place where its middle lies, and a mind of its own
        wob = fbm(sc * 34.0, tc * 7.0, 0.0, 94, 3) - 0.5
        a = sc + 0.030 * wob + 0.010 * (r1 - 0.5)
        y = 0.5 - 0.5 * np.cos(math.pi * np.clip(tc, 0.0, 1.0)) + 0.13 * wob + 0.05 * (r2 - 0.5)
        c = mix(mix(bronze, sand, r1), rgb("#6f4a30"), 0.55 * smooth(0.52, 0.66, wob + 0.5 + 0.4 * (r2 - 0.5)))
        grey = smooth(0.50, 0.70, fbm(sc * 24.0 + 9.0, tc * 5.0, 0.0, 95, 3) + 0.35 * (r1 - 0.5))
        c = mix(c, sky * 0.85, 0.60 * grey * smooth(0.55, 0.75, y))
        dash = smooth(0.10, 0.055, np.abs(y - 0.70)) * smooth(0.36, 0.52, noise(sc * 23.0, 2.0, 0.0, 96) + 0.3 * (r2 - 0.5))
        c = mix(c, sky, 0.90 * dash)
        band = smooth(0.135, 0.085, np.abs(y - 0.50))
        c = mix(c, mix(rust, blush, 0.50 * r2 * (r1 > 0.45)), 0.85 * band)
        c = mix(c, blood * 1.25, 0.64 * smooth(0.41, 0.36, y))
        white = np.zeros_like(s)
        for at, w in patches:
            white = np.maximum(white, smooth(1.20, 0.85, np.hypot((a - at) / w, (y - 0.255) / 0.115)))
        c = mix(c, mix(chalk, rgb("#d2cf9a"), 0.7 * smooth(0.60, 0.90, sc) * r1), 0.94 * white)
        c = mix(c, mix(chalk, blush, 0.35 + 0.4 * r2), 0.93 * smooth(0.165, 0.105, y))
        dark = np.zeros_like(s)
        for at, w, much in saddles:
            wide = w * (0.70 + 0.60 * smooth(0.35, 0.95, y))
            dark = np.maximum(dark, much * smooth(wide * 1.25, wide * 0.80, np.abs(a - at)))
        dark = dark * smooth(0.19, 0.27, y) * (1.0 - white)
        c = mix(c, blood * (0.80 + 0.45 * r2)[..., None], 0.88 * dark)
        # the pale hem at the end of each scale, brighter toward the back
        crescent = smooth(0.30, 0.62, along) * smooth(1.0, 0.90, edge) * smooth(0.95, 0.60, np.abs(across))
        c = mix(c, hem, crescent * (0.62 * smooth(0.52, 0.72, y) + 0.22 * smooth(0.36, 0.44, y)) * (0.35 + 0.85 * r1))
        c = c * (1.0 - 0.30 * smooth(0.90, 1.0, edge) * smooth(0.15, 0.4, y))[..., None]
        # the head: red blotches that run together on rose cheeks, a greenish snout, bars on the jaws
        fine = fbm(s * 90.0, h * 90.0, 0.0, 98, 3)
        g = t.g / L
        d, second, who, _, _ = cells(s * 74.0 + 1.6 * (fine - 0.5), g * 70.0 + 1.6 * (fine - 0.5), 97, 0.95)
        blot = smooth(0.50, 0.62, 0.55 * who + 0.45 * fbm(s * 30.0, g * 30.0, 0.0, 99, 3)) * (0.45 + 0.55 * smooth(0.02, 0.24, second - d))
        head = mix(rgb("#978a60"), rgb("#a98474"), smooth(0.050, 0.115, s + 0.05 * (cloud - 0.5)))
        head = mix(head, rgb("#8d7752"), 0.75 * smooth(0.012, 0.030, h) * smooth(0.06, 0.10, s))                 # over the skull, as on the back
        head = mix(head, mix(rgb("#81402f"), blood, 0.55 * who), 0.78 * blot * smooth(0.050, 0.090, s))
        head = mix(head, rgb("#6d6340"), 0.55 * blot * smooth(0.080, 0.050, s))
        head = mix(head, hem, 0.42 * smooth(0.60, 0.70, fine) * smooth(-0.01, 0.02, h))
        head = mix(head, mix(chalk, blush, 0.3), 0.80 * smooth(-0.050, -0.068, h + 0.10 * s) * smooth(0.06, 0.12, s))
        c = mix(head * (0.88 + 0.24 * cloud)[..., None], c, body)
        c = shaded(t, c, 0.90, 1.02, 0.08)
        mouth = [(-0.02, 0.0), (0.012, -0.006), (0.060, -0.024), (0.110, -0.044), (0.156, -0.059)]
        c, height = face(t, L, c, eye=eye, mouth=mouth, lips=rgb("#8f744e"), lip=0.0062, gape=0.0020, deep=0.7,
                         lid=[(0.186, 0.030), (0.214, 0.004), (0.222, -0.024), (0.206, -0.056), (0.172, -0.070)], nostril=[(0.036, 0.016)], creases=(1.6, 2.1))
        d, at, _ = line_distance(s, h, path(mouth, 50), 0.04)
        bars = smooth(0.46, 0.60, noise(at * 13.0, 0.0, 0.0, 100) + 0.35 * (fine - 0.5))
        c = mix(c, mix(rgb("#5f3a28"), hem, bars), 0.66 * smooth(0.0175, 0.0105, d + 0.010 * (fine - 0.5)) * smooth(0.0016, 0.0030, d) * smooth(0.02, 0.14, at) * smooth(1.0, 0.93, at))
        # a row of needles between its lips
        teeth = smooth(0.34, 0.18, np.abs(np.mod(at * 62.0, 1.0) - 0.5)) * smooth(0.0028, 0.0018, d) * smooth(0.06, 0.14, at) * smooth(0.96, 0.90, at)
        c = mix(c, rgb("#d8d6ca"), 0.55 * teeth)
        height = height + shingle(edge, along, across, r1, r2, L * 0.018, 0.5) * body
        return Skin(c, height, rough=0.50, silver=0.06 * body * smooth(0.35, 0.1, y))

    f.body(skin)

    def banded(n, seed, bands, web="#b9b49c", dark="#4a2a20", lite="#dcdac8", thin=0.90, split=0.42):
        """Clear skin between rays that are barred light and dark."""
        def paint(t):
            k = fin_skin(t, n, rgb(web), rgb("#94815c"), sand, L=L, thin=thin, seed=seed, split=split)
            line, near = ray_lines(t.q, t.r, n, split, 0.15)
            i = np.round(t.q * n)
            on = smooth(0.42, 0.58, 0.5 + 0.5 * np.sin(t.r * bands * TAU + 0.9 * i + 2.0 * noise(i * 0.7, t.r * 2.0, 0.0, seed + 9)))
            k.color = mix(k.color, mix(rgb(lite), rgb(dark), on), 0.85 * line * smooth(0.05, 0.16, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.412, 0.560, [[0, 0.055, 0.034], [0.10, 0.082, 0.056], [0.30, 0.090, 0.056], [0.70, 0.076, 0.038], [1.0, 0.044, 0.018]], banded(12, 2, 5.0), (210, 100), ripple=0.002, sink=0.008)
    f.back_fin("fat", 0.862, 0.884, [[0, 0.016, 0.012], [0.5, 0.024, 0.017], [1.0, 0.020, 0.010]], lambda t: Skin(mix(blood, sand, 0.4 + 0.5 * t.r), 0.0, alpha=smooth(1.0, 0.94, t.r + 0.1 * np.abs(t.q - 0.4)), thin=0.5), (40, 40), sink=0.006)
    f.back_fin("anal", 0.800, 0.900, [[0, 0.018, 0.018], [0.25, 0.034, 0.027], [0.70, 0.032, 0.020], [1.0, 0.018, 0.010]], banded(10, 3, 1.5, "#cfc6b4", "#a58a70"), (130, 56), below=True, sink=0.006)

    def tail(t):
        k = banded(17, 4, 3.4, "#94733f", "#5c3a22", "#c4ab72", 0.75, 0.20)(t)
        k.color = mix(k.color, rgb("#5e3a20"), 0.50 * smooth(0.45, 0.60, noise(t.r * 4.6 + 1.0, t.q * 1.3, 0.0, 101)))
        k.color = mix(k.color, blood, 0.60 * smooth(0.20, 0.05, t.r))
        return k

    forked_tail(f, 1.165, 0.082, 1.072, tail, root=(-0.027, 0.022), px=(190, 160))
    f.paired_fin("pectoral", 0.236, -0.026, (0.006, -0.026), [[0, 0.088, 0.30], [0.4, 0.090, -0.02], [1, 0.055, -0.55]], banded(12, 6, 3.5, "#a39a72", "#43301f", "#cfc68e"), (120, 110), open_=0.55, tilt=0.15)
    f.paired_fin("pelvic", 0.285, -0.078, (0.022, -0.004), [[0, 0.090, 0.86], [0.35, 0.140, 0.56], [0.75, 0.190, 0.26], [1, 0.175, 0.06]], banded(8, 8, 4.0, "#b4b8b4", "#241a18", "#d9e0e2", 0.75), (200, 150),
                 open_=0.20, tilt=0.30, nr=5, flutter=0.06)       # (spread on the sand to both sides)
    tags(f, "nose", [(0.034, 0.020, 0.016, 0.012, 0.1, 0.4)], tuft(rgb("#8e8250"), rgb("#6b5a36"), 3, 0.12), px=(40, 40), sway=0.4)

    def iris(t):
        k = eye_skin(t, rgb("#7a4a38"), rgb("#6a463c"), pupil=0.50, skin=rgb("#8a5a44"), glow=rgb("#e09a3c"), rim=rgb("#8f6a5a"), dark_top=0.25, notch=0.05, silver=0.12)
        a = np.arctan2(t.ey, t.ex)
        k.color = mix(k.color, rgb("#b39184"), 0.55 * smooth(0.52, 0.62, noise(np.cos(a) * 3.0 + 4.0, np.sin(a) * 3.0, 0.0, 102)) * smooth(0.56, 0.70, np.hypot(t.ex, t.ey)) * smooth(1.0, 0.95, np.hypot(t.ex, t.ey)))
        return k

    f.eye(*eye, iris, bulge=0.46, px=110, out=0.004)
    f.save()


SPECIES = {"yellow_snapper": yellow_snapper, "grunt": grunt, "blenny": blenny, "scorpionfish": scorpionfish, "lizardfish": lizardfish}
