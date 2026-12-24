"""More rays for make_fauna.py (the manta and the eagle ray have their own places): two devil
rays, the golden cownose ray and the two stingrays of the sand.

Each is one disc (Disc) from the front of its head to the root of its tail, as in fauna_manta.py:
every point of it is (x, s), x from its middle to its right and s from the front of the head, both
in lengths of the disc, and its two faces are heights over that plane. Outlines and markings were
measured on photographs of each species, most of them taken in the Galápagos.

What moves of its own accord:
- the devil rays wear the skin of the manta (shaders/manta.gdshader): a lower jaw that drops
  (part 3) and two lobes modelled flat that the shader rolls up into horns (part 9..10);
- the stingrays swim with a wave that runs back along the rim of the disc (shaders/disc.gdshader):
  UV2.x says how far out toward it a point lies, part 2 is what belongs to the tail, and the blue
  of the look map how well the sand they bury themselves in holds on to the skin.
"""
import math

import numpy as np

from fauna_big import fleshy
from fauna_common import Patch, Skin, cells, curve, fbm, line_distance, mix, noise, path, rgb, smooth, unit
from fauna_crab import ball
from fauna_fish import TAU, Fish
from fauna_manta import signed

BLACK = np.array([0.010, 0.010, 0.012])


class Disc(Fish):
    """lead and trail: [x, s] of its front and its hind edge, from the middle to the tip of the
    wing. back and belly: [s, how high its middle stands (hangs)], trunk: [s, half its width],
    wing: [x, half its thickness]. head: x where the box of its head ends, and the s between which
    it turns into the round of the trunk. edges: how far in from each edge it is round. bumps:
    [x, s, rx, rs, how high] on the back (eyes that stand up, holes)."""

    def __init__(self, name, width, lead, trail, back, belly, trunk, wing, centre=0.45, tex=(1024, 1024), head=None, edges=(0.046, 0.055), swell=1.85, under=0.85, plate=(0.14, 0.30), bumps=()):
        self.tip = lead[-1][0]
        flat = [[0, 0.0], [1, 0.0]]
        super().__init__(name, width / (2.0 * self.tip), top=flat, bottom=flat, wide=flat, tex=tex, centre=centre)
        self.lead, self.trail, self.trunk, self.wing_, self.high = lead, trail, trunk, wing, (belly, back)
        self.box, self.edges, self.swell, self.under, self.plate, self.bumps = head, edges, swell, under, plate, bumps
        x = np.linspace(0.0, 1.0, 260) ** 1.2 * self.tip
        self.edge, self.heel = np.column_stack([x, curve(lead, x)]), np.column_stack([x, curve(trail, x)])
        # the whole outline round the middle of the disc: how far out it is, by the way to it
        rim = np.concatenate([self.edge, self.heel[::-1]]) - [0.0, centre]
        a, r = np.arctan2(rim[:, 0], -rim[:, 1]), np.hypot(rim[:, 0], rim[:, 1])
        order = np.argsort(a)
        self._rim = a[order], r[order]

    def front(self, x):
        return curve(self.lead, np.minimum(np.abs(x), self.tip))

    def rear(self, x):
        return curve(self.trail, np.minimum(np.abs(x), self.tip))

    def out(self, x, s):
        """How far out toward the rim of the disc a point lies, 0..1."""
        x, s = np.abs(x), s - self.centre
        return np.clip(np.hypot(x, s) / np.interp(np.arctan2(x, -s), *self._rim), 0.0, 1.0)

    def height(self, x, s, top):
        x, s = np.abs(np.asarray(x, float)), np.asarray(s, float)
        a, b = self.front(x), self.rear(x)
        c = np.clip((s - a) / np.maximum(b - a, 1e-6), 0.0, 1.0)
        k = np.clip(s, 0.0, 1.0)
        across = 0.5 + 0.5 * np.cos(math.pi * np.minimum(x / (self.swell * curve(self.trunk, k)), 1.0))
        if self.box:
            end, s0, s1 = self.box
            across = mix(across, np.maximum(1.0 - (x / end) ** 4, 0.0), smooth(s1, s0, s))
        body = curve(self.high[top], k) * across
        for line, sign, far in ((self.edge, 1.0, self.edges[0]), (self.heel, -1.0, self.edges[1])):
            d, _, side = line_distance(x, s, line)
            d = np.minimum(np.maximum(d * side * sign, 0.0) / far, 1.0)
            body = body * np.sqrt(np.maximum(1.0 - (1.0 - d) ** 2, 0.0))
        wing = curve(self.wing_, np.minimum(x, self.tip)) * 2.6 * np.sqrt(c) * (1.0 - c) * smooth(self.plate[0], self.plate[1], x)
        h = body + wing * (1.0 if top else self.under)
        if top:
            for bx, bs, rx, rs, up in self.bumps:
                h = h + up * np.exp(-((x - bx) / rx) ** 2 - ((s - bs) / rs) ** 2)
        return h

    def face(self, xs, top, across):
        """One face of it over the rows xs: points, normals, and the maps x, s and c."""
        xs = np.asarray(xs, float)
        X = np.repeat(xs[:, None], len(across), axis=1)
        a, b = self.front(xs), self.rear(xs)
        C = np.repeat(np.asarray(across)[None], len(xs), axis=0)
        S = a[:, None] + (b - a)[:, None] * C
        k, e = (1.0 if top else -1.0), 0.004
        H = k * self.height(X, S, top)
        dx = k * (self.height(X + e, S, top) - self.height(X - e, S, top)) / (2.0 * e)
        ds = k * (self.height(X, S + e, top) - self.height(X, S - e, top)) / (2.0 * e)
        N = unit(np.stack([-dx, ds, np.ones_like(H)], axis=-1) * k)
        # round its edge both faces share a normal, that looks away from the disc
        g = np.gradient(self.edge, axis=0)
        A = np.abs(xs)
        way = unit(np.stack([np.interp(A, self.edge[:, 0], g[:, 1]) * np.sign(xs + 1e-9), np.interp(A, self.edge[:, 0], g[:, 0])], axis=-1))
        N[:, 0] = unit(np.concatenate([way, np.zeros((len(xs), 1))], axis=1) + 0.25 * N[:, 1])
        N[np.abs(xs) < 1e-9, :, 0] = 0.0
        return np.stack([X, self.centre - S, H], axis=-1) * self.L, unit(N), X, S, C

    def sheet(self, name, xs, top, across, painter, px, mirror=True, sway=None, phase=0.0, v=0.8):
        P, N, X, S, C = self.face(xs, top, across)
        xs = np.asarray(xs, float)
        self.model.sheet(Patch(name, P, px, u=(xs - xs[0]) / (xs[-1] - xs[0]), v=np.asarray(across) ** v, N=N, sway=0.0 if sway is None else sway(X, S), phase=phase, x=X, s=S, c=C),
                         painter, mirror=mirror)

    def ball(self, name, x, s, h, r, look, painter, px, rows=7, sides=16, far=100.0, sway=0.0, phase=0.0):
        """One on each side: an eye, or the lid round it. x, s, h and r in lengths of the disc."""
        P, N, R, A = ball(np.array([x, self.centre - s, h]) * self.L, look, r * self.L, rows=rows, sides=sides, far=far)
        self.model.sheet(Patch(name, P, (px, px), N=N, sway=sway, phase=phase, R=R, A=A), painter, mirror=True)

    def pad(self, name, middle, size, painter, px, rows=9, sides=14, square=1.0, mirror=True):
        """A cushion of flesh: middle (x, s, h) and half its size along each."""
        f, a = np.linspace(0.0, math.pi, rows), np.linspace(0.0, TAU, sides + 1)
        F, A = np.meshgrid(f, a, indexing="ij")
        n = np.stack([-np.cos(F), np.sin(F) * np.cos(A), np.sin(F) * np.sin(A)], axis=-1)        # its inner end first; A 0 looks ahead
        q = np.sign(n) * np.abs(n) ** square
        P = (np.array([middle[0], self.centre - middle[1], middle[2]]) + q * np.asarray(size)) * self.L
        N = unit(n / np.asarray(size))
        self.model.sheet(Patch(name, P, px, N=N, out=n[..., 0], ahead=n[..., 1], up=n[..., 2]), painter, mirror=mirror)


def hide(x, s, L, seed, scars=7):
    """The grain of its skin at (x, s): relief in metres, a faint tone (about 0) and the pale
    scratches of a life."""
    n = noise(x * L * 108.0, s * L * 108.0, 0.0, seed) + 0.7 * noise(x * L * 236.0, s * L * 236.0, 0.0, seed + 1)
    cloud = fbm(x * 5.0, s * 5.0, 0.0, seed + 2, 4) - 0.5
    scar = np.zeros(x.shape)
    luck = np.random.default_rng(seed)
    for _ in range(scars):
        at, a, long, bow = luck.uniform((0.05, 0.25), (0.62, 0.70)), luck.uniform(0.3, 1.3), luck.uniform(0.03, 0.10), luck.uniform(-0.2, 0.2)
        way = np.array([math.sin(a), math.cos(a)]) * long
        for twin in range(luck.integers(1, 4)):
            o = at + 0.011 * twin * np.array([way[1], -way[0]]) / long
            d, k, _ = line_distance(x, s, path([o - way, o + bow * np.array([way[1], -way[0]]), o + way], 7), reach=0.01)
            scar = np.maximum(scar, smooth(0.0016, 0.0005, d) * smooth(0.0, 0.3, k) * smooth(1.0, 0.6, k))
    return 0.00011 * L * n, 0.55 * cloud + 0.05 * (n - 0.85), scar


