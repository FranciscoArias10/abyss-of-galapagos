"""Blender 5.3 Procedural Sculpt & Cycles PBR Baker — Rugged Galápagos Volcanic Rocks.

Replaces the smooth rounded boulders/ledges/pinnacles/slabs in assets/reef/ with
layered, angular, stylized semi-realistic volcanic basalt formations (Subnautica-
inspired PBR) with sharp ledges, flat overhangs, deep crevices, game-ready Decimate
topology (~450-900 tris), and 1024x1024 Cycles-baked Albedo, Normal, Roughness, and
Ambient Occlusion maps packed directly into each .glb.

Usage:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --factory-startup --python tools/blender_pipeline/build_volcanic_rocks.py
"""

import os
import sys
import math
import time
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import pbr_bake_utils as pb

ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
REEF_OUT = os.path.join(ROOT, "assets", "reef")
# Optional disk dump if --save-maps is passed (textures are ALWAYS packed inside each .glb)
SAVE_MAPS = "--save-maps" in sys.argv
MAPS_OUT = os.path.join(ROOT, "assets", "textures", "rocks") if SAVE_MAPS else None


def _add_volcanic_block(
    bm: bmesh.types.BMesh,
    center,
    scale_xyz,
    rot_deg=(0.0, 0.0, 0.0),
    sides: int = 7,
    taper_top: float = 0.78,
    overhang_shift=(0.0, 0.0),
    seed: int = 1,
) -> None:
    """Adds an angular, sheared, beveled volcanic basalt prism/slab block into bm."""
    rng = np.random.default_rng(seed)
    sx, sy, sz = scale_xyz
    ox, oy = overhang_shift

    # Build a 3-ring angular basalt block: grounded wide base, protruding shelf shoulder, flat chiseled cap
    rings = [
        (-0.50 * sz, 1.08, 0.0, 0.0),
        (0.12 * sz, 1.00, ox * 0.65, oy * 0.65),
        (0.50 * sz, taper_top, ox, oy),
    ]
    ang_offsets = rng.uniform(-0.18, 0.18, size=sides)
    rad_jitter = rng.uniform(0.76, 1.24, size=sides)

    ring_verts = []
    for rz, r_mul, shx, shy in rings:
        rv = []
        for i in range(sides):
            a = (i / float(sides)) * math.tau + ang_offsets[i]
            rj = rad_jitter[i] * r_mul * rng.uniform(0.92, 1.08)
            vx = math.cos(a) * sx * rj + shx
            vy = math.sin(a) * sy * rj + shy
            vz = rz + rng.uniform(-0.07, 0.07) * sz
            rv.append(bm.verts.new((vx, vy, vz)))
        ring_verts.append(rv)

    # Bottom cap, side quads, top cap
    bm.faces.new(list(reversed(ring_verts[0])))
    for ri in range(len(ring_verts) - 1):
        r0 = ring_verts[ri]
        r1 = ring_verts[ri + 1]
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
    bm.faces.new(ring_verts[-1])

    # Transform newly created verts into target block pose
    all_new = [v for rv in ring_verts for v in rv]
    rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
    mat = Matrix.Translation(Vector(center)) @ rot
    bmesh.ops.transform(bm, matrix=mat, verts=all_new)


def _apply_strata_and_overhangs(
    obj,
    seed: int,
    strata_freq: float = 2.6,
    strata_strength: float = 0.24,
    plane_cuts: int = 5,
    bury_z: float = -0.55,
) -> None:
    """Carves layered volcanic basalt cooling shelves, angular fracture planes, and flat overhangs."""
    rng = np.random.default_rng(seed)
    me = obj.data
    n = len(me.vertices)
    coords = np.empty(n * 3, dtype=np.float32)
    me.vertices.foreach_get("co", coords)
    p = coords.reshape((n, 3))

    # Slight tilted geological bedding plane (volcanic lava flows rarely cool dead level)
    tilt_x = rng.uniform(-0.14, 0.14)
    tilt_y = rng.uniform(-0.14, 0.14)
    bed_z = p[:, 2] + p[:, 0] * tilt_x + p[:, 1] * tilt_y

    # Sharp stepped volcanic shelves (sawtooth/staircase modulation creates ledges & overhangs!)
    phase = bed_z * strata_freq + rng.uniform(0.0, math.tau)
    shelf = np.sin(phase) + 0.42 * np.sin(2.0 * phase + 0.65)
    # Push horizontal X/Y outward on shelf caps and inward underneath -> authentic overhangs!
    radial_len = np.sqrt(p[:, 0] * p[:, 0] + p[:, 1] * p[:, 1]) + 1e-4
    rx = p[:, 0] / radial_len
    ry = p[:, 1] / radial_len
    shelf_push = shelf * strata_strength
    p[:, 0] += rx * shelf_push
    p[:, 1] += ry * shelf_push
    # Flatten shelf tops slightly so horizontal ledges read crisply
    p[:, 2] += np.sin(phase) * (strata_strength * 0.28)

    # Angular basalt cleavage planes (shears clean chiseled rock faces without blobby spheres)
    for _ in range(plane_cuts):
        nrm = rng.normal(0.0, 1.0, size=3).astype(np.float32)
        nrm[2] = abs(nrm[2]) * 0.72 + 0.12  # bias upward/angled faces so silhouettes stay grounded
        nrm /= np.linalg.norm(nrm) + 1e-6
        proj = p @ nrm
        p_max = float(np.percentile(proj, 97))
        cut = p_max * rng.uniform(0.68, 0.84)
        over = np.maximum(0.0, proj - cut)
        # Soft-sharp bevel compression along the cleavage plane
        p -= (over * rng.uniform(0.55, 0.78))[:, None] * nrm[None, :]

    # Ground bottom firmly below z=0 (becomes y=0 in Godot) so slopes never expose floating edges
    z_min = float(np.percentile(p[:, 2], 3))
    p[:, 2] -= (z_min - bury_z)
    below = p[:, 2] < bury_z + 0.18
    if np.any(below):
        p[below, 2] = np.maximum(p[below, 2], bury_z)

    me.vertices.foreach_set("co", p.ravel())
    me.update()


