# Fits the diver's right hand to the dive mask it takes off and puts on, by
# contact, and prints the GRIP_* constants for scripts/diver_arms.gd (the left
# hand mirrors them). Run it again after changing the gloves, the skeleton or
# build_held_mask() in make_gear.py.
#
#   blender.exe --background --factory-startup --python tools/blender/fit_mask_grip.py -- [--check] [--seconds=40]
#
# It starts from the constants the game has now. --check only measures them: how
# deep each finger sinks into the mask and how bent the wrist is with the mask on
# the face and held in front. Look at the result in the game: --maskt=0.47 and
# --maskt=0.95.
#
# Everything is in the mask's space and Godot's axes (x right, y up, z towards
# the diver), in metres.

import bmesh
import bpy
import math
import os
import re
import runpy
import sys
import time

import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ARMS = os.path.join(ROOT, "scripts", "diver_arms.gd")
DIVER = os.path.join(ROOT, "assets", "characters", "diver", "diver.glb")

SCALE = 0.9                                  # DiverBody: size of the diver in the game
EYE = Vector((0.0, 1.687, -0.073))           # DiverBody.EYE_REST, in the skeleton
BODY_BACK = Vector((0.0, 0.0, 0.11))         # the body stands this far behind the camera
WORN = 0.046                                 # glass to eyes with the mask on (DiverArms._worn_dist, default view)
HELD_PITCH = -0.16                           # DiverArms._mask_pose at u = 2
SLACK = 0.0012                               # silicone and neoprene give this much

FINGERS = ("index", "middle", "ring", "pinky", "thumb")
# [spread, curl 1, 2, 3], and [opposition, spread, curl 1, 2, 3] for the thumb
RELAXED = {"index": (0.0, 0.5, 0.6, 0.35), "middle": (0.0, 0.55, 0.65, 0.4), "ring": (0.0, 0.65, 0.7, 0.45),
           "pinky": (0.0, 0.75, 0.7, 0.45), "thumb": (0.0, 0.0, 0.0, 0.15, 0.2)}
LIMITS = {"finger": ((-0.30, 0.30), (-0.25, 1.35), (0.0, 1.5), (0.0, 0.95)),
          "thumb": ((-0.9, 0.9), (-0.7, 0.7), (-0.6, 0.8), (-0.3, 0.9), (-0.3, 0.9))}
# where the fingertips press: the front of the frame, and the thumb on the skirt
PRESS = {"index": (0.070, 0.022, -0.012), "middle": (0.070, 0.000, -0.012), "ring": (0.071, -0.018, -0.012),
         "pinky": None, "thumb": (0.090, 0.010, 0.046)}

TO_GODOT = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))


def game_const(name):
    """The numbers of a constant of diver_arms.gd."""
    text = open(ARMS, encoding="utf-8").read()
    body = re.search(r"const %s := (.*?)\n(?=const|\n|@|#)" % name, text, re.S).group(1)
    return [float(x) for x in re.findall(r"-?\d+\.?\d*", re.sub(r"Vector3|#.*", "", body))]


def frame(a, fwd, up):
    """Basis.looking_at: -Z along fwd, +Y towards up, at a."""
    z = -fwd.normalized()
    y = (up - z * up.dot(z)).normalized()
    m = Matrix((y.cross(z), y, z)).transposed().to_4x4()
    m.translation = a
    return m


def mask_solid(gear):
    """The mask as a closed solid (the face is inside it, fingers never go in)."""
    k = 96
    a, h, n = gear["GLASS_A"], gear["GLASS_H"], gear["GLASS_N"]
    ring = lambda s, y: gear["at_depth"](gear["outline"](a + 0.069 * (s - 1.0), h + 0.05 * (s - 1.0), n, k, 0.30 * h, 0.26), y)
    loops = [ring(s, y) for s, y in ((0.9, 0.0045), (0.985, 0.0045), (1.0, 0.0055), (1.03, 0.0085), (1.08, 0.0105),
                                     (1.15, 0.0095), (1.20, 0.005), (1.215, -0.002), (1.20, -0.010))]
    loops += [gear["_skirt_loop"](k, *r) for r in gear["SKIRT_OUT"] + gear["SKIRT_IN"][:3]]
    bm = bmesh.new()
    rows = [[bm.verts.new(TO_GODOT @ Vector(p)) for p in lp] for lp in loops]
    for r0, r1 in zip(rows[:-1], rows[1:]):
        for j in range(k):
            bm.faces.new((r0[j], r0[(j + 1) % k], r1[(j + 1) % k], r1[j]))
    for row in (rows[0], rows[-1]):
        c = bm.verts.new(sum((v.co for v in row), Vector()) / k)
        for j in range(k):
            bm.faces.new((row[j], row[(j + 1) % k], c))
    for side in (-1.0, 1.0):   # the strap's buckles at the temples
        box = bmesh.ops.create_cube(bm, size=1.0)["verts"]
        for v in box:
            v.co = Vector((side * (0.0881 + 0.0162 * v.co.x), 0.025 * v.co.y, 0.0125 + 0.027 * v.co.z))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    return tree