def ray_eye(iris, rim, skin, moon=0.9):
    """The eye of a ray: a dark pupil that a curtain of skin cuts into a new moon."""
    def paint(t):
        x, y = t.R * np.cos(t.A * TAU), t.R * np.sin(t.A * TAU)
        d = t.R / 0.62
        c = mix(np.asarray(iris, float), np.asarray(rim, float), smooth(0.35, 0.95, d)) * (0.70 + 0.60 * fbm(np.arctan2(y, x) * 5.0, d * 3.0, 0.0, 81, 3))[..., None]
        lens = smooth(1.08, 0.92, np.hypot(x / 0.40, (y - 0.02) / 0.27)) * smooth(-0.04, 0.02, 0.25 - y - moon * x ** 2)
        c = mix(c, np.array([.004, .005, .007]), lens)
        c = mix(c, np.asarray(skin, float), smooth(0.92, 1.02, d))
        return Skin(c, rough=mix(0.12, 0.55, smooth(0.95, 1.05, d)))
    return paint


def slits(c, relief, x, s, lines, dark, shade, L, wide=1.0):
    """The gills under its throat: a dark line for each, a pale flap ahead of it."""
    for pts in lines:
        d, at, side = line_distance(x, s, path(pts, 9), reach=0.03)
        ends = smooth(0.0, 0.12, at) * smooth(1.0, 0.90, at)
        slit = np.exp(-(d / (0.0026 * wide)) ** 2) * ends
        ahead = np.exp(-((d - 0.007 * wide) / (0.0055 * wide)) ** 2) * (side < 0.0) * ends
        behind = np.exp(-(d / (0.011 * wide)) ** 2) * (side > 0.0) * ends
        c = mix(c, shade, 0.34 * behind)
        c = mix(c, dark, 0.86 * slit)
        c = c * (1.0 + 0.07 * ahead)[..., None]
        relief = relief + L * (0.0018 * ahead - 0.0031 * slit)
    return c, relief


# ------------------------------------------------------------ the devil rays ---

def devil(f, rows, across, back, belly, px, mouth, hinge, gape, lobe, eye, inside, lobes, fins, detail=1.0, seam=2.2):
    """A devil ray over the disc f. mouth: x of its corners, hinge: s where its jaw turns, gape: how
    deep it is. lobe: (x, s, h) of the root of one, its length and its [along, how wide]. eye: (x, s,
    h, r). back, belly, inside, lobes (outside, inside) and fins paint it."""
    m, L = f.model, f.L
    rows = np.asarray(rows, float)
    f.sheet("back", rows, True, across, back, px[0])
    jaw = lambda x, s: np.sqrt(np.maximum(1.0 - (np.abs(x) / mouth) ** 2, 0.0)) * smooth(hinge, hinge * 0.45, s)
    # its throat is one piece from side to side, the wings are twins
    k = int(np.searchsorted(rows, seam * mouth))
    f.sheet("wing", rows[k:], False, across, belly, px[1])
    f.sheet("belly", np.concatenate([-rows[1:k + 1][::-1], rows[:k + 1]]), False, across, belly, px[2], mirror=False, sway=jaw, phase=3.0)
    # inside the mouth: its roof, and its floor, that goes down with the jaw
    half = rows[rows <= mouth + 1e-9]
    xs = np.concatenate([-half[1:][::-1], half])
    q = np.linspace(0.0, 1.0, int(round(5 + 7 * detail))) ** 1.3
    X, Q = np.meshgrid(xs, q, indexing="ij")
    S = f.front(X) + gape * Q
    whole = X
    X = X * (1.0 - 0.22 * Q)
    arch = smooth(0.0, 0.22, Q) * smooth(1.0, 0.72, Q) * np.maximum(1.0 - (whole / mouth) ** 2, 0.0) ** 0.35
    for name, top in (("roof", True), ("floor", False)):
        k = 1.0 if top else -1.0
        P = np.stack([X, f.centre - S, k * 0.62 * f.height(X, S, top) * arch], axis=-1) * L
        up = np.cross(np.gradient(P, axis=0), np.gradient(P, axis=1))
        N = unit(np.where(up[..., 2:] * k > 0.0, -up, up))
        m.sheet(Patch(name, P, px[3], u=(xs - xs[0]) / (xs[-1] - xs[0]), v=q, N=N, sway=0.0 if top else jaw(whole, S), phase=3.0, x=X, s=S, q=Q, w=np.abs(whole) / mouth), inside)
    # the lobes, flat
    root, long, wide = lobe
    a, w = 1.0 - np.linspace(1.0, 0.0, int(round(9 + 10 * detail))) ** 1.45, np.linspace(0.0, 1.0, int(round(6 + 5 * detail)))
    A, W = np.meshgrid(a, w, indexing="ij")
    down = curve(wide, A) * W
    thick = 0.0065 * np.sqrt(np.maximum(W * (1.0 - W), 0.0)) * 2.0 * (1.0 - A ** 4) + 0.0004
    for name, k, paint in (("lobe_out", 1.0, lobes[0]), ("lobe_in", -1.0, lobes[1])):
        P = np.stack([root[0] + k * thick, f.centre - root[1] + long * A, root[2] - down], axis=-1) * L
        N = np.zeros_like(P)
        N[..., 0] = k
        m.sheet(Patch(name, P, px[4], u=a, v=w, N=N, sway=A, phase=9.0 + 0.96 * W, a=A, w=W), paint, mirror=True)
    r = np.array([root[0], root[2], -(f.centre - root[1])]) * L
    print("  %s: \"wing_span\": %.3f, \"jaw_hinge\": Vector3(0.0, %.4f, %.4f), \"lobe_root\": Vector3(%.4f, %.4f, %.4f), \"lobe_long\": %.4f"
          % (f.name, f.tip * L, -0.030 * L, -(f.centre - hinge) * L, r[0], r[1], r[2], long * L))
    # the eyes, on the sides of the head, and the skin that swells round them
    x, s, h, r = eye
    look = (1.0, 0.30, 0.04)
    f.ball("eye", x, s, h, r, look, ray_eye(*fins["eye"]), 72, rows=int(4 + 3 * detail), sides=int(10 + 6 * detail))
    f.ball("lid", x - 0.62 * r, s + 0.10 * r, h, 1.42 * r, look, lambda t: Skin(mix(*fins["lid"], 0.5 * noise(t.P[..., 1] * 90.0, t.P[..., 2] * 90.0, 0.0, 83)), rough=0.55), 64,
           rows=int(3 + 3 * detail), sides=int(10 + 6 * detail), far=88.0)


MUNK_ROWS = [0, .045, .085, .114, .132, .146, .156, .172, .200, .250, .32, .41, .51, .61, .70, .78, .830, .850]
MUNK_ACROSS = np.linspace(0.0, 1.0, 13) ** 1.5


