"""The oceanic manta of make_fauna.py (Mobula birostris): 4.4 m from tip to tip.

One disc from its mouth to the tips of its wings and the root of its tail: every point of it is
(x, s), x from the middle to its right and s from the front of the head, both in lengths of the
disc, and its two faces are heights over that plane. Outline and markings were measured on
photographs of the species: the black T between two white shoulders on its back, a white belly
with a broad dark hem and the blotches behind its gills, no two alike.

What moves of its own accord (shaders/manta.gdshader):
- the lower jaw drops from its hinge at HINGE and opens a mouth as wide as the head (part 3);
- the two lobes at its corners are modelled hanging flat, and the shader rolls them up like a
  scroll, into the "horns" it swims with, or lets them down to funnel its food (part 9..10:
  how far across a lobe a point lies, from its upper edge; UV2.x: how far along it).
"""
import math

import numpy as np

from fauna_big import fleshy
from fauna_common import Patch, Skin, cells, curve, fbm, line_distance, mix, noise, path, rgb, smooth, unit
from fauna_crab import ball
from fauna_fish import TAU, Fish

L = 1.95                      # metres from the front of the head to the root of the tail
CENTRE = 0.45                 # where the origin lies along it
TIP = 1.12                    # half its width
HINGE = 0.30                  # where the jaw turns
MOUTH = 0.222                 # the corners of the mouth
LOBE_ROOT = (0.196, 0.075, 0.022)      # x, s and height of the upper edge of a lobe where it begins
LOBE_LONG = 0.315

LEAD = [[0.0, 0.0], [.10, .004], [.17, .014], [.20, .028], [.222, .050], [.236, .080], [.246, .112], [.262, .138], [.30, .158], [.36, .180], [.46, .222], [.60, .292], [.72, .358],
        [.85, .436], [.96, .508], [1.05, .574], [1.10, .622], [TIP, .660]]
TRAIL = [[0.0, .985], [.05, .975], [.10, .945], [.15, .905], [.20, .865], [.28, .805], [.39, .738], [.50, .688], [.60, .656], [.72, .634], [.85, .624], [.96, .628], [1.05, .642], [1.10, .656], [TIP, .666]]
BACK = [[0, .010], [.03, .036], [.08, .062], [.15, .088], [.25, .112], [.38, .122], [.50, .112], [.65, .082], [.80, .048], [.90, .030], [1.0, .018]]          # [s, how high its middle stands]
BELLY = [[0, .012], [.03, .032], [.08, .050], [.15, .067], [.25, .086], [.38, .100], [.50, .096], [.65, .070], [.80, .040], [.90, .024], [1.0, .014]]
TRUNK = [[0, .235], [.10, .250], [.30, .250], [.50, .212], [.70, .145], [.85, .082], [1.0, .032]]                                                             # [s, half its width]
WING = [[0, .052], [.25, .050], [.35, .041], [.50, .029], [.70, .018], [.90, .0095], [1.05, .0042], [TIP, .0008]]                                              # [x, half its thickness]
LOBE = [[0, .108], [.15, .130], [.40, .150], [.65, .150], [.80, .134], [.90, .104], [.955, .073], [.985, .044], [1.0, .012]]                                                  # [along, how wide]

ROWS = np.array([0, .03, .06, .09, .12, .15, .175, .195, .210, .222, .231, .239, .246, .254, .264, .278, .298, .324, .36, .40, .45, .50, .56, .62, .68, .74, .80, .86, .91, .96, 1.0, 1.04, 1.07, 1.10, TIP])
ACROSS = np.linspace(0.0, 1.0, 25) ** 1.55

INK, BROWN, WHITE, HEM = rgb("#17181b"), rgb("#2a2522"), rgb("#dfe3e1"), rgb("#2d3238")


def outline(table, n=260):
    x = np.linspace(0.0, 1.0, n) ** 1.2 * TIP
    return np.column_stack([x, curve(table, x)])


EDGE, HEEL = outline(LEAD), outline(TRAIL)


def within(x, s, line, sign):
    """How far inside an edge of the disc a point lies (0 on it, and beyond it)."""
    d, _, side = line_distance(x, s, line)
    return np.maximum(d * side * sign, 0.0)


