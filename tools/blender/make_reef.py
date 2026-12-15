# Generates realistic Galápagos / Subnautica-inspired reef flora, corals,
# sponges, anemones, seagrass and kelp clumps with baked PBR textures.
#
# Run headless with Blender 5.3:
#   & "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python tools/blender/make_reef.py
#
# Outputs:
#   assets/textures/reef/<kind>_{albedo,normal,rough_ao}.png   (512x512 seamless PBR maps)
#   assets/reef/<asset>.glb                                    (16 sculpted organic meshes, Y-up, tangents, UV, UV2, vertex colors)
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


def generate_alpha_algae_textures():
    """Generates crisp RGBA alpha-cutout feathery marine algae & filamentous rock turf PBR sets."""
    R = TEX_RES
    y, x = np.mgrid[0:R, 0:R]
    gx = x / float(R - 1)
    gy = 1.0 - (y / float(R - 1))   # 0 at bottom (root attached to rock), 1 at top (swaying tips!)

    # --- 11. ALGAE_FROND (Photo 3: lush feathery branching emerald marine seaweed spray!)
    rng = np.random.default_rng(1401)
    height = np.zeros((R, R), dtype=np.float32)
    tip_map = np.zeros((R, R), dtype=np.float32)

    def add_seg(ax, ay, bx, by, r0, r1, t_start, t_end):
        nonlocal height, tip_map
        # fast bounding-box slice so drawing 400+ feathery branchlets runs in <0.4s!
        pad = max(r0, r1) + 0.004
        x0 = max(0, int((min(ax, bx) - pad) * R))
        x1 = min(R, int((max(ax, bx) + pad) * R) + 2)
        y0 = max(0, int((1.0 - max(ay, by) - pad) * R))
        y1 = min(R, int((1.0 - min(ay, by) + pad) * R) + 2)
        if x1 <= x0 or y1 <= y0:
            return
        sx = gx[y0:y1, x0:x1]
        sy = gy[y0:y1, x0:x1]
        cov, lt = _draw_capsule_field(sx, sy, ax, ay, bx, by, r0, r1)
        m = cov > height[y0:y1, x0:x1]
        height[y0:y1, x0:x1] = np.where(m, cov, height[y0:y1, x0:x1])
        t_val = t_start * (1.0 - lt) + t_end * lt
        tip_map[y0:y1, x0:x1] = np.where(m, t_val, tip_map[y0:y1, x0:x1])

    # 7 arching primary branching seaweed plumes radiating from holdfast (0.5, 0.0)
    # Soft organic S-curves + dense fine feathery pinnate branchlets (user Photo 3!)
    stems = [
        (0.02, 0.92, 0.16),
        (-0.22, 0.86, -0.22), (0.24, 0.85, 0.24),
        (-0.46, 0.76, -0.26), (0.48, 0.74, 0.28),
        (-0.68, 0.60, -0.20), (0.70, 0.58, 0.22),
    ]
    for s_ang, s_len, curve in stems:
        n_steps = 30
        pts = [(0.50 + math.sin(s_ang) * 0.03, 0.0)]
        for k in range(1, n_steps + 1):
            t = k / float(n_steps)
            ang = s_ang + curve * (t ** 1.2) + 0.12 * math.sin(t * 6.5 + s_ang * 4.0)
            px = pts[-1][0] + math.sin(ang) * (s_len / n_steps)
            py = pts[-1][1] + math.cos(ang) * (s_len / n_steps)
            pts.append((px, py))
            add_seg(pts[-2][0], pts[-2][1], px, py, 0.009 * (1.0 - 0.55 * t), 0.008 * (1.0 - 0.55 * t), t * 0.75, t * 0.85)
            if k >= 2:
                env = math.sin(min(1.0, t * 1.04) * math.pi) ** 0.55
                for side in (-1.0, 1.0):
                    la = ang + side * rng.uniform(0.42, 0.78)
                    ll = (0.044 + 0.092 * env) * rng.uniform(0.75, 1.15)
                    p0x, p0y = px, py
                    # 3-step curved delicate feathery pinna (soft liquid bend, no rigid sticks!)
                    for pk in range(3):
                        pt0 = pk / 3.0
                        pt1 = (pk + 1) / 3.0
                        la_k = la - side * (0.28 * pt1) + 0.08 * math.sin(t * 14.0 + pk)
                        nx = p0x + math.sin(la_k) * (ll / 3.0)
                        ny = p0y + math.cos(la_k) * (ll / 3.0)
                        rr0 = (0.0072 * (0.6 + 0.4 * env)) * (1.0 - 0.55 * pt0)
                        rr1 = (0.0072 * (0.6 + 0.4 * env)) * (1.0 - 0.62 * pt1)
                        add_seg(p0x, p0y, nx, ny, rr0, rr1, min(1.0, t + 0.08 * pt0), min(1.0, t + 0.22 * pt1))
                        if pk == 1 and ll > 0.075:
                            for sub_side in (-1.0, 1.0):
                                sa = la_k + sub_side * 0.48
                                sl = ll * 0.34
                                add_seg(nx, ny, nx + math.sin(sa) * sl, ny + math.cos(sa) * sl, 0.0046, 0.0024, min(1.0, t + 0.14), min(1.0, t + 0.26))
                        p0x, p0y = nx, ny

    nf = tile_fbm(R, 14, 3, seed=1411)
    alpha_f = np.clip((height - 0.12) / 0.30, 0.0, 1.0)
    t_pad = np.where(height > 0.02, tip_map, gy)
    c_root = np.array([0.16, 0.34, 0.12])
    c_mid = np.array([0.36, 0.68, 0.22])
    c_tip = np.array([0.66, 0.90, 0.38])
    t1 = np.clip(t_pad * 1.6, 0.0, 1.0)[..., None]
    t2 = np.clip((t_pad - 0.52) / 0.48, 0.0, 1.0)[..., None]
    rgb_f = c_root[None, None, :] * (1.0 - t1) + c_mid[None, None, :] * t1
    rgb_f = rgb_f * (1.0 - t2) + c_tip[None, None, :] * t2
    rgb_f *= (0.86 + 0.26 * nf[..., None]) * (0.82 + 0.22 * np.clip(height, 0.0, 1.0)[..., None])
    ao_f = np.clip(0.38 + 0.62 * np.power(t_pad, 0.65), 0.25, 1.0)
    rough_f = 0.36 + 0.22 * (1.0 - np.clip(height, 0.0, 1.0))
    save_png(os.path.join(TEX_OUT, "algae_frond_albedo.png"), np.concatenate([np.clip(rgb_f, 0.0, 1.0), alpha_f[..., None]], axis=-1))
    save_png(os.path.join(TEX_OUT, "algae_frond_normal.png"), height_to_normal(height, 6.5))
    save_png(os.path.join(TEX_OUT, "algae_frond_rough_ao.png"), np.stack([rough_f, ao_f, np.zeros_like(rough_f)], axis=-1))
    print("  baked PBR set: algae_frond (RGBA)")

    # --- 12. ALGAE_TURF (Photos 2 & 4: dense soft wavy filamentous Ulva & feathery rock turf!)
    rng2 = np.random.default_rng(1507)
    ht = np.zeros((R, R), dtype=np.float32)
    tt = np.zeros((R, R), dtype=np.float32)
    hue_var = np.full((R, R), 0.5, dtype=np.float32)

    def add_turf_seg(ax, ay, bx, by, r0, r1, t_start, t_end, hv):
        nonlocal ht, tt, hue_var
        pad = max(r0, r1) + 0.004
        x0 = max(0, int((min(ax, bx) - pad) * R))
        x1 = min(R, int((max(ax, bx) + pad) * R) + 2)
        y0 = max(0, int((1.0 - max(ay, by) - pad) * R))
        y1 = min(R, int((1.0 - min(ay, by) + pad) * R) + 2)
        if x1 <= x0 or y1 <= y0:
            return
        sx = gx[y0:y1, x0:x1]
        sy = gy[y0:y1, x0:x1]
        cov, lt = _draw_capsule_field(sx, sy, ax, ay, bx, by, r0, r1)
        m = cov > ht[y0:y1, x0:x1]
        ht[y0:y1, x0:x1] = np.where(m, cov, ht[y0:y1, x0:x1])
        t_val = t_start * (1.0 - lt) + t_end * lt
        tt[y0:y1, x0:x1] = np.where(m, t_val, tt[y0:y1, x0:x1])
        hue_var[y0:y1, x0:x1] = np.where(m, hv, hue_var[y0:y1, x0:x1])

    # 95 soft flowing curved sea-lettuce (Ulva) ribbons & bushy feathery filaments (Photos 2 & 4!)
    for bi in range(95):
        bx0 = 0.04 + (bi / 94.0) * 0.92 + rng2.uniform(-0.014, 0.014)
        b_len = rng2.uniform(0.30, 0.78) * (0.76 + 0.24 * math.sin(bx0 * math.pi))
        lean = rng2.uniform(-0.42, 0.42)
        wiggle = rng2.uniform(0.18, 0.42)
        ph = rng2.uniform(0, math.tau)
        hv = rng2.uniform(0.0, 1.0)
        is_ulva = (bi % 3 == 0)
        r_base = rng2.uniform(0.018, 0.030) if is_ulva else rng2.uniform(0.007, 0.012)
        n_seg = 14
        px, py = bx0, 0.0
        for k in range(1, n_seg + 1):
            t0 = (k - 1) / float(n_seg)
            t1 = k / float(n_seg)
            ang = lean * (0.35 + 0.95 * t1) + math.sin(t1 * 5.2 + ph) * wiggle
            nx = px + math.sin(ang) * (b_len / n_seg)
            ny = py + math.cos(ang) * (b_len / n_seg)
            # ruffled Ulva ribbon swells gently in mid-blade then rounds off softly at tip
            if is_ulva:
                env0 = 0.55 + 0.60 * math.sin(t0 * math.pi)
                env1 = 0.55 + 0.60 * math.sin(t1 * math.pi)
            else:
                env0 = 1.0 - 0.58 * t0
                env1 = 1.0 - 0.65 * t1
            add_turf_seg(px, py, nx, ny, r_base * env0, r_base * env1, t0, t1, hv)
            # bushy feathery micro-tufts along filamentous strands
            if (not is_ulva) and k >= 4 and (k % 2 == 0):
                for side in (-1.0, 1.0):
                    sa = ang + side * rng2.uniform(0.38, 0.72)
                    sl = b_len * rng2.uniform(0.12, 0.22) * (1.1 - 0.5 * t1)
                    add_turf_seg(nx, ny, nx + math.sin(sa) * sl, ny + math.cos(sa) * sl, r_base * 0.62, r_base * 0.28, t1, min(1.0, t1 + 0.16), hv)
            px, py = nx, ny

    nt = tile_fbm(R, 18, 3, seed=1523)
    root_mat = np.clip((0.18 - gy) / 0.12, 0.0, 1.0) * (0.55 + 0.45 * nt)
    h_tot = np.maximum(ht, root_mat * 0.75)
    alpha_t = np.clip((h_tot - 0.12) / 0.28, 0.0, 1.0)
    t_pad2 = np.where(ht > 0.02, tt, gy)
    c_em0 = np.array([0.12, 0.28, 0.08])
    c_em1 = np.array([0.40, 0.70, 0.18])
    c_ol0 = np.array([0.24, 0.24, 0.08])
    c_ol1 = np.array([0.58, 0.54, 0.18])
    g_em = c_em0[None, None, :] * (1.0 - t_pad2[..., None]) + c_em1[None, None, :] * t_pad2[..., None]
    g_ol = c_ol0[None, None, :] * (1.0 - t_pad2[..., None]) + c_ol1[None, None, :] * t_pad2[..., None]
    mix_ol = np.clip((hue_var - 0.52) / 0.48, 0.0, 1.0)[..., None] * 0.68
    rgb_t = (g_em * (1.0 - mix_ol) + g_ol * mix_ol) * (0.84 + 0.28 * nt[..., None])
    ao_t = np.clip(0.32 + 0.68 * np.power(t_pad2, 0.6), 0.22, 1.0)
    rough_t = 0.44 + 0.26 * (1.0 - np.clip(h_tot, 0.0, 1.0))
    save_png(os.path.join(TEX_OUT, "algae_turf_albedo.png"), np.concatenate([np.clip(rgb_t, 0.0, 1.0), alpha_t[..., None]], axis=-1))
    save_png(os.path.join(TEX_OUT, "algae_turf_normal.png"), height_to_normal(h_tot, 6.0))
    save_png(os.path.join(TEX_OUT, "algae_turf_rough_ao.png"), np.stack([rough_t, ao_t, np.zeros_like(rough_t)], axis=-1))
    print("  baked PBR set: algae_turf (RGBA)")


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

    # 1. CORAL_BRAIN (Pavona / Porites labyrinthine meanders + corallite pores)
    w1 = tile_fbm(R, 4, 4, seed=101)
    w2 = tile_fbm(R, 4, 4, seed=107)
    # domain-warped periodic labyrinth ridges
    ang = (u * 7.0 + w1 * 2.6) * math.tau
    ang2 = (v * 7.0 + w2 * 2.6) * math.tau
    ridge = np.sin(ang + np.sin(ang2) * 1.4) * 0.5 + 0.5
    ridge = np.power(np.clip(ridge, 0.0, 1.0), 0.75)
    # fine septa / calcareous teeth perpendicular to ridges + corallite pits
    f1, edge = tile_worley(R, 26, seed=113)
    fine = tile_fbm(R, 16, 3, seed=119)
    septa = np.sin((u * 32.0 - v * 28.0 + w1 * 5.0) * math.tau) * 0.5 + 0.5
    h_brain = ridge * 0.72 + septa * ridge * 0.14 + (1.0 - np.clip(f1, 0.0, 1.0)) * 0.10 + fine * 0.08
    ao_brain = np.clip(0.32 + 0.68 * ridge - (1.0 - np.clip(edge * 2.2, 0.0, 1.0)) * 0.14, 0.2, 1.0)
    # neutral-warm pale calcareous tones (tinted per species/colony in Godot shader)
    valley_col = np.array([0.46, 0.40, 0.34])
    crest_col = np.array([0.96, 0.91, 0.82])
    alb_brain = valley_col[None, None, :] * (1.0 - ridge[..., None]) + crest_col[None, None, :] * ridge[..., None]
    alb_brain *= (0.88 + 0.22 * fine[..., None]) * (0.92 + 0.14 * septa[..., None])
    rough_brain = 0.72 + 0.22 * (1.0 - ridge) - 0.08 * fine
    save_pbr_set("coral_brain", alb_brain, h_brain, rough_brain, ao_brain, nrm_strength=9.0)

    # 2. CORAL_PLATE (radial calcareous ribs, concentric growth rings, polyp bumps)
    # UV.x = radial distance (0 center .. 1 growing rim), UV.y = angle around plate
    f1p, _ = tile_worley(R, 28, seed=201)
    n_pl = tile_fbm(R, 8, 4, seed=209)
    radial_ribs = np.sin((v * 42.0 + n_pl * 2.2) * math.tau) * 0.5 + 0.5
    growth_rings = np.sin((u * 14.0 + n_pl * 1.4) * math.tau) * 0.5 + 0.5
    polyps = np.clip(1.0 - f1p * 1.4, 0.0, 1.0)
    h_plate = radial_ribs * 0.42 + growth_rings * 0.22 + polyps * 0.24 + n_pl * 0.16
    ao_plate = np.clip(0.45 + 0.35 * radial_ribs + 0.22 * growth_rings - polyps * 0.12, 0.25, 1.0)
    rim_bright = np.clip((u - 0.72) / 0.28, 0.0, 1.0)
    base_pl = np.array([0.66, 0.58, 0.52])[None, None, :] * (0.82 + 0.30 * radial_ribs[..., None])
    ring_tint = np.array([0.84, 0.78, 0.70])[None, None, :]
    alb_plate = base_pl * (1.0 - growth_rings[..., None] * 0.35) + ring_tint * (growth_rings[..., None] * 0.35)
    # pale calcified living rim (classic Subnautica / real Montipora look)
    alb_plate = alb_plate * (1.0 - rim_bright[..., None] * 0.45) + np.array([1.0, 0.96, 0.88])[None, None, :] * (rim_bright[..., None] * 0.45)
    alb_plate *= (0.90 + 0.18 * polyps[..., None])
    rough_plate = 0.70 + 0.20 * (1.0 - radial_ribs) - 0.12 * rim_bright
    save_pbr_set("coral_plate", alb_plate, h_plate, rough_plate, ao_plate, nrm_strength=8.0)

    # 3. SPONGE (chunky bumpy pitted porous sea sponge: warped fibrous walls + irregular craters)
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

    # 4. GORGONIAN (Pacifigorgia sea fan: granular polyp calyces along branches)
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

    # 5. KELP_FROND (corrugated Macrocystis/Eisenia blade with midrib & diagonal wrinkles)
    # UV.x = along blade (0 stem .. 1 tip), UV.y = across blade (0 edge .. 0.5 midrib .. 1 edge)
    nk = tile_fbm(R, 8, 4, seed=503)
    nk2 = tile_fbm(R, 20, 3, seed=509)
    mid_dist = np.abs(v - 0.5) * 2.0                          # 0 at midrib, 1 at edge
    midrib = np.exp(-mid_dist * mid_dist * 42.0)
    # diagonal corrugations fanning out from midrib
    corr = np.sin(((u * 18.0 - mid_dist * 3.5) + nk * 1.4) * math.tau) * 0.5 + 0.5
    fine_wrink = np.sin((u * 48.0 + mid_dist * 10.0 + nk2 * 2.0) * math.tau) * 0.5 + 0.5
    h_kelp = midrib * 0.45 + corr * (1.0 - midrib * 0.6) * 0.35 + fine_wrink * 0.12 + nk * 0.12
    ao_kelp = np.clip(0.62 + 0.25 * corr + 0.15 * midrib, 0.35, 1.0)
    # natural olive-amber variation, brighter golden translucent edges
    c_mid = np.array([0.52, 0.46, 0.24])
    c_blade = np.array([0.76, 0.68, 0.36])
    c_edge = np.array([0.95, 0.86, 0.46])
    alb_kelp = c_mid[None, None, :] * midrib[..., None] + c_blade[None, None, :] * (1.0 - midrib[..., None])
    alb_kelp = alb_kelp * (1.0 - mid_dist[..., None] * 0.45) + c_edge[None, None, :] * (mid_dist[..., None] * 0.45)
    alb_kelp *= (0.85 + 0.24 * corr[..., None]) * (0.90 + 0.16 * nk2[..., None])
    rough_kelp = 0.32 + 0.22 * (1.0 - corr) + 0.10 * midrib   # wet glossy kelp tissue
    save_pbr_set("kelp", alb_kelp, h_kelp, rough_kelp, ao_kelp, nrm_strength=5.5)

    # 6. ANEMONE (fleshy striated radial skin with subtle rings & glossy tentacles)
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

    # 7. CORAL_HONEYCOMB (deep polygonal Favia/Montastraea star-coral craters + glossy fleshy septa)
    f1h, edge_h = tile_worley(R, 14, seed=701)
    nh1 = tile_fbm(R, 10, 4, seed=709)
    nh2 = tile_fbm(R, 32, 3, seed=719)
    # crater walls sit along cell edges (edge_h small -> raised wall!), cell interiors dip deep
    wall = np.clip(1.0 - edge_h * 2.55, 0.0, 1.0)
    wall = np.power(wall, 0.72)
    pit_depth = np.clip((f1h - 0.16) / 0.45, 0.0, 1.0)
    # fine radial calcareous teeth around each corallite rim
    septa_h = np.sin((u * 42.0 + v * 38.0 + nh1 * 6.0) * math.tau) * 0.5 + 0.5
    h_hc = np.clip(wall * 0.68 + pit_depth * 0.22 + septa_h * wall * 0.12 + nh2 * 0.08, 0.0, 1.0)
    ao_hc = np.clip(0.10 + 0.58 * wall + 0.32 * pit_depth, 0.08, 1.0)
    # dark velvet interior polyp sockets -> bright fleshy raised septa walls (tinted crimson/rust in Godot)
    socket_col = np.array([0.16, 0.09, 0.09])
    rim_col = np.array([0.98, 0.90, 0.86])
    w_mix = np.clip(wall * 0.80 + pit_depth * 0.25, 0.0, 1.0)[..., None]
    alb_hc = socket_col[None, None, :] * (1.0 - w_mix) + rim_col[None, None, :] * w_mix
    alb_hc *= (0.86 + 0.24 * nh2[..., None]) * (0.90 + 0.16 * septa_h[..., None])
    rough_hc = 0.28 + 0.52 * (1.0 - wall) - 0.08 * nh2   # glossy fleshy wet coral rims!
    save_pbr_set("coral_honeycomb", alb_hc, h_hc, rough_hc, ao_hc, nrm_strength=13.5)

    # 8. CORAL_POROUS (crisp finely pitted calcareous branching/staghorn Acropora skeleton)
    f1p1, edge_p1 = tile_worley(R, 32, seed=801)
    f1p2, _ = tile_worley(R, 64, seed=809)
    np1 = tile_fbm(R, 8, 4, seed=811)
    np2 = tile_fbm(R, 28, 3, seed=821)
    pore1 = np.clip((f1p1 + (np2 - 0.5) * 0.22 - 0.22) / 0.24, 0.0, 1.0)
    pore2 = np.clip((f1p2 - 0.20) / 0.25, 0.0, 1.0)
    skeleton = pore1 * (0.68 + 0.32 * pore2)
    h_por = np.clip(0.58 * skeleton + 0.24 * np.clip(edge_p1 * 2.2, 0.0, 1.0) + 0.18 * np1, 0.0, 1.0)
    ao_por = np.clip(0.18 + 0.82 * skeleton, 0.14, 1.0)
    lum_por = (0.34 + 0.66 * skeleton) * (0.88 + 0.22 * np1)
    alb_por = np.stack([lum_por * 1.02, lum_por * 0.98, lum_por * 0.90], axis=-1)
    rough_por = 0.72 + 0.24 * (1.0 - skeleton)
    save_pbr_set("coral_porous", alb_por, h_por, rough_por, ao_por, nrm_strength=12.0)

    # 9. CORAL_PAVONA (Galápagos Pavona clavus / Porites lumpy ochre boulder coral crust)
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

    # 10. GIANT CLAM (UV.y < 0.5 = chalky ribbed calcareous shell, UV.y >= 0.5 = spotted cobalt/teal mantle)
    nc1 = tile_fbm(R, 10, 4, seed=1009)
    nc2 = tile_fbm(R, 26, 3, seed=1013)
    f1c, edge_c = tile_worley(R, 28, seed=1019)
    # Shell half (v < 0.5): concentric growth ridges + subtle calcified mottling
    growth = np.sin((v * 38.0 + nc1 * 1.4) * math.tau) * 0.5 + 0.5
    h_shell = 0.48 * growth + 0.32 * nc1 + 0.20 * nc2
    alb_shell = np.array([0.86, 0.83, 0.76])[None, None, :] * (0.84 + 0.24 * growth[..., None]) * (0.90 + 0.18 * nc2[..., None])
    rough_shell = 0.78 + 0.16 * (1.0 - growth)
    ao_shell = 0.58 + 0.42 * growth
    # Mantle half (v >= 0.5): deep velvety electric cobalt-blue with bright turquoise iridescent spots
    spot = np.clip(1.0 - f1c * 1.55, 0.0, 1.0)
    vein_m = np.clip(1.0 - edge_c * 3.0, 0.0, 1.0)
    h_mantle = 0.45 * spot + 0.35 * nc1 + 0.20 * vein_m
    c_mbase = np.array([0.07, 0.22, 0.64])
    c_mspot = np.array([0.16, 0.76, 0.94])
    c_mring = np.array([0.04, 0.10, 0.34])
    alb_mantle = c_mbase[None, None, :] * (1.0 - spot[..., None]) + c_mspot[None, None, :] * spot[..., None]
    alb_mantle = alb_mantle * (1.0 - vein_m[..., None] * 0.45) + c_mring[None, None, :] * (vein_m[..., None] * 0.45)
    rough_mantle = 0.26 + 0.22 * (1.0 - spot)
    ao_mantle = 0.55 + 0.45 * spot

    is_mantle = np.clip((v - 0.48) / 0.04, 0.0, 1.0)
    h_clam = h_shell * (1.0 - is_mantle) + h_mantle * is_mantle
    alb_clam = alb_shell * (1.0 - is_mantle[..., None]) + alb_mantle * is_mantle[..., None]
    rough_clam = rough_shell * (1.0 - is_mantle) + rough_mantle * is_mantle
    ao_clam = ao_shell * (1.0 - is_mantle) + ao_mantle * is_mantle
    em_clam = is_mantle * (0.25 + 0.75 * spot)
    save_pbr_set("clam", alb_clam, h_clam, rough_clam, ao_clam, nrm_strength=8.5, em_mask=em_clam)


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


