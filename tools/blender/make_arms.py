# Builds the diver's first-person arms in Blender and exports them for Godot.
#   blender --background --factory-startup --python tools/blender/make_arms.py -- <out_dir> [--preview] [--nobake]
# One continuous mesh per arm (skin modifier skeleton -> subdivision), an
# armature with upper arm / forearm / hand and 3-bone fingers, automatic
# weights, and baked textures (wet neoprene suit with panels and seams, rubber
# glove with grip pads, orange wrist seal). Right arm modelled along +Y
# (Godot -Z, forward), palm down; the left arm is its mirror.
import bpy, bmesh, math, os, sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0] if argv else os.path.join(os.getcwd(), "assets", "models"))
PREVIEW = "--preview" in argv
BAKE = "--nobake" not in argv
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ------------------------------------------------------------------ skeleton points
# name: (position, (radius_x, radius_z)) in metres; x = thumb side is -x
P = {
    "shoulder": ((0.0, 0.0, 0.0), (0.060, 0.058)),
    "upper_mid": ((0.0, 0.18, 0.004), (0.058, 0.055)),
    "elbow": ((0.0, 0.36, 0.0), (0.050, 0.047)),
    "fore_a": ((0.0, 0.44, 0.004), (0.052, 0.046)),
    "fore_b": ((0.0, 0.58, 0.002), (0.043, 0.036)),
    "wrist": ((0.0, 0.705, 0.0), (0.037, 0.029)),
    "palm_a": ((0.0, 0.745, -0.002), (0.041, 0.025)),
    "palm_b": ((0.002, 0.795, -0.002), (0.043, 0.022)),
}
FINGERS = {   # knuckle x, segment lengths, radius
    "index": (-0.026, (0.039, 0.025, 0.021), 0.0100),
    "middle": (-0.008, (0.043, 0.028, 0.022), 0.0104),
    "ring": (0.010, (0.040, 0.026, 0.021), 0.0098),
    "pinky": (0.027, (0.032, 0.020, 0.018), 0.0088),
}
KNUCKLE_Y = 0.815
THUMB = [((-0.026, 0.742, -0.012), 0.0140), ((-0.044, 0.768, -0.020), 0.0122),
         ((-0.052, 0.800, -0.024), 0.0110), ((-0.054, 0.826, -0.024), 0.0097)]

verts = []
radii = []
edges = []
index = {}


def add(name, pos, r):
    index[name] = len(verts)
    verts.append(Vector(pos))
    radii.append(r)
    return index[name]


for name in ["shoulder", "upper_mid", "elbow", "fore_a", "fore_b", "wrist", "palm_a", "palm_b"]:
    add(name, *P[name])
chain = ["shoulder", "upper_mid", "elbow", "fore_a", "fore_b", "wrist", "palm_a", "palm_b"]
for a, b in zip(chain, chain[1:]):
    edges.append((index[a], index[b]))

finger_joints = {}
for f, (x, lens, r) in FINGERS.items():
    y = KNUCKLE_Y - (0.006 if f in ("index", "pinky") else 0.0) - (0.004 if f == "pinky" else 0.0)
    pts = [(x, y, -0.002)]
    droop = 0.0
    for i, L in enumerate(lens):
        droop += 0.004 + 0.002 * i   # relaxed, slightly curled
        pts.append((x + (x * 0.06) * (i + 1), pts[-1][1] + L, -0.002 - droop))
    ids = []
    for i, pt in enumerate(pts):
        rr = r * (1.0 - 0.08 * i)
        ids.append(add("%s_%d" % (f, i), pt, (rr * 1.05, rr * 1.0)))
    edges.append((index["palm_b"], ids[0]))
    for a, b in zip(ids, ids[1:]):
        edges.append((a, b))
    finger_joints[f] = pts
ids = []
for i, (pt, r) in enumerate(THUMB):
    ids.append(add("thumb_%d" % i, pt, (r * 1.05, r * 0.92)))
edges.append((index["palm_a"], ids[0]))
for a, b in zip(ids, ids[1:]):
    edges.append((a, b))

mesh = bpy.data.meshes.new("ArmSkin")
mesh.from_pydata([tuple(v) for v in verts], edges, [])
obj = bpy.data.objects.new("Arm_R", mesh)
scene.collection.objects.link(obj)
bpy.context.view_layer.objects.active = obj
obj.select_set(True)

