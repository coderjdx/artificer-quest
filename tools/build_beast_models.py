#!/usr/bin/env python3
"""Builds sculpted, UV-unwrapped, PBR-textured .glb beast models in Blender 5.2:
  - assets/models/enemies/quarry_hound.glb
  - assets/models/enemies/ridge_stalker_boss.glb
Facing direction is aligned to Blender +Y so glTF Y-up export faces -Z forward in Godot.
"""
from __future__ import annotations

import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "models", "enemies")


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_pbr_mat(name: str, albedo_path: str | None, normal_path: str | None, tint=(1, 1, 1, 1), rough=0.65, metal=0.0, emit=None, emit_e=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = tint
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal

    if albedo_path and os.path.exists(albedo_path):
        img = bpy.data.images.load(albedo_path)
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        if tint != (1, 1, 1, 1):
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 0.85
            mix.inputs["B"].default_value = tint
            nt.links.new(tex.outputs["Color"], mix.inputs["A"])
            nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        else:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    if normal_path and os.path.exists(normal_path):
        nimg = bpy.data.images.load(normal_path)
        nimg.colorspace_settings.name = "Non-Color"
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = nimg
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 0.85
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    if emit is not None and emit_e > 0.0:
        bsdf.inputs["Emission Color"].default_value = (emit[0], emit[1], emit[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_e
    return mat


def add_organic_part(name: str, mat, center, scale_xyz, rot_deg=(0, 0, 0), segs=18, rings=12, taper_y=0.0, subsurf=1):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=0.5)
    for v in bm.verts:
        p = v.co
        # Taper along Y (tail/snout shaping)
        if taper_y != 0.0:
            t = max(0.25, 1.0 + p.y * taper_y)
            p.x *= t
            p.z *= t
        p.x *= scale_xyz[0]
        p.y *= scale_xyz[1]
        p.z *= scale_xyz[2]
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(center)
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    bpy.context.collection.objects.link(obj)
    if mat:
        obj.data.materials.append(mat)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    if subsurf > 0:
        mod = obj.modifiers.new("Subsurf", "SUBSURF")
        mod.levels = subsurf
        mod.render_levels = subsurf
    return obj


def add_spike(name: str, mat, center, radius_b, height, rot_deg=(0, 0, 0), sides=6):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=sides, radius1=radius_b, radius2=0.02, depth=height)
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(center)
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    bpy.context.collection.objects.link(obj)
    if mat:
        obj.data.materials.append(mat)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def finalize_and_export(filepath: str) -> None:
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = bpy.context.selected_objects[0]
    for obj in list(bpy.context.selected_objects):
        if obj.type == "MESH":
            bpy.context.view_layer.objects.active = obj
            for mod in list(obj.modifiers):
                bpy.ops.object.modifier_apply(modifier=mod.name)
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.02)
            bpy.ops.object.mode_set(mode="OBJECT")

    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        export_yup=True,
        export_materials="EXPORT",
        export_apply=True,
    )
    print(f"Exported {filepath}")


def build_quarry_hound() -> None:
    reset_scene()
    fur_alb = os.path.join(ROOT, "assets", "textures", "character", "leather_albedo.jpg")
    fur_nrm = os.path.join(ROOT, "assets", "textures", "character", "leather_normal.jpg")

    coat_mat = make_pbr_mat("HoundCoat", fur_alb, fur_nrm, tint=(0.30, 0.24, 0.22, 1.0), rough=0.82)
    dark_mat = make_pbr_mat("HoundSpines", fur_alb, fur_nrm, tint=(0.15, 0.13, 0.14, 1.0), rough=0.72)
    eye_mat = make_pbr_mat("HoundEyes", None, None, tint=(1.0, 0.56, 0.14, 1.0), rough=0.25, emit=(1.0, 0.52, 0.12), emit_e=3.2)

    # Arched muscular thorax, waist, haunches (+Y forward, Z up)
    add_organic_part("Chest", coat_mat, (0.0, 0.18, 0.58), (0.50, 0.62, 0.48), (-8, 0, 0), taper_y=0.35)
    add_organic_part("Abdomen", coat_mat, (0.0, -0.22, 0.52), (0.40, 0.56, 0.36), (6, 0, 0), taper_y=-0.30)
    add_organic_part("Neck", coat_mat, (0.0, 0.46, 0.68), (0.28, 0.36, 0.30), (32, 0, 0), taper_y=-0.25)
    add_organic_part("Cranium", coat_mat, (0.0, 0.64, 0.78), (0.30, 0.36, 0.28), (10, 0, 0))
    add_organic_part("Snout", coat_mat, (0.0, 0.86, 0.74), (0.18, 0.34, 0.16), (6, 0, 0), taper_y=-0.55)

    # Swept predatory ears, eyes, tail, dorsal bristles
    for sx in (-1.0, 1.0):
        add_spike(f"Ear_{sx}", dark_mat, (sx * 0.11, 0.56, 0.96), 0.075, 0.22, (-38, sx * 18, 0), 5)
        add_organic_part(f"Eye_{sx}", eye_mat, (sx * 0.11, 0.76, 0.82), (0.075, 0.08, 0.065), (0, 0, 0), 10, 8, 0.0, 0)

        # Front & back sculpted limbs
        add_organic_part(f"Shoulder_{sx}", coat_mat, (sx * 0.22, 0.28, 0.44), (0.17, 0.20, 0.36), (-12, 0, 0))
        add_organic_part(f"Foreleg_{sx}", dark_mat, (sx * 0.21, 0.32, 0.20), (0.12, 0.13, 0.38), (8, 0, 0), taper_y=0.2)
        add_organic_part(f"Haunch_{sx}", coat_mat, (sx * 0.21, -0.32, 0.44), (0.19, 0.24, 0.36), (18, 0, 0))
        add_organic_part(f"Hindleg_{sx}", dark_mat, (sx * 0.20, -0.38, 0.19), (0.12, 0.13, 0.36), (-14, 0, 0))

    add_organic_part("Tail", dark_mat, (0.0, -0.62, 0.58), (0.12, 0.52, 0.12), (24, 0, 0), taper_y=0.7)
    for i, y_pos in enumerate((0.32, 0.12, -0.08, -0.26)):
        add_spike(f"Spine_{i}", dark_mat, (0.0, y_pos, 0.84 - i * 0.03), 0.06, 0.20, (-28, 0, 0), 5)

    finalize_and_export(os.path.join(OUT_DIR, "quarry_hound.glb"))


