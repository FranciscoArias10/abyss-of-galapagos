"""The Galápagos octopus of make_fauna.py (Octopus oculifer): a body and eight arms without a
bone in them.

Nothing here has a place of its own in the model: every point is told by how far along one of
nine lines it lies and how far off it, and shaders/octopus.gdshader lays it along that line as
scripts/octopus_body.gd draws it. The lines are those of the arms, and one from the mouth
through the head to the end of the mantle. Off a line, x is its right, z the side away from the
suckers (of the body: the side of the arms that go first, where the eyes look over).
UV2, x: how far along its line (0..1), and y which one:
    ARM + i          arm i, clockwise from the front as seen from above
    WEB + i + w      the skin between arm i and the next one, w of the way across; its x and z
                     are where it leaves the arm, its y how far it sags
    BODY             the head and the mantle
    STIFF, EYE       what does not bend: lids and funnel, the eyes; y is how far on along the line
    HORN + h         papillae h / 0.9 * TALL high when the skin is raised
The skin is painted without its colours, which change: B of the look map is 0 on the lines of
the dark net between its pale patches and 1 in the middle of a patch, and alpha tells how much
of a texel takes part in it (0.5 nothing: eyes, suckers; 1 all of it).
"""
import math
import os

import numpy as np

from fauna_common import OUT, PAD, Model, Patch, Skin, _hash, curve, export_mesh, fbm, grid_normals, mix, noise, path, rgb, smooth, unit, write_png
from fauna_crab import piece
from fauna_shell import Shell, grid

TAU = math.tau
ARM, WEB, BODY, STIFF, EYE, HORN = 10.0, 20.0, 30.0, 31.0, 32.0, 33.0
TALL = 0.012                  # metres of the highest papilla
LONG = 0.32                   # of an arm
BEFORE, WHOLE = 0.005, 0.160  # of the line of the body: from the plane of the arms to the skin over them, and all of it
CROWN = 0.012                 # how far from the middle an arm begins

ARM_R = [[0, .0104], [.07, .0114], [.22, .0098], [.45, .0068], [.70, .0040], [.88, .0021], [1, .0006]]
#            z: along    wide    to the front, to the back
BODY_R = [[-.005, .0365, .0360, .0360], [-.002, .0325, .0320, .0320], [.002, .0265, .0262, .0262], [.008, .0226, .0222, .0222], [.016, .0208, .0206, .0204],
          [.026, .0202, .0204, .0194], [.036, .0200, .0192, .0192], [.044, .0216, .0196, .0222], [.054, .0260, .0226, .0268], [.068, .0308, .0268, .0304],
          [.084, .0344, .0302, .0328], [.100, .0355, .0314, .0326], [.116, .0336, .0298, .0296], [.132, .0276, .0246, .0236], [.146, .0172, .0156, .0144],
          [.153, .0082, .0076, .0070], [.155, .0002, .0002, .0002]]
EYE_AT = 0.029                # z of the eyes
EYE_LOOK = unit(np.array([1.0, -0.10, 0.34]))
PALE = rgb("#cfcac0")
SHOULDER = 7                  # rows of an arm with a painting of its own


def far(u):
    """How far along an arm (0..1) the joints of its line lie: closer together toward the tip."""
    return 1.0 - (1.0 - np.asarray(u, float)) ** 1.7


def joint(s):
    return 1.0 - np.maximum(1.0 - np.asarray(s, float), 0.0) ** (1.0 / 1.7)


def net(x, y, n, seed, jitter=0.86):
    """The patches of its skin, n of them round it: how far from the net between them (0..1),
    round where they have room, and a random number of each."""
    ix, iy = np.floor(x), np.floor(y)
    zero = np.zeros_like(ix)
    f1, f2, who = np.full(ix.shape, 9.0), np.full(ix.shape, 9.0), np.zeros_like(ix)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cx, cy = ix + dx, iy + dy
            k = np.mod(cx, n)
            px = cx + 0.5 + jitter * (_hash(k, cy, zero, seed) - 0.5)
            py = cy + 0.5 + jitter * (_hash(k, cy, zero + 1, seed) - 0.5)
            d = np.hypot(px - x, py - y)
            near = d < f1
            f2 = np.where(near, f1, np.minimum(f2, d))
            who = np.where(near, _hash(k, cy, zero + 2, seed), who)
            f1 = np.where(near, d, f1)
    return np.clip(np.minimum((f2 - f1) / 0.72, 1.44 - f1 / 0.46), 0.0, 1.0), who


