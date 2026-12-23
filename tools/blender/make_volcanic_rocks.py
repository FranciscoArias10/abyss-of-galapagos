"""Original Galapagos volcanic rock set for the seabed, with baked PBR maps (Blender, headless).

    blender --background --factory-startup --python tools/blender/make_volcanic_rocks.py -- [ids...]
            [--preview[=PNG]] [--previewonly] [--nobake] [--cpu] [--draft] [--out=DIR]

Every rock is sculpted as a signed distance field evaluated with numpy on a
voxel grid and meshed with surface nets (then voxel-remeshed so it is
watertight):
  basalt_boulder_0..3   rounded masses chiselled by fracture planes (crisp
                        facets, worn edges), with cracks or a cleft;
  lava_ledge_0..2       stacked lava-flow layers whose lips step out as shelves
                        and overhangs, undercut at the foot, split by joints;
  lava_pinnacle_0..1    tall layered spires with jutting shelves;
  lava_slab_0..1        low lava pavement broken into tilted plates;
  rock_arch_0           a free-standing arch to swim through;
  lava_tube_0           a long lava tube run out into the sea: a ridge of flow
                        layers with a winding tunnel (rock floor, flared
                        mouths), two skylights and a collapse at one end;
  lava_fissure_0        a block of lava flows split by a winding fissure to
                        swim along, bridged by two wedged blocks;
  lava_wall_0           a long drop-off wall: stepped overhanging lips and
                        undercut alcoves along its face;
  lava_reef_0           a low rocky reef: fractured blocks fused along a curve,
                        deep crevices, a gap to swim under;
  pillow_mound_0        pillow lava: rounded lobes heaped into a mound;
  lava_den_0..3         mounds with real hollows for who lives in one: winding tunnels with
                        a door at each end (morays), a low slot with a floor (lobsters) and a
                        chamber at the foot (octopus); dens.json says where they run;
  rubble_0..2           small chipped stones scattered on the sand.
The dense mesh (high poly) is decimated to a game budget (low poly, smooth
normals, Smart UV) and Cycles bakes the high poly onto the low poly:
  <id>_albedo.png  colour (sRGB): basalt, worn edges, pink coralline crust,
                   olive algal turf and sand on the tops, orange cup corals and
                   red sponge in the shade under overhangs, barnacles on ridges
  <id>_normal.png  tangent-space normals (OpenGL +Y), incl. vesicles and grain
  <id>_orm.png     R = ambient occlusion (incl. the seabed), G = roughness
The edge-wear, crevice and shelter masks that drive the encrustation come from
probing the distance field around every high-poly vertex (not from mesh
curvature), so they follow the sculpted forms at a controlled scale.
Output: assets/reef/rocks/<id>.glb + maps. In Godot +Y is up and y = 0 is the
seabed; faces lower than BURY_CUT below it are removed (always buried).
--draft: coarser voxels and quarter-size maps, to iterate fast.
--nobake: model + UVs only.  --preview[=PNG]: render every rock (3/4 view) into
one contact sheet (--previewonly renders what is already exported).
"""
import bpy
import bmesh
import json
import math
import os
import sys
import tempfile
import time
import numpy as np
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "reef", "rocks")
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
FLAGS = {}
for a in ARGV:
    if a.startswith("--"):
        k, _, v = a[2:].partition("=")
        FLAGS[k] = v if v else True
ONLY = [a for a in ARGV if not a.startswith("--")]
if "out" in FLAGS:
    OUT = os.path.abspath(FLAGS["out"])
DRAFT = "draft" in FLAGS
PREVIEW = FLAGS.get("preview", "")
if PREVIEW is True:
    PREVIEW = os.path.join(tempfile.gettempdir(), "volcanic_rocks.png")
TAU = math.tau
BURY_CUT = -0.45     # what lies wholly below this is always in the ground, and left out
COARSE = 4           # how much wider the first grid is than the final one (evaluate)


def log(*a):
    print("[rocks]", *a, flush=True)


# =================================================================== noise ===

def _hash(ix, iy, iz, seed):
    n = ix * np.int64(73856093) ^ iy * np.int64(19349663) ^ iz * np.int64(83492791) \
        ^ np.int64((seed * 2654435761) & 0x7FFFFFFF)
    n = (n ^ (n >> 13)) * np.int64(1274126177)
    n = n ^ (n >> 16)
    return (n & 0xFFFFFF).astype(np.float32) * np.float32(1.0 / 0xFFFFFF)


def vnoise(p, seed):
    """Smooth value noise in [0, 1] at unit frequency for (N, 3) points."""
    fl = np.floor(p)
    i = fl.astype(np.int64)
    f = (p - fl).astype(np.float32)
    u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0)
    ix, iy, iz = i[:, 0], i[:, 1], i[:, 2]
    ux, uy, uz = u[:, 0], u[:, 1], u[:, 2]
    c = [[[_hash(ix + dx, iy + dy, iz + dz, seed) for dz in (0, 1)] for dy in (0, 1)] for dx in (0, 1)]
    x00 = c[0][0][0] + (c[1][0][0] - c[0][0][0]) * ux
    x10 = c[0][1][0] + (c[1][1][0] - c[0][1][0]) * ux
    x01 = c[0][0][1] + (c[1][0][1] - c[0][0][1]) * ux
    x11 = c[0][1][1] + (c[1][1][1] - c[0][1][1]) * ux
    y0 = x00 + (x10 - x00) * uy
    y1 = x01 + (x11 - x01) * uy
    return y0 + (y1 - y0) * uz


def fbm(p, freq, octaves, seed, gain=0.5, lac=2.03):
    """Fractal value noise centred on 0 (roughly -0.6 .. 0.6)."""
    tot = np.zeros(len(p), np.float32)
    amp, norm, f = 1.0, 0.0, freq
    for o in range(octaves):
        tot += (vnoise(p * np.float32(f), seed + o * 101) * 2.0 - 1.0) * np.float32(amp)
        norm += amp
        amp *= gain
        f *= lac
    return tot / np.float32(norm)


def warp(p, amp, freq, seed, octaves=2):
    if amp <= 0.0:
        return p
    return p + np.float32(amp) * np.stack([fbm(p, freq, octaves, seed),
                                           fbm(p, freq, octaves, seed + 17),
                                           fbm(p, freq, octaves, seed + 29)], axis=1)


def worley2(xy, freq, seed):
    """2D cellular noise: (F1, F2) in world units and the id hash of the nearest cell."""
    q = xy * np.float32(freq)
    fl = np.floor(q)
    i = fl.astype(np.int64)
    f = (q - fl).astype(np.float32)
    f1 = np.full(len(xy), 9.0, np.float32)
    f2 = np.full(len(xy), 9.0, np.float32)
    cid = np.zeros(len(xy), np.float32)
    zero = np.zeros(len(xy), np.int64)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            cx, cy = i[:, 0] + dx, i[:, 1] + dy
            jx = _hash(cx, cy, zero, seed)
            jy = _hash(cx, cy, zero, seed + 1)
            vx = dx + 0.15 + jx * 0.7 - f[:, 0]
            vy = dy + 0.15 + jy * 0.7 - f[:, 1]
            d2 = vx * vx + vy * vy
            closer = d2 < f1
            f2 = np.where(closer, f1, np.minimum(f2, d2))
            cid = np.where(closer, _hash(cx, cy, zero, seed + 7), cid)
            f1 = np.minimum(f1, d2)
    return np.sqrt(f1) / np.float32(freq), np.sqrt(f2) / np.float32(freq), cid


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# ===================================================================== SDF ===

def length(v):
    return np.sqrt(np.einsum("ij,ij->i", v, v))


def sd_ellipsoid(p, c, r):
    r = np.asarray(r, np.float32)
    q = (p - np.asarray(c, np.float32)) / r
    k0 = length(q)
    k1 = length(q / r)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)


def sd_capsule(p, a, b, r):
    """Distance to the segment a-b minus r, and the segment parameter."""
    a = np.asarray(a, np.float32)
    ba = np.asarray(b, np.float32) - a
    pa = p - a
    h = np.clip(pa @ ba / np.float32(ba @ ba), 0.0, 1.0)
    return length(pa - h[:, None] * ba) - np.float32(r), h


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def unit(v):
    v = np.asarray(v, np.float64)
    return v / np.linalg.norm(v)


def rand_dir(rng, z_min=-0.15, z_max=1.0):
    while True:
        v = rng.normal(size=3)
        v /= np.linalg.norm(v)
        if z_min <= v[2] <= z_max:
            return v


def chisel(d, p, planes, k):
    """Fracture facets: intersect with half-spaces dot(p, n) <= o (soft edges k)."""
    for n, o in planes:
        d = smax(d, p @ np.asarray(n, np.float32) - np.float32(o), k)
    return d


def ellipsoid_support(r, n):
    return float(np.sqrt(np.sum((np.asarray(r) * n) ** 2)))


def polar_profile(rng, harmonics=5, amp=0.16):
    """Irregular footprint: R(theta) = 1 + Fourier noise."""
    co = [(rng.uniform(-1.0, 1.0) * amp / (k ** 0.85), rng.uniform(0.0, TAU)) for k in range(2, 2 + harmonics)]

    def R(theta):
        out = np.ones_like(theta)
        for k, (a, ph) in enumerate(co):
            out += np.float32(a) * np.cos((k + 2) * theta + np.float32(ph))
        return out
    return R


CRACKS = [True]    # off while the edge-wear mask is measured: crack rims are not worn edges


def crack(d_base, p, c, n, width, depth, seed, wobble=0.12, region=None, length=None):
    """A fissure through c across the plane of normal n: it wanders (low
    frequency) and zigzags (high frequency), is widest at the surface and closes
    with depth (V section), and with `length` (half-length, or (horizontal,
    vertical) half-lengths) it tapers to nothing towards its ends, so it never
    runs dead straight across a rock like a saw cut."""
    if not CRACKS[0]:
        return np.full(len(p), 1e3, np.float32)
    c = np.asarray(c, np.float32)
    n = np.asarray(n, np.float32)
    q = p - c
    s0 = q @ n
    s = (s0 + np.float32(wobble) * fbm(p, 0.55, 3, seed)
         + np.float32(wobble * 0.3) * (np.abs(fbm(p, 2.6, 2, seed + 9)) - 0.2))
    w = np.float32(width) * np.clip(0.3 + 1.4 * (fbm(p, 1.2, 2, seed + 5) + 0.5), 0.12, 1.7)
    dep = np.float32(depth)
    if length is not None:
        lh, lv = (length, length) if np.isscalar(length) else length
        qi = q - s0[:, None] * n
        along = np.sqrt((qi[:, 0] ** 2 + qi[:, 1] ** 2) / np.float32(lh * lh) + qi[:, 2] ** 2 / np.float32(lv * lv))
        along = along + 0.25 * fbm(p, 0.9, 2, seed + 13)
        taper = 1.0 - smoothstep(0.3, 1.0, along)
        w = w * taper
        dep = dep * (0.2 + 0.8 * taper)
    w = w * (1.0 - 0.6 * np.clip(-d_base / dep, 0.0, 1.0))
    cut = np.maximum(np.abs(s) - w, -(d_base + dep))
    if region is not None:
        cut = np.maximum(cut, region)
    return cut