def build_ridge_stalker_boss() -> None:
    reset_scene()
    obs_alb = os.path.join(ROOT, "assets", "textures", "terrain", "basin_obsidian_albedo.jpg")
    obs_nrm = os.path.join(ROOT, "assets", "textures", "terrain", "basin_obsidian_normal.jpg")

    plate_mat = make_pbr_mat("StalkerCarapace", obs_alb, obs_nrm, tint=(0.24, 0.20, 0.28, 1.0), rough=0.52, metal=0.18)
    hide_mat = make_pbr_mat("StalkerHide", obs_alb, obs_nrm, tint=(0.14, 0.12, 0.17, 1.0), rough=0.72)
    horn_mat = make_pbr_mat("StalkerHorn", None, None, tint=(0.34, 0.29, 0.24, 1.0), rough=0.45)
    vein_mat = make_pbr_mat("BlightVeinMat", None, None, tint=(0.68, 0.22, 0.96, 1.0), rough=0.25, emit=(0.65, 0.20, 0.98), emit_e=3.0)

    # Massive crouched armored predator silhouette (+Y forward, Z up)
    add_organic_part("TorsoCore", hide_mat, (0.0, 0.15, 1.05), (1.35, 1.95, 1.05), (-6, 0, 0), 22, 14, taper_y=0.25)
    add_organic_part("ChestPlate", plate_mat, (0.0, 0.55, 1.48), (1.58, 1.25, 0.72), (-14, 0, 0), 18, 12, taper_y=0.20)
    add_organic_part("RearCarapace", plate_mat, (0.0, -0.35, 1.38), (1.28, 1.10, 0.62), (10, 0, 0), 16, 10, taper_y=-0.25)

    # Horned skull & mandible
    add_organic_part("HeadSkull", plate_mat, (0.0, 1.28, 1.32), (0.86, 1.05, 0.68), (12, 0, 0), taper_y=-0.35)
    add_organic_part("LowerJaw", hide_mat, (0.0, 1.36, 1.05), (0.66, 0.85, 0.34), (4, 0, 0), taper_y=-0.45)

    for sx in (-1.0, 1.0):
        add_spike(f"CrownHorn_{sx}", horn_mat, (sx * 0.44, 1.15, 1.82), 0.18, 0.95, (-34, sx * 24, 0), 7)
        add_spike(f"Fang_{sx}", horn_mat, (sx * 0.22, 1.72, 1.16), 0.075, 0.32, (160, 0, 0), 6)
        add_organic_part(f"Eye_{sx}", vein_mat, (sx * 0.30, 1.56, 1.42), (0.14, 0.16, 0.11), (0, 0, 0), 10, 8, 0.0, 0)

        # Heavy armored shoulders, claws, and hind legs
        add_organic_part(f"Shoulder_{sx}", plate_mat, (sx * 0.82, 0.62, 1.08), (0.62, 0.74, 0.78), (-10, 0, 0))
        add_organic_part(f"Forelimb_{sx}", hide_mat, (sx * 0.88, 0.78, 0.50), (0.44, 0.48, 0.88), (14, 0, 0))
        add_organic_part(f"HindHaunch_{sx}", plate_mat, (sx * 0.72, -0.68, 0.95), (0.58, 0.76, 0.82), (16, 0, 0))
        add_organic_part(f"HindLimb_{sx}", hide_mat, (sx * 0.74, -0.82, 0.42), (0.38, 0.42, 0.82), (-15, 0, 0))

    # Segmented spiked tail + glowing BlightVeins dorsal crystals (joined into BlightVeins object)
    for i in range(4):
        z_t = 0.88 - i * 0.10
        y_t = -1.15 - i * 0.48
        add_organic_part(f"TailSeg_{i}", plate_mat if i % 2 == 0 else hide_mat, (0.0, y_t, z_t), (0.56 - i * 0.10, 0.65, 0.48 - i * 0.08), (10, 0, 0))

    veins = []
    for idx, (vx, vy, vz, h, rot) in enumerate([
        (0.0, 0.65, 1.88, 0.92, -26),
        (0.0, 0.12, 1.86, 0.85, -28),
        (0.0, -0.40, 1.72, 0.76, -30),
        (0.0, -1.55, 1.05, 0.58, -40),
        (-0.48, 0.45, 1.72, 0.62, -20),
        (0.48, 0.45, 1.72, 0.62, -20),
    ]):
        veins.append(add_spike(f"BlightVein_{idx}", vein_mat, (vx, vy, vz), 0.14, h, (rot, 0, 0), 6))

    bpy.ops.object.select_all(action="DESELECT")
    for v_obj in veins:
        v_obj.select_set(True)
    bpy.context.view_layer.objects.active = veins[0]
    bpy.ops.object.join()
    veins[0].name = "BlightVeins"

    finalize_and_export(os.path.join(OUT_DIR, "ridge_stalker_boss.glb"))


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    build_quarry_hound()
    build_ridge_stalker_boss()


if __name__ == "__main__":
    main()
