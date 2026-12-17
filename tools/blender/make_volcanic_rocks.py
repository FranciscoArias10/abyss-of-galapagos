"""Layered Galapagos volcanic rock formations for the seabed (Blender, headless).

    blender --background --factory-startup --python tools/blender/make_volcanic_rocks.py -- [--preview[=PNG]] [--out=DIR] [names...]

Each formation is modelled the way basalt looks on the Galapagos reefs:
stacked lava-flow layers (angular slabs whose upper layers step out over the
lower ones as ledges and overhangs), fused into one watertight mass (voxel
remesh), cut by a few flat fracture planes (crisp facets), grooved where the
layers meet, given a fine natural irregularity and decimated to a game budget
with the sharp edges kept (split normals by angle).

Writes assets/reef/<name>.glb for the eleven seabed formations used by
scripts/world_decor.gd (volcanic_boulder_0..3, reef_ledge_0..2,
reef_pinnacle_0..1, reef_slab_0..1). Vertex colours feed shaders/rock.gdshader
(use_vcol):
  R = ambient occlusion, ray traced against the rock itself and the seabed
  G = turf / moss mask (sunlit ledge tops)
  B = coralline crust mask (shoulders, mid slopes, convex edges)
No unique textures: surface detail comes from the tileable basalt maps applied
triplanar in the shader, so rocks stay crisp up close and have no UV seams.
--preview[=PNG] renders all formations side by side (default: volcanic_rocks.png
in the temp folder, outside the Godot project so it is not imported);
--out=DIR writes the GLBs there instead of assets/reef.
"""
import bpy
import bmesh
import math
import os
import sys
import tempfile
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "reef")
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = next((a.split("=", 1)[1] if "=" in a else os.path.join(tempfile.gettempdir(), "volcanic_rocks.png")
                for a in ARGV if a.startswith("--preview")), "")
ONLY = [a for a in ARGV if not a.startswith("--")]
for a in ARGV:
    if a.startswith("--out="):
        OUT = os.path.abspath(a[6:])     # write somewhere else (to compare before replacing)

TAU = math.tau


# ------------------------------------------------------------------ noise ---

def _hash(ix, iy, iz, seed):
    n = (ix * 73856093) ^ (iy * 19349663) ^ (iz * 83492791) ^ (seed * 2654435761)
    n = (n ^ (n >> 13)) * 1274126177
    n = n ^ (n >> 16)
    return (n & 0xFFFFFF).astype(np.float64) / float(0xFFFFFF)


def vnoise(p, freq, seed):
    """Smooth 3D value noise in [0, 1] for an (N, 3) array of points."""
    q = p * freq
    i = np.floor(q).astype(np.int64)
    f = q - i
    u = f * f * (3.0 - 2.0 * f)

    def h(dx, dy, dz):
        return _hash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed)

    x00 = h(0, 0, 0) * (1 - u[:, 0]) + h(1, 0, 0) * u[:, 0]
    x10 = h(0, 1, 0) * (1 - u[:, 0]) + h(1, 1, 0) * u[:, 0]
    x01 = h(0, 0, 1) * (1 - u[:, 0]) + h(1, 0, 1) * u[:, 0]
    x11 = h(0, 1, 1) * (1 - u[:, 0]) + h(1, 1, 1) * u[:, 0]
    y0 = x00 * (1 - u[:, 1]) + x10 * u[:, 1]
    y1 = x01 * (1 - u[:, 1]) + x11 * u[:, 1]
    return y0 * (1 - u[:, 2]) + y1 * u[:, 2]


def fbm(p, freq, octaves, seed, gain=0.5):
    tot, amp, norm = 0.0, 1.0, 0.0
    for o in range(octaves):
        tot = tot + vnoise(p, freq * (2.0 ** o), seed + o * 31) * amp
        norm += amp
        amp *= gain
    return tot / norm


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# ------------------------------------------------------------ modelling ---

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def add_slab(bm, rng, cx, cy, z0, z1, rx, ry, sides, rot, taper, tilt):
    """One lava-flow layer: an angular prism (irregular polygon footprint)."""
    angs = np.linspace(0.0, TAU, sides, endpoint=False) + rng.uniform(-0.22, 0.22, sides) * (TAU / sides)
    rad = rng.uniform(0.80, 1.12, sides)
    rings = []
    for z, k in ((z0, 1.0), (z1, taper)):
        ring = []
        for a, r in zip(angs, rad):
            x = math.cos(a) * rx * r * k
            y = math.sin(a) * ry * r * k * rng.uniform(0.97, 1.03)
            ring.append([x, y, z])
        rings.append(np.array(ring))
    # rotate in plan, tilt slightly (lava flows rarely cool dead level), place
    cr, sr = math.cos(rot), math.sin(rot)
    verts = []
    for ring in rings:
        xr = ring[:, 0] * cr - ring[:, 1] * sr
        yr = ring[:, 0] * sr + ring[:, 1] * cr
        zr = ring[:, 2] + xr * tilt[0] + yr * tilt[1]
        verts.append([bm.verts.new((cx + x, cy + y, z)) for x, y, z in zip(xr, yr, zr)])
    bot, top = verts
    bm.faces.new(list(reversed(bot)))
    bm.faces.new(top)
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((bot[i], bot[j], top[j], top[i]))


