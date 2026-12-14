# Builds the 1:100 Galapagos world from assets/data/galapagos.json:
#   assets/data/world_sdf.bin   zlib(float32 signed distance to the coast, metres; + sea, - land)
#   assets/data/world_ids.bin   zlib(uint8 nearest-island index + 1, coarse grid)
#   assets/data/world.json      grid layout, geo mapping, spawn, landmarks, per-island coastal spots
#   assets/data/world_chart.png depth / relief chart for the in-game map
# Pure Python (stdlib only). World axes: +x east, -z north, 1 m = 100 m real.
import json, math, os, struct, zlib
from array import array

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "assets", "data")
SCALE = 100.0
MX = 111320.0 / SCALE          # metres per degree of longitude (equator)
MZ = 110574.0 / SCALE          # metres per degree of latitude
LON0, LON1 = -92.4, -88.8      # grid extent
LAT0, LAT1 = -1.75, 2.0
CELL = 4.0
ID_CELL = 16.0
SITE = (-91.40, -0.26)          # Bolivar Channel (dive start)
INF = 1e20


def gx(lon):
    return (lon - LON0) * MX


def gz(lat):
    return (LAT1 - lat) * MZ


W = int(math.ceil(gx(LON1) / CELL))
H = int(math.ceil(gz(LAT0) / CELL))
print("grid %d x %d cells (%.0f x %.0f m)" % (W, H, W * CELL, H * CELL))

islands = json.load(open(os.path.join(DATA, "galapagos.json"), encoding="utf-8"))["islands"]

# ---------------------------------------------------------------- rasterise
land = bytearray(W * H)
ident = bytearray(W * H)       # island index + 1 on land
for ii, isl in enumerate(islands):
    rings = isl["polys"]
    if not rings:   # point-only islets: a small disc
        cx, cz = gx(isl["center"][0]) / CELL, gz(isl["center"][1]) / CELL
        for j in range(int(cz) - 2, int(cz) + 3):
            for i in range(int(cx) - 2, int(cx) + 3):
                if 0 <= i < W and 0 <= j < H and (i - cx) ** 2 + (j - cz) ** 2 <= 4.5:
                    land[j * W + i] = 1
                    ident[j * W + i] = ii + 1
        continue
    for ring in rings:
        pts = [(gx(p[0]) / CELL, gz(p[1]) / CELL) for p in ring]
        jmin = max(0, int(min(p[1] for p in pts)))
        jmax = min(H - 1, int(max(p[1] for p in pts)) + 1)
        n = len(pts)
        for j in range(jmin, jmax + 1):
            y = j + 0.5
            xs = []
            for k in range(n):
                x1, y1 = pts[k]
                x2, y2 = pts[(k + 1) % n]
                if (y1 <= y < y2) or (y2 <= y < y1):
                    xs.append(x1 + (y - y1) * (x2 - x1) / (y2 - y1))
            xs.sort()
            for a in range(0, len(xs) - 1, 2):
                i0 = max(0, int(math.ceil(xs[a] - 0.5)))
                i1 = min(W - 1, int(math.floor(xs[a + 1] - 0.5)))
                row = j * W
                for i in range(i0, i1 + 1):
                    land[row + i] = 1
                    ident[row + i] = ii + 1
print("land cells:", sum(land))


# ---------------------------------------------------------------- distance transform
def edt1d(f, n, d, v, z):
    k = 0
    v[0] = 0
    z[0] = -INF
    z[1] = INF
    for q in range(1, n):
        fq = f[q] + q * q
        while True:
            vk = v[k]
            s = (fq - (f[vk] + vk * vk)) / (2.0 * (q - vk))
            if s <= z[k]:
                k -= 1
            else:
                break
        k += 1
        v[k] = q
        z[k] = s
        z[k + 1] = INF
    k = 0
    for q in range(n):
        while z[k + 1] < q:
            k += 1
        vk = v[k]
        d[q] = (q - vk) * (q - vk) + f[vk]