def devil_ray():
    """Munk's devil ray (Mobula munkiana), 1 m from tip to tip: the small one of the great
    schools. Lavender-grey to brown with a black collar, a white patch behind each eye and a white
    front edge to its wings; white below, dusky behind and at the tips."""
    f = Disc("devil_ray", 1.02,
             lead=[[0, .026], [.045, .020], [.085, .012], [.112, .016], [.130, .036], [.142, .064], [.150, .094], [.160, .120], [.180, .138], [.22, .158], [.30, .192], [.42, .244], [.55, .306], [.66, .368],
                   [.75, .434], [.81, .498], [.840, .552], [.850, .592]],
             trail=[[0, .985], [.05, .972], [.12, .930], [.22, .868], [.34, .806], [.46, .756], [.58, .714], [.68, .684], [.76, .660], [.81, .640], [.840, .620], [.850, .602]],
             back=[[0, .010], [.03, .034], [.08, .058], [.15, .082], [.25, .104], [.38, .112], [.50, .102], [.65, .075], [.80, .045], [.90, .029], [1.0, .018]],
             belly=[[0, .010], [.03, .026], [.08, .044], [.15, .060], [.25, .076], [.38, .084], [.50, .078], [.65, .058], [.80, .034], [.90, .021], [1.0, .012]],
             trunk=[[0, .15], [.10, .160], [.30, .175], [.50, .160], [.70, .115], [.85, .070], [1.0, .030]],
             wing=[[0, .044], [.20, .042], [.30, .034], [.45, .024], [.60, .015], [.75, .0072], [.82, .0032], [.850, .0008]], head=(.172, .05, .17), edges=(.040, .050), plate=(.11, .24))
    L = f.L
    lilac, brown, pale, ink, white, dusk = rgb("#544c55"), rgb("#4a3f3c"), rgb("#807a86"), rgb("#17151a"), rgb("#e2e5e4"), rgb("#4e5058")

    def back(t):
        x, s = np.abs(t.x), t.s
        relief, tone, scar = hide(x, s, L, 11)
        c = mix(lilac, brown, np.clip(0.45 + 1.3 * (fbm(x * 3.0, s * 3.0, 0.0, 5, 3) - 0.5), 0.0, 1.0)) * (1.0 + 0.55 * tone)[..., None]
        streak = fbm(x * 34.0, s * 5.0, 0.0, 7, 3) - 0.5
        c = c * (1.0 + 0.16 * streak * smooth(0.18, 0.3, s))[..., None]
        # a dark strip over the mouth, a paler nape, and behind it the black collar with its smears
        wob = 0.030 * (fbm(x * 13.0, s * 13.0, 0.0, 21, 4) - 0.5)
        nape = smooth(0.024, 0.046, s + wob) * smooth(0.165, 0.115, s + 0.35 * x + wob) * smooth(0.185, 0.150, x)
        c = mix(c, pale * (1.0 + 0.5 * tone)[..., None], 0.72 * nape)
        at = s - 0.176 + 0.42 * (x - 0.08) * smooth(0.05, 0.12, x) + 1.6 * wob
        collar = smooth(0.034, 0.010, np.abs(at)) * smooth(0.215, 0.165, x) * (0.42 + 0.58 * smooth(0.06, 0.13, x + 2.0 * wob))
        c = mix(c, ink, 0.80 * collar)
        spot = smooth(1.2, 0.5, np.hypot(x / 0.034, (s - 0.142) / 0.017) + 6.0 * wob)
        c = mix(c, ink * 1.5, 0.62 * spot)
        c = mix(c, ink, 0.75 * smooth(0.030, 0.012, s - f.front(x)) * smooth(0.13, 0.10, x))
        c = mix(c, rgb("#8a5a2c"), 0.60 * smooth(1.2, 0.5, np.hypot((x - 0.136) / 0.017, (s - 0.060) / 0.026) + 3.0 * wob))          # rusty before the eyes
        # the white of its belly comes up behind the eye
        cheek = smooth(1.12, 0.80, np.hypot((x - 0.166) / 0.016, (s - 0.116) / 0.018) + 3.0 * wob)
        c = mix(c, white, 0.95 * cheek)
        # darker toward the tips, and the front edge white, broader out there
        c = c * (1.0 - 0.34 * smooth(0.48, 0.82, x))[..., None]
        near = (s - f.front(x)) / (0.0055 + 0.0085 * smooth(0.25, 0.75, x))
        c = mix(c, white * 0.96, 0.95 * smooth(1.35, 0.75, near) * smooth(0.19, 0.23, x))
        c = mix(c, ink * 1.4, 0.5 * smooth(0.965, 0.995, t.c) * smooth(0.12, 0.3, x))
        c = mix(c, rgb("#8d8791"), 0.26 * scar)
        ridge = np.exp(-(x / 0.012) ** 2) * smooth(0.40, 0.7, s)
        return Skin(c, relief + L * 0.0022 * ridge, rough=0.55)

    gills = [((.090, .190), (.120, .176), (.146, .174)), ((.082, .226), (.112, .212), (.141, .210)), ((.073, .262), (.103, .249), (.132, .249)), ((.064, .297), (.092, .286), (.119, .287)), ((.056, .330), (.080, .321), (.104, .323))]

    def belly(t):
        x, s = np.abs(t.x), t.s
        relief, tone, scar = hide(x, s, L, 41)
        c = white * (0.96 + 0.34 * tone)[..., None]
        fan = np.sin(np.arctan2(x - 0.08, s - 0.22) * 44.0 + 2.0 * noise(x * 6.0, s * 6.0, 0.0, 43))
        c = c * (1.0 + 0.022 * fan * smooth(0.18, 0.32, x))[..., None]
        # the hind half of the wings is grey, and so are their very tips
        line = curve([[0, .93], [.12, .86], [.25, .74], [.40, .635], [.55, .565], [.70, .550], [.80, .565], [.85, .592]], np.minimum(x, .85))
        smoke = fbm(x * 9.0, s * 9.0, 0.0, 47, 4) - 0.5
        k = smooth(-0.028, 0.045, s - line + 0.050 * smoke) * smooth(0.06, 0.16, x)
        c = mix(c, dusk * (1.0 + 0.9 * tone)[..., None], 0.80 * k)
        c = mix(c, dusk, 0.45 * smooth(0.70, 0.84, x))
        # a grey chin, and the black patch at the root of the wing that shows behind the eye
        lead = s - f.front(x)
        c = mix(c, rgb("#5a5c63"), 0.60 * smooth(0.050, 0.006, lead + 0.03 * smoke) * smooth(0.150, 0.110, x))
        c = mix(c, BLACK, 0.9 * smooth(0.014, 0.004, lead) * smooth(0.120, 0.106, x))
        patch = smooth(1.15, 0.80, np.hypot((x - 0.180) / 0.017, (s - 0.153) / 0.020) + 0.8 * smoke)
        patch = np.maximum(patch, smooth(0.008, 0.003, lead) * smooth(0.160, 0.166, x) * smooth(0.206, 0.196, x))
        c = mix(c, ink, 0.92 * patch)
        c, relief = slits(c, relief, x, s, gills, rgb("#3b3d42"), rgb("#6e747a"), L, wide=0.8)
        c = mix(c, rgb("#a4abb0"), 0.22 * scar)
        c = mix(c, dusk * 0.8, 0.7 * smooth(0.972, 0.995, t.c) * smooth(0.10, 0.2, x))
        return Skin(c, relief, thin=0.12 * smooth(0.45, 0.8, x), rough=0.56)

    def inside(t):
        c = mix(rgb("#b4aea2"), rgb("#7d7a74"), fbm(t.x * 20.0, t.s * 20.0, 0.0, 62, 3))
        bars = smooth(0.35, 0.75, np.abs(np.sin((t.s - 0.25 * np.abs(t.x)) * 70.0))) * smooth(0.02, 0.045, np.abs(t.x)) * smooth(0.28, 0.42, t.q)
        c = mix(c, rgb("#26262a"), 0.7 * bars)
        c = c * (1.0 - 0.72 * smooth(0.62, 0.98, t.w) - 0.25 * t.q)[..., None]
        c = mix(c, BLACK, np.maximum(0.90 * smooth(0.14, 0.04, t.q), 0.95 * smooth(0.55, 0.95, t.q)))
        return Skin(c, 0.0, rough=0.42)

    def lobe(within):
        def paint(t):
            edge = np.maximum(0.6 * smooth(0.88, 0.99, t.w), smooth(0.70, 0.86, t.a))
            grain = fbm(t.a * 9.0, t.w * 5.0, 0.0, 71, 3) - 0.5
            if within:
                c = rgb("#8d8f94") * (1.0 + 0.4 * grain)[..., None]
                c = c * (1.0 + 0.04 * np.sin(t.a * 90.0))[..., None]
            else:
                c = mix(white, rgb("#a9abb0"), smooth(0.35, 0.75, t.a + 0.3 * grain)) * (1.0 + 0.2 * grain)[..., None]
                c = mix(c, mix(rgb("#7a4c26"), ink, 0.35 + 0.65 * smooth(0.2, 0.6, t.a)), 0.9 * smooth(0.26, 0.10, t.w + 0.1 * grain))       # rusty along its upper edge
            return Skin(mix(c, ink, 0.92 * edge), rough=0.52)
        return paint

    devil(f, MUNK_ROWS, MUNK_ACROSS, back, belly, ((520, 470), (430, 460), (300, 440), (120, 80), (150, 90)), mouth=.114, hinge=.170, gape=.15,
          lobe=((.112, .046, .016), .215, [[0, .098], [.15, .112], [.40, .118], [.65, .106], [.82, .080], [.92, .052], [.97, .032], [1.0, .008]]), eye=(.147, .078, .002, .0150),
          inside=inside, lobes=(lobe(False), lobe(True)), fins={"eye": (rgb("#4a2c16"), rgb("#1d1410"), ink), "lid": (ink, rgb("#6a4a30"))}, detail=0.0)

    def small(t):
        rim = np.maximum(smooth(0.55, 0.95, t.r), np.maximum(smooth(0.25, 0.05, t.q), smooth(0.75, 0.95, t.q)))
        return fleshy(t, mix(rgb("#8b8890"), brown * 0.7, rim), seed=91)
    f.blade("dorsal", [[0, .900, .018], [.5, .935, .014], [1, .968, .010]], [[0, .945, .058], [.2, .962, .074], [.45, .980, .072], [.75, .990, .045], [1, .996, .024]], small, (90, 80), 0.013, nr=4, columns=6)
    grey = lambda t: fleshy(t, mix(white * 0.86, dusk, smooth(0.35, 0.9, t.r)), seed=92)
    f.foil("pelvic", [[0, .014, .900, -.002], [.5, .040, .955, -.004], [1, .056, 1.005, -.006]], [[0, .004, .985, -.002], [.5, .024, 1.008, -.004], [1, .048, 1.018, -.006]], [[0, .014], [.6, .009], [1, .002]],
           lambda t: fleshy(t, np.broadcast_to(brown * 0.8, t.r.shape + (3,)), seed=93), grey, (80, 60), nr=4, nc=4)

    def whip(t):
        side = np.exp(-(np.minimum(np.abs(t.a - 0.5), np.minimum(t.a, 1.0 - t.a)) / 0.05) ** 2)                    # a pale line on each side of it
        return Skin(mix(brown * 0.62, rgb("#a7a4aa"), 0.70 * side * smooth(0.6, 0.1, t.r)), rough=0.55)
    f.tube("whip", [(0.0, .955, .002), (0.0, 1.12, .004), (0.0, 1.45, .002), (0.0, 1.95, -.016)], [[0, .0130], [.10, .0085], [.4, .0048], [1, .0014]], whip, (300, 24), sides=5)
    f.save()


SICKLE_ROWS = [0, .03, .06, .09, .115, .135, .150, .162, .172, .181, .189, .197, .206, .218, .235, .262, .30, .345, .395, .45, .505, .56, .615, .67, .725, .78, .83, .875, .91, .935, .950, .957]
SICKLE_ACROSS = np.linspace(0.0, 1.0, 23) ** 1.45


