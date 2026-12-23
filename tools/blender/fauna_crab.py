"""The spiny lobsters and the crab of make_fauna.py: the red spiny lobster (Panulirus
penicillatus), the green one (P. gracilis) and the zayapa or Sally Lightfoot (Grapsus
grapsus). They stand on z = 0 with their head toward +Y.

Their limbs are chains of hard pieces. UV2 tells shaders/shell.gdshader what moves:
    LEG + i / 16     leg i (pair * 2, + 1 the left one); x: 0 its thigh, 1 all beyond the knee
    CLAW             a claw that picks at the rock, x how much of the turn it takes
    HORN             an antenna: x -1 its stem, 0..1 along its whip
    TAIL             the tail of a lobster, which curls under it to flee: x along it
and assets/fauna/<id>_rig.json, where the hips, knees, feet and roots are (Godot's axes), for
scripts/crawler.gd, that sets each foot down on the rock.
"""
import json
import math
import os

import numpy as np

from fauna_common import (OUT, Patch, Skin, cells, curve, fbm, grid_normals, mix, noise, path, rgb, smooth, unit)
from fauna_iguana import rounded
from fauna_shell import Shell, across, grid

TAU = math.tau
UP = np.array([0.0, 0.0, 1.0])
LEG, CLAW, HORN, TAIL = 5.0, 6.0, 7.0, 8.0


def piece(f, patch, painter, P, N, sway=0.0, code=0.0, other=None):
    """One more piece with the painting of `patch`, and its mirror image if `other` tells the
    code of that one. sway, code: UV2 of its vertices."""
    m = f.model
    m.paint(patch, painter)
    uu, vv = np.meshgrid(patch.u, patch.v, indexing="ij")
    flip = np.sum(np.cross(P[1:, :-1] - P[:-1, :-1], P[:-1, 1:] - P[:-1, :-1]) * N[:-1, :-1]) < 0.0
    w = np.broadcast_to(sway, uu.shape).astype(float)
    for side, k in ((1.0, code), (-1.0, other)):
        if k is not None:
            q = np.array([side, 1.0, 1.0])
            m._quads(m._vertices(P * q, N * q, patch, uu, vv, w, np.broadcast_to(k, uu.shape).astype(float)), flip != (side < 0.0))


def ball(centre, look, r, rows=6, sides=10, far=112.0, tall=1.0):
    """The part of a ball that looks that way: points, normals, how far from its middle, round it."""
    R, A = grid(np.linspace(0.0, 1.0, rows), np.linspace(0.0, 1.0, sides + 1))
    th = R * math.radians(far)
    look = unit(np.asarray(look, float))
    e1 = unit(np.cross(UP, look))
    e2 = np.cross(look, e1)
    x, y, z = np.sin(th) * np.cos(A * TAU), np.sin(th) * np.sin(A * TAU), np.cos(th)
    P = np.asarray(centre, float) + r * (x[..., None] * e1 + (y * tall)[..., None] * e2 + z[..., None] * look)
    return P, unit(x[..., None] * e1 + (y / tall)[..., None] * e2 + z[..., None] * look), R, A


def jointed(joints, pieces, crests, sides, square=0.85):
    """A limb of hard pieces one after another. joints: the points between them; pieces: for each,
    rows [how far along it, how tall it is over its axis and under it, half its thickness] (m);
    crests: which way its upper edge looks. The end of each is open, and the next one comes out
    of the dark skin there. Returns points, normals, what a painter asks (the piece, how far
    along it, how many metres along the whole, round it: 0 its lower edge, 0.25 the face that
    looks back, 0.5 its crest, 0.75 the face that looks ahead; where the skin is) and where each
    row falls in its texture."""
    a = np.linspace(0.0, 1.0, sides + 1)[:-1] - 0.25
    c, s = np.cos(a * TAU), np.sin(a * TAU)
    c, s = np.sign(c) * np.abs(c) ** square, np.sign(s) * np.abs(s) ** square
    P, N, K, L, M, D = [], [], [], [], [], []
    run = 0.0
    for k, rows in enumerate(pieces):
        A, B, rows = np.asarray(joints[k], float), np.asarray(joints[k + 1], float), np.asarray(rows, float)
        T = unit(B - A)
        side = unit(np.cross(T, np.asarray(crests[k], float)))
        top = np.cross(side, T)
        off = side * (c * rows[:, 3:4])[..., None] + top * (np.where(s > 0.0, rows[:, 1:2], rows[:, 2:3]) * s)[..., None]
        p = (A + (B - A) * rows[:, :1])[:, None] + off
        n = grid_normals(p, wrap=True)
        n = n * (1.0 if np.sum(n * off) > 0.0 else -1.0)
        if np.linalg.norm(off[-1], axis=-1).max() < 0.0004:                    # a point
            n[-1] = T
        long = np.linalg.norm(B - A)
        P.append(p), N.append(n)
        K.append(np.full(len(rows), float(k))), L.append(rows[:, 0]), M.append(run + rows[:, 0] * long), D.append(np.zeros(len(rows)))
        run += long
        if k + 1 < len(pieces):
            P.append((B - T * 0.0012 + off[-1] * 0.60)[None]), N.append(np.tile(T, (1, sides, 1)))
            K.append(np.array([float(k)])), L.append(np.array([1.0])), M.append(np.array([run])), D.append(np.array([1.0]))
    P, N = np.concatenate(P), np.concatenate(N)
    wide = np.linalg.norm(P - P.mean(axis=1, keepdims=True), axis=2).mean(axis=1)
    step = np.maximum(np.linalg.norm(np.diff(P.mean(axis=1), axis=0), axis=1) + np.abs(np.diff(wide)), 0.0008)
    u = np.concatenate([[0.0], np.cumsum(step)])
    P, N = (np.concatenate([v, v[:, :1]], axis=1) for v in (P, N))
    K, L, M, D = (np.tile(np.concatenate(v)[:, None], (1, sides + 1)) for v in (K, L, M, D))
    return P, N, dict(k=K, l=L, m=M, a=np.tile(np.linspace(0.0, 1.0, sides + 1), (len(P), 1)), skin=D), u / u[-1]


class Thorns:
    """Spines: cones that lean the way they are told, all with one painting."""

    def __init__(self, f, painter, name="thorn", px=(44, 30)):
        self.f, self.painter, self.patch, self.name, self.px = f, painter, None, name, px

    def add(self, foot, way, long, wide, lean=(0.0, 0.0, 0.0), sway=0.0, code=0.0, other=0.0, sides=5):
        foot, way = np.asarray(foot, float), unit(np.asarray(way, float))
        r = np.array([-0.12, 0.30, 0.72, 1.0])
        pts = foot + way * (r * long)[:, None] + np.asarray(lean, float) * (long * np.clip(r, 0.0, 1.0) ** 2)[:, None]
        thick = wide * np.array([1.12, 0.72, 0.30, 0.03])
        ref = UP if abs(way[2]) < 0.9 else np.array([0.0, 1.0, 0.0])
        P, N, R, A = rounded(pts, thick, thick, np.tile(ref, (4, 1)), sides)
        if self.patch is None:
            self.patch = Patch(self.name, P, self.px, N=N, r=R, a=A)
            self.sides = sides
        elif sides != self.sides:
            raise ValueError("all the thorns of an animal have the same sides")
        piece(self.f, self.patch, self.painter, P, N, sway, code, other)


def steps(start, turn, longs, lifts):
    """The joints of a leg: from its hip, turned `turn` degrees ahead of straight out, each piece
    of its length and climbing so many degrees. Its foot is set down on z = 0."""
    out = [np.asarray(start, float)]
    t = math.radians(turn)
    for long, lift in zip(longs, lifts):
        e = math.radians(lift)
        out.append(out[-1] + long * np.array([math.cos(e) * math.cos(t), math.cos(e) * math.sin(t), math.sin(e)]))
    out[-1][2] = 0.0004
    return np.array(out)


def write_rig(name, legs_, **more):
    """Where the joints are, in the axes of the game."""
    def g(p):
        return [round(float(p[0]), 5), round(float(p[2]), 5), round(float(-p[1]), 5)]

    mirror = np.array([-1.0, 1.0, 1.0])
    data = {"legs": [[g(p * s) for p in (j[0], j[1], j[-1])] for j in legs_ for s in (np.ones(3), mirror)]}
    data.update({k: g(v) if np.ndim(v) else round(float(v), 5) for k, v in more.items()})
    with open(os.path.join(OUT, name + "_rig.json"), "w", newline="\n") as fh:
        json.dump(data, fh)
        fh.write("\n")


# ------------------------------------------------------------- spiny lobsters ---