def strata_scale(z, layer_h, offsets, blend=0.16):
    """Per-layer radial offset with short transitions: ledges and lips."""
    zl = z / np.float32(layer_h)
    lv = np.floor(zl).astype(np.int64)
    fr = (zl - lv).astype(np.float32)
    n = len(offsets)
    a = offsets[np.clip(lv, 0, n - 1)]
    b = offsets[np.clip(lv + 1, 0, n - 1)]
    w = smoothstep(1.0 - blend, 1.0, fr)
    return a + (b - a) * w, fr


def layer_grooves(fr, z, p=None, seed=0):
    """A shallow groove right above every layer boundary (reads as strata);
    with p it fades in and out along the rim, so the layers never read as a
    neat stack."""
    g = np.exp(-((fr - 0.06) / 0.07) ** 2) + np.exp(-((fr - 1.06) / 0.07) ** 2)
    if p is not None:
        g = g * np.clip(0.2 + 1.6 * (fbm(p, 0.45, 2, seed + 21) + 0.5) - 0.6, 0.0, 1.2)
    return g * (z > 0.25)


class Strata:
    """Lava-flow layers of uneven thickness. Every layer has its own footprint
    scale and shift, so the lips overhang on one side and recede on another."""

    def __init__(self, rng, layer_h, top, lips, rx, ry, blend=0.12, seed=0):
        b = [-1.0]
        while b[-1] < top + 1.5:
            b.append(b[-1] + layer_h * rng.uniform(0.5, 1.5))
        self.b = np.array(b, np.float32)
        n = len(b)
        self.scale = rng.uniform(-lips * 0.7, lips, n).astype(np.float32)
        self.sx = (rng.uniform(-1.0, 1.0, n) * lips * rx * 0.7).astype(np.float32)
        self.sy = (rng.uniform(-1.0, 1.0, n) * lips * ry * 0.7).astype(np.float32)
        self.tone = rng.uniform(0.0, 1.0, n).astype(np.float32)
        # groove strength per boundary (own generator: the shapes keep their draws)
        self.gw = (np.random.default_rng(seed + 991).uniform(0.0, 1.0, n) ** 1.6).astype(np.float32)
        self.blend = blend

    def at(self, z):
        """Per-point (scale, shift x, shift y, height above the layer base, layer index)."""
        idx = np.clip(np.searchsorted(self.b, z, side="right") - 1, 0, len(self.b) - 2)
        z1 = self.b[idx + 1]
        w = smoothstep(z1 - self.blend, z1, z)
        out = [a[idx] + (a[idx + 1] - a[idx]) * w for a in (self.scale, self.sx, self.sy)]
        return out[0], out[1], out[2], z - self.b[idx], idx

    def grooves(self, z):
        _, _, _, above, idx = self.at(z)
        return np.exp(-((above - 0.05) / 0.06) ** 2) * (z > 0.2) * self.gw[idx]

    def tone_at(self, z):
        return self.tone[self.at(z)[4]]


def ellipsoid_point(r, n):
    """Point of the ellipsoid (centred at 0, radii r) whose normal is n."""
    r = np.asarray(r, np.float64)
    q = r * r * n
    return q / math.sqrt(float(np.sum((r * n) ** 2)))


def scoop(d, p, c, rad, k):
    """Carve a shallow conchoidal dish (a spall scar) with a sphere at c."""
    return smax(d, -(length(p - np.asarray(c, np.float32)) - np.float32(rad)), k)


# ================================================================ meshing ===

