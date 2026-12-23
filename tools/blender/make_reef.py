# Generates realistic Galápagos / Subnautica-inspired reef flora: stony corals
# (Porites lobata, Pocillopora elegans and damicornis, laminar Pavona), sun
# corals (Tubastraea), Pacifigorgia sea fans, the black coral, sponges,
# anemones, shells, the rock grazers and crusts (pencil urchins, giant
# barnacles, encrusting sponges, coralline algae), seagrass and algae (rock
# turf, Caulerpa, Sargassum, the Eisenia sea palm) with baked PBR textures.
#
# Run headless with Blender 5.3:
#   & "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python tools/blender/make_reef.py [-- spondylus oyster_held ...]
#   (with names after --, only those models and their own texture sets)
#
# Outputs:
#   assets/textures/reef/<kind>_{albedo,normal,rough_ao}.png   (512x512 PBR maps; RGBA atlases for the algae, sea fan
#                                                               (1024x1024) and black coral cards)
#   assets/reef/<asset>.glb                                    (44 sculpted organic meshes, Y-up, tangents, UV, UV2, vertex colors)
#
# Vertex attribute conventions used by shaders/flora.gdshader:
#   UV    = PBR texture coordinates
#   UV2.x = blade / tentacle flutter flexibility (0 at root/stem .. 1 at tips/edges)
#   UV2.y = height/radial growth factor (0 base .. 1 tip)
#   COLOR.rgb = baked anatomical AO + organic tint gradient (sRGB in Blender, linear in Godot)
#   COLOR.a   = selective emission mask (e.g. glowing oral disc / tips on anemones)

import bpy, bmesh, os, sys, math
import numpy as np
from mathutils import Vector, Matrix, Euler

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX_OUT = os.path.join(ROOT, "assets", "textures", "reef")
MESH_OUT = os.path.join(ROOT, "assets", "reef")
os.makedirs(TEX_OUT, exist_ok=True)
os.makedirs(MESH_OUT, exist_ok=True)

TEX_RES = 512


# ==============================================================================
# PART 1: SEAMLESS PROCEDURAL PBR TEXTURES (512x512, numpy-synthesised)
# ==============================================================================

def _hash2(ix, iy, seed):
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFFFFFF) / 4294967296.0


def tile_value_noise(res, freq, seed):
    """Seamless periodic value noise on [0, 1]^2 with frequency `freq` (int)."""
    y, x = np.mgrid[0:res, 0:res]
    fx = (x / float(res)) * freq
    fy = (y / float(res)) * freq
    ix = np.floor(fx).astype(np.int64)
    iy = np.floor(fy).astype(np.int64)
    tx = fx - ix
    ty = fy - iy
    ux = tx * tx * (3.0 - 2.0 * tx)
    uy = ty * ty * (3.0 - 2.0 * ty)
    ix0 = ix % freq
    iy0 = iy % freq
    ix1 = (ix0 + 1) % freq
    iy1 = (iy0 + 1) % freq
    v00 = _hash2(ix0, iy0, seed)
    v10 = _hash2(ix1, iy0, seed)
    v01 = _hash2(ix0, iy1, seed)
    v11 = _hash2(ix1, iy1, seed)
    a = v00 * (1.0 - ux) + v10 * ux
    b = v01 * (1.0 - ux) + v11 * ux
    return a * (1.0 - uy) + b * uy


def tile_fbm(res, base_freq, octaves=4, seed=1):
    out = np.zeros((res, res), dtype=np.float32)
    amp = 0.5
    norm = 0.0
    for o in range(octaves):
        f = base_freq * (1 << o)
        out += tile_value_noise(res, f, seed + o * 31) * amp
        norm += amp
        amp *= 0.5
    return out / norm


def tile_worley(res, cells, seed=1):
    """Seamless periodic Worley/Voronoi distance (F1 and F2-F1)."""
    rng = np.random.default_rng(seed)
    pts_x = (np.arange(cells)[:, None] + rng.uniform(0.12, 0.88, (cells, cells))) / cells
    pts_y = (np.arange(cells)[None, :] + rng.uniform(0.12, 0.88, (cells, cells))) / cells
    y, x = np.mgrid[0:res, 0:res]
    gx = x / float(res)
    gy = y / float(res)
    cx = np.floor(gx * cells).astype(np.int32) % cells
    cy = np.floor(gy * cells).astype(np.int32) % cells
    f1 = np.full((res, res), 1e9, dtype=np.float32)
    f2 = np.full((res, res), 1e9, dtype=np.float32)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            nx = (cx + dx) % cells
            ny = (cy + dy) % cells
            px = pts_x[nx, ny]
            py = pts_y[nx, ny]
            ddx = gx - px
            ddy = gy - py
            ddx -= np.round(ddx)
            ddy -= np.round(ddy)
            d = np.sqrt(ddx * ddx + ddy * ddy) * cells
            m1 = d < f1
            f2 = np.where(m1, f1, np.minimum(f2, d))
            f1 = np.where(m1, d, f1)
    return f1, f2 - f1


def height_to_normal(h, strength=4.0):
    """Sobel-style periodic height -> tangent-space OpenGL normal map (RGB in 0..1)."""
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    nx = -dx * strength
    ny = dy * strength   # flip Y for Godot tangent-space OpenGL normals
    nz = np.ones_like(h)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    rgb = np.stack([nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, nz * inv * 0.5 + 0.5], axis=-1)
    return np.clip(rgb, 0.0, 1.0)


def save_png(path, rgb_float):
    """Saves an HxWx3 or HxWx4 float32 (0..1) image via Blender's native PNG writer."""
    h, w = rgb_float.shape[:2]
    has_alpha = (rgb_float.shape[2] == 4)
    if not has_alpha:
        rgba = np.concatenate([rgb_float, np.ones((h, w, 1), dtype=np.float32)], axis=-1)
    else:
        rgba = rgb_float.astype(np.float32)
    img = bpy.data.images.new("_tmp_out", width=w, height=h, alpha=has_alpha, float_buffer=False)
    rgba = np.ascontiguousarray(np.flipud(np.clip(rgba, 0.0, 1.0)), dtype=np.float32)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def _draw_capsule_field(gx, gy, ax, ay, bx, by, r0, r1):
    """Vectorized soft SDF intensity (0..1) for a tapered organic filament segment a->b."""
    abx = bx - ax
    aby = by - ay
    ab2 = abx * abx + aby * aby + 1e-10
    t = np.clip(((gx - ax) * abx + (gy - ay) * aby) / ab2, 0.0, 1.0)
    px = ax + abx * t
    py = ay + aby * t
    rad = r0 * (1.0 - t) + r1 * t
    d = np.sqrt((gx - px) ** 2 + (gy - py) ** 2)
    # smooth rounded profile: 1 at centerline, 0 outside rad
    return np.clip(1.0 - d / np.maximum(rad, 1e-4), 0.0, 1.0), t


# ------------------------------------------------------------------------------
# Galápagos algae sheets: alpha-cut atlases for the turf tufts, the Caulerpa
# fronds and the Sargassum branchlets, and the opaque Eisenia blade set. Drawn
# in Blender UV space: x = u, y = v with v = 0 at the image's bottom, where
# every frond has its root (the glTF export flips V for Godot).
# ------------------------------------------------------------------------------
class _AlgaeCanvas:
    """Layers of an alpha-cut atlas being drawn: relief (for the normal map),
    coverage (alpha), colour, and how far along its frond each texel lies
    (0 at the root .. 1 at the tip: the baked occlusion)."""

    def __init__(self, res=TEX_RES):
        self.R = res
        yy, xx = np.mgrid[0:res, 0:res]
        self.gx = (xx / float(res - 1)).astype(np.float32)
        self.gy = (1.0 - yy / float(res - 1)).astype(np.float32)
        self.h = np.zeros((res, res), np.float32)
        self.a = np.zeros((res, res), np.float32)
        self.rgb = np.zeros((res, res, 3), np.float32)
        self.t = np.zeros((res, res), np.float32)

    def _window(self, x0, y0, x1, y1):
        n = self.R - 1
        c0, c1 = max(0, int(x0 * n) - 1), min(self.R, int(math.ceil(x1 * n)) + 2)
        r0, r1 = max(0, int((1.0 - y1) * n) - 1), min(self.R, int(math.ceil((1.0 - y0) * n)) + 2)
        if r1 <= r0 or c1 <= c0:
            return None
        return slice(r0, r1), slice(c0, c1)

    def _put(self, win, cov, hgt, rgb, t):
        # a shape covers what lies under it where it stands higher
        top = (cov > 0.02) & (hgt >= self.h[win])
        self.h[win] = np.where(top, hgt, self.h[win])
        self.a[win] = np.maximum(self.a[win], cov)
        self.rgb[win] = np.where(top[..., None], rgb, self.rgb[win])
        self.t[win] = np.where(top, t, self.t[win])

    def seg(self, a, b, r0, r1, c0, c1, t0, t1, z=0.0, relief=0.5):
        """Tapered filament from a to b (radii r0 -> r1 in uv units), coloured
        c0 -> c1, frond position t0 -> t1; z lifts it over what it crosses."""
        pad = max(r0, r1) + 2.0 / self.R
        win = self._window(min(a[0], b[0]) - pad, min(a[1], b[1]) - pad, max(a[0], b[0]) + pad, max(a[1], b[1]) + pad)
        if win is None:
            return
        lin, lt = _draw_capsule_field(self.gx[win], self.gy[win], a[0], a[1], b[0], b[1], r0, r1)
        rad = r0 + (r1 - r0) * lt
        cov = np.clip(lin * rad * self.R + 0.25, 0.0, 1.0) * (lin > 0.0)
        dome = np.sqrt(np.clip(1.0 - (1.0 - lin) ** 2, 0.0, 1.0))
        c0 = np.asarray(c0, np.float32)
        c1 = np.asarray(c1, np.float32)
        rgb = (c0 + (c1 - c0) * lt[..., None]) * (0.72 + 0.28 * dome[..., None])
        self._put(win, cov, z + relief * dome, rgb, t0 + (t1 - t0) * lt)

    def ball(self, c, r, core, rim, t, z=0.35, shine=0.25):
        """A little sphere (an air bladder, a Caulerpa grape) with a highlight."""
        pad = r + 2.0 / self.R
        win = self._window(c[0] - pad, c[1] - pad, c[0] + pad, c[1] + pad)
        if win is None:
            return
        dx = (self.gx[win] - c[0]) / r
        dy = (self.gy[win] - c[1]) / r
        q = np.sqrt(dx * dx + dy * dy)
        dome = np.sqrt(np.clip(1.0 - q * q, 0.0, 1.0))
        cov = np.clip((1.0 - q) * r * self.R + 0.25, 0.0, 1.0) * (q < 1.0)
        core = np.asarray(core, np.float32)
        rim = np.asarray(rim, np.float32)
        glint = np.exp(-((dx + 0.3) ** 2 + (dy - 0.35) ** 2) / 0.06)[..., None] * shine
        rgb = rim + (core - rim) * dome[..., None] ** 0.6 + glint
        self._put(win, cov, z + 0.6 * dome, rgb, np.full(dx.shape, t, np.float32))

    def blade(self, base, ang, length, half_w, mid, edge, rib, t0, t1, teeth=0.0, n_teeth=9, z=0.15):
        """A flat lanceolate leaf from base, ang radians off +v toward +u, with
        a midrib and, with teeth > 0, a saw-toothed margin."""
        d = (math.sin(ang), math.cos(ang))
        tip = (base[0] + d[0] * length, base[1] + d[1] * length)
        pad = half_w * (1.0 + teeth) + 2.0 / self.R
        win = self._window(min(base[0], tip[0]) - pad, min(base[1], tip[1]) - pad,
                           max(base[0], tip[0]) + pad, max(base[1], tip[1]) + pad)
        if win is None:
            return
        px = self.gx[win] - base[0]
        py = self.gy[win] - base[1]
        s = (px * d[0] + py * d[1]) / length
        n = np.abs(px * d[1] - py * d[0])
        sc = np.clip(s, 0.0, 1.0)
        w = half_w * np.sin(np.pi * sc ** 0.8) ** 0.7
        if teeth > 0.0:
            w = w * (1.0 + teeth * (2.0 * ((sc * n_teeth) % 1.0) - 1.0))
        inside = (s > 0.0) & (s < 1.0) & (n < w)
        cov = np.clip((w - n) * self.R + 0.25, 0.0, 1.0) * inside
        across = np.clip(n / np.maximum(w, 1e-5), 0.0, 1.0)
        rib_m = np.exp(-(across / 0.12) ** 2)
        mid = np.asarray(mid, np.float32)
        edge = np.asarray(edge, np.float32)
        rib = np.asarray(rib, np.float32)
        rgb = mid + (edge - mid) * (across ** 1.5)[..., None]
        rgb = rgb + (rib - rgb) * (0.8 * rib_m)[..., None]
        self._put(win, cov, z + 0.2 * (1.0 - across ** 2) + 0.1 * rib_m, rgb, t0 + (t1 - t0) * sc)

    def fill(self, strip, rgb, relief=0.5, t=0.5):
        """A solid strip of the atlas (stems, stolons): opaque, mottled."""
        m = (self.gx >= strip[0]) & (self.gx <= strip[1])
        n = tile_fbm(self.R, 20, 3, seed=1999)
        self.a = np.where(m, 1.0, self.a)
        self.h = np.where(m, relief + 0.15 * n, self.h)
        self.rgb = np.where(m[..., None], np.asarray(rgb, np.float32) * (0.88 + 0.24 * n[..., None]), self.rgb)
        self.t = np.where(m, t, self.t)

    def save(self, name, cells, rough=0.5, nrm=3.0, seed=1):
        """Writes the RGBA albedo, normal and rough/AO maps. Empty texels take
        the mean colour of their cell, so the small mipmaps get no dark fringe."""
        n = tile_fbm(self.R, 18, 3, seed=seed)
        rgb = self.rgb * (0.9 + 0.2 * n[..., None])
        for (u0, v0, u1, v1) in cells:
            m = (self.gx >= u0) & (self.gx <= u1) & (self.gy >= v0) & (self.gy <= v1)
            solid = m & (self.a > 0.5)
            if solid.any():
                rgb = np.where((m & (self.a <= 0.5))[..., None], rgb[solid].mean(axis=0), rgb)
        hc = np.clip(self.h, 0.0, 1.5)
        ao = np.where(self.a > 0.02, np.clip(0.32 + 0.68 * np.power(np.clip(self.t, 0.0, 1.0), 0.6), 0.25, 1.0)
                      * (0.8 + 0.2 * np.clip(hc, 0.0, 1.0)), 1.0)
        rgh = rough + 0.18 * (1.0 - np.clip(hc, 0.0, 1.0))
        save_png(os.path.join(TEX_OUT, f"{name}_albedo.png"), np.concatenate([np.clip(rgb, 0.0, 1.0), self.a[..., None]], axis=-1))
        save_png(os.path.join(TEX_OUT, f"{name}_normal.png"), height_to_normal(hc, nrm))
        save_png(os.path.join(TEX_OUT, f"{name}_rough_ao.png"), np.stack([np.clip(rgh, 0.05, 1.0), ao, np.zeros_like(ao)], axis=-1))
        print(f"  baked PBR set: {name} (RGBA)")


