"""
Sculpts Hero Tanzen (Тандзен — Demon Slayer Water-Breathing Swordsman) in Blender 5.3
directly onto the proven `unit_samurai.glb` `Biped_hip` armature & animations
(Idle, Walk, Run, Attack, Attack2, Death), and exports:
  assets/raw_glb/heroes/unit_hero_tanzen.glb

Features:
- Dark charcoal Demon Slayer Corps uniform, white leg wraps (kyahan), obi sash & sandals
- Iconic green & charcoal-black Ichimatsu checkered Haori jacket with billowing coat tails
  and wide sleeves (custom procedural 1024x1024 woven texture)
- Spiky burgundy-black Demon Slayer hair, determined scarred face & Hanafuda Sun earrings
- Imposing black Nichirin Water Katana (prop-weapon_R) wrapped in swirling 3D Water-Breathing
  crest ribbons (`Tanzen_Water_Ribbon` for `tanzen_water_blade.gdshader`) + lacquered saya
- Hidden Ultimate "Кровь Муджина" transformation meshes (`Tanzen_Demon_Growths` &
  `Tanzen_Face_Markings`) weighted to skeleton so they deform seamlessly in battle!
"""

from __future__ import annotations

import math
import os
import sys
import time
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from common_aaa import ROOT, import_reference_glb  # noqa: E402


PROJ_ROOT = Path(__file__).resolve().parents[2]
SRC_SAMURAI_GLB = PROJ_ROOT / "assets" / "raw_glb" / "units" / "unit_samurai.glb"
HERO_RAW_DIR = PROJ_ROOT / "assets" / "raw_glb" / "heroes"
OUT_GLB = HERO_RAW_DIR / "unit_hero_tanzen.glb"
HAORI_TEX_PATH = HERO_RAW_DIR / "unit_hero_tanzen_haori.png"
FACE_TEX_PATH = HERO_RAW_DIR / "unit_hero_tanzen_face.png"
MASK_TEX_PATH = HERO_RAW_DIR / "unit_hero_tanzen_mask.png"


