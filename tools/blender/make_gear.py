"""Diver gear models: wrist dive computer, dive mask (3 tiers), dive light (3 tiers).

    blender --background --factory-startup --python tools/blender/make_gear.py
    (add  -- dive_suit  to write only that one; or from the Blender MCP: runpy.run_path(<this file>)["build_all"](show=True))

Original designs, modelled from code: lathe profiles and lofted super-ellipse
loops, smooth shaded with sharp edges split by angle, PBR materials (polished
titanium, black ceramic bezel, matte polymer, silicone, luminous inlays).
Writes assets/gear/<name>.glb:
  dive_computer      real scale, built around the forearm: +Z = dial normal,
                     +Y = toward the hand (forearm axis), 12 o'clock toward -X.
                     DiverArms._build_watch draws the live face on a quad just
                     under the bezel top (z 0.0438), so there is no dial here.
  dive_mask_0..2     inventory items (x4 scale), lens facing +Y (Godot -Z)
  dive_light_0..2    inventory items (x4 scale), beam toward +Y (Godot -Z)
  dive_suit          the diver's own wetsuit, gloves and boots, empty (real scale),
                     front toward +Y
  mask_held_0..2     the mask in the diver's hands (real scale, open inside),
  mask_held_strap    and its strap, hinged at the buckles
show=True keeps everything in a "Gear" collection for screenshots.
Material names avoid those AssetFactory.resolve_material swaps (glass, hull...).
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "gear")
ITEM_SCALE = 4.0
TAU = math.tau


# ------------------------------------------------------------- materials ---

def mat(name, base, metal=0.0, rough=0.5, emit=None, strength=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*base, 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1.0)
        b.inputs["Emission Strength"].default_value = strength
    return m


def materials():
    return {
        # satin titanium (linear F0 ~0.46): the sun's highlight stays under the game's bloom threshold
        "ti": mat("gear_titanium", (0.45, 0.46, 0.48), 1.0, 0.48),
        "ti_dark": mat("gear_gunmetal", (0.24, 0.26, 0.29), 1.0, 0.34),
        "ceramic": mat("gear_ceramic", (0.022, 0.026, 0.032), 0.0, 0.3),
        "polymer": mat("gear_polymer", (0.05, 0.06, 0.07), 0.0, 0.45),
        "polymer_blue": mat("gear_polymer_blue", (0.06, 0.16, 0.22), 0.0, 0.4),
        "silicone": mat("gear_silicone", (0.035, 0.045, 0.055), 0.0, 0.62),
        "rubber": mat("gear_rubber", (0.03, 0.034, 0.04), 0.0, 0.72),
        "lens": mat("gear_lens", (0.04, 0.09, 0.12), 0.0, 0.05),
        "lens_hud": mat("gear_lens_hud", (0.05, 0.14, 0.18), 0.0, 0.05, (0.06, 0.32, 0.4), 0.8),
        "lume": mat("gear_lume", (0.3, 0.95, 1.0), 0.0, 0.3, (0.3, 0.95, 1.0), 2.5),
        "glow": mat("gear_glow", (0.1, 0.4, 0.5), 0.0, 0.3, (0.2, 0.8, 1.0), 0.7),
        "orange": mat("gear_orange", (0.95, 0.36, 0.06), 0.0, 0.38),
        "beam": mat("gear_light_lens", (0.9, 0.97, 1.0), 0.0, 0.08, (0.8, 0.95, 1.0), 5.0),
        # the held mask: DiverArms gives the lens a see-through material in the game
        "glass": mat("gear_mask_pane", (0.45, 0.75, 0.82), 0.0, 0.05),
        "bevel": mat("gear_mask_bevel", (0.10, 0.19, 0.22), 0.0, 0.5),
    }


# -------------------------------------------------------------- geometry ---

class Builder:
    """Collects geometry for one object; each part gets its own material slot."""

    collection = None   # set by build_all: every part goes into the "Gear" collection

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    def _slot(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def loft(self, loops, m, cap_start=False, cap_end=False, closed=True):
        """loops: list of point lists (same count); quads between consecutive loops."""
        slot = self._slot(m)
        vs = [[self.bm.verts.new(p) for p in loop] for loop in loops]
        n = len(loops[0])
        for a, b in zip(vs[:-1], vs[1:]):
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                f = self.bm.faces.new((a[i], a[j], b[j], b[i]))
                f.material_index = slot
        for cap, loop in ((cap_start, vs[0]), (cap_end, vs[-1])):
            if cap:
                c = self.bm.verts.new(tuple(sum(v.co[k] for v in loop) / n for k in range(3)))
                for i in range(n):
                    f = self.bm.faces.new((loop[i], loop[(i + 1) % n], c))
                    f.material_index = slot
        return vs

    def prism(self, bottom, top, m):
        """Closed solid between two matching polygons."""
        return self.loft([bottom, top], m, cap_start=True, cap_end=True)

    def lathe(self, profile, m, axis="Y", seg=32, origin=(0, 0, 0), cap_start=True, cap_end=True):
        """profile: [(radius, along)] revolved around axis."""
        loops = []
        for r, t in profile:
            loop = []
            for k in range(seg):
                a = TAU * k / seg
                c, s = math.cos(a) * r, math.sin(a) * r
                if axis == "Y":
                    p = (c, t, s)
                elif axis == "Z":
                    p = (c, s, t)
                else:
                    p = (t, c, s)
                loop.append((p[0] + origin[0], p[1] + origin[1], p[2] + origin[2]))
            loops.append(loop)
        return self.loft(loops, m, cap_start and profile[0][0] > 1e-5, cap_end and profile[-1][0] > 1e-5)

    def finish(self, sharp_deg=35.0):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-6)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        me.shade_smooth()
        if hasattr(me, "set_sharp_from_angle"):
            me.set_sharp_from_angle(angle=math.radians(sharp_deg))
        ob = bpy.data.objects.new(self.name, me)
        (Builder.collection or bpy.context.scene.collection).objects.link(ob)
        return ob


def sell(a, b, n, k, z=0.0):
    """Super-ellipse loop in the XY plane at height z (half sizes a, b)."""
    pts = []
    for i in range(k):
        t = TAU * i / k
        c, s = math.cos(t), math.sin(t)
        pts.append((a * math.copysign(abs(c) ** (2.0 / n), c), b * math.copysign(abs(s) ** (2.0 / n), s), z))
    return pts


def outline(a, h, n, k, bridge=0.0, bw=0.24):
    """Mask outline in the XZ plane: a super-ellipse resampled to k points
    evenly spaced along its length (so the nose notch gets enough of them),
    whose lower edge rises by `bridge` in the middle for the nose."""
    dense = []
    for i in range(720):
        t = TAU * i / 720
        c, s = math.cos(t), math.sin(t)
        dense.append((a * math.copysign(abs(c) ** (2.0 / n), c), h * math.copysign(abs(s) ** (2.0 / n), s)))
    acc = [0.0]
    for i in range(720):
        p, q = dense[i], dense[(i + 1) % 720]
        acc.append(acc[-1] + math.hypot(q[0] - p[0], q[1] - p[1]))
    pts = []
    j = 0
    for i in range(k):
        target = acc[-1] * i / k
        while acc[j + 1] < target:
            j += 1
        f = (target - acc[j]) / max(acc[j + 1] - acc[j], 1e-12)
        p, q = dense[j], dense[(j + 1) % 720]
        x, z = p[0] + (q[0] - p[0]) * f, p[1] + (q[1] - p[1]) * f
        if z < 0.0:
            z += bridge * math.exp(-(x / (a * bw)) ** 2)
        pts.append((x, z))
    return pts


def at_depth(pts2d, y, sx=1.0, sz=1.0, dz=0.0):
    return [(x * sx, y, z * sz + dz) for x, z in pts2d]


# ------------------------------------------------------------ dive computer ---

def build_dive_computer(M, x0=0.0):
    b = Builder("dive_computer")
    zc0, zc1 = 0.0312, 0.0418            # case bottom (resting on the forearm) / top
    # cushion case: a squircle whose corners reach out past the round bezel
    prof = ((zc0, 0.0262, 3.0), (zc0 + 0.0014, 0.0279, 3.3), (zc0 + 0.0062, 0.0287, 3.6),
            (zc1 - 0.0018, 0.0287, 3.6), (zc1, 0.0276, 3.6))
    b.loft([sell(a, a * 1.03, n, 64, z) for z, a, n in prof], M["ti"], cap_start=True, cap_end=True)
    # black ceramic bezel with 24 grip scallops; the face sits inside r_in
    r_in, r_out = 0.0238, 0.0291
    zb0, zb1 = zc1 - 0.0004, 0.0452
    kb = 120

    def ring(r, z, scallop=0.0):
        pts = []
        for i in range(kb):
            t = TAU * i / kb
            rr = r * (1.0 - scallop * (0.5 + 0.5 * math.cos(t * 24.0)))
            pts.append((math.cos(t) * rr, math.sin(t) * rr, z))
        return pts
    b.loft([ring(r_out, zb0, 0.03), ring(r_out, zb1 - 0.0009, 0.03), ring(r_out * 0.975, zb1),
            ring(r_in, zb1), ring(r_in, zb1 - 0.0018)], M["ceramic"])
    # faint light ring where the bezel meets the case
    b.loft([ring(r_out + 0.0001, zc1 - 0.0001), ring(r_out + 0.0005, zc1 - 0.0001),
            ring(r_out + 0.0005, zc1 + 0.0003), ring(r_out + 0.0001, zc1 + 0.0003)], M["glow"])
    # bezel markers: lume triangle at 12, lume dots at 3 / 6 / 9, titanium bars between
    rm = (r_in + r_out * 0.975) * 0.5

    def on_bezel(poly, ang, m):
        ca, sa = math.cos(ang), math.sin(ang)
        pts = [(u * ca - v * sa, u * sa + v * ca) for u, v in poly]
        b.prism([(x, y, zb1 - 0.0003) for x, y in pts], [(x, y, zb1 + 0.00025) for x, y in pts], m)
    for hour in range(12):
        ang = math.pi - TAU * hour / 12.0        # 12 at -X, 3 at +Y (the hand side)
        if hour == 0:
            on_bezel([(r_in + 0.0006, 0.0), (r_out * 0.975 - 0.0004, -0.0021), (r_out * 0.975 - 0.0004, 0.0021)], ang, M["lume"])
        elif hour % 3 == 0:
            on_bezel([(rm + math.cos(TAU * i / 10) * 0.0011, math.sin(TAU * i / 10) * 0.0011) for i in range(10)], ang, M["lume"])
        else:
            on_bezel([(rm - 0.0012, -0.00035), (rm + 0.0012, -0.00035), (rm + 0.0012, 0.00035), (rm - 0.0012, 0.00035)], ang, M["ti"])
    # four screws on the case corners
    for i in range(4):
        ang = math.pi * 0.25 + i * math.pi * 0.5
        b.lathe([(0.0, 0.0), (0.0011, 0.0), (0.0011, 0.0005), (0.0007, 0.0008), (0.0, 0.0008)], M["ti"],
                axis="Z", seg=10, origin=(math.cos(ang) * 0.0308, math.sin(ang) * 0.0308, zc1 - 0.0002))
    # pushers at 3 o'clock (hand side, +Y) and 9 o'clock; the 2 o'clock one orange
    for sy in (-1.0, 1.0):
        for sx in (-1.0, 1.0):
            m = M["orange"] if (sy > 0 and sx < 0) else M["ti"]
            prof = [(0.0, 0.0), (0.0026, 0.0), (0.0026, 0.0036 * sy), (0.0021, 0.005 * sy), (0.0, 0.005 * sy)]
            b.lathe(prof, m, axis="Y", seg=12, origin=(sx * 0.0115, sy * 0.0288, 0.0366))
    # status LED on the 9 o'clock flank, between the pushers
    b.lathe([(0.0, 0.0), (0.0012, 0.0), (0.0012, -0.0006), (0.0, -0.0006)], M["lume"],
            axis="Y", seg=10, origin=(0.0, -0.0292, 0.0366))
    # lugs at 12 and 6 o'clock (+-X), curving down toward the wrist
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            y0, w = sy * 0.0136, 0.0022
            quads = []
            for x, zb, zt in ((0.0255, 0.0318, 0.0397), (0.0312, 0.0306, 0.0386), (0.0352, 0.0284, 0.0352)):
                quads.append([(sx * x, y0 - w, zb), (sx * x, y0 + w, zb), (sx * x, y0 + w, zt), (sx * x, y0 - w, zt)])
            b.loft(quads, M["ti"], cap_start=True, cap_end=True)
    # rubber strap: from the spring bar between one pair of lugs, under the
    # forearm, to the other pair (never over the top: the face lives there)
    zc, rx, rz, n, half_t, half_w = 0.0054, 0.039, 0.0374, 2.6, 0.0015, 0.0112
    t0 = math.asin(0.614)
    loops = []
    for i in range(41):
        t = t0 - (math.pi + 2.0 * t0) * i / 40.0
        c, s = math.cos(t), math.sin(t)
        fc = math.copysign(abs(c) ** (2.0 / n), c)
        fs = math.copysign(abs(s) ** (2.0 / n), s)
        inner = ((rx - half_t) * fc, zc + (rz - half_t) * fs)
        outer = ((rx + half_t) * fc, zc + (rz + half_t) * fs)
        loops.append([(inner[0], -half_w, inner[1]), (outer[0], -half_w, outer[1]),
                      (outer[0], half_w, outer[1]), (inner[0], half_w, inner[1])])
    b.loft(loops, M["rubber"], cap_start=True, cap_end=True)
    ob = b.finish(sharp_deg=40.0)
    ob.location.x = x0
    return ob


# ----------------------------------------------------------------- dive mask ---

def build_dive_mask(M, tier, x0=0.0):
    b = Builder("dive_mask_%d" % tier)
    k = 80
    frame_m = [M["polymer"], M["polymer_blue"], M["ti_dark"]][tier]
    a, h, n = 0.078, 0.042, 3.6
    bridge = 0.45 * h
    # frame: front rim around a single panoramic lens (lens faces +Y)
    rim = [at_depth(outline(a * s, h * s, n, k, bridge * s), y) for s, y in
           ((0.86, 0.004), (0.9, 0.012), (1.0, 0.014), (1.05, 0.006), (1.06, -0.008))]
    b.loft(rim, frame_m)
    lens = outline(a * 0.86, h * 0.86, n, k, bridge * 0.86)
    b.loft([at_depth(lens, 0.004), at_depth(lens, 0.002)], M["lens_hud"] if tier else M["lens"], cap_end=True)
    # silicone skirt flaring back to the face
    skirt = [at_depth(outline(a * s, h * t, n - 0.3 * i, k, bridge * t), y)
             for i, (s, t, y) in enumerate(((1.06, 1.06, -0.008), (1.1, 1.14, -0.02), (1.12, 1.2, -0.034), (1.09, 1.22, -0.046)))]
    b.loft(skirt, M["silicone"])
    # nose pocket under the bridge, narrower at the top
    pocket = []
    for y, wx, wz, zc in ((-0.042, 0.027, 0.018, -0.037), (-0.016, 0.025, 0.017, -0.038),
                          (0.006, 0.019, 0.0135, -0.039), (0.014, 0.011, 0.008, -0.041)):
        loop = []
        for i in range(24):
            t = TAU * i / 24
            c, s = math.cos(t), math.sin(t)
            loop.append((wx * math.copysign(abs(c) ** 0.77, c) * (0.55 + 0.225 * (1.0 - s)), y,
                         zc + wz * math.copysign(abs(s) ** 0.77, s)))
        pocket.append(loop)
    b.loft(pocket, M["silicone"], cap_end=True)
    # buckles and the split strap round the back of the head
    buckle_m = M["orange"] if tier == 1 else (M["ti"] if tier == 2 else frame_m)
    for sx in (-1.0, 1.0):
        bx = sx * 0.088
        quad = lambda y: [(bx - 0.007, y, -0.012), (bx + 0.007, y, -0.012), (bx + 0.007, y, 0.012), (bx - 0.007, y, 0.012)]
        b.prism(quad(-0.004), quad(-0.026), buckle_m)
    for sz in (-1.0, 1.0):
        loops = []
        for i in range(29):
            th = math.pi * i / 28.0
            zc = sz * (0.0052 + 0.0105 * math.sin(th) ** 1.5)
            pts = []
            for dr, dz in ((-0.0012, -0.0048), (0.0012, -0.0048), (0.0012, 0.0048), (-0.0012, 0.0048)):
                pts.append(((0.09 + dr) * math.cos(th), -0.02 - (0.17 + dr) * math.sin(th), zc + dz))
            loops.append(pts)
        b.loft(loops, M["rubber"], cap_start=True, cap_end=True)
    if tier >= 1:
        # high-flow side valves
        for sx in (-1.0, 1.0):
            prof = [(0.0, 0.0), (0.011, 0.0), (0.011, 0.012 * sx), (0.008, 0.016 * sx), (0.0, 0.016 * sx)]
            b.lathe(prof, M["orange"] if tier == 1 else M["lume"], axis="X", seg=20, origin=(sx * 0.08, -0.004, -0.02))
    if tier >= 2:
        # closed-circuit rebreather: twin canisters below the cheeks and hoses to the frame
        for sx in (-1.0, 1.0):
            prof = [(0.0, 0.0), (0.012, 0.0), (0.0165, 0.006), (0.0165, 0.07), (0.012, 0.077), (0.005, 0.08), (0.0, 0.08)]
            b.lathe(prof, M["ti"], axis="Z", seg=20, origin=(sx * 0.07, -0.03, -0.14))
            b.lathe([(0.0172, 0.02), (0.0172, 0.026)], M["lume"], axis="Z", seg=20,
                    origin=(sx * 0.07, -0.03, -0.14), cap_start=False, cap_end=False)
            hose = []
            for i in range(9):
                t = i / 8.0
                px = sx * (0.07 - 0.03 * t)
                py = -0.03 + 0.02 * math.sin(math.pi * t)
                pz = -0.06 + 0.035 * t - 0.012 * math.sin(math.pi * t)
                hose.append([(px + math.cos(TAU * j / 10) * 0.0055, py, pz + math.sin(TAU * j / 10) * 0.0055)
                             for j in range(10)])
            b.loft(hose, M["rubber"])
    ob = b.finish(sharp_deg=38.0)
    ob.scale = (ITEM_SCALE,) * 3
    ob.location.x = x0
    return ob


# ---------------------------------------------- dive mask held in the hands ---
#
# The mask DiverArms takes off the face and puts back on, at real scale and seen
# mostly from the inside: glass, silicone skirt with its folded seal, nose pocket.
# Origin at the centre of the glass, lens facing +Y (Godot -Z), +Z up. The glass
# opening has the outline of the HUD's mask frame (HUD.MASK_SHADER), so close to
# the eyes (DiverArms._worn_dist) both coincide and the 3D mask can take over from
# it. After changing the shape, fit the hands again: fit_grip.py -- mask.

GLASS_A, GLASS_H, GLASS_N = 0.0689, 0.0410, 4.2   # half width (DiverArms.MASK_GLASS), half height, corner shape


# (t, y, nose y, nose z, outward offset) of the skirt's loops
SKIRT_OUT = ((0.30, -0.009, -0.014, -0.040, 0.0022), (0.50, -0.0155, 0.000, -0.0495, 0.0022),
             (0.72, -0.0225, 0.0125, -0.0580, 0.0022), (0.90, -0.030, 0.0080, -0.0690, 0.0022),
             (1.00, -0.0375, -0.0085, -0.0745, 0.0020), (1.02, -0.043, -0.0245, -0.0755, 0.0010))
SKIRT_IN = ((1.00, -0.0465, -0.0335, -0.0745, 0.0), (0.93, -0.0478, -0.0375, -0.0715, 0.0),
            (0.84, -0.0457, -0.037, -0.0680, 0.0), (0.78, -0.0420, -0.035, -0.0660, 0.0),
            (0.80, -0.0395, -0.0325, -0.0670, 0.0), (0.88, -0.038, -0.028, -0.0695, 0.0),
            (0.92, -0.0345, -0.020, -0.0715, 0.0), (0.86, -0.0285, -0.0065, -0.0705, 0.0),
            (0.70, -0.021, 0.0070, -0.0645, 0.0), (0.46, -0.0140, 0.0092, -0.0565, 0.0),
            (0.22, -0.0085, -0.001, -0.0465, 0.0), (0.06, -0.0055, -0.0110, -0.0370, 0.0),
            (0.0, -0.0040, -0.0045, -0.0290, 0.0))


def _skirt_loop(k, t, y, nose_y, nose_z, off=0.0):
    """One loop of the silicone skirt: t 0 at the glass .. 1 at the seal on the
    face. The seal wraps round the face (deeper at the temples); the points
    under the nose follow (nose_y, nose_z) instead, which makes the pocket."""
    inner = outline(GLASS_A, GLASS_H, GLASS_N, k, 0.30 * GLASS_H, 0.26)
    seal = outline(GLASS_A * 1.27, GLASS_H * 1.36, 3.0, k, 0.0)
    pts = []
    for (ax, az), (bx, bz) in zip(inner, seal):
        x, z = ax + (bx - ax) * t, az + (bz - az) * t
        r = math.hypot(x / GLASS_A, z / GLASS_H) or 1.0
        x, z = x * (1.0 + off / (GLASS_A * r)), z * (1.0 + off / (GLASS_H * r))
        yy = y - 2.3 * t * x * x
        if az < 0.0:
            w = math.exp(-(abs(x) / 0.0205) ** 3)
            yy += (nose_y - yy) * w
            z += (nose_z - z) * w
        pts.append((x, yy, z))
    return pts


def build_held_mask(M, tier):
    b = Builder("mask_held_%d" % tier)
    k = 96
    frame_m = [M["polymer"], M["polymer_blue"], M["ti_dark"]][tier]
    a, h, n = GLASS_A, GLASS_H, GLASS_N
    bridge = 0.30 * h
    ring = lambda s, y: at_depth(outline(a + 0.069 * (s - 1.0), h + 0.05 * (s - 1.0), n, k, bridge, 0.26), y)
    # frame: a solid ring round the glass, lined with silicone on the diver's side
    front = ((0.995, 0.0), (1.0, 0.002), (1.06, 0.0055), (1.12, 0.0075), (1.17, 0.0065), (1.205, 0.002), (1.215, -0.003))
    back = ((1.215, -0.003), (1.20, -0.010), (1.13, -0.0125), (1.04, -0.0105), (1.0, -0.0045), (0.995, 0.0))
    b.loft([ring(s, y) for s, y in front], frame_m)
    b.loft([ring(s, y) for s, y in back], M["silicone"])
    # the glass, its polished bevel catching the light
    b.loft([ring(0.984, -0.0016), ring(1.002, -0.0030)], M["bevel"])
    b.loft([ring(1.0, 0.0018), ring(0.96, 0.0018)], M["glass"], cap_end=True)
    # skirt: outer wall back to the face, the seal folded inwards, inner wall
    # forward to the glass (t, y, nose y, nose z, outward offset)
    b.loft([_skirt_loop(k, *r) for r in SKIRT_OUT + SKIRT_IN], M["silicone"])
    # buckles at the temples with their release tabs, where the strap is hinged
    tab_m = [M["orange"], M["orange"], M["lume"]][tier]
    for sx in (-1.0, 1.0):
        bx = lambda y, z, x0, x1: [(sx * x0, y, -z), (sx * x1, y, -z), (sx * x1, y, z), (sx * x0, y, z)]
        b.loft([bx(0.001, 0.0095, 0.081, 0.0885), bx(-0.004, 0.0125, 0.081, 0.0925), bx(-0.020, 0.0125, 0.083, 0.0945),
                bx(-0.027, 0.010, 0.087, 0.0935)], frame_m, cap_start=True, cap_end=True)
        b.loft([bx(-0.006, 0.0062, 0.0915, 0.0953), bx(-0.018, 0.0062, 0.0925, 0.0968)], tab_m, cap_start=True, cap_end=True)
    if tier >= 1:
        # high-flow side valves
        for sx in (-1.0, 1.0):
            prof = [(0.0, 0.0), (0.0105, 0.0), (0.0105, 0.010 * sx), (0.008, 0.014 * sx), (0.0, 0.014 * sx)]
            b.lathe(prof, M["orange"] if tier == 1 else M["lume"], axis="X", seg=20, origin=(sx * 0.082, 0.0, 0.026))
    if tier >= 2:
        # rebreather: hoses from the cheeks to the twin canisters
        for sx in (-1.0, 1.0):
            prof = [(0.0, 0.0), (0.010, 0.0), (0.0135, 0.005), (0.0135, 0.052), (0.010, 0.058), (0.004, 0.060), (0.0, 0.060)]
            b.lathe(prof, M["ti"], axis="Z", seg=20, origin=(sx * 0.050, 0.004, -0.125))
            b.lathe([(0.0141, 0.016), (0.0141, 0.021)], M["lume"], axis="Z", seg=20,
                    origin=(sx * 0.050, 0.004, -0.125), cap_start=False, cap_end=False)
            hose = []
            for i in range(9):
                t = i / 8.0
                p = (sx * (0.050 + 0.004 * math.sin(math.pi * t)), 0.004 - 0.006 * t, -0.066 + 0.026 * t)
                hose.append([(p[0] + math.cos(TAU * j / 10) * 0.005, p[1] + math.sin(TAU * j / 10) * 0.005, p[2]) for j in range(10)])
            b.loft(hose, M["rubber"])
    return b.finish(sharp_deg=40.0)


def build_held_strap(M):
    """Head strap as a loop hinged at the buckles (origin = the hinge axis),
    pointing back (-Y): DiverArms lets it swing down once off the head."""
    b = Builder("mask_held_strap")
    n = 36
    for sz in (-1.0, 1.0):
        loops = []
        for i in range(n + 1):
            th = math.pi * i / n
            back = math.sin(th)
            # one band at the buckles, split in two round the back of the head
            split = 0.0055 + 0.0085 * max(0.0, back - 0.35) ** 1.2 / 0.65 ** 1.2
            hw = 0.0053
            x, y = 0.0895 * math.copysign(abs(math.cos(th)) ** 0.75, math.cos(th)), -0.125 * back ** 0.8
            nx, ny = math.cos(th), -math.sin(th)
            zc = sz * split
            loops.append([(x - nx * 0.0012, y - ny * 0.0012, zc - hw), (x + nx * 0.0012, y + ny * 0.0012, zc - hw),
                          (x + nx * 0.0016, y + ny * 0.0016, zc), (x + nx * 0.0012, y + ny * 0.0012, zc + hw),
                          (x - nx * 0.0012, y - ny * 0.0012, zc + hw)])
        b.loft(loops, M["rubber"], cap_start=True, cap_end=True)
    return b.finish(sharp_deg=40.0)


# ---------------------------------------------------------------- dive light ---

def build_dive_light(M, tier, x0=0.0):
    b = Builder("dive_light_%d" % tier)
    body_m = [M["polymer"], M["ti_dark"], M["ti"]][tier]
    r = 0.017 + 0.0025 * tier
    L = 0.16 + 0.025 * tier
    head = r * (1.42 + 0.18 * tier)
    # lathe profile along +Y: tail cap, grip with grooves, body, flared head, bezel
    prof = [(0.0, 0.0), (r * 0.8, 0.0), (r, 0.004), (r, 0.018)]
    y = 0.018
    for g in range(6):
        prof += [(r * 0.93, y + 0.002), (r * 0.93, y + 0.006), (r, y + 0.008), (r, y + 0.013)]
        y += 0.013
    prof += [(r, L * 0.62), (r * 1.03, L * 0.64), (head, L * 0.86), (head, L * 0.97), (head * 0.94, L), (head * 0.8, L)]
    b.lathe(prof, body_m, axis="Y", seg=24, cap_end=False)
    b.lathe([(head * 0.8, L - 0.003), (0.0, L - 0.003)], M["beam"], axis="Y", seg=24, cap_start=False, cap_end=False)
    # accent rings and switch
    accent = M["orange"] if tier < 2 else M["lume"]
    b.lathe([(r * 1.04, L * 0.58), (r * 1.04, L * 0.6)], accent, axis="Y", seg=24, cap_start=False, cap_end=False)
    if tier >= 1:
        b.lathe([(head * 1.01, L * 0.9), (head * 1.01, L * 0.92)], accent, axis="Y", seg=24, cap_start=False, cap_end=False)
    sw = lambda dz: [(dx, yy, r + dz) for dx, yy in ((-0.005, L * 0.48), (0.005, L * 0.48), (0.005, L * 0.56), (-0.005, L * 0.56))]
    b.prism(sw(-0.001), sw(0.004), accent)
    if tier >= 2:
        # top handle for steadier aiming
        for yy in (L * 0.18, L * 0.5):
            post = lambda z: [(dx, yy + dy, z) for dx, dy in ((-0.004, -0.004), (0.004, -0.004), (0.004, 0.004), (-0.004, 0.004))]
            b.prism(post(r * 0.9), post(r + 0.016), body_m)
        bar = lambda yy: [(dx, yy, r + dz) for dx, dz in ((-0.005, 0.014), (0.005, 0.014), (0.005, 0.022), (-0.005, 0.022))]
        b.prism(bar(L * 0.12), bar(L * 0.56), M["rubber"])
    ob = b.finish(sharp_deg=32.0)
    ob.scale = (ITEM_SCALE,) * 3
    ob.location.x = x0
    return ob


# ----------------------------------------------------------------- dive suit ---

def build_dive_suit(M, x0=0.0):
    """The suit of the inventory is the one the diver wears: the wetsuit, gloves and boots
    of diver.glb (make_character.py) standing on their own, with nobody inside. They keep
    the diver's UVs, and the game puts his own baked maps on them
    (AssetFactory.resolve_material: materials suit_<piece>), so both always match."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "characters", "diver", "diver.glb"))
    came = [o for o in bpy.data.objects if o not in before]
    rig = next(o for o in came if o.type == "ARMATURE")
    # the arms hang closer to the body than in the pose he was modelled in
    for side, sign in (("L", 1.0), ("R", -1.0)):
        pb = rig.pose.bones["upper_arm." + side]
        turn = Matrix.Rotation(math.radians(9.0) * sign, 4, "Y")
        at = Matrix.Translation(pb.bone.matrix_local.translation)
        pb.matrix = at @ turn @ at.inverted() @ pb.bone.matrix_local
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    out = bmesh.new()
    uv_out = out.loops.layers.uv.new("UVMap")
    slots = []

    def add(faces, material, flip=False, shift=0.0):
        """Copies faces (of another bmesh) with their UVs."""
        if material not in slots:
            slots.append(material)
        made = {}
        for f in faces:
            vs = []
            for v in f.verts:
                if v not in made:
                    made[v] = out.verts.new(v.co + v.normal * shift)
                vs.append(made[v])
            nf = out.faces.new(vs[::-1] if flip else vs)
            nf.smooth = True
            nf.material_index = slots.index(material)
            uvs = {l.vert: l[lay].uv.copy() for l in f.loops}
            back = {made[v]: v for v in f.verts}
            for l in nf.loops:
                l[uv_out].uv = uvs[back[l.vert]]
        return made

    for piece in ("Wetsuit", "Gloves", "Boots"):
        src = next(o for o in came if o.type == "MESH" and o.name.split(".")[0] == piece)
        ev = src.evaluated_get(deps)
        me = ev.to_mesh()
        me.transform(src.matrix_world)
        bm = bmesh.new()
        bm.from_mesh(me)
        ev.to_mesh_clear()
        lay = bm.loops.layers.uv[0]
        bm.normal_update()
        outer = add(list(bm.faces), mat("suit_" + piece, (0.05, 0.08, 0.12), 0.0, 0.6))
        if piece == "Wetsuit":
            # the inside of the collar, seen through the empty neck, and a dark bottom to it
            dark = mat("suit_lining", (0.012, 0.014, 0.017), 0.0, 0.85)
            weld = bm.copy()
            bmesh.ops.remove_doubles(weld, verts=weld.verts, dist=1e-5)
            weld.normal_update()
            lay = weld.loops.layers.uv[0]
            near = [f for f in weld.faces if f.calc_center_median().z > 1.36 and abs(f.calc_center_median().x) < 0.17]
            inner = add(near, dark, flip=True, shift=-0.0035)
            rim = [e for e in weld.edges if e.is_boundary and e.verts[0].co.z > 1.4]
            lip = {}
            for e in rim:
                quad = []
                for v in e.verts:
                    if v not in lip:
                        lip[v] = out.verts.new(v.co)
                    quad.append(v)
                nf = out.faces.new([lip[quad[0]], lip[quad[1]], inner[quad[1]], inner[quad[0]]])
                nf.material_index = slots.index(dark)
                nf.normal_update()
                if nf.normal.z < 0.0:
                    nf.normal_flip()
            low = min(v.co.z for f in near for v in f.verts) + 0.02
            cap = [out.verts.new((0.19 * math.cos(TAU * i / 24), -0.03 + 0.12 * math.sin(TAU * i / 24), low)) for i in range(24)]
            nf = out.faces.new(cap)
            nf.material_index = slots.index(dark)
            weld.free()
        bm.free()
    for o in came:
        bpy.data.objects.remove(o, do_unlink=True)
    me = bpy.data.meshes.new("dive_suit")
    out.to_mesh(me)
    out.free()
    for m in slots:
        me.materials.append(m)
    ob = bpy.data.objects.new("dive_suit", me)
    Builder.collection.objects.link(ob)
    ob.location.x = x0
    return ob


