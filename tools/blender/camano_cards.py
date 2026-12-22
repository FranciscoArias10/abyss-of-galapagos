"""Models put together from cards cut out of the sheet of algae (make_camano.py) and from solid
wood: the surface gathered as arrays, the clumps of the carpet, and the way out to a .glb.

Vertex data: UV the sheet or the bark; UV2.x how far the sway moves it (0 the root, 1 a tip);
colour r how much light its neighbours leave it, g how much silt lies on it (the wood)."""
import math
import os

import bpy
import numpy as np

from camano_algae import GOLDEN, unit

CELLS = 4
# what is in each square of the sheet, from the lower left one: (column, row); *_top as seen
# from above, the strip two squares long
SQUARES = {
    "grape": [(0, 3), (1, 3), (2, 3)], "grape_top": [(3, 3)],
    "moss": [(0, 2), (1, 2)], "moss_top": [(2, 2), (3, 2)],
    "rust": [(0, 1), (1, 1)], "rust_top": [(2, 1)], "twig": [(3, 1)],
    "fluff": [(0, 0)], "fluff_top": [(1, 0)], "strip": [(2, 0)],
}


class Cut:
    """One surface: grids of points with all that belongs to them."""

    def __init__(self):
        self.co, self.no, self.uv, self.u2, self.c, self.tri, self.n = [], [], [], [], [], [], 0

    def grid(self, p, n, uv, flex=0.0, shade=1.0, silt=0.0, wrap=False):
        """p and n (rows, columns, 3), uv (rows, columns, 2)."""
        rows, cols = p.shape[:2]
        one = np.ones((rows, cols))
        self.co.append(p.reshape(-1, 3))
        self.no.append(unit(n).reshape(-1, 3))
        self.uv.append(uv.reshape(-1, 2))
        self.u2.append(np.stack([one * flex, one * 0.0], axis=2).reshape(-1, 2))
        self.c.append(np.stack([one * shade, one * silt, one * 0.0], axis=2).reshape(-1, 3))
        i = np.arange(rows * cols).reshape(rows, cols) + self.n
        a, b, c, d = i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]
        self.tri.append(np.concatenate([np.stack([a, b, c], 2).reshape(-1, 3), np.stack([a, c, d], 2).reshape(-1, 3)]))
        self.n += rows * cols

    def side(self, square, foot, up, across, wide, high, normal, bow=0.0, rows=3, shade=(0.16, 1.0), top=1.0, flex=1.0):
        """A sprig seen from the side: foot in the ground, up along up, bowed over toward bow."""
        cx, cz = square
        t = np.linspace(0.0, 1.0, rows)
        x = np.array([-0.5, 0.5])
        up, across = np.asarray(up, float), np.asarray(across, float)
        out = np.cross(across, up)
        mid = np.asarray(foot, float) + up * (t * high)[:, None] + out * (bow * high * t * t)[:, None]
        p = mid[:, None] + across * (x * wide)[None, :, None]
        uv = np.stack(np.broadcast_arrays((cx + 0.5 + x[None] * 0.985) / CELLS, (cz + 0.006 + 0.985 * top * t[:, None]) / CELLS), axis=2)
        n = np.broadcast_to(np.asarray(normal, float), p.shape) if np.ndim(normal) < 2 else normal
        self.grid(p, n, uv, (flex * t ** 1.2)[:, None], (shade[0] + (shade[1] - shade[0]) * t)[:, None])

    def top(self, square, mid, up, size, spin=0.0, dome=0.28, cells=2, shade=(1.0, 0.72), flex=0.6):
        """A cushion seen from above, lying across up like a lid that droops at its rim."""
        cx, cz = square
        up = unit(np.asarray(up, float))
        a = unit(np.cross(up, np.array([math.sin(spin), -math.cos(spin), 0.13])))
        b = np.cross(up, a)
        x = np.linspace(-1.0, 1.0, cells + 1)
        gx, gy = np.meshgrid(x, x)
        r2 = np.minimum(gx * gx + gy * gy, 1.5)
        p = np.asarray(mid, float) + (a * gx[..., None] + b * gy[..., None]) * size * 0.5 - up * (r2 * dome * size * 0.5)[..., None]
        n = up + (a * gx[..., None] + b * gy[..., None]) * 0.62
        uv = np.stack([(cx + 0.5 + gx * 0.49) / CELLS, (cz + 0.5 + gy * 0.49) / CELLS], axis=2)
        self.grid(p, n, uv, flex, shade[0] + (shade[1] - shade[0]) * np.minimum(r2, 1.0))

    def arrays(self):
        return [np.concatenate(a) for a in (self.co, self.no, self.uv, self.u2, self.c, self.tri)]