#          from its front to its back: half its width, the top of its back (m)
SHELL = [[0.0, 0.0245, 0.0590], [0.07, 0.0295, 0.0628], [0.25, 0.0345, 0.0690], [0.44, 0.0370, 0.0722], [0.50, 0.0362, 0.0706],
         [0.60, 0.0392, 0.0730], [0.80, 0.0402, 0.0722], [0.94, 0.0378, 0.0692], [1.0, 0.0362, 0.0664]]
FRONT, BACK, AXIS, BELLY = 0.126, 0.000, 0.0440, 0.0190
#          along the tail, 0 its first ring .. 1 the fan
RINGS = [[0.0, 0.0352, 0.0652], [0.30, 0.0346, 0.0626], [0.60, 0.0326, 0.0566], [0.85, 0.0296, 0.0492], [1.0, 0.0272, 0.0436]]
TAIL_END, FAN_END = -0.094, -0.150


def groove(q):
    """Where the groove that parts the head from the chest runs, along the shell."""
    return 0.545 - 0.20 * np.abs(q) ** 1.3


def carapace(f, painter):
    s = np.concatenate([[-0.03, -0.015, 0.0], np.linspace(0.02, 0.985, 27), [1.0, 1.0]])
    t = np.linspace(-1.0, 1.0, 33)
    sat = np.clip(s, 0.0, 1.0)
    wide, top = curve(SHELL, sat).T
    S, T = grid(sat, t)
    W, H = wide[:, None], top[:, None]
    a = T * math.pi
    sn, cs = np.sin(a), np.cos(a)
    x = W * np.sign(sn) * np.abs(sn) ** 0.86
    z = np.where(cs > 0.0, AXIS + (H - AXIS) * np.abs(cs) ** 0.92, AXIS - (AXIS - BELLY) * np.abs(cs) ** 0.70)
    back = smooth(-0.05, 0.40, cs)
    q = x / W
    z = z - back * 0.0040 * np.exp(-((S - groove(q)) / 0.026) ** 2) - back * 0.0022 * np.exp(-((S - 0.945) / 0.016) ** 2)
    x = x * (1.0 - 0.05 * np.exp(-((S - groove(q)) / 0.030) ** 2))
    y = FRONT + (BACK - FRONT) * S
    for k, (narrow, inward) in enumerate(((0.10, 0.006), (0.70, 0.002))):          # its front, closed between the eyes
        x[k], z[k], y[k] = x[k] * narrow, AXIS + (z[k] - AXIS) * narrow, y[k] - inward
    x[-1], z[-1] = x[-1] * 0.93, AXIS + (z[-1] - AXIS) * 0.93
    P = np.stack([x, y, z], axis=-1)
    f.model.sheet(Patch("carapace", P, (470, 580), u=np.linspace(0, 1, len(s)), N=grid_normals(P), s=S, q=q, g=across(P), up=cs), painter)

    def surface(sv, ang):
        """A point of it, for a spine: sv along it, ang degrees from the middle of its back."""
        w, h = curve(SHELL, np.array([sv]))[0]
        b = math.radians(ang)
        p = np.array([w * math.copysign(abs(math.sin(b)) ** 0.86, math.sin(b)), FRONT + (BACK - FRONT) * sv, AXIS + (h - AXIS) * max(math.cos(b), 0.0) ** 0.92])
        return p, unit(np.array([math.sin(b), 0.0, math.cos(b) + 0.05]))

    return surface


#          along its back, degrees from the middle, length: drops of orange that lean ahead
SPINES = ((0.10, 14, 0.0110), (0.19, 13, 0.0105), (0.28, 13, 0.0095), (0.37, 12, 0.0080), (0.09, 40, 0.0105), (0.18, 38, 0.0100), (0.27, 38, 0.0088), (0.36, 36, 0.0072),
          (0.12, 64, 0.0095), (0.23, 64, 0.0082), (0.33, 63, 0.0066), (0.16, 88, 0.0080), (0.28, 88, 0.0066), (0.04, 62, 0.0100), (0.60, 9, 0.0066), (0.60, 27, 0.0060),
          (0.60, 46, 0.0056), (0.60, 68, 0.0054), (0.68, 18, 0.0052), (0.68, 37, 0.0050), (0.68, 57, 0.0048), (0.76, 9, 0.0046), (0.76, 28, 0.0044), (0.76, 48, 0.0042),
          (0.76, 72, 0.0042), (0.84, 18, 0.0038), (0.84, 38, 0.0038), (0.84, 60, 0.0036), (0.91, 9, 0.0034), (0.91, 28, 0.0034), (0.91, 49, 0.0032))


def spines(f, surface, seed, painter):
    """The horns over its eyes, large spines behind them and smaller ones all the way back."""
    thorns = Thorns(f, painter)
    thorns.add((0.0092, 0.1180, 0.0605), (0.10, 0.80, 0.55), 0.0310, 0.0046, (0.05, 0.10, -0.14))
    rng = np.random.default_rng(seed)
    for sv, ang, long in SPINES:
        for side in (1.0, -1.0):
            p, n = surface(sv + rng.uniform(-0.012, 0.012), side * (ang + rng.uniform(-2.5, 2.5)))
            thorns.add(p, n * 0.62 + np.array([0.0, 0.80, 0.0]), long * rng.uniform(0.85, 1.15), 0.21 * long + 0.0004, n * 0.10, other=None)
    return thorns


def abdomen(f, painter):
    """The six rings of its tail, each lapping over the next, with a tooth on each side."""
    at = (0.02, 0.22, 0.60, 0.93, 1.0)
    ring = np.repeat(np.arange(6), len(at)).astype(float)
    local = np.tile(np.asarray(at, float), 6)
    u = (ring + local) / 6.0
    wide, top = curve(RINGS, u).T
    L, T = grid(local, np.linspace(-1.0, 1.0, 25))
    W, H = wide[:, None], top[:, None]
    a = T * math.pi
    sn, cs = np.sin(a), np.cos(a)
    mid = 0.60 * H
    x = W * np.sign(sn) * np.abs(sn) ** 0.80 * (0.960 + 0.050 * L)
    z = np.where(cs > 0.0, mid + (H - mid) * np.abs(cs), mid - (mid - 0.42 * H) * np.abs(cs) ** 0.8) + 0.0022 * (L - 0.35) * smooth(-0.3, 0.2, cs)
    # its sides end in teeth that point down and back
    side = np.exp(-((np.abs(T) - 0.56) / 0.085) ** 2)
    hook = smooth(0.15, 0.80, L)
    x, z = x * (1.0 + 0.10 * side * hook), z - 0.0100 * side * hook
    y = BACK + 0.003 + (TAIL_END - BACK) * u[:, None] - 0.0062 * side * hook
    P = np.stack([x, y, z], axis=-1)
    N = np.concatenate([grid_normals(P[k:k + 5]) for k in range(0, len(P), 5)])
    along = np.clip((BACK - P[..., 1]) / (BACK - FAN_END), 0.0, 1.0)
    p = Patch("tail", P, (420, 440), N=N, k=ring[:, None] + np.zeros_like(T), l=L, t=T, up=cs, g=across(P))
    piece(f, p, painter, P, N, along, TAIL)


def fan(f, painter):
    """The plate at the end of the tail and two blades on each side of it, half open."""
    #            root: x   y      turn  long   half width: root, end   height
    for k, (bx, by, turn, long, w0, w1, z0) in enumerate(((0.0, -0.092, 0.0, 0.055, 0.0150, 0.0205, 0.0360), (0.0170, -0.091, 20.0, 0.060, 0.0085, 0.0205, 0.0335), (0.0215, -0.089, 44.0, 0.060, 0.0085, 0.0215, 0.0310))):
        R, Q = grid(np.linspace(0.0, 1.0, 9), np.linspace(-1.0, 1.0, 11))
        b = math.radians(turn)
        d, e = np.array([math.sin(b), -math.cos(b), 0.0]), np.array([math.cos(b), math.sin(b), 0.0])
        w = w0 + (w1 - w0) * smooth(0.0, 0.70, R)
        go = long * R * (1.0 - 0.16 * np.abs(Q) ** 2.6 * R)
        P = np.array([bx, by, z0]) + d * go[..., None] + e * (w * Q)[..., None] + UP * (0.0034 * (1.0 - Q ** 2) * (1.0 - 0.6 * R) - 0.0215 * R ** 1.3)[..., None]
        N = grid_normals(P)
        N = N * np.where(N[..., 2:] < 0.0, -1.0, 1.0)
        along = np.clip((BACK - P[..., 1]) / (BACK - FAN_END), 0.0, 1.0)
        p = Patch("fan%d" % k, P, (140, 120), N=N, r=R, q=Q, g=w * Q, own=np.full_like(R, float(k)))
        piece(f, p, painter, P, N, along, TAIL, TAIL if k else None)