def _mix3(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


TURF_CELLS = ((0.0, 0.0), (0.5, 0.0), (0.0, 0.5), (0.5, 0.5))   # red, olive-brown, green, Dictyota


def generate_turf_texture():
    """Four turf tufts, a quarter each: fine red filaments, bushy olive-brown
    ones, curling green threads and forked Dictyota ribbons."""
    cv = _AlgaeCanvas()
    rng = np.random.default_rng(1507)

    def tuft(cell, n, lengths, spread, radii, ramp, alt, branch_p, curl, twig):
        u0, v0 = cell
        lo, hi, top = u0 + 0.02, u0 + 0.48, v0 + 0.485
        for _ in range(n):
            hv = rng.uniform(0.0, 0.6)

            def colour(t):
                c = _mix3(ramp[0], ramp[1], t * 2.0) if t < 0.5 else _mix3(ramp[1], ramp[2], t * 2.0 - 1.0)
                return _mix3(c, alt, hv)

            x, y = u0 + 0.25 + rng.uniform(-0.03, 0.03), v0 + 0.012 + rng.uniform(0.0, 0.012)
            ang = float(np.clip(rng.normal(0.0, spread), -1.2, 1.2))
            length = rng.uniform(*lengths) * (1.0 - 0.32 * abs(ang))
            ph = rng.uniform(0.0, math.tau)
            steps = 9
            for k in range(steps):
                t0, t1 = k / steps, (k + 1) / steps
                ang += 0.05 * math.copysign(1.0, ang) + curl * math.sin(ph + k * 1.3)
                nx, ny = x + math.sin(ang) * length / steps, y + math.cos(ang) * length / steps
                if nx < lo or nx > hi:
                    ang = -ang * 0.5
                    nx = min(max(nx, lo), hi)
                if ny > top:
                    break
                ra, rb = radii[0] + (radii[1] - radii[0]) * t0, radii[0] + (radii[1] - radii[0]) * t1
                cv.seg((x, y), (nx, ny), ra, rb, colour(t0), colour(t1), t0, t1, z=0.1 * hv)
                if k >= 2 and rng.uniform() < branch_p:
                    side = 1.0 if rng.uniform() < 0.5 else -1.0
                    ba = ang + side * rng.uniform(0.45, 0.85)
                    bl = twig * rng.uniform(0.7, 1.3) * (1.0 - 0.4 * t1)
                    bx, by = nx, ny
                    for kk in range(3):
                        ex, ey = bx + math.sin(ba) * bl / 3.0, by + math.cos(ba) * bl / 3.0
                        if ex < lo or ex > hi or ey > top:
                            break
                        tb0, tb1 = min(1.0, t1 + 0.04 * kk), min(1.0, t1 + 0.04 * (kk + 1))
                        cv.seg((bx, by), (ex, ey), rb * (0.8 - 0.15 * kk), rb * (0.65 - 0.15 * kk),
                               colour(tb0), colour(tb1), tb0, tb1, z=0.1 * hv + 0.02)
                        ba -= side * 0.15
                        bx, by = ex, ey
                x, y = nx, ny

    # red filamentous turf: fine, much branched, rusty with pink tips
    tuft(TURF_CELLS[0], 40, (0.26, 0.44), 0.42, (0.0042, 0.0024),
         ((0.30, 0.09, 0.08), (0.62, 0.19, 0.15), (0.86, 0.42, 0.34)), (0.50, 0.30, 0.16), 0.55, 0.06, 0.07)
    # olive-brown bushy filaments
    tuft(TURF_CELLS[1], 52, (0.20, 0.38), 0.36, (0.0048, 0.0028),
         ((0.16, 0.13, 0.05), (0.40, 0.37, 0.13), (0.62, 0.58, 0.25)), (0.30, 0.34, 0.12), 0.6, 0.08, 0.05)
    # green threads (Chaetomorpha, Cladophora): curling, hardly branched
    tuft(TURF_CELLS[2], 30, (0.28, 0.46), 0.40, (0.0052, 0.0036),
         ((0.10, 0.22, 0.08), (0.30, 0.56, 0.17), (0.54, 0.76, 0.30)), (0.26, 0.44, 0.14), 0.12, 0.32, 0.05)
    # Dictyota: flat ribbons forking again and again, some tips with a blue sheen
    u0, v0 = TURF_CELLS[3]
    lo, hi, top = u0 + 0.02, u0 + 0.48, v0 + 0.485

    def ribbon(p, ang, length, w, depth, t0, sheen):
        x, y = p
        for k in range(3):
            ta, tb = t0 + 0.25 * k / 3.0, t0 + 0.25 * (k + 1) / 3.0
            nx, ny = x + math.sin(ang) * length / 3.0, y + math.cos(ang) * length / 3.0
            if nx < lo or nx > hi:
                ang = -ang * 0.5
                nx = min(max(nx, lo), hi)
            if ny > top:
                return
            ca = _mix3((0.30, 0.23, 0.09), (0.56, 0.45, 0.18), min(1.0, ta * 2.0))
            cb = _mix3((0.30, 0.23, 0.09), (0.56, 0.45, 0.18), min(1.0, tb * 2.0))
            if sheen:
                ca = _mix3(ca, (0.36, 0.56, 0.54), min(1.0, max(0.0, ta - 0.45) * 1.4))
                cb = _mix3(cb, (0.36, 0.56, 0.54), min(1.0, max(0.0, tb - 0.45) * 1.4))
            cv.seg((x, y), (nx, ny), w, w * 0.96, ca, cb, ta, tb, z=0.1, relief=0.18)
            x, y = nx, ny
        if depth > 0:
            fork = rng.uniform(0.2, 0.32)
            ribbon((x, y), ang - fork, length * 0.82, w * 0.92, depth - 1, t0 + 0.25, sheen)
            ribbon((x, y), ang + fork, length * 0.82, w * 0.92, depth - 1, t0 + 0.25, sheen)

    for i in range(7):
        ribbon((u0 + 0.25 + (i - 3) * 0.022 + rng.uniform(-0.008, 0.008), v0 + 0.014), (i - 3) * 0.2 + rng.uniform(-0.08, 0.08),
               rng.uniform(0.08, 0.11), 0.0072, 3, 0.0, rng.uniform() < 0.5)
    cv.save("algae_turf", [(c[0], c[1], c[0] + 0.5, c[1] + 0.5) for c in TURF_CELLS], rough=0.5, nrm=3.0, seed=1523)


CAULERPA_COLS = ((0.0, 0.235), (0.235, 0.47), (0.47, 0.705), (0.705, 0.94))   # two feather fronds, two grape fronds
CAULERPA_STOLON = (0.955, 0.99)


def generate_caulerpa_texture():
    """Caulerpa fronds: two feather-like C. sertularioides ones, two grape-like
    C. racemosa ones, and a strip for the creeping stolons."""
    cv = _AlgaeCanvas()
    rng = np.random.default_rng(1611)
    for ci, (u0, u1) in enumerate(CAULERPA_COLS[:2]):
        xc = (u0 + u1) * 0.5
        top = 0.975 - 0.06 * ci
        ph = rng.uniform(0.0, math.tau)

        def axis_x(v):
            f = (v - 0.015) / (top - 0.015)
            return xc + 0.012 * (math.sin(math.pi * f * 1.3 + ph) - math.sin(ph))

        steps = 26
        for k in range(steps):
            va, vb = 0.015 + (top - 0.015) * k / steps, 0.015 + (top - 0.015) * (k + 1) / steps
            cv.seg((axis_x(va), va), (axis_x(vb), vb), 0.0058 - 0.0022 * k / steps, 0.0058 - 0.0022 * (k + 1) / steps,
                   _mix3((0.40, 0.64, 0.28), (0.56, 0.80, 0.36), k / steps),
                   _mix3((0.40, 0.64, 0.28), (0.56, 0.80, 0.36), (k + 1) / steps), k / steps, (k + 1) / steps, z=0.3)
        v = 0.15
        while v < top - 0.014:
            f = (v - 0.15) / (top - 0.15)
            length = (0.02 + 0.09 * math.sin(math.pi * min(1.0, f * 1.05)) ** 0.7) * rng.uniform(0.9, 1.08)
            for side in (-1.0, 1.0):
                vb = v + 0.004 * side
                x = axis_x(vb)
                a1 = side * math.radians(58.0 - 16.0 * f)
                a2 = a1 - side * math.radians(22.0)
                b = (x + math.sin(a1) * length * 0.55, vb + math.cos(a1) * length * 0.55)
                e = (b[0] + math.sin(a2) * length * 0.45, b[1] + math.cos(a2) * length * 0.45)
                cv.seg((x, vb), b, 0.0044, 0.0037, (0.24, 0.36, 0.14), (0.33, 0.46, 0.19), f, f + 0.03, z=0.2)
                cv.seg(b, e, 0.0037, 0.0024, (0.33, 0.46, 0.19), (0.47, 0.58, 0.27), f + 0.03, f + 0.06, z=0.2)
            v += 0.0185 * rng.uniform(0.92, 1.08)
    for ci, (u0, u1) in enumerate(CAULERPA_COLS[2:]):
        xc = (u0 + u1) * 0.5
        top = 0.93 - 0.08 * ci
        ph = rng.uniform(0.0, math.tau)

        def axis_x(v):
            return xc + 0.008 * math.sin(v * 9.0 + ph)

        steps = 20
        for k in range(steps):
            va, vb = 0.015 + (top - 0.015) * k / steps, 0.015 + (top - 0.015) * (k + 1) / steps
            cv.seg((axis_x(va), va), (axis_x(vb), vb), 0.0062 - 0.002 * k / steps, 0.0062 - 0.002 * (k + 1) / steps,
                   (0.36, 0.60, 0.24), (0.46, 0.70, 0.30), k / steps, (k + 1) / steps, z=0.1)
        v = 0.10
        k = 0
        while v < top - 0.02:
            f = (v - 0.10) / (top - 0.10)
            x = axis_x(v)
            for j in range(2):
                side = 1.0 if (k + j) % 2 == 0 else -1.0
                r = (0.016 + 0.009 * math.sin(math.pi * min(1.0, f * 1.1))) * rng.uniform(0.85, 1.1)
                c = (x + side * rng.uniform(0.016, 0.032), v + rng.uniform(0.004, 0.018))
                cv.seg((x, v), c, 0.0034, 0.0028, (0.34, 0.58, 0.22), (0.40, 0.66, 0.26), f, f, z=0.15)
                cv.ball(c, r, (0.47, 0.60, 0.28), (0.18, 0.30, 0.11), f, z=0.3 + rng.uniform(0.0, 0.3))
            v += 0.03 * rng.uniform(0.9, 1.1)
            k += 1
        cv.ball((axis_x(top), top), 0.02, (0.52, 0.84, 0.34), (0.20, 0.44, 0.14), 1.0, z=0.6)
    cv.fill((0.95, 1.0), (0.58, 0.74, 0.42))
    cv.save("caulerpa", [(u0, 0.0, u1, 1.0) for (u0, u1) in CAULERPA_COLS], rough=0.42, nrm=3.0, seed=1623)


SARGASSUM_CELLS = ((0.0, 0.44), (0.44, 0.88))   # leafy branchlet, fertile branchlet
SARGASSUM_STEM = (0.915, 0.99)


def generate_sargassum_texture():
    """Sargassum branchlets: a wiry axis with saw-toothed, midribbed leaves and
    round air bladders on short stalks; the second narrower-leaved, with more
    bladders and warty receptacles near its tip. A strip for the stems."""
    cv = _AlgaeCanvas()
    rng = np.random.default_rng(1733)
    leaf_mid, leaf_edge, leaf_rib = (0.64, 0.49, 0.17), (0.76, 0.62, 0.27), (0.44, 0.32, 0.11)
    for ci, (u0, u1) in enumerate(SARGASSUM_CELLS):
        fertile = ci == 1
        xc = (u0 + u1) * 0.5
        ph = rng.uniform(0.0, math.tau)

        def axis_x(v):
            return xc + 0.014 * (math.sin(math.pi * v * 1.6 + ph) - math.sin(ph))

        steps = 30
        for k in range(steps):
            va, vb = 0.012 + 0.97 * k / steps, 0.012 + 0.97 * (k + 1) / steps
            cv.seg((axis_x(va), va), (axis_x(vb), vb), 0.0046 - 0.0016 * k / steps, 0.0046 - 0.0016 * (k + 1) / steps,
                   (0.40, 0.29, 0.11), (0.52, 0.39, 0.15), k / steps, (k + 1) / steps, z=0.25)
        side = 1.0 if rng.uniform() < 0.5 else -1.0
        for i, v in enumerate(np.arange(0.06, 0.87, 0.068)):
            f = (v - 0.06) / 0.81
            x = axis_x(v)
            length = (0.17 - 0.07 * f) * rng.uniform(0.9, 1.08) * (1.06 if fertile else 1.0)
            half_w = (0.016 if fertile else 0.025) * (1.0 - 0.25 * f)
            ang = side * math.radians(40.0 - 12.0 * f + rng.uniform(-5.0, 5.0))
            cv.blade((x, v), ang, length, half_w, leaf_mid, leaf_edge, leaf_rib, f, min(1.0, f + 0.15),
                     teeth=0.16 if fertile else 0.12, n_teeth=10, z=0.12 + 0.1 * rng.uniform())
            if fertile and f > 0.62:
                # warty receptacles crowding the tip
                for _ in range(2):
                    ra = -side * math.radians(rng.uniform(20.0, 45.0))
                    rl = rng.uniform(0.022, 0.034)
                    e = (x + math.sin(ra) * rl, v + math.cos(ra) * rl)
                    cv.seg((x, v), e, 0.0058, 0.005, (0.46, 0.36, 0.13), (0.56, 0.45, 0.17), f, f, z=0.35, relief=0.35)
            elif fertile or i % 2 == 1:
                # an air bladder on a short stalk in the leaf axil
                ra = -side * math.radians(rng.uniform(35.0, 60.0))
                sl = rng.uniform(0.014, 0.022)
                e = (x + math.sin(ra) * sl, v + math.cos(ra) * sl)
                r = rng.uniform(0.0100, 0.0125)
                cv.seg((x, v), e, 0.0026, 0.0022, (0.38, 0.28, 0.10), (0.44, 0.33, 0.12), f, f, z=0.3)
                cv.ball((e[0] + math.sin(ra) * r * 0.8, e[1] + math.cos(ra) * r * 0.8), r,
                        (0.66, 0.53, 0.20), (0.34, 0.25, 0.08), f, z=0.4, shine=0.22)
            side = -side
    # cryptostomata: tiny dark pits all over the leaves
    pits = (rng.uniform(0.0, 1.0, cv.a.shape) < 0.004) & (cv.a > 0.9) & (cv.h < 0.45)
    pits = pits | np.roll(pits, 1, axis=0) | np.roll(pits, 1, axis=1)
    cv.rgb = np.where(pits[..., None], cv.rgb * 0.62, cv.rgb)
    cv.h = np.where(pits, cv.h - 0.05, cv.h)
    cv.fill((0.90, 1.0), (0.44, 0.33, 0.13))
    cv.save("sargassum", [(u0, 0.0, u1, 1.0) for (u0, u1) in SARGASSUM_CELLS], rough=0.48, nrm=3.0, seed=1747)


PADINA_ORIGINS = ((0.25, 0.04), (0.75, 0.04))   # the root of each fan in the atlas
PADINA_R = 0.46                                 # the fans' radius in uv
PADINA_HALF = 0.5                               # half the angle they open on the texture (rad)


def generate_padina_texture():
    """Two Padina fans: chalky tan with brown hair lines at even distances from
    the root, whiter zones between them, fine radial streaks, an orange-brown
    rolled margin, a rim split here and there."""
    R = 512
    yy, xx = np.mgrid[0:R, 0:R]
    gx, gy = xx / float(R - 1), 1.0 - yy / float(R - 1)
    n1, n2 = tile_fbm(R, 5, 4, seed=1811), tile_fbm(R, 26, 3, seed=1813)
    rgb = np.ones((R, R, 3)) * np.array([0.60, 0.50, 0.33])
    alpha, hgt, along = np.zeros((R, R)), np.zeros((R, R)), np.zeros((R, R))
    for k, (ox, oy) in enumerate(PADINA_ORIGINS):
        dx, dy = gx - ox, gy - oy
        r = np.sqrt(dx * dx + dy * dy) / PADINA_R
        th = np.arctan2(dx, dy) / PADINA_HALF                   # -1 .. 1 across the fan
        mine = np.abs(dx) < 0.25
        rim = 0.955 + 0.030 * np.sin(th * 7.0 + k * 1.7) + 0.022 * np.sin(th * 17.0 + k)
        for c, w, deep in ((-0.52, 0.035, 0.30), (0.10, 0.028, 0.22), (0.61, 0.03, 0.34)) if k == 0 else ((-0.2, 0.03, 0.34), (0.45, 0.03, 0.24)):
            rim = rim - deep * np.clip(1.0 - np.abs(th - c) / w, 0.0, 1.0) ** 0.7
        a = mine * np.clip((rim - r) * PADINA_R * R, 0.0, 1.0) * np.clip((1.0 - np.abs(th)) * 26.0 * np.maximum(r, 0.15), 0.0, 1.0)
        wob = r + 0.018 * (n1 - 0.5) + 0.006 * np.sin(th * 9.0)
        band = np.abs(((wob * 9.0) % 1.0) - 0.5) * 2.0          # 0 on a hair line
        line = np.exp(-(band / 0.20) ** 2) * np.clip((r - 0.12) / 0.2, 0.0, 1.0)
        chalk = (np.sin(wob * 9.0 * math.pi) ** 2) * np.clip((r - 0.2) / 0.3, 0.0, 1.0)
        streak = 0.5 + 0.5 * np.sin(th * 62.0 + 5.0 * n1)
        edge = np.clip(1.0 - (rim - r) / 0.05, 0.0, 1.0)
        c0 = np.array([0.44, 0.33, 0.17]) + (np.array([0.84, 0.77, 0.60]) - np.array([0.44, 0.33, 0.17])) * (0.62 * chalk[..., None])
        c0 = c0 * (0.90 + 0.10 * streak[..., None]) * (0.86 + 0.28 * n2[..., None])
        c0 = c0 + (np.array([0.24, 0.15, 0.06]) - c0) * (0.8 * line[..., None])
        c0 = c0 + (np.array([0.62, 0.40, 0.16]) - c0) * (0.8 * edge[..., None])
        c0 = c0 * np.clip(0.5 + r[..., None] * 1.4, 0.0, 1.0)   # dark towards the root
        on = a > 0.02
        rgb = np.where(on[..., None], c0, rgb)
        alpha = np.maximum(alpha, a)
        hgt = np.where(on, 0.45 + 0.25 * chalk - 0.3 * line + 0.12 * streak + 0.3 * edge, hgt)
        along = np.where(on, np.clip(r, 0.0, 1.0), along)
    ao = np.where(alpha > 0.02, 0.35 + 0.65 * along ** 0.6, 1.0)
    save_png(os.path.join(TEX_OUT, "padina_albedo.png"), np.concatenate([np.clip(rgb, 0.0, 1.0), alpha[..., None]], axis=-1))
    save_png(os.path.join(TEX_OUT, "padina_normal.png"), height_to_normal(hgt, 2.4))
    save_png(os.path.join(TEX_OUT, "padina_rough_ao.png"), np.stack([np.full((R, R), 0.72), ao, np.zeros((R, R))], axis=-1))
    print("  baked PBR set: padina (RGBA)")


def generate_codium_texture():
    """Codium: dark green velvet, packed with tiny round utricles."""
    R = 256
    n1, n2 = tile_fbm(R, 4, 3, seed=1821), tile_fbm(R, 40, 2, seed=1823)
    f1, _e = tile_worley(R, 34, seed=1827)
    dot = np.clip(1.0 - f1 * 1.15, 0.0, 1.0)
    alb = (np.array([0.235, 0.285, 0.15])[None, None, :] * (1.0 - dot[..., None]) + np.array([0.33, 0.39, 0.21])[None, None, :] * dot[..., None])
    alb = alb * (0.80 + 0.36 * n1[..., None]) * (0.88 + 0.24 * n2[..., None])
    save_pbr_set("codium", alb, 0.6 * dot + 0.3 * n2, 0.82 + 0.10 * (1.0 - dot), 0.84 + 0.16 * dot, nrm_strength=1.3)


EISENIA_BLADE_U = 0.86          # the blades span u 0 .. 0.86, margin to margin, base at v 0
EISENIA_STIPE = (0.885, 0.99)   # the stipe and holdfast strip


def generate_eisenia_texture():
    """Eisenia galapagensis blades: dark at the base, golden brown further out,
    corrugated across and blistered, small dark teeth along the margins, a few
    pale epiphyte specks low down; and a smooth, striated stipe strip."""
    R = TEX_RES
    y, x = np.mgrid[0:R, 0:R]
    u = x / float(R - 1)
    v = 1.0 - y / float(R - 1)
    a = np.clip(u / EISENIA_BLADE_U, 0.0, 1.0)
    n1 = tile_fbm(R, 6, 4, seed=1801)
    n2 = tile_fbm(R, 24, 3, seed=1802)
    f1, _e = tile_worley(R, 16, seed=1803)
    fs, _e2 = tile_worley(R, 64, seed=1804)
    blister = np.clip(1.0 - f1 * 1.15, 0.0, 1.0) ** 1.6
    wrinkle = np.sin((v * 13.0 + 1.4 * (a - 0.5) ** 2 + 0.25 * n1) * math.tau) * 0.5 + 0.5
    edge = np.minimum(a, 1.0 - a)
    tooth = np.exp(-((((v * 30.0) % 1.0) - 0.5) / 0.16) ** 2) * (edge < 0.045)
    flat = np.clip(edge * 8.0, 0.0, 1.0)
    h_blade = 0.42 * wrinkle * (0.35 + 0.65 * flat) + 0.34 * blister * flat + 0.14 * n2 + 0.3 * tooth
    g1 = np.clip(v / 0.25, 0.0, 1.0)[..., None]
    g2 = np.clip((v - 0.25) / 0.75, 0.0, 1.0)[..., None]
    base_c, mid_c, tip_c = np.array([0.20, 0.13, 0.05]), np.array([0.40, 0.29, 0.11]), np.array([0.48, 0.39, 0.17])
    alb = base_c + (mid_c - base_c) * g1
    alb = alb + (tip_c - alb) * g2
    alb = alb * (0.84 + 0.2 * wrinkle[..., None]) * (0.9 + 0.2 * n1[..., None]) * (1.0 - 0.4 * tooth[..., None])
    specks = ((fs < 0.16) & (n1 > 0.68) & (v < 0.45)).astype(np.float32)
    alb = alb + (np.array([0.70, 0.68, 0.60]) - alb) * (specks * 0.65)[..., None]
    alb = alb * (1.0 - 0.3 * np.clip((v - 0.93) / 0.07, 0.0, 1.0))[..., None]   # worn tips
    rough = 0.34 + 0.16 * (1.0 - wrinkle) + 0.2 * specks
    ao = 0.6 + 0.4 * (0.6 * wrinkle + 0.4 * (1.0 - blister * 0.5))
    stripe = u >= EISENIA_STIPE[0] - 0.01
    stri = np.sin(u * R * 0.9) * 0.5 + 0.5
    st_alb = np.array([0.34, 0.24, 0.10]) * (0.9 + 0.12 * stri[..., None]) * (0.9 + 0.2 * n2[..., None])
    alb = np.where(stripe[..., None], st_alb, alb)
    h = np.where(stripe, 0.3 * stri + 0.2 * n2, h_blade)
    rough = np.where(stripe, 0.5, rough)
    ao = np.where(stripe, 0.85, ao)
    save_pbr_set("eisenia", np.clip(alb, 0.0, 1.0), h, rough, ao, nrm_strength=4.0)


def save_pbr_set(name, albedo, height, rough, ao, nrm_strength=5.0, em_mask=None):
    nrm = height_to_normal(height, nrm_strength)
    if em_mask is None:
        em_mask = np.zeros_like(rough)
    rao = np.stack([np.clip(rough, 0.05, 1.0), np.clip(ao, 0.0, 1.0), np.clip(em_mask, 0.0, 1.0)], axis=-1)
    save_png(os.path.join(TEX_OUT, f"{name}_albedo.png"), albedo)
    save_png(os.path.join(TEX_OUT, f"{name}_normal.png"), nrm)
    save_png(os.path.join(TEX_OUT, f"{name}_rough_ao.png"), rao)
    print(f"  baked PBR set: {name}")


def generate_textures():
    R = TEX_RES
    y, x = np.mgrid[0:R, 0:R]
    u = x / float(R)
    v = y / float(R)

    # 1. SPONGE (chunky bumpy pitted porous sea sponge: warped fibrous walls + irregular craters)
    ns1 = tile_fbm(R, 6, 4, seed=319)
    ns2 = tile_fbm(R, 14, 4, seed=329)
    ns3 = tile_fbm(R, 32, 3, seed=337)
    f1s, edges_s = tile_worley(R, 14, seed=307)
    f1s2, edges_s2 = tile_worley(R, 28, seed=313)
    # organic bumpy sponge ridges + irregular elongated pore crevices (never uniform round dots!)
    lumps = np.clip(1.0 - f1s * 0.92 + (ns1 - 0.5) * 0.42, 0.0, 1.0)
    web1 = np.clip(edges_s * 2.3 + (ns2 - 0.5) * 0.35, 0.0, 1.0)
    web2 = np.clip(edges_s2 * 2.5, 0.0, 1.0)
    pore_crev = np.clip((edges_s2 + (ns2 - 0.5) * 0.35 - 0.05) / 0.24, 0.0, 1.0)
    h_sp = (0.42 * lumps + 0.26 * ns1 + 0.20 * web1 + 0.12 * ns3) * (0.50 + 0.50 * pore_crev)
    ao_sp = np.clip((0.30 + 0.70 * pore_crev) * (0.55 + 0.45 * lumps) * (0.76 + 0.24 * web2), 0.14, 1.0)
    lum_sp = (0.52 + 0.42 * lumps + 0.18 * ns2) * (0.56 + 0.44 * pore_crev) * (0.86 + 0.16 * web2)
    alb_sp = np.stack([lum_sp * 1.04, lum_sp * 0.96, lum_sp * 0.85], axis=-1)
    rough_sp = 0.76 + 0.22 * (1.0 - pore_crev) - 0.12 * lumps
    save_pbr_set("sponge", alb_sp, h_sp, rough_sp, ao_sp, nrm_strength=11.0)

    # 2. GORGONIAN (granular polyp calyces along a horny axis: the Diadema urchins' spines)
    f1g, _ = tile_worley(R, 36, seed=401)
    ng = tile_fbm(R, 10, 4, seed=409)
    polyp_dots = np.clip(1.0 - f1g * 1.65, 0.0, 1.0)
    bark = np.sin((u * 24.0 + ng * 2.5) * math.tau) * 0.5 + 0.5
    h_gorg = bark * 0.30 + polyp_dots * 0.55 + ng * 0.20
    ao_gorg = np.clip(0.55 + 0.30 * polyp_dots + 0.15 * bark, 0.3, 1.0)
    alb_gorg = np.stack([
        0.84 + 0.16 * polyp_dots - 0.12 * (1.0 - ng),
        0.76 + 0.20 * polyp_dots - 0.14 * (1.0 - ng),
        0.72 + 0.18 * polyp_dots - 0.12 * (1.0 - ng),
    ], axis=-1)
    rough_gorg = 0.68 + 0.24 * (1.0 - polyp_dots)
    save_pbr_set("gorgonian", alb_gorg, h_gorg, rough_gorg, ao_gorg, nrm_strength=7.0)

    # 4. ANEMONE (fleshy striated radial skin with subtle rings & glossy tentacles)
    na = tile_fbm(R, 8, 3, seed=607)
    stripes = np.sin((v * 28.0 + na * 1.5) * math.tau) * 0.5 + 0.5
    rings = np.sin((u * 12.0 + na * 0.8) * math.tau) * 0.5 + 0.5
    h_an = stripes * 0.45 + rings * 0.25 + na * 0.30
    ao_an = np.clip(0.55 + 0.30 * stripes + 0.15 * rings, 0.35, 1.0)
    alb_an = np.stack([
        0.78 + 0.20 * stripes,
        0.74 + 0.18 * rings,
        0.74 + 0.18 * stripes,
    ], axis=-1) * (0.88 + 0.20 * na[..., None])
    rough_an = 0.36 + 0.22 * (1.0 - stripes)   # wet fleshy tissue
    save_pbr_set("anemone", alb_an, h_an, rough_an, ao_an, nrm_strength=4.5)

    # 5. CORAL_PAVONA (Galápagos Pavona clavus / Porites lumpy ochre boulder coral crust)
    f1pv, _ = tile_worley(R, 12, seed=901)
    f1pv2, _ = tile_worley(R, 44, seed=907)
    npv1 = tile_fbm(R, 6, 4, seed=911)
    npv2 = tile_fbm(R, 22, 4, seed=919)
    lobe_pv = np.clip(1.0 - f1pv * 0.95, 0.0, 1.0)
    micro_polyp = np.clip(1.0 - f1pv2 * 1.35, 0.0, 1.0)
    h_pv = np.clip(0.45 * lobe_pv + 0.25 * npv1 + 0.16 * npv2 + 0.14 * micro_polyp, 0.0, 1.0)
    ao_pv = np.clip(0.30 + 0.50 * lobe_pv + 0.20 * npv1, 0.22, 1.0)
    crev_pv = np.array([0.48, 0.40, 0.32])
    crest_pv = np.array([0.98, 0.92, 0.82])
    alb_pv = crev_pv[None, None, :] * (1.0 - lobe_pv[..., None]) + crest_pv[None, None, :] * lobe_pv[..., None]
    # pale calcified speckling along convex coral knobs (authentic Photo 5 detail!)
    speck = np.clip((micro_polyp * lobe_pv - 0.45) / 0.35, 0.0, 1.0)[..., None]
    alb_pv = alb_pv * (1.0 - 0.32 * speck) + np.array([1.0, 0.97, 0.90])[None, None, :] * (0.32 * speck)
    alb_pv *= (0.86 + 0.26 * npv2[..., None])
    rough_pv = 0.62 + 0.26 * (1.0 - lobe_pv) - 0.08 * micro_polyp
    save_pbr_set("coral_pavona", alb_pv, h_pv, rough_pv, ao_pv, nrm_strength=9.5)


# ------------------------------------------------------------------------------
# Texture sets of the shells and the sea lettuce. Rows of the arrays are the
# Godot UV.v (the glTF export flips Blender's V); the models pick their rows.
# ------------------------------------------------------------------------------
def _uv_grid(res):
    y, x = np.mgrid[0:res, 0:res]
    return x / float(res), y / float(res)


def _bands(v, masks_values):
    """Picks per texture row: [(v0, v1, array), ...] -> one array."""
    out = np.zeros_like(v)
    for v0, v1, arr in masks_values:
        out = np.where((v >= v0) & (v < v1), arr, out)
    return out


def generate_spondylus_texture():
    """Thorny oyster atlas (grey: the vertex colours carry the hue).
    v < 0.44 outer shell (u around, v umbo -> margin): concentric growth
    lamellae and fine radial threads; 0.44..0.5 smooth porcelain (inside,
    margin, spines); v >= 0.5 mantle (u along the gape, v across it): fringed
    lips at 0.65 and 0.85 with a row of tiny eyes on each outer edge (the
    blue channel of rough_ao marks the eyes for a faint glint)."""
    R = TEX_RES
    u, v = _uv_grid(R)
    n1 = tile_fbm(R, 8, 4, seed=1201)
    n2 = tile_fbm(R, 32, 3, seed=1207)
    growth = np.power(np.sin((v * 34.0 + n1 * 3.0 + n2 * 0.6) * math.tau) * 0.5 + 0.5, 3.0) * (0.45 + 0.55 * n1)
    f_lump, _e = tile_worley(R, 18, seed=1219)
    lump = np.clip(1.0 - f_lump, 0.0, 1.0)
    threads = np.sin((u * 48.0 + n1 * 0.6) * math.tau) * 0.5 + 0.5
    f1, _edge = tile_worley(R, 40, seed=1213)
    tent = np.sin((u * 64.0 + n1 * 0.8) * math.tau) * 0.5 + 0.5
    lip = np.exp(-((v - 0.65) / 0.06) ** 2) + np.exp(-((v - 0.85) / 0.06) ** 2)
    papil = np.clip(1.0 - f1 * 1.8, 0.0, 1.0)
    eyes = np.zeros_like(u)
    cell_u = (u * 22.0) % 1.0 - 0.5
    for vc in (0.61, 0.89):
        d = np.sqrt((cell_u / 0.16) ** 2 + ((v - vc) / 0.011) ** 2)
        eyes += np.power(np.clip(1.0 - d, 0.0, 1.0), 1.5)
    h = _bands(v, [(0.0, 0.44, 0.30 * growth + 0.15 * threads + 0.30 * n2 + 0.35 * lump),
                   (0.44, 0.5, 0.5 + 0.08 * n2),
                   (0.5, 1.01, 0.35 * tent * lip + 0.35 * papil + 0.30 * n2 + 0.3 * eyes)])
    g = _bands(v, [(0.0, 0.44, 0.74 + 0.10 * growth + 0.22 * (n2 - 0.5) + 0.10 * lump),
                   (0.44, 0.5, 0.96 + 0.04 * (n2 - 0.5)),
                   (0.5, 1.01, 0.78 + 0.18 * tent * lip + 0.08 * papil + 0.25 * eyes)])
    rough = _bands(v, [(0.0, 0.44, 0.78 - 0.18 * growth), (0.44, 0.5, 0.34 + 0.06 * n2),
                       (0.5, 1.01, 0.36 + 0.12 * (1.0 - tent))])
    ao = _bands(v, [(0.0, 0.44, 0.70 + 0.30 * growth), (0.44, 0.5, np.ones_like(u)),
                    (0.5, 1.01, 0.62 + 0.38 * np.clip(lip, 0.0, 1.0))])
    em = np.clip(eyes, 0.0, 1.0) * (v >= 0.5)
    save_pbr_set("spondylus", np.stack([g, g, g], axis=-1), h, rough, ao, nrm_strength=6.0, em_mask=em)


def generate_pearl_oyster_texture():
    """Pearl oyster atlas, coloured. v < 0.5 outside (u around, v umbo ->
    margin): dark olive-brown with pale radial rays and flaky concentric
    lamellae. v >= 0.5 inside: nacre (silver with pink, green and blue sheen)
    up to 0.90, then the dark non-nacreous margin. Blue of rough_ao = nacre."""
    R = TEX_RES
    u, v = _uv_grid(R)
    n1 = tile_fbm(R, 6, 4, seed=1301)
    n2 = tile_fbm(R, 24, 3, seed=1307)
    n3 = tile_fbm(R, 4, 3, seed=1311)
    ray = np.clip(((np.sin((u * 10.0 + n1 * 0.9) * math.tau) * 0.5 + 0.5) - 0.55) * 3.0, 0.0, 1.0) * (0.55 + 0.45 * n2)
    lam = (v * 22.0 + n1 * 0.8 + n2 * 0.25) % 1.0
    lam_edge = np.power(lam, 6.0)
    dark, olive, pale = np.array([0.20, 0.16, 0.11]), np.array([0.27, 0.23, 0.15]), np.array([0.44, 0.38, 0.28])
    alb_o = dark * (1.0 - n2[..., None]) + olive * n2[..., None]
    alb_o = alb_o * (1.0 - ray[..., None] * 0.45) + pale * (ray[..., None] * 0.45)
    alb_o = alb_o * (0.8 + 0.35 * lam_edge)[..., None]
    hue = (n3 * 3.0 + n1 * 1.5 + v * 2.0) * math.tau
    w1, w2, w3 = (np.sin(hue) * 0.5 + 0.5), (np.sin(hue + 2.1) * 0.5 + 0.5), (np.sin(hue + 4.2) * 0.5 + 0.5)
    irid = (np.array([0.96, 0.80, 0.88]) * w1[..., None] + np.array([0.76, 0.94, 0.86]) * w2[..., None]
            + np.array([0.78, 0.86, 0.99]) * w3[..., None]) / (w1 + w2 + w3)[..., None]
    rings = np.sin((v * 60.0 + n1) * math.tau) * 0.5 + 0.5
    alb_n = (np.array([0.90, 0.91, 0.93]) * 0.45 + irid * 0.55) * (0.94 + 0.06 * rings)[..., None]
    border = np.clip((v - 0.90) / 0.04, 0.0, 1.0)
    alb_n = alb_n * (1.0 - border[..., None]) + np.array([0.10, 0.11, 0.08]) * border[..., None]
    inside = (v >= 0.5)
    alb = np.where(inside[..., None], alb_n, alb_o)
    h = np.where(inside, 0.5 + 0.06 * rings + 0.04 * n2 + 0.2 * border * n2, 0.55 * lam + 0.25 * ray + 0.20 * n2)
    rough = np.where(inside, 0.14 + 0.06 * n2 + 0.45 * border, 0.80 - 0.10 * lam_edge)
    ao = np.where(inside, np.ones_like(u), 0.65 + 0.35 * lam)
    em = np.where(inside, (0.55 + 0.45 * w1 * w2) * (1.0 - border), 0.0)
    save_pbr_set("pearl_oyster", alb, h, rough, ao, nrm_strength=5.0, em_mask=em)


ULVA_REACH = 0.47           # radius of a blade, in widths of its cell


def _ulva_blade(k):
    """The eight blades of sea lettuce of the sheet (cells of 1/2 x 1/4, the foot in the
    middle below): half the angle it opens, and its outline without the ragged rim."""
    rng = np.random.default_rng(14100 + k * 17)
    half = rng.uniform(1.30, 1.50)
    a, b, c = rng.uniform(0.0, math.tau, 3)
    w3, w5, w8 = rng.uniform(0.05, 0.11), rng.uniform(0.04, 0.08), rng.uniform(0.015, 0.035)
    narrow, tilt = rng.uniform(0.55, 0.85), rng.uniform(-0.10, 0.10)

    def outline(th):
        x = th / half
        o = (1.0 - (1.0 - narrow) * np.abs(x) ** 1.7) * (1.0 + tilt * x)
        o = o * (1.0 + w3 * np.sin(3.1 * th + a) + w5 * np.sin(5.3 * th + b) + w8 * np.sin(8.7 * th + c))
        return np.minimum(o / 1.12, 1.0)
    return half, outline


def generate_ulva_texture():
    """Sea lettuce (Ulva), eight blades laid flat: a smooth film two cells thick, olive green
    and darker toward the foot, paler where it is thin; a rim torn into notches and little
    points, a cleft or two, and the holes snails leave in it."""
    R = 1024
    yy, xx = np.mgrid[0:R, 0:R]
    gx, gy = (xx + 0.5) / R, 1.0 - (yy + 0.5) / R
    cloud, fine, soft = tile_fbm(R, 7, 4, seed=1401), tile_fbm(R, 48, 3, seed=1409), tile_fbm(R, 3, 3, seed=1417)
    deep, mid, thin, rim_c = (np.array(c) / 255.0 for c in ((58, 88, 28), (98, 128, 48), (140, 158, 78), (172, 182, 116)))
    rgb = np.ones((R, R, 3)) * mid
    alpha, hgt = np.zeros((R, R)), np.full((R, R), 0.5)
    for k in range(8):
        rng = np.random.default_rng(14500 + k * 31)
        half, outline = _ulva_blade(k)
        cx, cy = (k % 2 + 0.5) / 2.0, (k // 2 + 0.03) / 4.0
        px = 2.0 * (gx - cx) / ULVA_REACH                # 1 = as far as a blade reaches
        py = 2.0 * (gy - cy) / ULVA_REACH
        mine = (np.abs(gx - cx) < 0.25) & (gy >= k // 2 / 4.0) & (gy < (k // 2 + 1) / 4.0)
        r, th = np.hypot(px, py), np.arctan2(px, py)

        def wave(f, seed):                                # a noise along the rim
            q = np.random.default_rng(seed).uniform(0.0, 1.0, 512)
            t = (th + 2.0) * f
            i = np.floor(t).astype(int)
            u = t - i
            u = u * u * (3.0 - 2.0 * u)
            return q[i % 512] * (1.0 - u) + q[(i + 1) % 512] * u

        rim = outline(np.clip(th, -half, half))
        rim = rim - 0.034 * wave(9.0, 71 + k) - 0.014 * wave(26.0, 171 + k) - 0.007 * wave(70.0, 271 + k)
        rim = rim - 0.075 * np.clip((wave(15.0, 371 + k) - 0.74) / 0.26, 0.0, 1.0) ** 1.4          # a bite here and there
        inside = rim - r
        for _ in range(int(rng.integers(1, 3))):         # clefts, from the rim inward
            c, r0, w = rng.uniform(-0.8, 0.8) * half, rng.uniform(0.50, 0.78), rng.uniform(0.05, 0.13)
            off = np.abs(th - c - 0.10 * np.sin(r * 9.0 + k)) * r
            inside = np.minimum(inside, np.where(r > r0, off - w * (r - r0), 1.0))
        inside = np.minimum(inside, (half - np.abs(th) + 0.05 * (wave(3.0, 471 + k) - 0.5)) * np.maximum(r, 0.05))
        for _ in range(int(rng.integers(5, 10))):        # holes
            c, r0 = rng.uniform(-0.85, 0.85) * half, rng.uniform(0.32, 0.86)
            rad = 0.008 + 0.020 * rng.uniform() ** 2.5
            d = np.hypot((px - r0 * np.sin(c)) * rng.uniform(0.7, 1.3), py - r0 * np.cos(c)) * (0.85 + 0.3 * cloud)
            inside = np.minimum(inside, d - rad)
        n = ULVA_REACH * R / 2.0                          # texels to a radius
        cut = mine * np.clip(inside * n + 0.5, 0.0, 1.0)
        fold = tile_value_noise(256, 16, 1500 + k)[(np.clip(r, 0, 1) * 40).astype(int) % 256, ((th + 2.0) * 60).astype(int) % 256]
        fold = 0.5 + 0.5 * np.sin(th * 23.0 + 5.0 * soft + 2.0 * fold) * np.clip(r * 1.6, 0.0, 1.0)
        c0 = deep + (mid - deep) * np.clip((r - 0.04) / 0.42, 0.0, 1.0)[..., None]
        c0 = c0 + (thin - c0) * (0.70 * np.clip((r - 0.28) / 0.6, 0.0, 1.0) * np.clip((cloud - 0.30) * 2.0, 0.0, 1.0))[..., None]
        c0 = c0 * (0.98 + 0.05 * (fold - 0.5) + 0.16 * (fine - 0.5) + 0.22 * (soft - 0.5))[..., None]
        c0 = c0 + (rim_c - c0) * (0.55 * np.exp(-np.maximum(inside, 0.0) * n / 2.2) * np.clip(r * 2.0, 0.0, 1.0))[..., None]
        near = mine & (inside * n > -6.0)
        rgb = np.where(near[..., None], c0, rgb)
        alpha = np.maximum(alpha, cut)
        frill = np.sin(th * 31.0 + 3.0 * np.sin(th * 4.0 + k) + 4.0 * cloud) * np.clip((r / np.maximum(rim, 0.1) - 0.45) / 0.55, 0.0, 1.0) ** 1.6
        hgt = np.where(near, 0.10 * fold + 0.60 * cloud + 0.10 * fine + 0.30 * frill, hgt)
    save_png(os.path.join(TEX_OUT, "ulva_albedo.png"), np.concatenate([np.clip(rgb, 0.0, 1.0), alpha[..., None]], axis=-1))
    save_png(os.path.join(TEX_OUT, "ulva_normal.png"), height_to_normal(hgt, 5.0))
    print("  baked PBR set: ulva (RGBA)")



# ------------------------------------------------------------------------------
# Skins of the Galápagos stony corals: Porites lobata and Pocillopora
# ------------------------------------------------------------------------------
def generate_porites_texture():
    """Porites lobata skin (a tile spans about 45 cm of the colony): a fine
    mesh of corallite cups over soft lumps, pale parrotfish bite scars in
    pairs and a few Christmas tree worms (Spirobranchus), two spiral crowns
    each, set into the coral."""
    R = TEX_RES
    u, v = _uv_grid(R)
    f1, edge = tile_worley(R, 60, seed=1501)
    lump = tile_fbm(R, 4, 4, seed=1503)
    fine = tile_fbm(R, 20, 3, seed=1507)
    cup = np.clip(f1 / 0.5, 0.0, 1.0) ** 0.7          # 0 in a cup .. 1 on its wall
    crest = np.clip(1.0 - edge * 5.0, 0.0, 1.0)       # the walls between cups
    h = 0.42 * cup + 0.22 * crest + 0.30 * lump + 0.06 * fine
    alb = (np.array([0.84, 0.75, 0.6])[None, None, :] * (0.6 + 0.4 * cup[..., None])
           * (0.84 + 0.24 * lump[..., None]))
    rough = 0.80 - 0.10 * crest
    ao = 0.55 + 0.45 * cup
    rng = np.random.default_rng(1511)
    # bite scars: two short parallel scrapes with the white skeleton showing
    for _ in range(9):
        cx, cy = rng.uniform(0.08, 0.92, 2)
        ang = rng.uniform(0.0, math.pi)
        dx, dy = math.cos(ang), math.sin(ang)
        half = rng.uniform(0.018, 0.03)
        for side in (-1.0, 1.0):
            ox, oy = -dy * 0.006 * side, dx * 0.006 * side
            m, _t = _draw_capsule_field(u, v, cx + ox - dx * half, cy + oy - dy * half,
                                        cx + ox + dx * half, cy + oy + dy * half, 0.0045, 0.0035)
            m = np.clip(m * 2.0, 0.0, 1.0)
            alb = alb * (1.0 - m[..., None]) + np.array([0.97, 0.95, 0.90])[None, None, :] * m[..., None]
            h = h - 0.25 * m
            rough = rough - 0.15 * m
    # Christmas tree worms: a pair of spiral crowns of one bright colour
    worm_cols = [(0.86, 0.22, 0.14), (0.96, 0.55, 0.12), (0.95, 0.86, 0.30), (0.25, 0.48, 0.90), (0.95, 0.95, 0.92)]
    for _ in range(5):
        cx, cy = rng.uniform(0.08, 0.92, 2)
        wc = np.array(worm_cols[int(rng.integers(len(worm_cols)))])
        ang = rng.uniform(0.0, math.tau)
        for side in (-1.0, 1.0):
            px, py = cx + math.cos(ang) * 0.013 * side, cy + math.sin(ang) * 0.013 * side
            ddx, ddy = u - px, v - py
            r = np.sqrt(ddx * ddx + ddy * ddy) / 0.012
            disc = np.clip((1.0 - r) * 5.0, 0.0, 1.0)
            spiral = 0.6 + 0.4 * np.sin(np.arctan2(ddy, ddx) * 2.0 * side + r * 14.0)
            alb = alb * (1.0 - disc[..., None]) + wc[None, None, :] * (0.55 + 0.45 * spiral[..., None]) * disc[..., None]
            h = h + 0.35 * disc * spiral
            ao = np.maximum(ao, disc)
    save_pbr_set("coral_porites", alb, h, rough, ao, nrm_strength=11.0)


def generate_pavona_plate_texture():
    """Laminar Pavona skin. UV.x runs out from the plate's root (0) to its
    growing rim (1), UV.y along the arc in metres: wavy concentric ridges
    (collines), rows of small star corallites in the valleys between them,
    mottling, and the pale growing rim."""
    R = TEX_RES
    u, v = _uv_grid(R)
    n1 = tile_fbm(R, 4, 4, seed=1701)
    n2 = tile_fbm(R, 16, 3, seed=1703)
    f1, _e = tile_worley(R, 40, seed=1707)
    ridge = np.sin((u * 7.0 + (n1 - 0.5) * 2.0 + (n2 - 0.5) * 0.6) * math.tau) * 0.5 + 0.5
    ridge = ridge ** 1.8                                   # sharp crests, broad valleys
    star = np.clip(1.0 - f1 / 0.34, 0.0, 1.0) * (1.0 - ridge)
    rim = np.clip((u - 0.84) / 0.16, 0.0, 1.0)
    h = 0.55 * ridge - 0.25 * star + 0.2 * n2
    alb = (np.array([0.80, 0.70, 0.56])[None, None, :] * (0.86 + 0.14 * ridge[..., None])
           * (1.0 - 0.2 * star[..., None]) * (0.78 + 0.34 * n1[..., None]))
    alb = alb * (1.0 - 0.5 * rim[..., None]) + np.array([0.96, 0.92, 0.84])[None, None, :] * (0.5 * rim[..., None])
    rough = 0.74 - 0.1 * ridge
    ao = np.clip(0.78 + 0.22 * ridge - 0.15 * star, 0.25, 1.0)
    save_pbr_set("coral_pavona_plate", alb, h, rough, ao, nrm_strength=5.0)


def generate_pocillopora_texture():
    """Pocillopora branch skin: the rounded verrucae (warts) that stud its
    branches, tiny corallite pits all over, darker grooves between."""
    R = TEX_RES
    f1, _e1 = tile_worley(R, 16, seed=1601)
    f2, _e2 = tile_worley(R, 64, seed=1607)
    n1 = tile_fbm(R, 6, 4, seed=1611)
    n2 = tile_fbm(R, 24, 3, seed=1613)
    wart = np.clip(1.0 - (f1 / 0.58) ** 2, 0.0, 1.0) ** 0.55
    pit = np.clip(1.0 - f2 / 0.3, 0.0, 1.0)
    h = 0.7 * wart + 0.18 * n1 - 0.16 * pit + 0.05 * n2
    alb = (np.array([0.86, 0.78, 0.66])[None, None, :] * (0.7 + 0.32 * wart[..., None])
           * (1.0 - 0.18 * pit[..., None]) * (0.92 + 0.14 * n1[..., None]))
    rough = 0.72 + 0.12 * (1.0 - wart)
    ao = np.clip(0.4 + 0.6 * wart - 0.15 * pit, 0.2, 1.0)
    save_pbr_set("coral_pocillopora", alb, h, rough, ao, nrm_strength=9.0)


# ------------------------------------------------------------------------------
# Skins of the sea fans, sun corals and black coral. The Pacifigorgia atlas
# holds two fans drawn branch by branch (a broad one below, a tall one above)
# and a solid strip for the stems; the black coral atlas three pinnate sprigs
# and two stem strips.
# ------------------------------------------------------------------------------
FAN_RES = 1024
FAN_SCALE = 0.46                               # atlas uv per fan unit: fan x -1 .. 1 spans u 0 .. 0.92
FAN_ORIGINS = ((0.46, 0.012), (0.46, 0.512))   # the base of the broad and of the tall fan
FAN_TOP = 0.07                                 # fan units up the trunk where it forks into the primaries
FAN_SPAN = (1.2, 0.86)                         # half the angle the primaries of each fan spread over
FAN_STEM = (0.94, 0.995)                       # solid strip: trunks and the round main branches


def _fan_rim(kind, th):
    """Distance from a fan's base to its rim along the heading th (radians
    from straight up), in fan units: a gently lobed ellipse, broad (kind 0)
    or tall (kind 1)."""
    a, b = (0.96, 0.84) if kind == 0 else (0.64, 0.95)
    r = 1.0 / math.sqrt((math.sin(th) / a) ** 2 + (math.cos(th) / b) ** 2)
    return r * (1.0 + 0.035 * math.sin(5.0 * th + 1.3 + kind) + 0.02 * math.sin(9.0 * th - 0.4 * kind))


def _fan_tree(kind):
    """The branching of a Pacifigorgia fan in fan units (x across, y up, its
    base at the origin): a few primaries spreading from the top of a short
    trunk, each forking again and again; every branch owns a share of the rim
    (an arc of headings seen from the trunk) and grows towards its middle,
    halving the share at each fork, so the branches fill the fan evenly out
    to the margin. Returns the segments (a, b, r0, r1, level), level 0 the
    primaries."""
    rng = np.random.default_rng(1901 + kind * 7)
    span = FAN_SPAN[kind]
    n_p = 3 if kind == 0 else 2
    segs = []

    def room(p, th):
        dx, dy = math.sin(th), math.cos(th)
        s = 0.0
        while s < 2.0:
            x, y = p[0] + dx * (s + 0.01), p[1] + dy * (s + 0.01)
            if y < 0.0 or math.hypot(x, y) > _fan_rim(kind, math.atan2(x, y)):
                break
            s += 0.01
        return s

    def grow(p, lo, hi, r, level, left):
        mid = (lo + hi) * 0.5 + rng.uniform(-0.08, 0.08) * (hi - lo)
        reach = room((0.0, FAN_TOP), mid)
        aim = (math.sin(mid) * reach, FAN_TOP + math.cos(mid) * reach)
        dx, dy = aim[0] - p[0], aim[1] - p[1]
        dist = math.hypot(dx, dy)
        seg = max(0.012, dist - 0.015 if left == 0 else dist / (left + 1.15) * rng.uniform(0.85, 1.1))
        q = (p[0] + dx / dist * seg, p[1] + dy / dist * seg)
        segs.append((p, q, r, r * 0.86, level))
        if left == 0:
            return
        split = (lo + hi) * 0.5 + rng.uniform(-0.06, 0.06) * (hi - lo)
        grow(q, lo, split, r * 0.7, level + 1, left - 1)
        grow(q, split, hi, r * 0.7, level + 1, left - 1)

    for i in range(n_p):
        grow((0.0, FAN_TOP), -span + 2.0 * span * i / n_p, -span + 2.0 * span * (i + 1) / n_p, 0.02, 0, 5)

    # lateral branchlets into the room the forks leave open between sister
    # branches: from the nearest branch to the open spot, then on out to the rim
    a = np.array([s[0] for s in segs])
    b = np.array([s[1] for s in segs])
    for _ in range(1500):
        x, y = rng.uniform(-1.0, 1.0), rng.uniform(0.1, 1.0)
        th = math.atan2(x, y - FAN_TOP)
        if abs(th) > span or math.hypot(x, y) > _fan_rim(kind, math.atan2(x, y)) - 0.03:
            continue
        ab = b - a
        t = np.clip(((np.array([x, y]) - a) * ab).sum(1) / np.maximum((ab * ab).sum(1), 1e-9), 0.0, 1.0)
        near = a + ab * t[:, None]
        dist = np.hypot(near[:, 0] - x, near[:, 1] - y)
        j = int(np.argmin(dist))
        if dist[j] < 0.032:
            continue
        r = min(0.0034, segs[j][2] * 0.6)
        level = max(2, segs[j][4] + 1)
        new = [(tuple(near[j]), (x, y), r, r * 0.92, level)]
        reach = room((x, y), th) - 0.015
        if reach > 0.02:
            new.append(((x, y), (x + math.sin(th) * reach, y + math.cos(th) * reach), r * 0.92, r * 0.8, level))
        segs.extend(new)
        a = np.vstack([a, [s[0] for s in new]])
        b = np.vstack([b, [s[1] for s in new]])
    return segs


def _fan_links(segs, rng, n):
    """The cross-links that knit a fan's branches into a lace: at random
    distances from the top of the trunk, a chord between two branches lying
    side by side there, its ends slid a little along them so the meshes
    come out irregular."""
    keep = [s for s in segs if s[4] >= 1]
    a = np.array([s[0] for s in keep])
    d = np.array([s[1] for s in keep]) - a
    e = a - np.array([0.0, FAN_TOP])
    qa = (d * d).sum(1)
    qb = 2.0 * (e * d).sum(1)
    qc = (e * e).sum(1)
    links = []
    for _ in range(n):
        rho = math.sqrt(rng.uniform(0.01, 1.0))      # evenly over the fan's area
        disc = qb * qb - 4.0 * qa * (qc - rho * rho)
        ok = disc >= 0.0
        sq = np.sqrt(np.where(ok, disc, 0.0))
        idx, ts = [], []
        for t in ((-qb - sq) / (2.0 * qa), (-qb + sq) / (2.0 * qa)):
            m = np.nonzero(ok & (t >= 0.0) & (t <= 1.0))[0]
            idx.append(m)
            ts.append(t[m])
        idx, ts = np.concatenate(idx), np.concatenate(ts)
        if len(idx) < 2:
            continue
        p = a[idx] + d[idx] * ts[:, None]
        order = np.argsort(np.arctan2(p[:, 0], p[:, 1] - FAN_TOP))
        i = int(rng.integers(len(order) - 1))
        ends = []
        for j in (order[i], order[i + 1]):
            seg_len = math.sqrt(qa[idx[j]])
            t = min(1.0, max(0.0, ts[j] + rng.uniform(-0.018, 0.018) / seg_len))
            ends.append(tuple(a[idx[j]] + d[idx[j]] * t))
        gap = math.hypot(ends[1][0] - ends[0][0], ends[1][1] - ends[0][1])
        if 0.006 < gap < 0.09:
            links.append((ends[0], ends[1]))
    return links


def generate_pacifigorgia_texture():
    """Pacifigorgia, the sea fans of the Galápagos walls: two fans drawn
    branch by branch (_fan_tree), knitted into a lace by cross-links and
    flecked with polyps, pale so that the material sets their colour; and a
    solid strip for the trunks and the round main branches."""
    cv = _AlgaeCanvas(FAN_RES)
    rng = np.random.default_rng(1931)
    for kind, (ox, oy) in enumerate(FAN_ORIGINS):
        def uv(p):
            return (ox + p[0] * FAN_SCALE, oy + p[1] * FAN_SCALE)

        def t_of(p):
            return 0.45 + 0.55 * min(1.0, math.hypot(p[0], p[1]))

        segs = _fan_tree(kind)
        r_link = 0.0024 * FAN_SCALE
        for a, b in _fan_links(segs, rng, 2400 if kind == 0 else 1700):
            cv.seg(uv(a), uv(b), r_link, r_link, (0.86, 0.82, 0.78), (0.86, 0.82, 0.78), t_of(a), t_of(b), z=0.2, relief=0.3)
        cv.seg(uv((0.0, -0.03)), uv((0.0, FAN_TOP + 0.01)), 0.03 * FAN_SCALE, 0.026 * FAN_SCALE,
               (0.72, 0.68, 0.64), (0.76, 0.72, 0.68), 0.3, 0.45, z=0.6, relief=0.5)
        for a, b, r0, r1, level in segs:
            c = 0.8 + 0.025 * level
            cv.seg(uv(a), uv(b), r0 * FAN_SCALE, r1 * FAN_SCALE, (c, c * 0.95, c * 0.9), (c, c * 0.95, c * 0.9),
                   t_of(a), t_of(b), z=0.5 - 0.04 * level, relief=0.45)
    # polyps: pale flecks all over the lace
    fleck = tile_fbm(cv.R, 160, 1, seed=1933)
    on = cv.a > 0.3
    cv.rgb = np.where(on[..., None], cv.rgb * (0.86 + 0.3 * fleck[..., None]), cv.rgb)
    cv.h = np.where(on, cv.h + 0.12 * fleck, cv.h)
    cv.fill(FAN_STEM, (0.78, 0.74, 0.7))
    cv.save("pacifigorgia", [(0.0, 0.0, 0.93, 0.5), (0.0, 0.5, 0.93, 1.0), (0.93, 0.0, 1.0, 1.0)],
            rough=0.55, nrm=3.0, seed=1937)


def generate_tubastraea_texture():
    """Skin of the sun corals (Tubastraea): fine costae running along the
    corallite walls under a film of tissue, mottled and flecked with the warts
    of stinging cells; tileable, pale enough for the material and the vertex
    colours to set the hue."""
    R = TEX_RES
    y, x = np.mgrid[0:R, 0:R]
    u = x / float(R)
    n1 = tile_fbm(R, 6, 4, seed=2101)
    n2 = tile_fbm(R, 48, 2, seed=2102)
    f1, _e = tile_worley(R, 40, seed=2103)
    wart = np.clip(1.0 - f1 / 0.32, 0.0, 1.0) ** 1.5
    rib = (0.5 + 0.5 * np.cos((u * 16.0 + (n1 - 0.5) * 0.6) * math.tau)) ** 1.6
    h = 0.42 * rib + 0.3 * wart + 0.14 * n2 + 0.1 * n1
    alb = (np.array([0.96, 0.9, 0.84])[None, None, :] * (0.8 + 0.2 * rib[..., None]) * (0.9 + 0.16 * n1[..., None])
           * (1.0 + 0.1 * wart[..., None]))
    rough = 0.5 + 0.22 * (1.0 - rib)
    ao = 0.7 + 0.3 * rib
    save_pbr_set("coral_tubastraea", np.clip(alb, 0.0, 1.0), h, rough, ao, nrm_strength=4.0)


ANTIPATHES_CELLS = ((0.0, 0.3), (0.3, 0.6), (0.6, 0.9))   # dense, forking and young pinnate sprigs
ANTIPATHES_DARK = (0.905, 0.948)                           # the bare black-brown skeleton
ANTIPATHES_PALE = (0.955, 0.995)                           # a branch under its film of living tissue


def generate_antipathes_texture():
    """Sprigs of the Galápagos black coral (Antipathes galapagensis): a thin
    dark axis set on both sides with fine pinnules, all of it furred with
    pale olive-cream polyps; three kinds (dense, forking, young) and two
    solid strips, the bared skeleton and a branch under its tissue."""
    cv = _AlgaeCanvas()
    rng = np.random.default_rng(2201)
    axis_c, tissue, polyp = (0.3, 0.23, 0.16), (0.76, 0.72, 0.54), (0.95, 0.91, 0.72)

    def pinnule(p, ang, length, f, forks):
        e = (p[0] + math.sin(ang) * length, p[1] + math.cos(ang) * length)
        cv.seg(p, e, 0.0048, 0.0032, _mix3(axis_c, tissue, 0.6), tissue, f, min(1.0, f + 0.1), z=0.25, relief=0.3)
        n_b = max(2, int(length / 0.008))
        for k in range(1, n_b + 1):
            t = k / (n_b + 0.5)
            q = (p[0] + (e[0] - p[0]) * t, p[1] + (e[1] - p[1]) * t)
            side = 1.0 if k % 2 else -1.0
            off = (math.cos(ang) * 0.0045 * side, -math.sin(ang) * 0.0045 * side)
            r = 0.006 * (1.0 - 0.3 * t) * rng.uniform(0.85, 1.15)
            cv.ball((q[0] + off[0], q[1] + off[1]), r, _mix3(polyp, (1.0, 1.0, 0.85), rng.uniform(0.0, 0.4)),
                    _mix3(tissue, axis_c, 0.25), f, z=0.4, shine=0.12)
        if forks:
            for t in (0.4, 0.7):
                q = (p[0] + (e[0] - p[0]) * t, p[1] + (e[1] - p[1]) * t)
                pinnule(q, ang + math.copysign(rng.uniform(0.45, 0.65), rng.uniform(-1.0, 1.0)), length * 0.45, f, False)

    for ci, (u0, u1) in enumerate(ANTIPATHES_CELLS):
        xc = (u0 + u1) * 0.5
        half = (u1 - u0) * 0.45
        ph = rng.uniform(0.0, math.tau)

        def axis_x(v):
            return xc + 0.01 * (math.sin(math.pi * v * 1.4 + ph) - math.sin(ph))

        steps = 26
        for k in range(steps):
            va, vb = 0.01 + 0.97 * k / steps, 0.01 + 0.97 * (k + 1) / steps
            cv.seg((axis_x(va), va), (axis_x(vb), vb), 0.006 - 0.0024 * k / steps, 0.006 - 0.0024 * (k + 1) / steps,
                   _mix3(axis_c, tissue, 0.3 * k / steps), _mix3(axis_c, tissue, 0.3 * (k + 1) / steps),
                   k / steps, (k + 1) / steps, z=0.3)
        n_p = (46, 24, 22)[ci]
        reach = (1.0, 0.85, 0.75)[ci]
        side = 1.0
        for i in range(n_p):
            f = (i + 0.5) / n_p
            v = 0.05 + 0.9 * f
            env = math.sin(math.pi * min(1.0, 0.12 + f * 0.95)) ** 0.6   # short at both ends of the sprig
            ang = side * math.radians(rng.uniform(48.0, 62.0))
            length = half / math.sin(abs(ang)) * reach * (0.3 + 0.7 * env) * rng.uniform(0.85, 1.0)
            pinnule((axis_x(v), v), ang, length, f, ci == 1 and f < 0.75)
            side = -side
    cv.fill(ANTIPATHES_DARK, (0.2, 0.15, 0.11))
    cv.fill(ANTIPATHES_PALE, (0.66, 0.62, 0.46))
    cv.save("antipathes", [(u0, 0.0, u1, 1.0) for (u0, u1) in ANTIPATHES_CELLS] + [(0.9, 0.0, 1.0, 1.0)],
            rough=0.6, nrm=3.0, seed=2203)


# ------------------------------------------------------------------------------
# Texture sets of the rock grazers and crusts: the pencil urchin, the giant
# barnacles and the coralline algae (the encrusting sponges take the sponge set)
# ------------------------------------------------------------------------------
BARNACLE_PLAIN = (0.88, 0.98)   # texture rows of the cream band: opercular plates and cirri


def generate_eucidaris_texture():
    """Spine skin of the Galápagos pencil urchin (Eucidaris galapagensis):
    rows of fine granules along a red-brown shaft, fouled in patches by a fuzz
    of grey-green algal film and pink coralline crust, as its older spines
    are. u runs round a spine, v along it; the test takes the same skin."""
    R = TEX_RES
    y, x = np.mgrid[0:R, 0:R]
    u = x / float(R)
    v = y / float(R)
    n1 = tile_fbm(R, 4, 4, seed=2401)
    n2 = tile_fbm(R, 64, 2, seed=2402)
    n3 = tile_fbm(R, 10, 3, seed=2403)
    rows = (0.5 + 0.5 * np.cos((u * 10.0 + (n3 - 0.5) * 0.3) * math.tau)) ** 2
    # the granules of neighbouring rows are staggered by half a step
    beads = 0.5 + 0.5 * np.cos((v * 44.0 + np.floor(u * 10.0 + 0.5) * 0.5) * math.tau)
    gran = rows * (0.5 + 0.5 * beads)
    foul = np.clip((n1 - 0.47) / 0.12, 0.0, 1.0)
    pink = np.clip((n3 - 0.55) / 0.08, 0.0, 1.0) * np.clip((n1 - 0.42) / 0.1, 0.0, 1.0)
    bare = np.array([0.45, 0.27, 0.21])
    film = np.array([0.5, 0.52, 0.4])
    crust = np.array([0.86, 0.64, 0.68])
    alb = bare[None, None, :] * (0.72 + 0.4 * gran)[..., None]
    alb = alb * (1.0 - foul[..., None]) + film[None, None, :] * (0.8 + 0.4 * n2)[..., None] * foul[..., None]
    alb = alb * (1.0 - pink[..., None]) + crust[None, None, :] * (0.9 + 0.2 * n2)[..., None] * pink[..., None]
    h = 0.45 * gran * (1.0 - foul) + foul * (0.3 + 0.45 * n2) + 0.15 * pink
    rough = 0.42 + 0.42 * foul
    ao = 0.72 + 0.28 * np.maximum(gran, foul)
    save_pbr_set("urchin_pencil", np.clip(alb, 0.0, 1.0), h, rough, ao, nrm_strength=4.0)


def generate_barnacle_texture():
    """Wall plates of the giant barnacles (Megabalanus peninsularis): fine
    longitudinal ribs and growth lines, dusty pink-mauve shading to purple in
    uneven bands round the shell, narrow pale lines along the ribs, worn pale
    grey in patches, the sutures between the six plates dark (u runs once
    round a shell: the sutures fall at its odd twelfths); a plain cream band
    (rows BARNACLE_PLAIN) for the opercular plates and the cirri."""
    R = TEX_RES
    y, x = np.mgrid[0:R, 0:R]
    u = x / float(R)
    v = y / float(R)
    n1 = tile_fbm(R, 5, 4, seed=2501)
    n2 = tile_fbm(R, 48, 2, seed=2502)
    rib = (0.5 + 0.5 * np.cos((u * 36.0 + (n1 - 0.5) * 0.6) * math.tau)) ** 1.5
    growth = 0.5 + 0.5 * np.cos((v * 70.0 + (n1 - 0.5) * 2.0) * math.tau)
    sut = np.exp(-((np.mod(u * 6.0, 1.0) - 0.5) / 0.035) ** 2)
    tone = np.clip(0.5 + 0.3 * np.cos((u * 5.0 + 0.21) * math.tau + 2.0 * (n1 - 0.5))
                   + 0.2 * np.cos((u * 13.0 + 0.6) * math.tau), 0.0, 1.0)
    line = (0.5 + 0.5 * np.cos((u * 18.0 + (n1 - 0.5) * 0.8) * math.tau)) ** 8
    wear = np.clip((n1 - 0.55) / 0.1, 0.0, 1.0)
    pink = np.array([0.86, 0.6, 0.68])
    purple = np.array([0.6, 0.34, 0.5])
    pale = np.array([0.96, 0.9, 0.9])
    grey = np.array([0.72, 0.7, 0.66])
    alb = pink[None, None, :] * (1.0 - tone[..., None]) + purple[None, None, :] * tone[..., None]
    alb = alb * (1.0 - 0.6 * line[..., None]) + pale[None, None, :] * (0.6 * line[..., None])
    alb = alb * (1.0 - 0.7 * wear[..., None]) + grey[None, None, :] * (0.7 * wear[..., None])
    alb *= (0.84 + 0.16 * rib[..., None]) * (0.94 + 0.08 * growth[..., None]) * (0.92 + 0.12 * n2[..., None])
    alb *= 1.0 - 0.55 * sut[..., None]
    h = 0.5 * rib + 0.12 * growth + 0.12 * n2 - 0.4 * sut
    rough = 0.42 + 0.3 * wear + 0.1 * (1.0 - rib)
    ao = np.clip(0.78 + 0.22 * rib - 0.5 * sut, 0.2, 1.0)
    plain = v >= BARNACLE_PLAIN[0] - 0.02
    cream = np.array([0.95, 0.9, 0.82])[None, None, :] * (0.9 + 0.12 * n2[..., None])
    alb = np.where(plain[..., None], cream, alb)
    h = np.where(plain, 0.3 * n2, h)
    rough = np.where(plain, 0.5, rough)
    ao = np.where(plain, 0.95, ao)
    save_pbr_set("barnacle", np.clip(alb, 0.0, 1.0), h, rough, ao, nrm_strength=5.0)


def generate_coralline_texture():
    """Crustose coralline algae (Lithophyllum, Hydrolithon): a chalky pink
    crust bulging into rounded knobs, pitted with the tiny rimmed craters of
    its conceptacles, paler on the knob tops; tileable, laid flat on the
    crusts."""
    R = TEX_RES
    f1, _ = tile_worley(R, 9, seed=2601)
    f2, _ = tile_worley(R, 40, seed=2602)
    n1 = tile_fbm(R, 6, 4, seed=2603)
    n2 = tile_fbm(R, 64, 2, seed=2604)
    knob = np.clip(1.0 - f1 / 0.62, 0.0, 1.0) ** 1.4
    pit = np.clip(1.0 - f2 / 0.16, 0.0, 1.0)
    lip = np.clip(1.0 - np.abs(f2 - 0.2) / 0.06, 0.0, 1.0)
    h = 0.55 * knob + 0.2 * n1 + 0.08 * n2 - 0.18 * pit + 0.06 * lip
    pink = np.array([0.9, 0.8, 0.84])
    pale = np.array([1.0, 0.97, 0.97])
    t = np.clip(knob * 0.7 + (n1 - 0.5) * 0.6, 0.0, 1.0)[..., None]
    alb = pink[None, None, :] * (1.0 - t) + pale[None, None, :] * t
    alb *= (0.72 + 0.4 * n1[..., None]) * (0.9 + 0.14 * n2[..., None]) * (1.0 - 0.35 * pit[..., None])
    rough = 0.78 + 0.16 * n2 - 0.1 * knob
    ao = np.clip(0.6 + 0.4 * knob - 0.3 * pit, 0.3, 1.0)
    save_pbr_set("coralline", np.clip(alb, 0.0, 1.0), h, rough, ao, nrm_strength=6.0)


# ==============================================================================
# PART 2: SCULPTED 3D REEF MESH BUILDERS (Blender bmesh -> GLB)
# ==============================================================================

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def srgb_to_linear(c):
    # Gentle lift so vertex AO shadows stay rich underwater without crushing to black
    return tuple(min(1.0, (v ** 1.35)) for v in c[:3]) + (c[3],)


def make_mesh_object(name):
    me = bpy.data.meshes.new(name)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new()
    uv1 = bm.loops.layers.uv.new("UVMap")
    uv2 = bm.loops.layers.uv.new("UVMap2")
    col = bm.loops.layers.color.new("Col")
    return ob, me, bm, uv1, uv2, col


def finish_and_export(ob, me, bm, filename, normals=None, normals_from=0, facing=None):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if facing is not None and sum(f.normal.dot(Vector(facing)) * f.calc_area() for f in bm.faces) < 0.0:
        # an open skin has no inside to tell: the side to see is given
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    # smooth shading across organic surfaces
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.update()
    if normals is not None:
        # custom corner normals, normals(position, face normal) -> Vector, for
        # the faces from normals_from on (a dome over crossed turf cards, so
        # the clump shades as one mass); the others keep their smooth normals
        smooth = [cn.vector.copy() for cn in me.corner_normals] if normals_from else None
        corner = [None] * len(me.loops)
        for poly in me.polygons:
            for li in poly.loop_indices:
                corner[li] = (normals(me.vertices[me.loops[li].vertex_index].co, poly.normal)
                              if poly.index >= normals_from else smooth[li])
        me.normals_split_custom_set(corner)
        me.update()
    # basic placeholder material so glTF keeps mesh attributes cleanly
    mat = bpy.data.materials.new(name=ob.name)
    mat.use_nodes = True
    me.materials.append(mat)

    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    out_path = os.path.join(MESH_OUT, filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_normals=True,
        export_tangents=True,
        export_texcoords=True,
        export_attributes=True,
        export_materials="PLACEHOLDER",
    )
    print(f"  exported {filename} ({len(me.polygons)} faces)")
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(me, do_unlink=True)
    bpy.data.materials.remove(mat, do_unlink=True)


def add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True, seam=True):
    """Connects consecutive rings of vertices.
    Each ring is a list of tuples: (Vector pos, (u1, v1), (u2, v2), (r, g, b, a)).
    seam=False: the texture already goes all the way round without a break.
    """
    n_rings = len(rings)
    n_seg = len(rings[0])
    vrings = []
    for ring in rings:
        vrings.append([bm.verts.new(pt[0]) for pt in ring])
    n_quads = n_seg if wrap else n_seg - 1
    for r in range(n_rings - 1):
        ra = vrings[r]
        rb = vrings[r + 1]
        da = rings[r]
        db = rings[r + 1]
        for s in range(n_quads):
            s1 = (s + 1) % n_seg
            vs = (ra[s], ra[s1], rb[s1], rb[s])
            ds = (da[s], da[s1], db[s1], db[s])
            # wrap UV seams cleanly on last segment
            try:
                f = bm.faces.new(vs)
            except ValueError:
                continue
            for idx, loop in enumerate(f.loops):
                u1, v1 = ds[idx][1]
                if wrap and seam and s == n_seg - 1 and idx in (1, 2):
                    u1 = 1.0 if ds[0][1][0] < 0.5 else u1
                loop[uv1].uv = (u1, v1)
                loop[uv2].uv = ds[idx][2]
                loop[col] = srgb_to_linear(ds[idx][3])


def _frame(axis):
    axis = axis.normalized()
    ref = Vector((0, 0, 1)) if abs(axis.z) < 0.92 else Vector((1, 0, 0))
    u = axis.cross(ref).normalized()
    v = axis.cross(u).normalized()
    return u, v


def add_tube_chain(bm, uv1, uv2, col, pts, radii, sides, cols, uv2s, u_scale=1.0, cap_tip=False):
    """Builds a smooth tapered organic tube along 3D points (Blender Z-up)."""
    rings = []
    cum = 0.0
    for i, p in enumerate(pts):
        if i > 0:
            cum += (pts[i] - pts[i - 1]).length
        if i == 0:
            tan = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            tan = (pts[-1] - pts[-2]).normalized()
        else:
            tan = (pts[i + 1] - pts[i - 1]).normalized()
        u, v = _frame(tan)
        r = radii[i]
        c = cols[i]
        uv2_val = uv2s[i]
        ring = []
        for s in range(sides):
            ang = math.tau * s / sides
            pos = p + (u * math.cos(ang) + v * math.sin(ang)) * r
            ring.append((pos, (s / float(sides), cum * u_scale), uv2_val, c))
        rings.append(ring)
    add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True)
    if cap_tip and len(pts) >= 2:
        tip_center = bm.verts.new(pts[-1] + (pts[-1] - pts[-2]).normalized() * radii[-1] * 0.55)
        last_v = [bm.verts.new(pt[0]) for pt in rings[-1]]
        c_lin = srgb_to_linear(cols[-1])
        for s in range(sides):
            s1 = (s + 1) % sides
            try:
                f = bm.faces.new((last_v[s], last_v[s1], tip_center))
                for loop in f.loops:
                    loop[uv1].uv = (0.5, cum * u_scale)
                    loop[uv2].uv = uv2s[-1]
                    loop[col] = c_lin
            except ValueError:
                pass


# ------------------------------------------------------------------------------
# 1. CHUNKY PITTED BARREL / TUBE SPONGE CLUSTER (inspired by lowpoly_coral_pack)
# ------------------------------------------------------------------------------
def build_sponge_cluster(variant):
    rng = np.random.default_rng(4000 + variant * 83)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"sponge_{variant}")
    # 1,500 triangles at most: the holdfast and every tube kept to few rings
    # and sides (the sponge texture's normal map carries the fine relief)
    # the encrusting foot that joins the tubes: it thins out over the surface in
    # soft lobes and runs on well under it, so no slope shows its underside
    n_hb = 16
    hb_rings = []
    for k, (rr, zz, sh) in enumerate([(0.50, -0.26, 0.40), (0.47, -0.02, 0.50), (0.38, 0.055, 0.60), (0.24, 0.10, 0.66), (0.05, 0.12, 0.66)]):
        ring = []
        for s in range(n_hb):
            a = math.tau * s / n_hb
            lump = 1.0 + (0.10 * math.sin(a * 3.0 + variant * 2.1) + 0.05 * math.cos(a * 5.0 + 1.0)) * (1.0 if k < 3 else 0.4)
            pos = Vector((math.cos(a) * rr * lump, math.sin(a) * rr * lump, zz + (0.012 * math.sin(a * 4.0) if k else 0.0)))
            ring.append((pos, (s / float(n_hb) * 2.0, k * 0.25), (0.0, 0.04 * k), (sh, sh * 0.94, sh * 0.88, 0.0)))
        hb_rings.append(ring)
    add_quad_ring_strip(bm, uv1, uv2, col, hb_rings, wrap=True)

    # 4-6 chunky asymmetric barrel tubes with bold sculpted bumpy ridges & deep black cavities
    n_tubes = 4 + variant * 2
    for ti in range(n_tubes):
        ang = (ti / float(n_tubes)) * math.tau + rng.uniform(-0.35, 0.35)
        dist = 0.04 if ti == 0 else rng.uniform(0.16, 0.34)
        base = Vector((math.cos(ang) * dist, math.sin(ang) * dist, -0.06))
        h = rng.uniform(0.85, 1.32) if ti == 0 else (rng.uniform(0.55, 0.92) if ti < 3 else rng.uniform(0.28, 0.56))
        r_base = rng.uniform(0.17, 0.24) if ti == 0 else (rng.uniform(0.13, 0.19) if ti < 3 else rng.uniform(0.09, 0.14))
        lean = Vector((math.cos(ang), math.sin(ang), 0.0)) * rng.uniform(0.06, 0.22)
        ph = rng.uniform(0, 10.0)
        n_seg = 12
        n_rings = 7 if ti < 3 else 5   # the short side tubes need fewer
        shade_t = rng.uniform(0.86, 1.0)
        rings = []
        for k in range(n_rings + 1):
            t = k / float(n_rings)
            # chunky barrel taper: thick belly, organic irregular bumps, slightly narrowed thick osculum rim
            bulge = 0.88 + 0.34 * math.sin(t * math.pi * 0.92) - 0.16 * (t ** 2.2) + 0.07 * math.sin(t * 16.0 + ph)
            cpos = base + Vector((lean.x * (t ** 1.3) * h, lean.y * (t ** 1.3) * h, t * h))
            rr = r_base * bulge
            ao = (0.42 + 0.58 * (t ** 0.65)) * shade_t
            ring = []
            for s in range(n_seg):
                a = math.tau * s / n_seg
                # bold sculpted cellular dimples & chunky porous knobs (zero smooth cylinder!)
                bump = 1.0 + 0.14 * math.sin(a * 5.0 + ph + t * 4.0) * math.cos(t * 14.0 + a * 2.0 + ph)
                rib = 1.0 + 0.09 * math.sin(a * 8.0 - ph + t * 2.2)
                r_loc = rr * bump * rib
                pos = cpos + Vector((math.cos(a) * r_loc, math.sin(a) * r_loc, 0.0))
                if k == n_rings:
                    pos.z += 0.04 * math.sin(a * 3.0 + ph)
                ring.append((pos, (s / float(n_seg) * 1.6, t * h * 1.7), (0.05 * t, t), (ao, ao * 0.94, ao * 0.88, 0.0)))
            rings.append(ring)
        # thick rolled osculum lip plunging into a deep pitch-black cavity
        top_c = base + Vector((lean.x * h, lean.y * h, h))
        top_r = r_base * (0.88 + 0.34 * math.sin(math.pi * 0.92) - 0.16)
        for dz, rf, shade_c in [(0.032, 0.92, 1.00), (0.015, 0.64, 0.42), (-h * 0.55, 0.36, 0.05)]:
            ring = []
            for s in range(n_seg):
                a = math.tau * s / n_seg
                rib = 1.0 + 0.08 * math.sin(a * 5.0 + ph + 4.0)
                pos = top_c + Vector((math.cos(a) * top_r * rf * rib, math.sin(a) * top_r * rf * rib, dz + 0.03 * math.sin(a * 3.0 + ph)))
                cc = shade_c * shade_t
                ring.append((pos, (s / float(n_seg) * 1.6, 2.0 + dz), (0.05, 1.0), (cc, cc * 0.90, cc * 0.84, 0.0)))
            rings.append(ring)
        add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True)
    finish_and_export(ob, me, bm, f"sponge_{variant}.glb")


