# Fits the diver's right hand to what it holds in the game, by contact, and
# prints that line of GRIPS for scripts/diver_arms.gd (the left hand mirrors it):
# the dive mask it takes off and puts on, the oyster and the sea lettuce it eats,
# and the visor it wipes with a flat hand. Run it again after changing the gloves,
# the skeleton or one of those models (build_held_mask in make_gear.py,
# build_*_held in make_reef.py).
#
#   blender.exe --background --factory-startup --python tools/blender/fit_grip.py -- mask|oyster|ulva|visor [--check] [--seconds=40]
#
# It starts from the numbers the game has now. --check only measures them: how
# deep each finger sinks and how bent the wrist is at the ends of the gesture.
# Look at the result in the game: --maskt=0.47, --maskt=0.95, --eatt=0.65, --wipet=0.45.
#
# Everything is in the held thing's space and Godot's axes (x right, y up, z
# towards the diver), in metres.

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
SLACK = 0.0012                               # silicone and neoprene give this much

FINGERS = ("index", "middle", "ring", "pinky", "thumb")
LIMITS = {"finger": ((-0.35, 0.60), (-0.25, 1.35), (0.0, 1.5), (0.0, 0.95)),
          "thumb": ((-0.9, 0.9), (-0.7, 0.7), (-0.6, 0.8), (-0.3, 0.9), (-0.3, 0.9))}

TO_GODOT = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))


def numbers(pattern):
    """The numbers in the part of diver_arms.gd that `pattern` captures."""
    found = re.search(pattern, open(ARMS, encoding="utf-8").read(), re.S)
    return [float(x) for x in re.findall(r"-?\d+\.?\d*", re.sub(r"Vector3|#[^\n]*", "", found.group(1)))]


def frame(a, fwd, up):
    """Basis.looking_at: -Z along fwd, +Y towards up, at a."""
    z = -fwd.normalized()
    y = (up - z * up.dot(z)).normalized()
    m = Matrix((y.cross(z), y, z)).transposed().to_4x4()
    m.translation = a
    return m


# The solids are functions: points (n x 3) -> signed distances, negative inside.

def mask_solid(gear):
    """The mask, closed (the face is inside it, fingers never go in)."""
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

    def distance(points):
        out = np.empty(len(points))
        for i, p in enumerate(points):
            co, no, _, d = tree.find_nearest(Vector(p))
            out[i] = d if (Vector(p) - co).dot(no) >= 0 else -d
        return out
    return distance


def shell_solid():
    """The half oyster, closed over its flesh: its convex hull, as planes (the
    nearest face of something this thin says nothing about its rim)."""
    old = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "reef", "oyster_held_0.glb"))
    ob = next(o for o in set(bpy.data.objects) - old if o.type == 'MESH')
    bm = bmesh.new()
    for v in ob.data.vertices:
        bm.verts.new(TO_GODOT @ (ob.matrix_world @ v.co))
    hull = bmesh.ops.convex_hull(bm, input=bm.verts[:])["geom"]
    middle = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
    planes = []
    for f in (g for g in hull if isinstance(g, bmesh.types.BMFace) and g.calc_area() > 1e-9):
        n = f.normal if f.normal.dot(f.calc_center_median() - middle) > 0 else -f.normal
        planes.append((*n, -n.dot(f.verts[0].co)))
    bm.free()
    planes = np.array(planes)
    return lambda points: (np.asarray(points) @ planes[:, :3].T + planes[:, 3]).max(1)


def bunch_solid():
    """The gathered foot of the sea lettuce, as thick as a fist can squeeze it."""
    height = (-0.046, -0.030, -0.010, 0.004, 0.018, 0.032)
    radius = (0.010, 0.0105, 0.0115, 0.014, 0.022, 0.034)

    def distance(points):
        p = np.asarray(points)
        return np.maximum(np.hypot(p[:, 0], p[:, 2]) - np.interp(p[:, 1], height, radius), height[0] - p[:, 1])
    return distance


def view(place, pitch=0.0, lean=0.0):
    """A pose in camera space, as DiverArms makes it (metres, radians)."""
    return Matrix.Translation(place) @ Matrix.Rotation(lean, 4, 'Z') @ Matrix.Rotation(pitch, 4, 'X')


