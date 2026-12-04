"""
Sculpts 5th Altar Hero: Юкихимэ (Hero Yukihime — Frost Empress Onna-Bugeisha)
in Blender 5.3 onto the `unit_samurai.glb` `Biped_hip` armature & animations
(Idle, Walk, Run, Attack, Attack2, Death), and exports:
  assets/raw_glb/heroes/unit_hero_yukihime.glb

Features:
- Ivory-white & midnight-indigo winter furisode haori with snowflake/ice brocade texture
- Silver-lacquered Onna-Bugeisha cuirass, slender waist obi sash & frosted pauldrons
- Long flowing raven-black hair crowned with a silver crescent-moon kanzashi ornament
- Crystalline Frost Naginata (`Yukihime_Naginata` + `Yukihime_Frost_Ribbon` for `yukihime_frost_blade.gdshader`)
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
from mathutils import Matrix, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from common_aaa import import_reference_glb  # noqa: E402

PROJ_ROOT = Path(__file__).resolve().parents[2]
SRC_SAMURAI_GLB = PROJ_ROOT / "assets" / "raw_glb" / "units" / "unit_samurai.glb"
HERO_RAW_DIR = PROJ_ROOT / "assets" / "raw_glb" / "heroes"
OUT_GLB = HERO_RAW_DIR / "unit_hero_yukihime.glb"
ROBE_TEX_PATH = HERO_RAW_DIR / "unit_hero_yukihime_robe.png"
FACE_TEX_PATH = HERO_RAW_DIR / "unit_hero_yukihime_face.png"
MASK_TEX_PATH = HERO_RAW_DIR / "unit_hero_yukihime_mask.png"


def generate_yukihime_textures() -> None:
    HERO_RAW_DIR.mkdir(parents=True, exist_ok=True)

    # 1. 1024x1024 Ivory-to-Indigo Winter Furisode Silk with Frost Petals
    sz = 1024
    y_idx, x_idx = np.mgrid[0:sz, 0:sz]
    u = x_idx / float(sz)
    v = y_idx / float(sz)

    grad = np.clip((1.0 - v) * 1.15, 0.0, 1.0)
    tex = np.zeros((sz, sz, 4), dtype=np.float32)
    # Top ivory white (#F2F6FC) blending down to deep winter indigo (#162A56)
    tex[:, :, 0] = 0.94 * (1.0 - grad) + 0.085 * grad
    tex[:, :, 1] = 0.96 * (1.0 - grad) + 0.165 * grad
    tex[:, :, 2] = 0.99 * (1.0 - grad) + 0.340 * grad

    # Delicate crystalline snow-frost sparkle specks (subtle fine embroidery, NOT big polka dots!)
    stars = (((np.sin(u * 110.0) * np.cos(v * 110.0)) > 0.965) | ((np.sin((u + v) * 85.0) * np.cos((u - v) * 85.0)) > 0.975)).astype(np.float32) * 0.28
    tex[:, :, 0] = np.clip(tex[:, :, 0] + stars * 0.55, 0.02, 0.97)
    tex[:, :, 1] = np.clip(tex[:, :, 1] + stars * 0.85, 0.02, 0.98)
    tex[:, :, 2] = np.clip(tex[:, :, 2] + stars * 0.98, 0.02, 0.99)
    tex[:, :, 3] = 1.0

    img = bpy.data.images.new("unit_hero_yukihime_robe", width=sz, height=sz, alpha=True)
    img.pixels.foreach_set(tex.ravel())
    img.filepath_raw = str(ROBE_TEX_PATH)
    img.file_format = "PNG"
    img.save()

    # 2. 1024x1024 Graceful Pale Porcelain Anime Female Face Texture (1:1 onto sculpted Yukihime_Head)
    fsz = 1024
    fy, fx = np.mgrid[0:fsz, 0:fsz]
    u = fx / float(fsz)
    v_bl = fy / float(fsz)
    v_top = 1.0 - v_bl

    ftex = np.zeros((fsz, fsz, 4), dtype=np.float32)
    shade_y = np.clip((v_top - 0.50) * 0.14, -0.03, 0.04)
    shade_x = np.abs(u - 0.50) * 0.10
    ftex[:, :, 0] = np.clip(0.86 - shade_y * 0.35 - shade_x * 0.25, 0.68, 0.88)
    ftex[:, :, 1] = np.clip(0.79 - shade_y * 0.40 - shade_x * 0.28, 0.60, 0.81)
    ftex[:, :, 2] = np.clip(0.78 - shade_y * 0.35 - shade_x * 0.25, 0.58, 0.80)

    # Soft blossom rose cheeks
    for cu in (0.355, 0.645):
        ch_d = ((u - cu) / 0.070) ** 2 + ((v_top - 0.56) / 0.052) ** 2
        ch = np.clip(1.0 - ch_d, 0.0, 1.0) * 0.16
        ftex[:, :, 0] = np.clip(ftex[:, :, 0] + ch * 0.18, 0.02, 0.90)
        ftex[:, :, 1] = np.clip(ftex[:, :, 1] - ch * 0.16, 0.02, 0.90)
        ftex[:, :, 2] = np.clip(ftex[:, :, 2] - ch * 0.08, 0.02, 0.90)

    # Graceful Icy-Blue Anime Eyes + Delicate Lashes + Slanted Feminine Brows (wide expressive spacing 0.342 / 0.658)
    for side_s, eu in ((-1.0, 0.342), (1.0, 0.658)):
        ex = (u - eu) / 0.074
        ey = (v_top - (0.470 + 0.006 * side_s * ((u - eu) / 0.074))) / 0.042
        sclera = np.clip(1.0 - (ex * ex + ey * ey) ** 2.2, 0.0, 1.0)
        ftex[:, :, 0] = ftex[:, :, 0] * (1.0 - sclera) + 0.95 * sclera
        ftex[:, :, 1] = ftex[:, :, 1] * (1.0 - sclera) + 0.96 * sclera
        ftex[:, :, 2] = ftex[:, :, 2] * (1.0 - sclera) + 0.98 * sclera

        ir_d = ((u - eu) / 0.039) ** 2 + ((v_top - 0.470) / 0.038) ** 2
        iris = np.clip((1.0 - ir_d) * 3.5, 0.0, 1.0)
        ir_ring = np.clip(ir_d * 1.35, 0.0, 1.0)
        ftex[:, :, 0] = ftex[:, :, 0] * (1.0 - iris) + (0.28 - ir_ring * 0.18) * iris
        ftex[:, :, 1] = ftex[:, :, 1] * (1.0 - iris) + (0.74 - ir_ring * 0.44) * iris
        ftex[:, :, 2] = ftex[:, :, 2] * (1.0 - iris) + (0.95 - ir_ring * 0.40) * iris

        pu_d = ((u - eu) / 0.015) ** 2 + ((v_top - 0.470) / 0.017) ** 2
        pupil = np.clip((1.0 - pu_d) * 4.5, 0.0, 1.0)[:, :, None]
        ftex[:, :, :3] = ftex[:, :, :3] * (1.0 - pupil) + 0.04 * pupil

        sp1 = np.clip((1.0 - (((u - (eu - 0.015)) / 0.013) ** 2 + ((v_top - 0.452) / 0.012) ** 2)) * 4.0, 0.0, 1.0)
        sp2 = np.clip((1.0 - (((u - (eu + 0.014)) / 0.007) ** 2 + ((v_top - 0.486) / 0.007) ** 2)) * 4.0, 0.0, 1.0) * 0.82
        sp = np.maximum(sp1, sp2)[:, :, None]
        ftex[:, :, :3] = np.clip(ftex[:, :, :3] * (1.0 - sp) + 0.99 * sp, 0.02, 0.99)

        lash_curve = 0.436 + 0.016 * (((u - eu) / 0.076) ** 2)
        lash = ((np.abs(u - eu) < 0.080) & (v_top > lash_curve - 0.011) & (v_top < lash_curve + 0.009)).astype(np.float32)
        ftex[:, :, 0] = ftex[:, :, 0] * (1.0 - lash) + 0.06 * lash
        ftex[:, :, 1] = ftex[:, :, 1] * (1.0 - lash) + 0.07 * lash
        ftex[:, :, 2] = ftex[:, :, 2] * (1.0 - lash) + 0.12 * lash

        brow_curve = 0.395 + 0.010 * (((u - eu) / 0.068) ** 2)
        brow = np.clip(1.0 - (np.abs(u - eu) / 0.065) ** 6, 0.0, 1.0) * np.clip(1.0 - np.abs(v_top - brow_curve) / 0.007, 0.0, 1.0)
        ftex[:, :, 0] = ftex[:, :, 0] * (1.0 - brow) + 0.09 * brow
        ftex[:, :, 1] = ftex[:, :, 1] * (1.0 - brow) + 0.11 * brow
        ftex[:, :, 2] = ftex[:, :, 2] * (1.0 - brow) + 0.18 * brow

    # Soft Crimson-Plum Lips & Delicate Nose Shadow
    nose_s = (np.clip((1.0 - ((u - 0.504) / 0.013) ** 2 - ((v_top - 0.585) / 0.024) ** 2), 0.0, 1.0) * 0.18)[:, :, None]
    ftex[:, :, :3] = ftex[:, :, :3] * (1.0 - nose_s * 0.4)
    lip_d = ((u - 0.50) / 0.052) ** 2 + ((v_top - 0.678) / 0.018) ** 2
    lip = np.clip((1.0 - lip_d) * 2.4, 0.0, 1.0) * 0.78
    ftex[:, :, 0] = ftex[:, :, 0] * (1.0 - lip) + 0.78 * lip
    ftex[:, :, 1] = ftex[:, :, 1] * (1.0 - lip) + 0.25 * lip
    ftex[:, :, 2] = ftex[:, :, 2] * (1.0 - lip) + 0.33 * lip
    ftex[:, :, 3] = 1.0

    fimg = bpy.data.images.new("unit_hero_yukihime_face", width=fsz, height=fsz, alpha=True)
    fimg.pixels.foreach_set(ftex.ravel())
    fimg.filepath_raw = str(FACE_TEX_PATH)
    fimg.file_format = "PNG"
    fimg.save()

    # 3. 1024x1024 Ceremonial Frost Empress Porcelain Mask (`unit_hero_yukihime_mask.png`)
    mtex = np.zeros((fsz, fsz, 4), dtype=np.float32)
    m_sy = np.clip((v_top - 0.45) * 0.12, -0.03, 0.04)
    m_sx = np.abs(u - 0.50) * 0.15
    mtex[:, :, 0] = np.clip(0.95 - m_sy * 0.30 - m_sx * 0.35, 0.76, 0.96)
    mtex[:, :, 1] = np.clip(0.96 - m_sy * 0.25 - m_sx * 0.28, 0.80, 0.97)
    mtex[:, :, 2] = np.clip(0.99 - m_sy * 0.18 - m_sx * 0.20, 0.84, 0.99)

    # Intricate 6-point Snowflake / Frost-Lotus crest centered on forehead (u=0.50, v_top=0.265)
    du_f = u - 0.50
    dv_f = v_top - 0.265
    rad_f = np.sqrt(du_f * du_f + dv_f * dv_f)
    ang_f = np.arctan2(dv_f, du_f)
    arm_f = np.abs(np.cos(ang_f * 3.0)) ** 6
    snow_spoke = np.clip(1.0 - rad_f / 0.105, 0.0, 1.0) * np.clip(arm_f * 2.2 - 0.4, 0.0, 1.0)
    snow_core = np.clip((1.0 - rad_f / 0.030) * 3.5, 0.0, 1.0)
    snow_ring = np.clip(1.0 - np.abs(rad_f - 0.062) / 0.008, 0.0, 1.0) * 0.85
    sf_m = np.clip(np.maximum(snow_spoke, np.maximum(snow_core, snow_ring)), 0.0, 1.0)
    mtex[:, :, 0] = mtex[:, :, 0] * (1.0 - sf_m) + 0.16 * sf_m
    mtex[:, :, 1] = mtex[:, :, 1] * (1.0 - sf_m) + 0.68 * sf_m
    mtex[:, :, 2] = mtex[:, :, 2] * (1.0 - sf_m) + 0.96 * sf_m

    # Crisp dark-indigo winged eyeliner sweep + golden-frost inner rim + glowing cyan eyes
    for side_s, eu in ((-1.0, 0.345), (1.0, 0.655)):
        b_x = (u - (eu + side_s * 0.02)) * side_s
        brow_c = 0.396 - 0.018 * (b_x / 0.10) + 0.014 * ((b_x / 0.10) ** 2)
        b_m = np.clip(1.0 - (np.abs(u - (eu + side_s * 0.015)) / 0.092) ** 4, 0.0, 1.0) * np.clip(1.0 - np.abs(v_top - brow_c) / 0.009, 0.0, 1.0)
        ck_u = u - (0.50 + side_s * 0.22)
        ck_v = v_top - (0.560 - 0.040 * np.sin((ck_u * side_s + 0.07) * 16.0))
        ck_m = np.clip(1.0 - (np.abs(ck_u) / 0.108) ** 4, 0.0, 1.0) * np.clip(1.0 - np.abs(ck_v) / 0.014, 0.0, 1.0)
        wk_v = v_top - (0.625 - 0.018 * (ck_u * side_s / 0.09))
        wk_m = np.clip(1.0 - (np.abs(ck_u - side_s * 0.02) / 0.078) ** 4, 0.0, 1.0) * np.clip(1.0 - np.abs(wk_v) / 0.010, 0.0, 1.0)

        indigo_m = np.clip(np.maximum(b_m, ck_m), 0.0, 1.0)
        cyan_m = np.clip(wk_m * 0.94, 0.0, 1.0)
        mtex[:, :, 0] = mtex[:, :, 0] * (1.0 - indigo_m) + 0.09 * indigo_m
        mtex[:, :, 1] = mtex[:, :, 1] * (1.0 - indigo_m) + 0.22 * indigo_m
        mtex[:, :, 2] = mtex[:, :, 2] * (1.0 - indigo_m) + 0.56 * indigo_m
        mtex[:, :, 0] = mtex[:, :, 0] * (1.0 - cyan_m) + 0.26 * cyan_m
        mtex[:, :, 1] = mtex[:, :, 1] * (1.0 - cyan_m) + 0.80 * cyan_m
        mtex[:, :, 2] = mtex[:, :, 2] * (1.0 - cyan_m) + 0.98 * cyan_m

        # Up-swept graceful Kitsune/Empress winged eye cutouts with pale silver-blue liner & glowing cyan irises
        ex = (u - eu) / 0.082
        ey = (v_top - (0.474 - 0.020 * side_s * ((u - eu) / 0.082))) / 0.030
        eye_rim = np.clip((1.0 - (ex * ex + ey * ey) ** 1.8) * 3.8, 0.0, 1.0)
        mtex[:, :, 0] = mtex[:, :, 0] * (1.0 - eye_rim) + 0.05 * eye_rim
        mtex[:, :, 1] = mtex[:, :, 1] * (1.0 - eye_rim) + 0.07 * eye_rim
        mtex[:, :, 2] = mtex[:, :, 2] * (1.0 - eye_rim) + 0.14 * eye_rim

        gx = (u - eu) / 0.036
        gy = (v_top - 0.474) / 0.020
        glow = np.clip((1.0 - (gx * gx + gy * gy) * 1.35) * 3.2, 0.0, 1.0)
        mtex[:, :, 0] = mtex[:, :, 0] * (1.0 - glow) + 0.36 * glow
        mtex[:, :, 1] = mtex[:, :, 1] * (1.0 - glow) + 0.90 * glow
        mtex[:, :, 2] = mtex[:, :, 2] * (1.0 - glow) + 0.99 * glow

    ns = (np.clip((1.0 - ((u - 0.503) / 0.014) ** 2 - ((v_top - 0.580) / 0.034) ** 2), 0.0, 1.0) * 0.18)[:, :, None]
    mtex[:, :, :3] = mtex[:, :, :3] * (1.0 - ns * 0.45)
    lip_d = ((u - 0.50) / 0.050) ** 2 + ((v_top - 0.688) / 0.015) ** 2
    lip_m = np.clip((1.0 - lip_d) * 2.6, 0.0, 1.0) * 0.85
    mtex[:, :, 0] = mtex[:, :, 0] * (1.0 - lip_m) + 0.74 * lip_m
    mtex[:, :, 1] = mtex[:, :, 1] * (1.0 - lip_m) + 0.22 * lip_m
    mtex[:, :, 2] = mtex[:, :, 2] * (1.0 - lip_m) + 0.34 * lip_m
    mtex[:, :, 3] = 1.0

    hd_mask_src = HERO_RAW_DIR / "unit_hero_yukihime_mask_hd.png"
    if hd_mask_src.exists():
        import shutil
        shutil.copy2(hd_mask_src, MASK_TEX_PATH)
        print(f"  [Yukihime Mask] Loaded Master Manga Frost Empress HD texture -> {MASK_TEX_PATH}", flush=True)
    else:
        mimg = bpy.data.images.new("unit_hero_yukihime_mask", width=fsz, height=fsz, alpha=True)
        mimg.pixels.foreach_set(mtex.ravel())
        mimg.filepath_raw = str(MASK_TEX_PATH)
        mimg.file_format = "PNG"
        mimg.save()


def make_mat(name: str, rgba: tuple[float, float, float, float], rough: float = 0.55,
             metal: float = 0.04, tex_path: Path | None = None,
             emission: tuple[float, float, float] | None = None, em_strength: float = 0.0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        if emission is not None and em_strength > 0.0:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = em_strength
        if tex_path is not None and tex_path.exists():
            img = bpy.data.images.load(str(tex_path), check_existing=True)
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = img
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def add_weighted_mesh(name: str, arm: bpy.types.Object, bm: bmesh.types.BMesh,
                      mat: bpy.types.Material, weight_fn) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mat)
    obj.parent = arm
    obj.matrix_parent_inverse = Matrix.Identity(4)

    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm

    vgroups: dict[str, bpy.types.VertexGroup] = {}
    for v in obj.data.vertices:
        wdict = weight_fn(v.co)
        for bname, w in wdict.items():
            if w <= 0.001:
                continue
            vg = vgroups.get(bname)
            if vg is None:
                vg = obj.vertex_groups.get(bname) or obj.vertex_groups.new(name=bname)
                vgroups[bname] = vg
            vg.add([v.index], w, "REPLACE")
    return obj


def bm_add_tube(bm: bmesh.types.BMesh, points: list[Vector], radii: list[float],
                sides: int = 8, flatten_x: float = 1.0) -> None:
    rings: list[list[bmesh.types.BMVert]] = []
    n = len(points)
    for idx, p in enumerate(points):
        tang = (points[min(n - 1, idx + 1)] - points[max(0, idx - 1)]).normalized()
        if tang.length < 1e-5:
            tang = Vector((0.0, 0.0, 1.0))
        up = Vector((0.0, 1.0, 0.0)) if abs(tang.y) < 0.9 else Vector((1.0, 0.0, 0.0))
        side_a = tang.cross(up).normalized()
        side_b = tang.cross(side_a).normalized()
        r = radii[idx]
        ring = []
        for s in range(sides):
            ang = (s / sides) * math.tau
            offset = side_a * (math.cos(ang) * r * flatten_x) + side_b * (math.sin(ang) * r)
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)

    for i in range(n - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(sides):
            sn = (s + 1) % sides
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            f.smooth = True
    f_start = bm.faces.new(list(reversed(rings[0])))
    f_start.smooth = True
    f_end = bm.faces.new(rings[-1])
    f_end.smooth = True


def bm_add_ribbon_sheet(bm: bmesh.types.BMesh, grid_pts: list[list[Vector]],
                        thickness: float = 0.016, u_scale: float = 1.0, v_scale: float = 1.0) -> None:
    nu = len(grid_pts)
    nv = len(grid_pts[0])
    uv_layer = bm.loops.layers.uv.verify()
    front = [[None] * nv for _ in range(nu)]
    back = [[None] * nv for _ in range(nu)]

    for i in range(nu):
        for j in range(nv):
            p = grid_pts[i][j]
            pu = grid_pts[min(nu - 1, i + 1)][j] - grid_pts[max(0, i - 1)][j]
            pv = grid_pts[i][min(nv - 1, j + 1)] - grid_pts[i][max(0, j - 1)]
            nrm = pu.cross(pv)
            nrm = nrm.normalized() if nrm.length > 1e-6 else Vector((0.0, 1.0, 0.0))
            front[i][j] = bm.verts.new(p + nrm * (thickness * 0.5))
            back[i][j] = bm.verts.new(p - nrm * (thickness * 0.5))

    for i in range(nu - 1):
        for j in range(nv - 1):
            u0, u1 = (i / (nu - 1)) * u_scale, ((i + 1) / (nu - 1)) * u_scale
            v0, v1 = (j / (nv - 1)) * v_scale, ((j + 1) / (nv - 1)) * v_scale
            ff = bm.faces.new((front[i][j], front[i + 1][j], front[i + 1][j + 1], front[i][j + 1]))
            ff.smooth = True
            for lp, uv in zip(ff.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
                lp[uv_layer].uv = uv
            fb = bm.faces.new((back[i][j], back[i][j + 1], back[i + 1][j + 1], back[i + 1][j]))
            fb.smooth = True
            for lp, uv in zip(fb.loops, ((u0, v0), (u0, v1), (u1, v1), (u1, v0))):
                lp[uv_layer].uv = uv

    for i in range(nu - 1):
        bm.faces.new((front[i][0], back[i][0], back[i + 1][0], front[i + 1][0])).smooth = True
        bm.faces.new((front[i][nv - 1], front[i + 1][nv - 1], back[i + 1][nv - 1], back[i][nv - 1])).smooth = True
    for j in range(nv - 1):
        bm.faces.new((front[0][j], front[0][j + 1], back[0][j + 1], back[0][j])).smooth = True
        bm.faces.new((front[nu - 1][j], back[nu - 1][j], back[nu - 1][j + 1], front[nu - 1][j + 1])).smooth = True


def reskin_base_body(body: bpy.types.Object) -> None:
    """Assign indigo silk to chest/shoulders/torso, plain porcelain skin to hands ONLY, white tabi to feet,
    and tuck protruding Cube.021 neck hump completely inside the kimono collar."""
    mat_indigo = make_mat("Mat_YukihimeSilk", (0.08, 0.13, 0.28, 1.0), rough=0.72, metal=0.0)
    mat_skin = make_mat("Mat_YukihimeSkin", (0.85, 0.78, 0.77, 1.0), rough=0.74, metal=0.0, tex_path=None)
    mat_white = make_mat("Mat_YukihimeTabi", (0.86, 0.88, 0.92, 1.0), rough=0.72, metal=0.0)

    body.data.materials.clear()
    body.data.materials.append(mat_indigo)
    body.data.materials.append(mat_skin)
    body.data.materials.append(mat_white)

    vg_names = {vg.index: vg.name for vg in body.vertex_groups}
    hand_bones = {"hand_L", "hand_R", "finger_L", "finger_R", "fingertip_L", "fingertip_R"}
    foot_bones = {"foot_L", "foot_R", "prop_foot_L", "prop_foot_R"}

    verts = body.data.vertices
    wm = body.matrix_world
    inv_wm = wm.inverted()
    v_slot = [0] * len(verts)
    for vi, v in enumerate(verts):
        top_b = ""
        top_w = -1.0
        for g in v.groups:
            if g.weight > top_w:
                top_w = g.weight
                top_b = vg_names.get(g.group, "")
        wpos = wm @ v.co
        if wpos.z > 1.42 and abs(wpos.x) < 0.25:
            tuck = min(1.0, (wpos.z - 1.42) / 0.28)
            wpos.z = min(wpos.z, 1.465)
            wpos.x *= (1.0 - tuck * 0.36)
            wpos.y = wpos.y * (1.0 - tuck * 0.64) + 0.03 * tuck
            v.co = inv_wm @ wpos
        elif 0.20 <= wpos.z <= 1.48 and top_b not in hand_bones and not top_b.startswith(("arm_", "forearm_", "foot_", "prop_foot")):
            # Pull all covered torso/leg vertices cleanly to the core inside Yukihime_Furisode & Collar
            # so ZERO Samurai tunic/skirt triangles can ever poke through the robe in any animation!
            wpos.x *= 0.22
            wpos.y = wpos.y * 0.20 + 0.045
            if wpos.z > 1.30:
                wpos.z = 1.30
            v.co = inv_wm @ wpos
        elif wpos.z > 1.24 and 0.12 < abs(wpos.x) < 0.30:
            wpos.x *= 0.55
            wpos.y *= 0.55
            v.co = inv_wm @ wpos

        if top_b in hand_bones:
            v_slot[vi] = 1
        elif top_b in foot_bones or wpos.z < 0.34:
            v_slot[vi] = 2
        else:
            v_slot[vi] = 0

    for poly in body.data.polygons:
        counts = [0, 0, 0]
        for vi in poly.vertices:
            counts[v_slot[vi]] += 1
        poly.material_index = counts.index(max(counts))
    body.data.update()


def build_yukihime_furisode_and_armor(arm: bpy.types.Object, inv_arm: Matrix) -> None:
    mat_robe = make_mat("Mat_YukihimeFurisode", (1.0, 1.0, 1.0, 1.0), rough=0.58, tex_path=ROBE_TEX_PATH)
    bm = bmesh.new()

    # Solid outer closed Furisode robe (wrapping FULL 360° smoothly so zero base torso ever pokes through front!)
    nu = 24
    nv = 10
    z_levels = [1.48, 1.38, 1.27, 1.15, 1.02, 0.86, 0.70, 0.54, 0.36, 0.18]
    rx_levels = [0.155, 0.215, 0.218, 0.210, 0.205, 0.245, 0.305, 0.365, 0.425, 0.465]
    ry_levels = [0.125, 0.152, 0.155, 0.148, 0.148, 0.175, 0.225, 0.275, 0.325, 0.365]
    yoff_levels = [0.012, 0.008, 0.005, 0.005, 0.015, 0.04, 0.08, 0.12, 0.16, 0.20]

    grid: list[list[Vector]] = []
    for i in range(nu):
        u_t = i / (nu - 1)
        ang = u_t * math.tau
        col: list[Vector] = []
        for j in range(nv):
            z = z_levels[j]
            flare = (1.0 - max(0.0, (z - 0.18) / 0.52)) * 0.022 * math.sin(u_t * math.pi * 6.0)
            pt = Vector((math.cos(ang) * rx_levels[j], math.sin(ang) * ry_levels[j] + yoff_levels[j] + flare, z))
            col.append(inv_arm @ pt)
        grid.append(col)
    bm_add_ribbon_sheet(bm, grid, thickness=0.016, u_scale=2.0, v_scale=1.5)

    # Tailored graceful furisode kimono sleeves hugging actual arm_L/R -> forearm_L/R segments
    for side in (-1.0, 1.0):
        sh_pts = [
            Vector((side * 0.17, 0.02, 1.50)),
            Vector((side * 0.24, 0.02, 1.37)),
            Vector((side * 0.30, 0.01, 1.24)),
            Vector((side * 0.35, -0.04, 1.13)),
        ]
        sleeve_grid: list[list[Vector]] = []
        for i in range(13):
            ang = (i / 12.0) * math.tau
            col = []
            for j, sp in enumerate(sh_pts):
                rad_w = 0.078 + j * 0.012
                droop = max(0.0, -math.sin(ang)) * (0.04 + j * 0.032)
                pt = sp + Vector((math.cos(ang) * rad_w * 0.85, math.sin(ang) * rad_w * 0.90, math.sin(ang) * rad_w * 0.65 - droop))
                col.append(inv_arm @ pt)
            sleeve_grid.append(col)
        bm_add_ribbon_sheet(bm, sleeve_grid, thickness=0.012, u_scale=1.0, v_scale=1.0)

    def robe_weights(local_co: Vector) -> dict[str, float]:
        wp = arm.matrix_world @ local_co
        z, x = wp.z, wp.x
        if abs(x) > 0.20 and z > 0.96:
            if x > 0.0:
                return {"arm_L": 0.45, "forearm_L": 0.55} if z < 1.30 else {"shoulder_L": 0.35, "arm_L": 0.65}
            return {"arm_R": 0.45, "forearm_R": 0.55} if z < 1.30 else {"shoulder_R": 0.35, "arm_R": 0.65}
        if z > 1.34:
            return {"chest": 0.85, "spine1": 0.15}
        if z > 1.10:
            return {"chest": 0.45, "spine1": 0.55}
        if z > 0.88:
            return {"hip": 0.55, "spine": 0.35, "cape1": 0.10}
        if z > 0.56:
            return {"hip": 0.30, "cape1": 0.40, "thigh_L" if x > 0.03 else ("thigh_R" if x < -0.03 else "cape2"): 0.30}
        return {"cape2": 0.55, "cape3": 0.25, "thigh_L" if x > 0.03 else ("thigh_R" if x < -0.03 else "hip"): 0.20}

    add_weighted_mesh("Yukihime_Furisode", arm, bm, mat_robe, robe_weights)

    # Snug Layered Winter Kasane-eri Kimono Collar + Plush Snow-White Silk Neck Wrap (ZERO hollow lollipop gap!)
    mat_collar_indigo = make_mat("Mat_YukihimeKimonoCollar", (0.08, 0.14, 0.34, 1.0), rough=0.72, metal=0.0)
    mat_collar_white = make_mat("Mat_YukihimeJubanWhite", (0.94, 0.96, 1.00, 1.0), rough=0.65, metal=0.0)
    mat_collar_cyan = make_mat("Mat_YukihimeIceTrim", (0.45, 0.86, 0.98, 1.0), rough=0.40, metal=0.0, emission=(0.30, 0.78, 1.0), em_strength=0.45)

    bm_col = bmesh.new()
    for layer_idx, (r_top, r_bot, z_low, z_hi, m_idx) in enumerate((
        (0.092, 0.235, 1.39, 1.565, 0),
        (0.078, 0.095, 1.51, 1.592, 2),
        (0.068, 0.082, 1.54, 1.618, 1),
    )):
        c_grid = []
        nu_c, nv_c = 24, 5
        for i in range(nu_c):
            ut = i / (nu_c - 1)
            ang = ut * math.tau
            col = []
            for j in range(nv_c):
                vt = j / (nv_c - 1)
                rx_c = r_top + (1.0 - vt) * (r_bot - r_top)
                ry_c = (r_top + (1.0 - vt) * (r_bot - r_top)) * (0.76 if layer_idx == 0 else 0.92)
                y_cen = 0.018 + vt * 0.004
                dip = max(0.0, -math.sin(ang)) * (0.028 if layer_idx == 0 else 0.012) * vt
                col.append(inv_arm @ Vector((math.cos(ang) * rx_c, y_cen + math.sin(ang) * ry_c, z_low + vt * (z_hi - z_low) - dip)))
            c_grid.append(col)
        f0 = len(bm_col.faces)
        bm_add_ribbon_sheet(bm_col, c_grid, thickness=0.014 if layer_idx == 0 else (0.016 if layer_idx == 2 else 0.008))
        bm_col.faces.ensure_lookup_table()
        for fi in range(f0, len(bm_col.faces)):
            bm_col.faces[fi].material_index = m_idx

    col_obj = add_weighted_mesh("Yukihime_Collar", arm, bm_col, mat_collar_indigo, lambda lc: (
        {"neck": 0.45, "chest": 0.55} if (arm.matrix_world @ lc).z > 1.54 else {"chest": 0.85, "spine1": 0.15}
    ))
    col_obj.data.materials.append(mat_collar_white)
    col_obj.data.materials.append(mat_collar_cyan)

    # Frosted Silver-Silk Sash Band above cyan Obi (wrapped cleanly around waist, never clipping torso side!)
    mat_arm = make_mat("Mat_YukihimeSilverArmor", (0.78, 0.90, 0.99, 1.0), rough=0.22, metal=0.80)
    bm_a = bmesh.new()
    c_grid = []
    for i in range(24):
        u_t = i / 23.0
        ang = u_t * math.tau
        col = []
        for z in (1.20, 1.15, 1.10):
            col.append(inv_arm @ Vector((math.cos(ang) * 0.220, 0.012 + math.sin(ang) * 0.162, z)))
        c_grid.append(col)
    bm_add_ribbon_sheet(bm_a, c_grid, thickness=0.012)
    add_weighted_mesh("Yukihime_Armor", arm, bm_a, mat_arm, lambda _lc: {"spine1": 0.55, "hip": 0.45})

    # Glowing Glacial Cyan Obi Belt & Flowing Ribbon Tails
    mat_obi = make_mat("Mat_YukihimeObi", (0.24, 0.78, 0.96, 1.0), rough=0.38, emission=(0.18, 0.74, 1.0), em_strength=0.45)
    bm_o = bmesh.new()
    belt_pts = [inv_arm @ Vector((math.cos(a) * 0.21, math.sin(a) * 0.17, 1.06)) for a in [i * math.tau / 16.0 for i in range(17)]]
    bm_add_tube(bm_o, belt_pts, [0.05] * len(belt_pts), sides=8)
    # Two flowing back obi tails
    for sx in (-1.0, 1.0):
        t_pts = [
            inv_arm @ Vector((sx * 0.07, 0.16, 1.06)),
            inv_arm @ Vector((sx * 0.12, 0.26, 0.88)),
            inv_arm @ Vector((sx * 0.16, 0.34, 0.68)),
            inv_arm @ Vector((sx * 0.19, 0.42, 0.50)),
        ]
        bm_add_tube(bm_o, t_pts, [0.036, 0.045, 0.050, 0.018], sides=6, flatten_x=0.45)
    add_weighted_mesh("Yukihime_Obi", arm, bm_o, mat_obi, lambda lc: (
        {"hip": 0.65, "cape1": 0.35} if (arm.matrix_world @ lc).z > 0.78 else {"cape2": 0.65, "cape3": 0.35}
    ))


def attach_rigid_to_head(obj: bpy.types.Object, head_obj: bpy.types.Object, arm: bpy.types.Object) -> None:
    """Attach a world-rest-built mesh identically to head_obj (prop-head bone) so it tracks head_obj 1:1 in every animation."""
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


def build_yukihime_head_and_hair(arm: bpy.types.Object, inv_arm: Matrix) -> bpy.types.Object:
    """Sculpt seated female anime head (`Yukihime_Head`), natural neck (`Yukihime_Neck`) nestled inside
    winter collar, ceremonial Frost Empress porcelain mask + crystal diadem (`Yukihime_Mask`),
    matte silky Hime-cut hair (`Yukihime_Hair`), and crystal kanzashi (`Yukihime_Kanzashi`) in TRUE REST armature space."""
    mat_head = make_mat("Mat_YukihimeHeadSkin", (1.0, 1.0, 1.0, 1.0), rough=0.74, metal=0.0, tex_path=FACE_TEX_PATH)
    mat_neck = make_mat("Mat_YukihimeNeckSkin", (0.85, 0.78, 0.77, 1.0), rough=0.74, metal=0.0)
    mat_hair = make_mat("Mat_YukihimeHair", (0.042, 0.052, 0.105, 1.0), rough=0.84, metal=0.0)
    mat_mask = make_mat("Mat_YukihimeMask", (1.0, 1.0, 1.0, 1.0), rough=0.28, metal=0.08, tex_path=MASK_TEX_PATH)
    mat_crescent = make_mat("Mat_FrostCrescent", (0.82, 0.96, 1.0, 1.0), rough=0.14, metal=0.65,
                            emission=(0.45, 0.88, 1.0), em_strength=1.1)
    mat_mask_cord = make_mat("Mat_YukihimeMaskCord", (0.14, 0.30, 0.64, 1.0), rough=0.52)

    # Exact REST pivot right on `head` bone (0.000, 0.012, 1.698) — chin sits right at winter collar!
    cx, cy, cz = 0.000, 0.018, 1.716
    rx, ry, rz = 0.102, 0.108, 0.126
    bm_hd = bmesh.new()
    bmesh.ops.create_icosphere(bm_hd, subdivisions=4, radius=1.0)
    for v in bm_hd.verts:
        nx, ny, nz = v.co.x, v.co.y, v.co.z
        jaw_taper = 1.0 if nz >= 0.0 else max(0.58, 1.0 + nz * 0.30)
        if ny < 0.0 and nz < -0.15:
            ny *= 0.88
        sx = nx * rx * jaw_taper
        sy = ny * ry
        sz = nz * rz
        v.co = inv_arm @ Vector((cx + sx, cy + sy, cz + sz))

    uv_layer = bm_hd.loops.layers.uv.verify()
    for f in bm_hd.faces:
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

    new_head = add_weighted_mesh("Yukihime_Head", arm, bm_hd, mat_head, lambda _c: {"head": 1.0})

    # Smooth proportional neck centered directly under skull & snug inside the fur/silk winter collar
    bm_n = bmesh.new()
    neck_pts = [
        inv_arm @ Vector((cx, 0.018, 1.44)),
        inv_arm @ Vector((cx, 0.022, 1.56)),
        inv_arm @ Vector((cx, 0.020, 1.67)),
    ]
    bm_add_tube(bm_n, neck_pts, [0.068, 0.064, 0.060], sides=16)
    for f in bm_n.faces:
        f.smooth = True
    add_weighted_mesh("Yukihime_Neck", arm, bm_n, mat_neck, lambda lc: (
        {"head": 0.85, "neck": 0.15} if (arm.matrix_world @ lc).z > 1.61
        else ({"head": 0.40, "neck": 0.45, "chest": 0.15} if (arm.matrix_world @ lc).z > 1.52 else {"neck": 0.45, "chest": 0.55})
    ))

    # Sculpted 3D Aristocratic Japanese Noh / Frost Empress Porcelain Mask (`Yukihime_Mask`) —
    # classical slender heart/V-jawed porcelain contour (ZERO egg-dome bulge!) + Ice-Crystal Empress Diadem
    bm_m = bmesh.new()
    m_nu, m_nv = 30, 26
    m_grid: list[list[Vector]] = []
    for i in range(m_nu):
        ut = i / (m_nu - 1)
        su = (ut - 0.5) * 2.0  # -1..+1
        au = abs(su)
        row = []
        for j in range(m_nv):
            vt = j / (m_nv - 1)  # 0=chin bottom, 1=forehead top
            # Aristocratic Noh silhouette: delicate tapered V-chin (0.28) -> slender cheek curve -> graceful brow (0.94)
            if vt < 0.44:
                t_jaw = vt / 0.44
                width_p = 0.28 + 0.74 * (t_jaw ** 0.72)
            elif vt < 0.80:
                t_mid = (vt - 0.44) / 0.36
                width_p = 1.02 - 0.08 * t_mid
            else:
                t_top = (vt - 0.80) / 0.20
                width_p = 0.94 - 0.24 * (t_top ** 1.45)

            z_local = (vt - 0.50) * 0.254
            if vt < 0.22:
                z_local -= (1.0 - au) * (1.0 - vt / 0.22) * 0.012  # delicate sculpted V-chin tip

            lx = su * 0.110 * width_p

            # Classical flatter Japanese Noh front face plane (NO bulging egg curve!)
            edge_wrap = (au ** 1.85) * 0.068
            forehead_curve = max(0.0, vt - 0.76) * 0.042
            # Delicate straight aristocratic nose bridge & tip
            nose_bridge = max(0.0, 1.0 - au / 0.20) * max(0.0, 1.0 - abs(vt - 0.43) / 0.22) * 0.018
            # Refined slender cheekbones + subtle concave eye sockets
            cheek = max(0.0, 1.0 - abs(au - 0.54) / 0.30) * max(0.0, 1.0 - abs(vt - 0.44) / 0.20) * 0.011
            eye_hollow = max(0.0, 1.0 - ((au - 0.40) / 0.24) ** 2 - ((vt - 0.56) / 0.12) ** 2) * 0.008

            ly = -0.114 + edge_wrap + forehead_curve - nose_bridge - cheek + eye_hollow
            row.append(inv_arm @ Vector((cx + lx, cy + ly, cz + z_local)))
        m_grid.append(row)

    bm_add_ribbon_sheet(bm_m, m_grid, thickness=0.010, u_scale=1.0, v_scale=1.0)
    m_uv = bm_m.loops.layers.uv.verify()
    bm_m.faces.ensure_lookup_table()
    # Direct 0..1 parametric UVs from bm_add_ribbon_sheet align the 1024x1024 Frost Empress artwork cleanly!
    for f in bm_m.faces:
        f.material_index = 0
        f.smooth = True

    # Regal 3-Spire Frosted Ice-Crystal Empress Diadem resting seamlessly along top rim of mask (mat_idx = 1)
    f_dia0 = len(bm_m.faces)
    brow_arch = [
        inv_arm @ Vector((cx + math.sin(a) * 0.106, cy - math.cos(a) * 0.112 + 0.010, cz + 0.104 - abs(a) * 0.014))
        for a in [(-0.85 + (k / 10.0) * 1.70) for k in range(11)]
    ]
    bm_add_tube(bm_m, brow_arch, [0.008] * len(brow_arch), sides=8)
    for sp_x, sp_h, tilt_x in ((0.0, 0.095, 0.0), (-0.042, 0.068, -0.020), (0.042, 0.068, 0.020)):
        p_base = Vector((cx + sp_x, cy - 0.088 + abs(sp_x) * 0.35, cz + 0.104))
        p_tip = Vector((cx + sp_x + tilt_x, cy - 0.072 + abs(sp_x) * 0.35, cz + 0.104 + sp_h))
        bm_add_tube(bm_m, [inv_arm @ p_base, inv_arm @ p_tip], [0.014, 0.002], sides=5)
    bm_m.faces.ensure_lookup_table()
    for fi in range(f_dia0, len(bm_m.faces)):
        bm_m.faces[fi].material_index = 1
        bm_m.faces[fi].smooth = False

    # Silk mask tie ribbon wrapping temples to back chignon (mat_idx = 2)
    f_cord0 = len(bm_m.faces)
    cord_arc = [
        inv_arm @ Vector((cx + math.cos(a) * 0.112, cy + math.sin(a) * 0.120, cz + 0.004))
        for a in [i / 14.0 * math.pi for i in range(15)]
    ]
    bm_add_tube(bm_m, cord_arc, [0.007] * len(cord_arc), sides=8)
    bm_m.faces.ensure_lookup_table()
    for fi in range(f_cord0, len(bm_m.faces)):
        bm_m.faces[fi].material_index = 2
        bm_m.faces[fi].smooth = True

    mask_obj = add_weighted_mesh("Yukihime_Mask", arm, bm_m, mat_mask, lambda _c: {"head": 1.0})
    mask_obj.data.materials.append(mat_crescent)
    mask_obj.data.materials.append(mat_mask_cord)

    # Matte Silky Hime-Cut Hair Cap framing temples cleanly (never clipping porcelain mask!) + Cheek Locks + Long Back Hair
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    for v in bm.verts:
        if v.co.y < -0.08:
            v.co.y = -0.08
        v.co = inv_arm @ Vector((cx + v.co.x * 0.114, cy + 0.022 + v.co.y * 0.116, cz + 0.036 + v.co.z * 0.118))

    # Parted graceful side-swept Hime-cut temple bangs framing mask crest & cheeks cleanly
    for side in (-1.0, 1.0):
        for bi_s in range(3):
            sx_off = side * (0.072 + bi_s * 0.016)
            b_pts = [
                Vector((cx + sx_off * 0.55, cy - 0.005, cz + 0.130)),
                Vector((cx + sx_off * 1.05, cy - 0.055, cz + 0.085)),
                Vector((cx + sx_off * 1.15, cy - 0.065, cz + 0.025)),
            ]
            bm_add_tube(bm, [inv_arm @ p for p in b_pts], [0.022, 0.020, 0.006], sides=8, flatten_x=0.55)

        ck_pts = [
            Vector((cx + side * 0.098, cy - 0.005, cz + 0.082)),
            Vector((cx + side * 0.118, cy - 0.038, cz - 0.022)),
            Vector((cx + side * 0.104, cy - 0.042, cz - 0.145)),
        ]
        bm_add_tube(bm, [inv_arm @ p for p in ck_pts], [0.032, 0.026, 0.008], sides=10, flatten_x=0.62)

    # Noble low-back chignon bun + cascading long back hair
    bm_bun = bmesh.new()
    bmesh.ops.create_icosphere(bm_bun, subdivisions=3, radius=0.064)
    for v in bm_bun.verts:
        v.co = inv_arm @ Vector((v.co.x * 1.10 + cx, v.co.y * 0.88 + cy + 0.125, v.co.z * 0.90 + cz + 0.052))
    m_bun = bpy.data.meshes.new("_tmp_y_bun")
    bm_bun.to_mesh(m_bun)
    bm_bun.free()
    bm.from_mesh(m_bun)
    bpy.data.meshes.remove(m_bun)

    back_strands = [
        (cx,        cy + 0.10, cz + 0.02, cx,        cy + 0.155, cz - 0.52),
        (cx - 0.065, cy + 0.08, cz + 0.01, cx - 0.085, cy + 0.140, cz - 0.46),
        (cx + 0.065, cy + 0.08, cz + 0.01, cx + 0.085, cy + 0.140, cz - 0.46),
    ]
    for sx, sy, sz, ex, ey, ez in back_strands:
        pts = [Vector((sx, sy, sz)), Vector(((sx + ex) * 0.5, (sy + ey) * 0.5 + 0.015, (sz + ez) * 0.5)), Vector((ex, ey, ez))]
        bm_add_tube(bm, [inv_arm @ p for p in pts], [0.046, 0.036, 0.010], sides=10, flatten_x=0.72)

    for f in bm.faces:
        f.smooth = True
    add_weighted_mesh("Yukihime_Hair", arm, bm, mat_hair, lambda _c: {"head": 1.0})

    # Delicate Translucent Ice-Crystal Kanzashi Hairpin nested beside chignon bun
    bm_c = bmesh.new()
    bm_add_tube(bm_c, [inv_arm @ Vector((cx - 0.115, cy + 0.12, cz + 0.062)), inv_arm @ Vector((cx + 0.115, cy + 0.12, cz + 0.062))], [0.0055, 0.0055], sides=8)
    for fi_k in range(3):
        ang_k = (fi_k - 1) * 0.42
        base_k = Vector((cx + 0.105, cy + 0.105, cz + 0.067))
        tip_k = base_k + Vector((0.032, -0.025 + math.sin(ang_k) * 0.025, 0.028 * math.cos(ang_k)))
        bm_add_tube(bm_c, [inv_arm @ base_k, inv_arm @ tip_k], [0.008, 0.0015], sides=6)
    for f in bm_c.faces:
        f.smooth = True
    add_weighted_mesh("Yukihime_Kanzashi", arm, bm_c, mat_crescent, lambda _c: {"head": 1.0})
    return new_head


def build_yukihime_frost_naginata(arm: bpy.types.Object) -> None:
    mat_shaft = make_mat("Mat_NaginataShaft", (0.06, 0.11, 0.24, 1.0), rough=0.35, metal=0.25)
    mat_collar = make_mat("Mat_NaginataSilver", (0.80, 0.90, 0.98, 1.0), rough=0.20, metal=0.92)
    mat_ice = make_mat("Mat_YukihimeFrostBlade", (0.72, 0.95, 1.0, 1.0), rough=0.12, metal=0.80,
                       emission=(0.45, 0.88, 1.0), em_strength=1.9)
    mat_ribbon = make_mat("Mat_YukihimeFrostRibbon", (0.55, 0.90, 1.0, 1.0), rough=0.15,
                          emission=(0.50, 0.92, 1.0), em_strength=1.6)

    # Naginata pole + sweeping curved ice blade along prop-weapon_R local +Z (clean proportion)
    bm = bmesh.new()
    bm_add_tube(bm, [Vector((0.0, 0.0, -0.70)), Vector((0.0, 0.0, 1.25))], [0.028, 0.030], sides=8)
    for f in bm.faces:
        f.material_index = 0

    bm_col = bmesh.new()
    bmesh.ops.create_cone(bm_col, cap_ends=True, cap_tris=False, segments=12, radius1=0.064, radius2=0.052, depth=0.10)
    for v in bm_col.verts:
        v.co.z += 1.28
    for f in bm_col.faces:
        f.material_index = 1
    cm_tmp = bpy.data.meshes.new("_tmp_col")
    bm_col.to_mesh(cm_tmp)
    bm_col.free()
    bm.from_mesh(cm_tmp)
    bpy.data.meshes.remove(cm_tmp)

    # Sleek faceted translucent Ice-Crystal Naginata Spearhead (Z = 1.32 .. 2.34) with frost shard spines
    rings = []
    n_b = 14
    for i in range(n_b):
        t = i / (n_b - 1)
        z = 1.32 + t * 1.02
        curve = (t * t) * 0.16
        w = 0.092 * math.sin(min(1.0, 0.22 + t * 0.78) * math.pi) + 0.022 * (1.0 - t)
        thk = 0.020 * (1.0 - t * 0.65)
        r = [
            bm.verts.new(Vector((0.0, 0.036 + curve, z))),
            bm.verts.new(Vector((-thk, 0.0 + curve, z))),
            bm.verts.new(Vector((0.0, -w + curve, z))),
            bm.verts.new(Vector((thk, 0.0 + curve, z))),
        ]
        rings.append(r)
    for i in range(n_b - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(4):
            sn = (s + 1) % 4
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            f.material_index = 2
            f.smooth = False
    f_t = bm.faces.new(rings[-1])
    f_t.material_index = 2

    # Crisp jutting glacier crystal prisms sprouting from spear collar & spine
    for ci, (cz_p, ang_c, c_len) in enumerate(((1.34, 0.45, 0.14), (1.36, -0.55, 0.12), (1.52, 0.30, 0.11))):
        base_p = Vector((0.0, 0.02, cz_p))
        tip_p = base_p + Vector((math.sin(ang_c) * c_len * 0.55, 0.055 * (1.0 if ci % 2 == 0 else -1.0), c_len))
        f0_c = len(bm.faces)
        bm_add_tube(bm, [base_p, tip_p], [0.022, 0.002], sides=5)
        bm.faces.ensure_lookup_table()
        for fi in range(f0_c, len(bm.faces)):
            bm.faces[fi].material_index = 2
            bm.faces[fi].smooth = False

    nmesh = bpy.data.meshes.new("Yukihime_Naginata")
    bm.normal_update()
    bm.to_mesh(nmesh)
    bm.free()

    nag = bpy.data.objects.new("Yukihime_Naginata", nmesh)
    bpy.context.scene.collection.objects.link(nag)
    nag.data.materials.append(mat_shaft)
    nag.data.materials.append(mat_collar)
    nag.data.materials.append(mat_ice)
    nag.parent = arm
    nag.parent_type = "BONE"
    nag.parent_bone = "prop-weapon_R"
    nag.location = (0.0, 0.1416, 0.0)

    # Sleek Translucent Glacial Frost Ribbon tightly hugging Naginata blade (`Yukihime_Frost_Ribbon`)
    bm_r = bmesh.new()
    rib_u = 26
    rib_v = 4
    rgrid: list[list[Vector]] = []
    for i in range(rib_u):
        t = i / (rib_u - 1)
        z = 1.24 + t * 1.10
        curve = max(0.0, (t - 0.1) ** 2) * 0.16
        ang = t * 5.6
        rad = 0.045 + 0.055 * math.sin(t * math.pi)
        ctr = Vector((math.cos(ang) * rad, math.sin(ang) * rad + curve, z))
        out = Vector((math.cos(ang), math.sin(ang), 0.24)).normalized()
        row = []
        w = (0.055 + 0.070 * math.sin(t * math.pi)) * (1.0 - max(0.0, t - 0.85) * 4.5)
        for j in range(rib_v):
            vt = j / (rib_v - 1)
            row.append(ctr + out * (vt * w))
        rgrid.append(row)
    bm_add_ribbon_sheet(bm_r, rgrid, thickness=0.007, u_scale=1.0, v_scale=1.0)
    rmesh = bpy.data.meshes.new("Yukihime_Frost_Ribbon")
    bm_r.normal_update()
    bm_r.to_mesh(rmesh)
    bm_r.free()
    robj = bpy.data.objects.new("Yukihime_Frost_Ribbon", rmesh)
    bpy.context.scene.collection.objects.link(robj)
    robj.data.materials.append(mat_ribbon)
    robj.parent = arm
    robj.parent_type = "BONE"
    robj.parent_bone = "prop-weapon_R"
    robj.location = (0.0, 0.1416, 0.0)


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
    print(f"[Yukihime GLB] Exported -> {OUT_GLB} ({OUT_GLB.stat().st_size / 1024.0:.1f} KB)", flush=True)


def main() -> None:
    t0 = time.perf_counter()
    arm, _meshes, _ = import_reference_glb(SRC_SAMURAI_GLB)
    assert arm is not None, "Biped_hip armature not found"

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

    generate_yukihime_textures()

    drop_names = {"Samurai_OYoroiArmor", "Cylinder.010", "Samurai_Maedate", "curved_dao", "Cube.008", "Cube.020"}
    for obj in list(bpy.data.objects):
        if obj.name in drop_names or obj.name == "Icosphere":
            bpy.data.objects.remove(obj, do_unlink=True)

    body = bpy.data.objects.get("Cube.021")
    assert body is not None, "Base body Cube.021 not found"
    body.name = "Yukihime_Body"
    reskin_base_body(body)

    inv_arm = arm.matrix_world.inverted()
    build_yukihime_furisode_and_armor(arm, inv_arm)
    build_yukihime_head_and_hair(arm, inv_arm)
    build_yukihime_frost_naginata(arm)

    export_clean_glb(arm)
    print(f"[Yukihime] Completed in {time.perf_counter() - t0:.2f}s!", flush=True)


if __name__ == "__main__":
    main()