def edt(target):
    """Squared distance (cells) from every cell to the nearest cell where target is 1."""
    g = array("d", [0.0 if t else INF for t in target])
    m = max(W, H)
    f = [0.0] * m
    d = [0.0] * m
    v = [0] * m
    z = [0.0] * (m + 1)
    for i in range(W):          # columns
        for j in range(H):
            f[j] = g[j * W + i]
        edt1d(f, H, d, v, z)
        for j in range(H):
            g[j * W + i] = d[j]
    for j in range(H):          # rows
        row = j * W
        f[:W] = g[row:row + W]
        edt1d(f, W, d, v, z)
        g[row:row + W] = array("d", d[:W])
    return g


d_land = edt(land)
d_sea = edt(bytes(1 - b for b in land))
sdf = array("f", [0.0] * (W * H))
for k in range(W * H):
    if land[k]:
        sdf[k] = -(math.sqrt(d_sea[k]) * CELL - CELL * 0.5)
    else:
        sdf[k] = math.sqrt(d_land[k]) * CELL - CELL * 0.5
del d_land, d_sea
print("sdf done")

# ---------------------------------------------------------------- nearest island (coarse BFS)
IW, IH = int(math.ceil(W * CELL / ID_CELL)), int(math.ceil(H * CELL / ID_CELL))
r = int(ID_CELL / CELL)
ids = bytearray(IW * IH)
frontier = []
for j in range(IH):
    for i in range(IW):
        best = 0
        for jj in range(j * r, min(H, j * r + r)):
            for ii in range(i * r, min(W, i * r + r)):
                if ident[jj * W + ii]:
                    best = ident[jj * W + ii]
                    break
            if best:
                break
        if best:
            ids[j * IW + i] = best
            frontier.append(j * IW + i)
while frontier:
    nxt = []
    for k in frontier:
        j, i = divmod(k, IW)
        for dj in (-1, 0, 1):
            for di in (-1, 0, 1):
                jj, ii = j + dj, i + di
                if 0 <= jj < IH and 0 <= ii < IW and not ids[jj * IW + ii]:
                    ids[jj * IW + ii] = ids[k]
                    nxt.append(jj * IW + ii)
    frontier = nxt


def sd(x, z):   # grid metres -> sdf (nearest cell)
    i = min(W - 1, max(0, int(x / CELL)))
    j = min(H - 1, max(0, int(z / CELL)))
    return sdf[j * W + i]


# ---------------------------------------------------------------- spawn and landmarks
sx, sz = gx(SITE[0]), gz(SITE[1])
best = None
for j in range(int((sz - 300) / CELL), int((sz + 300) / CELL)):
    for i in range(int((sx - 300) / CELL), int((sx + 300) / CELL)):
        x, z = (i + 0.5) * CELL, (j + 0.5) * CELL
        dd = sdf[j * W + i]
        dist = math.hypot(x - sx, z - sz)
        if dist > 300:
            continue
        score = min(dd, 45.0) * 10.0 - dist * 0.15
        if best is None or score > best[0]:
            best = (score, x, z, dd)
ox, oz = best[1], best[2]
print("spawn: %.0f m from SITE, %.1f m from the coast" % (math.hypot(ox - sx, oz - sz), best[3]))


def pick(rmin, rmax, dmin, dmax, prefer=None, step=8.0):
    cand = None
    for j in range(int((oz - rmax) / step), int((oz + rmax) / step)):
        for i in range(int((ox - rmax) / step), int((ox + rmax) / step)):
            x, z = (i + 0.5) * step, (j + 0.5) * step
            if not (0 <= x < W * CELL and 0 <= z < H * CELL):
                continue
            dist = math.hypot(x - ox, z - oz)
            dd = sd(x, z)
            if not (rmin <= dist <= rmax and dmin <= dd <= dmax):
                continue
            score = -abs(dist - (rmin + rmax) * 0.5) * 0.2 + (prefer(x - ox, z - oz) if prefer else 0.0)
            if cand is None or score > cand[0]:
                cand = (score, x - ox, z - oz)
    return [round(cand[1], 1), round(cand[2], 1)] if cand else None


vent = pick(160, 380, 110, 400)
trench = pick(300, 900, 240, 2000)
arch = pick(55, 140, 35, 70)
reef = pick(25, 90, 20, 40)
print("vent", vent, "trench", trench, "arch", arch)

