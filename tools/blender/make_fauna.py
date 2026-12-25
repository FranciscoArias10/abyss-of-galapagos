"""The animals of the game: models and painted skins of real Galápagos species, and the one
invented creature, the Vent Wraith.

    blender --background --factory-startup --python tools/blender/make_fauna.py [-- salema whitetip ...]

With names after --, only those. Writes assets/fauna/<id>.glb and its three textures
(fauna_common.py says what each holds); then import, run tools/texture_imports.py and
import again. To look at an animal without starting the game:
    godot --path . -s tools/fauna_viewer.gd -- <id> [--out=picture.png]
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402

import fauna_big  # noqa: E402
import fauna_crab  # noqa: E402
import fauna_eel  # noqa: E402
import fauna_fish  # noqa: E402
import fauna_garden  # noqa: E402
import fauna_iguana  # noqa: E402
import fauna_manta  # noqa: E402
import fauna_ocean  # noqa: E402
import fauna_octopus  # noqa: E402
import fauna_penguin  # noqa: E402
import fauna_rays  # noqa: E402
import fauna_reef  # noqa: E402
import fauna_reef2  # noqa: E402
import fauna_reef3  # noqa: E402
import fauna_reef4  # noqa: E402
import fauna_sharks  # noqa: E402
import fauna_shell  # noqa: E402
import fauna_wraith  # noqa: E402

SPECIES = {}
SPECIES.update(fauna_fish.SPECIES)
SPECIES.update(fauna_reef.SPECIES)
SPECIES.update(fauna_reef2.SPECIES)
SPECIES.update(fauna_reef3.SPECIES)
SPECIES.update(fauna_reef4.SPECIES)
SPECIES.update(fauna_big.SPECIES)
SPECIES.update(fauna_crab.SPECIES)
SPECIES.update(fauna_eel.SPECIES)
SPECIES.update(fauna_garden.SPECIES)
SPECIES.update(fauna_iguana.SPECIES)
SPECIES.update(fauna_manta.SPECIES)
SPECIES.update(fauna_ocean.SPECIES)
SPECIES.update(fauna_octopus.SPECIES)
SPECIES.update(fauna_penguin.SPECIES)
SPECIES.update(fauna_rays.SPECIES)
SPECIES.update(fauna_sharks.SPECIES)
SPECIES.update(fauna_shell.SPECIES)
SPECIES.update(fauna_wraith.SPECIES)


def main():
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name in want:
        if name not in SPECIES:
            raise SystemExit("unknown animal %s: %s" % (name, ", ".join(sorted(SPECIES))))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name in want or SPECIES:
        t0 = time.time()
        SPECIES[name]()
        print("  %s done in %.1f s" % (name, time.time() - t0))


if __name__ == "__main__":
    main()
