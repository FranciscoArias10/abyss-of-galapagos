"""Everything that grows and lies in the garden of the islet of Camaño (scripts/camano.gd):

    blender --background --factory-startup --python tools/blender/make_camano.py -- [stage ...]

  cells    photographs the sprigs of camano_algae.py from the side and from above (cells=moss,rust
           only those; the squares wait in the temporary folder)
  sheet    puts them together, 4 x 4 squares: assets/camano/algae_{albedo,normal}.png
  ground   assets/camano/carpet_{green,rust}_{albedo,normal}.png: 2.4 m of the carpet, the same
           sprigs seen from above; silt_{albedo,normal}.png: the bare orange-brown silt
  plants   assets/camano/<kind>_<n>.glb and <kind>_<n>_far.glb: the clumps
  wood     assets/camano/tree_*.glb, branch_*.glb and wood.json: the sunken trees, their solid
           parts and the twigs a seahorse can hold on to
  bark     assets/camano/wood_{albedo,normal}.png: what they are covered with
  map      assets/camano/garden.png: what the ground is like where (R garden, G bare silt, B rusty
           algae), garden_swell.bin: how high the carpet stands; garden.json and garden.bin: where
           every clump, every tree and every seahorse is

Without a stage it makes them all. CAMANO_DRAFT=1 renders quick, grainy sheets to look at.
"""
import json
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import camano_algae as algae  # noqa: E402
import camano_wood as wood  # noqa: E402
from camano_algae import Soup, unit  # noqa: E402
from camano_cards import CELLS, SQUARES, clump, export  # noqa: E402
from fauna_common import fbm  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "camano")
DRAFT = os.environ.get("CAMANO_DRAFT", "") != ""
CACHE = os.path.join(tempfile.gettempdir(), "camano_cells" + ("_draft" if DRAFT else ""))
os.makedirs(OUT, exist_ok=True)

SHEET = 2048


# ----------------------------------------------------------------- the camera
def fresh():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "cycles" not in bpy.context.preferences.addons:
        bpy.ops.preferences.addon_enable(module="cycles")
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA"):
        try:
            prefs.compute_device_type = kind
            prefs.get_devices()
        except TypeError:
            continue
        gpus = [d for d in prefs.devices if d.type == kind]
        if gpus:
            for d in prefs.devices:
                d.use = d.type == kind
            sc.cycles.device = "GPU"
            break
    sc.cycles.use_denoising = False
    sc.cycles.use_adaptive_sampling = False
    sc.cycles.max_bounces = 0
    sc.cycles.transparent_max_bounces = 16
    sc.cycles.pixel_filter_type = "BLACKMAN_HARRIS"
    sc.cycles.filter_width = 1.3
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "OPEN_EXR"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.image_settings.color_depth = "32"
    sc.view_settings.view_transform = "Raw"
    return sc


def material(what, reach=0.1, keep=None):
    """Shows one thing of a surface as light of its own: its colour, its normal as the eye sees
    it, how much its neighbours shade it, or how high it stands. keep: (x0, x1) cuts the rest off."""
    m = bpy.data.materials.new(what)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    if what == "colour":
        at = nt.nodes.new("ShaderNodeAttribute")
        at.attribute_name = "Col"
        nt.links.new(at.outputs["Color"], em.inputs["Color"])
    elif what in ("normal", "normal_down"):
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        com = nt.nodes.new("ShaderNodeCombineXYZ")
        nt.links.new(geo.outputs["Normal"], sep.inputs[0])
        neg = nt.nodes.new("ShaderNodeMath")
        neg.operation = "MULTIPLY"
        neg.inputs[1].default_value = -1.0
        if what == "normal":            # the eye looks along +y, z is up
            nt.links.new(sep.outputs["X"], com.inputs["X"])
            nt.links.new(sep.outputs["Z"], com.inputs["Y"])
            nt.links.new(sep.outputs["Y"], neg.inputs[0])
            nt.links.new(neg.outputs[0], com.inputs["Z"])
        else:                           # the eye looks down, y is up on the picture
            nt.links.new(sep.outputs["X"], com.inputs["X"])
            nt.links.new(sep.outputs["Y"], com.inputs["Y"])
            nt.links.new(sep.outputs["Z"], com.inputs["Z"])
        half = nt.nodes.new("ShaderNodeVectorMath")
        half.operation = "MULTIPLY_ADD"
        half.inputs[1].default_value = (0.5, 0.5, 0.5)
        half.inputs[2].default_value = (0.5, 0.5, 0.5)
        nt.links.new(com.outputs[0], half.inputs[0])
        nt.links.new(half.outputs[0], em.inputs["Color"])
    elif what == "shade":
        ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
        ao.samples = 4
        ao.inputs["Distance"].default_value = reach
        nt.links.new(ao.outputs["AO"], em.inputs["Color"])
    elif what == "height":
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(geo.outputs["Position"], sep.inputs[0])
        nt.links.new(sep.outputs["Z"], em.inputs["Color"])
    last = em
    if keep is not None:
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(geo.outputs["Position"], sep.inputs[0])
        inside = nt.nodes.new("ShaderNodeMath")
        inside.operation = "COMPARE"
        inside.inputs[1].default_value = 0.5 * (keep[0] + keep[1])
        inside.inputs[2].default_value = 0.5 * (keep[1] - keep[0])
        nt.links.new(sep.outputs["X"], inside.inputs[0])
        clear = nt.nodes.new("ShaderNodeBsdfTransparent")
        mix = nt.nodes.new("ShaderNodeMixShader")
        nt.links.new(inside.outputs[0], mix.inputs[0])
        nt.links.new(clear.outputs[0], mix.inputs[1])
        nt.links.new(em.outputs[0], mix.inputs[2])
        last = mix
    nt.links.new(last.outputs[0], out.inputs["Surface"])
    return m