skin = obj.modifiers.new("Skin", "SKIN")
skin.use_smooth_shade = True
skin.branch_smoothing = 0.6
for i, sv in enumerate(mesh.skin_vertices[0].data):
    sv.radius = radii[i]
mesh.skin_vertices[0].data[index["shoulder"]].use_root = True
sub = obj.modifiers.new("Sub", "SUBSURF")
sub.levels = 2
sub.render_levels = 2
bpy.ops.object.modifier_apply(modifier="Skin")
bpy.ops.object.modifier_apply(modifier="Sub")
bpy.ops.object.shade_smooth()
print("mesh verts:", len(obj.data.vertices), "faces:", len(obj.data.polygons))

# ------------------------------------------------------------------ armature
arm_data = bpy.data.armatures.new("ArmRig")
rig = bpy.data.objects.new("Rig_R", arm_data)
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
eb = arm_data.edit_bones


def bone(name, head, tail, parent=None, connect=False):
    b = eb.new(name)
    b.head = Vector(head)
    b.tail = Vector(tail)
    b.roll = 0.0
    if parent:
        b.parent = eb[parent]
        b.use_connect = connect
    return b


bone("upper", P["shoulder"][0], P["elbow"][0])
bone("fore", P["elbow"][0], P["wrist"][0], "upper", True)
bone("hand", P["wrist"][0], (0.0, KNUCKLE_Y, -0.002), "fore", True)
for f, pts in finger_joints.items():
    parent = "hand"
    for i in range(3):
        bone("%s_%d" % (f, i + 1), pts[i], pts[i + 1], parent, i > 0)
        parent = "%s_%d" % (f, i + 1)
parent = "hand"
for i in range(3):
    bone("thumb_%d" % (i + 1), THUMB[i][0], THUMB[i + 1][0], parent, i > 0)
    parent = "thumb_%d" % (i + 1)
bpy.ops.object.mode_set(mode="OBJECT")

# automatic (bone heat) weights
bpy.ops.object.select_all(action="DESELECT")
obj.select_set(True)
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
groups = [g.name for g in obj.vertex_groups]
empty_groups = [g for g in groups if not any(any(vg.group == obj.vertex_groups[g].index and vg.weight > 0.01 for vg in v.groups) for v in obj.data.vertices)]
print("weight groups:", len(groups), "empty:", empty_groups)

# ------------------------------------------------------------------ material
mat = bpy.data.materials.new("DiverSuit")
mat.use_nodes = True
nt = mat.node_tree
N = nt.nodes
L = nt.links
for n in list(N):
    N.remove(n)
out = N.new("ShaderNodeOutputMaterial")
bsdf = N.new("ShaderNodeBsdfPrincipled")
L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
geo = N.new("ShaderNodeNewGeometry")
tc = N.new("ShaderNodeTexCoord")
sep = N.new("ShaderNodeSeparateXYZ")
L.new(tc.outputs["Object"], sep.inputs["Vector"])
nsep = N.new("ShaderNodeSeparateXYZ")
L.new(geo.outputs["Normal"], nsep.inputs["Vector"])


def math_node(op, a=None, b=None, clamp=False):
    m = N.new("ShaderNodeMath")
    m.operation = op
    m.use_clamp = clamp
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            m.inputs[i].default_value = v
        else:
            L.new(v, m.inputs[i])
    return m.outputs[0]


def ramp(fac, stops):
    r = N.new("ShaderNodeValToRGB")
    L.new(fac, r.inputs["Fac"])
    els = r.color_ramp.elements
    while len(els) > 1:
        els.remove(els[-1])
    els[0].position, els[0].color = stops[0]
    for pos, col in stops[1:]:
        e = els.new(pos)
        e.color = col
    r.color_ramp.interpolation = "EASE"
    return r.outputs["Color"]


def mixc(fac, a, b):
    m = N.new("ShaderNodeMix")
    m.data_type = "RGBA"
    L.new(fac, m.inputs["Factor"])
    for sock, v in ((m.inputs[6], a), (m.inputs[7], b)):
        if isinstance(v, tuple):
            sock.default_value = v
        else:
            L.new(v, sock)
    return m.outputs[2]