def build_mass(name, layers, seed):
    """layers: list of (cx, cy, z0, z1, rx, ry, sides, taper). Returns a new object."""
    rng = np.random.default_rng(seed)
    bm = bmesh.new()
    for (cx, cy, z0, z1, rx, ry, sides, taper) in layers:
        add_slab(bm, rng, cx, cy, z0, z1, rx, ry, sides, rng.uniform(0, TAU), taper,
                 (rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06)))
    me = bpy.data.meshes.new(name + "_src")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name + "_src", me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def evaluated_copy(ob, name):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    me.name = name
    new = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(new)
    bpy.data.objects.remove(ob, do_unlink=True)
    return new


def remesh(ob, voxel):
    m = ob.modifiers.new("remesh", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    m.adaptivity = 0.0
    return evaluated_copy(ob, ob.name.replace("_src", "_vox"))


def get_co(me):
    co = np.empty(len(me.vertices) * 3, dtype=np.float64)
    me.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def set_co(me, p):
    me.vertices.foreach_set("co", p.astype(np.float32).ravel())
    me.update()


def get_normals(me):
    n = np.empty(len(me.vertices) * 3, dtype=np.float64)
    me.vertices.foreach_get("normal", n)
    return n.reshape(-1, 3)


def sculpt(ob, seed, cuts, boundaries, lumps=0.06, grain=0.022, cut_hard=1.0, slope=0.3):
    """Fracture planes, layer grooves, lumps and grain on the fused mass."""
    rng = np.random.default_rng(seed + 7)
    me = ob.data
    p = get_co(me)
    centre = np.array([np.mean(p[:, 0]), np.mean(p[:, 1]), 0.0])
    # 1. fracture planes: flat facets with crisp edges (mostly steep joints,
    #    a few sloping breaks on the shoulders)
    for k in range(cuts):
        a = rng.uniform(0, TAU)
        nz = rng.uniform(-0.05, 0.12) if rng.random() >= slope else rng.uniform(0.3, 0.55)
        n = np.array([math.cos(a), math.sin(a), nz])
        n /= np.linalg.norm(n)
        proj = (p - centre) @ n
        d = np.percentile(proj, rng.uniform(86.0, 95.0))
        excess = np.maximum(0.0, proj - d)
        p -= (excess * cut_hard)[:, None] * n[None, :]
    set_co(me, p)
    nrm = get_normals(me)
    # 2. grooves where the lava layers meet (side faces only)
    side = np.clip(1.0 - np.abs(nrm[:, 2]) * 1.4, 0.0, 1.0)
    groove = np.zeros(len(p))
    wob = (fbm(p, 0.7, 2, seed + 11) - 0.5) * 0.12
    for zb in boundaries:
        groove += np.exp(-((p[:, 2] + wob - zb) / 0.07) ** 2)
    p -= nrm * (groove * 0.07 * side)[:, None]
    # 3. lumps (organic irregularity) and grain (fine natural roughness)
    lump = fbm(p, 0.55, 3, seed + 23) - 0.5
    fine = fbm(p, 3.2, 3, seed + 41) - 0.5
    p += nrm * (lump * lumps * 2.0 + fine * grain * 2.0)[:, None]
    set_co(me, p)


def decimate(ob, target_tris):
    me = ob.data
    me.calc_loop_triangles()
    tris = len(me.loop_triangles)
    if tris > target_tris:
        m = ob.modifiers.new("dec", "DECIMATE")
        m.decimate_type = "COLLAPSE"
        m.ratio = target_tris / float(tris)
        m.use_collapse_triangulate = True
        ob = evaluated_copy(ob, ob.name.replace("_vox", ""))
    return ob


def bury(ob, depth):
    """Puts the lowest point `depth` below the seabed (z = 0) and flares the foot."""
    me = ob.data
    p = get_co(me)
    p[:, 2] -= p[:, 2].min() + depth
    set_co(me, p)


def vertex_colours(ob, seed):
    """R: ray-traced AO (rock + seabed plane), G: turf on sunlit ledges, B: coralline."""
    me = ob.data
    me.calc_loop_triangles()
    p = get_co(me)
    nrm = get_normals(me)
    bvh = BVHTree.FromPolygons([tuple(v) for v in p], [tuple(pl.vertices) for pl in me.polygons])
    rng = np.random.default_rng(seed + 99)
    # cosine-weighted hemisphere directions in a local frame
    n_rays = 28
    u1 = rng.random(n_rays)
    u2 = rng.random(n_rays)
    r = np.sqrt(u1)
    th = TAU * u2
    local = np.stack([r * np.cos(th), r * np.sin(th), np.sqrt(1.0 - u1)], axis=1)
    max_d = 2.6
    ao = np.zeros(len(p))
    for vi in range(len(p)):
        n = Vector(nrm[vi])
        t = n.orthogonal().normalized()
        b = n.cross(t)
        o = Vector(p[vi]) + n * 0.02
        hit = 0.0
        for lx, ly, lz in local:
            d = t * lx + b * ly + n * lz
            occl = False
            if d.z < -1e-4 and o.z > 0.0 and (o.z / -d.z) < max_d:
                occl = True          # the seabed
            else:
                loc, _, _, dist = bvh.ray_cast(o, d, max_d)
                occl = loc is not None
            if occl:
                hit += 1.0
        ao[vi] = 1.0 - hit / n_rays
    # local convexity (+ ridge / - crevice) from the one-ring
    conv = np.zeros(len(p))
    cnt = np.zeros(len(p))
    ev = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", ev)
    ev = ev.reshape(-1, 2)
    for a, b in ((0, 1), (1, 0)):
        dvec = p[ev[:, a]] - p[ev[:, b]]
        np.add.at(conv, ev[:, a], np.einsum("ij,ij->i", dvec, nrm[ev[:, a]]))
        np.add.at(cnt, ev[:, a], 1.0)
    conv = conv / np.maximum(cnt, 1.0)
    conv = np.clip(conv / 0.05, -1.0, 1.0)
    up = nrm[:, 2]
    h = (p[:, 2] - p[:, 2].min()) / max(np.ptp(p[:, 2]), 0.5)
    patch = fbm(p, 0.45, 3, seed + 5)
    turf = smoothstep(0.55, 0.88, up) * smoothstep(0.35, 0.75, ao) * smoothstep(0.38, 0.62, patch) \
        * (0.55 + 0.45 * h)
    band = np.clip(1.0 - np.abs(up - 0.35) * 1.8, 0.0, 1.0)
    cor = np.clip(band * smoothstep(0.42, 0.68, fbm(p + 13.0, 0.6, 3, seed + 9)) + np.maximum(conv, 0.0) * 0.5, 0.0, 1.0)
    cor *= smoothstep(0.25, 0.6, ao)
    attr = me.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="POINT")
    cols = np.stack([np.clip(ao, 0.0, 1.0), turf, cor, np.ones(len(p))], axis=1)
    attr.data.foreach_set("color", cols.astype(np.float32).ravel())
    me.color_attributes.active_color = attr
    return float(ao.mean())