def shoot(sc, what, samples, reach=0.1, keep=None):
    """One picture of the scene, (h, w, 4) with its first row at the bottom, colours not
    multiplied by the alpha. keep: {object: (x0, x1)}."""
    keep = keep or {}
    plain = material(what, reach)
    for ob in sc.objects:
        if ob.type != "MESH" or ob.instance_type == "FACES":
            continue
        m = material(what, reach, keep[ob.name]) if ob.name in keep else plain
        for i in range(max(1, len(ob.material_slots))):
            if ob.material_slots:
                ob.material_slots[i].link = "OBJECT"
                ob.material_slots[i].material = m
            else:
                ob.data.materials.append(None)
                ob.material_slots[0].link = "OBJECT"
                ob.material_slots[0].material = m
    sc.cycles.samples = 8 if DRAFT else samples
    path = os.path.join(tempfile.gettempdir(), f"camano_{what}_{os.getpid()}.exr")
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(path)
    img.colorspace_settings.name = "Non-Color"
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    os.remove(path)
    px = px.reshape(h, w, 4)
    px[..., :3] /= np.maximum(px[..., 3:4], 1e-4)
    return px


def eye(sc, at, turn, wide, res, rows=0):
    cam = bpy.data.objects.new("Eye", bpy.data.cameras.new("Eye"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = wide
    cam.data.clip_end = 100.0
    cam.location = at
    cam.rotation_euler = turn
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.render.resolution_x = res
    sc.render.resolution_y = rows or res


# ----------------------------------------------------------------- pictures
def srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1.0 / 2.4) - 0.055)


def save(name, rgb, alpha=None):
    """Writes a picture whose first row is the bottom one."""
    h, w = rgb.shape[:2]
    if rgb.ndim == 2:
        rgb = np.repeat(rgb[..., None], 3, axis=2)
    a = np.ones((h, w, 1), np.float32) if alpha is None else alpha.reshape(h, w, 1)
    img = bpy.data.images.new("out", w, h, alpha=alpha is not None)
    img.colorspace_settings.name = "Non-Color"
    img.alpha_mode = "CHANNEL_PACKED"
    img.pixels.foreach_set(np.clip(np.concatenate([rgb, a], axis=2), 0.0, 1.0).astype(np.float32).ravel())
    img.filepath_raw = os.path.join(OUT, name + ".png")
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print("  wrote", name, w, "x", h)


def bleed(rgb, a):
    """Carries the colour of the threads out over the empty ground round them, so that the
    smaller mipmaps have no dark edge: a pyramid of means, filled from the finest level on."""
    levels = [(rgb * a[..., None], a)]
    while levels[-1][1].shape[0] > 1:
        c, w = levels[-1]
        c = 0.25 * (c[0::2, 0::2] + c[1::2, 0::2] + c[0::2, 1::2] + c[1::2, 1::2])
        w = 0.25 * (w[0::2, 0::2] + w[1::2, 0::2] + w[0::2, 1::2] + w[1::2, 1::2])
        levels.append((c, w))
    out = None
    for c, w in reversed(levels):
        own = c / np.maximum(w, 1e-5)[..., None]
        if out is None:
            out = own
            continue
        out = np.repeat(np.repeat(out, 2, axis=0), 2, axis=1)
        k = np.clip(w * 4.0, 0.0, 1.0)[..., None]
        out = out * (1.0 - k) + own * k
    return out


# ----------------------------------------------------------------- the sheet
GAP = 0.16          # how much light there is between the threads
TINT = {"grape": (0.86, 0.70, 0.62)}         # what the colours of a kind are toned with


def make_cells(kinds):
    """Photographs the squares of these kinds (all without) and keeps them for the sheet."""
    os.makedirs(CACHE, exist_ok=True)
    res = (1024 if DRAFT else SHEET) // CELLS
    for kind in kinds or list(SQUARES):
        for i in range(len(SQUARES[kind])):
            rng = np.random.default_rng(7100 + sum(map(ord, kind)) * 31 + i * 977)
            sc = fresh()
            wide = 2 if kind == "strip" else 1
            keep = {}
            if kind.endswith("_top"):
                base = kind[:-4]
                n, size = {"grape": (34, 0.30), "moss": (30, 0.30), "rust": (30, 0.27), "fluff": (28, 0.27)}[base]
                sprigs, at = algae.crown(base, rng, n, size)
                meshes = [s.mesh(kind) for s in sprigs]
                for which, turn, place, k in at:
                    ob = bpy.data.objects.new(kind, meshes[which])
                    m = np.eye(4)
                    m[:3, :3] = turn * k
                    m[:3, 3] = place
                    ob.matrix_world = Matrix(m.tolist())
                    sc.collection.objects.link(ob)
            else:
                if kind == "strip":
                    s = algae.strip(rng)
                elif kind == "grape":
                    s = algae.fitted(algae.grape(rng, 1.0, (4, 3, 5)[i], (0.036, 0.042, 0.033)[i]))
                else:
                    s = algae.fitted(algae.KINDS[kind](rng))
                ob = bpy.data.objects.new(kind, s.mesh(kind))
                sc.collection.objects.link(ob)
                if kind == "strip":
                    keep[ob.name] = (0.0, 2.0)
            eye(sc, (wide / 2, -20.0, 0.5), (math.pi / 2, 0.0, 0.0), wide, res * wide, res)
            col = shoot(sc, "colour", 48, keep=keep)
            nrm = shoot(sc, "normal", 32, keep=keep)
            ao = shoot(sc, "shade", 64, 0.16, keep)
            np.save(os.path.join(CACHE, f"{kind}_{i}.npy"), np.concatenate([col, nrm[..., :3], ao[..., :1]], axis=2))
            print("  cell", kind, i, col.shape)