#        hip (x, y, z)              ahead    size
PAIRS = [((0.0225, 0.1050, 0.0300), 52.0, 0.86), ((0.0255, 0.0880, 0.0285), 31.0, 0.98), ((0.0270, 0.0680, 0.0275), 10.0, 1.00), ((0.0270, 0.0470, 0.0275), -13.0, 0.96), ((0.0250, 0.0260, 0.0280), -38.0, 0.82)]
LONGS, LIFTS = (0.058, 0.012, 0.044, 0.026), (30.0, -8.0, -46.0, -58.0)
LIMB = [
    [[0.0, .0030, .0030, .0026], [0.06, .0040, .0040, .0033], [0.40, .0047, .0045, .0038], [0.80, .0053, .0049, .0041], [0.95, .0056, .0050, .0042], [1.0, .0050, .0046, .0039]],
    [[0.0, .0034, .0034, .0030], [0.30, .0048, .0045, .0040], [0.85, .0050, .0046, .0040], [1.0, .0044, .0042, .0036]],
    [[0.0, .0030, .0030, .0027], [0.07, .0040, .0038, .0034], [0.50, .0038, .0036, .0032], [0.93, .0035, .0033, .0029], [1.0, .0030, .0029, .0026]],
    [[0.0, .0024, .0024, .0021], [0.12, .0030, .0029, .0025], [0.60, .0020, .0020, .0017], [1.0, .0002, .0002, .0002]],
]


def thicker(rows_of, k):
    return [[[r[0]] + [v * k for v in r[1:]] for r in rows] for rows in rows_of]


def lobster_legs(f, painter, brush, thorns):
    patch, hair, joints = None, None, []
    lean = unit(np.array([0.0, 0.25, 1.0]))
    for i, (hip, turn, size) in enumerate(PAIRS):
        j = steps(hip, turn, [v * size for v in LONGS], LIFTS)
        joints.append(j)
        P, N, maps, u = jointed(j, thicker(LIMB, 0.80 + 0.20 * size), [lean] * 4, 8, 0.90)
        if patch is None:
            patch = Patch("leg", P, (400, 100), u=u, N=N, **maps)
        code = LEG + i / 8.0
        other = code + 1.0 / 16.0
        piece(f, patch, painter, P, N, (maps["k"] > 0.5).astype(float), code, other)
        # the tooth at the end of the thigh, and the brush of stiff hair on the last piece
        T = unit(j[1] - j[0])
        top = unit(lean - T * np.dot(lean, T))
        thorns.add(j[1] - T * 0.0035 + top * 0.0045, T + top * 0.8, 0.0060 * size, 0.0014, code=code, other=other)
        A, B = j[2] * 0.30 + j[3] * 0.70, j[4]
        T = unit(B - A)
        side = unit(np.cross(T, lean))
        for e in (side, np.cross(side, T)):
            R, Q = grid(np.linspace(0.0, 1.0, 5), np.linspace(-1.0, 1.0, 5))
            wide = 0.0078 * size * np.interp(R, [0.0, 0.3, 0.8, 1.0], [0.55, 1.0, 0.85, 0.35])
            P = A + (B - A) * (R - 0.06 * np.abs(Q))[..., None] + e * (wide * Q)[..., None]
            N = np.tile(np.cross(T, e), R.shape + (1,))
            if hair is None:
                hair = Patch("brush", P, (150, 90), N=N, r=R, q=Q)
            piece(f, hair, brush, P, N, 1.0, code, other)
    return joints


STEM = np.array([[0.0190, 0.1200, 0.0430], [0.0300, 0.1370, 0.0420], [0.0400, 0.1560, 0.0455], [0.0475, 0.1760, 0.0530]])
TRUNK = [
    [[0.0, .0090, .0090, .0100], [0.25, .0106, .0100, .0112], [0.85, .0104, .0098, .0110], [1.0, .0090, .0088, .0096]],
    [[0.0, .0074, .0074, .0080], [0.20, .0096, .0092, .0100], [0.80, .0098, .0092, .0100], [1.0, .0084, .0080, .0088]],
    [[0.0, .0066, .0066, .0070], [0.20, .0084, .0080, .0088], [0.80, .0086, .0082, .0088], [1.0, .0068, .0066, .0070]],
]


def antennae(f, thorns, stem_skin, whip_skin, teeth_skin, horn_skin):
    """The great antennae, on their thick spiny stems, and the fine forked ones between them."""
    P, N, maps, u = jointed(STEM, TRUNK, [UP] * 3, 10, 1.0)
    piece(f, Patch("stem", P, (190, 150), u=u, N=N, **maps), stem_skin, P, N, -1.0, HORN, HORN)
    for k in range(3):
        A, B = STEM[k], STEM[k + 1]
        T = unit(B - A)
        side = unit(np.cross(T, UP))
        top = np.cross(side, T)
        for l, ang, long in ((0.35, 20, 0.0075), (0.40, 75, 0.0085), (0.30, 130, 0.0080), (0.90, 45, 0.0090), (0.88, 105, 0.0095), (0.92, 165, 0.0085), (0.90, -20, 0.0080)):
            out = side * math.cos(math.radians(ang)) + top * math.sin(math.radians(ang))
            r = np.interp(l, [row[0] for row in TRUNK[k]], [row[1] for row in TRUNK[k]])
            thorns.add(A + (B - A) * l + out * r * 0.90, out + T * 0.9, long * (1.0 - 0.12 * k), 0.0021, sway=-1.0, code=HORN, other=HORN)
    # the whip: longer than the whole of it, stiff at the root
    way = unit(np.array([0.36, 1.0, 0.42]))
    side = unit(np.cross(way, UP))
    u = np.linspace(0.0, 1.0, 26) ** 1.15
    pts = STEM[-1] - way * 0.005 + way * (0.400 * u)[:, None] + side * (0.050 * u ** 2)[:, None] - UP * (0.030 * u ** 2)[:, None]
    thick = 0.0056 * (1.0 - u) ** 0.80 + 0.0005
    P, N, R, A = rounded(pts, thick, thick, np.tile(UP, (len(u), 1)), 7)
    along = np.tile(u[:, None], (1, P.shape[1]))
    piece(f, Patch("whip", P, (900, 34), u=u, N=N, r=along, a=A), whip_skin, P, N, along, HORN, HORN)
    # its rows of small teeth, cut out of a ribbon
    R, Q = grid(u, np.array([-1.0, 1.0]))
    P = pts[:, None] + side * ((thick + 0.0016 * (1.0 - u) ** 0.5)[:, None] * Q)[..., None]
    N = np.tile(np.cross(side, way), Q.shape + (1,))
    piece(f, Patch("teeth", P, (900, 30), u=u, N=N, r=R, q=Q), teeth_skin, P, N, R, HORN, HORN)
    # the small ones: a stem of three joints, then two threads
    pts = path([[0.0050, 0.1230, 0.0480], [0.0085, 0.1500, 0.0560], [0.0130, 0.1790, 0.0680]], 8)
    r = np.linspace(0.0, 1.0, 8)
    slim = 0.0026 - 0.0008 * r + 0.0005 * (np.exp(-((r - 0.42) / 0.07) ** 2) + np.exp(-((r - 0.74) / 0.07) ** 2))
    P, N, R, A = rounded(pts, slim, slim, np.tile(UP, (8, 1)), 5)
    patch = Patch("horn", P, (190, 26), N=N, r=R, a=A)
    piece(f, patch, horn_skin, P, N, 0.0, 0.0, 0.0)
    for end in ((0.0330, 0.2430, 0.1010), (0.0190, 0.2520, 0.0820)):
        pts = path([[0.0130, 0.1790, 0.0680], [0.5 * (0.0130 + end[0]) + 0.002, 0.2130, 0.5 * (0.0680 + end[2]) + 0.003], end], 8)
        P, N, R, A = rounded(pts, 0.0013 - 0.0008 * r, 0.0013 - 0.0008 * r, np.tile(UP, (8, 1)), 5)
        piece(f, patch, horn_skin, P, N, 0.25 + 0.75 * smooth(0.0, 1.0, R), 0.35, 0.60)


def eyes(f, painter, stalk):
    centre, look = np.array([0.0205, 0.1275, 0.0580]), unit(np.array([0.66, 0.66, 0.36]))
    pts = np.stack([centre - look * 0.0120, centre - look * 0.0060, centre - look * 0.0012])
    r = np.array([0.0034, 0.0036, 0.0045])
    P, N, R, A = rounded(pts, r, r, np.tile(UP, (3, 1)), 7)
    piece(f, Patch("stalk", P, (24, 30), N=N, r=R, a=A), lambda t: Skin(mix(stalk, stalk * 0.6, noise(t.P[..., 1] / 0.002, t.a * 9.0, 0.0, 3)), 0.0, rough=0.5), P, N, 0.0, 0.0, 0.0)
    P, N, R, A = ball(centre, look, 0.0060, 6, 11, 115.0, 0.92)
    piece(f, Patch("eye", P, (56, 56), N=N, r=R, a=A), painter, P, N, 0.0, 0.0, 0.0)