# ------------------------------------------------------------------------------
# 2. GALÁPAGOS SEA FANS: Pacifigorgia, lace fans on gently cupped cards
# ------------------------------------------------------------------------------
def _fan_covers(kind, x, y):
    """Whether the point (x, y) of a fan (fan units) can carry its lace:
    above the base, inside the rim and within the spread of the branches."""
    if y < 0.0 or math.hypot(x, y) > _fan_rim(kind, math.atan2(x, y)) + 0.03:
        return False
    return abs(math.atan2(x, y - FAN_TOP)) <= FAN_SPAN[kind] + 0.15


def add_sea_fan(bm, uv1, uv2, col, kind, frame, s, cup, wave, ph, shade, top_z, stems):
    """One fan of the Pacifigorgia atlas on a card cupped and waved a little
    out of its plane: its base at frame's origin, s metres per fan unit along
    xa (across) and za (up), bent along ya. With stems, its first two orders
    of branches get round stems over the card, following its curve. Flex and
    growth rise with height alike for card and stems, so they sway as one."""
    origin, xa, ya, za = frame
    ox, oy = FAN_ORIGINS[kind]

    def pos(x, y):
        bend = cup * x * x + wave * y * y * math.sin(2.6 * x + ph)
        return origin + xa * (x * s) + za * (y * s) + ya * (bend * s)

    def sway(p):
        h = min(1.0, max(0.0, p.z / top_z))
        return (0.55 * h ** 1.2, h)

    nx, ny = 12, 8
    xs = [-1.0 + 2.0 * i / nx for i in range(nx + 1)]
    ys = [-0.02 + 1.06 * j / ny for j in range(ny + 1)]
    verts = {}

    def corner(i, j):
        p = pos(xs[i], ys[j])
        if (i, j) not in verts:
            verts[(i, j)] = bm.verts.new(p)
        sh = shade * (0.74 + 0.26 * min(1.0, max(0.0, ys[j])))
        return (verts[(i, j)], (ox + xs[i] * FAN_SCALE, oy + ys[j] * FAN_SCALE), sway(p), (sh, sh * 0.98, sh * 0.96, 0.0))

    for i in range(nx):
        for j in range(ny):
            if any(_fan_covers(kind, xs[i] + (xs[i + 1] - xs[i]) * a, ys[j] + (ys[j + 1] - ys[j]) * b)
                   for a in (0.0, 0.5, 1.0) for b in (0.0, 0.5, 1.0)):
                _face(bm, uv1, uv2, col, [corner(i, j), corner(i + 1, j), corner(i + 1, j + 1), corner(i, j + 1)])
    if not stems:
        return
    for a, b, r0, r1, level in _fan_tree(kind):
        if level > 1:
            continue
        pts = [pos(*a), pos((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5), pos(*b)]
        c = shade * (0.82 + 0.08 * level)
        add_stem(bm, uv1, uv2, col, pts, [r0 * s, (r0 + r1) * 0.5 * s, r1 * s * 0.6], 4 if level == 0 else 3,
                 [(c, c * 0.97, c * 0.94, 0.0)] * 3, [sway(p)[0] for p in pts], [sway(p)[1] for p in pts], FAN_STEM)


def build_sea_fan(variant):
    """Pacifigorgia, the sea fans of the Galápagos walls and rocky reefs: a
    short trunk on a small encrusting holdfast carrying two lace fans that
    open at an angle, a large one and a smaller one leaning out (variant 0 a
    broad main fan with a tall side fan, variant 1 the other way round)."""
    rng = np.random.default_rng(5000 + variant * 71)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"sea_fan_{variant}")
    main, side = (0, 1) if variant == 0 else (1, 0)
    s_main, s_side = (0.56, 0.34) if variant == 0 else (0.7, 0.4)
    base_z = 0.03
    top_z = base_z + s_main
    k = s_main / 0.56
    z_up = Vector((0.0, 0.0, 1.0))
    root = Vector((0.0, 0.0, base_z))
    stem_c = (0.7, 0.67, 0.64, 0.0)
    add_stem(bm, uv1, uv2, col, [Vector((0.0, 0.0, -0.05)), Vector((0.0, 0.0, -0.01)), root, root + z_up * (FAN_TOP * s_main + 0.01)],
             [0.04 * k, 0.026 * k, 0.019 * k, 0.016 * k], 6, [stem_c] * 4, [0.0] * 4, [0.0, 0.0, 0.02, 0.05], FAN_STEM)
    yaw = rng.uniform(0.7, 1.0) * (1.0 if variant == 0 else -1.0)
    for kind, s, ang, lean, cup, shade, stems in ((main, s_main, 0.0, 0.0, 0.1, 1.0, True),
                                                  (side, s_side, yaw, 0.22, -0.08, 0.9, False)):
        xa = Vector((math.cos(ang), math.sin(ang), 0.0))
        n0 = Vector((-math.sin(ang), math.cos(ang), 0.0))
        za = z_up * math.cos(lean) + n0 * math.sin(lean)
        ya = n0 * math.cos(lean) - z_up * math.sin(lean)
        add_sea_fan(bm, uv1, uv2, col, kind, (root, xa, ya, za), s, cup, rng.uniform(0.03, 0.06), rng.uniform(0.0, math.tau),
                    shade, top_z, stems)
    finish_and_export(ob, me, bm, f"sea_fan_{variant}.glb")