def height(x, s, top):
    """How far the back (or the belly) lies over (under) the plane of the disc at (x, s)."""
    x = np.abs(np.asarray(x, float))
    s = np.asarray(s, float)
    a, b = curve(LEAD, np.minimum(x, TIP)), curve(TRAIL, np.minimum(x, TIP))
    c = np.clip((s - a) / np.maximum(b - a, 1e-6), 0.0, 1.0)
    wide = curve(TRUNK, np.clip(s, 0.0, 1.0))
    # a flat box of a head, a rounded trunk that runs out into the wings
    trunk = 0.5 + 0.5 * np.cos(math.pi * np.minimum(x / (1.85 * wide), 1.0))
    head = np.maximum(1.0 - (x / 0.262) ** 4, 0.0)
    body = curve(BACK if top else BELLY, np.clip(s, 0.0, 1.0)) * mix(trunk, head, smooth(0.24, 0.07, s))
    front, rear = within(x, s, EDGE, 1.0), within(x, s, HEEL, -1.0)
    body = body * np.sqrt(np.maximum(1.0 - (1.0 - np.minimum(front / 0.046, 1.0)) ** 2, 0.0)) * np.sqrt(np.maximum(1.0 - (1.0 - np.minimum(rear / 0.055, 1.0)) ** 2, 0.0))
    wing = curve(WING, np.minimum(x, TIP)) * 2.6 * np.sqrt(c) * (1.0 - c) * smooth(0.14, 0.30, x)
    return body + wing * (1.0 if top else 0.85)


def face(xs, top, across=ACROSS):
    """One face of the disc over the rows xs: points, normals, and the maps x, s and c."""
    X = np.repeat(np.asarray(xs, float)[:, None], len(across), axis=1)
    A = np.abs(X)
    a, b = curve(LEAD, A[:, 0]), curve(TRAIL, A[:, 0])
    C = np.repeat(across[None], len(xs), axis=0)
    S = a[:, None] + (b - a)[:, None] * C
    k = 1.0 if top else -1.0
    H = k * height(A, S, top)
    e = 0.004
    dx = k * (height(X + e, S, top) - height(X - e, S, top)) / (2.0 * e)
    ds = k * (height(X, S + e, top) - height(X, S - e, top)) / (2.0 * e)
    N = unit(np.stack([-dx, ds, np.ones_like(H)], axis=-1) * k)
    # round its edge both faces share a normal, that looks away from the disc
    g = np.gradient(EDGE, axis=0)
    way = unit(np.stack([np.interp(A[:, 0], EDGE[:, 0], g[:, 1]) * np.sign(X[:, 0] + 1e-9), np.interp(A[:, 0], EDGE[:, 0], g[:, 0])], axis=-1))
    N[:, 0] = unit(np.concatenate([way, np.zeros((len(xs), 1))], axis=1) + 0.25 * N[:, 1])
    P = np.stack([X, CENTRE - S, H], axis=-1) * L
    return P, N, X, S, C


def jaw(x, s):
    """How much of the turn of the jaw the belly takes at (x, s)."""
    return np.sqrt(np.maximum(1.0 - (np.abs(x) / MOUTH) ** 2, 0.0)) * smooth(HINGE, HINGE - 0.16, s)


def signed(x, y, pts):
    """How far (x, y) lies from the edge of a shape: below 0 inside it."""
    p = np.asarray(pts + pts[:1], float)
    d, _, _ = line_distance(x, y, p)
    inside = np.zeros(x.shape, bool)
    for (ax, ay), (bx, by) in zip(p[:-1], p[1:]):
        hit = (ay > y) != (by > y)
        if ay != by:
            inside ^= hit & (x < ax + (y - ay) * (bx - ax) / (by - ay))
    return np.where(inside, -d, d)


def hide(x, s, seed):
    """The grain of its skin: relief in metres and a faint tone. Rough as sandpaper, with the
    long pale scratches of a life."""
    n = noise(x * 210.0, s * 210.0, 0.0, seed) + 0.7 * noise(x * 460.0, s * 460.0, 0.0, seed + 1)
    cloud = fbm(x * 5.0, s * 5.0, 0.0, seed + 2, 4) - 0.5
    scar = np.zeros(x.shape)
    luck = np.random.default_rng(seed)
    for _ in range(9):
        at, a, long, bow = luck.uniform((0.05, 0.25), (0.85, 0.70)), luck.uniform(0.3, 1.3), luck.uniform(0.03, 0.11), luck.uniform(-0.2, 0.2)
        way = np.array([math.sin(a), math.cos(a)]) * long
        for twin in range(luck.integers(1, 4)):                                     # teeth leave more than one
            o = at + 0.011 * twin * np.array([way[1], -way[0]]) / long
            d, k, _ = line_distance(x, s, path([o - way, o + bow * np.array([way[1], -way[0]]), o + way], 7), reach=0.01)
            scar = np.maximum(scar, smooth(0.0016, 0.0005, d) * smooth(0.0, 0.3, k) * smooth(1.0, 0.6, k))
    return 0.00022 * n, 0.55 * cloud + 0.05 * (n - 0.85), scar


