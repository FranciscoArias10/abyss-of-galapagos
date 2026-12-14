# Retargets Mixamo animations onto the diver's skeleton.
#   blender --background --factory-startup --python tools/blender/make_animations.py
#
# Input: the FBX files downloaded from Mixamo ("Without Skin", 30 fps) in
# animation/ at the project root. They are NOT committed (Mixamo's licence lets
# us ship them inside the game, not redistribute the raw files): see .gitignore.
# Output: assets/characters/diver/anims.glb, one animation per clip, on a
# skeleton rebuilt exactly like make_character.py builds it, so the tracks fit
# diver.glb's Skeleton3D in Godot.
#
# Retargeting: both skeletons are compared in world space. For every bone the
# source rest pose is first swung so each bone points like the diver's rest
# bone (this absorbs T-pose vs A-pose and different proportions); the source's
# rotation away from that aligned rest is then applied to the diver's rest
# bone. Bone directions therefore match the motion capture exactly, while
# lengths stay the diver's own. The hips carry the root motion, scaled by the
# ratio of hip heights; loops are made in place (their forward drift removed)
# so the game moves the character itself.
import bpy, os, sys, math
from mathutils import Matrix, Vector, Quaternion
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from character_common import *

SRC_DIR = os.path.join(ROOT, "animation")
OUT = os.path.join(ROOT, "assets", "characters", "diver", "anims.glb")

# id: (file, loop)
CLIPS = {
    "idle":        ("Idle.fbx", True),
    "idle_sad":    ("Sad Idle.fbx", True),
    "walk":        ("Walking.fbx", True),
    "run":         ("Running.fbx", True),
    "run_alt":     ("Running (1).fbx", True),
    "run_back":    ("Running Backward.fbx", True),
    "turn_180":    ("Walking Turn 180.fbx", False),
    "swim":        ("Swimming.fbx", True),
    "tread":       ("Treading Water.fbx", True),
    "swim_to_edge": ("Swimming To Edge.fbx", False),
    "climb":       ("Climbing.fbx", False),
    "climb_up":    ("Climbing (1).fbx", False),
    "pick_up":     ("Picking Up.fbx", False),
    "stand_up":    ("Standing Up.fbx", False),
    "stand_up_alt": ("Stand Up.fbx", False),
    "struggle":    ("Hold Off Assailant.fbx", True),
    "die":         ("Walking To Dying.fbx", False),
}

MAP = {"hips": "Hips", "spine": "Spine1", "chest": "Spine2", "neck": "Neck", "head": "Head"}
for s, S in (("L", "Left"), ("R", "Right")):
    MAP.update({
        "shoulder." + s: S + "Shoulder", "upper_arm." + s: S + "Arm", "forearm." + s: S + "ForeArm",
        "hand." + s: S + "Hand", "thigh." + s: S + "UpLeg", "shin." + s: S + "Leg",
        "foot." + s: S + "Foot", "toe." + s: S + "ToeBase",
    })
    for f, F in (("thumb", "Thumb"), ("index", "Index"), ("middle", "Middle"), ("ring", "Ring"), ("pinky", "Pinky")):
        for i in (1, 2, 3):
            MAP["%s_%d.%s" % (f, i, s)] = "%sHand%s%d" % (S, F, i)

# Mixamo characters face -Y in Blender, the diver faces +Y
TURN = Matrix.Rotation(math.pi, 4, "Z")

# ------------------------------------------------------------------ target rig
body, eyes = load_body()
J = measure(body)
hands = {s: measure_hand(body, J, s) for s in ("L", "R")}
rig = build_rig(J, hands)
for ob in (body, eyes):
    bpy.data.objects.remove(ob)
scene = bpy.context.scene
scene.render.fps = 30

# a tiny skinned mesh so glTF exports the bones as a skin (Godot then makes a
# Skeleton3D with the same path as in diver.glb): one triangle per bone
import bmesh
me = bpy.data.meshes.new("AnimSkin")
skin = bpy.data.objects.new("AnimSkin", me)
scene.collection.objects.link(skin)
bm = bmesh.new()
groups = []
for b in rig.data.bones:
    h = b.head_local
    vs = [bm.verts.new(h + Vector(d)) for d in ((0, 0, 0), (0.002, 0, 0), (0, 0, 0.002))]
    bm.faces.new(vs)
    groups.append(b.name)
bm.to_mesh(me)
bm.free()
for i, name in enumerate(groups):
    g = skin.vertex_groups.new(name=name)
    g.add([i * 3, i * 3 + 1, i * 3 + 2], 1.0, "REPLACE")
skin.parent = rig
skin.modifiers.new("Armature", "ARMATURE").object = rig

tbones = rig.data.bones
order = []                      # parents before children


def walk(b):
    order.append(b.name)
    for c in b.children:
        walk(c)


for b in tbones:
    if b.parent is None:
        walk(b)