def evaluate(lo, hi, h, fn):
    """The distances fn gives on a grid of step h: worked out on a grid COARSE times
    wider first, then point by point only in its cells the surface can cross."""
    lo = np.asarray(lo, np.float64) - 3 * h
    hi = np.asarray(hi, np.float64) + 3 * h
    n = np.ceil((hi - lo) / h).astype(int) + 1
    f = COARSE
    nc = (n - 1) // f + 2
    axes = [(lo[k] + h * f * np.arange(nc[k])).astype(np.float32) for k in range(3)]
    dc = np.empty(tuple(nc), np.float32)
    gx, gy = (g.ravel() for g in np.meshgrid(axes[0], axes[1], indexing="ij"))
    slab = max(1, int(1_200_000 // len(gx)))
    for z0 in range(0, nc[2], slab):
        k = min(nc[2], z0 + slab) - z0
        P = np.stack([np.tile(gx, k), np.tile(gy, k), np.repeat(axes[2][z0:z0 + k], len(gx))], axis=1)
        dc[:, :, z0:z0 + k] = fn(P).reshape(k, nc[0], nc[1]).transpose(1, 2, 0)
    near = np.abs(dc) < 1.6 * f * h
    cells = np.zeros(tuple(nc - 1), bool)
    for a in (0, 1):
        for b in (0, 1):
            for e in (0, 1):
                cells |= near[a:nc[0] - 1 + a, b:nc[1] - 1 + b, e:nc[2] - 1 + e]
    ix, iy, iz = (np.arange(n[k]) for k in range(3))
    # away from the surface the nearest coarse distance will do
    d = dc[np.ix_((ix + f // 2) // f, (iy + f // 2) // f, (iz + f // 2) // f)]
    xs, ys, zs = ((lo[k] + h * np.arange(n[k])).astype(np.float32) for k in range(3))
    for k in range(n[2]):
        i, j = np.nonzero(cells[:, :, iz[k] // f][np.ix_(ix // f, iy // f)])
        if len(i):
            P = np.stack([xs[i], ys[j], np.full(len(i), zs[k], np.float32)], axis=1)
            d[i, j, k] = fn(P)
    # the grid border is always outside, so the surface is closed
    for sl in ((0, slice(None), slice(None)), (-1, slice(None), slice(None)),
               (slice(None), 0, slice(None)), (slice(None), -1, slice(None)),
               (slice(None), slice(None), 0), (slice(None), slice(None), -1)):
        d[sl] = np.maximum(d[sl], h)
    return d, lo, n


def surface_nets(d, lo, h):
    """Naive surface nets: one vertex per surface cell (mean of its edge
    crossings), one quad per sign-changing grid edge, wound outwards."""
    nx, ny, nz = d.shape
    inside = d < 0.0
    tot = np.zeros((nx - 1, ny - 1, nz - 1), np.int8)
    for i in (0, 1):
        for j in (0, 1):
            for k in (0, 1):
                tot += inside[i:nx - 1 + i, j:ny - 1 + j, k:nz - 1 + k]
    active = (tot > 0) & (tot < 8)
    cell_idx = np.full(active.shape, -1, np.int64)
    nv = int(active.sum())
    cell_idx[active] = np.arange(nv)
    acc = np.zeros((nv, 3), np.float64)
    cnt = np.zeros(nv, np.float64)
    quads = []
    shape = active.shape
    for ax in range(3):
        s0 = [slice(None)] * 3
        s1 = [slice(None)] * 3
        s0[ax] = slice(0, -1)
        s1[ax] = slice(1, None)
        d0 = d[tuple(s0)]
        d1 = d[tuple(s1)]
        e = np.nonzero((d0 < 0.0) != (d1 < 0.0))
        a0 = d0[e]
        t = a0 / (a0 - d1[e])
        pos = np.stack(e, axis=1).astype(np.float64)
        pos[:, ax] += t
        o1, o2 = [a for a in range(3) if a != ax]
        corners = []
        for da, db in ((0, 0), (-1, 0), (-1, -1), (0, -1)):
            c = [e[0].copy(), e[1].copy(), e[2].copy()]
            c[o1] += da
            c[o2] += db
            ok = (c[o1] >= 0) & (c[o1] < shape[o1]) & (c[o2] >= 0) & (c[o2] < shape[o2]) & (c[ax] < shape[ax])
            ci = np.full(len(t), -1, np.int64)
            ci[ok] = cell_idx[c[0][ok], c[1][ok], c[2][ok]]
            corners.append(ci)
            v = ci >= 0
            for k in range(3):
                acc[:, k] += np.bincount(ci[v], weights=pos[v, k], minlength=nv)
            cnt += np.bincount(ci[v], minlength=nv)
        q = np.stack(corners, axis=1)
        good = np.all(q >= 0, axis=1)
        q, a0g = q[good], a0[good]
        # this corner order faces +x / -y / +z; turn every quad to face the outside
        flip = (a0g < 0.0) if ax == 1 else (a0g > 0.0)
        q[flip] = q[flip][:, ::-1]
        quads.append(q)
    verts = lo + acc / np.maximum(cnt, 1.0)[:, None] * h
    return verts.astype(np.float32), np.concatenate(quads)


def drop_fragments(verts, quads):
    """Leaves out the crumbs the cuts set loose in the water and the bubbles they
    close inside the rock: small pieces that do not reach the ground."""
    lab = np.arange(len(verts))
    while True:
        new = lab.copy()
        np.minimum.at(new, quads.ravel(), np.repeat(lab[quads].min(axis=1), 4))
        new = new[new]
        if np.array_equal(new, lab):
            break
        lab = new
    count = np.bincount(lab, minlength=len(verts))
    foot = np.full(len(verts), np.inf)
    np.minimum.at(foot, lab, verts[:, 2])
    keep = (count > 0.04 * len(verts)) | (foot < -0.35)
    ok = keep[lab]
    index = np.cumsum(ok) - 1
    return verts[ok], index[quads[ok[quads[:, 0]]]]


# ============================================================ blender ops ===

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mesh_object(name, verts, faces):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts.tolist(), [], faces.tolist())
    me.validate(clean_customdata=False)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def select_only(ob, active=True):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    ob.select_set(True)
    if active:
        bpy.context.view_layer.objects.active = ob


def apply_modifiers(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    bpy.data.meshes.remove(old)
    return ob


def voxel_remesh(ob, voxel, smooth=0.5):
    m = ob.modifiers.new("remesh", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    m.adaptivity = 0.0
    if smooth > 0.0:
        s = ob.modifiers.new("smooth", "SMOOTH")
        s.factor = smooth
        s.iterations = 1
    ob = apply_modifiers(ob)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def surface_masks(ob, sdf, size, layer_fn=None):
    """Per-vertex masks from probing the distance field along the normal:
    R = convex edge (worn), G = crevice (cracks, joints, under lips),
    B = shelter (rock overhead: the shade under ledges and arches),
    A = a random tone per lava layer (0.5 for unlayered rocks)."""
    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    nor = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("normal", nor)
    nor = nor.reshape(-1, 3)
    de = np.float32(np.clip(size * 0.045, 0.02, 0.12))
    dc = np.float32(np.clip(size * 0.1, 0.06, 0.4))
    # edge wear on the uncracked rock: crack rims stay dark, crack walls are not edges
    CRACKS[0] = False
    d0s = sdf(co)
    convex = np.clip((sdf(co - nor * de) - d0s + de) / de, 0.0, 1.0)
    CRACKS[0] = True
    d0 = sdf(co)
    convex *= 1.0 - np.clip((d0 - d0s) / 0.02, 0.0, 1.0)
    crevice = np.clip((dc - (sdf(co + nor * dc) - d0)) / dc, 0.0, 1.0)
    shelter = np.zeros(n, np.float32)
    up = np.array([0.0, 0.0, 1.0], np.float32)
    for k in range(4):
        shelter += (sdf(co + nor * np.float32(0.08) + up * np.float32(0.3 + 0.45 * k)) < 0.0).astype(np.float32)
    shelter = np.clip(shelter / 2.0, 0.0, 1.0) * np.clip((0.35 - nor[:, 2]) / 0.5, 0.0, 1.0)
    rgba = np.ones((n, 4), np.float32)
    rgba[:, 0], rgba[:, 1], rgba[:, 2] = convex, crevice, shelter
    rgba[:, 3] = layer_fn(co) if layer_fn is not None else 0.5
    attr = me.color_attributes.new("masks", "FLOAT_COLOR", "POINT")
    attr.data.foreach_set("color", rgba.ravel())
    return float(convex.mean()), float(crevice.mean()), float(shelter.mean())


def tri_count(ob):
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


def cut_buried(me):
    bm = bmesh.new()
    bm.from_mesh(me)
    dead = [f for f in bm.faces if max(v.co.z for v in f.verts) < BURY_CUT]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(me)
    bm.free()


def low_poly(high, name, target):
    me = high.data.copy()
    for a in list(me.color_attributes):
        me.color_attributes.remove(a)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    # what is always buried goes first, so the budget is spent where it shows
    cut_buried(me)
    # two collapse passes keep the silhouette better than one big jump
    for final in (False, True):
        cur = tri_count(ob)
        r = target / cur if final else min(1.0, target * 6.0 / cur)
        if r >= 0.999:
            continue
        m = ob.modifiers.new("dec", "DECIMATE")
        m.decimate_type = "COLLAPSE"
        m.ratio = r
        m.use_collapse_triangulate = True
        apply_modifiers(ob)
    cut_buried(ob.data)
    ob.data.shade_smooth()
    return ob


def uv_unwrap(ob):
    select_only(ob)
    if not ob.data.uv_layers:
        ob.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.005,
                             area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
    try:
        bpy.ops.uv.pack_islands(rotate=True, margin=0.004)
    except Exception as e:  # signature differences between versions
        log("pack_islands:", e)
    bpy.ops.object.mode_set(mode="OBJECT")


# ================================================================= baking ===

def srgb(hexcol):
    c = [int(hexcol[i:i + 2], 16) / 255.0 for i in (1, 3, 5)]
    return tuple([(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c] + [1.0])


PAL = {
    "basalt_a": srgb("#3e3c3a"), "basalt_b": srgb("#68645e"), "basalt_brown": srgb("#6a5747"),
    "basalt_dust": srgb("#7d7a72"), "edge": srgb("#9c958a"), "crevice": srgb("#25221f"),
    "cor_pink": srgb("#9f8a8f"), "cor_lilac": srgb("#938892"), "cor_pale": srgb("#cdc3bf"),
    "turf_olive": srgb("#6c7143"), "turf_green": srgb("#4d6136"), "turf_yellow": srgb("#8c8751"),
    "sand": srgb("#ab9d82"),
    "cup_orange": srgb("#c9702f"), "cup_yellow": srgb("#d39a45"), "sponge_red": srgb("#8a3a2d"),
    "barnacle": srgb("#dcd5c6"),
}


def sock(coll, ident):
    for s in coll:
        if s.identifier == ident:
            return s
    raise KeyError(ident)


class Nodes:
    """Tiny helper to write Cycles node graphs as expressions."""

    def __init__(self, mat):
        mat.use_nodes = True
        self.nt = mat.node_tree
        self.nt.nodes.clear()

    def new(self, kind, **props):
        n = self.nt.nodes.new(kind)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def put(self, s, v):
        if isinstance(v, (int, float, tuple)):
            s.default_value = v
        else:
            self.nt.links.new(v, s)

    def math(self, op, a, b=None, clamp=False):
        n = self.new("ShaderNodeMath", operation=op, use_clamp=clamp)
        self.put(n.inputs[0], a)
        if b is not None:
            self.put(n.inputs[1], b)
        return n.outputs[0]

    def mul(self, a, b, clamp=False):
        return self.math("MULTIPLY", a, b, clamp)

    def add(self, a, b, clamp=False):
        return self.math("ADD", a, b, clamp)

    def inv(self, a):
        return self.math("SUBTRACT", 1.0, a, True)

    def ss(self, e0, e1, x):
        n = self.new("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP", clamp=True)
        self.put(sock(n.inputs, "Value"), x)
        sock(n.inputs, "From Min").default_value = e0
        sock(n.inputs, "From Max").default_value = e1
        return sock(n.outputs, "Result")

    def mix(self, fac, a, b, blend="MIX"):
        n = self.new("ShaderNodeMix", data_type="RGBA", blend_type=blend, clamp_factor=True)
        self.put(sock(n.inputs, "Factor_Float"), fac)
        self.put(sock(n.inputs, "A_Color"), a)
        self.put(sock(n.inputs, "B_Color"), b)
        return sock(n.outputs, "Result_Color")

    def noise(self, vec, scale, detail=4.0, rough=0.55, distortion=0.0):
        n = self.new("ShaderNodeTexNoise")
        self.put(sock(n.inputs, "Vector"), vec)
        sock(n.inputs, "Scale").default_value = scale
        sock(n.inputs, "Detail").default_value = detail
        sock(n.inputs, "Roughness").default_value = rough
        sock(n.inputs, "Distortion").default_value = distortion
        return sock(n.outputs, "Fac")

    def voronoi(self, vec, scale, feature="F1", rand=1.0):
        n = self.new("ShaderNodeTexVoronoi", feature=feature)
        self.put(sock(n.inputs, "Vector"), vec)
        sock(n.inputs, "Scale").default_value = scale
        sock(n.inputs, "Randomness").default_value = rand
        return sock(n.outputs, "Distance"), sock(n.outputs, "Color")

    def split(self, col):
        n = self.new("ShaderNodeSeparateColor")
        self.put(sock(n.inputs, "Color"), col)
        return [sock(n.outputs, k) for k in ("Red", "Green", "Blue")]


def bake_material(ob, size, seed):
    """Procedural Galapagos encrustation evaluated on the high poly. Returns the
    node tree and the sockets that feed each bake."""
    rng = np.random.default_rng(seed + 77)
    mat = bpy.data.materials.new("bake_src")
    N = Nodes(mat)
    tco = N.new("ShaderNodeTexCoord")
    off = N.new("ShaderNodeVectorMath", operation="ADD")
    N.put(off.inputs[0], sock(tco.outputs, "Object"))
    off.inputs[1].default_value = tuple(float(v) for v in rng.uniform(-50.0, 50.0, 3))
    tc = off.outputs[0]
    geo = N.new("ShaderNodeNewGeometry")
    nz = N.split(sock(geo.outputs, "Normal"))[2]       # Separate Color on a vector: x, y, z
    att = N.new("ShaderNodeAttribute", attribute_name="masks", attribute_type="GEOMETRY")
    m_edge, m_crev, m_shel = N.split(sock(att.outputs, "Color"))
    tone = sock(att.outputs, "Alpha")
    aon = N.new("ShaderNodeAmbientOcclusion", samples=16, only_local=False)
    sock(aon.inputs, "Distance").default_value = min(1.2, 0.35 + size * 0.08)
    ao = sock(aon.outputs, "AO")

    n_large = N.noise(tc, 0.32, 3.0, 0.5)
    n_cor = N.noise(tc, 0.7, 4.0, 0.6, 0.35)
    n_turf = N.noise(tc, 0.55, 4.0, 0.6, 0.25)
    n_sand = N.noise(tc, 0.5, 3.0, 0.5)
    n_cup = N.noise(tc, 0.9, 3.0, 0.5)
    n_med = N.noise(tc, 2.6, 4.0, 0.55)
    n_fine = N.noise(tc, 9.0, 3.0, 0.6)
    fine_c = N.math("SUBTRACT", n_fine, 0.5)
    edge = N.mul(N.ss(0.3, 0.8, m_edge), N.ss(0.32, 0.62, N.add(n_med, N.mul(fine_c, 0.6))))
    crev = N.ss(0.35, 0.9, m_crev)
    warm = float(rng.uniform(0.15, 0.7))

    # bare basalt: grey to brown, a tone per lava layer, lighter worn edges
    base = N.mix(N.ss(0.36, 0.66, N.add(n_large, N.mul(N.math("SUBTRACT", tone, 0.5), 0.22))),
                 PAL["basalt_a"], PAL["basalt_b"])
    base = N.mix(N.mul(N.ss(0.45, 0.9, N.add(tone, N.mul(fine_c, 0.4))), warm), base, PAL["basalt_brown"])
    base = N.mix(N.mul(N.ss(0.5, 0.62, n_med), 0.35), base, PAL["basalt_dust"])
    base = N.mix(N.mul(edge, 0.75), base, PAL["edge"])
    # muted pink / lilac coralline crust in patches on the flanks, out of the deep shade
    side = N.inv(N.ss(0.45, 0.85, nz))
    cor = N.mul(N.ss(0.57, 0.66, N.add(n_cor, N.mul(fine_c, 0.3))), side)
    cor = N.mul(cor, N.mul(N.ss(0.3, 0.6, ao), N.inv(crev)), True)
    cor = N.mul(cor, N.add(0.45, N.mul(N.ss(0.3, 0.7, n_fine), 0.55)))      # mottled, never a flat stain
    cor_col = N.mix(N.ss(0.4, 0.62, n_med), PAL["cor_pink"], PAL["cor_lilac"])
    cor_col = N.mix(N.mul(edge, 0.8), cor_col, PAL["cor_pale"])
    base = N.mix(N.mul(cor, 0.72), base, cor_col)
    # olive-brown algal turf on the lit tops, thinning on the shoulders
    turf = N.mul(N.ss(0.35, 0.75, nz), N.ss(0.47, 0.56, N.add(n_turf, N.mul(fine_c, 0.3))))
    turf = N.mul(turf, N.mul(N.ss(0.45, 0.75, ao), N.inv(N.mul(edge, 0.7))), True)
    turf_col = N.mix(N.ss(0.38, 0.64, n_med), PAL["turf_olive"], PAL["turf_green"])
    turf_col = N.mix(N.mul(N.ss(0.6, 0.7, n_fine), 0.5), turf_col, PAL["turf_yellow"])
    base = N.mix(N.mul(turf, 0.9), base, turf_col)
    # fine sand settled on the flat tops and in the hollows of the tops
    sand = N.mul(N.ss(0.8, 0.97, nz), N.ss(0.5, 0.6, n_sand))
    sand = N.add(sand, N.mul(crev, N.ss(0.6, 0.9, nz)))
    sand = N.mul(sand, N.inv(N.mul(edge, 0.9)), True)
    base = N.mix(N.mul(sand, 0.7), base, PAL["sand"])
    # the shade under overhangs: red sponge crust, orange / yellow cup corals
    under = N.ss(-0.1, -0.5, nz)
    shade = N.math("MAXIMUM", N.mul(under, 0.8), m_shel)
    shade = N.math("MAXIMUM", shade, N.mul(N.ss(0.55, 0.3, ao), N.mul(side, 0.6)))
    sponge = N.mul(shade, N.ss(0.6, 0.68, n_cor), True)
    base = N.mix(N.mul(sponge, 0.8), base, PAL["sponge_red"])
    cups = N.mul(N.ss(0.6, 0.7, N.add(n_cup, N.mul(fine_c, 0.5))), shade, True)
    cup_col = N.mix(N.ss(0.35, 0.7, n_med), PAL["cup_orange"], PAL["cup_yellow"])
    base = N.mix(N.mul(cups, 0.7), base, cup_col)
    # barnacles on the worn ridges
    bar_d, _ = N.voronoi(tc, 24.0, "F1", 1.0)
    bar = N.mul(N.ss(0.3, 0.2, bar_d), N.mul(N.ss(0.4, 0.85, m_edge), 0.85), True)
    base = N.mix(bar, base, PAL["barnacle"])
    # cracks and joints read dark; the AO channel does the broad occlusion
    base = N.mix(N.mul(crev, 0.8), base, PAL["crevice"])
    base = N.mix(1.0, base, N.mix(N.ss(0.1, 0.85, ao), (0.72, 0.72, 0.72, 1.0), (1.0, 1.0, 1.0, 1.0)), "MULTIPLY")

    rough = N.add(0.9, N.mul(turf, -0.12))
    rough = N.add(rough, N.mul(cups, -0.35))
    rough = N.add(rough, N.mul(edge, -0.14))
    rough = N.add(rough, N.mul(sand, 0.06), True)
    orm = N.new("ShaderNodeCombineColor")
    N.put(sock(orm.inputs, "Red"), N.math("MINIMUM", ao, N.inv(N.mul(crev, 0.5))))
    N.put(sock(orm.inputs, "Green"), rough)
    sock(orm.inputs, "Blue").default_value = 0.0

    # micro relief for the normal map: vesicles (pits), grain, fuzzy turf, crust, cups
    v1, _ = N.voronoi(tc, 14.0, "F1", 1.0)
    v2, _ = N.voronoi(tc, 31.0, "F1", 1.0)
    pits = N.math("MINIMUM", N.ss(0.04, 0.2, v1), N.ss(0.03, 0.17, v2))
    pits = N.math("MAXIMUM", pits, N.ss(0.45, 0.62, n_large))        # smooth areas without vesicles
    height = N.mul(pits, N.inv(N.mul(turf, 0.8)))
    height = N.add(height, N.mul(N.noise(tc, 26.0, 2.0, 0.6), 0.4))
    height = N.add(height, N.mul(turf, N.mul(N.noise(tc, 60.0, 2.0, 0.7), 0.7)))
    height = N.add(height, N.mul(cor, N.mul(N.noise(tc, 14.0, 3.0, 0.6), 0.6)))
    height = N.add(height, N.mul(cups, N.mul(N.noise(tc, 42.0, 2.0, 0.6), 0.8)))
    height = N.add(height, N.mul(bar, 0.6))
    bump = N.new("ShaderNodeBump")
    sock(bump.inputs, "Strength").default_value = 0.6
    sock(bump.inputs, "Distance").default_value = 0.012
    N.put(sock(bump.inputs, "Height"), height)

    out = N.new("ShaderNodeOutputMaterial")
    emit = N.new("ShaderNodeEmission")
    sock(emit.inputs, "Strength").default_value = 1.0
    bsdf = N.new("ShaderNodeBsdfPrincipled")
    N.put(sock(bsdf.inputs, "Normal"), sock(bump.outputs, "Normal"))
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    return dict(nt=N.nt, out=out, emit=emit, bsdf=bsdf, albedo=base, orm=sock(orm.outputs, "Color"))


def setup_cycles():
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.use_denoising = False
    scn.cycles.use_adaptive_sampling = False
    scn.cycles.max_bounces = 2
    scn.cycles.diffuse_bounces = 1
    if "cpu" not in FLAGS:
        try:
            prefs = bpy.context.preferences.addons["cycles"].preferences
            prefs.refresh_devices()
            for kind in ("CUDA", "OPTIX"):     # a GTX card has no RT cores: CUDA is the safe default
                devs = [d for d in prefs.devices if d.type == kind]
                if devs:
                    prefs.compute_device_type = kind
                    for d in prefs.devices:
                        d.use = d.type == kind
                    scn.cycles.device = "GPU"
                    return kind + " " + devs[0].name
        except Exception as e:
            log("GPU setup failed:", e)
    scn.cycles.device = "CPU"
    return "CPU"


def decimation_error(high, low, samples=40000):
    """How far the high poly stands outside the low poly (99.7th percentile, m):
    a bake ray must start beyond it or it begins inside the rock and misses."""
    from mathutils.bvhtree import BVHTree
    from mathutils import Vector
    dg = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(low, dg)
    co = np.empty(len(high.data.vertices) * 3, np.float64)
    high.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    if len(co) > samples:
        co = co[np.random.default_rng(5).choice(len(co), samples, replace=False)]
    out = []
    for v in co:
        hit = tree.find_nearest(Vector(v))
        if hit[0] is not None:
            out.append(max(0.0, (Vector(v) - hit[0]).dot(hit[1])))
    return float(np.percentile(out, 99.7)) if out else 0.0


def bake_maps(rock_id, high, low, res, size, seed):
    scn = bpy.context.scene
    bpy.ops.mesh.primitive_plane_add(size=1.0)
    ground = bpy.context.active_object
    ground.name = "bake_ground"
    ground.scale = (size * 4.0, size * 4.0, 1.0)
    src = bake_material(high, size, seed)
    tgt = bpy.data.materials.new("bake_tgt")
    tgt.use_nodes = True
    tex = tgt.node_tree.nodes.new("ShaderNodeTexImage")
    tgt.node_tree.nodes.active = tex
    low.data.materials.clear()
    low.data.materials.append(tgt)
    ext = max(float(np.clip(size * 0.03, 0.05, 0.3)), min(0.45, decimation_error(high, low) * 1.3 + 0.01))
    if rock_id in DENS:
        ext = min(ext, 0.07)         # from further out the rays of a hollow start in its other wall
    log("   cage extrusion %.3f m" % ext)
    for o in scn.objects:
        o.select_set(o in (high, low))
    bpy.context.view_layer.objects.active = low
    nt = src["nt"]
    for kind, space, btype, sock_out, samples in (("albedo", "sRGB", "EMIT", src["albedo"], 8),
                                                  ("orm", "Non-Color", "EMIT", src["orm"], 8),
                                                  ("normal", "Non-Color", "NORMAL", None, 4)):
        for l in list(sock(src["out"].inputs, "Surface").links):
            nt.links.remove(l)
        if btype == "EMIT":
            for l in list(sock(src["emit"].inputs, "Color").links):
                nt.links.remove(l)
            nt.links.new(sock_out, sock(src["emit"].inputs, "Color"))
            nt.links.new(src["emit"].outputs[0], sock(src["out"].inputs, "Surface"))
        else:
            nt.links.new(src["bsdf"].outputs[0], sock(src["out"].inputs, "Surface"))
        img = bpy.data.images.new("%s_%s" % (rock_id, kind), res, res, alpha=False, float_buffer=False)
        img.colorspace_settings.name = space
        tex.image = img
        scn.cycles.samples = samples
        t0 = time.time()
        bpy.ops.object.bake(type=btype, use_selected_to_active=True, cage_extrusion=ext,
                            max_ray_distance=max(0.5, ext * 6.0), margin=max(4, res // 64), margin_type="EXTEND",
                            use_clear=True, normal_space="TANGENT", normal_r="POS_X", normal_g="POS_Y",
                            normal_b="POS_Z", target="IMAGE_TEXTURES")
        img.filepath_raw = os.path.join(OUT, "%s_%s.png" % (rock_id, kind))
        img.file_format = "PNG"
        img.save()
        log("   baked %-6s %dpx in %.1fs" % (kind, res, time.time() - t0))


def export_glb(ob, rock_id):
    ob.data.materials.clear()
    for a in list(ob.data.color_attributes):
        ob.data.color_attributes.remove(a)
    select_only(ob)
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    kw = dict(filepath=os.path.join(OUT, rock_id + ".glb"), export_format="GLB", use_selection=True,
              export_yup=True, export_normals=True, export_texcoords=True, export_apply=True)
    if "export_materials" in props:
        kw["export_materials"] = "NONE"
    if "export_tangents" in props:
        kw["export_tangents"] = True
    if "export_vertex_color" in props:
        kw["export_vertex_color"] = "NONE"
    elif "export_colors" in props:
        kw["export_colors"] = False
    bpy.ops.export_scene.gltf(**kw)


# ================================================================== rocks ===
# Each design returns (lo, hi, size, sdf): grid bounds (z up, z = 0 is the
# seabed), a size for the bake settings and the signed distance function.

def design_boulder(seed, radii, lobes=(), cracks=1, cleft=False, facets=9, micro=14, scoops=4, tall=False):
    """A basalt block: an ellipsoid broken by deep fracture planes (big flat
    facets with worn edges), shallow chips, conchoidal spall scars and cracks."""
    rng = np.random.default_rng(seed)
    r = np.array(radii, np.float64)
    cz = r[2] * (0.7 if tall else 0.6)
    size = float(r.max())
    planes, chips, dishes = [], [], []
    for _ in range(facets):
        n = rand_dir(rng, -0.05, 0.92)
        planes.append((n, ellipsoid_support(r, n) * rng.uniform(0.6, 0.8) + float(n[2]) * cz))
    for _ in range(micro):
        n = rand_dir(rng, -0.05, 0.95)
        chips.append((n, ellipsoid_support(r, n) * rng.uniform(0.8, 0.93) + float(n[2]) * cz))
    for _ in range(scoops):
        n = rand_dir(rng, 0.0, 0.9)
        rad = size * rng.uniform(0.35, 0.7)
        surf = ellipsoid_point(r * 0.82, n) + np.array([0.0, 0.0, cz])
        dishes.append((surf + n * (rad - size * rng.uniform(0.05, 0.12)), rad))
    crack_defs = []
    for _ in range(cracks):
        n = unit([rng.normal(), rng.normal(), rng.normal() * 0.35])
        crack_defs.append((np.array([rng.uniform(-0.3, 0.3) * r[0], rng.uniform(-0.3, 0.3) * r[1], cz + r[2] * 0.4]), n))
    cleft_n = unit([rng.uniform(0.6, 1.0), rng.uniform(-0.5, 0.5), 0.12])
    crack_len = np.random.default_rng(seed + 313).uniform(0.55, 0.95, max(1, cracks)) * size

    def sdf(P):
        p = warp(P, 0.09 * size, 0.5 / size, seed)
        d = sd_ellipsoid(p, (0, 0, cz), r)
        for (c, rr) in lobes:
            d = smin(d, sd_ellipsoid(p, c, rr), 0.3 * size)
        d = chisel(d, p, planes, 0.03 * size)
        d = chisel(d, p, chips, 0.015 * size)
        for (c, rad) in dishes:
            d = scoop(d, p, c, rad, 0.02 * size)
        d = np.maximum(d, -(P[:, 2] + 0.6))
        band = np.abs(d) < 0.25 * size
        q, db = P[band], d[band]
        rough = fbm(q, 2.2 / size, 4, seed + 3)
        db = db + 0.03 * size * rough + 0.018 * size * (np.abs(fbm(q, 6.0 / size, 2, seed + 4)) - 0.25)
        for i, (c, n) in enumerate(crack_defs):
            cut = crack(db, q, c, n, 0.042 + 0.01 * size, 0.3 * size, seed + 40 + i, wobble=0.1 * size,
                        length=float(crack_len[i]))
            db = smax(db, -cut, 0.015)
        if cleft:
            cut = crack(db, q, (0.1 * r[0], 0, cz), cleft_n, 0.11 + 0.015 * size, 1.2 * size, seed + 60, wobble=0.26)
            db = smax(db, -cut, 0.04)
        d[band] = db
        return d

    ext = r * 1.25 + 0.3
    for (c, rr) in lobes:
        ext = np.maximum(ext, np.abs(np.asarray(c)) + np.asarray(rr) * 1.25 + 0.3)
    return (-ext[0], -ext[1], -0.7), (ext[0], ext[1], cz + ext[2]), size, sdf, None


def design_layered(seed, rx, ry, height, layer_h, taper=0.14, undercut=(), joints=4, lips=0.1,
                   facets=9, lean=(0.0, 0.0), shelves=(), extra=(), cap=0.2, bites=7, profile=0.22,
                   blend=0.12, joint_len=(0.35, 0.6), joint_z=0.8, top_var=0.32, joint_h=1.0):
    """Lava ledges and pinnacles: an irregular footprint extruded through lava
    layers of uneven thickness (each with its own scale and shift, so lips
    overhang unevenly), a terraced top, undercuts, notches and joints."""
    rng = np.random.default_rng(seed)
    R = polar_profile(rng, 8, profile)
    st = Strata(rng, layer_h, height, lips, rx, ry, blend, seed)
    dip = rng.uniform(-0.08, 0.08, 2).astype(np.float32)
    size = max(rx, ry, height)
    planes = []
    for _ in range(facets):
        a = rng.uniform(0, TAU)
        n = unit([math.cos(a), math.sin(a), rng.uniform(-0.08, 0.3)])
        sup = ellipsoid_support((rx, ry, height), n)
        planes.append((n, sup * rng.uniform(0.82, 0.95) + float(n[2]) * height * 0.45))
    notch = []
    for _ in range(bites):
        a = rng.uniform(0, TAU)
        rim = np.array([math.cos(a) * rx, math.sin(a) * ry]) * float(R(np.array([a], np.float32))[0]) * 1.02
        zc = rng.uniform(0.2, height * 0.95)
        rad = (rng.uniform(0.45, 1.1), rng.uniform(0.45, 1.1), rng.uniform(0.5, 1.6))
        notch.append(((rim[0], rim[1], zc), rad))
    joint_defs = []
    for _ in range(joints):
        a = rng.uniform(0, TAU)
        n = unit([math.cos(a), math.sin(a), rng.uniform(-0.1, 0.1)])
        c = np.array([rng.uniform(-0.45, 0.45) * rx, rng.uniform(-0.45, 0.45) * ry, height * joint_z])
        joint_defs.append((c, n))
    jl = np.random.default_rng(seed + 717).uniform(joint_len[0], joint_len[1], max(1, joints))
    jl = [(float(v) * max(rx, ry) * joint_h, float(v) * max(rx, ry, height * 0.6)) for v in jl]

    def strata_z(p):
        return p[:, 2] + dip[0] * p[:, 0] + dip[1] * p[:, 1]

    def sdf(P):
        p = warp(P, 0.16 + 0.03 * size, 0.8 / size, seed)
        z = p[:, 2]
        zs = strata_z(p)
        sc, sx, sy, _, _ = st.at(zs)
        x = p[:, 0] - np.float32(lean[0]) * np.maximum(z, 0.0) - sx
        y = p[:, 1] - np.float32(lean[1]) * np.maximum(z, 0.0) - sy
        th = np.arctan2(y / ry, x / rx)
        rr = np.sqrt((x / rx) ** 2 + (y / ry) ** 2)
        prof = R(th) * (1.0 - taper * np.clip(z / height, 0.0, 1.2)) * (1.0 + sc)
        d = (rr - prof) * np.float32(min(rx, ry) * 0.85)
        # terraced top: plateaus that step down along the layers
        t = (fbm(np.stack([p[:, 0], p[:, 1], np.zeros_like(z)], 1), 0.2, 3, seed + 9) + 0.5) * 2.6
        tq = np.floor(t) + smoothstep(0.78, 1.0, t - np.floor(t))
        top = height - (2.6 - tq) * top_var * layer_h
        d = smax(d, z - top, cap)
        for (c, rad, k) in extra:
            d = smin(d, sd_ellipsoid(p, c, rad), k)
        for (c, rad) in shelves:
            d = smin(d, sd_ellipsoid(p, c, rad), 0.25)
        d = chisel(d, p, planes, 0.06)
        for (c, rad) in notch:
            d = smax(d, -sd_ellipsoid(p, c, rad), 0.12)
        for (c, rad, k) in undercut:
            d = smax(d, -sd_ellipsoid(p, c, rad), k)
        d = np.maximum(d, -(P[:, 2] + 0.7))
        band = np.abs(d) < 0.55
        q, db = P[band], d[band]
        fade = np.clip(0.2 + 1.6 * (fbm(q, 0.45, 2, seed + 21) + 0.5) - 0.6, 0.0, 1.2)
        db = db + 0.08 * st.grooves(zs[band]) * fade
        db = db + 0.05 * fbm(q, 0.9, 4, seed + 3) + 0.022 * (np.abs(fbm(q, 3.2, 3, seed + 4)) - 0.2)
        for i, (c, n) in enumerate(joint_defs):
            cut = crack(db, q, c, n, 0.07, 0.7, seed + 40 + i, wobble=0.32, length=jl[i])
            db = smax(db, -cut, 0.025)
        d[band] = db
        return d

    def layer_fn(P):
        return st.tone_at(strata_z(warp(P, 0.16 + 0.03 * size, 0.8 / size, seed)))

    lean_ext = (abs(lean[0]) + abs(lean[1])) * height
    ex = rx * (1.0 + profile * 1.9) * (1.0 + lips) + lips * rx + 0.8 + lean_ext
    ey = ry * (1.0 + profile * 1.9) * (1.0 + lips) + lips * ry + 0.8 + lean_ext
    for item in list(extra) + list(shelves):
        c, rad = item[0], item[1]
        ex = max(ex, abs(c[0]) + rad[0] * 1.2 + 0.5)
        ey = max(ey, abs(c[1]) + rad[1] * 1.2 + 0.5)
    return (-ex, -ey, -0.8), (ex, ey, height + 1.2), size, sdf, layer_fn


def design_slab(seed, rx, ry, height, plate=1.6):
    rng = np.random.default_rng(seed)
    R = polar_profile(rng, 5, 0.15)
    size = max(rx, ry)

    def sdf(P):
        p = warp(P, 0.18, 0.25, seed)
        x, y, z = p[:, 0], p[:, 1], p[:, 2]
        th = np.arctan2(y / ry, x / rx)
        rr = np.sqrt((x / rx) ** 2 + (y / ry) ** 2)
        f1, f2, cid = worley2(p[:, :2], 1.0 / plate, seed + 2)
        # each plate tilts and sits at its own height (broken lava pavement)
        top = height + (cid - 0.5) * 0.5 + 0.12 * fbm(p, 0.6, 2, seed + 5) - 0.18 * np.clip(rr - 0.6, 0, 1)
        d = (rr - R(th) * (1.0 + 0.04 * np.sin(z * 4.0))) * np.float32(min(rx, ry) * 0.8)
        d = smax(d, z - top, 0.18)
        d = np.maximum(d, -(P[:, 2] + 0.6))
        band = np.abs(d) < 0.45
        q, db = p[band], d[band]
        db = db + np.clip(0.11 - (f2[band] - f1[band]), 0.0, None) * 1.8    # joints between plates
        db = db + 0.035 * fbm(q, 1.1, 4, seed + 3) + 0.012 * fbm(q, 5.0, 2, seed + 4)
        d[band] = db
        return d

    return (-rx * 1.4 - 0.5, -ry * 1.4 - 0.5, -0.7), (rx * 1.4 + 0.5, ry * 1.4 + 0.5, height + 1.0), size, sdf, None


def _chain(p, pts, k=0.8):
    """Smooth union of capsules through pts [(x, y, z, r), ...]: a winding tube."""
    d = None
    for a, b in zip(pts[:-1], pts[1:]):
        seg, h = sd_capsule(p, a[:3], b[:3], 0.0)
        seg = seg - (a[3] + (b[3] - a[3]) * h)
        d = seg if d is None else smin(d, seg, k)
    return d


def _chain2d(p, pts):
    """The same in plan [(x, y, r), ...]: a cut through the whole height."""
    q = np.stack([p[:, 0], p[:, 1], np.zeros_like(p[:, 0])], 1)
    return _chain(q, [(a[0], a[1], 0.0, a[2]) for a in pts])


def design_lava_tube(seed):
    """A lava tube run out into the sea: a long low ridge of flow layers with a
    winding tunnel through it (rock floor, flared mouths at both ends), two
    skylights where the roof fell in, a collapse with fallen blocks at one end."""
    rng = np.random.default_rng(seed)
    path = [(-17.0, -1.4, 2.55, 3.2), (-9.5, 0.5, 2.65, 2.55), (-3.0, 1.3, 2.75, 2.45),
            (3.5, -0.2, 2.75, 2.45), (9.5, -1.3, 2.65, 2.55), (17.0, 0.3, 2.55, 3.2)]
    ridge = [(-12.8, -0.6, 2.6, 4.5), (-6.0, 0.9, 2.7, 4.7), (0.0, 0.9, 2.8, 4.8),
             (6.0, -0.6, 2.7, 4.7), (12.8, -0.9, 2.6, 4.4)]
    offs = rng.uniform(-0.09, 0.1, 20).astype(np.float32)
    planes = []
    for _ in range(12):
        a = rng.uniform(0, TAU)
        n = unit([math.cos(a), math.sin(a), rng.uniform(0.0, 0.8)])
        planes.append((n, ellipsoid_support((15.5, 6.6, 6.4), n) * rng.uniform(0.84, 0.95) + float(n[2]) * 1.2))
    fallen = [((-14.2, 1.4, 0.7), (1.3, 1.0, 0.8)), ((-12.6, -1.6, 0.6), (1.0, 0.9, 0.7)),
              ((-15.6, -0.6, 0.5), (0.8, 0.7, 0.55)), ((-11.8, 0.4, 0.45), (0.7, 0.6, 0.5))]
    joints = [((rng.uniform(-11, 11), rng.uniform(-3, 3), 5.0), unit([rng.normal(), rng.normal(), 0.15])) for _ in range(6)]

    def sdf(P):
        p = warp(P, 0.5, 0.11, seed)
        z = p[:, 2]
        st, fr = strata_scale(np.maximum(z, 0.0) + 0.5, 1.0, offs)
        q = p.copy()
        q[:, 2] = (z - 2.7) * 1.38 + 2.7          # a wide, low ridge
        d = _chain(q, ridge, 2.0) - st * 3.0
        d = smin(d, sd_ellipsoid(p, (0.0, 0.0, 0.3), (15.0, 6.6, 2.0)), 1.4)   # the flow's spread foot
        top = 6.2 + 0.7 * fbm(p * np.array([1, 1, 0], np.float32), 0.2, 3, seed + 9)
        d = smax(d, z - top, 1.0)
        d = chisel(d, p, planes, 0.12)
        tube = smax(_chain(p, path), -(P[:, 2] - 0.55), 0.3)       # rock floor inside
        sky1, _ = sd_capsule(p, (-2.4, 1.2, 3.4), (-1.9, 1.5, 9.5), 1.55)
        sky2, _ = sd_capsule(p, (8.0, -1.2, 3.6), (8.5, -1.0, 9.5), 1.05)
        pit = sd_ellipsoid(p, (-12.8, -0.4, 4.6), (3.0, 3.6, 2.5))   # the roof fell in near the west mouth
        hole = smin(smin(smin(tube, sky1, 0.8), sky2, 0.6), pit, 0.9) + 0.22 * fbm(p, 0.6, 2, seed + 11)
        d = smax(d, -hole, 0.45)
        for c, r in fallen:
            d = smin(d, sd_ellipsoid(p, c, r), 0.15)
        d = np.maximum(d, -(P[:, 2] + 0.8))
        band = np.abs(d) < 0.6
        qb, db = p[band], d[band]
        db = db + 0.08 * layer_grooves(fr[band], z[band], qb, seed)
        db = db + 0.07 * fbm(qb, 0.75, 4, seed + 3) + 0.02 * fbm(qb, 4.0, 2, seed + 4)
        for i, (c, n) in enumerate(joints):
            cut = crack(db, qb, c, n, 0.075, 0.7, seed + 40 + i, wobble=0.3, length=(2.8, 3.0))
            db = smax(db, -cut, 0.025)
        d[band] = db
        return d

    def layer_fn(P):
        lv = np.floor((np.maximum(warp(P, 0.5, 0.11, seed)[:, 2], 0.0) + 0.5) / 1.0).astype(np.int64)
        return _hash(lv, lv * 0 + 3, lv * 0 + 5, seed)

    return (-18.5, -9.0, -0.9), (18.5, 9.0, 8.2), 16.0, sdf, layer_fn


def design_fissure(seed):
    """A block of stacked lava flows split by a winding fissure to swim along
    (3-6 m wide, open to the sky, a rock floor), the layers' lips stepping into
    the gap, and two fallen blocks wedged across its top as natural bridges."""
    lo, hi, size, base, layer_fn = design_layered(seed, 15.5, 7.8, 9.5, 1.05, taper=0.2, lips=0.1, joints=6,
                                                  facets=11, profile=0.16, bites=12, cap=0.7, top_var=0.42)
    path = [(-24.0, -1.6, 3.0), (-11.0, 0.9, 2.1), (-3.0, -0.4, 1.8), (5.0, 1.0, 2.0), (12.0, -0.3, 2.3),
            (24.0, 0.8, 3.1)]
    offs = np.random.default_rng(seed + 5).uniform(-0.25, 0.3, 16).astype(np.float32)
    chocks = [((-2.6, -0.3, 7.6), (1.5, 3.2, 1.1)), ((9.0, 0.5, 8.3), (1.2, 3.0, 0.9))]

    def sdf(P):
        d = base(P)
        p = warp(P, 0.45, 0.14, seed + 77)
        z = p[:, 2]
        st, fr = strata_scale(np.maximum(z, 0.0) + 0.3, 1.05, offs)
        cut = _chain2d(p, path) - st
        cut = smax(cut, -(P[:, 2] - 0.6), 0.4)       # the fissure floor
        d = smax(d, -cut, 0.35)
        for c, r in chocks:
            d = smin(d, sd_ellipsoid(p, c, r), 0.45)
        band = np.abs(d) < 0.5
        qb = p[band]
        d[band] = d[band] + 0.08 * layer_grooves(fr[band], z[band], qb, seed) + 0.05 * fbm(qb, 0.9, 4, seed + 31)
        return d

    return lo, hi, size, sdf, layer_fn


def design_reef_ridge(seed, length=30.0, width=7.0, blocks=9):
    """A low rocky reef: fractured lava blocks fused along a gently curving
    line, deep crevices between them and a gap to swim under."""
    rng = np.random.default_rng(seed)
    parts = []
    for i in range(blocks):
        t = -0.5 + i / (blocks - 1)
        x = t * length * 0.82 + rng.uniform(-0.6, 0.6)
        y = math.sin(t * 2.6 + rng.uniform(-0.3, 0.3)) * width * 0.22
        r = np.array([rng.uniform(2.0, 3.0), rng.uniform(1.8, 2.8), rng.uniform(1.5, 2.3)]) * (1.0 - 0.45 * abs(t))
        c = np.array([x, y, r[2] * rng.uniform(0.35, 0.6)])
        planes = []
        for _ in range(7):
            n = rand_dir(rng, -0.05, 0.9)
            planes.append((n, float(n @ c) + ellipsoid_support(r, n) * rng.uniform(0.62, 0.8)))
        parts.append((c, r, planes))
    gx = float(parts[blocks // 2][0][0]) + 1.4
    cracks_ = [(parts[i][0] + np.array([0, 0, parts[i][1][2] * 0.6]), unit([rng.normal(), rng.normal(), 0.2]))
               for i in range(0, blocks, 2)]

    def sdf(P):
        p = warp(P, 0.25, 0.2, seed)
        d = None
        for c, r, planes in parts:
            di = chisel(sd_ellipsoid(p, c, r), p, planes, 0.05)
            d = di if d is None else smin(d, di, 0.35)
        g, _ = sd_capsule(p, (gx, -7.0, 1.0), (gx + 0.6, 7.0, 1.1), 1.15)
        d = smax(d, -g, 0.4)
        d = np.maximum(d, -(P[:, 2] + 0.7))
        band = np.abs(d) < 0.45
        q, db = P[band], d[band]
        db = db + 0.05 * fbm(q, 0.9, 4, seed + 3) + 0.02 * (np.abs(fbm(q, 3.0, 3, seed + 4)) - 0.2)
        for i, (c, n) in enumerate(cracks_):
            cut = crack(db, q, c, n, 0.06, 0.5, seed + 40 + i, wobble=0.2, length=1.8)
            db = smax(db, -cut, 0.02)
        d[band] = db
        return d

    return (-length * 0.5 - 3.5, -width * 0.5 - 3.5, -0.8), (length * 0.5 + 3.5, width * 0.5 + 3.5, 5.5), 4.0, sdf, None


def design_pillow_mound(seed):
    """Pillow lava: rounded lava lobes heaped where lava erupted under water,
    draped down the mound, each with a cracked rind, dark gaps between them."""
    rng = np.random.default_rng(seed)
    lobes = []
    for n, ring, z, size in ((7, 3.4, 0.9, 1.25), (6, 2.1, 2.1, 1.05), (3, 0.9, 3.1, 0.9)):
        a0 = rng.uniform(0, TAU)
        for k in range(n):
            a = a0 + k * TAU / n + rng.uniform(-0.25, 0.25)
            c = np.array([math.cos(a) * ring * rng.uniform(0.9, 1.1), math.sin(a) * ring * 0.85 * rng.uniform(0.9, 1.1),
                          z + rng.uniform(-0.2, 0.2)])
            out = unit([math.cos(a), math.sin(a), -0.55])
            ln = size * rng.uniform(0.9, 1.6)
            lobes.append((c - out * ln * 0.5, c + out * ln * 0.5, size * rng.uniform(0.75, 1.0)))
    cracks_ = [(np.asarray(lb[1]), unit([rng.normal(), rng.normal(), rng.normal() * 0.5])) for lb in lobes[::2]]

    def sdf(P):
        p = warp(P, 0.15, 0.3, seed)
        d = sd_ellipsoid(p, (0.0, 0.0, 0.6), (3.4, 2.9, 1.9))
        for a, b, r in lobes:
            di, _ = sd_capsule(p, a, b, r)
            d = smin(d, di, 0.18)
        d = np.maximum(d, -(P[:, 2] + 0.7))
        band = np.abs(d) < 0.4
        q, db = P[band], d[band]
        db = db + 0.035 * fbm(q, 1.0, 4, seed + 3) + 0.015 * (np.abs(fbm(q, 4.0, 2, seed + 4)) - 0.2)
        for i, (c, n) in enumerate(cracks_):
            cut = crack(db, q, c, n, 0.05, 0.25, seed + 40 + i, wobble=0.15, length=0.9)
            db = smax(db, -cut, 0.02)
        d[band] = db
        return d

    return (-6.8, -6.2, -0.8), (6.8, 6.2, 5.4), 4.0, sdf, None


# The hollows of the dens. tunnels: [(x, y, z, r), ...] from door to door (or to the bottom of a
# chamber), run on past the skin of the rock; slots: the ellipsoids (centre, radii) that make one
# low hollow open to -y, the height of its floor and the x of whoever lies in it.
DENS = {
    "lava_den_0": {"pits": 6, "tunnels": [[(0.62, -1.95, 0.52, 0.21), (0.52, -1.30, 0.47, 0.155), (0.38, -0.82, 0.45, 0.150), (0.10, -0.32, 0.46, 0.165),
                                (-0.36, 0.00, 0.47, 0.165), (-0.92, 0.00, 0.44, 0.150), (-1.45, -0.18, 0.42, 0.155), (-2.20, -0.42, 0.45, 0.21)]]},
    "lava_den_1": {"pits": 5, "slots": [([((-0.62, -1.00, 0.25), (0.42, 0.72, 0.17)), ((-0.08, -1.02, 0.31), (0.50, 0.86, 0.20)), ((0.52, -0.92, 0.27), (0.46, 0.66, 0.15))],
                              0.15, (-0.60, -0.24, 0.12, 0.50))]},
    "lava_den_2": {"pits": 5, "tunnels": [[(0.10, -1.50, 0.26, 0.24), (0.08, -0.95, 0.25, 0.145), (0.05, -0.50, 0.26, 0.145), (0.02, -0.12, 0.30, 0.170), (0.00, 0.20, 0.33, 0.200)]], "floor": 0.13},
    "lava_den_3": {"pits": 9, "tunnels": [[(-1.15, -1.70, 0.80, 0.21), (-0.80, -1.12, 0.70, 0.150), (-0.48, -0.70, 0.64, 0.145), (-0.02, -0.34, 0.60, 0.160),
                                (0.50, -0.20, 0.56, 0.160), (0.98, -0.40, 0.50, 0.145), (1.42, -0.72, 0.46, 0.155), (2.05, -1.20, 0.48, 0.21)]]},
    "lava_den_4": {"pits": 9, "tunnels": [[(0.55, -1.35, 0.46, 0.15), (0.44, -0.88, 0.41, 0.098), (0.32, -0.50, 0.38, 0.100), (0.06, -0.20, 0.38, 0.108),
                                (-0.30, -0.12, 0.38, 0.108), (-0.62, -0.30, 0.38, 0.100), (-0.92, -0.55, 0.40, 0.098), (-1.40, -0.95, 0.46, 0.15)]]},
}


def design_den(rock_id, mound):
    """A mound of lava hollowed by the DENS of rock_id. The hollows are cut where they are said
    to run (no warp), with uneven walls and worn lips."""
    lo, hi, size, base, layer_fn = mound
    den = DENS[rock_id]
    seed = sum(map(ord, rock_id))
    # the pits that urchins and bubbles leave all over old lava, clear of the doors
    rng = np.random.default_rng(seed * 7)
    doors = [np.array(t[k][:3]) for t in den.get("tunnels", ()) for k in (1, len(t) - 2)] + [np.array(c) for parts, _f, _x in den.get("slots", ()) for c, _r in parts]
    pits = []
    for _ in range(4000):
        if len(pits) >= den.get("pits", 0):
            break
        a, z, r = rng.uniform(0, TAU), rng.uniform(0.12, 1.3), rng.uniform(0.045, 0.13)
        way = np.array([math.cos(a), math.sin(a), 0.0])
        ray = np.outer(np.linspace(2.4, 0.0, 121), way) + [0.0, 0.0, z]
        inside = np.nonzero(base(ray.astype(np.float32)) < 0.0)[0]
        if not len(inside) or inside[0] < 2:
            continue
        c = ray[inside[0]] + way * r * rng.uniform(-0.3, 0.45)
        if all(np.linalg.norm(c - q) > r + 0.30 for q in doors) and all(np.linalg.norm(c - q) > (r + s[0]) * 0.55 for q, s in pits):
            pits.append((c, r * rng.uniform((0.7, 0.7, 0.55), (1.5, 1.5, 1.15))))
    # and the uneven wear of the doors: a hole in the rock is never round
    for t in den.get("tunnels", ()):
        for k in (1, len(t) - 2) if "floor" not in den else (1,):
            p, q = np.array(t[k][:3]), np.array(t[0 if k == 1 else -1][:3])
            out = (q - p) / np.linalg.norm(q - p)
            side = np.cross(out, [0.0, 0.0, 1.0])
            for _ in range(4):
                a, r = rng.uniform(0, TAU), t[k][3]
                off = side * math.cos(a) + np.array([0.0, 0.0, 1.0]) * math.sin(a) * (1.0 if math.sin(a) > 0.0 else 0.4)
                pits.append((p + out * rng.uniform(0.02, 0.22) + off * r * rng.uniform(0.6, 1.05), r * rng.uniform((0.55, 0.55, 0.45), (1.1, 1.1, 0.95))))

    def sdf(P):
        d = base(P)
        for c, r in pits:
            q = P - np.asarray(c, np.float32)
            near = np.abs(q).max(axis=1) < 0.4
            if near.any():
                d[near] = smax(d[near], -(sd_ellipsoid(P[near], c, r) + 0.07 * fbm(P[near], 7.0, 3, seed + 3)), 0.03)
        hole = np.full(len(P), 9.0, np.float32)
        rough = 0.055 * fbm(P, 3.6, 3, seed) + 0.030 * fbm(P, 9.0, 2, seed + 1)
        for line in den.get("tunnels", ()):
            t = _chain(P, line, 0.06)
            if "floor" in den:
                t = smax(t, -(P[:, 2] - den["floor"]), 0.05)
            hole = np.minimum(hole, t)
        for parts, floor, _xs in den.get("slots", ()):
            t = None
            for c, r in parts:
                e = sd_ellipsoid(P, c, r)
                t = e if t is None else smin(t, e, 0.07)
            hole = np.minimum(hole, smax(t, -(P[:, 2] - floor), 0.05))
        return smax(d, -(hole + rough), 0.045)

    return lo, hi, size, sdf, layer_fn


def den_places(rock_id, ob):
    """Where the hollows of a finished den run, in Godot axes: for each tunnel its line, how wide it is
    and how far along it its doors are (-1: a blind end); for each slot, where one can lie."""
    from mathutils.bvhtree import BVHTree
    me = ob.data
    tree = BVHTree.FromPolygons([v.co for v in me.vertices], [tuple(p.vertices) for p in me.polygons])
    gd = lambda v: [round(float(v[0]), 3), round(float(v[2]), 3), round(-float(v[1]), 3)]
    out = {"tunnels": [], "beds": []}
    for line in DENS[rock_id].get("tunnels", ()):
        pts = np.array(line, float)
        way = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(pts[:, :3], axis=0), axis=1))])
        s = np.linspace(0.0, way[-1], int(way[-1] / 0.05) + 1)
        # a rounded line through the points
        q = np.stack([np.interp(s, way, pts[:, k]) for k in range(4)], axis=1)
        for _ in range(12):
            q[1:-1, :3] = 0.25 * q[:-2, :3] + 0.5 * q[1:-1, :3] + 0.25 * q[2:, :3]
        closed, free = [], []
        for i in range(len(q)):
            t = q[min(i + 1, len(q) - 1), :3] - q[max(i - 1, 0), :3]
            t /= np.linalg.norm(t)
            a = np.cross(t, [0.0, 0.0, 1.0]); a /= np.linalg.norm(a)
            b = np.cross(a, t)
            hit = []
            for k in range(16):
                w = math.cos(k * TAU / 16) * a + math.sin(k * TAU / 16) * b
                h = tree.ray_cast(Vector(q[i, :3]), Vector(w), 0.6)
                hit.append(h[3] if h[0] is not None else 9.0)
            closed.append(sum(x < 0.45 for x in hit) >= 10)
            free.append(min(hit))
        inside = [i for i, c in enumerate(closed) if c]
        first, last = inside[0], inside[-1]
        blind = "floor" in DENS[rock_id]
        d = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(q[:, :3], axis=0), axis=1))])
        log("   %s: doors at %.2f and %.2f m of %.2f, %.2f m inside, the narrowest %.3f m" % (rock_id, d[first], d[last], d[-1], d[last] - d[first], min(free[first:last + 1])))
        out["tunnels"].append({"line": [gd(p) for p in q[:, :3]], "wide": [round(float(x), 3) for x in np.minimum(free, 0.4)],
                               "doors": [round(float(d[first]), 3), -1.0 if blind else round(float(d[last]), 3)]})
    for parts, floor, xs in DENS[rock_id].get("slots", ()):
        for x in xs:
            c = min((q[0] for q in parts), key=lambda q: abs(q[0] - x))
            # from the mouth inward: as far as there is a floor and a roof
            spots = []
            for y in np.arange(c[1] - 0.55, c[1] + 0.75, 0.05):
                down = tree.ray_cast(Vector((x, y, c[2])), Vector((0.0, 0.0, -1.0)), 0.5)
                over = tree.ray_cast(Vector((x, y, c[2])), Vector((0.0, 0.0, 1.0)), 0.5)
                if down[0] is not None and over[0] is not None and down[3] + over[3] > 0.15:
                    spots.append((down[0], down[3] + over[3]))
                elif spots:
                    break
            if len(spots) >= 7:
                a, b = spots[1][0], spots[6][0]
                n = (b - a).cross(Vector((-1.0, 0.0, 0.0))).normalized()
                n = n if n.z > 0.0 else -n
                # the edge of the roof, the slope of the floor, how high and how deep the hollow is
                out["beds"].append(gd(spots[0][0]) + gd(n) + [round(min(s[1] for s in spots[:7]), 3), round(0.05 * len(spots), 3)])
        log("   %s: beds (height, depth): %s" % (rock_id, [b[6:] for b in out["beds"]]))
    if "floor" in DENS[rock_id]:
        p = DENS[rock_id]["tunnels"][0]
        for i in (1, 2, 3):
            h = tree.ray_cast(Vector(p[i][:3]), Vector((0.0, 0.0, -1.0)), 0.6)
            if h[0] is not None:
                n = h[1] if h[1].z > 0.0 else -h[1]
                out["beds"].append(gd(h[0]) + gd(n) + [round(2.0 * p[i][3], 3)])
    path = os.path.join(OUT, "dens.json")
    known = json.load(open(path)) if os.path.exists(path) else {}
    known[rock_id] = out
    with open(path, "w", newline="\n") as fh:
        json.dump(known, fh, indent=None, separators=(",", ":"), sort_keys=True)


ROCKS = {
    # id: (design, voxel size, low-poly triangles, texture size)
    "basalt_boulder_0": (lambda: design_boulder(5101, (1.45, 1.2, 1.0), facets=12), 0.03, 1500, 1024),
    "basalt_boulder_1": (lambda: design_boulder(5207, (2.0, 1.05, 0.9), lobes=[((1.0, 0.3, 0.6), (0.9, 0.8, 0.7))],
                                                facets=12, cracks=2), 0.032, 1600, 1024),
    "basalt_boulder_2": (lambda: design_boulder(5303, (1.35, 1.3, 1.15), cleft=True, facets=12), 0.03, 1700, 1024),
    "basalt_boulder_3": (lambda: design_boulder(5411, (1.15, 1.0, 1.55), facets=13, cracks=2, tall=True), 0.03, 1600, 1024),
    "lava_ledge_0": (lambda: design_layered(6101, 4.0, 3.0, 3.1, 0.62, joints=4,
                                            undercut=[((3.6, 0.6, 0.55), (2.4, 2.2, 1.0), 0.35)]), 0.045, 4200, 2048),
    "lava_ledge_1": (lambda: design_layered(6203, 5.6, 2.9, 3.8, 0.7, taper=0.2, joints=6,
                                            undercut=[((-1.0, -3.0, 0.6), (3.2, 1.6, 1.1), 0.4)],
                                            extra=[((-3.6, 1.0, 1.2), (2.2, 2.0, 1.8), 0.8)]), 0.048, 4600, 2048),
    "lava_ledge_2": (lambda: design_layered(6311, 3.4, 3.3, 4.6, 0.66, taper=0.06, lips=0.12, joints=5,
                                            undercut=[((3.1, -0.4, 0.75), (1.9, 2.4, 1.25), 0.35),
                                                      ((-2.4, 2.4, 0.7), (1.6, 1.8, 1.0), 0.35)]), 0.045, 4400, 2048),
    "lava_pinnacle_0": (lambda: design_layered(7103, 2.2, 2.0, 8.4, 0.8, taper=0.34, lips=0.07, lean=(0.06, 0.02),
                                               joints=2, blend=0.3, joint_len=(0.5, 0.9), joint_z=0.55, joint_h=1.8, shelves=[((1.9, 0.4, 5.2), (1.5, 1.2, 0.45))], facets=8),
                        0.045, 3600, 1024),
    "lava_pinnacle_1": (lambda: design_layered(7211, 2.6, 2.1, 7.2, 0.78, taper=0.3, lips=0.07, joints=3,
                                               blend=0.3, joint_len=(0.5, 0.9), joint_z=0.55, joint_h=1.8,
                                               extra=[((1.9, 1.3, 2.3), (1.6, 1.4, 3.0), 0.7)],
                                               shelves=[((-2.0, -0.6, 3.6), (1.3, 1.1, 0.4))], facets=8),
                        0.045, 3800, 1024),
    "lava_slab_0": (lambda: design_slab(8101, 3.6, 2.7, 0.95, plate=2.3), 0.04, 2200, 1024),
    "lava_slab_1": (lambda: design_slab(8209, 3.1, 3.0, 0.75, plate=1.9), 0.04, 2200, 1024),
    # a massive lava block with a wave-bored opening: thick crown, uneven buttresses
    "rock_arch_0": (lambda: design_layered(9103, 8.6, 3.3, 12.0, 1.05, taper=0.32, lips=0.08, blend=0.2, joints=4,
                                           facets=7, profile=0.24, bites=9, cap=0.8, top_var=0.45,
                                           joint_len=(0.3, 0.5),
                                           undercut=[((-0.7, 0.0, 2.0), (3.6, 7.5, 4.6), 0.6),
                                                     ((1.4, 0.0, 5.0), (2.1, 7.5, 2.0), 0.8),
                                                     ((2.7, 0.0, 0.6), (1.9, 7.5, 1.5), 0.5),
                                                     ((-6.8, 2.6, 0.9), (2.0, 1.6, 1.2), 0.4)]),
                    0.07, 8000, 2048),
    "lava_tube_0": (lambda: design_lava_tube(9311), 0.075, 12000, 2048),
    "lava_fissure_0": (lambda: design_fissure(9413), 0.085, 14000, 2048),
    "lava_wall_0": (lambda: design_layered(9521, 13.0, 3.4, 9.0, 0.95, taper=0.08, lips=0.16, joints=7, facets=8,
                                           profile=0.12, bites=10, cap=0.6, top_var=0.35,
                                           undercut=[((-7.0, -3.6, 1.4), (2.6, 2.4, 1.6), 0.5),
                                                     ((1.5, -3.8, 1.0), (3.2, 2.6, 1.3), 0.5),
                                                     ((8.5, -3.4, 2.2), (2.2, 2.2, 1.5), 0.5)],
                                           shelves=[((-3.0, -3.6, 5.6), (3.5, 1.4, 0.45)),
                                                    ((6.0, -3.5, 4.0), (2.8, 1.3, 0.4))]),
                    0.065, 9000, 2048),
    "lava_reef_0": (lambda: design_reef_ridge(9617), 0.055, 7000, 2048),
    # a long shelf undercut by the swell, sand under it: where reef sharks lie up by day
    "lava_overhang_0": (lambda: design_layered(10103, 5.2, 12.5, 5.2, 0.85, taper=0.12, lips=0.1, joints=6, facets=0, profile=0.12, bites=9,
                                               cap=0.7, top_var=0.35,
                                               undercut=[((-5.4, -7.2, 0.8), (5.0, 4.5, 1.7), 0.5), ((-5.6, 0.4, 0.7), (5.4, 4.8, 1.9), 0.5),
                                                         ((-5.4, 7.6, 0.8), (4.8, 4.2, 1.6), 0.5)]), 0.06, 7000, 2048),
    "pillow_mound_0": (lambda: design_pillow_mound(9719), 0.045, 5000, 1024),
    # mounds with somebody at home
    "lava_den_0": (lambda: design_den("lava_den_0", design_layered(4111, 1.66, 1.36, 1.22, 0.36, taper=0.16, lips=0.12, joints=2, facets=8, profile=0.13,
                                                                   bites=0, cap=0.14, top_var=0.35, joint_len=(0.3, 0.5))), 0.026, 3400, 1024),
    "lava_den_1": (lambda: design_den("lava_den_1", design_layered(4231, 1.60, 1.30, 1.02, 0.34, taper=0.30, lips=0.16, joints=1, facets=10, profile=0.12,
                                                                   bites=0, cap=0.16, top_var=0.45, joint_len=(0.3, 0.5),
                                                                   extra=[((0.95, 0.35, 0.55), (0.80, 0.80, 0.75), 0.25)])), 0.024, 3600, 1024),
    "lava_den_2": (lambda: design_den("lava_den_2", design_boulder(4307, (1.02, 0.92, 0.66), lobes=[((0.55, 0.35, 0.35), (0.62, 0.60, 0.50)), ((-0.60, 0.15, 0.25), (0.55, 0.62, 0.42))],
                                                                   facets=11, cracks=1, scoops=3)), 0.022, 2400, 1024),
    "lava_den_3": (lambda: design_den("lava_den_3", design_boulder(4409, (1.55, 1.10, 0.95), lobes=[((0.85, 0.10, 0.40), (0.95, 0.90, 0.65)), ((-0.75, -0.10, 0.60), (0.85, 0.85, 0.70))],
                                                                   facets=12, cracks=2, scoops=3)), 0.026, 3400, 1024),
    "lava_den_4": (lambda: design_den("lava_den_4", design_boulder(4523, (0.95, 0.78, 0.60), lobes=[((0.42, 0.10, 0.45), (0.62, 0.62, 0.46)), ((-0.48, -0.05, 0.34), (0.60, 0.62, 0.48))],
                                                                   facets=5, cracks=0)), 0.018, 2800, 1024),
    "rubble_0": (lambda: design_boulder(3101, (0.26, 0.2, 0.15), facets=9, cracks=0), 0.012, 140, 256),
    "rubble_1": (lambda: design_boulder(3203, (0.34, 0.18, 0.13), facets=9, cracks=0), 0.012, 140, 256),
    "rubble_2": (lambda: design_boulder(3307, (0.22, 0.21, 0.2), facets=10, cracks=0), 0.012, 140, 256),
}


def run_one(rock_id):
    design, voxel, target, res = ROCKS[rock_id]
    seed = sum(ord(ch) * (i + 1) for i, ch in enumerate(rock_id))
    if DRAFT:
        voxel *= 1.6
        res = max(256, res // 4)
    t0 = time.time()
    reset()
    dev = setup_cycles()
    lo, hi, size, sdf, layer_fn = design()
    d, origin, dims = evaluate(lo, hi, voxel, sdf)
    verts, quads = drop_fragments(*surface_nets(d, origin, voxel))
    del d
    t1 = time.time()
    high = mesh_object(rock_id + "_high", verts, quads)
    high = voxel_remesh(high, voxel, 0.5)
    masks = surface_masks(high, sdf, size, layer_fn)
    t2 = time.time()
    low = low_poly(high, rock_id, target)
    uv_unwrap(low)
    if rock_id in DENS:
        den_places(rock_id, low)
    log("%s: grid %s, sdf+nets %.1fs, remesh+masks %.1fs, high %d tris -> low %d tris, masks %.2f/%.2f/%.2f (%s)" %
        (rock_id, "x".join(str(v) for v in dims), t1 - t0, t2 - t1, tri_count(high), tri_count(low),
         masks[0], masks[1], masks[2], dev))
    os.makedirs(OUT, exist_ok=True)
    if "nobake" not in FLAGS:
        bake_maps(rock_id, high, low, res, size, seed)
    export_glb(low, rock_id)
    log("%s done in %.1fs" % (rock_id, time.time() - t0))


def preview(ids):
    """Cycles render of every exported rock with its baked maps, 3/4 view, in a
    contact sheet (in the order given, left to right, top to bottom)."""
    reset()
    dev = setup_cycles()
    scn = bpy.context.scene
    scn.view_settings.view_transform = "Standard"
    tw, th, cols = 640, 440, 4
    scn.render.resolution_x, scn.render.resolution_y = tw, th
    scn.cycles.samples = 40
    scn.cycles.use_denoising = True
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.32, 0.5, 0.66, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7
    scn.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.5
    sun.data.angle = math.radians(4.0)
    sun.rotation_euler = (math.radians(38), math.radians(12), math.radians(-35))
    scn.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=400.0)
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = srgb("#b9ac90")
    bpy.context.active_object.data.materials.append(gm)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 32.0
    scn.collection.objects.link(cam)
    scn.camera = cam
    tiles = []
    for rid in ids:
        path = os.path.join(OUT, rid + ".glb")
        if not os.path.exists(path):
            continue
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        meshes = [o for o in new if o.type == "MESH"]
        for o in meshes:
            mat = bpy.data.materials.new(rid)
            mat.use_nodes = True
            nt = mat.node_tree
            bsdf = nt.nodes["Principled BSDF"]
            ta = nt.nodes.new("ShaderNodeTexImage")
            ta.image = bpy.data.images.load(os.path.join(OUT, rid + "_albedo.png"))
            nt.links.new(ta.outputs[0], bsdf.inputs["Base Color"])
            tn = nt.nodes.new("ShaderNodeTexImage")
            tn.image = bpy.data.images.load(os.path.join(OUT, rid + "_normal.png"))
            tn.image.colorspace_settings.name = "Non-Color"
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nt.links.new(tn.outputs[0], nm.inputs["Color"])
            nt.links.new(nm.outputs[0], bsdf.inputs["Normal"])
            to = nt.nodes.new("ShaderNodeTexImage")
            to.image = bpy.data.images.load(os.path.join(OUT, rid + "_orm.png"))
            to.image.colorspace_settings.name = "Non-Color"
            sp = nt.nodes.new("ShaderNodeSeparateColor")
            nt.links.new(to.outputs[0], sp.inputs[0])
            nt.links.new(sp.outputs[1], bsdf.inputs["Roughness"])
            o.data.materials.clear()
            o.data.materials.append(mat)
        bpy.context.view_layer.update()
        pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), max(0.0, min(p.z for p in pts))))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        c = (lo + hi) * 0.5
        rad = (hi - lo).length * 0.5
        view = Vector((-0.62, -1.0, 0.62)).normalized()
        cam.location = c + view * rad * 2.25
        cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.data.clip_end = rad * 10.0 + 50.0
        tmp = os.path.join(tempfile.gettempdir(), "rock_tile_%s.png" % rid)
        scn.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(tmp)
        px = np.empty(tw * th * 4, np.float32)
        img.pixels.foreach_get(px)
        tiles.append(px.reshape(th, tw, 4))
        bpy.data.images.remove(img)
        for o in new:
            bpy.data.objects.remove(o, do_unlink=True)
        log("preview tile", len(tiles), rid)
    if not tiles:
        return
    rows = (len(tiles) + cols - 1) // cols
    gap = 4
    W, H = cols * tw + (cols - 1) * gap, rows * th + (rows - 1) * gap
    sheet = np.full((H, W, 4), 0.12, np.float32)
    sheet[:, :, 3] = 1.0
    for k, t in enumerate(tiles):
        r, cidx = k // cols, k % cols
        y0 = H - (r + 1) * th - r * gap        # Blender images are stored bottom-up
        x0 = cidx * (tw + gap)
        sheet[y0:y0 + th, x0:x0 + tw] = t
    out = bpy.data.images.new("sheet", W, H, alpha=False)
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = PREVIEW
    out.file_format = "PNG"
    out.save()
    log("preview (%s) -> %s" % (dev, PREVIEW))


if __name__ == "__main__":
    ids = ONLY or list(ROCKS.keys())
    if "previewonly" not in FLAGS:
        for rid in ids:
            run_one(rid)
    if PREVIEW:
        preview(ids)
    log("done ->", OUT)
