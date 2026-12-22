"""Close-up maps of the open seabed: sand ripples, shell grit and lava (Blender's
numpy, headless).

    blender --background --factory-startup --python tools/blender/make_seabed_maps.py [-- ripple grain grit lava cave]

Written to assets/textures/seafloor/, all of them seamless:
  ripple.png       (5.12 m) wave ripples as they form in nature: crests that
                   fork, end and wander, never parallel lines. RG = slope
                   (0.5 = flat), B = height.
  grain.png        (0.9 m) the sand itself: grains of shell, black basalt and
                   amber. RG = slope, B = tone (0.5 = the mean).
  grit_albedo.png  (1.6 m) what lies on the sand: basalt pebbles, white and
  grit_normal.png  pink shell fragments, bits of coral. RGB = colour, A = 0
                   where there is only sand, else the rank of the piece
                   (0.1 .. 1), sloping down to 0 over its rim: the shader
                   shows the pieces whose rank passes 1 - density, so one
                   texture gives anything from clean sand to a gravel bed.
  lava_albedo.png  (5 m) an old pahoehoe flow: swollen lobes, ropy folds, cracks,
  lava_normal.png  gas bubbles, crusts of pink coralline algae and a film of
                   olive turf in the hollows; A of the albedo = height (it
                   decides where the sand's edge runs in the shader).
  cave_wall_*.png  (4 m) the inside of a lava tube, V = up: the marks the flow
                   left along it as it ebbed, runs of glaze, cracks, pale and
                   rusty mineral crusts; nothing that needs light grows there.
  cave_floor_*.png (4 m) its floor and roof: ropy pahoehoe, lobes, clinker.
                   A of both albedos = height.
shaders/seafloor.gdshader lays them over the terrain, shaders/cave_rock.gdshader
over the caves of make_caves.py.
"""
import math
import os
import sys

import bpy
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "textures", "seafloor")
N = 1024


def save(name, arr):
    """arr: float (N, N, 3 or 4), row 0 at the top, values written as they are."""
    h, w = arr.shape[:2]
    alpha = arr.shape[2] == 4
    rgba = np.ones((h, w, 4), np.float32)
    rgba[..., :arr.shape[2]] = np.clip(arr, 0.0, 1.0)
    im = bpy.data.images.new(name, w, h, alpha=alpha, float_buffer=False)
    im.colorspace_settings.name = "Non-Color"
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(rgba[::-1].ravel())
    im.filepath_raw = os.path.join(OUT, name + ".png")
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)
    print("  wrote", name)


def spectrum_noise(rng, weight):
    """Seamless noise with the given weight of each frequency (N x N, fftfreq order)."""
    white = np.fft.fft2(rng.standard_normal((N, N)))
    return np.fft.ifft2(white * weight)


def freqs():
    f = np.fft.fftfreq(N, 1.0 / N)
    return np.meshgrid(f, f)          # fx along columns, fy along rows


def fbm(rng, f0, falloff=1.7, f_max=400.0):
    fx, fy = freqs()
    r = np.hypot(fx, fy)
    w = np.where((r >= f0 * 0.6) & (r < f_max), np.maximum(r, 1.0) ** -falloff, 0.0)
    n = spectrum_noise(rng, w).real
    return (n - n.min()) / (n.max() - n.min())


def equalize(a):
    """Rank transform to 0..1: thresholds then select exact shares of the tile."""
    order = np.argsort(a, axis=None)
    out = np.empty(a.size, np.float64)
    out[order] = np.linspace(0.0, 1.0, a.size)
    return out.reshape(a.shape)


def slopes(h, metres):
    """d height / d x and d y (height in metres over a tile of `metres`)."""
    px = metres / N
    return (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * px), (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * px)


def normal_map(h, metres):
    dx, dy = slopes(h, metres)
    n = np.stack([-dx, dy, np.ones_like(h)], -1)          # +Y up in the image (OpenGL)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# ------------------------------------------------------------------ ripples

