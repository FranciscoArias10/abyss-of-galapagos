# Shared helpers for the character pipeline (run inside Blender's Python).
# Loads the base body, normalises it (1.80 m tall, feet on z=0, facing +Y,
# which is Godot's forward -Z after glTF export) and measures the joints from
# the mesh itself so the armature fits this body.
import bpy, os, math
import numpy as np
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets", "characters", "base_male", "source")
HEIGHT = 1.80


def load_body():
    """Body + eyes meshes from the source .blend (mesh data only: no scripts,
    objects or settings are loaded from it). The OBJ export of this model lost
    its UVs, the .blend keeps them."""
    import bmesh
    bpy.ops.wm.read_factory_settings(use_empty=True)
    with bpy.data.libraries.load(os.path.join(SRC, "base_male.blend"), link=False) as (src, dst):
        dst.meshes = list(src.meshes)
    meshes = sorted(dst.meshes, key=lambda m: -len(m.vertices))
    body_me, eye_me = meshes[0], meshes[1]
    V = np.array([v.co for v in body_me.vertices])
    E = np.array([v.co for v in eye_me.vertices])
    lo, hi = V.min(0), V.max(0)
    up = int(np.argmax(hi - lo))
    mid = (lo + hi) / 2
    if E.mean(0)[up] < mid[up]:
        sign_up = -1.0
    else:
        sign_up = 1.0
    others = [i for i in range(3) if i != up]
    # the eyes sit in front of the head: that horizontal axis is "forward"
    fwd = max(others, key=lambda i: abs(E.mean(0)[i] - mid[i]))
    side = [i for i in others if i != fwd][0]
    sign_fwd = 1.0 if E.mean(0)[fwd] > mid[fwd] else -1.0
    s = HEIGHT / (hi[up] - lo[up])

    def remap(P):
        P = (P - mid) * s
        # x = right, y = forward (+Y faces Godot's -Z), z = up
        out = np.stack([P[:, side], P[:, fwd] * sign_fwd, P[:, up] * sign_up], 1)
        return out

    objs = []
    for me, name in ((body_me, "Body"), (eye_me, "Eyes")):
        P = remap(np.array([v.co for v in me.vertices]))
        for v, p in zip(me.vertices, P):
            v.co = Vector(p)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        objs.append(ob)
    body, eyes = objs
    zmin = min(np.array([v.co for v in body.data.vertices])[:, 2].min(), 0.0)
    Vb = np.array([v.co for v in body.data.vertices])
    zmin = Vb[:, 2].min()
    for ob in objs:
        for v in ob.data.vertices:
            v.co.z -= zmin
    # handedness: the body's right side must be +X (facing +Y). The source may
    # be mirrored by the axis swap; if so, flip X and the face winding.
    det = np.linalg.det(np.eye(3)[[side, fwd, up]] * np.array([[1], [sign_fwd], [sign_up]]))
    for ob in objs:
        me = ob.data
        bm = bmesh.new()
        bm.from_mesh(me)
        if det < 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0002)
        bm.to_mesh(me)
        bm.free()
        me.update()
    for ob in objs:
        ob.data.name = ob.name
    return body, eyes


def verts(obj):
    return np.array([v.co for v in obj.data.vertices])


def _centroid(V, mask, fallback):
    return V[mask].mean(0) if mask.sum() > 3 else np.array(fallback)