def net3(x, y, z, seed, jitter=0.86):
    """The same through space: the patches of any skin that passes there."""
    ix, iy, iz = np.floor(x), np.floor(y), np.floor(z)
    f1, f2, who = np.full(ix.shape, 9.0), np.full(ix.shape, 9.0), np.zeros_like(ix)
    for dz in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                cx, cy, cz = ix + dx, iy + dy, iz + dz
                d = np.sqrt((cx + 0.5 + jitter * (_hash(cx, cy, cz, seed) - 0.5) - x) ** 2 + (cy + 0.5 + jitter * (_hash(cx, cy, cz, seed + 101) - 0.5) - y) ** 2
                            + (cz + 0.5 + jitter * (_hash(cx, cy, cz, seed + 202) - 0.5) - z) ** 2)
                near = d < f1
                f2 = np.where(near, f1, np.minimum(f2, d))
                who = np.where(near, _hash(cx, cy, cz, seed + 303), who)
                f1 = np.where(near, d, f1)
    return np.clip(np.minimum((f2 - f1) / 0.72, 1.60 - f1 / 0.50), 0.0, 1.0), who


def hide(x, y, n, seed, scale, warp=1.0, calm=0.0, z=None):
    """Its skin at x, y (patches, n of them round it), or at x, y, z in space: (tone, height in
    metres, field of the net). calm: 1 where it has no net."""
    k = 0.0 if z is None else z
    w = 0.26 * warp
    u = x + w * (fbm(x * 1.3, y * 1.3, k * 1.3, seed=seed + 1) - 0.5) * 2.0
    v = y + w * (fbm(x * 1.3, y * 1.3, k * 1.3, seed=seed + 2) - 0.5) * 2.0

    def patches(f, shift, own):
        return net(u * f + shift, v * f, n * f, seed + own) if z is None else net3(u * f + shift, v * f, z * f, seed + own)

    large, who = patches(1.0, 0.0, 0)
    # no two of the patches are the same size, and there are small ones in the gaps
    large = np.clip(large - 0.46 * np.maximum(who - 0.55, 0.0) / 0.45, 0.0, 1.0)
    small, some = patches(2.7, 0.37, 3)
    field = np.maximum(large, (0.66 * small - 0.20 * some) * smooth(0.34, 0.06, large))
    field = np.clip(field + 0.34 * (fbm(x * 0.33 + 5.0, y * 0.33, k * 0.33, seed=seed + 4, octaves=2) - 0.5) * smooth(0.0, 0.2, field), 0.0, 1.0)
    field = field * (1.0 - calm) + 0.60 * calm
    fine, own = patches(6.2, 0.0, 5)                                     # each patch is made of grains
    grain = fbm(x * 11.0, y * 11.0, k * 11.0, seed=seed + 7, octaves=3)
    speck = smooth(0.60, 0.74, noise(x * 21.0, y * 21.0, k * 21.0, seed=seed + 8))
    tone = PALE * (0.86 + 0.18 * who * (1.0 - calm) + 0.08 * calm + 0.08 * (own - 0.5))[..., None] * (0.84 + 0.16 * smooth(0.0, 0.28, fine))[..., None] \
        * (0.86 + 0.28 * grain)[..., None] * (1.0 - 0.16 * speck)[..., None]
    tone = mix(tone, tone * rgb("#f0dcb8") * 1.06, 0.35 * noise(x * 0.8, y * 0.8, k * 0.8, seed=seed + 9))
    up = smooth(0.0, 0.40, large) * (1.0 - calm) + calm
    h = scale * (0.060 * up * (1.0 - calm) + (0.3 + 0.7 * up) * (0.030 * smooth(0.0, 0.5, fine) + 0.030 * grain))
    return tone, h, field


CELL = 0.0076                 # metres of a patch where the arms, the web and the head meet


def crown(P, k, skin):
    """Round its crown, where eight arms, the web and the head run into each other, the net is
    one through all of them: it is taken from where each point lies in space (P, metres: to its
    right, up, to its front). k: how much of that (1), or of the skin of the part itself (0)."""
    tone, h, field = skin
    on = k > 0.0
    q = P[on] / CELL + 40.0
    a, b, c = hide(q[:, 0], q[:, 1], None, 61, 0.0095, z=q[:, 2])
    w = k[on]
    tone, h, field = tone.copy(), h.copy(), field.copy()
    tone[on] = mix(tone[on], a, w)
    h[on] = h[on] * (1.0 - w) + b * w
    field[on] = field[on] * (1.0 - w) + c * w
    return tone, h, field


def at_arm(i, s, x, z):
    """Where a point of arm i lies in the space of the crown, the arms spread out flat."""
    a = (i + 0.5) * TAU / 8.0
    on = CROWN + s * LONG
    return np.stack([on * math.sin(a) + x * math.cos(a), z, on * math.cos(a) - x * math.sin(a)], axis=-1)


# ------------------------------------------------------------------- arms ---

def arm_r(s):
    return curve(ARM_R, s)


def ring(r, a):
    """Round an arm: a in degrees, -90 between its suckers, 0 its right, 90 its back."""
    c, s = np.cos(np.radians(a)), np.sin(np.radians(a))
    return r * c, r * np.where(s >= 0.0, 0.96 * s, -0.64 * np.abs(s) ** 0.8)