def depth(tree, points):
    """Signed distance to the solid (negative inside)."""
    out = np.empty(len(points))
    for i, p in enumerate(points):
        co, no, _, d = tree.find_nearest(Vector(p))
        out[i] = d if (Vector(p) - co).dot(no) >= 0 else -d
    return out


class Hand:
    """The right glove, posed with the same joint axes as DiverArms._rig_arm."""

    def __init__(self):
        bpy.ops.import_scene.gltf(filepath=DIVER)
        bones = next(o for o in bpy.data.objects if o.type == 'ARMATURE').data.bones
        at = lambda n: TO_GODOT @ bones[n + ".R"].head_local
        glove = bpy.data.objects["Gloves"]
        names = [g.name for g in glove.vertex_groups]
        verts = [v for v in glove.data.vertices if v.co.x > 0]
        self.rest = np.array([list(TO_GODOT @ v.co) + [1.0] for v in verts])
        normal = np.array([list(TO_GODOT @ v.normal) for v in verts])
        self.weight = {}
        for i, v in enumerate(verts):
            for g in v.groups:
                self.weight.setdefault(names[g.group], np.zeros(len(verts)))[i] = g.weight
        self.axis, self.pivot, self.part = {}, {}, {}
        free = np.ones(len(verts), bool)
        for f in FINGERS:
            toward = Vector((-1, 0, 0)) if f != "thumb" else Vector((-0.4, 0, 1)).normalized()
            for k in (1, 2, 3):
                n = "%s_%d" % (f, k)
                along = at("%s_%d" % (f, k + 1)) - at(n) if k < 3 else TO_GODOT @ (bones[n + ".R"].matrix_local.to_3x3() @ Vector((0, 1, 0)))
                self.axis[n] = along.normalized().cross(toward).normalized()
                self.pivot[n] = np.array(at(n))
            self.part[f] = np.nonzero(sum(self.weight["%s_%d.R" % (f, k)] for k in (1, 2, 3)) > 0.25)[0]
            self.part[f + "_pad"] = np.nonzero((self.weight[f + "_3.R"] > 0.6) & (normal @ np.array(toward) > 0.45))[0]
            free[self.part[f]] = False
        self.part["palm"] = np.nonzero(free & (self.weight["hand.R"] > 0.5))[0]
        self.along = (at("middle_1") - at("hand")).normalized()
        self.from_rest = Matrix.Scale(SCALE, 4) @ frame(at("hand"), self.along, Vector((1, 0, 0))).inverted()
        to_view = lambda p: (p - EYE) * SCALE + BODY_BACK
        self.shoulder = to_view(at("upper_arm"))
        self.upper = (at("forearm") - at("upper_arm")).length * SCALE
        self.fore = (at("hand") - at("forearm")).length * SCALE

    def place(self, wrist, fwd, up):
        return np.array(frame(wrist, fwd, up) @ self.from_rest)

    def finger(self, X, f, v, idx):
        """Vertices of a finger with its joints at v, the wrist placed by X."""
        spread = Vector((1, 0, 0))
        if f == "thumb":
            first = Quaternion(self.along, v[0]) @ Quaternion(spread, v[1]) @ Quaternion(self.axis["thumb_1"], v[2])
        else:
            first = Quaternion(spread, v[0]) @ Quaternion(self.axis[f + "_1"], v[1])
        turns = (first, Quaternion(self.axis[f + "_2"], v[-2]), Quaternion(self.axis[f + "_3"], v[-1]))
        V, M = self.rest[idx], X.copy()
        out, used = np.zeros((len(idx), 4)), np.zeros(len(idx))
        for k, q in enumerate(turns):
            p, R = self.pivot["%s_%d" % (f, k + 1)], np.eye(4)
            R[:3, :3] = np.array(q.to_matrix())
            R[:3, 3] = p - R[:3, :3] @ p
            M = M @ R
            w = self.weight["%s_%d.R" % (f, k + 1)][idx]
            out += w[:, None] * (V @ M.T)
            used += w
        return (out + (1.0 - used)[:, None] * (V @ X.T))[:, :3]

    def wrist_bend(self, mask, wrist, fwd, pole):
        """Degrees between the forearm and the hand with the mask at that pose."""
        W = mask @ wrist
        to = W - self.shoulder
        d = max(0.05, min(to.length, self.upper + self.fore - 0.002))
        to.normalize()
        x = (self.upper ** 2 - self.fore ** 2 + d * d) / (2.0 * d)
        elbow = self.shoulder + to * x + (pole - to * pole.dot(to)).normalized() * math.sqrt(max(self.upper ** 2 - x * x, 0.0))
        return math.degrees((W - elbow).normalized().angle(mask.to_3x3() @ fwd))


