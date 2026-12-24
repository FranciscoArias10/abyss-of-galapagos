"""Godot import settings for the baked PBR texture sets, and for the models made of cards.

    python tools/texture_imports.py [--dry]

Every material texture of the Blender-baked rocks (assets/reef/rocks), reef
flora (assets/textures/reef), the animals (assets/fauna) and the close-up maps
of the seafloor is imported VRAM-compressed with mipmaps (a
quarter of the memory of lossless, and no shimmer in the distance); normal maps
use the normal-map mode (RGTC: two channels, Z rebuilt by NORMAL_MAP, so only
shaders that write NORMAL_MAP may use them). The alpha-cut algae keep their
mipmaps too: shaders/algae_cutout.gdshader lifts their coverage by the mip level
it samples, so the fronds neither shimmer nor thin out in the distance. The
script writes the [params] of each <png>.import file and deletes the stale
imported copy, so the next `godot --headless --import` re-imports exactly the
textures it changed.

The importer also makes levels of detail for every model, which for tufts of
cards means leaving a card out here and there: the ones in CARDS go without
(their far versions are models of their own). So do the octopus, whose eight arms
are stored in the same place (put together, they would be sewn to each other), the
manta and the sicklefin ray: their lobes are modelled flat, rolled up by the shader, and
came out as splinters; and the stingrays, flat as they are: the belly, left with a few large
triangles, came through the back when a wave ran along the rim.
"""
import glob
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DRY = "--dry" in sys.argv

DATA = True   # high quality (BC7) and the colour under alpha 0 left as it is
# (glob, compress/normal_map[, DATA]): 1 = normal map (RGTC), 2 = never a normal map
SETS = [
    ("assets/reef/rocks/*_albedo.png", 2),
    ("assets/reef/rocks/*_orm.png", 2),
    ("assets/reef/rocks/*_normal.png", 1),
    ("assets/textures/reef/*_albedo.png", 2),
    ("assets/textures/reef/*_rough_ao.png", 2),
    ("assets/textures/reef/*_normal.png", 1),
    ("assets/textures/reef/pacifigorgia_*_albedo.png", 2, DATA),   # the sea fans: what shows through their meshes
    # the seafloor's: their alpha is data (rank, height), never transparency
    ("assets/textures/seafloor/grit_albedo.png", 2, DATA),
    ("assets/textures/seafloor/lava_albedo.png", 2, DATA),
    ("assets/textures/seafloor/cave_*_albedo.png", 2, DATA),
    ("assets/textures/seafloor/ripple.png", 2, DATA),
    ("assets/textures/seafloor/grain.png", 2, DATA),
    ("assets/textures/seafloor/grit_normal.png", 1),
    ("assets/textures/seafloor/lava_normal.png", 1),
    # the animals' skins (make_fauna.py): their edges are painted past what is cut away
    ("assets/fauna/*_albedo.png", 2, DATA),
    ("assets/fauna/*_look.png", 2),
    ("assets/fauna/octopus_look.png", 2, DATA),      # (its blue is the drawing of the skin)
    ("assets/fauna/*_normal.png", 1),
    # the garden of Camaño (make_camano.py): heights and ranks in the alphas
    ("assets/camano/*_albedo.png", 2, DATA),
    ("assets/camano/*_normal.png", 1),
]

CARDS = ["assets/camano/*_fur.glb", "assets/camano/*_far.glb", "assets/camano/*_[0-9].glb", "assets/fauna/octopus*.glb", "assets/fauna/manta.glb",
         "assets/fauna/sicklefin_ray.glb", "assets/fauna/stingray.glb", "assets/fauna/marbled_ray.glb"]
WOOD = ("tree", "branch")          # but the trunks themselves, solid, may be simplified

PARAMS = """compress/mode=2
compress/high_quality={hq}
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map={normal}
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border={border}
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
"""


def res_path(path):
    return "res://" + os.path.relpath(path, ROOT).replace(os.sep, "/")


def write_import(png, normal, data=False):
    imp = png + ".import"
    params = PARAMS.format(normal=normal, hq="true" if data else "false", border="false" if data else "true")
    if os.path.exists(imp):
        text = open(imp, encoding="utf-8").read()
        head, sep, now = text.partition("[params]")
        # Godot adds keys of its own on import: only the ones set here count
        have = set(now.split("\n"))
        if sep and all(line in have for line in params.split("\n")):
            return False
        if not sep:
            head = text.rstrip() + "\n\n"
        new = head + "[params]\n\n" + params
    else:
        new = ('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\n'
               'source_file="%s"\n\n[params]\n\n' % res_path(png)) + params
        text = ""
    if new == text:
        return False
    if not DRY:
        open(imp, "w", encoding="utf-8", newline="\n").write(new)
        drop_imported(png)
    return True


def drop_imported(path):
    """The stale imported copy goes, so `godot --import` rebuilds it."""
    for f in glob.glob(os.path.join(ROOT, ".godot", "imported", glob.escape(os.path.basename(path)) + "-*")):
        os.remove(f)


def write_model(glb):
    imp = glb + ".import"
    if not os.path.exists(imp):
        print("  not imported yet, run this again afterwards:", os.path.relpath(glb, ROOT))
        return False
    text = open(imp, encoding="utf-8").read()
    new = text.replace("meshes/generate_lods=true", "meshes/generate_lods=false")
    if new == text:
        return False
    if not DRY:
        open(imp, "w", encoding="utf-8", newline="\n").write(new)
        drop_imported(glb)
    return True


def main():
    models = sorted({f for p in CARDS for f in glob.glob(os.path.join(ROOT, p))
                     if f.endswith("_fur.glb") or not os.path.basename(f).startswith(WOOD)})
    for glb in models:
        if write_model(glb):
            print("updated", os.path.relpath(glb, ROOT))
    how = {}                      # the last pattern that names a texture is the one that counts
    for pattern, normal, *data in SETS:
        how.update({png: (normal, bool(data)) for png in glob.glob(os.path.join(ROOT, pattern))})
    changed, total = 0, len(how)
    for png, (normal, data) in sorted(how.items()):
        if write_import(png, normal, data):
            changed += 1
            print("updated", os.path.relpath(png, ROOT))
    print("%d of %d textures %s" % (changed, total, "would change" if DRY else "updated"))


if __name__ == "__main__":
    main()