# ------------------------------------------------------------------------------
# 3. PADINA AND CODIUM: two algae of the rocky bottoms of western Isabela
# ------------------------------------------------------------------------------
def build_padina(variant):
    """Padina, the peacock's tail: rosettes of chalky, brown-banded fans half
    rolled into funnels, each on an alpha-cut card whose texture carries the
    split, curled rim. Variant 0 is one full rosette, 1 a mat of three."""
    rng = np.random.default_rng(6000 + variant * 61)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"padina_{variant}")
    heads = [(0.0, 0.0, 1.0, 17)] if variant == 0 else [(-0.17, -0.06, 0.95, 9), (0.17, -0.10, 0.85, 8), (0.03, 0.19, 0.9, 8)]
    n_a, z_up = 5, Vector((0.0, 0.0, 1.0))
    for hx, hy, hs, n in heads:
        turn = rng.uniform(0.0, math.tau)
        for i in range(n):
            # from upright fans in the heart to wide low ones round the edge
            f = i / (n - 1.0)
            az = turn + i * 2.39996
            out = Vector((math.cos(az), math.sin(az), 0.0))
            lean = 0.12 + 0.95 * f + rng.uniform(-0.12, 0.12)
            up = (z_up * math.cos(lean) + out * math.sin(lean)).normalized()
            spin = rng.uniform(-0.6, 0.6)
            side0 = z_up.cross(out)
            side = (side0 * math.cos(spin) + up.cross(side0) * math.sin(spin)).normalized()
            face = side.cross(up).normalized()                  # the hollow of the funnel
            if face.dot(z_up - out * 0.3) < 0.0:
                face = -face
            root = Vector((hx, hy, -0.02)) + out * (0.015 + 0.075 * math.sqrt(f)) * hs
            R = (0.125 + 0.055 * math.sin(math.pi * min(1.0, f * 0.8 + 0.2))) * hs * rng.uniform(0.85, 1.15)
            half = rng.uniform(0.95, 1.15)                      # half the angle the fan opens
            curl, roll = rng.uniform(0.30, 0.55), rng.uniform(0.10, 0.22)
            ox, oy = PADINA_ORIGINS[int(rng.integers(2))]
            b = rng.uniform(0.88, 1.06)
            rows = []
            for r in (0.06, 0.55, 1.0):
                row = []
                for j in range(n_a):
                    x = 2.0 * j / (n_a - 1.0) - 1.0
                    th = x * half
                    p = root + (side * math.sin(th) + up * math.cos(th)) * (r * R)
                    p += face * (R * (curl * r * x * x - roll * r ** 3))
                    sh = (0.45 + 0.55 * r) * b
                    row.append((p, (ox + r * math.sin(x * PADINA_HALF) * PADINA_R, oy + r * math.cos(x * PADINA_HALF) * PADINA_R),
                                (0.7 * r * r, r), (sh, sh * 0.98, sh * 0.95, 0.0)))
                rows.append(row)
            add_quad_ring_strip(bm, uv1, uv2, col, rows, wrap=False)
    finish_and_export(ob, me, bm, f"padina_{variant}.glb", normals=_dome_normals(0.32))


CODIUM_V = 13.0      # texture repeats per metre of finger (once round it)


def build_codium(variant):
    """Codium isabelae (described from Tagus Cove): a bush of dark green velvety
    fingers, round in section, forking in two again and again from a small
    spongy holdfast, all about as thick as each other, tips paler."""
    rng = np.random.default_rng(6500 + variant * 53)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"codium_{variant}")
    n_axes = 4 if variant == 0 else 5
    top = 0.34 if variant == 0 else 0.28
    z_up = Vector((0.0, 0.0, 1.0))

    def grow(p, d, level, r):
        seg = top / 3.0 * rng.uniform(0.85, 1.15) * (1.0 if level < 2 else 0.85)
        out = Vector((p.x, p.y, 0.0)) * 1.4
        d1 = (d + z_up * 0.35 + out).normalized()
        last = level == 2
        pts = _path(p, d, d1, seg, 1 if level else 2)
        g = [min(1.0, max(0.0, q.z / top)) for q in pts]
        cols = []
        for t in g:
            sh = 0.42 + 0.58 * t
            cols.append((sh * (0.82 + 0.22 * t), sh, sh * 0.86, 0.0))
        radii = [r * (1.0 - 0.06 * k) for k in range(len(pts))]
        sides, end = 6, len(pts) - 1
        rings = []
        for i, q in enumerate(pts):
            tan = (pts[min(i + 1, end)] - pts[max(i - 1, 0)]).normalized()
            a, b = _frame(tan)
            rings.append([(q + (a * math.cos(math.tau * s / sides) + b * math.sin(math.tau * s / sides)) * radii[i],
                           (s / float(sides), q.z * CODIUM_V), (0.55 * g[i] ** 1.5, g[i]), cols[i]) for s in range(sides)])
        if last:
            tan = (pts[-1] - pts[-2]).normalized()
            for k, (lift, w) in enumerate(((0.55, 0.86), (0.92, 0.5), (1.04, 0.004))):   # a round tip, closed
                a, b = _frame(tan)
                rings.append([(pts[-1] + tan * (radii[-1] * lift) + (a * math.cos(math.tau * s / sides) + b * math.sin(math.tau * s / sides)) * radii[-1] * w,
                               (s / float(sides), pts[-1].z * CODIUM_V + 0.08 * (k + 1)), (0.55, 1.0), cols[-1]) for s in range(sides)])
        add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True)
        if last:
            return
        yaw = rng.uniform(0.0, math.tau)
        a, b = _frame(d1)
        fork = a * math.cos(yaw) + b * math.sin(yaw)
        for sgn in (1.0, -1.0):
            grow(pts[-1] - d1 * (r * 0.4), (d1 + fork * (sgn * rng.uniform(0.38, 0.6))).normalized(), level + 1, r * 0.95)

    for i in range(n_axes):
        az = i * math.tau / n_axes + rng.uniform(-0.35, 0.35)
        out = Vector((math.cos(az), math.sin(az), 0.0))
        grow(out * 0.02 - z_up * 0.035, (z_up + out * rng.uniform(0.45, 0.95)).normalized(), 0, rng.uniform(0.0115, 0.014))
    finish_and_export(ob, me, bm, f"codium_{variant}.glb")