def sicklefin_ray():
    """Sicklefin (or Chilean) devil ray (Mobula tarapacana), 2.6 m from tip to tip: olive-gold, with
    a long box of a head and wings like sickles, white below with a dark hem that frays into
    the white."""
    f = Disc("sicklefin_ray", 2.60,
             lead=[[0, .030], [.05, .022], [.10, .010], [.135, .008], [.158, .024], [.174, .052], [.186, .092], [.196, .140], [.206, .184], [.225, .212], [.27, .246], [.35, .306], [.45, .388], [.55, .474],
                   [.65, .562], [.75, .648], [.84, .728], [.90, .794], [.940, .856], [.955, .902], [.957, .916]],
             trail=[[0, .985], [.05, .980], [.12, .958], [.22, .920], [.34, .880], [.46, .850], [.58, .832], [.69, .828], [.79, .840], [.87, .868], [.920, .900], [.945, .920], [.957, .926]],
             back=[[0, .010], [.03, .032], [.08, .056], [.15, .078], [.25, .098], [.40, .112], [.55, .106], [.70, .080], [.83, .048], [.92, .031], [1.0, .020]],
             belly=[[0, .012], [.03, .030], [.08, .048], [.15, .062], [.25, .078], [.40, .086], [.55, .078], [.70, .056], [.83, .033], [.92, .021], [1.0, .013]],
             trunk=[[0, .200], [.10, .205], [.25, .200], [.45, .185], [.65, .140], [.82, .085], [1.0, .034]],
             wing=[[0, .044], [.22, .042], [.32, .034], [.45, .024], [.60, .0150], [.75, .0082], [.88, .0038], [.957, .0008]], head=(.222, .10, .26), edges=(.040, .046), plate=(.12, .28), tex=(2048, 2048))
    L = f.L
    olive, gold, dark, white, hem, ink = rgb("#564b31"), rgb("#786339"), rgb("#363025"), rgb("#dfe4e2"), rgb("#454c52"), rgb("#101112")

    def back(t):
        x, s = np.abs(t.x), t.s
        relief, tone, scar = hide(x, s, L, 111, 11)
        light = np.clip(0.42 + 1.7 * (fbm(x * 2.6, s * 2.6, 0.0, 105, 4) - 0.5), 0.0, 1.0)
        c = mix(olive, gold, light) * (1.0 + 0.45 * tone)[..., None]
        # dark clouds that drift over it, most of them behind the head and out on the wings
        cloud = smooth(0.44, 0.74, fbm(x * 6.0 + 4.0, s * 6.0, 0.0, 107, 5) + 0.10 * smooth(0.5, 0.8, x))
        c = mix(c, dark * (1.0 + 0.4 * tone)[..., None], 0.50 * cloud)
        # the ribs under the skin, that run out and back, and fine lines across the trunk
        fan = np.sin((s * 0.55 + x * 0.80) * 150.0 + 5.0 * noise(x * 9.0, s * 9.0, 0.0, 109))
        c = c * (1.0 + 0.030 * fan * smooth(0.16, 0.30, x) * smooth(0.85, 0.5, x))[..., None]
        c = c * (1.0 + 0.020 * np.sin(s * 210.0 + 3.0 * noise(x * 5.0, s * 5.0, 0.0, 108)) * smooth(0.22, 0.08, x) * smooth(0.26, 0.4, s))[..., None]
        wob = 0.030 * (fbm(x * 12.0, s * 12.0, 0.0, 121, 4) - 0.5)
        nape = smooth(1.15, 0.45, np.hypot(x / 0.13, (s - 0.235) / 0.060) + 5.0 * wob)
        c = mix(c, rgb("#8f8156"), 0.40 * nape)
        # the hole it breathes in through: a long slit under a fold, over the root of the wing
        d, at, side = line_distance(x, s, path([(.172, .196), (.186, .214), (.206, .236)], 7), reach=0.03)
        hole = np.exp(-(d / 0.0038) ** 2) * smooth(0.0, 0.2, at) * smooth(1.0, 0.8, at)
        c = mix(c, ink, 0.85 * hole)
        # its edges and the tips are nearly black, the front of the head dusky
        c = mix(c, dark * 0.62, 0.80 * smooth(0.011, 0.004, s - f.front(x)) * smooth(0.20, 0.24, x))
        c = mix(c, dark, 0.55 * smooth(0.70, 0.93, x))
        c = mix(c, dark * 0.7, 0.55 * smooth(0.975, 0.995, t.c))
        c = mix(c, rgb("#454b45"), 0.5 * smooth(0.040, 0.010, s - f.front(x)) * smooth(0.18, 0.15, x))
        c = mix(c, rgb("#b0a886"), 0.15 * scar)
        ridge = np.exp(-(x / 0.0085) ** 2) * smooth(0.30, 0.55, s)
        c = c * (1.0 + 0.10 * ridge)[..., None]
        return Skin(c, relief + L * (0.0040 * ridge - 0.0025 * hole + 0.0009 * np.exp(-((d - 0.007) / 0.005) ** 2) * (side < 0.0)), rough=0.56)

    gills = [((.092, .230), (.132, .212), (.172, .208)), ((.084, .276), (.124, .259), (.166, .257)), ((.074, .322), (.113, .306), (.156, .306)), ((.064, .367), (.100, .353), (.141, .354)), ((.055, .409), (.086, .398), (.122, .401))]

    def belly(t):
        x, s = np.abs(t.x), t.s
        relief, tone, scar = hide(x, s, L, 141, 9)
        c = white * (0.95 + 0.34 * tone)[..., None]
        fan = np.sin((s * 0.55 + x * 0.80) * 150.0 + 4.0 * noise(x * 8.0, s * 8.0, 0.0, 143))
        c = c * (1.0 + 0.020 * fan * smooth(0.18, 0.32, x))[..., None]
        # the dark hem: its front edge frays into the white like wet paint, along the ribs
        line = curve([[0, .945], [.10, .90], [.22, .80], [.36, .715], [.50, .720], [.65, .752], [.80, .800], [.957, .845]], np.minimum(x, .957))
        fray = 0.115 * (fbm(x * 30.0 - s * 12.0, s * 7.0 + x * 5.0, 0.0, 147, 3) - 0.5) + 0.10 * (fbm(x * 7.0, s * 7.0, 0.0, 148, 3) - 0.5)
        k = smooth(-0.012, 0.018, s - line + fray) * smooth(0.02, 0.10, x)
        c = mix(c, hem * (1.0 + 1.3 * (fbm(x * 14.0, s * 14.0, 0.0, 149, 3) - 0.5))[..., None], 0.88 * k)
        # the chin and the throat: grey-blue clouds, and the rosy line of the teeth
        lead = s - f.front(x)
        smoke = fbm(x * 15.0, s * 15.0, 0.0, 151, 4) - 0.5
        c = mix(c, rgb("#5d6b74"), 0.70 * smooth(0.02, 0.16, smoke + 0.12) * smooth(0.150, 0.060, lead) * smooth(0.215, 0.17, x))
        c = mix(c, rgb("#b98d84"), 0.75 * np.exp(-((lead - 0.014) / 0.0045) ** 2) * smooth(0.145, 0.125, x))
        c = mix(c, ink, 0.9 * smooth(0.009, 0.003, lead) * smooth(0.150, 0.135, x))
        c, relief = slits(c, relief, x, s, gills, rgb("#34383c"), rgb("#626a70"), L)
        for i, pts in enumerate(gills):                                                       # and a grey cloud at the outer end of each
            r = np.hypot((x - pts[2][0] + 0.018) / 0.027, (s - pts[2][1] - 0.010) / 0.018)
            c = mix(c, rgb("#59615f"), 0.66 * smooth(1.35, 0.35, r + 2.6 * smoke))
        c = mix(c, dark * 0.8, 0.85 * smooth(0.0075, 0.003, lead) * smooth(0.20, 0.23, x))          # the back folds round the front edge
        c = mix(c, dark, 0.80 * smooth(0.865, 0.925, x))
        c = mix(c, rgb("#a4abb0"), 0.22 * scar)
        return Skin(c, relief, thin=0.08 * smooth(0.5, 0.9, x), rough=0.56)

    def inside(t):
        c = mix(rgb("#b3aaa4"), rgb("#7f7d7b"), fbm(t.x * 14.0, t.s * 14.0, 0.0, 162, 3))
        comb = 0.5 + 0.5 * np.sin(t.x * L * 520.0)
        bars = smooth(0.35, 0.75, np.abs(np.sin((t.s - 0.25 * np.abs(t.x)) * 52.0))) * smooth(0.035, 0.060, np.abs(t.x)) * smooth(0.28, 0.42, t.q)
        c = mix(c, rgb("#1c1d20"), 0.86 * bars * (0.55 + 0.45 * comb))
        c = c * (1.0 - 0.72 * smooth(0.62, 0.98, t.w) - 0.25 * t.q)[..., None]
        c = mix(c, BLACK, np.maximum(0.92 * smooth(0.15, 0.05, t.q), 0.95 * smooth(0.55, 0.95, t.q)))
        return Skin(c, 0.0015 * bars * comb, rough=0.40)

    def lobe(within):
        def paint(t):
            grain = fbm(t.a * 11.0, t.w * 6.0, 0.0, 171, 3) - 0.5
            edge = np.maximum(smooth(0.72, 0.86, t.a + 0.12 * grain), smooth(0.93, 1.0, t.w))
            if within:
                c = mix(rgb("#a3abb0"), rgb("#5b646b"), smooth(0.2, 0.8, t.a)) * (1.0 + 0.05 * np.sin(t.a * 190.0) + 0.3 * grain)[..., None]        # the folds inside
            else:
                c = mix(rgb("#bcc3c4"), rgb("#7f8a90"), smooth(0.25, 0.75, t.a + 0.5 * grain)) * (1.0 + 0.25 * grain)[..., None]
                c = mix(c, olive * 0.9, 0.92 * smooth(0.26, 0.10, t.w + 0.1 * grain))
            return Skin(mix(c, ink, 0.94 * edge), rough=0.52)
        return paint

    devil(f, SICKLE_ROWS, SICKLE_ACROSS, back, belly, ((960, 840), (760, 800), (520, 760), (230, 160), (280, 170)), mouth=.135, hinge=.205, gape=.19,
          lobe=((.135, .062, .018), .258, [[0, .096], [.15, .112], [.40, .122], [.65, .114], [.80, .094], [.90, .068], [.955, .046], [.985, .027], [1.0, .008]]), eye=(.184, .082, -.002, .0118),
          inside=inside, lobes=(lobe(False), lobe(True)), fins={"eye": (rgb("#4a3a20"), rgb("#15120d"), dark * 0.7), "lid": (dark, olive)}, detail=0.8, seam=1.9)

    plain = lambda t: fleshy(t, mix(olive * 0.9, dark * 0.75, smooth(0.35, 0.95, t.r)), seed=191)
    f.blade("dorsal", [[0, .905, .020], [.5, .940, .016], [1, .975, .011]], [[0, .952, .062], [.2, .972, .080], [.45, .992, .078], [.75, 1.000, .048], [1, 1.004, .024]], plain, (150, 120), 0.013)
    f.foil("pelvic", [[0, .014, .905, -.003], [.5, .044, .962, -.005], [1, .060, 1.018, -.007]], [[0, .005, .988, -.003], [.5, .026, 1.014, -.005], [1, .050, 1.030, -.007]], [[0, .014], [.6, .009], [1, .002]],
           plain, lambda t: fleshy(t, mix(white * 0.9, hem, smooth(0.3, 0.8, t.r)), seed=192), (150, 110), nr=8, nc=6)
    f.tube("whip", [(0.0, .960, .003), (0.0, 1.08, .005), (0.0, 1.32, .003), (0.0, 1.72, -.014)], [[0, .0135], [.10, .0092], [.4, .0050], [1, .0013]],
           lambda t: Skin(mix(dark * 0.62, rgb("#5d5a48"), 0.5 * noise(t.r * 60.0, t.a * 3.0, 0.0, 193)), rough=0.60), (560, 30))
    f.save()