def box_uvs(ob):
    """Box-projected UVs (the shader is triplanar; UVs only complete the vertex format)."""
    me = ob.data
    uv = me.uv_layers.new(name="UVMap")
    p = get_co(me)
    loops_v = np.empty(len(me.loops), dtype=np.int64)
    me.loops.foreach_get("vertex_index", loops_v)
    pn = np.empty(len(me.polygons) * 3)
    me.polygons.foreach_get("normal", pn)
    pn = np.abs(pn.reshape(-1, 3))
    loop_poly = np.empty(len(me.loops), dtype=np.int64)
    for pl in me.polygons:
        loop_poly[pl.loop_start:pl.loop_start + pl.loop_total] = pl.index
    n = pn[loop_poly]
    c = p[loops_v]
    uvs = np.where((n[:, 2] >= n[:, 0]) & (n[:, 2] >= n[:, 1]), 1, np.where(n[:, 0] >= n[:, 1], 0, 2))
    out = np.zeros((len(me.loops), 2))
    out[uvs == 1] = c[uvs == 1][:, [0, 1]]
    out[uvs == 0] = c[uvs == 0][:, [1, 2]]
    out[uvs == 2] = c[uvs == 2][:, [0, 2]]
    uv.data.foreach_set("uv", (out * 0.35).astype(np.float32).ravel())