def lobster(name):
    """Panulirus, 27 cm without its antennae."""
    red = name == "spiny_lobster_red"
    if red:
        # maroon and a green nearly black, spines of orange with a pale tip, rust red feet
        deep, warm, cool = rgb("#1c1010"), rgb("#46201b"), rgb("#22342f")
        thorn, tip, dot, stripe = rgb("#a8532a"), rgb("#e6cb9c"), rgb("#8fa398"), rgb("#cfc0a0")
        foot, stem, whip, blade, rim = rgb("#96391f"), rgb("#5f2a3d"), rgb("#6d4326"), rgb("#2f4a45"), rgb("#b8642c")
        thigh, second = rgb("#2b1518"), rgb("#33415c")
    else:
        deep, warm, cool = rgb("#1d1a13"), rgb("#4a4029"), rgb("#2f4232")
        thorn, tip, dot, stripe = rgb("#96703e"), rgb("#e8dcb8"), rgb("#a9a67c"), rgb("#ddd3b2")
        foot, stem, whip, blade, rim = rgb("#5c4a2c"), rgb("#4a4636"), rgb("#574a30"), rgb("#4c632d"), rgb("#cfc78e")
        thigh, second = rgb("#2d2418"), rgb("#3f4a34")
    f = Shell(name, (1024, 1024))

    def armour(x, y, seed, size=0.0034, dark=0.0):
        """Its shell: a crowd of low granules on a ground that goes from warm to green, with short
        pale hair between them."""
        big = fbm(x / 0.026, y / 0.026, 0.0, seed, 4)
        fine = fbm(x / 0.0035, y / 0.0035, 0.0, seed + 5, 3)
        c = mix(mix(warm, cool, smooth(0.38, 0.64, big)), deep, np.clip(0.30 + dark + 0.9 * (fine - 0.45), 0.0, 0.9))
        f1, f2, who, _, _ = cells(x / size, y / size, seed + 1, 0.78)
        hair = smooth(0.16, 0.03, f2 - f1) * smooth(0.30, 0.62, noise(x / 0.0011, y / 0.0011, 0.0, seed + 9))
        c = mix(c, dot, 0.42 * hair)
        k = 0.24 + 0.13 * who
        knob = np.clip(1.0 - (f1 / k) ** 2, 0.0, 1.0)
        tone = mix(mix(warm, thorn, 0.55), tip, smooth(0.86, 0.97, who))
        c = mix(c, tone, smooth(0.05, 0.40, knob) * (0.45 + 0.55 * smooth(0.45, 0.80, who)))
        return c, 0.0008 * knob ** 0.7 + 0.00016 * (fine - 0.5)

    def shell_skin(t):
        ahead = smooth(0.62, 0.20, t.s)
        c, h = armour(t.g, t.P[..., 1], 11, 0.0036, 0.10 * ahead)
        cut = np.exp(-((t.s - groove(t.q)) / 0.013) ** 2) * smooth(-0.1, 0.3, t.up) + np.exp(-((t.s - 0.945) / 0.010) ** 2)
        c = c * (1.0 - 0.60 * np.clip(cut, 0.0, 1.0))[..., None]
        # the smooth plates of the head, with their blue green edges in life
        web = np.abs(noise(t.g / 0.010, t.P[..., 1] / 0.012, 0.0, 41) - 0.5)
        c = mix(c, rgb("#3f6a6c") if red else rgb("#5b7354"), 0.45 * ahead * smooth(0.045, 0.010, web))
        # white blots on each side of the groove
        blot = smooth(1.2, 0.7, np.hypot((np.abs(t.q) - 0.66) / 0.085, (t.s - groove(t.q) - 0.012) / 0.028)) * smooth(0.0, 0.3, t.up)
        c = mix(c, tip, 0.75 * blot * smooth(0.35, 0.55, noise(t.g / 0.003, t.P[..., 1] / 0.003, 0.0, 44)))
        rim_ = smooth(0.965, 0.99, t.s)
        c = mix(c, dot, 0.45 * rim_)
        under = smooth(-0.15, -0.55, t.up)
        c = mix(c, mix(rgb("#8d7258"), stripe * 0.8, noise(t.g / 0.004, t.P[..., 1] / 0.010, 0.0, 6)) * 0.8, 0.75 * under)
        # its mouth: dark, combed from the middle outwards
        jaws = smooth(0.10, 0.02, t.s) * smooth(0.25, -0.20, t.up)
        comb = 0.5 + 0.5 * np.cos((t.P[..., 0] + 0.3 * t.P[..., 2]) / 0.0034 * TAU)
        c = mix(c, mix(deep, mix(thorn, stripe, 0.4) * 0.8, 0.55 * comb), 0.92 * jaws)
        return Skin(c, h * (1.0 - 0.9 * under) * (1.0 - rim_), rough=0.50)

    def ring_skin(t):
        x, y = t.g, t.P[..., 1]
        big = fbm(x / 0.020, y / 0.014, 0.0, 23, 3)
        fine = fbm(x / 0.0030, y / 0.0020, 0.0, 24, 3)
        c = mix(mix(warm, cool, (0.45 if red else 0.75) * smooth(0.42, 0.65, big)), deep, np.clip(0.25 + 0.9 * (fine - 0.45), 0.0, 0.8))
        # rows of pale dots, thick on its sides
        f1, _, who, _, _ = cells(x / 0.0021, y / 0.0021, 27, 0.85)
        c = mix(c, stripe if red else tip, 0.72 * smooth(0.34, 0.20, f1) * smooth(0.55, 0.85, who + 0.22 * smooth(0.2, 0.55, np.abs(t.t))))
        front = smooth(0.24, 0.14, t.l)
        c = mix(c, warm * 0.8, 0.6 * front)
        fold = np.exp(-((t.l - 0.55) / 0.030) ** 2) * smooth(0.02, 0.10, np.abs(t.t)) * smooth(0.52, 0.42, np.abs(t.t))
        c = c * (1.0 - 0.45 * fold)[..., None]
        hem = np.exp(-((t.l - 0.90) / (0.035 if red else 0.045)) ** 2)
        c = mix(c, rgb("#7f543a") if red else tip, (0.35 if red else 0.90) * hem * smooth(0.60, 0.52, np.abs(t.t)))
        c = c * (1.0 - 0.6 * smooth(0.95, 1.0, t.l))[..., None]
        # the two white spots of the first ring
        spot = smooth(1.1, 0.8, np.hypot((np.abs(x) - 0.034) / 0.0038, (t.l - 0.45) / 0.30)) * smooth(0.6, 0.4, t.k)
        c = mix(c, tip, 0.95 * spot)
        under = smooth(-0.35, -0.65, t.up)
        c = mix(c, rgb("#a48c70"), 0.7 * under)
        return Skin(c, (0.00020 * (fine - 0.5) + 0.0004 * smooth(0.4, 0.1, f1)) * (1.0 - under) - 0.0005 * fold, rough=0.40)

    def blade_skin(t):
        soft = smooth(0.30, 0.44, t.r + 0.07 * np.abs(t.q))
        c, h = armour(t.g, t.r * 0.050, 41 + int(t.own[0, 0]), 0.0030)
        ribs = 0.5 + 0.5 * np.cos(t.q * (34.0 + 12.0 * t.r))
        far = mix(blade, blade * 0.45, smooth(0.35, 0.85, t.r)) * (0.75 + 0.45 * ribs)[..., None]
        far = mix(far, rim, 0.80 * np.maximum(smooth(0.93, 0.98, t.r), smooth(0.94, 0.99, np.abs(t.q)) * soft))
        c = mix(c, far, soft)
        return Skin(c, h * (1.0 - soft) + 0.00025 * ribs * soft, thin=0.30 * soft, rough=0.45)

    def leg_skin(t):
        x, y = t.m, t.a * 0.034
        fine = fbm(x / 0.006, y / 0.0025, 0.0, 71, 3)
        c = mix(thigh * 1.25, deep, np.clip(0.40 + 1.2 * (fine - 0.5), 0.0, 1.0))
        c = mix(c, second, 0.75 * smooth(0.06, 0.02, np.abs(t.a - 0.57)) * smooth(0.7, 0.3, t.k))
        # pale stripes from end to end of each piece, a little frayed
        worn = smooth(0.25, 0.45, noise(x / 0.0060, y / 0.002, 0.0, 73))
        for at, w in ((0.20, 0.016), (0.46, 0.021), (0.69, 0.016), (0.93, 0.022)):
            line = smooth(w, w * 0.40, np.abs(t.a - at - 0.012 * np.sin(x / 0.011)) + 0.008 * (fine - 0.5)) * smooth(2.9, 2.4, t.k)
            c = mix(c, stripe, 0.85 * line * (0.45 + 0.55 * worn))
        # the ends of the pieces, ochre and pale
        end = smooth(0.90, 0.99, t.l) + smooth(0.08, 0.02, t.l) * (t.k > 0.5) + 0.75 * (np.abs(t.k - 1.0) < 0.5) * smooth(0.45, 0.75, noise(x / 0.004, y / 0.004, 0.0, 75))
        c = mix(c, mix(thorn, stripe, 0.55), 0.80 * np.clip(end, 0.0, 1.0))
        far = np.maximum(smooth(2.5, 3.0, t.k), smooth(0.35, 0.95, t.l) * (np.abs(t.k - 2.0) < 0.5))
        c = mix(c, foot * (0.75 + 0.5 * fine)[..., None], 0.92 * far)
        c = c * (1.0 - 0.90 * smooth(0.25, 0.75, t.skin))[..., None]
        return Skin(c, 0.00015 * (fine - 0.5), rough=mix(0.34, 0.60, far))

    def brush_skin(t):
        hair = noise(t.r * 34.0 + 5.0 * np.abs(t.q), t.q * 1.2, 0.0, 78)
        a = smooth(0.42, 0.54, hair) * smooth(1.0, 0.55, np.abs(t.q) + 0.35 * (1.0 - noise(t.r * 60.0, t.q, 0.0, 79)))
        return Skin(mix(foot * 0.65, mix(foot, thorn, 0.6) * 1.15, np.abs(t.q)), 0.0, alpha=np.maximum(a, 0.0), rough=0.8, thin=0.3)

    def thorn_skin(t):
        return Skin(mix(mix(deep, thorn, smooth(0.02, 0.28, t.r)), tip, smooth(0.62, 0.95, t.r)), 0.0, rough=0.42)

    def stem_skin(t):
        x, y = t.m, t.a * 0.064
        fine = fbm(x / 0.0045, y / 0.0045, 0.0, 91, 4)
        c = mix(stem, mix(deep, warm, 0.4), np.clip(0.30 + 1.6 * (fine - 0.45), 0.0, 1.0))
        f1, _, who, _, _ = cells(x / 0.0036, y / 0.0036, 93, 0.8)
        c = mix(c, mix(thorn, tip, 0.35), 0.8 * smooth(0.32, 0.16, f1) * smooth(0.55, 0.75, who))
        end = smooth(0.84, 0.97, t.l) + 0.8 * smooth(0.10, 0.02, t.l)
        c = mix(c, mix(thorn, tip, 0.30), 0.70 * np.clip(end, 0.0, 1.0) * smooth(0.25, 0.5, noise(x / 0.003, y / 0.003, 0.0, 94)))
        # blue where the two stems nearly touch
        c = mix(c, rgb("#4d6da6") if red else rgb("#56708a"), 0.75 * smooth(0.5, 0.2, t.k + t.l * 0.4) * smooth(0.16, 0.08, np.abs(t.a - 0.71)))
        c = c * (1.0 - 0.88 * smooth(0.25, 0.75, t.skin))[..., None]
        return Skin(c, 0.0006 * smooth(0.40, 0.10, f1) * smooth(0.55, 0.75, who) + 0.0002 * (fine - 0.5), rough=0.48)

    def ringed(r, around):
        rings = 0.5 + 0.5 * np.cos(r * TAU * 110.0)
        c = mix(whip * 0.62, whip * 1.35, 0.60 * rings + 0.40 * noise(r * 60.0, around, 0.0, 95))
        return mix(c, stripe * 0.85, 0.30 * smooth(0.75, 1.0, rings) * (1.0 - 0.6 * r)), rings

    def whip_skin(t):
        c, rings = ringed(t.r, t.a * 6.0)
        return Skin(c, 0.0002 * rings, rough=0.6)

    def teeth_skin(t):
        x = t.r * 74.0 - np.floor(t.r * 74.0)
        out = np.abs(t.q)
        a = (x + 0.35 * out < 0.62 - 0.55 * smooth(0.70, 1.0, out)) & (t.r < 0.96)
        return Skin(mix(ringed(t.r, t.q * 2.0)[0], rgb("#d9b071"), 0.7), 0.0, alpha=a.astype(float), rough=0.6)

    def horn_skin(t):
        bands = smooth(0.66, 0.74, 0.5 + 0.5 * np.cos(t.r * TAU * 3.0 + 0.6))
        return Skin(mix(mix(deep, foot, 0.50), stripe * 1.1, 0.92 * bands), 0.0, rough=0.45)

    def eye_skin(t):
        return Skin(mix(rgb("#120a0c"), rgb("#4a2a2e"), smooth(0.45, 0.95, t.r)), 0.0, rough=0.10)

    surface = carapace(f, shell_skin)
    thorns = spines(f, surface, 5 if red else 9, thorn_skin)
    abdomen(f, ring_skin)
    fan(f, blade_skin)
    joints = lobster_legs(f, leg_skin, brush_skin, thorns)
    # the feet of its mouth, folded before it
    j = np.array([[0.0085, 0.1020, 0.0250], [0.0135, 0.1275, 0.0265], [0.0125, 0.1330, 0.0290], [0.0085, 0.1390, 0.0385], [0.0055, 0.1370, 0.0465]])
    P, N, maps, u = jointed(j, thicker(LIMB, 0.72), [np.array([0.0, 0.4, 1.0])] * 4, 8, 0.90)
    piece(f, next(p for p, _ in f.model.patches if p.name == "leg"), leg_skin, P, N, 0.0, 0.0, 0.0)
    antennae(f, thorns, stem_skin, whip_skin, teeth_skin, horn_skin)
    eyes(f, eye_skin, mix(deep, warm, 0.6))
    f.model.save()
    write_rig(name, joints, horn=STEM[0], whip=STEM[-1], tail=np.array([0.0, BACK, 0.040]), tail_long=BACK - FAN_END)


