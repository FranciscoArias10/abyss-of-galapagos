# Bakes the seafloor's detail textures in Blender.
#   blender --background --factory-startup --python tools/blender/make_seafloor.py [-- --quick] [--sand]
#
# SAND: a real 3D patch of Galápagos sand is built and photographed from
# straight above with an orthographic camera: ~100k modelled grains (white
# coral and shell sand, beige grains, black basalt specks, green olivine,
# pink coralline bits, shell fragments and a few pebbles) lying in two loose
# layers. Grains that cross the tile border are repeated on the other side,
# so the textures tile seamlessly.
# ROCK: basalt as a Blender procedural material (noise + Voronoi) evaluated on
# a 4D torus (u and v each wrap around a circle), which makes any procedural
# pattern tile: vesicles (gas bubbles), flow texture, oxidised patches and a
# crust of pink coralline algae.
#
# Each map is rendered with Cycles as an emission pass into linear EXR, then
# post-processed with numpy (normals from height where needed, AO, sRGB) into
# assets/textures/seafloor/:
#   sand_albedo.png  sand_normal.png  sand_height.png (R height, G cavity/AO)
#   rock_albedo.png  rock_normal.png  rock_height.png (R height, G cavity, B coralline)
import bpy, bmesh, os, sys, math, tempfile
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
QUICK = "--quick" in argv
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "textures", "seafloor")
TMP = tempfile.mkdtemp(prefix="seafloor_")
os.makedirs(OUT, exist_ok=True)
RES = 512 if QUICK else 1024
SAND_TILE = 0.3     # metres covered by one sand texture
rng = np.random.default_rng(1835)   # the year Darwin reached the islands


# ------------------------------------------------------------------ helpers

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 8 if QUICK else 24
    sc.cycles.use_denoising = False
    sc.cycles.max_bounces = 0
    sc.render.resolution_x = RES
    sc.render.resolution_y = RES
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "OPEN_EXR"
    sc.render.image_settings.color_depth = "32"
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0, 0, 0, 1)
    sc.world = w
    return sc


def ortho_camera(sc, cx, cy, size, z=5.0):
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = size
    cam.clip_end = 50.0
    ob = bpy.data.objects.new("cam", cam)
    ob.location = (cx, cy, z)
    sc.collection.objects.link(ob)
    sc.camera = ob


def render(sc, name):
    path = os.path.join(TMP, name + ".exr")
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(path)
    px = np.array(img.pixels[:], dtype=np.float32).reshape(img.size[1], img.size[0], 4)
    bpy.data.images.remove(img)
    return px[..., :3]