def _create_volcanic_source_material(seed: int, moss_amount: float = 0.28, coralline_amount: float = 0.45):
    """Builds a stylized semi-realistic Galápagos volcanic basalt Cycles shader node tree."""
    mat, nt, bsdf, _ = pb.new_material(f"VolcanicSource_{seed}")
    bsdf.inputs["Metallic"].default_value = 0.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.52

    # Object-space texture coordinates (3D seamless across the entire sculpted rock!)
    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    tex_coord.location = (-1650, 150)

    geom = nt.nodes.new("ShaderNodeNewGeometry")
    geom.location = (-1650, -320)

    # Offset seed so every rock variant has unique strata & fissures
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Location"].default_value = (seed * 1.37, seed * 0.73, seed * 2.11)
    mapping.location = (-1420, 150)
    nt.links.new(tex_coord.outputs["Object"], mapping.inputs["Vector"])

    # Horizontal stretched coordinates for layered volcanic lava strata
    strata_map = nt.nodes.new("ShaderNodeMapping")
    strata_map.inputs["Scale"].default_value = (0.45, 0.45, 2.35)
    strata_map.inputs["Location"].default_value = (seed * 0.51, seed * 1.19, seed * 0.83)
    strata_map.location = (-1420, 460)
    nt.links.new(tex_coord.outputs["Object"], strata_map.inputs["Vector"])

    # 1. Layered volcanic strata noise
    strata_noise = nt.nodes.new("ShaderNodeTexNoise")
    strata_noise.inputs["Scale"].default_value = 1.65
    strata_noise.inputs["Detail"].default_value = 6.0
    strata_noise.inputs["Roughness"].default_value = 0.58
    strata_noise.location = (-1160, 460)
    nt.links.new(strata_map.outputs["Vector"], strata_noise.inputs["Vector"])

    # 2. Macro basalt color variation + domain warp vector (eliminates geometric Voronoi cells!)
    macro_noise = nt.nodes.new("ShaderNodeTexNoise")
    macro_noise.inputs["Scale"].default_value = 1.65
    macro_noise.inputs["Detail"].default_value = 7.0
    macro_noise.inputs["Roughness"].default_value = 0.64
    macro_noise.location = (-1160, 210)
    nt.links.new(mapping.outputs["Vector"], macro_noise.inputs["Vector"])

    # Domain-warp coordinates with rugged 3D noise so cracks look like organic fractured basalt!
    warp_vec = nt.nodes.new("ShaderNodeMix")
    warp_vec.data_type = "VECTOR"
    warp_vec.inputs[0].default_value = 0.38
    warp_vec.location = (-1300, -40)
    nt.links.new(mapping.outputs["Vector"], warp_vec.inputs[4])
    nt.links.new(macro_noise.outputs["Color"], warp_vec.inputs[5])

    # 3. Organic jagged volcanic fracture cracks (domain-warped Voronoi DISTANCE_TO_EDGE)
    cracks_vor = nt.nodes.new("ShaderNodeTexVoronoi")
    cracks_vor.feature = "DISTANCE_TO_EDGE"
    cracks_vor.inputs["Scale"].default_value = 2.1
    cracks_vor.inputs["Randomness"].default_value = 0.95
    cracks_vor.location = (-1080, -40)
    nt.links.new(warp_vec.outputs[1], cracks_vor.inputs["Vector"])

    crack_ramp = nt.nodes.new("ShaderNodeValToRGB")
    crack_ramp.location = (-860, -40)
    crack_ramp.color_ramp.elements[0].position = 0.0
    crack_ramp.color_ramp.elements[0].color = (0.18, 0.18, 0.18, 1.0)    # crisp hairline volcanic crack
    crack_ramp.color_ramp.elements[1].position = 0.055
    crack_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)       # intact basalt
    nt.links.new(cracks_vor.outputs["Distance"], crack_ramp.inputs["Fac"])

    # 4. Rugged porous volcanic basalt grain (clean multi-scale stone texture)
    fine_noise = nt.nodes.new("ShaderNodeTexNoise")
    fine_noise.inputs["Scale"].default_value = 7.5
    fine_noise.inputs["Detail"].default_value = 6.0
    fine_noise.inputs["Roughness"].default_value = 0.68
    fine_noise.location = (-1160, -290)
    nt.links.new(mapping.outputs["Vector"], fine_noise.inputs["Vector"])

    # 5. Live Cycles Ambient Occlusion for crisp crevice/overhang darkening in Albedo
    ao_node = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao_node.samples = 16
    ao_node.inputs["Distance"].default_value = 0.90
    ao_node.location = (-1160, -520)

    ao_ramp = nt.nodes.new("ShaderNodeValToRGB")
    ao_ramp.location = (-900, -520)
    ao_ramp.color_ramp.elements[0].position = 0.22
    ao_ramp.color_ramp.elements[0].color = (0.28, 0.30, 0.34, 1.0)
    ao_ramp.color_ramp.elements[1].position = 0.85
    ao_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    nt.links.new(ao_node.outputs["AO"], ao_ramp.inputs["Fac"])

    # --- BASE BASALT COLOR RAMP (rich dark Galápagos charcoal-obsidian basalt -> warm slate strata)
    basalt_ramp = nt.nodes.new("ShaderNodeValToRGB")
    basalt_ramp.location = (-860, 440)
    cr = basalt_ramp.color_ramp
    cr.elements[0].position = 0.24
    cr.elements[0].color = (0.014, 0.017, 0.022, 1.0)     # deep volcanic obsidian
    e_mid = cr.elements.new(0.55)
    e_mid.color = (0.036, 0.042, 0.050, 1.0)              # dark coastal basalt
    cr.elements[1].position = 0.86
    cr.elements[1].color = (0.074, 0.082, 0.092, 1.0)     # muted volcanic ash-slate band
    nt.links.new(strata_noise.outputs["Fac"], basalt_ramp.inputs["Fac"])

    # Warm volcanic iron-oxide mineral band accent
    oxide_ramp = nt.nodes.new("ShaderNodeValToRGB")
    oxide_ramp.location = (-860, 210)
    oxide_ramp.color_ramp.elements[0].position = 0.56
    oxide_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    oxide_ramp.color_ramp.elements[1].position = 0.82
    oxide_ramp.color_ramp.elements[1].color = (0.38, 0.38, 0.38, 1.0)
    nt.links.new(macro_noise.outputs["Fac"], oxide_ramp.inputs["Fac"])

    mix_oxide = pb.mix_rgba(nt, "MIX", True, loc=(-560, 380))
    mix_oxide.inputs[7].default_value = (0.105, 0.055, 0.034, 1.0)  # warm iron-oxide basalt
    nt.links.new(oxide_ramp.outputs["Color"], mix_oxide.inputs[0])
    nt.links.new(basalt_ramp.outputs["Color"], mix_oxide.inputs[6])

    # Subtle stylized edge highlight from Geometry Pointiness (crisp ridges without metallic white glare)
    pt_ramp = nt.nodes.new("ShaderNodeValToRGB")
    pt_ramp.location = (-900, -320)
    pt_ramp.color_ramp.elements[0].position = 0.525
    pt_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    pt_ramp.color_ramp.elements[1].position = 0.62
    pt_ramp.color_ramp.elements[1].color = (0.32, 0.32, 0.32, 1.0)
    nt.links.new(geom.outputs["Pointiness"], pt_ramp.inputs["Fac"])

    mix_edge = pb.mix_rgba(nt, "MIX", True, loc=(-360, 380))
    mix_edge.inputs[7].default_value = (0.105, 0.122, 0.135, 1.0)   # restrained slate ridge catchlight
    nt.links.new(pt_ramp.outputs["Color"], mix_edge.inputs[0])
    nt.links.new(mix_oxide.outputs[2], mix_edge.inputs[6])

    # Multiply organic fractures & real Cycles cavity AO into rock color
    mix_crack_col = pb.mix_rgba(nt, "MULTIPLY", True, loc=(-170, 320))
    mix_crack_col.inputs[0].default_value = 0.42
    nt.links.new(mix_edge.outputs[2], mix_crack_col.inputs[6])
    nt.links.new(crack_ramp.outputs["Color"], mix_crack_col.inputs[7])

    mix_ao_col = pb.mix_rgba(nt, "MULTIPLY", True, loc=(10, 320))
    mix_ao_col.inputs[0].default_value = 0.72
    nt.links.new(mix_crack_col.outputs[2], mix_ao_col.inputs[6])
    nt.links.new(ao_ramp.outputs["Color"], mix_ao_col.inputs[7])

    # Separate world Normal.Z for upward-facing moss pockets & mid-slope coralline rims
    sep_nrm = nt.nodes.new("ShaderNodeSeparateXYZ")
    sep_nrm.location = (-1380, -680)
    nt.links.new(geom.outputs["Normal"], sep_nrm.inputs["Vector"])

    # Dusty-rose / coral-magenta coralline algae accents on mid-angled shelves (0.28..0.76)
    cor_up = nt.nodes.new("ShaderNodeMapRange")
    cor_up.inputs["From Min"].default_value = 0.25
    cor_up.inputs["From Max"].default_value = 0.68
    cor_up.location = (-1140, -760)
    nt.links.new(sep_nrm.outputs["Z"], cor_up.inputs["Value"])

    cor_patch = nt.nodes.new("ShaderNodeValToRGB")
    cor_patch.location = (-900, -760)
    cor_patch.color_ramp.elements[0].position = 0.56
    cor_patch.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    cor_patch.color_ramp.elements[1].position = 0.74
    cor_patch.color_ramp.elements[1].color = (coralline_amount, coralline_amount, coralline_amount, 1.0)
    nt.links.new(macro_noise.outputs["Fac"], cor_patch.inputs["Fac"])

    cor_mask = nt.nodes.new("ShaderNodeMath")
    cor_mask.operation = "MULTIPLY"
    cor_mask.use_clamp = True
    cor_mask.location = (-600, -720)
    nt.links.new(cor_up.outputs["Result"], cor_mask.inputs[0])
    nt.links.new(cor_patch.outputs["Color"], cor_mask.inputs[1])

    mix_cor = pb.mix_rgba(nt, "MIX", True, loc=(180, 260))
    mix_cor.inputs[7].default_value = (0.26, 0.085, 0.145, 1.0)     # clean stylized coralline rim
    nt.links.new(cor_mask.outputs["Value"], mix_cor.inputs[0])
    nt.links.new(mix_ao_col.outputs[2], mix_cor.inputs[6])

    # Subtle emerald-olive crevice moss strictly on flat horizontal shelf caps (Normal.Z > 0.76)
    moss_up = nt.nodes.new("ShaderNodeMapRange")
    moss_up.inputs["From Min"].default_value = 0.74
    moss_up.inputs["From Max"].default_value = 0.92
    moss_up.location = (-1140, -980)
    nt.links.new(sep_nrm.outputs["Z"], moss_up.inputs["Value"])

    moss_patch = nt.nodes.new("ShaderNodeValToRGB")
    moss_patch.location = (-900, -980)
    moss_patch.color_ramp.elements[0].position = 0.45
    moss_patch.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    moss_patch.color_ramp.elements[1].position = 0.70
    moss_patch.color_ramp.elements[1].color = (moss_amount, moss_amount, moss_amount, 1.0)
    nt.links.new(strata_noise.outputs["Fac"], moss_patch.inputs["Fac"])

    moss_mask = nt.nodes.new("ShaderNodeMath")
    moss_mask.operation = "MULTIPLY"
    moss_mask.use_clamp = True
    moss_mask.location = (-600, -940)
    nt.links.new(moss_up.outputs["Result"], moss_mask.inputs[0])
    nt.links.new(moss_patch.outputs["Color"], moss_mask.inputs[1])

    mix_moss = pb.mix_rgba(nt, "MIX", True, loc=(350, 220))
    mix_moss.inputs[7].default_value = (0.068, 0.165, 0.055, 1.0)   # rich dark Galápagos reef moss
    nt.links.new(moss_mask.outputs["Value"], mix_moss.inputs[0])
    nt.links.new(mix_cor.outputs[2], mix_moss.inputs[6])

    nt.links.new(mix_moss.outputs[2], bsdf.inputs["Base Color"])

    # --- ROUGHNESS (natural damp volcanic basalt 0.68 .. rough porous stone 0.90 .. matte moss 0.93)
    rgh_map = nt.nodes.new("ShaderNodeMapRange")
    rgh_map.inputs["From Min"].default_value = 0.0
    rgh_map.inputs["From Max"].default_value = 1.0
    rgh_map.inputs["To Min"].default_value = 0.90   # porous hollows & cracks
    rgh_map.inputs["To Max"].default_value = 0.68   # damp volcanic basalt stone (never chrome!)
    rgh_map.location = (-280, -140)
    nt.links.new(macro_noise.outputs["Fac"], rgh_map.inputs["Value"])

    rgh_moss = nt.nodes.new("ShaderNodeMix")
    rgh_moss.data_type = "FLOAT"
    rgh_moss.inputs[3].default_value = 0.93
    rgh_moss.location = (20, -140)
    nt.links.new(moss_mask.outputs["Value"], rgh_moss.inputs[0])
    nt.links.new(rgh_map.outputs["Result"], rgh_moss.inputs[2])
    nt.links.new(rgh_moss.outputs[0], bsdf.inputs["Roughness"])

    # --- MULTI-SCALE PROCEDURAL BUMP (layered strata + rugged basalt grain + subtle organic cracks)
    bump_strata = nt.nodes.new("ShaderNodeBump")
    bump_strata.inputs["Strength"].default_value = 0.65
    bump_strata.inputs["Distance"].default_value = 0.12
    bump_strata.location = (-360, -400)
    nt.links.new(strata_noise.outputs["Fac"], bump_strata.inputs["Height"])

    bump_cracks = nt.nodes.new("ShaderNodeBump")
    bump_cracks.inputs["Strength"].default_value = 0.36
    bump_cracks.inputs["Distance"].default_value = 0.055
    bump_cracks.location = (-140, -400)
    nt.links.new(crack_ramp.outputs["Color"], bump_cracks.inputs["Height"])
    nt.links.new(bump_strata.outputs["Normal"], bump_cracks.inputs["Normal"])

    bump_fine = nt.nodes.new("ShaderNodeBump")
    bump_fine.inputs["Strength"].default_value = 0.44
    bump_fine.inputs["Distance"].default_value = 0.045
    bump_fine.location = (70, -400)
    nt.links.new(fine_noise.outputs["Fac"], bump_fine.inputs["Height"])
    nt.links.new(bump_cracks.outputs["Normal"], bump_fine.inputs["Normal"])

    nt.links.new(bump_fine.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def _build_and_bake_rock(spec: dict, res: int = 1024) -> dict:
    """Builds a sculpted high-poly layered volcanic rock, decimates to low-poly,
    bakes 1024x1024 Cycles PBR maps, and exports packed .glb."""
    t0 = time.time()
    name = spec["name"]
    seed = spec["seed"]
    pb.reset_scene()
    pb.setup_cycles(samples=16, prefer_gpu=True)

    # 1. Assemble multi-block angular volcanic strata base
    bm = bmesh.new()
    for bi, blk in enumerate(spec["blocks"]):
        _add_volcanic_block(
            bm,
            center=blk["pos"],
            scale_xyz=blk["scl"],
            rot_deg=blk.get("rot", (0.0, 0.0, 0.0)),
            sides=blk.get("sides", 7),
            taper_top=blk.get("taper", 0.78),
            overhang_shift=blk.get("overhang", (0.0, 0.0)),
            seed=seed + bi * 37,
        )
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(f"{name}_high")
    bm.to_mesh(me)
    bm.free()

    high_obj = bpy.data.objects.new(f"{name}_high", me)
    bpy.context.scene.collection.objects.link(high_obj)
    bpy.context.view_layer.objects.active = high_obj
    high_obj.select_set(True)

    # 2. Blender Modifier Stack: Voxel Remesh -> Voronoi Angular Cleavage -> Hard Clouds Crags
    remesh = high_obj.modifiers.new(name="VoxelFuse", type="REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = spec.get("voxel_size", 0.095)
    remesh.use_smooth_shade = True

    # Large angular volcanic cleavage facets (scaled broad so rocks stay rugged, never cellular!)
    tex_vor = bpy.data.textures.new(f"{name}_vor", type="VORONOI")
    tex_vor.noise_scale = spec.get("vor_scale", 1.85)
    tex_vor.distance_metric = "DISTANCE"
    tex_vor.noise_intensity = 1.0
    disp_vor = high_obj.modifiers.new(name="VoronoiCleavage", type="DISPLACE")
    disp_vor.texture = tex_vor
    disp_vor.texture_coords = "LOCAL"
    disp_vor.strength = spec.get("vor_strength", 0.26)
    disp_vor.mid_level = 0.45

    # Hard-noise rugged volcanic rock relief (sharp chiseled ledges & crags)
    tex_cld = bpy.data.textures.new(f"{name}_cld", type="CLOUDS")
    tex_cld.noise_scale = spec.get("cld_scale", 0.90)
    tex_cld.noise_depth = 4
    tex_cld.noise_type = "HARD_NOISE"
    disp_cld = high_obj.modifiers.new(name="VolcanicCrags", type="DISPLACE")
    disp_cld.texture = tex_cld
    disp_cld.texture_coords = "LOCAL"
    disp_cld.strength = spec.get("cld_strength", 0.46)
    disp_cld.mid_level = 0.50

    # Apply base sculpt modifiers cleanly
    for mod_name in ("VoxelFuse", "VoronoiCleavage", "VolcanicCrags"):
        bpy.ops.object.modifier_apply(modifier=mod_name)

    # 3. Carve horizontal volcanic lava-strata terraces, flat ledges & overhangs
    _apply_strata_and_overhangs(
        high_obj,
        seed=seed + 999,
        strata_freq=spec.get("strata_freq", 2.5),
        strata_strength=spec.get("strata_strength", 0.25),
        plane_cuts=spec.get("plane_cuts", 5),
        bury_z=spec.get("bury_z", -0.55),
    )

    # Fine hard-noise volcanic rock chipping so high->low normal bake captures crisp basalt ridges
    tex_fine = bpy.data.textures.new(f"{name}_fine", type="CLOUDS")
    tex_fine.noise_scale = 0.32
    tex_fine.noise_depth = 3
    tex_fine.noise_type = "HARD_NOISE"
    disp_fine = high_obj.modifiers.new(name="FineFracture", type="DISPLACE")
    disp_fine.texture = tex_fine
    disp_fine.texture_coords = "LOCAL"
    disp_fine.strength = 0.085
    disp_fine.mid_level = 0.5
    bpy.ops.object.modifier_apply(modifier="FineFracture")

    high_obj.data.polygons.foreach_set("use_smooth", [True] * len(high_obj.data.polygons))
    high_obj.data.update()
    high_tris = sum(len(p.vertices) - 2 for p in high_obj.data.polygons)

    # Assign procedural Cycles volcanic basalt material to high-poly rock
    src_mat = _create_volcanic_source_material(
        seed=seed,
        moss_amount=spec.get("moss", 0.32),
        coralline_amount=spec.get("coralline", 0.48),
    )
    high_obj.data.materials.clear()
    high_obj.data.materials.append(src_mat)

    # 4. Create Game-Ready Low-Poly Rock via Blender Decimate Modifier
    low_mesh = high_obj.data.copy()
    low_mesh.name = name
    low_obj = bpy.data.objects.new(name, low_mesh)
    bpy.context.scene.collection.objects.link(low_obj)

    bpy.ops.object.select_all(action="DESELECT")
    low_obj.select_set(True)
    bpy.context.view_layer.objects.active = low_obj

    target_tris = spec.get("target_tris", 600)
    ratio = max(0.015, min(0.95, float(target_tris) / max(1.0, float(high_tris))))
    dec = low_obj.modifiers.new(name="GameDecimate", type="DECIMATE")
    dec.decimate_type = "COLLAPSE"
    dec.ratio = ratio
    dec.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="GameDecimate")

    # Clean up tiny degenerate triangles & ensure clean manifold topology for UV + bake
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.delete_loose()
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    low_obj.data.polygons.foreach_set("use_smooth", [True] * len(low_obj.data.polygons))
    low_obj.data.validate(verbose=False)
    low_obj.data.update()

    # 5. Generate clean non-overlapping UVs via Smart UV Project
    pb.smart_uv_project(low_obj, angle_limit_deg=60.0, island_margin=0.025)

    # 6. Bake 1024x1024 Albedo, Normal, Roughness, AO in Cycles (High -> Low)
    maps = pb.bake_high_to_low(
        high_obj=high_obj,
        low_obj=low_obj,
        res=res,
        extrusion=spec.get("extrusion", 0.32),
        max_ray_distance=spec.get("max_ray", 0.95),
        out_dir=MAPS_OUT,
        prefix=name,
    )

    # 7. Attach packed glTF PBR material & export .glb directly to assets/reef/
    baked_mat = pb.build_packed_pbr_material(f"{name}_mat", maps, metallic=0.0, normal_strength=1.15)
    low_obj.data.materials.clear()
    low_obj.data.materials.append(baked_mat)

    out_glb = os.path.join(REEF_OUT, f"{name}.glb")
    pb.export_glb(low_obj, out_glb)

    low_tris = sum(len(p.vertices) - 2 for p in low_obj.data.polygons)
    sz_kb = os.path.getsize(out_glb) / 1024.0
    dt = time.time() - t0
    print(f"  [OK] {name}.glb | high={high_tris:,} -> low={low_tris:,} tris | {res}px PBR | {sz_kb:.0f} KB | {dt:.1f}s")
    return {"name": name, "high_tris": high_tris, "low_tris": low_tris, "kb": sz_kb, "sec": dt}


def get_rock_specs():
    """All 11 Galápagos volcanic rock variants replacing assets/reef/*.glb at matching scale."""
    return [
        # --- 4 Rugged Volcanic Boulders (volcanic_boulder_0..3)
        {
            "name": "volcanic_boulder_0", "seed": 1101, "target_tris": 560, "voxel_size": 0.095,
            "strata_freq": 2.4, "strata_strength": 0.24, "plane_cuts": 6, "bury_z": -0.55,
            "moss": 0.30, "coralline": 0.52,
            "blocks": [
                {"pos": (0.0, 0.0, 0.65), "scl": (2.55, 2.25, 2.20), "rot": (4, -6, 12), "sides": 7, "taper": 0.72, "overhang": (0.38, -0.20)},
                {"pos": (1.15, -0.65, 0.25), "scl": (1.45, 1.35, 1.25), "rot": (-8, 10, 42), "sides": 6, "taper": 0.85, "overhang": (0.28, 0.15)},
                {"pos": (-0.95, 0.75, 0.95), "scl": (1.55, 1.30, 1.10), "rot": (6, 8, -28), "sides": 7, "taper": 0.82, "overhang": (-0.35, 0.22)},
            ],
        },
        {
            "name": "volcanic_boulder_1", "seed": 1203, "target_tris": 620, "voxel_size": 0.10,
            "strata_freq": 2.7, "strata_strength": 0.26, "plane_cuts": 6, "bury_z": -0.55,
            "moss": 0.34, "coralline": 0.46,
            "blocks": [
                {"pos": (0.0, 0.0, 0.75), "scl": (2.95, 2.55, 2.30), "rot": (-5, 7, 25), "sides": 8, "taper": 0.76, "overhang": (-0.42, 0.28)},
                {"pos": (1.75, 0.90, 0.30), "scl": (1.65, 1.45, 1.45), "rot": (9, -8, -18), "sides": 6, "taper": 0.78, "overhang": (0.35, 0.18)},
                {"pos": (-0.70, -1.15, 0.15), "scl": (1.40, 1.25, 1.05), "rot": (5, 12, 65), "sides": 6, "taper": 0.88, "overhang": (-0.22, -0.25)},
            ],
        },
        {
            "name": "volcanic_boulder_2", "seed": 1307, "target_tris": 600, "voxel_size": 0.095,
            "strata_freq": 2.8, "strata_strength": 0.27, "plane_cuts": 7, "bury_z": -0.55,
            "moss": 0.26, "coralline": 0.55,
            "blocks": [
                {"pos": (0.0, 0.0, 0.85), "scl": (2.45, 2.25, 2.65), "rot": (6, 5, -14), "sides": 7, "taper": 0.68, "overhang": (0.45, 0.20)},
                {"pos": (-1.45, 0.65, 0.45), "scl": (1.75, 1.50, 1.85), "rot": (-7, -11, 33), "sides": 7, "taper": 0.75, "overhang": (-0.38, 0.25)},
                {"pos": (0.85, 0.95, 1.20), "scl": (1.25, 1.10, 0.95), "rot": (8, -6, 70), "sides": 6, "taper": 0.84, "overhang": (0.30, 0.15)},
            ],
        },
        {
            "name": "volcanic_boulder_3", "seed": 1409, "target_tris": 580, "voxel_size": 0.10,
            "strata_freq": 3.0, "strata_strength": 0.24, "plane_cuts": 5, "bury_z": -0.55,
            "moss": 0.36, "coralline": 0.44,
            "blocks": [
                {"pos": (0.0, 0.0, 0.45), "scl": (3.20, 2.75, 1.85), "rot": (-4, -5, 8), "sides": 8, "taper": 0.82, "overhang": (0.48, -0.30)},
                {"pos": (1.85, -0.95, 0.20), "scl": (1.70, 1.45, 1.25), "rot": (6, 9, -40), "sides": 6, "taper": 0.86, "overhang": (0.32, -0.20)},
                {"pos": (-1.35, 0.60, 0.72), "scl": (1.65, 1.40, 1.15), "rot": (-6, 4, 22), "sides": 7, "taper": 0.79, "overhang": (-0.36, 0.24)},
            ],
        },

        # --- 3 Stratified Volcanic Reef Ledges / Overhang Shelves (reef_ledge_0..2)
        {
            "name": "reef_ledge_0", "seed": 2101, "target_tris": 760, "voxel_size": 0.125,
            "strata_freq": 2.9, "strata_strength": 0.32, "plane_cuts": 7, "bury_z": -0.75,
            "extrusion": 0.42, "max_ray": 1.2, "moss": 0.32, "coralline": 0.56,
            "blocks": [
                {"pos": (0.0, 0.0, 0.90), "scl": (4.20, 3.15, 2.75), "rot": (4, -7, 10), "sides": 8, "taper": 0.86, "overhang": (0.75, -0.35)},
                {"pos": (2.65, 1.10, 0.45), "scl": (2.65, 2.30, 1.95), "rot": (-6, 8, -22), "sides": 7, "taper": 0.82, "overhang": (0.55, 0.25)},
                {"pos": (-2.60, -0.85, 0.35), "scl": (2.55, 2.15, 1.75), "rot": (7, 5, 38), "sides": 6, "taper": 0.85, "overhang": (-0.50, -0.20)},
                {"pos": (0.45, -1.75, 0.15), "scl": (2.25, 1.90, 1.35), "rot": (-5, -9, 15), "sides": 7, "taper": 0.90, "overhang": (0.30, -0.35)},
            ],
        },
        {
            "name": "reef_ledge_1", "seed": 2207, "target_tris": 780, "voxel_size": 0.125,
            "strata_freq": 2.6, "strata_strength": 0.34, "plane_cuts": 7, "bury_z": -0.75,
            "extrusion": 0.42, "max_ray": 1.2, "moss": 0.28, "coralline": 0.58,
            "blocks": [
                {"pos": (0.0, 0.0, 1.05), "scl": (4.65, 3.05, 3.10), "rot": (-5, 8, -12), "sides": 8, "taper": 0.80, "overhang": (-0.85, 0.42)},
                {"pos": (-2.95, 1.05, 0.55), "scl": (2.85, 2.35, 2.15), "rot": (8, -6, 28), "sides": 7, "taper": 0.84, "overhang": (-0.55, 0.30)},
                {"pos": (2.85, -0.75, 0.30), "scl": (2.55, 2.20, 1.65), "rot": (-4, -10, -35), "sides": 6, "taper": 0.86, "overhang": (0.48, -0.25)},
            ],
        },
        {
            "name": "reef_ledge_2", "seed": 2311, "target_tris": 780, "voxel_size": 0.125,
            "strata_freq": 2.5, "strata_strength": 0.33, "plane_cuts": 8, "bury_z": -0.75,
            "extrusion": 0.42, "max_ray": 1.2, "moss": 0.30, "coralline": 0.54,
            "blocks": [
                {"pos": (0.0, 0.0, 1.20), "scl": (3.95, 3.55, 3.50), "rot": (6, 6, 18), "sides": 8, "taper": 0.74, "overhang": (0.70, 0.50)},
                {"pos": (2.50, -1.55, 0.65), "scl": (2.75, 2.30, 2.40), "rot": (-8, 9, -25), "sides": 7, "taper": 0.80, "overhang": (0.52, -0.32)},
                {"pos": (-2.30, 1.70, 0.45), "scl": (2.60, 2.30, 2.05), "rot": (5, -7, 44), "sides": 6, "taper": 0.84, "overhang": (-0.48, 0.35)},
            ],
        },

        # --- 2 Towering Layered Volcanic Pinnacles / Sea Stacks (reef_pinnacle_0..1)
        {
            "name": "reef_pinnacle_0", "seed": 3100, "target_tris": 860, "voxel_size": 0.135,
            "strata_freq": 2.1, "strata_strength": 0.36, "plane_cuts": 8, "bury_z": -0.85,
            "extrusion": 0.45, "max_ray": 1.3, "moss": 0.24, "coralline": 0.55,
            "blocks": [
                {"pos": (0.0, 0.0, 1.40), "scl": (3.10, 2.80, 4.40), "rot": (4, -5, 12), "sides": 7, "taper": 0.72, "overhang": (0.45, 0.20)},
                {"pos": (0.55, 0.20, 4.65), "scl": (2.25, 1.95, 3.80), "rot": (-5, 7, -20), "sides": 7, "taper": 0.65, "overhang": (0.65, -0.25)},
                {"pos": (2.05, 0.65, 0.65), "scl": (1.85, 1.65, 2.25), "rot": (8, 6, 30), "sides": 6, "taper": 0.78, "overhang": (0.35, 0.20)},
                {"pos": (-1.75, -1.10, 0.50), "scl": (1.95, 1.70, 1.90), "rot": (-6, -8, -35), "sides": 6, "taper": 0.80, "overhang": (-0.38, -0.22)},
                {"pos": (-0.45, 1.85, 0.45), "scl": (1.65, 1.55, 1.75), "rot": (7, -6, 55), "sides": 6, "taper": 0.82, "overhang": (-0.25, 0.35)},
            ],
        },
        {
            "name": "reef_pinnacle_1", "seed": 3213, "target_tris": 880, "voxel_size": 0.14,
            "strata_freq": 2.0, "strata_strength": 0.38, "plane_cuts": 8, "bury_z": -0.85,
            "extrusion": 0.45, "max_ray": 1.3, "moss": 0.22, "coralline": 0.58,
            "blocks": [
                {"pos": (0.0, 0.0, 1.65), "scl": (3.20, 2.85, 4.90), "rot": (-4, 6, -15), "sides": 7, "taper": 0.70, "overhang": (-0.50, 0.25)},
                {"pos": (-0.52, -0.15, 5.25), "scl": (2.35, 2.05, 4.30), "rot": (6, -6, 25), "sides": 7, "taper": 0.62, "overhang": (-0.68, 0.32)},
                {"pos": (-2.10, 0.90, 0.75), "scl": (1.90, 1.75, 2.40), "rot": (-7, -5, 40), "sides": 6, "taper": 0.78, "overhang": (-0.40, 0.22)},
                {"pos": (1.85, -1.05, 0.55), "scl": (1.80, 1.65, 2.05), "rot": (8, 7, -30), "sides": 6, "taper": 0.80, "overhang": (0.36, -0.25)},
            ],
        },

        # --- 2 Fractured Volcanic Pavement Slabs (reef_slab_0..1)
        {
            "name": "reef_slab_0", "seed": 4105, "target_tris": 480, "voxel_size": 0.11,
            "strata_freq": 3.5, "strata_strength": 0.20, "plane_cuts": 5, "bury_z": -0.45,
            "extrusion": 0.35, "max_ray": 1.0, "moss": 0.38, "coralline": 0.46,
            "blocks": [
                {"pos": (0.0, 0.0, 0.28), "scl": (3.85, 3.20, 1.15), "rot": (2, -3, 14), "sides": 8, "taper": 0.90, "overhang": (0.42, -0.22)},
                {"pos": (2.10, 0.85, 0.12), "scl": (2.20, 1.90, 0.85), "rot": (-3, 4, -22), "sides": 7, "taper": 0.92, "overhang": (0.32, 0.18)},
                {"pos": (-1.75, -0.90, 0.38), "scl": (2.15, 1.85, 0.92), "rot": (3, 3, 36), "sides": 6, "taper": 0.88, "overhang": (-0.30, -0.18)},
            ],
        },
        {
            "name": "reef_slab_1", "seed": 4219, "target_tris": 480, "voxel_size": 0.11,
            "strata_freq": 3.4, "strata_strength": 0.22, "plane_cuts": 5, "bury_z": -0.45,
            "extrusion": 0.35, "max_ray": 1.0, "moss": 0.36, "coralline": 0.50,
            "blocks": [
                {"pos": (0.0, 0.0, 0.32), "scl": (4.10, 2.95, 1.25), "rot": (-3, 4, -18), "sides": 8, "taper": 0.88, "overhang": (-0.48, 0.25)},
                {"pos": (-2.05, -0.80, 0.15), "scl": (2.25, 1.95, 0.90), "rot": (4, -3, 28), "sides": 7, "taper": 0.90, "overhang": (-0.32, -0.20)},
                {"pos": (1.65, 1.10, 0.42), "scl": (1.95, 1.75, 0.95), "rot": (-2, -5, -42), "sides": 6, "taper": 0.86, "overhang": (0.28, 0.22)},
            ],
        },
    ]


def main() -> None:
    t_start = time.time()
    pb.reset_scene()
    dev = pb.setup_cycles(samples=16, prefer_gpu=True)
    print(f"=== Blender 5.3 Volcanic Rock PBR Pipeline (Cycles: {dev}) ===")
    specs = get_rock_specs()
    # Optional CLI filter: --only=volcanic_boulder_0,reef_ledge_0
    only = None
    for a in sys.argv:
        if a.startswith("--only="):
            only = set(a.split("=", 1)[1].split(","))
    if only:
        specs = [s for s in specs if s["name"] in only]

    results = []
    for spec in specs:
        results.append(_build_and_bake_rock(spec, res=1024))

    total_dt = time.time() - t_start
    print(f"=== DONE: {len(results)} volcanic rock GLBs baked & exported in {total_dt:.1f}s ===")


if __name__ == "__main__":
    main()