def eat_view(kind, i):
    n = numbers(r'const EAT_POSES := \{.*?"%s": \[(.*?)\]' % kind)[4 * i:4 * i + 4]
    return view(n[:3], n[3])


# For each thing: its solid; where the finger pads press ([None]: anywhere); how
# the fingers rest ([spread, curl 1, 2, 3], and [opposition, spread, curl 1, 2, 3]
# for the thumb); and where the arm has to be comfortable: (pose in the view,
# degrees the wrist may bend, weight).
THINGS = {
    "mask": lambda: (
        mask_solid(runpy.run_path(os.path.join(ROOT, "tools", "blender", "make_gear.py"))),
        # the fingertips on the front of the frame, the thumb on the skirt
        {"index": (0.070, 0.022, -0.012), "middle": (0.070, 0.000, -0.012), "ring": (0.071, -0.018, -0.012),
         "pinky": None, "thumb": (0.090, 0.010, 0.046)},
        {"index": (0.0, 0.5, 0.6, 0.35), "middle": (0.0, 0.55, 0.65, 0.4), "ring": (0.0, 0.65, 0.7, 0.45),
         "pinky": (0.0, 0.75, 0.7, 0.45), "thumb": (0.0, 0.0, 0.0, 0.15, 0.2)},
        # on the face (DiverArms._worn_dist in the default view) and held in front (_mask_pose at u = 2)
        ((view((0, 0, -0.046)), 40.0, 0.0035), (view(numbers(r"const MASK_HELD := Vector3\((.*?)\)"), -0.16), 25.0, 0.006))),
    "oyster": lambda: (
        shell_solid(),
        # it lies on the fingers, and the thumb keeps it there by the right edge
        {"index": None, "middle": None, "ring": None, "pinky": None, "thumb": (0.043, 0.010, -0.006)},
        {"index": (0.0, 0.25, 0.45, 0.3), "middle": (0.0, 0.3, 0.5, 0.35), "ring": (0.0, 0.35, 0.55, 0.35),
         "pinky": (0.05, 0.4, 0.55, 0.35), "thumb": (0.2, 0.1, 0.0, 0.3, 0.3)},
        ((eat_view("oyster", 0), 25.0, 0.006), (eat_view("oyster", 1), 25.0, 0.006))),
    "ulva": lambda: (
        bunch_solid(),
        # a fist round the foot of the bunch, the thumb across the front
        {"index": (-0.004, -0.008, 0.012), "middle": None, "ring": None, "pinky": None, "thumb": (0.004, -0.004, 0.013)},
        {"index": (0.0, 0.9, 1.2, 0.7), "middle": (0.0, 1.0, 1.2, 0.7), "ring": (0.0, 1.05, 1.2, 0.7),
         "pinky": (0.0, 1.1, 1.1, 0.7), "thumb": (0.4, 0.1, 0.1, 0.5, 0.5)},
        ((eat_view("ulva", 0), 25.0, 0.006), (eat_view("ulva", 1), 25.0, 0.006))),
    "visor": lambda: (
        lambda points: -np.asarray(points)[:, 2],   # the glass, between the palm and the eyes
        # the fingers together, flat on it, pointing up; the knuckles at the origin
        {"index": (0.019, 0.066, 0.0), "middle": (0.000, 0.074, 0.0), "ring": (-0.019, 0.066, 0.0),
         "pinky": (-0.037, 0.043, 0.0), "thumb": (0.060, -0.014, 0.0)},
        {f: (0.0,) * (5 if f == "thumb" else 4) for f in FINGERS},
        ((view((0.035, 0.05, -0.145), 0.0, 0.57), 25.0, 0.006), (view((-0.06, -0.01, -0.145), 0.0, 0.93), 25.0, 0.006))),
}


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