# ------------------------------------------------------------------ export ---

def export(ob):
    """Exports one object (selection only) from the current view layer."""
    os.makedirs(OUT, exist_ok=True)
    saved = ob.location.copy()
    ob.location = (0.0, 0.0, 0.0)
    vl = bpy.context.view_layer
    for o in vl.objects:
        o.select_set(False)
    ob.select_set(True)
    vl.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, ob.name + ".glb"), export_format="GLB",
                              use_selection=True, export_yup=True, export_apply=True,
                              export_materials="EXPORT")
    ob.location = saved
    me = ob.data
    me.calc_loop_triangles()
    return {"name": ob.name, "tris": len(me.loop_triangles)}


def build_all(show=False, only=()):
    """Builds everything into a "Gear" collection of the current scene (rebuilt
    each run; other objects are left alone, only hidden while show=True)."""
    scn = bpy.context.scene
    col = bpy.data.collections.get("Gear")
    if col is None:
        col = bpy.data.collections.new("Gear")
        scn.collection.children.link(col)
    for o in list(col.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):   # drop the previous run's meshes so names stay clean
        if me.users == 0:
            bpy.data.meshes.remove(me)
    Builder.collection = col
    M = materials()
    obs = [build_dive_computer(M, 0.0), build_dive_suit(M, -0.6)]
    for t in range(3):
        obs.append(build_dive_mask(M, t, 0.25 + t * 0.85))
        obs.append(build_dive_light(M, t, 0.25 + t * 0.85 + 0.45))
        obs.append(build_held_mask(M, t))
    obs.append(build_held_strap(M))
    report = [export(o) for o in obs if not only or o.name in only]
    if show:
        for o in bpy.context.view_layer.objects:
            if o.name not in col.objects:
                o.hide_set(True)
    else:
        for o in obs:
            bpy.data.objects.remove(o, do_unlink=True)
    return report


if __name__ == "__main__":
    for r in build_all(only=sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ()):
        print("  %s: %d tris" % (r["name"], r["tris"]))