def make_ripple():
    """Band-passed noise around one wavelength and direction, taken as an
    analytic signal: its phase gives crests of even shape that fork where the
    amplitude dies, as real ripples do."""
    rng = np.random.default_rng(2101)
    tile, wave = 5.12, 0.235
    fx, fy = freqs()
    r = np.hypot(fx, fy)
    th = np.arctan2(fy, fx)
    f0 = tile / wave
    w = np.exp(-((r - f0) / (0.17 * f0)) ** 2) * np.exp(-(th / math.radians(15.0)) ** 2) * (np.abs(th) < math.pi / 2)
    z = spectrum_noise(rng, w)
    amp = np.abs(z)
    amp = smooth(0.12, 1.1, amp / np.sqrt((amp ** 2).mean()))
    ph = np.angle(z)
    crest = (0.5 + 0.5 * np.cos(ph + 0.35 * np.sin(ph))) ** 1.5     # steeper on the lee side, narrow crests
    fine = fbm(rng, 40.0, 1.3)
    h = crest * (0.25 + 0.75 * amp)
    metres = 0.021 * h + 0.0035 * fine
    dx, dy = slopes(metres, tile)
    k = 0.8                                                           # slope 0.8 -> full range
    save("ripple", np.stack([0.5 + dx / (2 * k), 0.5 + dy / (2 * k), h / h.max()], -1))


# ------------------------------------------------------------------ shell grit

def make_grain():
    """Coarse volcanic and shell sand at arm's length: even grains, some black,
    some white, in faint drifts of finer and coarser ones."""
    rng = np.random.default_rng(2207)
    tile = 0.9
    fine = equalize(fbm(rng, 190.0, 0.0, 505.0))
    mid = equalize(fbm(rng, 60.0, 0.9, 420.0))
    drift = equalize(fbm(rng, 5.0, 1.5))
    tone = 0.5 * (0.90 + 0.20 * fine) * (0.93 + 0.14 * mid) * (0.94 + 0.12 * drift)
    tone = np.where(mid > 0.955 + 0.03 * drift, tone * 0.52, tone)          # basalt
    tone = np.where(fine < 0.022, tone * 1.45, tone)                       # shell
    h = 0.00030 * fine + 0.00042 * mid
    dx, dy = slopes(h, tile)
    k = 0.8
    tone *= 0.5 / tone.mean()
    save("grain", np.stack([0.5 + dx / (2 * k), 0.5 + dy / (2 * k), tone], -1))


