"""Minerals of the harvestable outcrops (Blender headless).

    blender --background --factory-startup --python tools/blender/make_ores.py [-- quartz copper titanium]

Writes assets/ores/<kind>_<v>.glb, v = 0..2: only the crystals, rooted by ray
casts in the loose stone they grow on, which is rubble_<v> of the volcanic set
at HOST_SCALE, flattened and sunk in the sand (AssetFactory.ORE_HOST and its
neighbours: keep both tables alike). Flat crystal
faces, colours in the vertices, vertex alpha = how metallic the face is; drawn
by shaders/ore.gdshader.

  quartz    a druse of six-sided prisms ended in points, milky at the root
  copper    chalcopyrite: brassy tetrahedra, some with a peacock tarnish, on a
            crust of malachite (green, botryoidal) as sulphides weather to
  titanium  ilmenite: rosettes of thin steel-grey six-sided plates
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "ores")
HOST_SCALE = {"quartz": 2.1, "copper": 2.3, "titanium": 2.4}
HOST_FLAT, HOST_SINK = 0.52, 0.12      # the stone lies low: its height is cut to this, and it is sunk this far (m)
UP = Vector((0.0, 0.0, 1.0))


def frame(axis):
    axis = axis.normalized()
    u = axis.cross(UP if abs(axis.z) < 0.92 else Vector((1.0, 0.0, 0.0))).normalized()
    return u, axis.cross(u).normalized()


class Druse:
    """The crystals of one outcrop: every solid is a closed piece of its own."""

    def __init__(self, kind, v):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.name, self.rng = f"{kind}_{v}", np.random.default_rng(41000 + 97 * v + 7 * len(kind))
        bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "reef", "rocks", f"rubble_{v}.glb"))
        rock = next(o for o in bpy.data.objects if o.type == "MESH")
        s = HOST_SCALE[kind]
        verts = [(rock.matrix_world @ p.co) * s for p in rock.data.vertices]
        verts = [Vector((p.x, p.y, p.z * HOST_FLAT - HOST_SINK)) for p in verts]
        self.bvh = BVHTree.FromPolygons(verts, [list(f.vertices) for f in rock.data.polygons])
        lo = [min(p[k] for p in verts) for k in range(3)]
        hi = [max(p[k] for p in verts) for k in range(3)]
        self.mid = Vector(((lo[0] + hi[0]) * 0.5, (lo[1] + hi[1]) * 0.5, 0.0))
        self.half = Vector(((hi[0] - lo[0]) * 0.5, (hi[1] - lo[1]) * 0.5, 0.0))
        bpy.data.objects.remove(rock, do_unlink=True)
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.col = self.bm.loops.layers.color.new("Col")

    def root(self, x, y):
        """Where a plumb line meets the stone, x and y in half widths from its middle:
        (point, normal), or None beside it."""
        p, n, _i, _t = self.bvh.ray_cast(Vector((self.mid.x + x * self.half.x, self.mid.y + y * self.half.y, 3.0)), -UP)
        if p is None or p.z < 0.03:
            return None
        return p, (n if n.z > 0.0 else -n)

    def about(self, at, reach):
        """A random root within `reach` half widths of the spot `at`."""
        for _try in range(40):
            a, r = self.rng.uniform(0.0, math.tau), reach * math.sqrt(self.rng.uniform(0.0, 1.0))
            hit = self.root(at[0] + r * math.cos(a), at[1] + r * math.sin(a))
            if hit:
                return hit
        return self.root(0.0, 0.0)

    def spot(self, reach):
        a, r = self.rng.uniform(0.0, math.tau), self.rng.uniform(0.0, reach)
        return r * math.cos(a), r * math.sin(a)

    def face(self, vs, smooth=False):
        """vs: [(bm vertex, uv, rgba)]."""
        try:
            f = self.bm.faces.new([v[0] for v in vs])
        except ValueError:
            return
        f.smooth = smooth
        for loop, v in zip(f.loops, vs):
            loop[self.uv].uv = v[1]
            loop[self.col] = v[2]

    def prism(self, at, axis, length, r, root_c, tip_c, point=1.2, sunk=0.25):
        """A six-sided prism ended in a six-faced point: the faces keep the angles of
        the crystal, their distances to its axis differ. UV: x = face, y = metres along."""
        rng = self.rng
        a, b = frame(axis)
        th = rng.uniform(0.0, math.tau)
        dist = [r * rng.uniform(0.78, 1.12) for _ in range(6)]
        ring = []
        for k in range(6):
            t0, t1, d0, d1 = th + k * math.pi / 3, th + (k + 1) * math.pi / 3, dist[k], dist[(k + 1) % 6]
            det = math.sin(t1 - t0)
            ring.append(((d0 * math.sin(t1) - d1 * math.sin(t0)) / det, (d1 * math.cos(t0) - d0 * math.cos(t1)) / det))
        tip_h = r * point
        body = max(length - tip_h, length * 0.4)

        def row(h, k_r, c):
            return [(self.bm.verts.new(at + axis * h + (a * x + b * y) * k_r), h, c) for x, y in ring]

        rows = [row(-length * sunk, 1.04, root_c), row(body * 0.45, 0.99, tuple(root_c[q] * 0.45 + tip_c[q] * 0.55 for q in range(4))), row(body, 0.94, tip_c)]
        apex = (self.bm.verts.new(at + axis * length + (a * rng.uniform(-0.3, 0.3) + b * rng.uniform(-0.3, 0.3)) * r), length, tip_c)
        for lo, hi in zip(rows, rows[1:]):
            for k in range(6):
                q = (k + 1) % 6
                self.face([(lo[k][0], (k, lo[k][1]), lo[k][2]), (lo[q][0], (k, lo[q][1]), lo[q][2]),
                           (hi[q][0], (k, hi[q][1]), hi[q][2]), (hi[k][0], (k, hi[k][1]), hi[k][2])])
        for k in range(6):
            q = (k + 1) % 6
            self.face([(rows[-1][k][0], (k + 6, 0.0), tip_c), (rows[-1][q][0], (k + 6, 0.0), tip_c), (apex[0], (k + 6, 0.0), tip_c)])

    def plate(self, at, nrm, r, t, c, edge_c):
        """A thin six-sided tablet with bevelled edges."""
        rng = self.rng
        a, b = frame(nrm)
        th = rng.uniform(0.0, math.tau)
        rr = [r * rng.uniform(0.86, 1.10) for _ in range(6)]

        def row(k_r, h, cc):
            return [(self.bm.verts.new(at + (a * math.cos(th + k * math.pi / 3) + b * math.sin(th + k * math.pi / 3)) * (rr[k] * k_r) + nrm * h), (0.0, 0.0), cc) for k in range(6)]

        top, mid, bot = row(0.86, t * 0.5, c), row(1.0, 0.0, edge_c), row(0.86, -t * 0.5, c)
        self.face(top)
        self.face(bot[::-1])
        for lo, hi in ((mid, top), (bot, mid)):
            for k in range(6):
                q = (k + 1) % 6
                self.face([lo[k], lo[q], hi[q], hi[k]])

    def tetra(self, at, axis, r, c):
        """A sphenoid (a tetrahedron, its corners cut): the habit of chalcopyrite."""
        rng = self.rng
        a, b = frame(axis)
        th = rng.uniform(0.0, math.tau)
        tips = [axis * r] + [(a * math.cos(th + k * math.tau / 3) + b * math.sin(th + k * math.tau / 3)) * (r * 0.94) - axis * (r * 0.33) for k in range(3)]
        cut = 0.17
        vs = {(i, j): self.bm.verts.new(at + tips[i].lerp(tips[j], cut * rng.uniform(0.7, 1.3))) for i in range(4) for j in range(4) if i != j}

        def shade():
            k = rng.uniform(0.82, 1.12)
            return (min(1.0, c[0] * k), min(1.0, c[1] * k), min(1.0, c[2] * k), c[3])

        for i in range(4):
            o = [j for j in range(4) if j != i]
            s = shade()
            self.face([(vs[(i, j)], (0.0, 0.0), s) for j in o])
            s = shade()
            loop = [(o[0], o[1]), (o[1], o[0]), (o[1], o[2]), (o[2], o[1]), (o[2], o[0]), (o[0], o[2])]
            self.face([(vs[q], (0.0, 0.0), s) for q in loop])

    def dome(self, at, nrm, r, c, c_low, sides=7, flat=0.85):
        """One knob of a botryoidal crust (flat: its height over its radius)."""
        a, b = frame(nrm)
        rows = []
        for el, dark in ((-0.25, 1.0), (0.45, 0.35), (1.0, 0.0)):
            cc = tuple(c[q] + (c_low[q] - c[q]) * dark for q in range(4))
            rows.append([(self.bm.verts.new(at + (a * math.cos(math.tau * k / sides) + b * math.sin(math.tau * k / sides)) * (r * math.cos(el)) + nrm * (r * math.sin(el) * flat)),
                          (0.0, 0.0), cc) for k in range(sides)])
        top = (self.bm.verts.new(at + nrm * (r * flat)), (0.0, 0.0), c)
        for lo, hi in zip(rows, rows[1:]):
            for k in range(sides):
                q = (k + 1) % sides
                self.face([lo[k], lo[q], hi[q], hi[k]], True)
        for k in range(sides):
            self.face([rows[-1][k], rows[-1][(k + 1) % sides], top], True)

    def export(self):
        me = bpy.data.meshes.new(self.name)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        self.bm.to_mesh(me)
        self.bm.free()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        mat = bpy.data.materials.new(self.name)
        mat.use_nodes = True
        me.materials.append(mat)
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        os.makedirs(OUT, exist_ok=True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, self.name + ".glb"), export_format="GLB", use_selection=True, export_yup=True,
                                  export_normals=True, export_texcoords=True, export_attributes=True, export_materials="PLACEHOLDER", export_vertex_color="ACTIVE")
        me.calc_loop_triangles()
        print(f"  exported {self.name}.glb ({len(me.loop_triangles)} triangles)")


def build_quartz(v):
    d = Druse("quartz", v)
    rng = d.rng
    milk, clear, rust = (0.80, 0.80, 0.76, 0.0), (0.80, 0.93, 0.97, 0.0), (0.66, 0.52, 0.36, 0.0)
    heart = d.spot(0.15)
    for k in range(26):
        big, mid = k < 3, 3 <= k < 11
        p, n = d.about(heart, 0.16 if big else (0.38 if mid else 0.72))
        out = Vector((p.x - d.mid.x - heart[0] * d.half.x, p.y - d.mid.y - heart[1] * d.half.y, 0.0)) * (2.0 if big else 2.6)
        axis = (UP + n * 0.5 + out + Vector(rng.uniform(-0.2, 0.2, 3))).normalized()     # they lean away from the heart
        length = rng.uniform(0.36, 0.50) if big else (rng.uniform(0.19, 0.31) if mid else rng.uniform(0.07, 0.16))
        r = length * (rng.uniform(0.13, 0.17) if big else rng.uniform(0.15, 0.22))
        d.prism(p, axis, length, r, rust if rng.random() < 0.3 else milk, clear, point=rng.uniform(1.1, 1.7))
    d.export()


def build_copper(v):
    d = Druse("copper", v)
    rng = d.rng
    green, pale, low = (0.10, 0.37, 0.27), (0.24, 0.56, 0.42), (0.03, 0.15, 0.12)
    for _patch in range(5):                              # the crust: broad low cushions set with knobs
        at = d.spot(0.62)
        for k in range(12):
            cushion = k < 3
            p, n = d.about(at, 0.14 if cushion else 0.26)
            r = rng.uniform(0.060, 0.100) if cushion else rng.uniform(0.016, 0.038)
            t = 0.15 if cushion else rng.uniform(0.0, 0.9)
            tone = rng.uniform(0.8, 1.15)
            cc = tuple(min(1.0, (green[i] + (pale[i] - green[i]) * t) * tone) for i in range(3)) + (0.0,)
            d.dome(p + n * (0.0 if cushion else 0.018), n, r, cc, low + (0.0,), 8 if cushion else 6, 0.40 if cushion else 0.8)
    brass, bronze = (0.80, 0.62, 0.30, 1.0), (0.58, 0.40, 0.24, 1.0)
    tarnish = [(0.46, 0.34, 0.46, 1.0), (0.34, 0.42, 0.52, 1.0), (0.56, 0.36, 0.34, 1.0)]
    for _group in range(4):
        at = d.spot(0.60)
        for k in range(9):
            p, n = d.about(at, 0.10 if k < 3 else 0.24)
            r = rng.uniform(0.060, 0.100) if k < 3 else rng.uniform(0.022, 0.052)
            roll = rng.random()
            c = tarnish[int(rng.integers(3))] if roll < 0.18 else (bronze if roll < 0.42 else brass)
            d.tetra(p + n * r * 0.30, (n + Vector(rng.uniform(-0.7, 0.7, 3))).normalized(), r, c)
    d.export()


def build_titanium(v):
    d = Druse("titanium", v)
    rng = d.rng
    steel, edge, dark = (0.42, 0.42, 0.43, 1.0), (0.86, 0.87, 0.88, 1.0), (0.17, 0.17, 0.19, 1.0)
    for g in range(6):
        p, n = d.about((0.0, 0.0), 0.25 if g == 0 else 0.75)
        up = (n + UP * 0.4).normalized()
        a, b = frame(up)
        r = rng.uniform(0.17, 0.21) if g == 0 else rng.uniform(0.08, 0.14)
        count = 7 if g == 0 else 5
        for k in range(count):                       # tablets set round one root like petals
            t = math.pi * k / count + rng.uniform(-0.12, 0.12)
            flat = (a * math.cos(t) + b * math.sin(t) + up * rng.uniform(-0.28, 0.28)).normalized()
            side = flat.cross(up).normalized()
            c = p + up * r * rng.uniform(0.25, 0.50) + side * r * rng.uniform(-0.30, 0.30)
            tone = rng.uniform(0.0, 0.8)
            d.plate(c, flat, r * rng.uniform(0.75, 1.05), r * rng.uniform(0.09, 0.14), tuple(steel[i] + (dark[i] - steel[i]) * tone for i in range(4)), edge)
    for _k in range(8):                                  # small ones lying about on the stone
        p, n = d.about((0.0, 0.0), 0.9)
        d.plate(p + n * 0.006, (n + Vector(rng.uniform(-0.35, 0.35, 3))).normalized(), rng.uniform(0.030, 0.055), 0.012, steel, edge)
    d.export()


BUILDERS = {"quartz": build_quartz, "copper": build_copper, "titanium": build_titanium}

if __name__ == "__main__":
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for kind, fn in BUILDERS.items():
        if not only or kind in only:
            for v in range(3):
                fn(v)
