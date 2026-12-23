"""The Vent Wraith of make_fauna.py: the one creature of the game that nobody has ever seen.

A dragonfish grown to fourteen metres. Every part of it is borrowed from the real ones of the
deep: the needles that do not fit in the mouth, the head thrown back to bite and the lure on
its long ray (Chauliodus), the eel's body with its fins far back (Idiacanthus), the lights
under the eyes that pass for more eyes (Malacosteus), the rows of lamps along the belly
(Stomias). On its flanks, the rings that a giant squid leaves.

Here lengths are metres: d behind the tip of the snout, h up from the axis of the body. The
model is animated by shaders/wraith.gdshader: parts 3 (jaw and skull) and 4 (the lure); its
look map keeps in B what glows.
"""
import math

import numpy as np

from fauna_common import Patch, Skin, cells, curve, fbm, line_distance, mix, noise, path, rgb, smooth, unit
from fauna_fish import Fish, _dome_normals, _flat_patch, flap, groove, round_line, web_edge, ray_lines

SNOUT = 2.5              # metres from the snout back to the origin of the model
HINGE = (1.68, -0.37)    # d, h of the joint of the jaw
SKULL = -0.30            # the skull turns this much for each turn of the jaw, the other way
POINTS = 33              # round half a section

# Half sections of the head at some distances from the snout. The upper one goes from the
# middle of the palate to the crown: palate, its side, gum, lip, jaw bone, cheek, under the
# eye, brow, side of the crown, crown.
HEAD = [
    [0.000, [(0, .050)] * 10],
    [0.010, [(0, .030), (.020, .026), (.034, .012), (.044, .008), (.054, .022), (.056, .042), (.050, .062), (.038, .078), (.020, .088), (0, .090)]],
    [0.050, [(0, .045), (.050, .038), (.088, .004), (.108, -.012), (.128, .014), (.126, .055), (.112, .098), (.088, .130), (.046, .150), (0, .155)]],
    [0.150, [(0, .080), (.090, .066), (.160, .000), (.190, -.034), (.216, .008), (.204, .080), (.186, .150), (.152, .205), (.082, .238), (0, .246)]],
    [0.350, [(0, .120), (.135, .098), (.236, -.008), (.272, -.056), (.302, -.006), (.262, .095), (.246, .215), (.226, .325), (.122, .368), (0, .374)]],
    [0.600, [(0, .145), (.165, .115), (.295, -.025), (.334, -.082), (.366, -.024), (.306, .100), (.292, .270), (.288, .432), (.152, .484), (0, .490)]],
    [0.900, [(0, .135), (.190, .100), (.345, -.062), (.390, -.128), (.420, -.062), (.364, .090), (.372, .290), (.336, .492), (.186, .582), (0, .602)]],
    [1.250, [(0, .075), (.210, .035), (.395, -.135), (.445, -.210), (.472, -.135), (.440, .050), (.452, .300), (.384, .545), (.212, .668), (0, .700)]],
    [1.500, [(0, -.060), (.210, -.100), (.415, -.230), (.475, -.300), (.504, -.215), (.505, .010), (.500, .300), (.410, .565), (.225, .706), (0, .744)]],
    [1.680, [(0, -.300), (.200, -.320), (.400, -.360), (.490, -.365), (.530, -.265), (.550, -.010), (.528, .300), (.425, .578), (.232, .726), (0, .764)]],
    [1.850, [(0, -.520), (.200, -.510), (.385, -.450), (.490, -.355), (.548, -.230), (.572, -.005), (.543, .305), (.435, .590), (.238, .738), (0, .776)]],
    [2.100, [(0, -.640), (.205, -.615), (.390, -.520), (.500, -.380), (.560, -.210), (.578, .000), (.545, .310), (.438, .600), (.240, .752), (0, .790)]],
    [2.400, [(0, -.690), (.205, -.660), (.390, -.550), (.500, -.400), (.560, -.210), (.575, .010), (.540, .320), (.438, .610), (.240, .764), (0, .802)]],
]
# The lower jaw, from the middle of the chin to the middle of the floor of the mouth: chin, its
# side, jaw bone below and above, rim, inside of the rim, floor, middle of the floor.
JAW_TIP = -0.060
JAW = [
    [-0.060, [(0, -.085)] * 8],
    [-0.050, [(0, -.122), (.022, -.119), (.040, -.106), (.050, -.086), (.044, -.064), (.032, -.058), (.016, -.062), (0, -.063)]],
    [-0.010, [(0, -.196), (.055, -.188), (.098, -.156), (.120, -.106), (.114, -.052), (.086, -.050), (.046, -.082), (0, -.088)]],
    [0.100, [(0, -.272), (.095, -.260), (.168, -.208), (.204, -.134), (.202, -.060), (.166, -.060), (.092, -.130), (0, -.138)]],
    [0.350, [(0, -.330), (.140, -.314), (.245, -.248), (.296, -.166), (.298, -.084), (.252, -.086), (.142, -.190), (0, -.186)]],
    [0.600, [(0, -.374), (.170, -.354), (.298, -.280), (.356, -.196), (.358, -.112), (.308, -.116), (.176, -.236), (0, -.220)]],
    [0.900, [(0, -.436), (.200, -.412), (.345, -.332), (.410, -.244), (.414, -.158), (.358, -.164), (.208, -.292), (0, -.275)]],
    [1.250, [(0, -.526), (.228, -.499), (.390, -.417), (.462, -.326), (.468, -.238), (.406, -.246), (.236, -.372), (0, -.365)]],
    [1.500, [(0, -.592), (.238, -.564), (.412, -.483), (.490, -.398), (.498, -.322), (.432, -.330), (.244, -.430), (0, -.435)]],
    [1.700, [(0, -.630), (.236, -.604), (.412, -.531), (.492, -.460), (.500, -.395), (.432, -.395), (.240, -.460), (0, -.475)]],
    [1.950, [(0, -.600), (.200, -.580), (.360, -.525), (.430, -.470), (.436, -.425), (.370, -.420), (.200, -.450), (0, -.470)]],
]
# the needles: d of the root and length
UPPER = [(0.045, 0.19), (0.125, 0.44), (0.245, 0.15), (0.355, 0.33), (0.465, 0.12), (0.575, 0.23), (0.69, 0.10), (0.80, 0.18), (0.92, 0.085), (1.04, 0.13), (1.16, 0.065), (1.28, 0.085)]
LOWER = [(-0.018, 0.56), (0.070, 0.21), (0.175, 0.42), (0.295, 0.14), (0.405, 0.30), (0.525, 0.115), (0.645, 0.22), (0.770, 0.095), (0.895, 0.155), (1.02, 0.075), (1.14, 0.10), (1.27, 0.06)]
EYE = (0.585, 0.295, 0.150)       # d, h, radius of the ball
LAMPS = [((0.880, 0.140), (0.095, 0.030), -0.42), ((0.385, 0.108), (0.040, 0.019), 0.35)]     # the lights that pass for eyes: place, size, tilt

BLACK, UMBER, BRONZE, ASH, PALE = rgb("#120e0d"), rgb("#2c231e"), rgb("#544434"), rgb("#77695b"), rgb("#b3a48f")
FLESH, DEEP_FLESH, GUM = rgb("#5c2226"), rgb("#1f090c"), rgb("#5f3230")
LAMP = rgb("#c9d4c8")