# ------------------------------------------------------------------------------
# 4. REEF ANEMONE (three crowns of slender tentacles over a low column)
# ------------------------------------------------------------------------------
def build_anemone(variant):
    """A sea anemone flat on its rock: the pedal disc spreads flush with the
    surface and runs on under it, the short column hides under an outer crown
    of tentacles that droop to the rock, two more crowns stand over the oral
    disc. Vertex alpha carries the soft glow of the disc and the tips."""
    rng = np.random.default_rng(8000 + variant * 47)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"anemone_{variant}")
    ph = rng.uniform(0, 10.0)
    n_seg = 14
    prof = [                         # radius, height, shade, glow
        (0.250, -0.110, 0.30, 0.0),  # under the surface, whatever its slope
        (0.235,  0.004, 0.40, 0.0),
        (0.165,  0.040, 0.46, 0.0),
        (0.170,  0.105, 0.60, 0.0),
        (0.205,  0.138, 0.80, 0.0),  # the rim the tentacles stand on
        (0.110,  0.128, 0.90, 0.18),
        (0.022,  0.112, 0.98, 0.65),
    ]
    rings = []
    for k, (pr, pz, shade, em) in enumerate(prof):
        ring = []
        for s in range(n_seg):
            a = math.tau * s / n_seg
            wob = 1.0 + (0.07 * math.sin(a * 3.0 + ph) + 0.04 * math.sin(a * 5.0 - ph)) * (1.0 if k < 2 else 0.35)
            stripe = 1.0 - 0.14 * (s % 2) * (1.0 if k > 3 else 0.4)
            sh = shade * stripe
            ring.append((Vector((math.cos(a) * pr * wob, math.sin(a) * pr * wob, pz)), (k / 6.0, s / float(n_seg) * 2.0),
                         (0.02 * k, k / 6.0), (sh, sh * 0.95, sh * 0.92, em)))
        rings.append(ring)
    add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True)
    # (count, ring radius, ring height, lengths, elevation at the root and at the tip)
    crowns = [(20, 0.200, 0.122, (0.25, 0.32), 0.35, -1.05), (16, 0.165, 0.140, (0.22, 0.29), 0.85, 0.02), (10, 0.105, 0.136, (0.16, 0.22), 1.25, 0.75)]
    for row, (n_t, r_ring, z_ring, l_rng, e0, e1) in enumerate(crowns):
        for i in range(n_t):
            a = (i + 0.5 * (row % 2)) / float(n_t) * math.tau + rng.uniform(-0.1, 0.1)
            out = Vector((math.cos(a), math.sin(a), 0.0))
            side = Vector((-out.y, out.x, 0.0))
            L = rng.uniform(*l_rng) * (1.0 if variant == 0 else 1.08)
            wave, jig = rng.uniform(-0.35, 0.35), rng.uniform(-0.18, 0.18)
            segs = 4
            pts, rads, cols, uv2s = [out * r_ring + Vector((0, 0, z_ring))], [], [], []
            for k in range(segs + 1):
                t = k / float(segs)
                if k:
                    tm = (k - 0.5) / segs
                    el = e0 + (e1 - e0) * tm ** 0.8 + jig
                    d = out * math.cos(el) + Vector((0, 0, math.sin(el))) + side * (wave * math.sin(tm * math.pi * 1.4))
                    pts.append(pts[-1] + d.normalized() * (L / segs))
                    pts[-1].z = max(pts[-1].z, 0.012)
                rads.append(0.0185 * (1.0 - t) ** 0.7 + 0.001)
                sh = 0.62 + 0.38 * t
                cols.append((sh, sh * 0.97, sh * 0.96, 0.42 if k == segs else 0.0))
                uv2s.append((0.05 + 0.75 * t ** 1.3, t))
            add_tube_chain(bm, uv1, uv2, col, pts, rads, 3, cols, uv2s, u_scale=2.0)
    finish_and_export(ob, me, bm, f"anemone_{variant}.glb")


# ------------------------------------------------------------------------------
# 5. SHELLS AND SHEETS: thorny oyster (decor), pearl oyster and sea lettuce
#     (the two food resources). Colours live in the vertex colours; the maps
#     add growth lines, porcelain, mantle and nacre detail.
# ------------------------------------------------------------------------------
def _smooth(e0, e1, x):
    t = min(1.0, max(0.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def _mix(a, b, t):
    return tuple(a[i] * (1.0 - t) + b[i] * t for i in range(len(a)))


def _vnoise3(p, seed):
    """Smooth 3D value noise in 0..1, for vertex colour patches."""
    ix, iy, iz = math.floor(p.x), math.floor(p.y), math.floor(p.z)
    fx, fy, fz = p.x - ix, p.y - iy, p.z - iz
    ux, uy, uz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)

    def h(a, b, c):
        n = (a * 374761393 + b * 668265263 + c * 1274126177 + seed * 1442695041) & 0xFFFFFFFF
        n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
        return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0

    def lerp(a, b, t):
        return a + (b - a) * t

    x00 = lerp(h(ix, iy, iz), h(ix + 1, iy, iz), ux)
    x10 = lerp(h(ix, iy + 1, iz), h(ix + 1, iy + 1, iz), ux)
    x01 = lerp(h(ix, iy, iz + 1), h(ix + 1, iy, iz + 1), ux)
    x11 = lerp(h(ix, iy + 1, iz + 1), h(ix + 1, iy + 1, iz + 1), ux)
    return lerp(lerp(x00, x10, uy), lerp(x01, x11, uy), uz)


def _uv(u, tex_v):
    """Texture row (numpy row / Godot UV.v) -> Blender UV (glTF flips V)."""
    return (u, 1.0 - tex_v)


def add_fan(bm, uv1, uv2, col, centre, ring):
    """Closes an open ring (first and last points at the same place) with a
    fan to one centre point; points as in add_quad_ring_strip."""
    vc = bm.verts.new(centre[0])
    vr = [bm.verts.new(p[0]) for p in ring]
    for s in range(len(ring) - 1):
        try:
            f = bm.faces.new((vc, vr[s], vr[s + 1]))
        except ValueError:
            continue
        for loop, d in zip(f.loops, (centre, ring[s], ring[s + 1])):
            loop[uv1].uv = d[1]
            loop[uv2].uv = d[2]
            loop[col] = srgb_to_linear(d[3])


def add_spine(bm, uv1, uv2, col, base, direction, broad, length, r0, c0, c1, curl=0.2, segs=2, flat=0.5):
    """Short tapered capped spine, three-sided and flattened so its broad side
    lies along `broad`; it curls towards direction x broad. Porcelain UV row."""
    d = direction.normalized()
    side = (broad - d * broad.dot(d)).normalized()
    upv = d.cross(side).normalized()
    pts = [base + d * (length * k / segs) + upv * (curl * length * (k / segs) ** 2) for k in range(segs + 1)]
    rings = []
    for k, p in enumerate(pts):
        t = k / segs
        r = r0 * (1.0 - 0.88 * t)
        c = _mix(c0, c1, t)
        ring = []
        for s in range(4):
            ang = math.tau * s / 3.0
            ring.append((p + side * (math.cos(ang) * r) + upv * (math.sin(ang) * r * flat), _uv(0.1 * s, 0.47), (0.0, t), c + (0.0,)))
        rings.append(ring)
    add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=False)
    add_fan(bm, uv1, uv2, col, (pts[-1] + d * (r0 * 0.5), _uv(0.15, 0.47), (0.0, 1.0), c1 + (0.0,)), rings[-1])


def _rot_x(v, pivot_y, pivot_z, ang):
    """Rotates a point about the X axis through (y, z) = pivot (the hinge)."""
    dy, dz = v.y - pivot_y, v.z - pivot_z
    ca, sa = math.cos(ang), math.sin(ang)
    return Vector((v.x, pivot_y + dy * ca - dz * sa, pivot_z + dy * sa + dz * ca))


def build_spondylus(variant):
    """Pacific thorny oyster (Spondylus limbatus) cemented to the rock: a deep
    lower valve, a ribbed spiny upper valve lifted on its straight hinge, the
    porcelain margin and the orange mantle lips with their rows of tiny eyes.
    Variant 0 red-orange, 1 purple. Texture rows: shell 0.02..0.42 (umbo ->
    margin), porcelain 0.47, mantle 0.55..0.95."""
    rng = np.random.default_rng(12000 + variant * 71)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"spondylus_{variant}")
    W, L = (0.27, 0.30) if variant == 0 else (0.25, 0.27)
    a, b = W * 0.5, L * 0.5
    z_rim = 0.046 if variant == 0 else 0.042
    dome = 0.054 if variant == 0 else 0.048
    gape = math.radians(16.0 if variant == 0 else 12.0)
    ribs = 9 if variant == 0 else 11
    hinge_y = -0.80 * b
    N = 28
    if variant == 0:
        shell = ((0.70, 0.27, 0.18), (0.78, 0.40, 0.27))
        margin = (0.60, 0.10, 0.22)
        lip = (1.0, 0.48, 0.12)
        tip = (0.97, 0.80, 0.66)
    else:
        shell = ((0.46, 0.20, 0.33), (0.56, 0.28, 0.42))
        margin = (0.44, 0.08, 0.30)
        lip = (0.98, 0.32, 0.13)
        tip = (0.92, 0.80, 0.90)
    lip_dark = _mix(lip, (0.45, 0.12, 0.06), 0.4)
    slit = (0.18, 0.05, 0.04)
    white = (0.97, 0.95, 0.91)
    crust_a, crust_b = (0.40, 0.38, 0.27), (0.78, 0.60, 0.62)

    ph1, ph2 = rng.uniform(0.0, math.tau, 2)

    def outline(phi):
        lump = 1.0 + 0.05 * math.sin(3.0 * phi + ph1) + 0.035 * math.sin(5.0 * phi + ph2)   # no two alike
        x = a * math.cos(phi) * (1.0 + 0.10 * max(0.0, -math.sin(phi)) ** 6) * lump
        y = (b * math.sin(phi) + 0.06 * b) * lump
        return Vector((x, max(y, hinge_y), 0.0))

    def ext_col(p, crust):
        # living shell colour, with patches of olive turf and pink coralline
        n = _vnoise3(p * 24.0, 11 + variant)
        n2 = _vnoise3(p * 57.0, 23 + variant)
        c = _mix(shell[0], shell[1], n2)
        return _mix(c, _mix(crust_a, crust_b, n2), _smooth(0.50 - crust, 0.74 - crust, n) * 0.9)

    def hinge(p):
        return _rot_x(p, hinge_y, z_rim, gape)

    phis = [-math.pi * 0.5 + math.tau * i / N for i in range(N + 1)]
    us = [3.0 * i / N for i in range(N + 1)]

    # lower (cemented) valve: a flange spread on the rock (2 cm into it), then
    # its wall up to the rim, overgrown low down
    C0 = Vector((0.0, -0.1 * b, 0.0))

    def low(phi, s, z):
        q = C0 + (outline(phi) - C0) * s
        return Vector((q.x, q.y, z))

    wall = []
    for s, z, k in ((1.10, -0.02, 0.0), (1.05, z_rim * 0.35, 0.4), (1.0, z_rim, 1.0)):
        wall.append([(low(phi, s, z), _uv(u, 0.30 + 0.12 * k), (0.0, k), ext_col(low(phi, s, z), 0.30 - 0.24 * k) + (0.0,))
                     for phi, u in zip(phis, us)])
    add_quad_ring_strip(bm, uv1, uv2, col, wall, wrap=False)
    lo_in = [[(low(phi, 0.965, z_rim - 0.004), _uv(u * 0.3, 0.47), (0.0, 1.0), margin + (0.0,)) for phi, u in zip(phis, us)],
             [(low(phi, 0.86, z_rim - 0.016), _uv(u * 0.3, 0.47), (0.0, 1.0), white + (0.0,)) for phi, u in zip(phis, us)]]
    rim = [(pt[0], _uv(u * 0.3, 0.47), pt[2], margin + (0.0,)) for pt, u in zip(wall[-1], us)]
    add_quad_ring_strip(bm, uv1, uv2, col, [rim, lo_in[0]], wrap=False)
    add_quad_ring_strip(bm, uv1, uv2, col, lo_in, wrap=False)

    # upper valve: ribbed dome from the umbo near the hinge, scalloped margin
    U0 = Vector((0.0, hinge_y + 0.16 * b, 0.0))

    def up_pt(phi, s, inset=1.0, dz=0.0, ribbed=True):
        rib = max(0.0, math.cos(ribs * (phi + math.pi * 0.5))) ** 4
        q = U0 + (outline(phi) - U0) * (s * inset * (1.0 + (0.05 * rib * s ** 3 if ribbed else 0.0)))
        h = dome * (1.0 - s ** 2.2)
        if ribbed:
            h += 0.011 * max(0.0, math.cos(ribs * (phi + math.pi * 0.5))) ** 4 * s ** 0.8
        return Vector((q.x, q.y, z_rim + h + dz))

    dome_rings = []
    for s in (1.0, 0.8, 0.6, 0.4, 0.2):
        dome_rings.append([(hinge(up_pt(phi, s)), _uv(u, 0.02 + 0.40 * s), (0.0, s), ext_col(up_pt(phi, s), 0.18 * (1.0 - s)) + (0.0,))
                           for phi, u in zip(phis, us)])
    add_quad_ring_strip(bm, uv1, uv2, col, dome_rings, wrap=False)
    umbo = up_pt(0.0, 0.0)
    add_fan(bm, uv1, uv2, col, (hinge(umbo), _uv(1.5, 0.02), (0.0, 0.0), ext_col(umbo, 0.2) + (0.0,)), dome_rings[-1])
    up_in = [[(hinge(up_pt(phi, 1.0, 0.965, -0.006, False)), _uv(u * 0.3, 0.47), (0.0, 1.0), margin + (0.0,)) for phi, u in zip(phis, us)],
             [(hinge(up_pt(phi, 0.86, 1.0, -0.012, False)), _uv(u * 0.3, 0.47), (0.0, 1.0), white + (0.0,)) for phi, u in zip(phis, us)]]
    rim = [(pt[0], _uv(u * 0.3, 0.47), pt[2], margin + (0.0,)) for pt, u in zip(dome_rings[0], us)]
    add_quad_ring_strip(bm, uv1, uv2, col, [rim, up_in[0]], wrap=False)
    add_quad_ring_strip(bm, uv1, uv2, col, up_in, wrap=False)

    # mantle across the gape: two orange lips (fringed, eyed) around a dark slit
    mantle = []
    for k, bulge, tv, c in ((0.0, 0.0, 0.55, lip_dark), (0.16, 0.7, 0.65, lip), (0.34, -0.8, 0.72, slit),
                            (0.66, -0.8, 0.78, slit), (0.84, 0.7, 0.85, lip), (1.0, 0.0, 0.95, lip_dark)):
        ring = []
        for i, (phi, u) in enumerate(zip(phis, us)):
            A, B = lo_in[1][i][0], up_in[1][i][0]
            out = outline(phi) - C0
            out.z = 0.0
            out.normalize()
            ring.append((A.lerp(B, k) + out * (bulge * 0.22 * (B - A).length), _uv(u * 1.3, tv), (0.0, 0.5), c + (0.0,)))
        mantle.append(ring)
    add_quad_ring_strip(bm, uv1, uv2, col, mantle, wrap=False)

    # flattened spines along the ribs of the upper valve, longer towards the margin
    up_axis = Vector((0.0, 0.0, 1.0))
    for m in range(ribs):
        phi = -math.pi * 0.5 + math.tau * m / ribs
        if math.sin(phi) < -0.55:
            continue
        radial = outline(phi) - U0
        radial.z = 0.0
        radial.normalize()
        broad = up_axis.cross(radial).normalized()
        for s in (0.62, 0.82, 0.97):
            if rng.random() < 0.25:
                continue
            el = math.radians(36.0 - 24.0 * s)
            d = radial * math.cos(el) + up_axis * math.sin(el)
            ln = (0.012 + 0.032 * s ** 1.5) * rng.uniform(0.7, 1.25) * (1.0 if variant == 0 else 1.15)
            base = up_pt(phi, s) - up_axis * 0.002
            add_spine(bm, uv1, uv2, col, hinge(base), _rot_x(base + d, hinge_y, z_rim, gape) - hinge(base),
                      _rot_x(base + broad, hinge_y, z_rim, gape) - hinge(base), ln, 0.006 + 0.006 * s,
                      _mix(shell[0], shell[1], 0.6), tip, curl=0.35, flat=0.35)
    # shorter spines jutting from the rim of the cemented valve
    for m in range(ribs):
        phi = -math.pi * 0.5 + math.tau * (m + 0.5) / ribs
        if math.sin(phi) < -0.4 or rng.random() < 0.35:
            continue
        radial = outline(phi) - C0
        radial.z = 0.0
        radial.normalize()
        add_spine(bm, uv1, uv2, col, low(phi, 0.985, z_rim * 0.62), radial - up_axis * 0.14, up_axis.cross(radial),
                  rng.uniform(0.018, 0.03), 0.0045, ext_col(low(phi, 1.0, z_rim * 0.6), 0.1), tip, curl=-0.1)

    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0004)
    finish_and_export(ob, me, bm, f"spondylus_{variant}.glb")


OYSTER_R = 0.20                  # half the width of a valve
OYSTER_HINGE = -0.80 * OYSTER_R  # where its straight hinge cuts the round outline


def _oyster_rim(phi):
    ear = max(0.0, -math.sin(phi)) ** 3
    x = OYSTER_R * math.cos(phi) * (1.0 + (0.24 if math.cos(phi) > 0.0 else 0.12) * ear)
    y = OYSTER_R * 1.04 * math.sin(phi) + 0.04 * OYSTER_R
    rag = 1.0 + 0.025 * math.sin(phi * 23.0) * max(0.0, math.sin(phi) + 0.3)   # worn flaky edge
    return Vector((x * rag, max(y * rag, OYSTER_HINGE), 0.0))


def _oyster_shade(s):
    return (0.74 + 0.26 * s,) * 3 + (0.0,)


def _oyster_angles(n):
    """Angles round the valve from the hinge, and their texture u."""
    return [-math.pi * 0.5 + math.tau * i / n for i in range(n + 1)], [2.0 * i / n for i in range(n + 1)]


def _oyster_dish(bm, uv1, uv2, col, n, outside, inside):
    """The lower valve, a flat dish with its nacre up: rings (size, height) of
    the outside from the rim in, and of the inside."""
    phis, us = _oyster_angles(n)

    def at(phi, s, z):
        q = _oyster_rim(phi) * s
        return Vector((q.x, q.y, z))

    outer = [[(at(phi, s, z), _uv(u, 0.02 + 0.44 * s), (0.0, s), _oyster_shade(s)) for phi, u in zip(phis, us)] for s, z in outside]
    add_quad_ring_strip(bm, uv1, uv2, col, outer, wrap=False)
    add_fan(bm, uv1, uv2, col, (Vector((0.0, 0.0, outside[-1][1] - 0.001)), _uv(1.0, 0.02), (0.0, 0.0), _oyster_shade(0.0)), outer[-1])
    inner = [[(at(phi, s, z), _uv(u, 0.52 + 0.44 * s), (0.0, s), _oyster_shade(0.7 + 0.3 * s)) for phi, u in zip(phis, us)] for s, z in inside]
    add_quad_ring_strip(bm, uv1, uv2, col, inner, wrap=False)
    add_fan(bm, uv1, uv2, col, (Vector((0.0, 0.0, inside[-1][1] - 0.001)), _uv(1.0, 0.52), (0.0, 0.0), _oyster_shade(0.7)), inner[-1])
    add_quad_ring_strip(bm, uv1, uv2, col, [[(p[0], _uv(u, 0.975), p[2], p[3]) for p, u in zip(outer[0], us)],
                                            [(p[0], _uv(u, 0.975), p[2], p[3]) for p, u in zip(inner[0], us)]], wrap=False)


def _ulva_sheet(bm, uv1, uv2, col, rng, k, az, lean, curl, size, n_a, n_r, open_=0.66, stalk=0.0, foot=0.010):
    """Blade k of the sheet (_ulva_blade), growing from the origin toward az. The film grows
    faster at its rim than at its foot, and what is too long there goes into folds, small ones
    on large ones. lean: how far from upright it starts, curl: how much farther it hangs out at
    the rim, open_: how much of its flat angle is left. With stalk its gathered foot goes on
    that far under the origin."""
    half, outline = _ulva_blade(k)
    z_up, out = Vector((0.0, 0.0, 1.0)), Vector((math.cos(az), math.sin(az), 0.0))
    side = z_up.cross(out)
    ph = rng.uniform(0.0, math.tau, 8)
    f1, f2, f3 = rng.uniform(5.6, 7.2), rng.uniform(12.5, 15.0), rng.uniform(25.0, 29.0)
    cup, shade, twist = rng.uniform(-0.10, 0.45), rng.uniform(0.86, 1.05), rng.uniform(-0.8, 0.8)
    thetas = [half * (2.0 * i / n_a - 1.0) for i in range(n_a + 1)]
    reach = [float(outline(t)) * 1.03 for t in thetas]
    at = [out * foot + side * (0.35 * foot * math.sin(t)) for t in thetas]
    ox, oy = (k % 2 + 0.5) / 2.0, (k // 2 + 0.03) / 4.0
    rows = []

    def row(points, r):
        ring = []
        for i, t in enumerate(thetas):
            rho = r * reach[i]
            sh = shade * (0.62 + 0.38 * _smooth(0.0, 0.55, rho))
            ring.append((points[i], (ox + 0.5 * ULVA_REACH * rho * math.sin(t), oy + 0.5 * ULVA_REACH * rho * math.cos(t)),
                         (0.85 * rho ** 1.3, max(rho, 0.01)), (sh, sh, sh * 0.96, 0.0)))
        rows.append(ring)

    if stalk > 0.0:                                        # gathered in the fist
        for q in (0.0, 0.5):
            row([out * (foot * (0.5 + 0.5 * q)) + side * (0.011 * math.sin(t) * (0.7 + 0.3 * q)) + z_up * (stalk * (q - 1.0)) for t in thetas], 0.06 + 0.04 * q)
    r0 = 0.10 if stalk > 0.0 else 0.04
    last = r0
    for j in range(n_r + 1):
        r = r0 + (1.0 - r0) * (j / n_r) ** 0.88
        pts = []
        for i, t in enumerate(thetas):
            rho, a = r * reach[i], t * open_
            hang = lean + curl * (0.5 * (r + last)) ** 1.6
            u = z_up * math.cos(hang) + out * math.sin(hang)
            f0 = out * math.cos(hang) - z_up * math.sin(hang)
            f = f0 * math.cos(twist * r) - side * math.sin(twist * r)
            d = u * math.cos(a) + (side * math.cos(twist * r) + f0 * math.sin(twist * r)) * math.sin(a)
            at[i] = at[i] + (d - f * (cup * math.sin(a) ** 2)) * ((r - last) * reach[i] * size)
            big = math.sin(f1 * t + ph[0] + 1.3 * rho) + 0.45 * math.sin(0.52 * f1 * t + ph[1])
            small = math.sin(f2 * t + ph[2] + 2.0 * math.sin(2.2 * t + ph[3]) - 1.5 * rho)
            tiny = math.sin(f3 * t + ph[4] + 2.5 * math.sin(3.1 * t + ph[5]))
            edge = abs(t / half) ** 2.2                    # its two sides are as ruffled as its top
            flank = math.sin(9.5 * rho + ph[6 if t < 0.0 else 7]) + 0.5 * math.sin(21.0 * rho + ph[5])
            pts.append(at[i] + f * (size * (0.17 * rho ** 1.6 * big + 0.075 * rho ** 2.6 * small + 0.040 * r ** 5.0 * tiny + 0.085 * edge * rho ** 0.8 * flank))
                       + d * (size * (0.045 * rho ** 2.5 * math.cos(f2 * t + ph[2]) + 0.020 * r ** 5.0 * math.cos(f3 * t + ph[4]))))
        row(pts, r)
        last = r
    add_quad_ring_strip(bm, uv1, uv2, col, rows, wrap=False)


def build_ulva(variant):
    """Sea lettuce, the green alga one eats: a tuft of broad, ruffled films thin enough for the
    light to go through, from one small holdfast on the rock, some 35 cm across. UV2.x = sway
    weight (0 at the holdfast, 1 at the rims)."""
    rng = np.random.default_rng(13300 + variant * 37)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"ulva_{variant}")
    n = 9
    for i in range(n):
        q = i / (n - 1.0)                                  # from the heart of the tuft outwards
        _ulva_sheet(bm, uv1, uv2, col, rng, i % 8, i * 2.39996 + rng.uniform(-0.25, 0.25), 0.10 + 0.95 * q + rng.uniform(-0.10, 0.10),
                    rng.uniform(0.35, 0.95), rng.uniform(0.155, 0.215) * (1.0 - 0.12 * abs(q - 0.5)), 64, 10, rng.uniform(0.64, 0.92))
    finish_and_export(ob, me, bm, f"ulva_{variant}.glb")


# what the diver's hand brings to the mouth (DiverArms.eat_gesture), at its real
# size and ready to hold: Blender's -Y (Godot's +Z) faces the diver
def build_oyster_held(variant):
    """The lower valve of a pearl oyster, 10 cm, its lip towards the diver."""
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"oyster_held_{variant}")
    _oyster_dish(bm, uv1, uv2, col, 92, ((1.0, 0.034), (0.90, 0.020), (0.74, 0.004), (0.48, -0.009), (0.2, -0.014)),
                 ((0.965, 0.031), (0.88, 0.024), (0.72, 0.010), (0.46, 0.000), (0.2, -0.004)))
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0004)
    _hand_size(bm)
    finish_and_export(ob, me, bm, f"oyster_held_{variant}.glb")


def build_oyster_meat(variant):
    """What is eaten from it: the plump cream belly, the pale adductor muscle
    beside it, grey gills in fine folds along the lip and, all round, the dark
    ruffled skirt of the mantle."""
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"oyster_meat_{variant}")
    n = 84
    phis, us = _oyster_angles(n)
    belly, muscle = Vector((0.022, -0.012, 0.0)), Vector((-0.062, -0.050, 0.0))

    def point(phi, s, u):
        wob = 1.0 + 0.07 * math.sin(2.0 * phi + 0.9) + 0.05 * math.sin(3.0 * phi + 2.2) + 0.03 * math.sin(5.0 * phi)
        q = _oyster_rim(phi) * (0.74 * s * wob)
        r = q.length / OYSTER_R
        skirt = _smooth(0.70, 0.80, s)
        wave = math.sin(13.0 * phi + 1.6 * math.sin(3.0 * phi + 0.5))
        lump = _vnoise3(Vector((q.x * 30.0, q.y * 30.0, 3.0)), 41) - 0.5
        b = max(0.0, 1.0 - ((q - belly).length / 0.098) ** 2.4) ** 0.7
        m = max(0.0, 1.0 - ((q - muscle).length / 0.040) ** 3.0) ** 0.6
        gills = _smooth(0.16, 0.5, math.sin(phi)) * _smooth(0.40, 0.52, s) * (1.0 - skirt)
        fold = math.sin(phi * 42.0)
        z = 0.030 * _smooth(0.2, 1.0, r) + 0.008 * (1.0 - s)          # lies in the dish
        z += (0.052 * b * (1.0 - 0.55 * gills) + 0.012 * lump + 0.0035 * gills * fold) * (1.0 - skirt)
        z = max(z, 0.030 * _smooth(0.2, 1.0, r) + 0.040 * m) if m > 0.0 else z
        z += skirt * (0.011 + 0.0075 * wave * _smooth(0.78, 1.0, s))
        crease = math.exp(-((s - 0.72) / 0.05) ** 2) * 0.8 + math.exp(-(((q - muscle).length - 0.043) / 0.007) ** 2) * 0.7
        c = _mix((0.80, 0.69, 0.53), (0.97, 0.90, 0.77), b)
        c = _mix(c, (0.56, 0.50, 0.43), gills * (0.62 + 0.38 * fold))
        c = _mix(c, (0.98, 0.93, 0.86), _smooth(0.15, 0.6, m))
        c = _mix(c, (0.36, 0.29, 0.22), min(1.0, crease) * (1.0 - skirt) * 0.8)
        c = _mix(c, _mix((0.10, 0.09, 0.09), (0.46, 0.39, 0.32), 0.5 + 0.5 * wave), skirt)
        return Vector((q.x, q.y, z)), _uv(u, s), (0.0, s), c + (0.0,)

    rings = [[point(phi, s, u) for phi, u in zip(phis, us)] for s in (1.0, 0.93, 0.86, 0.79, 0.73, 0.66, 0.57, 0.47, 0.36, 0.24, 0.12)]
    add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=False)
    add_fan(bm, uv1, uv2, col, point(0.0, 0.0, 1.0), rings[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0004)
    _hand_size(bm)
    finish_and_export(ob, me, bm, f"oyster_meat_{variant}.glb", facing=(0, 0, 1))


def _hand_size(bm):
    """A 40 cm seabed oyster to 10 cm, turned so that its lip faces the diver."""
    bmesh.ops.scale(bm, vec=(0.25, 0.25, 0.25), verts=bm.verts[:])
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi, 3, 'Z'), verts=bm.verts[:])