def make_grit():
    rng = np.random.default_rng(2203)
    tile = 1.6
    px = tile / N
    soft = 3.0 * px                                  # width of the slope of the rank at a rim
    base = np.full((N, N, 3), 0.80)
    h = np.zeros((N, N))
    rank = np.zeros((N, N))
    shape_n = fbm(rng, 20.0, 1.2)

    def stamp(cx, cy, rad, fn):
        """fn(u, v, window noise) -> (inside 0..1, height m, rgb) in metres from the centre, wrapped round the tile."""
        n = int(rad / px) + 3
        ix = (np.arange(int(cx) - n, int(cx) + n + 1)) % N
        iy = (np.arange(int(cy) - n, int(cy) + n + 1)) % N
        u = (np.arange(int(cx) - n, int(cx) + n + 1) - cx) * px
        v = (np.arange(int(cy) - n, int(cy) + n + 1) - cy) * px
        U, V = np.meshgrid(u, v)
        win = np.ix_(iy, ix)
        m, hh, rgb = fn(U, V, shape_n[win])
        top = m > 0.0
        if rank[win][top].size and (rank[win][top] > 0.0).mean() > 0.3:
            return False                                              # another piece lies there
        rk = rng.uniform(0.1, 1.0)
        rank[win] = np.where(top, np.maximum(rk * np.clip(m, 0.0, 1.0), rank[win] * (m < 0.6)), rank[win])
        h[win] = np.where(top, np.maximum(hh, h[win]), h[win])
        base[win] = np.where(top[..., None], rgb, base[win])
        return True

    def pebble(size, dark):
        a, b = size, size * rng.uniform(0.6, 0.95)
        th = rng.uniform(0, math.pi)
        c, s = math.cos(th), math.sin(th)
        p4 = rng.uniform(2.1, 3.2)
        tone = rng.uniform(0.75, 1.25)
        col = np.array(dark) * tone

        def fn(U, V, nz):
            x, y = (U * c + V * s) / a, (-U * s + V * c) / b
            q = (np.abs(x) ** p4 + np.abs(y) ** p4) ** (1.0 / p4) * (0.88 + 0.26 * nz)
            dome = np.sqrt(np.clip(1.0 - q * q, 0.0, 1.0))
            rgb = col * (0.70 + 0.34 * dome[..., None] ** 0.5) * (0.80 + 0.40 * nz[..., None])
            return (1.04 - q) * min(a, b) / soft, size * 0.42 * dome ** 0.8 + 0.0012 * nz, rgb
        return fn

    def shell(size):
        """A broken valve: a fan with ribs, one side snapped off."""
        th = rng.uniform(0, math.tau)
        c, s = math.cos(th), math.sin(th)
        cut = rng.uniform(-0.2, 0.7)
        ribs = rng.integers(7, 14)
        col = np.array([(0.97, 0.94, 0.88), (0.95, 0.82, 0.78), (0.90, 0.80, 0.88), (0.93, 0.88, 0.74)][rng.integers(4)])

        def fn(U, V, nz):
            x, y = (U * c + V * s) / size, (-U * s + V * c) / size
            r = np.hypot(x, (y + 0.85) * 0.62)
            a = np.arctan2(x, y + 0.85)
            ins = np.minimum(np.minimum(1.0 - r, (0.95 - np.abs(a)) * r), cut + 0.5 * nz - x) * size / soft
            rib = 0.5 + 0.5 * np.cos(a * ribs * 2.0)
            rgb = col * (0.80 + 0.20 * rib[..., None]) * (0.90 + 0.14 * np.cos(r[..., None] * 26.0))
            return ins, size * (0.16 + 0.14 * np.sin(np.clip(r, 0, 1) * math.pi)) + 0.0009 * rib, rgb
        return fn

    def coral_bit(size):
        """A dead finger of branching coral, rounded, sometimes with a stub."""
        th, stub = rng.uniform(0, math.tau), rng.uniform(-0.3, 0.5)
        c, s = math.cos(th), math.sin(th)
        rad = size * rng.uniform(0.18, 0.27)
        side = 1.0 if rng.uniform() < 0.5 else -1.0
        col = np.array([0.93, 0.90, 0.82]) * rng.uniform(0.82, 1.0)

        def fn(U, V, nz):
            x, y = U * c + V * s, -U * s + V * c
            d1 = np.hypot(x - np.clip(x, -size * 0.75, size * 0.75), y - 0.12 * size * np.sin(x / size * 2.0))
            t = np.clip(((x - stub * size) * 0.6 + y * side * 0.8), 0.0, size * 0.45)
            d2 = np.hypot(x - stub * size - 0.6 * t, y - side * 0.8 * t)
            q = np.minimum(d1, d2) / rad * (0.86 + 0.3 * nz)
            dome = np.sqrt(np.clip(1.0 - q * q, 0.0, 1.0))
            pores = (nz * 37.0) % 1.0
            rgb = col * (0.62 + 0.38 * dome[..., None] ** 0.5) * (0.88 + 0.16 * pores[..., None])
            return (1.04 - q) * rad / soft, rad * 1.1 * dome ** 0.8, rgb
        return fn

    plan = ([(lambda: pebble(rng.uniform(0.028, 0.050), (0.44, 0.42, 0.42)))] * 20 + [(lambda: coral_bit(rng.uniform(0.028, 0.05)))] * 34
            + [(lambda: pebble(rng.uniform(0.012, 0.028), (0.47, 0.44, 0.43)))] * 150 + [(lambda: shell(rng.uniform(0.012, 0.026)))] * 130
            + [(lambda: pebble(rng.uniform(0.010, 0.020), (0.66, 0.56, 0.46)))] * 60
            + [(lambda: pebble(rng.uniform(0.004, 0.011), (0.46, 0.43, 0.43)))] * 900 + [(lambda: pebble(rng.uniform(0.004, 0.010), (0.92, 0.88, 0.80)))] * 700)
    laid = 0
    for make in plan:
        for _try in range(4):
            if stamp(rng.uniform(0, N), rng.uniform(0, N), 0.062, make()):
                laid += 1
                break
    # contact shade: the sand darkens right beside each piece
    solid = (rank > 0).astype(np.float64)
    near = solid.copy()
    for _ in range(3):
        near = (near + np.roll(near, 2, 0) + np.roll(near, -2, 0) + np.roll(near, 2, 1) + np.roll(near, -2, 1)) / 5.0
    base = np.where((solid > 0)[..., None], base, base * (1.0 - 0.30 * near[..., None]))
    print("  grit pieces:", laid, "cover %.0f%%" % (100 * solid.mean()))
    save("grit_albedo", np.concatenate([base, rank[..., None]], -1))
    save("grit_normal", normal_map(h, tile))