# --------------------------------------------------------------- the cownose ---

COW_ROWS = [0, .03, .06, .088, .110, .126, .136, .143, .150, .160, .178, .205, .245, .30, .37, .45, .53, .61, .69, .755, .805, .828, .835]
COW_ACROSS = np.linspace(0.0, 1.0, 16) ** 1.45


def cownose_ray():
    """Golden cownose ray (Rhinoptera steindachneri), 0.95 m across: a thick golden-brown body, a
    square forehead with a notch in it over two more lobes, eyes on the sides, a dark whip."""
    f = Disc("cownose_ray", 0.95,
             lead=[[0, .020], [.022, .013], [.055, .000], [.095, .004], [.122, .022], [.137, .050], [.143, .082], [.148, .112], [.162, .134], [.185, .151], [.24, .190], [.30, .230], [.40, .294], [.48, .340],
                   [.59, .404], [.69, .467], [.77, .530], [.815, .582], [.835, .625]],
             trail=[[0, .955], [.055, .965], [.085, .990], [.13, 1.000], [.16, .998], [.19, .978], [.23, .922], [.28, .850], [.34, .780], [.40, .736], [.50, .672], [.575, .633], [.65, .615], [.73, .608],
                    [.79, .614], [.822, .622], [.835, .632]],
             back=[[0, .036], [.02, .052], [.06, .072], [.12, .094], [.20, .116], [.32, .130], [.45, .124], [.60, .098], [.75, .064], [.88, .038], [1.0, .020]],
             belly=[[0, .020], [.02, .034], [.06, .046], [.12, .056], [.20, .066], [.32, .072], [.45, .066], [.60, .050], [.75, .032], [.88, .020], [1.0, .010]],
             trunk=[[0, .15], [.10, .155], [.25, .180], [.45, .185], [.65, .150], [.80, .100], [.92, .060], [1.0, .040]],
             wing=[[0, .050], [.18, .048], [.28, .040], [.40, .029], [.55, .018], [.70, .009], [.80, .0035], [.835, .0008]], head=(.166, .06, .19), edges=(.036, .050), plate=(.11, .24))
    L = f.L
    brown, gold, umber, chafe, white, ink = rgb("#5f452a"), rgb("#826038"), rgb("#403022"), rgb("#80766e"), rgb("#ebe7dc"), rgb("#1b1512")

    def back(t):
        x, s = np.abs(t.x), t.s
        relief, tone, scar = hide(x, s, L, 211)
        c = mix(brown, gold, np.clip(0.30 + 0.35 * smooth(0.25, 0.75, x) + 1.2 * (fbm(x * 3.0, s * 3.0, 0.0, 205, 3) - 0.5), 0.0, 1.0)) * (1.0 + 0.45 * tone)[..., None]
        fan = np.sin((s * 0.50 + x * 0.85) * 120.0 + 4.0 * noise(x * 7.0, s * 7.0, 0.0, 209))
        c = c * (1.0 + 0.030 * fan * smooth(0.16, 0.30, x))[..., None]
        # where its slime has worn away the skin is lilac-grey: along the back and behind
        worn = fbm(x * 9.0, s * 6.0, 0.0, 215, 5) + 0.10 * smooth(0.25, 0.0, x) * smooth(0.15, 0.4, s) + 0.10 * smooth(0.7, 1.0, t.c) - 0.05 * smooth(0.5, 0.75, x)
        c = mix(c, chafe * (1.0 + 0.5 * tone)[..., None], 0.34 * smooth(0.50, 0.74, worn))
        c = mix(c, umber, 0.55 * smooth(0.020, 0.004, s - f.front(x)) * smooth(0.16, 0.2, x))
        c = mix(c, umber, 0.60 * smooth(0.72, 0.83, x))
        c = mix(c, umber, 0.45 * smooth(0.965, 0.995, t.c))
        # the forehead is darker between its two bosses; behind each eye the big hole it breathes in through
        c = c * (1.0 - 0.24 * np.exp(-(x / 0.020) ** 2) * smooth(0.10, 0.02, s))[..., None]
        hole = smooth(1.25, 0.70, np.hypot((x - 0.147) / 0.011, (s - 0.142) / 0.024))
        c = mix(c, ink * 0.6, 0.92 * hole)
        c = mix(c, rgb("#c2a27a"), 0.16 * scar)
        ridge = np.exp(-(x / 0.012) ** 2) * smooth(0.45, 0.7, s)
        return Skin(c, relief + L * (0.0022 * ridge - 0.010 * hole), rough=0.50)

    gills = [((.082, .222), (.100, .216), (.118, .217)), ((.079, .250), (.097, .245), (.115, .246)), ((.075, .278), (.093, .273), (.110, .275)), ((.071, .305), (.088, .301), (.104, .303)), ((.067, .331), (.082, .328), (.097, .330))]

    def belly(t):
        x, s = np.abs(t.x), t.s
        relief, tone, scar = hide(x, s, L, 241)
        c = white * (0.96 + 0.30 * tone)[..., None]
        fan = np.sin((s * 0.50 + x * 0.85) * 120.0 + 4.0 * noise(x * 7.0, s * 7.0, 0.0, 243))
        c = c * (1.0 + 0.018 * fan * smooth(0.16, 0.30, x))[..., None]
        smoke = fbm(x * 9.0, s * 9.0, 0.0, 247, 4) - 0.5
        rim = np.maximum(smooth(0.60, 0.80, x + 0.12 * smoke), smooth(0.86, 0.985, t.c + 0.12 * smoke) * smooth(0.14, 0.24, x))
        c = mix(c, rgb("#8a6544"), 0.72 * rim)
        # the flap over its mouth ends in a fringe; the nostrils at its sides
        curtain = 0.118 + 0.10 * x ** 2
        mouth = np.exp(-((s - curtain) / 0.0034) ** 2) * smooth(0.084, 0.074, x)
        comb = 0.55 + 0.45 * np.sin(x * 620.0)
        c = mix(c, rgb("#3a3430"), 0.85 * mouth * comb)
        c = mix(c, rgb("#c9b6a6"), 0.5 * np.exp(-((s - curtain - 0.010) / 0.008) ** 2) * smooth(0.084, 0.070, x))
        d, at, _ = line_distance(x, s, path([(.070, .070), (.078, .096), (.084, .122)], 7), reach=0.03)
        fold = np.exp(-(d / 0.0028) ** 2)
        c = mix(c, rgb("#6d625b"), 0.65 * fold)
        nose = smooth(1.2, 0.6, np.hypot((x - 0.062) / 0.0085, (s - 0.080) / 0.0075))
        c = mix(c, ink, 0.85 * nose)
        c, relief = slits(c, relief, x, s, gills, rgb("#4a4440"), rgb("#8d8580"), L, wide=0.8)
        c = mix(c, brown * 0.9, 0.80 * smooth(0.012, 0.004, s - f.front(x)) * smooth(0.12, 0.15, x))
        return Skin(c, relief - L * (0.004 * mouth + 0.002 * fold + 0.006 * nose), rough=0.52)

    # the wave of its wings is the shader's own; what lies behind the wings are its pelvic fins
    f.sheet("back", COW_ROWS, True, COW_ACROSS, back, (560, 470))
    f.sheet("belly", COW_ROWS, False, COW_ACROSS, belly, (470, 420))

    def nose(t):
        under = smooth(0.10, -0.25, t.up + 0.2 * (noise(t.out * 4.0, t.ahead * 4.0, 0.0, 251) - 0.5))
        c = mix(mix(brown, umber, 0.35), white * 0.95, under)
        return Skin(c * (0.92 + 0.16 * noise(t.out * 9.0, t.ahead * 9.0, 0.0, 252))[..., None], rough=0.50)
    f.pad("lobe", (.052, .034, -.030), (.056, .046, .019), nose, (90, 90), rows=6, sides=9, square=0.92)
    print("  cownose_ray: \"wing_span\": %.3f" % (f.tip * L))
    look = (1.0, 0.16, 0.10)
    f.ball("eye", .136, .078, .012, .0170, look, ray_eye(rgb("#8a6a3c"), rgb("#2b1f14"), umber * 0.8), 72, rows=5, sides=12)
    f.ball("lid", .1235, .080, .013, .0250, look, lambda t: Skin(mix(brown, umber, 0.6 * noise(t.P[..., 1] * 90.0, t.P[..., 2] * 90.0, 0.0, 253)), rough=0.52), 60, rows=4, sides=12, far=88.0)
    dark = lambda t: fleshy(t, np.broadcast_to(ink * 1.5, t.r.shape + (3,)), seed=291)
    f.blade("dorsal", [[0, .895, .022], [.5, .935, .018], [1, .975, .014]], [[0, .945, .062], [.2, .965, .078], [.45, .985, .076], [.75, 1.000, .048], [1, 1.008, .026]], dark, (90, 80), 0.014, nr=4, columns=7)
    f.foil("pelvic", [[0, .030, .850, .002], [.5, .085, .930, -.002], [1, .124, 1.000, -.006]], [[0, .008, 1.055, .000], [.5, .048, 1.076, -.003], [1, .104, 1.045, -.006]], [[0, .022], [.6, .013], [1, .003]],
           lambda t: fleshy(t, mix(brown, umber, smooth(0.4, 1.0, t.c)), seed=292), lambda t: fleshy(t, mix(white * 0.94, brown, 0.6 * smooth(0.5, 1.0, t.r)), seed=293), (110, 90), nr=6, nc=5)
    whip = lambda t: Skin(mix(ink * 1.25, rgb("#5a4636"), 0.45 * smooth(0.12, 0.0, t.r) + 0.12 * noise(t.r * 80.0, t.a * 3.0, 0.0, 294)), rough=0.55)
    f.tube("whip", [(0.0, .930, .008), (0.0, 1.15, .012), (0.0, 1.55, .008), (0.0, 2.35, -.030)], [[0, .0230], [.08, .0130], [.35, .0062], [1, .0015]], whip, (330, 24), sides=6)
    f.tube("spine", [(0.0, .985, .030), (0.0, 1.06, .031), (0.0, 1.14, .020)], [[0, .0040], [.4, .0044], [1, .0005]], lambda t: Skin(np.broadcast_to(rgb("#7d7059"), t.r.shape + (3,)), rough=0.5), (60, 16), sides=5, flat=0.5)
    f.save()