def both(x, near, fn):
    """fn(x) on its belly, where one side is not like the other; fn(|x|) out on the wings, that are."""
    k = smooth(0.20, 0.31, np.abs(x))
    return [a * (1.0 - k) + b * k for a, b in zip(fn(x), fn(np.abs(x)))] if near else fn(np.abs(x))


SHOULDER = [(.046, .118), (.085, .104), (.150, .098), (.205, .100), (.262, .118), (.330, .150), (.345, .176), (.285, .196), (.225, .216), (.170, .252), (.132, .306), (.104, .352), (.078, .362), (.064, .318), (.053, .215)]


def back_skin(t):
    x, s = np.abs(t.x), t.s
    relief, tone, scar = hide(x, s, 11)
    c = mix(INK, BROWN, 0.35 + 0.9 * tone) * (1.0 + 0.5 * tone)[..., None]
    # the white shoulders: sharp in front, their hind ends lost in the black
    wob = 0.016 * (fbm(x * 19.0, s * 19.0, 0.0, 21, 4) - 0.5)
    d = signed(x, s, SHOULDER) + wob
    soft = 0.006 + 0.030 * smooth(0.17, 0.33, s) + 0.020 * smooth(0.25, 0.33, x)
    white = smooth(soft, -soft, d) * (0.94 - 0.38 * smooth(0.18, 0.36, s + 0.3 * wob))
    streak = 0.86 + 0.26 * fbm(x * 26.0, s * 7.0, 0.0, 23, 3)
    c = mix(c, WHITE * streak[..., None], white)
    # pale tips to the wings, and a thin worn hem behind
    far = x + 0.10 * (fbm(x * 9.0, s * 15.0, 0.0, 31, 3) - 0.5) - 0.35 * (t.c - 0.5) * smooth(1.0, 0.8, x)
    c = mix(c, WHITE * 0.92, 0.85 * smooth(0.965, 1.075, far))
    c = mix(c, rgb("#6d747a"), 0.45 * smooth(0.955, 0.99, t.c) * smooth(0.25, 0.5, x))
    c = mix(c, rgb("#8f979c"), 0.30 * scar * (1.0 - white))
    # the lip, the line where the mouth closes, and the hole it breathes in through behind the eye
    lip = smooth(0.012, 0.004, s - curve(LEAD, np.minimum(x, TIP))) * smooth(MOUTH + 0.01, MOUTH - 0.01, x)
    c = mix(c, INK * 0.5, 0.8 * lip)
    hole = smooth(1.2, 0.6, np.hypot((x - 0.214) / 0.010, (s - 0.135) / 0.0040))
    c = mix(c, INK * 0.35, 0.9 * hole)
    ridge = np.exp(-(x / 0.010) ** 2) * smooth(0.45, 0.7, s)
    return Skin(c, relief + 0.004 * ridge - 0.004 * hole, rough=0.56 + 0.10 * white)


GILLS = [((.150, .235), (.205, .214), (.256, .207)), ((.130, .290), (.194, .268), (.251, .262)), ((.112, .343), (.180, .322), (.240, .319)), ((.096, .393), (.160, .375), (.221, .374)), ((.083, .440), (.138, .425), (.193, .427))]
HEM_LINE = [[0, .72], [.10, .665], [.25, .590], [.45, .480], [.65, .470], [.85, .508], [1.0, .575], [TIP, .640]]