# --------------------------------------------------------------------- zayapa ---

#          from its front to its back: half its width, the top and the edge of its shell (m)
DISC = [[0.0, 0.0175, 0.0436, 0.0385], [0.05, 0.0225, 0.0452, 0.0374], [0.10, 0.0272, 0.0463, 0.0367], [0.18, 0.0318, 0.0474, 0.0362], [0.30, 0.0368, 0.0485, 0.0358], [0.50, 0.0400, 0.0490, 0.0355],
        [0.65, 0.0390, 0.0484, 0.0352], [0.78, 0.0350, 0.0469, 0.0348], [0.90, 0.0270, 0.0441, 0.0342], [1.0, 0.0185, 0.0402, 0.0336]]
LONG = 0.0336                       # half its length
UNDER, MOUTH = 0.0215, 0.0320
#           hip                       ahead   size
WALKERS = [((0.0215, 0.0190, 0.0262), 44.0, 0.88), ((0.0260, 0.0070, 0.0262), 17.0, 1.00), ((0.0262, -0.0060, 0.0262), -10.0, 1.02), ((0.0225, -0.0180, 0.0262), -38.0, 0.90)]
THIGHS, SLOPES = (0.047, 0.0165, 0.0240, 0.0125), (14.0, -30.0, -50.0, -60.0)
PLANK = [
    [[0.0, .0036, .0036, .0024], [0.06, .0055, .0052, .0031], [0.24, .0082, .0078, .0037], [0.55, .0102, .0094, .0039], [0.82, .0106, .0092, .0038], [0.95, .0102, .0080, .0036], [1.0, .0094, .0072, .0032]],
    [[0.0, .0040, .0038, .0025], [0.15, .0056, .0050, .0033], [0.55, .0062, .0053, .0036], [0.92, .0061, .0050, .0035], [1.0, .0055, .0045, .0031]],
    [[0.0, .0036, .0034, .0024], [0.10, .0046, .0041, .0029], [0.50, .0047, .0043, .0029], [0.92, .0050, .0045, .0028], [1.0, .0044, .0040, .0024]],
    [[0.0, .0030, .0029, .0019], [0.14, .0035, .0034, .0022], [0.60, .0023, .0024, .0015], [1.0, .0002, .0002, .0002]],
]
SKY, FLAME, BLOOD, HONEY, OLIVE, MAROON, LEMON = rgb("#8eaec2"), rgb("#b4490f"), rgb("#8a1a12"), rgb("#bd7c1c"), rgb("#96822f"), rgb("#4f2010"), rgb("#d9b250")
HIDE = rgb("#17110c")               # the skin of a joint