def sections(table, d, tip):
    """The control points of a table at distances d: (m, K, 2). The outline is round at its tip."""
    rows = [[math.sqrt(max(r[0] - tip, 0.0))] + [v for p in r[1] for v in p] for r in table]
    out = curve(rows, np.sqrt(np.maximum(np.asarray(d, float) - tip, 0.0)))
    return out.reshape(len(np.atleast_1d(d)), -1, 2)


def round_section(pts, n):
    """n points round each section (m, K, 2), and which control point each one is near."""
    K = pts.shape[1]
    k = np.linspace(0.0, K - 1.0, n)
    flat = pts.transpose(1, 0, 2).reshape(K, -1)
    out = curve(np.column_stack([np.arange(K), flat]), k).reshape(n, -1, 2).transpose(1, 0, 2)
    return out[..., 0], out[..., 1], k


def head_weight(d):
    """How much of the skull's turn there is at d."""
    return SKULL * smooth(2.35, 1.50, d)


def loft(f, name, d, shape, px, painter, motion, tip=None, end=None, before=None, after=None, more=None):
    """The skin of a closed body by its half sections: shape(d) -> X, H (m, n), k (n). before,
    after: the d of the next ring of the patch it is welded to. more(d): other maps for the painter."""
    d = np.asarray(d, float)
    far = np.concatenate([[before] if before is not None else [], d, [after] if after is not None else []])
    X, H, k = shape(far)
    n = X.shape[1]
    P = f.place(X, np.repeat(far[:, None], n, axis=1), H)
    ring = np.concatenate([P, (P * [-1.0, 1.0, 1.0])[:, 1:-1][:, ::-1]], axis=1)
    if tip is not None:
        du = np.gradient(np.concatenate([np.broadcast_to(tip, (1,) + ring.shape[1:]), ring]), axis=0)[1:]
    else:
        du = np.gradient(ring, axis=0)
    dv = (np.roll(ring, -1, axis=1) - np.roll(ring, 1, axis=1)) * 0.5
    N = unit(np.cross(du, dv))[:, :n]
    out = P - P.mean(axis=1, keepdims=True) * [0.0, 1.0, 1.0]
    if np.sum(N * out) < 0.0:
        N = -N
    N[:, 0, 0] = N[:, -1, 0] = 0.0
    keep = slice(1 if before is not None else 0, len(far) - (1 if after is not None else 0))
    P, N, H = P[keep], unit(N)[keep], H[keep]
    run = np.concatenate([np.zeros((len(d), 1)), np.cumsum(np.linalg.norm(np.diff(P, axis=1), axis=2), axis=1)], axis=1)
    t = run / np.maximum(run[:, -1:], 1e-9)
    v = t[len(d) // 4:].mean(axis=0)
    v[0], v[-1] = 0.0, 1.0
    start = np.broadcast_to(tip, (1,) + P.shape[1:]) if tip is not None else P[:1]
    way = np.cumsum(np.linalg.norm(np.diff(np.concatenate([start, P]), axis=0), axis=2).mean(axis=1))
    u = way / way[-1] if tip is not None else (way - way[0]) / (way[-1] - way[0])
    D = np.repeat(d[:, None], n, axis=1)
    mid = int(np.argmin(np.abs(k - 0.55 * k[-1])))
    sway, phase = motion(D)
    maps = dict(d=D, s=D, h=H, g=run - run[:, mid][:, None], q=t, girth=run[:, -1:], k=np.repeat(k[None], len(d), axis=0))
    maps.update(more(d) if more is not None else {})
    patch = Patch(name, P, px, u=u, v=v, N=N, sway=sway, phase=phase, **maps)
    f.model.body(patch, painter, tip=tip, end=end)


# ---------------------------------------------------------------- the skin ---

def creases(a, b, seed):
    """Thin folds of loose skin, that wander and fork: 1 in the bottom of a fold."""
    w1, w2 = fbm(a * 0.30, b * 0.45, 0.0, seed + 1, 3) - 0.5, fbm(a * 0.45, b * 0.60, 0.0, seed + 2, 3) - 0.5
    n = noise(a + 4.2 * w1, b + 2.6 * w2, 0.0, seed)
    return (1.0 - np.abs(2.0 * n - 1.0)) ** 7


def lamp_row(a, across, size, seed, lost=0.12):
    """A row of light organs: a counts them, across is how far a texel lies from the row in units
    of their spacing. Returns the lens, the pale ring of the mirror round it and the halo."""
    i = np.round(a)
    rnd = lambda k: np.modf(np.abs(np.sin(i * 12.9898 + k * 7.13 + seed) * 43758.5453))[0]
    r = size * (0.55 + 0.60 * rnd(1.0) ** 0.7) * (rnd(2.0) > lost)
    dist = np.hypot(a - i - 0.26 * (rnd(3.0) - 0.5), (across - 0.24 * (rnd(4.0) - 0.5)) * 1.0)
    k = dist / np.maximum(r, 1e-4)
    on = (r > 0.0) * 1.0
    dim = 0.35 + 0.65 * rnd(5.0)
    return on * smooth(1.05, 0.55, k) * dim, on * np.exp(-((k - 1.25) / 0.28) ** 2), on * np.exp(-(k / 2.8) ** 2) * dim


def coat(t, seed=0, tight=0.0):
    """The bare skin of the deep: loose, blotched, almost black. tight: over bone (the head).
    Returns colour, relief and roughness."""
    d, g = t.d, t.g
    broad = fbm(d * 0.75, g * 1.1, 0.0, 3 + seed, 4)
    blotch = fbm(d * 3.6, g * 4.6, 0.0, 5 + seed, 4)
    fine = fbm(d * 24.0, g * 24.0, 0.0, 7 + seed, 4)
    pores = noise(d * 150.0, g * 150.0, 0.0, 9 + seed)
    c = mix(UMBER, BRONZE, 0.85 * smooth(0.42, 0.72, blotch))
    c = mix(c, BLACK, 0.80 * smooth(0.45, 0.72, broad))
    c = mix(c, ASH, 0.42 * smooth(0.58, 0.80, fbm(d * 7.5, g * 9.0, 0.0, 11 + seed, 4)))
    # it creases where it bends, not everywhere
    where = smooth(0.40, 0.66, fbm(d * 1.4, g * 1.8, 0.0, 19 + seed, 3))
    around = creases(d / 0.070, g / 0.30, 13 + seed) * (0.25 + 0.75 * where)
    along = creases(d / 0.36, g / 0.055, 17 + seed) * (0.20 + 0.80 * where[..., ::-1])
    fold = np.maximum(around, 0.75 * along) * (1.0 - 0.60 * tight)
    lump = fbm(d * 8.0, g * 8.0, 0.0, 15 + seed, 3) - 0.5
    c = c * (0.76 + 0.38 * fine + 0.10 * pores - 0.32 * fold)[..., None]
    return c, 0.0020 * (fine - 0.5) + 0.0003 * (pores - 0.5) - 0.0040 * fold + 0.0060 * lump, 0.54 + 0.22 * (fine - 0.5)


def scratches(t, seed, marks, width=0.010):
    """Old wounds healed pale, in (d, h)."""
    out = 0.0
    for i, (d1, h1, d2, h2) in enumerate(marks):
        bow = 0.10 * math.sin(i * 2.7 + seed) * math.hypot(d2 - d1, h2 - h1)
        a, b = (d1, h1), (d2, h2)
        mid = (0.5 * (d1 + d2) + bow * (h2 - h1), 0.5 * (h1 + h2) + bow)
        out = np.maximum(out, groove(t, [a, mid, b], width * (0.7 + 0.6 * ((i * 0.37) % 1.0)), 0.25)[0] * (0.45 + 0.55 * noise(t.d * 30.0, t.h * 30.0, 0.0, seed + i)))
    return out


def squid_rings(t, seed, rows):
    """The marks of the suckers of a squid: rings in a bent row. rows: d, h of the first, d, h of
    the last, how many, radius of the largest."""
    out = np.zeros_like(t.d)
    for i, (d1, h1, d2, h2, count, big) in enumerate(rows):
        for j in range(count):
            q = j / max(count - 1.0, 1.0)
            r = big * (1.0 - 0.55 * q)
            side = r * 1.05 * (1.0 if j % 2 else -1.0)
            cd = d1 + (d2 - d1) * q + side * 0.35
            ch = h1 + (h2 - h1) * q + 0.12 * (h1 - h2 + d2 - d1) * math.sin(q * math.pi) + side * 0.6
            near = (np.abs(t.d - cd) < 2.0 * r) & (np.abs(t.h - ch) < 2.0 * r)
            if not near.any():
                continue
            k = np.hypot(t.d[near] - cd, t.h[near] - ch) / r
            worn = 0.35 + 0.65 * noise(np.arctan2(t.h[near] - ch, t.d[near] - cd) * 2.2 + i, j * 3.1, 0.0, seed)
            out[near] = np.maximum(out[near], np.exp(-((k - 1.0) / 0.17) ** 2) * worn)
    return out


def lamps_of_the_face(t):
    """The two lights of each cheek that pass for eyes: lens, rim, halo."""
    lens, rim, halo = 0.0, 0.0, 0.0
    for (cd, ch), (a, b), tilt in LAMPS:
        x, y = t.d - cd, t.h - ch
        u, v = x * math.cos(tilt) + y * math.sin(tilt), -x * math.sin(tilt) + y * math.cos(tilt)
        v = v + 0.30 * u * u / a - 0.004             # a bean
        k = np.hypot(u / a, v / b)
        fibre = 0.72 + 0.42 * noise(np.arctan2(v / b, u / a) * 5.0, k * 1.5, 0.0, 69)
        lens = np.maximum(lens, smooth(1.05, 0.72, k) * (0.34 + 0.66 * smooth(0.95, 0.15, k)) * fibre)
        rim = np.maximum(rim, np.exp(-((k - 1.22) / 0.20) ** 2))
        halo = np.maximum(halo, np.exp(-(np.maximum(k - 0.9, 0.0) / 1.1) ** 2))
    return lens, rim, halo


GILL = [(1.60, 0.500), (1.84, 0.380), (2.03, 0.120), (2.04, -0.180), (1.93, -0.430), (1.80, -0.560)]


def head_skin(t):
    d, h, k = t.d, t.h, t.k
    c, relief, rough = coat(t, tight=smooth(2.1, 1.2, d))
    shine = np.zeros_like(d)
    out = smooth(2.45, 2.90, k)                                     # 0 in the mouth, 1 on the face
    # bone under the skin: pale on the ridges, dark in the hollows between them
    ridge = np.exp(-((k - 4.0) / 0.42) ** 2) * smooth(1.70, 1.45, d) + 0.8 * np.exp(-((k - 7.0) / 0.40) ** 2) * smooth(1.9, 1.3, d) * smooth(0.10, 0.35, d)
    hollow = np.exp(-((k - 5.1) / 0.55) ** 2) * smooth(1.75, 1.2, d) * smooth(0.12, 0.3, d)
    c = mix(c, ASH * (0.75 + 0.5 * fbm(d * 40.0, t.g * 12.0, 0.0, 61, 3))[..., None], 0.42 * ridge)
    c = c * (1.0 - 0.45 * hollow)[..., None]
    for pts, width, deep in (([(0.36, 0.345), (0.75, 0.500), (1.25, 0.585), (1.70, 0.585)], 0.020, 0.012), ([(0.75, 0.115), (1.10, 0.150), (1.45, 0.215), (1.68, 0.330)], 0.026, 0.014),
                             ([(0.95, 0.330), (1.20, 0.400), (1.50, 0.410)], 0.018, 0.009), ([(0.10, 0.130), (0.22, 0.215), (0.36, 0.270)], 0.013, 0.008)):
        line = groove(t, pts, width, 0.2)[0] * out
        relief = relief + deep * line
        c = mix(c, ASH, 0.22 * line)
    # pores of the line that feels the water, along brow and jaw
    for pts, count in (([(0.20, 0.245), (0.55, 0.455), (1.00, 0.560), (1.55, 0.620)], 13), ([(0.30, 0.060), (0.60, 0.050), (1.00, 0.020), (1.45, -0.060)], 14)):
        dist, at, _ = line_distance(d, h, path(pts, 30), 0.08)
        i = np.round(at * count)
        rnd = np.modf(np.abs(np.sin(i * 12.9898 + count) * 43758.5453))[0]
        dot = np.hypot((at * count - i - 0.4 * (rnd - 0.5)) * 1.35 / count, dist - 0.012 * (np.modf(rnd * 7.0)[0] - 0.5)) / (0.0045 + 0.0055 * rnd)
        hole = smooth(1.25, 0.60, dot) * out
        c = c * (1.0 - 0.75 * hole)[..., None]
        relief = relief - 0.005 * hole
    # nostrils
    for nd, nh, r in ((0.190, 0.165, 0.017), (0.245, 0.190, 0.012)):
        q = np.hypot((d - nd) / 1.5, h - nh) / r
        hole = smooth(1.15, 0.75, q) * out
        c = mix(c, BLACK * 0.3, 0.95 * hole)
        relief = relief - 0.02 * hole + 0.007 * np.exp(-((q - 1.45) / 0.35) ** 2) * out
    # the socket
    q = np.hypot(d - EYE[0], h - EYE[1]) / EYE[2]
    c = c * (1.0 - 0.72 * smooth(1.55, 0.95, q) * out)[..., None]
    lens, rim, halo = lamps_of_the_face(t)
    c = mix(c, BLACK, 0.75 * rim * out)
    c = mix(c, LAMP, 0.88 * lens * out)
    shine += out * (0.95 * lens + 0.045 * halo * (1.0 - lens))
    relief = relief + out * (0.012 * lens + 0.007 * rim)
    rough = mix(rough, 0.16, lens * out)
    # the cover of the gills, its frayed edge and the red under it
    up, shade = flap(t, GILL, 0.020)
    c = mix(c, DEEP_FLESH * 0.7, 0.92 * np.clip(shade * 1.5, 0.0, 1.0) * smooth(1.45, 1.75, d))
    relief = relief + 0.030 * (up - shade) * smooth(1.45, 1.75, d)
    rays = np.sin(t.h * 34.0 + 5.0 * d) * smooth(1.66, 1.80, d) * np.where(up > 0.0, 1.0, 0.0) * smooth(0.02, 0.4, up)
    relief = relief + 0.003 * rays
    # scars
    scar = scratches(t, 71, [(0.82, 0.52, 1.18, 0.35), (0.88, 0.55, 1.24, 0.40), (1.32, 0.02, 1.55, 0.28), (0.44, 0.02, 0.56, 0.14), (1.95, 0.52, 2.35, 0.18)], 0.011) * out
    c = mix(c, PALE * 0.9, 0.55 * scar)
    relief = relief - 0.006 * scar
    # lips, gums, the palate with its folds, the gullet
    lip = np.exp(-((k - 3.05) / 0.30) ** 2) * smooth(1.80, 1.55, d)
    c = mix(c, BLACK, 0.85 * lip)
    inside = (1.0 - out) * smooth(1.99, 1.90, d)
    c2, n2 = mouth_flesh(t, smooth(1.05, 1.62, d), t.g)
    root = sum(np.exp(-((d - td) / (0.018 + 0.05 * length)) ** 2) * min(1.0, 0.35 + 1.8 * length) for td, length in UPPER)
    gum = smooth(1.75, 2.35, k)
    c2 = mix(c2, GUM * (0.72 + 0.5 * fbm(d * 40.0, t.g * 40.0, 0.0, 65, 3))[..., None], 0.80 * gum * smooth(1.6, 1.3, d))
    c = mix(c, c2, inside)
    relief = mix(relief, n2 + 0.018 * root * gum, inside)
    rough = mix(rough, 0.42, inside)
    return Skin(c, relief, rough=np.clip(rough, 0.12, 0.9), silver=np.clip(shine, 0.0, 1.0))


def mouth_flesh(t, deep, g):
    """The inside of the mouth: dark wet flesh in folds, black toward the gullet."""
    d = t.d
    fine = fbm(d * 30.0, g * 30.0, 0.0, 41, 4)
    c = mix(FLESH, DEEP_FLESH, 0.35 + 0.5 * smooth(0.35, 0.7, fbm(d * 6.0, g * 6.0, 0.0, 43, 4)))
    c = c * (0.70 + 0.55 * fine)[..., None]
    vein = creases(d * 5.0, g * 9.0, 45)
    c = mix(c, rgb("#8c2f3a"), 0.35 * vein)
    fold = np.sin(d * 44.0 + 9.0 * fbm(g * 3.0, d * 2.5, 0.0, 47, 3)) * smooth(0.25, 0.65, fbm(d * 3.0, g * 4.0, 0.0, 49, 3))
    c = c * (0.90 + 0.12 * fold)[..., None]
    c = mix(c, BLACK * 0.12, 0.97 * deep)
    return c, 0.005 * fold * (1.0 - deep) + 0.004 * (fine - 0.5)


def trunk_skin(t):
    d, g, q, G = t.d, t.g, t.q, t.girth
    c, relief, rough = coat(t)
    # the packets of muscle show through: chevrons
    v = np.abs(2.0 * q - 1.05)
    muscle = d / 0.20 + 1.25 * np.abs(np.abs(v - 0.42) - 0.21) / 0.21
    muscle = muscle + 0.30 * (fbm(d * 2.5, g * 3.5, 0.0, 21, 3) - 0.5)
    seam = np.exp(-((muscle - np.round(muscle)) / 0.13) ** 2) * smooth(0.97, 0.85, q) * smooth(0.06, 0.20, q)
    seam = seam * smooth(0.25, 0.70, fbm(d * 1.3, g * 2.2, 0.0, 22, 3)) * smooth(2.5, 3.6, d)
    c = c * (1.0 - 0.13 * seam)[..., None]
    relief = relief - 0.0026 * seam
    # saddles across the back, torn at their edges
    saddle = smooth(0.52, 0.70, 0.5 + 0.5 * np.sin(d * 5.2 + 2.2 * fbm(d * 1.5, g * 1.5, 0.0, 23, 3) + 1.0) - 0.45 * smooth(0.85, 0.35, q) + 0.25 * (fbm(d * 9.0, g * 9.0, 0.0, 25, 4) - 0.5))
    c = mix(c, BLACK, 0.62 * saddle)
    # loose skin hangs in folds under the belly
    fold = np.sin(g * 46.0 + 3.0 * noise(d * 1.4, g * 3.0, 0.0, 27)) * smooth(0.30, 0.08, q) * smooth(8.5, 5.0, d)
    relief = relief + 0.010 * fold
    c = mix(c, mix(BLACK, DEEP_FLESH, 0.45), 0.55 * smooth(0.24, 0.05, q))
    c = c * (1.0 + 0.16 * fold)[..., None]
    # the lateral line
    at = d / 0.115
    line = np.abs(q - 0.60) * G
    pit = smooth(0.016, 0.008, np.hypot((at - np.round(at)) * 0.115, line))
    c = mix(c, ASH, 0.36 * np.exp(-(line / 0.022) ** 2))
    c = c * (1.0 - 0.7 * pit)[..., None]
    relief = relief + 0.007 * np.exp(-(line / 0.024) ** 2) - 0.010 * pit
    # lamps in two rows along the belly, closer together toward the tail; between them, dust
    shine = np.zeros_like(d)
    step = lambda x: 0.105 * np.interp(x, _G[0], _G[1])
    grid = np.linspace(2.0, 14.0, 600)
    run = np.concatenate([[0.0], np.cumsum(np.diff(grid) / step(grid[1:]))])
    a = np.interp(d, grid, run)
    size = step(d)
    for row, big, seed in ((0.275, 0.140, 1.0), (0.115, 0.105, 5.0)):
        lens, rim, halo = lamp_row(a + 0.5 * (seed > 2.0), (q - row) * G / size, big, seed)
        c = mix(c, BLACK, 0.80 * rim)
        c = mix(c, LAMP, 0.85 * lens)
        shine += 0.90 * lens + 0.050 * halo * (1.0 - lens)
        relief = relief + size * 0.05 * (lens + 0.6 * rim)
        rough = mix(rough, 0.18, lens)
    f1, _, who, _, _ = cells(d / 0.085, g / 0.085, 31, 0.95)
    dust = smooth(0.085, 0.045, f1) * (who > 0.52) * smooth(0.52, 0.34, q + 0.10 * (fbm(d * 2.0, g * 2.0, 0.0, 33, 3) - 0.5))
    c = mix(c, LAMP * 0.9, 0.55 * dust)
    shine += 0.40 * dust
    # tissue that glows under the skin when it is roused, in torn strands along the flank
    strand = np.maximum(creases(d * 2.6, g * 13.0, 35), 0.8 * creases(d * 4.1, g * 7.0, 36)) ** 1.4
    strand = strand * smooth(0.46, 0.70, fbm(d * 1.1, g * 2.0, 0.0, 37, 3)) * smooth(0.36, 0.48, q) * smooth(0.86, 0.70, q) * smooth(2.3, 3.2, d)
    shine += 0.060 * strand
    # what others left on it
    scar = scratches(t, 81, [(2.7, 0.40, 3.35, 0.05), (2.8, 0.45, 3.5, 0.08), (2.95, 0.46, 3.55, 0.16), (4.9, 0.10, 5.7, 0.28), (6.6, 0.22, 7.2, -0.08), (6.75, 0.24, 7.3, -0.02), (8.8, 0.05, 9.5, 0.16), (10.4, 0.10, 10.8, -0.06)], 0.014)
    ring = squid_rings(t, 91, [(3.9, 0.36, 5.1, -0.16, 13, 0.062), (4.35, 0.42, 5.35, 0.02, 10, 0.050), (7.7, 0.18, 8.5, -0.10, 9, 0.040)])
    c = mix(c, PALE * 0.85, 0.50 * scar)
    c = mix(c, PALE * 0.80, 0.42 * ring)
    relief = relief - 0.008 * scar + 0.006 * ring
    # toward the tail the skin darkens
    c = mix(c, BLACK, 0.45 * smooth(9.0, 13.2, d))
    # behind the gills the skin comes out of their shadow
    return Skin(c, relief, rough=np.clip(rough, 0.12, 0.9), silver=np.clip(shine, 0.0, 1.0))


def jaw_skin(t):
    d, h, k = t.d, t.h, t.k
    c, relief, rough = coat(t, seed=100, tight=0.8)
    shine = np.zeros_like(d)
    ridge = np.exp(-((k - 3.05) / 0.42) ** 2) + 0.7 * np.exp(-((k - 1.9) / 0.30) ** 2) * smooth(1.5, 0.9, d)
    c = mix(c, ASH * (0.75 + 0.5 * fbm(d * 40.0, t.g * 12.0, 0.0, 63, 3))[..., None], 0.42 * ridge)
    c = c * (1.0 - 0.40 * np.exp(-((k - 2.45) / 0.30) ** 2))[..., None]
    # a row of lamps under the jaw
    lens, rim, halo = lamp_row((d + 0.03) / 0.125, (k - 1.45) * 1.05, 0.15, 9.0, 0.08)
    on = smooth(0.02, 0.10, d) * smooth(1.62, 1.50, d)
    c = mix(c, BLACK, 0.8 * rim * on)
    c = mix(c, LAMP, 0.85 * lens * on)
    shine += on * (0.90 * lens + 0.05 * halo * (1.0 - lens))
    relief = relief + 0.008 * (lens + 0.5 * rim) * on
    for pd in np.arange(0.12, 1.5, 0.105):
        hole = smooth(0.0085, 0.0040, np.hypot(d - pd - 0.03 * math.sin(pd * 91.0), (k - 2.45) * 0.12 - 0.008 * math.sin(pd * 57.0)))
        c = c * (1.0 - 0.7 * hole)[..., None]
        relief = relief - 0.005 * hole
    scar = scratches(t, 73, [(0.30, -0.20, 0.52, -0.30), (0.95, -0.27, 1.22, -0.44), (1.00, -0.25, 1.28, -0.40)], 0.010)
    c = mix(c, PALE * 0.9, 0.5 * scar)
    lip = np.exp(-((k - 4.20) / 0.45) ** 2)
    c = mix(c, BLACK, 0.85 * lip)
    inside = smooth(4.45, 4.95, k)
    c2, n2 = mouth_flesh(t, smooth(1.15, 1.65, d), t.g)
    root = sum(np.exp(-((d - td) / (0.018 + 0.05 * length)) ** 2) * min(1.0, 0.35 + 1.8 * length) for td, length in LOWER)
    gum = smooth(5.6, 5.0, k)
    c2 = c2 * mix(0.45, 1.0, smooth(4.7, 5.7, k))[..., None]
    c2 = mix(c2, GUM * (0.72 + 0.5 * fbm(d * 40.0, t.g * 40.0, 0.0, 67, 3))[..., None], 0.80 * gum * smooth(1.6, 1.3, d))
    c = mix(c, c2, inside)
    relief = mix(relief, n2 + 0.018 * root * gum, inside)
    rough = mix(rough, 0.42, inside)
    c = mix(c, BLACK * 0.4, 0.8 * smooth(1.62, 1.85, d) * (1.0 - inside))
    return Skin(c, relief, rough=np.clip(rough, 0.12, 0.9), silver=np.clip(shine, 0.0, 1.0))


def needle(t):
    """A tooth like glass: gum at its foot, amber, then clear."""
    c = mix(rgb("#6e5232"), rgb("#b8a987"), smooth(0.04, 0.42, t.r))
    c = mix(c, rgb("#b9c4bd"), smooth(0.45, 1.0, t.r))
    streak = noise(t.a * 14.0, t.r * 3.0, 0.0, 5)
    c = c * (0.70 + 0.34 * streak)[..., None]
    c = mix(c, GUM * 0.55, smooth(0.24, 0.12, t.r + 0.05 * noise(t.a * 6.0, 0.0, 0.0, 6)))
    return Skin(c, 0.0006 * streak, thin=0.75 * smooth(0.1, 0.8, t.r), rough=0.17)


def ball(t):
    """The eye: a great lens clouded by the mirror behind it, in a thin ring of bronze."""
    x, y = t.ex, t.ey
    r, a = np.hypot(x, y), np.arctan2(y, x)
    spokes = fbm(a * 22.0 / math.tau * 3.0, r * 2.0, 0.0, 3, 3)
    c = mix(rgb("#8a6a3a"), rgb("#2e2114"), smooth(0.62, 0.90, r)) * (0.55 + 0.8 * spokes)[..., None]
    lens = smooth(0.60, 0.54, r)
    cloud = fbm(x * 3.4 + 5.0, y * 3.4, 0.0, 9, 4)
    mirror = smooth(0.55, 0.02, np.hypot(x + 0.10, (y - 0.10) * 1.15)) * (0.30 + 0.9 * cloud)       # what the mirror behind the lens gives back
    c = mix(c, mix(rgb("#050908"), rgb("#5d7f72"), mirror), lens)
    c = c * (1.0 - 0.85 * np.exp(-((r - 0.59) / 0.035) ** 2))[..., None]
    c = mix(c, BLACK * 0.6, smooth(0.86, 1.0, r))
    shine = lens * (0.012 + 0.34 * mirror ** 1.5) + 0.10 * np.exp(-((r - 0.655) / 0.045) ** 2) * spokes ** 2
    return Skin(c, 0.0, rough=mix(0.06, 0.30, smooth(0.80, 1.0, r)), silver=shine)


def eyes(f):
    """Two balls set in their sockets, each with a rim of skin round it."""
    d0, h0, R = EYE
    far = np.linspace(d0 - 0.3, d0 + 0.3, 41)
    X, H, k = round_section(sections(HEAD, far, 0.0), 200)
    cheek = k > 3.9

    def flank(d, h):
        """How far out the face is at (d, h)."""
        rows = np.array([np.interp(h, H[i, cheek], X[i, cheek]) for i in range(len(far))])
        return float(np.interp(d, far, rows))
    aim = unit(np.array([0.93, 0.26, 0.24]))
    C = f.place(flank(d0, h0) - 0.082, d0, h0)
    reach = math.radians(82.0)
    th = np.linspace(0.0, reach, 9)
    a = np.linspace(0.0, math.tau, 25)
    T, A = np.meshgrid(th, a, indexing="ij")
    e2 = unit(np.array([0.0, 0.0, 1.0]) - aim * aim[2])
    e1 = np.cross(aim, e2)                                     # back along the head
    e1 = e1 if e1[1] < 0.0 else -e1
    N = np.cos(T)[..., None] * aim + (np.sin(T) * np.cos(A))[..., None] * e1 + (np.sin(T) * np.sin(A))[..., None] * e2
    P = C + N * R * (1.0 + 0.06 * np.cos(T) ** 6)[..., None]    # the lens stands out a little
    r = np.sin(T) / math.sin(reach)
    flat = _flat_patch("eye", 220, 1.02)
    f.model.paint(flat, ball)
    U, V = 0.5 + 0.5 * r * np.cos(A) / 1.02, 0.5 + 0.5 * r * np.sin(A) / 1.02
    for side in (1.0, -1.0):
        m = np.array([side, 1.0, 1.0])
        idx = f.model._vertices(P * m, N * m, flat, U, V, np.full_like(U, SKULL), np.full_like(U, 3.0))
        out = np.sum(np.cross(P[1:, :-1] - P[:-1, :-1], P[:-1, 1:] - P[:-1, :-1]) * N[1:, 1:]) * side
        f.model._quads(idx, out < 0.0)
    # the lid: folds of skin where the ball comes out of the head, heavier over it like a frown
    a = np.linspace(0.0, math.tau, 25)
    ring = []
    for i in a:
        for th in np.radians(np.arange(28.0, 100.0, 1.0)):
            p = C + R * (math.cos(th) * aim + math.sin(th) * (math.cos(i) * e1 + math.sin(i) * e2))
            if p[0] < flank(SNOUT - p[1], p[2]) + 0.002:
                break
        ring.append(p)
    ring = np.array(ring)
    ring = 0.25 * np.roll(ring[:-1], 1, axis=0) + 0.5 * ring[:-1] + 0.25 * np.roll(ring[:-1], -1, axis=0)
    ring = np.concatenate([ring, ring[:1]])
    brow = np.maximum(np.sin(a + 0.35), 0.0)
    fat = 0.017 + 0.024 * brow ** 1.5
    ring = ring + (unit(ring - C) * 0.004 - (np.sin(a)[:, None] * e2) * 0.020 * brow[:, None])
    side, up = unit(ring - C), aim
    c = np.linspace(0.0, 1.0, 9)
    P = ring[:, None] + fat[:, None, None] * (np.cos(c * math.tau)[None, :, None] * side[:, None] + np.sin(c * math.tau)[None, :, None] * up)
    N = unit(P - ring[:, None])
    Rr, Cc = np.meshgrid(a / math.tau, c, indexing="ij")

    def lid(t):
        n = fbm(t.r * 60.0, t.c * 8.0, 0.0, 51, 4)
        fold = np.sin(t.c * 40.0 + 3.0 * noise(t.r * 14.0, 0.0, 0.0, 53))
        return Skin(mix(BLACK, UMBER, n) * (0.95 + 0.25 * fold)[..., None], 0.0025 * fold + 0.004 * (n - 0.5), rough=0.36)
    f.model.sheet(Patch("lid", P, (300, 48), N=N, sway=np.full(Rr.shape, SKULL), phase=np.full(Rr.shape, 3.0), r=Rr, c=Cc), lid, mirror=True)


def pipe(f, name, line, radius, painter, px, sides, sway, phase, mirror=False, n=None, up=(0.0, 0.0, 1.0)):
    """A tube through points (x, d, h) of the model with a motion of its own: sway(r)."""
    n = n or max(5, 3 * len(line) - 3)
    way = path(line, n)
    P, N, R, A = round_line(f.place(*way.T), curve(radius, np.linspace(0.0, 1.0, n)), sides, up=up)
    w = np.broadcast_to(sway(R), R.shape)
    f.model.sheet(Patch(name, P, px, N=N, sway=w, phase=np.full_like(R, float(phase)), r=R, a=A, d=np.repeat(way[:, 1:2], sides + 1, axis=1), h=np.repeat(way[:, 2:3], sides + 1, axis=1)), painter, mirror=mirror)


def teeth(f):
    rng = np.random.default_rng(12)
    for name, table, tip, rows, foot, down in (("up", HEAD, 0.0, UPPER, (2.75, 3.1), -1.0), ("low", JAW, JAW_TIP, LOWER, (4.0, 4.0), 1.0)):
        for i, (d, length) in enumerate(rows):
            X, H, k = round_section(sections(table, np.array([d]), tip), 200)
            j = int(np.argmin(np.abs(k - (foot[0] if length < 0.12 else foot[1]))))
            x, h = X[0, j], H[0, j]
            wide = 0.046 + 0.10 * length if length > 0.10 else 0.012           # the long ones go outside the other jaw
            back = length * (0.16 + 0.12 * rng.random()) * (2.0 if d < 0.0 else 1.0)          # the great ones in front lie along the face
            lean = length * (0.10 * rng.random() - 0.10)
            q = np.linspace(0.0, 1.0, 13)
            line = np.column_stack([x - 0.034 + (wide + 0.034) * np.sin(q ** 0.8 * 2.2) / math.sin(math.pi * 0.5), d + lean * q + back * q ** 2.2, h - down * 0.050 + down * (length + 0.050) * q])
            r = 0.0070 + 0.043 * length
            w = SKULL if name == "up" else 1.0
            pipe(f, "%s%d" % (name, i), line, [[0, r * 1.25], [0.15, r], [0.5, 0.68 * r], [0.85, 0.27 * r], [1, 0.0008]], needle, (int(40 + 120 * length), 20), 6, lambda R, w=w: w, 3.0, mirror=True, n=11 if length > 0.2 else 8, up=(0.0, 1.0, 0.0))


def corner(f):
    """The skin that joins the jaws at the corner of the mouth and stretches when it opens."""
    r, q = np.linspace(0.0, 1.0, 7), np.linspace(0.0, 1.0, 8)
    R, Q = np.meshgrid(r, q, indexing="ij")
    D = (1.12 + 0.30 * np.sin(math.pi * R)) * (1.0 - Q) + 1.74 * Q
    Xu, Hu, k = round_section(sections(HEAD, D[0], 0.0), 200)
    a = int(np.argmin(np.abs(k - 3.0)))
    Xl, Hl, k = round_section(sections(JAW, D[-1], JAW_TIP), 200)
    b = int(np.argmin(np.abs(k - 4.1)))
    X = np.stack([np.interp(D[i], D[0], Xu[:, a]) * (1 - r[i]) + np.interp(D[i], D[-1], Xl[:, b]) * r[i] for i in range(len(r))]) - 0.022
    H = np.stack([np.interp(D[i], D[0], Hu[:, a] + 0.02) * (1 - r[i]) + np.interp(D[i], D[-1], Hl[:, b] - 0.02) * r[i] for i in range(len(r))])
    P = f.place(X, D, H)
    N = np.zeros_like(P)
    N[..., 0] = 1.0

    def web(t):
        fold = np.sin(t.r * 26.0 + 3.0 * noise(t.q * 5.0, t.r * 4.0, 0.0, 55))
        c = mix(DEEP_FLESH, BLACK, 0.35 + 0.4 * fbm(t.q * 6.0, t.r * 6.0, 0.0, 57, 3)) * (1.0 + 0.25 * fold)[..., None]
        return Skin(c, 0.004 * fold, thin=0.35, rough=0.30, alpha=smooth(0.01, 0.05, t.q + 0.05 * noise(t.r * 12.0, 0.0, 0.0, 58)))
    f.model.sheet(Patch("corner", P, (120, 130), N=N, sway=SKULL + (1.0 - SKULL) * R, phase=np.full(R.shape, 3.0), r=R, q=Q), web, mirror=True)


LURE = [(0, 1.06, 0.600), (0, 0.96, 0.98), (0, 0.55, 1.46), (0, 0.02, 1.74), (0, -0.40, 1.80), (0, -0.585, 1.735)]


def lure(f):
    """The ray that carries the bait: skin, joints, and at its end a lamp with threads."""
    def stalk(t):
        c, n = mix(BLACK, BRONZE, 0.8 * fbm(t.r * 40.0, t.a * 4.0, 0.0, 71, 4)), noise(t.r * 60.0, t.a * 3.0, 0.0, 73)
        j = t.r * 17.0 + 0.8 * noise(t.r * 9.0, 0.0, 0.0, 74)
        joint = np.exp(-((j - np.round(j)) / 0.13) ** 2)
        c = mix(c, BRONZE, 0.40 * joint)
        c = mix(c, rgb("#5b6a66"), 0.6 * smooth(0.80, 1.0, t.r))
        return Skin(c, 0.002 * n + 0.004 * joint, rough=0.45, thin=0.3 * smooth(0.6, 1.0, t.r), silver=0.10 * smooth(0.86, 1.0, t.r))
    # part 4 sways by the square of the way along it
    pipe(f, "stalk", LURE, [[0, 0.120], [0.035, 0.066], [0.09, 0.047], [0.3, 0.032], [0.8, 0.021], [1, 0.024]], stalk, (520, 40), 8, lambda r: r * r, 4.0, n=20, up=(1.0, 0.0, 0.0))

    def bait(t):
        n = fbm(t.r * 7.0, t.a * 6.0, 0.0, 75, 4)
        vein = creases(t.r * 5.0, t.a * 9.0, 77)
        hood = smooth(0.34, 0.20, t.r + 0.10 * (noise(t.a * 7.0, 0.0, 0.0, 79) - 0.5))
        c = mix(rgb("#dfeee6"), rgb("#8fb5a8"), n)
        c = mix(c, UMBER, 0.75 * vein)
        c = mix(c, BLACK, 0.95 * hood)
        glow = (1.0 - hood) * (0.16 + 0.42 * n ** 1.5) * (1.0 - 0.75 * vein)
        return Skin(c, 0.003 * n + 0.003 * hood, rough=0.18, thin=0.6 * (1.0 - hood), silver=glow)
    x, d, h = LURE[-1]
    pipe(f, "bait", [(0, d + 0.035, h + 0.012), (0, d - 0.045, h - 0.045), (0, d - 0.090, h - 0.150), (0, d - 0.075, h - 0.255)], [[0, 0.020], [0.18, 0.066], [0.45, 0.098], [0.72, 0.083], [0.92, 0.040], [1, 0.006]], bait, (200, 170), 12, lambda r: 1.0, 4.0, n=12, up=(1.0, 0.0, 0.0))

    def thread(t):
        glow = smooth(0.80, 0.90, t.r) * smooth(1.0, 0.97, t.r)
        c = mix(UMBER * 1.3, LAMP, smooth(0.70, 0.90, t.r))
        return Skin(c, 0.0, rough=0.3, thin=0.5, silver=0.55 * glow)
    for i, (x, dd, hh, r) in enumerate(((0.045, -0.070, -0.62, 0.0070), (-0.055, -0.010, -0.52, 0.0065), (0.090, 0.060, -0.40, 0.0060), (-0.030, 0.085, -0.70, 0.0065), (0.010, -0.140, -0.46, 0.0060))):
        base = (x * 0.55, d - 0.082 + dd * 0.35, h - 0.215)
        pipe(f, "thread%d" % i, [base, (x * 0.9, base[1] + dd * 0.4, h + hh * 0.60), (x * 1.5, base[1] + dd, h + hh * 0.86), (x * 1.2, base[1] + dd * 1.9 + 0.04, h + hh)],
             [[0, r * 1.3], [0.75, r * 0.7], [0.86, r * 2.1], [0.96, r * 1.7], [1, r * 0.2]], thread, (90, 10), 5, lambda q: 1.0 + 0.25 * q, 4.0, n=11, up=(1.0, 0.0, 0.0))


# ---------------------------------------------------------------- the fins ---

def rag(t, n, web, ray, seed, bare=0.55, whip=0.10, thin=0.30, bright=0.0, foot=0.10):
    """A torn fin: long bare rays joined by what is left of the web. bare: where the web ends
    (0..1 along the rays), whip: how thin the ends of the rays are."""
    line, dist = ray_lines(t.q, t.r, n, split=2.0, thick=0.13)
    f = t.q * n
    i = np.round(f)
    rnd = lambda k: np.modf(np.abs(np.sin(i * 12.9898 + k * 7.13 + seed) * 43758.5453))[0]
    cell = np.floor(f)
    rip = np.modf(np.abs(np.sin(cell * 78.233 + seed) * 43758.5453))[0]
    k = 2.0 * np.abs(f - cell - 0.5)
    edge = bare * (0.72 + 0.55 * rip) + 0.16 * k ** 2.2 - 0.10 * noise(f * 3.0, t.r * 6.0, 0.0, seed)
    web_on = smooth(edge + 0.02, edge - 0.02, t.r)
    hole = smooth(0.80, 0.84, noise(f * 1.9, t.r * 11.0, 0.0, seed + 3)) * smooth(0.18, 0.35, t.r)
    # each ray narrows on its way out, and ends where it will
    half = whip * (1.15 - 0.95 * t.r)
    ray_on = smooth(half * 1.25, half * 0.75, dist) * smooth(1.0, 0.985, t.r / (0.80 + 0.20 * rnd(1.0)))
    c = mix(np.broadcast_to(web, t.q.shape + (3,)), np.broadcast_to(ray, t.q.shape + (3,)), np.maximum(line, ray_on * smooth(edge - 0.1, edge + 0.05, t.r)))
    c = c * (0.72 + 0.55 * fbm(f * 0.8, t.r * 9.0, 0.0, seed + 5, 4))[..., None]
    c = mix(c, UMBER, 0.85 * smooth(foot * 1.6, foot * 0.3, t.r))
    alpha = np.maximum(web_on * (1.0 - hole), ray_on)
    tip = np.exp(-((t.r / (0.80 + 0.20 * rnd(1.0)) - 0.945) / 0.022) ** 2) * ray_on * (rnd(5.0) > 0.35)
    return Skin(mix(c, LAMP, 0.8 * tip * (bright > 0.0)), 0.010 * line, alpha=alpha, thin=thin * (1.0 - 0.7 * line) * smooth(foot * 0.5, foot * 2.0, t.r), rough=0.42, silver=bright * tip)


def fins(f):
    web, ray = mix(BLACK, rgb("#3a2023"), 0.55), mix(UMBER, BRONZE, 0.75)
    f.back_fin("dorsal", 5.3, 12.55, [[0, 0.10, 0.10], [0.12, 0.30, 0.34], [0.35, 0.42, 0.50], [0.62, 0.52, 0.66], [0.80, 0.55, 0.78], [0.92, 0.52, 0.62], [1, 0.45, 0.34]],
               lambda t: rag(t, 44, web, ray, 3, bare=0.80, whip=0.105, bright=0.5), (1500, 150), sink=0.05, flutter=1.0, beat=10.0)
    f.back_fin("anal", 8.7, 12.55, [[0, 0.10, 0.12], [0.2, 0.30, 0.42], [0.5, 0.42, 0.60], [0.8, 0.48, 0.66], [1, 0.42, 0.30]],
               lambda t: rag(t, 25, web, ray, 5, bare=0.80, whip=0.105, bright=0.5), (820, 140), below=True, sink=0.05, flutter=1.0, beat=6.0)
    f.fin("caudal", [[0, 13.05, -0.100], [0.5, 13.24, 0.0], [1, 13.05, 0.105]], [[0, 14.30, -1.02], [0.18, 14.12, -0.66], [0.5, 13.86, 0.0], [0.82, 14.16, 0.70], [1, 14.42, 1.12]],
          lambda t: rag(t, 17, web, ray, 7, bare=0.84, whip=0.13, bright=0.6), (420, 300), nr=7, flutter=0.8, beat=2.0, columns=15)
    f.paired_fin("pectoral", 2.22, -0.40, (0.06, -0.20), [[0, 1.55, 0.18], [0.3, 1.75, -0.02], [0.6, 1.45, -0.24], [1, 0.95, -0.55]],
                 lambda t: rag(t, 7, web, ray, 9, bare=0.42, whip=0.13, bright=0.8, foot=0.08), (330, 150), open_=0.62, tilt=0.55, nr=8, cup=0.30, flutter=1.4)
    f.paired_fin("pelvic", 6.9, -0.34, (0.10, -0.07), [[0, 1.15, 0.05], [0.4, 1.40, -0.15], [1, 0.85, -0.40]],
                 lambda t: rag(t, 5, web, ray, 13, bare=0.34, whip=0.12, bright=0.8, foot=0.08), (260, 90), open_=0.50, tilt=0.6, nr=8, cup=0.30, flutter=1.4)


_G = [None, None]


def wraith():
    top = [[0, 0.05], [0.05, 0.155], [0.35, 0.374], [0.9, 0.602], [1.5, 0.744], [2.1, 0.790], [2.7, 0.812], [3.6, 0.790], [5.0, 0.690], [7.0, 0.520], [9.0, 0.360], [11.0, 0.228], [12.4, 0.158], [13.2, 0.128]]
    bottom = [[0, 0.05], [0.05, -0.1], [0.35, -0.33], [0.9, -0.44], [1.5, -0.59], [2.1, -0.640], [2.7, -0.725], [3.6, -0.745], [5.0, -0.655], [7.0, -0.490], [9.0, -0.340], [11.0, -0.215], [12.4, -0.152], [13.2, -0.122]]
    wide = [[0, 0], [0.05, 0.12], [0.35, 0.30], [0.9, 0.42], [1.5, 0.50], [2.1, 0.578], [2.7, 0.560], [3.6, 0.515], [5.0, 0.440], [7.0, 0.330], [9.0, 0.228], [11.0, 0.138], [12.4, 0.082], [13.2, 0.046]]
    f = Fish("wraith", 1.0, top, bottom, wide, mid=[[0, 0.04], [2.1, 0.0], [2.7, 0.01], [5.0, 0.0], [13.2, 0.0]], full=(2.0, 2.05), tex=(2048, 2048), centre=SNOUT)
    angle = np.radians([-90.0, -66.0, -42.0, -24.0, -10.0, 6.0, 27.0, 50.0, 71.0, 90.0])

    def body(d):
        X, H, k = round_section(sections(HEAD, np.minimum(d, 2.4), 0.0), POINTS)
        a = np.interp(k, np.arange(10), angle)
        c, up, dn, w = f.middle(d)[:, None], f.top(d)[:, None], f.bottom(d)[:, None], f.width(d)[:, None]
        e = np.where(a >= 0.0, 2.0 / f.full[0], 2.0 / f.full[1])
        sn, cs = np.abs(np.sin(a)) ** e, np.maximum(np.cos(a), 0.0) ** e
        t = smooth(1.75, 2.40, d)[:, None]
        X, H = X * (1.0 - t) + w * cs * t, H * (1.0 - t) + np.where(a >= 0.0, c + (up - c) * sn, c - (c - dn) * sn) * t
        # the root of the tail closes to an edge inside its fin
        X = X * (1.0 - 0.92 * smooth(12.95, 13.30, d)[:, None])
        # the cover of the gills stands out from the neck behind it
        lid = np.array([[p[1], p[0]] for p in GILL[::-1]])
        edge = np.interp(H, lid[:, 0], lid[:, 1])
        X = X + 0.030 * smooth(edge + 0.02, edge - 0.02, d[:, None]) * smooth(1.45, 1.80, d)[:, None] * smooth(-0.56, -0.40, H) * smooth(0.54, 0.40, H)
        X[:, 0] = X[:, -1] = 0.0
        return X, H, k

    head = np.array([0.0025, 0.010, 0.024, 0.048, 0.085, 0.135, 0.20, 0.28, 0.37, 0.46, 0.55, 0.64, 0.74, 0.85, 0.97, 1.09, 1.21, 1.33, 1.44, 1.54, 1.62, 1.70, 1.77, 1.84, 1.90, 1.96, 2.02, 2.08, 2.16, 2.28, 2.42])
    trunk = np.concatenate([[2.42, 2.60, 2.85, 3.15], np.arange(3.5, 12.9, 0.42), [12.95, 13.12, 13.24, 13.30]])
    # half the girth along the trunk, for the spacing of its lamps
    X, H, _ = body(trunk)
    _G[0], _G[1] = trunk, np.hypot(np.diff(X, axis=1), np.diff(H, axis=1)).sum(axis=1)
    loft(f, "head", head, body, (960, 840), head_skin, lambda d: (head_weight(d), 3.0), tip=f.place(0.0, 0.0, 0.050), after=trunk[1])
    loft(f, "trunk", trunk, body, (2030, 600), trunk_skin, lambda d: (0.0, 0.0), end=f.place(0.0, 13.31, 0.0), before=head[-2])
    jaw = np.array([-0.0575, -0.050, -0.036, -0.012, 0.028, 0.085, 0.16, 0.25, 0.35, 0.46, 0.58, 0.71, 0.85, 1.00, 1.15, 1.30, 1.44, 1.57, 1.70, 1.83, 1.95])
    loft(f, "jaw", jaw, lambda d: round_section(sections(JAW, d, JAW_TIP), 27), (700, 470), jaw_skin, lambda d: (1.0, 3.0), tip=f.place(0.0, JAW_TIP, -0.085), end=f.place(0.0, 2.02, -0.52))
    teeth(f)
    corner(f)
    eyes(f)
    lure(f)
    fins(f)
    f.save()
    print("  wraith: hinge of the jaw at (0, %.3f, %.3f), lure at (0, %.3f, %.3f) in Godot" % (HINGE[1], HINGE[0] - SNOUT, LURE[-1][2] - 0.13, LURE[-1][1] - 0.085 - SNOUT))


SPECIES = {"wraith": wraith}