y = sep.outputs["Y"]
glove = math_node("GREATER_THAN", y, 0.695)                                  # 1 on the glove
seal = math_node("MULTIPLY", math_node("GREATER_THAN", y, 0.683), math_node("LESS_THAN", y, 0.694))
outer = ramp(nsep.outputs["X"], [(0.25, (0, 0, 0, 1)), (0.45, (1, 1, 1, 1))])  # side panel (outer = +x)
suit = mixc(outer, (0.050, 0.058, 0.072, 1), (0.105, 0.135, 0.175, 1))
# stitched seam along the panel edge
seam_band = math_node("LESS_THAN", math_node("ABSOLUTE", math_node("SUBTRACT", nsep.outputs["X"], 0.35)), 0.035)
dash = math_node("GREATER_THAN", math_node("SINE", math_node("MULTIPLY", y, 900.0)), 0.2)
seam = math_node("MULTIPLY", math_node("MULTIPLY", seam_band, dash), math_node("LESS_THAN", y, 0.67))
suit = mixc(seam, suit, (0.24, 0.27, 0.3, 1))
# palm-side grip on the glove
palm_side = math_node("LESS_THAN", nsep.outputs["Z"], -0.35)
glove_col = mixc(palm_side, (0.085, 0.088, 0.095, 1), (0.045, 0.045, 0.05, 1))
col = mixc(glove, suit, glove_col)
col = mixc(seal, col, (0.62, 0.17, 0.02, 1))
# fabric colour variation
noise_c = N.new("ShaderNodeTexNoise")
noise_c.inputs["Scale"].default_value = 60.0
L.new(tc.outputs["Object"], noise_c.inputs["Vector"])
var = math_node("ADD", math_node("MULTIPLY", noise_c.outputs["Fac"], 0.3), 0.85)
colv = N.new("ShaderNodeMix")
colv.data_type = "RGBA"
colv.blend_type = "MULTIPLY"
colv.inputs["Factor"].default_value = 1.0
L.new(col, colv.inputs[6])
L.new(var, colv.inputs[7])
L.new(colv.outputs[2], bsdf.inputs["Base Color"])

# surface relief: fine knit on the suit, grip dots on the palm, soft wrinkles
knit = N.new("ShaderNodeTexWave")
knit.wave_type = "BANDS"
knit.inputs["Scale"].default_value = 420.0
knit.inputs["Distortion"].default_value = 3.0
L.new(tc.outputs["Object"], knit.inputs["Vector"])
dots = N.new("ShaderNodeTexVoronoi")
dots.feature = "F1"
dots.inputs["Scale"].default_value = 380.0
L.new(tc.outputs["Object"], dots.inputs["Vector"])
dot_h = ramp(dots.outputs["Distance"], [(0.15, (1, 1, 1, 1)), (0.3, (0, 0, 0, 1))])
wrinkles = N.new("ShaderNodeTexNoise")
wrinkles.inputs["Scale"].default_value = 22.0
wrinkles.inputs["Detail"].default_value = 6.0
L.new(tc.outputs["Object"], wrinkles.inputs["Vector"])
h_suit = math_node("MULTIPLY", knit.outputs["Fac"], 0.12)
h_grip = math_node("MULTIPLY", math_node("MULTIPLY", N.new("ShaderNodeRGBToBW").outputs[0] if False else dot_h, 1.0), 0.6)
h = mixc(glove, (0, 0, 0, 1), (0, 0, 0, 1))
hs = N.new("ShaderNodeMix")
hs.data_type = "FLOAT"
L.new(math_node("MULTIPLY", glove, palm_side), hs.inputs["Factor"])
L.new(h_suit, hs.inputs[2])
L.new(h_grip, hs.inputs[3])
hsum = math_node("ADD", hs.outputs[0], math_node("MULTIPLY", wrinkles.outputs["Fac"], 0.8))
bump = N.new("ShaderNodeBump")
bump.inputs["Strength"].default_value = 0.35
bump.inputs["Distance"].default_value = 0.0006
L.new(hsum, bump.inputs["Height"])
L.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
# wet patches: glossy; dry fabric matte; rubber in between
wet = N.new("ShaderNodeTexNoise")
wet.inputs["Scale"].default_value = 9.0
L.new(tc.outputs["Object"], wet.inputs["Vector"])
rough = math_node("SUBTRACT", 0.72, math_node("MULTIPLY", ramp(wet.outputs["Fac"], [(0.45, (0, 0, 0, 1)), (0.7, (1, 1, 1, 1))]), 0.4))
rough = math_node("SUBTRACT", rough, math_node("MULTIPLY", glove, 0.12))
L.new(rough, bsdf.inputs["Roughness"])
obj.data.materials.append(mat)

