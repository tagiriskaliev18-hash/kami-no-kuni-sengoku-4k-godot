"""
Build bespoke Blender 5.3 sculpted Anatomical Japanese Samurai Menpo Half-Mask (prop_samurai_menpo.glb)
oriented facing +Z in Godot (so -Y forward, +Z up in Blender -> +Z forward, +Y up in Godot).

Bounds target in Godot space:
  x in [-0.21..+0.21]
  y in [-0.14..+0.22]
  z in [+0.18..+0.42] (front face facing +Z!)

Usage:
  blender --factory-startup --background --python godot_remaster/tools/godot_4k_pipeline/build_samurai_menpo.py
"""

from __future__ import annotations

import math
import os
import time
from pathlib import Path

import bpy
import bmesh
import numpy as np
from mathutils import Euler, Matrix, Vector

ROOT = Path(__file__).resolve().parents[3]
OUT_GLB = ROOT / "godot_remaster" / "assets" / "raw_glb" / "units" / "prop_samurai_menpo.glb"
TEX_DIR = ROOT / "godot_remaster" / "assets" / "textures_4k" / "prop_samurai_menpo"
BAKE_RES = 1024


def godot_to_blender(v: Vector) -> Vector:
    # export_yup=True maps Blender (x, y, z) -> Godot (x, z, -y)
    # Inverse: Godot (gx, gy, gz) -> Blender (gx, -gz, gy)
    return Vector((v.x, -v.z, v.y))


def setup_cycles_optix(scene: bpy.types.Scene) -> None:
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for backend in ("OPTIX", "CUDA"):
        try:
            prefs.compute_device_type = backend
            prefs.get_devices()
            if any(d.type == backend for d in prefs.devices):
                for d in prefs.devices:
                    d.use = (d.type == backend)
                scene.cycles.device = "GPU"
                break
        except Exception:
            continue
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 2
    scene.cycles.diffuse_bounces = 1
    scene.render.bake.use_pass_direct = False
    scene.render.bake.use_pass_indirect = False
    scene.render.bake.use_pass_color = True
    scene.render.bake.use_selected_to_active = False
    scene.render.bake.use_clear = True
    scene.render.bake.margin = 16
    scene.render.bake.margin_type = "EXTEND"
    scene.render.bake.target = "IMAGE_TEXTURES"