def furrow_at(s):
    """How far from the middle of its back the two long furrows run."""
    return 0.0125 - 0.0065 * smooth(0.40, 0.75, s)


def disc(f):
    s = np.concatenate([[-0.04, -0.03, -0.02, -0.01, 0.0], np.linspace(0.02, 0.985, 23), [1.0, 1.0, 1.0]])
    t = np.linspace(-1.0, 1.0, 37)
    sat = np.clip(s, 0.0, 1.0)
    wide, top, edge = curve(DISC, sat).T
    S, T = grid(sat, t)
    W, H, E = wide[:, None], top[:, None], edge[:, None]
    a = T * math.pi
    sn, cs = np.sin(a), np.cos(a)
    x = W * np.sign(sn) * np.where(cs > 0.0, np.abs(sn) ** 0.62, np.abs(sn) ** 1.10)
    low = UNDER + (MOUTH - 0.007 - UNDER) * smooth(0.10, 0.0, S)
    z = np.where(cs > 0.0, E + (H - E) * np.abs(cs) ** 0.72, E - (E - low) * np.abs(cs) ** 0.78)
    back = smooth(0.0, 0.35, cs)
    r = np.abs(x)
    # the swellings of its back: two behind the front, one in the middle, one over each gill
    for sx, sy, wx, wy, k in ((0.0085, 0.13, 0.0065, 0.060, 0.0012), (0.0, 0.42, 0.0110, 0.10, 0.0014), (0.0235, 0.55, 0.0110, 0.22, 0.0016), (0.0, 0.74, 0.0060, 0.10, 0.0011)):
        z = z + back * k * np.exp(-((r - sx) / wx) ** 2 - ((S - sy) / wy) ** 2)
    z = z - back * 0.0012 * np.exp(-((r - furrow_at(S)) / 0.0020) ** 2) * smooth(0.25, 0.45, S) * smooth(0.92, 0.78, S)
    y = LONG - 2.0 * LONG * S
    # its face goes straight down from the front, and is hollow where the mouth is
    for k, (scale, inward) in enumerate(((0.06, 0.0052), (0.40, 0.0044), (0.76, 0.0024), (0.94, 0.0006))):
        x[k], z[k], y[k] = x[k] * scale, 0.0345 + (z[k] - 0.0345) * scale, y[k] - inward
    for k, (scale, out) in ((-2, (0.75, 0.0012)), (-1, (0.10, 0.0016))):
        x[k], z[k], y[k] = x[k] * scale, 0.0330 + (z[k] - 0.0330) * scale, y[k] - out
    P = np.stack([x, y, z], axis=-1)
    f.model.sheet(Patch("disc", P, (560, 660), u=np.concatenate([np.linspace(0.0, 0.14, 5), np.linspace(0.16, 0.97, 23), [0.98, 0.99, 1.0]]), N=grid_normals(P),
                        s=S, raw=np.tile(s[:, None], (1, len(t))), g=across(P), up=cs), disc_skin)


def disc_skin(t):
    x, y, z = t.P[..., 0], t.P[..., 1], t.P[..., 2]
    r = np.abs(x)
    big = fbm(x / 0.016, y / 0.016, 0.0, 3, 4)
    fine = fbm(x / 0.0022, y / 0.0022, 0.0, 5, 3)
    # honey and olive ahead and in the middle, browner at its sides and flame toward the back
    c = mix(HONEY, OLIVE, smooth(0.40, 0.70, big) * smooth(-0.006, 0.026, y))
    c = mix(c, FLAME, 0.62 * np.clip(smooth(0.014, 0.036, r + 0.008 * (big - 0.5)) * 0.7 + smooth(0.004, -0.030, y), 0.0, 1.0))
    c = c * (0.74 + 0.52 * fine)[..., None]
    # the ridges across its sides, a pale crest and behind it a band that starts maroon
    line = (y - 0.30 * r + 9.0 * np.maximum(r - 0.022, 0.0) ** 2 + 0.0016 * (noise(x / 0.012, y / 0.012, 0.0, 8) - 0.5)) / 0.0058
    p = 1.0 - (line - np.floor(line))                                   # 0 at the crest, going back
    sides = smooth(0.0095, 0.0165, r + 0.003 * (big - 0.5)) * smooth(0.034, 0.024, y + 0.25 * r)
    band = smooth(0.0, 0.10, p) * smooth(0.95, 0.30, p)
    c = mix(c, MAROON, sides * band * (0.42 + 0.42 * smooth(-0.022, 0.014, y)))
    crest = np.exp(-(np.minimum(p, 1.0 - p) / 0.055) ** 2)
    c = mix(c, LEMON, 0.50 * sides * crest)
    # freckles, and toward the front small white blots each in a violet ring
    f1, _, who, _, _ = cells(x / 0.0021, y / 0.0021, 13, 0.85)
    c = mix(c, LEMON, 0.45 * smooth(0.30, 0.16, f1) * smooth(0.72, 0.90, who + 0.20 * smooth(0.0, 0.03, y)))
    f1, _, who, _, _ = cells(x / 0.0025, y / 0.0025, 19, 0.75)
    some = (who > 0.70) * smooth(0.66, 0.74, noise(x / 0.0065, y / 0.0065, 0.0, 21) + 0.14 * smooth(0.0, 0.030, y))
    c = mix(c, rgb("#33203f"), 0.90 * some * smooth(0.42, 0.34, f1))
    c = mix(c, rgb("#e9e4ea"), 0.95 * some * smooth(0.25, 0.18, f1))
    # the two furrows of the middle
    furrow = np.exp(-((r - furrow_at(t.s)) / 0.0008) ** 2) * smooth(0.36, 0.48, t.s) * smooth(0.90, 0.80, t.s)
    c = c * (1.0 - 0.45 * furrow)[..., None]
    # below: the pale blue of its belly and its cheeks, combed with fine lines
    low = np.maximum(smooth(0.06, -0.10, t.up), smooth(-0.002, -0.012, t.raw))
    sky = mix(SKY, rgb("#dfe6e2"), smooth(0.35, 0.75, fbm(x / 0.012, z / 0.008, y / 0.012, 17, 3)))
    comb = 0.5 + 0.5 * np.cos((y + 0.8 * r + 0.001 * fine) / 0.00115 * TAU)
    sky = mix(sky, rgb("#54708a"), 0.38 * smooth(0.55, 0.05, comb) * smooth(0.012, 0.020, r))
    sky = mix(sky, HONEY * 0.8, np.clip(0.60 * smooth(0.0155, 0.0190, r) * smooth(0.62, 0.70, noise(x / 0.0075, z / 0.0075, 0.0, 25)) + 0.60 * smooth(0.0, -0.030, y), 0.0, 1.0))
    # the ridge under the eye that ends in the corner of the mouth
    ridge = np.abs(z - (0.0312 + 0.10 * (r - 0.012)))
    sky = mix(sky, LEMON * 0.75, 0.80 * smooth(0.0011, 0.0005, ridge) * smooth(0.010, 0.013, r) * smooth(0.010, 0.022, y))
    sky = sky * (1.0 - 0.40 * smooth(0.0012, 0.0004, np.abs(z - (0.0298 + 0.10 * (r - 0.012)))) * smooth(0.010, 0.013, r) * smooth(0.010, 0.022, y))[..., None]
    c = mix(c, sky, low)
    orbit = smooth(0.0240, 0.0205, r) * smooth(0.0332, 0.0350, z) * smooth(0.024, 0.028, y) * smooth(-0.0005, -0.006, t.raw)
    c = mix(c, rgb("#5a3a1a"), 0.92 * orbit)
    # the yellow line along the edge of its shell, and the shade under it
    c = mix(c, LEMON * 0.9, 0.75 * np.exp(-((t.up - 0.10) / 0.07) ** 2) * smooth(0.0, 0.05, t.s))
    c = c * (1.0 - 0.45 * np.exp(-((t.up + 0.16) / 0.07) ** 2) * smooth(-0.002, 0.03, t.s))[..., None]
    # its face, under the plate of the front: the feet of its mouth close it like two doors, as
    # blue as the cheeks, with a gap between them that shows the brown jaws; hairs along it
    face = smooth(-0.006, -0.014, t.raw)
    ragged = 0.0009 * (noise(x / 0.0007, z / 0.0050, 0.0, 23) - 0.5)
    gap = 0.0009 + 0.0030 * smooth(0.0250, 0.0310, z)                    # wider toward the front
    tooth = face * smooth(gap + 0.0007, gap, r + ragged) * smooth(0.0225, 0.0240, z)
    seam = face * np.exp(-((r + 0.5 * ragged - 0.0066 - 0.18 * (z - 0.0270)) / 0.00032) ** 2) * smooth(0.0225, 0.0240, z)
    c = c * (1.0 - 0.30 * face * smooth(0.0290, 0.0325, z) * smooth(0.0150, 0.0120, r))[..., None]
    c = mix(c, mix(rgb("#4a3322"), rgb("#1d1410"), noise(x / 0.0009, z / 0.0030, 0.0, 24)), np.clip(0.92 * tooth + 0.62 * seam, 0.0, 1.0))
    h = 0.00050 * sides * smooth(1.0, 0.0, p) * smooth(0.0, 0.06, p) + 0.00025 * (fine - 0.5) - 0.0004 * furrow - 0.0005 * tooth - 0.0003 * seam + 0.00012 * comb * low * (1.0 - face)
    return Skin(c, h, rough=mix(0.32, 0.45, low))


