# Builds the playable diver character for Godot from the base body mesh.
#   blender --background --factory-startup --python tools/blender/make_character.py -- [--preview] [--nobake]
#
# Output (assets/characters/diver/):
#   diver.glb        armature + one skinned mesh per piece: Body, Eyes and the
#                    clothing items (Shorts, Wetsuit, Gloves, Boots). Every
#                    piece shares the same skeleton, so clothing can be put on
#                    and taken off independently (see scripts/diver_character.gd).
#   *_albedo.png / *_normal.png / *_rough.png   baked maps per piece.
# UV2.x holds the body region (0 head, 1 torso, 2 upper arm,
# 3 forearm, 4 hand, 5 thigh, 6 shin, 7 foot) so the game can hide the parts of
# the body covered by clothing, and everything but the arms in first person.
import bpy, bmesh, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from character_common import *

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = "--preview" in argv
BAKE = "--nobake" not in argv
OUT = os.path.join(ROOT, "assets", "characters", "diver")
PREV = argv[argv.index("--previews") + 1] if "--previews" in argv else OUT
os.makedirs(OUT, exist_ok=True)

body, eyes = load_body()
for ob in (body, eyes):
    ob.data.validate()
    for p in ob.data.polygons:
        p.use_smooth = True
J = measure(body)
hands = {s: measure_hand(body, J, s) for s in ("L", "R")}
scene = bpy.context.scene

# ------------------------------------------------------------------ armature
arm_data = bpy.data.armatures.new("DiverRig")
rig = bpy.data.objects.new("Armature", arm_data)
scene.collection.objects.link(rig)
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
print("bones:", len(arm_data.bones))

# ------------------------------------------------------------------ skinning
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True)
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
vg = {g.index: g.name for g in body.vertex_groups}
used = set()
for v in body.data.vertices:
    for g in v.groups:
        if g.weight > 0.05:
            used.add(vg[g.group])
missing = [b.name for b in arm_data.bones if b.name not in used]
print("unweighted bones:", missing)
# eyes follow the head rigidly
eyes.parent = rig
g = eyes.vertex_groups.new(name="head")
g.add(list(range(len(eyes.data.vertices))), 1.0, "REPLACE")
eyes.modifiers.new("Armature", "ARMATURE").object = rig

# ------------------------------------------------------------------ body regions
REGION_OF = {"head": 0, "neck": 0, "hips": 1, "spine": 1, "chest": 1, "shoulder": 1,
             "upper_arm": 2, "forearm": 3, "hand": 4, "thigh": 5, "shin": 6, "foot": 7, "toe": 7}
for f in ("index", "middle", "ring", "pinky", "thumb"):
    REGION_OF[f] = 4


def region_for(name):
    base = name.split(".")[0]
    return REGION_OF.get(base.split("_")[0] if base.split("_")[0] in ("index", "middle", "ring", "pinky", "thumb") else base, 1)


def vertex_regions(obj):
    names = {g.index: g.name for g in obj.vertex_groups}
    out = []
    for v in obj.data.vertices:
        best, bw = "chest", -1.0
        for g in v.groups:
            if g.weight > bw and names[g.group] in arm_data.bones:
                best, bw = names[g.group], g.weight
        out.append(region_for(best))
    return out


def write_regions(obj, regions):
    """Region id in a second UV map (glTF TEXCOORD_1 -> Godot UV2.x = id + 0.5):
    UVs reach Godot untouched, unlike vertex colours."""
    me = obj.data
    if "Region" in me.uv_layers:
        me.uv_layers.remove(me.uv_layers["Region"])
    main = me.uv_layers[0]
    lay = me.uv_layers.new(name="Region")
    for loop in me.loops:
        lay.data[loop.index].uv = (regions[loop.vertex_index] + 0.5, 0.5)
    me.uv_layers.active = main
    main.active_render = True