def finger_cost(hand, tree, X, f, v):
    """Does not sink, its pad touches where it should, and it looks relaxed."""
    sink = np.maximum(0.0, -depth(tree, hand.finger(X, f, v, hand.part[f][::2])) - SLACK)
    c = 4.0e5 * float((sink ** 2).sum()) + 60.0 * float(sink.max())
    pad = hand.finger(X, f, v, hand.part[f + "_pad"])
    c += 700.0 * abs(float(np.sort(depth(tree, pad))[:4].mean()) + 0.0004)
    if PRESS[f]:
        c += 45.0 * float(np.linalg.norm(pad.mean(0) - np.array(PRESS[f])))
    for x, n, (lo, hi) in zip(v, RELAXED[f], LIMITS["thumb" if f == "thumb" else "finger"]):
        c += 0.22 * (x - n) ** 2 + 60.0 * max(0.0, lo - x, x - hi) ** 2
    return c if f == "thumb" else c + 0.5 * (v[3] - 0.62 * v[2]) ** 2   # the last two joints share a tendon


def fit_finger(hand, tree, X, f, v, tries, rng, step):
    best, s = finger_cost(hand, tree, X, f, v), np.full(len(v), step)
    for i in range(tries):
        d = rng.normal(size=len(v)) * s
        if i % 3 == 0:   # one joint on its own
            d *= 1.6 * (np.arange(len(v)) == rng.integers(len(v)))
        c = finger_cost(hand, tree, X, f, v + d)
        if c < best:
            v, best = v + d, c
            s = s * 1.12
        else:
            s = np.maximum(s * 0.975, 0.004)
    return v, best


def main():
    opts = dict(a.lstrip("-").partition("=")[::2] for a in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []))
    tree = mask_solid(runpy.run_path(os.path.join(ROOT, "tools", "blender", "make_gear.py")))
    hand = Hand()
    wrist0, fwd0, up0 = (Vector(game_const("GRIP_" + n)) for n in ("WRIST", "FWD", "UP"))
    flat = game_const("GRIP_FINGERS")
    fingers = {f: np.array(flat[4 * i:4 * i + (5 if f == "thumb" else 4)]) for i, f in enumerate(FINGERS)}
    pole = Vector(game_const("GRIP_ELBOW"))
    worn = Matrix.Translation((0, 0, -WORN))
    held = Matrix.Translation(game_const("MASK_HELD")) @ Matrix.Rotation(HELD_PITCH, 4, 'X')

    def grip(x):   # x: the wrist's shift and turn from where it is now
        q = Quaternion(Vector(x[3:]).normalized(), Vector(x[3:]).length) if np.any(x[3:]) else Quaternion()
        return wrist0 + Vector(x[:3]), (q @ fwd0).normalized(), (q @ up0).normalized()

    def whole(x, start, tries, step):
        g = grip(x)
        X, total, out = hand.place(*g), 0.0, {}
        for f in FINGERS:
            out[f], c = fit_finger(hand, tree, X, f, start[f], tries, rng, step)
            total += c
        d = depth(tree, (hand.rest[hand.part["palm"]][::3] @ X.T)[:, :3])
        total += 4.0e5 * float((np.maximum(0.0, -d - SLACK) ** 2).sum()) + 250.0 * max(0.0, float(np.sort(d)[:6].mean()) - 0.002)
        # comfortable both on the face and held in front
        total += 0.0035 * max(0.0, hand.wrist_bend(worn, g[0], g[1], pole) - 40.0) ** 2
        total += 0.006 * max(0.0, hand.wrist_bend(held, g[0], g[1], pole) - 25.0) ** 2
        return total, out

    def report(x, now):
        g = grip(x)
        X = hand.place(*g)
        sink = {f: 1000.0 * max(0.0, -float(depth(tree, hand.finger(X, f, now[f], hand.part[f])).min())) for f in FINGERS}
        print("[grip] sinks (mm): " + ", ".join("%s %.1f" % s for s in sink.items()))
        print("[grip] wrist bend: %.0f deg on the face, %.0f deg held" % (hand.wrist_bend(worn, g[0], g[1], pole), hand.wrist_bend(held, g[0], g[1], pole)))

    x = np.zeros(6)
    report(x, fingers)
    if "check" in opts:
        return
    rng = np.random.default_rng(11)
    t0, n = time.time(), 0
    best, fingers = whole(x, fingers, 120, 0.08)
    s = np.array([0.005] * 3 + [0.08] * 3)
    while time.time() - t0 < float(opts.get("seconds", 40)):
        d = rng.normal(size=6) * s
        c, now = whole(x + d, fingers, 26, 0.07)
        n += 1
        if c < best:
            x, best, fingers, s = x + d, c, now, s * 1.15
        else:
            s = np.maximum(s * 0.95, 0.0005)
    print("[grip] cost %.2f after %d tries" % (best, n))
    report(x, fingers)
    for name, v in zip(("WRIST", "FWD", "UP"), grip(x)):
        print("const GRIP_%s := Vector3(%.3f, %.3f, %.3f)" % (name, *v))
    print("const GRIP_FINGERS := [%s]" % ", ".join("[%s]" % ", ".join("%.2f" % c for c in fingers[f]) for f in FINGERS))


main()