# ------------------------------------------------------------------ lava

def make_lava():
    """An old pahoehoe flow seen from above: smooth swollen lobes that run into
    each other, ropy folds bent across their flow in places, a few irregular
    cooling cracks, gas bubbles. No even cells: those read as paving stones."""
    rng = np.random.default_rng(2309)
    tile = 5.0
    yy, xx = np.mgrid[0:N, 0:N] / float(N)
    wx, wy = fbm(rng, 2.0, 1.9) - 0.5, fbm(rng, 2.0, 1.9) - 0.5
    vx, vy = fbm(rng, 6.0, 1.7) - 0.5, fbm(rng, 6.0, 1.7) - 0.5
    n_big, n_mid, n_fine = fbm(rng, 2.0, 2.1), fbm(rng, 8.0, 1.6), fbm(rng, 45.0, 1.0)

    def cells(k, seed, warp):
        r = np.random.default_rng(seed)
        pts = r.uniform(0, 1, (k, k, 2))
        x = ((xx + wx * warp + vx * warp * 0.35) % 1.0) * k
        y = ((yy + wy * warp + vy * warp * 0.35) % 1.0) * k
        ix, iy = np.floor(x).astype(int), np.floor(y).astype(int)
        f1, f2 = np.full((N, N), 9.0), np.full((N, N), 9.0)
        idv = np.zeros((N, N))
        ids = r.uniform(0, 1, (k, k))
        for oy in (-2, -1, 0, 1, 2):
            for ox in (-2, -1, 0, 1, 2):
                cx, cy = (ix + ox) % k, (iy + oy) % k
                d = np.hypot(ix + ox + pts[cy, cx, 0] - x, iy + oy + pts[cy, cx, 1] - y)
                nearer = d < f1
                f2 = np.where(nearer, f1, np.minimum(f2, d))
                idv = np.where(nearer, ids[cy, cx], idv)
                f1 = np.where(nearer, d, f1)
        return f1, f2, idv
    f1, f2, toe = cells(4, 21, 0.42)
    g1, g2, _t = cells(9, 22, 0.30)
    open_seam = smooth(0.30, 0.65, equalize(fbm(rng, 3.0, 1.7)))                    # half the seams have closed
    seam = (1.0 - smooth(0.0, 0.05 + 0.16 * n_mid, f2 - f1)) * (0.25 + 0.75 * open_seam)
    toes = np.sqrt(np.clip(1.0 - (f1 / 0.95) ** 2, 0.0, 1.0))
    small = smooth(0.60, 0.80, equalize(fbm(rng, 3.0, 1.9)))                        # patches of small toes
    toes2 = np.sqrt(np.clip(1.0 - (g1 / 0.9) ** 2, 0.0, 1.0)) * small
    seam2 = (1.0 - smooth(0.0, 0.16, g2 - g1)) * small
    crack = (1.0 - smooth(0.0, 0.012, np.abs(fbm(rng, 5.0, 1.75) - 0.5))) * smooth(0.55, 0.75, equalize(fbm(rng, 3.0, 1.8)))
    ang = toe * math.tau
    along = xx * np.cos(ang) + yy * np.sin(ang)
    rope = 0.5 + 0.5 * np.sin((along * 34.0 + 6.0 * n_mid + 3.4 * f1 ** 2) * math.tau * 0.5)
    ropy = smooth(0.55, 0.75, equalize(fbm(rng, 3.0, 2.0))) * (1.0 - seam) * (1.0 - small)
    pits = smooth(0.93, 0.985, equalize(fbm(rng, 110.0, 0.4, 260.0)))
    h = (0.115 * toes + 0.05 * toes2 - 0.055 * seam - 0.03 * seam2 - 0.03 * crack + 0.016 * rope ** 1.4 * ropy
         + 0.10 * n_big + 0.045 * n_mid + 0.012 * n_fine - 0.007 * pits)
    hn = equalize(h) * 0.5 + 0.5 * (h - h.min()) / (h.max() - h.min())
    # colour: grey-brown basalt, worn paler on the ropes and crests, dark in the seams
    alb = np.array([0.31, 0.29, 0.275]) * (0.70 + 0.55 * n_mid[..., None]) * (0.84 + 0.32 * n_fine[..., None]) * (0.86 + 0.28 * hn[..., None])
    dark = np.maximum(np.maximum(seam, 0.8 * seam2), crack)
    alb = alb * (1.0 + 0.30 * (rope * ropy)[..., None]) * (1.0 - 0.45 * dark[..., None]) * (1.0 - 0.35 * pits[..., None])
    rust = smooth(0.82, 0.97, equalize(fbm(rng, 5.0, 1.8)))
    alb = alb + (np.array([0.37, 0.24, 0.15]) - alb) * (0.45 * rust[..., None])
    # olive-brown turf film in the hollows, pink coralline crust in scattered, frayed patches
    film = smooth(0.50, 0.85, equalize(fbm(rng, 4.0, 1.5)) * 0.65 + (1.0 - hn) * 0.45)
    turf = np.array([0.30, 0.29, 0.135]) * (0.70 + 0.6 * equalize(fbm(rng, 60.0, 0.7, 300.0))[..., None])
    alb = alb + (turf - alb) * (0.70 * film[..., None])
    edge = equalize(fbm(rng, 6.0, 1.25)) * 0.85 + hn * 0.2
    cor = smooth(0.90, 0.96, edge) * (1.0 - 0.8 * dark)
    pink = np.array([0.52, 0.365, 0.385]) * (0.80 + 0.4 * n_fine[..., None])
    alb = alb + (pink - alb) * (0.75 * cor[..., None])
    lin = np.where(alb <= 0.04045, alb / 12.92, ((np.clip(alb, 0.0, 1.0) + 0.055) / 1.055) ** 2.4)
    print("  lava mean luminance (LAVA_MEAN in the shader): %.4f" % float((lin * np.array([0.299, 0.587, 0.114])).sum(-1).mean()))
    save("lava_albedo", np.concatenate([alb, hn[..., None]], -1))
    save("lava_normal", normal_map(h, tile))