body_regions = vertex_regions(body)
write_regions(body, body_regions)
write_regions(eyes, [0] * len(eyes.data.vertices))
print("region counts:", [body_regions.count(i) for i in range(8)])

# ------------------------------------------------------------------ clothing
body_normals = [v.normal.copy() for v in body.data.vertices]
GARMENTS = {}


def garment(name, offset, keep_face, cuts=()):
    """Copy of the body limited to the faces keep_face(face, regions) accepts,
    pushed out along the body normals; inherits UVs, weights and regions."""
    bpy.ops.object.select_all(action="DESELECT")
    ob = body.copy()
    ob.data = body.data.copy()
    ob.name = name
    ob.data.name = name
    scene.collection.objects.link(ob)
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    drop = [f for f in bm.faces if not keep_face(f, [body_regions[v.index] for v in f.verts], [bm.verts[v.index].co for v in f.verts])]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    # clean straight hems: cut along planes, drop what lies outside
    for co, no in cuts:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=Vector(co), plane_no=Vector(no), clear_outer=True)
    for v in list(bm.verts):
        if not v.link_faces:
            bm.verts.remove(v)
    bm.to_mesh(me)
    bm.free()
    # offset after deletion: vertex indices changed, so match by position
    kd = __import__("mathutils").kdtree.KDTree(len(body.data.vertices))
    for i, v in enumerate(body.data.vertices):
        kd.insert(v.co, i)
    kd.balance()
    for v in me.vertices:
        _, i, _ = kd.find(v.co)
        v.co = v.co + body_normals[i] * offset
    me.update()
    write_regions(ob, vertex_regions(ob))
    GARMENTS[name] = ob
    return ob


def covers(regs, wanted):
    return any(r in wanted for r in regs)


garment("Shorts", 0.0025, lambda f, regs, cos: covers(regs, {1, 5}) and 0.77 < sum(c.z for c in cos) / len(cos) < 1.05,
        [((0, 0, 1.02), (0, 0, 1)), ((0, 0, 0.80), (0, 0, -1))])
neck_cut = J["neck"][2] + 0.03
garment("Wetsuit", 0.0035, lambda f, regs, cos: covers(regs, {0, 1, 2, 3, 5, 6}) and sum(c.z for c in cos) / len(cos) < neck_cut + 0.03,
        [((0, 0, neck_cut), (0, 0, 1))])
garment("Gloves", 0.0045, lambda f, regs, cos: covers(regs, {4}))
garment("Boots", 0.0045, lambda f, regs, cos: covers(regs, {7}) or (covers(regs, {6}) and sum(c.z for c in cos) / len(cos) < 0.16))
print("garments:", {k: len(o.data.vertices) for k, o in GARMENTS.items()})

# ------------------------------------------------------------------ materials (procedural, then baked)