def clump(kind, rng, r, h, far=False):
    """A cushion of the carpet, r wide from its middle and h high: sprigs round it, leaning out
    more toward the rim, under one or a few lids of the same alga seen from above."""
    cut = Cut()
    side = SQUARES[kind]
    lid = SQUARES.get(kind + "_top")
    n = {"moss": 13, "grape": 13, "rust": 12, "fluff": 10, "twig": 5}[kind] if not far else 3
    wide = {"moss": 1.35, "grape": 1.05, "rust": 1.4, "fluff": 1.55, "twig": 1.05}[kind]
    ph = rng.uniform(0.0, math.tau)
    for i in range(n):
        f = math.sqrt((i + 0.5) / n)
        az = i * GOLDEN + ph
        out = np.array([math.cos(az), math.sin(az), 0.0])
        lean = (0.10 + 0.66 * f) * rng.uniform(0.6, 1.25) if not far else 0.12
        up = out * math.sin(lean) + np.array([0.0, 0.0, math.cos(lean)])
        # far away a few broad sprigs that cross in the middle, near ones each on its own foot
        at = out * r * (0.62 * f if not far else 0.0) + np.array([0.0, 0.0, -0.02 - 0.03 * f])
        turn = az + math.pi / 2 + rng.uniform(-0.8, 0.8) if not far else i * math.pi / 3 + ph
        across = np.array([math.cos(turn), math.sin(turn), 0.0])
        across = unit(across - up * across.dot(up))
        high = h * (1.12 - 0.34 * f) * rng.uniform(0.85, 1.15) if not far else h
        w = high * wide * rng.uniform(0.9, 1.15) if not far else 1.9 * r
        cut.side(side[int(rng.integers(len(side)))], at, up, across * (1.0 if rng.uniform() < 0.5 else -1.0), w, high + 0.03,
                 out * 0.75 * f + np.array([0.0, 0.0, 1.0]), rng.uniform(-0.05, 0.22) if not far else 0.0, 3 if not far else 2)
    if lid:
        z = np.array([0.0, 0.0, 1.0])
        # near, the lid lies low between the sprigs, their dark inside seen from above
        k = 0.30 if not far else 0.55
        cut.top(lid[int(rng.integers(len(lid)))], z * h * k, z, 2.0 * r, rng.uniform(0.0, math.tau), 0.34, 2, (0.42, 0.26) if not far else (0.80, 0.40))
        for i in range(0 if far else 3):
            az = ph + i * math.tau / 3 + rng.uniform(-0.3, 0.3)
            out = np.array([math.cos(az), math.sin(az), 0.0])
            cut.top(lid[int(rng.integers(len(lid)))], out * r * rng.uniform(0.30, 0.62) + z * h * rng.uniform(0.45, 0.80), z + out * rng.uniform(0.7, 1.3),
                    r * rng.uniform(0.70, 0.95), rng.uniform(0.0, math.tau), 0.42, 2, (0.90, 0.45))
    return cut


def export(out_dir, name, parts):
    """Writes parts, [(material name, Cut)], as one model with a surface for each."""
    arr = [c.arrays() for _, c in parts]
    base = np.cumsum([0] + [len(a[0]) for a in arr])
    co, no, uv, u2, col = (np.concatenate([a[i] for a in arr]) for i in range(5))
    tri = np.concatenate([a[5] + b for a, b in zip(arr, base)])
    own = np.concatenate([np.full(len(a[5]), i) for i, a in enumerate(arr)])
    p, q, r = co[tri[:, 0]], co[tri[:, 1]], co[tri[:, 2]]
    ok = np.linalg.norm(np.cross(q - p, r - p), axis=1) > 1e-10
    tri, own = tri[ok], own[ok]
    me = bpy.data.meshes.new(name)
    me.from_pydata(co.tolist(), [], tri.tolist())
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    for m, _ in parts:
        me.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
    me.polygons.foreach_set("material_index", own.astype(np.int32))
    loops = np.empty(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", loops)
    for layer, data in (("UVMap", uv), ("Motion", u2)):
        me.uv_layers.new(name=layer).data.foreach_set("uv", data[loops].astype(np.float32).ravel())
    me.uv_layers.active = me.uv_layers["UVMap"]
    me.uv_layers["UVMap"].active_render = True
    at = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    at.data.foreach_set("color", np.concatenate([col, np.ones((len(col), 1))], axis=1).astype(np.float32).ravel())
    me.color_attributes.active_color = at
    me.normals_split_custom_set_from_vertices(no.tolist())
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True,
                              export_normals=True, export_tangents=True, export_texcoords=True, export_materials="PLACEHOLDER",
                              export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True, export_animations=False)
    size = co.max(axis=0) - co.min(axis=0)
    print("  %s: %s triangles, %.2f x %.2f x %.2f m" % (name, " + ".join(str(int((own == i).sum())) for i in range(len(parts))), size[0], size[2], size[1]))
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(me, do_unlink=True)
