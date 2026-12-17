"""Blender 5.3 Tileable Stylized PBR Underwater Sand Baker (Cycles).

Generates 100% seamlessly tileable 1024x1024 PBR sand maps using 4D torus-mapped
procedural Blender shader nodes (mathematically periodic on both X and Y edges):
  - assets/textures/seafloor/sand_albedo.png     (sRGB stylized coral-volcanic sand)
  - assets/textures/seafloor/sand_normal.png     (OpenGL +Y tangent-space ripple normal)
  - assets/textures/seafloor/sand_roughness.png  (wet crest sheen vs matte troughs)
  - assets/textures/seafloor/sand_height.png     (R=height, G=cavity AO, B=crest mask)

Usage:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --factory-startup --python tools/blender_pipeline/build_seafloor_sand.py
"""

import os
import sys
import math
import time
import bpy

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import pbr_bake_utils as pb

ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
SEAFLOOR_OUT = os.path.join(ROOT, "assets", "textures", "seafloor")


def _math_node(nt, op: str, loc=(0, 0), v0=None, v1=None, clamp=False):
    n = nt.nodes.new("ShaderNodeMath")
    n.operation = op
    n.use_clamp = clamp
    n.location = loc
    if v0 is not None:
        n.inputs[0].default_value = v0
    if v1 is not None:
        n.inputs[1].default_value = v1
    return n


def _add_periodic_4d_coords(nt, uv_out, radius: float, offset_w: float = 0.0, loc_x: int = -1600, loc_y: int = 0):
    """Maps 2D UV [0..1]^2 onto a seamless 4D torus (cos 2pi u, sin 2pi u, cos 2pi v, sin 2pi v)."""
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    sep.location = (loc_x, loc_y)
    nt.links.new(uv_out, sep.inputs["Vector"])

    u_tau = _math_node(nt, "MULTIPLY", (loc_x + 180, loc_y + 120), v1=math.tau)
    v_tau = _math_node(nt, "MULTIPLY", (loc_x + 180, loc_y - 120), v1=math.tau)
    nt.links.new(sep.outputs["X"], u_tau.inputs[0])
    nt.links.new(sep.outputs["Y"], v_tau.inputs[0])

    cu = _math_node(nt, "COSINE", (loc_x + 360, loc_y + 200))
    su = _math_node(nt, "SINE", (loc_x + 360, loc_y + 60))
    cv = _math_node(nt, "COSINE", (loc_x + 360, loc_y - 80))
    sv = _math_node(nt, "SINE", (loc_x + 360, loc_y - 220))
    nt.links.new(u_tau.outputs["Value"], cu.inputs[0])
    nt.links.new(u_tau.outputs["Value"], su.inputs[0])
    nt.links.new(v_tau.outputs["Value"], cv.inputs[0])
    nt.links.new(v_tau.outputs["Value"], sv.inputs[0])

    # Scale by torus radius so noise scale behaves uniformly in all 4 dimensions
    scu = _math_node(nt, "MULTIPLY", (loc_x + 540, loc_y + 200), v1=radius)
    ssu = _math_node(nt, "MULTIPLY", (loc_x + 540, loc_y + 60), v1=radius)
    scv = _math_node(nt, "MULTIPLY", (loc_x + 540, loc_y - 80), v1=radius)
    ssv = _math_node(nt, "MULTIPLY", (loc_x + 540, loc_y - 220), v1=radius)
    nt.links.new(cu.outputs["Value"], scu.inputs[0])
    nt.links.new(su.outputs["Value"], ssu.inputs[0])
    nt.links.new(cv.outputs["Value"], scv.inputs[0])
    nt.links.new(sv.outputs["Value"], ssv.inputs[0])

    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    comb.location = (loc_x + 740, loc_y + 60)
    nt.links.new(scu.outputs["Value"], comb.inputs["X"])
    nt.links.new(ssu.outputs["Value"], comb.inputs["Y"])
    nt.links.new(scv.outputs["Value"], comb.inputs["Z"])

    w_out = _math_node(nt, "ADD", (loc_x + 740, loc_y - 180), v1=offset_w)
    nt.links.new(ssv.outputs["Value"], w_out.inputs[0])

    return sep, comb.outputs["Vector"], w_out.outputs["Value"]