class NodeKit:
    def __init__(self, mat):
        mat.use_nodes = True
        self.nt = mat.node_tree
        self.N = self.nt.nodes
        self.L = self.nt.links
        for n in list(self.N):
            self.N.remove(n)
        self.out = self.N.new("ShaderNodeOutputMaterial")
        self.bsdf = self.N.new("ShaderNodeBsdfPrincipled")
        self.link(self.bsdf.outputs["BSDF"], self.out.inputs["Surface"])
        self.tc = self.N.new("ShaderNodeTexCoord")
        self.geo = self.N.new("ShaderNodeNewGeometry")
        self.pos = self.sep(self.tc.outputs["Object"])
        self.nrm = self.sep(self.geo.outputs["Normal"])

    def link(self, a, b):
        self.L.new(a, b)

    def sep(self, v):
        s = self.N.new("ShaderNodeSeparateXYZ")
        self.link(v, s.inputs["Vector"])
        return s

    def math(self, op, a=None, b=None):
        m = self.N.new("ShaderNodeMath")
        m.operation = op
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                m.inputs[i].default_value = v
            else:
                self.link(v, m.inputs[i])
        return m.outputs[0]

    def mix(self, fac, a, b):
        m = self.N.new("ShaderNodeMix")
        m.data_type = "RGBA"
        if isinstance(fac, (int, float)):
            m.inputs["Factor"].default_value = fac
        else:
            self.link(fac, m.inputs["Factor"])
        for sock, v in ((m.inputs[6], a), (m.inputs[7], b)):
            if isinstance(v, tuple):
                sock.default_value = v
            else:
                self.link(v, sock)
        return m.outputs[2]

    def mixf(self, fac, a, b):
        m = self.N.new("ShaderNodeMix")
        m.data_type = "FLOAT"
        for sock, v in ((m.inputs["Factor"], fac), (m.inputs[2], a), (m.inputs[3], b)):
            if isinstance(v, (int, float)):
                sock.default_value = v
            else:
                self.link(v, sock)
        return m.outputs[0]

    def ramp(self, fac, lo, hi):
        """smoothstep(lo, hi, fac)"""
        m = self.N.new("ShaderNodeMapRange")
        m.interpolation_type = "SMOOTHSTEP"
        self.link(fac, m.inputs["Value"])
        m.inputs["From Min"].default_value = lo
        m.inputs["From Max"].default_value = hi
        return m.outputs[0]

    def noise(self, scale, detail=2.0):
        n = self.N.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        self.link(self.tc.outputs["Object"], n.inputs["Vector"])
        return n.outputs["Fac"]

    def voronoi(self, scale):
        n = self.N.new("ShaderNodeTexVoronoi")
        n.inputs["Scale"].default_value = scale
        self.link(self.tc.outputs["Object"], n.inputs["Vector"])
        return n.outputs["Distance"]

    def finish(self, color, rough, height, strength=0.4, dist=0.0008, normal_img=None):
        self.link(color, self.bsdf.inputs["Base Color"])
        if isinstance(rough, (int, float)):
            self.bsdf.inputs["Roughness"].default_value = rough
        else:
            self.link(rough, self.bsdf.inputs["Roughness"])
        bump = self.N.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = strength
        bump.inputs["Distance"].default_value = dist
        self.link(height, bump.inputs["Height"])
        if normal_img is not None:
            tn = self.N.new("ShaderNodeTexImage")
            tn.image = normal_img
            tn.image.colorspace_settings.name = "Non-Color"
            nm = self.N.new("ShaderNodeNormalMap")
            self.link(tn.outputs["Color"], nm.inputs["Color"])
            self.link(nm.outputs["Normal"], bump.inputs["Normal"])
        self.link(bump.outputs["Normal"], self.bsdf.inputs["Normal"])


def mat_skin():
    m = bpy.data.materials.new("Skin")
    k = NodeKit(m)
    blotch = k.noise(18.0, 4.0)
    tone = k.mix(k.ramp(blotch, 0.35, 0.75), (0.56, 0.36, 0.26, 1), (0.62, 0.42, 0.31, 1))
    # warmer knuckles / knees / elbows / face
    red = k.ramp(k.noise(6.0, 2.0), 0.55, 0.8)
    tone = k.mix(k.math("MULTIPLY", red, 0.35), tone, (0.62, 0.30, 0.24, 1))
    pores = k.voronoi(900.0)
    k.finish(tone, k.math("ADD", 0.48, k.math("MULTIPLY", blotch, 0.12)), k.math("MULTIPLY", pores, 0.25), 0.15, 0.0003,
             bpy.data.images.load(os.path.join(SRC, "base_male_normal.png")))
    return m