def finish_and_export(ob, name, seed, sharp_deg=34.0):
    me = ob.data
    me.shade_smooth()
    if hasattr(me, "set_sharp_from_angle"):
        me.set_sharp_from_angle(angle=math.radians(sharp_deg))
    ao_mean = vertex_colours(ob, seed)
    box_uvs(ob)
    mat = bpy.data.materials.new(name)
    me.materials.append(mat)
    for o in bpy.context.scene.objects:
        o.select_set(o == ob)
    bpy.context.view_layer.objects.active = ob
    ob.name = name
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    kw = dict(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True,
              export_yup=True, export_normals=True, export_texcoords=True, export_materials="PLACEHOLDER")
    if "export_vertex_color" in props:
        kw["export_vertex_color"] = "ACTIVE"
    if "export_tangents" in props:
        kw["export_tangents"] = False
    bpy.ops.export_scene.gltf(**kw)
    me.calc_loop_triangles()
    print("  %s: %d tris, ao %.2f" % (name, len(me.loop_triangles), ao_mean))


# -------------------------------------------------------------- formations ---

def strata(rng, n, base_r, height, cx=0.0, cy=0.0, shrink=0.18, step_out=0.35, sides=(7, 10), first_z=-0.9):
    """A stack of n lava layers (base radius base_r = (rx, ry), total height).
    Upper layers usually shrink but now and then step out: ledges and overhangs."""
    layers = []
    boundaries = []
    z = first_z
    th_total = height - first_z
    ths = rng.uniform(0.7, 1.3, n)
    ths = ths / ths.sum() * th_total
    ox, oy = cx, cy
    for i in range(n):
        f = i / max(n - 1, 1)
        k = (1.0 - shrink * f * rng.uniform(0.7, 1.4))
        if i > 0 and rng.random() < 0.35:
            k *= 1.0 + rng.uniform(0.04, 0.12)     # this layer juts out: an overhang
        rx, ry = base_r[0] * k, base_r[1] * k
        ox += rng.uniform(-1, 1) * step_out * base_r[0] * 0.25
        oy += rng.uniform(-1, 1) * step_out * base_r[1] * 0.25
        z1 = z + ths[i]
        layers.append((ox, oy, z, z1 + 0.04, rx, ry, int(rng.integers(sides[0], sides[1] + 1)), rng.uniform(0.86, 0.98)))
        if i > 0:
            boundaries.append(z)
        z = z1
    return layers, boundaries


def make(name, seed, blocks, cuts, target, voxel=0.075, lumps=0.06, bury_depth=0.6, slope=0.22):
    """blocks: list of (n_layers, (rx, ry), height, cx, cy, shrink)."""
    if ONLY and name not in ONLY:
        return
    reset()
    rng = np.random.default_rng(seed)
    layers, bounds = [], []
    for (n, r, hgt, cx, cy, shrink) in blocks:
        l, b = strata(rng, n, r, hgt, cx, cy, shrink)
        layers += l
        bounds += b
    ob = build_mass(name, layers, seed)
    ob = remesh(ob, voxel)
    sculpt(ob, seed, cuts, bounds, lumps=lumps, slope=slope)
    ob = decimate(ob, target)
    bury(ob, bury_depth)
    finish_and_export(ob, name, seed)