def finger_cost(hand, thing, X, f, v):
    """Does not sink, its pad touches where it should, and it looks relaxed."""
    solid, press, rest = thing[:3]
    sink = np.maximum(0.0, -solid(hand.finger(X, f, v, hand.part[f][::2])) - SLACK)
    c = 4.0e5 * float((sink ** 2).sum()) + 60.0 * float(sink.max())
    pad = hand.finger(X, f, v, hand.part[f + "_pad"])
    c += 700.0 * abs(float(np.sort(solid(pad))[:4].mean()) + 0.0004)
    if press[f]:
        c += 45.0 * float(np.linalg.norm(pad.mean(0) - np.array(press[f])))
    for x, n, (lo, hi) in zip(v, rest[f], LIMITS["thumb" if f == "thumb" else "finger"]):
        c += 0.22 * (x - n) ** 2 + 60.0 * max(0.0, lo - x, x - hi) ** 2
    return c if f == "thumb" else c + 0.5 * (v[3] - 0.62 * v[2]) ** 2   # the last two joints share a tendon


def fit_finger(hand, thing, X, f, v, tries, rng, step):
    best, s = finger_cost(hand, thing, X, f, v), np.full(len(v), step)
    for i in range(tries):
        d = rng.normal(size=len(v)) * s
        if i % 3 == 0:   # one joint on its own
            d *= 1.6 * (np.arange(len(v)) == rng.integers(len(v)))
        c = finger_cost(hand, thing, X, f, v + d)
        if c < best:
            v, best = v + d, c
            s = s * 1.12
        else:
            s = np.maximum(s * 0.975, 0.004)
    return v, best


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = dict(a.lstrip("-").partition("=")[::2] for a in args if a.startswith("-"))
    name = next((a for a in args if a in THINGS), "mask")
    thing = THINGS[name]()
    solid, _, _, poses = thing
    hand = Hand()
    now = numbers(r'const GRIPS := \{.*?"%s": \[(.*?\]\])\]' % name)
    wrist0, fwd0, up0 = (Vector(now[i:i + 3]) for i in (0, 3, 6))
    fingers = {f: np.array(now[9 + 4 * i:9 + 4 * i + (5 if f == "thumb" else 4)]) for i, f in enumerate(FINGERS)}
    pole = Vector(numbers(r"const GRIP_ELBOW := Vector3\((.*?)\)"))

    def grip(x):   # x: the wrist's shift and turn from where it is now
        q = Quaternion(Vector(x[3:]).normalized(), Vector(x[3:]).length) if np.any(x[3:]) else Quaternion()
        return wrist0 + Vector(x[:3]), (q @ fwd0).normalized(), (q @ up0).normalized()

    def whole(x, start, tries, step):
        g = grip(x)
        X, total, out = hand.place(*g), 0.0, {}
        for f in FINGERS:
            out[f], c = fit_finger(hand, thing, X, f, start[f], tries, rng, step)
            total += c
        d = solid((hand.rest[hand.part["palm"]][::3] @ X.T)[:, :3])
        total += 4.0e5 * float((np.maximum(0.0, -d - SLACK) ** 2).sum()) + 250.0 * max(0.0, float(np.sort(d)[:6].mean()) - 0.002)
        for m, most, weight in poses:   # comfortable at both ends of the gesture
            total += weight * max(0.0, hand.wrist_bend(m, g[0], g[1], pole) - most) ** 2
        total += 6.0 * float((x[3:] ** 2).sum())   # keeps the look it started with
        return total, out

    def report(x, now):
        g = grip(x)
        X = hand.place(*g)
        sink = {f: 1000.0 * max(0.0, -float(solid(hand.finger(X, f, now[f], hand.part[f])).min())) for f in FINGERS}
        sink["palm"] = 1000.0 * max(0.0, -float(solid((hand.rest[hand.part["palm"]] @ X.T)[:, :3]).min()))
        print("[grip] %s sinks (mm): " % name + ", ".join("%s %.1f" % s for s in sink.items()))
        print("[grip] wrist bend: " + ", ".join("%.0f" % hand.wrist_bend(m, g[0], g[1], pole) for m, _, _ in poses) + " deg")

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
    print('\t"%s": [%s, [%s]],' % (name, ", ".join("Vector3(%.3f, %.3f, %.3f)" % tuple(v) for v in grip(x)),
                                   ", ".join("[%s]" % ", ".join("%.2f" % c for c in fingers[f]) for f in FINGERS)))


if __name__ == "__main__":
    main()