# ------------------------------------------------------------- the stingrays ---

def sting_eyes(f, eye, look, iris, lid):
    """The eyes of a stingray, that stand up from its back: eye (x, s, r). They are what
    shows of it when it lies in the sand, and they go up and down with the skin they stand on."""
    x, s, r = eye
    k = float(wave(f)(np.array(x), np.array(s)))
    h = float(f.height(np.array(x), np.array(s), True)) + 0.25 * r
    print("  %s: its eyes stand %.4f high, its back %.4f" % (f.name, (h + r) * f.L, max(row[1] for row in f.high[1]) * f.L))
    f.ball("eye", x, s, h, r, look, ray_eye(*iris, moon=1.6), 110, rows=7, sides=16, sway=k)
    f.ball("lid", x - 0.50 * r * look[0], s + 0.12 * r, h - 0.10 * r, 1.36 * r, (look[0], look[1], look[2] + 0.25), lid, 90, rows=7, sides=16, far=96.0, sway=k)


def lash(f, line, radius, painter, px, folds, spine, bone, sides=8):
    """The tail of a stingray, straight back from the disc: a whip, the folds of skin along it
    ([name, root, tips, painter, px], see Fish.blade) and the sting that lies on it."""
    f.tube("tail", line, radius, painter, px, sides=sides, flat=0.86, limb=2.0)
    for name, root, tips, paint, size in folds:
        f.blade(name, root, tips, paint, size, 0.004, nr=4, columns=15, limb=2.0)
    f.tube("spine", spine, [[0, .0052], [.25, .0060], [.8, .0034], [1, .0004]], bone, (170, 24), sides=6, flat=0.45, limb=2.0)
    print("  %s: \"whip\": Vector3(%.4f, %.4f, %.4f), \"disc_wide\": %.3f" % (f.name, line[0][2] * f.L, (line[0][1] - f.centre) * f.L, (line[-1][1] - line[0][1]) * f.L, f.tip * f.L))


def wave(f):
    """How much of the wave that runs along the rim of the disc each point takes: little at the
    snout, nothing where the tail leaves it."""
    return lambda x, s: (smooth(0.30, 1.0, f.out(x, s)) ** 1.25 * (0.30 + 0.70 * smooth(0.10, 0.45, s))
                         * mix(1.0, smooth(0.06, 0.26, np.abs(x)), smooth(0.55, 0.85, s)))


STING_ROWS = np.array([0, .022, .044, .064, .080, .094, .107, .120, .134, .150, .170, .200, .240, .285, .335, .385, .430, .470, .505, .535, .558, .572, .580])
STING_ACROSS = np.linspace(0.0, 1.0, 21) ** 1.25              # the same for both faces, or the wave would push one through the other


def both_wings(f, rows, across, back, px):
    """The back of a stingray, that is not the same on both sides: each wing from the middle out,
    so that its triangles are those of the belly under it."""
    for name, side in (("right", 1.0), ("left", -1.0)):
        f.sheet(name, side * rows, True, across, back, px, mirror=False, sway=wave(f), v=0.86)