def closed_normals(P):
    n = grid_normals(P[:, :-1], wrap=True)
    return np.concatenate([n, n[:, :1]], axis=1)


def outward(P, N, O):
    """Normals that look away from the points O."""
    return N * np.where(np.sum(N * (P - O), axis=-1, keepdims=True) < 0.0, -1.0, 1.0)


def arm_rows():
    U, A = grid(np.linspace(0.0, 1.0, 60), np.linspace(-90.0, 270.0, 17))
    S = far(U)
    r = arm_r(S)
    X, Z = ring(r, A)
    P = np.stack([X, S * LONG, Z], axis=-1)
    N = outward(P, closed_normals(P), np.stack([0 * X, S * LONG, 0 * Z], axis=-1))
    # the patches of its skin shrink with it
    run = np.interp(S, np.linspace(0, 1, 600), np.concatenate([[0.0], np.cumsum(LONG / 599 / np.maximum(arm_r(np.linspace(0, 1, 600)[1:]), .0013))]))
    return U, P, N, dict(s=S, a=A, r=r, run=run, x=X, z=Z)


def arm_skin(seed, i=None):
    def paint(t):
        a = np.radians(t.a)
        n = 8
        tone, h, field = hide(a / TAU * n + 40.0, t.run / 0.94, n, seed, t.r * 0.80)
        if i is not None:
            tone, h, field = crown(at_arm(i, t.s, t.x, t.z), 1.0 - smooth(0.075, 0.150, t.s), (tone, h, field))
        back = smooth(-34.0, 6.0, np.minimum(t.a, 180.0 - t.a))           # 0 between its suckers, 1 on its flanks and back
        flesh = mix(rgb("#b1938a"), rgb("#997674"), fbm(t.s * 160.0, a * 2.0, seed=seed + 3)) * (0.92 + 0.16 * noise(t.s * 700.0, a * 9.0, seed=seed + 4))[..., None]
        # where the arm is too thin for suckers of its own, they are painted
        thin = smooth(0.80, 0.86, t.s)
        row = np.abs(np.mod(t.run / 0.80 + 0.5 * (t.a > -90.0) * (t.a < 90.0), 1.0) - 0.5)
        dots = thin * (1.0 - smooth(0.20, 0.36, row)) * (1.0 - smooth(20.0, 42.0, np.abs(np.abs(np.mod(t.a + 90.0 + 180.0, 360.0) - 180.0) - 38.0)))
        flesh = mix(flesh, rgb("#cbb3a5"), dots)
        color = mix(flesh, tone, back)
        return Skin(color, h * back + 0.0004 * dots, alpha=0.5 + 0.5 * (0.36 + 0.64 * back), rough=0.42, silver=field * back + 0.5 * (1.0 - back))
    return paint


def arms(f):
    U, P, N, maps = arm_rows()
    near, rest = slice(0, SHOULDER), slice(SHOULDER - 1, None)
    long = [Patch("arm%d" % k, P[rest], (840, 220), N=N[rest], **{q: m[rest] for q, m in maps.items()}) for k in (0, 1)]
    for i in range(8):
        seed = (11, 47)[i % 2]
        own = Patch("shoulder%d" % i, P[near], (190, 220), N=N[near], **{q: m[near] for q, m in maps.items()})
        piece(f, own, arm_skin(seed, i), own.P, own.N, U[near], ARM + i)
        piece(f, long[i % 2], arm_skin(seed), P[rest], N[rest], U[rest], ARM + i)


def cup_skin(t):
    r = t.q
    lip = np.exp(-((r - 0.70) / 0.15) ** 2)
    c = mix(rgb("#a47a6e"), rgb("#c8a090"), smooth(0.0, 0.45, r))
    c = mix(rgb("#6a4640"), c, smooth(0.02, 0.20, r))
    c = mix(c, rgb("#cab2a3"), lip)
    c = mix(c, rgb("#967069"), smooth(0.84, 1.0, r))
    folds = 0.5 + 0.5 * np.cos(t.w * TAU * 14.0)
    c = c * (1.0 - 0.06 * folds * smooth(0.15, 0.4, r) * (1.0 - smooth(0.62, 0.78, r)))[..., None]
    return Skin(c, 0.00005 * folds * (1.0 - smooth(0.6, 0.8, r)), alpha=0.5 + 0.5 * 0.30, rough=0.38, silver=0.5)