def belly_skin(t):
    x, s = np.abs(t.x), t.s
    X = t.x                                                     # the spots are on one side only
    near = bool(np.any(X < 0.0))
    relief, tone, scar = both(X, near, lambda v: hide(v, s, 41))
    smoke, ink, grey = both(X, near, lambda v: (fbm(v * 8.0, s * 8.0, 0.0, 47, 4) - 0.5, fbm(v * 11.0, s * 11.0, 0.0, 48, 3) - 0.5, fbm(v * 10.0, s * 14.0, 0.0, 51, 3) - 0.5))
    c = WHITE * (0.95 + 0.42 * tone)[..., None]
    # shadows of the ribs of the wing, and a bluish cast toward its tips
    fan = np.sin(np.arctan2(x - 0.12, s - 0.25) * 46.0 + 2.0 * noise(x * 6.0, s * 6.0, 0.0, 43))
    c = c * (1.0 + 0.022 * fan * smooth(0.25, 0.40, x))[..., None]
    c = mix(c, rgb("#b9c1c4"), 0.35 * smooth(0.5, 1.0, x))
    # the dark hem behind, its front edge like smoke
    line = curve(HEM_LINE, np.minimum(x, TIP))
    k = smooth(-0.030, 0.050, s - line + 0.055 * smoke) * smooth(0.055, 0.13, x + 0.03 * ink)
    c = mix(c, HEM * (1.0 + 1.1 * tone)[..., None], 0.93 * k)
    # grey about the mouth, black at its edge
    lead = s - curve(LEAD, np.minimum(x, TIP))
    chin = smooth(0.115, 0.012, lead + 0.05 * grey) * smooth(0.262, 0.215, x)
    c = mix(c, rgb("#3f454b"), 0.80 * chin)
    c = mix(c, INK * 0.6, 0.9 * smooth(0.014, 0.004, lead) * smooth(MOUTH + 0.01, MOUTH - 0.01, x))
    # the gills: five long slits on each side, a pale flap over each
    for i, pts in enumerate(GILLS):
        q = path(pts, 9)
        d, at, side = line_distance(x, s, q, reach=0.03)
        ends = smooth(0.0, 0.12, at) * smooth(1.0, 0.90, at)
        slit = np.exp(-(d / 0.0026) ** 2) * ends
        ahead = np.exp(-((d - 0.007) / 0.0055) ** 2) * (side < 0.0) * ends
        behind = np.exp(-(d / 0.011) ** 2) * (side > 0.0) * ends
        c = mix(c, rgb("#4f565c"), 0.34 * behind)
        c = mix(c, INK, 0.86 * slit)
        c = c * (1.0 + 0.07 * ahead)[..., None]
        relief = relief + 0.0035 * ahead - 0.0060 * slit
    # the black blotches behind the last of them, and the spots of this one manta
    for sx in (1.0, -1.0):
        r = np.hypot((X * sx - 0.142 - 0.012 * sx) / 0.080, (s - 0.492 + 0.25 * (X * sx - 0.14)) / 0.046)
        c = mix(c, INK * 1.2, 0.95 * smooth(1.08, 0.88, r + 1.1 * (fbm(X * 15.0, s * 15.0, 0.0, 53 + int(sx), 3) - 0.5)))
    bx, bs = X + 0.012 * (noise(X * 60.0, s * 60.0, 0.0, 58) - 0.5), s + 0.012 * (noise(X * 60.0, s * 60.0, 0.0, 59) - 0.5)
    f1, _, who, _, _ = cells(bx / 0.052, bs / 0.052, 57, 0.95)
    where = smooth(1.0, 0.75, np.hypot(X / 0.115, (s - 0.615) / 0.120))
    dot = smooth(0.30, 0.23, f1 / (0.35 + 1.0 * who)) * (who > 0.42)
    c = mix(c, INK * 1.2, 0.93 * dot * where)
    c = mix(c, rgb("#9aa2a6"), 0.30 * scar)
    c = mix(c, HEM, 0.75 * smooth(0.972, 0.995, t.c) * smooth(0.10, 0.2, x))
    return Skin(c, relief, thin=0.10 * smooth(0.6, 1.0, x), rough=0.58)


def mouth_skin(t):
    """Inside its mouth: a black rim, pale skin behind it and the dark combs of the gills."""
    rim = smooth(0.16, 0.05, t.q + 0.05 * (noise(t.x * 40.0, t.q * 9.0, 0.0, 61) - 0.5))
    c = mix(rgb("#a9b0b2"), rgb("#7d8587"), fbm(t.x * 14.0, t.s * 14.0, 0.0, 62, 3))
    comb = 0.5 + 0.5 * np.sin(t.x * L * 520.0)
    bars = smooth(0.35, 0.75, np.abs(np.sin((t.s - 0.25 * np.abs(t.x)) * 46.0))) * smooth(0.055, 0.085, np.abs(t.x)) * smooth(0.28, 0.42, t.q)
    c = mix(c, rgb("#1c1d20"), 0.86 * bars * (0.55 + 0.45 * comb))
    c = c * (1.0 - 0.72 * smooth(0.62, 0.98, np.abs(t.x) / MOUTH) - 0.25 * t.q)[..., None]            # no light gets into its corners
    c = mix(c, INK * 0.4, np.maximum(0.94 * rim, 0.95 * smooth(0.55, 0.95, t.q)))
    return Skin(c, 0.002 * bars * comb, rough=0.40)


