# Generates 100% original Galápagos volcanic reef geology, mossy boulders,
# terraced basalt ledges (replacing broken procedural basalt_columns), coral
# pinnacles, low reef slabs, a sculpted natural volcanic sea arch (replacing
# the stacked-sphere SunkenArch), plus seamless PBR basalt & marine moss maps.
#
# Run headless with Blender 5.3:
#   & "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python tools/blender/make_reef_rocks.py
#
# Outputs:
#   assets/textures/seafloor/rock_{albedo,normal,height}.png   (1024x1024 seamless volcanic basalt)
#   assets/textures/seafloor/moss_{albedo,normal,rough_ao}.png (512x512 seamless emerald/olive marine moss)
#   assets/reef/volcanic_boulder_{0..3}.glb   (4 sculpted massive mossy volcanic boulders)
#   assets/reef/reef_ledge_{0..2}.glb         (3 stratified basalt reef outcrops / ledges)
#   assets/reef/reef_pinnacle_{0..1}.glb      (2 towering coral-reef bommies / sea stacks)
#   assets/reef/reef_slab_{0..1}.glb          (2 broad low-profile mossy reef pavement slabs)
#   assets/reef/sea_arch.glb                  (1 monumental natural volcanic sea arch)
#
# Vertex COLOR attribute conventions for shaders/rock.gdshader (when use_vcol = 1.0):
#   COLOR.r = cavity / baked ambient occlusion (0.25 deep crevices .. 1.0 exposed ridges)
#   COLOR.g = upward marine moss / algal turf mask (0 steep overhangs .. 1 sunlit mossy tops)
#   COLOR.b = coralline crust & mineral edge wear mask (0 hollows .. 1 encrusted ledges/rims)
#   COLOR.a = 1.0

import bpy, bmesh, os, sys, math
import numpy as np
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX_OUT = os.path.join(ROOT, "assets", "textures", "seafloor")
MESH_OUT = os.path.join(ROOT, "assets", "reef")
os.makedirs(TEX_OUT, exist_ok=True)
os.makedirs(MESH_OUT, exist_ok=True)


# ==============================================================================
# PART 1: VECTORIZED 2D PERIODIC & 3D PROCEDURAL NOISE TOOLKIT
# ==============================================================================

def _hash2(ix, iy, seed):
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFFFFFF) / 4294967296.0


def _hash3(ix, iy, iz, seed):
    n = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFFFFFF) / 4294967296.0


def ss(a, b, x):
    """Smoothstep supporting both ascending (a < b) and descending (a > b) edges."""
    if abs(b - a) < 1e-8:
        return np.zeros_like(x, dtype=np.float32)
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return (t * t * (3.0 - 2.0 * t)).astype(np.float32)


def tile_value_noise(res, freq, seed):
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
    return (a * (1.0 - uy) + b * uy).astype(np.float32)


def tile_fbm(res, base_freq, octaves=5, seed=1, gain=0.52):
    out = np.zeros((res, res), dtype=np.float32)
    amp = 0.5
    norm = 0.0
    for o in range(octaves):
        f = base_freq * (1 << o)
        out += tile_value_noise(res, f, seed + o * 37) * amp
        norm += amp
        amp *= gain
    return out / norm


def tile_ridged(res, base_freq, octaves=4, seed=1):
    out = np.zeros((res, res), dtype=np.float32)
    amp = 0.55
    norm = 0.0
    for o in range(octaves):
        f = base_freq * (1 << o)
        v = 1.0 - np.abs(tile_value_noise(res, f, seed + o * 53) * 2.0 - 1.0)
        out += (v * v) * amp
        norm += amp
        amp *= 0.5
    return out / norm


def tile_worley(res, cells, seed=1):
    rng = np.random.default_rng(seed)
    pts_x = (np.arange(cells)[:, None] + rng.uniform(0.10, 0.90, (cells, cells))) / cells
    pts_y = (np.arange(cells)[None, :] + rng.uniform(0.10, 0.90, (cells, cells))) / cells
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
            ddx = gx - pts_x[nx, ny]
            ddy = gy - pts_y[nx, ny]
            ddx -= np.round(ddx)
            ddy -= np.round(ddy)
            d = np.sqrt(ddx * ddx + ddy * ddy) * cells
            m1 = d < f1
            f2 = np.where(m1, f1, np.minimum(f2, d))
            f1 = np.where(m1, d, f1)
    return f1, f2 - f1


def noise3d(pts, freq, seed):
    """Vectorized 3D smooth value noise for Nx3 array of points."""
    p = pts * freq
    i = np.floor(p).astype(np.int64)
    f = p - i
    u = f * f * (3.0 - 2.0 * f)
    ix, iy, iz = i[:, 0], i[:, 1], i[:, 2]
    ux, uy, uz = u[:, 0], u[:, 1], u[:, 2]

    def h(dx, dy, dz):
        return _hash3(ix + dx, iy + dy, iz + dz, seed)

    c00 = h(0, 0, 0) * (1.0 - ux) + h(1, 0, 0) * ux
    c10 = h(0, 1, 0) * (1.0 - ux) + h(1, 1, 0) * ux
    c01 = h(0, 0, 1) * (1.0 - ux) + h(1, 0, 1) * ux
    c11 = h(0, 1, 1) * (1.0 - ux) + h(1, 1, 1) * ux
    c0 = c00 * (1.0 - uy) + c10 * uy
    c1 = c01 * (1.0 - uy) + c11 * uy
    return (c0 * (1.0 - uz) + c1 * uz).astype(np.float32)