def cups(f):
    """The suckers, two rows of them to each arm, as far out as they can be told apart."""
    near = np.array([[0.0, .10], [.50, .34], [.84, .66], [1.0, .45], [.80, -.30]])        # from its middle outwards: radius, height
    small = near[[0, 1, 2, 4]]
    q = np.array([0.0, 0.40, 0.70, 0.86, 1.0])
    out = []
    for rows, sides, which in ((near, 10, q), (small, 8, q[[0, 1, 2, 4]])):
        R, W = grid(rows[:, 0], np.linspace(0.0, 1.0, sides + 1))
        H = np.repeat(rows[:, 1:2], sides + 1, axis=1)
        P = np.stack([R * np.cos(W * TAU), R * np.sin(W * TAU), H], axis=-1)
        d = np.gradient(rows, axis=0)
        n = unit(np.stack([-d[:, 1], d[:, 0]], axis=1))
        N = np.stack([n[:, 0:1] * np.cos(W * TAU), n[:, 0:1] * np.sin(W * TAU), np.repeat(n[:, 1:2], sides + 1, axis=1)], axis=-1)
        out.append((Patch("cup%d" % sides, P * 0.004, (44, 80), u=which, N=N, q=np.repeat(which[:, None], sides + 1, axis=1), w=W), P, N))
    s, k = 0.030, 0
    while s < 0.84:
        r = float(arm_r(s))
        big = 0.43 * r * (0.72 + 0.28 * float(smooth(0.03, 0.12, s)))
        patch, P, N = out[0] if r > 0.0058 else out[1]
        for side in (1.0, -1.0):
            at = s + (0.5 if side < 0.0 else 0.0) * 2.08 * big / LONG
            look = unit(np.array([0.34 * side, 0.0, -1.0]))
            e1, e2 = np.array([0.0, 1.0, 0.0]), np.cross(look, np.array([0.0, 1.0, 0.0]))
            c = np.array([0.46 * side * r, 0.0, -0.58 * r])
            Q = c + big * (P[..., 0:1] * e1 + P[..., 1:2] * e2 + P[..., 2:3] * look)
            M = N[..., 0:1] * e1 + N[..., 1:2] * e2 + N[..., 2:3] * look
            S = at + Q[..., 1] / LONG
            Q[..., 1] += at * LONG
            for i in range(8):
                piece(f, patch, cup_skin, Q, M, joint(S), ARM + i)
        s += 2.08 * big / LONG
        k += 1
    return k


# -------------------------------------------------------------------- web ---

def web(f):
    """The skin between the arms: as deep as a third of them where it leaves them, less between."""
    V, W = grid(np.linspace(0.0, 1.0, 12), np.linspace(0.0, 1.0, 13))
    edge = 0.150 + 0.135 * np.abs(2.0 * W - 1.0) ** 1.7
    S = 0.02 + V * (edge - 0.02)
    r = arm_r(S)
    flat = np.stack([(CROWN + S * LONG) * np.sin(W * TAU / 8.0), (CROWN + S * LONG) * np.cos(W * TAU / 8.0), 0 * S], axis=-1)
    bow = np.sin(W * math.pi)
    lean = 0.62 * (1.0 - 2.0 * W) * np.abs(1.0 - 2.0 * W) ** 1.5
    for low in (False, True):
        up = -1.0 if low else 1.0
        a = math.radians(-12.0 if low else 36.0)
        x, z = r * math.cos(a), r * math.sin(a) * 0.96
        sag = (0.10 if low else 0.36) * r * bow + (0.0 if low else 0.0008 * V * bow)
        P = np.stack([x, -sag, z], axis=-1)
        N = unit(np.stack([lean, 0 * S, up * np.ones_like(S)], axis=-1))
        flatN = np.zeros_like(flat)
        flatN[..., 2] = up
        under = Patch("under", flat, (110, 100), N=flatN, s=S, w=W, r=r)
        for i in range(8):
            q = mix(at_arm(i, S, x, z), at_arm(i + 1, S, -x, z), W) - np.stack([0 * S, sag, 0 * S], axis=-1)
            patch = under if low else Patch("web%d" % i, flat, (230, 190), N=flatN, s=S, w=W, r=r, cx=q[..., 0], cy=q[..., 1], cz=q[..., 2])
            turned(f, patch, web_skin(low, i in (1, 5)), P, N, joint(S), WEB + i + 0.96 * W, flat, up)


def turned(f, patch, painter, P, N, sway, code, flat, up):
    """As piece, but the faces look the way they do when it is spread out (flat), not as it is stored."""
    m = f.model
    m.paint(patch, painter)
    uu, vv = np.meshgrid(patch.u, patch.v, indexing="ij")
    flip = np.sum(np.cross(flat[1:, :-1] - flat[:-1, :-1], flat[:-1, 1:] - flat[:-1, :-1])[..., 2]) * up < 0.0
    m._quads(m._vertices(P, N, patch, uu, vv, sway, np.broadcast_to(code, uu.shape).astype(float)), flip)