def finish_and_export(ob, me, bm, filename):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    # smooth shading across organic surfaces
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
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


def add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True):
    """Connects consecutive rings of vertices.
    Each ring is a list of tuples: (Vector pos, (u1, v1), (u2, v2), (r, g, b, a)).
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
                if wrap and s == n_seg - 1 and idx in (1, 2):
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
# 1. BRAIN / BOULDER CORAL (Porites / Pavona multi-lobed sculpted colony)
# ------------------------------------------------------------------------------
def build_brain_coral(variant):
    rng = np.random.default_rng(1000 + variant * 73)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"brain_coral_{variant}")
    n_lobes = 4 + variant
    lobes = [(Vector((0, 0, 0.36)), 0.72, 0.76)]
    for i in range(n_lobes - 1):
        a = (i / float(n_lobes - 1)) * math.tau + rng.uniform(-0.3, 0.3)
        dist = rng.uniform(0.42, 0.68)
        rad = rng.uniform(0.36, 0.56)
        lobes.append((Vector((math.cos(a) * dist, math.sin(a) * dist, rad * 0.56)), rad, rng.uniform(0.68, 0.92)))

    for li, (center, rad, squash) in enumerate(lobes):
        ph = rng.uniform(0, 10.0)
        n_lat = 13
        n_lon = 20
        rings = []
        for il in range(n_lat + 1):
            theta = (il / float(n_lat)) * (math.pi * 0.72)    # dome down past equator into rock
            sin_t = max(math.sin(theta), 0.015)
            cos_t = math.cos(theta)
            ring = []
            for jl in range(n_lon):
                phi = (jl / float(n_lon)) * math.tau
                dx = sin_t * math.cos(phi)
                dy = sin_t * math.sin(phi)
                dz = cos_t
                # sculpted labyrinthine bumps + organic lobing
                lobe_n = 1.0 + 0.14 * math.sin(phi * 3.0 + ph) * sin_t + 0.08 * math.cos(phi * 5.0 - theta * 4.0 + ph)
                meander = 0.045 * math.sin((dx * 7.0 + math.sin(dy * 6.0 + ph)) * 2.2)
                rr = rad * (lobe_n + meander)
                pos = center + Vector((dx * rr, dy * rr, dz * rr * squash))
                pos.z = max(pos.z, -0.14)
                # AO darkens near the base and brightens on sunlit crowns
                h_fac = np.clip((pos.z + 0.10) / (rad * squash + 0.35), 0.0, 1.0)
                ao = 0.42 + 0.58 * (h_fac ** 0.75)
                tint = (ao * 1.0, ao * 0.97, ao * 0.93, 0.0)
                # spherical / cylindrical UV with seamless tiling
                uu = jl / float(n_lon) * 2.0
                vv = il / float(n_lat) * 1.6
                ring.append((pos, (uu, vv), (0.0, h_fac), tint))
            rings.append(ring)
        add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True)
    finish_and_export(ob, me, bm, f"brain_coral_{variant}.glb")


# ------------------------------------------------------------------------------
# 2. TABLE / PLATE CORAL (tiered ruffled coral shelves — Subnautica signature!)
# ------------------------------------------------------------------------------
def build_table_coral(variant):
    rng = np.random.default_rng(2000 + variant * 67)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"table_coral_{variant}")
    n_tiers = 3 + variant
    # gnarled calcareous stalk at center
    add_tube_chain(
        bm, uv1, uv2, col,
        [Vector((0, 0, -0.18)), Vector((0.03, -0.02, 0.18)), Vector((-0.02, 0.03, 0.48 + variant * 0.12))],
        [0.22, 0.16, 0.12], 10,
        [(0.38, 0.35, 0.32, 0.0), (0.50, 0.46, 0.42, 0.0), (0.60, 0.56, 0.50, 0.0)],
        [(0.0, 0.0), (0.0, 0.4), (0.0, 0.8)], u_scale=1.5
    )

    for ti in range(n_tiers):
        ang0 = (ti / float(n_tiers)) * math.tau + rng.uniform(-0.35, 0.35)
        tz = 0.18 + ti * rng.uniform(0.22, 0.28)
        off = Vector((math.cos(ang0), math.sin(ang0), 0.0)) * rng.uniform(0.14, 0.36)
        rad = rng.uniform(0.62, 1.05) * (1.05 - ti * 0.11)
        ph = rng.uniform(0, 10.0)
        n_seg = 28
        # build top + rolled ruffled edge + dark underside in one closed shell
        prof = [
            (0.06, 0.02, 0.0, 0.62),     # center top (shallow dish)
            (0.32, 0.05, 0.32, 0.76),
            (0.65, 0.11, 0.65, 0.88),
            (0.92, 0.16, 0.90, 0.98),
            (1.00, 0.14, 1.00, 1.00),    # bright living outer rim
            (0.96, 0.08, 0.95, 0.72),    # rim underside
            (0.60, 0.01, 0.58, 0.42),    # shaded underside
            (0.16, -0.06, 0.15, 0.30),   # stalk attachment
        ]
        rings = []
        for pr, pz, u_rad, shade in prof:
            ring = []
            for s in range(n_seg):
                a = math.tau * s / n_seg
                # organic lobed rim & wave ruffles
                lobe = 1.0 + 0.16 * math.sin(a * 3.0 + ph) * pr + 0.09 * math.sin(a * 7.0 - ph * 1.3) * (pr ** 2)
                ruffle = 0.055 * math.sin(a * 6.0 + ph) * (pr ** 1.6) + 0.028 * math.cos(a * 11.0 - ph) * (pr ** 2)
                rr = rad * pr * lobe
                pos = off + Vector((math.cos(a) * rr, math.sin(a) * rr, tz + pz + ruffle))
                # slight warm bright tint on rim
                rim_k = max(0.0, (u_rad - 0.75) / 0.25)
                c = (
                    min(1.0, shade * (1.0 + 0.18 * rim_k)),
                    min(1.0, shade * (0.96 + 0.18 * rim_k)),
                    min(1.0, shade * (0.90 + 0.12 * rim_k)),
                    0.0,
                )
                ring.append((pos, (u_rad, s / float(n_seg) * 2.0), (0.04 * pr, u_rad), c))
            rings.append(ring)
        add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True)
    finish_and_export(ob, me, bm, f"table_coral_{variant}.glb")


# ------------------------------------------------------------------------------
# 3. BRANCHING / STAGHORN CORAL (sculpted palmate forked Acropora / Pocillopora)
# ------------------------------------------------------------------------------
def build_branch_coral(variant):
    rng = np.random.default_rng(3000 + variant * 59)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"branch_coral_{variant}")

    # encrusting holdfast cushion at root (inspired by lowpoly_coral_pack staghorn)
    n_seg = 14
    h_rings = []
    for k, (rr, zz, sh) in enumerate([(0.34, -0.08, 0.42), (0.30, 0.04, 0.56), (0.20, 0.14, 0.68), (0.04, 0.16, 0.74)]):
        ring = []
        for s in range(n_seg):
            a = math.tau * s / n_seg
            r_l = rr * (1.0 + 0.14 * math.sin(a * 4.0 + variant * 1.7))
            ring.append((Vector((math.cos(a) * r_l, math.sin(a) * r_l, zz)), (s / float(n_seg) * 1.5, k * 0.25), (0.0, 0.08 * k), (sh, sh * 0.96, sh * 0.90, 0.0)))
        h_rings.append(ring)
    add_quad_ring_strip(bm, uv1, uv2, col, h_rings, wrap=True)

    def grow(start, direction, length, rad, depth, h_frac):
        # organic curved staghorn/elkhorn tines with slight palmate swell at forks
        bend = Vector((rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06), 0.04))
        mid = start + direction * (length * 0.52) + bend
        end = start + direction * length + bend * 0.5
        r_mid = rad * rng.uniform(0.88, 1.06)
        r_end = rad * (0.82 if depth > 0 else 0.42)   # tapered conical/blunt tips like real Acropora!
        h1 = min(1.0, h_frac + 0.28)
        c0 = (0.50 + 0.44 * h_frac, 0.47 + 0.45 * h_frac, 0.43 + 0.48 * h_frac, 0.0)
        c1 = (0.58 + 0.42 * h1, 0.55 + 0.43 * h1, 0.52 + 0.45 * h1, 0.0)
        cm = tuple((c0[i] + c1[i]) * 0.5 for i in range(4))
        add_tube_chain(
            bm, uv1, uv2, col,
            [start, mid, end],
            [rad, r_mid, r_end],
            8 if depth > 0 else 6,
            [c0, cm, c1],
            [(0.03 * h_frac, h_frac), (0.04 * h1, h1), (0.05 * h1, h1)],
            u_scale=2.0,
            cap_tip=(depth == 0),
        )
        if depth <= 0:
            return
        n_ch = 2 + (1 if rng.random() < 0.72 else 0)
        u_ax, v_ax = _frame(direction)
        base_a = rng.uniform(0, math.tau)
        for i in range(n_ch):
            a = base_a + i * (math.tau / n_ch) + rng.uniform(-0.32, 0.32)
            spread = rng.uniform(0.45, 0.78)
            nd = (direction + (u_ax * math.cos(a) + v_ax * math.sin(a)) * spread + Vector((0, 0, 0.28))).normalized()
            grow(end - direction * (rad * 0.4), nd, length * rng.uniform(0.68, 0.86), r_end * 0.90, depth - 1, h1)

    n_roots = 5 + variant
    for i in range(n_roots):
        a = (i / float(n_roots)) * math.tau + rng.uniform(-0.22, 0.22)
        tilt = rng.uniform(0.24, 0.68)
        d = Vector((math.cos(a) * math.sin(tilt), math.sin(a) * math.sin(tilt), math.cos(tilt))).normalized()
        grow(Vector((math.cos(a) * 0.09, math.sin(a) * 0.09, 0.02)), d, rng.uniform(0.30, 0.42), rng.uniform(0.105, 0.140), 2, 0.08)

    finish_and_export(ob, me, bm, f"branch_coral_{variant}.glb")


# ------------------------------------------------------------------------------
# 4. CHUNKY PITTED BARREL / TUBE SPONGE CLUSTER (inspired by lowpoly_coral_pack)
# ------------------------------------------------------------------------------
def build_sponge_cluster(variant):
    rng = np.random.default_rng(4000 + variant * 83)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"sponge_{variant}")
    # gnarled crimson-tinted encrusting holdfast pad uniting all tubes
    n_hb = 20
    hb_rings = []
    for k, (rr, zz, sh) in enumerate([(0.52, -0.10, 0.28), (0.48, 0.04, 0.44), (0.36, 0.12, 0.54), (0.08, 0.14, 0.56)]):
        ring = []
        for s in range(n_hb):
            a = math.tau * s / n_hb
            lump = 1.0 + 0.18 * math.sin(a * 5.0 + variant * 2.1) + 0.09 * math.cos(a * 9.0)
            pos = Vector((math.cos(a) * rr * lump, math.sin(a) * rr * lump, zz + 0.025 * math.sin(a * 7.0)))
            ring.append((pos, (s / float(n_hb) * 2.0, k * 0.25), (0.0, 0.04 * k), (sh * 1.05, sh * 0.62, sh * 0.56, 0.0)))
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
        n_seg = 18
        n_rings = 12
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
# 5. GORGONIAN SEA FAN (Pacifigorgia — lush reticulated 3D fan!)
# ------------------------------------------------------------------------------
def build_sea_fan(variant):
    rng = np.random.default_rng(5000 + variant * 71)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"sea_fan_{variant}")
    # encrusting holdfast + stout lower stem
    add_tube_chain(
        bm, uv1, uv2, col,
        [Vector((0, 0, -0.08)), Vector((0, 0, 0.06)), Vector((0.02, 0.01, 0.22))],
        [0.10, 0.055, 0.042], 7,
        [(0.40, 0.36, 0.34, 0.0), (0.62, 0.58, 0.55, 0.0), (0.76, 0.72, 0.70, 0.0)],
        [(0.0, 0.0), (0.05, 0.05), (0.12, 0.14)], u_scale=2.5
    )

    def branch(p0, ang, length, rad, depth, h_n):
        # gentle 3D cup curve so the fan catches light from every angle
        cup = 0.14 * math.sin(ang * 1.4)
        d = Vector((math.sin(ang), cup, math.cos(ang))).normalized()
        mid = p0 + d * (length * 0.5) + Vector((rng.uniform(-0.02, 0.02), rng.uniform(-0.02, 0.02), 0.0))
        p1 = p0 + d * length
        h1 = min(1.0, h_n + 0.18)
        r1 = rad * 0.74
        c0 = (0.68 + 0.30 * h_n, 0.64 + 0.32 * h_n, 0.62 + 0.32 * h_n, 0.0)
        c1 = (0.72 + 0.28 * h1, 0.68 + 0.30 * h1, 0.66 + 0.30 * h1, 0.0)
        cm = tuple((c0[i] + c1[i]) * 0.5 for i in range(4))
        add_tube_chain(
            bm, uv1, uv2, col,
            [p0, mid, p1], [rad, (rad + r1) * 0.5, r1],
            5 if depth >= 3 else 4,
            [c0, cm, c1],
            [(0.15 + 0.75 * h_n, h_n), (0.15 + 0.75 * ((h_n + h1) * 0.5), (h_n + h1) * 0.5), (0.15 + 0.75 * h1, h1)],
            u_scale=3.0,
            cap_tip=(depth == 0),
        )
        if depth <= 0:
            return
        # delicate cross-webbing / polyp lace twigs between forks (gives lush sea-fan silhouette)
        if depth <= 2:
            for side in (-1.0, 1.0):
                tw_dir = Vector((math.sin(ang + side * 0.85), cup * 0.6, math.cos(ang + side * 0.85))).normalized()
                tw_end = mid + tw_dir * (length * rng.uniform(0.32, 0.52))
                add_tube_chain(
                    bm, uv1, uv2, col,
                    [mid, tw_end], [r1 * 0.78, r1 * 0.35], 3,
                    [cm, c1],
                    [(0.15 + 0.75 * h_n, h_n), (0.15 + 0.75 * h1, h1)],
                    u_scale=4.0,
                )
        n_split = 2 if (depth < 4 and rng.random() < 0.72) else 3
        for i in range(n_split):
            spread = ((i / max(n_split - 1, 1)) - 0.5) * rng.uniform(0.75, 1.05)
            na = max(-1.35, min(1.35, ang + spread + rng.uniform(-0.14, 0.14)))
            branch(p1, na, length * rng.uniform(0.74, 0.88), r1, depth - 1, h1)

    for i in range(3):
        a0 = (i - 1) * 0.52 + rng.uniform(-0.15, 0.15)
        branch(Vector((0.02, 0.01, 0.21)), a0, rng.uniform(0.28, 0.35), 0.036, 4, 0.12)

    finish_and_export(ob, me, bm, f"sea_fan_{variant}.glb")


# ------------------------------------------------------------------------------
# 6. DENSE SEAGRASS / SARGASSUM TURF CLUMP (Subnautica reef carpet!)
# ------------------------------------------------------------------------------
def add_organic_blade(bm, uv1, uv2, col, base, dir_xy, length, width, arch_start, arch_end, base_col, tip_col, ph, segs=6):
    """Curved ruffled marine frond with raised midrib and natural tip taper."""
    dir_xy = Vector((dir_xy.x, dir_xy.y, 0.0)).normalized()
    side = Vector((-dir_xy.y, dir_xy.x, 0.0))
    rings = []
    p = base.copy()
    for k in range(segs + 1):
        t = k / float(segs)
        ang = arch_start * (1.0 - t) + arch_end * t
        d = dir_xy * math.cos(ang) + Vector((0, 0, math.sin(ang)))
        if k > 0:
            p = p + d * (length / segs)
        nrm = side.cross(d).normalized()
        w = width * (math.sin(math.pi * min(t * 1.04 + 0.04, 1.0)) ** 0.55 + 0.05) * (1.0 - 0.35 * t * t)
        ruf = math.sin(t * 18.0 + ph) * width * 0.22 * t
        c = tuple(base_col[i] * (1.0 - t) + tip_col[i] * t for i in range(4))
        mid_off = nrm * (width * 0.09)
        rings.append([
            (p - side * w + nrm * ruf, (t, 0.0), (t, t), c),
            (p + mid_off,              (t, 0.5), (t * 0.85, t), c),
            (p + side * w - nrm * ruf, (t, 1.0), (t, t), c),
        ])
    add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=False)


def build_sea_grass(variant):
    rng = np.random.default_rng(6000 + variant * 61)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"sea_grass_{variant}")
    n_blades = 44 if variant == 0 else 52
    for i in range(n_blades):
        a = rng.uniform(0, math.tau)
        r = math.sqrt(rng.uniform(0.0, 1.0)) * (0.88 if variant == 0 else 1.05)
        base = Vector((math.cos(a) * r, math.sin(a) * r, -0.06))
        out_dir = Vector((math.cos(a + rng.uniform(-0.55, 0.55)), math.sin(a + rng.uniform(-0.55, 0.55)), 0.0))
        L = rng.uniform(0.60, 1.25) * (1.08 - 0.32 * (r / 1.08))
        W = rng.uniform(0.075, 0.145)
        # rich olive root -> sunlit golden-amber / emerald tips (matches Subnautica carpet!)
        hue_mix = rng.uniform(0.0, 1.0)
        b_col = (0.52 + 0.10 * hue_mix, 0.54 + 0.08 * hue_mix, 0.24, 0.0)
        t_col = (0.96 + 0.04 * hue_mix, 0.90 - 0.06 * hue_mix, 0.38 + 0.10 * (1.0 - hue_mix), 0.0)
        add_organic_blade(
            bm, uv1, uv2, col, base, out_dir, L, W,
            rng.uniform(0.95, 1.38), rng.uniform(0.05, 0.48),
            b_col, t_col, rng.uniform(0, 10.0), segs=5
        )
    finish_and_export(ob, me, bm, f"sea_grass_{variant}.glb")


# ------------------------------------------------------------------------------
# 7. LUSH KELP CLUMP (multi-stipe forest clump with arched underwater canopy!)
# ------------------------------------------------------------------------------
def build_kelp_clump(variant):
    rng = np.random.default_rng(7000 + variant * 53)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"kelp_{variant}")
    # 3 interwoven flexible stipes rising from a gnarled holdfast (6.0..7.5 m tall;
    # WorldDecor always scales height <= depth - 1.3 m so it NEVER pokes out of water!)
    H_main = 6.2 if variant == 0 else 7.4
    n_stipes = 3
    stem_c0 = (0.28, 0.22, 0.12, 0.0)
    stem_c1 = (0.58, 0.50, 0.24, 0.0)

    # root holdfast grasping the reef
    for i in range(8):
        a = (i / 8.0) * math.tau + rng.uniform(-0.2, 0.2)
        add_tube_chain(
            bm, uv1, uv2, col,
            [Vector((0, 0, 0.22)), Vector((math.cos(a) * 0.24, math.sin(a) * 0.24, 0.04)),
             Vector((math.cos(a) * 0.52, math.sin(a) * 0.52, -0.14))],
            [0.055, 0.036, 0.015], 5,
            [stem_c0, stem_c0, (0.18, 0.14, 0.08, 0.0)],
            [(0.0, 0.0), (0.0, 0.0), (0.0, 0.0)], u_scale=2.0
        )

    for si in range(n_stipes):
        h = H_main * (1.0 if si == 0 else rng.uniform(0.72, 0.92))
        ph = rng.uniform(0, math.tau)
        a_off = (si / float(n_stipes)) * math.tau
        base_off = Vector((math.cos(a_off) * 0.14, math.sin(a_off) * 0.14, 0.0))
        canopy_dir = Vector((math.cos(ph), math.sin(ph), 0.0))
        n_pts = 14
        pts = []
        rads = []
        cols = []
        uv2s = []
        for k in range(n_pts + 1):
            t = k / float(n_pts)
            # top 20% arches gracefully sideways like real kelp canopy under waves
            arch = max(0.0, (t - 0.78) / 0.22)
            z = t * h - (arch * arch) * 0.55
            xy_sway = Vector((math.sin(t * 4.2 + ph) * 0.32 * t, math.cos(t * 3.6 + ph) * 0.28 * t, 0.0))
            pts.append(base_off + xy_sway + canopy_dir * (arch * arch * 1.15) + Vector((0, 0, z)))
            rads.append(0.042 * (1.0 - 0.55 * t))
            cols.append(tuple(stem_c0[i] * (1.0 - t) + stem_c1[i] * t for i in range(4)))
            uv2s.append((0.12 * t, t))
        add_tube_chain(bm, uv1, uv2, col, pts, rads, 5, cols, uv2s, u_scale=0.6)

        # lush spiral of wide ruffled fronds + golden gas bladders (pneumatocysts)
        n_fronds = 18 if si == 0 else 13
        ang = rng.uniform(0, math.tau)
        for fi in range(n_fronds):
            t = 0.12 + (fi / float(n_fronds - 1)) * 0.86
            idx_f = t * n_pts
            i0 = min(n_pts - 1, int(idx_f))
            frac = idx_f - i0
            p = pts[i0].lerp(pts[i0 + 1], frac)
            ang += 2.35 + rng.uniform(-0.3, 0.3)
            fdir = Vector((math.cos(ang), math.sin(ang), 0.0))
            if t > 0.80:
                # canopy fronds trail along current direction
                fdir = (fdir * 0.4 + canopy_dir * 0.85).normalized()
            # gas bladder bulb (slight golden glow on tips like Subnautica creepvine!)
            b_end = p + fdir * 0.10 + Vector((0, 0, 0.03))
            glow = 0.22 if (fi % 4 == 0 and t > 0.35) else 0.0
            add_tube_chain(
                bm, uv1, uv2, col,
                [p, p.lerp(b_end, 0.55), b_end],
                [0.018, 0.042, 0.022], 5,
                [(0.52, 0.44, 0.18, 0.0), (0.98, 0.78, 0.22, glow), (0.68, 0.54, 0.20, 0.0)],
                [(0.15, t), (0.18, t), (0.20, t)], u_scale=4.0
            )
            is_canopy = t > 0.82
            L = rng.uniform(0.95, 1.45) * (1.35 if is_canopy else 1.0)
            W = rng.uniform(0.13, 0.21) * (1.15 if is_canopy else 1.0)
            b_col = (0.48 + 0.14 * t, 0.46 + 0.12 * t, 0.18, 0.0)
            t_col = (0.86 + 0.12 * t, 0.78 + 0.10 * t, 0.28, 0.0)
            add_organic_blade(
                bm, uv1, uv2, col, b_end, fdir, L, W,
                0.15 if is_canopy else rng.uniform(0.45, 0.82),
                -0.12 if is_canopy else rng.uniform(-0.35, -0.05),
                b_col, t_col, rng.uniform(0, 10.0), segs=6
            )

    finish_and_export(ob, me, bm, f"kelp_{variant}.glb")


# ------------------------------------------------------------------------------
# 8. REEF ANEMONE & CUP CORAL ROSETTE (fleshy fluted body + glowing core + crown!)
# ------------------------------------------------------------------------------
def build_anemone(variant):
    rng = np.random.default_rng(8000 + variant * 47)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"anemone_{variant}")
    # fluted fleshy basal column opening into a warm glowing oral disc
    n_seg = 22
    ph = rng.uniform(0, 10.0)
    prof = [
        (0.36, -0.06, 0.34, 0.0),    # buried holdfast
        (0.32,  0.08, 0.48, 0.0),
        (0.28,  0.22, 0.62, 0.0),    # waist
        (0.36,  0.34, 0.78, 0.0),    # flared lip
        (0.30,  0.37, 0.88, 0.15),   # oral rim
        (0.18,  0.30, 0.96, 0.65),   # glowing inner cup
        (0.03,  0.27, 1.00, 1.00),   # luminous oral heart (Subnautica 2 rosette look!)
    ]
    rings = []
    for k, (pr, pz, shade, em) in enumerate(prof):
        ring = []
        for s in range(n_seg):
            a = math.tau * s / n_seg
            flute = 1.0 + 0.10 * math.sin(a * 7.0 + ph) * (1.0 - em)
            pos = Vector((math.cos(a) * pr * flute, math.sin(a) * pr * flute, pz))
            c = (shade, shade * (0.94 + 0.06 * em), shade * (0.90 - 0.10 * em), em)
            ring.append((pos, (k / float(len(prof) - 1), s / float(n_seg) * 2.0), (0.08 * (k / 6.0), k / 6.0), c))
        rings.append(ring)
    add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True)

    # double crown of 26 gracefully curving conical tentacles
    for row, (n_t, r_ring, z_ring, l_rng, tilt_rng) in enumerate([
        (16, 0.31, 0.35, (0.34, 0.52), (0.55, 0.95)),
        (12, 0.22, 0.35, (0.26, 0.42), (0.22, 0.52)),
    ]):
        for i in range(n_t):
            a = (i / float(n_t)) * math.tau + row * 0.25 + rng.uniform(-0.12, 0.12)
            L = rng.uniform(*l_rng)
            tilt = rng.uniform(*tilt_rng)
            out = Vector((math.cos(a), math.sin(a), 0.0))
            p0 = out * r_ring + Vector((0, 0, z_ring))
            pts = []
            rads = []
            cols = []
            uv2s = []
            for k in range(6):
                t = k / 5.0
                # gracefully arches outward and curls slightly up at tip
                ang = tilt + 0.35 * math.sin(t * math.pi * 0.85)
                d = out * math.sin(ang) + Vector((0, 0, math.cos(ang)))
                if k == 0:
                    pts.append(p0)
                else:
                    pts.append(pts[-1] + d * (L / 5.0))
                rads.append(0.036 * ((1.0 - t) ** 0.72) + 0.008)
                tip_glow = max(0.0, (t - 0.65) / 0.35) * 0.85
                sh = 0.68 + 0.32 * t
                cols.append((sh, sh * 0.96, sh * 0.95, tip_glow))
                uv2s.append((0.15 + 0.85 * (t ** 1.3), t))
            add_tube_chain(bm, uv1, uv2, col, pts, rads, 5, cols, uv2s, u_scale=2.0, cap_tip=True)

    finish_and_export(ob, me, bm, f"anemone_{variant}.glb")


# ------------------------------------------------------------------------------
# 9. HONEYCOMB / STAR CRATER CORAL DOME (inspired by lowpoly_coral_pack crimson dome!)
# ------------------------------------------------------------------------------
def build_honeycomb_coral(variant):
    rng = np.random.default_rng(9000 + variant * 71)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"honeycomb_coral_{variant}")

    # Generate ~55 random corallite crater centers on the upper hemisphere so the
    # mesh itself has real sculpted 3D polygonal pits & raised fleshy walls!
    n_cells = 54 + variant * 10
    cell_dirs = []
    # Fibonacci hemisphere distribution + organic jitter for realistic biological packing
    golden = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(n_cells):
        z = 1.0 - (i + 0.5) / float(n_cells) * 0.88
        r = math.sqrt(max(0.0, 1.0 - z * z))
        th = golden * i + rng.uniform(-0.18, 0.18)
        d = Vector((math.cos(th) * r, math.sin(th) * r, z)).normalized()
        cell_dirs.append(d)

    rad_x = 1.05 if variant == 0 else 1.20
    rad_y = 0.92 if variant == 0 else 0.98
    rad_z = 0.54 if variant == 0 else 0.64
    ph = rng.uniform(0, 10.0)
    n_lat = 22
    n_lon = 36
    rings = []
    for il in range(n_lat + 1):
        theta = (il / float(n_lat)) * (math.pi * 0.62)
        sin_t = max(math.sin(theta), 0.012)
        cos_t = math.cos(theta)
        ring = []
        for jl in range(n_lon):
            phi = (jl / float(n_lon)) * math.tau
            d = Vector((sin_t * math.cos(phi), sin_t * math.sin(phi), cos_t))
            # Find nearest & second-nearest corallite crater (3D spherical Voronoi!)
            d1 = 1e9
            d2 = 1e9
            for cd in cell_dirs:
                dist = (d - cd).length
                if dist < d1:
                    d2 = d1
                    d1 = dist
                elif dist < d2:
                    d2 = dist
            edge = d2 - d1
            # Raised polygonal septa wall where edge is small; deep indented crater at cell center!
            wall = max(0.0, min(1.0, 1.0 - edge / 0.11))
            crater = max(0.0, min(1.0, 1.0 - d1 / 0.15))
            lobe = 1.0 + 0.11 * math.sin(phi * 3.0 + ph) * sin_t + 0.06 * math.cos(phi * 5.0 - ph)
            relief = 1.0 + 0.065 * wall - 0.085 * (crater ** 1.4)
            pos = Vector((d.x * rad_x * lobe * relief, d.y * rad_y * lobe * relief, d.z * rad_z * relief))
            pos.z = max(pos.z - 0.08, -0.14)
            h_fac = max(0.0, min(1.0, (pos.z + 0.10) / (rad_z + 0.12)))
            # Deep dark polyp sockets + glowing fleshy raised walls
            ao = (0.28 + 0.72 * (h_fac ** 0.65)) * (0.45 + 0.55 * (1.0 - crater * 0.75) + 0.18 * wall)
            ao = max(0.16, min(1.0, ao))
            ring.append((pos, (jl / float(n_lon) * 2.4, il / float(n_lat) * 1.8), (0.0, h_fac), (ao, ao * 0.94, ao * 0.90, 0.0)))
        rings.append(ring)
    add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True)
    finish_and_export(ob, me, bm, f"honeycomb_coral_{variant}.glb")


# ------------------------------------------------------------------------------
# 10. GIANT FLUTED REEF CLAM (Tridacna-style scalloped valves + electric cobalt mantle!)
# ------------------------------------------------------------------------------
def build_giant_clam(variant):
    rng = np.random.default_rng(10000 + variant * 53)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"giant_clam_{variant}")

    # Two mirrored deeply fluted calcareous shell valves (UV.y in 0.04..0.44 -> shell half)
    n_u = 28    # along shell length (hinge arc)
    n_v = 12    # from hinge bottom up to wavy fluted lip & slight inner turn
    gape = 0.24 if variant == 0 else 0.30
    length = 0.95 if variant == 0 else 1.12
    height = 0.78 if variant == 0 else 0.88

    for side in (-1.0, 1.0):
        rings = []
        for iv in range(n_v + 1):
            t = iv / float(n_v)   # 0 = hinge base, 0.85 = scalloped lip, 1.0 = tucked inner shell rim
            ring = []
            for iu in range(n_u + 1):
                s = iu / float(n_u)   # 0..1 along shell length
                u_sym = (s - 0.5) * 2.0   # -1..1
                arch = math.sqrt(max(0.02, 1.0 - u_sym * u_sym * 0.88))
                # 6 bold radial Tridacna flutes fanning outward from the hinge
                flute_ang = u_sym * 5.5 * math.pi + (0.0 if side > 0 else 0.35)
                flute = math.sin(flute_ang)
                flute_amp = (0.11 * (t ** 1.15)) * (0.55 + 0.45 * arch)

                if t <= 0.85:
                    tr = t / 0.85
                    x = u_sym * length * 0.5 * (0.38 + 0.62 * (tr ** 0.72))
                    z = (tr * height * arch) - 0.06
                    # outward belly + parted lip + bold radial flutes
                    y = side * (0.04 + math.sin(tr * math.pi * 0.78) * 0.34 + tr * gape * 0.55 + flute * flute_amp)
                    # wavy interlocking sinusoidal lip height
                    z += flute * 0.045 * (tr ** 1.8)
                    sh = 0.58 + 0.40 * tr + 0.08 * flute
                else:
                    # rolled thick calcareous shell lip turning slightly inward
                    ti = (t - 0.85) / 0.15
                    x = u_sym * length * 0.5
                    z = (height * arch - 0.06) + flute * 0.045 - ti * 0.08
                    y = side * (0.34 * math.sin(math.pi * 0.78) + gape * 0.55 + flute * flute_amp - ti * 0.09)
                    sh = 0.92 - 0.20 * ti

                pos = Vector((x, y, z))
                u1 = s * 1.4
                # Blender V=0.56..0.96 -> glTF V=0.04..0.44 -> TOP half of clam_albedo.png (calcareous shell!)
                v1 = 0.56 + min(t, 0.95) * 0.40
                ring.append((pos, (u1, v1), (0.0, t), (min(1.0, sh), min(1.0, sh * 0.98), min(1.0, sh * 0.95), 0.0)))
            rings.append(ring)
        if side < 0:
            rings = [list(reversed(r)) for r in rings]
        add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=False)

    # Sculpted fleshy folded cobalt-blue mantle pillow nestled inside the gape (UV.y in 0.56..0.96 -> mantle!)
    n_mu = 24
    n_mv = 10
    m_rings = []
    for iv in range(n_mv + 1):
        tv = (iv / float(n_mv)) * 2.0 - 1.0   # -1 (left shell inner wall) .. +1 (right shell inner wall)
        ring = []
        for iu in range(n_mu + 1):
            s = iu / float(n_mu)
            u_sym = (s - 0.5) * 2.0
            arch = math.sqrt(max(0.02, 1.0 - u_sym * u_sym * 0.92))
            flute_ang = u_sym * 5.5 * math.pi
            x = u_sym * length * 0.44
            # ruffled fleshy mantle waves overflowing slightly along the gape
            y = tv * (gape * 0.68 + 0.07 * math.sin(flute_ang)) * (0.35 + 0.65 * arch)
            # sunken central siphon groove + plump raised ruffled mantle lips
            lip_swell = math.sin((1.0 - abs(tv)) * math.pi) * 0.10 + 0.04 * math.cos(flute_ang * 1.5)
            siphon_dip = math.exp(-tv * tv * 18.0) * 0.09
            z = height * 0.72 * arch + lip_swell - siphon_dip - 0.04
            sh = 0.78 + 0.22 * (1.0 - abs(tv))
            # gentle bioluminescent / iridescent sheen mask in alpha
            em = 0.45 + 0.45 * max(0.0, 1.0 - abs(tv) * 1.1)
            pos = Vector((x, y, z))
            # Blender V=0.04..0.44 -> glTF V=0.56..0.96 -> BOTTOM half of clam_albedo.png (electric blue mantle!)
            ring.append((pos, (s * 1.8, 0.04 + (iv / float(n_mv)) * 0.40), (0.04, 0.8), (sh, sh, sh, em)))
        m_rings.append(ring)
    add_quad_ring_strip(bm, uv1, uv2, col, m_rings, wrap=False)
    finish_and_export(ob, me, bm, f"giant_clam_{variant}.glb")


# ------------------------------------------------------------------------------
# 11. GALÁPAGOS PAVONA / PORITES LUMPY CORAL MOUND (exact silhouette of Photo 5!)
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
        n_lat = 16
        n_lon = 28
        rings = []
        # Profile goes from crown down bumpy sloping sides, flaring into an undulating skirt lip + shaded underside!
        for il in range(n_lat + 1):
            t = il / float(n_lat)   # 0 = crown, 0.78 = wide flanged rim, 1.0 = tucked dark underside
            ring = []
            for jl in range(n_lon):
                phi = (jl / float(n_lon)) * math.tau
                # Organic lumpy Pavona pillow nodules across the dome surface
                knobs = (
                    0.10 * math.sin(phi * 5.0 + t * 9.0 + ph) * math.sin(t * math.pi)
                    + 0.07 * math.cos(phi * 8.0 - t * 6.0 + ph * 1.4)
                    + 0.05 * math.sin(phi * 11.0 + ph)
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
                ring.append((pos, (jl / float(n_lon) * 2.2, t * 2.0), (0.0, max(0.0, 1.0 - t)), (ao, ao * 0.96, ao * 0.90, 0.0)))
            rings.append(ring)
        add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=True)
    finish_and_export(ob, me, bm, f"reef_mound_{variant}.glb")


# ------------------------------------------------------------------------------
# 12. DENSE 3D GORGONIAN / DEEP-SEA CORAL BUSH (inspired by deep_sea_coral_outcropping!)
# ------------------------------------------------------------------------------
def build_bush_coral(variant):
    """Lush 3D bushy multi-plane branching coral tree (Paragorgia / cauliflower gorgonian)
    growing robustly out of mossy volcanic rock ledges and crevices.
    """
    rng = np.random.default_rng(12000 + variant * 61)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"bush_coral_{variant}")

    # Sturdy gnarled holdfast base
    add_tube_chain(
        bm, uv1, uv2, col,
        [Vector((0, 0, -0.10)), Vector((0, 0, 0.08)), Vector((0.02, -0.02, 0.22))],
        [0.16, 0.11, 0.085], 7,
        [(0.38, 0.34, 0.34, 0.0), (0.58, 0.54, 0.54, 0.0), (0.72, 0.68, 0.68, 0.0)],
        [(0.0, 0.0), (0.03, 0.08), (0.08, 0.16)], u_scale=2.2
    )

    def grow_bush(start, direction, length, rad, depth, h_frac):
        mid = start + direction * (length * 0.5) + Vector((rng.uniform(-0.04, 0.04), rng.uniform(-0.04, 0.04), rng.uniform(-0.02, 0.03)))
        end = start + direction * length
        h1 = min(1.0, h_frac + 0.22)
        r1 = rad * (0.76 if depth > 0 else 0.72)
        c0 = (0.58 + 0.38 * h_frac, 0.54 + 0.40 * h_frac, 0.56 + 0.40 * h_frac, 0.0)
        c1 = (0.64 + 0.35 * h1, 0.60 + 0.38 * h1, 0.62 + 0.38 * h1, 0.0)
        cm = tuple((c0[i] + c1[i]) * 0.5 for i in range(4))
        add_tube_chain(
            bm, uv1, uv2, col,
            [start, mid, end], [rad, (rad + r1) * 0.52, r1],
            5 if depth >= 2 else 4,
            [c0, cm, c1],
            [(0.10 + 0.65 * h_frac, h_frac), (0.10 + 0.65 * ((h_frac + h1) * 0.5), (h_frac + h1) * 0.5), (0.10 + 0.65 * h1, h1)],
            u_scale=3.2,
            cap_tip=(depth == 0),
        )
        if depth <= 0:
            return
        n_ch = 3 if depth >= 2 else 2
        u_ax, v_ax = _frame(direction)
        base_a = rng.uniform(0, math.tau)
        for i in range(n_ch):
            a = base_a + i * (math.tau / n_ch) + rng.uniform(-0.38, 0.38)
            spread = rng.uniform(0.45, 0.85)
            nd = (direction + (u_ax * math.cos(a) + v_ax * math.sin(a)) * spread + Vector((0, 0, 0.16))).normalized()
            grow_bush(end - direction * (rad * 0.3), nd, length * rng.uniform(0.72, 0.88), r1, depth - 1, h1)

    n_main = 4 + variant
    for i in range(n_main):
        a = (i / float(n_main)) * math.tau + rng.uniform(-0.3, 0.3)
        tilt = rng.uniform(0.28, 0.78)
        d = Vector((math.cos(a) * math.sin(tilt), math.sin(a) * math.sin(tilt), math.cos(tilt))).normalized()
        grow_bush(Vector((0.02, -0.02, 0.20)), d, rng.uniform(0.28, 0.38), 0.056, 3, 0.15)

    finish_and_export(ob, me, bm, f"bush_coral_{variant}.glb")


# ------------------------------------------------------------------------------
# 13. GALÁPAGOS BLACK LONG-SPINED SEA URCHIN CLUSTER (inspired by spined_sea_coral!)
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
# 14. FEATHERY SWAYING GREEN MARINE ALGAE BUSH (Photo 3: Caulerpa / Bryopsis!)
# ------------------------------------------------------------------------------
def add_curved_algae_card(bm, uv1, uv2, col, base, dir_xy, length, width, arch_start, arch_end, twist, base_col, tip_col, segs=4):
    """Multi-segment curved 3D frond card for alpha-cutout feathery marine algae.
    UV.y = 0 at rock root -> 1 at swaying feathery tip (glTF maps to bottom->top of PNG).
    UV2.x = flexibility (0 at root -> 1 at tips) so flora.gdshader waves the plume smoothly!
    """
    dir_xy = Vector((dir_xy.x, dir_xy.y, 0.0)).normalized()
    side0 = Vector((-dir_xy.y, dir_xy.x, 0.0))
    rings = []
    p = base.copy()
    for k in range(segs + 1):
        t = k / float(segs)
        ang = arch_start * (1.0 - t) + arch_end * t
        d = dir_xy * math.cos(ang) + Vector((0.0, 0.0, math.sin(ang)))
        if k > 0:
            p = p + d * (length / segs)
        nrm = side0.cross(d).normalized()
        # gentle twist & cross-camber so every frond looks deeply 3D from any viewing angle
        tw = twist * t
        side = (side0 * math.cos(tw) + nrm * math.sin(tw)).normalized()
        up_n = side.cross(d).normalized()
        w = width * (0.48 + 0.52 * math.sin(min(1.0, t * 0.92 + 0.10) * math.pi * 0.78))
        flex = t ** 1.25
        c = tuple(base_col[i] * (1.0 - t) + tip_col[i] * t for i in range(4))
        camber = up_n * (w * 0.14)
        rings.append([
            (p - side * w,          (0.0, t), (flex, t), c),
            (p + camber,            (0.5, t), (flex * 0.85, t), c),
            (p + side * w,          (1.0, t), (flex, t), c),
        ])
    add_quad_ring_strip(bm, uv1, uv2, col, rings, wrap=False)


def build_feathery_algae(variant):
    """Lush 3D swaying feathery emerald seaweed bush (inspired by user Photo 3!)."""
    rng = np.random.default_rng(14000 + variant * 73)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"feathery_algae_{variant}")
    n_fronds = 16 if variant == 0 else 20
    for i in range(n_fronds):
        ring_idx = 0 if i < 6 else 1
        a = (i / float(n_fronds)) * math.tau + rng.uniform(-0.28, 0.28)
        r = rng.uniform(0.02, 0.12) if ring_idx == 0 else rng.uniform(0.10, 0.30)
        base = Vector((math.cos(a) * r, math.sin(a) * r, -0.06))
        out = Vector((math.cos(a + rng.uniform(-0.35, 0.35)), math.sin(a + rng.uniform(-0.35, 0.35)), 0.0))
        L = rng.uniform(0.75, 1.35) if ring_idx == 0 else rng.uniform(0.55, 1.05)
        W = rng.uniform(0.30, 0.48)
        a_start = rng.uniform(0.95, 1.35) if ring_idx == 0 else rng.uniform(0.45, 0.95)
        a_end = rng.uniform(0.10, 0.55) if ring_idx == 0 else rng.uniform(-0.18, 0.28)
        tw = rng.uniform(-0.55, 0.55)
        sh = rng.uniform(0.82, 1.0)
        b_col = (0.58 * sh, 0.64 * sh, 0.52 * sh, 0.0)
        t_col = (0.98 * sh, 1.00 * sh, 0.88 * sh, 0.0)
        add_curved_algae_card(bm, uv1, uv2, col, base, out, L, W, a_start, a_end, tw, b_col, t_col, segs=4)
    finish_and_export(ob, me, bm, f"feathery_algae_{variant}.glb")


# ------------------------------------------------------------------------------
# 15. ROCK-HUGGING SWAYING FUZZY ALGAE TURF CARPET (Photos 2 & 4!)
# ------------------------------------------------------------------------------
def build_rock_algae_turf(variant):
    """Broad, low-profile 3D swaying filamentous marine algae carpet designed to
    drape directly across curved volcanic boulders & reef slabs (Photos 2 & 4!).
    """
    rng = np.random.default_rng(15000 + variant * 67)
    ob, me, bm, uv1, uv2, col = make_mesh_object(f"rock_algae_turf_{variant}")
    n_tufts = 26 if variant == 0 else 32
    spread_r = 1.05 if variant == 0 else 1.25
    for i in range(n_tufts):
        a = (i / float(n_tufts)) * math.tau * 2.3 + rng.uniform(-0.35, 0.35)
        r = math.sqrt((i + 0.5) / float(n_tufts)) * spread_r
        # Slight downward dome skirt so outer tufts hug rounded boulders without floating!
        z_drop = -0.20 * ((r / spread_r) ** 1.7) - 0.05
        base = Vector((math.cos(a) * r, math.sin(a) * r, z_drop))
        # Orient tufts organically around the dome with slight outward flow
        fdir = Vector((math.cos(a + rng.uniform(-0.9, 0.9)), math.sin(a + rng.uniform(-0.9, 0.9)), 0.0))
        L = rng.uniform(0.32, 0.56) * (1.08 - 0.25 * (r / spread_r))
        W = rng.uniform(0.32, 0.52)
        a_start = rng.uniform(1.05, 1.42)
        a_end = rng.uniform(0.35, 0.85)
        tw = rng.uniform(-0.45, 0.45)
        sh = rng.uniform(0.78, 1.0)
        b_col = (0.54 * sh, 0.60 * sh, 0.48 * sh, 0.0)
        t_col = (0.98 * sh, 1.00 * sh, 0.88 * sh, 0.0)
        add_curved_algae_card(bm, uv1, uv2, col, base, fdir, L, W, a_start, a_end, tw, b_col, t_col, segs=3)
    finish_and_export(ob, me, bm, f"rock_algae_turf_{variant}.glb")


# ==============================================================================
# MAIN
# ==============================================================================

if __name__ == "__main__":
    print("[make_reef] 1/2 generating seamless PBR & RGBA alpha-algae textures...")
    reset_scene()
    generate_textures()
    generate_alpha_algae_textures()

    print("[make_reef] 2/2 sculpting and exporting reef meshes...")
    for v in (0, 1):
        reset_scene(); build_brain_coral(v)
        reset_scene(); build_table_coral(v)
        reset_scene(); build_branch_coral(v)
        reset_scene(); build_sponge_cluster(v)
        reset_scene(); build_sea_fan(v)
        reset_scene(); build_sea_grass(v)
        reset_scene(); build_kelp_clump(v)
        reset_scene(); build_anemone(v)
        reset_scene(); build_honeycomb_coral(v)
        reset_scene(); build_giant_clam(v)
        reset_scene(); build_reef_mound(v)
        reset_scene(); build_bush_coral(v)
        reset_scene(); build_urchin_cluster(v)
        reset_scene(); build_feathery_algae(v)
        reset_scene(); build_rock_algae_turf(v)

    print("[make_reef] DONE ->", TEX_OUT, "and", MESH_OUT)