def generate_tanzen_textures() -> None:
    HERO_RAW_DIR.mkdir(parents=True, exist_ok=True)

    # 1. 1024x1024 Forest-Emerald, Obsidian, Vermilion & Bronze-Gold Ichimatsu Brocade Haori (ZERO Blue!)
    sz = 1024
    y_idx, x_idx = np.mgrid[0:sz, 0:sz]
    u = x_idx / float(sz)
    v = y_idx / float(sz)

    tex = np.zeros((sz, sz, 4), dtype=np.float32)
    # Classic Forest-Emerald (#0C5439) & Obsidian (#0E1115) Ichimatsu squares with subtle weave
    cell_u = np.floor(u * 12.0).astype(np.int32)
    cell_v = np.floor(v * 12.0).astype(np.int32)
    is_emerald = ((cell_u + cell_v) % 2) == 0
    weave = 0.02 * np.sin(u * 180.0) * np.cos(v * 180.0)

    tex[:, :, 0] = np.where(is_emerald, 0.055, 0.048) + weave
    tex[:, :, 1] = np.where(is_emerald, 0.345 + 0.06 * (1.0 - v), 0.055) + weave
    tex[:, :, 2] = np.where(is_emerald, 0.215 + 0.04 * (1.0 - v), 0.068) + weave

    # Fine Bronze-Gold check pinstripe & Vermilion/Bronze collar + sleeve cuff bands
    bronze_grid = ((np.abs((u * 12.0) % 1.0 - 0.5) > 0.475) | (np.abs((v * 12.0) % 1.0 - 0.5) > 0.475)).astype(np.float32) * 0.42
    tex[:, :, 0] = np.clip(tex[:, :, 0] + bronze_grid * 0.72, 0.02, 0.90)
    tex[:, :, 1] = np.clip(tex[:, :, 1] + bronze_grid * 0.54, 0.02, 0.90)
    tex[:, :, 2] = np.clip(tex[:, :, 2] + bronze_grid * 0.20, 0.02, 0.90)

    # Obsidian collar trim & thin Vermilion + Bronze-Gold hem piping
    obsidian_trim = ((u < 0.075) | (u > 0.925)).astype(np.float32)
    vermilion_edge = (((u >= 0.075) & (u < 0.098)) | ((u > 0.902) & (u <= 0.925))).astype(np.float32)
    gold_pipe = (((u >= 0.098) & (u < 0.112)) | ((u > 0.888) & (u <= 0.902))).astype(np.float32)
    tex[:, :, 0] = tex[:, :, 0] * (1.0 - obsidian_trim * 0.82) + vermilion_edge * 0.68 + gold_pipe * 0.74
    tex[:, :, 1] = tex[:, :, 1] * (1.0 - obsidian_trim * 0.82) + vermilion_edge * 0.11 + gold_pipe * 0.56
    tex[:, :, 2] = tex[:, :, 2] * (1.0 - obsidian_trim * 0.82) + vermilion_edge * 0.08 + gold_pipe * 0.20
    tex[:, :, :3] = np.clip(tex[:, :, :3], 0.02, 0.88)
    tex[:, :, 3] = 1.0

    img = bpy.data.images.new("unit_hero_tanzen_haori", width=sz, height=sz, alpha=True)
    img.pixels.foreach_set(tex.ravel())
    img.filepath_raw = str(HAORI_TEX_PATH)
    img.file_format = "PNG"
    img.save()

    # 2. 1024x1024 Crisp Stylized Anime Demon-Slayer Face (mapped 1:1 onto sculpted 3D Tanzen_Head!)
    # UV layout (u: 0..1 across front -X/+X -> left..right; v_bl: 0..1 bottom..top -> chin..crown):
    # Eyes at v_top ~ 0.44 (v_bl ~ 0.56), u ~ 0.385 & 0.615; Flame mark on upper-left brow (u ~ 0.31..0.41, v_top ~ 0.25..0.34).
    fsz = 1024
    fy, fx = np.mgrid[0:fsz, 0:fsz]
    u = fx / float(fsz)
    v_bl = fy / float(fsz)
    v_top = 1.0 - v_bl

    ftex = np.zeros((fsz, fsz, 4), dtype=np.float32)
    # Warm clean anime peach-tan skin base with soft forehead/jaw shading (ZERO blotches!)
    shade_y = np.clip((v_top - 0.50) * 0.20, -0.04, 0.06)
    shade_x = np.abs(u - 0.50) * 0.14
    ftex[:, :, 0] = np.clip(0.84 - shade_y * 0.45 - shade_x * 0.30, 0.55, 0.88)
    ftex[:, :, 1] = np.clip(0.68 - shade_y * 0.55 - shade_x * 0.35, 0.42, 0.74)
    ftex[:, :, 2] = np.clip(0.56 - shade_y * 0.55 - shade_x * 0.35, 0.34, 0.64)

    # Soft cheekbone warmth & delicate under-nose shadow
    for cu in (0.35, 0.65):
        ch_d = ((u - cu) / 0.075) ** 2 + ((v_top - 0.56) / 0.055) ** 2
        ch = np.clip(1.0 - ch_d, 0.0, 1.0) * 0.10
        ftex[:, :, 0] = np.clip(ftex[:, :, 0] + ch * 0.15, 0.02, 0.90)
        ftex[:, :, 1] = np.clip(ftex[:, :, 1] - ch * 0.12, 0.02, 0.90)
        ftex[:, :, 2] = np.clip(ftex[:, :, 2] - ch * 0.14, 0.02, 0.90)

    # Clean dark-crimson determined Anime Eyes (expressive scale, wide spacing 0.342 / 0.658)
    for side_s, eu in ((-1.0, 0.342), (1.0, 0.658)):
        # White sclera almond
        ex = (u - eu) / 0.072
        ey = (v_top - (0.470 + 0.009 * side_s * ((u - eu) / 0.072))) / 0.040
        sclera = np.clip(1.0 - (ex * ex + ey * ey) ** 2.2, 0.0, 1.0)
        ftex[:, :, 0] = ftex[:, :, 0] * (1.0 - sclera) + 0.93 * sclera
        ftex[:, :, 1] = ftex[:, :, 1] * (1.0 - sclera) + 0.92 * sclera
        ftex[:, :, 2] = ftex[:, :, 2] * (1.0 - sclera) + 0.93 * sclera

        # Crimson-garnet Iris
        ir_d = ((u - eu) / 0.038) ** 2 + ((v_top - 0.471) / 0.036) ** 2
        iris = np.clip((1.0 - ir_d) * 3.5, 0.0, 1.0)
        ir_ring = np.clip(ir_d * 1.4, 0.0, 1.0)
        ftex[:, :, 0] = ftex[:, :, 0] * (1.0 - iris) + (0.68 - ir_ring * 0.38) * iris
        ftex[:, :, 1] = ftex[:, :, 1] * (1.0 - iris) + (0.14 - ir_ring * 0.08) * iris
        ftex[:, :, 2] = ftex[:, :, 2] * (1.0 - iris) + (0.17 - ir_ring * 0.08) * iris

        # Dark Pupil
        pu_d = ((u - eu) / 0.016) ** 2 + ((v_top - 0.471) / 0.018) ** 2
        pupil = np.clip((1.0 - pu_d) * 4.5, 0.0, 1.0)[:, :, None]
        ftex[:, :, :3] = ftex[:, :, :3] * (1.0 - pupil) + 0.04 * pupil

        # Crisp White Eye Specular Highlights
        sp1 = np.clip((1.0 - (((u - (eu - 0.015)) / 0.012) ** 2 + ((v_top - 0.453) / 0.011) ** 2)) * 4.0, 0.0, 1.0)
        sp2 = np.clip((1.0 - (((u - (eu + 0.014)) / 0.007) ** 2 + ((v_top - 0.486) / 0.007) ** 2)) * 4.0, 0.0, 1.0) * 0.78
        sp = np.maximum(sp1, sp2)[:, :, None]
        ftex[:, :, :3] = np.clip(ftex[:, :, :3] * (1.0 - sp) + 0.98 * sp, 0.02, 0.98)

        # Bold Upper Eyelash & Lower Liner
        lash_curve = 0.438 - 0.008 * side_s * ((u - eu) / 0.075) + 0.015 * (((u - eu) / 0.075) ** 2)
        lash = ((np.abs(u - eu) < 0.080) & (v_top > lash_curve - 0.011) & (v_top < lash_curve + 0.009)).astype(np.float32)
        ftex[:, :, 0] = ftex[:, :, 0] * (1.0 - lash) + 0.07 * lash
        ftex[:, :, 1] = ftex[:, :, 1] * (1.0 - lash) + 0.04 * lash
        ftex[:, :, 2] = ftex[:, :, 2] * (1.0 - lash) + 0.05 * lash

        # Determined Angled Eyebrow
        brow_curve = 0.392 - 0.012 * side_s * ((u - eu) / 0.072) + 0.011 * (((u - eu) / 0.072) ** 2)
        brow = np.clip(1.0 - (np.abs(u - eu) / 0.075) ** 6, 0.0, 1.0) * np.clip(1.0 - np.abs(v_top - brow_curve) / 0.011, 0.0, 1.0)
        ftex[:, :, 0] = ftex[:, :, 0] * (1.0 - brow) + 0.14 * brow
        ftex[:, :, 1] = ftex[:, :, 1] * (1.0 - brow) + 0.04 * brow
        ftex[:, :, 2] = ftex[:, :, 2] * (1.0 - brow) + 0.06 * brow

    # Subtle Nose Bridge Shadow & Determined Mouth Line
    nose_s = (np.clip((1.0 - ((u - 0.506) / 0.015) ** 2 - ((v_top - 0.585) / 0.025) ** 2), 0.0, 1.0) * 0.24)[:, :, None]
    ftex[:, :, :3] = ftex[:, :, :3] * (1.0 - nose_s * 0.42)
    mouth_y = 0.680 + 0.003 * np.sin((u - 0.50) * 40.0)
    mouth = np.clip(1.0 - (np.abs(u - 0.50) / 0.056) ** 4, 0.0, 1.0) * np.clip(1.0 - np.abs(v_top - mouth_y) / 0.0055, 0.0, 1.0) * 0.85
    ftex[:, :, 0] = ftex[:, :, 0] * (1.0 - mouth) + 0.46 * mouth
    ftex[:, :, 1] = ftex[:, :, 1] * (1.0 - mouth) + 0.22 * mouth
    ftex[:, :, 2] = ftex[:, :, 2] * (1.0 - mouth) + 0.20 * mouth

    # Refined Crimson Demon-Slayer Flame Scar on Upper-Left Forehead
    sx = (u - 0.315) / 0.058
    sy = (v_top - 0.280) / 0.052
    flame_wobble = 0.30 * np.sin((u - 0.26) * 65.0) * np.cos((v_top - 0.22) * 55.0)
    scar_d = sx * sx + sy * sy + flame_wobble
    scar_mask = np.clip((0.88 - scar_d) * 5.0, 0.0, 1.0)
    ftex[:, :, 0] = ftex[:, :, 0] * (1.0 - scar_mask) + 0.68 * scar_mask
    ftex[:, :, 1] = ftex[:, :, 1] * (1.0 - scar_mask) + 0.11 * scar_mask
    ftex[:, :, 2] = ftex[:, :, 2] * (1.0 - scar_mask) + 0.14 * scar_mask
    ftex[:, :, 3] = 1.0

    fimg = bpy.data.images.new("unit_hero_tanzen_face", width=fsz, height=fsz, alpha=True)
    fimg.pixels.foreach_set(ftex.ravel())
    fimg.filepath_raw = str(FACE_TEX_PATH)
    fimg.file_format = "PNG"
    fimg.save()

    # 3. 1024x1024 Lacquered Japanese Water-Breathing Kitsune Mask (`unit_hero_tanzen_mask.png`)
    mtex = np.zeros((fsz, fsz, 4), dtype=np.float32)
    m_shade_y = np.clip((v_top - 0.45) * 0.14, -0.04, 0.06)
    m_shade_x = np.abs(u - 0.50) * 0.18
    mtex[:, :, 0] = np.clip(0.95 - m_shade_y * 0.35 - m_shade_x * 0.40, 0.72, 0.96)
    mtex[:, :, 1] = np.clip(0.92 - m_shade_y * 0.42 - m_shade_x * 0.44, 0.68, 0.94)
    mtex[:, :, 2] = np.clip(0.87 - m_shade_y * 0.48 - m_shade_x * 0.45, 0.62, 0.90)

    # Bold ocean-azure & cyan Ukiyo-e water-wave crest across the forehead
    wave_y = 0.285 - 0.032 * np.cos((u - 0.50) * 14.0) + 0.014 * np.sin((u - 0.50) * 32.0)
    wave_band = np.clip(1.0 - (np.abs(u - 0.50) / 0.30) ** 4, 0.0, 1.0) * np.clip(1.0 - np.abs(v_top - wave_y) / 0.045, 0.0, 1.0)
    wave_foam = np.clip(1.0 - (np.abs(u - 0.50) / 0.24) ** 4, 0.0, 1.0) * np.clip(1.0 - np.abs(v_top - (wave_y - 0.022)) / 0.015, 0.0, 1.0)
    swirl_r = np.sqrt(((u - 0.50) / 0.068) ** 2 + ((v_top - 0.245) / 0.056) ** 2)
    swirl_ring = np.clip(1.0 - np.abs(swirl_r - 0.62) * 3.8, 0.0, 1.0) * np.clip(1.0 - swirl_r * 0.45, 0.0, 1.0)
    azure_m = np.clip(np.maximum(wave_band, swirl_ring * 0.92), 0.0, 1.0)
    mtex[:, :, 0] = mtex[:, :, 0] * (1.0 - azure_m) + 0.08 * azure_m
    mtex[:, :, 1] = mtex[:, :, 1] * (1.0 - azure_m) + 0.48 * azure_m
    mtex[:, :, 2] = mtex[:, :, 2] * (1.0 - azure_m) + 0.78 * azure_m
    mtex[:, :, 0] = mtex[:, :, 0] * (1.0 - wave_foam * 0.7) + 0.36 * (wave_foam * 0.7)
    mtex[:, :, 1] = mtex[:, :, 1] * (1.0 - wave_foam * 0.7) + 0.90 * (wave_foam * 0.7)
    mtex[:, :, 2] = mtex[:, :, 2] * (1.0 - wave_foam * 0.7) + 0.99 * (wave_foam * 0.7)

    # Hand-painted vermilion-crimson Kitsune brow flames, cheek swirls & fox whisker strokes
    for side_s, eu in ((-1.0, 0.345), (1.0, 0.655)):
        b_x = (u - (eu + side_s * 0.03)) * side_s
        brow_c = 0.388 - 0.030 * (b_x / 0.11) + 0.018 * ((b_x / 0.11) ** 2)
        b_mask = np.clip(1.0 - (np.abs(u - (eu + side_s * 0.02)) / 0.105) ** 4, 0.0, 1.0) * np.clip(1.0 - np.abs(v_top - brow_c) / 0.015, 0.0, 1.0)
        ck_u = u - (0.50 + side_s * 0.22)
        ck_v = v_top - (0.575 - 0.045 * np.sin((ck_u * side_s + 0.08) * 16.0))
        ck_mask = np.clip(1.0 - (np.abs(ck_u) / 0.11) ** 4, 0.0, 1.0) * np.clip(1.0 - np.abs(ck_v) / 0.017, 0.0, 1.0)
        wk_v = v_top - (0.640 - 0.022 * (ck_u * side_s / 0.10))
        wk_mask = np.clip(1.0 - (np.abs(ck_u - side_s * 0.02) / 0.085) ** 4, 0.0, 1.0) * np.clip(1.0 - np.abs(wk_v) / 0.012, 0.0, 1.0)
        crim = np.clip(np.maximum(b_mask, np.maximum(ck_mask, wk_mask * 0.90)), 0.0, 1.0)
        mtex[:, :, 0] = mtex[:, :, 0] * (1.0 - crim) + 0.78 * crim
        mtex[:, :, 1] = mtex[:, :, 1] * (1.0 - crim) + 0.10 * crim
        mtex[:, :, 2] = mtex[:, :, 2] * (1.0 - crim) + 0.12 * crim

        ex = (u - eu) / 0.078
        ey = (v_top - (0.478 - 0.015 * side_s * ((u - eu) / 0.078))) / 0.034
        eye_rim = np.clip((1.0 - (ex * ex + ey * ey) ** 1.9) * 3.8, 0.0, 1.0)
        mtex[:, :, :3] = mtex[:, :, :3] * (1.0 - eye_rim[:, :, None]) + 0.04 * eye_rim[:, :, None]

        gx = (u - eu) / 0.036
        gy = (v_top - 0.478) / 0.022
        glow = np.clip((1.0 - (gx * gx + gy * gy) * 1.4) * 3.0, 0.0, 1.0)
        mtex[:, :, 0] = mtex[:, :, 0] * (1.0 - glow) + 0.92 * glow
        mtex[:, :, 1] = mtex[:, :, 1] * (1.0 - glow) + 0.24 * glow
        mtex[:, :, 2] = mtex[:, :, 2] * (1.0 - glow) + 0.14 * glow

    nose_d = (np.abs(u - 0.50) / 0.036) + (np.abs(v_top - 0.588) / 0.024)
    nose_m = np.clip((1.0 - nose_d) * 4.5, 0.0, 1.0)
    muzzle_v = 0.688 + 0.012 * ((u - 0.50) / 0.09) ** 2 - 0.018 * np.clip(1.0 - np.abs(np.abs(u - 0.50) - 0.055) / 0.012, 0.0, 1.0)
    muzzle_m = np.clip(1.0 - (np.abs(u - 0.50) / 0.105) ** 6, 0.0, 1.0) * np.clip(1.0 - np.abs(v_top - muzzle_v) / 0.008, 0.0, 1.0)
    vstem_m = np.clip(1.0 - np.abs(u - 0.50) / 0.006, 0.0, 1.0) * ((v_top > 0.595) & (v_top < 0.688)).astype(np.float32)
    ink_m = np.clip(np.maximum(nose_m, np.maximum(muzzle_m, vstem_m)), 0.0, 1.0)
    mtex[:, :, :3] = mtex[:, :, :3] * (1.0 - ink_m[:, :, None]) + 0.05 * ink_m[:, :, None]
    mtex[:, :, 3] = 1.0

    hd_mask_src = HERO_RAW_DIR / "unit_hero_tanzen_mask_hd.png"
    if hd_mask_src.exists():
        import shutil
        shutil.copy2(hd_mask_src, MASK_TEX_PATH)
        print(f"  [Tanzen Mask] Loaded Master Manga Kitsune HD texture -> {MASK_TEX_PATH}", flush=True)
    else:
        mimg = bpy.data.images.new("unit_hero_tanzen_mask", width=fsz, height=fsz, alpha=True)
        mimg.pixels.foreach_set(mtex.ravel())
        mimg.filepath_raw = str(MASK_TEX_PATH)
        mimg.file_format = "PNG"
        mimg.save()


