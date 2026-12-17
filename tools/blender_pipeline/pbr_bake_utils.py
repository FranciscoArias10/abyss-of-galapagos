"""Reusable Blender 5.3 headless PBR baking & glTF (.glb) export toolkit.

Compatible with Blender 5.3+ (Principled BSDF v2, ShaderNodeMix RGBA, Cycles CUDA/CPU,
glTF 2.0 packed Albedo / Normal / Roughness / AO textures for Godot 4).
"""

import os
import math
import bpy


def reset_scene() -> None:
    """Clears all objects and orphan datablocks so each asset bakes in isolation."""
    bpy.ops.wm.read_factory_settings(use_empty=True)


def setup_cycles(samples: int = 24, prefer_gpu: bool = True) -> str:
    """Configures Cycles for fast, deterministic PBR texture baking in Blender 5.3."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 2
    scene.cycles.diffuse_bounces = 1
    scene.cycles.glossy_bounces = 1
    scene.cycles.transmission_bounces = 0
    scene.cycles.volume_bounces = 0
    scene.cycles.transparent_max_bounces = 2

    device_used = "CPU"
    if prefer_gpu:
        try:
            prefs = bpy.context.preferences.addons["cycles"].preferences
            prefs.refresh_devices()
            cuda_devs = [d for d in prefs.devices if d.type == "CUDA"]
            if cuda_devs:
                prefs.compute_device_type = "CUDA"
                for d in prefs.devices:
                    d.use = (d.type == "CUDA")
                scene.cycles.device = "GPU"
                device_used = f"CUDA ({cuda_devs[0].name})"
        except Exception:
            scene.cycles.device = "CPU"
    else:
        scene.cycles.device = "CPU"

    bake = scene.render.bake
    bake.use_clear = True
    bake.margin = 10
    bake.margin_type = "EXTEND"
    bake.use_selected_to_active = False
    bake.normal_space = "TANGENT"
    bake.normal_r = "POS_X"
    bake.normal_g = "POS_Y"   # OpenGL +Y tangent normals for Godot 4
    bake.normal_b = "POS_Z"
    return device_used


def new_material(name: str):
    """Creates a node-based material cleanly without Blender 5.3 deprecation warnings."""
    mat = bpy.data.materials.new(name=name)
    if mat.node_tree is None:
        mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (600, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (250, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat, nt, bsdf, out


def mix_rgba(nt, blend_type: str = "MIX", clamp_result: bool = True, loc=(0, 0)):
    """Blender 5.3 ShaderNodeMix configured for RGBA colors.
    Inputs: [0]=Factor, [6]=A, [7]=B; Output: [2]=Result.
    """
    node = nt.nodes.new("ShaderNodeMix")
    node.data_type = "RGBA"
    node.blend_type = blend_type
    node.clamp_factor = True
    node.clamp_result = clamp_result
    node.location = loc
    return node


def smart_uv_project(obj, angle_limit_deg: float = 62.0, island_margin: float = 0.025) -> None:
    """Generates clean, non-overlapping UVs on a mesh for Cycles texture baking."""
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    if not obj.data.uv_layers:
        obj.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(
        angle_limit=math.radians(angle_limit_deg),
        island_margin=island_margin,
        area_weight=0.0,
        correct_aspect=True,
        scale_to_bounds=True,
    )
    bpy.ops.object.mode_set(mode="OBJECT")


def _new_bake_image(name: str, res: int, colorspace: str = "sRGB"):
    img = bpy.data.images.new(name=name, width=res, height=res, alpha=False, float_buffer=False)
    img.colorspace_settings.name = colorspace
    return img


def _save_image_png(img, path: str, color_mode: str = "RGB") -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.filepath_raw = path
    img.file_format = "PNG"
    scene = bpy.context.scene
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = color_mode
    scene.render.image_settings.color_depth = "8"
    img.save_render(path) if img.packed_file else img.save()


def bake_high_to_low(
    high_obj,
    low_obj,
    res: int = 1024,
    extrusion: float = 0.28,
    max_ray_distance: float = 0.85,
    out_dir: str = None,
    prefix: str = "asset",
) -> dict:
    """Bakes Albedo, Tangent Normal, Roughness, and AO from high_obj onto low_obj in Cycles."""
    scene = bpy.context.scene
    bake = scene.render.bake
    bake.use_selected_to_active = True
    bake.cage_extrusion = extrusion
    bake.max_ray_distance = max_ray_distance
    bake.use_cage = False

    # Attach temporary bake-target material to low_obj with an Image Texture node
    tmp_mat, tmp_nt, _, _ = new_material(f"_bake_target_{prefix}")
    tex_node = tmp_nt.nodes.new("ShaderNodeTexImage")
    tex_node.location = (-200, 0)
    tmp_nt.nodes.active = tex_node
    low_obj.data.materials.clear()
    low_obj.data.materials.append(tmp_mat)

    bpy.ops.object.select_all(action="DESELECT")
    high_obj.hide_render = False
    high_obj.hide_viewport = False
    low_obj.hide_render = False
    low_obj.hide_viewport = False
    high_obj.select_set(True)
    low_obj.select_set(True)
    bpy.context.view_layer.objects.active = low_obj

    maps = {}
    passes = [
        ("albedo", "DIFFUSE", "sRGB", 8),
        ("normal", "NORMAL", "Non-Color", 8),
        ("roughness", "ROUGHNESS", "Non-Color", 8),
        ("ao", "AO", "Non-Color", 24),
    ]
    for key, bake_type, cspace, samples in passes:
        scene.cycles.samples = samples
        img = _new_bake_image(f"{prefix}_{key}", res, cspace)
        tex_node.image = img
        if bake_type == "DIFFUSE":
            bake.use_pass_direct = False
            bake.use_pass_indirect = False
            bake.use_pass_color = True
        bpy.ops.object.bake(type=bake_type)
        if out_dir:
            png_path = os.path.join(out_dir, f"{prefix}_{key}.png")
            os.makedirs(out_dir, exist_ok=True)
            img.filepath_raw = png_path
            img.file_format = "PNG"
            img.save()
        img.pack()
        maps[key] = img

    bpy.data.materials.remove(tmp_mat, do_unlink=True)
    return maps


def _ensure_gltf_occlusion_group():
    """Creates Blender's standard 'glTF Material Output' node group for ORM AO export."""
    name = "glTF Material Output"
    if name in bpy.data.node_groups:
        return bpy.data.node_groups[name]
    ng = bpy.data.node_groups.new(name=name, type="ShaderNodeTree")
    ng.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    return ng