def mat_neoprene(base, panel, seam=True, knit_scale=420.0):
    m = bpy.data.materials.new("Neoprene")
    k = NodeKit(m)
    side = k.ramp(k.math("ABSOLUTE", k.nrm.outputs["X"]), 0.55, 0.75)
    col = k.mix(side, base, panel)
    if seam:
        band = k.math("LESS_THAN", k.math("ABSOLUTE", k.math("SUBTRACT", k.math("ABSOLUTE", k.nrm.outputs["X"]), 0.65)), 0.012)
        dash = k.math("GREATER_THAN", k.math("SINE", k.math("MULTIPLY", k.pos.outputs["Z"], 1400.0)), 0.3)
        col = k.mix(k.math("MULTIPLY", band, dash), col, (0.17, 0.19, 0.21, 1))
    var = k.math("ADD", 0.85, k.math("MULTIPLY", k.noise(60.0), 0.3))
    col = k.mix(1.0, col, col)
    mul = k.N.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    k.link(col, mul.inputs[6])
    k.link(var, mul.inputs[7])
    knit = k.N.new("ShaderNodeTexWave")
    knit.inputs["Scale"].default_value = knit_scale
    knit.inputs["Distortion"].default_value = 3.0
    k.link(k.tc.outputs["Object"], knit.inputs["Vector"])
    wrink = k.noise(22.0, 6.0)
    h = k.math("ADD", k.math("MULTIPLY", knit.outputs["Fac"], 0.12), k.math("MULTIPLY", wrink, 0.8))
    wet = k.ramp(k.noise(9.0), 0.45, 0.7)
    k.finish(mul.outputs[2], k.math("SUBTRACT", 0.72, k.math("MULTIPLY", wet, 0.4)), h, 0.35, 0.0006)
    return m


def mat_rubber(color, grip_scale=380.0):
    m = bpy.data.materials.new("Rubber")
    k = NodeKit(m)
    dots = k.ramp(k.voronoi(grip_scale), 0.3, 0.15)
    wrink = k.noise(30.0, 5.0)
    col = k.mix(k.math("MULTIPLY", dots, 0.3), color, (0.02, 0.02, 0.022, 1))
    k.finish(col, k.math("SUBTRACT", 0.6, k.math("MULTIPLY", k.ramp(k.noise(9.0), 0.45, 0.7), 0.3)),
             k.math("ADD", k.math("MULTIPLY", dots, 0.6), k.math("MULTIPLY", wrink, 0.6)), 0.35, 0.0006)
    return m


def mat_shorts():
    m = bpy.data.materials.new("Shorts")
    k = NodeKit(m)
    weave = k.N.new("ShaderNodeTexWave")
    weave.inputs["Scale"].default_value = 600.0
    k.link(k.tc.outputs["Object"], weave.inputs["Vector"])
    stripe = k.math("LESS_THAN", k.math("ABSOLUTE", k.math("SUBTRACT", k.math("ABSOLUTE", k.nrm.outputs["X"]), 0.9)), 0.08)
    col = k.mix(stripe, (0.05, 0.17, 0.3, 1), (0.85, 0.45, 0.08, 1))
    k.finish(col, 0.8, k.math("MULTIPLY", weave.outputs["Fac"], 0.3), 0.3, 0.0004)
    return m


MATS = {"Body": mat_skin(), "Shorts": mat_shorts(),
        "Wetsuit": mat_neoprene((0.035, 0.04, 0.05, 1), (0.09, 0.12, 0.16, 1)),
        "Gloves": mat_rubber((0.045, 0.047, 0.052, 1)),
        "Boots": mat_rubber((0.04, 0.04, 0.045, 1), 120.0)}
for name, ob in [("Body", body)] + list(GARMENTS.items()):
    ob.data.materials.clear()
    ob.data.materials.append(MATS[name])
eyes.data.materials.clear()
em = bpy.data.materials.new("Eyes")
ek = NodeKit(em)
ti = ek.N.new("ShaderNodeTexImage")
ti.image = bpy.data.images.load(os.path.join(SRC, "eyes_albedo.png"))
ek.link(ti.outputs["Color"], ek.bsdf.inputs["Base Color"])
eyes.data.materials.append(em)