def build_ulva_held(variant):
    """A handful of sea lettuce: the blades gathered where the fist holds them (4 cm under the
    origin) and fanning out over it."""
    rng = np.random.default_rng(13900 + variant * 37)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"ulva_held_{variant}")
    for i in range(8):
        q = 1.0 - i / 7.0                                  # the first ones hang outwards, the last stand in the middle
        _ulva_sheet(bm, uv1, uv2, col, rng, (i * 3 + 1) % 8, i * 2.39996 + rng.uniform(-0.2, 0.2), 0.12 + 0.62 * q, rng.uniform(0.25, 0.60),
                    rng.uniform(0.088, 0.112), 56, 10, rng.uniform(0.50, 0.66), stalk=0.045, foot=0.004)
    finish_and_export(ob, me, bm, f"ulva_held_{variant}.glb")


# ------------------------------------------------------------------------------
# 6. GALÁPAGOS PAVONA / PORITES LUMPY CORAL MOUND (exact silhouette of Photo 5!)
# ------------------------------------------------------------------------------
def build_reef_mound(variant):
    """Broad, low-to-medium terraced lumpy boulder-coral colony (Pavona clavus).
    Overlapping rounded bumpy domes with flanged overhanging skirt rims that turn
    volcanic rocks & seabed shelves into authentic Galápagos coral reefs.
    """
    rng = np.random.default_rng(11000 + variant * 67)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"reef_mound_{variant}")

    # 3-4 overlapping broad flanged Pavona mounds
    domes = [
        (Vector((0.0, 0.0, 0.0)), 1.35 if variant == 0 else 1.55, 0.78 if variant == 0 else 0.88),
        (Vector((0.82, 0.48, -0.05)), 0.88, 0.56),
        (Vector((-0.78, -0.40, -0.06)), 0.82, 0.50),
    ]
    if variant == 1:
        domes.append((Vector((0.25, -0.88, -0.08)), 0.76, 0.46))

    for di, (center, rad, h_max) in enumerate(domes):
        ph = rng.uniform(0, 10.0)
        # 1,500 triangles at most for four domes: few rings, bunched where the
        # profile turns (the crown, the flared rim, the lip)
        n_lon = 22
        lats = [0.0, 0.16, 0.32, 0.47, 0.6, 0.7, 0.78, 0.89, 1.0]
        rings = []
        # the texture is laid from the crown outwards, as long down each side as the side
        # itself: the same size all over, where turns of phi drew it out into hair
        run = [0.0] * n_lon
        # Profile goes from crown down bumpy sloping sides, flaring into an undulating skirt lip + shaded underside!
        for t in lats:   # 0 = crown, 0.78 = wide flanged rim, 1.0 = tucked dark underside
            ring = []
            for jl in range(n_lon):
                phi = (jl / float(n_lon)) * math.tau
                # Organic lumpy Pavona pillow nodules across the dome surface
                knobs = (
                    0.10 * math.sin(phi * 5.0 + t * 9.0 + ph) * math.sin(t * math.pi)
                    + 0.07 * math.cos(phi * 8.0 - t * 6.0 + ph * 1.4)
                )
                lobe = 1.0 + 0.14 * math.sin(phi * 3.0 + ph) * min(1.0, t * 1.5)
                if t <= 0.78:
                    tr = t / 0.78
                    # Broad bell / flared volcano-dome profile (exact Photo 5 shape!)
                    r_xy = rad * (0.04 + 0.96 * (tr ** 0.78)) * lobe * (1.0 + knobs)
                    z = h_max * (1.0 - (tr ** 1.35)) + h_max * 0.14 * knobs + 0.06
                    # Slight flared shelf edge near rim
                    if tr > 0.75:
                        r_xy += rad * 0.10 * ((tr - 0.75) / 0.25)
                        z += 0.04 * math.sin(phi * 6.0 + ph) * ((tr - 0.75) / 0.25)
                    ao = 0.52 + 0.48 * (1.0 - tr * 0.45) + 0.12 * knobs
                else:
                    # Dark shaded undercut lip tucking beneath the coral plate
                    tu = (t - 0.78) / 0.22
                    r_xy = rad * (1.06 - 0.62 * tu) * lobe
                    z = 0.06 - 0.18 * tu
                    ao = 0.56 - 0.34 * tu
                ao = max(0.18, min(1.0, ao))
                pos = center + Vector((math.cos(phi) * r_xy, math.sin(phi) * r_xy, z))
                run[jl] += (pos - rings[-1][jl][0]).length if rings else math.hypot(pos.x - center.x, pos.y - center.y)
                uv = (ph + math.cos(phi) * run[jl] * 1.9, math.sin(phi) * run[jl] * 1.9)
                ring.append((pos, uv, (0.0, max(0.0, 1.0 - t)), (ao, ao * 0.96, ao * 0.90, 0.0)))
            rings.append(ring)
        add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True, seam=False)
    finish_and_export(ob, me, bm, f"reef_mound_{variant}.glb")


# ------------------------------------------------------------------------------
# 7. GALÁPAGOS BLACK LONG-SPINED SEA URCHIN CLUSTER (inspired by spined_sea_coral!)
# ------------------------------------------------------------------------------
def build_urchin_cluster(variant):
    """Authentic Galápagos black reef sea urchins (Diadema mexicanum) tucked in rock crevices."""
    rng = np.random.default_rng(13000 + variant * 43)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"urchin_cluster_{variant}")

    n_urchins = 2 + variant
    offsets = [Vector((0.0, 0.0, 0.0)), Vector((0.36, 0.22, -0.02)), Vector((-0.28, 0.30, -0.03))][:n_urchins]
    for ui, off in enumerate(offsets):
        scale = rng.uniform(0.82, 1.15) if ui > 0 else 1.0
        r_body = 0.11 * scale
        # dark hemispherical urchin test
        n_lat, n_lon = 6, 10
        rings = []
        for il in range(n_lat + 1):
            th = (il / float(n_lat)) * (math.pi * 0.65)
            ring = []
            for jl in range(n_lon):
                phi = (jl / float(n_lon)) * math.tau
                pos = off + Vector((math.sin(th) * math.cos(phi) * r_body, math.sin(th) * math.sin(phi) * r_body, math.cos(th) * r_body * 0.72 + 0.03))
                ring.append((pos, (jl / float(n_lon), il / float(n_lat)), (0.0, 0.1), (0.28, 0.24, 0.32, 0.0)))
            rings.append(ring)
        add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True)

        # 36 slender radiating tapered needle spines
        golden = math.pi * (3.0 - math.sqrt(5.0))
        n_sp = 36
        for si in range(n_sp):
            z = 0.08 + (si + 0.5) / float(n_sp) * 0.90
            r = math.sqrt(max(0.0, 1.0 - z * z))
            th = golden * si + rng.uniform(-0.12, 0.12)
            d = Vector((math.cos(th) * r, math.sin(th) * r, z)).normalized()
            L = rng.uniform(0.24, 0.42) * scale
            p0 = off + Vector((0, 0, 0.05)) + d * (r_body * 0.65)
            p1 = p0 + d * L
            add_tube_chain(
                bm, uv1, uv2, col,
                [p0, p1], [0.011 * scale, 0.002 * scale], 3,
                [(0.24, 0.20, 0.28, 0.0), (0.52, 0.46, 0.62, 0.0)],
                [(0.02, 0.1), (0.14, 1.0)], u_scale=3.0, cap_tip=True
            )
    finish_and_export(ob, me, bm, f"urchin_cluster_{variant}.glb")


# ------------------------------------------------------------------------------
# 8. GALÁPAGOS ALGAE: rock turf, Caulerpa, Sargassum and the Eisenia sea palm
# ------------------------------------------------------------------------------
def _path(base, d0, d1, length, segs):
    """Points from base along a line that turns from direction d0 to d1."""
    pts = [base.copy()]
    for k in range(segs):
        d = d0.lerp(d1, (k + 0.5) / segs).normalized()
        pts.append(pts[-1] + d * (length / segs))
    return pts


def _along(pts, f):
    """Point and unit tangent at fraction f of a polyline's length."""
    lens = [(pts[i + 1] - pts[i]).length for i in range(len(pts) - 1)]
    s = f * sum(lens)
    for i, seg_len in enumerate(lens):
        if s <= seg_len or i == len(lens) - 1:
            return pts[i].lerp(pts[i + 1], min(1.0, s / max(seg_len, 1e-6))), (pts[i + 1] - pts[i]).normalized()
        s -= seg_len


def _lerp4(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(4))


def _dome_normals(radius):
    """Normals of a low dome over a clump: its crossed cards then shade as one
    soft canopy instead of as flat planes facing every way."""
    return lambda p, fn: Vector((p.x / radius * 0.7, p.y / radius * 0.7, 1.0)).normalized()


def _bush_normals(centre_z):
    """Normals pointing out of a bush from a point on its axis, tilted up: its
    cards shade as one rounded mass, never with dark backs."""
    return lambda p, fn: ((p - Vector((0.0, 0.0, centre_z))).normalized() + Vector((0.0, 0.0, 0.7))).normalized()


def add_card(bm, uv1, uv2, col, pts, side, half_w, rect, cols, flex=(0.0, 1.0), grow=None):
    """A strip of quads along pts, half_w to each side along side, mapped to
    the atlas rectangle rect = (u0, v0, u1, v1) with the root at v0."""
    u0, v0, u1, v1 = rect
    n = len(pts) - 1
    rings = []
    for k, p in enumerate(pts):
        t = k / float(n)
        fl = flex[0] + (flex[1] - flex[0]) * t ** 1.2
        g = t if grow is None else grow[k]
        c = _lerp4(cols[0], cols[1], t)
        v = v0 + (v1 - v0) * t
        rings.append([(p - side * half_w, (u0, v), (fl, g), c), (p + side * half_w, (u1, v), (fl, g), c)])
    add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=False)


def add_stem(bm, uv1, uv2, col, pts, radii, sides, cols, flex, grow, strip):
    """A tube along pts (its frame carried along, so it never twists) textured
    with the solid strip (u0, u1) of an atlas."""
    su0, su1 = strip
    n = len(pts) - 1
    rings = []
    a_prev = None
    for i, p in enumerate(pts):
        tan = (pts[min(i + 1, n)] - pts[max(i - 1, 0)]).normalized()
        if a_prev is None:
            a_vec = _frame(tan)[0]
        else:
            a_vec = (a_prev - tan * a_prev.dot(tan)).normalized()
        b_vec = tan.cross(a_vec).normalized()
        a_prev = a_vec
        t = i / float(n)
        rings.append([(p + (a_vec * math.cos(math.tau * s / sides) + b_vec * math.sin(math.tau * s / sides)) * radii[i],
                       (su0 + (su1 - su0) * s / sides, 0.1 + 0.8 * t), (flex[i], grow[i]), cols[i]) for s in range(sides)])
    add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True)


def build_rock_algae_turf(variant):
    """A low, dense patch of turf on a dome that hugs a rounded boulder: tufts
    of red and olive-brown filaments, green threads and forked Dictyota as
    crossed cards, each kind growing in clusters of its own."""
    rng = np.random.default_rng(15000 + variant * 67)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"rock_algae_turf_{variant}")
    R = 0.85 if variant == 0 else 1.0
    n = 96 if variant == 0 else 100
    weights = (0.22, 0.42, 0.26, 0.10) if variant == 0 else (0.34, 0.38, 0.08, 0.20)   # red, olive, green, Dictyota
    seeds = []
    for _ in range(6):
        a, r = rng.uniform(0.0, math.tau), math.sqrt(rng.uniform()) * R
        seeds.append((math.cos(a) * r, math.sin(a) * r, int(rng.choice(4, p=weights))))
    for i in range(n):
        a = i * 2.39996 + rng.uniform(-0.3, 0.3)
        r = min(R, math.sqrt((i + 0.5) / n) * R * rng.uniform(0.92, 1.05))
        x, y = math.cos(a) * r, math.sin(a) * r
        kind = min(seeds, key=lambda sd: (sd[0] - x) ** 2 + (sd[1] - y) ** 2)[2]
        if rng.uniform() < 0.22:
            kind = int(rng.choice(4, p=weights))
        out = Vector((x, y, 0.0)).normalized() if r > 1e-3 else Vector((1.0, 0.0, 0.0))
        up = (Vector((0.0, 0.0, 1.0)) + out * rng.uniform(0.0, 0.35) * (r / R)).normalized()
        h = (0.11 + 0.12 * (1.0 - (r / R) ** 1.5)) * rng.uniform(0.75, 1.25)
        base = Vector((x, y, -0.13 * (r / R) ** 1.8 - 0.03))
        b = rng.uniform(0.8, 1.05)
        cols = ((0.42 * b, 0.40 * b, 0.38 * b, 0.0), (b, b, b, 0.0))
        cu, cvv = TURF_CELLS[kind]
        rect = (cu + 0.01, cvv + 0.004, cu + 0.49, cvv + 0.49)
        yaw = rng.uniform(0.0, math.pi)
        for j in range(2):
            sd = Vector((math.cos(yaw + j * math.pi * 0.5), math.sin(yaw + j * math.pi * 0.5), 0.0))
            sd = (sd - up * sd.dot(up)).normalized()
            tip_d = (up + out * 0.3 + sd * rng.uniform(-0.15, 0.15)).normalized()
            add_card(bm, uv1, uv2, col, _path(base, up, tip_d, h, 1), sd, h * 0.62, rect, cols)
    finish_and_export(ob, me, bm, f"rock_algae_turf_{variant}.glb", normals=_dome_normals(R))


def build_caulerpa(variant):
    """Caulerpa: a closed carpet of upright fronds over the pale stolons that
    creep along the ground, feathers (C. sertularioides, variant 0) or bunches
    of green grapes (C. racemosa, variant 1). The fronds stand close enough to
    hide the ground in the heart of the patch and thin out along the runners,
    which show round its edge."""
    rng = np.random.default_rng(14000 + variant * 73)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"caulerpa_{variant}")
    R = 0.52
    grapes = variant == 1

    def ground(x, y):
        return 0.006 - 0.05 * (math.hypot(x, y) / R) ** 2

    def frond(x, y, h, lean, pair=False):
        p = Vector((x, y, ground(x, y) - 0.012))
        up = (Vector((0.0, 0.0, 1.0)) + lean).normalized()
        b = rng.uniform(0.80, 1.06)
        cols = ((0.34 * b, 0.36 * b, 0.33 * b, 0.0), (b, b, b * 0.98, 0.0))
        yaw = rng.uniform(0.0, math.pi)
        sd = Vector((math.cos(yaw), math.sin(yaw), 0.0))
        k = 2 if grapes else 0
        cu0, cu1 = (CAULERPA_COLS[k][0], CAULERPA_COLS[k + 1][1]) if pair else CAULERPA_COLS[k + int(rng.integers(2))]
        tip_d = (up + lean * 1.3 + sd.cross(up) * rng.uniform(-0.3, 0.3)).normalized()
        add_card(bm, uv1, uv2, col, _path(p, up, tip_d, h, 1 if grapes else 2), sd,
                 h * (0.62 if grapes else 0.56) * (cu1 - cu0 - 0.008) / 0.973, (cu0 + 0.004, 0.012, cu1 - 0.004, 0.985), cols)

    # the carpet: fronds packed over a lobed patch, tallest in its heart
    ph = rng.uniform(0.0, math.tau)
    n = 140 if grapes else 90
    for i in range(n):
        a = i * 2.39996 + rng.uniform(-0.25, 0.25)
        r = 0.66 * R * math.sqrt((i + 0.5) / n) * (1.0 + 0.22 * math.sin(3.0 * a + ph) + 0.10 * math.sin(5.0 * a - ph))
        out = Vector((math.cos(a), math.sin(a), 0.0))
        lean = out * (0.45 * (r / R)) + Vector((rng.uniform(-0.22, 0.22), rng.uniform(-0.22, 0.22), 0.0))
        h = (rng.uniform(0.11, 0.19) if grapes else rng.uniform(0.17, 0.28)) * (1.0 - 0.35 * r / R)
        frond(out.x * r, out.y * r, h, lean, True)
    # the runners leave the patch, a few small fronds along each
    for si in range(4):
        a = si * math.tau / 4 + rng.uniform(-0.35, 0.35)
        turn = rng.uniform(-0.9, 0.9)
        pts = [Vector((math.cos(a) * 0.45 * R, math.sin(a) * 0.45 * R, 0.0))]
        for _k in range(3):
            a += turn / 3.0
            q = pts[-1] + Vector((math.cos(a), math.sin(a), 0.0)) * (R * 0.6 / 3.0)
            pts.append(q)
        for q in pts:
            q.z = ground(q.x, q.y)
        m = len(pts)
        add_stem(bm, uv1, uv2, col, pts, [0.0075] * m, 3, [(0.62, 0.62, 0.58, 0.0)] * m, [0.0] * m, [0.0] * m, CAULERPA_STOLON)
        for f in (0.45, 0.68, 0.9):
            p, _tan = _along(pts, f)
            frond(p.x, p.y, rng.uniform(0.07, 0.11) if grapes else rng.uniform(0.09, 0.15),
                  Vector((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 0.0)))
    finish_and_export(ob, me, bm, f"caulerpa_{variant}.glb", normals=_dome_normals(R * 1.2))


def build_sargassum(variant):
    """Sargassum: a bushy brown alga on a small holdfast, a few long wiry axes
    set all along with leafy branchlets whose air bladders hold it upright and
    swaying. Variant 1 is taller and laxer, with fewer axes."""
    rng = np.random.default_rng(16000 + variant * 79)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"sargassum_{variant}")
    n_ax = 5 if variant == 0 else 4
    lengths = (0.55, 0.85) if variant == 0 else (0.80, 1.10)
    top_h = lengths[1] + 0.1
    stem_c = (0.86, 0.82, 0.72, 0.0)
    add_stem(bm, uv1, uv2, col, [Vector((0.0, 0.0, -0.03)), Vector((0.0, 0.0, 0.012)), Vector((0.0, 0.0, 0.07))],
             [0.038, 0.02, 0.012], 5, [stem_c] * 3, [0.0] * 3, [0.0, 0.0, 0.05], SARGASSUM_STEM)
    z_up = Vector((0.0, 0.0, 1.0))
    for ai in range(n_ax):
        az = ai * math.tau / n_ax + rng.uniform(-0.4, 0.4)
        out = Vector((math.cos(az), math.sin(az), 0.0))
        tilt = math.radians(rng.uniform(10.0, 26.0))
        d0 = (z_up * math.cos(tilt) + out * math.sin(tilt)).normalized()
        d1 = (z_up * math.cos(tilt * 1.7) + out * math.sin(tilt * 1.7)).normalized()
        length = rng.uniform(*lengths)
        segs = 8
        wob = rng.uniform(0.0, math.tau)
        pts = [Vector((0.0, 0.0, 0.06)) + out * 0.008]
        for k in range(segs):
            t = (k + 0.5) / segs
            d = (d0.lerp(d1, t) + Vector((math.cos(wob + t * 5.0), math.sin(wob + t * 4.0), 0.0)) * 0.08).normalized()
            pts.append(pts[-1] + d * (length / segs))
        add_stem(bm, uv1, uv2, col, pts, [0.0048 - 0.0022 * k / segs for k in range(segs + 1)], 3, [stem_c] * (segs + 1),
                 [0.08 + 0.55 * (k / segs) ** 1.1 for k in range(segs + 1)], [p.z / top_h for p in pts], SARGASSUM_STEM)
        nb = 13 if variant == 0 else 14
        for j in range(nb):
            f = 0.1 + 0.88 * j / (nb - 1)
            p, tan = _along(pts, min(f, 0.999))
            fl = 0.08 + 0.55 * f ** 1.1
            phi = j * 2.4 + ai * 1.3
            radial = Vector((math.cos(phi), math.sin(phi), 0.0))
            radial = (radial - tan * radial.dot(tan)).normalized()
            ang = math.radians(rng.uniform(40.0, 56.0))
            cd = (tan * math.cos(ang) + radial * math.sin(ang)).normalized()
            sd = cd.cross(radial).normalized()
            tw = rng.uniform(-0.6, 0.6)
            sd = (sd * math.cos(tw) + cd.cross(sd) * math.sin(tw)).normalized()
            lc = rng.uniform(0.2, 0.28) * (1.0 - 0.3 * f)
            cu0, cu1 = SARGASSUM_CELLS[int(rng.integers(2))]
            b = rng.uniform(0.85, 1.05)
            cpts = _path(p, cd, (cd + tan * 0.35).normalized(), lc, 2)
            add_card(bm, uv1, uv2, col, cpts, sd, lc * 0.5 * (cu1 - cu0 - 0.01) / 0.98, (cu0 + 0.005, 0.01, cu1 - 0.005, 0.99),
                     ((0.7 * b, 0.68 * b, 0.62 * b, 0.0), (b, b, b, 0.0)), flex=(fl, min(1.0, fl + 0.35)),
                     grow=[q.z / top_h for q in cpts])
    finish_and_export(ob, me, bm, f"sargassum_{variant}.glb", normals=_bush_normals(top_h * 0.4))


def add_eisenia_blade(bm, uv1, uv2, col, base, d0, d1, length, half_w, ph, flex0, tint, top_h):
    """One corrugated blade: a narrow stalk, a broad middle, a pointed tip;
    its margins ruffled and a shallow V across it."""
    segs = 6
    pts = _path(base, d0, d1, length, segs)
    side0 = d0.cross(Vector((0.0, 0.0, 1.0)))
    side0 = side0.normalized() if side0.length > 1e-4 else Vector((1.0, 0.0, 0.0))
    rings = []
    for k, p in enumerate(pts):
        t = k / float(segs)
        tan = (pts[min(k + 1, segs)] - pts[max(k - 1, 0)]).normalized()
        side = (side0 - tan * side0.dot(tan)).normalized()
        nrm = side.cross(tan).normalized()
        w = half_w * (0.16 + 0.84 * math.sin(math.pi * min(1.0, t * 1.12)) ** 0.55) * (1.0 - 0.3 * t)
        if k == segs:
            w = half_w * 0.05
        ruf = math.sin(t * 15.0 + ph) * half_w * 0.22 * min(1.0, t * 3.0)
        fl = flex0 + (1.0 - flex0) * t ** 1.1
        g = max(0.0, p.z) / top_h
        shade = 0.72 + 0.28 * min(1.0, t * 2.5)
        c = (tint[0] * shade, tint[1] * shade, tint[2] * shade, 0.0)
        rings.append([(p - side * w + nrm * ruf, (0.0, t), (fl, g), c),
                      (p + nrm * (half_w * 0.1), (EISENIA_BLADE_U * 0.5, t), (fl * 0.9, g), c),
                      (p + side * w - nrm * ruf, (EISENIA_BLADE_U, t), (fl, g), c)])
    add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=False)


def _eisenia_plant(bm, uv1, uv2, col, rng, base, stipe_h, blades, blade_len, haptera, top_h):
    """One sea palm: a branched holdfast, an upright stipe and, at its top,
    two short arms fringed with blades that arch out and droop."""
    z_up = Vector((0.0, 0.0, 1.0))
    c_low, c_high = (0.72, 0.68, 0.62, 0.0), (0.95, 0.92, 0.86, 0.0)
    for i in range(haptera):
        a = i * math.tau / haptera + rng.uniform(-0.3, 0.3)
        o = Vector((math.cos(a), math.sin(a), 0.0))
        reach = rng.uniform(0.12, 0.17) * stipe_h ** 0.5
        pts = [base + Vector((0.0, 0.0, 0.07)), base + o * reach * 0.45 + Vector((0.0, 0.0, 0.02)),
               base + o * reach + Vector((0.0, 0.0, -0.04))]
        add_stem(bm, uv1, uv2, col, pts, [0.022, 0.016, 0.009], 4, [c_low] * 3, [0.0] * 3, [0.0] * 3, EISENIA_STIPE)
    segs = 8
    lean = Vector((rng.uniform(-1.0, 1.0), rng.uniform(-1.0, 1.0), 0.0)).normalized() * rng.uniform(0.04, 0.09) * stipe_h
    ph = rng.uniform(0.0, math.tau)
    pts = [base + z_up * (stipe_h * k / segs) + lean * (k / segs) ** 2
           + Vector((math.sin(k * 0.7 + ph), math.cos(k * 0.6 + ph), 0.0)) * 0.012 for k in range(segs + 1)]
    add_stem(bm, uv1, uv2, col, pts, [0.044 - 0.016 * k / segs for k in range(segs + 1)], 6,
             [_lerp4(c_low, c_high, k / segs) for k in range(segs + 1)], [0.12 * (k / segs) ** 2 for k in range(segs + 1)],
             [max(0.0, p.z) / top_h for p in pts], EISENIA_STIPE)
    top = pts[-1]
    az = rng.uniform(0.0, math.tau)
    for arm_side in (1.0, -1.0):
        o = Vector((math.cos(az), math.sin(az), 0.0)) * arm_side
        arm = _path(top, (o * 0.6 + z_up * 0.8).normalized(), (o * 0.9 + z_up * 0.2).normalized(), 0.2 * stipe_h ** 0.5, 4)
        add_stem(bm, uv1, uv2, col, arm, [0.027 - 0.01 * k / 4 for k in range(5)], 5, [c_high] * 5,
                 [0.12 + 0.1 * k / 4 for k in range(5)], [max(0.0, p.z) / top_h for p in arm], EISENIA_STIPE)
        perp = o.cross(z_up).normalized()
        for bi in range(blades + 1):
            f = 0.25 + 0.75 * bi / blades
            p, _tan = _along(arm, min(f, 0.999))
            if bi == blades:
                # the arm ends in a blade
                d0 = (o * 0.9 + z_up * 0.1).normalized()
                d1 = (o * 0.45 - z_up * 0.9).normalized()
            else:
                m = 1.0 if bi % 2 == 0 else -1.0
                spread = rng.uniform(0.35, 0.9)
                d0 = (o * (1.0 - spread * 0.6) + perp * m * spread - z_up * rng.uniform(0.05, 0.3)).normalized()
                d1 = (o * 0.25 + perp * m * spread * 0.35 - z_up * rng.uniform(1.0, 1.4)).normalized()
            tint = (rng.uniform(0.85, 1.0), rng.uniform(0.8, 0.95), rng.uniform(0.68, 0.85))
            add_eisenia_blade(bm, uv1, uv2, col, p, d0, d1, blade_len * rng.uniform(0.85, 1.15) * (0.75 + 0.35 * f),
                              rng.uniform(0.05, 0.068), rng.uniform(0.0, math.tau), 0.22, tint, top_h)


def build_eisenia(variant):
    """Eisenia galapagensis, the Galápagos sea palm: variant 0 one plant,
    variant 1 a tall one with a young one beside it."""
    rng = np.random.default_rng(17000 + variant * 83)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"eisenia_{variant}")
    if variant == 0:
        _eisenia_plant(bm, uv1, uv2, col, rng, Vector((0.0, 0.0, 0.0)), 0.95, 13, 0.5, 6, 1.25)
    else:
        _eisenia_plant(bm, uv1, uv2, col, rng, Vector((0.0, 0.0, 0.0)), 1.15, 12, 0.54, 6, 1.45)
        _eisenia_plant(bm, uv1, uv2, col, rng, Vector((0.36, -0.24, 0.0)), 0.5, 6, 0.34, 4, 1.45)
    finish_and_export(ob, me, bm, f"eisenia_{variant}.glb")