def _build_sand_material():
    """Creates the seamless stylized PBR Galápagos underwater sand material in Blender 5.3."""
    mat, nt, bsdf, out = pb.new_material("GalapagosStylizedSand")
    bsdf.inputs["Metallic"].default_value = 0.0

    tc = nt.nodes.new("ShaderNodeTexCoord")
    tc.location = (-2100, 0)

    # Seamless 4D torus coordinates for organic ripple warp & sand grain
    sep_uv, vec_warp, w_warp = _add_periodic_4d_coords(nt, tc.outputs["UV"], radius=0.55, offset_w=1.7, loc_x=-1850, loc_y=280)
    _, vec_grain, w_grain = _add_periodic_4d_coords(nt, tc.outputs["UV"], radius=1.8, offset_w=7.3, loc_x=-1850, loc_y=-340)

    # 1. Smooth 4D ocean-current warp noise (curves the sand ripples organically & seamlessly!)
    warp_noise = nt.nodes.new("ShaderNodeTexNoise")
    warp_noise.noise_dimensions = "4D"
    warp_noise.inputs["Scale"].default_value = 2.0
    warp_noise.inputs["Detail"].default_value = 3.0
    warp_noise.inputs["Roughness"].default_value = 0.45
    warp_noise.location = (-950, 420)
    nt.links.new(vec_warp, warp_noise.inputs["Vector"])
    nt.links.new(w_warp, warp_noise.inputs["W"])

    # Macro tonal drift noise (soft light/dark underwater sand variation)
    macro_noise = nt.nodes.new("ShaderNodeTexNoise")
    macro_noise.noise_dimensions = "4D"
    macro_noise.inputs["Scale"].default_value = 1.6
    macro_noise.inputs["Detail"].default_value = 4.0
    macro_noise.inputs["Roughness"].default_value = 0.50
    macro_noise.location = (-950, 140)
    nt.links.new(vec_warp, macro_noise.inputs["Vector"])
    nt.links.new(w_warp, macro_noise.inputs["W"])

    # 2. Primary asymmetrical current-carved ripples: integer periodic freq (6*u + 1*v) * TAU + warp
    u6 = _math_node(nt, "MULTIPLY", (-950, 740), v1=6.0 * math.tau)
    v1 = _math_node(nt, "MULTIPLY", (-950, 620), v1=1.0 * math.tau)
    nt.links.new(sep_uv.outputs["X"], u6.inputs[0])
    nt.links.new(sep_uv.outputs["Y"], v1.inputs[0])

    uv_lin = _math_node(nt, "ADD", (-760, 680))
    nt.links.new(u6.outputs["Value"], uv_lin.inputs[0])
    nt.links.new(v1.outputs["Value"], uv_lin.inputs[1])

    warp_amp = _math_node(nt, "MULTIPLY", (-760, 480), v1=3.2)
    nt.links.new(warp_noise.outputs["Fac"], warp_amp.inputs[0])

    ph = _math_node(nt, "ADD", (-580, 620))
    nt.links.new(uv_lin.outputs["Value"], ph.inputs[0])
    nt.links.new(warp_amp.outputs["Value"], ph.inputs[1])

    # Primary sine + 2nd harmonic asymmetry (steeper leeward slope, crisp crest)
    s1 = _math_node(nt, "SINE", (-400, 720))
    nt.links.new(ph.outputs["Value"], s1.inputs[0])

    ph2 = _math_node(nt, "MULTIPLY", (-400, 560), v1=2.0)
    nt.links.new(ph.outputs["Value"], ph2.inputs[0])
    ph2_off = _math_node(nt, "ADD", (-240, 560), v1=-0.65)
    nt.links.new(ph2.outputs["Value"], ph2_off.inputs[0])
    s2 = _math_node(nt, "SINE", (-80, 560))
    nt.links.new(ph2_off.outputs["Value"], s2.inputs[0])
    s2_w = _math_node(nt, "MULTIPLY", (80, 560), v1=0.34)
    nt.links.new(s2.outputs["Value"], s2_w.inputs[0])

    rip_raw = _math_node(nt, "ADD", (240, 660))
    nt.links.new(s1.outputs["Value"], rip_raw.inputs[0])
    nt.links.new(s2_w.outputs["Value"], rip_raw.inputs[1])

    # Remap [-1.34..1.34] -> [0.10..0.84] so cross-ripples & grain NEVER flat-clip the crests!
    rip_h = nt.nodes.new("ShaderNodeMapRange")
    rip_h.inputs["From Min"].default_value = -1.36
    rip_h.inputs["From Max"].default_value = 1.36
    rip_h.inputs["To Min"].default_value = 0.10
    rip_h.inputs["To Max"].default_value = 0.84
    rip_h.clamp = True
    rip_h.location = (420, 660)
    nt.links.new(rip_raw.outputs["Value"], rip_h.inputs["Value"])

    # Secondary gentle cross-ripple (integer periodic freq (-2*u + 4*v) * TAU)
    u_2 = _math_node(nt, "MULTIPLY", (-950, -40), v1=-2.0 * math.tau)
    v_4 = _math_node(nt, "MULTIPLY", (-950, -160), v1=4.0 * math.tau)
    nt.links.new(sep_uv.outputs["X"], u_2.inputs[0])
    nt.links.new(sep_uv.outputs["Y"], v_4.inputs[0])
    uv_cross = _math_node(nt, "ADD", (-760, -100))
    nt.links.new(u_2.outputs["Value"], uv_cross.inputs[0])
    nt.links.new(v_4.outputs["Value"], uv_cross.inputs[1])
    ph_cross = _math_node(nt, "ADD", (-580, -100))
    nt.links.new(uv_cross.outputs["Value"], ph_cross.inputs[0])
    nt.links.new(warp_amp.outputs["Value"], ph_cross.inputs[1])
    s_cross = _math_node(nt, "SINE", (-400, -100))
    nt.links.new(ph_cross.outputs["Value"], s_cross.inputs[0])
    s_cross_w = _math_node(nt, "MULTIPLY", (-220, -100), v1=0.075)
    nt.links.new(s_cross.outputs["Value"], s_cross_w.inputs[0])

    # 3. Clean stylized coral + volcanic basalt micro-grains (4D seamless, never noisy photo-grain!)
    grain_noise = nt.nodes.new("ShaderNodeTexNoise")
    grain_noise.noise_dimensions = "4D"
    grain_noise.inputs["Scale"].default_value = 12.0
    grain_noise.inputs["Detail"].default_value = 4.0
    grain_noise.inputs["Roughness"].default_value = 0.55
    grain_noise.location = (-950, -340)
    nt.links.new(vec_grain, grain_noise.inputs["Vector"])
    nt.links.new(w_grain, grain_noise.inputs["W"])

    # Occasional tiny volcanic basalt dark flecks & pale crushed-coral shell grains (4D Voronoi)
    fleck_vor = nt.nodes.new("ShaderNodeTexVoronoi")
    fleck_vor.voronoi_dimensions = "4D"
    fleck_vor.inputs["Scale"].default_value = 18.0
    fleck_vor.location = (-950, -600)
    nt.links.new(vec_grain, fleck_vor.inputs["Vector"])
    nt.links.new(w_grain, fleck_vor.inputs["W"])

    dark_flecks = nt.nodes.new("ShaderNodeValToRGB")
    dark_flecks.location = (-680, -560)
    dark_flecks.color_ramp.elements[0].position = 0.0
    dark_flecks.color_ramp.elements[0].color = (0.35, 0.35, 0.35, 1.0)
    dark_flecks.color_ramp.elements[1].position = 0.14
    dark_flecks.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    nt.links.new(fleck_vor.outputs["Distance"], dark_flecks.inputs["Fac"])

    # Combine ripple height + cross ripple + fine sand grain
    h_cross = _math_node(nt, "ADD", (600, 560), clamp=True)
    nt.links.new(rip_h.outputs["Result"], h_cross.inputs[0])
    nt.links.new(s_cross_w.outputs["Value"], h_cross.inputs[1])

    grain_amp = _math_node(nt, "MULTIPLY", (420, 380), v1=0.06)
    nt.links.new(grain_noise.outputs["Fac"], grain_amp.inputs[0])

    final_h = _math_node(nt, "ADD", (780, 520), clamp=True)
    nt.links.new(h_cross.outputs["Value"], final_h.inputs[0])
    nt.links.new(grain_amp.outputs["Value"], final_h.inputs[1])

    # --- STYLIZED SUBNAUTICA CORAL-VOLCANIC SAND ALBEDO (linear RGB -> rich clean coastal sand, zero clipped white!)
    sand_ramp = nt.nodes.new("ShaderNodeValToRGB")
    sand_ramp.location = (-160, 260)
    cr = sand_ramp.color_ramp
    cr.elements[0].position = 0.08
    cr.elements[0].color = (0.25, 0.238, 0.195, 1.0)    # shaded cool taupe-sand ripple trough
    e_mid = cr.elements.new(0.50)
    e_mid.color = (0.39, 0.370, 0.312, 1.0)             # warm Galápagos coastal coral-sand
    cr.elements[1].position = 0.92
    cr.elements[1].color = (0.51, 0.482, 0.402, 1.0)    # sunlit warm coral-cream ripple crest
    nt.links.new(final_h.outputs["Value"], sand_ramp.inputs["Fac"])

    # Soft macro sand tonal shift
    macro_tint = nt.nodes.new("ShaderNodeValToRGB")
    macro_tint.location = (-440, 120)
    macro_tint.color_ramp.elements[0].position = 0.20
    macro_tint.color_ramp.elements[0].color = (0.86, 0.88, 0.84, 1.0)
    macro_tint.color_ramp.elements[1].position = 0.80
    macro_tint.color_ramp.elements[1].color = (1.03, 1.01, 0.97, 1.0)
    nt.links.new(macro_noise.outputs["Fac"], macro_tint.inputs["Fac"])

    mix_macro = pb.mix_rgba(nt, "MULTIPLY", True, loc=(80, 220))
    mix_macro.inputs[0].default_value = 0.65
    nt.links.new(sand_ramp.outputs["Color"], mix_macro.inputs[6])
    nt.links.new(macro_tint.outputs["Color"], mix_macro.inputs[7])

    # Blend subtle volcanic basalt flecks (restrained: 22% strength so sand stays clean)
    mix_fleck = pb.mix_rgba(nt, "MULTIPLY", True, loc=(240, 220))
    mix_fleck.inputs[0].default_value = 0.22
    nt.links.new(mix_macro.outputs[2], mix_fleck.inputs[6])
    nt.links.new(dark_flecks.outputs["Color"], mix_fleck.inputs[7])

    nt.links.new(mix_fleck.outputs[2], bsdf.inputs["Base Color"])

    # --- ROUGHNESS (smooth damp ripple crests 0.64 -> matte granular troughs 0.90)
    rgh_map = nt.nodes.new("ShaderNodeMapRange")
    rgh_map.inputs["From Min"].default_value = 0.0
    rgh_map.inputs["From Max"].default_value = 1.0
    rgh_map.inputs["To Min"].default_value = 0.90
    rgh_map.inputs["To Max"].default_value = 0.64
    rgh_map.clamp = True
    rgh_map.location = (80, -60)
    nt.links.new(final_h.outputs["Value"], rgh_map.inputs["Value"])
    nt.links.new(rgh_map.outputs["Result"], bsdf.inputs["Roughness"])

    # --- CRISP RIPPLE + FINE GRAIN BUMP (bakes directly into 1024x1024 sand_normal.png!)
    bump_rip = nt.nodes.new("ShaderNodeBump")
    bump_rip.inputs["Strength"].default_value = 0.90
    bump_rip.inputs["Distance"].default_value = 0.095
    bump_rip.location = (-40, -340)
    nt.links.new(h_cross.outputs["Value"], bump_rip.inputs["Height"])

    bump_gr = nt.nodes.new("ShaderNodeBump")
    bump_gr.inputs["Strength"].default_value = 0.22
    bump_gr.inputs["Distance"].default_value = 0.018
    bump_gr.location = (160, -340)
    nt.links.new(grain_noise.outputs["Fac"], bump_gr.inputs["Height"])
    nt.links.new(bump_rip.outputs["Normal"], bump_gr.inputs["Normal"])

    nt.links.new(bump_gr.outputs["Normal"], bsdf.inputs["Normal"])

    # Also build an Emission output node (for fast exact height/cavity map baking)
    comb_h = nt.nodes.new("ShaderNodeCombineColor")
    comb_h.location = (960, 520)
    nt.links.new(final_h.outputs["Value"], comb_h.inputs["Red"])    # R = height
    # G = cavity AO (0.55 in deep troughs .. 1.0 on crests)
    cav_map = nt.nodes.new("ShaderNodeMapRange")
    cav_map.inputs["From Min"].default_value = 0.0
    cav_map.inputs["From Max"].default_value = 1.0
    cav_map.inputs["To Min"].default_value = 0.52
    cav_map.inputs["To Max"].default_value = 1.0
    cav_map.clamp = True
    cav_map.location = (780, 320)
    nt.links.new(final_h.outputs["Value"], cav_map.inputs["Value"])
    nt.links.new(cav_map.outputs["Result"], comb_h.inputs["Green"])
    nt.links.new(rip_h.outputs["Result"], comb_h.inputs["Blue"])   # B = clean ripple crest mask

    em_h = nt.nodes.new("ShaderNodeEmission")
    em_h.location = (1140, 520)
    nt.links.new(comb_h.outputs["Color"], em_h.inputs["Color"])

    return mat, nt, bsdf, out, em_h