def cuts(a, n=4):
    """The alpha above which a square keeps as much of itself in each of its n next smaller
    pictures as it has at full size: with one for all, threads would fade or run together."""
    whole = (a > 0.4).mean()
    out = []
    for _ in range(n):
        a = 0.25 * (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2])
        out.append(round(float(np.clip(np.quantile(a, 1.0 - whole), 0.10, 0.90)), 3))
    return out


def make_sheet(_args=()):
    """Puts the squares together: assets/camano/algae_*.png."""
    res = (1024 if DRAFT else SHEET) // CELLS
    cut = [[0.4] * 4 for _ in range(CELLS * CELLS)]             # in rows from the top one
    full = [np.zeros((res * CELLS, res * CELLS, n), np.float32) for n in (3, 1, 3)]
    for kind, at in SQUARES.items():
        for i, (cx, cz) in enumerate(at):
            cell = np.load(os.path.join(CACHE, f"{kind}_{i}.npy"))
            a = cell[..., 3]
            # a square of the sheet at a time: no colour of one runs into the next
            for part in range(cell.shape[1] // res):
                c = cell[:, part * res:(part + 1) * res]
                a = c[..., 3]
                shade = np.where(a > 0.02, np.clip(c[..., 7], 0.0, 1.0), 1.0)
                rgb = bleed(c[..., :3] * (0.42 + 0.58 * shade)[..., None], a)
                n3 = c[..., 4:7] * 2.0 - 1.0
                n3[..., 2] = np.maximum(n3[..., 2], 0.05)
                n3 = bleed(np.where((a > 0.02)[..., None], n3, np.array([0.0, 0.0, 1.0])), np.maximum(a, 1e-4))
                where = np.s_[cz * res:(cz + 1) * res, (cx + part) * res:(cx + part + 1) * res]
                # what shows between the threads is the dark inside of the plant, which from afar
                # runs together with them
                full[0][where] = srgb(rgb * np.array(TINT.get(kind.split("_")[0], (1.0, 1.0, 1.0))) * (GAP + (1.0 - GAP) * smooth(0.0, 0.55, a))[..., None])
                # threads thinner than a pixel cover little of it: they are worth more than that
                a = np.clip(a * 1.5, 0.0, 1.0)
                full[1][where] = a[..., None]
                cut[(CELLS - 1 - cz) * CELLS + cx + part] = cuts(a)
                full[2][where] = unit(n3) * 0.5 + 0.5
    save("algae_albedo", full[0], full[1])
    save("algae_normal", full[2])
    with open(os.path.join(OUT, "algae.json"), "w", newline="\n") as f:
        json.dump({"cut": cut}, f, separators=(",", ":"))
    print("  ", cut)


# ----------------------------------------------------------------- the ground
CARPET = 2.4        # metres of ground in carpet_*.png
SILT = 1.6          # and in silt_*.png


def waves(rng, x, y, size, octaves=4, first=2):
    """Soft noise that repeats every size metres, about -1 .. 1."""
    out = np.zeros(np.broadcast(x, y).shape)
    amp = 1.0
    for o in range(octaves):
        f = first * 2 ** o
        for _ in range(9):
            i, j = rng.integers(-f, f + 1, 2)
            out += amp * 0.27 * np.sin(math.tau * (i * x + j * y) / size + rng.uniform(0.0, math.tau))
        amp *= 0.55
    return out


def cushions(rng, tile, k, r):
    """k x k cushions over the tile, near each other: (x, y, radius)."""
    gx, gy = np.meshgrid((np.arange(k) + 0.5) / k, (np.arange(k) + 0.5) / k)
    p = np.stack([gx.ravel(), gy.ravel()], axis=1) * tile + rng.uniform(-0.36, 0.36, (k * k, 2)) * tile / k
    return np.concatenate([p, r * rng.uniform(0.65, 1.25, (k * k, 1))], axis=1)


def sow(sc, rng, meshes, n, size, tile, lift, lean, share, beds=None):
    """n sprigs of a kind over the tile and what leans in from the tiles next to it, or gathered
    in cushions, high in the middle and leaning out at their rim. Every sprig is a square of a
    sheet no one sees, which carries a copy of one of the meshes."""
    if beds is None:
        k = max(1, int(math.sqrt(n)))
        gx, gy = np.meshgrid((np.arange(k) + 0.5) / k, (np.arange(k) + 0.5) / k)
        p = np.stack([gx.ravel(), gy.ravel()], axis=1) * tile + rng.uniform(-0.5, 0.5, (k * k, 2)) * tile / k * 1.3
        az = rng.uniform(0.0, math.tau, k * k)
        f = rng.uniform(0.2, 1.0, k * k)
        rise = np.zeros(k * k)
    else:
        own = rng.integers(0, len(beds), n)
        az = rng.uniform(0.0, math.tau, n)
        f = np.sqrt(rng.uniform(0.0, 1.0, n))
        r = beds[own, 2]
        p = beds[own, :2] + np.stack([np.cos(az), np.sin(az)], axis=1) * (r * f)[:, None]
        rise = 0.42 * r * (1.0 - f * f)
    keep = np.ones(len(p), bool) if share is None else share(p[:, 0] % tile, p[:, 1] % tile) > rng.uniform(0.0, 1.0, len(p))
    p, az, f, rise = p[keep] % tile, az[keep], f[keep], rise[keep]
    m = len(p)
    s = 0.5 * size * rng.uniform(0.72, 1.25, (m, 1))
    le = np.clip(lean * f + rng.normal(0.0, 0.16, m), 0.0, 1.45)
    up = np.stack([np.cos(az) * np.sin(le), np.sin(az) * np.sin(le), np.cos(le)], axis=1)
    a = unit(np.cross(up, rng.normal(0.0, 1.0, (m, 3))))
    b = np.cross(up, a)
    at = np.concatenate([p, (lift(p[:, 0], p[:, 1]) + rise - 0.012)[:, None]], axis=1)
    quad = at[:, None] + np.stack([-a - b, a - b, a + b, -a + b], axis=1) * s[:, None]
    shift = np.array([(x, y, 0.0) for x in (-tile, 0.0, tile) for y in (-tile, 0.0, tile)])
    quad = (quad[None] + shift[:, None, None]).reshape(-1, 4, 3)
    mid = quad.mean(axis=1)
    near = ((mid[:, :2] > -0.25) & (mid[:, :2] < tile + 0.25)).all(axis=1)
    pick = np.tile(rng.integers(0, len(meshes), m), len(shift))
    for i, me in enumerate(meshes):
        q = quad[near & (pick == i)]
        if not len(q):
            continue
        sheet = Soup()
        sheet._add(q, np.zeros(3), np.arange(len(q) * 4).reshape(-1, 4))
        holder = bpy.data.objects.new("sheet", sheet.mesh("sheet"))
        holder.instance_type = "FACES"
        holder.use_instance_faces_scale = True
        holder.show_instancer_for_render = False
        sc.collection.objects.link(holder)
        ob = bpy.data.objects.new("sprig", me)
        ob.parent = holder
        sc.collection.objects.link(ob)


def bed(sc, rng, tile, lift, stops, n=320, rough=0.004):
    """The bare ground under it all: crumbly silt."""
    a = np.linspace(-0.1 * tile, 1.1 * tile, n)
    x, y = np.meshgrid(a, a)
    seed = int(rng.integers(1 << 30))
    fine = waves(np.random.default_rng(seed), x, y, tile, 6, 5)
    tone = waves(np.random.default_rng(seed + 1), x, y, tile, 5, 2)
    s = Soup()
    k = n - 1 - 2 * int(round(0.1 * (n - 1) / 1.2))         # the same grain at both ends of the tile
    dust = np.random.default_rng(seed + 2).normal(0.0, 1.0, (k, k))
    dust = 0.5 * dust + 0.25 * (np.roll(dust, 1, 0) + np.roll(dust, 1, 1))
    at = np.arange(n) % k
    dust = dust[np.ix_(at, at)]
    v = np.stack([x, y, lift(x, y) + rough * (0.75 * fine + 0.22 * dust)], axis=2)
    c = algae.ramp(np.clip(0.5 + 0.20 * tone + 0.12 * fine + 0.13 * dust, 0.0, 1.0), stops)
    idx = np.arange(n * n).reshape(n, n)
    s._add(v, c, np.stack([idx[:-1, :-1], idx[:-1, 1:], idx[1:, 1:], idx[1:, :-1]], axis=-1))
    sc.collection.objects.link(bpy.data.objects.new("bed", s.mesh("bed")))


def lots(rng, kind, n, tall=0.8):
    """A few sprigs of a kind for the ground, tall high when their size is 1."""
    out = []
    for i in range(n):
        s = {"moss": lambda: algae.moss(rng, 4, 0.75), "grape": lambda: algae.grape(rng, 0.8, 3, 0.05), "rust": lambda: algae.rust(rng, 5, 0.85),
             "twig": lambda: algae.twig(rng, 7), "fluff": lambda: algae.fluff(rng, 6, 0.9)}[kind]()
        v, _, _ = s.arrays()
        out.append(s.moved(np.diag([1.0, 1.0, tall]), (0.0, 0.0, 0.0), 1.0 / max(np.percentile(v[:, 2], 99.5), 0.3)).mesh(kind))
    return out


def photograph(sc, name, tile, res, tall):
    eye(sc, (tile / 2, tile / 2, 10.0), (0.0, 0.0, 0.0), tile, 512 if DRAFT else res)
    col = shoot(sc, "colour", 48)
    nrm = shoot(sc, "normal_down", 32)
    ao = shoot(sc, "shade", 64, 0.07)[..., 0]
    z = shoot(sc, "height", 24)[..., 0]
    high = np.clip((z - np.percentile(z, 0.5)) / (np.percentile(z, 99.7) - np.percentile(z, 0.5)), 0.0, 1.0)
    save(name + "_albedo", srgb(col[..., :3] * (0.30 + 0.70 * np.clip(ao, 0.0, 1.0))[..., None]), high)
    n3 = nrm[..., :3] * 2.0 - 1.0
    # threads have no top: what matters from above is how the cushion rolls and where it opens
    dx = (np.roll(z, -2, 1) - np.roll(z, 2, 1)) / (4.0 * tile / z.shape[1])
    dy = (np.roll(z, -2, 0) - np.roll(z, 2, 0)) / (4.0 * tile / z.shape[0])
    roll = unit(np.stack([-dx, -dy, np.full_like(dx, 1.0)], axis=2))
    n3[..., 2] = np.maximum(n3[..., 2], 0.1)
    save(name + "_normal", unit(unit(n3) * tall + roll * (1.0 - tall)) * 0.5 + 0.5)


def make_ground(only=()):
    dirt = ((0.030, 0.018, 0.008), (0.070, 0.040, 0.016), (0.120, 0.068, 0.026))
    for which in only or ("green", "rust", "silt"):
        rng = np.random.default_rng({"green": 5101, "rust": 5203, "silt": 5309}[which])
        sc = fresh()
        tile = SILT if which == "silt" else CARPET
        seed = int(rng.integers(1 << 30))
        hump = 0.012 if which == "silt" else 0.035

        def lift(x, y):
            return hump * waves(np.random.default_rng(seed), x, y, tile, 3, 1)

        def where(k, low, high):
            return lambda x, y: np.clip((waves(np.random.default_rng(seed + k), x, y, tile, 3, 1) - low) / (high - low), 0.0, 1.0)

        if which == "silt":
            stops = ((0.060, 0.028, 0.010), (0.135, 0.066, 0.022), (0.215, 0.112, 0.039), (0.300, 0.172, 0.068))
            bed(sc, rng, tile, lift, stops, 900, 0.0030)
            # crumbs of it, bits of shell and weed
            s = Soup()
            n = 90000
            p = rng.uniform(-0.05, tile + 0.05, (n, 2))
            r = 0.0010 + 0.0055 * rng.uniform(0.0, 1.0, n) ** 6
            c = algae.ramp(rng.uniform(0.0, 1.0, n), stops) * rng.uniform(0.5, 1.4, (n, 1))
            pale = rng.uniform(0.0, 1.0, n) < 0.007
            c[pale] = np.array([0.24, 0.185, 0.105])
            s.beads(np.concatenate([p, (lift(p[:, 0], p[:, 1]) + r * 0.25)[:, None]], axis=1), rng.normal(0.0, 1.0, (n, 3)), r, c * 0.8, c, 0.1, 4, 6)
            sc.collection.objects.link(bpy.data.objects.new("crumbs", s.mesh("crumbs")))
            sow(sc, rng, lots(rng, "fluff", 2), 420, 0.04, tile, lift, 1.4, where(5, -0.1, 0.8))
            sow(sc, rng, lots(rng, "rust", 2), 160, 0.04, tile, lift, 1.4, where(6, 0.1, 0.9))
            sow(sc, rng, lots(rng, "moss", 2), 90, 0.04, tile, lift, 1.4, where(7, 0.1, 0.9))
            photograph(sc, "silt", tile, 1024, 0.75)
            continue
        bed(sc, rng, tile, lift, dirt)
        own = cushions(rng, tile, 7, 0.235)
        few = cushions(rng, tile, 5, 0.17)
        if which == "green":
            sow(sc, rng, lots(rng, "moss", 4), 1500, 0.20, tile, lift, 1.25, None, own)
            sow(sc, rng, lots(rng, "grape", 3), 900, 0.12, tile, lift, 1.0, where(1, 0.1, 0.6), few)
            sow(sc, rng, lots(rng, "rust", 2), 360, 0.15, tile, lift, 1.0, where(2, 0.25, 0.7))
            sow(sc, rng, lots(rng, "fluff", 2), 420, 0.13, tile, lift, 1.0, where(3, 0.1, 0.7))
        else:
            sow(sc, rng, lots(rng, "rust", 4), 1300, 0.19, tile, lift, 1.25, None, own)
            sow(sc, rng, lots(rng, "fluff", 3), 800, 0.17, tile, lift, 1.0, where(1, -0.1, 0.6), few)
            sow(sc, rng, lots(rng, "moss", 2), 520, 0.16, tile, lift, 1.0, where(2, 0.0, 0.6))
            sow(sc, rng, lots(rng, "twig", 2), 120, 0.16, tile, lift, 0.7, where(3, 0.1, 0.8))
        photograph(sc, "carpet_" + which, tile, 1024, 0.5)


# ----------------------------------------------------------------- where it all is
# Metres of the world, x east and z south. The garden lies on the terrace between the islet
# (north-east of it) and the shore of Santa Cruz.
RECT = (1206.0, 613.0, 64.0, 48.0)          # the ground garden.png covers
MIDDLE, HALF = (1238.0, 637.0), (26.5, 17.5)
TREES = [       # (which, x, z, turned by, scale)
    ("tree_0", 1233.5, 635.0, 205.0, 1.08), ("tree_1", 1246.5, 642.5, 24.0, 1.12),
    ("branch_0", 1233.05, 634.10, 142.0, 1.0), ("branch_0", 1226.6, 643.6, 40.0, 1.10), ("branch_1", 1240.8, 639.4, 78.0, 1.05),
    ("branch_1", 1253.4, 634.6, 215.0, 1.15), ("branch_2", 1229.3, 638.6, 300.0, 1.0), ("branch_2", 1222.0, 632.0, 120.0, 1.15),
    ("branch_2", 1243.4, 648.2, 10.0, 1.05), ("branch_3", 1219.6, 639.4, 75.0, 1.1), ("branch_3", 1250.6, 627.8, 190.0, 1.0),
    ("branch_2", 1240.0, 631.8, 150.0, 1.10),
]
# the seahorses: (which of TREES, which of its holds, size, colour (scripts/camano.gd), side); the
# first one sits as in the photo, at the worn end of a branch with the forked trunk behind
HORSES = [(2, 0, 1.50, 0, -1), (0, 0, 1.45, 1, 1), (0, 2, 1.30, 3, 1), (1, 0, 1.50, 2, 1), (1, 1, 1.35, 0, -1), (3, 1, 1.35, 2, 1),
          (4, 0, 1.30, 1, 1), (4, 1, 1.35, 3, -1), (6, 0, 1.30, 0, 1), (8, 0, 1.40, 1, -1)]
BARE = [(1236.6, 638.8, 1.7), (1229.6, 646.2, 1.4), (1252.6, 639.6, 1.5), (1241.8, 627.6, 1.3)]     # silt to rest on (batfish)
KINDS = ["moss_0", "moss_1", "grape_0", "grape_1", "rust_0", "rust_1", "fluff_0", "twig_0"]
GROUP = 5.0         # metres: the clumps are drawn by squares this wide
APART = 0.33        # and stand about this far from each other


def low_holds():
    """Where (x, z) the seahorses sit low, from the holds make_wood wrote down."""
    with open(os.path.join(OUT, "wood.json")) as f:
        about = json.load(f)
    out = []
    for tree, hold, *_ in HORSES:
        which, x, z, yaw, k = TREES[tree]
        p = about[which]["holds"][hold]
        c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        if p[1] * k < 0.6:
            out.append((x + (c * p[0] + s * p[2]) * k, z + (c * p[2] - s * p[0]) * k))
    return out


def smooth(a, b, x):
    k = np.clip((x - a) / (b - a), 0.0, 1.0)
    return k * k * (3.0 - 2.0 * k)


def fields(x, z):
    """What there is at a place: how much of the garden (0 its edge .. 1), bare silt, rusty
    algae, sea grapes, and how the carpet swells."""
    def soft(size, seed, octaves=3):
        return np.clip((fbm(x / size, z / size, 0.0, seed, octaves) - 0.5) * 2.3 + 0.5, 0.0, 1.0)
    e = np.hypot((x - MIDDLE[0]) / HALF[0], (z - MIDDLE[1]) / HALF[1])
    garden = 1.0 - smooth(0.80, 1.06, e + 0.42 * (soft(9.0, 3) - 0.5) + 0.12 * (soft(2.2, 4) - 0.5))
    silt = smooth(0.74, 0.88, soft(5.2, 11, 4)) * 0.95
    ragged = 0.55 * (soft(1.3, 12, 4) - 0.5)
    for cx, cz, r in BARE:
        silt = np.maximum(silt, 1.0 - smooth(0.62, 1.12, np.hypot(x - cx, z - cz) / r + ragged))
    for which, cx, cz, _, k in TREES:           # the swell digs round what stands in its way
        r = {"tree_0": 1.25, "branch_3": 0.95}.get(which, 0.0) * k
        if r > 0.0:
            silt = np.maximum(silt, 1.0 - smooth(0.55, 1.25, np.hypot(x - cx, z - cz) / r + ragged))
    for cx, cz in low_holds():                  # nothing hides a seahorse
        silt = np.maximum(silt, 1.0 - smooth(0.55, 1.25, np.hypot(x - cx, z - cz) / 0.62 + ragged))
    rust = smooth(0.52, 0.74, soft(6.4, 21, 4)) + 0.75 * smooth(0.0, 0.35, silt) * smooth(0.40, 0.60, soft(1.7, 22))
    grape = smooth(0.52, 0.72, soft(4.4, 31, 4))
    swell = soft(3.1, 41)
    return garden, np.clip(silt, 0.0, 1.0), np.clip(rust, 0.0, 1.0), grape, swell


FINE = 0.2          # metres between the points of the swells
TALL = 0.5          # the swell that is 255 in garden_swell.bin


def swells():
    """How high the carpet stands over the ground, every FINE metres of RECT (rows from north
    to south): cushions of all sizes that press against each other, flat on the bare silt."""
    x0, z0, w, h = RECT
    nx, nz = int(round(w / FINE)) + 1, int(round(h / FINE)) + 1
    gx, gz = np.meshgrid(x0 + np.arange(nx) * FINE, z0 + np.arange(nz) * FINE)
    rng = np.random.default_rng(5150)
    out = np.zeros((nz, nx))
    for apart, wide, high in ((1.5, (0.75, 1.35), (0.10, 0.30)), (0.62, (0.32, 0.62), (0.07, 0.24))):
        px, pz = np.meshgrid(np.arange(x0, x0 + w, apart), np.arange(z0, z0 + h, apart))
        px = (px + rng.uniform(-0.5, 0.5, px.shape) * apart).ravel()
        pz = (pz + rng.uniform(-0.5, 0.5, pz.shape) * apart).ravel()
        for x, z, r, a, b, s in zip(px, pz, rng.uniform(*wide, px.size), rng.uniform(*high, px.size), rng.uniform(0.0, math.pi, px.size),
                                    rng.uniform(0.65, 1.0, px.size)):
            i0, i1 = max(int((x - r - x0) / FINE), 0), min(int((x + r - x0) / FINE) + 2, nx)
            j0, j1 = max(int((z - r - z0) / FINE), 0), min(int((z + r - z0) / FINE) + 2, nz)
            if i0 >= i1 or j0 >= j1:
                continue
            dx, dz = gx[j0:j1, i0:i1] - x, gz[j0:j1, i0:i1] - z
            u, v = dx * math.cos(b) + dz * math.sin(b), (dz * math.cos(b) - dx * math.sin(b)) / s
            out[j0:j1, i0:i1] = np.maximum(out[j0:j1, i0:i1], a * np.sqrt(np.maximum(1.0 - (u * u + v * v) / (r * r), 0.0)))
    out = 0.55 * out + 0.45 * 0.25 * (np.roll(out, 1, 0) + np.roll(out, -1, 0) + np.roll(out, 1, 1) + np.roll(out, -1, 1))
    garden, silt, _, _, swell = fields(gx, gz)
    cover = smooth(0.15, 0.80, garden * (1.0 - silt))
    return cover * (0.03 + out * (0.70 + 0.65 * swell)) - 0.03 * (1.0 - cover)


def make_map(_only=()):
    x0, z0, w, h = RECT
    up = swells()
    np.clip(np.round((up + 0.03) / TALL * 255.0), 0, 255).astype(np.uint8).tofile(os.path.join(OUT, "garden_swell.bin"))
    print("   swells up to %.2f m, %.2f on average" % (up.max(), up[up > 0.0].mean()))
    n = 8                                       # pixels a metre
    gx, gz = np.meshgrid(x0 + (np.arange(int(w) * n) + 0.5) / n, z0 + (np.arange(int(h) * n) + 0.5) / n)
    garden, silt, rust, _, _ = fields(gx, gz)
    save("garden", np.stack([garden, silt, rust], axis=2)[::-1])     # its first row is the north one
    # the clumps
    rng = np.random.default_rng(90210)
    gx, gz = np.meshgrid(np.arange(x0, x0 + w, APART), np.arange(z0, z0 + h, APART))
    x = (gx + rng.uniform(-0.42, 0.42, gx.shape) * APART).ravel()
    z = (gz + rng.uniform(-0.42, 0.42, gz.shape) * APART).ravel()
    garden, silt, rust, grape, swell = fields(x, z)
    cover = garden * (1.0 - silt)
    u, v, s = rng.uniform(0.0, 1.0, (3, len(x)))
    lone = 0.05 * smooth(0.3, 0.8, garden)                          # one here and there on the silt too
    keep = u < np.maximum(smooth(0.12, 0.55, cover), lone)
    edge = smooth(0.10, 0.35, silt) * (1.0 - smooth(0.75, 1.0, silt))
    p_fluff = np.clip(0.05 + 0.45 * edge, 0.0, 1.0)
    p_twig = np.full(len(x), 0.06) + 0.06 * rust
    p_rust = np.clip(0.15 + 0.62 * rust, 0.0, 1.0) * (1.0 - p_fluff)
    p_grape = np.clip(0.06 + 0.80 * grape, 0.0, 1.0) * (1.0 - p_fluff - 0.75 * p_rust)
    cut = np.cumsum(np.stack([p_fluff, p_twig, p_rust * 0.55, p_rust * 0.45, p_grape * 0.5, p_grape * 0.5]), axis=0)
    kind = np.select([v < c for c in cut], [6, 7, 4, 5, 2, 3], np.where(rng.uniform(0.0, 1.0, len(x)) < 0.6, 0, 1))
    size = (0.92 + 0.80 * swell) * (0.62 + 0.38 * smooth(0.2, 0.9, cover)) * (0.86 + 0.30 * s)
    size = np.where(silt > 0.8, size * 0.62, size)
    yaw = rng.uniform(0.0, math.tau, len(x))
    cx, cz = np.floor((x - x0) / GROUP).astype(int), np.floor((z - z0) / GROUP).astype(int)
    order = np.lexsort((kind, cx, cz))
    order = order[keep[order]]
    runs, rows = [], np.stack([x, z, yaw, size], axis=1)[order].astype(np.float32)
    key = np.stack([cx, cz, kind], axis=1)[order]
    start = np.flatnonzero(np.concatenate([[True], (np.diff(key, axis=0) != 0).any(axis=1)]))
    for a, b in zip(start, np.append(start[1:], len(key))):
        runs.append([int(k) for k in key[a]] + [int(a), int(b - a)])
    rows.tofile(os.path.join(OUT, "garden.bin"))
    facts = {"rect": RECT, "middle": MIDDLE, "half": HALF, "group": GROUP, "swell": [FINE, TALL, 0.03], "kinds": KINDS, "bare": BARE,
             "trees": [{"id": i, "at": [a, b], "yaw": c, "scale": d} for i, a, b, c, d in TREES],
             "horses": HORSES, "runs": runs}
    with open(os.path.join(OUT, "garden.json"), "w", newline="\n") as f:
        json.dump(facts, f, separators=(",", ":"))
    print("  ", len(rows), "clumps in", len(runs), "groups;", ", ".join(f"{k} {int((key[:, 2] == i).sum())}" for i, k in enumerate(KINDS)))
    print("   garden %.0f m2, bare %.0f%%" % (garden.sum() * APART ** 2, 100.0 * (silt * garden).sum() / garden.sum()))


# ----------------------------------------------------------------- the clumps
# (kind, radius, height): as they stand on the ground at scale 1
PLANTS = {
    "moss_0": ("moss", 0.26, 0.27), "moss_1": ("moss", 0.24, 0.21), "grape_0": ("grape", 0.22, 0.21), "grape_1": ("grape", 0.18, 0.17),
    "rust_0": ("rust", 0.25, 0.26), "rust_1": ("rust", 0.21, 0.20), "fluff_0": ("fluff", 0.23, 0.15), "twig_0": ("twig", 0.15, 0.25),
}


def make_plants(only=()):
    fresh()
    for name in only or PLANTS:
        kind, r, h = PLANTS[name]
        rng = np.random.default_rng(6400 + sum(map(ord, name)) * 17)
        export(OUT, name, [("algae", clump(kind, rng, r, h))])
        export(OUT, name + "_far", [("algae", clump(kind, rng, r, h, True))])


# ----------------------------------------------------------------- the wood
def make_wood(only=()):
    """The trees, and what the game must know of them (wood.json, in its own axes: y up)."""
    fresh()
    path = os.path.join(OUT, "wood.json")
    facts = json.load(open(path)) if os.path.exists(path) else {}

    def turned(v):
        return [round(float(v[0]), 4), round(float(v[2]), 4), round(float(-v[1]), 4)]
    for name in only or wood.TREES:
        timber, soft, solid, holds = wood.build(name)
        export(OUT, name, [("wood", timber)])
        export(OUT, name + "_fur", [("algae", soft)])
        facts[name] = {
            "solid": [turned(s[:3]) + turned(s[3:6]) + [round(float(s[6]), 4)] for s in solid],
            "holds": [turned(p) + turned(d) + [round(r, 4)] for p, d, r in holds],
        }
        print("   ", len(solid), "capsules,", len(holds), "holds")
    with open(path, "w", newline="\n") as f:
        json.dump(facts, f, separators=(",", ":"))


def make_bark(_only=()):
    """wood_{albedo,normal}.png: 0.3 m round the limb by 0.62 m along it, dark wood gone soft
    under water; its alpha ranks the specks of silt that settle on it, the first to come first."""
    res = 512 if DRAFT else 1024
    y, x = np.mgrid[0:res, 0:res] / res
    th = x * math.tau
    cx, cy = np.cos(th) / math.tau, np.sin(th) / math.tau       # so that it closes round the limb

    def round_(fx, fy, seed, octaves=4):
        # along the limb it closes by going over into itself
        a = fbm(cx * fx * 2.0, cy * fx * 2.0 + 40.0, y * fy, seed, octaves)
        b = fbm(cx * fx * 2.0, cy * fx * 2.0 + 40.0, (y - 1.0) * fy, seed, octaves)
        k = np.clip((y - 0.8) / 0.2, 0.0, 1.0)
        k = k * k * (3.0 - 2.0 * k)
        return a * (1.0 - k) + b * k
    warp = round_(3.0, 3.0, 31)
    grain = round_(34.0, 3.0, 11, 5)
    crack = np.abs(round_(15.0, 2.2, 17, 4) + 0.22 * (warp - 0.5) - 0.5) * 2.0
    crack = np.clip(1.0 - crack / 0.13, 0.0, 1.0) ** 1.5
    pores = round_(70.0, 40.0, 23, 3)
    h = 0.55 * grain + 0.25 * warp + 0.10 * pores - 0.60 * crack
    tone = np.clip(0.15 + 0.95 * (0.6 * grain + 0.4 * warp) - 0.55 * crack + 0.12 * (pores - 0.5), 0.0, 1.0)
    rgb = algae.ramp(tone, ((0.0085, 0.0070, 0.0055), (0.026, 0.0195, 0.0130), (0.058, 0.042, 0.026), (0.100, 0.076, 0.050)))
    # the specks: three sizes of crumbs, each with its rank, thick where the wood is hollow
    rank = np.zeros((res, res))
    for n, seed in ((46, 41), (84, 43), (150, 47)):
        f1, _, who, _, _ = cells_round(x * n, y * n * 2, n, n * 2, seed)
        rank = np.maximum(rank, np.where(f1 < 0.44, np.sqrt(np.clip(1.0 - (f1 / 0.44) ** 2, 0.0, 1.0)) * (0.25 + 0.75 * who), 0.0))
    drift = round_(8.0, 8.0, 53)
    rank = np.clip(0.62 * rank + 0.42 * drift + 0.10 * crack, 0.0, 1.0)
    order = np.argsort(np.argsort(rank.ravel())).reshape(res, res) / (res * res - 1.0)
    save("wood_albedo", srgb(rgb), order)
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * res / 512.0
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * res / 512.0
    save("wood_normal", unit(np.stack([-dx * 9.0, -dy * 9.0, np.ones_like(h)], axis=2)) * 0.5 + 0.5)


def cells_round(x, y, nx, ny, seed):
    """fauna_common.cells on a sheet that closes on itself, nx by ny cells."""
    ix, iy = np.floor(x), np.floor(y)
    rng = np.random.default_rng(seed)
    px, py, own = (rng.uniform(0.0, 1.0, (ny, nx)) for _ in range(3))
    f1, f2, who = np.full(x.shape, 9.0), np.full(x.shape, 9.0), np.zeros(x.shape)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cx, cy = (ix + dx).astype(int), (iy + dy).astype(int)
            i, j = cx % nx, cy % ny
            d = np.hypot(cx + 0.15 + 0.7 * px[j, i] - x, cy + 0.15 + 0.7 * py[j, i] - y)
            near = d < f1
            f2 = np.where(near, f1, np.minimum(f2, d))
            who = np.where(near, own[j, i], who)
            f1 = np.where(near, d, f1)
    return f1, f2, who, None, None


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    stages = {"cells": make_cells, "sheet": make_sheet, "ground": make_ground, "plants": make_plants, "wood": make_wood, "bark": make_bark, "map": make_map}
    for arg in args or list(stages):
        name, _, only = arg.partition("=")
        print("==", name, only)
        stages[name]([k for k in only.split(",") if k])


if __name__ == "__main__":
    main()