# coastal spots for each island (sea points ~35 m out, around the island)
out_islands = []
for ii, isl in enumerate(islands):
    cells = [(k % W, k // W) for k in range(W * H) if ident[k] == ii + 1] if False else None
    cx, cz = gx(isl["center"][0]), gz(isl["center"][1])
    spots = []
    n_dirs = 6 if isl["kind"] == "island" else 2
    for a in range(n_dirs):
        ang = a * 2 * math.pi / n_dirs + 0.3
        for t in range(0, 900, 4):
            x, z = cx + math.cos(ang) * t, cz + math.sin(ang) * t
            if not (0 <= x < W * CELL and 0 <= z < H * CELL):
                break
            if sd(x, z) >= 35.0:
                spots.append([round(x - ox, 1), round(z - oz, 1)])
                break
    out_islands.append({"name": isl["name"], "kind": isl["kind"], "center": [round(cx - ox, 1), round(cz - oz, 1)], "spots": spots})

os.makedirs(DATA, exist_ok=True)
with open(os.path.join(DATA, "world_sdf.bin"), "wb") as f:
    f.write(zlib.compress(sdf.tobytes(), 6))
with open(os.path.join(DATA, "world_ids.bin"), "wb") as f:
    f.write(zlib.compress(bytes(ids), 9))
meta = {
    "scale": SCALE, "cell": CELL, "w": W, "h": H,
    "x0": round(-ox, 3), "z0": round(-oz, 3),            # world position of the grid corner
    "id_cell": ID_CELL, "id_w": IW, "id_h": IH,
    "lon0": LON0, "lat1": LAT1, "mx": MX, "mz": MZ,
    "origin_lon": round(LON0 + ox / MX, 5), "origin_lat": round(LAT1 - oz / MZ, 5),
    "vent": vent, "trench": trench, "arch": arch, "reef": reef,
    "islands": out_islands,
}
json.dump(meta, open(os.path.join(DATA, "world.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)

# ---------------------------------------------------------------- chart image
def base_height(d):
    if d >= 0:
        return -0.4 - 24.0 * (1 - math.exp(-d / 45.0)) - 70.0 * sstep(110, 260, d) - 90.0 * sstep(300, 650, d)
    l = -d
    return -0.4 + 1.3 * sstep(0, 10, l) + 16.0 * (1 - math.exp(-l / 110.0)) + 8.0 * sstep(150, 350, l)


def sstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


CW = 1024
CH = int(round(CW * H / W))
rows = []
for j in range(CH):
    row = bytearray([0])
    z = (j + 0.5) / CH * H * CELL
    for i in range(CW):
        x = (i + 0.5) / CW * W * CELL
        d = sd(x, z)
        h = base_height(d)
        if d < 0:
            dx = base_height(sd(x + 12, z)) - h
            dz = base_height(sd(x, z + 12)) - h
            shade = max(0.55, min(1.25, 1.0 - (dx * 0.7 - dz * 0.7) * 0.12))
            u = min(1.0, -d / 260.0)
            c = (0.62 - 0.22 * u, 0.56 - 0.12 * u, 0.42 - 0.12 * u)
            if -d < 6:
                c = (0.85, 0.8, 0.62)
            c = tuple(min(1.0, v * shade) for v in c)
        else:
            u = min(1.0, -h / 190.0)
            sh = (0.36, 0.78, 0.82)
            mid = (0.07, 0.33, 0.55)
            dp = (0.02, 0.07, 0.17)
            t = math.sqrt(u)
            c = tuple(sh[k] + (mid[k] - sh[k]) * t for k in range(3))
            c = tuple(c[k] + (dp[k] - c[k]) * u * u for k in range(3))
            if d < 5:
                c = (0.9, 0.95, 0.9)
        row += bytes(int(max(0, min(255, v * 255))) for v in c)
    rows.append(bytes(row))


def png_chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)


png = b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", struct.pack(">IIBBBBB", CW, CH, 8, 2, 0, 0, 0))
png += png_chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + png_chunk(b"IEND", b"")
open(os.path.join(DATA, "world_chart.png"), "wb").write(png)
print("chart %dx%d written" % (CW, CH))