def fbm3d(pts, freq=1.0, octaves=4, seed=1):
    out = np.zeros(len(pts), dtype=np.float32)
    amp = 0.5
    norm = 0.0
    for o in range(octaves):
        out += noise3d(pts, freq * (2.0 ** o), seed + o * 41) * amp
        norm += amp
        amp *= 0.5
    return out / norm


def ridged3d(pts, freq=1.0, octaves=3, seed=1):
    out = np.zeros(len(pts), dtype=np.float32)
    amp = 0.55
    norm = 0.0
    for o in range(octaves):
        n = 1.0 - np.abs(noise3d(pts, freq * (2.0 ** o), seed + o * 59) * 2.0 - 1.0)
        out += (n * n) * amp
        norm += amp
        amp *= 0.5
    return out / norm


def voronoi3d(pts, freq=1.0, seed=1):
    """Vectorized 3D Voronoi F1 and F2-F1 (cleavage crack distance) for Nx3 points."""
    p = pts * freq
    base = np.floor(p).astype(np.int64)
    f1 = np.full(len(pts), 1e9, dtype=np.float32)
    f2 = np.full(len(pts), 1e9, dtype=np.float32)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                cx = base[:, 0] + dx
                cy = base[:, 1] + dy
                cz = base[:, 2] + dz
                jx = 0.15 + 0.70 * _hash3(cx, cy, cz, seed + 11)
                jy = 0.15 + 0.70 * _hash3(cx, cy, cz, seed + 23)
                jz = 0.15 + 0.70 * _hash3(cx, cy, cz, seed + 37)
                ddx = p[:, 0] - (cx + jx)
                ddy = p[:, 1] - (cy + jy)
                ddz = p[:, 2] - (cz + jz)
                d = np.sqrt(ddx * ddx + ddy * ddy + ddz * ddz)
                m = d < f1
                f2 = np.where(m, f1, np.minimum(f2, d))
                f1 = np.where(m, d, f1)
    return f1, f2 - f1


def height_to_normal(h, strength=5.0, flip_y=True):
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    nx = -dx * strength
    ny = (dy if flip_y else -dy) * strength
    nz = np.ones_like(h)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    return np.clip(np.stack([nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, nz * inv * 0.5 + 0.5], axis=-1), 0.0, 1.0)