def main() -> None:
    t0 = time.time()
    pb.reset_scene()
    dev = pb.setup_cycles(samples=8, prefer_gpu=True)
    print(f"=== Blender 5.3 Tileable Seafloor Sand Baker (Cycles: {dev}) ===")

    bpy.ops.mesh.primitive_plane_add(size=2.0, location=(0.0, 0.0, 0.0))
    plane = bpy.context.active_object
    plane.name = "SandBakePlane"
    mat, nt, bsdf, out, em_h = _build_sand_material()
    plane.data.materials.append(mat)

    tex_node = nt.nodes.new("ShaderNodeTexImage")
    tex_node.location = (700, -300)
    nt.nodes.active = tex_node

    os.makedirs(SEAFLOOR_OUT, exist_ok=True)
    res = 1024
    scene = bpy.context.scene
    bake = scene.render.bake
    bake.use_selected_to_active = False
    bake.margin = 0   # exact 1:1 UV plane, no bleed outside 0..1

    passes = [
        ("sand_albedo.png", "DIFFUSE", "sRGB"),
        ("sand_normal.png", "NORMAL", "Non-Color"),
        ("sand_roughness.png", "ROUGHNESS", "Non-Color"),
        ("sand_height.png", "EMIT", "Non-Color"),
    ]
    for fname, btype, cspace in passes:
        if btype == "EMIT":
            nt.links.new(em_h.outputs["Emission"], out.inputs["Surface"])
        else:
            nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
        if btype == "DIFFUSE":
            bake.use_pass_direct = False
            bake.use_pass_indirect = False
            bake.use_pass_color = True
        img = bpy.data.images.new(name=fname, width=res, height=res, alpha=False, float_buffer=False)
        img.colorspace_settings.name = cspace
        tex_node.image = img
        bpy.ops.object.bake(type=btype)
        out_path = os.path.join(SEAFLOOR_OUT, fname)
        img.filepath_raw = out_path
        img.file_format = "PNG"
        img.save()
        sz_kb = os.path.getsize(out_path) / 1024.0
        print(f"  [OK] {fname} ({res}x{res}, {cspace}, {sz_kb:.0f} KB)")

    print(f"=== DONE: Tileable seafloor sand PBR maps baked in {time.time() - t0:.1f}s ===")


if __name__ == "__main__":
    main()