def web_skin(low, spot):
    def paint(t):
        x, y = t.P[..., 0], t.P[..., 1]
        rho = np.hypot(x, y)
        if low:
            c = mix(rgb("#b89e95"), rgb("#a18382"), fbm(x * 120.0, y * 120.0, seed=5))
            return Skin(c, 0.0002 * fbm(x * 260.0, y * 260.0, seed=6), alpha=0.5 + 0.5 * 0.36, thin=0.25, rough=0.45, silver=0.5)
        a = np.ones_like(rho)
        tone, h, field = crown(np.stack([t.cx, t.cy, t.cz], axis=-1), a, (np.zeros(rho.shape + (3,)), 0.0 * rho, 0.0 * rho))
        thin = 0.22 * smooth(0.03, 0.06, rho)
        if spot:
            # the false eye below the real one: a black disc in a fine ring
            d = np.hypot((t.w - 0.5) * rho * TAU / 8.0, rho - 0.045) / 0.0054
            d = d * (1.0 + 0.45 * (fbm(x * 260.0, y * 260.0, seed=8) - 0.5))
            tone = mix(tone, rgb("#1d1211"), 0.94 * (1.0 - smooth(0.62, 1.05, d)))
            tone = mix(tone, rgb("#7a6058"), 0.40 * np.exp(-((d - 1.18) / 0.14) ** 2))
            a = smooth(0.85, 1.45, d)
        return Skin(tone, h, alpha=0.5 + 0.5 * a, thin=thin * a, rough=0.42, silver=field)
    return paint


# ------------------------------------------------------------- head, mantle ---

def body_r(z, a):
    """Off the line of the body at z, a degrees round it: 0 its right, 90 the front."""
    w, t, b = (curve(BODY_R, z, c) for c in (0, 1, 2))
    c, s = np.cos(np.radians(a)), np.sin(np.radians(a))
    return w * c, np.where(s >= 0.0, t, b) * s


def eye_centre(side=1.0):
    x, y = body_r(np.array(EYE_AT), np.array(24.0))
    return np.array([side * (float(x) + 0.0036), EYE_AT, float(y) + 0.0030])


def body_points(z, a):
    X, Y = body_r(z, a)
    P = np.stack([X, z, Y], axis=-1)
    N = unit(np.stack([X, 0 * z, Y], axis=-1))
    for side in (1.0, -1.0):
        # up to the lids, just under them, and a pit where the eye is
        c, look = eye_centre(side), EYE_LOOK * np.array([side, 1.0, 1.0])
        e1, e2 = lid_axes(look)
        d = P - c
        high = np.sum(d * look, axis=-1)
        rho = np.hypot(np.sum(d * e1, axis=-1), np.sum(d * e2, axis=-1) / LID_TALL)
        to = np.interp(rho, [0, .0044, .0062, .0080, .0100, .0125, .0160], [-.0130, -.0100, -.0012, -.0021, -.0044, -.0069, -.0098])
        k = (1.0 - smooth(0.0095, 0.0175, rho)) * (high > -0.013)
        P = P + look * ((to - high) * k)[..., None]
    # a hollow between the eyes, and folds of loose skin on the mantle
    P = P - N * (0.0016 * np.exp(-((z - EYE_AT) / 0.010) ** 2) * np.exp(-((a - 90.0) / 26.0) ** 2))[..., None]
    loose = smooth(0.050, 0.075, z) * (1.0 - smooth(0.135, 0.153, z))
    P = P + N * (0.0016 * loose * (fbm(a / 17.0, z * 34.0, seed=3) - 0.5))[..., None]
    return P


def body(f):
    zs = np.concatenate([np.linspace(-BEFORE, 0.046, 27), np.linspace(0.046, WHOLE - BEFORE, 27)[1:]])
    Z, A = grid(zs, np.linspace(-90.0, 270.0, 49))
    P = body_points(Z, A)
    N = outward(P, closed_normals(P), np.stack([0 * Z, Z + 0.35 * curve(BODY_R, Z, 0) * np.where(Z < 0.02, -1.0, 0.0), 0 * Z], axis=-1))
    N[-1] = np.array([0.0, 1.0, 0.0])
    w = np.maximum(curve(BODY_R, np.linspace(-BEFORE, 0.155, 500), 0), 0.013)
    run = np.interp(Z, np.linspace(-BEFORE, 0.155, 500), np.concatenate([[0.0], np.cumsum(0.160 / 499 / w[1:])]))
    patch = Patch("body", P, (820, 720), u=(zs + BEFORE) / WHOLE, N=N, z=Z, a=A, run=run, w=np.interp(Z, np.linspace(-BEFORE, 0.155, 500), w))
    piece(f, patch, body_skin, P, N, (Z + BEFORE) / WHOLE, BODY)
    # the disc the mouth is in
    R, W = grid(np.array([0.0, 0.18, 0.5, 1.0]), np.linspace(0.0, 1.0, 17))
    D = np.stack([0.021 * R * np.cos(W * TAU), 0.0 * R - 0.006 + 0.004 * (1.0 - R), 0.021 * R * np.sin(W * TAU)], axis=-1)
    M = np.zeros_like(D)
    M[..., 1] = -1.0
    piece(f, Patch("mouth", D, (50, 60), u=np.array([0.0, 0.18, 0.5, 1.0]), N=M, q=R), mouth_skin, D, M, 0.0, STIFF)