def measure(obj):
    """Joint positions (metres) measured from the body mesh. Keys use .L/.R
    where L is the character's left (-X; the body faces +Y)."""
    V = verts(obj)
    H = V[:, 2].max()
    x, y, z = V[:, 0], V[:, 1], V[:, 2]
    J = {}

    def band(z0, dz=0.008 * H):
        return np.abs(z - z0) < dz

    torso = np.abs(x) < 0.11 * H
    for name, f in (("hips", 0.53), ("spine", 0.60), ("chest", 0.70), ("neck", 0.835), ("head", 0.875)):
        c = _centroid(V, band(f * H) & torso, (0, 0, f * H))
        J[name] = np.array([0.0, c[1], f * H])
    J["head_end"] = np.array([0.0, J["head"][1], H])
    for side, s in (("R", 1.0), ("L", -1.0)):
        leg = (x * s > 0.008 * H) & (np.abs(x) < 0.16 * H)
        hip = _centroid(V, band(0.47 * H) & leg, (s * 0.05 * H, 0, 0.47 * H))
        J["thigh." + side] = np.array([hip[0], hip[1], 0.515 * H])
        J["shin." + side] = _centroid(V, band(0.285 * H) & leg, (s * 0.05 * H, 0, 0.285 * H))
        ank = _centroid(V, band(0.05 * H, 0.006 * H) & leg, (s * 0.05 * H, 0, 0.05 * H))
        J["foot." + side] = np.array([ank[0], ank[1], 0.045 * H])
        sole = (z < 0.03 * H) & (x * s > 0.0) & (np.abs(x) < 0.16 * H)
        tip = V[sole][np.argmax(V[sole][:, 1])]
        J["toe." + side] = np.array([ank[0] + (tip[0] - ank[0]) * 0.7, ank[1] + (tip[1] - ank[1]) * 0.72, 0.018 * H])
        J["toe_end." + side] = np.array([tip[0], tip[1], 0.015 * H])
        # arm: shoulder from the deltoid's outer edge, fingertip = lowest arm vertex
        top = band(0.805 * H, 0.012 * H) & (x * s > 0)
        xo = np.abs(x[top]).max()
        sh = np.array([s * (xo - 0.035 * H), _centroid(V, top & (np.abs(x) > xo - 0.06 * H), (0, 0, 0))[1], 0.805 * H])
        J["shoulder." + side] = np.array([s * 0.02 * H, sh[1], 0.815 * H])
        J["upper_arm." + side] = sh
        arm = (x * s > 0.17 * H) & (z < 0.62 * H)
        tipi = np.argmin(np.where(arm, z, 1e9))
        T = V[tipi]
        d = (T - sh) / np.linalg.norm(T - sh)
        L = np.linalg.norm(T - sh)
        near = np.linalg.norm(np.cross(V - sh, d), axis=1) < 0.06 * H
        proj = (V - sh) @ d

        def along(t, w=0.008 * H):
            return _centroid(V, near & (np.abs(proj - t) < w) & (x * s > 0.1 * H), sh + d * t)
        wrist_t = L - 0.108 * H
        J["hand." + side] = along(wrist_t)
        J["forearm." + side] = along(wrist_t * 0.186 / (0.186 + 0.146))
        J["arm_tip." + side] = T
    J["H"] = H
    return J


def _kmeans1d(v, k, iters=40):
    c = np.quantile(v, (np.arange(k) + 0.5) / k)
    for _ in range(iters):
        lab = np.argmin(np.abs(v[:, None] - c[None, :]), 1)
        c = np.array([v[lab == i].mean() if (lab == i).any() else c[i] for i in range(k)])
    return lab, c