def front_plate(f):
    """The broad plate between its eyes, bent down like the peak of a cap, with four knobs above."""
    D, Q = grid(np.array([0.0, 0.10, 0.22, 0.34, 0.50, 0.68, 0.85, 0.96, 1.0]), np.linspace(-1.0, 1.0, 21))
    x = 0.0158 * Q * (1.0 - 0.07 * D)
    foot = 0.0310 + 0.0032 * np.abs(Q) ** 2.2
    z = 0.0460 + (foot - 0.0460) * smooth(0.0, 1.0, D * 0.90 + 0.05) - 0.0022 * np.abs(Q) ** 3.0 * (1.0 - D)
    y = LONG + 0.0008 - 0.0090 * (1.0 - smooth(0.0, 0.42, D)) + 0.0016 * np.sin(D * math.pi) - 0.0017 * np.abs(Q) ** 3.5
    knob = sum(np.exp(-((Q - q) / 0.17) ** 2 - ((D - 0.20) / 0.10) ** 2) for q in (-0.72, -0.26, 0.26, 0.72))
    z, y = z + 0.0013 * knob, y + 0.0015 * knob
    z[-1], y[-1] = z[-1] + 0.0009, y[-1] - 0.0024                         # its lower rim has a thickness
    P = np.stack([x, y, z], axis=-1)
    N = grid_normals(P)
    N = N * (1.0 if np.sum(N[..., 1]) > 0.0 else -1.0)
    f.model.sheet(Patch("front", P, (150, 260), u=np.array([0.0, 0.12, 0.25, 0.37, 0.52, 0.69, 0.85, 0.95, 1.0]), N=N, down=D, q=Q), front_skin)


def front_skin(t):
    x = t.P[..., 0]
    fine = fbm(x / 0.0022, t.P[..., 2] / 0.0022, 0.0, 61, 3)
    big = fbm(x / 0.007, t.down * 2.2, 0.0, 62, 3)
    c = mix(rgb("#b98f38"), rgb("#9c7a2a"), smooth(0.40, 0.70, big)) * (0.86 + 0.28 * fine)[..., None]
    c = mix(c, HONEY * 0.82, 0.70 * smooth(0.30, 0.10, t.down))
    f1, _, who, _, _ = cells(x / 0.0019, t.down * 9.0, 63, 0.8)
    c = mix(c, rgb("#5b4418"), 0.55 * smooth(0.32, 0.18, f1) * smooth(0.60, 0.80, who) * smooth(0.55, 0.35, t.down))
    c = c * (1.0 - 0.18 * np.exp(-(x / 0.0004) ** 2) * smooth(0.15, 0.30, t.down))[..., None]
    c = mix(c, LEMON, 0.75 * smooth(0.90, 0.955, t.down) * smooth(1.0, 0.975, t.down))
    return Skin(c * (1.0 - 0.6 * smooth(0.975, 1.0, t.down))[..., None], 0.00025 * (fine - 0.5), rough=0.34)


def crab_legs(f, thorns):
    patch, hair, joints = None, None, []
    lean = unit(np.array([0.0, 0.42, 1.0]))                # the planks stand on edge, their crest a little ahead
    for i, (hip, turn, size) in enumerate(WALKERS):
        j = steps(hip, turn, [v * size for v in THIGHS], SLOPES)
        joints.append(j)
        P, N, maps, u = jointed(j, thicker(PLANK, size), [lean] * 4, 12, 0.80)
        if patch is None:
            patch = Patch("leg", P, (600, 180), u=u, N=N, **maps)
        code = LEG + i / 8.0
        other = code + 1.0 / 16.0
        piece(f, patch, step_skin, P, N, (maps["k"] > 0.5).astype(float), code, other)
        # the teeth at the end of the thigh
        T = unit(j[1] - j[0])
        top = unit(lean - T * np.dot(lean, T))
        thorns.add(j[1] - T * 0.0042 * size + top * 0.0090 * size, T * 1.2 + top, 0.0052 * size, 0.0013, code=code, other=other)
        thorns.add(j[1] - T * 0.0030 * size - top * 0.0066 * size, T * 1.6 - top * 0.6, 0.0040 * size, 0.0012, code=code, other=other)
        # bristles along the lower edge of the last two pieces, dark spines at the very end
        rows = []
        for k, l in ((2, 0.10), (2, 0.50), (2, 0.95), (3, 0.10), (3, 0.55), (3, 0.98)):
            T = unit(j[k + 1] - j[k])
            top = unit(lean - T * np.dot(lean, T))
            low = np.interp(l, [r[0] for r in PLANK[k]], [r[2] for r in PLANK[k]]) * size
            root = j[k] + (j[k + 1] - j[k]) * l - top * low * 0.86
            rows.append([root, root - top * 0.0062 * size * (1.0 if k == 2 else 0.60 - 0.35 * l) + T * 0.0022 * size])
        P = np.array(rows)
        N = np.tile(np.cross(unit(P[-1, 0] - P[0, 0]), lean), (6, 2, 1))
        if hair is None:
            hair = Patch("bristle", P, (190, 50), u=np.array([0.0, 0.30, 0.62, 0.70, 0.85, 1.0]), N=N, out=np.tile([0.0, 1.0], (6, 1)))
        piece(f, hair, bristle_skin, P, N, 1.0, code, other)
    return joints


def bristle_skin(t):
    x = t.U * 17.0 + 0.9 * t.out ** 2
    i = np.floor(x)
    own = noise(i * 7.31, i * 0.0 + 3.3, 0.0, 65)
    far = smooth(0.66, 0.70, t.U)
    long = mix(0.55 + 0.45 * own, 0.95, far)
    thin = mix(0.17, 0.30, far) * (1.0 - 0.85 * t.out / long)
    a = (np.abs(x - i - 0.5) < thin) & (t.out < long) & ((own > 0.28) | (far > 0.5))
    return Skin(mix(rgb("#c9a14e"), rgb("#241307"), far), 0.0, alpha=a.astype(float), rough=0.5)


def step_skin(t):
    x, y = t.m, t.a * 0.040
    fine = fbm(x / 0.0030, y / 0.0022, 0.0, 31, 3)
    big = fbm(x / 0.012, y / 0.010, 0.0, 33, 3)
    last = np.abs(t.k - 3.0) < 0.5
    skin = smooth(0.25, 0.75, t.skin)
    c = mix(FLAME, BLOOD, np.clip(0.18 + 1.5 * (big - 0.45) + 0.25 * smooth(0.5, 1.5, t.k), 0.0, 1.0)) * (0.76 + 0.50 * fine)[..., None]
    thigh = smooth(0.6, 0.4, t.k)
    # short broken scales across the broad faces of the thigh, each with a dark edge
    f1, f2, _, _, _ = cells(x / 0.0021 + 0.7 * noise(x / 0.006, y / 0.004, 0.0, 35), y / 0.0062, 36, 0.80)
    dash = smooth(0.62, 0.74, noise(x / 0.00075, y / 0.0042, 0.0, 34)) * smooth(0.40, 0.62, noise(x / 0.007, y / 0.006, 0.0, 40))
    c = c * (1.0 - thigh * smooth(0.10, 0.22, t.l) * (0.10 * smooth(0.14, 0.04, f2 - f1) + 0.34 * dash))[..., None]
    c = mix(c, MAROON, 0.34 * thigh * smooth(0.50, 0.80, big))
    g1, _, own, _, _ = cells(x / 0.0030, y / 0.0030, 37, 0.85)
    c = mix(c, LEMON, 0.55 * smooth(0.24, 0.12, g1) * smooth(0.78, 0.90, own) * (~last))
    # the face that looks ahead is pale blue near the body
    blue = thigh * smooth(0.58, 0.66, t.a) * smooth(0.98, 0.93, t.a) * smooth(0.72, 0.42, t.l + 0.25 * (big - 0.5)) * smooth(0.34, 0.50, noise(x / 0.010, y / 0.006, 0.0, 39))
    c = mix(c, mix(SKY, rgb("#dbe4e2"), fine), 0.85 * blue)
    # its feet go from honey to lemon and end in a dark point; the rims of the joints are lemon
    c = mix(c, HONEY, 0.60 * np.maximum(smooth(0.30, 1.0, t.l) * (np.abs(t.k - 2.0) < 0.5), last))
    c = mix(c, LEMON * 0.8, 0.55 * last)
    c = mix(c, rgb("#1f0f07"), last * smooth(0.62, 0.86, t.l))
    c = mix(c, LEMON * 0.95, 0.55 * smooth(0.955, 0.985, t.l) * (~last))
    c = mix(c, HIDE, 0.95 * skin)
    return Skin(c, 0.00022 * (fine - 0.5) + 0.00012 * thigh * smooth(0.04, 0.20, f2 - f1) + 0.0002 * smooth(0.35, 0.1, g1) * (own > 0.7), rough=mix(0.30, 0.9, skin))


ARM = np.array([[0.0150, 0.0230, 0.0275], [0.0282, 0.0322, 0.0296], [0.0300, 0.0420, 0.0236], [0.0168, 0.0500, 0.0140]])
FIST = [
    [[0.0, .0030, .0030, .0030], [0.25, .0052, .0050, .0046], [0.85, .0058, .0054, .0050], [1.0, .0050, .0046, .0044]],
    [[0.0, .0036, .0036, .0036], [0.20, .0060, .0054, .0052], [0.60, .0068, .0058, .0058], [0.92, .0062, .0054, .0054], [1.0, .0054, .0048, .0048]],
    [[0.0, .0046, .0044, .0038], [0.10, .0072, .0066, .0050], [0.40, .0094, .0084, .0063], [0.70, .0092, .0084, .0063], [0.90, .0074, .0072, .0054], [1.0, .0050, .0052, .0040]],
]


def claws(f, thorns):
    """Its claws: short and stout, with fingers hollow at the tip like a pair of spoons."""
    crests = [UP, np.array([0.30, 0.40, 1.0]), np.array([0.25, 0.35, 1.0])]
    P, N, maps, u = jointed(ARM, FIST, crests, 12, 0.95)
    turn = np.clip((maps["k"] + maps["l"]) / 2.0, 0.0, 1.0) ** 1.5
    piece(f, Patch("claw", P, (320, 200), u=u, N=N, **maps), claw_skin, P, N, turn, CLAW, CLAW)
    patch = None
    for root, mid, tip, wide in (((0.0188, 0.0502, 0.0196), (0.0118, 0.0548, 0.0184), (0.0050, 0.0538, 0.0112), 0.0046), ((0.0204, 0.0474, 0.0112), (0.0126, 0.0526, 0.0066), (0.0052, 0.0534, 0.0090), 0.0048)):
        pts = path([root, mid, tip], 8)
        r = np.linspace(0.0, 1.0, 8)
        thick = wide * np.interp(r, [0.0, 0.25, 0.72, 0.86, 1.0], [1.15, 1.05, 0.74, 0.62, 0.03])
        P, N, R, A = rounded(pts, thick * 0.92, thick, np.tile(UP, (8, 1)), 8)
        if patch is None:
            patch = Patch("finger", P, (80, 56), N=N, r=R, a=A)
        piece(f, patch, finger_skin, P, N, 1.0, CLAW, CLAW)
        for l in (0.42, 0.62):                               # blunt teeth where they meet
            p = np.array([np.interp(l * 7, np.arange(8), pts[:, c]) for c in range(3)])
            way = np.array([0.0, 0.0, -1.0 if root[2] > 0.012 else 1.0])
            thorns.add(p + way * np.interp(l, r, thick) * 0.7, way, 0.0030, 0.0011, sway=1.0, code=CLAW, other=CLAW)
    for foot, way, long in (((0.0250, 0.0412, 0.0270), (-1.0, 0.45, 0.25), 0.0052), ((0.0268, 0.0345, 0.0338), (-0.5, 0.5, 0.8), 0.0034)):
        thorns.add(foot, way, long, 0.0020, sway=0.35, code=CLAW, other=CLAW)


def claw_skin(t):
    x, y = t.m, t.a * 0.046
    fine = fbm(x / 0.0026, y / 0.0026, 0.0, 51, 3)
    big = fbm(x / 0.009, y / 0.009, 0.0, 53, 3)
    skin = smooth(0.25, 0.75, t.skin)
    c = mix(rgb("#96200f"), rgb("#561009"), np.clip(0.25 + 1.6 * (big - 0.45), 0.0, 1.0)) * (0.76 + 0.50 * fine)[..., None]
    f1, _, who, _, _ = cells(x / 0.0017, y / 0.0017, 55, 0.80)
    knob = np.clip(1.0 - (f1 / 0.32) ** 2, 0.0, 1.0) * (who > 0.62) * smooth(0.35, 0.60, noise(x / 0.007, y / 0.007, 0.0, 56))
    c = mix(c, rgb("#b5502c"), 0.38 * knob)
    # low ridges along the palm
    ridges = 0.5 + 0.5 * np.cos((y + 0.35 * x) / 0.0052 * TAU)
    c = c * (0.86 + 0.20 * ridges)[..., None]
    c = mix(c, mix(SKY, HONEY, big), 0.80 * smooth(0.35, 0.05, t.k + t.l * 0.5))
    c = mix(c, LEMON, 0.62 * smooth(0.93, 0.98, t.l) * (t.k < 1.5))
    c = mix(c, HIDE, 0.95 * skin)
    return Skin(c, 0.00022 * knob + 0.00030 * ridges + 0.0002 * (fine - 0.5), rough=mix(0.27, 0.9, skin))


def finger_skin(t):
    fine = fbm(t.r * 5.0, t.a * 12.0, 0.0, 57, 3)
    c = mix(rgb("#93200f"), rgb("#5c120a"), fine)
    c = mix(c, rgb("#cda688"), smooth(0.84, 0.98, t.r + 0.10 * (fine - 0.5)))
    return Skin(c, 0.0003 * (fine - 0.5), rough=0.28)


def zayapa():
    """Sally Lightfoot crab, a shell of 8 cm: a flat disc, orange and honey with a few pale
    ridges on each side, the face and the belly pale blue, thighs like planks set on edge and
    small blood red claws."""
    f = Shell("zayapa", (1024, 1024))
    disc(f)
    front_plate(f)
    thorns = Thorns(f, lambda t: Skin(mix(FLAME * 0.8, LEMON, smooth(0.35, 0.95, t.r)), 0.0, rough=0.35))
    # two teeth on each side of its shell, behind the eye
    for sv in (0.105, 0.185):
        w, _, e = curve(DISC, np.array([sv]))[0]
        thorns.add((w * 0.985, LONG - 2.0 * LONG * sv, e + 0.0010), (0.45, 1.0, 0.22), 0.0066, 0.0019)
    joints = crab_legs(f, thorns)
    claws(f, thorns)
    centre, look = np.array([0.0192, 0.0338, 0.0406]), unit(np.array([0.60, 0.74, 0.28]))
    pts = path([[0.0150, 0.0270, 0.0372], [0.0180, 0.0305, 0.0392], centre], 5)
    r = np.array([0.0026, 0.0029, 0.0032, 0.0033, 0.0029])
    P, N, R, A = rounded(pts, r, r * 1.15, np.tile(UP, (5, 1)), 8)
    piece(f, Patch("stalk", P, (40, 44), N=N, r=R, a=A), lambda t: Skin(mix(HONEY, OLIVE, noise(t.r * 4.0, t.a * 6.0, 0.0, 71)) * 0.9, 0.0, rough=0.35), P, N, 0.0, 0.0, 0.0)
    P, N, R, A = ball(centre, look, 0.0029, 6, 11, 118.0, 1.42)

    def eye_skin(t):
        c = mix(rgb("#5c4a55"), rgb("#94818b"), smooth(0.25, 0.85, t.r + 0.16 * noise(t.a * 22.0, t.r * 14.0, 0.0, 7)))
        return Skin(mix(c, OLIVE, smooth(0.92, 1.0, t.r)), 0.0, rough=0.12)

    piece(f, Patch("eye", P, (52, 52), N=N, r=R, a=A), eye_skin, P, N, 0.0, 0.0, 0.0)
    f.model.save()
    write_rig("zayapa", joints, claw=ARM[0])


SPECIES = {"spiny_lobster_red": lambda: lobster("spiny_lobster_red"), "spiny_lobster_green": lambda: lobster("spiny_lobster_green"), "zayapa": zayapa}
