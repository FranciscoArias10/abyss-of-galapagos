"""Godot import settings for the baked PBR texture sets.

    python tools/texture_imports.py [--dry]

Every material texture of the Blender-baked rocks (assets/reef/rocks) and reef
flora (assets/textures/reef) is imported VRAM-compressed with mipmaps (a
quarter of the memory of lossless, and no shimmer in the distance); normal maps
use the normal-map mode (RGTC: two channels, Z rebuilt by NORMAL_MAP, so only
shaders that write NORMAL_MAP may use them). The script writes the [params] of
each <png>.import file and deletes the stale imported copy, so the next
`godot --headless --import` re-imports exactly the textures it changed.
"""
import glob
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DRY = "--dry" in sys.argv

# (glob, compress/normal_map): 1 = normal map (RGTC), 2 = never a normal map
SETS = [
    ("assets/reef/rocks/*_albedo.png", 2),
    ("assets/reef/rocks/*_orm.png", 2),
    ("assets/reef/rocks/*_normal.png", 1),
    ("assets/textures/reef/*_albedo.png", 2),
    ("assets/textures/reef/*_rough_ao.png", 2),
    ("assets/textures/reef/*_normal.png", 1),
]

PARAMS = """compress/mode=2
compress/high_quality=false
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
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
"""


def res_path(path):
    return "res://" + os.path.relpath(path, ROOT).replace(os.sep, "/")


def write_import(png, normal):
    imp = png + ".import"
    params = PARAMS.format(normal=normal)
    if os.path.exists(imp):
        text = open(imp, encoding="utf-8").read()
        head, sep, _ = text.partition("[params]")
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
        # drop the stale imported copy so `godot --import` rebuilds it
        name = os.path.basename(png)
        for f in glob.glob(os.path.join(ROOT, ".godot", "imported", glob.escape(name) + "-*")):
            os.remove(f)
    return True


# alpha-cutout frond sets keep their lossless, mip-less import: mipmaps would
# average the alpha away and thin the fronds out in the distance
SKIP = ("algae_",)


def main():
    changed = 0
    total = 0
    for pattern, normal in SETS:
        for png in sorted(glob.glob(os.path.join(ROOT, pattern))):
            if os.path.basename(png).startswith(SKIP):
                continue
            total += 1
            if write_import(png, normal):
                changed += 1
                print("updated", os.path.relpath(png, ROOT))
    print("%d of %d textures %s" % (changed, total, "would change" if DRY else "updated"))


if __name__ == "__main__":
    main()