def measure_hand(obj, J, side):
    """Finger chains for one hand: {finger: [4 points]} from knuckle to tip.
    Fingers separate along the hand's lateral axis past the webbing; the thumb
    sticks out toward the body (along the palm normal)."""
    s = 1.0 if side == "R" else -1.0
    V = verts(obj)
    W = J["hand." + side]
    T = J["arm_tip." + side]
    hl = np.linalg.norm(T - W)
    a = (T - W) / hl
    n0 = np.array([-s, 0.0, 0.0])          # palm faces the thigh in the A-pose
    n0 = n0 - a * (n0 @ a)
    n0 /= np.linalg.norm(n0)
    l = np.cross(a, n0)
    if l[1] < 0:
        l = -l                             # lateral axis points forward (index side)
    rel = V - W
    t = rel @ a / hl
    lat = rel @ l
    nn = rel @ n0
    inhand = (t > -0.05) & (t < 1.05) & (np.linalg.norm(np.cross(rel, a), axis=1) < 0.08)

    def P(tt, la, no):
        return W + a * tt * hl + l * la + n0 * no

    out = {}
    thumb = inhand & (nn > 0.022) & (t > 0.15) & (t < 0.8)
    fing = inhand & (t > 0.64) & ~thumb
    lab, cen = _kmeans1d(lat[fing], 4)
    order = np.argsort(-cen)               # most forward first: index, middle, ring, pinky
    idx = np.where(fing)[0]
    names = ["index", "middle", "ring", "pinky"]
    mcp_t = {"index": 0.52, "middle": 0.53, "ring": 0.52, "pinky": 0.49}
    for rank, ci in enumerate(order):
        f = names[rank]
        sel = idx[lab == ci]
        tip_t = t[sel].max()
        # centre line of the finger: least-squares lateral / normal vs t
        A = np.stack([t[sel], np.ones(len(sel))], 1)
        kl = np.linalg.lstsq(A, lat[sel], rcond=None)[0]
        kn = np.linalg.lstsq(A, nn[sel], rcond=None)[0]
        m0 = mcp_t[f]
        L = tip_t - m0
        pts = []
        for fr in (0.0, 0.45, 0.75, 1.0):
            tt = m0 + L * fr
            if fr == 1.0:
                tt -= 0.01
            pts.append(P(tt, kl[0] * tt + kl[1], kn[0] * tt + kn[1] if fr > 0 else nn[inhand & (np.abs(t - tt) < 0.03)].mean()))
        out[f] = pts
    th = np.where(thumb)[0]
    d0 = np.linalg.norm(V[th] - W, axis=1)
    tip = V[th][np.argmax(d0)]
    base = P(0.12, 0.012, 0.012)
    pts = []
    for fr in (0.0, 0.4, 0.72, 1.0):
        p = base + (tip - base) * fr
        if 0.0 < fr < 1.0:
            near = th[np.linalg.norm(V[th] - p, axis=1) < 0.018]
            if len(near) > 3:
                p = V[near].mean(0)
        pts.append(p if fr < 1.0 else p - (tip - base) / np.linalg.norm(tip - base) * 0.008)
    out["thumb"] = pts
    return out, n0, l


def build_rig(J, hands):
    """The diver armature (51 bones). Shared by make_character.py and
    make_animations.py so animations are made on exactly the same skeleton."""
    arm_data = bpy.data.armatures.new("DiverRig")
    rig = bpy.data.objects.new("Armature", arm_data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones


    def bone(name, head, tail, parent=None, connect=False):
        b = eb.new(name)
        b.head = Vector(tuple(head))
        b.tail = Vector(tuple(tail))
        if parent:
            b.parent = eb[parent]
            b.use_connect = connect
        return b


    bone("hips", J["hips"], J["spine"])
    bone("spine", J["spine"], J["chest"], "hips", True)
    bone("chest", J["chest"], J["neck"], "spine", True)
    bone("neck", J["neck"], J["head"], "chest", True)
    bone("head", J["head"], J["head_end"], "neck", True)
    for s in ("L", "R"):
        bone("shoulder." + s, J["shoulder." + s], J["upper_arm." + s], "chest")
        bone("upper_arm." + s, J["upper_arm." + s], J["forearm." + s], "shoulder." + s, True)
        bone("forearm." + s, J["forearm." + s], J["hand." + s], "upper_arm." + s, True)
        fingers, n0, lat = hands[s]
        bone("hand." + s, J["hand." + s], fingers["middle"][0], "forearm." + s, True)
        for f, pts in fingers.items():
            parent = "hand." + s
            for i in range(3):
                n = "%s_%d.%s" % (f, i + 1, s)
                bone(n, pts[i], pts[i + 1], parent, i > 0)
                parent = n
        bone("thigh." + s, J["thigh." + s], J["shin." + s], "hips")
        bone("shin." + s, J["shin." + s], J["foot." + s], "thigh." + s, True)
        bone("foot." + s, J["foot." + s], J["toe." + s], "shin." + s, True)
        bone("toe." + s, J["toe." + s], J["toe_end." + s], "foot." + s, True)
    # rolls: z axis of every bone points to the back of the body part (glTF keeps
    # them; Godot derives its own frames, this only keeps Blender tidy)
    bpy.ops.armature.select_all(action="SELECT")
    bpy.ops.armature.calculate_roll(type="GLOBAL_NEG_Y")
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig
