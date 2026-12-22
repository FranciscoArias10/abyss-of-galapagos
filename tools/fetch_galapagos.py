# Fetches simplified coastlines of the Galapagos islands and islets from
# OpenStreetMap (Nominatim) and writes assets/data/galapagos.json:
#   [{"name": "...", "kind": "island"|"islet", "polys": [[[lon, lat], ...], ...], "center": [lon, lat]}]
# Map data (c) OpenStreetMap contributors, ODbL. Respects the 1 request/s policy.
import json, os, time, urllib.parse, urllib.request

ISLANDS = [
    # (display name, query, kind)
    ("Isabela", "Isla Isabela, Galapagos", "island"),
    ("Fernandina", "Isla Fernandina, Galapagos", "island"),
    ("Santiago", "Isla Santiago, Galapagos", "island"),
    ("Santa Cruz", "Isla Santa Cruz, Galapagos", "island"),
    ("San Cristóbal", "Isla San Cristobal, Galapagos", "island"),
    ("Floreana", "Isla Floreana, Galapagos", "island"),
    ("Española", "Isla Española, Galapagos", "island"),
    ("Pinta", "Isla Pinta, Galapagos", "island"),
    ("Marchena", "Isla Marchena, Galapagos", "island"),
    ("Genovesa", "Isla Genovesa, Galapagos", "island"),
    ("Santa Fe", "Isla Santa Fe, Galapagos", "island"),
    ("Pinzón", "Isla Pinzon, Galapagos", "island"),
    ("Rábida", "Isla Rabida, Galapagos", "island"),
    ("Baltra", "Isla Baltra, Galapagos", "island"),
    ("Darwin", "Isla Darwin, Galapagos", "island"),
    ("Wolf", "Isla Wolf, Galapagos", "island"),
    ("Seymour Norte", "Isla Seymour Norte, Galapagos", "islet"),
    ("Bartolomé", "Isla Bartolome, Galapagos", "islet"),
    ("Plaza Sur", "Isla Plaza Sur, Galapagos", "islet"),
    ("Daphne Mayor", "Daphne Major|Isla Daphne|Daphne", "islet"),
    ("Tortuga", "Isla Tortuga, Galapagos", "islet"),
    ("Sombrero Chino", "Sombrero Chino, Galapagos", "islet"),
    ("Mosquera", "Islote Mosquera|Mosquera", "islet"),
    ("Gardner", "Isla Gardner|Gardner Island|Gardner", "islet"),
    ("Champion", "Islote Champion|Champion Island|Champion", "islet"),
    ("Enderby", "Isla Enderby, Galapagos", "islet"),
    ("Caldwell", "Isla Caldwell, Galapagos", "islet"),
    ("Corona del Diablo", "Corona del Diablo, Galapagos", "islet"),
    ("Roca Redonda", "Roca Redonda, Galapagos", "islet"),
    ("Cowley", "Isla Cowley, Galapagos", "islet"),
    ("Isla Eden", "Isla Eden, Galapagos", "islet"),
    ("Daphne Menor", "Daphne Minor|Daphne Menor", "islet"),
    ("León Dormido", "Kicker Rock|Roca León Dormido|Islote León Dormido", "islet"),
    ("Isla Lobos", "Isla Lobos, San Cristobal, Galapagos", "islet"),
    ("Tintoreras", "Las Tintoreras, Galapagos", "islet"),
    ("Albany", "Isla Albany|Albany", "islet"),
    ("Islotes Beagle", "Islotes Beagle|Beagle", "islet"),
    ("Nameless", "Nameless Island|Isla Sin Nombre", "islet"),
    ("Guy Fawkes", "Islas Guy Fawkes, Galapagos", "islet"),
    ("Bainbridge", "Rocas Bainbridge, Galapagos", "islet"),
]

# Islets drawn by hand: (name, where [lon, lat], outline in metres of the game, east and south
# of there). At 1:100 Camaño, off Academy Bay, would be a rock two metres long 16 m from the
# coast: it is drawn larger, like every islet, and a little farther out, so that there is a
# dive between the two.
BY_HAND = [
    ("Camaño", [-90.2782, -0.7764], [(-10, -1), (-6, -5), (1, -6), (8, -4), (11, 1), (6, 5), (-2, 6), (-8, 4), (-10, -1)]),
]
M_LON, M_LAT = 1113.2, 1105.74      # metres of the game per degree (tools/gen_world.py)

UA = "abyss-galapagos-mapgen/1.0 (game map builder)"
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "data", "galapagos.json")


def query(q):
    url = "https://nominatim.openstreetmap.org/search?" + urllib.parse.urlencode({
        "q": q + ", Ecuador", "format": "json", "polygon_geojson": 1, "polygon_threshold": 0.0015, "limit": 1,
        "viewbox": "-92.2,1.8,-89.1,-1.6", "bounded": 1})
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode("utf-8"))


def rnd(ring):
    return [[round(p[0], 5), round(p[1], 5)] for p in ring]


def by_hand():
    return [{"name": name, "kind": "islet", "polys": [rnd([(c[0] + x / M_LON, c[1] - z / M_LAT) for x, z in ring])], "center": c}
            for name, c, ring in BY_HAND]


out = []
for name, q, kind in ISLANDS:
    res = []
    for cand in q.split("|"):
        try:
            res = query(cand if "Galapagos" in cand else cand + ", Galapagos")
        except Exception as e:
            print("FAIL", name, e)
            res = []
        time.sleep(1.1)
        res = [x for x in res if x.get("geojson", {}).get("type") in ("Polygon", "MultiPolygon", "Point")]
        if res:
            break
    if not res:
        print("none", name)
        continue
    r = res[0]
    g = r.get("geojson", {})
    polys = []
    if g.get("type") == "Polygon":
        polys = [rnd(g["coordinates"][0])]
    elif g.get("type") == "MultiPolygon":
        polys = [rnd(p[0]) for p in g["coordinates"]]
    center = [round(float(r["lon"]), 5), round(float(r["lat"]), 5)]
    out.append({"name": name, "kind": kind, "polys": polys, "center": center})
    print("%-18s %-12s parts=%d pts=%d  (%s)" % (name, g.get("type"), len(polys), sum(len(p) for p in polys), r.get("display_name", "")[:60]))

out += by_hand()

os.makedirs(os.path.dirname(OUT), exist_ok=True)
with open(OUT, "w", encoding="utf-8") as f:
    json.dump({"source": "OpenStreetMap contributors (ODbL), via Nominatim", "islands": out}, f, ensure_ascii=False, separators=(",", ":"))
print("wrote", OUT, len(out), "islands")
