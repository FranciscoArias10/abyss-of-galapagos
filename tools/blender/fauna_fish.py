"""The bony fishes of make_fauna.py: a kit (Fish) and one function per species.

Outlines were measured on photographs of each species. They are given in lengths of the
fish from the tip of the snout to the root of its tail: s along it, h up from the line
between those two points.
"""
import math

import numpy as np

from fauna_common import (Model, Patch, Skin, cells, curve, fbm, grid_normals, line_distance, mix, noise, path, rgb, scales, smooth, unit)

TAU = math.tau
# places along a fish where its outline is sampled, closer together at the head
RINGS = np.array([0.0006, 0.0035, 0.0095, 0.020, 0.035, 0.055, 0.078, 0.104, 0.132, 0.162, 0.194, 0.228, 0.265, 0.305, 0.35, 0.40, 0.45,
                  0.50, 0.55, 0.60, 0.65, 0.70, 0.745, 0.79, 0.83, 0.868, 0.902, 0.935, 0.967, 1.0])
ROOT = 1.045     # the flesh of the tail's root thins out to an edge here, inside the fin


class Fish:
    """top, bottom: [s, h] of its outline without fins. wide: [s, half its width]. mid: [s, h]
    of its widest line. full: how full its cross-section is above and below that line (2 an
    ellipse, less a lens, more a box)."""

    def __init__(self, name, length, top, bottom, wide, mid=None, full=(1.9, 2.1), tex=1024, px=(1000, 420), half=11,
                 rings=RINGS, centre=0.55, bow=None):
        self.name, self.L, self.centre = name, length, centre
        self.bow = bow or (lambda x, s: 0.0)     # how far back the skin lies at x from the middle
        # the snout is round: its outline goes as the square root of the way from its tip
        root = lambda tab: [[math.sqrt(max(r[0], 0.0))] + list(r[1:]) for r in tab]
        tip = 0.5 * (top[0][1] + bottom[0][1])
        self._top, self._bottom, self._wide = root([[0, tip]] + top[1:]), root([[0, tip]] + bottom[1:]), root([[0, 0.0]] + wide[1:])
        self._mid = root(mid) if mid else None
        self.full = full
        self.model = Model(name, tex)
        self.px, self.half, self.rings = px, half, np.asarray(rings)

    # -- shape

    def top(self, s):
        return curve(self._top, np.sqrt(np.maximum(s, 0.0)))

    def bottom(self, s):
        return curve(self._bottom, np.sqrt(np.maximum(s, 0.0)))

    def width(self, s):
        return curve(self._wide, np.sqrt(np.maximum(s, 0.0)))

    def middle(self, s):
        if self._mid is None:
            return self.bottom(s) + 0.48 * (self.top(s) - self.bottom(s))
        return np.clip(curve(self._mid, np.sqrt(np.maximum(s, 0.0))), self.bottom(s) + 1e-4, self.top(s) - 1e-4)

    def place(self, x, s, h):
        """(x, s, h) in lengths of the fish -> metres in the model's space."""
        x, s, h = np.broadcast_arrays(np.asarray(x, float), np.asarray(s, float), np.asarray(h, float))
        return np.stack([x, self.centre - s, h], axis=-1) * self.L

    def side(self, s, h):
        """How far from the middle plane the right flank lies at (s, h)."""
        c = self.middle(s)
        up = h >= c
        k = np.where(up, (h - c) / np.maximum(self.top(s) - c, 1e-5), (c - h) / np.maximum(c - self.bottom(s), 1e-5))
        n = np.where(up, self.full[0], self.full[1])
        return self.width(s) * np.maximum(1.0 - np.clip(k, 0.0, 1.0) ** n, 0.0) ** (1.0 / n)

    def skin(self, s, h, off=0.0):
        """A point of the right flank, `off` lengths proud of it."""
        e = 0.004

        def at(s, h):
            x = self.side(s, h)
            return self.place(x, s + self.bow(x, s), h)
        P = at(s, h)
        a = at(s + e, h) - at(s - e, h)
        b = at(s, h + e) - at(s, h - e)
        N = unit(np.cross(b, a))
        N = np.where(N[..., :1] < 0.0, -N, N)
        return P + N * (np.asarray(off)[..., None] if np.ndim(off) else off) * self.L, N

    # -- parts

    def body(self, painter, edge=True, carve=None, shift=None):
        """edge: the root of the tail thins out to an upright edge inside its fin; three numbers
        make its last rings lower too. carve(s, f, x, h) -> (x, h) works on the round shape (f:
        the angle round it, -pi/2 the belly .. pi/2 the back), shift: see Model.body."""
        s = np.concatenate([self.rings, [1.016, 1.032, ROOT]]) if edge else self.rings
        m, n = len(s), self.half
        f = np.linspace(-0.5 * math.pi, 0.5 * math.pi, n)
        c, up, dn, w = self.middle(s), self.top(s), self.bottom(s), self.width(s)
        if edge:
            w[-3:] *= (0.84, 0.52, 0.06)
            low = np.array([1.0, 1.0, 1.0]) if edge is True else np.asarray(edge)
            up[-3:], dn[-3:] = c[-3:] + (up - c)[-3:] * low, c[-3:] - (c - dn)[-3:] * low
        S = np.repeat(s[:, None], n, axis=1)
        sn, cs = np.sin(f), np.maximum(np.cos(f), 0.0)
        ntop, nbot = self.full
        e = np.where(f >= 0.0, 2.0 / ntop, 2.0 / nbot)
        H = np.where(f >= 0.0, c[:, None] + (up - c)[:, None] * np.abs(sn) ** e, c[:, None] - (c - dn)[:, None] * np.abs(sn) ** e)
        X = w[:, None] * cs ** e
        F = np.repeat(f[None], m, axis=0)
        if carve is not None:
            X, H = carve(S, F, X, H)
        P = self.place(X, S + self.bow(X, S), H)
        tip = self.place(0.0, self.bow(0.0, 0.0), self.top(0.0))
        # normals of the whole ring, so that both halves meet smoothly, and of the round tip
        ring = np.concatenate([P, (P * [-1.0, 1.0, 1.0])[:, 1:-1][:, ::-1]], axis=1)
        du = np.gradient(np.concatenate([np.broadcast_to(tip, (1,) + ring.shape[1:]), ring]), axis=0)[1:]
        dv = (np.roll(ring, -1, axis=1) - np.roll(ring, 1, axis=1)) * 0.5
        N = unit(np.cross(du, dv))[:, :n]
        if np.mean(N[:, n // 2, 0]) < 0.0:
            N = -N
        N[:, 0, 0] = N[:, -1, 0] = 0.0
        N = unit(N)
        step = np.linalg.norm(np.diff(P, axis=1), axis=2)
        run = np.concatenate([np.zeros((m, 1)), np.cumsum(step, axis=1)], axis=1)
        mid = run[:, n // 2]
        G = run - mid[:, None]                                            # metres round the body from its widest line
        t = run / run[:, -1:]
        v = t[6:-3].mean(axis=0)
        v[0], v[-1] = 0.0, 1.0
        # along it by the way over the skin, so that a blunt face gets its share of the texture
        way = np.linalg.norm(np.diff(np.concatenate([np.broadcast_to(tip, (1,) + P.shape[1:]), P]), axis=0), axis=2).mean(axis=1)
        way = np.cumsum(way) / way.sum()
        patch = Patch("body", P, self.px, u=way, v=v, N=N, s=S, h=H, g=G, t=t, girth=run[:, -1:], x=S * self.L, f=F)
        end = None if edge else self.place(0.0, s[-1] + 0.4 * w[-1], 0.5 * (up[-1] + dn[-1]))
        self.model.body(patch, painter, tip=tip, end=end, shift=None if shift is None else shift(s) * self.L)

    def eye(self, s, h, r, painter, bulge=0.30, px=112, ball=False, aim=None, out=0.0):
        """Set in the skin: a low clear dome over it. ball: the whole front of an eyeball, where the
        skin bends too much to lay anything on it. aim: where it looks (right, forward, up) if not
        straight out of the skin, out: how far it stands proud of it."""
        rho = np.array([0.0, 0.34, 0.62, 0.84, 1.0, 1.13])
        lift = np.array([1.0, 0.90, 0.63, 0.30, 0.06, -0.02]) * bulge * r
        a = np.linspace(0.0, TAU, 17)
        R, A = np.meshgrid(rho, a, indexing="ij")
        ds, dh = R * r * np.cos(A), R * r * np.sin(A)
        # laid on the plane that touches the flank there, so that it stays round
        P0, N0 = self.skin(np.array(s), np.array(h), out)
        flank, _ = self.skin(s + ds, h + dh)
        if aim is not None:
            N0 = unit(np.asarray(aim, float))
        # as round as its own ball, not as folded as the skin round it
        dome = P0 + (self.place(0.0, s + ds, h + dh) - self.place(0.0, s, h))
        slope = np.sum((dome - P0) * N0, axis=-1, keepdims=True)
        dome = dome - N0 * slope
        k = 0.0 if ball else smooth(0.55, 1.13, R)[..., None]
        P = dome * (1.0 - k) + flank * k + N0 * (lift[:, None, None] * self.L)
        U, V = 0.5 + 0.5 * R * np.cos(A) / 1.13, 0.5 + 0.5 * R * np.sin(A) / 1.13
        # painted flat, not by rows: the texture sees the eye from the side
        flat = _flat_patch("eye", px, 1.13)
        N = _dome_normals(P, N0)
        self.model.paint(flat, painter)
        for side in (1.0, -1.0):
            f = np.array([side, 1.0, 1.0])
            idx = self.model._vertices(P * f, N * f, flat, U, V, np.zeros_like(U), np.zeros_like(U))
            out = np.sum(np.cross(P[1:, :-1] - P[:-1, :-1], P[:-1, 1:] - P[:-1, :-1]) * N[1:, 1:]) * side
            self.model._quads(idx, out < 0.0)

    def fin(self, name, root, tips, painter, px, nr=4, ripple=0.0, flutter=0.5, beat=6.0, columns=None):
        """An unpaired fin in the middle plane. root, tips: [q, s, h] of the feet of its rays and
        of their ends, q from its first ray to its last."""
        q = np.linspace(0.0, 1.0, columns or 13)
        r = np.linspace(0.0, 1.0, nr)
        A, B = curve(root, q), curve(tips, q)
        Q, R = np.meshgrid(q, r, indexing="ij")
        S = A[:, None, 0] * (1 - R) + B[:, None, 0] * R
        H = A[:, None, 1] * (1 - R) + B[:, None, 1] * R
        X = ripple * R * np.sin(Q * 9.0 + R * 1.5)
        P = self.place(X, S, H)
        N = np.zeros_like(P)
        N[..., 0] = 1.0
        patch = Patch(name, P, px, N=N, sway=R * flutter, phase=Q * beat / TAU, q=Q, r=R, s=S, h=H)
        self.model.sheet(patch, painter)

    def ribbon(self, name, pts, wide, painter, px, n=22, flutter=1.0):
        """A long filament in the middle plane: pts (s, h) along it, wide: [r, width]."""
        line = path(pts, n)
        r = np.linspace(0.0, 1.0, n)
        d = np.gradient(line, axis=0)
        d = d / np.linalg.norm(d, axis=1, keepdims=True)
        side = np.column_stack([-d[:, 1], d[:, 0]])
        w = curve(wide, r)
        q = np.linspace(0.0, 1.0, 3)
        S = line[None, :, 0] + (q[:, None] - 0.5) * w[None] * side[None, :, 0]
        H = line[None, :, 1] + (q[:, None] - 0.5) * w[None] * side[None, :, 1]
        P = self.place(np.zeros_like(S), S, H)
        N = np.zeros_like(P)
        N[..., 0] = 1.0
        Q, R = np.meshgrid(q, r, indexing="ij")
        self.model.sheet(Patch(name, P, px, N=N, sway=R * flutter, phase=R * 0.4, q=Q, r=R, s=S, h=H), painter)

    def back_fin(self, name, a, b, rays, painter, px, below=False, sink=0.012, **kw):
        """Along the back from a to b (or under the belly): rays [q, how far back it leans, how
        tall it stands]."""
        q = np.linspace(0.0, 1.0, 15)
        s = a + (b - a) * q
        lean, tall = curve(rays, q).T
        foot = self.bottom(s) + sink if below else self.top(s) - sink
        tip = foot - sink - tall if below else foot + sink + tall
        self.fin(name, np.column_stack([q, s, foot]), np.column_stack([q, s + lean, tip]), painter, px, columns=15, **kw)

    def paired_fin(self, name, s, h, foot, rays, painter, px, open_=0.6, tilt=0.0, nr=4, cup=0.15, flutter=1.0, phase=0.0, turn=0.0):
        """A pair of fins on the flanks. Its foot is a line of the skin through (s, h) by foot =
        (ds, dh) from the first ray to the last. rays: [q, length, angle] with the angle in the
        plane of the fin, 0 straight back, positive up. open_: how far it stands off the flank
        (radians), tilt: how far that plane leans out at the top, turn: about its foot."""
        q = np.linspace(0.0, 1.0, 9)
        r = np.linspace(0.0, 1.0, nr)
        P0, N0 = self.skin(s + (q - 0.5) * foot[0], h + (q - 0.5) * foot[1], -0.006)
        out = unit(N0.mean(axis=0))
        back = np.array([0.0, -1.0, 0.0])
        back = unit(back - out * np.dot(back, out))
        up = np.cross(back, out)
        up = up if up[2] > 0 else -up
        e1 = back * math.cos(open_) + out * math.sin(open_)
        e2 = unit(up * math.cos(tilt) + out * math.sin(tilt))
        normal = unit(np.cross(e2, e1))
        length, angle = curve(rays, q).T
        d = np.cos(angle)[:, None] * e1 + np.sin(angle)[:, None] * e2
        Q, R = np.meshgrid(q, r, indexing="ij")
        P = P0[:, None] + d[:, None] * (length[:, None] * R)[..., None] * self.L + normal * (cup * (R * length[:, None]) ** 2 / max(length.max(), 1e-3))[..., None] * self.L
        patch = Patch(name, P, px, sway=R * flutter, phase=np.full_like(R, phase) + Q * 0.12, q=Q, r=R, rayl=np.repeat(length[:, None], nr, 1))
        self.model.sheet(patch, painter, mirror=True)

    def blade(self, name, root, tips, painter, px, thick, nr=7, columns=11, flutter=0.0, beat=6.0, bend=None):
        """An unpaired fin with flesh in it (sharks): fin() with two sides, `thick` lengths
        through at its root and sharp all round its edge. bend: [r, how far its rays lean back
        beyond the straight line, in lengths]."""
        q = 0.5 - 0.5 * np.cos(np.linspace(0.0, math.pi, columns))
        r = np.linspace(0.0, 1.0, nr) ** 0.85
        A, B = curve(root, q), curve(tips, q)
        Q, R = np.meshgrid(q, r, indexing="ij")
        S = A[:, None, 0] * (1 - R) + B[:, None, 0] * R
        H = A[:, None, 1] * (1 - R) + B[:, None, 1] * R
        if bend is not None:
            S = S + curve(bend, R) * np.sin(math.pi * np.minimum(R, 1.0))
        body = np.sqrt(np.maximum(Q, 0.0)) * (1.0 - Q) * 2.6 * np.sqrt(np.maximum(1.0 - R, 0.0)) ** 0.8
        P = self.place(thick * 0.5 * np.maximum(body, 0.0), S, H)
        N = grid_normals(P)
        N = N if np.mean(N[..., 0]) > 0.0 else -N
        patch = Patch(name, P, px, u=q, v=r, N=N, sway=R ** 2 * flutter, phase=Q * beat / TAU, q=Q, r=R, s=S, h=H)
        self.model.sheet(patch, painter, mirror=True)

    def foil(self, name, lead, trail, thick, top, under, px, nr=12, nc=9, sway=None, limb=0.0, curl=0.0, mirror=True, up=(0.0, 0.0, 1.0)):
        """A wing on each side: lead and trail are its edges, [r, x, s, h] from the root (r 0) to
        the tip, thick: [r, how thick it is]. top and under paint its two faces (maps r along
        it, c across it from the front edge). sway: [r, how much of the limb's turn it takes],
        limb: which one it is (fauna.gdshader)."""
        r = np.linspace(0.0, 1.0, nr)
        c = np.linspace(0.0, 1.0, nc) ** 1.6
        A, B = curve(lead, r), curve(trail, r)
        A = np.stack([A[:, 0], self.centre - A[:, 1], A[:, 2]], axis=-1) * self.L
        B = np.stack([B[:, 0], self.centre - B[:, 1], B[:, 2]], axis=-1) * self.L
        mid = A[:, None] * (1.0 - c[None, :, None]) + B[:, None] * c[None, :, None]
        n = unit(np.cross(np.gradient(mid, axis=1), np.gradient(mid, axis=0)))
        n = np.where(np.sum(n * np.asarray(up), axis=-1, keepdims=True) < 0.0, -n, n)
        n = unit(n.mean(axis=1, keepdims=True) + 1e-9) * np.ones((1, nc, 1))
        th = curve(thick, r)[:, None] * self.L * 0.5 * 2.6 * np.sqrt(c)[None] * (1.0 - c)[None]
        mid = mid + n * (curl * self.L * (r[:, None] ** 2) * np.sin(math.pi * c)[None])[..., None]
        R, C = np.meshgrid(r, c, indexing="ij")
        w = curve(sway, r)[:, None] * np.ones((1, nc)) if sway is not None else np.zeros((nr, nc))
        for face, painter, k in (("top", top, 1.0), ("under", under, -1.0)):
            P = mid + n * (k * th)[..., None]
            N = grid_normals(P)
            N = N if np.sum(N * n) * k > 0.0 else -N
            # at the front edge both faces share a normal: it is round
            front = unit(mid[:, 0] - mid[:, 2])
            N[:, 0] = unit(front + N[:, 0] * 0.35)
            patch = Patch(name + "_" + face, P, px, u=r, v=c, N=N, sway=w, phase=np.full((nr, nc), float(limb)), r=R, c=C, s=self.centre - P[..., 1] / self.L, h=P[..., 2] / self.L, x=P[..., 0] / self.L)
            self.model.sheet(patch, painter, mirror=mirror)

    def tube(self, name, line, radius, painter, px, sides=8, mirror=False, flat=1.0, sway=None, limb=0.0):
        """A round thing along a line of points (x, s, h): lips, arms, whips. radius: [r, how thick
        it is], flat: how squashed across. Maps: r along it, a round it (0..1)."""
        n = max(4 if len(line) < 3 else 6, 3 * len(line) - 3)
        way = path(line, n)
        P, N, R, A = round_line(self.place(*way.T), curve(radius, np.linspace(0.0, 1.0, n)) * self.L, sides, flat)
        w = curve(sway, R) if sway is not None else np.zeros_like(R)
        self.model.sheet(Patch(name, P, px, N=N, sway=w, phase=np.full_like(R, float(limb)), r=R, a=A, s=way[:, 1:2], h=way[:, 2:3], x=P[..., 0] / self.L), painter, mirror=mirror)

    def save(self):
        self.model.save()


def round_line(pts, radius, sides, flat=1.0, up=(0.0, 0.0, 1.0)):
    """The skin of a tube along pts (n, 3): points, normals, and how far along and round it is."""
    pts = np.asarray(pts, float)
    n = len(pts)
    T = unit(np.gradient(pts, axis=0))
    side = np.cross(T, np.asarray(up, float))
    side = unit(np.where(np.linalg.norm(side, axis=1, keepdims=True) < 0.05, np.array([1.0, 0.0, 0.0]), side))
    for i in range(1, n):                                   # carried along without a twist
        v = side[i - 1] - T[i] * np.dot(side[i - 1], T[i])
        side[i] = v / max(np.linalg.norm(v), 1e-9)
    top = np.cross(side, T)
    a = np.linspace(0.0, 1.0, sides + 1)
    c, s = np.cos(a * TAU), np.sin(a * TAU)
    rad = np.asarray(radius, float)[:, None, None]
    P = pts[:, None] + side[:, None] * (c[None, :, None] * rad) + top[:, None] * (s[None, :, None] * rad * flat)
    N = unit(side[:, None] * (c[None, :, None] * flat) + top[:, None] * s[None, :, None])
    R, A = np.meshgrid(np.linspace(0.0, 1.0, n), a, indexing="ij")
    return P, N, R, A


def _flat_patch(name, px, reach):
    """A square of texture looked at from the front: maps ex, ey from -reach to reach."""
    g = np.linspace(-reach, reach, 9)
    X, Y = np.meshgrid(g, g, indexing="ij")
    P = np.stack([Y * 0.0, -X, Y], axis=-1) * 0.01
    N = np.zeros_like(P)
    N[..., 0] = -1.0
    return Patch(name, P, (px, px), N=N, ex=X, ey=Y)


def _dome_normals(P, N0):
    du = np.gradient(P, axis=0)
    dv = np.gradient(P, axis=1)
    dv[:, 0] = dv[:, -1] = (P[:, 1] - P[:, -2]) * 0.5
    N = unit(np.cross(du, dv))
    N = np.where(np.sum(N * N0, axis=-1, keepdims=True) < 0.0, -N, N)
    N[0] = N0
    return N


# ---------------------------------------------------------------- painting ---

def ray_lines(q, r, n, split=0.42, thick=0.10):
    """The rays of a fin: how much a texel is ray (0..1) and how far it lies from the middle of
    the nearest one (0..0.5, in rays). Soft rays split twice on their way out; split 1 never."""
    f = q * n
    d = np.abs(f - np.round(f))
    d1 = np.abs(d - 0.235 * smooth(split, 1.0, r))
    d2 = np.abs(d1 - 0.105 * smooth(split + 0.28, 1.08, r))
    w = thick * (1.0 - 0.5 * r)
    return np.exp(-(d2 / w) ** 2), d


def web_edge(q, r, n, cut=0.03, fray=0.03, seed=0, spines=0, notch=0.35):
    """What is left of a fin's web near its edge: 0 cut away. The web sags between the rays;
    between spines (the first `spines` rays) it is cut deep."""
    f = q * n
    d = np.abs(f - np.round(f)) * 2.0
    edge = 1.0 - cut * d ** 1.5 - fray * noise(f * 2.3, 0.0, 0.0, seed) * noise(f * 0.31, 3.0, 0.0, seed + 1) * 2.0
    if spines:
        k = f - np.floor(f)                                 # the web climbs from each spine toward the next
        spiny = 1.0 - notch * (1.0 - np.abs(2.0 * k - 1.0) ** 1.6) * (0.75 + 0.25 * k)
        edge = np.where(f < spines, np.minimum(spiny, 0.995), edge)
    return smooth(edge + 0.012, edge - 0.012, r)


def fin_skin(t, n, web, ray, root=None, spines=0, notch=0.35, cut=0.03, fray=0.03, split=0.42, seed=0, thin=0.75, L=0.3, tint=None, rough=0.5):
    """A fin: colours of the web, of the rays and of the skin at its root (each a colour or a
    map), tint(color) to paint marks over it."""
    line, d = ray_lines(t.q, t.r, n, split)
    if spines:
        stiff = np.exp(-(d / (0.085 * (1.0 - 0.75 * t.r))) ** 2)
        line = np.where(t.q * n < spines + 0.5, stiff, line)
    joints = 0.88 + 0.12 * np.cos(t.r * 95.0 + 6.0 * noise(t.q * n, 0.0, 0.0, seed + 3))
    cloud = fbm(t.q * n * 0.5, t.r * 5.0, 0.0, seed + 7, 3) - 0.5
    web, ray = np.asarray(web, float), np.asarray(ray, float)
    c = mix(np.broadcast_to(web, t.q.shape + (3,)), np.broadcast_to(ray, t.q.shape + (3,)), line * joints)
    c = c * (1.0 + 0.22 * cloud[..., None])
    meat = smooth(0.24, 0.0, t.r)
    if root is not None:
        c = mix(c, np.broadcast_to(np.asarray(root, float), c.shape), meat * 0.9)
    if tint is not None:
        c = tint(c, line)
    h = L * 0.0045 * line * (1.0 - 0.5 * t.r)
    return Skin(c, h, web_edge(t.q, t.r, n, cut, fray, seed, spines, notch),
                thin=np.clip(thin * (1.0 - 0.62 * line) * (1.0 - 0.8 * meat), 0.0, 1.0), rough=rough)


def eye_skin(t, iris, ring, pupil=0.50, skin=(0.2, 0.2, 0.2), dark_top=0.35, squash=1.0, limb=0.02, seed=3, glow=None):
    """An eye seen from the side: iris (its colour near the pupil) and ring (near its edge), with
    fine spokes; the skin round it past 1."""
    x, y = t.ex, t.ey
    d, a = np.hypot(x, y), np.arctan2(y, x)
    # a fish's pupil has a little point toward the snout
    p = np.hypot(x, y / squash) - 0.06 * np.maximum(-np.cos(a), 0.0) ** 8 * 0.0
    spokes = fbm(a * 9.0 / TAU * 6.0, d * 3.0, 0.0, seed, 3)
    c = mix(np.asarray(iris, float), np.asarray(ring, float), smooth(pupil, 0.98, d))
    c = c * (0.72 + 0.56 * spokes)[..., None]
    c = c * (1.0 - dark_top * smooth(0.1, 0.9, y) * smooth(0.3, 0.8, d))[..., None]
    c = mix(c, np.array([0.95, 0.85, 0.55]) if glow is None else np.asarray(glow, float), 0.55 * np.exp(-((p - pupil * 1.06) / 0.035) ** 2))
    c = mix(c, np.array([0.004, 0.005, 0.008]), smooth(pupil + limb, pupil - limb, p))
    c = c * (1.0 - 0.72 * np.exp(-((d - 1.0) / 0.075) ** 2))[..., None]
    c = mix(c, np.asarray(skin, float) * 0.6, smooth(0.985, 1.04, d))
    return Skin(c, 0.0, alpha=smooth(1.062, 1.035, d), rough=mix(0.12, 0.5, smooth(0.95, 1.05, d)), silver=0.40 * smooth(pupil, pupil + 0.1, d) * smooth(1.0, 0.9, d))


def scale_grid(t, fish, rows, long=0.92, start=0.0):
    """Coordinates of the scales on a body: a counts them toward the tail, b counts rows from
    the belly. The rows keep their number and shrink with the girth, as on the animal."""
    s = np.linspace(0.0, 1.0, 400)
    girth = np.interp(s, fish.rings, _girths(fish))
    size = np.maximum(girth, 0.18 * girth.max()) / rows * long
    run = np.concatenate([[0.0], np.cumsum(np.diff(s) * fish.L / size[1:])])
    return np.interp(t.s, s, run), t.t * rows


def _girths(fish):
    s = fish.rings
    f = np.linspace(-0.5 * math.pi, 0.5 * math.pi, 41)
    out = []
    for k in s:
        c, up, dn, w = fish.middle(k), fish.top(k), fish.bottom(k), fish.width(k)
        e = np.where(f >= 0, 2.0 / fish.full[0], 2.0 / fish.full[1])
        h = np.where(f >= 0, c + (up - c) * np.abs(np.sin(f)) ** e, c - (c - dn) * np.abs(np.sin(f)) ** e)
        x = w * np.maximum(np.cos(f), 0.0) ** e
        out.append(np.hypot(np.diff(x), np.diff(h)).sum() * fish.L)
    return np.array(out)


def groove(t, pts, width, fade=0.12):
    """A line drawn on the head, in (s, h): 1 on it, softer to its ends."""
    d, at, side = line_distance(t.s, t.h, path(pts, 6 * len(pts)), max(6.0 * width, 0.04))
    return np.exp(-(d / width) ** 2) * smooth(0.0, fade, at) * smooth(1.0, 1.0 - fade, at), side, d


def flap(t, pts, width):
    """The free edge of a gill cover, in (s, h), from its top down: raised in front of the line
    and gone behind it. Returns the height (0..1) and the shadow just behind the edge."""
    d, at, side = line_distance(t.s, t.h, path(pts, 6 * len(pts)), 30.0 * width)
    ends = smooth(0.0, 0.25, at) * smooth(1.0, 0.70, at)
    front = np.where(side < 0.0, 1.0, -1.0)
    return ends * np.where(front > 0, np.exp(-d / (width * 6.0)), 0.0), ends * np.where(front > 0, 0.45 * np.exp(-(d / (0.5 * width)) ** 2), np.exp(-d / width))


def scaly(t, fish, rows, long=0.92, cover=1.32, squash=1.0, seed=0, bare=None):
    """The scales of a body: edge, along, across and two random numbers of each (scales()).
    bare (0..1): where there are none, on the head."""
    a, b = scale_grid(t, fish, rows, long)
    edge, along, across, r1, r2 = scales(a, b, cover, squash, seed)
    if bare is not None:
        return edge * bare, along * bare, across * bare, 0.5 + (r1 - 0.5) * bare, 0.5 + (r2 - 0.5) * bare
    return edge, along, across, r1, r2


def nape(t, a, b, slant=0.10):
    """0 on the head, 1 on the body: the scales begin between a and b."""
    return smooth(a, b, t.s + slant * np.abs(t.h) + 0.018 * (noise(t.s * 55.0, t.h * 55.0, 0.0, 17) - 0.5))


def shingle(edge, along, across, r1, r2, size, tilt=0.35):
    """Relief of overlapping scales about `size` metres long: each climbs to its free edge, and
    lies a little askew of its neighbours."""
    lift = 0.5 + 0.5 * along - 0.55 * smooth(0.80, 1.0, edge)
    return size * 0.060 * (lift + tilt * ((r1 - 0.5) * along + (r2 - 0.5) * across) * 1.6)


def shaded(t, c, back=0.80, belly=1.0, grain=0.10, seed=21):
    """The last pass over a body: a darker back, a skin that is never one flat colour."""
    up = smooth(-0.35, 1.0, t.N[..., 2])
    fine = fbm(t.x / 0.0022, t.g / 0.0022, 0.0, seed, 3) - 0.5
    broad = fbm(t.s * 5.0, t.h * 7.0, 0.0, seed + 1, 4) - 0.5
    k = mix(belly, back, up) * (1.0 + 2.0 * grain * fine + 1.6 * grain * broad)
    return c * k[..., None]


def face(t, L, c, mouth=None, lid=None, pre=None, nostril=None, dark=(0.02, 0.02, 0.03), gape=0.0019, deep=1.0):
    """What every head has: the mouth, the edges of the cheek and of the gill cover, a nostril.
    Lines in (s, h), from the snout back or from the top down."""
    dark = np.asarray(dark, float)
    height = L * 0.0011 * (fbm(t.x / (L * 0.011), t.g / (L * 0.011), 0.0, 27, 3) - 0.5)          # skin is never quite smooth
    if lid is not None:
        up, shade = flap(t, lid, 0.0038)
        c = c * (1.0 - 0.42 * deep * shade)[..., None]
        height += L * 0.0040 * (up - shade)
    if pre is not None:
        up, shade = flap(t, pre, 0.0026)
        c = c * (1.0 - 0.26 * deep * shade)[..., None]
        height += L * 0.0018 * (up - shade)
    if mouth is not None:
        gap, _, d = groove(t, mouth, gape, 0.02)
        lips = np.exp(-(d / 0.0085) ** 2)
        c = mix(c, c * 0.25 + 0.5 * dark, 0.92 * gap)
        height += L * (0.0034 * lips - 0.0050 * gap)
    if nostril is not None:
        for k, (ns, nh) in enumerate(nostril if isinstance(nostril, list) else [nostril]):
            hole = smooth(1.25, 0.6, np.hypot((t.s - ns) / 0.0034, (t.h - nh) / 0.0025))
            c = mix(c, dark, 0.72 * hole)
            height -= L * 0.002 * hole
    return c, height


def hue(t, seed=31, scale=3.0):
    """A slow drift of 0..1 over the body, to keep a colour from being one colour."""
    return fbm(t.s * scale, t.h * scale * 1.4, 0.0, seed, 4)


# ----------------------------------------------------------------- species ---

def surgeonfish():
    """Yellowtail surgeonfish (Prionurus laticlavius), ~40 cm: blue-grey, dotted all over with
    dark, a white bar behind the eye between two dark ones, three keels on the root of a
    yellow tail."""
    f = Fish("surgeonfish", 0.33,
             top=[[0, 0.012], [0.02, 0.040], [0.045, 0.062], [0.072, 0.088], [0.105, 0.135], [0.146, 0.186], [0.225, 0.246], [0.324, 0.287],
                  [0.42, 0.303], [0.51, 0.304], [0.62, 0.282], [0.73, 0.237], [0.836, 0.166], [0.918, 0.092], [0.965, 0.053], [1.0, 0.046]],
             bottom=[[0, -0.012], [0.02, -0.027], [0.085, -0.043], [0.175, -0.062], [0.263, -0.088], [0.396, -0.119], [0.555, -0.139], [0.67, -0.142],
                     [0.787, -0.122], [0.87, -0.083], [0.93, -0.046], [0.967, -0.031], [1.0, -0.029]],
             wide=[[0, 0.006], [0.02, 0.022], [0.07, 0.036], [0.15, 0.058], [0.25, 0.073], [0.38, 0.080], [0.55, 0.074], [0.72, 0.052], [0.86, 0.029], [0.95, 0.018], [1.0, 0.014]],
             full=(1.75, 1.9))
    navy, slate, pale, white = rgb("#1c2340"), rgb("#39425f"), rgb("#93a1b8"), rgb("#cfd8e4")
    yellow = rgb("#f2c500")
    L = f.L

    def dots(x, g, size, k):
        wx = 0.35 * (noise(x / size * 0.9, g / size * 0.9, 0.0, 41) - 0.5)
        d, _, who, _, _ = cells(x / size + wx, g / size - wx, 11, 0.78)
        ragged = 0.16 * (noise(x / size * 3.1, g / size * 3.1, 0.0, 43) - 0.5)
        return smooth(0.34 * k + 0.12, 0.34 * k - 0.08, d + 0.20 * (who - 0.5) + ragged)

    def skin(t):
        s, h = t.s, t.h
        cloud = fbm(s * 7.0, h * 7.0, 0.0, 3, 4)
        up = smooth(-0.12, 0.26, h)
        c = mix(mix(pale, white, 0.35 * smooth(0.0, -0.14, h)), slate, 0.46 * up * smooth(0.15, 0.4, s))
        c = mix(c, rgb("#8a8f96"), 0.45 * hue(t))
        c = c * (0.70 + 0.34 * cloud)[..., None]
        wob = 0.006 * np.sin(h * 34.0) + 0.012 * (cloud - 0.5)
        # bars: dark through the eye, white, dark behind the gills
        line = s + 0.16 * (h - 0.05) - wob
        white_bar = smooth(0.257, 0.270, line) * smooth(0.313, 0.299, line) * smooth(-0.10, -0.03, h) * smooth(0.27, 0.24, h)
        dark = np.maximum(smooth(0.305, 0.318, line) * smooth(0.395, 0.352, line) * smooth(-0.07, 0.03, h),
                          0.75 * smooth(0.205, 0.235, line) * smooth(0.268, 0.255, line) * smooth(0.02, 0.10, h))
        size = L * 0.0185 * (0.80 + 0.20 * smooth(-0.1, 0.1, h)) * (0.86 + 0.14 * smooth(0.12, 0.30, s))
        k = 0.92 + 0.42 * dark - 0.10 * smooth(0.0, -0.13, h) + 0.25 * (cloud - 0.5)
        spot = dots(t.x, t.g, size, k)
        spot = spot * (1.0 - white_bar) * smooth(0.02, 0.05, s)
        c = mix(c, slate * 0.8, 0.62 * dark)
        c = mix(c, white * 1.05, white_bar)
        c = mix(c, navy, 0.80 * spot)
        c = shaded(t, c, 0.74, 1.0, 0.13)
        # the root of the tail and the keels on it
        c = mix(c, yellow * (0.9 + 0.2 * cloud)[..., None], smooth(0.945, 0.985, s + 0.014 * np.sin(h * 90.0)))
        keel = np.zeros_like(s)
        shine = np.zeros_like(s)
        for ks, kh in ((0.893, 0.022), (0.940, 0.013), (0.985, 0.008)):
            d = np.hypot((s - ks) / 0.018, (h - kh) / 0.0125)
            keel = np.maximum(keel, smooth(1.05, 0.85, d))
            shine = np.maximum(shine, smooth(0.62, 0.40, np.hypot((s - ks) / 0.014, (h - kh) / 0.0055)))
        c = mix(c, navy * 0.5, keel)
        c = mix(c, white, shine * 0.92)
        # lips, mouth, gill cover
        lips = smooth(0.034, 0.014, s) * smooth(0.05, 0.02, np.abs(h - 0.004))
        c = mix(c, rgb("#8fa6cf"), 0.8 * lips)
        mouth, _, _ = groove(t, [(-0.01, 0.003), (0.012, 0.0), (0.030, -0.010), (0.040, -0.020)], 0.0028, 0.02)
        c = mix(c, navy * 0.4, 0.85 * mouth)
        lid, shade = flap(t, [(0.262, 0.165), (0.285, 0.10), (0.290, 0.03), (0.275, -0.03), (0.235, -0.066)], 0.004)
        c = c * (1.0 - 0.45 * shade)[..., None]
        nostril = smooth(1.2, 0.7, np.hypot((s - 0.158) / 0.006, (h - 0.123) / 0.004))
        c = mix(c, navy * 0.3, 0.9 * nostril)
        rough = fbm(t.x / 0.0016, t.g / 0.0016, 0.0, 9, 3)
        height = L * (0.0030 * lid - 0.0030 * shade - 0.0035 * mouth + 0.005 * keel - 0.003 * nostril) + 0.00016 * rough - 0.00010 * spot
        return Skin(c, height, rough=0.56 - 0.1 * shine)

    f.body(skin)
    grey = rgb("#6d7b95")

    def fringe(c, line):
        return c

    def dorsal(t):
        k = fin_skin(t, 34, mix(grey, slate, 0.45), slate, pale * 0.8, spines=8, notch=0.12, L=L, thin=0.55, seed=2)
        spot = smooth(0.40, 0.22, cells(t.q * 34, t.r * 3.2, 5, 0.5)[0]) * smooth(0.95, 0.7, t.r)
        k.color = mix(mix(k.color, navy, 0.75 * spot), navy, 0.7 * smooth(0.90, 0.97, t.r))
        return k

    f.back_fin("dorsal", 0.27, 0.955, [[0, 0.02, 0.010], [0.08, 0.035, 0.034], [0.3, 0.035, 0.046], [0.7, 0.045, 0.050], [0.92, 0.045, 0.058], [1.0, 0.020, 0.030]], dorsal, (460, 72), ripple=0.004)
    f.back_fin("anal", 0.60, 0.945, [[0, 0.02, 0.012], [0.12, 0.035, 0.040], [0.6, 0.045, 0.050], [0.9, 0.040, 0.056], [1.0, 0.018, 0.026]], dorsal, (300, 72), below=True, ripple=0.004)

    def tail(t):
        k = fin_skin(t, 18, yellow * 1.02, rgb("#ffd92e"), yellow, L=L, thin=0.62, split=0.25, cut=0.02, seed=4)
        k.color = mix(k.color, rgb("#c89400"), 0.35 * smooth(0.5, 1.0, np.abs(t.q * 2 - 1)))
        return k

    f.fin("tail", [[0, 0.985, -0.026], [0.5, 1.0, 0.008], [1, 0.985, 0.042]],
          [[0, 1.262, -0.150], [0.08, 1.258, -0.138], [0.3, 1.222, -0.065], [0.5, 1.212, 0.008], [0.7, 1.222, 0.081], [0.92, 1.258, 0.154], [1, 1.262, 0.166]],
          tail, (230, 230), nr=5, ripple=0.003, flutter=0.35)

    def pectoral(t):
        k = fin_skin(t, 16, rgb("#8292ad"), slate * 0.9, pale, L=L, thin=0.8, seed=6)
        spot = smooth(0.42, 0.2, cells(t.q * 13, t.r * 11, 8, 0.6)[0])
        k.color = mix(k.color, navy, 0.6 * spot * smooth(1.0, 0.4, t.r))
        return k

    f.paired_fin("pectoral", 0.318, -0.005, (0.018, -0.062), [[0, 0.215, 0.62], [0.25, 0.205, 0.42], [0.6, 0.150, 0.10], [1, 0.085, -0.35]], pectoral, (150, 170), open_=0.55, tilt=0.12)
    f.paired_fin("pelvic", 0.375, -0.108, (0.035, -0.004), [[0, 0.115, -0.42], [0.5, 0.100, -0.30], [1, 0.050, -0.12]], pectoral, (90, 110), open_=0.30, tilt=0.1, flutter=0.35)
    f.eye(0.213, 0.118, 0.028, lambda t: eye_skin(t, rgb("#26304e"), rgb("#51618c"), pupil=0.56, skin=slate * 0.8, glow=rgb("#a08a5c")))
    f.save()


def angelfish():
    """King angelfish (Holacanthus passer), ~30 cm: a deep body of blue-black scales edged in
    blue, one white bar behind the gills, a yellow tail, long points on its fins."""
    f = Fish("angelfish", 0.235,
             top=[[0, 0.012], [0.015, 0.034], [0.04, 0.066], [0.08, 0.120], [0.13, 0.178], [0.20, 0.232], [0.30, 0.272], [0.42, 0.286], [0.55, 0.280],
                  [0.68, 0.243], [0.79, 0.185], [0.88, 0.124], [0.945, 0.090], [1.0, 0.084]],
             bottom=[[0, -0.014], [0.015, -0.034], [0.05, -0.070], [0.11, -0.124], [0.20, -0.186], [0.31, -0.238], [0.43, -0.265], [0.55, -0.264],
                     [0.68, -0.234], [0.79, -0.178], [0.88, -0.118], [0.945, -0.084], [1.0, -0.078]],
             wide=[[0, 0.010], [0.02, 0.026], [0.06, 0.042], [0.13, 0.064], [0.24, 0.084], [0.36, 0.090], [0.52, 0.080], [0.70, 0.054], [0.86, 0.030], [0.95, 0.020], [1.0, 0.016]],
             full=(1.55, 1.7))
    L = f.L
    ink, night, blue, white = rgb("#0a0f1f"), rgb("#16244a"), rgb("#3566c4"), rgb("#e9edf0")
    gold, amber = rgb("#f0b80c"), rgb("#d9730d")

    def skin(t):
        s, h = t.s, t.h
        edge, along, across, r1, r2 = scaly(t, f, 50, seed=3)
        body = smooth(0.10, 0.24, s)
        c = mix(ink, night, np.clip(0.25 + 0.7 * hue(t) + 0.35 * (r1 - 0.5), 0, 1))
        c = mix(c, rgb("#2a2622"), 0.45 * smooth(0.30, 0.05, s) * smooth(0.05, -0.12, h))          # a browner breast and chin
        rim = smooth(0.62, 0.90, edge) * smooth(1.02, 0.95, edge)
        c = mix(c, blue * (0.6 + 0.6 * r2)[..., None], (0.30 + 0.20 * r1) * rim * body)
        # blue flecks over the nape, a blue-ringed crown
        d, _, who, _, _ = cells(t.x / (L * 0.020), t.g / (L * 0.020), 6, 0.8)
        c = mix(c, blue * 1.25, 0.75 * smooth(0.30, 0.16, d) * smooth(0.36, 0.22, s) * smooth(0.02, 0.10, h) * (who > 0.35))
        wob = 0.005 * np.sin(h * 40.0) + 0.006 * (noise(h * 60.0, 0.0, 0.0, 5) - 0.5)
        x = s - 0.02 * (h - 0.05) ** 2 * 10.0 + wob
        bar = smooth(0.338, 0.348, x) * smooth(0.376, 0.366, x) * smooth(-0.075, -0.045, h) * smooth(0.235, 0.215, h)
        c = mix(c, white * (0.86 + 0.14 * r1)[..., None], bar * (0.90 + 0.10 * (1.0 - rim)))
        c = shaded(t, c, 0.85, 1.05, 0.10)
        c = mix(c, gold * (0.85 + 0.2 * r1)[..., None], smooth(0.955, 0.985, s + 0.012 * (r2 - 0.5)))
        lips = smooth(0.050, 0.024, s + 0.4 * np.abs(h))
        c = mix(c, rgb("#c9b36a"), 0.85 * lips)
        c, height = face(t, L, c, mouth=[(-0.01, 0.0), (0.014, -0.003), (0.034, -0.016), (0.040, -0.026)],
                         lid=[(0.285, 0.115), (0.312, 0.06), (0.315, 0.0), (0.298, -0.06), (0.255, -0.118)],
                         pre=[(0.232, 0.060), (0.246, 0.0), (0.244, -0.055), (0.205, -0.098)], nostril=(0.128, 0.098))
        # the spine of the cheek
        d, at, _ = line_distance(s, h, [(0.215, -0.062), (0.262, -0.080), (0.292, -0.088)])
        spine = smooth(1.0, 0.55, d / (0.0085 * (1.0 - 0.72 * at)))
        c = mix(c, rgb("#4a86ec"), spine)
        height = height + shingle(edge, along, across, r1, r2, L * 0.021) * body + L * 0.007 * spine
        return Skin(c, height, rough=0.46 - 0.08 * rim, silver=0.05 * body)

    f.body(skin)

    def unpaired(n, lines, seed):
        def paint(t):
            k = fin_skin(t, n, night * 0.8, ink, night, spines=9 if seed == 2 else 3, notch=0.06, L=L, thin=0.30, seed=seed, split=0.5)
            out = t.r + 0.02 * np.sin(t.q * 40.0)
            wave = np.sin(t.r * 34.0 + 3.0 * np.sin(t.q * 15.0) + t.q * 6.0)
            if lines:
                k.color = mix(k.color, amber * 0.8, 0.75 * smooth(0.25, 0.75, wave) * smooth(0.25, 0.45, t.r))
            k.color = mix(k.color, mix(amber, gold, smooth(0.72, 0.92, out)), smooth(0.66, 0.78, out) * (0.55 + 0.45 * smooth(-0.6, 0.6, np.sin(t.q * n * TAU * 0.5))))
            k.color = mix(k.color, rgb("#54a0ff"), smooth(0.925, 0.955, out))
            back = smooth(0.90, 0.985, t.q) * smooth(0.25, 0.6, t.r)
            k.color = mix(k.color, rgb("#54a0ff"), 0.8 * back)
            k.thin = k.thin * (0.4 + 0.9 * smooth(0.6, 0.8, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.27, 0.955, [[0, 0.02, 0.018], [0.08, 0.035, 0.044], [0.30, 0.050, 0.066], [0.55, 0.085, 0.094], [0.72, 0.155, 0.126], [0.845, 0.310, 0.138], [0.92, 0.200, 0.082], [1.0, 0.045, 0.030]],
               unpaired(34, False, 2), (430, 110), ripple=0.004)
    f.back_fin("anal", 0.565, 0.955, [[0, 0.03, 0.024], [0.15, 0.055, 0.070], [0.42, 0.115, 0.108], [0.70, 0.275, 0.128], [0.85, 0.190, 0.080], [1.0, 0.045, 0.030]],
               unpaired(22, True, 3), (330, 110), below=True, ripple=0.004)

    def tail(t):
        k = fin_skin(t, 17, gold, rgb("#ffcf2a"), gold, L=L, thin=0.7, split=0.22, cut=0.015, seed=4)
        k.color = mix(k.color, amber, 0.30 * hue_fin(t, 9))
        return k

    f.fin("tail", [[0, 0.985, -0.074], [0.5, 1.0, 0.002], [1, 0.985, 0.080]],
          [[0, 1.265, -0.150], [0.12, 1.285, -0.120], [0.5, 1.292, 0.003], [0.88, 1.285, 0.126], [1, 1.265, 0.156]], tail, (240, 230), nr=5, ripple=0.003, flutter=0.35)

    def pectoral(t):
        k = fin_skin(t, 17, gold, rgb("#ffd84a"), ink, L=L, thin=0.85, seed=6)
        k.color = mix(k.color, ink, 0.8 * smooth(0.30, 0.16, t.r))
        return k

    def pelvic(t):
        return fin_skin(t, 6, rgb("#dfe2dc"), rgb("#f6f6f0"), rgb("#b9b7a8"), L=L, thin=0.5, seed=8, fray=0.02)

    f.paired_fin("pectoral", 0.342, -0.045, (0.012, -0.080), [[0, 0.170, 0.85], [0.3, 0.205, 0.45], [0.65, 0.185, 0.02], [1, 0.110, -0.50]], pectoral, (150, 160), open_=0.55, tilt=0.12)
    f.paired_fin("pelvic", 0.345, -0.232, (0.045, -0.012), [[0, 0.300, -0.42], [0.3, 0.255, -0.36], [1, 0.090, -0.15]], pelvic, (70, 210), open_=0.16, tilt=0.1, flutter=0.4)
    f.eye(0.172, 0.100, 0.0275, lambda t: eye_skin(t, rgb("#5a4a28"), rgb("#2c3d70"), pupil=0.54, skin=ink, glow=rgb("#d9a83c")))
    f.save()


def hue_fin(t, seed):
    return fbm(t.q * 5.0, t.r * 3.0, 0.0, seed, 3)


def idol():
    """Moorish idol (Zanclus cornutus), ~20 cm with its fins: a tall disc behind a tube of a snout,
    two black bars over white and yellow, and a white plume longer than the fish."""
    f = Fish("moorish_idol", 0.135,
             top=[[0, 0.012], [0.02, 0.026], [0.07, 0.046], [0.115, 0.078], [0.155, 0.150], [0.20, 0.232], [0.27, 0.330], [0.36, 0.408], [0.46, 0.436],
                  [0.57, 0.408], [0.68, 0.326], [0.79, 0.212], [0.88, 0.122], [0.95, 0.080], [1.0, 0.074]],
             bottom=[[0, -0.012], [0.02, -0.026], [0.08, -0.044], [0.14, -0.080], [0.20, -0.145], [0.28, -0.240], [0.38, -0.322], [0.49, -0.352],
                     [0.60, -0.330], [0.71, -0.262], [0.81, -0.172], [0.89, -0.104], [0.95, -0.076], [1.0, -0.070]],
             wide=[[0, 0.010], [0.02, 0.020], [0.08, 0.034], [0.14, 0.054], [0.22, 0.080], [0.34, 0.098], [0.50, 0.092], [0.68, 0.062], [0.84, 0.034], [0.95, 0.021], [1.0, 0.016]],
             full=(1.5, 1.6), px=(860, 560))
    L = f.L
    black, white, cream, yellow = rgb("#0b0b0d"), rgb("#e8e7dc"), rgb("#f1e9b4"), rgb("#f0c51c")

    def bars(s, h):
        """0..1 black, 0..1 yellow of the pattern at (s, h); it runs on over the fins."""
        x = s + 0.10 * (h - 0.02) * smooth(0.35, 0.0, s) - 0.05 * np.abs(h - 0.02) ** 1.5
        one = smooth(0.182, 0.194, x) * smooth(0.392, 0.380, x)
        two = smooth(0.655, 0.667, x + 0.03 * h) * smooth(0.865, 0.853, x + 0.05 * np.abs(h))
        gold = smooth(0.42, 0.64, x + 0.10 * h) * 0.85
        return np.maximum(one, two), np.maximum(gold, smooth(0.86, 0.88, x))

    def skin(t):
        s, h = t.s, t.h
        edge, along, across, r1, r2 = scaly(t, f, 66, seed=5)
        dark, gold = bars(s, h)
        c = mix(mix(white, cream, 0.5 * hue(t)), yellow, gold)
        c = c * (0.93 + 0.10 * r1 - 0.09 * smooth(0.7, 0.95, edge))[..., None]
        ink = mix(black, rgb("#23232a"), 0.6 * r1 * smooth(0.5, 0.9, edge))
        c = mix(c, ink, dark)
        # thin white lines in the black: over the eye, and behind the gills
        thin1 = groove(t, [(0.245, 0.20), (0.235, 0.10), (0.238, 0.02)], 0.0042)[0]
        thin2 = groove(t, [(0.372, 0.32), (0.352, 0.16), (0.350, 0.0), (0.372, -0.18)], 0.0030)[0]
        c = mix(c, white, 0.7 * np.maximum(thin1 * 0.6, thin2))
        # the snout: white, a black-edged orange saddle on top, a dark mouth
        d, at, side = line_distance(s, h, path([(0.050, 0.050), (0.082, 0.030), (0.118, 0.060), (0.140, 0.125)], 24))
        saddle = smooth(0.150, 0.130, s + 0.25 * (h - 0.1)) * (side > 0) * smooth(0.040, 0.050, s) * smooth(0.0, 0.03, h)
        c = mix(c, rgb("#ee8a12"), saddle)
        c = mix(c, black, np.exp(-(d / 0.0045) ** 2) * smooth(0.0, 0.05, at) * 0.95)
        c = mix(c, black, smooth(0.050, 0.030, s + 0.5 * np.maximum(h, 0.0)) * smooth(0.03, 0.0, h) * 0.9)
        c = shaded(t, c, 0.90, 1.0, 0.06)
        c, height = face(t, L, c, mouth=[(-0.01, 0.0), (0.02, -0.004), (0.036, -0.012)],
                         lid=[(0.335, 0.115), (0.352, 0.05), (0.350, -0.02), (0.322, -0.085), (0.270, -0.140)], nostril=(0.150, 0.096), deep=0.6)
        height = height + shingle(edge, along, across, r1, r2, L * 0.015, 0.2)
        return Skin(c, height, rough=0.55, silver=0.10 * (1.0 - dark))

    f.body(skin)

    def unpaired(n, up):
        def paint(t):
            dark, gold = bars(t.s, t.h)
            k = fin_skin(t, n, white, white, None, L=L, thin=0.5, seed=3 + up, spines=0, split=0.6, fray=0.02)
            line, _ = ray_lines(t.q, t.r, n, 0.6)
            c = mix(mix(cream, white, 0.4), yellow, gold * 0.9)
            c = mix(c, black, dark)
            k.color = c * (0.90 + 0.12 * line)[..., None]
            k.color = mix(k.color, white, 0.8 * smooth(0.965, 0.985, t.r))
            k.thin = k.thin * (1.0 - 0.8 * dark)
            return k
        return paint

    f.back_fin("dorsal", 0.375, 0.935, [[0, 0.050, 0.080], [0.055, 0.130, 0.215], [0.105, 0.235, 0.335], [0.19, 0.245, 0.215], [0.40, 0.180, 0.112], [0.70, 0.100, 0.066], [1.0, 0.030, 0.026]],
               unpaired(36, 1), (330, 150), ripple=0.004)
    f.back_fin("anal", 0.475, 0.935, [[0, 0.050, 0.060], [0.10, 0.140, 0.180], [0.155, 0.185, 0.205], [0.27, 0.175, 0.145], [0.50, 0.125, 0.092], [0.78, 0.075, 0.056], [1.0, 0.030, 0.024]],
               unpaired(32, 0), (290, 130), below=True, ripple=0.004)

    def plume(t):
        c = np.broadcast_to(white * 0.98, t.q.shape + (3,)) * (0.85 + 0.15 * np.sin(math.pi * t.q))[..., None]
        return Skin(c, 0.0, smooth(0.5, 0.42, np.abs(t.q - 0.5)), thin=0.6, rough=0.5)

    f.ribbon("plume", [(0.410, 0.42), (0.505, 0.62), (0.66, 0.79), (0.90, 0.885), (1.18, 0.86), (1.42, 0.745), (1.60, 0.58)], [[0, 0.050], [0.15, 0.040], [0.5, 0.018], [1, 0.006]], plume, (18, 330))

    def tail(t):
        k = fin_skin(t, 17, black * 1.5, black, black, L=L, thin=0.15, split=0.25, cut=0.01, seed=4)
        k.color = mix(k.color, white, smooth(0.90, 0.925, t.r))
        k.color = mix(k.color, yellow, smooth(0.16, 0.08, t.r))
        return k

    f.fin("tail", [[0, 0.985, -0.066], [0.5, 1.0, 0.002], [1, 0.985, 0.070]],
          [[0, 1.250, -0.190], [0.1, 1.236, -0.150], [0.5, 1.190, 0.002], [0.9, 1.236, 0.154], [1, 1.250, 0.194]], tail, (170, 190), nr=5, ripple=0.003, flutter=0.35)

    def pectoral(t):
        return fin_skin(t, 17, rgb("#c9cdc9"), rgb("#8d918f"), black, L=L, thin=0.95, seed=6)

    def pelvic(t):
        return fin_skin(t, 6, black * 1.6, black, black, L=L, thin=0.1, seed=8, fray=0.02)

    f.paired_fin("pectoral", 0.372, -0.050, (0.008, -0.070), [[0, 0.150, 0.75], [0.3, 0.175, 0.40], [0.65, 0.155, 0.02], [1, 0.085, -0.50]], pectoral, (110, 120), open_=0.60, tilt=0.12)
    f.paired_fin("pelvic", 0.335, -0.275, (0.045, -0.030), [[0, 0.250, -0.62], [0.3, 0.210, -0.55], [1, 0.070, -0.35]], pelvic, (60, 130), open_=0.12, tilt=0.1, flutter=0.4)
    f.eye(0.232, 0.118, 0.0335, lambda t: eye_skin(t, rgb("#6b4a1c"), rgb("#1c1510"), pupil=0.52, skin=black, glow=rgb("#c98a30")))
    f.save()


def parrotfish():
    """Bluechin parrotfish (Scarus ghobban), a male, ~50 cm: blue-green, every big scale edged in
    salmon, bright blue marks on the snout and chin, a beak."""
    f = Fish("parrotfish", 0.40,
             top=[[0, 0.022], [0.012, 0.050], [0.035, 0.082], [0.075, 0.118], [0.13, 0.150], [0.21, 0.176], [0.32, 0.190], [0.45, 0.187], [0.60, 0.166],
                  [0.74, 0.130], [0.85, 0.094], [0.93, 0.078], [1.0, 0.080]],
             bottom=[[0, -0.020], [0.012, -0.046], [0.04, -0.074], [0.09, -0.108], [0.17, -0.142], [0.28, -0.168], [0.42, -0.174], [0.57, -0.158],
                     [0.71, -0.124], [0.83, -0.090], [0.92, -0.072], [1.0, -0.073]],
             wide=[[0, 0.016], [0.015, 0.032], [0.05, 0.052], [0.12, 0.074], [0.24, 0.092], [0.38, 0.094], [0.55, 0.078], [0.72, 0.052], [0.86, 0.034], [0.95, 0.026], [1.0, 0.020]],
             full=(2.0, 2.1))
    L = f.L
    teal, green, salmon, blue, pale = rgb("#1f8f95"), rgb("#4fae92"), rgb("#d5846a"), rgb("#1b6fd0"), rgb("#a9d3c4")

    def skin(t):
        s, h = t.s, t.h
        body = nape(t, 0.215, 0.265)
        edge, along, across, r1, r2 = scaly(t, f, 17.0, long=0.90, cover=1.26, seed=2, bare=body)
        up = smooth(-0.13, 0.10, h)
        c = mix(mix(pale, green, 0.6), teal, up * (0.55 + 0.45 * hue(t)))
        c = mix(c, blue, 0.35 * smooth(0.6, 0.95, s) * up)
        c = c * (0.86 + 0.26 * r1)[..., None]
        fan = 0.5 + 0.5 * np.cos(np.arctan2(across, along + 1.2) * 34.0)                          # fine lines fan out in each scale
        c = c * (1.0 - 0.07 * fan * smooth(0.2, 0.8, edge))[..., None]
        rim = smooth(0.56, 0.86, edge)
        c = mix(c, salmon * (0.85 + 0.25 * r2)[..., None], 0.80 * rim * body * mix(0.55, 1.0, up))
        # the head: salmon and green without scales, blue marks
        head = mix(mix(salmon, green, 0.45 + 0.35 * hue(t, 33, 6.0)), teal, 0.35 * up)
        c = mix(head, c, body)
        marks = [([(0.012, 0.050), (0.050, 0.055), (0.105, 0.072), (0.160, 0.085)], 0.0062), ([(0.020, 0.004), (0.060, 0.020), (0.110, 0.036), (0.150, 0.046)], 0.0060),
                 ([(0.030, -0.040), (0.070, -0.030), (0.120, -0.034), (0.170, -0.060)], 0.0065), ([(0.035, -0.070), (0.090, -0.070), (0.150, -0.096)], 0.0060),
                 ([(0.215, 0.070), (0.245, 0.074), (0.275, 0.062)], 0.0055), ([(0.212, 0.044), (0.240, 0.040), (0.262, 0.026)], 0.0050)]
        for pts, w in marks:
            d, at, _ = line_distance(s, h, path(pts, 6 * len(pts)), 0.02)
            w = w * (0.62 + 0.40 * noise(s * 60.0, h * 60.0, 0.0, 12)) * smooth(-0.05, 0.2, at) * smooth(1.05, 0.8, at)
            c = mix(c, blue * 1.02, 0.88 * smooth(w * 1.25, w * 0.75, d))
        chin = smooth(0.10, 0.05, s) * smooth(-0.035, -0.055, h)
        c = mix(c, blue, 0.75 * chin)
        c = shaded(t, c, 0.76, 1.05, 0.11)
        # the beak: pale plates behind a thin lip
        beak = smooth(0.0185, 0.0155, s + 6.0 * np.maximum(np.abs(h - 0.001) - 0.010, 0.0) ** 1.3)
        c = mix(c, salmon * 0.75, 0.7 * np.exp(-((s + 6.0 * np.maximum(np.abs(h - 0.001) - 0.010, 0.0) ** 1.3 - 0.0215) / 0.0045) ** 2))
        c = mix(c, rgb("#b9c9b2") * (0.86 + 0.2 * noise(h * 260.0, s * 60.0, 0.0, 3))[..., None], beak)
        c, height = face(t, L, c, mouth=[(-0.01, 0.001), (0.012, 0.0), (0.030, -0.006), (0.040, -0.014)],
                         lid=[(0.232, 0.096), (0.262, 0.05), (0.268, -0.01), (0.248, -0.070), (0.200, -0.112)],
                         pre=[(0.178, 0.02), (0.190, -0.03), (0.165, -0.082)], nostril=[(0.098, 0.088), (0.112, 0.092)], gape=0.0018)
        height = height + shingle(edge, along, across, r1, r2, L * 0.038, 0.25) * body
        return Skin(c, height, rough=0.42, silver=0.08 * body)

    f.body(skin)

    def unpaired(n, seed):
        def paint(t):
            k = fin_skin(t, n, salmon * 0.95, salmon * 0.75, teal, spines=0, L=L, thin=0.6, seed=seed, split=0.55, fray=0.015, cut=0.02)
            k.color = mix(k.color, blue, 0.85 * smooth(0.86, 0.91, t.r))
            k.color = mix(k.color, rgb("#38a7c9"), 0.75 * smooth(0.22, 0.10, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.235, 0.905, [[0, 0.02, 0.030], [0.06, 0.04, 0.054], [0.4, 0.05, 0.058], [0.8, 0.055, 0.062], [0.95, 0.055, 0.058], [1.0, 0.03, 0.036]],
               unpaired(26, 2), (430, 80), ripple=0.004)
    f.back_fin("anal", 0.590, 0.900, [[0, 0.02, 0.022], [0.12, 0.04, 0.044], [0.6, 0.05, 0.052], [0.93, 0.05, 0.052], [1.0, 0.03, 0.030]],
               unpaired(13, 3), (240, 76), below=True, ripple=0.004)

    def tail(t):
        k = fin_skin(t, 15, mix(teal, blue, 0.4), teal * 0.8, teal, L=L, thin=0.5, split=0.25, cut=0.012, seed=4)
        side = np.abs(t.q * 2.0 - 1.0)
        k.color = mix(k.color, salmon, 0.75 * smooth(0.62, 0.72, side) * smooth(0.92, 0.84, side))
        k.color = mix(k.color, blue * 1.05, 0.9 * np.maximum(smooth(0.86, 0.93, side), smooth(0.93, 0.965, t.r)))
        return k

    f.fin("tail", [[0, 0.985, -0.070], [0.5, 1.0, 0.003], [1, 0.985, 0.077]],
          [[0, 1.265, -0.172], [0.08, 1.245, -0.150], [0.25, 1.205, -0.082], [0.5, 1.190, 0.003], [0.75, 1.205, 0.088], [0.92, 1.245, 0.156], [1, 1.265, 0.178]], tail, (230, 230), nr=5, ripple=0.003, flutter=0.35)

    def pectoral(t):
        k = fin_skin(t, 14, rgb("#9fc7bd"), rgb("#6d9f9a"), teal, L=L, thin=0.95, seed=6)
        k.color = mix(k.color, blue, 0.85 * smooth(0.10, 0.03, t.q))
        return k

    f.paired_fin("pectoral", 0.292, -0.020, (0.022, -0.050), [[0, 0.205, 0.50], [0.25, 0.195, 0.32], [0.6, 0.140, 0.02], [1, 0.080, -0.40]], pectoral, (150, 170), open_=0.55, tilt=0.12)
    f.paired_fin("pelvic", 0.330, -0.155, (0.035, -0.006), [[0, 0.135, -0.36], [0.4, 0.115, -0.28], [1, 0.050, -0.12]], pectoral, (80, 110), open_=0.22, tilt=0.1, flutter=0.35)
    f.eye(0.172, 0.062, 0.0195, lambda t: eye_skin(t, rgb("#b5562a"), rgb("#4c8f84"), pupil=0.46, skin=green * 0.6, glow=rgb("#ffb04a")))
    f.save()


def forked_tail(f, tip, spread, fork, painter, root=(-0.040, 0.043), px=(250, 230), soft=0.35):
    """A forked tail: tips at s = tip, h = +-spread, the fork at s = fork."""
    a, b = root
    m = 0.5 * (a + b)
    rows = []
    for q in (0.0, 0.06, 0.16, 0.30, 0.42, 0.5):
        k = (1.0 - 2.0 * q)
        rows.append([q, fork + (tip - fork) * k ** 1.55 - (0.012 if q == 0.0 else 0.0), m - (spread + 0.5 * (b - a) * 0.0) * k ** 0.92])
    rows += [[1.0 - r[0], r[1], 2.0 * m - r[2]] for r in rows[-2::-1]]
    f.fin("tail", [[0, 0.985, a], [0.5, 1.0, m], [1, 0.985, b]], rows, painter, px, nr=5, ripple=0.003, flutter=soft, columns=17)


def silver_side(t, f, rows, seed, long=0.88, bare=None):
    """The flank of a silvery fish: scales, and how much of a mirror each one is."""
    edge, along, across, r1, r2 = scaly(t, f, rows, long, seed=seed, bare=bare)
    glint = np.clip(0.55 + 0.75 * (r1 - 0.45) - 0.35 * smooth(0.65, 0.95, edge), 0.0, 1.0)
    return edge, along, across, r1, r2, glint


def salema():
    """Galápagos salema (Xenichthys agassizii), ~26 cm: silver, big-eyed, fine dark lines along
    its rows of scales and a broad one from the eye to the tail."""
    f = Fish("salema", 0.215,
             top=[[0, 0.008], [0.012, 0.026], [0.04, 0.048], [0.09, 0.076], [0.17, 0.106], [0.28, 0.130], [0.40, 0.138], [0.54, 0.126], [0.68, 0.100],
                  [0.80, 0.071], [0.90, 0.050], [1.0, 0.046]],
             bottom=[[0, -0.010], [0.012, -0.028], [0.05, -0.058], [0.11, -0.086], [0.20, -0.112], [0.32, -0.130], [0.45, -0.132], [0.58, -0.117],
                     [0.71, -0.088], [0.83, -0.058], [0.92, -0.044], [1.0, -0.042]],
             wide=[[0, 0.008], [0.015, 0.022], [0.06, 0.040], [0.13, 0.055], [0.25, 0.066], [0.40, 0.068], [0.56, 0.056], [0.72, 0.038], [0.86, 0.025], [0.95, 0.019], [1.0, 0.015]],
             full=(2.0, 2.0), px=(1000, 340))
    L = f.L
    olive, silver, dark, white = rgb("#4d5a55"), rgb("#aeb9bd"), rgb("#1b2226"), rgb("#dfe5e6")

    def skin(t):
        s, h = t.s, t.h
        body = nape(t, 0.17, 0.25, 0.12)
        edge, along, across, r1, r2, glint = silver_side(t, f, 38, 4, bare=body)
        up = smooth(0.030, 0.105, h + 0.02 * (hue(t) - 0.5))
        c = mix(mix(silver, white, smooth(-0.03, -0.10, h)), olive, 0.85 * up)
        c = c * (0.80 + 0.34 * r1)[..., None]
        # one dark line along each row of scales, fainter below
        a, b = scale_grid(t, f, 38, 0.88)
        row = np.abs(np.mod(b, 2.0) - 1.0) * 0.5
        thin = smooth(0.25, 0.12, row) * smooth(-0.090, -0.02, h) * smooth(0.20, 0.27, s) * smooth(1.0, 0.9, s)
        c = mix(c, dark, 0.52 * thin * (0.75 + 0.5 * r2))
        line = curve([[0.0, 0.004], [0.10, 0.024], [0.30, 0.030], [0.6, 0.018], [1.0, 0.002]], s)
        band = smooth(0.0135, 0.0085, np.abs(h - line)) * smooth(0.015, 0.05, s)
        c = mix(c, dark, 0.86 * band)
        c = mix(c, white, 0.35 * smooth(0.013, 0.017, np.abs(h - line)) * smooth(0.028, 0.019, np.abs(h - line)) * body)
        lips = smooth(0.030, 0.012, s)
        c = mix(c, olive, 0.5 * lips)
        c = shaded(t, c, 0.80, 1.02, 0.07)
        c, height = face(t, L, c, mouth=[(-0.01, 0.006), (0.012, 0.0), (0.034, -0.020), (0.046, -0.040)],
                         lid=[(0.215, 0.078), (0.250, 0.045), (0.258, 0.0), (0.236, -0.052), (0.180, -0.098)],
                         pre=[(0.172, 0.02), (0.186, -0.025), (0.160, -0.068)], nostril=(0.044, 0.040))
        height = height + shingle(edge, along, across, r1, r2, L * 0.021, 0.7) * body
        shine = mix(0.62, 0.72 * glint + 0.12, body) * (1.0 - 0.70 * up) * (1.0 - 0.8 * np.maximum(band, 0.6 * thin))
        return Skin(c, height, rough=0.36 + 0.12 * up, silver=np.clip(shine, 0, 0.85))

    f.body(skin)
    grey = rgb("#8e9a99")

    def plain(n, spines, seed, notch=0.4):
        def paint(t):
            k = fin_skin(t, n, grey, dark * 1.6, olive, spines=spines, notch=notch, L=L, thin=0.9, seed=seed)
            k.color = mix(k.color, dark, 0.45 * smooth(0.88, 0.98, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.315, 0.605, [[0, 0.015, 0.035], [0.10, 0.030, 0.080], [0.28, 0.040, 0.110], [0.55, 0.045, 0.078], [0.85, 0.035, 0.030], [1.0, 0.025, 0.018]], plain(11, 11, 2), (240, 90))
    f.back_fin("dorsal2", 0.600, 0.865, [[0, 0.020, 0.030], [0.12, 0.035, 0.062], [0.5, 0.035, 0.044], [0.9, 0.040, 0.034], [1.0, 0.025, 0.020]], plain(13, 1, 3), (200, 60))
    f.back_fin("anal", 0.625, 0.860, [[0, 0.020, 0.026], [0.14, 0.035, 0.060], [0.5, 0.035, 0.042], [0.9, 0.040, 0.032], [1.0, 0.025, 0.018]], plain(12, 3, 5), (180, 60), below=True)

    def tail(t):
        k = fin_skin(t, 17, grey * 0.95, dark * 1.5, olive, L=L, thin=0.75, split=0.20, cut=0.02, seed=4)
        k.color = mix(k.color, dark, 0.50 * smooth(0.90, 0.98, t.r))
        return k

    forked_tail(f, 1.285, 0.150, 1.085, tail)

    def paired(t):
        return fin_skin(t, 15, rgb("#b9c4c4"), rgb("#87918f"), grey, L=L, thin=1.0, seed=6)

    f.paired_fin("pectoral", 0.272, -0.026, (0.012, -0.038), [[0, 0.215, 0.18], [0.3, 0.180, 0.06], [0.65, 0.115, -0.12], [1, 0.060, -0.42]], paired, (110, 170), open_=0.42, tilt=0.1)
    f.paired_fin("pelvic", 0.330, -0.118, (0.030, -0.004), [[0, 0.130, -0.40], [0.4, 0.110, -0.32], [1, 0.045, -0.15]], paired, (70, 110), open_=0.20, tilt=0.1, flutter=0.35)
    f.eye(0.112, 0.026, 0.0370, lambda t: eye_skin(t, rgb("#4a4a40"), rgb("#7f8278"), pupil=0.58, skin=olive, glow=rgb("#b8ab7c")))
    f.save()


def creolefish():
    """Pacific creolefish (Paranthias colonus), ~32 cm: a small-headed sea bass gone to live in
    open water, salmon-red, five pale spots along its back, a tail like a swallow's."""
    f = Fish("creolefish", 0.245,
             top=[[0, 0.006], [0.012, 0.028], [0.035, 0.050], [0.075, 0.078], [0.14, 0.110], [0.23, 0.140], [0.35, 0.158], [0.48, 0.154], [0.61, 0.132],
                  [0.74, 0.099], [0.85, 0.069], [0.93, 0.055], [1.0, 0.054]],
             bottom=[[0, -0.012], [0.012, -0.030], [0.04, -0.052], [0.09, -0.078], [0.17, -0.108], [0.28, -0.134], [0.41, -0.146], [0.54, -0.138],
                     [0.67, -0.111], [0.79, -0.078], [0.89, -0.054], [1.0, -0.048]],
             wide=[[0, 0.008], [0.015, 0.024], [0.05, 0.042], [0.12, 0.060], [0.24, 0.076], [0.38, 0.080], [0.54, 0.068], [0.70, 0.046], [0.84, 0.030], [0.94, 0.022], [1.0, 0.017]],
             full=(2.0, 2.0), px=(1000, 380))
    L = f.L
    brick, salmon, pale, wine = rgb("#8f3b2c"), rgb("#cf6f56"), rgb("#dfa08a"), rgb("#4c1b1c")

    def skin(t):
        s, h = t.s, t.h
        edge, along, across, r1, r2, glint = silver_side(t, f, 64, 7, bare=nape(t, 0.12, 0.20))
        up = smooth(-0.09, 0.11, h + 0.03 * (hue(t) - 0.5))
        c = mix(mix(pale, salmon, smooth(-0.13, -0.02, h)), brick, 0.80 * up)
        c = c * (0.86 + 0.24 * r1 - 0.12 * smooth(0.7, 0.95, edge))[..., None]
        c = mix(c, rgb("#a8584e"), 0.25 * hue(t, 35, 8.0))
        # the spots, between the back and the lateral line
        for ss, r in ((0.375, 0.0105), (0.490, 0.0110), (0.605, 0.0110), (0.715, 0.0100), (0.810, 0.0080)):
            hh = f.top(np.array(ss)) - 0.050 - 0.10 * (0.6 - ss) ** 2
            d = np.hypot((s - ss) * 0.85, h - hh) + 0.0035 * (noise(s * 120.0, h * 120.0, 0.0, 8) - 0.5)
            c = mix(c, rgb("#e9ddd2"), 0.88 * smooth(r * 1.25, r * 0.7, d))
        # an orange-red streak behind the eye down to the gill cover
        streak = groove(t, [(0.150, 0.030), (0.185, 0.015), (0.225, -0.012)], 0.0060)[0]
        c = mix(c, rgb("#d2572c"), 0.45 * streak)
        base = smooth(0.030, 0.012, np.hypot(s - 0.262, h + 0.012))
        c = mix(c, wine, 0.55 * base)
        c = shaded(t, c, 0.76, 1.03, 0.10)
        c, height = face(t, L, c, mouth=[(-0.01, 0.0), (0.012, -0.007), (0.040, -0.026), (0.052, -0.040)],
                         lid=[(0.196, 0.076), (0.232, 0.045), (0.246, 0.002), (0.222, -0.050), (0.168, -0.092)],
                         pre=[(0.160, 0.02), (0.174, -0.025), (0.148, -0.066)], nostril=[(0.050, 0.044), (0.060, 0.048)])
        height = height + shingle(edge, along, across, r1, r2, L * 0.013, 0.45) * smooth(0.14, 0.20, s)
        return Skin(c, height, rough=0.42, silver=np.clip(0.34 * glint * (1.0 - 0.6 * up), 0, 0.6))

    f.body(skin)

    def unpaired(n, spines, seed):
        def paint(t):
            k = fin_skin(t, n, mix(brick, salmon, 0.35), brick * 0.7, brick, spines=spines, notch=0.22, L=L, thin=0.8, seed=seed)
            k.color = mix(k.color, wine, 0.40 * smooth(0.85, 1.0, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.265, 0.845, [[0, 0.02, 0.030], [0.10, 0.035, 0.058], [0.30, 0.040, 0.066], [0.55, 0.045, 0.054], [0.75, 0.055, 0.060], [0.93, 0.055, 0.048], [1.0, 0.030, 0.026]],
               unpaired(27, 9, 2), (400, 80))
    f.back_fin("anal", 0.615, 0.840, [[0, 0.02, 0.026], [0.18, 0.040, 0.060], [0.45, 0.055, 0.064], [0.88, 0.055, 0.044], [1.0, 0.030, 0.024]], unpaired(12, 3, 3), (190, 74), below=True)

    def tail(t):
        k = fin_skin(t, 17, mix(brick, salmon, 0.30), brick * 0.75, brick, L=L, thin=0.6, split=0.18, cut=0.015, seed=4)
        side = np.abs(t.q * 2.0 - 1.0)
        k.color = mix(k.color, wine, 0.6 * smooth(0.80, 0.97, side))
        return k

    forked_tail(f, 1.390, 0.195, 1.085, tail, root=(-0.046, 0.052))

    def paired(t):
        return fin_skin(t, 18, rgb("#d58a72"), rgb("#a8513f"), brick, L=L, thin=0.95, seed=6)

    f.paired_fin("pectoral", 0.258, -0.024, (0.012, -0.046), [[0, 0.215, 0.35], [0.3, 0.205, 0.18], [0.65, 0.150, -0.08], [1, 0.075, -0.45]], paired, (130, 170), open_=0.45, tilt=0.1)
    f.paired_fin("pelvic", 0.300, -0.124, (0.030, -0.004), [[0, 0.145, -0.36], [0.4, 0.125, -0.28], [1, 0.050, -0.12]], paired, (70, 110), open_=0.20, tilt=0.1, flutter=0.35)
    f.eye(0.104, 0.030, 0.0250, lambda t: eye_skin(t, rgb("#6a2c1c"), rgb("#a0603c"), pupil=0.57, skin=brick * 0.8, glow=rgb("#e6c07a")))
    f.save()


def snapper():
    """Blue-and-gold snapper (Lutjanus viridis), ~28 cm: bright yellow, five pale blue stripes with
    dark edges, white below."""
    f = Fish("snapper", 0.225,
             top=[[0, 0.004], [0.012, 0.024], [0.04, 0.046], [0.085, 0.080], [0.145, 0.124], [0.22, 0.162], [0.32, 0.188], [0.43, 0.192], [0.56, 0.172],
                  [0.70, 0.130], [0.82, 0.086], [0.91, 0.062], [1.0, 0.060]],
             bottom=[[0, -0.016], [0.012, -0.034], [0.05, -0.058], [0.12, -0.088], [0.22, -0.122], [0.34, -0.146], [0.47, -0.148], [0.60, -0.130],
                     [0.73, -0.096], [0.85, -0.062], [0.93, -0.051], [1.0, -0.050]],
             wide=[[0, 0.008], [0.015, 0.022], [0.06, 0.042], [0.13, 0.061], [0.25, 0.078], [0.39, 0.080], [0.55, 0.066], [0.71, 0.044], [0.85, 0.029], [0.95, 0.021], [1.0, 0.017]],
             full=(1.85, 2.0), px=(1000, 420))
    L = f.L
    yellow, blue, dark, white = rgb("#eab512"), rgb("#bcd9ea"), rgb("#2b2f45"), rgb("#ece7d2")
    # the middle of each stripe
    lines = [([[0.215, 0.140], [0.35, 0.160], [0.55, 0.146], [0.78, 0.086]], 0.0088), ([[0.150, 0.084], [0.26, 0.112], [0.45, 0.114], [0.65, 0.096], [0.90, 0.044]], 0.0100),
             ([[0.040, 0.026], [0.16, 0.056], [0.30, 0.070], [0.50, 0.066], [0.72, 0.050], [0.94, 0.020]], 0.0105), ([[0.055, -0.004], [0.18, 0.014], [0.32, 0.024], [0.52, 0.020], [0.76, 0.012], [0.95, 0.000]], 0.0105),
             ([[0.070, -0.034], [0.20, -0.024], [0.36, -0.020], [0.56, -0.022], [0.80, -0.022]], 0.0088)]

    def skin(t):
        s, h = t.s, t.h
        body = nape(t, 0.19, 0.27)
        edge, along, across, r1, r2 = scaly(t, f, 42, 0.90, seed=9, bare=body)
        c = mix(yellow, rgb("#d99a0a"), 0.6 * hue(t) + 0.25 * smooth(0.08, 0.17, h))
        c = mix(c, white, 0.88 * smooth(-0.050, -0.092, h + 0.015 * (hue(t, 4) - 0.5)))
        c = c * (0.88 + 0.20 * r1 - 0.14 * smooth(0.7, 0.95, edge) * body)[..., None]
        for pts, w in lines:
            d, at, _ = line_distance(s, h, path(pts, 24), 0.03)
            ends = smooth(0.0, 0.05, at) * smooth(1.0, 0.93, at)
            wob = w * (1.0 + 0.16 * (noise(s * 60.0, h * 30.0, 0.0, 3) - 0.5))
            c = mix(c, dark, 0.80 * smooth(wob * 1.42, wob * 1.12, d) * ends)
            c = mix(c, blue * (0.91 + 0.1 * r1)[..., None], smooth(wob * 1.08, wob * 0.86, d) * ends)
        c = shaded(t, c, 0.80, 1.02, 0.08)
        c, height = face(t, L, c, mouth=[(-0.01, -0.002), (0.015, -0.010), (0.060, -0.030), (0.078, -0.042)],
                         lid=[(0.222, 0.105), (0.258, 0.062), (0.268, 0.010), (0.246, -0.052), (0.190, -0.104)],
                         pre=[(0.186, 0.040), (0.200, -0.015), (0.176, -0.075)], nostril=[(0.066, 0.046), (0.080, 0.054)])
        height = height + shingle(edge, along, across, r1, r2, L * 0.020, 0.4) * body
        return Skin(c, height, rough=0.42, silver=0.14 * body * r1)

    f.body(skin)

    def unpaired(n, spines, seed):
        def paint(t):
            return fin_skin(t, n, rgb("#f0c224"), rgb("#c98f0c"), yellow, spines=spines, notch=0.30, L=L, thin=0.85, seed=seed)
        return paint

    f.back_fin("dorsal", 0.270, 0.850, [[0, 0.02, 0.028], [0.10, 0.035, 0.064], [0.25, 0.045, 0.078], [0.50, 0.050, 0.058], [0.64, 0.045, 0.052], [0.82, 0.055, 0.058], [0.95, 0.055, 0.044], [1.0, 0.030, 0.024]],
               unpaired(24, 10, 2), (390, 86))
    f.back_fin("anal", 0.650, 0.850, [[0, 0.02, 0.026], [0.20, 0.040, 0.060], [0.50, 0.050, 0.060], [0.90, 0.055, 0.046], [1.0, 0.030, 0.024]], unpaired(11, 3, 3), (170, 74), below=True)

    def tail(t):
        return fin_skin(t, 17, rgb("#f0c224"), rgb("#d39a10"), yellow, L=L, thin=0.75, split=0.20, cut=0.015, seed=4)

    forked_tail(f, 1.270, 0.158, 1.150, tail, root=(-0.047, 0.057))

    def paired(t):
        return fin_skin(t, 16, rgb("#f2d060"), rgb("#cf9d1c"), yellow, L=L, thin=0.95, seed=6)

    f.paired_fin("pectoral", 0.278, -0.030, (0.012, -0.044), [[0, 0.245, 0.22], [0.3, 0.215, 0.08], [0.65, 0.140, -0.15], [1, 0.070, -0.48]], paired, (120, 180), open_=0.42, tilt=0.1)
    f.paired_fin("pelvic", 0.325, -0.136, (0.030, -0.004), [[0, 0.165, -0.42], [0.4, 0.140, -0.33], [1, 0.055, -0.15]], paired, (80, 120), open_=0.20, tilt=0.1, flutter=0.35)
    f.eye(0.142, 0.056, 0.0290, lambda t: eye_skin(t, rgb("#5a3a1c"), rgb("#a8854a"), pupil=0.56, skin=yellow * 0.6, glow=rgb("#e8c060")))
    f.save()


def soldierfish():
    """Panamic soldierfish (Myripristis leiognathus), ~18 cm: red, with the great dark eyes of a
    fish that keeps to the caves by day."""
    f = Fish("soldierfish", 0.150,
             top=[[0, 0.026], [0.010, 0.056], [0.030, 0.084], [0.070, 0.118], [0.13, 0.154], [0.22, 0.188], [0.33, 0.204], [0.45, 0.198], [0.58, 0.166],
                  [0.71, 0.117], [0.82, 0.072], [0.91, 0.053], [1.0, 0.055]],
             bottom=[[0, -0.026], [0.010, -0.054], [0.04, -0.088], [0.10, -0.128], [0.19, -0.162], [0.30, -0.182], [0.42, -0.182], [0.55, -0.158],
                     [0.68, -0.114], [0.80, -0.070], [0.90, -0.048], [1.0, -0.047]],
             wide=[[0, 0.018], [0.015, 0.038], [0.05, 0.060], [0.12, 0.080], [0.24, 0.096], [0.38, 0.096], [0.54, 0.078], [0.70, 0.050], [0.84, 0.031], [0.95, 0.022], [1.0, 0.018]],
             full=(2.0, 2.05), px=(900, 440))
    L = f.L
    red, deep, pink, silver = rgb("#c0301f"), rgb("#7d1512"), rgb("#e58d7c"), rgb("#e9b9ab")

    def skin(t):
        s, h = t.s, t.h
        body = nape(t, 0.23, 0.31)
        edge, along, across, r1, r2, glint = silver_side(t, f, 20, 6, 0.80, bare=body)
        up = smooth(-0.10, 0.15, h)
        c = mix(mix(silver, pink, smooth(-0.17, -0.08, h)), red, 0.35 + 0.65 * up)
        c = c * (0.88 + 0.24 * r1)[..., None]
        rim = smooth(0.62, 0.90, edge)
        c = mix(c, deep, 0.62 * rim * body)
        c = mix(c, pink * 1.05, 0.35 * smooth(0.55, 0.1, edge) * body * (1.0 - 0.4 * up))
        c = mix(c, deep, 0.35 * smooth(0.10, 0.02, s))
        c = shaded(t, c, 0.76, 1.02, 0.09)
        # the dark skin behind the gill cover that tells the soldierfishes
        bar = groove(t, [(0.292, 0.085), (0.306, 0.045), (0.306, 0.005)], 0.0085)[0]
        c = mix(c, deep * 0.45, 0.75 * bar)
        c, height = face(t, L, c, mouth=[(-0.01, 0.010), (0.015, -0.004), (0.070, -0.044), (0.095, -0.070)],
                         lid=[(0.256, 0.120), (0.288, 0.070), (0.294, 0.010), (0.268, -0.065), (0.205, -0.128)],
                         pre=[(0.226, 0.02), (0.232, -0.045), (0.190, -0.105)], nostril=[(0.036, 0.062), (0.046, 0.068)], gape=0.0026)
        height = height + shingle(edge, along, across, r1, r2, L * 0.036, 0.6) * body
        return Skin(c, height, rough=0.38, silver=np.clip(0.42 * glint * (1.0 - 0.55 * up) * body, 0, 0.6))

    f.body(skin)

    def unpaired(n, spines, seed, notch=0.35):
        def paint(t):
            k = fin_skin(t, n, rgb("#d2503c"), rgb("#a3251b"), red, spines=spines, notch=notch, L=L, thin=0.95, seed=seed)
            k.color = mix(k.color, rgb("#f1d6cc"), 0.8 * smooth(0.045, 0.02, t.q) * (spines < 5))
            return k
        return paint

    f.back_fin("dorsal", 0.300, 0.600, [[0, 0.015, 0.040], [0.12, 0.035, 0.086], [0.35, 0.050, 0.098], [0.65, 0.050, 0.070], [0.92, 0.030, 0.030], [1.0, 0.020, 0.014]], unpaired(10, 10, 2, 0.45), (230, 100))
    f.back_fin("dorsal2", 0.610, 0.830, [[0, 0.030, 0.060], [0.14, 0.060, 0.128], [0.45, 0.065, 0.098], [0.85, 0.055, 0.050], [1.0, 0.030, 0.024]], unpaired(14, 1, 3), (190, 100))
    f.back_fin("anal", 0.600, 0.830, [[0, 0.020, 0.040], [0.16, 0.060, 0.120], [0.45, 0.065, 0.092], [0.85, 0.055, 0.048], [1.0, 0.030, 0.024]], unpaired(13, 2, 5), (190, 100), below=True)

    def tail(t):
        k = fin_skin(t, 17, rgb("#d2503c"), rgb("#a3251b"), red, L=L, thin=0.8, split=0.20, cut=0.015, seed=4)
        side = np.abs(t.q * 2.0 - 1.0)
        k.color = mix(k.color, rgb("#f1d6cc"), 0.6 * smooth(0.95, 0.985, side))
        return k

    forked_tail(f, 1.310, 0.185, 1.110, tail, root=(-0.044, 0.052), px=(220, 210))

    def paired(t):
        return fin_skin(t, 15, rgb("#e07a68"), rgb("#b43a2c"), red, L=L, thin=0.95, seed=6)

    f.paired_fin("pectoral", 0.300, -0.045, (0.010, -0.050), [[0, 0.240, 0.20], [0.3, 0.205, 0.05], [0.65, 0.135, -0.15], [1, 0.070, -0.48]], paired, (110, 160), open_=0.42, tilt=0.1)
    f.paired_fin("pelvic", 0.310, -0.172, (0.035, -0.004), [[0, 0.165, -0.38], [0.4, 0.140, -0.30], [1, 0.055, -0.15]], paired, (80, 110), open_=0.20, tilt=0.1, flutter=0.35)
    f.eye(0.138, 0.036, 0.0650, lambda t: eye_skin(t, rgb("#2a0f10"), rgb("#b8483a"), pupil=0.62, skin=red * 0.7, glow=rgb("#8c5a40"), dark_top=0.5), bulge=0.24, px=150)
    f.save()


def grouper():
    """Galápagos sailfin grouper, the "bacalao" (Mycteroperca olfax), ~85 cm: grey-brown, mazed all
    over with darker spots, a big jaw and a sail of long spines at the front of its fin."""
    f = Fish("grouper", 0.70,
             top=[[0, 0.002], [0.010, 0.016], [0.035, 0.034], [0.080, 0.058], [0.14, 0.086], [0.22, 0.117], [0.32, 0.141], [0.43, 0.148], [0.56, 0.138],
                  [0.69, 0.115], [0.81, 0.086], [0.91, 0.070], [1.0, 0.069]],
             bottom=[[0, -0.024], [0.010, -0.038], [0.04, -0.058], [0.10, -0.084], [0.19, -0.112], [0.30, -0.132], [0.43, -0.135], [0.56, -0.120],
                     [0.69, -0.091], [0.81, -0.066], [0.91, -0.057], [1.0, -0.056]],
             wide=[[0, 0.012], [0.012, 0.028], [0.04, 0.045], [0.10, 0.064], [0.20, 0.084], [0.33, 0.092], [0.48, 0.084], [0.64, 0.062], [0.80, 0.039], [0.92, 0.029], [1.0, 0.024]],
             full=(2.0, 2.15), px=(1880, 700), tex=(2048, 1536), half=13)
    L = f.L
    brown, dun, dark, light = rgb("#5b5346"), rgb("#8d8470"), rgb("#2b2621"), rgb("#b9b09a")

    def maze(x, g, size, seed=5):
        """Dark spots that crowd into a net, as on a leopard."""
        wx = 0.7 * (fbm(x / size * 0.6, g / size * 0.6, 0.0, seed, 3) - 0.5)
        wy = 0.7 * (fbm(x / size * 0.6 + 9.0, g / size * 0.6, 0.0, seed + 2, 3) - 0.5)
        f1, f2, who, _, _ = cells(x / size + wx, g / size * 1.15 + wy, seed, 0.85)
        return smooth(0.44, 0.27, f1 + 0.10 * (who - 0.5)), who

    def skin(t):
        s, h = t.s, t.h
        edge, along, across, r1, r2 = scaly(t, f, 120, 0.95, seed=2, bare=nape(t, 0.10, 0.20))
        up = smooth(-0.11, 0.10, h)
        c = mix(mix(light, dun, smooth(-0.13, -0.05, h)), brown, 0.70 * up)
        c = mix(c, rgb("#7a6a48"), 0.35 * hue(t))
        big = smooth(0.52, 0.66, fbm(s * 7.0, h * 11.0, 0.0, 14, 3))                              # broad clouds
        c = c * (1.0 - 0.22 * big)[..., None]
        size = L * 0.030 * mix(0.66, 1.0, smooth(0.04, 0.30, s))
        spot, who = maze(t.x, t.g, size)
        c = mix(c, dark, (0.66 + 0.14 * who) * spot * smooth(-0.125, -0.06, h))
        c = c * (0.90 + 0.18 * r1 - 0.10 * smooth(0.7, 0.95, edge))[..., None]
        streak = groove(t, [(0.168, 0.046), (0.205, 0.026), (0.245, 0.000)], 0.0060)[0]
        c = mix(c, dark, 0.45 * streak)
        c = shaded(t, c, 0.76, 1.04, 0.12)
        lips = groove(t, [(-0.01, -0.006), (0.020, -0.016), (0.070, -0.036), (0.112, -0.052)], 0.0110, 0.02)[0]
        c = mix(c, brown * 0.9, 0.35 * lips)
        c, height = face(t, L, c, mouth=[(-0.01, -0.010), (0.020, -0.018), (0.070, -0.040), (0.118, -0.058)],
                         lid=[(0.238, 0.086), (0.290, 0.040), (0.302, -0.004), (0.272, -0.060), (0.205, -0.104)],
                         pre=[(0.205, 0.040), (0.222, -0.010), (0.196, -0.066), (0.150, -0.084)], nostril=[(0.082, 0.046), (0.096, 0.052)], gape=0.0018)
        # the long bone over the corner of the mouth
        jaw = groove(t, [(0.030, -0.014), (0.080, -0.026), (0.128, -0.044)], 0.0090, 0.1)[0]
        height = height + shingle(edge, along, across, r1, r2, L * 0.0075, 0.4) * smooth(0.10, 0.2, s) + L * 0.0030 * jaw
        return Skin(c, height, rough=0.52)

    f.body(skin)

    def unpaired(n, spines, seed, length=1.0):
        def paint(t):
            k = fin_skin(t, n, mix(brown, dun, 0.3), dark * 1.3, brown, spines=spines, notch=0.30, L=L, thin=0.45, seed=seed, split=0.35, cut=0.02)
            spot = smooth(0.42, 0.26, cells(t.q * n * 0.75, t.r * 5.0, seed, 0.8)[0])
            k.color = mix(k.color, dark, 0.6 * spot * smooth(0.95, 0.6, t.r))
            k.color = mix(k.color, dark * 0.7, 0.7 * smooth(0.86, 0.93, t.r))
            k.color = mix(k.color, light, 0.7 * smooth(0.965, 0.985, t.r))
            return k
        return paint

    f.back_fin("dorsal", 0.290, 0.850, [[0, 0.010, 0.030], [0.04, 0.025, 0.086], [0.09, 0.040, 0.128], [0.16, 0.050, 0.120], [0.28, 0.050, 0.074], [0.50, 0.050, 0.056], [0.72, 0.060, 0.072], [0.90, 0.065, 0.066], [1.0, 0.035, 0.034]],
               unpaired(27, 11, 2), (880, 190))
    f.back_fin("anal", 0.640, 0.840, [[0, 0.020, 0.028], [0.22, 0.045, 0.062], [0.55, 0.065, 0.080], [0.88, 0.065, 0.062], [1.0, 0.035, 0.030]], unpaired(14, 3, 3), (330, 150), below=True)

    def tail(t):
        k = unpaired(17, 0, 4)(t)
        return k

    f.fin("tail", [[0, 0.985, -0.053], [0.5, 1.0, 0.006], [1, 0.985, 0.066]],
          [[0, 1.215, -0.128], [0.10, 1.205, -0.108], [0.3, 1.180, -0.052], [0.5, 1.172, 0.006], [0.7, 1.180, 0.064], [0.90, 1.205, 0.120], [1, 1.215, 0.140]], tail, (420, 460), nr=5, ripple=0.003, flutter=0.35)

    def paired(t):
        k = fin_skin(t, 17, dun, brown * 0.8, brown, L=L, thin=0.55, seed=6)
        k.color = mix(k.color, dark * 0.8, 0.8 * smooth(0.80, 0.90, t.r))
        k.color = mix(k.color, light, 0.6 * smooth(0.955, 0.98, t.r))
        return k

    f.paired_fin("pectoral", 0.312, -0.045, (0.014, -0.052), [[0, 0.130, 0.55], [0.3, 0.152, 0.25], [0.65, 0.140, -0.10], [1, 0.080, -0.55]], paired, (300, 290), open_=0.55, tilt=0.12)
    f.paired_fin("pelvic", 0.330, -0.126, (0.032, -0.004), [[0, 0.120, -0.34], [0.4, 0.112, -0.26], [1, 0.050, -0.12]], paired, (190, 210), open_=0.20, tilt=0.1, flutter=0.35)
    f.eye(0.138, 0.052, 0.0165, lambda t: eye_skin(t, rgb("#4e3a1e"), rgb("#7d6a42"), pupil=0.56, skin=brown * 0.8, glow=rgb("#a88a4c")), px=128)
    f.save()


SPECIES = {"surgeonfish": surgeonfish, "angelfish": angelfish, "moorish_idol": idol, "parrotfish": parrotfish, "salema": salema,
           "creolefish": creolefish, "snapper": snapper, "soldierfish": soldierfish, "grouper": grouper}