def lobe_skin(inside):
    def paint(t):
        relief, tone, _ = hide(t.a * 0.3, t.w * 0.14, 71)
        edge = np.maximum(smooth(0.80, 0.98, t.w), np.maximum(smooth(0.10, 0.0, t.w), smooth(0.86, 0.99, t.a)))
        if inside:
            c = mix(INK, BROWN, 0.4 + tone) * (1.0 + 0.5 * tone)[..., None]
            c = mix(c, rgb("#565d62"), 0.40 * smooth(0.45, 0.0, t.a) * (1.0 - edge))
        else:
            c = mix(WHITE * (0.80 + 0.4 * tone)[..., None], rgb("#565d62"), 0.75 * smooth(0.25, 0.85, t.a + 0.25 * (fbm(t.a * 5.0, t.w * 5.0, 0.0, 73, 3) - 0.5)))
            c = mix(c, INK, 0.85 * edge)
        return Skin(c, relief, rough=0.55)
    return paint


def eye_skin(t):
    """A dark eye with a pupil that lies like a new moon."""
    x, y = t.R * np.cos(t.A * TAU), t.R * np.sin(t.A * TAU)
    d = t.R / 0.60
    iris = mix(rgb("#34291c"), rgb("#120f0d"), smooth(0.35, 0.95, d)) * (0.75 + 0.5 * fbm(np.arctan2(y, x) * 5.0, d * 3.0, 0.0, 81, 3))[..., None]
    lens = smooth(1.08, 0.92, np.hypot(x / 0.36, (y - 0.02) / 0.25)) * smooth(-0.04, 0.02, 0.22 - y - 0.9 * x ** 2)
    c = mix(iris, np.array([.004, .005, .007]), lens)
    c = mix(c, INK * 0.8, smooth(0.92, 1.02, d))
    return Skin(c, rough=mix(0.12, 0.55, smooth(0.95, 1.05, d)))


