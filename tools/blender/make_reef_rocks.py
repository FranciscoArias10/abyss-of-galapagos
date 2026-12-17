# Generates the seamless PBR basalt & marine moss maps (the seafloor shader's
# rock slopes and moss beds, and the close-up detail layer of
# shaders/volcanic_rock.gdshader). The rocks themselves, the sea arch and the
# cave included, are modelled by tools/blender/make_volcanic_rocks.py.
#
# Run headless with Blender 5.3:
#   & "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python tools/blender/make_reef_rocks.py
#
# Outputs:
#   assets/textures/seafloor/rock_{albedo,normal,height}.png   (1024x1024 seamless volcanic basalt)
#   assets/textures/seafloor/moss_{albedo,normal,rough_ao}.png (512x512 seamless emerald/olive marine moss)

import bpy, os, sys, math
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX_OUT = os.path.join(ROOT, "assets", "textures", "seafloor")
os.makedirs(TEX_OUT, exist_ok=True)


# ==============================================================================
# PART 1: VECTORIZED 2D PERIODIC NOISE TOOLKIT
# ==============================================================================

def _hash2(ix, iy, seed):
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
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


if __name__ == "__main__":
    print("[make_reef_rocks] baking the seamless volcanic basalt & marine moss PBR textures...")
    bake_rock_and_moss_textures()
    print("[make_reef_rocks] DONE ->", TEX_OUT)