# ------------------------------------------------------------------ caves

def lin(alb):
    return np.where(alb <= 0.04045, alb / 12.92, ((np.clip(alb, 0.0, 1.0) + 0.055) / 1.055) ** 2.4)


def ridge(rng, f0, width, falloff=1.75):
    """Thin wandering lines: 1 on them."""
    return 1.0 - smooth(0.0, width, np.abs(fbm(rng, f0, falloff) - 0.5))


def aniso(rng, fx0, fy0, falloff=1.4):
    """Noise stretched along one axis: fx0 and fy0 cycles across the tile."""
    fx, fy = freqs()
    r = np.hypot(fx / fx0, fy / fy0)
    n = spectrum_noise(rng, np.where((r >= 0.6) & (r < 40.0), np.maximum(r, 0.6) ** -(falloff + 1.0), 0.0)).real
    return (n - n.min()) / (n.max() - n.min())


def shifted(a, dx, dy):
    """The seamless image a read dx, dy pixels away from each of its pixels."""
    y, x = np.mgrid[0:N, 0:N].astype(np.float64)
    x, y = x + dx, y + dy
    ix, iy = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - ix, y - iy
    p = [[a[(iy + j) % N, (ix + i) % N] for i in (0, 1)] for j in (0, 1)]
    return (p[0][0] * (1 - fx) + p[0][1] * fx) * (1 - fy) + (p[1][0] * (1 - fx) + p[1][1] * fx) * fy