def body_skin(t):
    n = 27
    skin = hide(t.a / 360.0 * n + 30.0, t.run / 0.2327 / 1.34, n, 5, t.w * 0.21)
    # where the arms begin, and at the round end of it, its patches are taken from space
    tone, h, field = crown(t.P, np.maximum(1.0 - smooth(0.010, 0.024, t.z), smooth(0.126, 0.138, t.z)), skin)
    under = 1.0 - smooth(-70.0, -25.0, np.where(t.a > 90.0, 180.0 - t.a, t.a))              # the side of the funnel
    under = under * smooth(0.036, 0.060, t.z)
    pale = mix(rgb("#c4b2a4"), rgb("#ab948c"), fbm(t.a / 9.0, t.z * 160.0, seed=15))
    # a pale stripe goes up between the eyes, and there are dark lines from them down to the arms
    own = 1.0 - 0.10 * under
    return Skin(mix(tone, pale, 0.5 * under), h * (1.0 - 0.6 * under), alpha=0.5 + 0.5 * own, rough=0.44, silver=field)


def mouth_skin(t):
    c = mix(rgb("#120a0a"), rgb("#a98b88"), smooth(0.10, 0.45, t.q))
    return Skin(c, alpha=0.5 + 0.5 * 0.15, rough=0.5, silver=0.5)


def lathe(centre, look, rows, sides, tall=1.0, first=None):
    """A surface turned round the way it looks. rows: radius, height; tall: how round it is
    along `first`, which lies across."""
    look = unit(np.asarray(look, float))
    first = np.array([0.0, 0.0, 1.0]) if first is None else first
    e1 = unit(first - look * np.dot(first, look))
    e2 = np.cross(look, e1)
    rows = np.asarray(rows, float)
    R, W = grid(rows[:, 0], np.linspace(0.0, 1.0, sides + 1))
    H = np.repeat(rows[:, 1:2], sides + 1, axis=1)
    d = np.gradient(rows, axis=0)
    n = unit(np.stack([d[:, 1], -d[:, 0]], axis=1))
    x, y = np.cos(W * TAU), np.sin(W * TAU)
    P = np.asarray(centre, float) + (R * x)[..., None] * e1 + (R * y * tall)[..., None] * e2 + H[..., None] * look
    N = unit((n[:, 0:1] * x)[..., None] * e1 + (n[:, 0:1] * y)[..., None] * e2 + np.repeat(n[:, 1:2], sides + 1, axis=1)[..., None] * look)
    return P, N, W


LID_TALL = 0.84


def lid_axes(look):
    """The two ways across the way an eye looks: along its pupil, and across it."""
    e1 = np.array([0.0, 0.0, 1.0])
    e1 = unit(e1 - look * np.dot(e1, look))
    return e1, np.cross(look, e1)


def eyes(f):
    c = eye_centre()
    # the ball, that turns so that its pupil lies level, and the lids round it
    ball = 0.0062
    th = np.linspace(0.0, math.radians(76.0), 9)
    rows = np.column_stack([ball * np.sin(th), ball * np.cos(th) - ball])
    P, N, W = lathe(c + EYE_LOOK * 0.0012, EYE_LOOK, rows, 22)
    N = np.where((np.sum(N * EYE_LOOK, axis=-1, keepdims=True) < 0.0), -N, N)
    q = np.repeat((th / th[-1])[:, None], 23, axis=1)
    patch = Patch("eye", P, (110, 150), N=N, q=q, x=q * np.cos(W * TAU), y=q * np.sin(W * TAU))
    for side in (1.0, -1.0):
        rigid(f, patch, eye_skin, P, N, side, EYE, EYE_AT)
    lid = [[.0125, -.0074], [.0100, -.0038], [.0080, -.0012], [.0064, .0006], [.0054, .0011], [.0047, .0008], [.0043, .0000], [.0042, -.0012]]
    P, N, W = lathe(c, EYE_LOOK, lid, 26, LID_TALL)
    patch = Patch("lid", P, (90, 200), N=N, k=np.repeat(np.linspace(0.0, 1.0, len(lid))[:, None], 27, axis=1), w=W)
    for side in (1.0, -1.0):
        rigid(f, patch, lid_skin, P, N, side, STIFF, EYE_AT)