def manta():
    f = Fish("manta", L, top=[[0, 0.0], [1, 0.0]], bottom=[[0, 0.0], [1, 0.0]], wide=[[0, 0.0], [1, 0.0]], tex=(2048, 2048), centre=CENTRE)
    m = f.model
    P, N, X, S, C = face(ROWS, True)
    N[0, :, 0] = 0.0
    m.sheet(Patch("back", P, (940, 800), u=ROWS / TIP, v=ACROSS ** 0.8, N=unit(N), x=X, s=S, c=C), back_skin, mirror=True)
    # its belly is one piece from side to side, so that its spots are not the same on both; the wings are twins
    seam = int(np.searchsorted(ROWS, 0.324))
    P, N, X, S, C = face(ROWS[seam:], False)
    m.sheet(Patch("wing", P, (800, 860), u=(ROWS[seam:] - ROWS[seam]) / (TIP - ROWS[seam]), v=ACROSS ** 0.8, N=N, x=X, s=S, c=C), belly_skin, mirror=True)
    middle = np.concatenate([-ROWS[1:seam + 1][::-1], ROWS[:seam + 1]])
    P, N, X, S, C = face(middle, False)
    m.sheet(Patch("belly", P, (760, 1040), u=(middle - middle[0]) / (middle[-1] - middle[0]), v=ACROSS ** 0.8, N=N, sway=jaw(X, S), phase=3.0, x=X, s=S, c=C), belly_skin)

    # inside the mouth: its roof and its floor, that goes down with the jaw
    xs = np.concatenate([-ROWS[1:][ROWS[1:] <= MOUTH][::-1], ROWS[ROWS <= MOUTH]])
    q = np.linspace(0.0, 1.0, 12) ** 1.3
    X, Q = np.meshgrid(xs, q, indexing="ij")
    S = curve(LEAD, np.abs(X)) + 0.27 * Q
    whole = X
    X = X * (1.0 - 0.22 * Q)
    arch = smooth(0.0, 0.22, Q) * smooth(1.0, 0.72, Q) * np.maximum(1.0 - (whole / MOUTH) ** 2, 0.0) ** 0.35        # closed at its sides
    for name, top in (("roof", True), ("floor", False)):
        k = 1.0 if top else -1.0
        H = k * 0.62 * height(X, S, top) * arch
        P = np.stack([X, CENTRE - S, H], axis=-1) * L
        up = np.cross(np.gradient(P, axis=0), np.gradient(P, axis=1))
        N = unit(np.where(up[..., 2:] * k > 0.0, -up, up))
        m.sheet(Patch(name, P, (330, 230), u=(xs - xs[0]) / (xs[-1] - xs[0]), v=q, N=N, sway=0.0 if top else jaw(whole, S), phase=3.0, x=X, s=S, q=Q), mouth_skin)

    # the lobes, flat
    a, w = 1.0 - np.linspace(1.0, 0.0, 19) ** 1.45, np.linspace(0.0, 1.0, 11)
    A, W = np.meshgrid(a, w, indexing="ij")
    down = curve(LOBE, A) * W
    thick = 0.0065 * np.sqrt(np.maximum(W * (1.0 - W), 0.0)) * 2.0 * (1.0 - A ** 4) + 0.0004
    for name, k in (("lobe_out", 1.0), ("lobe_in", -1.0)):
        P = np.stack([LOBE_ROOT[0] + k * thick, CENTRE - LOBE_ROOT[1] + LOBE_LONG * A, LOBE_ROOT[2] - down], axis=-1) * L
        N = np.zeros_like(P)
        N[..., 0] = k
        m.sheet(Patch(name, P, (300, 170), u=a, v=w, N=N, sway=A, phase=9.0 + 0.96 * W, a=A, w=W), lobe_skin(k < 0.0), mirror=True)
    r = np.array([LOBE_ROOT[0], LOBE_ROOT[2], -(CENTRE - LOBE_ROOT[1])]) * L
    print("  manta: lobe_root Vector3(%.4f, %.4f, %.4f), lobe_long %.4f, jaw_hinge Vector3(0.0, %.4f, %.4f)"
          % (r[0], r[1], r[2], LOBE_LONG * L, -0.030 * L, -(CENTRE - HINGE) * L))

    # the eyes, on the sides of the head
    look = (1.0, 0.30, 0.04)
    P, N, R, A = ball(np.array([0.2305, CENTRE - 0.096, 0.004]) * L, look, 0.0132 * L, rows=7, sides=16, far=100.0)
    m.sheet(Patch("eye", P, (90, 90), N=N, R=R, A=A), eye_skin, mirror=True)
    # the skin that swells round them
    P, N, R, A = ball(np.array([0.2220, CENTRE - 0.0985, 0.004]) * L, look, 0.0190 * L, rows=6, sides=16, far=88.0)
    m.sheet(Patch("lid", P, (80, 80), N=N, R=R, A=A), lambda t: Skin(mix(INK, rgb("#3a3f44"), 0.5 * noise(t.P[..., 1] * 90.0, t.P[..., 2] * 90.0, 0.0, 83)), rough=0.55), mirror=True)

    # the little fin before the tail, the lobes beside it, and the whip
    dark = lambda t: fleshy(t, np.broadcast_to(INK * 1.15, t.r.shape + (3,)), seed=91)
    f.blade("dorsal", [[0, .858, .020], [.5, .905, .014], [1, .950, .008]], [[0, .925, .056], [.2, .945, .072], [.45, .965, .070], [.75, .975, .044], [1, .980, .022]], dark, (120, 100), 0.016)
    pale = lambda t: fleshy(t, mix(WHITE * 0.9, HEM, smooth(0.35, 0.9, t.r)), seed=92)
    f.foil("pelvic", [[0, .014, .880, -.004], [.5, .050, .945, -.006], [1, .070, 1.010, -.008]], [[0, .006, .985, -.004], [.5, .030, 1.012, -.006], [1, .058, 1.026, -.008]],
           [[0, .016], [.6, .010], [1, .002]], dark, pale, (150, 110), nr=9, nc=7)
    f.tube("whip", [(0.0, .930, .004), (0.0, 1.10, .006), (0.0, 1.40, .004), (0.0, 1.85, -.018)], [[0, .0150], [.10, .0100], [.4, .0052], [1, .0014]],
           lambda t: Skin(mix(INK * 1.1, rgb("#4a4d50"), 0.4 * noise(t.r * 60.0, t.a * 3.0, 0.0, 93)), rough=0.55), (620, 30))
    f.save()


SPECIES = {"manta": manta}