T_REST = {n: rig.matrix_world @ tbones[n].matrix_local for n in order}
T_DIR = {n: (tbones[n].tail_local - tbones[n].head_local).normalized() for n in order}
for pb in rig.pose.bones:
    pb.rotation_mode = "QUATERNION"
t_hip_h = tbones["hips"].head_local.z


def rot(m):
    return m.to_3x3().normalized().to_quaternion()


def retarget(cid, fname, loop):
    path = os.path.join(SRC_DIR, fname)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path, automatic_bone_orientation=False)
    new = [o for o in bpy.data.objects if o not in before]
    src = [o for o in new if o.type == "ARMATURE"][0]
    sact = src.animation_data.action
    f0, f1 = int(sact.frame_range[0]), int(sact.frame_range[1])
    prefix = src.data.bones[0].name.split(":")[0] + ":"
    sb = lambda n: prefix + n
    # source rest, turned to face +Y
    S_REST = {}
    SWING = {}
    for t, s in MAP.items():
        b = src.data.bones.get(sb(s))
        if b is None:
            continue
        m = TURN @ src.matrix_world @ b.matrix_local
        S_REST[t] = rot(m)
        tail = TURN @ src.matrix_world @ b.tail_local
        head = TURN @ src.matrix_world @ b.head_local
        sdir = (tail - head).normalized()
        SWING[t] = sdir.rotation_difference(T_DIR[t])
    hb = src.data.bones[sb("Hips")]
    s_hip_h = (TURN @ src.matrix_world @ hb.head_local).z
    scale = t_hip_h / s_hip_h
    # sample the source
    frames = list(range(f0, f1 + 1))
    hip_pos = []
    rots = []
    for f in frames:
        scene.frame_set(f)
        r = {}
        for t in S_REST:
            pm = TURN @ src.matrix_world @ src.pose.bones[sb(MAP[t])].matrix
            # rotation away from the aligned rest, applied to the diver's rest
            delta = rot(pm) @ (SWING[t] @ S_REST[t]).inverted()
            r[t] = delta @ rot(T_REST[t])
        rots.append(r)
        hip_pos.append((TURN @ src.matrix_world @ src.pose.bones[sb("Hips")].head) * scale)
    # root motion: start at the origin; loops lose their horizontal drift
    p0, pn = hip_pos[0].copy(), hip_pos[-1].copy()
    n = len(frames)
    for i in range(n):
        u = i / max(n - 1, 1)
        d = hip_pos[i] - p0
        if loop:
            d -= (pn - p0) * u
        hip_pos[i] = Vector((d.x, d.y, hip_pos[i].z))
    # write keyframes on the diver rig
    act = bpy.data.actions.new(cid)
    rig.animation_data_create()
    rig.animation_data.use_nla = False     # earlier clips must not play over this one
    rig.animation_data.action = act
    pbs = rig.pose.bones
    for i, f in enumerate(frames):
        M = {}
        for name in order:
            rest = T_REST[name]
            bone = tbones[name]
            if bone.parent is None:
                base = rest
                pos = Vector((hip_pos[i].x, hip_pos[i].y, hip_pos[i].z))
            else:
                base = M[bone.parent.name] @ T_REST[bone.parent.name].inverted() @ rest
                pos = base.translation
            q = rots[i].get(name)
            if q is None:       # unmapped: keep its rest relative to the parent
                q = rot(base)
            M[name] = Matrix.Translation(pos) @ q.to_matrix().to_4x4()
            basis = base.inverted() @ M[name]
            pb = pbs[name]
            pb.rotation_quaternion = basis.to_quaternion()
            pb.keyframe_insert("rotation_quaternion", frame=f - f0)
            if bone.parent is None:
                pb.location = basis.translation
                pb.keyframe_insert("location", frame=f - f0)
    # keep it on an NLA track (one glTF animation per track)
    tr = rig.animation_data.nla_tracks.new()
    tr.name = cid
    tr.strips.new(cid, 0, act)
    rig.animation_data.action = None
    for o in new:
        bpy.data.objects.remove(o)
    print("clip", cid, "frames", n, "loop", loop, "hip scale %.3f" % scale)


for cid, (fname, loop) in CLIPS.items():
    if os.path.exists(os.path.join(SRC_DIR, fname)):
        retarget(cid, fname, loop)
    else:
        print("missing", fname)
rig.animation_data.use_nla = True
for pb in rig.pose.bones:
    pb.rotation_quaternion = Quaternion()
    pb.location = Vector()

bpy.ops.object.select_all(action="DESELECT")
rig.select_set(True)
skin.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True,
                          export_skins=True, export_animations=True, export_animation_mode="NLA_TRACKS",
                          export_force_sampling=True, export_frame_step=1, export_materials="NONE",
                          export_vertex_color="NONE", export_yup=True)
print("exported", OUT)