def rigid(f, patch, painter, P, N, side, code, z):
    """A part that goes with the line of the body at z without bending: y is how far on from there."""
    q = np.array([side, 1.0, 1.0])
    m = f.model
    m.paint(patch, painter)
    uu, vv = np.meshgrid(patch.u, patch.v, indexing="ij")
    flip = np.sum(np.cross(P[1:, :-1] - P[:-1, :-1], P[:-1, 1:] - P[:-1, :-1]) * N[:-1, :-1]) < 0.0
    Q = P * q - np.array([0.0, z, 0.0])
    m._quads(m._vertices(Q, N * q, patch, uu, vv, np.full(uu.shape, (z + BEFORE) / WHOLE), np.full(uu.shape, code)), flip != (side < 0.0))


def eye_skin(t):
    # x along the pupil, which lies level: across the line of the body
    x, y = t.x, t.y
    r = np.hypot(x, y)
    a = np.arctan2(y, x)
    iris = mix(rgb("#8f7338"), rgb("#d3bd84"), smooth(0.15, 0.55, r + 0.10 * noise(a * 7.0 + 30.0, r * 5.0, seed=3)))
    iris = mix(iris, rgb("#4a3216"), 0.75 * smooth(0.52, 0.72, r))
    iris = iris * (0.74 + 0.40 * fbm(a * 10.0 + 40.0, r * 9.0, seed=4))[..., None]
    iris = mix(iris, rgb("#5b3a1c"), 0.55 * smooth(0.60, 0.75, noise(x * 16.0 + 9.0, y * 16.0 + 9.0, seed=6)))
    bar = np.maximum(np.abs(x) / 0.50, np.abs(y) / (0.105 + 0.055 * np.abs(x / 0.5) ** 2))
    c = mix(rgb("#050404"), iris, smooth(0.92, 1.10, bar))
    c = mix(c, rgb("#e4d6ae"), 0.45 * np.exp(-((bar - 1.24) / 0.12) ** 2))
    return Skin(mix(c, rgb("#1a100c"), smooth(0.74, 0.84, r)), alpha=0.5, rough=0.10, silver=0.5)


def lid_skin(t):
    tone, h, field = hide(t.w * 14.0 + 20.0, t.k * 3.4, 14, 91, 0.0036, calm=1.0 - smooth(0.12, 0.30, t.k) * (1.0 - smooth(0.50, 0.75, t.k)))
    lip = smooth(0.58, 0.86, t.k)
    # no net on the lips of the eye, but a dark bar runs on from its pupil to both sides, and
    # fine lines all round
    a = np.abs(np.mod(t.w * 2.0 + 0.5, 1.0) - 0.5) * 2.0
    field = field - 0.62 * np.exp(-(a / 0.20) ** 2) * smooth(0.05, 0.35, t.k)
    field = field - 0.30 * smooth(0.58, 0.72, noise(t.w * 60.0, t.k * 2.0, seed=93)) * smooth(0.1, 0.4, t.k)
    tone = mix(tone, rgb("#241613"), smooth(0.84, 0.95, t.k))
    return Skin(tone, h * (1.0 - lip), alpha=0.5 + 0.5 * (1.0 - 0.8 * smooth(0.84, 0.95, t.k)), rough=0.40, silver=np.clip(field, 0.0, 1.0))


def funnel(f):
    z = 0.040
    x, y = body_r(np.array(z), np.array(-40.0))
    root = np.array([-float(x) * 0.62, z, float(y) * 0.72])
    look = unit(np.array([-0.80, -0.42, -0.30]))
    rows = [[.0090, -.002], [.0074, .003], [.0060, .008], [.0052, .013], [.0049, .017], [.0051, .0200], [.0050, .0208], [.0046, .0203], [.0040, .016], [.0034, .008]]
    P, N, W = lathe(root, look, rows, 18, 0.86)
    patch = Patch("funnel", P, (120, 110), N=N, k=np.repeat(np.linspace(0.0, 1.0, len(rows))[:, None], 19, axis=1), w=W)
    rigid(f, patch, funnel_skin, P, N, 1.0, STIFF, z)


def funnel_skin(t):
    tone, h, field = hide(t.w * 10.0 + 9.0, t.k * 6.5, 10, 21, 0.0040, calm=0.12 + 0.80 * smooth(0.30, 0.62, t.k))
    inside = smooth(0.70, 0.80, t.k)
    c = mix(tone, rgb("#c0a899"), 0.5 * smooth(0.2, 0.6, t.k))
    c = mix(c, mix(rgb("#c9aea0"), rgb("#2a1815"), smooth(0.80, 1.0, t.k)), inside)
    return Skin(c, h * (1.0 - inside), alpha=0.5 + 0.5 * (0.95 - 0.35 * smooth(0.2, 0.6, t.k)) * (1.0 - inside), rough=0.42, silver=field)


def papillae(f):
    """Points of skin that it raises to look like weed or stone: over the eyes, on the mantle."""
    rng = np.random.default_rng(8)
    spots = [(0.024, 58.0, .0078), (0.024, 122.0, .0078), (0.033, 50.0, .0045), (0.033, 130.0, .0045), (0.016, 74.0, .0040), (0.016, 106.0, .0040)]
    tries = 0
    while len(spots) < 40 and tries < 4000:
        tries += 1
        z, a = rng.uniform(0.052, 0.138), rng.uniform(-10.0, 190.0)
        if all(math.hypot((z - q[0]), (a - q[1]) * 0.0006) > 0.0150 for q in spots):
            spots.append((z, a, rng.uniform(0.0030, 0.0062) * (1.25 if abs(a - 90.0) < 30.0 else 1.0)))
    rows = np.array([[1.0, 0.0], [0.62, 0.34], [0.34, 0.72], [0.06, 1.0]])          # its width, its height
    patch = None
    for z, a, h in spots:
        wide = 0.0022 + 0.42 * h
        c = body_points(np.array([[z]]), np.array([[a]]))[0, 0]
        out = unit(np.array([c[0], 0.0, c[2]]))
        e1, e2 = np.array([0.0, 1.0, 0.0]), np.cross(out, np.array([0.0, 1.0, 0.0]))
        R, W = grid(rows[:, 0], np.linspace(0.0, 1.0, 7))
        H = np.repeat(rows[:, 1:2], 7, axis=1)
        flat = (R * wide)[..., None] * (np.cos(W * TAU)[..., None] * e1 + np.sin(W * TAU)[..., None] * e2)
        # it lies on the skin of the body all round
        P = body_points(z + flat[..., 1], a + np.degrees(R * wide * np.sin(W * TAU) * math.copysign(1.0, float(np.dot(e2, [-out[2], 0.0, out[0]]))) / math.hypot(c[0], c[2])))
        N = unit(flat / wide * 0.9 + out * 0.45)
        if patch is None:
            patch = Patch("horn", flat + (H * h)[..., None] * out, (40, 60), N=N, k=H, w=W)
        piece(f, patch, horn_skin, P + (H * h)[..., None] * out * 1e-6, N, (P[..., 1] + BEFORE) / WHOLE, HORN + 0.9 * H * h / TALL)


def horn_skin(t):
    tone = PALE * (0.86 + 0.26 * noise(t.w * 12.0, t.k * 9.0, seed=31))[..., None]
    return Skin(tone, 0.0002 * noise(t.w * 20.0, t.k * 16.0, seed=32), alpha=1.0, rough=0.5, silver=0.30 + 0.6 * smooth(0.2, 0.9, t.k))


# -------------------------------------------------------------------------- ---

class Snug(Model):
    """A model of many small paintings: each goes as low on the texture as there is room for it."""

    def _pack(self):
        W, H = self.tex
        gap = 2 * PAD
        high = np.zeros(W - PAD, dtype=np.int64)
        for p, _ in sorted(self.patches, key=lambda e: (-e[0].size[1], -e[0].size[0])):
            w, h = p.size[0] + gap, p.size[1] + gap
            tops = np.lib.stride_tricks.sliding_window_view(high, w).max(axis=1)
            x = int(np.argmin(tops))
            if tops[x] + h > H:
                raise RuntimeError("%s: no room in %s for %s %s" % (self.name, self.tex, p.name, p.size))
            p.at = (x + PAD, int(tops[x]) + PAD)
            high[x:x + w] = tops[x] + h
        return int(high.max())


def octopus():
    """Galápagos octopus, 47 cm from the end of the mantle to the tips of its arms."""
    f = Shell("octopus", (2048, 1152))
    f.model = Snug("octopus", (2048, 1152))
    body(f)
    eyes(f)
    funnel(f)
    papillae(f)
    web(f)
    arms(f)
    skin = len(f.model.tri)
    cups(f)
    m = f.model
    color, normal, look = m.textures()
    for kind, picture in (("albedo", color), ("normal", normal), ("look", look)):
        write_png(os.path.join(OUT, "octopus_%s.png" % kind), picture)
    W, H = m.tex
    uv = np.concatenate([np.column_stack([(p.at[0] + u * p.size[0]) / W, (p.at[1] + v * p.size[1]) / H]) for p, u, v in m.uv])
    co, no, uv2 = np.concatenate(m.co), unit(np.concatenate(m.no)), np.concatenate(m.uv2)
    # the suckers are a mesh of their own: from a few metres nobody sees them
    for name, parts in (("octopus", m.tri[:skin]), ("octopus_cups", m.tri[skin:])):
        tri = np.concatenate(parts)
        used = np.unique(tri)
        back = np.zeros(len(co), dtype=np.int64)
        back[used] = np.arange(len(used))
        export_mesh(name, co[used], no[used], uv[used], uv2[used], back[tri])


SPECIES = {"octopus": octopus}