def emission_material(name, build):
    """build(nodes, links) returns the socket to emit."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(build(nt.nodes, nt.links), em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def save(name, rgb, srgb=False):
    rgb = np.clip(rgb, 0.0, 1.0)
    if srgb:
        rgb = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * np.power(rgb, 1 / 2.4) - 0.055)
    h, w = rgb.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=True, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    px = np.ones((h, w, 4), dtype=np.float32)
    px[..., :3] = rgb
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw = os.path.join(OUT, name + ".png")
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print("saved", name, "mean", rgb.reshape(-1, 3).mean(0))


def blur(a, r):
    """Periodic box blur (repeated: ~gaussian)."""
    for _ in range(3):
        acc = np.zeros_like(a)
        for d in range(-r, r + 1):
            acc += np.roll(a, d, 0)
        a = acc / (2 * r + 1)
        acc = np.zeros_like(a)
        for d in range(-r, r + 1):
            acc += np.roll(a, d, 1)
        a = acc / (2 * r + 1)
    return a


def normal_from_height(h, metres_per_px, strength=1.0):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * metres_per_px) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * metres_per_px) * strength
    n = np.stack([-gx, -gy, np.ones_like(h)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


# ------------------------------------------------------------------ sand

ICO_V = np.array([[-1, 1.618, 0], [1, 1.618, 0], [-1, -1.618, 0], [1, -1.618, 0],
                  [0, -1, 1.618], [0, 1, 1.618], [0, -1, -1.618], [0, 1, -1.618],
                  [1.618, 0, -1], [1.618, 0, 1], [-1.618, 0, -1], [-1.618, 0, 1]], dtype=np.float64)
ICO_V /= np.linalg.norm(ICO_V, axis=1, keepdims=True)
ICO_F = np.array([[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4],
                  [11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8],
                  [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]], dtype=np.int64)

# grain kinds: share, size range (m, diameter), shape (x, y, z squash), colour, colour jitter
KINDS = [
    ("coral",     0.52, (0.0005, 0.0015), (1.0, 0.85, 0.7), (0.86, 0.83, 0.75), 0.05),
    ("beige",     0.22, (0.0005, 0.0013), (1.0, 0.9, 0.75), (0.72, 0.62, 0.47), 0.06),
    ("basalt",    0.11, (0.0004, 0.0011), (1.0, 0.9, 0.8),  (0.05, 0.05, 0.055), 0.02),
    ("olivine",   0.03, (0.0004, 0.0010), (1.0, 0.9, 0.85), (0.25, 0.33, 0.12), 0.04),
    ("coralline", 0.05, (0.0007, 0.0018), (1.0, 0.8, 0.6),  (0.80, 0.58, 0.60), 0.05),
    ("shell",     0.05, (0.0020, 0.0060), (1.0, 0.7, 0.12), (0.92, 0.89, 0.83), 0.05),
    ("pebble",    0.02, (0.0030, 0.0075), (1.0, 0.8, 0.55), (0.32, 0.28, 0.25), 0.06),
]


def random_rotations(n):
    q = rng.normal(size=(n, 4))
    q /= np.linalg.norm(q, axis=1, keepdims=True)
    w, x, y, z = q.T
    return np.stack([
        np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], -1),
        np.stack([2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], -1),
        np.stack([2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1)], 1)


def sand_mesh(count):
    T = SAND_TILE
    shares = np.array([k[1] for k in KINDS])
    kind = rng.choice(len(KINDS), size=count, p=shares / shares.sum())
    P, C, S = [], [], []
    for ki, k in enumerate(KINDS):
        idx = np.where(kind == ki)[0]
        n = len(idx)
        d = rng.uniform(k[2][0], k[2][1], n) * (1.0 + rng.exponential(0.15, n))
        shape = np.array(k[3]) * rng.uniform(0.8, 1.2, (n, 3))
        col = np.clip(np.array(k[4]) * (1.0 + rng.normal(0, k[5] * 2.0, (n, 1))) + rng.normal(0, k[5] * 0.4, (n, 3)), 0.01, 0.98)
        S.append(shape * d[:, None] * 0.5)
        C.append(col)
        P.append(np.stack([rng.uniform(0, T, n), rng.uniform(0, T, n), np.zeros(n)], -1))
    P = np.concatenate(P); C = np.concatenate(C); S = np.concatenate(S)
    # big flat pieces lie down (they settle flat), round grains pile up a bit:
    # draw the height of each grain from a loose two-layer pile
    flat = S[:, 2] < S[:, 0] * 0.3
    P[:, 2] = np.where(flat, rng.uniform(0.0, 0.0012, len(P)), rng.uniform(-0.0003, 0.0014, len(P)))
    rot = random_rotations(len(P))
    # flat pieces (shell fragments): spun around, only slightly tilted
    ang = rng.uniform(0, 2 * np.pi, flat.sum())
    tx = rng.normal(0, 0.15, flat.sum())
    ca, sa = np.cos(ang), np.sin(ang)
    Rz = np.zeros((flat.sum(), 3, 3)); Rz[:, 0, 0] = ca; Rz[:, 0, 1] = -sa; Rz[:, 1, 0] = sa; Rz[:, 1, 1] = ca; Rz[:, 2, 2] = 1
    Rx = np.zeros_like(Rz); Rx[:, 0, 0] = 1; Rx[:, 1, 1] = np.cos(tx); Rx[:, 1, 2] = -np.sin(tx); Rx[:, 2, 1] = np.sin(tx); Rx[:, 2, 2] = np.cos(tx)
    rot[flat] = np.einsum("nij,njk->nik", Rz, Rx)
    # wrap: repeat grains near the border on the opposite side(s)
    margin = S.max(axis=1) * 1.2
    reps = [np.arange(len(P))]
    offs = [np.zeros((len(P), 3))]
    for dx in (-T, 0.0, T):
        for dy in (-T, 0.0, T):
            if dx == 0.0 and dy == 0.0:
                continue
            q = P[:, :2] + [dx, dy]
            inside = (q[:, 0] > -margin) & (q[:, 0] < T + margin) & (q[:, 1] > -margin) & (q[:, 1] < T + margin)
            ii = np.where(inside)[0]
            reps.append(ii)
            offs.append(np.tile([dx, dy, 0.0], (len(ii), 1)))
    ii = np.concatenate(reps); off = np.concatenate(offs)
    # per-grain irregular pebble: icosahedron, vertices jittered, scaled, rotated
    n = len(ii)
    base = ICO_V[None] * (1.0 + rng.normal(0, 0.12, (n, 12, 1)))
    V = np.einsum("nij,nkj->nki", rot[ii], base * S[ii][:, None, :]) + (P[ii] + off)[:, None, :]
    F = (ICO_F[None] + (np.arange(n) * 12)[:, None, None]).reshape(-1, 3)
    V = V.reshape(-1, 3)
    cols = np.repeat(C[ii], 20 * 3, axis=0)
    print("sand grains", count, "with wrapped copies", n, "verts", len(V))
    me = bpy.data.meshes.new("sand")
    me.vertices.add(len(V))
    me.vertices.foreach_set("co", V.astype(np.float32).ravel())
    me.loops.add(len(F) * 3)
    me.loops.foreach_set("vertex_index", F.ravel().astype(np.int32))
    me.polygons.add(len(F))
    me.polygons.foreach_set("loop_start", (np.arange(len(F)) * 3).astype(np.int32))
    me.polygons.foreach_set("loop_total", np.full(len(F), 3, dtype=np.int32))
    me.update(calc_edges=True)
    me.polygons.foreach_set("use_smooth", np.ones(len(F), dtype=bool))
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    c4 = np.ones((len(cols), 4), dtype=np.float32)
    c4[:, :3] = cols
    ca.data.foreach_set("color", c4.ravel())
    ob = bpy.data.objects.new("sand", me)
    bpy.context.scene.collection.objects.link(ob)
    # the bed underneath: darker fine sand, so gaps never show black
    bpy.ops.mesh.primitive_plane_add(size=T * 3, location=(T / 2, T / 2, -0.0004))
    bed = bpy.context.active_object
    bm = bed.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for d in bm.data:
        d.color = (0.66, 0.6, 0.5, 1.0)
    return [ob, bed]


def bake_sand():
    sc = reset()
    T = SAND_TILE
    obs = sand_mesh(60000 if QUICK else 170000)
    ortho_camera(sc, T / 2, T / 2, T)

    def assign(mat):
        for o in obs:
            o.data.materials.clear()
            o.data.materials.append(mat)

    def col_nodes(N, L):
        a = N.new("ShaderNodeAttribute")
        a.attribute_name = "Col"
        return a.outputs["Color"]
    assign(emission_material("albedo", col_nodes))
    alb = render(sc, "sand_albedo")

    def nrm_nodes(N, L):
        g = N.new("ShaderNodeNewGeometry")
        m = N.new("ShaderNodeVectorMath"); m.operation = "MULTIPLY_ADD"
        m.inputs[1].default_value = (0.5, 0.5, 0.5); m.inputs[2].default_value = (0.5, 0.5, 0.5)
        L.new(g.outputs["Normal"], m.inputs[0])
        return m.outputs[0]
    assign(emission_material("normal", nrm_nodes))
    nrm = render(sc, "sand_normal")

    def h_nodes(N, L):
        g = N.new("ShaderNodeNewGeometry")
        s = N.new("ShaderNodeSeparateXYZ")
        m = N.new("ShaderNodeMath"); m.operation = "MULTIPLY_ADD"
        m.inputs[1].default_value = 100.0; m.inputs[2].default_value = 0.1   # 1 cm -> 1.0
        L.new(g.outputs["Position"], s.inputs[0]); L.new(s.outputs["Z"], m.inputs[0])
        return m.outputs[0]
    assign(emission_material("height", h_nodes))
    hgt = render(sc, "sand_height")[..., 0]

    def ao_nodes(N, L):
        a = N.new("ShaderNodeAmbientOcclusion")
        a.inputs["Distance"].default_value = 0.0015
        a.samples = 8
        return a.outputs["AO"]
    sc.cycles.samples = 8 if QUICK else 32
    assign(emission_material("ao", ao_nodes))
    ao = render(sc, "sand_ao")[..., 0]

    # Blender image rows start at the bottom: keep everything in that order
    # (save() writes the same way), green = +Y world = up in the image (GL)
    n = nrm * 2.0 - 1.0
    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)
    # sanity: the pixel grid must wrap (compare opposite edges)
    print("edge diff albedo", float(np.abs(alb[:, 0] - alb[:, -1]).mean()), "vs neighbours", float(np.abs(alb[:, 0] - alb[:, 1]).mean()))
    save("sand_albedo", alb * (0.65 + 0.35 * ao[..., None]), srgb=True)
    save("sand_normal", n * 0.5 + 0.5)
    h = (hgt - hgt.min()) / max(hgt.max() - hgt.min(), 1e-6)
    save("sand_height", np.stack([h, ao, np.zeros_like(h)], -1))


# ------------------------------------------------------------------ rock

def torus_coords(N, L, scale):
    """4D torus mapping of the UV square: (cos u, sin u, cos v) as vector and sin v as W,
    times `scale` / 2pi, so noise of that frequency repeats once per tile."""
    tc = N.new("ShaderNodeTexCoord")
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["UV"], sep.inputs[0])
    r = scale / (2 * math.pi)
    outs = []
    for axis, fn in (("X", "COSINE"), ("X", "SINE"), ("Y", "COSINE"), ("Y", "SINE")):
        mu = N.new("ShaderNodeMath"); mu.operation = "MULTIPLY"; mu.inputs[1].default_value = 2 * math.pi
        L.new(sep.outputs[axis], mu.inputs[0])
        f = N.new("ShaderNodeMath"); f.operation = fn
        L.new(mu.outputs[0], f.inputs[0])
        s = N.new("ShaderNodeMath"); s.operation = "MULTIPLY"; s.inputs[1].default_value = r
        L.new(f.outputs[0], s.inputs[0])
        outs.append(s.outputs[0])
    comb = N.new("ShaderNodeCombineXYZ")
    for i in range(3):
        L.new(outs[i], comb.inputs[i])
    return comb.outputs[0], outs[3]


def tex4d(N, L, kind, scale, **kw):
    vec, w = torus_coords(N, L, scale)
    t = N.new("ShaderNodeTexNoise" if kind == "noise" else "ShaderNodeTexVoronoi")
    if hasattr(t, "noise_dimensions"):
        t.noise_dimensions = "4D"
    else:
        t.voronoi_dimensions = "4D"
    for k, v in kw.items():
        if hasattr(t, k):
            setattr(t, k, v)
        elif k in t.inputs:
            t.inputs[k].default_value = v
    t.inputs["Scale"].default_value = 1.0
    L.new(vec, t.inputs["Vector"])
    L.new(w, t.inputs["W"])
    return t


def bake_rock():
    sc = reset()
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(0.5, 0.5, 0.0))
    plane = bpy.context.active_object
    ortho_camera(sc, 0.5, 0.5, 1.0)
    fields = {}

    # each field is rendered on its own (R channel), combined in numpy
    def field(name, build):
        m = emission_material(name, build)
        plane.data.materials.clear()
        plane.data.materials.append(m)
        fields[name] = render(sc, "rock_" + name)

    field("flow", lambda N, L: tex4d(N, L, "noise", 3.0, **{"Detail": 8.0, "Roughness": 0.62, "Distortion": 0.4}).outputs["Fac"])
    field("fine", lambda N, L: tex4d(N, L, "noise", 26.0, **{"Detail": 6.0, "Roughness": 0.7}).outputs["Fac"])
    field("ves", lambda N, L: tex4d(N, L, "voronoi", 38.0, **{"Randomness": 1.0}).outputs["Distance"])
    field("ves2", lambda N, L: tex4d(N, L, "voronoi", 95.0, **{"Randomness": 1.0}).outputs["Distance"])
    field("crack", lambda N, L: tex4d(N, L, "voronoi", 7.0, feature="DISTANCE_TO_EDGE", **{"Randomness": 0.9}).outputs["Distance"])
    field("patch", lambda N, L: tex4d(N, L, "noise", 4.5, **{"Detail": 5.0, "Roughness": 0.55}).outputs["Fac"])
    field("rust", lambda N, L: tex4d(N, L, "noise", 2.2, **{"Detail": 3.0}).outputs["Fac"])
    flow = fields["flow"][..., 0]; fine = fields["fine"][..., 0]
    ves = fields["ves"][..., 0]; ves2 = fields["ves2"][..., 0]
    crack = fields["crack"][..., 0]; patch = fields["patch"][..., 0]; rust = fields["rust"][..., 0]
    ss = lambda a, b, x: np.clip((x - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((x - a) / (b - a), 0, 1))
    # height (m): undulating flow surface, fine roughness, gas vesicles (round
    # pits, two sizes), cooling cracks
    pits = ss(0.3, 0.08, ves) * 0.006 + ss(0.26, 0.05, ves2) * 0.0025
    # cooling cracks: thin and broken up, not a continuous net
    cracks = ss(0.025, 0.0, crack) * 0.004 * ss(0.42, 0.6, flow) * ss(0.35, 0.6, rust + 0.2)
    H = (flow - 0.5) * 0.05 + (fine - 0.5) * 0.006 - pits - cracks
    # coralline algae crust (pink) fills hollows and smooths the surface
    coral = ss(0.52, 0.62, patch) * (1.0 - ss(0.0, 0.01, -pits + 0.002))
    H = H * (1.0 - 0.6 * coral) + coral * 0.0015
    # albedo: dark basalt, slightly lighter on raised edges, oxidised red-brown
    # patches, black in pits and cracks, pink-violet coralline crust
    rel = blur(H, 6)
    edge = np.clip((H - rel) * 120.0, -1, 1)
    basalt = np.array([0.055, 0.052, 0.054])
    col = basalt[None, None] * (1.0 + 0.35 * edge[..., None] + 0.4 * (fine[..., None] - 0.5))
    rustm = ss(0.55, 0.7, rust)[..., None]
    col = col * (1 - 0.6 * rustm) + np.array([0.16, 0.075, 0.04]) * 0.6 * rustm
    dark = np.clip(pits / 0.004 + cracks / 0.005, 0, 1)[..., None]
    col = col * (1.0 - 0.6 * dark)
    pink = np.array([0.48, 0.28, 0.33]) * (0.85 + 0.3 * fine[..., None])
    col = col * (1 - coral[..., None]) + pink * coral[..., None]
    cav = np.clip(0.5 + (H - blur(H, 12)) * 60.0, 0, 1)
    mpp = 1.0 / RES
    nrm = normal_from_height(H, mpp, 1.0)
    print("edge diff rock", float(np.abs(H[:, 0] - H[:, -1]).mean()), "vs neighbours", float(np.abs(H[:, 0] - H[:, 1]).mean()))
    save("rock_albedo", col, srgb=True)
    save("rock_normal", nrm * 0.5 + 0.5)
    hn = (H - H.min()) / (H.max() - H.min())
    save("rock_height", np.stack([hn, cav, coral], -1))


# The sand maps in use are the rippled ones from
# tools/blender_pipeline/build_seafloor_sand.py; the grain sand here is kept
# for reference and only baked with --sand (it would overwrite them).
if "--sand" in argv:
    bake_sand()
bake_rock()
print("done ->", OUT)