# ------------------------------------------------------------------ bake to textures
if BAKE:
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    size = 1024
    imgs = {}
    for kind in ("albedo", "normal", "rough"):
        img = bpy.data.images.new("arm_" + kind, size, size, alpha=False, float_buffer=False)
        if kind != "albedo":
            img.colorspace_settings.name = "Non-Color"
        imgs[kind] = img
    tex_node = N.new("ShaderNodeTexImage")
    N.active = tex_node
    bake = scene.render.bake
    bake.margin = 8
    # albedo: bake the base colour only
    tex_node.image = imgs["albedo"]
    bake.use_pass_direct = False
    bake.use_pass_indirect = False
    bake.use_pass_color = True
    bpy.ops.object.bake(type="DIFFUSE")
    tex_node.image = imgs["normal"]
    bpy.ops.object.bake(type="NORMAL")
    tex_node.image = imgs["rough"]
    bpy.ops.object.bake(type="ROUGHNESS")
    for kind, img in imgs.items():
        img.filepath_raw = os.path.join(OUT, "arm_%s.png" % kind)
        img.file_format = "PNG"
        img.save()
    # swap the procedural network for the baked maps (what glTF can carry)
    for n in list(N):
        N.remove(n)
    out = N.new("ShaderNodeOutputMaterial")
    bsdf = N.new("ShaderNodeBsdfPrincipled")
    L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    ta = N.new("ShaderNodeTexImage"); ta.image = imgs["albedo"]
    tn = N.new("ShaderNodeTexImage"); tn.image = imgs["normal"]
    tr = N.new("ShaderNodeTexImage"); tr.image = imgs["rough"]
    nm = N.new("ShaderNodeNormalMap")
    L.new(ta.outputs["Color"], bsdf.inputs["Base Color"])
    L.new(tn.outputs["Color"], nm.inputs["Color"])
    L.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    L.new(tr.outputs["Color"], bsdf.inputs["Roughness"])
    print("baked textures")

# ------------------------------------------------------------------ preview + export
if PREVIEW:
    cam_data = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    light = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    light.data.energy = 4.0
    light.rotation_euler = (math.radians(40), math.radians(20), math.radians(30))
    scene.collection.objects.link(light)
    world = bpy.data.worlds.new("w")
    world.color = (0.25, 0.3, 0.35)
    scene.world = world
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "CYCLES"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 640
    cam_data.type = "ORTHO"
    # curl the fingers to check the skinning
    pb = rig.pose.bones
    for f in ("index", "middle", "ring", "pinky"):
        for i in range(1, 4):
            pb["%s_%d" % (f, i)].rotation_mode = "XYZ"
            pb["%s_%d" % (f, i)].rotation_euler = (math.radians(-55), 0, 0)
    for i in range(1, 4):
        pb["thumb_%d" % i].rotation_mode = "XYZ"
        pb["thumb_%d" % i].rotation_euler = (math.radians(-25), 0, 0)
    pb["fore"].rotation_mode = "XYZ"
    pb["fore"].rotation_euler = (math.radians(-35), 0, 0)
    views = {"top": ((0.0, 0.45, 1.0), (0, 0, 0), 1.0),
             "side": ((1.0, 0.45, 0.0), (math.radians(90), 0, math.radians(90)), 1.0),
             "fist_side": ((-0.6, 0.62, 0.0), (math.radians(90), 0, math.radians(-90)), 0.6)}
    for name, (loc, rot, sc) in views.items():
        cam.location = loc
        cam.rotation_euler = rot
        cam_data.ortho_scale = sc
        scene.render.filepath = os.path.join(OUT, "preview_%s.png" % name)
        bpy.ops.render.render(write_still=True)
    for b in pb:
        b.rotation_euler = (0, 0, 0)
    for name, (loc, rot, sc) in {"hand_top": ((0.0, 0.78, 0.5), (0, 0, 0), 0.24),
                                 "hand_palm": ((0.0, 0.78, -0.5), (math.radians(180), 0, 0), 0.24)}.items():
        cam.location = loc
        cam.rotation_euler = rot
        cam_data.ortho_scale = sc
        scene.render.filepath = os.path.join(OUT, "preview_%s.png" % name)
        bpy.ops.render.render(write_still=True)

bpy.ops.object.select_all(action="SELECT")
for o in list(bpy.context.selected_objects):
    if o.type not in ("MESH", "ARMATURE"):
        o.select_set(False)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "diver_arms.glb"), export_format="GLB",
                          use_selection=True, export_skins=True, export_animations=False,
                          export_apply=False, export_yup=True)
print("exported", os.path.join(OUT, "diver_arms.glb"))