def make_mat(name: str, rgba: tuple[float, float, float, float], rough: float = 0.55,
             metal: float = 0.0, emission: tuple[float, float, float] | None = None,
             em_strength: float = 0.0, tex_path: Path | None = None) -> bpy.types.Material:
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if tex_path is not None and tex_path.exists():
        tex_n = nt.nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(str(tex_path), check_existing=True)
        tex_n.image = img
        nt.links.new(tex_n.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = rgba
    if emission is not None and em_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = em_strength
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def add_weighted_mesh(name: str, arm: bpy.types.Object, bm: bmesh.types.BMesh,
                      mat: bpy.types.Material, weight_fn) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = arm
    obj.data.materials.append(mat)

    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm

    # Ensure every vertex gets skinning weights via exact bone groups
    vgroups: dict[str, bpy.types.VertexGroup] = {}
    for vi, v in enumerate(mesh.vertices):
        wmap: dict[str, float] = weight_fn(v.co)
        tot = sum(wmap.values())
        if tot <= 1e-6:
            continue
        for bname, w in wmap.items():
            vg = vgroups.get(bname)
            if vg is None:
                vg = obj.vertex_groups.new(name=bname)
                vgroups[bname] = vg
            vg.add([vi], w / tot, "REPLACE")
    return obj


def bm_add_tube(bm: bmesh.types.BMesh, points: list[Vector], radii: list[float],
                sides: int = 8, cap_start: bool = True, cap_end: bool = True,
                flatten_x: float = 1.0) -> None:
    uv_layer = bm.loops.layers.uv.verify()
    rings: list[list[bmesh.types.BMVert]] = []
    n_pts = len(points)
    for i, p in enumerate(points):
        if i == 0:
            tang = (points[1] - points[0]).normalized()
        elif i == n_pts - 1:
            tang = (points[-1] - points[-2]).normalized()
        else:
            tang = (points[i + 1] - points[i - 1]).normalized()
        up = Vector((0.0, 0.0, 1.0))
        if abs(tang.dot(up)) > 0.92:
            up = Vector((1.0, 0.0, 0.0))
        side_a = tang.cross(up).normalized()
        side_b = tang.cross(side_a).normalized()
        r = radii[i]
        ring = []
        for s in range(sides):
            ang = 2.0 * math.pi * s / sides
            off = side_a * (math.cos(ang) * r * flatten_x) + side_b * (math.sin(ang) * r)
            ring.append(bm.verts.new(p + off))
        rings.append(ring)

    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        v0 = ri / max(1, len(rings) - 1)
        v1 = (ri + 1) / max(1, len(rings) - 1)
        for s in range(sides):
            sn = (s + 1) % sides
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            f.smooth = True
            u0 = s / float(sides)
            u1 = (s + 1) / float(sides)
            f.loops[0][uv_layer].uv = (u0, v0)
            f.loops[1][uv_layer].uv = (u1, v0)
            f.loops[2][uv_layer].uv = (u1, v1)
            f.loops[3][uv_layer].uv = (u0, v1)
    if cap_start and len(rings[0]) >= 3:
        bm.faces.new(list(reversed(rings[0]))).smooth = True
    if cap_end and len(rings[-1]) >= 3:
        bm.faces.new(rings[-1]).smooth = True


def bm_add_ribbon_sheet(bm: bmesh.types.BMesh, grid_pts: list[list[Vector]],
                        thickness: float = 0.014, u_scale: float = 1.0, v_scale: float = 1.0) -> None:
    uv_layer = bm.loops.layers.uv.verify()
    nu = len(grid_pts)
    nv = len(grid_pts[0])

    # Compute vertex normals
    norms = [[Vector((0.0, 0.0, 1.0)) for _ in range(nv)] for _ in range(nu)]
    for i in range(nu):
        for j in range(nv):
            du = grid_pts[min(i + 1, nu - 1)][j] - grid_pts[max(i - 1, 0)][j]
            dv = grid_pts[i][min(j + 1, nv - 1)] - grid_pts[i][max(j - 1, 0)]
            n = du.cross(dv)
            if n.length_squared > 1e-8:
                norms[i][j] = n.normalized()

    front = [[bm.verts.new(grid_pts[i][j] + norms[i][j] * (thickness * 0.5)) for j in range(nv)] for i in range(nu)]
    back = [[bm.verts.new(grid_pts[i][j] - norms[i][j] * (thickness * 0.5)) for j in range(nv)] for i in range(nu)]

    for i in range(nu - 1):
        for j in range(nv - 1):
            u0, u1 = (i / (nu - 1)) * u_scale, ((i + 1) / (nu - 1)) * u_scale
            v0, v1 = (j / (nv - 1)) * v_scale, ((j + 1) / (nv - 1)) * v_scale
            ff = bm.faces.new((front[i][j], front[i + 1][j], front[i + 1][j + 1], front[i][j + 1]))
            ff.smooth = True
            for k, uv in enumerate(((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
                ff.loops[k][uv_layer].uv = uv
            fb = bm.faces.new((back[i][j], back[i][j + 1], back[i + 1][j + 1], back[i + 1][j]))
            fb.smooth = True
            for k, uv in enumerate(((u0, v0), (u0, v1), (u1, v1), (u1, v0))):
                fb.loops[k][uv_layer].uv = uv


def reskin_base_body(body: bpy.types.Object) -> None:
    """Split base humanoid body into uniform, plain hands-only skin, shin wraps & sandals,
    and tuck protruding neck/armor backing vertices on Cube.021 so they never pierce the collar."""
    mat_uniform = make_mat("Mat_TanzenUniform", (0.042, 0.046, 0.056, 1.0), rough=0.72)
    mat_skin = make_mat("Mat_TanzenSkin", (0.80, 0.66, 0.54, 1.0), rough=0.72, tex_path=None)
    mat_wraps = make_mat("Mat_TanzenLegWraps", (0.80, 0.76, 0.68, 1.0), rough=0.72)
    mat_sandals = make_mat("Mat_TanzenSandals", (0.58, 0.40, 0.20, 1.0), rough=0.75)

    body.data.materials.clear()
    body.data.materials.append(mat_uniform)  # slot 0
    body.data.materials.append(mat_skin)     # slot 1
    body.data.materials.append(mat_wraps)    # slot 2
    body.data.materials.append(mat_sandals)  # slot 3

    vg_names = {vg.index: vg.name for vg in body.vertex_groups}
    hand_bones = {"hand_L", "hand_R", "finger_L", "finger_R", "fingertip_L", "fingertip_R"}
    foot_bones = {"foot_L", "foot_R", "prop_foot_L", "prop_foot_R"}

    verts = body.data.vertices
    mw = body.matrix_world
    inv_mw = mw.inverted()
    v_slot = [0] * len(verts)
    for vi, v in enumerate(verts):
        top_b = ""
        top_w = -1.0
        for g in v.groups:
            if g.weight > top_w:
                top_w = g.weight
                top_b = vg_names.get(g.group, "")
        wpos = mw @ v.co
        if wpos.z > 1.42 and abs(wpos.x) < 0.25:
            tuck = min(1.0, (wpos.z - 1.42) / 0.28)
            wpos.z = min(wpos.z, 1.49)
            wpos.x *= (1.0 - tuck * 0.28)
            wpos.y = wpos.y * (1.0 - tuck * 0.55) + 0.03 * tuck
            v.co = inv_mw @ wpos
        elif wpos.z > 1.24 and 0.14 < abs(wpos.x) < 0.28:
            wpos.x *= 0.78
            wpos.y *= 0.78
            v.co = inv_mw @ wpos

        if top_b in hand_bones:
            v_slot[vi] = 1
        elif top_b in foot_bones or wpos.z < 0.08:
            v_slot[vi] = 3
        elif wpos.z < 0.42:
            v_slot[vi] = 2
        else:
            v_slot[vi] = 0

    for poly in body.data.polygons:
        counts = [0, 0, 0, 0]
        for vi in poly.vertices:
            counts[v_slot[vi]] += 1
        poly.material_index = counts.index(max(counts))
    body.data.update()


def build_tanzen_head_and_collar(arm: bpy.types.Object, inv_arm: Matrix) -> bpy.types.Object:
    """Sculpt seated anime head (`Tanzen_Head`), covered Demon-Slayer uniform neck (`Tanzen_Neck`),
    snug standing Tsume-eri collar (`Tanzen_Collar`), and sculpted Japanese Water-Breathing
    Kitsune mask (`Tanzen_Mask`) in TRUE REST armature space directly on the `head` bone pivot."""
    mat_head = make_mat("Mat_TanzenHeadSkin", (1.0, 1.0, 1.0, 1.0), rough=0.74, tex_path=FACE_TEX_PATH)
    mat_neck = make_mat("Mat_TanzenNeckWrap", (0.042, 0.046, 0.058, 1.0), rough=0.76)
    mat_collar = make_mat("Mat_TanzenCollar", (0.045, 0.050, 0.064, 1.0), rough=0.68)
    mat_collar_trim = make_mat("Mat_TanzenCollarTrim", (0.88, 0.89, 0.92, 1.0), rough=0.60)
    mat_brass = make_mat("Mat_TanzenBrassButton", (0.82, 0.64, 0.24, 1.0), rough=0.25, metal=0.88)
    mat_mask = make_mat("Mat_TanzenMask", (1.0, 1.0, 1.0, 1.0), rough=0.32, metal=0.06, tex_path=MASK_TEX_PATH)
    mat_mask_ear = make_mat("Mat_TanzenMaskEarInner", (0.72, 0.11, 0.12, 1.0), rough=0.38)
    mat_mask_cord = make_mat("Mat_TanzenMaskCord", (0.68, 0.12, 0.12, 1.0), rough=0.58)

    # Exact REST pivot right on `head` bone (0.000, 0.012, 1.698) — ZERO floating lollipop!
    cx, cy, cz = 0.000, 0.018, 1.720
    rx, ry, rz = 0.106, 0.114, 0.130
    bm_h = bmesh.new()
    bmesh.ops.create_icosphere(bm_h, subdivisions=4, radius=1.0)
    for v in bm_h.verts:
        nx, ny, nz = v.co.x, v.co.y, v.co.z
        jaw_taper = 1.0 if nz >= 0.0 else max(0.62, 1.0 + nz * 0.26)
        if ny < 0.0 and nz < -0.15:
            ny *= 0.90
        sx = nx * rx * jaw_taper
        sy = ny * ry
        sz = nz * rz
        v.co = inv_arm @ Vector((cx + sx, cy + sy, cz + sz))

    uv_layer = bm_h.loops.layers.uv.verify()
    for f in bm_h.faces:
        f.smooth = True
        for lp in f.loops:
            wp = arm.matrix_world @ lp.vert.co
            dx = (wp.x - cx) / rx
            dz = (wp.z - cz) / rz
            dy = (wp.y - cy) / ry
            if dy < 0.18:
                u = 0.5 + dx * 0.42
                v_bl = 0.5 + dz * 0.46
            else:
                u = 0.06 if dx < 0.0 else 0.94
                v_bl = 0.5 + dz * 0.35
            lp[uv_layer].uv = (max(0.02, min(0.98, u)), max(0.02, min(0.98, v_bl)))

    new_head = add_weighted_mesh("Tanzen_Head", arm, bm_h, mat_head, lambda _c: {"head": 1.0})

    # Sturdy covered Demon-Slayer uniform neck-wrap seated squarely under skull & INSIDE snug collar (zero skinny stick!)
    bm_n = bmesh.new()
    neck_pts = [
        inv_arm @ Vector((cx, 0.016, 1.44)),
        inv_arm @ Vector((cx, 0.020, 1.56)),
        inv_arm @ Vector((cx, 0.018, 1.67)),
    ]
    bm_add_tube(bm_n, neck_pts, [0.084, 0.078, 0.074], sides=16)
    for f in bm_n.faces:
        f.smooth = True
    add_weighted_mesh("Tanzen_Neck", arm, bm_n, mat_neck, lambda lc: (
        {"head": 0.85, "neck": 0.15} if (arm.matrix_world @ lc).z > 1.61
        else ({"head": 0.40, "neck": 0.45, "chest": 0.15} if (arm.matrix_world @ lc).z > 1.52 else {"neck": 0.45, "chest": 0.55})
    ))

    # Snug standing outer Demon-Slayer Tsume-eri collar + crisp inner white liner hugging neck (ZERO hollow bowl gap!)
    bm_c = bmesh.new()
    nu_c, nv_c = 24, 5
    for layer_idx, (r_top, r_bot, z0, z1, mat_idx) in enumerate(((0.088, 0.156, 1.44, 1.622, 0), (0.081, 0.086, 1.555, 1.630, 1))):
        c_grid: list[list[Vector]] = []
        for i in range(nu_c):
            ang = -math.pi * 0.46 + (i / (nu_c - 1)) * math.pi * 1.92
            col = []
            for j in range(nv_c):
                t = j / (nv_c - 1)
                rad_x = r_top + (1.0 - t) * (r_bot - r_top)
                rad_y = (r_top + (1.0 - t) * (r_bot - r_top)) * 0.90
                y_cen = cy
                pt = Vector((cx + math.cos(ang) * rad_x, y_cen + math.sin(ang) * rad_y, z0 + t * (z1 - z0)))
                col.append(inv_arm @ pt)
            c_grid.append(col)
        f_before = len(bm_c.faces)
        bm_add_ribbon_sheet(bm_c, c_grid, thickness=0.012 if layer_idx == 0 else 0.005)
        bm_c.faces.ensure_lookup_table()
        for fi in range(f_before, len(bm_c.faces)):
            bm_c.faces[fi].material_index = mat_idx

    # Brass clasp button at front throat
    bm_b = bmesh.new()
    bmesh.ops.create_icosphere(bm_b, subdivisions=2, radius=0.014)
    for v in bm_b.verts:
        v.co = inv_arm @ (v.co + Vector((cx, -0.074, 1.555)))
    for f in bm_b.faces:
        f.material_index = 2
        f.smooth = True
    bm_tmp = bpy.data.meshes.new("_tmp_btn")
    bm_b.to_mesh(bm_tmp)
    bm_b.free()
    bm_c.from_mesh(bm_tmp)
    bpy.data.meshes.remove(bm_tmp)

    c_obj = add_weighted_mesh("Tanzen_Collar", arm, bm_c, mat_collar, lambda _c: {"chest": 0.65, "neck": 0.35})
    c_obj.data.materials.append(mat_collar_trim)
    c_obj.data.materials.append(mat_brass)

    # Sculpted 3D Angular Japanese Kitsune Fox Mask (`Tanzen_Mask`) — crisp non-egg fox silhouette with
    # broad temples, faceted cheekbones, projecting triangular fox muzzle, pointed V-chin & swept fox ears!
    bm_m = bmesh.new()
    m_nu, m_nv = 30, 26
    m_grid: list[list[Vector]] = []
    for i in range(m_nu):
        ut = i / (m_nu - 1)
        su = (ut - 0.5) * 2.0  # -1..+1 left to right
        au = abs(su)
        row = []
        for j in range(m_nv):
            vt = j / (m_nv - 1)  # 0=chin bottom, 1=forehead top
            # Non-egg Kitsune angular outline width profile:
            # Sharp pointed V-chin (0.20) -> sleek angular jaw -> wide cheekbones (1.06) -> crisp temples (0.94)
            if vt < 0.42:
                t_jaw = vt / 0.42
                width_p = 0.20 + 0.86 * (t_jaw ** 0.78)
            elif vt < 0.76:
                t_mid = (vt - 0.42) / 0.34
                width_p = 1.06 - 0.08 * t_mid
            else:
                t_top = (vt - 0.76) / 0.24
                width_p = 0.98 - 0.22 * (t_top ** 1.35)

            # Vertical edge slight fox-brow peak at temples, sharp V drop at center chin
            z_local = (vt - 0.50) * 0.268
            if vt < 0.25:
                z_local -= (1.0 - au) * (1.0 - vt / 0.25) * 0.018  # pointed fox chin tip!
            if vt > 0.78:
                z_local += (0.55 - abs(au - 0.52)) * (vt - 0.78) * 0.045  # subtle Kitsune brow arch

            lx = su * 0.122 * width_p

            # Depth profile: sculpted Japanese wooden Kitsune mask (NOT a balloon/egg sphere!)
            # Moderate wrap-back along outer edges + pronounced triangular fox muzzle ridge + cheekbone facets
            edge_wrap = (au ** 1.75) * 0.078
            brow_slope = max(0.0, vt - 0.68) * 0.060
            # Forward-projecting triangular fox snout peaking cleanly at nose (vt ~ 0.30, su = 0)
            snout_v = max(0.0, 1.0 - abs(vt - 0.29) / 0.30)
            snout_u = max(0.0, 1.0 - au / 0.62) ** 1.25
            fox_muzzle = snout_v * snout_u * 0.046
            # Crisp nasal bridge extending up between eyes
            bridge = max(0.0, 1.0 - au / 0.22) * max(0.0, 1.0 - abs(vt - 0.48) / 0.22) * 0.014
            # High angular cheekbones
            cheek = max(0.0, 1.0 - abs(au - 0.58) / 0.32) * max(0.0, 1.0 - abs(vt - 0.46) / 0.22) * 0.016
            # Subtle concave orbital sockets around eye cutouts
            eye_hollow = max(0.0, 1.0 - ((au - 0.44) / 0.24) ** 2 - ((vt - 0.56) / 0.14) ** 2) * 0.010

            ly = -0.118 + edge_wrap + brow_slope - fox_muzzle - bridge - cheek + eye_hollow
            row.append(inv_arm @ Vector((cx + lx, cy + ly, cz + z_local)))
        m_grid.append(row)

    bm_add_ribbon_sheet(bm_m, m_grid, thickness=0.011, u_scale=1.0, v_scale=1.0)
    m_uv = bm_m.loops.layers.uv.verify()
    bm_m.faces.ensure_lookup_table()
    # Map UVs directly from parametric grid (front/back sheet already carries exact 0..1 UVs from bm_add_ribbon_sheet!)
    for f in bm_m.faces:
        f.material_index = 0
        f.smooth = True

    # Twin crisp upright Kitsune fox ears rising cleanly from upper mask temples (with crimson inner facets)
    for sx in (-1.0, 1.0):
        eb = Vector((cx + sx * 0.072, cy - 0.056, cz + 0.112))
        etip = Vector((cx + sx * 0.104, cy - 0.026, cz + 0.248))
        e_in = eb + Vector((-sx * 0.030, -0.008, 0.004))
        e_out = eb + Vector((sx * 0.030, 0.014, -0.004))
        e_back = eb + Vector((0.0, 0.036, 0.004))
        e_front_in = eb + Vector((0.0, -0.018, 0.004))
        vi = bm_m.verts.new(inv_arm @ e_in)
        vo = bm_m.verts.new(inv_arm @ e_out)
        vb = bm_m.verts.new(inv_arm @ e_back)
        vf = bm_m.verts.new(inv_arm @ e_front_in)
        vt_e = bm_m.verts.new(inv_arm @ etip)
        for tri, midx in (((vi, vf, vt_e), 1), ((vf, vo, vt_e), 1), ((vo, vb, vt_e), 0), ((vb, vi, vt_e), 0)):
            fe = bm_m.faces.new(tri)
            fe.material_index = midx
            fe.smooth = False
            for lp in fe.loops:
                lp[m_uv].uv = (0.06 if sx < 0 else 0.94, 0.94)

    # Braided crimson silk tie cord wrapping cleanly from mask temples around back of skull
    f_cord0 = len(bm_m.faces)
    cord_arc = [
        inv_arm @ Vector((cx + math.cos(a) * 0.118, cy + math.sin(a) * 0.128, cz + 0.005))
        for a in [i / 14.0 * math.pi for i in range(15)]
    ]
    bm_add_tube(bm_m, cord_arc, [0.008] * len(cord_arc), sides=8)
    bm_m.faces.ensure_lookup_table()
    for fi in range(f_cord0, len(bm_m.faces)):
        bm_m.faces[fi].material_index = 2
        bm_m.faces[fi].smooth = True

    mask_obj = add_weighted_mesh("Tanzen_Mask", arm, bm_m, mat_mask, lambda _c: {"head": 1.0})
    mask_obj.data.materials.append(mat_mask_ear)
    mask_obj.data.materials.append(mat_mask_cord)
    return new_head


def build_tanzen_haori(arm: bpy.types.Object, inv_arm: Matrix) -> None:
    """Flowing open green-and-black checkered Haori coat & flared kimono sleeves."""
    mat_haori = make_mat("Mat_TanzenHaori", (1.0, 1.0, 1.0, 1.0), rough=0.68, tex_path=HAORI_TEX_PATH)
    bm = bmesh.new()

    # Coat body wrapping chest -> shoulders -> hips -> lower coat tails (open down center front!)
    # Angles run from front-right opening (angle 0.14 rad) around back to front-left opening (TAU - 0.14 rad)
    nu = 18
    nv = 10
    z_levels = [1.58, 1.48, 1.36, 1.24, 1.10, 0.96, 0.80, 0.64, 0.48, 0.34]
    rx_levels = [0.16, 0.25, 0.25, 0.23, 0.22, 0.24, 0.28, 0.32, 0.36, 0.40]
    ry_levels = [0.13, 0.16, 0.16, 0.15, 0.15, 0.17, 0.20, 0.23, 0.26, 0.29]
    yoff_levels = [0.01, 0.01, 0.01, 0.01, 0.02, 0.04, 0.07, 0.10, 0.13, 0.16]

    grid: list[list[Vector]] = []
    for i in range(nu):
        u_t = i / (nu - 1)
        # Front-left gap -> back -> front-right gap (facing is -Y in Blender)
        ang = -math.pi * 0.44 + u_t * (math.pi * 1.88)
        col: list[Vector] = []
        for j in range(nv):
            z = z_levels[j]
            rx = rx_levels[j]
            ry = ry_levels[j]
            # Blend angle cleanly around cylinder: -pi/2 is front (-Y), +pi/2 is back (+Y)
            x = math.cos(ang) * rx
            y = math.sin(ang) * ry + yoff_levels[j]
            # Slight wave hem flare along bottom edge
            flare = (1.0 - max(0.0, (z - 0.34) / 0.50)) * 0.028 * math.sin(u_t * math.pi * 5.0)
            col.append(inv_arm @ Vector((x, y + flare, z)))
        grid.append(col)
    # 1) Coat body (strictly weighted ONLY to torso/hip/cape/thigh — NEVER to arms/forearms so zero hip spikes!)
    bm_body = bmesh.new()
    bm_add_ribbon_sheet(bm_body, grid, thickness=0.018, u_scale=2.2, v_scale=1.6)

    def coat_body_weights(local_co: Vector) -> dict[str, float]:
        wp = arm.matrix_world @ local_co
        z = wp.z
        x = wp.x
        if z > 1.38:
            return {"chest": 0.85, "spine1": 0.15}
        if z > 1.14:
            return {"chest": 0.45, "spine1": 0.55}
        if z > 0.92:
            return {"hip": 0.55, "spine": 0.30, "cape1": 0.15}
        if z > 0.66:
            return {"hip": 0.35, "cape1": 0.35, "thigh_L" if x > 0.04 else ("thigh_R" if x < -0.04 else "cape2"): 0.30}
        return {"cape2": 0.55, "cape3": 0.25, "thigh_L" if x > 0.03 else ("thigh_R" if x < -0.03 else "hip"): 0.20}

    add_weighted_mesh("Tanzen_Haori", arm, bm_body, mat_haori, coat_body_weights)

    # 2) Separate tailored Haori sleeves weighted EXCLUSIVELY to shoulder/arm/forearm bones!
    bm_sleeves = bmesh.new()
    for side in (-1.0, 1.0):
        sh_pts = [
            Vector((side * 0.18, 0.02, 1.53)),
            Vector((side * 0.25, 0.02, 1.38)),
            Vector((side * 0.31, 0.01, 1.24)),
            Vector((side * 0.37, -0.04, 1.12)),
        ]
        sleeve_grid: list[list[Vector]] = []
        for i in range(13):
            ang = (i / 12.0) * math.tau
            col: list[Vector] = []
            for j, sp in enumerate(sh_pts):
                rad_w = 0.072 + j * 0.012
                droop = max(0.0, -math.sin(ang)) * (0.02 + j * 0.028)
                pt = sp + Vector((math.cos(ang) * rad_w * 0.85, math.sin(ang) * rad_w * 0.92, math.sin(ang) * rad_w * 0.65 - droop))
                col.append(inv_arm @ pt)
            sleeve_grid.append(col)
        bm_add_ribbon_sheet(bm_sleeves, sleeve_grid, thickness=0.012, u_scale=1.0, v_scale=0.8)

    def sleeve_weights(local_co: Vector) -> dict[str, float]:
        wp = arm.matrix_world @ local_co
        z = wp.z
        x = wp.x
        if x > 0.0:
            return {"arm_L": 0.45, "forearm_L": 0.55} if z < 1.34 else {"shoulder_L": 0.35, "arm_L": 0.65}
        return {"arm_R": 0.45, "forearm_R": 0.55} if z < 1.34 else {"shoulder_R": 0.35, "arm_R": 0.65}

    add_weighted_mesh("Tanzen_Haori_Sleeves", arm, bm_sleeves, mat_haori, sleeve_weights)


def build_tanzen_obi(arm: bpy.types.Object, inv_arm: Matrix) -> None:
    mat_obi = make_mat("Mat_TanzenObi", (0.68, 0.11, 0.09, 1.0), rough=0.52)
    mat_buckle = make_mat("Mat_TanzenBronzeTrim", (0.78, 0.58, 0.24, 1.0), rough=0.28, metal=0.86)
    bm = bmesh.new()
    nu, nv = 24, 4
    grid: list[list[Vector]] = []
    for i in range(nu):
        ang = (i / (nu - 1)) * math.tau
        col = []
        for j in range(nv):
            z = 0.96 + (j / (nv - 1)) * 0.13
            pt = Vector((math.cos(ang) * 0.205, math.sin(ang) * 0.145, z))
            col.append(inv_arm @ pt)
        grid.append(col)
    bm_add_ribbon_sheet(bm, grid, thickness=0.016)
    obi_obj = add_weighted_mesh("Tanzen_Obi", arm, bm, mat_obi, lambda _c: {"hip": 0.65, "spine": 0.35})
    obi_obj.data.materials.append(mat_buckle)


def attach_rigid_to_head(obj: bpy.types.Object, head_obj: bpy.types.Object, arm: bpy.types.Object) -> None:
    """Attach world-rest mesh identically to head_obj (prop-head bone) so it tracks the face 1:1 in all anims."""
    if head_obj is not None and head_obj.parent == arm and head_obj.parent_type == "BONE":
        inv_h = head_obj.matrix_world.inverted()
        for v in obj.data.vertices:
            v.co = inv_h @ v.co
        obj.data.update()
        obj.parent = head_obj.parent
        obj.parent_type = head_obj.parent_type
        obj.parent_bone = head_obj.parent_bone
        obj.matrix_parent_inverse = head_obj.matrix_parent_inverse.copy()
        obj.location = head_obj.location.copy()
        obj.rotation_euler = head_obj.rotation_euler.copy()
        obj.scale = head_obj.scale.copy()
    else:
        obj.parent = arm


def build_tanzen_hair_and_earrings(arm: bpy.types.Object, inv_arm: Matrix) -> None:
    # Matte burgundy-charcoal layered anime hair framing the Kitsune mask & fox ears without front clipping!
    mat_hair = make_mat("Mat_TanzenHair", (0.065, 0.025, 0.032, 1.0), rough=0.86, metal=0.0)
    cx, cy, cz = 0.000, 0.018, 1.720
    bm_h = bmesh.new()

    bm_dome = bmesh.new()
    bmesh.ops.create_icosphere(bm_dome, subdivisions=4, radius=1.0)
    for v in bm_dome.verts:
        if v.co.y < -0.10:
            v.co.y = -0.10
        wp = Vector((cx + v.co.x * 0.120, cy + 0.022 + v.co.y * 0.122, cz + 0.036 + v.co.z * 0.120))
        v.co = inv_arm @ wp
    for f in bm_dome.faces:
        f.smooth = True
    mesh_tmp = bpy.data.meshes.new("_tmp_dome")
    bm_dome.to_mesh(mesh_tmp)
    bm_dome.free()
    bm_h.from_mesh(mesh_tmp)
    bpy.data.meshes.remove(mesh_tmp)

    # Swept burgundy-black bangs parting around the Kitsune mask & ears + crown spikes
    bangs = [
        [Vector((0.085, cy - 0.015, cz + 0.120)), Vector((0.128, cy - 0.045, cz + 0.055)), Vector((0.122, cy - 0.042, cz - 0.048))],
        [Vector((-0.085,cy - 0.015, cz + 0.120)), Vector((-0.128,cy - 0.045, cz + 0.055)), Vector((-0.122,cy - 0.042, cz - 0.048))],
        [Vector((0.030, cy + 0.005, cz + 0.135)), Vector((0.110, cy - 0.010, cz + 0.110)), Vector((0.138, cy + 0.025, cz + 0.015))],
        [Vector((-0.030,cy + 0.005, cz + 0.135)), Vector((-0.110,cy - 0.010, cz + 0.110)), Vector((-0.138,cy + 0.025, cz + 0.015))],
        # Swept-back burgundy crown hair tufts clear of fox ears
        [Vector((0.025, cy + 0.030, cz + 0.140)), Vector((0.070, cy + 0.095, cz + 0.165)), Vector((0.098, cy + 0.155, cz + 0.095))],
        [Vector((-0.025,cy + 0.030, cz + 0.140)), Vector((-0.070,cy + 0.095, cz + 0.165)), Vector((-0.098,cy + 0.155, cz + 0.095))],
        [Vector((0.000, cy + 0.040, cz + 0.142)), Vector((0.012, cy + 0.100, cz + 0.180)), Vector((0.015, cy + 0.165, cz + 0.110))],
    ]
    for b_pts in bangs:
        bm_add_tube(bm_h, [inv_arm @ p for p in b_pts], [0.032, 0.026, 0.005], sides=9, flatten_x=0.80)

    pony_main = [
        Vector((cx, cy + 0.10, cz + 0.085)),
        Vector((cx, cy + 0.21, cz + 0.120)),
        Vector((cx + 0.01, cy + 0.32, cz + 0.060)),
        Vector((cx + 0.02, cy + 0.40, cz - 0.070)),
    ]
    bm_add_tube(bm_h, [inv_arm @ p for p in pony_main], [0.042, 0.056, 0.040, 0.007], sides=12, flatten_x=0.82)
    for side in (-1.0, 1.0):
        sub_pony = [
            Vector((cx + side * 0.028, cy + 0.11, cz + 0.065)),
            Vector((cx + side * 0.064, cy + 0.23, cz + 0.045)),
            Vector((cx + side * 0.088, cy + 0.32, cz - 0.085)),
        ]
        bm_add_tube(bm_h, [inv_arm @ p for p in sub_pony], [0.028, 0.022, 0.006], sides=10)

    for f in bm_h.faces:
        f.smooth = True
    add_weighted_mesh("Tanzen_Hair", arm, bm_h, mat_hair, lambda _c: {"head": 1.0})

    mat_cord = make_mat("Mat_TanzenHairCord", (0.68, 0.12, 0.12, 1.0), rough=0.58)
    bm_c = bmesh.new()
    cord_pts = [inv_arm @ Vector((cx + math.cos(i * math.tau / 12.0) * 0.046, cy + 0.11 + math.sin(i * math.tau / 12.0) * 0.012, cz + 0.085 + math.sin(i * math.tau / 12.0) * 0.046)) for i in range(13)]
    bm_add_tube(bm_c, cord_pts, [0.013] * len(cord_pts), sides=8)
    for f in bm_c.faces:
        f.smooth = True
    add_weighted_mesh("Tanzen_HairCord", arm, bm_c, mat_cord, lambda _c: {"head": 1.0})


def build_tanzen_katana_and_water_ribbon(arm: bpy.types.Object) -> None:
    """Attach twin Nichirin Demon-Slayer Katanas (with dedicated Mat_TanzenBladeSteel slot for Blood of Mujin!)
    + Water-Breathing Wave Ribbons onto prop-weapon_R & prop-weapon_L, plus Obsidian Saya onto prop-sheath_L."""
    mat_blade_blk = make_mat("Mat_NichirinObsidian", (0.045, 0.048, 0.058, 1.0), rough=0.22, metal=0.90)
    mat_blade_steel = make_mat("Mat_TanzenBladeSteel", (0.78, 0.82, 0.88, 1.0), rough=0.14, metal=0.95)
    mat_tsuba = make_mat("Mat_NichirinTsuba", (0.78, 0.58, 0.24, 1.0), rough=0.28, metal=0.88)
    mat_hilt = make_mat("Mat_NichirinHilt", (0.56, 0.08, 0.08, 1.0), rough=0.58)
    mat_water = make_mat("Mat_TanzenWaterRibbon", (0.12, 0.68, 0.88, 1.0), rough=0.18, emission=(0.25, 0.80, 1.0), em_strength=1.4)

    def _create_katana_on_bone(obj_name: str, bone_name: str, length_scale: float = 1.0) -> None:
        bm = bmesh.new()
        bm_add_tube(bm, [Vector((0.0, 0.0, -0.36 * length_scale)), Vector((0.0, 0.0, 0.06))], [0.036, 0.038], sides=8, flatten_x=0.72)
        for f in bm.faces:
            f.material_index = 3  # hilt slot

        bm_t = bmesh.new()
        bmesh.ops.create_cone(bm_t, cap_ends=True, cap_tris=False, segments=16, radius1=0.058, radius2=0.058, depth=0.016)
        for v in bm_t.verts:
            v.co.z += 0.08
        for f in bm_t.faces:
            f.material_index = 2
        tm = bpy.data.meshes.new("_tmp_tsuba_" + obj_name)
        bm_t.to_mesh(tm)
        bm_t.free()
        bm.from_mesh(tm)
        bpy.data.meshes.remove(tm)

        blade_n = 16
        spine_rings = []
        for i in range(blade_n):
            t = i / (blade_n - 1)
            z = 0.10 + t * 1.88 * length_scale
            sori = (t * t) * 0.13 * length_scale
            taper = 1.0 - max(0.0, (t - 0.82) / 0.18) * 0.82
            w_thick = 0.022 * taper
            b_back = Vector((0.0, 0.036 * taper + sori, z))
            b_mid_l = Vector((-w_thick, 0.008 + sori, z))
            b_mid_r = Vector((w_thick, 0.008 + sori, z))
            b_edge = Vector((0.0, -0.065 * taper + sori, z))
            ring = [bm.verts.new(b_back), bm.verts.new(b_mid_l), bm.verts.new(b_edge), bm.verts.new(b_mid_r)]
            spine_rings.append(ring)

        for i in range(blade_n - 1):
            r0, r1 = spine_rings[i], spine_rings[i + 1]
            for s in range(4):
                sn = (s + 1) % 4
                f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                f.smooth = False
                # Edge bevels use Mat_TanzenBladeSteel (slot 1) so Blood of Mujin turns ONLY blades crimson!
                f.material_index = 1 if (s == 1 or s == 2) else 0

        f_tip = bm.faces.new(spine_rings[-1])
        f_tip.material_index = 1

        wmesh = bpy.data.meshes.new(obj_name)
        bm.normal_update()
        bm.to_mesh(wmesh)
        bm.free()

        katana = bpy.data.objects.new(obj_name, wmesh)
        bpy.context.scene.collection.objects.link(katana)
        katana.data.materials.append(mat_blade_blk)
        katana.data.materials.append(mat_blade_steel)
        katana.data.materials.append(mat_tsuba)
        katana.data.materials.append(mat_hilt)
        katana.parent = arm
        katana.parent_type = "BONE"
        katana.parent_bone = bone_name
        katana.matrix_parent_inverse = Matrix.Identity(4)
        katana.location = (0.0, 0.1416, 0.0)
        katana.rotation_euler = (0.0, 0.0, 0.0)
        katana.scale = (1.0, 1.0, 1.0)

    _create_katana_on_bone("Tanzen_Katana", "prop-weapon_R", 1.04)

    # 4) Sleek curling Hokusai Water-Breathing Wave Crest Ribbon tightly hugging the single Katana (`Tanzen_Water_Ribbon`)
    bm_w = bmesh.new()
    rib_u = 28
    rib_v = 5
    rib_grid: list[list[Vector]] = []
    for i in range(rib_u):
        t = i / (rib_u - 1)
        z = 0.22 + t * 1.84
        sori = (t * t) * 0.135
        spiral_a = t * 5.8
        env = math.sin(min(1.0, t * 1.10) * math.pi)
        r_orbit = 0.045 + 0.055 * env
        center = Vector((math.cos(spiral_a) * r_orbit, math.sin(spiral_a) * r_orbit + sori, z))
        out_dir = Vector((math.cos(spiral_a) * 0.90, math.sin(spiral_a) * 0.90, 0.28)).normalized()
        row_pts = []
        width = (0.065 + 0.085 * math.sin(t * math.pi)) * (1.0 - max(0.0, t - 0.84) * 4.5)
        for j in range(rib_v):
            vt = j / (rib_v - 1)
            curl_wave = math.sin(vt * math.pi * 1.35 + t * 8.5) * 0.024
            row_pts.append(center + out_dir * (vt * width) + Vector((0.0, 0.0, curl_wave)))
        rib_grid.append(row_pts)
    bm_add_ribbon_sheet(bm_w, rib_grid, thickness=0.008, u_scale=1.0, v_scale=1.0)

    rmesh = bpy.data.meshes.new("Tanzen_Water_Ribbon")
    bm_w.normal_update()
    bm_w.to_mesh(rmesh)
    bm_w.free()
    w_obj = bpy.data.objects.new("Tanzen_Water_Ribbon", rmesh)
    bpy.context.scene.collection.objects.link(w_obj)
    w_obj.data.materials.append(mat_water)
    w_obj.parent = arm
    w_obj.parent_type = "BONE"
    w_obj.parent_bone = "prop-weapon_R"
    w_obj.location = (0.0, 0.1416, 0.0)

    # 5) Lacquered Saya scabbard on prop-sheath_L
    mat_saya = make_mat("Mat_TanzenScabbard", (0.04, 0.05, 0.07, 1.0), rough=0.28, metal=0.25)
    bm_s = bmesh.new()
    bm_add_tube(bm_s, [Vector((0.0, 0.0, -0.35)), Vector((0.0, 0.04, 0.95)), Vector((0.0, 0.10, 1.75))], [0.055, 0.052, 0.042], sides=8, flatten_x=0.68)
    smesh = bpy.data.meshes.new("Tanzen_Scabbard")
    bm_s.normal_update()
    bm_s.to_mesh(smesh)
    bm_s.free()
    saya = bpy.data.objects.new("Tanzen_Scabbard", smesh)
    bpy.context.scene.collection.objects.link(saya)
    saya.data.materials.append(mat_saya)
    saya.parent = arm
    saya.parent_type = "BONE"
    saya.parent_bone = "prop-sheath_L"
    saya.location = (0.0, 0.08, 0.0)


def build_tanzen_demon_blood_meshes(arm: bpy.types.Object, inv_arm: Matrix) -> None:
    """Hidden Ultimate 'Кровь Муджина' transformation meshes:
    1) `Tanzen_Demon_Growths`: jagged crimson-obsidian brow horn, spine crest spikes, forearm/shoulder spikes
    2) `Tanzen_Face_Markings`: glowing scarlet demon veins & markings on forehead and cheeks"""
    mat_growth = make_mat("Mat_TanzenDemonGrowth", (0.36, 0.03, 0.05, 1.0), rough=0.35, emission=(0.88, 0.08, 0.10), em_strength=1.6)
    cx, cy = 0.000, 0.018
    bm_g = bmesh.new()

    # Right curved Oni brow horn erupting over the mask
    h0 = inv_arm @ Vector((cx - 0.052, cy - 0.085, 1.80))
    h1 = inv_arm @ Vector((cx - 0.095, cy - 0.135, 1.90))
    h2 = inv_arm @ Vector((cx - 0.115, cy - 0.155, 2.02))
    h3 = inv_arm @ Vector((cx - 0.095, cy - 0.125, 2.12))
    bm_add_tube(bm_g, [h0, h1, h2, h3], [0.038, 0.028, 0.016, 0.004], sides=7)

    # Secondary smaller left horn & jagged cheek ridge
    bm_add_tube(bm_g, [inv_arm @ Vector((cx + 0.058, cy - 0.085, 1.79)), inv_arm @ Vector((cx + 0.098, cy - 0.125, 1.88)), inv_arm @ Vector((cx + 0.108, cy - 0.125, 1.95))], [0.026, 0.016, 0.004], sides=6)

    # Dorsal spinal demonic bone ridges erupting through the haori back (+Y is back)
    for si in range(5):
        z_b = 1.56 - si * 0.11
        p0 = inv_arm @ Vector((0.0, 0.14, z_b))
        p1 = inv_arm @ Vector((0.0, 0.25 + (4 - si) * 0.015, z_b + 0.04))
        p2 = inv_arm @ Vector((0.0, 0.34 + (4 - si) * 0.02, z_b + 0.09))
        bm_add_tube(bm_g, [p0, p1, p2], [0.040, 0.024, 0.004], sides=6, flatten_x=0.55)

    # Jagged crimson demon growths on both shoulders & forearms
    for side in (-1.0, 1.0):
        for k in range(2):
            s0 = inv_arm @ Vector((side * (0.24 + k * 0.05), 0.02, 1.54 - k * 0.10))
            s1 = inv_arm @ Vector((side * (0.34 + k * 0.06), 0.06, 1.62 - k * 0.08))
            s2 = inv_arm @ Vector((side * (0.41 + k * 0.05), 0.11, 1.71 - k * 0.06))
            bm_add_tube(bm_g, [s0, s1, s2], [0.034, 0.020, 0.004], sides=6)

    def growth_weights(local_co: Vector) -> dict[str, float]:
        wp = arm.matrix_world @ local_co
        if wp.z > 1.68:
            return {"head": 1.0}
        if abs(wp.x) > 0.20:
            return {"shoulder_L": 0.4, "arm_L": 0.6} if wp.x > 0.0 else {"shoulder_R": 0.4, "arm_R": 0.6}
        return {"chest": 0.7, "spine1": 0.3}

    add_weighted_mesh("Tanzen_Demon_Growths", arm, bm_g, mat_growth, growth_weights)

    # Glowing bright-crimson demon blood markings outside the Kitsune mask on forehead & cheeks
    mat_marks = make_mat("Mat_TanzenBloodMarks", (0.98, 0.06, 0.12, 1.0), rough=0.25, emission=(1.0, 0.14, 0.18), em_strength=3.2)
    bm_m = bmesh.new()
    mark_chains = [
        [Vector((cx - 0.02, cy - 0.125, 1.76)), Vector((cx - 0.045, cy - 0.132, 1.80)), Vector((cx - 0.068, cy - 0.128, 1.83))],
        [Vector((cx - 0.035, cy - 0.128, 1.77)), Vector((cx - 0.015, cy - 0.134, 1.81)), Vector((cx + 0.005, cy - 0.130, 1.84))],
        [Vector((cx - 0.055, cy - 0.125, 1.67)), Vector((cx - 0.088, cy - 0.115, 1.69)), Vector((cx - 0.105, cy - 0.095, 1.72))],
        [Vector((cx + 0.055, cy - 0.125, 1.67)), Vector((cx + 0.088, cy - 0.115, 1.69)), Vector((cx + 0.105, cy - 0.095, 1.72))],
    ]
    for chain in mark_chains:
        bm_add_tube(bm_m, [inv_arm @ p for p in chain], [0.009, 0.007, 0.003], sides=5)

    add_weighted_mesh("Tanzen_Face_Markings", arm, bm_m, mat_marks, lambda _c: {"head": 1.0})


def export_clean_glb(arm: bpy.types.Object) -> None:
    OUT_GLB.parent.mkdir(parents=True, exist_ok=True)
    for col in (bpy.data.materials, bpy.data.images, bpy.data.meshes):
        for item in list(col):
            if item.users == 0:
                col.remove(item)

    if arm and arm.animation_data:
        arm.animation_data.action = None
        for tr in arm.animation_data.nla_tracks:
            tr.mute = False
            for st in tr.strips:
                st.mute = False
        for pb in arm.pose.bones:
            pb.location = (0.0, 0.0, 0.0)
            pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
            pb.rotation_euler = (0.0, 0.0, 0.0)
            pb.scale = (1.0, 1.0, 1.0)

    if bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="SELECT")

    tmp = OUT_GLB.with_name(f".{OUT_GLB.stem}.tmp.glb")
    if tmp.exists():
        tmp.unlink()

    bpy.ops.export_scene.gltf(
        filepath=str(tmp),
        export_format="GLB",
        use_selection=False,
        export_yup=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_nla_strips_merged_animation_name="",
        export_skins=True,
        export_def_bones=False,
        export_rest_position_armature=True,
    )
    os.replace(tmp, OUT_GLB)
    print(f"[Tanzen GLB] Exported -> {OUT_GLB} ({OUT_GLB.stat().st_size / 1024.0:.1f} KB)", flush=True)


def main() -> None:
    t0 = time.perf_counter()
    arm, meshes, _ = import_reference_glb(SRC_SAMURAI_GLB)
    assert arm is not None, "Biped_hip armature not found in unit_samurai.glb"

    # Put armature into TRUE REST POSE before building any weighted/head geometry!
    if arm.animation_data:
        arm.animation_data.action = None
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True
    for pb in arm.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()

    generate_tanzen_textures()

    # Remove Samurai kabuto, maedate horns, O-Yoroi armor & old creased Cube.020 head
    drop_names = {"Samurai_OYoroiArmor", "Cylinder.010", "Samurai_Maedate", "curved_dao", "Cube.008", "Cube.020"}
    for obj in list(bpy.data.objects):
        if obj.name in drop_names or obj.name == "Icosphere":
            bpy.data.objects.remove(obj, do_unlink=True)

    body = bpy.data.objects.get("Cube.021")
    assert body is not None, "Base humanoid body Cube.021 not found"
    body.name = "Tanzen_Body"
    reskin_base_body(body)

    inv_arm = arm.matrix_world.inverted()
    build_tanzen_head_and_collar(arm, inv_arm)
    build_tanzen_haori(arm, inv_arm)
    build_tanzen_obi(arm, inv_arm)
    build_tanzen_hair_and_earrings(arm, inv_arm)
    build_tanzen_katana_and_water_ribbon(arm)
    build_tanzen_demon_blood_meshes(arm, inv_arm)

    # Rename actions cleanly -> NLA tracks so Godot preserves exact animation names
    for a in bpy.data.actions:
        print(f"  [Action preserved] {a.name}", flush=True)

    export_clean_glb(arm)
    print(f"[Tanzen] Completed in {time.perf_counter() - t0:.2f}s!", flush=True)


if __name__ == "__main__":
    main()
