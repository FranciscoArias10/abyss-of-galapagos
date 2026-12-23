"""The shellfish of make_fauna.py, what the diver gathers to eat: the Galápagos slipper lobster
(Scyllarides astori), the green sea urchin (Lytechinus semituberculatus) and the pearl oyster
(Pinctada mazatlanica), and the first two as he holds them, open, to eat them. They stand on
z = 0 and the lobster's head looks toward +Y. UV2.x moves the soft parts (antennules, spines) with the flutter of fauna.gdshader.
"""
import math

import numpy as np

from fauna_common import (Model, Patch, Skin, cells, curve, fbm, grid_normals, mix, noise, path, rgb, smooth, unit)
from fauna_iguana import again, rounded

TAU = math.tau
WINE, RED, RUST = rgb("#45191f"), rgb("#7f3036"), rgb("#9c4a30")
OCHRE, CREAM, PURPLE, SILT = rgb("#cf9553"), rgb("#e6c794"), rgb("#7c3a78"), rgb("#93886f")
UP = np.array([0.0, 0.0, 1.0])


class Shell:
    """What fauna_iguana's helpers ask for: something with a model."""

    def __init__(self, name, tex):
        self.model = Model(name, tex)


def grid(rows, cols):
    return np.meshgrid(np.asarray(rows, float), np.asarray(cols, float), indexing="ij")