# ------------------------------------------------------------------------------
# 9. GALÁPAGOS STONY CORALS: Porites lobata, Pocillopora and laminar Pavona
# ------------------------------------------------------------------------------
def add_ring_grid(bm, uv1, uv2, col, rings):
    """Closed rings joined by quads. Each ring is a list of (pos, uv, uv2,
    rgba) whose last entry only gives the uv its first vertex takes where the
    ring closes, so a texture can repeat around it without a squeezed seam.
    Returns the vertices of each ring."""
    vr = [[bm.verts.new(pt[0]) for pt in ring[:-1]] for ring in rings]
    n = len(rings[0]) - 1
    for r in range(len(rings) - 1):
        for s in range(n):
            vs = (vr[r][s], vr[r][(s + 1) % n], vr[r + 1][(s + 1) % n], vr[r + 1][s])
            ds = (rings[r][s], rings[r][s + 1], rings[r + 1][s + 1], rings[r + 1][s])
            try:
                f = bm.faces.new(vs)
            except ValueError:
                continue
            for k, loop in enumerate(f.loops):
                loop[uv1].uv = ds[k][1]
                loop[uv2].uv = ds[k][2]
                loop[col] = srgb_to_linear(ds[k][3])
    return vr


def _face(bm, uv1, uv2, col, pts):
    """A triangle or quad of (vert, uv, uv2, rgba) corners."""
    try:
        f = bm.faces.new([p[0] for p in pts])
    except ValueError:
        return
    for k, loop in enumerate(f.loops):
        loop[uv1].uv = pts[k][1]
        loop[uv2].uv = pts[k][2]
        loop[col] = srgb_to_linear(pts[k][3])


def add_dome(bm, uv1, uv2, col, surf, theta_max, n_rings, n_equator, uv_per_rad):
    """A dome around +Z from an apex down to theta_max (radians from the top):
    rings whose vertex count follows their girth (no crowded pole), zipped
    with triangles. surf(theta, phi) -> (pos, uv2, rgba). The uv is the
    azimuthal-equidistant map of the dome (angle from the top times
    uv_per_rad, along the azimuth): a single chart, no seam, no pinched top."""
    def entry(th, ph):
        pos, u2, c = surf(th, ph)
        s = th * uv_per_rad
        return (ph, bm.verts.new(pos), (s * math.cos(ph), s * math.sin(ph)), u2, c)
    rings = [[entry(0.0, 0.0)]]
    for k in range(1, n_rings + 1):
        th = theta_max * k / n_rings
        n = max(6, int(round(n_equator * math.sin(th))))
        off = 0.5 * (k % 2)
        rings.append([entry(th, (j + off) / n * math.tau) for j in range(n)])
    for a, b in zip(rings[:-1], rings[1:]):
        na, nb = len(a), len(b)
        if na == 1:
            for j in range(nb):
                _face(bm, uv1, uv2, col, [a[0][1:], b[j][1:], b[(j + 1) % nb][1:]])
            continue
        def ang(ring, i):
            return ring[i % len(ring)][0] + math.tau * (i // len(ring))
        i = j = 0
        while i < na or j < nb:
            if j >= nb or (i < na and ang(a, i + 1) <= ang(b, j + 1)):
                _face(bm, uv1, uv2, col, [a[i % na][1:], b[j % nb][1:], a[(i + 1) % na][1:]])
                i += 1
            else:
                _face(bm, uv1, uv2, col, [a[i % na][1:], b[j % nb][1:], b[(j + 1) % nb][1:]])
                j += 1


def add_coral_tube(bm, uv1, uv2, col, pts, radii, sides, cols, grow, v0, v_per_m, flat=None, wide=None, cap=None):
    """A stony branch along pts: a tube whose frame is carried along (no
    twist), squashed to an ellipse where flat < 1 (its wide axis along
    `wide`), textured all round (u 0..1) and along its length from v0. cap
    closes its end: "fan" with a low point (where branches fork from it),
    "dome" with a blunt rounded tip. Returns the v where it ends."""
    n = len(pts) - 1
    rings = []
    frames = []
    a_prev = None
    v = v0
    for i, p in enumerate(pts):
        if i > 0:
            v += (pts[i] - pts[i - 1]).length * v_per_m
        tan = (pts[min(i + 1, n)] - pts[max(i - 1, 0)]).normalized()
        a_vec = None
        if wide is not None:
            a_vec = wide - tan * wide.dot(tan)
            a_vec = a_vec.normalized() if a_vec.length > 1e-3 else None
        if a_vec is None:
            a_vec = _frame(tan)[0] if a_prev is None else (a_prev - tan * a_prev.dot(tan)).normalized()
        b_vec = tan.cross(a_vec).normalized()
        a_prev = a_vec
        frames.append((a_vec, b_vec, tan))
        f = 1.0 if flat is None else flat[i]
        wa, wb = radii[i] / math.sqrt(f), radii[i] * math.sqrt(f)
        ring = [(p + a_vec * (math.cos(math.tau * s / sides) * wa) + b_vec * (math.sin(math.tau * s / sides) * wb),
                 (s / sides, v), (0.0, grow[i]), cols[i]) for s in range(sides)]
        ring.append((None, (1.0, v), (0.0, grow[i]), cols[i]))
        rings.append(ring)
    if cap == "dome":
        a_vec, b_vec, tan = frames[-1]
        f = 1.0 if flat is None else flat[-1]
        r = radii[-1]
        wa, wb = r / math.sqrt(f), r * math.sqrt(f)
        c_end = pts[-1] + tan * (r * 0.5)
        v_cap = v + r * 0.5 * v_per_m
        ring = [(c_end + a_vec * (math.cos(math.tau * s / sides) * wa * 0.72) + b_vec * (math.sin(math.tau * s / sides) * wb * 0.72),
                 (s / sides, v_cap), (0.0, grow[-1]), cols[-1]) for s in range(sides)]
        ring.append((None, (1.0, v_cap), (0.0, grow[-1]), cols[-1]))
        rings.append(ring)
    vr = add_ring_grid(bm, uv1, uv2, col, rings)
    if cap:
        tan = frames[-1][2]
        tip = radii[-1] * (0.85 if cap == "dome" else 0.4)
        apex = (bm.verts.new(pts[-1] + tan * tip), (0.5, v + tip * v_per_m), (0.0, grow[-1]), cols[-1])
        last = rings[-1]
        for s in range(sides):
            _face(bm, uv1, uv2, col, [(vr[-1][s],) + last[s][1:], (vr[-1][(s + 1) % sides],) + last[s + 1][1:], apex])
    return v


def build_porites(variant):
    """Porites lobata, the commonest reef builder of the Galápagos (Darwin,
    Wolf, Marchena): a massive boulder colony of rounded lobes parted by
    grooves; the second variant broader, with knobby columns on its crown.
    One dome whose radius is the soft maximum of the lobes under it."""
    rng = np.random.default_rng(15000 + variant * 37)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"porites_{variant}")
    sx, sy, sz = (0.74, 0.68, 0.56) if variant == 0 else (1.0, 0.82, 0.5)
    n_l = 24 if variant == 0 else 32
    golden = math.pi * (3.0 - math.sqrt(5.0))
    lobes = []
    for i in range(n_l):
        z = 1.0 - (i + 0.5) / n_l * 1.08
        rxy = math.sqrt(max(0.0, 1.0 - z * z))
        phi = golden * i + rng.uniform(-0.25, 0.25)
        d = Vector((rxy * math.cos(phi), rxy * math.sin(phi), z)).normalized()
        hgt = rng.uniform(0.13, 0.24) * (0.35 + 0.65 * min(1.0, max(0.0, (z + 0.1) / 0.5)))
        tint = (1.0, 1.0, 1.0)
        if z < 0.35 and rng.uniform() < 0.25:
            tint = (0.86, 0.92, 0.74)          # a lobe partly overgrown by algal film
        elif rng.uniform() < 0.3:
            tint = (1.06, 1.04, 1.0)           # a paler lobe
        lobes.append((d, rng.uniform(0.34, 0.46), hgt, tint))
    if variant == 1:
        for _ in range(5):                     # knobby columns on the crown
            a = rng.uniform(0.0, math.tau)
            el = rng.uniform(0.15, 0.6)
            d = Vector((math.sin(el) * math.cos(a), math.sin(el) * math.sin(a), math.cos(el)))
            lobes.append((d, rng.uniform(0.2, 0.27), rng.uniform(0.26, 0.36), (1.04, 1.03, 1.0)))
    ph = rng.uniform(0.0, math.tau)

    def surf(th, phi):
        n = Vector((math.sin(th) * math.cos(phi), math.sin(th) * math.sin(phi), math.cos(th)))
        acc = 0.0
        best, best_h, tint = 0.0, 1.0, (1.0, 1.0, 1.0)
        for d, size, hgt, tn in lobes:
            x = math.acos(max(-1.0, min(1.0, n.dot(d)))) / size
            if x < 1.0:
                b = hgt * (1.0 - x * x) ** 1.5
                acc += b ** 4
                if b > best:
                    best, best_h, tint = b, hgt, tn
        lob = acc ** 0.25
        wob = 1.0 + 0.06 * math.sin(2.0 * phi + ph) * math.sin(th) + 0.04 * math.sin(3.0 * phi - ph) * math.sin(th)
        rr = (1.0 + lob) * wob
        pos = Vector((n.x * sx * rr, n.y * sy * rr, max(-0.12, n.z * sz * rr)))
        inside = (best / best_h) ** 0.5            # 1 on a lobe's crown .. 0 in the groove
        ao = (0.48 + 0.52 * inside) * (0.5 + 0.5 * min(1.0, max(0.0, (pos.z + 0.12) / (sz * 0.9))))
        return pos, (0.0, min(1.0, max(0.0, pos.z / (sz * 1.2)))), (ao * tint[0], ao * tint[1], ao * tint[2], 0.0)

    add_dome(bm, uv1, uv2, col, surf, 1.78, 15, 52 if variant == 0 else 60, (sx + sy) * 0.55 * 2.2)
    finish_and_export(ob, me, bm, f"porites_{variant}.glb")


def _ellipsoid_exit(p, d, c, r, ez):
    """Distance from p (inside) along unit d to the surface of the ellipsoid
    around c of radius r, its height squashed by ez."""
    pe = Vector((p.x - c.x, p.y - c.y, (p.z - c.z) / ez))
    de = Vector((d.x, d.y, d.z / ez))
    a = de.dot(de)
    b = pe.dot(de)
    cc = pe.dot(pe) - r * r
    return max(0.0, (-b + math.sqrt(max(b * b - a * cc, 0.0))) / a)


def _pocillopora(bm, uv1, uv2, col, rng, prm):
    """A Pocillopora colony grown from its holdfast: branches that fork until
    their tips near a dome (an ellipsoid), each fork leaving room for the
    forks still to come and spreading away from the colony's centre;
    terminal branches flattened in their fork's plane, with blunt tips. prm
    holds the species' proportions."""
    c, R, ez = prm["centre"], prm["radius"], prm["ez"]
    z_up = Vector((0.0, 0.0, 1.0))

    def tone(p, tip=False):
        e = Vector(((p.x - c.x) / R, (p.y - c.y) / R, (p.z - c.z) / (R * ez))).length
        ao = 0.42 + 0.58 * min(1.0, e) ** 1.3
        t = prm["tip_tint"] if tip else (1.0, 1.0, 1.0)
        return (ao * t[0], ao * t[1], ao * t[2], 0.0)

    def grow_of(p):
        return min(1.0, max(0.0, (p.z - c.z) / (R * ez)))

    def branch(p, d, depth, r, v, side):
        room = _ellipsoid_exit(p, d, c, R, ez)
        seg = max(prm["min_seg"], room / (depth + prm["share"]) * rng.uniform(0.85, 1.1))
        q = p + d * seg + z_up * (seg * prm["rise"])
        r1 = r * prm["taper"]
        if depth == 0:
            add_coral_tube(bm, uv1, uv2, col, [p, q], [r, r1], prm["tip_sides"], [tone(p), tone(q, True)],
                           [grow_of(p), grow_of(q)], v, prm["v_per_m"], [1.0, prm["flat"]], side, cap=prm["tip_cap"])
            return
        v_end = add_coral_tube(bm, uv1, uv2, col, [p, q], [r, r1], prm["sides"] if depth >= 2 else prm["mid_sides"],
                               [tone(p), tone(q)], [grow_of(p), grow_of(q)], v, prm["v_per_m"], cap="fan")
        n_ch = 3 if rng.uniform() < prm["three"] else 2
        dq = (q - p).normalized()
        radial = Vector(((q.x - c.x) / R, (q.y - c.y) / R, (q.z - c.z) / (R * ez)))
        radial = radial.normalized() if radial.length > 1e-3 else Vector((0.0, 0.0, 0.0))
        for k in range(n_ch):
            spread = (k / (n_ch - 1) - 0.5) * 2.0 * rng.uniform(prm["fork"][0], prm["fork"][1])
            nd = (dq * math.cos(spread) + side * math.sin(spread) + radial * prm["out"] + z_up * prm["up"]).normalized()
            nside = nd.cross(side)
            nside = nside.normalized() if nside.length > 1e-3 else _frame(nd)[0]
            tw = rng.uniform(-0.5, 0.5)                    # alternate fork planes, a little irregular
            nside = (nside * math.cos(tw) + nd.cross(nside) * math.sin(tw)).normalized()
            branch(q - dq * (r1 * 0.3), nd, depth - 1, r1 * prm["child"], v_end, nside)

    # encrusting holdfast
    hb = prm["holdfast"]
    rings = []
    for k, (rr, zz, sh) in enumerate([(hb, -0.06, 0.42), (hb * 0.92, 0.0, 0.5), (hb * 0.6, 0.06, 0.58), (hb * 0.2, 0.09, 0.62)]):
        ring = [(Vector((math.cos(math.tau * s / 10) * rr, math.sin(math.tau * s / 10) * rr, zz)),
                 (s / 10.0, k * 0.12), (0.0, 0.0), (sh, sh * 0.97, sh * 0.93, 0.0)) for s in range(10)]
        ring.append((None, (1.0, k * 0.12), (0.0, 0.0), (sh, sh * 0.97, sh * 0.93, 0.0)))
        rings.append(ring)
    hv = add_ring_grid(bm, uv1, uv2, col, rings)
    top = (bm.verts.new(Vector((0.0, 0.0, 0.1))), (0.5, 0.42), (0.0, 0.0), (0.62, 0.6, 0.58, 0.0))
    for s in range(10):
        _face(bm, uv1, uv2, col, [(hv[-1][s],) + rings[-1][s][1:], (hv[-1][(s + 1) % 10],) + rings[-1][s + 1][1:], top])
    n0 = prm["primaries"]
    a0 = rng.uniform(0.0, math.tau)
    s0, s1 = math.sin(prm["elev"][0]), math.sin(prm["elev"][1])
    for i in range(n0):
        a = a0 + i * math.pi * (3.0 - math.sqrt(5.0)) + rng.uniform(-0.2, 0.2)
        el = math.asin(s0 + (s1 - s0) * (i + rng.uniform(0.25, 0.75)) / n0)
        d = Vector((math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el)))
        start = Vector((math.cos(a) * hb * 0.35, math.sin(a) * hb * 0.35, 0.04))
        side = Vector((-math.sin(a), math.cos(a), 0.0))
        tw = rng.uniform(-0.6, 0.6)
        side = (side * math.cos(tw) + d.cross(side) * math.sin(tw)).normalized()
        branch(start, d, prm["depth"], prm["r0"] * rng.uniform(0.9, 1.1), rng.uniform(0.0, 1.0), side)


def _grow_within(name, seed, budget, grow):
    """Grows a colony with grow(bm, uv1, uv2, col, rng), trying further seeds
    until one stays within the triangle budget; returns the mesh object."""
    ob, me, bm, uv1, uv2, col = make_mesh_object(name)
    for attempt in range(12):
        if attempt:
            bm.free()
            bm = bmesh.new()
            uv1 = bm.loops.layers.uv.new("UVMap")
            uv2 = bm.loops.layers.uv.new("UVMap2")
            col = bm.loops.layers.color.new("Col")
        grow(bm, uv1, uv2, col, np.random.default_rng(seed + attempt * 7919))
        if sum(len(f.verts) - 2 for f in bm.faces) <= budget:
            break
    return ob, me, bm


def build_pocillopora(variant):
    """Pocillopora elegans: a rounded head of stout branches studded with
    verrucae that fork outwards and end in flattened, blunt tips, paler at
    the growing ends (the commonest branching coral of the Galápagos)."""
    prm = {
        "centre": Vector((0.0, 0.0, 0.02 if variant == 0 else -0.03)), "radius": 0.45 if variant == 0 else 0.52,
        "ez": 1.0 if variant == 0 else 0.86, "primaries": 7, "elev": (0.2, 1.5), "depth": 2, "r0": 0.08,
        "taper": 0.92, "child": 0.88, "fork": (0.3, 0.46), "three": 0.4, "out": 0.4, "up": 0.08,
        "rise": 0.04, "share": 1.15, "min_seg": 0.05, "flat": 0.55, "sides": 6, "mid_sides": 5, "tip_sides": 5,
        "tip_cap": "dome", "v_per_m": 5.0, "holdfast": 0.13, "tip_tint": (1.08, 1.0, 1.0),
    }
    ob, me, bm = _grow_within(f"pocillopora_{variant}", 17000 + variant * 53, 1500,
                              lambda bm, uv1, uv2, col, rng: _pocillopora(bm, uv1, uv2, col, rng, prm))
    finish_and_export(ob, me, bm, f"pocillopora_{variant}.glb")


def build_damicornis(variant):
    """Pocillopora damicornis: a finer, more open bush of thinner branches
    forking more often, with small blunt tips."""
    prm = {
        "centre": Vector((0.0, 0.0, 0.0 if variant == 0 else -0.04)), "radius": 0.4 if variant == 0 else 0.46,
        "ez": 0.95 if variant == 0 else 0.82, "primaries": 6, "elev": (0.2, 1.5), "depth": 3, "r0": 0.04,
        "taper": 0.9, "child": 0.9, "fork": (0.36, 0.55), "three": 0.0, "out": 0.4, "up": 0.06,
        "rise": 0.04, "share": 1.1, "min_seg": 0.035, "flat": 0.75, "sides": 5, "mid_sides": 4, "tip_sides": 4,
        "tip_cap": "fan", "v_per_m": 7.0, "holdfast": 0.1, "tip_tint": (1.06, 1.0, 1.02),
    }
    ob, me, bm = _grow_within(f"damicornis_{variant}", 18000 + variant * 59, 1500,
                              lambda bm, uv1, uv2, col, rng: _pocillopora(bm, uv1, uv2, col, rng, prm))
    finish_and_export(ob, me, bm, f"damicornis_{variant}.glb")


def _pavona_bracket(bm, uv1, uv2, col, rng, ax, az, half, deep, tilt, drop, shade):
    """One tier of a laminar Pavona, built like a bracket fungus: a lobed shelf
    `half` metres to each side and `deep` metres out of the face (the plane
    y = 0), level on top, whose underside slopes back to the face `drop` metres
    lower. Both ends of the fan turn into the rock, so wherever it is seen from
    there is coral right up to the rock and never a stalk or a cut edge."""
    na, a_max = 15, 1.86
    ph = rng.uniform(0.0, math.tau)
    v_len = 2.0 * a_max * (half + deep) * 0.5

    def outline(a):
        return 1.0 + 0.10 * math.sin(2.6 * a + ph) + 0.055 * math.sin(6.3 * a - ph * 1.7)

    def ruffle(a, r):
        return 0.045 * half * r * r * math.sin(5.0 * a + ph * 2.3) + 0.02 * half * r * math.sin(2.0 * a + ph)

    # (reach, height under the top surface, shade): over the top, round the rim, back underneath
    prof = [(0.12, 0.0, 0.62), (0.52, 0.0, 0.78), (0.86, 0.0, 0.94), (0.985, 0.006, 1.12), (1.0, 0.017, 1.10),
            (0.95, 0.030, 0.84), (0.58, 0.032 + 0.42 * drop, 0.70), (0.16, 0.032 + drop, 0.58)]
    rows = []
    v_across = 0.0
    last = None
    for r, down, sh in prof:
        row = []
        for k in range(na):
            a = (2.0 * k / (na - 1.0) - 1.0) * a_max
            o = outline(a) * r
            y = -0.05 + deep * math.cos(a) * o
            q = Vector((ax + half * math.sin(a) * o, y, az + tilt * max(0.0, y) + 0.18 * deep * r ** 3 + ruffle(a, r) - down))
            row.append((q, a))
        if last is not None:
            v_across += (row[na // 2][0] - last[na // 2][0]).length
        last = row
        c = min(1.0, sh * shade)
        rows.append([(q, (v_across, (a / a_max * 0.5 + 0.5) * v_len), (0.0, min(r, 1.0)), (c, c * 0.97, c * 0.92, 0.0)) for q, a in row])
    add_quad_ring_strip(bm, uv1, uv2, col, rows, wrap=False)


def build_pavona_plate(variant):
    """Laminar Pavona (Pavona varians) as it grows on the steep rock faces of
    the Galápagos: scalloped shelves in overlapping tiers, each fused to the
    rock over its whole width. The face is the plane y = 0 and the shelves
    point out along +Y (the game turns that out of the rock and leans the tiers
    back with the slope of the face); pale at the growing edge."""
    rng = np.random.default_rng(16000 + variant * 41)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"pavona_plate_{variant}")
    # (x, z, half width, depth): a broad stack with smaller shelves shingled at its sides
    tiers = ([(0.02, 0.10, 0.27, 0.19), (-0.09, 0.21, 0.31, 0.24), (0.10, 0.32, 0.26, 0.21), (-0.03, 0.43, 0.19, 0.15),
              (0.30, 0.20, 0.15, 0.11), (-0.31, 0.10, 0.14, 0.10)] if variant == 0 else
             [(-0.05, 0.08, 0.22, 0.16), (0.12, 0.18, 0.33, 0.25), (-0.14, 0.27, 0.27, 0.22), (0.08, 0.38, 0.29, 0.20),
              (-0.10, 0.48, 0.18, 0.13), (0.35, 0.31, 0.14, 0.10), (-0.33, 0.16, 0.15, 0.12)])
    for i, (x, z, half, deep) in enumerate(tiers):
        _pavona_bracket(bm, uv1, uv2, col, rng, x + rng.uniform(-0.02, 0.02), z + rng.uniform(-0.012, 0.012), half * rng.uniform(0.94, 1.06),
                        deep * rng.uniform(0.94, 1.08), rng.uniform(0.02, 0.22), 0.55 * deep * rng.uniform(0.85, 1.1), rng.uniform(0.88, 1.0))
    finish_and_export(ob, me, bm, f"pavona_plate_{variant}.glb", facing=(0.0, 0.0, 1.0))


# ------------------------------------------------------------------------------
# 10. GALÁPAGOS SUN CORALS AND BLACK CORAL: Tubastraea and Antipathes
# ------------------------------------------------------------------------------
def build_tubastraea(variant):
    """Tubastraea, the orange sun corals of the Galápagos walls, overhangs and
    cave roofs (T. coccinea, and T. tagusensis, first described from Tagus
    Cove): a clump of tubular corallites on a shared encrusting base, the
    central ones tallest and upright, the outer ones leaning out; most polyps
    open, a crown of stubby tentacles round the oral disc with pale tips
    (vertex alpha: their faint glow), a few drawn back into their cups."""
    rng = np.random.default_rng(19000 + variant * 61)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"tubastraea_{variant}")
    R = 0.07 if variant == 0 else 0.098
    n_c = 15 if variant == 0 else 21
    h0 = 0.02
    z_up = Vector((0.0, 0.0, 1.0))
    ph = rng.uniform(0.0, math.tau)

    def wob(phi):
        return 1.0 + 0.08 * math.sin(3.0 * phi + ph) + 0.05 * math.sin(5.0 * phi - ph)

    def base(th, phi):
        rr = R * math.sin(th) * wob(phi)
        sh = 0.6 + 0.22 * max(0.0, math.cos(th))
        return (Vector((rr * math.cos(phi), rr * math.sin(phi), h0 * math.cos(th) - 0.008)), (0.0, 0.0),
                (sh, sh * 0.9, sh * 0.85, 0.0))

    def surf_z(x, y):
        q = (x * x + y * y) / (R * wob(math.atan2(y, x))) ** 2
        return h0 * math.sqrt(max(0.0, 1.0 - q)) - 0.008

    add_dome(bm, uv1, uv2, col, base, 1.62, 4, 22 if variant == 0 else 28, 4.0)
    spots = []
    for _ in range(4000):
        if len(spots) >= n_c:
            break
        a = rng.uniform(0.0, math.tau)
        d = R * 0.92 * math.sqrt(rng.uniform())
        rc = rng.uniform(0.009, 0.014)
        p = (d * math.cos(a), d * math.sin(a))
        if all(math.hypot(p[0] - q[0], p[1] - q[1]) > (rc + qr) * 1.05 for q, qr in spots):
            spots.append((p, rc))
    n_s = 5
    for (px, py), rc in spots:
        dn = math.hypot(px, py) / R
        out = Vector((px, py, 0.0)).normalized() if dn > 1e-3 else Vector((1.0, 0.0, 0.0))
        axis = (z_up + out * (0.9 * dn ** 1.3) + Vector((rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), 0.0))).normalized()
        hgt = rng.uniform(0.022, 0.045) * (1.25 - 0.6 * dn)
        b0 = Vector((px, py, surf_z(px, py) - 0.004))
        top = b0 + axis * hgt
        fa = _frame(axis)
        rot = rng.uniform(0.0, math.tau)
        grow = min(1.0, top.z / 0.1)
        open_ = rng.uniform() < 0.72

        def ring(centre, r, v, rgba):
            pts = [(centre + (fa[0] * math.cos(rot + math.tau * j / n_s) + fa[1] * math.sin(rot + math.tau * j / n_s)) * r,
                    (j / n_s, v), (0.0, grow), rgba) for j in range(n_s)]
            pts.append((None, (1.0, v), (0.0, grow), rgba))
            return pts

        v_top = hgt * 18.0
        rings = [ring(b0, rc * 0.92, 0.0, (0.6, 0.38, 0.3, 0.0)), ring(top, rc * 1.06, v_top, (0.82, 0.56, 0.42, 0.0))]
        if open_:
            # the oral disc, domed a little round a sunken mouth
            rings.append(ring(top + axis * (rc * 0.14), rc * 0.9, v_top + 0.12, (0.96, 0.76, 0.54, 0.3)))
            rings.append(ring(top + axis * (rc * 0.22), rc * 0.42, v_top + 0.24, (1.0, 0.84, 0.6, 0.4)))
            centre, c_col = top + axis * (rc * 0.12), (0.84, 0.56, 0.36, 0.2)
        else:
            # drawn back: the cup's lip and its shadowed hollow
            rings.append(ring(top - axis * (rc * 0.06), rc * 0.78, v_top + 0.12, (0.8, 0.52, 0.38, 0.1)))
            rings.append(ring(top - axis * (rc * 0.34), rc * 0.42, v_top + 0.24, (0.42, 0.26, 0.2, 0.0)))
            centre, c_col = top - axis * (rc * 0.46), (0.3, 0.18, 0.14, 0.0)
        vr = add_ring_grid(bm, uv1, uv2, col, rings)
        mid = (bm.verts.new(centre), (0.5, v_top + 0.34), (0.0, grow), c_col)
        last = rings[-1]
        for j in range(n_s):
            _face(bm, uv1, uv2, col, [(vr[-1][j],) + last[j][1:], (vr[-1][(j + 1) % n_s],) + last[j + 1][1:], mid])
        if not open_:
            continue
        # a crown of stubby tentacles round the disc, leaning out, pale at the tips
        for t in range(10):
            a = rot + math.tau * (t + 0.5) / 10 + rng.uniform(-0.12, 0.12)
            radial = fa[0] * math.cos(a) + fa[1] * math.sin(a)
            bp = top + axis * (rc * 0.16) + radial * (rc * 0.78)
            beta = rng.uniform(0.55, 1.0)
            dt = (axis * math.cos(beta) + radial * math.sin(beta)).normalized()
            tb = _frame(dt)
            bv = [bm.verts.new(bp + (tb[0] * math.cos(math.tau * q / 3) + tb[1] * math.sin(math.tau * q / 3)) * (rc * 0.34))
                  for q in range(3)]
            av = bm.verts.new(bp + dt * (rc * rng.uniform(0.9, 1.3)))
            cb, ct = (0.98, 0.82, 0.6, 0.3), (1.0, 0.97, 0.78, 0.85)
            for q in range(3):
                _face(bm, uv1, uv2, col, [(bv[q], (q / 3.0, 0.0), (0.0, grow), cb), (bv[(q + 1) % 3], ((q + 1) / 3.0, 0.0), (0.0, grow), cb),
                                          (av, ((q + 0.5) / 3.0, 0.3), (0.0, grow), ct)])
    finish_and_export(ob, me, bm, f"tubastraea_{variant}.glb")