def make_mat(name: str, col_a, col_b, roughness: float, metallic: float, noise_scale: float = 28.0, bump: float = 0.14) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    tex = nt.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = noise_scale
    tex.inputs["Detail"].default_value = 7.0
    nt.links.new(tc.outputs["Object"], tex.inputs["Vector"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["A"].default_value = (*col_a, 1.0)
    mix.inputs["B"].default_value = (*col_b, 1.0)
    nt.links.new(tex.outputs["Fac"], mix.inputs["Factor"])
    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    if bump > 0.0:
        bm_n = nt.nodes.new("ShaderNodeBump")
        bm_n.inputs["Strength"].default_value = bump
        bm_n.inputs["Distance"].default_value = 0.006
        nt.links.new(tex.outputs["Fac"], bm_n.inputs["Height"])
        nt.links.new(bm_n.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    mat["export_roughness"] = roughness
    mat["export_metallic"] = metallic
    return mat


def build_menpo_mesh(mats: list[bpy.types.Material]) -> bpy.types.Object:
    me = bpy.data.meshes.new("Samurai_Menpo")
    obj = bpy.data.objects.new("Samurai_Menpo", me)
    bpy.context.collection.objects.link(obj)
    for m in mats:
        me.materials.append(m)

    mat_idx = {m.name: i for i, m in enumerate(mats)}
    bm = bmesh.new()

    def add_curved_shell(grid_pts: list[list[Vector]], thick: float, mname: str) -> None:
        """Build smooth double-sided anatomical curved plate from 2D grid of Godot-space points."""
        rows = len(grid_pts)
        cols = len(grid_pts[0])
        mi = mat_idx[mname]
        front_v: list[list[bmesh.types.BMVert]] = []
        back_v: list[list[bmesh.types.BMVert]] = []

        for r in range(rows):
            fv_row, bv_row = [], []
            for c in range(cols):
                p = grid_pts[r][c]
                du = grid_pts[r][min(cols - 1, c + 1)] - grid_pts[r][max(0, c - 1)]
                dv = grid_pts[min(rows - 1, r + 1)][c] - grid_pts[max(0, r - 1)][c]
                n = du.cross(dv)
                if n.length < 1e-6:
                    n = Vector((0.0, 0.0, 1.0))
                else:
                    n.normalize()
                if n.z < 0.0:
                    n = -n
                pf = godot_to_blender(p + n * (thick * 0.5))
                pb = godot_to_blender(p - n * (thick * 0.5))
                fv_row.append(bm.verts.new(pf))
                bv_row.append(bm.verts.new(pb))
            front_v.append(fv_row)
            back_v.append(bv_row)

        faces = []
        for r in range(rows - 1):
            for c in range(cols - 1):
                faces.append(bm.faces.new((front_v[r][c], front_v[r][c + 1], front_v[r + 1][c + 1], front_v[r + 1][c])))
                faces.append(bm.faces.new((back_v[r][c], back_v[r + 1][c], back_v[r + 1][c + 1], back_v[r][c + 1])))
        # Stitch boundary rims
        for c in range(cols - 1):
            faces.append(bm.faces.new((front_v[0][c], back_v[0][c], back_v[0][c + 1], front_v[0][c + 1])))
            faces.append(bm.faces.new((front_v[-1][c], front_v[-1][c + 1], back_v[-1][c + 1], back_v[-1][c])))
        for r in range(rows - 1):
            faces.append(bm.faces.new((front_v[r][0], front_v[r + 1][0], back_v[r + 1][0], back_v[r][0])))
            faces.append(bm.faces.new((front_v[r][-1], back_v[r][-1], back_v[r + 1][-1], front_v[r + 1][-1])))
        for f in faces:
            f.material_index = mi
            f.smooth = True

    def add_tube_g(pts_g: list[Vector], rads: list[float], mname: str, sides: int = 8, flat_y: float = 1.0) -> None:
        pts = [godot_to_blender(p) for p in pts_g]
        mi = mat_idx[mname]
        rings = []
        prev_n = None
        for i, p in enumerate(pts):
            tang = (pts[min(len(pts) - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
            if prev_n is None:
                ref = Vector((0.0, 0.0, 1.0)) if abs(tang.z) < 0.9 else Vector((1.0, 0.0, 0.0))
                nv = tang.cross(ref).normalized()
            else:
                nv = (prev_n - tang * prev_n.dot(tang)).normalized()
            bv = tang.cross(nv).normalized()
            prev_n = nv
            ring = []
            for s in range(sides):
                a = math.tau * s / sides
                v = bm.verts.new(p + nv * (math.cos(a) * rads[i]) + bv * (math.sin(a) * rads[i] * flat_y))
                ring.append(v)
            rings.append(ring)
        for i in range(len(pts) - 1):
            for s in range(sides):
                s2 = (s + 1) % sides
                f = bm.faces.new((rings[i][s], rings[i][s2], rings[i + 1][s2], rings[i + 1][s]))
                f.material_index = mi
                f.smooth = True
        vc0 = bm.verts.new(pts[0])
        vc1 = bm.verts.new(pts[-1])
        for s in range(sides):
            s2 = (s + 1) % sides
            f0 = bm.faces.new((vc0, rings[0][s2], rings[0][s]))
            f0.material_index = mi
            f1 = bm.faces.new((vc1, rings[-1][s], rings[-1][s2]))
            f1.material_index = mi

    # 1. ANATOMICAL HOOHATE CHEEK / JAW / CHIN SHELL (contoured sunken gaunt cheeks + ear-guard flanges!)
    # Godot coords: x in [-0.20..+0.20], y in [-0.02..+0.21], z front ~ 0.18..0.41
    rows, cols = 13, 19
    face_grid: list[list[Vector]] = []
    for r in range(rows):
        v = r / (rows - 1)  # 0 = chin bottom (y=-0.015), 1 = upper cheek/nose top (y=+0.21)
        y = -0.015 + v * 0.220
        row_pts = []
        for c in range(cols):
            u = (c / (cols - 1)) * 2.0 - 1.0  # -1..+1 left to right
            x_span = 0.205 if v > 0.45 else (0.14 + 0.065 * (v / 0.45))
            x = u * x_span
            # Wrap deeply around cheeks back toward ears (z drops from 0.36 at center to 0.18 at outer ear flange)
            z = 0.365 - 0.180 * (u * u)
            # Sunken gaunt cheek hollows
            cheek_hollow = -0.028 * math.exp(-((abs(u) - 0.46) / 0.20) ** 2) * math.exp(-((v - 0.56) / 0.28) ** 2)
            # Prominent cheekbone arch under eyes
            cheekbone = 0.018 * math.exp(-((abs(u) - 0.50) / 0.24) ** 2) * math.exp(-((v - 0.85) / 0.16) ** 2)
            # Stern protruding chin boss
            chin_boss = 0.022 * math.exp(-(u / 0.26) ** 2) * math.exp(-((v - 0.12) / 0.14) ** 2)
            # Flared ear-guard wing at |u| > 0.85
            ear_flare = 0.016 * max(0.0, abs(u) - 0.82) * 5.0 * (0.4 + 0.6 * v)
            # Grimacing mouth opening recess in center (|u|<0.28, v in 0.28..0.46)
            mouth_open = -0.032 * math.exp(-(u / 0.24) ** 2) * math.exp(-((v - 0.37) / 0.085) ** 2)
            # Sculpted fierce upper lip / grimace ridge above mouth
            lip_ridge = 0.014 * math.exp(-(u / 0.30) ** 2) * math.exp(-((v - 0.50) / 0.06) ** 2)
            # Lower lip curl below mouth
            low_lip = 0.012 * math.exp(-(u / 0.26) ** 2) * math.exp(-((v - 0.23) / 0.06) ** 2)

            # Sculpted orbital dip at top-center-side so cheeks curve cleanly under eyes
            eye_dip = -0.020 * (1.0 - math.exp(-((abs(u) - 0.35) / 0.18) ** 2)) * max(0.0, v - 0.88) * 6.0 if abs(u) > 0.18 and abs(u) < 0.58 else 0.0
            y_adj = y + eye_dip
            row_pts.append(Vector((x, y_adj, z + cheek_hollow + cheekbone + chin_boss + ear_flare + mouth_open + lip_ridge + low_lip)))
        face_grid.append(row_pts)
    add_curved_shell(face_grid, 0.018, "Mat_Menpo_BlackIron")

    # 2. ANATOMICAL HANA-GANE (Prominent Sculpted Nose Bridge & Flared Nostrils!)
    n_rows, n_cols = 9, 9
    nose_grid: list[list[Vector]] = []
    for r in range(n_rows):
        v = r / (n_rows - 1)  # 0 = philtrum/nostril base (y=0.115), 1 = nasal bridge top (y=0.215)
        y = 0.115 + v * 0.100
        row_pts = []
        for c in range(n_cols):
            u = (c / (n_cols - 1)) * 2.0 - 1.0
            half_w = 0.056 * (1.0 - 0.52 * (v ** 0.8))
            x = u * half_w
            # Sharp proud nose ridge projecting forward to z = +0.415!
            ridge_z = 0.365 + (0.048 - 0.016 * v) * math.cos(u * math.pi * 0.5)
            # Flared nostril wings near bottom-outer corners
            nostril_flare = 0.016 * math.exp(-((abs(u) - 0.65) / 0.28) ** 2) * math.exp(-((v - 0.18) / 0.20) ** 2)
            # Nostril cavity indentations on underside
            nostril_dimple = -0.008 * math.exp(-((abs(u) - 0.45) / 0.18) ** 2) * math.exp(-(v / 0.14) ** 2)
            row_pts.append(Vector((x, y, ridge_z + nostril_flare + nostril_dimple)))
        nose_grid.append(row_pts)
    add_curved_shell(nose_grid, 0.014, "Mat_Menpo_CrimsonLacquer")

    # 3. STERN OPEN GRIMACING MOUTH: IVORY TEETH & BRASS FANGS
    for ti in range(-3, 4):
        tx = ti * 0.015
        is_canine = abs(ti) == 3
        mname = "Mat_Menpo_BurnishedGold" if is_canine else "Mat_Menpo_IvoryTeeth"
        len_t = 0.018 if is_canine else 0.012
        # Upper teeth row
        tz = 0.352 - 0.04 * (tx / 0.06) ** 2
        add_tube_g([Vector((tx, 0.088, tz)), Vector((tx, 0.088 - len_t, tz + 0.003))], [0.0075 if is_canine else 0.0065, 0.002], mname, sides=6)
        # Lower teeth row
        add_tube_g([Vector((tx, 0.046, tz - 0.004)), Vector((tx, 0.046 + len_t * 0.9, tz - 0.001))], [0.007 if is_canine else 0.006, 0.002], mname, sides=6)

    # 4. FLOWING LAYERED KUCHIHIGE WAR-MUSTACHE & CHIN BEARD TUFTS (Gold/Hair)
    for sx in (-1.0, 1.0):
        # Sweeping upper fierce samurai war-mustache (3 layered strands per side)
        for layer, dz, dy, len_m in ((0, 0.006, 0.0, 1.0), (1, 0.002, -0.008, 0.88), (2, -0.002, 0.006, 0.78)):
            pts_m = [
                Vector((sx * 0.012, 0.098 + dy, 0.368 + dz)),
                Vector((sx * 0.065 * len_m, 0.096 + dy, 0.362 + dz)),
                Vector((sx * 0.135 * len_m, 0.082 + dy, 0.330 + dz)),
                Vector((sx * 0.195 * len_m, 0.066 + dy, 0.275 + dz)),
            ]
            add_tube_g(pts_m, [0.012, 0.014, 0.010, 0.003], "Mat_Menpo_GoldHair", sides=7, flat_y=0.75)
        # Goatee / chin tuft whiskers
        add_tube_g(
            [Vector((sx * 0.016, 0.010, 0.355)), Vector((sx * 0.026, -0.030, 0.362)), Vector((sx * 0.032, -0.068, 0.356))],
            [0.011, 0.008, 0.002],
            "Mat_Menpo_GoldHair",
            sides=6,
        )

    # 5. 3 CURVED OVERLAPPING LACQUERED YODAREKAKE THROAT GUARD LAMES UNDER CHIN!
    # Spans y down to -0.135, flared gracefully forward & outward
    for li in range(3):
        l_rows, l_cols = 5, 15
        y_top = -0.010 - li * 0.038
        y_bot = y_top - 0.048
        z_off = 0.012 * li  # stepped overlap outward
        w_lame = 0.145 + li * 0.022
        lame_grid: list[list[Vector]] = []
        for r in range(l_rows):
            v = r / (l_rows - 1)
            y = y_top + (y_bot - y_top) * v
            row_pts = []
            for c in range(l_cols):
                u = (c / (l_cols - 1)) * 2.0 - 1.0
                x = u * w_lame
                # Curved apron wrapping neck + flared bottom edge
                z = 0.342 + z_off + 0.018 * (1.0 - v) - 0.135 * (u * u)
                # Vertical odoshi-style corrugation ribs
                rib = 0.004 * math.cos(u * math.pi * 6.0)
                row_pts.append(Vector((x, y, z + rib)))
            lame_grid.append(row_pts)
        add_curved_shell(lame_grid, 0.012, "Mat_Menpo_CrimsonLacquer")
        # Gold odoshi lacing cord rivets along bottom edge of each lame
        for ci in range(-4, 5):
            ux = ci / 4.5
            px = ux * w_lame
            pz = 0.342 + z_off - 0.135 * (ux * ux) + 0.008
            add_tube_g([Vector((px, y_bot + 0.018, pz)), Vector((px, y_bot + 0.004, pz + 0.004))], [0.006, 0.006], "Mat_Menpo_BurnishedGold", sides=6)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.validate(verbose=False)
    me.update()
    return obj


def bake_and_wire(obj: bpy.types.Object, mats: list[bpy.types.Material]) -> None:
    uv = obj.data.uv_layers.new(name="UVMap")
    uv.active = True
    uv.active_render = True
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.005, correct_aspect=True, scale_to_bounds=True)
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin=0.005)
    bpy.ops.object.mode_set(mode="OBJECT")

    bake_img = bpy.data.images.new("__BakeMenpo", width=BAKE_RES, height=BAKE_RES, alpha=True, float_buffer=True, is_data=True)
    bake_img.colorspace_settings.name = "Non-Color"

    proxy = obj.copy()
    proxy.data = obj.data.copy()
    bpy.context.collection.objects.link(proxy)
    pmats = []
    for i, sl in enumerate(proxy.material_slots):
        cm = sl.material.copy()
        proxy.material_slots[i].material = cm
        pmats.append(cm)
        nt = cm.node_tree
        imn = nt.nodes.new("ShaderNodeTexImage")
        imn.image = bake_img
        for n in nt.nodes:
            n.select = False
        imn.select = True
        nt.nodes.active = imn

    obj.hide_render = True
    bpy.context.scene.cycles.samples = 1
    bpy.ops.object.select_all(action="DESELECT")
    proxy.select_set(True)
    bpy.context.view_layer.objects.active = proxy

    bpy.ops.object.bake(type="NORMAL", margin=14, margin_type="EXTEND", use_clear=True, uv_layer="UVMap", normal_space="TANGENT", normal_r="POS_X", normal_g="POS_Y", normal_b="POS_Z")
    nrm_arr = np.empty(BAKE_RES * BAKE_RES * 4, dtype=np.float32)
    bake_img.pixels.foreach_get(nrm_arr)
    nrm_arr = nrm_arr.reshape((BAKE_RES, BAKE_RES, 4))[:, :, :3]

    for cm in pmats:
        nt = cm.node_tree
        out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        em = nt.nodes.new("ShaderNodeEmission")
        src = bsdf.inputs["Base Color"].links[0].from_socket
        nt.links.new(src, em.inputs["Color"])
        for lk in list(out.inputs["Surface"].links):
            nt.links.remove(lk)
        nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

    bpy.ops.object.bake(type="EMIT", margin=14, margin_type="EXTEND", use_clear=True, uv_layer="UVMap")
    alb_arr = np.empty(BAKE_RES * BAKE_RES * 4, dtype=np.float32)
    bake_img.pixels.foreach_get(alb_arr)
    alb_arr = alb_arr.reshape((BAKE_RES, BAKE_RES, 4))[:, :, :3]

    for cm in pmats:
        nt = cm.node_tree
        em = next(n for n in nt.nodes if n.type == "EMISSION")
        ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
        ao.samples = 12
        ao.only_local = True
        ao.inputs["Distance"].default_value = 0.08
        nt.links.new(ao.outputs["AO"], em.inputs["Color"])

    bpy.context.scene.cycles.samples = 4
    bpy.ops.object.bake(type="EMIT", margin=14, margin_type="EXTEND", use_clear=True, uv_layer="UVMap")
    ao_arr = np.empty(BAKE_RES * BAKE_RES * 4, dtype=np.float32)
    bake_img.pixels.foreach_get(ao_arr)
    ao = np.clip(0.35 + 0.65 * ao_arr.reshape((BAKE_RES, BAKE_RES, 4))[:, :, 0], 0.35, 1.0)

    def lin_to_srgb(x: np.ndarray) -> np.ndarray:
        x = np.clip(x, 0.0, 1.0)
        return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1.0 / 2.4) - 0.055)

    alb_srgb = np.clip(lin_to_srgb(alb_arr) * (0.48 + 0.52 * ao[:, :, None]), 0.0, 1.0)
    TEX_DIR.mkdir(parents=True, exist_ok=True)

    def save_png(arr: np.ndarray, path: Path, is_srgb: bool) -> bpy.types.Image:
        im = bpy.data.images.new(f"menpo_{path.stem}", width=BAKE_RES, height=BAKE_RES, alpha=False, float_buffer=False)
        im.colorspace_settings.name = "sRGB" if is_srgb else "Non-Color"
        rgba = np.ones((BAKE_RES, BAKE_RES, 4), dtype=np.float32)
        rgba[:, :, :3] = arr
        im.pixels.foreach_set(np.clip(rgba, 0.0, 1.0).ravel())
        im.filepath_raw = str(path)
        im.file_format = "PNG"
        im.save()
        im.pack()
        return im

    im_alb = save_png(alb_srgb, TEX_DIR / "albedo.png", True)
    im_nrm = save_png(nrm_arr, TEX_DIR / "normal.png", False)

    pme = proxy.data
    bpy.data.objects.remove(proxy, do_unlink=True)
    bpy.data.meshes.remove(pme)
    for cm in pmats:
        bpy.data.materials.remove(cm)
    bpy.data.images.remove(bake_img)
    obj.hide_render = False

    for mat in mats:
        nt = mat.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
        ta = nt.nodes.new("ShaderNodeTexImage")
        ta.image = im_alb
        nt.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = im_nrm
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tn.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
        bsdf.inputs["Roughness"].default_value = float(mat["export_roughness"])
        bsdf.inputs["Metallic"].default_value = float(mat["export_metallic"])


def main() -> None:
    t0 = time.perf_counter()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    setup_cycles_optix(bpy.context.scene)

    mats = [
        make_mat("Mat_Menpo_BlackIron", (0.06, 0.06, 0.075), (0.14, 0.14, 0.16), roughness=0.38, metallic=0.84, noise_scale=36.0, bump=0.14),
        make_mat("Mat_Menpo_CrimsonLacquer", (0.56, 0.03, 0.03), (0.84, 0.09, 0.07), roughness=0.22, metallic=0.10, noise_scale=28.0, bump=0.06),
        make_mat("Mat_Menpo_GoldHair", (0.76, 0.56, 0.16), (0.98, 0.82, 0.34), roughness=0.28, metallic=0.72, noise_scale=42.0, bump=0.18),
        make_mat("Mat_Menpo_BurnishedGold", (0.82, 0.60, 0.14), (1.00, 0.86, 0.30), roughness=0.20, metallic=0.94, noise_scale=32.0, bump=0.08),
        make_mat("Mat_Menpo_IvoryTeeth", (0.88, 0.84, 0.72), (0.98, 0.96, 0.88), roughness=0.28, metallic=0.02, noise_scale=30.0, bump=0.05),
    ]
    obj = build_menpo_mesh(mats)
    tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)

    # Measure Godot-space bounds (Blender x, z, -y)
    pts_g = [Vector((v.co.x, v.co.z, -v.co.y)) for v in obj.data.vertices]
    g_min = Vector((min(p.x for p in pts_g), min(p.y for p in pts_g), min(p.z for p in pts_g)))
    g_max = Vector((max(p.x for p in pts_g), max(p.y for p in pts_g), max(p.z for p in pts_g)))
    print(f"[Menpo] Tris={tris:,} | Godot bounds X=[{g_min.x:.3f}..{g_max.x:.3f}] Y=[{g_min.y:.3f}..{g_max.y:.3f}] Z=[{g_min.z:.3f}..{g_max.z:.3f}]", flush=True)

    bake_and_wire(obj, mats)

    OUT_GLB.parent.mkdir(parents=True, exist_ok=True)
    tmp_glb = OUT_GLB.with_name(f".{OUT_GLB.stem}.tmp.glb")
    if tmp_glb.exists():
        tmp_glb.unlink()

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=str(tmp_glb),
        export_format="GLB",
        use_selection=False,
        export_yup=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_image_format="WEBP",
        export_image_quality=85,
    )
    os.replace(tmp_glb, OUT_GLB)
    print(f"[Menpo] Exported {OUT_GLB} ({OUT_GLB.stat().st_size / 1024:.1f} KB) in {time.perf_counter() - t0:.1f}s", flush=True)


if __name__ == "__main__":
    main()