def across(P):
    """Metres along each row of P, from its middle column."""
    run = np.concatenate([np.zeros((len(P), 1)), np.cumsum(np.linalg.norm(np.diff(P, axis=1), axis=2), axis=1)], axis=1)
    return run - run[:, run.shape[1] // 2:run.shape[1] // 2 + 1]


# ------------------------------------------------------------- slipper lobster ---

def armour(x, y, seed, dark=0.0, size=0.0022, pale=0.0):
    """The granules that cover a slipper lobster, wine red in a net of ochre: colour and relief.
    dark: where they close up and darken, pale: where the net is wide."""
    drift = fbm(x / 0.010, y / 0.010, 0.0, seed, 2) - 0.5
    f1, f2, who, _, _ = cells(x / size + drift, y / size - drift, seed, 0.80)
    dome = np.clip(1.0 - (f1 / 0.66) ** 2, 0.0, 1.0)
    grain = smooth(0.03, 0.20, f2 - f1)
    big = fbm(x / 0.024, y / 0.024, 0.0, seed + 3, 4)
    fine = fbm(x / 0.0045, y / 0.0045, 0.0, seed + 7, 3)
    shade = np.clip(0.42 + dark + (big - 0.5) * 1.5, 0.0, 1.0)
    skin = mix(mix(RUST, RED, smooth(0.0, 0.45, shade)), WINE, smooth(0.40, 1.0, shade)) * (0.80 + 0.40 * who)[..., None]
    net = mix(OCHRE, CREAM, np.clip(fine * 1.5 - 0.4 + pale, 0.0, 1.0))
    wide = np.clip(0.75 - 0.75 * shade + 0.9 * (fine - 0.5) + pale, 0.05, 1.0)
    c = mix(net, skin, 1.0 - (1.0 - grain) * wide)
    # a few of the granules are bare and pale, as if rubbed
    c = mix(c, net, 0.75 * smooth(0.90, 0.95, who + 0.12 * (0.5 - shade)) * smooth(0.55, 0.30, f1))
    dust = smooth(0.55, 0.78, fbm(x / 0.017, y / 0.017, 0.0, seed + 11, 4)) * (1.0 - dome)
    c = mix(c, SILT, 0.45 * dust)
    return c, 0.00050 * dome ** 0.8 + 0.0002 * (fine - 0.5)


def carapace(f):
    y0, y1 = 0.100, -0.027
    s = np.concatenate([[-0.02, -0.012, 0.0], np.linspace(0.02, 0.985, 25), [1.0, 1.0]])
    t = np.linspace(-1.0, 1.0, 25)
    sat = np.clip(s, 0.0, 1.0)
    wide = curve([[0, 0.0415], [0.05, 0.0455], [0.20, 0.0485], [0.36, 0.0522], [0.41, 0.0508], [0.48, 0.0538], [0.70, 0.0585], [0.86, 0.0574], [0.95, 0.0540], [1.0, 0.0510]], sat)
    high = curve([[0, 0.0265], [0.08, 0.0330], [0.28, 0.0430], [0.50, 0.0490], [0.75, 0.0485], [0.92, 0.0440], [1.0, 0.0400]], sat)
    S, T = grid(sat, t)
    W, H = wide[:, None], high[:, None]
    edge = 0.43 * H
    a = T * math.radians(118.0)
    sn, cs = np.sign(np.sin(a)) * np.abs(np.sin(a)) ** 0.74, np.sign(np.cos(a)) * np.abs(np.cos(a)) ** 0.82
    low = np.clip(-cs / math.cos(math.radians(62.0)) ** 0.82, 0.0, 1.0)
    x = W * sn * (1.0 - 0.16 * low)
    z = np.where(cs > 0.0, edge + (H - edge) * cs, edge - (edge - 0.003) * low)
    q = x / W
    back = smooth(-0.1, 0.35, cs)
    humps = sum(np.exp(-((S - at) / 0.055) ** 2) * k for at, k in ((0.13, 1.0), (0.31, 0.9), (0.60, 1.2), (0.80, 0.8)))
    z = z + back * 0.0042 * np.exp(-(x / 0.0080) ** 2) * (0.35 + 0.65 * humps) * smooth(0.0, 0.08, S)
    z = z + back * 0.0036 * np.exp(-((np.abs(q) - 0.60) / 0.13) ** 2) * smooth(0.40, 0.60, S)          # over the gills
    z = z + back * 0.0034 * np.exp(-((np.abs(q) - 0.66) / 0.12) ** 2) * smooth(0.36, 0.06, S)          # to the eyes
    neck = 0.57 - 0.16 * np.abs(q) ** 1.2
    z = z - back * 0.0040 * np.exp(-((S - neck) / 0.028) ** 2) * smooth(0.05, 0.30, np.abs(q))          # the cervical groove
    z = z - back * 0.0022 * np.exp(-((S - 0.935) / 0.018) ** 2)
    y = y0 + (y1 - y0) * S + 0.0050 * (1.0 - smooth(0.0, 0.25, S)) * (np.exp(-(q / 0.16) ** 2) + 0.8 * np.exp(-((np.abs(q) - 0.88) / 0.10) ** 2) - 0.5)
    # its front turns down behind the feelers, and its back edge has a thickness
    for k, (down, inward) in enumerate(((0.12, 0.010), (0.55, 0.005))):
        z[k], y[k] = 0.003 + (z[k] - 0.003) * down, y[k] - inward
    z[-1], x[-1], y[-1] = z[-1] * 0.90, x[-1] * 0.965, y[-1] + 0.001
    P = np.stack([x, y, z], axis=-1)
    f.model.sheet(Patch("carapace", P, (470, 500), u=np.linspace(0, 1, len(s)), N=grid_normals(P), s=S, q=q, g=across(P), up=cs), carapace_skin)


def carapace_skin(t):
    mid = np.exp(-(t.q / 0.42) ** 2) * smooth(0.02, 0.15, t.s) * smooth(1.0, 0.85, t.s)
    c, h = armour(t.g, t.P[..., 1], 11, 0.50 * mid - 0.16 * smooth(0.55, 0.95, np.abs(t.q)))
    neck = 0.57 - 0.16 * np.abs(t.q) ** 1.2
    groove = np.exp(-((t.s - neck) / 0.018) ** 2) * smooth(0.10, 0.35, np.abs(t.q)) + np.exp(-((t.s - 0.935) / 0.012) ** 2)
    c = c * (1.0 - 0.45 * np.clip(groove, 0.0, 1.0))[..., None]
    # the bare smooth patches of the living animal, lilac grey
    bare = sum(np.exp(-(((t.s - a) / 0.050) ** 2 + ((np.abs(t.q) - b) / 0.10) ** 2) * 1.6) for a, b in ((0.20, 0.34), (0.70, 0.40)))
    bare = smooth(0.50, 0.75, bare + 0.5 * (fbm(t.g / 0.008, t.P[..., 1] / 0.008, 0.0, 5, 3) - 0.5))
    c = mix(c, rgb("#b79a94"), 0.55 * bare)
    rim = smooth(0.965, 1.0, t.s)
    c = mix(c, OCHRE * 0.9, 0.6 * rim)
    under = smooth(-0.05, -0.6, t.up)
    c = mix(c, CREAM * 0.72, 0.6 * under)
    return Skin(c, h * (1.0 - 0.8 * bare) * (1.0 - rim), rough=0.62 - 0.12 * bare)


#          along the tail (0 its first ring .. 1 the fan): half its width, its height
TAIL = [[0.0, 0.0480, 0.0375], [0.30, 0.0462, 0.0350], [0.60, 0.0385, 0.0290], [0.85, 0.0295, 0.0215], [1.0, 0.0250, 0.0165]]
RINGS = 6


def tail_grid(y0, y1, steps=(0.02, 0.22, 0.60, 0.93, 1.0), spread=112.0, cols=19):
    """The six rings of the tail, each lapping over the next one: points, normals and where on
    its ring each one is (0 front .. 1 its hind edge)."""
    ring = np.repeat(np.arange(RINGS), len(steps)).astype(float)
    local = np.tile(np.asarray(steps, float), RINGS)
    u = (ring + local) / RINGS
    wide, high = curve(TAIL, u).T
    L, T = grid(local, np.linspace(-1.0, 1.0, cols))
    a = T * math.radians(spread)
    sn, cs = np.sign(np.sin(a)) * np.abs(np.sin(a)) ** 0.86, np.cos(a)
    W, H = wide[:, None], high[:, None]
    side = smooth(0.55, 1.0, np.abs(T))
    x = W * sn * (0.955 + 0.055 * L + 0.075 * side * smooth(0.2, 0.95, L))
    edge = 0.34 * H
    z = np.where(cs > 0.0, edge + (H - edge) * cs, edge + edge * 0.9 * cs / math.sin(math.radians(spread - 90.0)))
    z = np.maximum(z, 0.002) + 0.0026 * (L - 0.35) * smooth(-0.4, 0.2, cs)
    y = y0 + (y1 - y0) * u[:, None] - 0.0065 * side * L          # the side of each ring ends in a tooth that looks back
    P = np.stack([x, y, z], axis=-1)
    return P, ring[:, None] + np.zeros_like(T), L, T, cs


def tail_skin(t):
    y = t.P[..., 1]
    c, h = armour(t.g, y, 23, 0.10 - 0.25 * smooth(0.5, 1.0, np.abs(t.t)), size=0.0021)
    front = smooth(0.24, 0.12, t.l)                  # what slides under the ring before it: smooth
    c = mix(c, mix(RED, OCHRE, noise(t.g / 0.004, y / 0.004, 0.0, 9)), 0.65 * front)
    fold = np.exp(-((t.l - 0.30) / 0.045) ** 2)
    c = c * (1.0 - 0.50 * fold)[..., None]
    hem = smooth(0.90, 0.97, t.l)
    c = mix(c, CREAM * 0.92, 0.55 * hem)
    # the first ring, that shows when it bends its tail: two red spots and a crowd of small ones
    first = smooth(0.6, 0.4, t.k)
    f1, _, who, _, _ = cells(t.g / 0.0052, y / 0.0052, 31, 0.8)
    blot = np.maximum(smooth(0.46, 0.30, f1 + 0.25 * (who - 0.5)), smooth(0.022, 0.012, np.abs(t.g)) * smooth(0.25, 0.60, noise(t.g / 0.004, y / 0.004, 0.0, 33)))
    big = smooth(1.15, 0.85, np.hypot((np.abs(t.g) - 0.032) / 0.0085, (t.l - 0.55) / 0.42))
    c = mix(c, mix(rgb("#dba25c"), rgb("#8f1712"), np.maximum(blot, big)), first * smooth(0.02, 0.10, t.l) * smooth(0.98, 0.90, t.l))
    under = smooth(-0.02, -0.30, t.up)
    c = mix(c, CREAM * 0.75, 0.5 * under)
    return Skin(c, h * (1.0 - front) * (1.0 - 0.7 * first) * (1.0 - hem), rough=mix(0.60, 0.34, np.maximum(front, first)))


def fan(f):
    """The telson and two blades on each side of it, hard at the root and soft beyond."""
    kinds = []
    #            x      y      turn  length  half width: root, end   height
    for k, (bx, by, turn, long, w0, w1, z0) in enumerate(((0.0, -0.108, 0.0, 0.040, 0.0150, 0.0185, 0.0125), (0.0135, -0.108, 25.0, 0.041, 0.0085, 0.0165, 0.0095), (0.0185, -0.106, 53.0, 0.042, 0.0085, 0.0175, 0.0065))):
        R, Q = grid(np.linspace(0.0, 1.0, 8), np.linspace(-1.0, 1.0, 9))
        a = math.radians(turn)
        d, e = np.array([math.sin(a), -math.cos(a), 0.0]), np.array([math.cos(a), math.sin(a), 0.0])
        w = w0 + (w1 - w0) * smooth(0.0, 0.75, R)
        go = long * R * (1.0 - 0.20 * np.abs(Q) ** 2.4 * R)
        P = np.array([bx, by, z0]) + d * go[..., None] + e * (w * Q)[..., None] + UP * (0.0030 * (1.0 - Q ** 2) * (1.0 - 0.5 * R) - 0.0070 * R ** 1.5)[..., None]
        N = grid_normals(P)
        N = N * np.where(N[..., 2:] < 0.0, -1.0, 1.0)
        p = Patch("fan%d" % k, P, (120, 110), N=N, r=R, q=Q, g=w * Q, own=np.full_like(R, float(k)))
        kinds.append(p)
        again(f, p, fan_skin, P, N, mirror=k > 0)


def fan_skin(t):
    c, h = armour(t.g, t.r * 0.040, 41 + int(t.own[0, 0]), 0.0, size=0.0021)
    soft = smooth(0.42, 0.52, t.r + 0.06 * np.abs(t.q))
    ribs = 0.5 + 0.5 * np.cos(t.q * (26.0 + 10.0 * t.r))
    blade = mix(rgb("#a4582f"), rgb("#6e2a26"), smooth(0.62, 0.86, t.r) * smooth(0.97, 0.90, t.r)) * (0.82 + 0.30 * ribs)[..., None]
    blade = mix(blade, CREAM, 0.7 * smooth(0.93, 0.985, t.r))
    c = mix(c, blade, soft)
    keel = np.exp(-(t.q / 0.10) ** 2) * (1.0 - soft)
    return Skin(c * (1.0 + 0.2 * keel)[..., None], h * (1.0 - soft) + 0.00025 * ribs * soft + 0.0008 * keel, thin=0.35 * soft, rough=0.55)


def feelers(f):
    """The flat antennae: on each side a broad toothed plate and, before it, a round one."""
    #        centre (x, y, z)            looks to   along  aside   teeth  how deep they are
    for k, (c, turn, along, aside, teeth, deep) in enumerate((((0.0335, 0.1090, 0.0135), 38.0, 0.0205, 0.0185, 11, 0.055), ((0.0290, 0.1330, 0.0105), 12.0, 0.0180, 0.0215, 21, 0.030))):
        R, A = grid([0.0, 0.35, 0.65, 0.86, 1.0, 1.02], np.linspace(0.0, 1.0, 31))
        a = math.radians(turn)
        d, e = np.array([math.sin(a), math.cos(a), 0.0]), np.array([math.cos(a), -math.sin(a), 0.0])
        ca, sa = np.cos(A * TAU), np.sin(A * TAU)
        bite = np.abs(np.sin(A * TAU * teeth * 0.5)) ** 0.7
        r = np.minimum(R, 1.0) * (1.0 + smooth(0.70, 1.0, R) * deep * (bite - 0.6) * smooth(-0.6, 0.1, ca))
        lift = 0.0040 * (1.0 - np.minimum(R, 1.0) ** 2) - 0.0050 * r * ca - np.where(R > 1.0, 0.0017, 0.0)
        P = np.array(c) + d * (along * r * ca)[..., None] + e * (aside * r * sa)[..., None] + UP * lift[..., None]
        N = grid_normals(P)
        N[0] = unit(N[1].mean(axis=0))
        N = N * np.where(np.sum(N[1:4, :, 2]) < 0.0, -1.0, 1.0)
        p = Patch("plate%d" % k, P, (112, 330), N=N, r=np.minimum(R, 1.0), a=A, px=P[..., 0], py=P[..., 1], ahead=ca)
        again(f, p, plate_skin, P, N)


def plate_skin(t):
    c, h = armour(t.px, t.py, 57, 0.08 * (1.0 - t.r), size=0.0019, pale=0.10)
    rim = smooth(0.80, 0.95, t.r + 0.05 * (noise(t.a * 40.0, t.r * 3.0, 0.0, 8) - 0.5)) * smooth(-0.75, -0.1, t.ahead)
    c = mix(c, mix(PURPLE, rgb("#a65f96"), noise(t.px / 0.0016, t.py / 0.0016, 0.0, 12)), 0.85 * rim)
    c = mix(c, CREAM, 0.35 * smooth(0.985, 0.998, t.r) * smooth(-0.75, -0.1, t.ahead) * (0.5 + 0.5 * np.cos(t.a * TAU * 60.0)))
    return Skin(c, h * (1.0 - 0.6 * rim), rough=0.58)


def limbs(f):
    """Its walking legs, the forked antennules and the eyes in their sockets."""
    legs = [
        [[0.030, 0.082, 0.014, 0.0058], [0.056, 0.098, 0.024, 0.0050], [0.071, 0.116, 0.013, 0.0042], [0.079, 0.128, 0.0015, 0.0011]],
        [[0.036, 0.058, 0.014, 0.0060], [0.069, 0.069, 0.027, 0.0052], [0.087, 0.080, 0.013, 0.0043], [0.095, 0.088, 0.0015, 0.0011]],
        [[0.038, 0.030, 0.014, 0.0058], [0.074, 0.031, 0.027, 0.0050], [0.092, 0.029, 0.012, 0.0041], [0.100, 0.028, 0.0015, 0.0010]],
        [[0.036, 0.004, 0.014, 0.0055], [0.069, -0.009, 0.025, 0.0048], [0.086, -0.022, 0.012, 0.0040], [0.093, -0.030, 0.0015, 0.0010]],
    ]
    patch = None
    for k, rows in enumerate(legs):
        rows = np.asarray(rows)
        pts = path(rows[:, :3], 13)
        r = np.linspace(0.0, 1.0, 13)
        fine = path(rows[:, :3], 200)
        at = [np.argmin(np.linalg.norm(fine - p, axis=1)) / 199.0 for p in rows[:, :3]]
        thick = np.interp(r, at, rows[:, 3]) * (1.0 + 0.16 * sum(np.exp(-((r - a) / 0.045) ** 2) for a in at[1:3]))
        P, N, R, A = rounded(pts, thick, thick * 1.12, np.tile(UP, (13, 1)), 7)
        if patch is None:
            patch = Patch("leg", P, (230, 70), N=N, r=R, a=A)
        again(f, patch, leg_skin, P, N)
    horn = None
    for tip, sway in (((0.0165, 0.143, 0.0300), 0.8), ((0.0070, 0.150, 0.0240), 1.0)):
        pts = path([[0.0045, 0.096, 0.017], [0.0060, 0.113, 0.0205], [0.0085, 0.126, 0.0245], tip], 9)
        r = np.linspace(0.0, 1.0, 9)
        thick = np.interp(r, [0.0, 0.62, 0.70, 1.0], [0.0021, 0.0016, 0.0010, 0.0004])
        P, N, R, A = rounded(pts, thick, thick, np.tile(UP, (9, 1)), 5)
        if horn is None:
            horn = Patch("antennule", P, (90, 26), N=N, r=R, a=A)
        again(f, horn, horn_skin, P, N, sway=smooth(0.4, 1.0, R) * sway, limb=0.25 * sway)
    R, A = grid(np.linspace(0.0, 1.0, 6), np.linspace(0.0, 1.0, 11))
    th = R * math.radians(105.0)
    out = np.stack([np.sin(th) * np.cos(A * TAU), np.sin(th) * np.sin(A * TAU), np.cos(th)], axis=-1)
    look = unit(np.array([0.35, 0.55, 0.75]))
    e1 = unit(np.cross(UP, look))
    N = out[..., :1] * e1 + out[..., 1:2] * np.cross(look, e1) + out[..., 2:] * look
    P = np.array([0.0315, 0.0945, 0.0300]) + 0.0042 * N
    again(f, Patch("eye", P, (40, 40), N=N, r=R, a=A), lambda t: Skin(mix(rgb("#1a0d1c"), rgb("#6d3f74"), smooth(0.55, 0.95, t.r)), 0.0, rough=0.12), P, N)


def leg_skin(t):
    x, y = t.r * 0.085, t.a * 0.030
    c, h = armour(x, y, 71, 0.05, size=0.0020)
    c = mix(c, PURPLE * 0.9, 0.35 * smooth(0.3, 0.8, t.r))
    for at, k in ((0.40, 0.8), (0.76, 0.9), (0.90, 0.7)):
        c = mix(c, OCHRE, k * np.exp(-((t.r - at) / 0.022) ** 2))
    c = mix(c, rgb("#e2b056"), smooth(0.84, 0.88, t.r))
    c = mix(c, rgb("#2b1510"), smooth(0.93, 0.97, t.r))
    return Skin(c, h * smooth(0.9, 0.8, t.r), rough=0.5)


def horn_skin(t):
    c = mix(rgb("#7d4f6c"), rgb("#4d2850"), t.r)
    return Skin(mix(c, OCHRE, 0.7 * np.exp(-((t.r - 0.66) / 0.05) ** 2)), 0.0, rough=0.4)


def slipper_lobster():
    """Galápagos slipper lobster, 30 cm: a vaulted shell rough with granules, wine red in a net
    of ochre, no claws, antennae turned into broad plates with a purple edge."""
    f = Shell("slipper_lobster", (1024, 1024))
    carapace(f)
    P, K, L, T, up = tail_grid(-0.020, -0.112)
    # each ring is shaded by itself: its hind edge stands over the next one
    N = np.concatenate([grid_normals(P[k:k + 5]) for k in range(0, len(P), 5)])
    f.model.sheet(Patch("tail", P, (400, 400), N=N, k=K, l=L, t=T, up=up, g=across(P)), tail_skin)
    fan(f)
    feelers(f)
    limbs(f)
    f.model.save()


# ----------------------------------------------------------------- green urchin ---

HALF, TALL, WAIST = 0.031, 0.034, 0.013         # half its width, its height and how high it is widest
#         degrees from the top: half the width of the bare bands (of a fifth of a turn)
BANDS = [[0, 0.02], [9, 0.04], [18, 0.11], [34, 0.165], [50, 0.165], [66, 0.12], [82, 0.07], [100, 0.05], [120, 0.04]]


def test_point(th, ph):
    """A point of the shell of the urchin: th from its top, ph round it, in radians."""
    c, s = np.cos(th), np.sin(th)
    r = HALF * np.abs(s) ** 0.92
    z = np.where(c >= 0.0, WAIST + (TALL - WAIST) * np.abs(c) ** 1.12, WAIST + (WAIST - 0.001) * 1.9 * c)
    return np.stack([r * np.cos(ph), r * np.sin(ph), np.maximum(z, 0.001)], axis=-1)


def sector(ph):
    """-0.5..0.5 across each fifth of the urchin: 0 the middle of a bare band."""
    return np.mod(ph / TAU * 5.0, 1.0) - 0.5


def test_skin(t):
    deg = np.degrees(t.th)
    k = np.abs(sector(t.ph))
    x, y = t.th * HALF, sector(t.ph) * TAU / 5.0 * HALF * np.maximum(np.sin(t.th), 0.15)
    band = curve(BANDS, deg)
    fine = fbm(np.cos(t.ph) * 9.0, np.sin(t.ph) * 9.0, t.th * 9.0, 3, 3)
    bare = smooth(band + 0.030, band - 0.015, k + 0.06 * (fine - 0.5))
    violet = mix(rgb("#5f5b78"), rgb("#7f7888"), fine)
    f1, _, who, _, _ = cells(x / 0.00125, y / 0.00125, 5, 0.45)
    dots = smooth(0.34, 0.20, f1)
    violet = mix(violet, rgb("#2c2a4c"), 0.85 * dots)
    streak = mix(rgb("#8a3118"), rgb("#5c1f12"), fine)
    green = mix(rgb("#6c7431"), rgb("#8b9242"), fine)
    c = mix(streak, green, smooth(48.0, 78.0, deg + 16.0 * (fine - 0.5)))
    c = mix(c, rgb("#d9c7a4"), 0.85 * smooth(0.430, 0.468, k) * smooth(78.0, 52.0, deg))       # the pale seam between the streaks
    c = mix(c, violet, bare)
    f1, _, who, _, _ = cells(x / 0.0013 + 3.0, t.ph / TAU * 150.0, 8, 0.7)
    c = mix(c, mix(rgb("#e3cdbd"), rgb("#c9a1a4"), who), smooth(15.0, 11.0, deg + 5.0 * (fine - 0.5)))
    return Skin(c, 0.00025 * dots * bare + 0.0003 * smooth(0.5, 0.2, f1) * (1.0 - bare), rough=0.55)


def prick(foot, d, long, thick):
    """A spine in metres, three-sided, shaded as if it were round."""
    e1 = unit(np.cross(d, UP if abs(d[2]) < 0.9 else np.array([1.0, 0.0, 0.0])))
    e2 = np.cross(d, e1)
    R, A = grid([0.0, 1.0], np.linspace(0.0, 1.0, 4))
    out = np.cos(A * TAU)[..., None] * e1 + np.sin(A * TAU)[..., None] * e2
    P = foot + d * (long * R)[..., None] + out * (thick * (1.0 - 0.80 * R))[..., None]
    return P, unit(out + d * 0.12), R, A


def spine_skin(own):
    base, body, tip = ((rgb("#6f7a2c"), rgb("#a4b244"), rgb("#dfe3a6")), (rgb("#7d8a34"), rgb("#bcc75a"), rgb("#eef0c4")),
                       (rgb("#5f6a2a"), rgb("#8fa03c"), rgb("#cfd58e")), (rgb("#6b2a16"), rgb("#8b6a2c"), rgb("#c9cc7c")))[own]

    def paint(t):
        c = mix(mix(base, body, smooth(0.0, 0.40, t.r)), tip, smooth(0.62, 1.0, t.r))
        lines = 0.5 + 0.5 * np.cos(t.a * TAU * 6.0)
        return Skin(c * (0.86 + 0.22 * lines)[..., None], 0.0, thin=0.30 * smooth(0.2, 1.0, t.r), rough=0.5)
    return paint


def bristle(f, first, last, seed, dense=1.0, long=1.0):
    """The spines, in rings from `first` to `last` degrees from the top; none on the bare bands."""
    rng = np.random.default_rng(seed)
    kinds, skins = [None] * 4, [spine_skin(k) for k in range(4)]
    deg = first
    while deg <= last:
        th = math.radians(deg)
        count = max(int(46 * math.sin(th) ** 0.9 * dense), 8)
        turn = rng.uniform(0.0, TAU)
        for i in range(count):
            ph = turn + (i + rng.uniform(-0.28, 0.28)) * TAU / count
            k = abs(float(sector(np.array(ph))))
            if deg < 74.0 and k < float(curve(BANDS, np.array(float(deg)))) + 0.02:
                continue
            foot = test_point(np.array(th), np.array(ph))
            n = unit(np.array([math.cos(ph) * math.sin(th), math.sin(ph) * math.sin(th), 1.25 * math.cos(th)]))
            d = unit(n + np.array([math.cos(ph), math.sin(ph), 0.0]) * 0.20 + rng.normal(0.0, 0.085, 3))
            L = float(curve([[15, 0.0065], [35, 0.0110], [60, 0.0158], [90, 0.0178], [108, 0.0150], [125, 0.0110]], np.array(float(deg)))) * rng.uniform(0.84, 1.12) * long
            if foot[2] + d[2] * L < 0.0012:            # the lowest ones rest their tips on the rock
                d = unit(np.array([d[0], d[1], (0.0012 - foot[2]) / L * math.hypot(d[0], d[1])]))
            own = 3 if deg < 50.0 and rng.uniform() < 0.62 else rng.choice(3, p=[0.45, 0.30, 0.25])
            P, N, R, A = prick(foot - d * 0.0010, d, L + 0.0010, 0.00135 * rng.uniform(0.85, 1.1))
            if kinds[own] is None:
                kinds[own] = Patch("spine%d" % own, P, (64, 18), N=N, r=R, a=A)
            again(f, kinds[own], skins[own], P, N, sway=R, limb=rng.uniform(0.0, 0.95), mirror=False)
        deg += 7.2 / math.sqrt(dense)


def green_urchin():
    """Green sea urchin, a shell of 6 cm: five bare violet bands dotted with blue between rusty
    streaks, under short crowded spines the green of a lime."""
    f = Shell("green_urchin", (512, 512))
    th, ph = grid(np.radians(np.linspace(0.0, 124.0, 13)), np.linspace(0.0, TAU, 31))
    P = test_point(th, ph)
    N = unit(np.stack([np.cos(ph) * np.sin(th), np.sin(ph) * np.sin(th), 1.25 * np.cos(th)], axis=-1))
    f.model.sheet(Patch("test", P, (200, 440), N=N, th=th, ph=ph), test_skin)
    bristle(f, 17.0, 118.0, 4)
    f.model.save()


# ------------------------------------------------------------------ pearl oyster ---

#          degrees round the hinge: how far the edge of the shell is from its umbo
OUTLINE = [[0, 0.050], [12, 0.066], [25, 0.085], [45, 0.110], [70, 0.134], [95, 0.145], [120, 0.130], [140, 0.108], [155, 0.086], [168, 0.061], [180, 0.042]]
VAULT = [[0, 0.60], [0.15, 0.86], [0.35, 1.0], [0.60, 0.84], [0.82, 0.45], [0.93, 0.20], [1.0, 0.07]]
LEAN = math.radians(48.0)          # how steeply it stands out of the rock
GAPE = math.radians(3.3)           # how open each valve is


def valve(s, ph, side, inside=0.0):
    """A point of a valve (side +1 the upper one, -1 the one next to the rock), as it stands on
    the rock: s from the umbo to the edge, ph round the hinge, inside: metres under its skin."""
    r = s * curve(OUTLINE, np.degrees(ph))
    full = 0.019 * (0.10 + 0.90 * np.abs(np.sin(ph)) ** 0.6)
    w = mix(np.full(np.shape(r), 0.0100), full * curve(VAULT, s), smooth(0.0, 0.25, s)) - inside
    x, v = r * np.cos(ph), r * np.sin(ph)
    v, w = v * math.cos(GAPE) - w * math.sin(GAPE), v * math.sin(GAPE) + w * math.cos(GAPE)
    w = w * side
    return np.stack([x, v * math.cos(LEAN) - w * math.sin(LEAN), v * math.sin(LEAN) + w * math.cos(LEAN) - 0.003], axis=-1)


def outwards(P, side):
    N = grid_normals(P)
    over = np.array([0.0, -math.sin(LEAN), math.cos(LEAN)]) * side
    return N * (-1.0 if np.sum(N @ over) < 0.0 else 1.0)


def valve_skin(t):
    """Olive horn with pale rays, scaly rings of growth, and all that has settled on it."""
    deg = np.degrees(t.ph)
    big, fine = fbm(t.x / 0.030, t.y / 0.030, 0.0, 31, 4), fbm(t.x / 0.0045, t.y / 0.0045, 0.0, 33, 3)
    q = t.s ** 0.85 * 17.0 + 2.0 * (fbm(deg / 11.0, t.s * 5.0, 0.0, 35, 5) - 0.5)
    p = np.mod(q, 1.0)
    dirt = fbm(t.x / 0.011, t.y / 0.011, 0.0, 36, 4)
    c = mix(rgb("#454028"), rgb("#7d744e"), np.clip(0.5 + 1.5 * (big - 0.5) + 0.9 * (fine - 0.5), 0.0, 1.0))
    c = mix(c, rgb("#5d4630"), 0.6 * smooth(0.50, 0.68, dirt))
    ray = smooth(0.35, 0.95, np.cos(t.ph * 13.0 + 1.6 * (big - 0.5)))
    c = mix(c, rgb("#b3a980"), 0.50 * ray * smooth(0.10, 0.35, t.s) * (0.4 + 0.9 * fine))
    c = mix(c, rgb("#c9c19c"), 0.60 * smooth(0.55, 0.95, p) * smooth(0.35, 0.75, fine))
    step = np.exp(-(np.minimum(p, 1.0 - p) / 0.13) ** 2)
    c = c * (1.0 - 0.55 * step * (p < 0.5) * smooth(0.25, 0.65, dirt))[..., None]
    # worn white about the umbo, then pink crust, turf and the white tubes of tiny worms
    c = mix(c, rgb("#cfc9b8"), 0.75 * smooth(0.20, 0.05, t.s + 0.16 * (fine - 0.5)))
    turf = smooth(0.46, 0.66, fbm(t.x / 0.017 + 4.0, t.y / 0.017, 0.0, 37, 6, 0.6)) * smooth(1.04, 0.78, t.s)
    blades = fbm(t.x / 0.0013, t.y / 0.0013, 0.0, 38, 2)
    c = mix(c, mix(rgb("#2f3517"), rgb("#79793f"), blades), 0.85 * turf)
    crust = smooth(0.560, 0.600, fbm(t.x / 0.019 + 9.0, t.y / 0.019 + 2.0, 0.0, 39, 6, 0.62)) * smooth(1.0, 0.84, t.s)
    c = mix(c, mix(rgb("#694452"), rgb("#a98590"), np.clip(fine * 0.7 + dirt * 0.5 - 0.1, 0.0, 1.0)), 0.85 * crust)
    f1, _, who, _, _ = cells(t.x / 0.0052, t.y / 0.0052, 41, 0.95)
    worm = smooth(0.30, 0.18, f1) * (who > 0.93)
    c = mix(c, rgb("#e4dccb"), 0.9 * worm)
    return Skin(c, 0.0011 * p ** 1.6 * (1.0 - 0.6 * crust) + 0.0007 * fine + 0.0007 * worm + 0.0005 * crust + 0.0008 * turf * blades, rough=0.80)


def edge_skin(t):                 # just inside the edge: horn, then the first of its nacre
    fine = noise(t.ph * 40.0, t.s * 30.0, 0.0, 43)
    c = mix(rgb("#8f8558"), rgb("#2b2417"), smooth(0.0, 0.35, t.k + 0.2 * (fine - 0.5)))
    return Skin(mix(c, rgb("#8b9089"), smooth(0.72, 0.95, t.k)), 0.0, rough=0.35)


def mantle_skin(t):
    c = mix(rgb("#100d0b"), rgb("#382b1d"), noise(t.ph * 34.0, t.k * 3.0, 0.0, 46))
    tips = smooth(0.14, 0.05, np.minimum(t.k, 1.0 - t.k)) * smooth(0.45, 0.75, noise(t.ph * 60.0, 0.0, 0.0, 48))
    return Skin(mix(c, rgb("#8d835c"), 0.7 * tips), 0.0, rough=0.35)


def flake_skin(t):                # the flat scales that fringe its edge like teeth
    line = fbm(t.a * 9.0, t.r * 1.5, 0.0, 47, 3)
    c = mix(mix(rgb("#4c4529"), rgb("#857a50"), line), rgb("#ada27a"), smooth(0.20, 1.0, t.r + 0.5 * (line - 0.5)))
    return Skin(c * (0.80 + 0.35 * line)[..., None], 0.0003 * line, thin=0.25 * t.r, rough=0.7)


def scale_of(foot, d1, d2, n, long, wide):
    """A flat scale: (its face, its back), points and normals."""
    R, A = grid([0.0, 0.55, 1.0], [0.0, 0.5, 1.0])
    b = np.cross(n, d1)
    line = foot - d1 * 0.0025 + d1 * (R * (0.55 * long + 0.0025))[..., None] + (d2 - d1) * (np.maximum(R - 0.5, 0.0) * long)[..., None] * 0.9
    line = line + d2 * (np.maximum(R - 0.55, 0.0) * long)[..., None]
    w = np.array([0.85, 1.0, 0.62])[:, None] * (A * 2.0 - 1.0) * wide
    P = line + b * w[..., None] + n * (0.0006 - 0.0016 * (A * 2.0 - 1.0) ** 2)[..., None]
    N = unit(n + b * ((A * 2.0 - 1.0) * 0.45)[..., None])
    return (P, N, R, A), (P - n * 0.0007, -N, R, A)


def pearl_oyster():
    """Panamic pearl oyster, 16 cm, as it lives: fixed by its hinge to the rock, a little open,
    fringed with flat scales and overgrown with what grows on the rock."""
    f = Shell("pearl_oyster", (512, 512))
    s, ph = grid([0.0, 0.12, 0.28, 0.45, 0.60, 0.72, 0.82, 0.91, 1.0], np.linspace(0.0, math.pi, 31))
    k, ph2 = grid([0.0, 0.12, 0.5, 1.0], np.linspace(0.05, math.pi - 0.05, 31))
    rng = np.random.default_rng(12)
    skin = edge = flake = None
    for side in (1.0, -1.0):
        P = valve(s, ph, side)
        N = outwards(P, side)
        if skin is None:
            r = s * curve(OUTLINE, np.degrees(ph))
            skin = Patch("valve", P, (230, 340), N=N, s=s, ph=ph, x=r * np.cos(ph), y=r * np.sin(ph))
        again(f, skin, valve_skin, P, N, mirror=False)
        P = valve(1.0 - 0.16 * smooth(0.0, 1.0, k), ph2, side, inside=0.0022 * smooth(0.0, 0.15, k))
        N = -outwards(P, side)
        if edge is None:
            edge = Patch("edge", P, (22, 340), N=N, k=k, ph=ph2, s=k)
        again(f, edge, edge_skin, P, N, mirror=False)
        for at, count, long, wide, lift in ((0.76, 15, 0.0060, 0.0034, 26.0), (0.88, 21, 0.0085, 0.0040, 18.0), (0.985, 27, 0.0115, 0.0043, 5.0)):
            for i in range(count):
                a = math.pi * (0.06 + 0.88 * (i + rng.uniform(0.15, 0.85)) / count)
                if rng.uniform() < 0.14:
                    continue               # broken off
                foot, inner = valve(np.array(at), np.array(a), side), valve(np.array(at - 0.10), np.array(a), side)
                out = unit(foot - inner)
                b = valve(np.array(at), np.array(a + 0.02), side) - foot
                n = unit(np.cross(out, b))
                n = n * (1.0 if n @ (np.array([0.0, -math.sin(LEAN), math.cos(LEAN)]) * side) > 0.0 else -1.0)
                up = math.radians(lift + rng.uniform(-9.0, 9.0))
                L = long * rng.uniform(0.55, 1.25) * (0.60 + 0.40 * math.sin(a))
                bend = up - math.radians(rng.uniform(10.0, 32.0))
                d1, d2 = out * math.cos(up) + n * math.sin(up), out * math.cos(bend) + n * math.sin(bend)
                d2 = unit(d2 + unit(b) * rng.uniform(-0.30, 0.30))
                for P, N, R, A in scale_of(foot, d1, d2, unit(n * math.cos(up) - out * math.sin(up)), L, wide * rng.uniform(0.70, 1.20)):
                    if flake is None:
                        flake = Patch("flake", P, (60, 44), N=N, r=R, a=A)
                    again(f, flake, flake_skin, P, N, mirror=False)
    # the dark curtain of its mantle, a little way in
    k, ph = grid([0.0, 0.25, 0.5, 0.75, 1.0], np.linspace(0.10, math.pi - 0.10, 25))
    a, b = valve(np.full_like(ph, 0.94), ph, 1.0, 0.0020), valve(np.full_like(ph, 0.94), ph, -1.0, 0.0020)
    P = a + (b - a) * k[..., None]
    P = P + (valve(np.full_like(ph, 0.80), ph, 1.0, 0.0020) - a) * (0.35 * np.sin(k * math.pi))[..., None] * np.array([1.0, 1.0, 1.0])
    N = grid_normals(P)
    N = N * (-1.0 if np.sum(N @ np.array([0.0, math.cos(LEAN), math.sin(LEAN)])) < 0.0 else 1.0)
    f.model.sheet(Patch("mantle", P, (26, 240), N=N, k=k, ph=ph), mantle_skin)
    f.model.save()


# --------------------------------------------------------------- open, in the hand ---

def urchin_open():
    """Half a green urchin, its mouth side up and gone, as a bowl in the palm: the lip of the
    broken shell towards the diver (-Y)."""
    f = Shell("urchin_open", (512, 512))
    lift = np.array([0.0, 0.0, 0.0])

    def turned(P):                    # the shell upside down: its top is the bottom of the bowl
        return P * np.array([1.0, -1.0, -1.0]) + np.array([0.0, 0.0, TALL - 0.006]) + lift

    th, ph = grid(np.radians(np.linspace(0.0, 100.0, 12)), np.linspace(0.0, TAU, 31))
    ragged = 1.0 + 0.055 * (noise(np.cos(ph) * 5.0, np.sin(ph) * 5.0, 0.0, 6) - 0.5) * smooth(1.2, 1.7, th)
    P = test_point(th * ragged, ph)
    N = unit(np.stack([np.cos(ph) * np.sin(th), np.sin(ph) * np.sin(th), 1.25 * np.cos(th)], axis=-1))
    flip = np.array([1.0, -1.0, -1.0])
    f.model.sheet(Patch("test", turned(P), (170, 440), N=N * flip, th=th, ph=ph), test_skin)
    inner = turned(P * np.array([0.945, 0.945, 1.0]) + np.array([0.0, 0.0, -0.0016]))
    f.model.sheet(Patch("lining", inner, (110, 300), N=-N * flip, th=th, ph=ph), lining_skin)
    rim = np.stack([turned(P)[-1], inner[-1]])
    f.model.sheet(Patch("rim", rim, (10, 300), N=np.broadcast_to(UP, rim.shape).copy(), ph=ph[:2]),
                  lambda t: Skin(mix(rgb("#cfc3bd"), rgb("#8f86a0"), noise(np.cos(t.ph) * 14.0, np.sin(t.ph) * 14.0, 0.0, 2)), 0.0, rough=0.6))
    co = len(f.model.co)
    bristle(f, 22.0, 96.0, 9, dense=0.9, long=0.92)
    for k in range(co, len(f.model.co)):
        f.model.co[k], f.model.no[k] = turned(f.model.co[k]), f.model.no[k] * flip
    f.model.save()


def lining_skin(t):
    k = np.abs(sector(t.ph))
    c = mix(rgb("#b9adb6"), rgb("#7d6f86"), smooth(0.10, 0.45, k) * 0.7)
    wet = fbm(np.cos(t.ph) * 6.0, np.sin(t.ph) * 6.0, t.th * 5.0, 14, 4)
    c = mix(c, rgb("#5a3324"), 0.75 * smooth(0.55, 0.75, wet) * smooth(1.3, 0.5, t.th))        # what is left of its gut
    return Skin(c, 0.0003 * wet, rough=0.22)


def urchin_roe():
    """The five tongues of roe, orange, lying along the inside of the shell like a star."""
    f = Shell("urchin_roe", (256, 256))
    patch = None
    for k in range(5):
        ph = (k + 0.5) * TAU / 5.0
        r = np.linspace(0.0, 1.0, 11)
        th = np.radians(96.0 - 80.0 * r)
        side = test_point(th, np.full_like(th, ph)) * np.array([1.0, -1.0, -1.0]) + np.array([0.0, 0.0, TALL - 0.006])
        n = unit(np.stack([np.cos(ph) * np.sin(th), -np.sin(ph) * np.sin(th), -1.25 * np.cos(th)], axis=-1))
        wide = curve([[0, 0.0012], [0.10, 0.0046], [0.35, 0.0072], [0.70, 0.0054], [0.92, 0.0028], [1.0, 0.0006]], r) * (1.0 + 0.10 * np.sin(k * 2.1 + r * 9.0))
        P, N, R, A = rounded(side - n * 0.0062, wide, wide * 0.72, -n, 9)
        if patch is None:
            patch = Patch("roe", P, (220, 120), N=N, r=R, a=A)
        again(f, patch, roe_skin, P, N, mirror=False)
    f.model.save()


def roe_skin(t):
    f1, f2, who, _, _ = cells(t.r * 21.0, t.a * 17.0, 6, 0.95)
    c = mix(rgb("#e07b1c"), rgb("#f4ab3c"), who) * (0.80 + 0.25 * smooth(0.0, 0.3, f2 - f1))[..., None]
    c = mix(c, rgb("#b4520f"), 0.6 * np.exp(-(np.sin((t.a - 0.25) * TAU * 0.5) / 0.10) ** 2))
    return Skin(c, 0.0005 * np.clip(1.0 - (f1 / 0.7) ** 2, 0.0, 1.0), rough=0.24)


HELD_TAIL = np.array([0.80, 0.80, 0.62])           # the tail is a little squeezed in the hand


def held(P):
    """The tail belly up, its broad end, where it is bitten, towards the diver (-Y)."""
    q = (P - np.array([0.0, -0.066, 0.0])) * HELD_TAIL
    return q * np.array([1.0, -1.0, -1.0]) + np.array([0.0, 0.0, 0.0185])


def lobster_tail():
    """The tail of the lobster, belly up in the palm: the shell, like a boat."""
    f = Shell("lobster_tail", (512, 512))
    P, K, L, T, up = tail_grid(-0.020, -0.112, spread=100.0)
    N = np.concatenate([grid_normals(P[k:k + 5]) for k in range(0, len(P), 5)])
    flip = np.array([1.0, -1.0, -1.0])
    f.model.sheet(Patch("tail", held(P), (400, 400), N=N * flip, k=K, l=L, t=T, up=up, g=across(P)), tail_skin)
    inner = held(P * np.array([0.955, 1.0, 1.0]) + np.array([0.0, 0.0, -0.0015]))
    f.model.sheet(Patch("lining", inner, (70, 90), N=-N * flip, k=K, l=L), lambda t: Skin(mix(rgb("#d8a98c"), rgb("#b5674a"), smooth(0.5, 1.0, t.l)), 0.0, rough=0.25))
    f.model.save()


def lobster_meat():
    """The white flesh of the tail, ringed as the shell was, streaked with red."""
    f = Shell("lobster_meat", (256, 256))
    s = np.linspace(0.0, 1.0, 15)
    S, T = grid(s, np.linspace(0.0, 1.0, 17))
    wide, high = curve(TAIL, s).T
    ends = np.minimum(smooth(-0.02, 0.10, s), smooth(1.03, 0.86, s))
    a = T * TAU
    ring = 1.0 + 0.040 * np.cos(S * RINGS * TAU)
    x = (wide * 0.86 * (0.55 + 0.45 * ends))[:, None] * np.cos(a) * ring
    z = (high * 0.45)[:, None] - (high * 0.47 * (0.45 + 0.55 * ends))[:, None] * np.sin(a) * ring
    P = held(np.stack([x, -0.022 - 0.086 * S, z], axis=-1))
    N = grid_normals(P)
    middle = P.mean(axis=1, keepdims=True)
    N = N * np.where(np.sum(N * (P - middle), axis=-1, keepdims=True) < 0.0, -1.0, 1.0)
    p = Patch("meat", P, (170, 200), N=N, s=S, a=T)
    f.model.sheet(p, meat_skin)
    for row in (0, -1):                       # its two ends
        c = P[row].mean(axis=0)
        cap = np.stack([np.broadcast_to(c, P[row].shape), P[row]])
        n = unit(np.array([0.0, -1.0 if row == 0 else 1.0, 0.15]))
        f.model.sheet(Patch("end%d" % (row + 1), cap, (12, 60), N=np.broadcast_to(n, cap.shape).copy(), s=np.full(cap.shape[:2], 0.0), a=T[:2]), meat_skin)
    f.model.save()


def meat_skin(t):
    fibre = fbm(t.a * 40.0, t.s * 5.0, 0.0, 21, 3)
    c = mix(rgb("#e0d3c4"), rgb("#bfa896"), fibre)
    red = smooth(0.52, 0.80, fbm(t.a * 14.0, t.s * 9.0, 0.0, 25, 4)) * (0.35 + 0.65 * smooth(0.35, 0.05, np.abs(np.mod(t.a, 1.0) - 0.25)))
    c = mix(c, rgb("#c65a42"), 0.60 * red)
    seam = np.exp(-(np.sin(t.s * RINGS * math.pi) / 0.16) ** 2)
    return Skin(c * (1.0 - 0.16 * seam)[..., None], 0.0004 * fibre - 0.0008 * seam, rough=0.26)


SPECIES = {"slipper_lobster": slipper_lobster, "green_urchin": green_urchin, "pearl_oyster": pearl_oyster, "urchin_open": urchin_open,
           "urchin_roe": urchin_roe, "lobster_tail": lobster_tail, "lobster_meat": lobster_meat}