def stingray():
    """Diamond stingray (Hypanus dipterurus), 1 m across: a plain dark lozenge that lies in the
    sand with its eyes out, a whip half as long again as its disc with a fold of skin above and
    another below."""
    f = Disc("stingray", 1.00,
             lead=[[0, .000], [.025, .004], [.06, .018], [.10, .040], [.16, .076], [.24, .128], [.32, .184], [.40, .246], [.47, .312], [.525, .378], [.560, .436], [.576, .480], [.580, .505]],
             trail=[[0, .925], [.045, .935], [.075, .962], [.11, .982], [.15, .980], [.20, .958], [.27, .908], [.35, .838], [.43, .756], [.50, .672], [.545, .602], [.570, .550], [.580, .515]],
             back=[[0, .010], [.04, .024], [.10, .044], [.18, .072], [.28, .098], [.40, .110], [.55, .100], [.70, .075], [.83, .050], [.93, .034], [1.0, .024]],
             belly=[[0, .006], [.10, .012], [.30, .018], [.60, .016], [.85, .011], [1.0, .008]],
             trunk=[[0, .10], [.10, .125], [.22, .150], [.40, .165], [.60, .140], [.78, .095], [.92, .056], [1.0, .040]],
             wing=[[0, .034], [.15, .033], [.25, .027], [.36, .019], [.46, .012], [.54, .0055], [.575, .0018], [.580, .0006]], edges=(.075, .060), swell=2.1, under=0.35, plate=(.06, .20),
             bumps=((.098, .212, .036, .040, .022), (.112, .262, .018, .026, -.016)), tex=(2048, 1536), centre=0.46)
    L = f.L
    slate, umber, pale, white, ink = rgb("#4a4642"), rgb("#383027"), rgb("#87827a"), rgb("#ddd8cc"), rgb("#151413")

    def back(t):
        x, s, a = t.x, t.s, np.abs(t.x)
        relief, tone, scar = hide(x + 3.0, s, L, 311, 0)
        c = mix(slate, umber, np.clip(0.45 + 1.5 * (fbm(x * 3.0, s * 3.0, 0.0, 305, 4) - 0.5), 0.0, 1.0)) * (1.0 + 0.55 * tone)[..., None]
        # rays of its wings under the skin, and pale films of slime that come off it in shreds
        fan = np.sin(np.arctan2(a - 0.02, s - 0.30) * 58.0 + 3.0 * noise(x * 8.0, s * 8.0, 0.0, 309))
        c = c * (1.0 + 0.035 * fan * smooth(0.10, 0.25, a))[..., None]
        shred = fbm(x * 7.0 - s * 3.0, s * 7.0 + x * 3.0, 0.0, 315, 5)
        film = smooth(0.585, 0.650, shred) * smooth(0.45, 0.62, fbm(x * 2.2, s * 2.2, 0.0, 316, 3))
        c = mix(c, pale * (0.70 + 0.6 * noise(x * 130.0, s * 130.0, 0.0, 317))[..., None], 0.24 * film)
        c = mix(c, ink, 0.45 * smooth(0.965, 1.0, f.out(x, s)))
        # low thorns down the middle of the back, two short rows on the shoulders
        k = (s - 0.30) / 0.0150
        thorn = smooth(0.0052, 0.0022, np.hypot(a, (k - np.round(k)) * 0.0150)) * smooth(0.30, 0.33, s) * smooth(0.93, 0.90, s)
        side = smooth(0.0044, 0.0018, np.hypot(a - 0.062 + 0.10 * (s - 0.42), (k - np.round(k)) * 0.0150)) * smooth(0.37, 0.39, s) * smooth(0.50, 0.48, s)
        thorn = np.maximum(thorn, side)
        c = mix(c, pale * 1.05, 0.50 * thorn)
        # the holes it breathes in through, behind the eyes
        hole = smooth(1.15, 0.70, np.hypot((a - 0.113 - 0.10 * (s - 0.262)) / 0.0155, (s - 0.262) / 0.0270))
        lip = np.exp(-((np.hypot((a - 0.113) / 0.0155, (s - 0.262) / 0.0270) - 1.22) / 0.16) ** 2)
        c = mix(c, pale * 0.85, 0.30 * lip * (1.0 - hole))
        c = mix(c, BLACK, 0.95 * hole)
        # how the sand stays on it: everywhere but on the eyes and the holes, last of all on the hump
        clear = smooth(1.0, 1.5, np.hypot((a - 0.103) / 0.034, (s - 0.232) / 0.060))
        grip = np.clip(0.34 + 0.40 * smooth(0.45, 0.95, f.out(x, s)) + 1.25 * (fbm(x * 8.0, s * 8.0, 0.0, 321, 4) - 0.5) + 0.25 * (noise(x * 90.0, s * 90.0, 0.0, 322) - 0.5), 0.14, 1.0) * clear
        return Skin(c, relief * 1.4 + L * (0.0035 * thorn - 0.010 * hole + 0.0016 * lip), rough=0.60, silver=grip)

    gills = [((.060, .300), (.078, .292), (.098, .294)), ((.058, .330), (.077, .323), (.096, .325)), ((.055, .360), (.073, .354), (.092, .356)), ((.051, .388), (.068, .383), (.086, .385)), ((.047, .415), (.062, .411), (.078, .413))]

    def belly(t):
        x, s = np.abs(t.x), t.s
        relief, tone, _ = hide(x, s, L, 341, 0)
        out = f.out(x, s)
        smoke = fbm(x * 9.0, s * 9.0, 0.0, 347, 4) - 0.5
        c = white * (0.95 + 0.30 * tone)[..., None]
        c = mix(c, rgb("#8b8074"), 0.62 * smooth(0.78, 0.99, out + 0.12 * smoke))
        c, relief = sting_mouth(c, relief, x, s, L, 0.165, 0.055, rgb("#5a4a42"), ink)
        c, relief = slits(c, relief, x, s, gills, rgb("#5c5048"), rgb("#978b80"), L, wide=0.8)
        return Skin(c, relief, rough=0.55)

    both_wings(f, STING_ROWS, STING_ACROSS, back, (670, 900))
    f.sheet("belly", STING_ROWS, False, STING_ACROSS, belly, (400, 520), sway=wave(f), v=0.86)
    lid = lambda t: Skin(mix(slate, umber, noise(t.P[..., 1] * 90.0, t.P[..., 2] * 90.0, 0.0, 353)) * (0.9 + 0.2 * noise(t.P[..., 1] * 300.0, t.P[..., 0] * 300.0, 0.0, 354))[..., None], rough=0.58)
    sting_eyes(f, (.101, .206, .0165), (1.0, 0.34, 0.42), (rgb("#9a7d43"), rgb("#3b2d17"), umber * 0.9), lid)
    skin = lambda t: fleshy(t, mix(slate, umber, 0.5), seed=391)
    f.foil("pelvic", [[0, .024, .845, .012], [.5, .078, .935, .006], [1, .108, 1.010, .002]], [[0, .006, 1.030, .010], [.5, .046, 1.046, .006], [1, .094, 1.030, .002]], [[0, .022], [.6, .012], [1, .003]],
           skin, lambda t: fleshy(t, np.broadcast_to(white * 0.9, t.r.shape + (3,)), seed=392), (170, 140), nr=8, nc=7)

    def tail(t):
        c = mix(mix(slate, umber, 0.5), ink, smooth(0.16, 0.34, t.r))
        c = mix(c, white * 0.85, 0.75 * smooth(0.30, 0.20, np.abs(t.a - 0.75)) * smooth(0.22, 0.05, t.r))
        k = t.r * 84.0
        thorn = smooth(0.24, 0.08, np.abs(k - np.round(k))) * smooth(0.040, 0.016, np.abs(t.a - 0.25)) * smooth(0.08, 0.10, t.r) * smooth(0.30, 0.26, t.r)
        c = mix(c, pale, 0.40 * thorn)
        prickle = noise(t.r * 420.0, t.a * 22.0, 0.0, 395)
        return Skin(c * (0.86 + 0.28 * prickle)[..., None], L * (0.0030 * thorn + 0.0007 * prickle), rough=0.62)
    line = [(0.0, .800, .016), (0.0, .930, .014), (0.0, 1.12, .012), (0.0, 1.50, .010), (0.0, 2.00, .007), (0.0, 2.45, .004)]
    fold = lambda t: fleshy(t, mix(ink * 1.2, umber, 0.35 * smooth(0.5, 0.0, t.r)), seed=396)
    lash(f, line, [[0, .0240], [.07, .0360], [.14, .0290], [.24, .0200], [.38, .0130], [.60, .0070], [1, .0016]], tail, (900, 60),
         [("fold_top", [[0, 1.42, .018], [.5, 1.62, .016], [1, 1.84, .012]], [[0, 1.44, .022], [.35, 1.58, .038], [.62, 1.70, .050], [.80, 1.78, .042], [1, 1.86, .014]], fold, (260, 50)),
          ("fold_low", [[0, 1.30, .002], [.5, 1.62, .003], [1, 1.98, .003]], [[0, 1.32, -.002], [.25, 1.46, -.020], [.55, 1.66, -.026], [.8, 1.84, -.016], [1, 2.00, .000]], fold, (330, 50))],
         [(0.0, 1.17, .029), (0.0, 1.27, .031), (0.0, 1.39, .025)], lambda t: Skin(mix(rgb("#a2937a"), rgb("#5e5040"), 0.6 * smooth(0.6, 0.0, t.r)), rough=0.5))
    f.save()


def sting_mouth(c, relief, x, s, L, at, half, lips, ink):
    """The mouth of a stingray under its snout: the flap between the nostrils ends in a fringe over it."""
    k = x / half
    line = at + 0.012 * k ** 2
    mouth = np.exp(-((s - line) / 0.0036) ** 2) * smooth(1.02, 0.92, k)
    c = mix(c, lips, 0.40 * np.exp(-((s - line - 0.008) / 0.008) ** 2) * smooth(1.0, 0.85, k))
    c = mix(c, ink, 0.85 * mouth)
    curtain = at - 0.017 + 0.006 * k ** 2
    fringe = np.exp(-((s - curtain) / 0.0028) ** 2) * smooth(0.95, 0.85, k)
    c = mix(c, lips * 0.8, 0.70 * fringe)
    nose = smooth(1.2, 0.6, np.hypot((x - 0.90 * half) / 0.0085, (s - at + 0.040) / 0.0110))
    c = mix(c, ink, 0.85 * nose)
    return c, relief - L * (0.004 * mouth + 0.002 * fringe + 0.005 * nose)


MARBLE_ROWS = np.array([0, .022, .044, .064, .080, .094, .107, .120, .134, .152, .176, .208, .248, .292, .336, .380, .420, .455, .484, .506, .522, .530, .533])
MARBLE_ACROSS = np.linspace(0.0, 1.0, 21) ** 1.25