def save_png(path, rgb_float, srgb=False):
    rgb = np.clip(rgb_float, 0.0, 1.0).astype(np.float32)
    if srgb:
        rgb = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * np.power(np.maximum(rgb, 1e-7), 1.0 / 2.4) - 0.055)
    h, w = rgb.shape[:2]
    rgba = np.concatenate([rgb, np.ones((h, w, 1), dtype=np.float32)], axis=-1)
    rgba = np.ascontiguousarray(np.flipud(np.clip(rgba, 0.0, 1.0)), dtype=np.float32)
    img = bpy.data.images.new("_tmp_rock_tex", width=w, height=h, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print(f"  saved {os.path.basename(path)} mean={rgb.reshape(-1, 3).mean(0).round(3)}")


# ==============================================================================
# PART 2: SEAMLESS VOLCANIC BASALT & GALÁPAGOS MARINE MOSS PBR TEXTURES
# ==============================================================================

def warp_sample(arr, dx, dy):
    """Periodic bilinear domain-warp of an HxW array by normalized offsets dx, dy in tiles."""
    res = arr.shape[0]
    y, x = np.mgrid[0:res, 0:res]
    fx = (x + dx * res) % res
    fy = (y + dy * res) % res
    ix0 = np.floor(fx).astype(np.int32)
    iy0 = np.floor(fy).astype(np.int32)
    ix1 = (ix0 + 1) % res
    iy1 = (iy0 + 1) % res
    tx = (fx - ix0).astype(np.float32)
    ty = (fy - iy0).astype(np.float32)
    a = arr[iy0, ix0] * (1.0 - tx) + arr[iy0, ix1] * tx
    b = arr[iy1, ix0] * (1.0 - tx) + arr[iy1, ix1] * tx
    return (a * (1.0 - ty) + b * ty).astype(np.float32)


def bake_rock_and_moss_textures():
    # --- 1. PHOTOREALISTIC STRATIFIED VOLCANIC BASALT (1024x1024)
    # Uses domain-warped multi-octave ridged lava flow, jagged fractured shale/basalt
    # cleavage, irregular micro-vesicle roughness (zero circular polka dots or
    # geometric Voronoi grids!), and organic crusty coralline algae (height.b).
    R = 1024
    y, x = np.mgrid[0:R, 0:R]
    v = y / float(R)

    wx = (tile_fbm(R, 4, 4, seed=701) - 0.5) * 0.14
    wy = (tile_fbm(R, 4, 4, seed=709) - 0.5) * 0.14
    wx2 = (tile_fbm(R, 12, 3, seed=713) - 0.5) * 0.04
    wy2 = (tile_fbm(R, 12, 3, seed=717) - 0.5) * 0.04

    # Domain-warped volcanic crags & strata
    r_macro = warp_sample(tile_ridged(R, 5, 5, seed=719), wx, wy)
    r_mid = warp_sample(tile_ridged(R, 14, 4, seed=727), wx * 0.7 + wx2, wy * 0.7 + wy2)
    f_grain = warp_sample(tile_fbm(R, 28, 4, seed=743), wx2, wy2)
    f_micro = tile_fbm(R, 72, 3, seed=751)
    f_fine = tile_fbm(R, 128, 2, seed=757)

    # Organic lava flow layering (horizontal bedding planes broken up by domain warp)
    strata = np.sin((v * 7.0 + r_macro * 1.4 + wx * 6.0) * math.tau) * 0.5 + 0.5
    strata = np.power(strata, 0.7)

    # Natural jagged fracture crevices (warped ridged valleys — organic, NEVER straight lines!)
    _, raw_edge = tile_worley(R, 6, seed=733)
    w_edge = warp_sample(raw_edge, wx * 1.5 + wx2 * 1.8, wy * 1.5 + wy2 * 1.8)
    cracks = ss(0.055, 0.004, w_edge) * ss(0.28, 0.72, r_macro)
    # fine secondary rock fissures from inverted sharp ridges
    fissures = ss(0.18, 0.02, r_mid) * 0.55
    crevice = np.clip(cracks + fissures, 0.0, 1.0)

    # Irregular volcanic scoria micro-pitting (high-frequency ridged pores, not dots)
    scoria = ss(0.24, 0.04, f_micro) * ss(0.35, 0.70, f_grain)

    # Crusty calcareous pink-lavender coralline algae patches (height.b)
    cor_macro = warp_sample(tile_fbm(R, 4, 4, seed=773), wx * 0.8, wy * 0.8)
    cor_detail = tile_ridged(R, 24, 3, seed=787)
    coral = ss(0.58, 0.68, cor_macro + (cor_detail - 0.5) * 0.24) * (1.0 - crevice * 0.90)

    H = (
        0.34 * r_macro
        + 0.22 * r_mid
        + 0.16 * strata
        + 0.14 * f_grain
        + 0.08 * f_micro
        + 0.06 * f_fine
        - 0.24 * cracks
        - 0.12 * fissures
        - 0.07 * scoria
        + 0.05 * coral * (0.5 + 0.5 * cor_detail)
    )
    H = (H - H.min()) / max(H.max() - H.min(), 1e-6)
    cav = np.clip(0.30 + 0.68 * H - 0.35 * crevice - 0.12 * scoria + 0.10 * r_mid, 0.12, 1.0)

    # Rich dark Galápagos volcanic basalt albedo (linear -> sRGB)
    basalt_dark = np.array([0.045, 0.048, 0.052])
    basalt_mid = np.array([0.110, 0.108, 0.102])
    basalt_hi = np.array([0.215, 0.205, 0.188])
    col = basalt_dark[None, None, :] * (1.0 - H[..., None]) + basalt_mid[None, None, :] * H[..., None]
    ridge_hi = ss(0.55, 0.88, r_macro * 0.6 + r_mid * 0.4) * (1.0 - crevice)
    col = col * (1.0 - 0.42 * ridge_hi[..., None]) + basalt_hi[None, None, :] * (0.42 * ridge_hi[..., None])
    # Subtle warm oxidized iron-basalt & mineral olive variation
    rust_m = ss(0.54, 0.80, warp_sample(tile_fbm(R, 3, 3, seed=797), wx, wy)) * (1.0 - coral)
    col = col * (1.0 - 0.32 * rust_m[..., None]) + np.array([0.155, 0.095, 0.058])[None, None, :] * (0.32 * rust_m[..., None])
    # Darken crevices & scoria micro-pits
    col *= (1.0 - 0.65 * cracks[..., None]) * (1.0 - 0.38 * fissures[..., None]) * (1.0 - 0.35 * scoria[..., None])
    col *= (0.84 + 0.32 * f_fine[..., None])
    # Subtle coralline crust tint (main blending happens dynamically underwater in rock.gdshader)
    pink = np.array([0.46, 0.24, 0.31])[None, None, :] * (0.76 + 0.44 * cor_detail[..., None])
    col = col * (1.0 - 0.55 * coral[..., None]) + pink * (0.55 * coral[..., None])

    nrm = height_to_normal(H, strength=13.0, flip_y=True)
    save_png(os.path.join(TEX_OUT, "rock_albedo.png"), col, srgb=True)
    save_png(os.path.join(TEX_OUT, "rock_normal.png"), nrm, srgb=False)
    save_png(os.path.join(TEX_OUT, "rock_height.png"), np.stack([H, cav, coral], axis=-1), srgb=False)

    # --- 2. GALÁPAGOS MARINE MOSS & FILAMENTOUS ALGAL TURF (512x512 seamless)
    # Feathery, fibrous, tufted Ulva / green sea moss carpet (like the iguana rocks
    # in Photos 7 & 8): multi-scale domain-warped organic moss fronds, sunlit lime-olive
    # velvet ridges, deep emerald-forest shadows, and patches of brown/maroon turf algae.
    M = 512
    mwx = (tile_fbm(M, 6, 4, seed=809) - 0.5) * 0.16
    mwy = (tile_fbm(M, 6, 4, seed=811) - 0.5) * 0.16
    m_clump = warp_sample(tile_fbm(M, 5, 4, seed=821), mwx * 0.6, mwy * 0.6)
    m_frond = warp_sample(tile_ridged(M, 18, 4, seed=827), mwx, mwy)
    m_fine = warp_sample(tile_ridged(M, 44, 3, seed=839), mwx * 0.4, mwy * 0.4)
    m_velvet = tile_fbm(M, 96, 2, seed=853)
    m_brown = warp_sample(tile_fbm(M, 4, 3, seed=857), mwx, mwy)
    m_red = warp_sample(tile_fbm(M, 6, 3, seed=863), mwx, mwy)

    h_moss = np.clip(0.28 * m_clump + 0.34 * m_frond + 0.24 * m_fine + 0.14 * m_velvet, 0.0, 1.0)
    h_moss = (h_moss - h_moss.min()) / max(h_moss.max() - h_moss.min(), 1e-6)
    ao_moss = np.clip(0.22 + 0.56 * h_moss + 0.22 * m_frond, 0.18, 1.0)

    c_shadow = np.array([0.028, 0.085, 0.022])   # deep damp emerald moss pocket
    c_mid = np.array([0.115, 0.265, 0.042])      # lush Galápagos Ulva green
    c_bright = np.array([0.285, 0.425, 0.062])   # sunlit olive-chartreuse filamentous tips
    c_sarg = np.array([0.235, 0.175, 0.038])     # golden-brown Sargassum turf patch
    c_red = np.array([0.210, 0.055, 0.065])      # dark burgundy red algae patch

    t1 = ss(0.18, 0.62, h_moss)[..., None]
    t2 = ss(0.56, 0.92, h_moss * 0.65 + m_fine * 0.35)[..., None]
    alb_moss = c_shadow[None, None, :] * (1.0 - t1) + c_mid[None, None, :] * t1
    alb_moss = alb_moss * (1.0 - t2) + c_bright[None, None, :] * t2

    sarg_k = ss(0.56, 0.78, m_brown)[..., None] * 0.48
    red_k = ss(0.64, 0.82, m_red)[..., None] * (1.0 - t2 * 0.6) * 0.42
    alb_moss = alb_moss * (1.0 - sarg_k) + c_sarg[None, None, :] * sarg_k
    alb_moss = alb_moss * (1.0 - red_k) + c_red[None, None, :] * red_k
    alb_moss *= (0.78 + 0.42 * m_velvet[..., None])

    nrm_moss = height_to_normal(h_moss, strength=10.5, flip_y=True)
    rough_moss = np.clip(0.82 + 0.16 * (1.0 - m_fine) - 0.10 * m_velvet, 0.62, 0.98)
    save_png(os.path.join(TEX_OUT, "moss_albedo.png"), alb_moss, srgb=True)
    save_png(os.path.join(TEX_OUT, "moss_normal.png"), nrm_moss, srgb=False)
    save_png(os.path.join(TEX_OUT, "moss_rough_ao.png"), np.stack([rough_moss, ao_moss, np.zeros_like(rough_moss)], axis=-1), srgb=False)


# ==============================================================================
# PART 3: SCULPTED VOLCANIC GEOLOGY HELPERS (MANIFOLD & OUTWARD-FACING!)
# ==============================================================================

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def smin(a, b, k=0.25):
    """Smooth minimum for organic rock bevels and cleavage planes."""
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b * (1.0 - h) + a * h - k * h * (1.0 - h)


def sculpt_rock_body(pts, seed, scale_xyz=(1.0, 1.0, 1.0), terrace=0.22, n_planes=7, crag=0.32, bury_z=-0.42, columnar=0.0):
    """Turns unit-sphere points into a realistic angular, stratified, craggy volcanic rock."""
    rng = np.random.default_rng(seed)
    dirs = pts / np.maximum(np.linalg.norm(pts, axis=1, keepdims=True), 1e-6)
    p = dirs * np.array(scale_xyz, dtype=np.float32)

    # 1. Planar volcanic cleavage facets (gives angular basalt character, kills "balloon sphere" look!)
    r_cur = np.linalg.norm(p, axis=1)
    for pi in range(n_planes):
        n = rng.normal(size=3).astype(np.float32)
        n[2] *= 0.85
        n /= max(np.linalg.norm(n), 1e-6)
        dist = rng.uniform(0.68, 0.96) * np.linalg.norm(n * np.array(scale_xyz, dtype=np.float32))
        proj = p @ n
        excess = np.maximum(0.0, proj - dist)
        # smooth bevel into plane
        cut = excess * ss(0.0, 0.35, excess)
        p -= cut[:, None] * n[None, :] * 0.72

    # 2. Multi-scale 3D Voronoi fractures + ridged volcanic crags
    s_mean = float(np.mean(scale_xyz))
    q = p / max(s_mean, 0.5)
    f1, edge = voronoi3d(q, freq=1.65, seed=seed + 101)
    f1_b, edge_b = voronoi3d(q, freq=3.4, seed=seed + 211)
    ridge = ridged3d(q, freq=1.4, octaves=4, seed=seed + 307)
    fbm = fbm3d(q, freq=2.2, octaves=4, seed=seed + 409)

    crack = ss(0.16, 0.0, edge) * 0.14 + ss(0.14, 0.0, edge_b) * 0.07
    disp = (ridge - 0.48) * crag + (fbm - 0.5) * (crag * 0.55) - crack

    # optional subtle natural volcanic basalt ribbing on cliff sides (solid, never hollow!)
    if columnar > 0.0:
        ang = np.arctan2(p[:, 1], p[:, 0])
        side_mask = 1.0 - np.abs(dirs[:, 2])
        rib = np.abs(np.sin(ang * rng.integers(5, 8) + fbm * 1.4))
        disp += (rib - 0.5) * columnar * side_mask

    out_dir = p / np.maximum(np.linalg.norm(p, axis=1, keepdims=True), 1e-6)
    p = p + out_dir * (disp * s_mean)[:, None]

    # 3. Horizontal volcanic lava terracing (creates flat coral shelves & overhangs!)
    if terrace > 0.0:
        z_norm = p[:, 2] / max(scale_xyz[2], 0.5)
        step_freq = rng.uniform(2.6, 3.8)
        step_wave = np.sin(z_norm * math.tau * step_freq + fbm * 2.2)
        # flatten shelves horizontally while bulging ledges slightly outward
        p[:, 2] += step_wave * terrace * 0.22 * scale_xyz[2]
        ledge_out = np.maximum(0.0, step_wave) * terrace * 0.35
        xy = p[:, :2]
        xy_len = np.maximum(np.linalg.norm(xy, axis=1, keepdims=True), 1e-4)
        p[:, :2] += (xy / xy_len) * (ledge_out * s_mean)[:, None]

    # 4. Anchor bottom solidly beneath origin so rocks never float on sloped seabed
    z_min = float(p[:, 2].min())
    p[:, 2] -= (z_min - bury_z)
    # gentle flare at the buried foot so boulders root organically into sand
    foot = ss(0.45, bury_z, p[:, 2])
    p[:, :2] *= (1.0 + 0.14 * foot)[:, None]

    # Return cavity / moss / coralline signals for vertex color baking
    cav = np.clip(0.38 + 0.45 * ridge - 0.42 * crack + 0.22 * fbm, 0.22, 1.0)
    return p, cav, crack, ridge


def add_sculpted_rock_to_bm(bm, pts, faces):
    verts = [bm.verts.new(tuple(pt)) for pt in pts]
    for f in faces:
        try:
            bm.faces.new(tuple(verts[i] for i in f))
        except ValueError:
            pass


def make_icosphere_arrays(subdiv=4):
    bm_tmp = bmesh.new()
    bmesh.ops.create_icosphere(bm_tmp, subdivisions=subdiv, radius=1.0)
    bm_tmp.verts.ensure_lookup_table()
    pts = np.array([list(v.co) for v in bm_tmp.verts], dtype=np.float32)
    faces = [[v.index for v in f.verts] for f in bm_tmp.faces]
    bm_tmp.free()
    return pts, faces


def finalize_and_export_rock(name, bm, filename, moss_bias=0.0):
    # Guarantee manifold outward-facing normals (strictly prevents inside-out meshes!)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()

    # Check signed volume; if somehow inverted, flip all faces
    vol = bm.calc_volume(signed=True)
    if vol < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        bm.normal_update()

    # Bake geological vertex colors:
    #   R = ambient occlusion / cavity
    #   G = upward marine moss / algae mask
    #   B = coralline crust & mineral ridge wear
    col_layer = bm.loops.layers.color.new("Col")
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # Compute vertex heights & local concavity (vertex vs neighbor average)
    bm.verts.ensure_lookup_table()
    zs = np.array([v.co.z for v in bm.verts], dtype=np.float32)
    z_min, z_max = float(zs.min()), float(zs.max())
    z_span = max(z_max - z_min, 0.5)

    v_cols = []
    for v in bm.verts:
        n = v.normal
        # local curvature: positive = convex ridge, negative = concave crevice
        if len(v.link_edges) > 0:
            avg = Vector((0.0, 0.0, 0.0))
            for e in v.link_edges:
                avg += e.other_vert(v).co
            avg /= len(v.link_edges)
            curv = (v.co - avg).dot(n)
        else:
            curv = 0.0
        h_norm = max(0.0, min(1.0, (v.co.z - z_min) / z_span))
        up = max(0.0, min(1.0, n.z))

        # R: AO darkens bottom skirt, overhangs, and concave cracks
        ao = 0.34 + 0.42 * (h_norm ** 0.55) + 0.24 * up + curv * 1.4
        ao = max(0.24, min(1.0, ao))

        # G: lush Galápagos marine moss carpets upward tops & sheltered ledges
        moss = max(0.0, min(1.0, ((up - 0.22) / 0.55) * (0.45 + 0.55 * h_norm) + moss_bias - max(0.0, curv) * 0.6))

        # B: pink/lavender coralline crust favors mid-slopes, shelves, and rocky shoulders
        slope_band = max(0.0, 1.0 - abs(up - 0.45) * 1.9)
        cor = max(0.0, min(1.0, slope_band * (0.35 + 0.65 * h_norm) + max(0.0, curv) * 1.2))

        v_cols.append((ao, moss, cor, 1.0))

    for f in bm.faces:
        # simple box-projected UVs (rock.gdshader uses world triplanar, UVs are for tangent completeness)
        fn = f.normal
        ax, ay, az = abs(fn.x), abs(fn.y), abs(fn.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_layer].uv = (co.x * 0.35, co.y * 0.35)
            elif ax >= ay:
                loop[uv_layer].uv = (co.y * 0.35, co.z * 0.35)
            else:
                loop[uv_layer].uv = (co.x * 0.35, co.z * 0.35)
            loop[col_layer] = v_cols[loop.vert.index]

    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.update()

    mat = bpy.data.materials.new(name=name)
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
    print(f"  exported {filename} ({len(me.polygons)} faces, vol={vol:.1f})")
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(me, do_unlink=True)
    bpy.data.materials.remove(mat, do_unlink=True)


# ==============================================================================
# PART 4: ROCK FORMATIONS & MONUMENTAL SEA ARCH
# ==============================================================================

def build_volcanic_boulders():
    """4 distinct sculpted Galápagos mossy volcanic boulders (2.5-3.4 m base radius)."""
    base_pts, base_faces = make_icosphere_arrays(subdiv=4)
    specs = [
        # (seed, scale_xyz, terrace, n_planes, crag, moss_bias, twin_lobes)
        (1101, (2.6, 2.2, 1.95), 0.24, 8, 0.30, 0.14, None),                                # Angular mossy monolith
        (1203, (3.2, 2.7, 2.15), 0.30, 6, 0.34, 0.20, [(1.6, 0.9, -0.1, (1.5, 1.3, 1.1))]), # Broad terraced reef boulder
        (1307, (2.5, 2.4, 2.40), 0.26, 7, 0.36, 0.16, [(-1.5, 0.7, 0.0, (1.7, 1.5, 1.6))]), # Twin-peaked cleft boulder
        (1409, (3.4, 2.9, 1.70), 0.34, 7, 0.28, 0.24, [(1.8, -1.0, -0.15, (1.6, 1.4, 1.0))]), # Wide mossy table-rock
    ]
    for idx, (seed, scl, terr, npl, crag, mbias, extras) in enumerate(specs):
        reset_scene()
        bm = bmesh.new()
        p, _, _, _ = sculpt_rock_body(base_pts, seed, scl, terr, npl, crag, bury_z=-0.50)
        add_sculpted_rock_to_bm(bm, p, base_faces)
        if extras:
            sub_pts, sub_faces = make_icosphere_arrays(subdiv=3)
            for ei, (ox, oy, oz, es) in enumerate(extras):
                pe, _, _, _ = sculpt_rock_body(sub_pts, seed + 55 * (ei + 1), es, terr * 0.8, 6, crag, bury_z=-0.45)
                pe += np.array([ox, oy, oz], dtype=np.float32)
                add_sculpted_rock_to_bm(bm, pe, sub_faces)
        finalize_and_export_rock(f"volcanic_boulder_{idx}", bm, f"volcanic_boulder_{idx}.glb", moss_bias=mbias)


def build_reef_ledges():
    """3 massive stratified volcanic reef outcrops / stepped ledges (replaces broken basalt_columns)."""
    main_pts, main_faces = make_icosphere_arrays(subdiv=4)
    sub_pts, sub_faces = make_icosphere_arrays(subdiv=3)
    configs = [
        # Stratified stepped volcanic cliff shelf (inspired by deep basalt ledge photo + Sur Ridge rock)
        (2101, [
            ((0.0, 0.0, 0.0), (4.6, 3.2, 2.8), 0.42, 9, 0.34, 0.12),
            ((2.9, 1.2, -0.2), (2.8, 2.4, 1.9), 0.38, 7, 0.32, 0.08),
            ((-2.7, -0.9, -0.25), (2.6, 2.3, 1.65), 0.36, 7, 0.30, 0.08),
            ((0.5, -1.8, -0.35), (2.2, 1.9, 1.2), 0.30, 6, 0.28, 0.0),
        ]),
        # Asymmetric overhanging reef ridge with stepped coral benches
        (2207, [
            ((0.0, 0.0, 0.0), (5.2, 3.0, 3.3), 0.46, 8, 0.36, 0.14),
            ((-3.2, 1.1, -0.2), (3.0, 2.5, 2.1), 0.40, 7, 0.32, 0.10),
            ((3.0, -0.8, -0.3), (2.5, 2.2, 1.5), 0.34, 6, 0.30, 0.06),
        ]),
        # Craggy multi-tier volcanic promontory with subtle natural basalt flutes
        (2311, [
            ((0.0, 0.0, 0.0), (4.2, 3.8, 3.8), 0.38, 9, 0.34, 0.18),
            ((2.6, -1.6, -0.25), (2.9, 2.3, 2.4), 0.36, 8, 0.32, 0.14),
            ((-2.4, 1.8, -0.3), (2.7, 2.4, 2.0), 0.34, 7, 0.30, 0.12),
        ]),
    ]
    for idx, (seed, blocks) in enumerate(configs):
        reset_scene()
        bm = bmesh.new()
        for bi, (off, scl, terr, npl, crag, col_amt) in enumerate(blocks):
            pts0, f0 = (main_pts, main_faces) if bi == 0 else (sub_pts, sub_faces)
            p, _, _, _ = sculpt_rock_body(pts0, seed + bi * 79, scl, terr, npl, crag, bury_z=-0.75, columnar=col_amt)
            p += np.array(off, dtype=np.float32)
            add_sculpted_rock_to_bm(bm, p, f0)
        finalize_and_export_rock(f"reef_ledge_{idx}", bm, f"reef_ledge_{idx}.glb", moss_bias=0.18)


def build_reef_pinnacles():
    """2 towering coral-reef bommies / volcanic sea stacks (inspired by photo 4)."""
    main_pts, main_faces = make_icosphere_arrays(subdiv=4)
    sub_pts, sub_faces = make_icosphere_arrays(subdiv=3)
    for idx in range(2):
        reset_scene()
        bm = bmesh.new()
        seed = 3100 + idx * 113
        # Core towering craggy volcanic spire (6-7.5 m tall, wider flanged base + stepped shelves)
        h_scale = 4.4 if idx == 0 else 5.1
        p, _, _, _ = sculpt_rock_body(main_pts, seed, (2.7, 2.4, h_scale), terrace=0.45, n_planes=9, crag=0.38, bury_z=-0.85, columnar=0.14)
        # Taper softly toward top while keeping a broad flat crown for coral gardens
        z_frac = np.clip((p[:, 2] + 0.85) / (h_scale * 2.0), 0.0, 1.0)
        flare = 1.22 - 0.38 * z_frac + 0.18 * np.sin(z_frac * math.pi * 2.5)
        p[:, :2] *= flare[:, None]
        # Slight natural volcanic lean
        p[:, 0] += (z_frac ** 1.6) * (0.65 if idx == 0 else -0.55)
        add_sculpted_rock_to_bm(bm, p, main_faces)

        # 3 buttress boulders fused around the foot & lower flanks (creates swim-around crevices)
        rng = np.random.default_rng(seed + 19)
        for bi in range(3):
            a = bi * (math.tau / 3.0) + rng.uniform(-0.35, 0.35)
            d = rng.uniform(1.8, 2.5)
            bh = rng.uniform(1.5, 2.6)
            br = rng.uniform(1.4, 2.1)
            pb, _, _, _ = sculpt_rock_body(sub_pts, seed + 41 + bi * 29, (br, br * 0.88, bh), terrace=0.32, n_planes=7, crag=0.34, bury_z=-0.75)
            pb += np.array([math.cos(a) * d, math.sin(a) * d, 0.0], dtype=np.float32)
            add_sculpted_rock_to_bm(bm, pb, sub_faces)
        finalize_and_export_rock(f"reef_pinnacle_{idx}", bm, f"reef_pinnacle_{idx}.glb", moss_bias=0.15)


def build_reef_slabs():
    """2 broad, low mossy reef pavement outcrops that break up flat sand into Galápagos reef floor."""
    main_pts, main_faces = make_icosphere_arrays(subdiv=4)
    sub_pts, sub_faces = make_icosphere_arrays(subdiv=3)
    for idx in range(2):
        reset_scene()
        bm = bmesh.new()
        seed = 4100 + idx * 97
        p, _, _, _ = sculpt_rock_body(main_pts, seed, (4.8, 4.1, 1.05 if idx == 0 else 1.25), terrace=0.28, n_planes=6, crag=0.35, bury_z=-0.55)
        add_sculpted_rock_to_bm(bm, p, main_faces)
        rng = np.random.default_rng(seed + 7)
        for bi in range(3):
            a = bi * (math.tau / 3.0) + rng.uniform(-0.4, 0.4)
            d = rng.uniform(2.1, 3.1)
            pb, _, _, _ = sculpt_rock_body(sub_pts, seed + 33 + bi * 19, (2.2, 1.9, rng.uniform(0.75, 1.15)), terrace=0.22, n_planes=6, crag=0.30, bury_z=-0.50)
            pb += np.array([math.cos(a) * d, math.sin(a) * d, 0.0], dtype=np.float32)
            add_sculpted_rock_to_bm(bm, pb, sub_faces)
        finalize_and_export_rock(f"reef_slab_{idx}", bm, f"reef_slab_{idx}.glb", moss_bias=0.28)


def build_sea_arch():
    """Monumental sculpted natural volcanic sea arch (inspired by Galápagos Darwin's Arch).
    Replaces the nonsensical stacked-sphere SunkenArch with a single watertight,
    stratified, mossy volcanic bridge spanning ~26 m wide x ~16.5 m tall.
    """
    reset_scene()
    bm = bmesh.new()
    seed = 5911
    n_spine = 44
    n_ring = 22

    # Swept manifold tube along a weathered organic catenary/volcanic arch curve
    # Starts buried deep at left pillar (-13, 0, -4), arches over (0, 0, 14.5), down to (+13, 0, -4)
    spine_pts = []
    for i in range(n_spine + 1):
        t = i / float(n_spine)
        ang = (t - 0.5) * math.pi * 1.14   # slightly past vertical at the base so legs flare outward
        # asymmetric natural erosion: left buttress slightly thicker/steeper than right
        x = math.sin(ang) * 13.8 + 0.5 * math.sin(t * math.tau)
        z = math.cos(ang) * 16.5 - 2.2
        y = 0.9 * math.sin(t * math.pi * 2.0) + 0.4 * math.cos(t * math.pi * 3.0)
        spine_pts.append(Vector((x, y, z)))

    v_rings = []
    all_raw = []
    for i, c in enumerate(spine_pts):
        t = i / float(n_spine)
        if i == 0:
            tan = (spine_pts[1] - spine_pts[0]).normalized()
        elif i == n_spine:
            tan = (spine_pts[-1] - spine_pts[-2]).normalized()
        else:
            tan = (spine_pts[i + 1] - spine_pts[i - 1]).normalized()
        # local cross-section axes: b_side along world Y, b_rad perpendicular in XZ
        b_side = Vector((0.0, 1.0, 0.0))
        b_rad = tan.cross(b_side).normalized()
        b_side = b_rad.cross(tan).normalized()

        # cross-section size: huge splayed buttress feet -> leaner weathered arch bridge -> slightly broader keystone
        arch_mid = math.sin(t * math.pi)
        base_flare = (1.0 - arch_mid) ** 1.7
        rx = 2.35 + 3.2 * base_flare + 0.45 * math.sin(t * math.pi * 3.0)     # thickness in arch plane
        ry = 3.15 + 2.8 * base_flare + 0.55 * math.cos(t * math.pi * 2.0)     # depth across arch

        ring_coords = []
        for j in range(n_ring):
            phi = (j / float(n_ring)) * math.tau
            cp, sp = math.cos(phi), math.sin(phi)
            # flatten top crest slightly (weathered lava plateau top) and carve craggy underside vault
            rad_x = rx * (0.82 if (arch_mid > 0.65 and cp > 0.0) else 1.0)
            rad_y = ry * (1.0 + 0.14 * math.cos(phi * 2.0))
            pos = c + b_rad * (cp * rad_x) + b_side * (sp * rad_y)
            ring_coords.append(pos)
        all_raw.append(ring_coords)

    # Vectorized volcanic rock sculpting across the entire continuous arch surface
    flat_pts = np.array([[p.x, p.y, p.z] for ring in all_raw for p in ring], dtype=np.float32)
    q = flat_pts * 0.14
    _, edge = voronoi3d(q, freq=1.6, seed=seed + 11)
    _, edge2 = voronoi3d(q, freq=3.5, seed=seed + 29)
    ridge = ridged3d(q, freq=1.5, octaves=4, seed=seed + 43)
    fbm = fbm3d(q, freq=2.4, octaves=4, seed=seed + 67)
    crack = ss(0.15, 0.0, edge) * 0.75 + ss(0.12, 0.0, edge2) * 0.35

    # Compute rough outward radial direction for displacement
    centers_rep = np.repeat(np.array([[p.x, p.y, p.z] for p in spine_pts], dtype=np.float32), n_ring, axis=0)
    out_d = flat_pts - centers_rep
    out_d /= np.maximum(np.linalg.norm(out_d, axis=1, keepdims=True), 1e-5)

    # Stratified volcanic ledges along world Z
    strata = np.sin(flat_pts[:, 2] * 1.15 + fbm * 2.4)
    disp = (ridge - 0.48) * 1.45 + (fbm - 0.5) * 0.75 - crack * 0.75 + strata * 0.32
    flat_pts += out_d * disp[:, None]
    flat_pts[:, 2] += strata * 0.22

    # Build closed manifold mesh (strip + buried end caps)
    flat_pts = flat_pts.reshape(n_spine + 1, n_ring, 3)
    for i in range(n_spine + 1):
        v_rings.append([bm.verts.new(tuple(flat_pts[i, j])) for j in range(n_ring)])

    for i in range(n_spine):
        ra = v_rings[i]
        rb = v_rings[i + 1]
        for j in range(n_ring):
            j1 = (j + 1) % n_ring
            bm.faces.new((ra[j], ra[j1], rb[j1], rb[j]))

    # Cap both buried buttress bottoms so the mesh is 100% closed & watertight
    bm.faces.new(tuple(reversed(v_rings[0])))
    bm.faces.new(tuple(v_rings[-1]))

    # Add 2 dramatic flanking volcanic buttress boulders anchoring both legs into the seabed
    sub_pts, sub_faces = make_icosphere_arrays(subdiv=3)
    for bi, (ox, oy, oz, scl) in enumerate([
        (-15.2, 1.4, -1.0, (4.4, 3.8, 3.8)),
        (14.8, -1.6, -1.0, (4.1, 3.6, 3.4)),
        (-11.5, -3.2, -1.2, (3.2, 2.8, 2.5)),
        (11.8, 3.0, -1.2, (3.1, 2.7, 2.3)),
    ]):
        pb, _, _, _ = sculpt_rock_body(sub_pts, seed + 200 + bi * 37, scl, terrace=0.38, n_planes=8, crag=0.35, bury_z=-2.2)
        pb += np.array([ox, oy, oz], dtype=np.float32)
        add_sculpted_rock_to_bm(bm, pb, sub_faces)

    finalize_and_export_rock("sea_arch", bm, "sea_arch.glb", moss_bias=0.18)


if __name__ == "__main__":
    print("[make_reef_rocks] 1/2 baking volcanic basalt & Galápagos marine moss PBR textures...")
    reset_scene()
    bake_rock_and_moss_textures()

    print("[make_reef_rocks] 2/2 sculpting watertight volcanic reef formations & sea arch...")
    build_volcanic_boulders()
    build_reef_ledges()
    build_reef_pinnacles()
    build_reef_slabs()
    build_sea_arch()

    print("[make_reef_rocks] DONE ->", TEX_OUT, "and", MESH_OUT)