def build_black_coral(variant):
    """Antipathes galapagensis, the black coral of the Galápagos, from about
    20 m down on the walls and the bottom below them: a bushy tree on a small
    holdfast, its dark horny trunk forking into wiry branches that end in
    pinnate sprigs furred with pale olive-cream polyps (alive the colony is
    pale; only the bared skeleton is black). Variant 1 taller and narrower,
    forking once more."""
    rng = np.random.default_rng(20000 + variant * 67)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"black_coral_{variant}")
    H = 1.25 if variant == 0 else 1.6
    k = H / 1.25
    c = Vector((0.0, 0.0, 0.58 * H))
    R, ez = (0.46 * H, 0.95) if variant == 0 else (0.38 * H, 1.2)
    top_z = c.z + R * ez
    z_up = Vector((0.0, 0.0, 1.0))
    sprigs = []

    def sway(p):
        h = min(1.0, max(0.0, p.z / top_z))
        return 0.45 * h ** 1.3, h

    def stem(pts, radii):
        r = radii[0]
        sides = 6 if r > 0.022 else (5 if r > 0.014 else (4 if r > 0.008 else 3))
        sh = [0.75 + 0.25 * sway(p)[1] for p in pts]
        add_stem(bm, uv1, uv2, col, pts, radii, sides, [(s, s, s, 0.0) for s in sh], [sway(p)[0] for p in pts],
                 [sway(p)[1] for p in pts], ANTIPATHES_DARK if r > 0.011 else ANTIPATHES_PALE)

    def branch(p, d, depth, r):
        room = _ellipsoid_exit(p, d, c, R, ez)
        seg = max(0.07 * k, room / (depth + 1.15) * rng.uniform(0.85, 1.1))
        q = p + d * seg
        r1 = r * 0.7
        if depth >= 2:
            wob = Vector((rng.uniform(-1.0, 1.0), rng.uniform(-1.0, 1.0), rng.uniform(-1.0, 1.0))) * (seg * 0.06)
            stem([p, p.lerp(q, 0.5) + wob, q], [r, (r + r1) * 0.5, r1])
        else:
            stem([p, q], [r, r1])
        radial = q - c
        radial = Vector((radial.x, radial.y, radial.z / ez))
        radial = radial.normalized() if radial.length > 1e-3 else d
        if depth <= 1:
            # pinnate sprigs along the twig's outer part, the last carrying on from its tip
            n_s = (3 - variant if depth == 1 else (7 if variant == 0 else 4))
            for j in range(n_s):
                sprigs.append((p.lerp(q, 0.3 + 0.7 * (j + 1) / n_s), d, radial, depth == 0 and j == n_s - 1))
            if depth == 0:
                return
        n_ch = 3 if rng.uniform() < 0.3 else 2
        fr = _frame(d)
        a0 = rng.uniform(0.0, math.tau)
        for kk in range(n_ch):
            a = a0 + math.tau * kk / n_ch
            perp = fr[0] * math.cos(a) + fr[1] * math.sin(a)
            sp = rng.uniform(0.35, 0.6)
            branch(q, (d * math.cos(sp) + perp * math.sin(sp) + radial * 0.3 + z_up * 0.12).normalized(), depth - 1, r1 * 0.9)

    # the trunk, leaning and wandering a little, flared at the holdfast
    lean = Vector((rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06), 0.0))
    t_top = 0.22 * H
    trunk = [Vector((0.0, 0.0, -0.04)), Vector((0.0, 0.0, 0.03))]
    for z in (0.15 * H, t_top):
        trunk.append(Vector((0.0, 0.0, z)) + lean * (z / t_top) + Vector((rng.uniform(-0.02, 0.02), rng.uniform(-0.02, 0.02), 0.0)))
    stem(trunk, [x * k for x in (0.055, 0.032, 0.027, 0.023)])
    a0 = rng.uniform(0.0, math.tau)
    for i in range(4):
        az = a0 + i * math.tau / 4 + rng.uniform(-0.3, 0.3)
        el = rng.uniform(0.85, 1.2)
        d = Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el)))
        branch(trunk[-1], d, 2 if variant == 0 else 3, 0.02 * k)

    # the sprigs, crosswise to the bush's surface so they show their pinnate face
    n_stem_faces = len(bm.faces)
    for p, d, radial, tip in sprigs:
        if tip:
            cd = d
        else:
            perp = radial - d * radial.dot(d)
            perp = perp.normalized() if perp.length > 1e-3 else _frame(d)[0]
            tw = rng.uniform(-1.2, 1.2)
            perp = (perp * math.cos(tw) + d.cross(perp) * math.sin(tw)).normalized()
            ang = math.radians(rng.uniform(30.0, 60.0))
            cd = (d * math.cos(ang) + perp * math.sin(ang)).normalized()
        sd = cd.cross(radial)
        sd = sd.normalized() if sd.length > 1e-3 else _frame(cd)[0]
        roll = rng.uniform(-0.7, 0.7)
        sd = (sd * math.cos(roll) + cd.cross(sd) * math.sin(roll)).normalized()
        ls = rng.uniform(0.22, 0.34) * k
        cu0, cu1 = ANTIPATHES_CELLS[int(rng.choice([0, 0, 0, 1, 1, 2]))]
        cpts = _path(p, cd, (cd + z_up * 0.25).normalized(), ls, 2)
        b = rng.uniform(0.85, 1.05)
        f0 = sway(p)[0]
        add_card(bm, uv1, uv2, col, cpts, sd, ls * 0.5 * (cu1 - cu0 - 0.01) / 0.98, (cu0 + 0.005, 0.01, cu1 - 0.005, 0.99),
                 ((0.72 * b, 0.7 * b, 0.64 * b, 0.0), (b, b, b, 0.0)), flex=(f0, min(1.0, f0 + 0.2)),
                 grow=[sway(q)[1] for q in cpts])
    finish_and_export(ob, me, bm, f"black_coral_{variant}.glb", normals=_bush_normals(c.z), normals_from=n_stem_faces)


# ------------------------------------------------------------------------------
# 11. GALÁPAGOS ROCK GRAZERS AND CRUSTS: the pencil urchin, giant barnacles,
#     encrusting sponges and coralline algae
# ------------------------------------------------------------------------------
CRUST_BEND = 2.5   # crusts and barnacle patches drape like a cap on a rock this round (m)


def _drape(x, y):
    """How far below its root a crust's underside lies at (x, y) (model units,
    at scale 1): it curves down like a cap on a rock CRUST_BEND round, so
    WorldDecor can lay it on a rounded rock without sinking it."""
    return (x * x + y * y) / (2.0 * CRUST_BEND)


def build_pencil_urchin(variant):
    """Eucidaris galapagensis, the Galápagos pencil urchin, the commonest
    grazer of the islands' rocky reefs (it scrapes them down to pink coralline
    crust): a dark red-brown test, narrow pale ambulacra between five pairs of
    columns of thick, blunt primary spines, each on a smooth collar, the
    shafts fouled with algal film and coralline crust. Variant 1 is an older
    one: bigger, its spines longer and a few broken short."""
    rng = np.random.default_rng(21000 + variant * 71)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"pencil_urchin_{variant}")
    r_t = 0.042 if variant == 0 else 0.05
    ez = 0.74
    cz = r_t * 0.44 - 0.003
    ph0 = rng.uniform(0.0, math.tau)

    def ambulacrum(phi):
        # 1 on an ambulacrum (between two column pairs), 0 on the interambulacra
        d = abs(math.remainder(phi - ph0 - math.tau / 10.0, math.tau / 5.0))
        return 1.0 - _smooth(0.07, 0.16, d)

    def on_test(th, phi):
        return Vector((math.sin(th) * math.cos(phi) * r_t, math.sin(th) * math.sin(phi) * r_t, cz + math.cos(th) * r_t * ez))

    def test(th, phi):
        sh = 0.42 + 0.14 * max(0.0, math.cos(th))
        c = _mix((sh, sh * 0.62, sh * 0.58, 0.0), (0.7, 0.6, 0.52, 0.0), 0.8 * ambulacrum(phi))
        return on_test(th, phi), (0.0, 0.0), c

    # the test, down past its rim to the flattened underside on the rock
    add_dome(bm, uv1, uv2, col, test, 2.2, 5, 16, 0.3)
    thetas = (0.58, 1.08, 1.56)
    lens = (0.72, 1.0, 1.04)
    L0 = 0.068 if variant == 0 else 0.084
    rs0 = 0.0078 if variant == 0 else 0.0088
    broken = set(rng.choice(30, 3, replace=False).tolist()) if variant == 1 else set()
    k = 0
    for c in range(10):
        phi_c = ph0 + (c // 2) * math.tau / 5.0 + (-0.2 if c % 2 == 0 else 0.2)
        for row in range(3):
            th = thetas[row] + rng.uniform(-0.06, 0.06)
            phi = phi_c + rng.uniform(-0.05, 0.05) + (0.06 if row % 2 else -0.06)
            b = on_test(th, phi)
            nrm = Vector((b.x / r_t ** 2, b.y / r_t ** 2, (b.z - cz) / (r_t * ez) ** 2)).normalized()
            d = (nrm + Vector((rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), rng.uniform(-0.06, 0.1)))).normalized()
            L = L0 * lens[row] * rng.uniform(0.88, 1.1)
            if k in broken:
                L *= rng.uniform(0.35, 0.5)
            k += 1
            # the lowest spines prop the urchin up: their tips rest on the rock, never in it
            if b.z + d.z * L < 0.006:
                dz = (0.006 - b.z) / L
                hz = Vector((d.x, d.y, 0.0)).normalized() * math.sqrt(max(1e-6, 1.0 - dz * dz))
                d = Vector((hz.x, hz.y, dz))
            rs = rs0 * rng.uniform(0.88, 1.08)
            t = rng.uniform(0.86, 1.08)
            cols = [(0.4 * t, 0.3 * t, 0.28 * t, 0.0), (0.76 * t, 0.68 * t, 0.64 * t, 0.0), (0.84 * t, 0.78 * t, 0.74 * t, 0.0)]
            add_coral_tube(bm, uv1, uv2, col, [b - d * (rs * 0.4), b + d * (L * 0.1), b + d * L],
                           [rs * 0.55, rs * 1.02, rs * 0.86], 5, cols, [0.0, 0.0, 0.0],
                           rng.uniform(0.0, 1.0), 7.0, cap="fan")
    finish_and_export(ob, me, bm, f"pencil_urchin_{variant}.glb")


def build_barnacle(variant):
    """Giant barnacles (Megabalanus peninsularis) crowded on shallow Galápagos
    rock: steep volcano-shaped shells of six ribbed wall plates whose tips
    tooth the rim, pink-purple stripes on white; most shut by their pale
    opercular plates, some feeding with a cupped fan of dark cirri, an empty
    shell (where the barnacle blennies live). The bigger, older ones in the
    middle, the outer ones leaning out. Draped like a cap (_drape)."""
    rng = np.random.default_rng(22000 + variant * 73)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"barnacle_{variant}")
    R = 0.075 if variant == 0 else 0.12
    n_b = 8 if variant == 0 else 12
    n_open = 2 if variant == 0 else 3
    spots = []
    for _ in range(4000):
        if len(spots) >= n_b:
            break
        a = rng.uniform(0.0, math.tau)
        d = R * math.sqrt(rng.uniform())
        rb = rng.uniform(0.016, 0.026) * (1.25 - 0.45 * d / R)
        p = (d * math.cos(a), d * math.sin(a))
        if all(math.hypot(p[0] - q[0], p[1] - q[1]) > (rb + qr) * 0.92 for q, qr in spots):
            spots.append((p, rb))
    kinds = ["shut"] * len(spots)
    order = rng.permutation(len(spots))
    for i in order[:n_open]:
        kinds[i] = "open"
    kinds[order[n_open]] = "empty"
    n_s = 12
    z_up = Vector((0.0, 0.0, 1.0))
    for i, ((px, py), rb) in enumerate(spots):
        kind = kinds[i]
        dn = math.hypot(px, py) / R
        out = Vector((px, py, 0.0)).normalized() if dn > 1e-3 else Vector((1.0, 0.0, 0.0))
        axis = (z_up + out * (0.45 * dn) + Vector((rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), 0.0))).normalized()
        h = rb * rng.uniform(1.5, 2.1)
        b0 = Vector((px, py, -_drape(px, py) - 0.006))
        fa = _frame(axis)
        rot = rng.uniform(0.0, math.tau)
        tint = (1.0, rng.uniform(0.9, 1.0), rng.uniform(0.92, 1.04))

        def ring(t, r, rgba, teeth=0.0, row=None):
            # plate middles at the even corners, sutures (grooves) at the odd ones;
            # the base ring lies flat on the rock, the others round the axis
            pts = []
            tex_v = (0.04 + 0.62 * t) if row is None else row
            c = (rgba[0] * tint[0], rgba[1] * tint[1], rgba[2] * tint[2], rgba[3])
            for j in range(n_s):
                ang = rot + math.tau * j / n_s
                rd = fa[0] * math.cos(ang) + fa[1] * math.sin(ang)
                rr = r * (1.0 if j % 2 == 0 else 0.9)
                if t == 0.0:
                    pos = b0 + Vector((rd.x, rd.y, 0.0)).normalized() * rr
                else:
                    pos = b0 + axis * (h * t + teeth * (1.0 if j % 2 == 0 else -0.35)) + rd * rr
                pts.append((pos, _uv(j / n_s, tex_v), (0.0, 0.0), c))
            pts.append((None, _uv(1.0, tex_v), (0.0, 0.0), c))
            return pts

        inner_t = {"shut": 0.93, "open": 0.9, "empty": 0.8}[kind]
        add_ring_grid(bm, uv1, uv2, col, [
            ring(0.0, rb * 1.08, (0.55, 0.5, 0.52, 0.0)), ring(0.42, rb * 0.86, (0.86, 0.82, 0.84, 0.0)),
            ring(0.82, rb * 0.62, (1.0, 0.97, 0.97, 0.0)), ring(1.0, rb * 0.5, (1.0, 0.97, 0.97, 0.0), teeth=0.06 * h),
            ring(inner_t, rb * 0.34, (0.7, 0.62, 0.6, 0.0))])
        # the opercular plates shut in a low pale beak, or the shell's dark hollow
        if kind == "shut":
            lid = ring(inner_t, rb * 0.34, (0.9, 0.86, 0.8, 0.0), row=BARNACLE_PLAIN[0] + 0.01)
            mid = (bm.verts.new(b0 + axis * (h * 0.99)), _uv(0.5, BARNACLE_PLAIN[1] - 0.01), (0.0, 0.0), (0.98, 0.95, 0.9, 0.0))
        else:
            lid = ring(inner_t, rb * 0.34, (0.42, 0.36, 0.34, 0.0))
            mid = (bm.verts.new(b0 + axis * (h * (0.62 if kind == "open" else 0.2))), _uv(0.5, 0.5), (0.0, 0.0), (0.16, 0.12, 0.12, 0.0))
        lv = [bm.verts.new(q[0]) for q in lid[:-1]]
        for j in range(n_s):
            _face(bm, uv1, uv2, col, [(lv[j],) + lid[j][1:], (lv[(j + 1) % n_s],) + lid[j + 1][1:], mid])
        if kind != "open":
            continue
        # feeding: the cirri rise from the opening and curl over in a cupped fan
        look = Vector((rng.normal(), rng.normal(), 0.0)).normalized()
        side = axis.cross(look).normalized()
        fwd = side.cross(axis).normalized()
        root = b0 + axis * (h * 0.84)
        for cc in range(5):
            s_a = (cc / 4.0 - 0.5) * 1.4
            d0 = (axis + side * (math.sin(s_a) * 0.7) - fwd * 0.2).normalized()
            L = rb * rng.uniform(1.5, 2.0)
            p1 = root + d0 * (L * 0.55)
            p2 = p1 + (d0 * 0.35 + fwd * 0.8 + side * (math.sin(s_a) * 0.2)).normalized() * (L * 0.5)
            add_coral_tube(bm, uv1, uv2, col, [root, p1, p2], [0.0024, 0.0017, 0.0006], 3,
                           [(0.36, 0.26, 0.2, 0.0), (0.5, 0.38, 0.28, 0.0), (0.86, 0.76, 0.6, 0.0)],
                           [0.0, 0.0, 0.0], 1.0 - BARNACLE_PLAIN[1] + 0.01, 0.4)
    finish_and_export(ob, me, bm, f"barnacle_{variant}.glb")


def _crust_sheet(bm, uv1, uv2, col, rng, R0, T, lobes, bumps, colour, rim_colour, n_rings, n_eq, uv_per_rad):
    """The sheet of a crust: a low lens with a lobed margin that rounds off and
    thins onto the rock, with low bumps, draped (_drape); its rings crowd
    towards the margin. Its colour turns to rim_colour there. Returns rim(phi)
    and height(x, y) of its top."""
    # few broad lobes and many small ones: with the broad ones alone it reads as a polygon
    lob = [(k, rng.uniform(0.5, 1.0) * lobes * w, rng.uniform(0.0, math.tau))
           for k, w in ((2, 0.62), (3, 0.5), (5, 0.42), (7, 0.36), (11, 0.24), (14, 0.17))]
    seed = int(rng.integers(1, 1 << 20))

    def rim(phi):
        return R0 * (1.0 + sum(a * math.sin(k * phi + p) for k, a, p in lob))

    def top(x, y, f):
        bump = _vnoise3(Vector((x * 16.0, y * 16.0, 0.37)), seed) - 0.5
        return T * max(0.0, 1.0 - f ** 2.4) ** 0.5 * (1.0 + bumps * bump) - _drape(x, y) - 0.004 * f ** 6

    def surf(th, phi):
        f = math.sin(th)
        rr = rim(phi) * f
        x, y = rr * math.cos(phi), rr * math.sin(phi)
        return Vector((x, y, top(x, y, f))), (0.0, 0.0), _mix(colour, rim_colour, _smooth(0.72, 1.0, f))

    add_dome(bm, uv1, uv2, col, surf, math.pi / 2, n_rings, n_eq, uv_per_rad)

    def height(x, y):
        return top(x, y, min(1.0, math.hypot(x, y) / rim(math.atan2(y, x))))
    return rim, height


def build_encrusting_sponge(variant):
    """An encrusting sponge spread over the rock, as orange, red and yellow
    ones paint the shaded Galápagos walls: a thin sheet with a lobed margin
    that thins out onto the rock, low rounded bumps, and a few oscula (its
    exhalant vents: little volcanoes with a dark mouth) on the thicker parts.
    Draped like a cap (_drape)."""
    rng = np.random.default_rng(23000 + variant * 79)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"encrusting_sponge_{variant}")
    R0 = 0.2 if variant == 0 else 0.27
    T = 0.026 if variant == 0 else 0.032
    rim, height = _crust_sheet(bm, uv1, uv2, col, rng, R0, T, 0.16 if variant == 0 else 0.22, 0.8,
                               (0.78, 0.74, 0.72, 0.0), (1.0, 0.95, 0.9, 0.0), 5, 52, 0.62)
    n_os = 3 if variant == 0 else 5
    spots = []
    for _ in range(600):
        if len(spots) >= n_os:
            break
        a = rng.uniform(0.0, math.tau)
        f = rng.uniform(0.0, 0.6) ** 0.8
        p = (rim(a) * f * math.cos(a), rim(a) * f * math.sin(a))
        if all(math.hypot(p[0] - q[0], p[1] - q[1]) > 0.075 for q in spots):
            spots.append(p)
    n_s = 6
    for px, py in spots:
        ro = rng.uniform(0.011, 0.016) * (1.0 if variant == 0 else 1.15)
        hc = rng.uniform(0.008, 0.016)
        c0 = Vector((px, py, height(px, py)))
        rot = rng.uniform(0.0, math.tau)

        def ring(z, r, v, rgba):
            pts = [(c0 + Vector((math.cos(rot + math.tau * j / n_s) * r, math.sin(rot + math.tau * j / n_s) * r, z)),
                    (j / n_s, v), (0.0, 0.0), rgba) for j in range(n_s)]
            pts.append((None, (1.0, v), (0.0, 0.0), rgba))
            return pts

        rings = [ring(-0.004, ro * 1.4, 0.0, (0.78, 0.74, 0.72, 0.0)), ring(hc, ro * 0.8, 0.08, (1.0, 0.96, 0.92, 0.0)),
                 ring(hc - 0.003, ro * 0.52, 0.11, (0.6, 0.52, 0.5, 0.0)), ring(hc * 0.25, ro * 0.36, 0.16, (0.22, 0.17, 0.16, 0.0))]
        vr = add_ring_grid(bm, uv1, uv2, col, rings)
        mid = (bm.verts.new(c0 + Vector((0.0, 0.0, -0.002))), (0.5, 0.2), (0.0, 0.0), (0.1, 0.08, 0.08, 0.0))
        last = rings[-1]
        for j in range(n_s):
            _face(bm, uv1, uv2, col, [(vr[-1][j],) + last[j][1:], (vr[-1][(j + 1) % n_s],) + last[j + 1][1:], mid])
    finish_and_export(ob, me, bm, f"encrusting_sponge_{variant}.glb")


def build_coralline_crust(variant):
    """Crustose coralline algae painting the grazed Galápagos rock pink: a thin
    chalky crust with a wavy, paler growing margin, bulging into rounded knobs,
    a few low ones on variant 0, many on the knobbly variant 1. Draped like a
    cap (_drape)."""
    rng = np.random.default_rng(24000 + variant * 83)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"coralline_crust_{variant}")
    R0 = 0.22 if variant == 0 else 0.26
    T = 0.012 if variant == 0 else 0.015
    rim, height = _crust_sheet(bm, uv1, uv2, col, rng, R0, T, 0.2, 0.6,
                               (0.72, 0.66, 0.7, 0.0), (1.0, 0.97, 0.97, 0.0), 5, 52, 0.55)
    n_k = 6 if variant == 0 else 16
    knobs = []
    for _ in range(2000):
        if len(knobs) >= n_k:
            break
        a = rng.uniform(0.0, math.tau)
        f = math.sqrt(rng.uniform()) * 0.6
        rk = rng.uniform(0.014, 0.022) if variant == 0 else rng.uniform(0.014, 0.028)
        p = (rim(a) * f * math.cos(a), rim(a) * f * math.sin(a))
        if all(math.hypot(p[0] - q[0], p[1] - q[1]) > (rk + qr) * 1.1 for q, qr in knobs):
            knobs.append((p, rk))
    for (px, py), rk in knobs:
        hk = rk * rng.uniform(0.35, 0.6) * (0.7 if variant == 0 else 1.0)
        z0 = height(px, py) - 0.004
        wob = rng.uniform(0.0, math.tau)

        def knob(th, phi, px=px, py=py, rk=rk, hk=hk, z0=z0, wob=wob):
            rr = rk * math.sin(th) * (1.0 + 0.1 * math.sin(3.0 * phi + wob))
            c = _mix((0.72, 0.66, 0.7, 0.0), (0.94, 0.9, 0.9, 0.0), math.cos(th))
            return Vector((px + rr * math.cos(phi), py + rr * math.sin(phi), z0 + hk * math.cos(th))), (0.0, 0.0), c

        add_dome(bm, uv1, uv2, col, knob, math.pi / 2, 3, 10, 0.08)
    finish_and_export(ob, me, bm, f"coralline_crust_{variant}.glb")


# ==============================================================================
# MAIN
# ==============================================================================

# (base id, builder, variants) -> assets/reef/<id>_<v>.glb
BUILDERS = [
    ("porites", build_porites, 2), ("pavona_plate", build_pavona_plate, 2),
    ("pocillopora", build_pocillopora, 2), ("damicornis", build_damicornis, 2),
    ("tubastraea", build_tubastraea, 2), ("sea_fan", build_sea_fan, 2), ("black_coral", build_black_coral, 2),
    ("sponge", build_sponge_cluster, 2), ("padina", build_padina, 2), ("codium", build_codium, 2),
    ("eisenia", build_eisenia, 2), ("anemone", build_anemone, 2),
    ("spondylus", build_spondylus, 2),
    ("reef_mound", build_reef_mound, 2), ("urchin_cluster", build_urchin_cluster, 2), ("caulerpa", build_caulerpa, 2),
    ("rock_algae_turf", build_rock_algae_turf, 2), ("sargassum", build_sargassum, 2),
    ("pencil_urchin", build_pencil_urchin, 2), ("barnacle", build_barnacle, 2),
    ("encrusting_sponge", build_encrusting_sponge, 2), ("coralline_crust", build_coralline_crust, 2),
    ("ulva", build_ulva, 1),
    ("oyster_held", build_oyster_held, 1), ("oyster_meat", build_oyster_meat, 1), ("ulva_held", build_ulva_held, 1),
]
# texture sets of their own (the shared coral, sponge and anemone sets come
# from generate_textures)
OWN_TEXTURES = {"spondylus": generate_spondylus_texture, "oyster_held": generate_pearl_oyster_texture,
                "ulva": generate_ulva_texture, "rock_algae_turf": generate_turf_texture,
                "caulerpa": generate_caulerpa_texture, "sargassum": generate_sargassum_texture,
                "eisenia": generate_eisenia_texture, "porites": generate_porites_texture,
                "pocillopora": generate_pocillopora_texture, "pavona_plate": generate_pavona_plate_texture,
                "sea_fan": generate_pacifigorgia_texture, "tubastraea": generate_tubastraea_texture,
                "black_coral": generate_antipathes_texture, "pencil_urchin": generate_eucidaris_texture,
                "barnacle": generate_barnacle_texture, "coralline_crust": generate_coralline_texture,
                "padina": generate_padina_texture, "codium": generate_codium_texture}

if __name__ == "__main__":
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    print("[make_reef] 1/2 textures", only or "(all)")
    reset_scene()
    if not only:
        generate_textures()
    for name, fn in OWN_TEXTURES.items():
        if not only or name in only:
            fn()

    print("[make_reef] 2/2 meshes")
    for name, fn, count in BUILDERS:
        if only and name not in only:
            continue
        for v in range(count):
            reset_scene()
            fn(v)

    print("[make_reef] DONE ->", TEX_OUT, "and", MESH_OUT)
