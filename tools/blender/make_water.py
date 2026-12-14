# Bakes the sea's detail textures from Blender's ocean simulation.
#   blender --background --factory-startup --python tools/blender/make_water.py -- [--preview]
#
# Blender's Ocean modifier (an FFT ocean with a real wave spectrum) is periodic
# over its spatial size, so everything baked from it tiles seamlessly:
#   water_normal.png    tangent-space normals of the small waves (RGB)
#   water_foam.png      R: foam from the ocean's own crest folding,
#                       G: tileable bubbly foam pattern (for the shoreline)
#   water_caustics.png  sunlight focused by those waves onto a floor below
#                       (photons refracted through the surface and splatted)
import bpy, os, sys, math
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "textures", "water")
os.makedirs(OUT, exist_ok=True)
SIZE = 1024


def ocean_grid(choppiness, time=10.0, foam=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.mesh.primitive_plane_add(size=2)
    ob = bpy.context.active_object
    m = ob.modifiers.new("Ocean", "OCEAN")
    m.geometry_mode = "GENERATE"
    m.resolution = 16
    if hasattr(m, "viewport_resolution"):
        m.viewport_resolution = 16
    m.spatial_size = 20
    m.size = 1.0
    m.spectrum = "PHILLIPS"
    m.wave_scale = 1.0
    m.wind_velocity = 9.0
    m.wave_alignment = 0.35
    m.wave_direction = 0.6
    m.damping = 0.5
    m.choppiness = choppiness
    m.random_seed = 7
    m.time = time
    if foam:
        m.use_foam = True
        m.foam_layer_name = "foam"
        m.foam_coverage = 0.25
    dg = bpy.context.evaluated_depsgraph_get()
    me = ob.evaluated_get(dg).to_mesh()
    P = np.array([v.co[:] for v in me.vertices])
    F = None
    if foam:
        col = me.color_attributes.get("foam") or (me.vertex_colors.get("foam") if hasattr(me, "vertex_colors") else None)
        if col is not None:
            vals = np.zeros(len(me.vertices))
            if col.domain == "CORNER":
                for loop in me.loops:
                    vals[loop.vertex_index] = col.data[loop.index].color[0]
            else:
                vals = np.array([d.color[0] for d in col.data])
            F = vals
    return P, F


# --- height field (no choppiness: vertices stay on the grid)
P, _ = ocean_grid(0.0)
xs = np.unique(np.round(P[:, 0], 5))
ys = np.unique(np.round(P[:, 1], 5))
n = len(xs)
print("ocean grid", n, "x", len(ys), "extent", xs.min(), xs.max(), "height range", P[:, 2].min(), P[:, 2].max())
ix = np.searchsorted(xs, np.round(P[:, 0], 5))
iy = np.searchsorted(ys, np.round(P[:, 1], 5))
H = np.zeros((len(ys), n))
H[iy, ix] = P[:, 2]
# the generated plane repeats its first row/column at the far edge
if np.allclose(H[0], H[-1], atol=1e-4):
    H = H[:-1, :-1]
period = (xs.max() - xs.min()) * (H.shape[1]) / (n - 1)
N = H.shape[0]
print("periodic grid", N, "period m", period)


def upsample(A, size):
    """Periodic bicubic-ish (Fourier) resampling: exact for a band-limited field."""
    Fk = np.fft.fft2(A)
    out = np.zeros((size, size), dtype=complex)
    h = A.shape[0] // 2
    out[:h, :h] = Fk[:h, :h]
    out[:h, -h:] = Fk[:h, -h:]
    out[-h:, :h] = Fk[-h:, :h]
    out[-h:, -h:] = Fk[-h:, -h:]
    return np.real(np.fft.ifft2(out)) * (size * size) / (A.shape[0] * A.shape[1])


Hs = upsample(H, SIZE)
cell = period / SIZE
gx = (np.roll(Hs, -1, 1) - np.roll(Hs, 1, 1)) / (2 * cell)
gy = (np.roll(Hs, -1, 0) - np.roll(Hs, 1, 0)) / (2 * cell)
nrm = np.stack([-gx, -gy, np.ones_like(gx)], -1)
nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
print("max slope", np.abs(gx).max(), np.abs(gy).max())


def save(name, rgb):
    rgb = np.clip(rgb, 0.0, 1.0)
    img = bpy.data.images.new(name, SIZE, SIZE, alpha=True, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    px = np.ones((SIZE, SIZE, 4))
    px[..., :3] = rgb
    img.pixels.foreach_set(px.ravel().astype(np.float32))
    img.filepath_raw = os.path.join(OUT, name + ".png")
    img.file_format = "PNG"
    img.save()
    print("saved", name)


save("water_normal", nrm * 0.5 + 0.5)

# --- caustics: refract vertical sunlight through the surface, splat photons on a floor
D = float(argv[argv.index("--depth") + 1]) if "--depth" in argv else 6.0   # floor depth below the surface (m of this tile)
eta = 1.0 / 1.333
# light is focused by the larger ripples: low-pass the surface (keep > ~1.5 m)
Fk = np.fft.fft2(Hs)
fq = np.fft.fftfreq(SIZE, d=cell)
FX, FY = np.meshgrid(fq, fq)
Hc = np.real(np.fft.ifft2(Fk * np.exp(-((FX ** 2 + FY ** 2) * (1.5 ** 2)) * 2.0)))
cgx = (np.roll(Hc, -1, 1) - np.roll(Hc, 1, 1)) / (2 * cell)
cgy = (np.roll(Hc, -1, 0) - np.roll(Hc, 1, 0)) / (2 * cell)
cn = np.stack([-cgx, -cgy, np.ones_like(cgx)], -1)
cn /= np.linalg.norm(cn, axis=-1, keepdims=True)
I = np.array([0.0, 0.0, -1.0])
cosi = -(cn @ I)
k = 1.0 - eta * eta * (1.0 - cosi * cosi)
T = eta * I[None, None, :] + (eta * cosi - np.sqrt(k))[..., None] * cn
ox = T[..., 0] / -T[..., 2] * D
oy = T[..., 1] / -T[..., 2] * D
yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float64)
px_ = (xx + ox / cell) % SIZE
py_ = (yy + oy / cell) % SIZE
acc = np.zeros((SIZE, SIZE))
x0 = np.floor(px_).astype(int)
y0 = np.floor(py_).astype(int)
fx = px_ - x0
fy = py_ - y0
for dx, dy, w in ((0, 0, (1 - fx) * (1 - fy)), (1, 0, fx * (1 - fy)), (0, 1, (1 - fx) * fy), (1, 1, fx * fy)):
    np.add.at(acc, ((y0 + dy) % SIZE, (x0 + dx) % SIZE), w)
# soften: tiny periodic blur
for _ in range(2):
    acc = (acc * 4 + np.roll(acc, 1, 0) + np.roll(acc, -1, 0) + np.roll(acc, 1, 1) + np.roll(acc, -1, 1)) / 8.0
c = acc / acc.mean()
c = np.clip((c - 0.6) / 2.4, 0.0, 1.0) ** 0.8
print("caustics mean", c.mean(), "p99", np.percentile(c, 99))
save("water_caustics", np.repeat(c[..., None], 3, -1))

# --- foam: crest folding from the choppy ocean + tileable bubble pattern
Pc, Fo = ocean_grid(1.2, foam=True)
crest = np.zeros((SIZE, SIZE))
if Fo is not None and Fo.max() > 0:
    # same topology as the plain grid: put foam values back on it
    Fg = np.zeros((len(ys), n))
    Fg[iy, ix] = Fo
    Fg = Fg[:N, :N]
    crest = np.clip(upsample(Fg, SIZE), 0.0, 1.0)
    crest = crest / max(crest.max(), 1e-6)
print("crest foam mean", crest.mean())
# tileable worley bubbles (two octaves)
rng = np.random.default_rng(3)


def worley(cells, second=False):
    pts = rng.random((cells, cells, 2))
    u = (np.arange(SIZE) + 0.5) / SIZE * cells
    U, V = np.meshgrid(u, u)
    ci, cj = np.floor(U).astype(int), np.floor(V).astype(int)
    best = np.full((SIZE, SIZE), 9.0)
    best2 = np.full((SIZE, SIZE), 9.0)
    for di in (-1, 0, 1):
        for dj in (-1, 0, 1):
            ni, nj = ci + di, cj + dj
            p = pts[nj % cells, ni % cells]
            d = np.hypot(ni + p[..., 0] - U, nj + p[..., 1] - V)
            best2 = np.where(d < best, best, np.minimum(best2, d))
            best = np.minimum(best, d)
    return (best2 - best) if second else best


# lace: foam gathers along the borders of cells (F2 - F1 small), with
# finer cells inside and a few holes
web = 1.0 - np.clip(worley(14, True) / 0.35, 0, 1)
web2 = 1.0 - np.clip(worley(40, True) / 0.3, 0, 1)
holes = np.clip(worley(90) / 0.45, 0, 1)
lace = np.clip(web * 0.8 + web2 * 0.5, 0, 1) * (0.55 + 0.45 * holes)
lace = np.clip((lace - 0.15) / 0.75, 0, 1)
crest = np.clip((crest - 0.35) / 0.65, 0, 1)
save("water_foam", np.stack([crest, lace, np.zeros_like(lace)], -1))

if "--preview" in argv:
    print("preview: textures written to", OUT)