def marbled_ray():
    """Marbled ray (Taeniurops meyeni), 1.5 m across: a thick round disc, ash-grey and black like
    marble with pale nicks toward its rim, big holes behind its eyes, and a short tail with
    a deep black fold under it to the very tip."""
    f = Disc("marbled_ray", 1.50,
             lead=[[0, .000], [.04, .002], [.10, .011], [.17, .031], [.24, .061], [.31, .104], [.38, .162], [.44, .230], [.485, .304], [.515, .378], [.529, .436], [.533, .484]],
             trail=[[0, .905], [.05, .915], [.085, .940], [.12, .958], [.17, .955], [.23, .932], [.30, .890], [.37, .830], [.43, .757], [.48, .672], [.512, .596], [.528, .538], [.533, .492]],
             back=[[0, .012], [.04, .030], [.10, .056], [.18, .090], [.28, .118], [.40, .132], [.55, .120], [.70, .090], [.83, .060], [.93, .042], [1.0, .030]],
             belly=[[0, .006], [.10, .013], [.30, .020], [.60, .018], [.85, .012], [1.0, .008]],
             trunk=[[0, .10], [.10, .130], [.22, .160], [.40, .180], [.60, .155], [.78, .105], [.92, .064], [1.0, .048]],
             wing=[[0, .042], [.15, .041], [.25, .034], [.36, .024], [.45, .015], [.51, .0065], [.530, .0020], [.533, .0008]], edges=(.080, .070), swell=2.05, under=0.35, plate=(.06, .20),
             bumps=((.100, .190, .038, .042, .026), (.118, .248, .021, .030, -.020)), tex=(2048, 2048), centre=0.46)
    L = f.L
    ash, dusk, white, cream, ink = rgb("#726c67"), rgb("#4b4643"), rgb("#c4c0b7"), rgb("#e4dfd2"), rgb("#141315")

    def marble(x, s, out):
        """The black blotches at (x, s): the big ones run together over the trunk, small round ones
        out on the wings."""
        wx, ws = x + 0.030 * (fbm(x * 14.0, s * 14.0, 0.0, 405, 3) - 0.5), s + 0.030 * (fbm(x * 14.0, s * 14.0, 0.0, 406, 3) - 0.5)
        ink_ = np.zeros(x.shape)
        for size, seed, share, big in ((0.052, 411, 0.80, 0.42), (0.031, 412, 0.62, 0.36), (0.0165, 413, 0.42, 0.34)):
            f1, f2, who, dx, ds = cells(wx / size, ws / (size * 1.15), seed, 0.95)
            r = big * (0.55 + 0.75 * who)
            keep = who > 1.0 - share * (1.0 - 0.45 * smooth(0.55, 0.95, out) * (size > 0.03))
            ink_ = np.maximum(ink_, smooth(r + 0.05, r - 0.05, f1) * keep)
        return ink_

    def back(t):
        x, s, a = t.x, t.s, np.abs(t.x)
        out = f.out(x, s)
        relief, tone, scar = hide(x + 5.0, s, L, 411, 0)
        wide = fbm(x * 3.0, s * 3.0, 0.0, 407, 4) - 0.5
        c = mix(ash, dusk, np.clip(0.30 + 1.5 * wide + 0.55 * smooth(0.60, 0.95, out), 0.0, 1.0)) * (1.0 + 0.45 * tone)[..., None]
        fan = np.sin(np.arctan2(a - 0.02, s - 0.32) * 64.0 + 3.0 * noise(x * 8.0, s * 8.0, 0.0, 409))
        c = c * (1.0 + 0.030 * fan * smooth(0.12, 0.28, a))[..., None]
        spots = marble(x, s, out)
        c = mix(c, ink * (1.0 + 0.8 * noise(x * 40.0, s * 40.0, 0.0, 421))[..., None], 0.93 * spots)
        # pale nicks and dashes that lie along the rim, and a fine pepper between the blotches
        way = np.arctan2(x, 0.46 - s)
        f1, _, who, dx, dy = cells(way * 0.53 / 0.036, out / 0.050, 431, 0.9)
        dash = smooth(0.20, 0.10, np.hypot(dx * 0.62, dy * 1.7) + 0.10 * (noise(x * 160.0, s * 160.0, 0.0, 432) - 0.5)) * (who > 0.70) * smooth(0.62, 0.80, out) * smooth(0.985, 0.95, out)
        c = mix(c, white, 0.80 * dash)
        pepper = smooth(0.20, 0.10, cells(x / 0.0085, s / 0.0085, 433, 0.95)[0]) * (cells(x / 0.0085, s / 0.0085, 433, 0.95)[2] > 0.80)
        c = mix(c, mix(ink, white, noise(x * 30.0, s * 30.0, 0.0, 434) > 0.62), 0.55 * pepper)
        c = mix(c, cream, 0.85 * smooth(0.988, 0.997, out))                                                       # the belly shows round its rim
        # sharp little thorns down the middle of the back and beside it
        k = (s - 0.28) / 0.0120
        thorn = smooth(0.0044, 0.0018, np.hypot(a, (k - np.round(k)) * 0.0120)) * smooth(0.28, 0.31, s)
        side = smooth(0.0036, 0.0015, np.hypot(a - 0.050, (k - np.round(k)) * 0.0120)) * smooth(0.36, 0.38, s) * smooth(0.56, 0.54, s)
        thorn = np.maximum(thorn, side)
        c = mix(c, white * 0.9, 0.55 * thorn)
        # the holes it breathes in through, with a pale lip
        q = np.hypot((a - 0.122 - 0.10 * (s - 0.248)) / 0.0185, (s - 0.248) / 0.0310)
        hole = smooth(1.12, 0.75, q)
        lip = np.exp(-((q - 1.20) / 0.13) ** 2) * smooth(0.232, 0.262, s)
        c = mix(c, white, 0.72 * lip)
        c = mix(c, BLACK, 0.95 * hole)
        clear = smooth(1.0, 1.5, np.hypot((a - 0.108) / 0.036, (s - 0.215) / 0.066))
        grip = np.clip(0.30 + 0.45 * smooth(0.45, 0.95, out) + 1.25 * (fbm(x * 8.0, s * 8.0, 0.0, 441, 4) - 0.5) + 0.25 * (noise(x * 110.0, s * 110.0, 0.0, 442) - 0.5), 0.14, 1.0) * clear
        return Skin(c, relief * 1.2 + L * (0.0028 * thorn - 0.010 * hole + 0.0020 * lip), rough=0.58, silver=grip)

    gills = [((.066, .300), (.088, .291), (.112, .293)), ((.064, .333), (.086, .325), (.110, .327)), ((.061, .366), (.082, .359), (.105, .361)), ((.056, .397), (.076, .391), (.098, .393)), ((.051, .426), (.070, .421), (.089, .423))]

    def belly(t):
        x, s = np.abs(t.x), t.s
        relief, tone, _ = hide(x, s, L, 441, 0)
        out = f.out(x, s)
        smoke = fbm(x * 9.0, s * 9.0, 0.0, 447, 4) - 0.5
        c = cream * (0.95 + 0.30 * tone)[..., None]
        fan = np.sin(np.arctan2(x - 0.02, s - 0.32) * 74.0)
        c = c * (1.0 + 0.025 * fan * smooth(0.55, 0.85, out))[..., None]
        c = mix(c, rgb("#8d8479"), 0.45 * smooth(0.80, 0.99, out + 0.12 * smoke))
        f1, _, who, _, _ = cells(x / 0.020, s / 0.020, 451, 0.95)
        c = mix(c, dusk * 0.8, 0.75 * smooth(0.30, 0.18, f1 / (0.4 + 0.9 * who)) * (who > 0.45) * smooth(0.70, 0.90, out + 0.2 * smoke))
        c, relief = sting_mouth(c, relief, x, s, L, 0.150, 0.066, rgb("#7a6a5e"), ink)
        c, relief = slits(c, relief, x, s, gills, rgb("#5c5048"), rgb("#978b80"), L, wide=0.9)
        return Skin(c, relief, rough=0.55)

    both_wings(f, MARBLE_ROWS, MARBLE_ACROSS, back, (810, 1130))
    f.sheet("belly", MARBLE_ROWS, False, MARBLE_ACROSS, belly, (520, 640), sway=wave(f), v=0.86)
    lid = lambda t: Skin(mix(ash, ink, smooth(0.45, 0.60, fbm(t.P[..., 1] * 34.0, t.P[..., 2] * 34.0, t.P[..., 0] * 34.0, 453, 3))) * (0.9 + 0.2 * noise(t.P[..., 1] * 220.0, t.P[..., 0] * 220.0, 0.0, 454))[..., None], rough=0.56)
    sting_eyes(f, (.104, .184, .0150), (1.0, 0.34, 0.40), (rgb("#8f8370"), rgb("#2b2620"), dusk * 0.7), lid)

    def spotted(base, seed):
        def paint(t):
            c = np.broadcast_to(base, t.r.shape + (3,))
            c = mix(c, ink, 0.90 * smooth(0.55, 0.62, fbm(t.r * 9.0, t.c * 7.0, 0.0, seed, 3)))
            return fleshy(t, c, seed=seed)
        return paint
    f.foil("pelvic", [[0, .024, .835, .014], [.5, .074, .920, .008], [1, .096, .985, .003]], [[0, .006, .990, .012], [.5, .046, 1.008, .008], [1, .084, 1.000, .003]], [[0, .024], [.6, .013], [1, .003]],
           spotted(dusk, 491), lambda t: fleshy(t, np.broadcast_to(cream * 0.92, t.r.shape + (3,)), seed=492), (180, 140), nr=8, nc=7)

    def tail(t):
        back_ = smooth(0.40, 0.47, t.r)
        c = mix(ash, dusk, 0.45) * (1.0 + 0.5 * (fbm(t.r * 40.0, t.a * 6.0, 0.0, 494, 3) - 0.5))[..., None]
        c = mix(c, ink, 0.92 * smooth(0.53, 0.60, fbm(t.r * 46.0, t.a * 5.0, 0.0, 495, 3)))
        c = mix(c, cream * 0.9, 0.70 * smooth(0.28, 0.18, np.abs(t.a - 0.75)) * (1.0 - back_))
        c = mix(c, ink * 0.9, back_)
        k = t.r * 70.0
        thorn = smooth(0.24, 0.08, np.abs(k - np.round(k))) * smooth(0.036, 0.014, np.abs(t.a - 0.25)) * smooth(0.10, 0.12, t.r) * smooth(0.36, 0.30, t.r)
        c = mix(c, white * 0.9, 0.45 * thorn)
        return Skin(c, L * (0.0030 * thorn + 0.0006 * noise(t.r * 420.0, t.a * 22.0, 0.0, 496)), rough=0.60)
    line = [(0.0, .780, .020), (0.0, .920, .018), (0.0, 1.10, .016), (0.0, 1.35, .015), (0.0, 1.65, .012), (0.0, 1.92, .009)]
    dark = lambda t: fleshy(t, np.broadcast_to(ink * 0.95, t.r.shape + (3,)), seed=497)
    lash(f, line, [[0, .0300], [.10, .0460], [.18, .0380], [.34, .0250], [.52, .0165], [.74, .0095], [1, .0024]], tail, (900, 70),
         [("fold_low", [[0, 1.33, .005], [.5, 1.60, .005], [1, 1.915, .008]], [[0, 1.35, -.005], [.18, 1.42, -.035], [.45, 1.58, -.047], [.75, 1.76, -.037], [.92, 1.88, -.015], [1, 1.925, .005]], dark, (460, 80))],
         [(0.0, 1.17, .042), (0.0, 1.26, .044), (0.0, 1.37, .035)], lambda t: Skin(mix(rgb("#b5a88d"), rgb("#6e604c"), 0.6 * smooth(0.6, 0.0, t.r)), rough=0.5))
    f.save()


SPECIES = {"devil_ray": devil_ray, "sicklefin_ray": sicklefin_ray, "cownose_ray": cownose_ray, "stingray": stingray, "marbled_ray": marbled_ray}