def bake(ob, name, size):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    nt = ob.data.materials[0].node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = tex
    for kind, btype in (("albedo", "DIFFUSE"), ("normal", "NORMAL"), ("rough", "ROUGHNESS")):
        img = bpy.data.images.new("%s_%s" % (name, kind), size, size, alpha=False)
        if kind != "albedo":
            img.colorspace_settings.name = "Non-Color"
        tex.image = img
        bpy.ops.object.bake(type=btype)
        img.filepath_raw = os.path.join(OUT, "%s_%s.png" % (name.lower(), kind))
        img.file_format = "PNG"
        img.save()
    nt.nodes.remove(tex)


if BAKE:
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    rb = scene.render.bake
    rb.margin = 6
    rb.use_pass_direct = False
    rb.use_pass_indirect = False
    rb.use_pass_color = True
    bake(body, "Body", 2048)
    for name, ob in GARMENTS.items():
        bake(ob, name, 1024 if name != "Wetsuit" else 2048)
    print("baked")

# every garment follows the rig
for ob in GARMENTS.values():
    ob.parent = rig

# ------------------------------------------------------------------ previews
if PREVIEW:
    scene.render.engine = "BLENDER_EEVEE"
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type = "ORTHO"
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 4.0
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(150))
    scene.collection.objects.link(sun)
    w = bpy.data.worlds.new("w")
    w.color = (0.35, 0.38, 0.42)
    scene.world = w
    scene.render.resolution_x = 700
    scene.render.resolution_y = 900

    def shot(fname, loc, look, scale, show):
        for ob in [body, eyes] + list(GARMENTS.values()):
            ob.hide_render = ob.name not in show
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam.data.ortho_scale = scale
        scene.render.filepath = os.path.join(PREV, fname)
        bpy.ops.render.render(write_still=True)

    shot("char_body.png", (0, 4, 0.95), (0, 0, 0.95), 2.0, {"Body", "Eyes", "Shorts"})
    shot("char_suit.png", (0, 4, 0.95), (0, 0, 0.95), 2.0, {"Body", "Eyes", "Wetsuit", "Gloves", "Boots"})
    shot("char_hand.png", (1.5, 0.0, 0.9), (0.45, 0.02, 0.9), 0.34, {"Body", "Eyes", "Shorts"})
    # pose test: bend arm and fingers, knee
    pb = rig.pose.bones
    for s, sg in (("L", -1), ("R", 1)):
        pb["forearm." + s].rotation_mode = "XYZ"
        pb["forearm." + s].rotation_euler = (math.radians(-70), 0, 0)
        for f in ("index", "middle", "ring", "pinky"):
            for i in range(1, 4):
                pb["%s_%d.%s" % (f, i, s)].rotation_mode = "XYZ"
                pb["%s_%d.%s" % (f, i, s)].rotation_euler = (math.radians(-60), 0, 0)
        pb["shin." + s].rotation_mode = "XYZ"
        pb["shin." + s].rotation_euler = (math.radians(50), 0, 0)
    shot("char_pose.png", (3, 3, 1.0), (0, 0, 1.0), 2.1, {"Body", "Eyes", "Wetsuit", "Boots"})
    shot("char_pose_hand.png", (3, 3, 1.0), (0, 0, 1.0), 2.1, {"Body", "Eyes", "Shorts"})
    for b in pb:
        b.rotation_euler = (0, 0, 0)

# ------------------------------------------------------------------ export
bpy.ops.object.select_all(action="DESELECT")
for ob in [rig, body, eyes] + list(GARMENTS.values()):
    ob.hide_render = False
    ob.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "diver.glb"), export_format="GLB", use_selection=True,
                          export_skins=True, export_animations=False, export_materials="NONE",
                          export_vertex_color="NONE", export_yup=True)
import shutil
shutil.copy(os.path.join(SRC, "eyes_albedo.png"), os.path.join(OUT, "eyes_albedo.png"))
print("exported", os.path.join(OUT, "diver.glb"))