def build_all():
    # boulders: a few thick layers, blocky joints (about 4-6 m across)
    make("volcanic_boulder_0", 1101, [(3, (2.4, 2.0), 2.6, 0, 0, 0.30)], cuts=7, target=2200)
    make("volcanic_boulder_1", 1203, [(3, (2.7, 2.2), 2.4, 0, 0, 0.28), (2, (1.5, 1.3), 1.7, 2.1, 0.9, 0.25)], cuts=8, target=2600)
    make("volcanic_boulder_2", 1307, [(4, (2.3, 2.2), 3.0, 0, 0, 0.32), (2, (1.6, 1.4), 1.9, -1.8, 0.6, 0.2)], cuts=8, target=2600)
    make("volcanic_boulder_3", 1409, [(3, (3.0, 2.4), 2.0, 0, 0, 0.25), (2, (1.5, 1.3), 1.4, 2.3, -1.1, 0.2)], cuts=7, target=2400)
    # ledges: long stepped outcrops with overhanging shelves (10-14 m)
    make("reef_ledge_0", 2101, [(5, (4.6, 3.0), 3.6, 0, 0, 0.34), (3, (2.6, 2.2), 2.4, 3.6, 1.1, 0.3),
                                (3, (2.4, 2.0), 2.0, -3.4, -0.9, 0.3)], cuts=10, target=4200, voxel=0.09)
    make("reef_ledge_1", 2207, [(5, (5.0, 3.0), 4.0, 0, 0, 0.36), (4, (2.8, 2.3), 2.8, -3.8, 1.0, 0.3)],
         cuts=10, target=4000, voxel=0.09)
    make("reef_ledge_2", 2311, [(6, (4.2, 3.6), 4.4, 0, 0, 0.38), (3, (2.7, 2.3), 2.6, 3.2, -1.7, 0.3),
                                (3, (2.6, 2.2), 2.2, -2.9, 1.9, 0.3)], cuts=10, target=4400, voxel=0.09)
    # pinnacles: tall stacks of layers (bommies), about 7.3 m high (world_decor keeps them submerged)
    make("reef_pinnacle_0", 3100, [(7, (2.7, 2.4), 6.9, 0, 0, 0.28), (3, (1.6, 1.4), 2.4, 2.4, 0.4, 0.3),
                                   (2, (1.4, 1.2), 1.6, -1.8, -1.6, 0.3)], cuts=11, target=4200, voxel=0.08, slope=0.1)
    make("reef_pinnacle_1", 3213, [(7, (2.9, 2.5), 7.1, 0, 0, 0.3), (3, (1.7, 1.5), 2.8, -2.4, 1.0, 0.3),
                                   (2, (1.3, 1.2), 1.5, 2.0, 1.7, 0.3)], cuts=11, target=4400, voxel=0.08, slope=0.1)
    # slabs: low broad pavements, two or three thin flows (about 10 m)
    make("reef_slab_0", 4100, [(2, (4.8, 4.0), 1.1, 0, 0, 0.15), (2, (2.2, 1.9), 1.5, 2.8, 1.4, 0.2)],
         cuts=8, target=3000, voxel=0.08, lumps=0.05, bury_depth=0.5)
    make("reef_slab_1", 4197, [(3, (5.0, 4.2), 1.4, 0, 0, 0.18), (2, (2.0, 1.8), 1.7, -2.9, -1.2, 0.2)],
         cuts=8, target=3200, voxel=0.08, lumps=0.05, bury_depth=0.5)


def preview():
    """Workbench render of all formations side by side."""
    reset()
    x = 0.0
    names = ["volcanic_boulder_0", "volcanic_boulder_1", "volcanic_boulder_2", "volcanic_boulder_3",
             "reef_ledge_0", "reef_ledge_1", "reef_ledge_2", "reef_pinnacle_0", "reef_pinnacle_1",
             "reef_slab_0", "reef_slab_1"]
    for nm in names:
        if not os.path.exists(os.path.join(OUT, nm + ".glb")):
            continue
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, nm + ".glb"))
        for o in bpy.data.objects:
            if o not in before and o.type == "MESH":
                bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
                o.location.x += x - min(v.x for v in bb)
                x += max(v.x for v in bb) - min(v.x for v in bb) + 1.0
    bpy.context.view_layer.update()
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_WORKBENCH"
    sh = scn.display.shading
    sh.light = "STUDIO"
    sh.color_type = "VERTEX"
    sh.show_cavity = True
    sh.cavity_type = "BOTH"
    sh.show_shadows = True
    scn.render.resolution_x, scn.render.resolution_y = 2400, 520
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scn.collection.objects.link(cam)
    scn.camera = cam
    cam.data.type = "ORTHO"
    allb = [o.matrix_world @ Vector(c) for o in scn.objects if o.type == "MESH" for c in o.bound_box]
    cx = (min(v.x for v in allb) + max(v.x for v in allb)) / 2
    cam.data.ortho_scale = (max(v.x for v in allb) - min(v.x for v in allb)) * 1.04
    cam.location = (cx, -60, 18)
    cam.rotation_euler = (math.radians(74), 0, 0)
    scn.render.filepath = PREVIEW
    bpy.ops.render.render(write_still=True)
    print("[make_volcanic_rocks] preview ->", PREVIEW)


if __name__ == "__main__":
    print("[make_volcanic_rocks] modelling layered basalt formations...")
    build_all()
    if PREVIEW:
        preview()
    print("[make_volcanic_rocks] done ->", OUT)