def make_cave():
    tile = 4.0
    yy, xx = np.mgrid[0:N, 0:N] / float(N)                     # yy grows downwards
    # --- walls
    rng = np.random.default_rng(2411)
    bend = (fbm(rng, 2.0, 2.0) - 0.5) * 0.16 + (fbm(rng, 5.0, 1.8) - 0.5) * 0.05
    big, mid, fine = fbm(rng, 2.0, 2.0), fbm(rng, 7.0, 1.6), fbm(rng, 50.0, 1.0)
    h = 0.10 * big + 0.055 * mid + 0.010 * fine
    line = np.zeros((N, N))
    for k in range(11):                                          # where the lava stood still a while: a lip, dark under it
        at, lip = rng.uniform(0, 1), rng.uniform(0.010, 0.034)
        d = ((yy + bend * rng.uniform(0.7, 1.2) - at + 0.5) % 1.0) - 0.5
        on = smooth(0.35, 0.65, np.roll(big if k % 2 else mid, int(rng.integers(N)), 1))
        h += lip * on * (1.0 - smooth(-0.002, 0.030, np.abs(d) * (1.0 + 2.5 * (d > 0))))
        line = np.maximum(line, on * np.exp(-((d - 0.012) / 0.007) ** 2))
    sway = (fbm(rng, 3.0, 1.9) - 0.5) * 190.0 + (fbm(rng, 9.0, 1.7) - 0.5) * 46.0
    runs = shifted(aniso(rng, 22.0, 3.6, 1.2), sway, 0.0)          # glaze that ran down and froze
    runs = smooth(0.34, 0.70, runs) * (0.4 + 0.6 * smooth(0.3, 0.7, mid))
    where = smooth(0.45, 0.85, equalize(fbm(rng, 3.0, 1.8)))
    h += 0.024 * runs * where
    crack = np.maximum(ridge(rng, 4.0, 0.010), 0.8 * ridge(rng, 9.0, 0.014)) * smooth(0.45, 0.70, equalize(fbm(rng, 3.0, 1.8)))
    pits = smooth(0.90, 0.985, equalize(fbm(rng, 100.0, 0.4, 240.0))) * smooth(0.3, 0.7, mid)
    h -= 0.035 * crack + 0.006 * pits
    hn = 0.5 * equalize(h) + 0.5 * (h - h.min()) / (h.max() - h.min())
    alb = np.array([0.285, 0.265, 0.250]) * (0.74 + 0.46 * mid[..., None]) * (0.86 + 0.28 * fine[..., None]) * (0.84 + 0.30 * hn[..., None])
    alb = alb * (1.0 + 0.15 * (runs * where)[..., None]) * (1.0 - 0.42 * np.maximum(crack, 0.75 * line)[..., None]) * (1.0 - 0.30 * pits[..., None])
    stain = shifted(aniso(rng, 12.0, 3.0), sway, 0.0)
    rust = smooth(0.45, 1.0, equalize(fbm(rng, 3.0, 1.6) + 0.35 * stain + 0.2 * mid)) * (0.55 + 0.45 * smooth(0.3, 0.7, fbm(rng, 30.0, 1.1)))
    alb = alb + (np.array([0.365, 0.265, 0.185]) * (0.8 + 0.4 * fine[..., None]) - alb) * (0.50 * rust[..., None])
    pale = smooth(0.72, 1.0, equalize(fbm(rng, 6.0, 1.15) + 0.35 * stain)) * (1.0 - 0.7 * crack) * smooth(0.35, 0.65, fbm(rng, 40.0, 0.9))
    alb = alb + (np.array([0.50, 0.48, 0.445]) * (0.85 + 0.3 * fine[..., None]) - alb) * (0.45 * pale[..., None])
    print("  cave wall mean luminance: %.4f" % float((lin(alb) * np.array([0.299, 0.587, 0.114])).sum(-1).mean()))
    save("cave_wall_albedo", np.concatenate([alb, hn[..., None]], -1))
    save("cave_wall_normal", normal_map(h, tile))
    # --- floor and roof: ropes bent across the flow, between smooth swells and clinker
    rng = np.random.default_rng(2417)
    big, mid, fine = fbm(rng, 2.0, 2.1), fbm(rng, 7.0, 1.6), fbm(rng, 50.0, 0.9)
    wx, wy = fbm(rng, 2.0, 1.9) - 0.5, fbm(rng, 3.0, 1.9) - 0.5
    bow = np.cos(math.tau * (2.0 * yy + 0.5 * wy))                 # the middle of each tongue runs ahead of its sides
    ph = 26.0 * xx + 2.0 * bow + 3.4 * wx + 0.35 * mid              # whole turns, so that it tiles
    rope = np.abs(np.sin(ph * math.pi)) ** 0.6 * (0.55 + 0.45 * smooth(0.3, 0.7, np.roll(mid, 300, 0)))
    ropy = smooth(0.42, 0.66, equalize(fbm(rng, 2.0, 1.9))) * (1.0 - 0.8 * smooth(0.55, 1.0, -bow))
    clink = smooth(0.62, 0.84, equalize(fbm(rng, 3.0, 1.6))) * (1.0 - 0.8 * ropy)
    grit = equalize(fbm(rng, 24.0, 0.8, 200.0))
    crack = np.maximum(ridge(rng, 3.0, 0.009), 0.8 * ridge(rng, 7.0, 0.012)) * smooth(0.40, 0.65, equalize(fbm(rng, 3.0, 1.8)))
    h = 0.12 * big + 0.05 * mid + 0.040 * rope * ropy + 0.045 * smooth(0.45, 0.95, grit) * clink + 0.008 * fine - 0.045 * crack
    hn = 0.5 * equalize(h) + 0.5 * (h - h.min()) / (h.max() - h.min())
    alb = np.array([0.270, 0.255, 0.245]) * (0.74 + 0.46 * mid[..., None]) * (0.84 + 0.32 * fine[..., None]) * (0.78 + 0.42 * hn[..., None])
    alb = alb * (1.0 + 0.22 * (rope * ropy)[..., None]) * (1.0 - 0.45 * crack[..., None])
    rust = smooth(0.55, 1.0, equalize(fbm(rng, 4.0, 1.5)))
    alb = alb + (np.array([0.34, 0.26, 0.19]) * (0.8 + 0.4 * fine[..., None]) - alb) * (0.40 * rust[..., None])
    print("  cave floor mean luminance: %.4f" % float((lin(alb) * np.array([0.299, 0.587, 0.114])).sum(-1).mean()))
    save("cave_floor_albedo", np.concatenate([alb, hn[..., None]], -1))
    save("cave_floor_normal", normal_map(h, tile))


if __name__ == "__main__":
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name, fn in (("ripple", make_ripple), ("grain", make_grain), ("grit", make_grit), ("lava", make_lava), ("cave", make_cave)):
        if not only or name in only:
            fn()