def build_packed_pbr_material(name: str, maps: dict, metallic: float = 0.0, normal_strength: float = 1.0):
    """Builds a clean glTF-2.0 Principled BSDF material referencing baked Albedo, Normal, Roughness, and AO."""
    mat, nt, bsdf, _ = new_material(name)
    bsdf.inputs["Metallic"].default_value = metallic

    if "albedo" in maps and maps["albedo"] is not None:
        t_alb = nt.nodes.new("ShaderNodeTexImage")
        t_alb.image = maps["albedo"]
        t_alb.image.colorspace_settings.name = "sRGB"
        t_alb.location = (-400, 300)
        nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])

    if "roughness" in maps and maps["roughness"] is not None:
        t_rgh = nt.nodes.new("ShaderNodeTexImage")
        t_rgh.image = maps["roughness"]
        t_rgh.image.colorspace_settings.name = "Non-Color"
        t_rgh.location = (-400, 20)
        nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])

    if "normal" in maps and maps["normal"] is not None:
        t_nrm = nt.nodes.new("ShaderNodeTexImage")
        t_nrm.image = maps["normal"]
        t_nrm.image.colorspace_settings.name = "Non-Color"
        t_nrm.location = (-450, -260)
        nrm_node = nt.nodes.new("ShaderNodeNormalMap")
        nrm_node.inputs["Strength"].default_value = normal_strength
        nrm_node.location = (-120, -260)
        nt.links.new(t_nrm.outputs["Color"], nrm_node.inputs["Color"])
        nt.links.new(nrm_node.outputs["Normal"], bsdf.inputs["Normal"])

    if "ao" in maps and maps["ao"] is not None:
        t_ao = nt.nodes.new("ShaderNodeTexImage")
        t_ao.image = maps["ao"]
        t_ao.image.colorspace_settings.name = "Non-Color"
        t_ao.location = (-400, -520)
        gltf_out = nt.nodes.new("ShaderNodeGroup")
        gltf_out.node_tree = _ensure_gltf_occlusion_group()
        gltf_out.location = (250, -450)
        nt.links.new(t_ao.outputs["Color"], gltf_out.inputs["Occlusion"])

    return mat


def export_glb(obj, filepath: str) -> None:
    """Exports a single object with packed PBR textures to glTF Binary (.glb) for Godot 4."""
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_tangents=True,
        export_texcoords=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_animations=False,
    )
